// Playlist da live: toca os arquivos da pasta musicas/ em ordem aleatória.
//
// Catálogo: cada música tem um número. Se o arquivo começa com número ("12 Phonk Pesado.mp3")
// usa esse número; os outros são numerados depois, em ordem alfabética.
//
// Chat:
//   !pular          -> 1 voto pra trocar a música (1 voto por pessoa por música)
//   !musica 12      -> pede a música 12 (custa créditos; cada rosa = 1 crédito)
//   !musicas        -> mostra o catálogo na tela
//
// Modos (painel):
//   playlist -> tudo acima
//   ambient  -> uma música só, em loop, sem comandos nem catálogo
//   off      -> sem música
import fs from 'node:fs';
import path from 'node:path';
import { shuffle, normalize } from './util.js';

const AUDIO_EXT = new Set(['.mp3', '.ogg', '.m4a', '.wav', '.webm']);
const SKIP_CMD = /^\s*!(pular|skip)\s*$/i;
const REQUEST_CMD = /^\s*!m[uú]sica\s+(.+?)\s*$/i;
const CATALOG_CMD = /^\s*!(m[uú]sicas|catalogo|catálogo)\s*$/i;
const NUMBER_PREFIX = /^(\d{1,3})\s*[-._)]*\s*(.*)$/;
// "AI QUE LOUCURA - GORDINHO BOLADO" -> "AI QUE LOUCURA" (o artista atrapalha na tela, que é pequena)
const shortTitle = t => t.split(' - ')[0].trim() || t;

export class MusicPlayer {
  constructor({ dir, onState, skipVotes = 5, requestCost = 5, requestGifts = ['rose', 'rosa'] }) {
    this.dir = dir;
    this.onState = onState;
    this.skipVotes = skipVotes; // votos necessários pra pular
    this.votes = new Set(); // quem já votou na música atual
    this.requestCost = requestCost; // créditos (rosas) por pedido
    this.requestGifts = requestGifts.map(normalize);
    this.credits = new Map(); // uniqueId -> créditos acumulados
    this.requests = []; // [{ file, num, title, by, byId }] pedidos na fila (tocam antes do aleatório)
    this.queue = [];
    this.current = null; // { id, file, url, num, title, requestedBy }
    this.seq = 0;
    this.volume = 0.6;
    this.paused = false;
    this.lastCatalogShow = 0;
    this.mode = 'playlist'; // 'playlist' | 'ambient' | 'off'
    this.ambientFile = null; // arquivo da música ambiente (null = a 1ª do catálogo)
    // mostra o catálogo sozinho de tempos em tempos
    this.catalogTimer = setInterval(() => this.mode === 'playlist' && this.showCatalog(true), 5 * 60_000);
  }

  listFiles() {
    try {
      return fs.readdirSync(this.dir).filter(f => AUDIO_EXT.has(path.extname(f).toLowerCase()));
    } catch {
      return [];
    }
  }

  // [{ num, title, file }] em ordem de número
  catalog() {
    const files = this.listFiles().sort((a, b) => a.localeCompare(b, 'pt-BR', { numeric: true }));
    const used = new Set();
    const items = [];
    const rest = [];
    for (const file of files) {
      const base = path.basename(file, path.extname(file));
      const m = NUMBER_PREFIX.exec(base);
      if (m && m[2] && !used.has(Number(m[1]))) {
        used.add(Number(m[1]));
        items.push({ num: Number(m[1]), title: shortTitle(m[2]), fullTitle: m[2], file });
      } else {
        rest.push({ title: shortTitle(base), fullTitle: base, file });
      }
    }
    let next = 1;
    for (const r of rest) {
      while (used.has(next)) next++;
      used.add(next);
      items.push({ num: next, ...r });
    }
    return items.sort((a, b) => a.num - b.num);
  }

  publicState() {
    return {
      mode: this.mode,
      ambientFile: this.ambientFile,
      current: this.current,
      volume: this.volume,
      paused: this.paused,
      trackCount: this.listFiles().length,
      votes: this.votes.size,
      skipVotes: this.skipVotes,
      requestCost: this.requestCost,
      requests: this.requests.map(({ num, title, by }) => ({ num, title, by })),
      catalog: this.catalog().map(({ num, title, file }) => ({ num, title, file })),
    };
  }

  emit() {
    this.onState({ type: 'music:state', music: this.publicState() });
  }

  play(item, requestedBy = null, loop = false) {
    this.votes.clear();
    this.current = {
      id: ++this.seq,
      file: item.file,
      url: '/musicas/' + encodeURIComponent(item.file),
      num: item.num,
      title: item.title,
      requestedBy,
      loop, // modo ambiente: o overlay repete a faixa sozinho
    };
    this.emit();
  }

  // Avança: primeiro os pedidos, depois o aleatório (relê a pasta, dá pra adicionar música com o programa aberto)
  next() {
    const cat = this.catalog();
    if (this.mode === 'off' || !cat.length) {
      this.votes.clear();
      this.current = null;
      return this.emit();
    }
    if (this.mode === 'ambient') {
      const item = cat.find(c => c.file === this.ambientFile) || cat[0];
      if (this.current?.file === item.file && this.current.loop) return this.emit();
      return this.play(item, null, true);
    }
    while (this.requests.length) {
      const req = this.requests.shift();
      const item = cat.find(c => c.file === req.file);
      if (item) return this.play(item, req.by);
    }
    const files = cat.map(c => c.file);
    this.queue = this.queue.filter(f => files.includes(f));
    if (!this.queue.length) {
      this.queue = shuffle(files);
      // evita repetir a mesma música logo em seguida
      if (this.queue.length > 1 && this.queue[0] === this.current?.file) this.queue.push(this.queue.shift());
    }
    const file = this.queue.shift();
    this.play(cat.find(c => c.file === file));
  }

