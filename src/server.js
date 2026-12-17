// Programa local: conecta na live do TikTok, roda o jogo ativo e manda tudo pro overlay.
// O overlay (http://localhost:3000/overlay.html) é capturado no TikTok LIVE Studio / OBS
// como "Fonte de navegador". Ele mostra sozinho o jogo que estiver ativo no painel.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { TikTokLiveConnection, WebcastEvent, ControlEvent } from 'tiktok-live-connector';
import { GuessFlagGame } from './games/guessFlag.js';
import { RobloxBridgeGame } from './games/robloxBridge.js';
import { QuickMathGame } from './games/quickMath.js';
import { OutfitRaterGame } from './games/outfitRater.js';
import { DemoRobloxApi } from './robloxApi.js';
import { Leaderboard } from './leaderboard.js';
import { MusicPlayer } from './music.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(__dirname, '..', 'public');
const PORT = Number(process.env.PORT) || 3000;
const MUSIC_DIR = path.join(__dirname, '..', 'musicas');
const SOUNDS_DIR = path.join(__dirname, '..', 'sons'); // efeitos (ex.: sons/top1.mp3 no novo TOP 1)

// ---------- Overlay / painel via WebSocket ----------
const clients = new Set();
function broadcast(msg) {
  const data = JSON.stringify(msg);
  for (const ws of clients) if (ws.readyState === 1) ws.send(data);
}

const leaderboard = new Leaderboard(path.join(__dirname, '..', 'data', 'leaderboard.json'));
const status = { tiktok: 'desconectado', username: null, viewers: 0, likes: 0, simulator: false, activeGame: null, games: [], events: 0, lastEventAt: 0, lastError: null, eventTypes: {} };

let roblox = null; // criado mais abaixo, junto dos jogos

// ---------- Música ----------
const music = new MusicPlayer({
  dir: MUSIC_DIR,
  skipVotes: Number(process.env.MUSIC_SKIP_VOTES) || 5,
  requestCost: Number(process.env.MUSIC_REQUEST_COST) || 5, // rosas por pedido de música
  onState: evt => {
    broadcast(evt);
    if (evt.type === 'music:state') roblox?.setMusic(evt.music); // nome da música + votos na placa do Roblox
  },
});

// ---------- O que aparece no overlay (painel -> overlay), salvo em data/overlay.json ----------
const SETTINGS_FILE = path.join(__dirname, '..', 'data', 'overlay.json');
const DEFAULT_SETTINGS = {
  musicMode: 'playlist', // playlist | ambient | off
  ambientFile: null, // música ambiente (null = a 1ª do catálogo)
  showNowPlaying: true, // pílula "tocando agora" no topo (fora do modo Roblox)
  showCatalog: true, // catálogo pequeno no canto
  showToasts: true, // avisos (entrou, presente, acertou...)
  showFollowGoal: false, // barra "META DE SEGUIDORES" (opcional: liga no painel)
  followBase: 0, // seguidores que o perfil já tinha antes da live (a barra soma os novos a esse número)
  followGoalStart: 10, // primeira meta (no total: já tinha + novos)
  followGoalStep: 10, // quanto a meta sobe depois de batida
  showLikeGoal: false, // barra "META DE CURTIDAS" (opcional: liga no painel)
  likeGoalStep: 1000, // meta de curtidas: de quantas em quantas
};
let settings = { ...DEFAULT_SETTINGS };
try { Object.assign(settings, JSON.parse(fs.readFileSync(SETTINGS_FILE, 'utf8'))); } catch { /* primeira vez */ }
function updateSettings(patch = {}) {
  for (const k of Object.keys(DEFAULT_SETTINGS)) if (k in patch) settings[k] = patch[k];
  settings.followBase = clampInt(settings.followBase, 0, 100_000_000, 0);
  settings.followGoalStart = clampInt(settings.followGoalStart, 1, 100_000_000, 10);
  settings.followGoalStep = clampInt(settings.followGoalStep, 1, 100000, 10);
  settings.likeGoalStep = clampInt(settings.likeGoalStep, 10, 10_000_000, 1000);
  try {
    fs.mkdirSync(path.dirname(SETTINGS_FILE), { recursive: true });
    fs.writeFileSync(SETTINGS_FILE, JSON.stringify(settings, null, 2));
  } catch (e) { console.error('não salvei as opções do overlay:', e.message); }
  if ('musicMode' in patch || 'ambientFile' in patch) music.setMode(settings.musicMode, settings.ambientFile);
  // mudou a base ou a meta inicial: recalcula a meta (sem festa por meta que "já estava batida")
  if ('followGoalStart' in patch || 'followBase' in patch) followGoal = settings.followGoalStart;
  // ligou a meta com gente que já seguiu: começa da próxima meta, sem festa atrasada
  if (['followGoalStart', 'followBase', 'showFollowGoal'].some(k => k in patch)) while (followGoal <= followTotal()) followGoal += settings.followGoalStep;
  broadcast({ type: 'overlay:settings', settings });
  emitFollowGoal();
  if ('likeGoalStep' in patch || 'showLikeGoal' in patch) { likeGoal = 0; checkLikeGoal(); }
}
function clampInt(v, min, max, def) {
  const n = Math.round(Number(v));
  return Number.isFinite(n) ? Math.min(max, Math.max(min, n)) : def;
}

