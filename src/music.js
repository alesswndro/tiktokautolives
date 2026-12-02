// Playlist da live: toca os arquivos da pasta musicas/ em ordem aleatória.
// O chat pode trocar a música por votação: cada pessoa digita !pular (1 voto por música);
// quando chega no número de votos configurado, pula pra próxima.
import fs from 'node:fs';
import path from 'node:path';
import { shuffle } from './util.js';

const AUDIO_EXT = new Set(['.mp3', '.ogg', '.m4a', '.wav', '.webm']);
const SKIP_CMD = /^\s*!(pular|skip)\s*$/i;

export class MusicPlayer {
  constructor({ dir, onState, skipVotes = 5 }) {
    this.dir = dir;
    this.onState = onState;
    this.skipVotes = skipVotes; // votos necessários pra pular
    this.votes = new Set(); // quem já votou na música atual
    this.queue = [];
    this.current = null; // { id, file, url, title }
    this.seq = 0;
    this.volume = 0.6;
    this.paused = false;
  }

  listFiles() {
    try {
      return fs.readdirSync(this.dir).filter(f => AUDIO_EXT.has(path.extname(f).toLowerCase()));
    } catch {
      return [];
    }
  }

  publicState() {
    return {
      current: this.current,
      volume: this.volume,
      paused: this.paused,
      trackCount: this.listFiles().length,
      votes: this.votes.size,
      skipVotes: this.skipVotes,
    };
  }

  emit() {
    this.onState({ type: 'music:state', music: this.publicState() });
  }

  // Avança pra próxima (relê a pasta, então dá pra adicionar música com o programa aberto)
  next() {
    this.votes.clear();
    const files = this.listFiles();
    if (!files.length) {
      this.current = null;
      return this.emit();
    }
    this.queue = this.queue.filter(f => files.includes(f));
    if (!this.queue.length) {
      this.queue = shuffle(files);
      // evita repetir a mesma música logo em seguida
      if (this.queue.length > 1 && this.queue[0] === this.current?.file) this.queue.push(this.queue.shift());
    }
    const file = this.queue.shift();
    this.current = {
      id: ++this.seq,
      file,
      url: '/musicas/' + encodeURIComponent(file),
      title: path.basename(file, path.extname(file)),
    };
    this.emit();
  }

  start() {
    if (!this.current) this.next();
  }

  // Overlay avisa que a faixa acabou. Vários overlays podem avisar: só conta o da faixa atual.
  ended(id) {
    if (this.current && id === this.current.id) this.next();
  }

  // Chamado pra toda mensagem do chat. Retorna true se era um voto.
  handleChat(user, comment) {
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

  setSkipVotes(n) {
    this.skipVotes = Math.max(1, Math.min(50, Math.round(Number(n) || 5)));
    if (this.votes.size >= this.skipVotes && this.current) this.next();
    else this.emit();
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
