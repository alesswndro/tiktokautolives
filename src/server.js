// Programa local: conecta na live do TikTok, roda o jogo e manda tudo pro overlay.
// O overlay (http://localhost:3000/overlay.html) é capturado no TikTok LIVE Studio / OBS
// como "Browser Source" / "Fonte de navegador".
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { TikTokLiveConnection, WebcastEvent } from 'tiktok-live-connector';
import { GuessFlagGame } from './games/guessFlag.js';
import { Leaderboard } from './leaderboard.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(__dirname, '..', 'public');
const PORT = Number(process.env.PORT) || 3000;

// ---------- Overlay / painel via WebSocket ----------
const clients = new Set();
function broadcast(msg) {
  const data = JSON.stringify(msg);
  for (const ws of clients) if (ws.readyState === 1) ws.send(data);
}

const leaderboard = new Leaderboard(path.join(__dirname, '..', 'data', 'leaderboard.json'));
const status = { tiktok: 'desconectado', username: null, viewers: 0, likes: 0 };

const game = new GuessFlagGame({
  roundSeconds: Number(process.env.ROUND_SECONDS) || 25,
  onState: evt => {
    broadcast(evt);
    if (evt.type === 'round:end') broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
  },
});

// ---------- Eventos da live (reais ou simulados caem aqui) ----------
function onChat(user, comment) {
  broadcast({ type: 'chat', user, comment });
  const points = game.handleChat({ ...user, comment });
  if (points > 0) {
    leaderboard.add(user, points);
    broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
  }
}

function onGift(user, giftName, diamonds, count) {
  // Presente = pontos extras no placar (1 diamante = 1 ponto) + destaque na tela
  const bonus = Math.max(1, diamonds * count);
  leaderboard.add(user, bonus);
  broadcast({ type: 'gift', user, giftName, count, bonus });
  broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
}

function toUser(u = {}) {
  return {
    uniqueId: u.uniqueId || 'anon',
    nickname: u.nickname || u.uniqueId || 'anon',
    avatar: u.profilePicture?.url?.[0] || u.profilePicture?.urls?.[0] || null,
  };
}

// ---------- Conexão com o TikTok (com reconexão automática) ----------
let connection = null;
let reconnectTimer = null;
let wantConnected = false;

function setStatus(patch) {
  Object.assign(status, patch);
  broadcast({ type: 'status', status });
}

async function connectTikTok(username) {
  await disconnectTikTok();
  wantConnected = true;
  setStatus({ username, tiktok: 'conectando' });

  connection = new TikTokLiveConnection(username, {
    // EULER_API_KEY é opcional; sem ela o serviço de assinatura tem limite baixo de requisições
    ...(process.env.EULER_API_KEY ? { signApiKey: process.env.EULER_API_KEY } : {}),
  });

  connection.on(WebcastEvent.CHAT, d => onChat(toUser(d.user), d.comment || ''));
  connection.on(WebcastEvent.GIFT, d => {
    // Presentes em sequência (giftType 1) só contam quando a sequência termina
    if (d.giftDetails?.giftType === 1 && !d.repeatEnd) return;
    onGift(toUser(d.user), d.giftDetails?.giftName || 'Presente', d.giftDetails?.diamondCount || 1, d.repeatCount || 1);
  });
  connection.on(WebcastEvent.LIKE, d => setStatus({ likes: d.totalLikeCount ?? status.likes }));
  connection.on(WebcastEvent.ROOM_USER, d => setStatus({ viewers: d.viewerCount ?? status.viewers }));
  connection.on(WebcastEvent.FOLLOW, d => broadcast({ type: 'follow', user: toUser(d.user) }));
  connection.on(WebcastEvent.DISCONNECTED, () => scheduleReconnect(username));
  connection.on(WebcastEvent.STREAM_END, () => {
    setStatus({ tiktok: 'live encerrada' });
    scheduleReconnect(username, 60_000);
  });

  try {
    const state = await connection.connect();
    setStatus({ tiktok: 'conectado' });
    console.log(`[tiktok] conectado na sala ${state.roomId} de @${username}`);
  } catch (err) {
    console.error('[tiktok] falha ao conectar:', err?.message || err);
    setStatus({ tiktok: `erro: ${err?.message || 'falha'}` });
    scheduleReconnect(username, 30_000);
  }
}

