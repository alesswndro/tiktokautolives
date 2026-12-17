// Jogo "Conta Rápida": aparece uma conta, o chat manda o resultado.
// Rodadas curtas; os 3 primeiros a acertar pontuam (10, 6, 4) e a rodada acaba.
// A dificuldade sobe aos poucos e volta ao começo a cada 30 rodadas.

const rand = (a, b) => a + Math.floor(Math.random() * (b - a + 1));

// nível 0: + e − pequenos · nível 1: tabuada · nível 2: maiores e divisão · nível 3: duas operações
function makeQuestion(level) {
  const kind = level === 0 ? rand(0, 1) : level === 1 ? rand(0, 2) : level === 2 ? rand(0, 3) : rand(0, 4);
  let text, answer;
  switch (kind) {
    case 0: { // soma
      const max = [20, 50, 99, 150][level];
      const a = rand(2, max), b = rand(2, max);
      text = `${a} + ${b}`; answer = a + b; break;
    }
    case 1: { // subtração sem resultado negativo
      const max = [20, 50, 99, 150][level];
      const a = rand(5, max), b = rand(1, a);
      text = `${a} − ${b}`; answer = a - b; break;
    }
    case 2: { // tabuada
      const a = rand(2, level >= 2 ? 12 : 9), b = rand(2, level >= 2 ? 12 : 9);
      text = `${a} × ${b}`; answer = a * b; break;
    }
    case 3: { // divisão exata
      const b = rand(2, 9), q = rand(2, 12);
      text = `${b * q} ÷ ${b}`; answer = q; break;
    }
    default: { // duas operações
      const a = rand(2, 9), b = rand(2, 9), c = rand(1, 20);
      if (Math.random() < 0.5) { text = `${a} × ${b} + ${c}`; answer = a * b + c; }
      else { text = `${a} × ${b} − ${Math.min(c, a * b)}`; answer = a * b - Math.min(c, a * b); }
    }
  }
  return { text, answer };
}

// "56", "= 56", "56!", "é 56" -> 56. Qualquer outra coisa -> null
function parseAnswer(comment) {
  const m = /^\s*(?:[=é:]\s*)?(-?\d{1,6})\s*[!.]*\s*$/i.exec(String(comment));
  return m ? Number(m[1]) : null;
}

export class QuickMathGame {
  constructor({ roundSeconds = 15, pauseSeconds = 4, winnersPerRound = 3, onState }) {
    this.id = 'quick-math';
    this.title = 'Conta Rápida';
    this.roundSeconds = roundSeconds;
    this.pauseSeconds = pauseSeconds;
    this.winnersPerRound = winnersPerRound;
    this.onState = onState;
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
    this.timers.forEach(t => clearTimeout(t));
    this.timers = [];
  }

  level() {
    return Math.min(3, Math.floor(((this.roundNumber - 1) % 30) / 8));
  }

  nextRound() {
    if (!this.running) return;
    this.clearTimers();
    this.roundNumber++;
    const q = makeQuestion(this.level());
    this.round = { ...q, endsAt: Date.now() + this.roundSeconds * 1000, winners: [] };
    this.emitRound();
    this.timers.push(setTimeout(() => this.endRound(), this.roundSeconds * 1000));
  }

  publicRound() {
    const r = this.round;
    if (!r) return null;
    return {
      number: this.roundNumber,
      level: this.level(),
      question: r.text,
      endsAt: r.endsAt,
      totalSeconds: this.roundSeconds,
      winners: r.winners,
    };
  }

  snapshot() {
    return this.round ? [{ type: 'math:round', round: this.publicRound() }] : [];
  }

  emitRound() {
    this.onState({ type: 'math:round', round: this.publicRound() });
  }

  endRound() {
    const r = this.round;
    if (!r) return;
    this.clearTimers();
    this.onState({ type: 'math:end', question: r.text, answer: r.answer, winners: r.winners });
    this.round = null;
    this.timers.push(setTimeout(() => this.nextRound(), this.pauseSeconds * 1000));
  }

  // Retorna os pontos ganhos (0 se errou)
  handleChat({ uniqueId, nickname, avatar, comment }) {
    const r = this.round;
    if (!r || !this.running) return 0;
    if (r.winners.length >= this.winnersPerRound) return 0;
    if (r.winners.some(w => w.uniqueId === uniqueId)) return 0;
    if (parseAnswer(comment) !== r.answer) return 0;

    const position = r.winners.length;
    const points = [10, 6, 4][position] ?? 2;
    r.winners.push({ uniqueId, nickname, avatar, points });
    this.onState({ type: 'math:correct', user: { uniqueId, nickname, avatar }, points, position: position + 1 });
    if (r.winners.length >= this.winnersPerRound) {
      this.clearTimers();
      this.timers.push(setTimeout(() => this.endRound(), 1200));
    }
    return points;
  }
}

export { makeQuestion, parseAnswer };