// ---------- Meta de seguidores ----------
// Cada follow novo (1 por pessoa por sessão) enche a barra. Bateu: festa no overlay e no Roblox, e a meta sobe.
// A contagem é "seguidores que já tinha" (digitado no painel) + quem seguiu nesta live.
const followers = new Set();
let followGoal = 0;
const followTotal = () => settings.followBase + followers.size;
function followGoalState() {
  return { type: 'followgoal:state', count: followTotal(), live: followers.size, base: settings.followBase, goal: followGoal };
}
function emitFollowGoal() { broadcast(followGoalState()); }
function onFollow(user) {
  if (followers.has(user.uniqueId)) return; // o TikTok às vezes manda o mesmo follow duas vezes
  followers.add(user.uniqueId);
  roblox.markFollower(user); // seguiu: prioridade na vaga da pista
  console.log(`[seguiu] ${user.uniqueId}`);
  broadcast({ type: 'follow', user, count: followTotal(), goal: followGoal });
  if (settings.showFollowGoal && followTotal() >= followGoal) {
    const reached = followGoal;
    while (followGoal <= followTotal()) followGoal += settings.followGoalStep;
    broadcast({ type: 'followgoal:reached', goal: reached, next: followGoal });
    if (game?.id === 'roblox') roblox.party(`🎉 META DE ${reached} SEGUIDORES BATIDA!`);
  }
  emitFollowGoal();
}
// ---------- Meta de curtidas ----------
// Usa o total de curtidas da live (o mesmo do painel). A meta é o próximo múltiplo do passo.
let likeGoal = 0;
function likeGoalState() {
  return { type: 'likegoal:state', total: status.likes, goal: likeGoal, step: settings.likeGoalStep };
}
let lastLikeBroadcast = 0;
function checkLikeGoal() {
  const step = settings.likeGoalStep;
  const nextGoal = (Math.floor(status.likes / step) + 1) * step;
  if (!likeGoal) likeGoal = nextGoal; // primeira vez: sem festa pelo que já tinha
  if (status.likes >= likeGoal) {
    const reached = likeGoal;
    likeGoal = nextGoal;
    if (settings.showLikeGoal) {
      broadcast({ type: 'likegoal:reached', goal: reached, next: likeGoal });
      if (game?.id === 'roblox') roblox.party(`🎉 META DE ${reached} CURTIDAS BATIDA!`);
    }
  }
  // no máximo 4 atualizações por segundo (curtida chega em rajada)
  if (Date.now() - lastLikeBroadcast > 250) {
    lastLikeBroadcast = Date.now();
    broadcast(likeGoalState());
  }
}

