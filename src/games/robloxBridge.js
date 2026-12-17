// Ponte com o Roblox: o jogo no Roblox Studio busca eventos aqui (GET /roblox/events)
// e mostra os avatares 3D. Este módulo só traduz chat/presentes/curtidas em eventos.
//
// Comandos no chat:
//   qualquer comentário                           -> entra na pista com avatar padrão e o nick do TikTok
//   !rbx NickDoRoblox   (ou !roblox NickDoRoblox) -> entra/troca pro avatar do Roblox
//   1 a 9                                         -> troca entre as danças grátis (as que existirem no script)
// Quem segue o perfil tem prioridade na vaga. Curtidas também colocam na pista (se tiver vaga sobrando).
//
// Iscas de curtida:
//   energia pessoal: a cada ENERGY_FIRE curtidas o boneco pega fogo; a cada ENERGY_STAR, câmera nele
//   rei da curtida: quem mais curtiu nos últimos 5 min ganha o título
import crypto from 'node:crypto';

const ROBLOX_NAME = /^[A-Za-z0-9_]{3,20}$/; // regra de nome de usuário do Roblox
const JOIN_CMD = /^\s*!?(?:rbx|roblox)\s+@?(\S+)\s*$/i; // "!rbx nick" ou "rbx nick" (muita gente esquece o !)
const ENERGY_FIRE = 50; // curtidas pra pegar fogo
const ENERGY_STAR = 150; // curtidas pra ganhar câmera
const KING_WINDOW_MS = 5 * 60_000; // rei da curtida = quem mais curtiu nesses últimos minutos
const KING_MIN_LIKES = 20; // mínimo pra virar rei

export class RobloxBridgeGame {
  constructor({ onState, key }) {
    this.id = 'roblox';
    this.title = 'Pista 3D (Roblox)';
    this.onState = onState;
    this.key = key;
    this.boot = crypto.randomUUID(); // muda se o programa reiniciar, pro Roblox zerar a contagem
    this.events = []; // { seq, type, ... }
    this.seq = 0;
    this.running = false;
    this.lastPoll = 0;
    this.registered = new Map(); // tiktokId -> robloxName
    this.likeBuffer = new Map(); // agrupa curtidas pra não inundar o Roblox
    this.likeTimer = null;
    this.totals = new Map(); // tiktokId -> { tiktokId, tiktokNick, total, at } moedas enviadas nesta live
    this.music = { title: null, votes: 0, skipVotes: 5 };
    this.lastMusicKey = '';
    this.lastTopKey = '';
    this.followers = new Set(); // quem segue o perfil (pelo comentário ou porque seguiu na live)
    this.nicks = new Map(); // tiktokId -> nick (pro rei da curtida)
    this.likeTotals = new Map(); // tiktokId -> curtidas nesta live (energia pessoal)
    this.likeLog = []; // [{ id, count, t }] últimos minutos (rei da curtida)
    this.king = null;
    this.dancerCount = 0; // o Roblox informa a cada busca
  }

  // ---------- Ranking de presenteadores (top 3 vai pro pódio) ----------
  top3() {
    return [...this.totals.values()]
      .sort((a, b) => b.total - a.total || a.at - b.at) // empate: fica na frente quem chegou primeiro
      .slice(0, 3)
      .map(({ tiktokId, tiktokNick, total }) => ({ tiktokId, tiktokNick, total }));
  }

  pushTop(force = false) {
    const top = this.top3();
    const key = JSON.stringify(top);
    if (!force && key === this.lastTopKey) return;
    const prevFirst = this.lastTopKey ? JSON.parse(this.lastTopKey)[0]?.tiktokId : null;
    this.lastTopKey = key;
    this.push({ type: 'top', top });
    this.onState({ type: 'roblox:top', top, newFirst: top[0] && top[0].tiktokId !== prevFirst ? top[0] : null });
  }

  // Música atual + votos do !pular, pra placa do Roblox
  setMusic(m) {
    // ambiente/desligada: a placa não mostra música nem !pular
    const show = (m.mode ?? 'playlist') === 'playlist';
    this.music = {
      title: show ? m.current?.title ?? null : null,
      num: m.current?.num ?? null,
      requestedBy: m.current?.requestedBy ?? null,
      votes: m.votes ?? 0,
      skipVotes: m.skipVotes ?? 5,
    };
    const key = JSON.stringify(this.music);
    if (key === this.lastMusicKey) return;
    this.lastMusicKey = key;
    this.push({ type: 'music', ...this.music });
  }

