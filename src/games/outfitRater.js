// Modo "Quanto vale seu outfit?": o chat manda o nick do Roblox, o avatar aparece girando
// num pedestal no Studio, as peças aparecem uma a uma com o preço e o total sobe no fim.
//
//   !rbx NickDoRoblox   -> entra na fila (grátis)
//   presente (rosa...)  -> fura a fila (fica atrás só de quem também mandou presente)
//
// O programa calcula os preços (src/robloxApi.js) e o Studio só mostra (roblox/AvaliadorOutfit.server.lua).
import crypto from 'node:crypto';
import { RobloxApi } from '../robloxApi.js';

const ROBLOX_NAME = /^[A-Za-z0-9_]{3,20}$/;
const JOIN_CMD = /^\s*!?(?:rbx|roblox|avaliar)\s+@?(\S+)\s*$/i;
const MAX_ITEMS_SHOWN = 10; // grade da tela: 2 colunas x 5 linhas
const MAX_QUEUE = 40;
const REPEAT_COOLDOWN_MS = 5 * 60_000; // a mesma pessoa só volta pra fila depois disso (presente ignora)
const PRIORITY_MEMORY_MS = 5 * 60_000; // mandou presente antes do nick: vale por esse tempo

// Tempo na tela (precisa bater com o script do Studio)
const T_ENTER = 2.5; // avatar aparecendo
const T_PER_ITEM = 0.7; // cada peça
const T_COUNT = 2.5; // total subindo
const T_HOLD = 6; // nota na tela

export const TIERS = [
  { min: 50000, name: 'LENDÁRIO', icon: '👑', big: true },
  { min: 10000, name: 'MILIONÁRIO', icon: '💎', big: true },
  { min: 2000, name: 'RICO', icon: '💸' },
  { min: 500, name: 'ESTILOSO', icon: '😎' },
  { min: 1, name: 'BÁSICO', icon: '🙂' },
  { min: 0, name: 'DE GRAÇA', icon: '😅' },
];
export const tierOf = total => TIERS.find(t => total >= t.min);

export class OutfitRaterGame {
  constructor({ onState, key, api, log = console.log }) {
    this.id = 'outfit';
    this.title = 'Avaliador de Outfit';
    this.onState = onState;
    this.key = key;
    this.api = api || new RobloxApi({ log });
    this.log = log;
    this.boot = crypto.randomUUID();
    this.events = [];
    this.seq = 0;
    this.lastPoll = 0;
    this.running = false;
    this.queue = []; // { tiktokId, tiktokNick, robloxName, priority, at }
    this.current = null;
    this.timer = null;
    this.lastDone = new Map(); // tiktokId -> quando foi avaliado
    this.priorityUntil = new Map(); // tiktokId -> até quando o presente vale como prioridade
    this.best = new Map(); // tiktokId -> { tiktokNick, robloxName, total } melhor da live
    this.loading = false; // buscando no Roblox o próximo da fila
    this.cycle = 0; // cada avaliação tem um número; resposta atrasada de uma antiga é ignorada
  }

  // ---------- comunicação com o Studio (mesma URL do modo Pista 3D) ----------
  push(evt) {
    this.events.push({ seq: ++this.seq, t: Date.now(), ...evt });
    if (this.events.length > 300) this.events.splice(0, this.events.length - 300);
  }

  poll(since) {
    const wasConnected = this.publicStatus().connected;
    this.lastPoll = Date.now();
    if (!wasConnected) this.onState({ type: 'roblox:status', ...this.publicStatus() });
    if (since === 0) {
      // Studio (re)conectou: manda o estado atual em vez do histórico
      const events = [{ seq: this.seq, type: 'queue', ...this.queueState() }, { seq: this.seq, type: 'ranking', top: this.top3() }];
      if (this.current) events.push({ seq: this.seq, type: 'show', ...this.current.show });
      return { boot: this.boot, last: this.seq, events };
    }
    return { boot: this.boot, last: this.seq, events: this.events.filter(e => e.seq > since) };
  }

