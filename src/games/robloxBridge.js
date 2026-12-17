// Ponte com o Roblox: o jogo no Roblox Studio busca eventos aqui (GET /roblox/events)
// e mostra os avatares 3D. Este módulo só traduz chat/presentes/curtidas em eventos.
//
// Comandos no chat:
//   !rbx NickDoRoblox   (ou !roblox NickDoRoblox) -> entra na pista com o avatar do Roblox
//   1 a 9                                         -> troca entre as danças grátis (as que existirem no script)
import crypto from 'node:crypto';

const ROBLOX_NAME = /^[A-Za-z0-9_]{3,20}$/; // regra de nome de usuário do Roblox
const JOIN_CMD = /^\s*!?(?:rbx|roblox)\s+@?(\S+)\s*$/i; // "!rbx nick" ou "rbx nick" (muita gente esquece o !)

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

  // Meta de seguidores batida: todo mundo dança junto + confete na pista
  party(text, seconds = 15) {
    this.push({ type: 'party', text, seconds });
  }

  resetRanking() {
    this.totals.clear();
    this.lastTopKey = '';
    this.pushTop(true);
  }

  start() {
    this.running = true;
    this.resetRanking(); // cada live começa com ranking zerado
    this.likeTimer = setInterval(() => this.flushLikes(), 1500);
  }

  stop() {
    this.running = false;
    clearInterval(this.likeTimer);
    this.push({ type: 'clear' });
    this.registered.clear();
    this.onState({ type: 'game:stopped' });
  }

  snapshot() {
    return [{ type: 'roblox:status', ...this.publicStatus() }, { type: 'roblox:top', top: this.top3(), newFirst: null }];
  }

  publicStatus() {
    return { connected: Date.now() - this.lastPoll < 5000, lastPoll: this.lastPoll, dancers: this.registered.size };
  }

  push(evt) {
    this.events.push({ seq: ++this.seq, t: Date.now(), ...evt });
    if (this.events.length > 500) this.events.splice(0, this.events.length - 500);
  }

  // Chamado pelo Roblox. Retorna eventos depois de `since`.
  poll(since) {
    const wasConnected = this.publicStatus().connected;
    this.lastPoll = Date.now();
    if (!wasConnected) this.onState({ type: 'roblox:status', ...this.publicStatus() });
    const events = this.events.filter(e => e.seq > since);
    // Roblox (re)conectando: garante que ele receba o ranking atual mesmo se o evento antigo já saiu do buffer
    if (since === 0) {
      events.push({ seq: this.seq, type: 'top', top: this.top3() });
      events.push({ seq: this.seq, type: 'music', ...this.music });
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

  handleChat({ uniqueId, nickname, comment }) {
    if (!this.running) return 0;
    const join = JOIN_CMD.exec(comment);
    if (join) {
      const robloxName = join[1];
      if (!ROBLOX_NAME.test(robloxName)) {
        this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: nickname, robloxName, reason: 'nick inválido' });
        return 0;
      }
      this.registered.set(uniqueId, robloxName);
      this.push({ type: 'join', tiktokId: uniqueId, tiktokNick: nickname, robloxName });
      this.onState({ type: 'roblox:join', tiktokNick: nickname, robloxName });
      this.onState({ type: 'roblox:status', ...this.publicStatus() });
      return 0;
    }
    const n = Number(comment.trim());
    if (this.registered.has(uniqueId) && Number.isInteger(n) && n >= 1 && n <= 9) {
      this.push({ type: 'dance', tiktokId: uniqueId, index: n });
    } else if (this.registered.has(uniqueId)) {
      this.push({ type: 'active', tiktokId: uniqueId }); // falou no chat: não sai por inatividade
    }
    return 0;
  }

  handleGift(user, giftName, diamonds, count, giftId = null) {
    if (!this.running) return;
    // quem manda presente sem ter registrado nick entra com avatar padrão
    this.push({ type: 'gift', tiktokId: user.uniqueId, tiktokNick: user.nickname, giftName, giftId, diamonds, count });
    const cur = this.totals.get(user.uniqueId) ?? { tiktokId: user.uniqueId, tiktokNick: user.nickname, total: 0 };
    cur.total += Math.max(1, diamonds * count);
    cur.tiktokNick = user.nickname || cur.tiktokNick;
    cur.at = Date.now();
    this.totals.set(user.uniqueId, cur);
    this.pushTop();
    this.onState({ type: 'roblox:gift', user, giftName, count, total: diamonds * count });
  }

  handleLike(user, count) {
    if (!this.running || !this.registered.has(user.uniqueId)) return;
    this.likeBuffer.set(user.uniqueId, (this.likeBuffer.get(user.uniqueId) || 0) + count);
  }

  flushLikes() {
    for (const [tiktokId, count] of this.likeBuffer) this.push({ type: 'like', tiktokId, count: Math.min(count, 15) });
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