  start() {
    if (!this.current) this.next();
  }

  // Painel: playlist / ambiente (1 música em loop) / desligada
  setMode(mode, ambientFile) {
    if (!['playlist', 'ambient', 'off'].includes(mode)) return;
    if (ambientFile !== undefined) this.ambientFile = ambientFile || null;
    const changed = mode !== this.mode;
    this.mode = mode;
    if (mode !== 'playlist') this.requests = []; // pedidos só existem na playlist
    if (changed || mode === 'ambient') this.next();
  }

  // Overlay avisa que a faixa acabou. Vários overlays podem avisar: só conta o da faixa atual.
  ended(id) {
    if (this.current && id === this.current.id && !this.current.loop) this.next();
  }

  // Cada rosa = 1 crédito de pedido de música
  handleGift(user, giftName, count) {
    if (this.mode !== 'playlist') return;
    if (!this.requestGifts.includes(normalize(giftName))) return;
    const total = (this.credits.get(user.uniqueId) || 0) + count;
    this.credits.set(user.uniqueId, total);
    // completou um pedido: avisa a pessoa que já pode pedir
    if (total >= this.requestCost && total - count < this.requestCost) {
      this.onState({ type: 'music:canrequest', user: { nickname: user.nickname } });
    }
  }

  showCatalog(auto = false) {
    const cat = this.catalog();
    if (this.mode !== 'playlist' || !cat.length) return;
    if (!auto && Date.now() - this.lastCatalogShow < 20_000) return; // !musicas várias vezes seguidas
    this.lastCatalogShow = Date.now();
    this.onState({
      type: 'music:catalog',
      cost: this.requestCost,
      items: cat.map(({ num, title }) => ({ num, title })),
    });
  }

  // Chamado pra toda mensagem do chat. Retorna true se era um comando de música.
  handleChat(user, comment) {
    if (this.mode !== 'playlist') return false; // ambiente/desligada: comandos de música não fazem nada
    if (CATALOG_CMD.test(comment)) {
      this.showCatalog();
      return true;
    }
    const req = REQUEST_CMD.exec(comment);
    if (req) {
      this.request(user, req[1]);
      return true;
    }
    if (!SKIP_CMD.test(comment)) return false;
    if (!this.current || this.listFiles().length < 2) return true;
    if (this.votes.has(user.uniqueId)) return true; // 1 voto por pessoa por música
    this.votes.add(user.uniqueId);
    if (this.votes.size >= this.skipVotes) {
      const skipped = this.current.title;
      this.next();
      this.onState({ type: 'music:changed', user: { nickname: 'O chat' }, title: this.current.title, skipped });
    } else {
      this.emit();
    }
    return true;
  }

  // !musica 12  (ou parte do nome: !musica phonk pesado)
  request(user, query) {
    const cat = this.catalog();
    const n = Number(query.replace(/^#/, ''));
    const q = normalize(query);
    const item = Number.isInteger(n) && n > 0 ? cat.find(c => c.num === n) : cat.find(c => normalize(c.fullTitle).includes(q));
    const nick = { nickname: user.nickname };
    if (!item) return this.onState({ type: 'music:requesterror', user: nick, reason: `"${query}" não está no catálogo (digite !musicas)` });
    if (this.requests.some(r => r.byId === user.uniqueId)) {
      return this.onState({ type: 'music:requesterror', user: nick, reason: 'você já tem um pedido na fila' });
    }
    const credits = this.credits.get(user.uniqueId) || 0;
    if (credits < this.requestCost) {
      return this.onState({ type: 'music:needcredits', user: nick, missing: this.requestCost - credits, cost: this.requestCost });
    }
    this.credits.set(user.uniqueId, credits - this.requestCost);
    this.requests.push({ file: item.file, num: item.num, title: item.title, by: user.nickname, byId: user.uniqueId });
    // Toca NA HORA, a não ser que a música atual também seja um pedido (aí espera ela acabar,
    // pra ninguém ter o pedido pago cortado por outro)
    const playNow = !this.current?.requestedBy;
    this.onState({ type: 'music:request', user: nick, num: item.num, title: item.title, position: playNow ? 0 : this.requests.length });
    if (playNow) this.next();
    else this.emit();
  }

  setSkipVotes(n) {
    this.skipVotes = Math.max(1, Math.min(50, Math.round(Number(n) || 5)));
    if (this.votes.size >= this.skipVotes && this.current) this.next();
    else this.emit();
  }

  setRequestCost(n) {
    this.requestCost = Math.max(1, Math.min(100, Math.round(Number(n) || 5)));
    this.emit();
  }

  setVolume(v) {
    this.volume = Math.min(1, Math.max(0, Number(v) || 0));
    this.emit();
  }

  setPaused(p) {
    this.paused = !!p;
    this.emit();
  }
}
