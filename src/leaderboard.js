import fs from 'node:fs';
import path from 'node:path';

// Placar persistido em JSON simples. Para algo sério, troque por SQLite/Postgres.
export class Leaderboard {
  constructor(file) {
    this.file = file;
    this.scores = new Map(); // uniqueId -> { uniqueId, nickname, avatar, points }
    this.load();
    this.saveTimer = null;
  }

  load() {
    try {
      const data = JSON.parse(fs.readFileSync(this.file, 'utf8'));
      for (const s of data) this.scores.set(s.uniqueId, s);
    } catch {
      /* arquivo ainda não existe */
    }
  }

  scheduleSave() {
    clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout(() => {
      fs.mkdirSync(path.dirname(this.file), { recursive: true });
      fs.writeFileSync(this.file, JSON.stringify([...this.scores.values()], null, 2));
    }, 1000);
  }

  add({ uniqueId, nickname, avatar }, points) {
    const cur = this.scores.get(uniqueId) ?? { uniqueId, nickname, avatar, points: 0 };
    cur.points += points;
    cur.nickname = nickname || cur.nickname;
    cur.avatar = avatar || cur.avatar;
    this.scores.set(uniqueId, cur);
    this.scheduleSave();
  }

  top(n = 5) {
    return [...this.scores.values()].sort((a, b) => b.points - a.points).slice(0, n);
  }

  reset() {
    this.scores.clear();
    this.scheduleSave();
  }
}