function resetFollowGoal() {
  followers.clear();
  followGoal = settings.followGoalStart;
  while (followGoal <= followTotal()) followGoal += settings.followGoalStep;
  emitFollowGoal();
}
followGoal = settings.followGoalStart;
while (followGoal <= followTotal()) followGoal += settings.followGoalStep;
music.mode = settings.musicMode;
music.ambientFile = settings.ambientFile;

// ---------- Jogos ----------
const games = {};
function register(game) {
  games[game.id] = game;
  status.games.push({ id: game.id, title: game.title });
}

register(new GuessFlagGame({
  roundSeconds: Number(process.env.ROUND_SECONDS) || 25,
  onState: evt => {
    broadcast(evt);
    if (evt.type === 'round:end') broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
  },
}));

register(new QuickMathGame({
  roundSeconds: Number(process.env.MATH_SECONDS) || 15,
  onState: evt => {
    broadcast(evt);
    if (evt.type === 'math:end') broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
  },
}));

// Chave que o jogo do Roblox manda. Fixa e simples ("tiktok", a mesma que já vem nos scripts).
// Studio no mesmo PC (localhost) nem precisa dela: a chave só importa se usar túnel público,
// e aí dá pra trocar com ROBLOX_KEY=outra.
function loadRobloxKey() {
  return process.env.ROBLOX_KEY || 'tiktok';
}
const isLocal = req => ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress);
let lastKeyWarn = 0;
const robloxKey = loadRobloxKey();
roblox = new RobloxBridgeGame({ onState: broadcast, key: robloxKey });
register(roblox);
status.robloxKey = robloxKey;
// Avaliador de outfit: usa a mesma KEY e a mesma URL do Studio (outro place, outro script)
const outfit = new OutfitRaterGame({
  onState: broadcast, key: robloxKey,
  api: process.env.OUTFIT_DEMO === '1' ? new DemoRobloxApi() : undefined,
});
register(outfit);

let game = null;
function switchGame(id) {
  if (!games[id] || game?.id === id) return;
  game?.stop();
  game = games[id];
  game.start();
  setStatus({ activeGame: id });
  for (const msg of game.snapshot?.() ?? []) broadcast(msg);
}

// ---------- Eventos da live (reais ou simulados caem aqui) ----------
function onChat(user, comment) {
  broadcast({ type: 'chat', user, comment });
  music.handleChat(user, comment); // !pular
  const points = game?.handleChat({ ...user, comment }) || 0;
  if (points > 0) {
    leaderboard.add(user, points);
    broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
  }
}

function onGift(user, giftName, diamonds, count, giftId = null) {
  broadcast({ type: 'gift', user, giftName, count, diamonds, giftId });
  music.handleGift(user, giftName, count); // rosa = crédito de pedido de música
  if (game?.handleGift) return game.handleGift(user, giftName, diamonds, count, giftId);
  // Jogos sem regra própria de presente: 1 diamante = 1 ponto no ranking
  const bonus = Math.max(1, diamonds * count);
  leaderboard.add(user, bonus);
  broadcast({ type: 'gift:bonus', user, giftName, count, bonus });
  broadcast({ type: 'leaderboard', top: leaderboard.top(5) });
}

function onLike(user, count) {
  game?.handleLike?.(user, count);
  checkLikeGoal();
}

