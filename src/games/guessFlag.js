// Jogo "Adivinhe a Bandeira": mostra uma bandeira, o chat digita o país.
// Primeiro a acertar leva mais pontos; quem acerta depois ainda leva um pouco.

const COUNTRIES = [
  ['br', 'Brasil', ['brazil']],
  ['ar', 'Argentina', []],
  ['pt', 'Portugal', []],
  ['us', 'Estados Unidos', ['eua', 'usa', 'america', 'estados unidos da america']],
  ['ca', 'Canadá', ['canada']],
  ['mx', 'México', ['mexico']],
  ['jp', 'Japão', ['japao', 'japan']],
  ['cn', 'China', []],
  ['kr', 'Coreia do Sul', ['coreia', 'korea', 'south korea']],
  ['in', 'Índia', ['india']],
  ['de', 'Alemanha', ['germany']],
  ['fr', 'França', ['franca', 'france']],
  ['it', 'Itália', ['italia', 'italy']],
  ['es', 'Espanha', ['spain']],
  ['gb', 'Reino Unido', ['inglaterra', 'uk', 'england', 'gra bretanha']],
  ['ie', 'Irlanda', ['ireland']],
  ['nl', 'Holanda', ['paises baixos', 'netherlands']],
  ['be', 'Bélgica', ['belgica', 'belgium']],
  ['ch', 'Suíça', ['suica', 'switzerland']],
  ['se', 'Suécia', ['suecia', 'sweden']],
  ['no', 'Noruega', ['norway']],
  ['fi', 'Finlândia', ['finlandia', 'finland']],
  ['dk', 'Dinamarca', ['denmark']],
  ['pl', 'Polônia', ['polonia', 'poland']],
  ['ua', 'Ucrânia', ['ucrania', 'ukraine']],
  ['ru', 'Rússia', ['russia']],
  ['gr', 'Grécia', ['grecia', 'greece']],
  ['tr', 'Turquia', ['turkey']],
  ['eg', 'Egito', ['egypt']],
  ['za', 'África do Sul', ['africa do sul', 'south africa']],
  ['ng', 'Nigéria', ['nigeria']],
  ['ma', 'Marrocos', ['morocco']],
  ['sa', 'Arábia Saudita', ['arabia saudita', 'saudi arabia']],
  ['il', 'Israel', []],
  ['au', 'Austrália', ['australia']],
  ['nz', 'Nova Zelândia', ['nova zelandia', 'new zealand']],
  ['cl', 'Chile', []],
  ['co', 'Colômbia', ['colombia']],
  ['pe', 'Peru', []],
  ['uy', 'Uruguai', ['uruguay']],
  ['py', 'Paraguai', ['paraguay']],
  ['bo', 'Bolívia', ['bolivia']],
  ['ve', 'Venezuela', []],
  ['ec', 'Equador', ['ecuador']],
  ['cu', 'Cuba', []],
  ['jm', 'Jamaica', []],
  ['ao', 'Angola', []],
  ['mz', 'Moçambique', ['mocambique', 'mozambique']],
  ['cv', 'Cabo Verde', ['cape verde']],
  ['th', 'Tailândia', ['tailandia', 'thailand']],
  ['vn', 'Vietnã', ['vietna', 'vietnam']],
  ['id', 'Indonésia', ['indonesia']],
  ['ph', 'Filipinas', ['philippines']],
  ['pk', 'Paquistão', ['paquistao', 'pakistan']],
  ['ir', 'Irã', ['ira', 'iran']],
  ['hr', 'Croácia', ['croacia', 'croatia']],
  ['rs', 'Sérvia', ['servia', 'serbia']],
  ['cz', 'República Tcheca', ['republica tcheca', 'tchequia', 'czechia']],
  ['at', 'Áustria', ['austria']],
  ['hu', 'Hungria', ['hungary']],
];