function scheduleReconnect(username, delay = 10_000) {
  if (!wantConnected) return;
  clearTimeout(reconnectTimer);
  setStatus({ tiktok: `reconectando em ${Math.round(delay / 1000)}s` });
  reconnectTimer = setTimeout(() => wantConnected && connectTikTok(username), delay);
}

async function disconnectTikTok() {
  wantConnected = false;
  clearTimeout(reconnectTimer);
  if (connection) {
    connection.removeAllListeners?.();
    try { await connection.disconnect(); } catch { /* ignora */ }
    connection = null;
  }
  setStatus({ tiktok: 'desconectado' });
}

// ---------- Simulador (testa sem estar ao vivo) ----------
const FAKE_NAMES = ['joao_gamer', 'mari.silva', 'pedrinho', 'ana_br', 'lucas777', 'bia.top', 'rafa_pro', 'carol.xd'];
const FAKE_WRONG = ['brasil', 'argentina', 'franca', 'japao', 'eua', 'kkkkk', 'oi', 'italia', 'canada', 'mexico'];
let simTimer = null;

function startSimulator() {
  stopSimulator();
  simTimer = setInterval(() => {
    const name = FAKE_NAMES[Math.floor(Math.random() * FAKE_NAMES.length)];
    const user = { uniqueId: name, nickname: name, avatar: null };
    if (Math.random() < 0.05) return onGift(user, 'Rosa', 1, 1 + Math.floor(Math.random() * 5));
    // ~25% de chance de mandar a resposta certa
    const correct = game.round && Math.random() < 0.25 ? game.round.name : null;
    onChat(user, correct || FAKE_WRONG[Math.floor(Math.random() * FAKE_WRONG.length)]);
  }, 900);
  setStatus({ simulator: true });
}

function stopSimulator() {
  clearInterval(simTimer);
  simTimer = null;
  setStatus({ simulator: false });
}

// ---------- Comandos vindos do painel ----------
function handleCommand(cmd) {
  switch (cmd.action) {
    case 'connect': return cmd.username && connectTikTok(String(cmd.username).replace(/^@/, '').trim());
    case 'disconnect': return disconnectTikTok();
    case 'game:start': return game.start();
    case 'game:stop': return game.stop();
    case 'game:skip': return game.round && game.endRound();
    case 'sim:start': return startSimulator();
    case 'sim:stop': return stopSimulator();
    case 'sim:chat': return onChat({ uniqueId: 'voce', nickname: 'Você (teste)', avatar: null }, String(cmd.text || ''));
    case 'leaderboard:reset':
      leaderboard.reset();
      return broadcast({ type: 'leaderboard', top: [] });
  }
}

// ---------- HTTP estático ----------
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml' };
const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const file = path.join(PUBLIC_DIR, urlPath === '/' ? 'painel.html' : urlPath);
  if (!file.startsWith(PUBLIC_DIR)) return res.writeHead(403).end();
  fs.readFile(file, (err, buf) => {
    if (err) return res.writeHead(404).end('não encontrado');
    res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream' }).end(buf);
  });
});

const wss = new WebSocketServer({ server });
wss.on('connection', ws => {
  clients.add(ws);
  ws.send(JSON.stringify({ type: 'status', status }));
  ws.send(JSON.stringify({ type: 'leaderboard', top: leaderboard.top(5) }));
  if (game.round) ws.send(JSON.stringify({ type: 'round:update', round: game.publicRound() }));
  ws.on('message', raw => {
    try { handleCommand(JSON.parse(raw)); } catch (e) { console.error('comando inválido', e.message); }
  });
  ws.on('close', () => clients.delete(ws));
});

server.listen(PORT, () => {
  console.log(`\n  Painel:  http://localhost:${PORT}`);
  console.log(`  Overlay: http://localhost:${PORT}/overlay.html  (use como fonte de navegador 1080x1920)\n`);
  if (process.env.TIKTOK_USERNAME) connectTikTok(process.env.TIKTOK_USERNAME);
  if (process.env.AUTOSTART !== '0') game.start(); // modo automático: o jogo roda sozinho em loop
});