// A lib do TikTok mudou os nomes dos campos na versão 2.6 (protocolo "v3").
// Estas funções aceitam os dois formatos, pra funcionar com qualquer versão.
// d = a mensagem inteira (o TikTok diz se a pessoa já segue o perfil, em lugares diferentes por versão)
function toUser(u = {}, d = {}) {
  const uniqueId = u.uniqueId || u.displayId || u.username || u.id || 'anon';
  return {
    uniqueId,
    nickname: u.nickname || uniqueId,
    avatar: u.profilePicture?.url?.[0] || u.profilePicture?.urls?.[0] || u.avatarThumb?.urlList?.[0] || null,
    isFollower: d.userIdentity?.isFollowerOfAnchor === true || Number(u.followInfo?.followStatus) >= 1 || Number(u.followRole) >= 1,
  };
}
const chatText = d => d.comment ?? d.content ?? '';
const num = (...vals) => {
  for (const v of vals) if (v !== undefined && v !== null && v !== '' && !Number.isNaN(Number(v))) return Number(v);
  return undefined;
};
function giftInfo(d) {
  return {
    name: d.giftDetails?.giftName || d.gift?.name || d.extendedGiftInfo?.name || 'Presente',
    diamonds: num(d.giftDetails?.diamondCount, d.gift?.diamondCount, d.extendedGiftInfo?.diamond_count) || 1,
    type: num(d.giftDetails?.giftType, d.gift?.type),
    id: d.giftId ?? d.gift?.id ?? null,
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
    // (a lib 2.6 chama de apiKey; versões antigas, de signApiKey)
    ...(process.env.EULER_API_KEY ? { apiKey: process.env.EULER_API_KEY, signApiKey: process.env.EULER_API_KEY } : {}),
  });
  setStatus({ events: 0, lastEventAt: 0, lastError: null, eventTypes: {} });

  // Diagnóstico: conta tudo que chega do TikTok (aparece no painel e na janela preta)
  let eventsSinceBroadcast = 0;
  connection.on(ControlEvent.DECODED_DATA, (type, event) => {
    // nome curto do tipo: "WebcastChatMessage" -> "Chat"
    const name = String(type).replace(/^Webcast/, '').replace(/Message$/, '');
    status.eventTypes[name] = (status.eventTypes[name] || 0) + 1;
    if (status.events < 80) console.log(`[evento] ${name}`);
    if (/chat|comment|barrage/i.test(name)) {
      console.log(`[evento] conteúdo de ${name}:`, event?.comment ?? event?.content ?? '', '| user:', event?.user?.uniqueId ?? event?.user?.displayId ?? '?');
    }
    status.events++;
    status.lastEventAt = Date.now();
    if (++eventsSinceBroadcast >= 10 || status.events <= 3) {
      eventsSinceBroadcast = 0;
      setStatus({});
    }
  });
  connection.on(ControlEvent.WEBSOCKET_CONNECTED, () => console.log('[tiktok] websocket conectado'));
  connection.on(ControlEvent.ERROR, err => {
    const msg = err?.info || err?.message || String(err);
    console.error('[tiktok] erro:', msg, err?.exception?.message || '');
    setStatus({ lastError: msg });
  });

  connection.on(WebcastEvent.CHAT, d => {
    const user = toUser(d.user, d);
    const text = chatText(d);
    console.log(`[chat] ${user.uniqueId}: ${text}`);
    onChat(user, text);
  });
  connection.on(WebcastEvent.GIFT, d => {
    const g = giftInfo(d);
    // Presentes em sequência (tipo 1) só contam quando a sequência termina
    if (g.type === 1 && !d.repeatEnd) return;
    console.log(`[presente] ${toUser(d.user).uniqueId}: ${d.repeatCount || 1}x ${g.name} (${g.diamonds} moedas, ID ${g.id})`);
    onGift(toUser(d.user, d), g.name, g.diamonds, d.repeatCount || 1, g.id);
  });
  connection.on(WebcastEvent.LIKE, d => {
    setStatus({ likes: num(d.totalLikeCount, d.total) ?? status.likes });
    onLike(toUser(d.user, d), num(d.likeCount, d.count) || 1);
  });
  connection.on(WebcastEvent.ROOM_USER, d => setStatus({ viewers: num(d.viewerCount, d.total) ?? status.viewers }));
  connection.on(WebcastEvent.FOLLOW, d => onFollow(toUser(d.user)));
  connection.on(WebcastEvent.DISCONNECTED, () => scheduleReconnect(username));
  connection.on(WebcastEvent.STREAM_END, () => {
    setStatus({ tiktok: 'live encerrada' });
    scheduleReconnect(username, 60_000);
  });

  try {
    const state = await connection.connect();
    setStatus({ tiktok: 'conectado' });
    console.log(`[tiktok] conectado na sala ${state.roomId} de @${username}`);
    // conectou mas nada chega? avisa em vez de fingir que está tudo bem
    setTimeout(() => {
      if (connection && status.tiktok === 'conectado' && status.events === 0) {
        console.warn('[tiktok] conectado, mas nenhum evento chegou em 30s');
        setStatus({ tiktok: 'conectado, mas SEM EVENTOS (veja a janela preta)' });
      }
    }, 30_000);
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
const FAKE_NAMES = ['joao_gamer', 'mari.silva', 'pedrinho', 'ana_br', 'lucas777', 'bia.top', 'rafa_pro', 'carol.xd',
  'gabi_lindinha', 'thiago.ofc', 'duda_x', 'felipe99', 'lari.br', 'enzo_zika', 'valentina', 'murilo.gg',
  'isa_dancer', 'kaique', 'sofia.s2', 'bruno_rj', 'nina.ok', 'vitor_sp'];
const FAKE_WRONG = ['brasil', 'argentina', 'franca', 'japao', 'eua', 'kkkkk', 'oi', 'italia', 'canada', 'mexico'];
const FAKE_DANCE_CHAT = ['oi', 'bora dançar', '1', '2', '3', 'kkkkk', 'que dança é essa', 'eu tô aí!', 'salve'];
const SIM_ROBLOX_NAMES = ['Roblox', 'builderman', 'Shedletsky', 'Stickmasterluke', 'Telamon', 'Merely', 'Builderman'];
const simRoblox = new Set();
let simTimer = null;
const pick = arr => arr[Math.floor(Math.random() * arr.length)];

function simTick() {
  const name = pick(FAKE_NAMES);
  const user = { uniqueId: name, nickname: name, avatar: null };
  const r = Math.random();
  if (r < 0.06) {
    // maioria rosas, de vez em quando presente maior
    const [giftName, diamonds] = pick([['Rose', 1], ['Rose', 1], ['Rose', 1], ['Donut', 30], ['Presente de teste (99)', 99]]);
    return onGift(user, giftName, diamonds, 1);
  }
  if (r < 0.08) return onFollow(user);
  if (r < 0.2) {
    const n = 1 + Math.floor(Math.random() * 15);
    status.likes += n; // simulador: soma no total da live, como o TikTok faz
    return onLike(user, n);
  }
  if (game?.id === 'guess-flag') {
    const correct = game.round && Math.random() < 0.25 ? game.round.name : null;
    return onChat(user, correct || pick(FAKE_WRONG));
  }
  if (game?.id === 'quick-math') {
    const right = game.round && Math.random() < 0.3 ? String(game.round.answer) : null;
    return onChat(user, right || String(Math.floor(Math.random() * 100)));
  }
  if (game?.id === 'outfit') {
    if (!simRoblox.has(name) && Math.random() < 0.25) {
      simRoblox.add(name);
      return onChat(user, `!rbx ${pick(SIM_ROBLOX_NAMES)}`);
    }
    return onChat(user, pick(FAKE_DANCE_CHAT));
  }
  if (game?.id === 'roblox') {
    // contas públicas conhecidas do Roblox, pra testar com avatares que existem de verdade
    if (!simRoblox.has(name) && Math.random() < 0.5) {
      simRoblox.add(name);
      return onChat(user, `!rbx ${pick(SIM_ROBLOX_NAMES)}`);
    }
  }
  onChat(user, pick(FAKE_DANCE_CHAT));
}

function startSimulator() {
  stopSimulator();
  simRoblox.clear();
  simTimer = setInterval(simTick, 700);
  setStatus({ simulator: true });
}

function stopSimulator() {
  clearInterval(simTimer);
  simTimer = null;
  setStatus({ simulator: false });
}

// ---------- Comandos vindos do painel ----------
const TEST_USER = { uniqueId: 'voce', nickname: 'Você (teste)', avatar: null };
function handleCommand(cmd) {
  switch (cmd.action) {
    case 'connect': return cmd.username && connectTikTok(String(cmd.username).replace(/^@/, '').trim());
    case 'disconnect': return disconnectTikTok();
    case 'game:switch': return switchGame(cmd.id);
    case 'game:start': return game?.start();
    case 'game:stop': return game?.stop();
    case 'game:skip': return game?.skip ? game.skip() : game?.round && game.endRound();
    case 'sim:start': return startSimulator();
    case 'sim:stop': return stopSimulator();
    case 'sim:chat': return onChat(TEST_USER, String(cmd.text || ''));
    case 'sim:like': status.likes += 10; return onLike(TEST_USER, 10);
    case 'sim:gift': return onGift(TEST_USER, cmd.giftName || 'Rose', Number(cmd.diamonds) || 1, 1);
    case 'music:next': return music.next();
    case 'sound:test': return broadcast({ type: 'sound:test' });
    case 'music:ended': return music.ended(cmd.id);
    case 'music:volume': return music.setVolume(cmd.volume);
    case 'music:pause': return music.setPaused(cmd.paused);
    case 'music:skipvotes': return music.setSkipVotes(cmd.value);
    case 'music:requestcost': return music.setRequestCost(cmd.value);
    case 'music:showcatalog': return music.showCatalog(true);
    case 'overlay:settings': return updateSettings(cmd.settings);
    case 'followgoal:reset': return resetFollowGoal();
    case 'sim:follow': {
      const n = `seguidor_${Math.floor(Math.random() * 100000)}`;
      return onFollow({ uniqueId: n, nickname: n, avatar: null });
    }
    case 'leaderboard:reset':
      leaderboard.reset();
      roblox.resetRanking();
      outfit.resetRanking();
      return broadcast({ type: 'leaderboard', top: [] });
  }
}

// ---------- HTTP estático ----------
const MIME = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.woff2': 'font/woff2', '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg', '.m4a': 'audio/mp4', '.wav': 'audio/wav', '.webm': 'audio/webm',
};
function sendJson(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json' }).end(JSON.stringify(obj));
}