export function normalize(text) {
  return String(text)
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function shuffle(arr) {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

// Dica: revela letras aos poucos ("B _ _ s _ l")
function buildHint(name, revealRatio) {
  const letters = [...name].map((c, i) => ({ c, i })).filter(x => /\p{L}/u.test(x.c));
  const toReveal = Math.floor(letters.length * revealRatio);
  const revealed = new Set(letters.slice(0, 1).map(x => x.i)); // sempre mostra a 1ª letra
  // ordem determinística por nome, pra dica não "pular" entre atualizações
  const order = letters.slice(1).sort((a, b) => ((a.i * 7919) % 13) - ((b.i * 7919) % 13));
  for (const x of order.slice(0, Math.max(0, toReveal - 1))) revealed.add(x.i);
  return [...name].map((c, i) => (/\p{L}/u.test(c) ? (revealed.has(i) ? c : '_') : c)).join(' ');
}

export class GuessFlagGame {
  constructor({ roundSeconds = 25, pauseSeconds = 6, onState }) {
    this.id = 'guess-flag';
    this.title = 'Adivinhe a Bandeira';
    this.instructions = 'Digite o nome do país no chat!';
    this.roundSeconds = roundSeconds;
    this.pauseSeconds = pauseSeconds;
    this.onState = onState; // callback(evento) -> manda pro overlay
    this.deck = [];
    this.round = null;
    this.timers = [];
    this.running = false;
    this.roundNumber = 0;
  }

  start() {
    if (this.running) return;
    this.running = true;
    this.nextRound();
  }

  stop() {
    this.running = false;
    this.clearTimers();
    this.round = null;
    this.onState({ type: 'game:stopped' });
  }

  clearTimers() {
    this.timers.forEach(t => clearTimeout(t) || clearInterval(t));
    this.timers = [];
  }

  nextRound() {
    if (!this.running) return;
    this.clearTimers();
    if (this.deck.length === 0) this.deck = shuffle(COUNTRIES);
    const [code, name, aliases] = this.deck.pop();
    this.roundNumber++;
    this.round = {
      code,
      name,
      answers: new Set([normalize(name), ...aliases.map(normalize)]),
      endsAt: Date.now() + this.roundSeconds * 1000,
      winners: [], // { uniqueId, nickname, avatar, points }
    };
    this.emitRound();

    // a dica vai revelando letras com o tempo
    const tick = setInterval(() => this.emitRound(), 1000);
    const end = setTimeout(() => this.endRound(), this.roundSeconds * 1000);
    this.timers.push(tick, end);
  }

  publicRound() {
    const r = this.round;
    if (!r) return null;
    const elapsed = 1 - Math.max(0, r.endsAt - Date.now()) / (this.roundSeconds * 1000);
    const revealRatio = elapsed < 0.4 ? 0 : elapsed < 0.7 ? 0.3 : 0.55;
    return {
      number: this.roundNumber,
      flagUrl: `/flags/${r.code}.svg`,
      hint: buildHint(r.name, revealRatio),
      endsAt: r.endsAt,
      totalSeconds: this.roundSeconds,
      winners: r.winners,
    };
  }

  emitRound() {
    this.onState({ type: 'round:update', round: this.publicRound() });
  }

  endRound() {
    const r = this.round;
    this.clearTimers();
    this.onState({
      type: 'round:end',
      answer: r.name,
      flagUrl: `/flags/${r.code}.svg`,
      winners: r.winners,
    });
    this.round = null;
    this.timers.push(setTimeout(() => this.nextRound(), this.pauseSeconds * 1000));
  }

  // Retorna os pontos ganhos (0 se errou)
  handleChat({ uniqueId, nickname, avatar, comment }) {
    const r = this.round;
    if (!r || !this.running) return 0;
    if (r.winners.some(w => w.uniqueId === uniqueId)) return 0;
    if (!r.answers.has(normalize(comment))) return 0;

    const position = r.winners.length;
    const points = [10, 6, 4, 3, 2][position] ?? 1;
    r.winners.push({ uniqueId, nickname, avatar, points });
    this.onState({ type: 'round:correct', user: { uniqueId, nickname, avatar }, points, position: position + 1 });

    // se 5 pessoas já acertaram, encurta a rodada pra manter o ritmo
    if (r.winners.length === 5) {
      this.clearTimers();
      this.timers.push(setTimeout(() => this.endRound(), 1500));
    }
    return points;
  }
}