  // Meta de seguidores ou de curtidas batida: todo mundo dança junto + confete na pista
  party(text, seconds = 15) {
    this.push({ type: 'party', text, seconds });
  }

  markFollower(user) {
    if (!user?.uniqueId || this.followers.has(user.uniqueId)) return;
    this.followers.add(user.uniqueId);
    if (this.running) this.push({ type: 'follower', tiktokId: user.uniqueId });
  }

  isFollower(user) {
    if (user.isFollower) this.followers.add(user.uniqueId);
    return this.followers.has(user.uniqueId);
  }

  resetRanking() {
    this.totals.clear();
    this.lastTopKey = '';
    this.pushTop(true);
  }

  start() {
    this.running = true;
    this.resetRanking(); // cada live começa com ranking zerado
    this.likeTotals.clear();
    this.likeLog = [];
    this.king = null;
    this.likeTimer = setInterval(() => this.flushLikes(), 1500);
    this.kingTimer = setInterval(() => this.updateKing(), 10_000);
  }

  stop() {
    this.running = false;
    clearInterval(this.likeTimer);
    clearInterval(this.kingTimer);
    this.push({ type: 'clear' });
    this.registered.clear();
    this.onState({ type: 'game:stopped' });
  }

  snapshot() {
    return [{ type: 'roblox:status', ...this.publicStatus() }, { type: 'roblox:top', top: this.top3(), newFirst: null }];
  }

  publicStatus() {
    return { connected: Date.now() - this.lastPoll < 5000, lastPoll: this.lastPoll, dancers: this.dancerCount };
  }

  push(evt) {
    this.events.push({ seq: ++this.seq, t: Date.now(), ...evt });
    if (this.events.length > 500) this.events.splice(0, this.events.length - 500);
  }

  // Chamado pelo Roblox. Retorna eventos depois de `since`.
  poll(since, dancerCount) {
    const wasConnected = this.publicStatus().connected;
    this.lastPoll = Date.now();
    if (Number.isFinite(dancerCount) && dancerCount !== this.dancerCount) {
      this.dancerCount = dancerCount;
      this.onState({ type: 'roblox:status', ...this.publicStatus() });
    }
    if (!wasConnected) this.onState({ type: 'roblox:status', ...this.publicStatus() });
    const events = this.events.filter(e => e.seq > since);
    // Roblox (re)conectando: garante que ele receba o ranking atual mesmo se o evento antigo já saiu do buffer
    if (since === 0) {
      events.push({ seq: this.seq, type: 'top', top: this.top3() });
      events.push({ seq: this.seq, type: 'music', ...this.music });
      if (this.king) events.push({ seq: this.seq, type: 'likeking', tiktokId: this.king.id, tiktokNick: this.king.nick });
    }
    return { boot: this.boot, last: this.seq, events };
  }

  // Resposta do Roblox (ex.: nick não existe)
  feedback(fb) {
    if (fb.ok === false && fb.tiktokId) {
      this.registered.delete(fb.tiktokId);
      this.onState({ type: 'roblox:status', ...this.publicStatus() });
    }
    this.onState({ type: 'roblox:feedback', ...fb });
  }

