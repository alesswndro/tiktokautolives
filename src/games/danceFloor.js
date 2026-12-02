// Jogo "Pista de Dança": quem comenta entra na pista com o próprio nick.
// - Chat "1", "2" ou "3" troca entre as danças grátis
// - Rosa (presente pequeno) => troca pra próxima dança especial
// - Presente de 10+ diamantes => dança especial + coroa por 60s
// - Presente de 100+ diamantes => vira SUPERSTAR no centro da pista por 30s
// - Curtidas => corações saindo do dançarino
import { normalize } from '../util.js';

export const DANCES = [
  { id: 'balanco', name: 'Balanço', free: true },
  { id: 'pulinho', name: 'Pulinho', free: true },
  { id: 'bracos', name: 'Braços pra Cima', free: true },
  { id: 'giro', name: 'Giro', free: false },
  { id: 'robo', name: 'Robô', free: false },
  { id: 'vaievem', name: 'Vai e Vem', free: false },
  { id: 'polichinelo', name: 'Polichinelo', free: false },
];
const FREE = DANCES.filter(d => d.free);
const SPECIAL = DANCES.filter(d => !d.free);

const CROWN_DIAMONDS = 10;
const SUPERSTAR_DIAMONDS = 100;
const CROWN_MS = 60_000;
const SUPERSTAR_MS = 30_000;

function hashHue(str) {
  let h = 0;
  for (const ch of str) h = (h * 31 + ch.codePointAt(0)) >>> 0;
  return h % 360;
}

// Comandos aceitos no chat pra escolher dança grátis
function parseFreeDance(comment) {
  const c = normalize(comment).replace(/^!/, '');
  const n = Number(c.replace(/^danca /, ''));
  if (n >= 1 && n <= FREE.length) return FREE[n - 1].id;
  return FREE.find(d => normalize(d.name) === c)?.id ?? null;
}

export class DanceFloorGame {
  constructor({ onState, maxDancers = 40, idleMinutes = 5 }) {
    this.id = 'pista-de-danca';
    this.title = 'Pista de Dança';
    this.onState = onState;
    this.maxDancers = maxDancers;
    this.idleMs = idleMinutes * 60_000;
    this.dancers = new Map(); // uniqueId -> dancer
    this.superstar = null; // { uniqueId, until }
    this.superstarQueue = [];
    this.running = false;
    this.ticker = null;
  }

  start() {
    if (this.running) return;
    this.running = true;
    this.ticker = setInterval(() => this.tick(), 1000);
    this.emitState();
  }

  stop() {
    this.running = false;
    clearInterval(this.ticker);
    this.dancers.clear();
    this.superstar = null;
    this.superstarQueue = [];
    this.onState({ type: 'game:stopped' });
  }

  publicDancer(d) {
    const { lastActive, ...pub } = d;
    return pub;
  }

  snapshot() {
    return [{ type: 'dance:state', ...this.publicState() }];
  }

  publicState() {
    return {
      dancers: [...this.dancers.values()].map(d => this.publicDancer(d)),
      superstar: this.superstar,
      dances: DANCES,
      rules: { crownDiamonds: CROWN_DIAMONDS, superstarDiamonds: SUPERSTAR_DIAMONDS },
    };
  }

  emitState() {
    this.onState({ type: 'dance:state', ...this.publicState() });
  }

  // Remove inativos, expira coroas e passa a vez do superstar
  tick() {
    const now = Date.now();
    for (const d of this.dancers.values()) {
      if (d.crownUntil && d.crownUntil < now) {
        d.crownUntil = 0;
        this.onState({ type: 'dancer:update', dancer: this.publicDancer(d) });
      }
      const isStar = this.superstar?.uniqueId === d.uniqueId;
      if (!isStar && !d.crownUntil && now - d.lastActive > this.idleMs) this.remove(d.uniqueId);
    }
    if (this.superstar && this.superstar.until < now) {
      this.superstar = null;
      this.nextSuperstar();
    }
  }

  nextSuperstar() {
    while (!this.superstar && this.superstarQueue.length) {
      const uniqueId = this.superstarQueue.shift();
      if (this.dancers.has(uniqueId)) this.superstar = { uniqueId, until: Date.now() + SUPERSTAR_MS };
    }
    this.onState({ type: 'dance:superstar', superstar: this.superstar });
  }

  remove(uniqueId) {
    if (!this.dancers.delete(uniqueId)) return;
    this.onState({ type: 'dancer:leave', uniqueId });
  }

  // Entra na pista (ou só marca como ativo se já estiver)
  join({ uniqueId, nickname, avatar }) {
    const existing = this.dancers.get(uniqueId);
    if (existing) {
      existing.lastActive = Date.now();
      if (avatar && !existing.avatar) existing.avatar = avatar;
      return existing;
    }
    if (this.dancers.size >= this.maxDancers) this.evictOne();
    const d = {
      uniqueId,
      nickname,
      avatar,
      hue: hashHue(uniqueId),
      dance: FREE[Math.floor(Math.random() * FREE.length)].id,
      x: 0.08 + Math.random() * 0.84,
      y: Math.random(),
      crownUntil: 0,
      specialIndex: 0,
      lastActive: Date.now(),
    };
    this.dancers.set(uniqueId, d);
    this.onState({ type: 'dancer:join', dancer: this.publicDancer(d) });
    return d;
  }

  // Pista cheia: sai quem está parado há mais tempo (quem tem coroa ou é superstar fica)
  evictOne() {
    let oldest = null;
    for (const d of this.dancers.values()) {
      if (d.crownUntil || this.superstar?.uniqueId === d.uniqueId) continue;
      if (!oldest || d.lastActive < oldest.lastActive) oldest = d;
    }
    if (oldest) this.remove(oldest.uniqueId);
  }

  setDance(d, danceId) {
    d.dance = danceId;
    this.onState({ type: 'dancer:update', dancer: this.publicDancer(d) });
  }

  handleChat(user) {
    if (!this.running) return 0;
    const d = this.join(user);
    const dance = parseFreeDance(user.comment);
    if (dance && dance !== d.dance) this.setDance(d, dance);
    return 0;
  }

  handleGift(user, giftName, diamonds, count) {
    if (!this.running) return;
    const d = this.join(user);
    const total = diamonds * count;

    // cada presente avança pra próxima dança especial
    const special = SPECIAL[d.specialIndex % SPECIAL.length];
    d.specialIndex += count;
    d.dance = special.id;

    let effect = 'dance';
    if (total >= CROWN_DIAMONDS) {
      d.crownUntil = Math.max(d.crownUntil, Date.now()) + CROWN_MS;
      effect = 'crown';
    }
    this.onState({ type: 'dancer:update', dancer: this.publicDancer(d) });

    if (total >= SUPERSTAR_DIAMONDS) {
      effect = 'superstar';
      if (this.superstar?.uniqueId === d.uniqueId) this.superstar.until += SUPERSTAR_MS;
      else if (!this.superstarQueue.includes(d.uniqueId)) this.superstarQueue.push(d.uniqueId);
      if (!this.superstar) this.nextSuperstar();
    }
    this.onState({
      type: 'dance:gift',
      user: { uniqueId: d.uniqueId, nickname: d.nickname },
      giftName,
      count,
      effect,
      danceName: special.name,
    });
  }

  handleLike(user, count) {
    if (!this.running || !this.dancers.has(user.uniqueId)) return;
    this.dancers.get(user.uniqueId).lastActive = Date.now();
    this.onState({ type: 'dancer:hearts', uniqueId: user.uniqueId, count: Math.min(count, 10) });
  }
}
