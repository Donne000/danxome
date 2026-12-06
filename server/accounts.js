// Comptes joueurs côté serveur : cauris, achats, étoiles et déblocages sont gardés ici (anti-triche).
// Stockage : un fichier JSON hors du dépôt (DATA_DIR), écrit de façon atomique.
const fs = require('fs');
const path = require('path');
const os = require('os');
const crypto = require('crypto');

const DATA_DIR = process.env.DATA_DIR || path.join(os.homedir(), 'danxome-data');
const FILE = path.join(DATA_DIR, 'players.json');
fs.mkdirSync(DATA_DIR, { recursive: true });

let db = { players: {}, tokens: {}, recovery: {}, orders: {} };
try { db = Object.assign(db, JSON.parse(fs.readFileSync(FILE, 'utf8'))); } catch (_) {}
let dirty = false;
function save() { dirty = true; }
function flush() {
  if (!dirty) return; dirty = false;
  const tmp = FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db));
  fs.renameSync(tmp, FILE);
  // sauvegarde quotidienne
  const day = new Date().toISOString().slice(0, 10);
  const bak = path.join(DATA_DIR, `players-${day}.json`);
  if (!fs.existsSync(bak)) fs.copyFileSync(FILE, bak);
}
setInterval(flush, 3000).unref();
process.on('SIGTERM', () => { try { flush(); } catch (_) {} process.exit(0); });
process.on('SIGINT', () => { try { flush(); } catch (_) {} process.exit(0); });

const sha = s => crypto.createHash('sha256').update(String(s)).digest('hex');
const today = () => new Date().toISOString().slice(0, 10);

// ---- catalogue (le serveur fait foi) ----
const BACKS = { 'assets/cards/dos.webp': 0, 'assets/cards/dos_requin.webp': 800, 'assets/cards/dos_lion.webp': 1200 };
const LEVEL_REWARD = [0, 40, 50, 60, 70, 80, 90, 100, 120, 140, 160, 180, 400];
const UNLOCK_PRICE = 300, REFILL_PRICE = 50, START_CAURIS = 600, ROUND_CAP_DAY = 500;

function newPlayer(name, color, phone) {
  const id = 'DX' + crypto.randomBytes(5).toString('hex').toUpperCase();
  const rc = crypto.randomBytes(6).toString('hex').toUpperCase().match(/.{4}/g).join('-');
  const p = {
    id, name, color, phone, created: Date.now(),
    cauris: START_CAURIS, owned: ['assets/cards/dos.webp'], back: 'assets/cards/dos.webp',
    stars: {}, bought: [], passUntil: 0, chestDay: '', roundDay: '', roundToday: 0,
    games: 0, wins: 0, recovery: sha(rc),
  };
  db.players[id] = p; db.recovery[sha(rc)] = id;
  return { p, rc };
}

function issueToken(id) {
  const t = crypto.randomBytes(24).toString('base64url');
  db.tokens[sha(t)] = id; save(); return t;
}

function auth(req) {
  const h = String(req.headers.authorization || '');
  const t = h.startsWith('Bearer ') ? h.slice(7) : '';
  const id = t && db.tokens[sha(t)];
  return id ? db.players[id] : null;
}

function pub(p) {
  return {
    id: p.id, name: p.name, color: p.color, cauris: p.cauris, owned: p.owned, back: p.back,
    stars: p.stars, bought: p.bought, passUntil: p.passUntil, chestReady: p.chestDay !== today(),
    games: p.games, wins: p.wins,
  };
}
const passOn = p => p.passUntil > Date.now();

// ---- actions ----
function act(p, a, d) {
  d = d || {};
  switch (a) {
    case 'name': { const n = String(d.name || '').replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 16); if (n.length < 2) return { error: 'Pseudo trop court' }; p.name = n; break; }
    case 'unlock': {
      const n = parseInt(d.level, 10); if (!(n >= 4 && n <= 12)) return { error: 'Niveau invalide' };
      if (p.bought.includes(n)) break;
      if (p.cauris < UNLOCK_PRICE) return { error: 'Pas assez de cauris' };
      p.cauris -= UNLOCK_PRICE; p.bought.push(n); break;
    }
    case 'refill': { if (p.cauris < REFILL_PRICE) return { error: 'Pas assez de cauris' }; p.cauris -= REFILL_PRICE; break; }
    case 'chest': {
      if (p.chestDay === today()) return { error: 'Coffre déjà ouvert aujourd\'hui' };
      const gain = (40 + crypto.randomInt(61)) * (passOn(p) ? 2 : 1);
      p.chestDay = today(); p.cauris += gain; save(); return { gain };
    }
    case 'level': {
      const n = parseInt(d.level, 10), st = Math.max(0, Math.min(3, parseInt(d.stars, 10) || 0));
      if (!(n >= 1 && n <= 12) || st < 1) return { error: 'Résultat invalide' };
      // un niveau ne peut être gagné que s'il est ouvert
      const open = n <= 3 || passOn(p) || p.bought.includes(n) || (p.stars[n - 1] || 0) > 0;
      if (!open) return { error: 'Niveau verrouillé' };
      const first = !(p.stars[n] > 0);
      if (st > (p.stars[n] || 0)) p.stars[n] = st;
      let reward = 0;
      if (first) { reward = LEVEL_REWARD[n] * (passOn(p) ? 2 : 1); p.cauris += reward; }
      save(); return { first, reward };
    }
    case 'round': {
      if (p.roundDay !== today()) { p.roundDay = today(); p.roundToday = 0; }
      p.games++;
      let gain = 0;
      if (d.won) {
        gain = Math.max(10, Math.min(60, parseInt(d.gain, 10) || 0));
        gain = Math.max(0, Math.min(gain, ROUND_CAP_DAY - p.roundToday));
        p.roundToday += gain; p.cauris += gain;
        if (d.gameOver) p.wins++;
      }
      save(); return { gain };
    }
    case 'back': {
      const price = BACKS[d.asset]; if (price === undefined) return { error: 'Article inconnu' };
      if (!p.owned.includes(d.asset)) {
        if (p.cauris < price) return { error: 'Pas assez de cauris' };
        p.cauris -= price; p.owned.push(d.asset);
      }
      p.back = d.asset; break;
    }
    default: return { error: 'Action inconnue' };
  }
  save(); return {};
}