  handleChat(user) {
    const { uniqueId, nickname, comment } = user;
    if (!this.running) return 0;
    this.nicks.set(uniqueId, nickname);
    const follower = this.isFollower(user);
    const join = JOIN_CMD.exec(comment);
    if (join) {
      const robloxName = join[1];
      if (!ROBLOX_NAME.test(robloxName)) {
        this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: nickname, robloxName, reason: 'nick inválido' });
        return 0;
      }
      this.registered.set(uniqueId, robloxName);
      this.push({ type: 'join', tiktokId: uniqueId, tiktokNick: nickname, robloxName, follower });
      this.onState({ type: 'roblox:join', tiktokNick: nickname, robloxName });
      return 0;
    }
    // Qualquer outro comentário: o Roblox coloca na pista (avatar padrão, ou o do !rbx se já mandou)
    // e, se for um número, troca a dança
    const n = Number(comment.trim());
    this.push({
      type: 'chat', tiktokId: uniqueId, tiktokNick: nickname, follower,
      robloxName: this.registered.get(uniqueId) || null,
      dance: Number.isInteger(n) && n >= 1 && n <= 9 ? n : null,
    });
    return 0;
  }

  handleGift(user, giftName, diamonds, count, giftId = null) {
    if (!this.running) return;
    // quem manda presente sem ter registrado nick entra com avatar padrão
    this.push({ type: 'gift', tiktokId: user.uniqueId, tiktokNick: user.nickname, giftName, giftId, diamonds, count,
      follower: this.isFollower(user), robloxName: this.registered.get(user.uniqueId) || null });
    const cur = this.totals.get(user.uniqueId) ?? { tiktokId: user.uniqueId, tiktokNick: user.nickname, total: 0 };
    cur.total += Math.max(1, diamonds * count);
    cur.tiktokNick = user.nickname || cur.tiktokNick;
    cur.at = Date.now();
    this.totals.set(user.uniqueId, cur);
    this.pushTop();
    this.onState({ type: 'roblox:gift', user, giftName, count, total: diamonds * count });
  }

  handleLike(user, count) {
    if (!this.running) return;
    const id = user.uniqueId;
    this.nicks.set(id, user.nickname);
    const follower = this.isFollower(user);
    const buf = this.likeBuffer.get(id) ?? { count: 0, tiktokNick: user.nickname, follower };
    buf.count += count;
    this.likeBuffer.set(id, buf);
    this.likeLog.push({ id, count, t: Date.now() });

    // energia pessoal: cruzou um múltiplo de 50 -> fogo; de 150 -> câmera
    const before = this.likeTotals.get(id) || 0;
    const after = before + count;
    this.likeTotals.set(id, after);
    const crossed = step => Math.floor(after / step) > Math.floor(before / step);
    const base = { tiktokId: id, tiktokNick: user.nickname, follower, robloxName: this.registered.get(id) || null, likes: after };
    if (crossed(ENERGY_STAR)) {
      this.push({ type: 'energy', kind: 'star', ...base });
      this.onState({ type: 'roblox:energy', kind: 'star', user, likes: after });
    } else if (crossed(ENERGY_FIRE)) {
      this.push({ type: 'energy', kind: 'fire', ...base });
      this.onState({ type: 'roblox:energy', kind: 'fire', user, likes: after });
    }
  }

  // Rei da curtida: quem mais curtiu nos últimos 5 minutos (mínimo 20). Só troca se alguém passar o atual.
  updateKing() {
    const now = Date.now();
    this.likeLog = this.likeLog.filter(l => now - l.t < KING_WINDOW_MS);
    const sums = new Map();
    for (const l of this.likeLog) sums.set(l.id, (sums.get(l.id) || 0) + l.count);
    let best = null;
    for (const [id, total] of sums) if (total >= KING_MIN_LIKES && (!best || total > best.total)) best = { id, total };
    const kingTotal = this.king ? sums.get(this.king.id) || 0 : 0;
    if (!best && this.king && kingTotal < KING_MIN_LIKES) {
      this.king = null;
      this.push({ type: 'likeking', tiktokId: null });
      return;
    }
    if (!best || best.id === this.king?.id || (this.king && best.total <= kingTotal)) return;
    this.king = { id: best.id, nick: this.nicks.get(best.id) || best.id };
    this.push({ type: 'likeking', tiktokId: this.king.id, tiktokNick: this.king.nick, follower: this.followers.has(best.id),
      robloxName: this.registered.get(best.id) || null, likes: best.total });
    this.onState({ type: 'roblox:likeking', user: { uniqueId: best.id, nickname: this.king.nick }, likes: best.total });
  }

  flushLikes() {
    for (const [tiktokId, b] of this.likeBuffer) {
      this.push({ type: 'like', tiktokId, tiktokNick: b.tiktokNick, follower: b.follower, robloxName: this.registered.get(tiktokId) || null, count: Math.min(b.count, 15) });
    }
    this.likeBuffer.clear();
    // avisa o painel se o Roblox parou de buscar eventos
    if (this.lastPoll && !this.publicStatus().connected && !this.warnedDisconnect) {
      this.warnedDisconnect = true;
      this.onState({ type: 'roblox:status', ...this.publicStatus() });
    } else if (this.publicStatus().connected) {
      this.warnedDisconnect = false;
    }
  }
}