  feedback(fb) {
    // o Studio não conseguiu montar o avatar: pula pro próximo
    if (fb.ok === false && this.current && fb.userId === this.current.show.userId) {
      this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: this.current.show.tiktokNick, robloxName: this.current.show.robloxName, reason: fb.reason || 'erro no Studio' });
      this.next();
    }
  }

  publicStatus() {
    return { connected: Date.now() - this.lastPoll < 5000, lastPoll: this.lastPoll, dancers: null, queue: this.queue.length };
  }

  snapshot() {
    return [{ type: 'roblox:status', ...this.publicStatus() }, { type: 'outfit:queue', ...this.queueState() }, { type: 'outfit:ranking', top: this.top3() }];
  }

  // ---------- ciclo do jogo ----------
  start() {
    if (this.running) return;
    this.running = true;
    this.best.clear();
    this.push({ type: 'ranking', top: [] });
    this.next();
  }

  stop() {
    this.running = false;
    clearTimeout(this.timer);
    this.cycle++;
    this.loading = false;
    this.current = null;
    this.push({ type: 'idle' });
    this.onState({ type: 'game:stopped' });
  }

  skip() {
    if (this.current && !this.loading) this.next();
  }

  resetRanking() {
    this.best.clear();
    this.emitRanking();
  }

  queueState() {
    return {
      count: this.queue.length,
      next: this.queue.slice(0, 6).map(q => ({ nick: q.tiktokNick, robloxName: q.robloxName, priority: q.priority })),
    };
  }

  emitQueue() {
    const st = this.queueState();
    this.push({ type: 'queue', ...st });
    this.onState({ type: 'outfit:queue', ...st });
  }

  top3() {
    return [...this.best.values()].sort((a, b) => b.total - a.total).slice(0, 3);
  }

  emitRanking() {
    const top = this.top3();
    this.push({ type: 'ranking', top });
    this.onState({ type: 'outfit:ranking', top });
  }

  // próximo da fila (ou tela de espera se não tiver ninguém)
  async next() {
    clearTimeout(this.timer);
    if (!this.running) return;
    const token = ++this.cycle;
    const job = this.queue.shift();
    if (!job) {
      if (this.current) this.push({ type: 'idle' });
      this.current = null;
      this.emitQueue();
      this.onState({ type: 'outfit:idle' });
      return;
    }
    this.emitQueue();
    this.prefetch();
    let ev;
    this.loading = true;
    try {
      ev = await withTimeout(this.api.evaluate(job.robloxName), 15_000);
    } catch (e) {
      ev = { error: `não consegui buscar no Roblox (${e.message})` };
    } finally {
      if (token === this.cycle) this.loading = false;
    }
    if (!this.running || token !== this.cycle) return;
    if (ev.error) {
      this.log(`[outfit] ${job.robloxName}: ${ev.error}`);
      this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: job.tiktokNick, robloxName: job.robloxName, reason: ev.error });
      this.timer = setTimeout(() => this.next(), 1500);
      return;
    }
    this.lastDone.set(job.tiktokId, Date.now());

    // até 10 peças: as mais caras, mostradas da mais barata pra mais cara (suspense)
    const sorted = [...ev.items].sort((a, b) => b.value - a.value);
    const shown = sorted.slice(0, MAX_ITEMS_SHOWN).sort((a, b) => a.value - b.value);
    const tier = tierOf(ev.total);
    const prevFirst = this.top3()[0]?.tiktokId;
    const prev = this.best.get(job.tiktokId);
    if (!prev || ev.total >= prev.total) {
      this.best.set(job.tiktokId, { tiktokId: job.tiktokId, tiktokNick: job.tiktokNick, robloxName: ev.user.name, total: ev.total });
    }
    const newFirst = this.top3()[0]?.tiktokId === job.tiktokId && prevFirst !== job.tiktokId && ev.total > 0;
    const show = {
      tiktokNick: job.tiktokNick, priority: job.priority,
      robloxName: ev.user.name, displayName: ev.user.displayName, userId: ev.user.id,
      items: shown, extra: Math.max(0, ev.items.length - shown.length), total: ev.total,
      tier: tier.name, tierIcon: tier.icon, big: !!tier.big, newFirst,
      timing: { enter: T_ENTER, perItem: T_PER_ITEM, count: T_COUNT, hold: T_HOLD },
    };
    this.current = { show };
    this.push({ type: 'show', ...show });
    this.onState({ type: 'outfit:show', ...show });
    this.emitRanking();
    const seconds = T_ENTER + shown.length * T_PER_ITEM + T_COUNT + T_HOLD;
    this.timer = setTimeout(() => this.next(), seconds * 1000);
  }

  // busca os próximos da fila antes da vez deles (fica em cache), pra não ter espera na tela
  prefetch() {
    for (const q of this.queue.slice(0, 2)) this.api.evaluate(q.robloxName).catch(() => {});
  }

  enqueue(user, robloxName) {
    const id = user.uniqueId;
    const queued = this.queue.find(q => q.tiktokId === id);
    if (queued) {
      queued.robloxName = robloxName; // mandou outro nick: troca
      return this.emitQueue();
    }
    const priority = (this.priorityUntil.get(id) || 0) > Date.now();
    const last = this.lastDone.get(id);
    if (!priority && last && Date.now() - last < REPEAT_COOLDOWN_MS) {
      const min = Math.ceil((REPEAT_COOLDOWN_MS - (Date.now() - last)) / 60_000);
      return this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: user.nickname, robloxName, reason: `já foi avaliado; volte em ${min} min ou mande uma rosa` });
    }
    if (this.queue.length >= MAX_QUEUE && !priority) {
      return this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: user.nickname, robloxName, reason: 'fila cheia: mande uma rosa pra furar' });
    }
    const job = { tiktokId: id, tiktokNick: user.nickname, robloxName, priority, at: Date.now() };
    if (priority) this.insertPriority(job);
    else this.queue.push(job);
    this.onState({ type: 'outfit:joined', tiktokNick: user.nickname, robloxName, position: this.queue.indexOf(job) + 1, priority });
    this.emitQueue();
    if (!this.current && !this.loading) {
      this.next();
    } else {
      this.prefetch();
    }
  }

  insertPriority(job) {
    let pos = 0;
    while (this.queue[pos]?.priority) pos++;
    this.queue.splice(pos, 0, job);
  }

  handleChat(user) {
    if (!this.running) return 0;
    const m = JOIN_CMD.exec(user.comment);
    if (!m) return 0;
    const robloxName = m[1];
    if (!ROBLOX_NAME.test(robloxName)) {
      this.onState({ type: 'roblox:feedback', ok: false, tiktokNick: user.nickname, robloxName, reason: 'nick inválido' });
      return 0;
    }
    this.enqueue(user, robloxName);
    return 0;
  }

  // Qualquer presente fura a fila
  handleGift(user, giftName) {
    if (!this.running) return;
    const id = user.uniqueId;
    this.priorityUntil.set(id, Date.now() + PRIORITY_MEMORY_MS);
    this.lastDone.delete(id); // presente libera avaliar de novo
    const i = this.queue.findIndex(q => q.tiktokId === id);
    if (i >= 0 && !this.queue[i].priority) {
      const [job] = this.queue.splice(i, 1);
      job.priority = true;
      this.insertPriority(job);
      this.emitQueue();
    }
    this.onState({ type: 'outfit:gift', user, giftName, queued: i >= 0, position: this.queue.findIndex(q => q.tiktokId === id) + 1 });
  }
}

function withTimeout(promise, ms) {
  return Promise.race([promise, new Promise((_, rej) => setTimeout(() => rej(new Error('demorou demais')), ms))]);
}