// API usada pelo script do Roblox
function handleRobloxApi(req, res, url) {
  if (!isLocal(req) && url.searchParams.get('key') !== robloxKey) {
    if (Date.now() - lastKeyWarn > 10_000) {
      lastKeyWarn = Date.now();
      console.log(`[roblox] pedido recusado: KEY errada (veio "${url.searchParams.get('key')}", o certo é "${robloxKey}")`);
    }
    return sendJson(res, 403, { error: 'chave inválida' });
  }
  if (url.pathname === '/roblox/events' && req.method === 'GET') {
    // cada script do Studio diz qual modo ele é (?mode=outfit); o da pista não manda nada
    const mode = url.searchParams.get('mode') || 'roblox';
    const target = games[mode];
    if (!target || game?.id !== mode) return sendJson(res, 200, { boot: target?.boot ?? roblox.boot, last: target?.seq ?? 0, events: [], inactive: true });
    return sendJson(res, 200, target.poll(Number(url.searchParams.get('since')) || 0, Number(url.searchParams.get('dancers'))));
  }
  if (url.pathname === '/roblox/feedback' && req.method === 'POST') {
    let body = '';
    req.on('data', c => { body += c; if (body.length > 10_000) req.destroy(); });
    req.on('end', () => {
      try {
        const fb = JSON.parse(body);
        (games[url.searchParams.get('mode') || fb.mode || 'roblox'] ?? roblox).feedback(fb);
      } catch { /* ignora */ }
      sendJson(res, 200, { ok: true });
    });
    return;
  }
  sendJson(res, 404, { error: 'não encontrado' });
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname.startsWith('/roblox/')) return handleRobloxApi(req, res, url);
  const urlPath = decodeURIComponent(url.pathname);
  const audioRoot = urlPath.startsWith('/musicas/') ? MUSIC_DIR : urlPath.startsWith('/sons/') ? SOUNDS_DIR : null;
  const isMusic = audioRoot !== null;
  const root = audioRoot ?? PUBLIC_DIR;
  const rel = isMusic ? urlPath.split('/').slice(2).join('/') : urlPath === '/' ? 'painel.html' : urlPath;
  const file = path.join(root, rel);
  if (!file.startsWith(root + path.sep)) return res.writeHead(403).end();
  const type = MIME[path.extname(file).toLowerCase()] || 'application/octet-stream';
  if (isMusic) return streamFile(req, res, file, type);
  fs.readFile(file, (err, buf) => {
    if (err) return res.writeHead(404).end('não encontrado');
    res.writeHead(200, { 'Content-Type': type }).end(buf);
  });
});