// livraison d'un achat payé (appelé par pay.js après vérification SasPay)
function grant(p, order) {
  if (db.orders[order]) return false; // déjà livré
  db.orders[order] = p.id;
  switch (order.split('.')[0]) {
    case 'sac300': p.cauris += 500; break;
    case 'sac1000': p.cauris += 2200; break;
    case 'tresor3000': p.cauris += 7000; if (!p.owned.includes('assets/cards/dos_lion.webp')) p.owned.push('assets/cards/dos_lion.webp'); break;
    case 'pass1000': p.passUntil = Math.max(p.passUntil, Date.now()) + 30 * 864e5; break;
    case 'grands1500': for (let n = 4; n <= 8; n++) if (!p.bought.includes(n)) p.bought.push(n); break;
    case 'royaume3000': for (let n = 4; n <= 12; n++) if (!p.bought.includes(n)) p.bought.push(n); break;
  }
  save(); return true;
}

// ---- HTTP ----
const hits = new Map();
function limited(key, max, ms) {
  const now = Date.now(); const a = (hits.get(key) || []).filter(x => now - x < ms);
  if (a.length >= max) { hits.set(key, a); return true; }
  a.push(now); hits.set(key, a); return false;
}
setInterval(() => { const now = Date.now(); for (const [k, a] of hits) if (!a.some(x => now - x < 3600e3)) hits.delete(k); }, 600e3).unref();
const ipOf = req => String(req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').split(',')[0].trim();
function body(req) {
  return new Promise((ok, ko) => {
    let b = ''; req.on('data', c => { b += c; if (b.length > 8000) req.destroy(); });
    req.on('end', () => { try { ok(JSON.parse(b || '{}')); } catch (e) { ko(e); } }); req.on('error', ko);
  });
}
function send(res, code, obj) { res.writeHead(code, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(obj)); }

async function handle(req, res, url) {
  try {
    const ip = ipOf(req);
    if (limited('api:' + ip, 3000, 3600e3)) return send(res, 429, { error: 'Trop de requêtes' });
    const route = url.pathname;
    if (route === '/api/register' && req.method === 'POST') {
      if (limited('reg:' + ip, 60, 3600e3)) return send(res, 429, { error: 'Trop de comptes créés. Réessaie plus tard.' });
      const b = await body(req);
      const name = String(b.name || '').replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 16);
      if (name.length < 2) return send(res, 400, { error: 'Pseudo trop court' });
      const color = Number.isInteger(b.color) ? b.color : 0xFF7A2E1D;
      const phone = String(b.phone || '').replace(/[^\d+ ]/g, '').slice(0, 20);
      const { p, rc } = newPlayer(name, color, phone);
      const token = issueToken(p.id);
      return send(res, 200, { token, recovery: rc, profile: pub(p) });
    }
    if (route === '/api/recover' && req.method === 'POST') {
      if (limited('rec:' + ip, 40, 3600e3)) return send(res, 429, { error: 'Trop d\'essais. Réessaie dans une heure.' });
      const b = await body(req);
      const code = String(b.code || '').toUpperCase().replace(/[^0-9A-F]/g, '').match(/.{1,4}/g);
      const id = code && db.recovery[sha(code.join('-'))];
      if (!id) return send(res, 404, { error: 'Code de récupération inconnu' });
      return send(res, 200, { token: issueToken(id), profile: pub(db.players[id]) });
    }
    const p = auth(req);
    if (!p) return send(res, 401, { error: 'Session expirée' });
    if (route === '/api/me') return send(res, 200, { profile: pub(p) });
    if (route === '/api/act' && req.method === 'POST') {
      if (limited('act:' + p.id, 300, 3600e3)) return send(res, 429, { error: 'Trop d\'actions' });
      const b = await body(req);
      const r = act(p, String(b.a || ''), b.d);
      return send(res, r.error ? 400 : 200, Object.assign(r, { profile: pub(p) }));
    }
    send(res, 404, { error: 'Introuvable' });
  } catch (e) { send(res, 500, { error: 'Erreur serveur' }); }
}

module.exports = { handle, auth, grant, pub };
