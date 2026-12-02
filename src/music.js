// Playlist da live: toca os arquivos da pasta musicas/ em ordem aleatória.
// Presentes podem pular pra próxima música (com intervalo mínimo pra não virar bagunça).
import fs from 'node:fs';
import path from 'node:path';
import { shuffle } from './util.js';

const AUDIO_EXT = new Set(['.mp3', '.ogg', '.m4a', '.wav', '.webm']);

export class MusicPlayer {
  constructor({ dir, onState, cooldownSeconds = 30, minDiamonds = 1 }) {
    this.dir = dir;
    this.onState = onState;
    this.cooldownMs = cooldownSeconds * 1000;
    this.minDiamonds = minDiamonds;
    this.queue = [];
    this.current = null; // { id, file, title, requestedBy }
    this.seq = 0;
    this.volume = 0.6;
    this.paused = false;
    this.lastGiftChange = 0;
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
      cooldownSeconds: this.cooldownMs / 1000,
      minDiamonds: this.minDiamonds,
    };
  }

  emit() {
    this.onState({ type: 'music:state', music: this.publicState() });
  }

  // Avança pra próxima (relê a pasta, então dá pra adicionar música com o programa aberto)
  next(requestedBy = null) {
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
      requestedBy,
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

  // Retorna true se o presente trocou a música
  handleGift(user, diamonds, count) {
    if (diamonds * count < this.minDiamonds) return false;
    if (Date.now() - this.lastGiftChange < this.cooldownMs) return false;
    if (this.listFiles().length < 2) return false;
    this.lastGiftChange = Date.now();
    this.next(user.nickname);
    this.onState({ type: 'music:changed', user, title: this.current.title });
    return true;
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