// Áudio com suporte a Range (o navegador precisa disso pra tocar/pular direito)
function streamFile(req, res, file, type) {
  fs.stat(file, (err, st) => {
    if (err || !st.isFile()) return res.writeHead(404).end();
    const m = /bytes=(\d*)-(\d*)/.exec(req.headers.range || '');
    if (!m) {
      res.writeHead(200, { 'Content-Type': type, 'Content-Length': st.size, 'Accept-Ranges': 'bytes' });
      return fs.createReadStream(file).pipe(res);
    }
    const start = m[1] ? Number(m[1]) : 0;
    const end = m[2] ? Math.min(Number(m[2]), st.size - 1) : st.size - 1;
    if (start > end || start >= st.size) return res.writeHead(416, { 'Content-Range': `bytes */${st.size}` }).end();
    res.writeHead(206, {
      'Content-Type': type, 'Accept-Ranges': 'bytes',
      'Content-Range': `bytes ${start}-${end}/${st.size}`, 'Content-Length': end - start + 1,
    });
    fs.createReadStream(file, { start, end }).pipe(res);
  });
}

const wss = new WebSocketServer({ server });
wss.on('connection', ws => {
  clients.add(ws);
  ws.send(JSON.stringify({ type: 'status', status }));
  ws.send(JSON.stringify({ type: 'overlay:settings', settings }));
  ws.send(JSON.stringify(followGoalState()));
  ws.send(JSON.stringify(likeGoalState()));
  ws.send(JSON.stringify({ type: 'leaderboard', top: leaderboard.top(5) }));
  ws.send(JSON.stringify({ type: 'music:state', music: music.publicState() }));
  for (const msg of game?.snapshot?.() ?? []) ws.send(JSON.stringify(msg));
  ws.on('message', raw => {
    try { handleCommand(JSON.parse(raw)); } catch (e) { console.error('comando inválido', e.message); }
  });
  ws.on('close', () => clients.delete(ws));
});

server.listen(PORT, () => {
  console.log(`\n  Versão:  2026-12-18d (KEY fixa: tiktok)`);
  console.log(`  Painel:  http://localhost:${PORT}`);
  console.log(`  Overlay: http://localhost:${PORT}/overlay.html  (use como fonte de navegador 1080x1920)\n`);
  if (process.env.TIKTOK_USERNAME) connectTikTok(process.env.TIKTOK_USERNAME);
  // modo automático: o jogo escolhido já começa rodando
  music.start();
  roblox.setMusic(music.publicState());
  if (process.env.AUTOSTART !== '0') switchGame(games[process.env.GAME] ? process.env.GAME : 'roblox');
});
