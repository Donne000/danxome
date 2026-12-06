// Danxomè — serveur de jeu en ligne (salons, partie rapide, règles officielles côté serveur)
const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
const SUITS = ['cau', 'rec', 'tam', 'cal'];
const SUIT_NAME = { cau: 'Cauris', rec: 'Récade', tam: 'Tambour', cal: 'Calebasse' };
const BOT_NAMES = ['Afi', 'Codjo', 'Sènami', 'Kossi', 'Ayaba', 'Dossou'];

const rooms = new Map(); // code -> room
let quickRoom = null;

function makeCode() {
  const A = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let c;
  do { c = 'DX' + Array.from({ length: 4 }, () => A[Math.floor(Math.random() * A.length)]).join(''); } while (rooms.has(c));
  return c;
}
function deck() {
  const d = []; let id = 0;
  for (const s of SUITS) for (let v = 1; v <= 13; v++) d.push({ id: id++, s, v });
  d.push({ id: id++, s: 'z', v: 0, z: 1 }); d.push({ id: id++, s: 'z', v: 0, z: 2 });
  for (let i = d.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [d[i], d[j]] = [d[j], d[i]]; }
  return d;
}
const pts = c => (c.v === 0 ? 25 : c.v >= 11 ? 15 : c.v);

class Room {
  constructor(code, isPublic) {
    this.code = code; this.isPublic = isPublic;
    this.players = []; // {id,name,ws,bot,hand,score,out,called,color}
    this.started = false; this.hostId = null;
    this.created = Date.now();
    this.g = null; this.timers = [];
    this.spectators = new Set(); // sockets des spectateurs
  }
  get active() { return this.players.map((p, i) => i).filter(i => !this.players[i].out); }
  add(p) { if (this.players.length >= 6 || this.started) return false; this.players.push(p); if (!this.hostId && !p.bot) this.hostId = p.id; return true; }
  send(p, msg) { if (p.ws && p.ws.readyState === 1) p.ws.send(JSON.stringify(msg)); }
  broadcastLobby() {
    for (const p of this.players) this.send(p, { t: 'lobby', code: this.code, public: this.isPublic, host: this.hostId, you: p.id,
      players: this.players.map(q => ({ id: q.id, name: q.name, bot: !!q.bot })) });
  }
  start() {
    if (this.started || this.players.length < 2) return;
    this.started = true; this.round = 0;
    this.newRound();
  }
  newRound() {
    this.round++;
    const g = this.g = { draw: deck(), pile: [], cur: 0, dir: 1, forced: null, free: false, pending: 0, replay: false, hasDrawn: false,
      over: false, gameOver: false, winner: null, msg: '', ev: 'none', tick: (this.g ? this.g.tick : 0) + 1, gain: 0, roundPts: {} };
    for (const p of this.players) { p.hand = []; p.called = false; }
    for (let k = 0; k < 6; k++) for (const i of this.active) this.players[i].hand.push(g.draw.pop());
    for (let guard = 0; guard < 60; guard++) {
      const c = g.draw.pop();
      if (c.v >= 2 && c.v <= 9 && c.v !== 7) { g.pile.push(c); break; }
      g.draw.unshift(c);
    }
    if (!g.pile.length) g.pile.push(g.draw.pop());
    const act = this.active; g.cur = act[(this.round - 1) % act.length];
    g.msg = `${this.players[g.cur].name} commence.`;
    this.sync();
  }
  top() { return this.g.pile[this.g.pile.length - 1]; }
  canPlay(c) {
    const g = this.g;
    if (g.pending > 0) return c.v === 1 || c.v === 11 || c.v === 0;
    if (c.v === 0 || c.v === 12) return true;
    if (g.free) return true;
    if (g.forced) return c.s === g.forced;
    const t = this.top(); return c.s === t.s || c.v === t.v;
  }
  next(from, steps = 1) {
    let i = from; const n = this.players.length;
    for (let s = 0; s < steps; s++) { do { i = (i + this.g.dir + n) % n; } while (this.players[i].out); }
    return i;
  }
  refill() {
    const g = this.g; if (g.draw.length || g.pile.length <= 1) return;
    const t = g.pile.pop(); g.draw = g.pile; g.pile = [t];
    for (let i = g.draw.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [g.draw[i], g.draw[j]] = [g.draw[j], g.draw[i]]; }
  }
  give(p, n) { for (let k = 0; k < n; k++) { this.refill(); if (!this.g.draw.length) break; p.hand.push(this.g.draw.pop()); } if (p.hand.length > 1) p.called = false; }
  advance(steps = 1) { this.g.hasDrawn = false; this.g.replay = false; this.g.cur = this.next(this.g.cur, steps); }
  emit(ev, msg) { this.g.ev = ev; this.g.msg = msg; this.g.tick++; }
  play(pi, cardId, chosen) {
    const g = this.g; if (g.over || g.cur !== pi) return;
    const p = this.players[pi]; const c = p.hand.find(h => h.id === cardId);
    if (!c || !this.canPlay(c)) return;
    p.hand = p.hand.filter(h => h !== c); g.pile.push(c); g.free = false; g.forced = null;
    if (!p.hand.length) return this.endRound(pi);
    if (c.v === 0) { const was = g.pending > 0; g.pending = 0; g.free = true; this.emit('zangbeto', was ? 'Zangbéto ! L\'attaque est annulée.' : 'Zangbéto garde la nuit : tout est permis.'); this.advance(); }
    else if (c.v === 1) { g.pending += 2; this.emit('attack', `La Récolte ! Pioche +${g.pending}`); this.advance(); }
    else if (c.v === 11) { g.pending += 3; this.emit('attack', `Attaque de l'Agojie ! +${g.pending}`); this.advance(); }
    else if (c.v === 7) {
      if (this.active.length === 2) { g.replay = true; g.hasDrawn = false; this.emit('replay', `${p.name} rejoue (Tam-tam).`); }
      else { g.dir = -g.dir; this.emit('reverse', 'Le Tam-tam ! Le sens change.'); this.advance(); }
    }
    else if (c.v === 10) { const sk = this.players[this.next(pi)]; this.emit('skip', `La Pirogue : ${sk.name} passe son tour.`); this.advance(2); }
    else if (c.v === 12) { g.forced = SUITS.includes(chosen) ? chosen : this.bestSuit(p); this.emit('queen', `Reine-mère : enseigne ${SUIT_NAME[g.forced]}.`); this.advance(); }
    else if (c.v === 13) { g.replay = true; g.hasDrawn = false; this.emit('replay', `Le Roi ! ${p.name} rejoue.`); }
    else { this.emit('play', ''); this.advance(); }
    if (p.hand.length === 1 && !p.called) {
      if (p.bot) { if (Math.random() < 0.9) { p.called = true; this.emit('danxome', `${p.name} crie « Danxomè ! »`); } }
      else { const t = setTimeout(() => { if (p.hand.length === 1 && !p.called && !this.g.over) { this.give(p, 2); this.emit('penalty', `${p.name} a oublié de crier Danxomè : +2 cartes !`); this.sync(); } }, 2800); this.timers.push(t); }
    }
    this.sync();
  }
  drawAct(pi) {
    const g = this.g; if (g.over || g.cur !== pi) return; const p = this.players[pi];
    if (g.pending > 0) { const n = g.pending; this.give(p, n); g.pending = 0; this.emit('draw', `${p.name} pioche ${n} cartes.`); this.advance(); return this.sync(); }
    if (g.hasDrawn) return this.pass(pi);
    this.give(p, 1); g.hasDrawn = true; this.emit('draw', `${p.name} pioche.`);
    if (!p.hand.some(c => this.canPlay(c))) this.advance();
    this.sync();
  }
  pass(pi) { const g = this.g; if (g.over || g.cur !== pi || !g.hasDrawn) return; this.emit('none', ''); this.advance(); this.sync(); }
  call(pi) { const p = this.players[pi]; if (p.hand.length <= 2 && !p.called) { p.called = true; this.emit('danxome', `${p.name} crie « Danxomè ! »`); this.sync(); } }
  bestSuit(p) { const c = {}; for (const h of p.hand) if (h.v) c[h.s] = (c[h.s] || 0) + 1; const e = Object.entries(c).sort((a, b) => b[1] - a[1]); return e.length ? e[0][0] : SUITS[Math.floor(Math.random() * 4)]; }
  endRound(w) {
    const g = this.g; g.over = true; g.winner = w; g.roundPts = {}; let gain = 0;
    for (const i of this.active) { const p = this.players[i]; const s = p.hand.reduce((a, c) => a + pts(c), 0); g.roundPts[i] = s; p.score += s; if (i !== w) gain += s; }
    g.gain = gain;
    for (const i of this.active) if (this.players[i].score >= 100) this.players[i].out = true;
    if (this.active.length <= 1 || this.players.every(p => p.bot || p.out)) g.gameOver = true;
    this.emit('win', `${this.players[w].name} gagne la manche.`);
    this.sync();
    if (!g.gameOver) { const t = setTimeout(() => { if (this.g === g) this.newRound(); }, 9000); this.timers.push(t); }
  }
  botTurn() {
    const g = this.g; if (!g || g.over) return; const p = this.players[g.cur]; if (!p.bot) return;
    const legal = p.hand.filter(c => this.canPlay(c));
    if (!legal.length) return this.drawAct(g.cur);
    const nxt = this.players[this.next(g.cur)];
    const score = c => {
      let s = pts(c); if (c.v === 1 || c.v === 11) s += nxt.hand.length <= 2 ? 40 : 12;
      if (c.v === 10) s += nxt.hand.length <= 2 ? 30 : 6; if (c.v === 13) s += legal.length > 1 ? 18 : -5;
      if (c.v === 0) s -= g.pending > 0 ? -50 : 30; s += p.hand.filter(h => h.s === c.s).length * 1.5 + Math.random() * 5; return s;
    };
    const c = legal.reduce((a, b) => (score(a) >= score(b) ? a : b));
    this.play(g.cur, c.id, c.v === 12 ? this.bestSuit({ hand: p.hand.filter(h => h !== c) }) : null);
  }
  sync() {
    const g = this.g; if (!g) return;
    for (let i = 0; i < this.players.length; i++) {
      const me = this.players[i]; if (me.bot) continue;
      this.send(me, { t: 'state', you: i, round: this.round, code: this.code,
        players: this.players.map(p => ({ name: p.name, n: p.hand.length, score: p.score, out: p.out, called: p.called, bot: !!p.bot })),
        hand: me.hand, top: this.top(), under: g.pile.length > 1 ? g.pile[g.pile.length - 2] : null, drawN: g.draw.length,
        cur: g.cur, dir: g.dir, forced: g.forced, free: g.free, pending: g.pending, replay: g.replay, hasDrawn: g.hasDrawn,
        over: g.over, gameOver: g.gameOver, winner: g.winner, msg: g.msg, ev: g.ev, tick: g.tick, gain: g.gain, roundPts: g.roundPts,
        spectators: this.spectators.size,
        playable: me.hand.filter(c => g.cur === i && this.canPlay(c)).map(c => c.id) });
    }
    if (this.spectators.size) {
      // état public (aucune main visible), envoyé avec 3 s de décalage contre la triche
      const pub = JSON.stringify({ t: 'state', you: -1, spectator: true, round: this.round, code: this.code,
        players: this.players.map(p => ({ name: p.name, n: p.hand.length, score: p.score, out: p.out, called: p.called, bot: !!p.bot })),
        hand: [], top: this.top(), under: g.pile.length > 1 ? g.pile[g.pile.length - 2] : null, drawN: g.draw.length,
        cur: g.cur, dir: g.dir, forced: g.forced, free: g.free, pending: g.pending, replay: g.replay, hasDrawn: g.hasDrawn,
        over: g.over, gameOver: g.gameOver, winner: g.winner, msg: g.msg, ev: g.ev, tick: g.tick, gain: g.gain, roundPts: g.roundPts,
        spectators: this.spectators.size, playable: [] });
      const t = setTimeout(() => { for (const w of this.spectators) { try { if (w.readyState === 1) w.send(pub); } catch (_) {} } }, 3000);
      this.timers.push(t);
    }
    const cp = this.players[g.cur];
    if (!g.over && cp && cp.bot && !this.botTimer) { this.botTimer = setTimeout(() => { this.botTimer = null; this.botTurn(); }, (+process.env.BOT_DELAY || 900) + Math.random() * 700); this.timers.push(this.botTimer); }
  }
  leave(p, drop = false) {
    if (!this.started) {
      this.players = this.players.filter(q => q !== p);
      if (this.hostId === p.id) { const h = this.players.find(q => !q.bot); this.hostId = h ? h.id : null; }
      if (!this.players.some(q => !q.bot)) return this.close();
      return this.broadcastLobby();
    }
    if (drop) {
      // connexion perdue (WhatsApp, appel, écran éteint…) : on garde sa place 2 minutes, une IA joue à sa place
      p.bot = true; p.away = true; p.ws = null;
      clearTimeout(p.awayTimer);
      p.awayTimer = setTimeout(() => {
        if (!p.away) return;
        p.away = false; p.name = p.name + ' (IA)';
        if (!this.players.some(q => !q.bot || q.away)) return this.close();
        this.sync();
      }, 120000);
      this.timers.push(p.awayTimer);
      this.sync();
      return;
    }
    // départ volontaire : un bot remplace le joueur
    p.bot = true; p.away = false; p.ws = null; p.name = p.name + ' (IA)';
    if (!this.players.some(q => !q.bot || q.away)) return this.close();
    this.sync();
  }
  resume(p, ws) {
    clearTimeout(p.awayTimer);
    p.away = false; p.bot = false; p.ws = ws;
    this.sync();
  }
  close() {
    for (const w of this.spectators) { try { w.send(JSON.stringify({ t: 'ended', msg: 'La partie est terminée.' })); } catch (_) {} }
    this.spectators.clear();
    this.timers.forEach(clearTimeout); rooms.delete(this.code); if (quickRoom === this) quickRoom = null; }
}

let nextId = 1;
const pay = require('./pay');
const web = require('./web');
const server = http.createServer((req, res) => {
  if (req.url === '/jouer' || req.url.startsWith('/jouer/') || req.url.startsWith('/jouer?')) return web.serve(req, res);
  if (req.url.startsWith('/api/')) return require('./accounts').handle(req, res, new URL(req.url, 'http://x'));
  if (req.method === 'POST' && req.url.startsWith('/pay/init')) return pay.init(req, res);
  if (req.url.startsWith('/pay/check')) return pay.check(req, res, new URL(req.url, 'http://x'));
  if (req.url.startsWith('/merci')) {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end('<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><body style="background:#120C08;color:#F4EAD6;font-family:sans-serif;text-align:center;padding:60px 20px"><h1 style="color:#E2B04A">Merci !</h1><p>Ton paiement est en cours de validation.<br>Retourne dans Danxomè : tes achats arrivent automatiquement.</p><p><a href="danxome://boutique" style="color:#E2B04A;font-weight:bold">Revenir au jeu</a></p></body>');
  }
  if (req.url.startsWith('/confidentialite') || req.url.startsWith('/privacy')) {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(`<!doctype html><html lang=fr><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Danxomè — Politique de confidentialité</title>
<style>body{max-width:760px;margin:auto;padding:28px 20px;font-family:system-ui,sans-serif;line-height:1.6;color:#2a1a10;background:#fbf6ee}h1{color:#7A2E1D}h2{color:#7A2E1D;margin-top:28px;font-size:19px}</style>
<h1>Politique de confidentialité — Danxomè</h1>
<p>Dernière mise à jour : 5 décembre 2026. Éditeur : <b>DDSTORE</b> (Dieudonné ZANNOU), Bénin. Contact : dieudonnezannou05@gmail.com · WhatsApp +229 01 67 34 30 57.</p>
<h2>1. Données collectées</h2>
<ul><li><b>Profil de jeu</b> : pseudo, couleur d'avatar, numéro WhatsApp facultatif.</li>
<li><b>Progression</b> : cauris, étoiles, niveaux débloqués, achats, nombre de parties.</li>
<li><b>Achats</b> (version téléchargée hors Play Store) : numéro Mobile Money et opérateur, transmis à notre prestataire de paiement SasPay pour réaliser le paiement. Nous ne voyons ni ne stockons votre code secret.</li>
<li><b>Données techniques</b> : adresse IP, utilisée uniquement pour la sécurité (limitation des abus) et non conservée durablement.</li></ul>
<h2>2. Utilisation</h2>
<p>Ces données servent uniquement à faire fonctionner le jeu : sauvegarder votre progression, jouer en ligne, livrer vos achats et protéger le jeu contre la triche et les abus. Aucune publicité ciblée, aucune revente de données.</p>
<h2>3. Partage</h2>
<p>Les données ne sont partagées qu'avec nos prestataires techniques : l'hébergeur alwaysdata (France) et, pour les paiements Mobile Money, SasPay. Votre pseudo est visible par les autres joueurs des parties en ligne.</p>
<h2>4. Conservation et suppression</h2>
<p>Votre compte est conservé tant que vous jouez. Vous pouvez demander la suppression de votre compte et de toutes vos données à tout moment en écrivant à dieudonnezannou05@gmail.com avec votre identifiant de joueur (visible dans Profil &amp; boutique). La suppression est faite sous 30 jours.</p>
<h2>5. Sécurité</h2>
<p>Les échanges sont chiffrés (HTTPS). Les accès au serveur sont protégés.</p>
<h2>6. Enfants</h2>
<p>Le jeu ne demande aucune donnée sensible et ne cible pas spécifiquement les enfants de moins de 13 ans.</p>
<h2>7. Contact</h2>
<p>Pour toute question : dieudonnezannou05@gmail.com.</p></html>`);
  }
  if (req.url.startsWith('/telecharger')) {
    const all = req.url.includes('all');
    const url = 'https://github.com/Donne000/danxome/releases/latest/download/Danxome.apk';
    fetch(url).then(r => {
      if (!r.ok || !r.body) { res.writeHead(502); return res.end('Téléchargement indisponible, réessaie.'); }
      const h = { 'Content-Type': 'application/vnd.android.package-archive', 'Content-Disposition': 'attachment; filename="Danxome.apk"' };
      const len = r.headers.get('content-length'); if (len) h['Content-Length'] = len;
      res.writeHead(200, h);
      require('stream').Readable.fromWeb(r.body).pipe(res);
    }).catch(() => { res.writeHead(502); res.end('Téléchargement indisponible, réessaie.'); });
    return;
  }
  if (req.url.startsWith('/j/')) {
    const watch = req.url.includes('watch');
    const code = req.url.slice(3).split('?')[0].toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 10);
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(`<!doctype html><html lang=fr><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Danxomè · Salon ${code}</title>
<style>body{margin:0;background:radial-gradient(circle at 50% 0,#3A140C,#120C08 70%);color:#F4EAD6;font-family:system-ui,sans-serif;text-align:center;padding:48px 22px;min-height:100vh;box-sizing:border-box}
h1{color:#E2B04A;letter-spacing:8px;font-family:Georgia,serif;margin:0 0 6px}.sub{color:#E2B04A;font-size:12px;letter-spacing:4px}
.code{font-size:44px;letter-spacing:8px;font-weight:800;margin:26px 0 8px;color:#fff}.btn{display:block;max-width:340px;margin:14px auto;padding:17px;border-radius:40px;text-decoration:none;font-weight:800;font-size:17px}
.gold{background:linear-gradient(#F2C863,#B8862F);color:#2A1606;box-shadow:0 8px 30px #E2B04A55}.ghost{border:1.5px solid #E2B04A88;color:#F4EAD6}p{color:#cdbfa6;line-height:1.5}</style>
<body><h1>DANXOMÈ</h1><div class=sub>LE JEU DE CARTES DU BÉNIN</div>
<p style="margin-top:34px">${watch ? 'Tu es invité à regarder en direct la partie' : 'Tu es invité à jouer dans le salon'}</p><div class=code>${code}</div>
<a class="btn gold" href="danxome://${watch ? 'w' : 'j'}/${code}">${watch ? '👁 Regarder la partie' : '▶ Rejoindre la partie'}</a>
<a class="btn ghost" href="/jouer/?${watch ? 'w' : 'j'}=${code}">🌐 ${watch ? 'Regarder' : 'Jouer'} dans le navigateur (iPhone)</a>
<p>Tu n'as pas encore le jeu sur Android ?</p>
<a class="btn ghost" href="/telecharger">⬇ Télécharger Danxomè</a>
<p style="font-size:13px">Après l'installation, reviens sur ce lien et touche « Rejoindre la partie »,<br>ou ouvre l'app → <b>Amis</b> → <b>Rejoindre</b> → code <b>${code}</b>.</p></body></html>`);
  }
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ ok: true, game: 'Danxomè', rooms: rooms.size }));
});
const wss = new WebSocketServer({ server, maxPayload: 4096 });
// ---- anti-abus ----
const ipConns = new Map();
const clientIp = req => String(req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').split(',')[0].trim();
const MAX_CONN_PER_IP = 10;

wss.on('connection', (ws, req) => {
  const ip = clientIp(req);
  const nConn = (ipConns.get(ip) || 0) + 1;
  if (nConn > MAX_CONN_PER_IP) { ws.close(1008, 'trop de connexions'); return; }
  ipConns.set(ip, nConn);
  let tokens = 40, last = Date.now(), badJoins = 0, joinBlockUntil = 0, lastCreate = 0, watching = null;
  let me = { id: nextId++, name: 'Joueur', ws, bot: false, hand: [], score: 0, out: false, called: false, rt: require('crypto').randomBytes(12).toString('hex') };
  const seat = () => { if (room) ws.send(JSON.stringify({ t: 'seat', code: room.code, rt: me.rt })); };
  let room = null;
  const idx = () => (room ? room.players.indexOf(me) : -1);
  ws.on('message', raw => {
    // limite de débit : 40 messages en rafale, 8 par seconde ensuite
    const now = Date.now(); tokens = Math.min(40, tokens + (now - last) / 125); last = now;
    if (tokens < 1) { if (tokens < -40) ws.close(1008, 'trop de messages'); tokens -= 1; return; }
    tokens -= 1;
    let m; try { m = JSON.parse(raw); } catch { return; }
    if (!m || typeof m !== 'object') return;
    if (m.name) me.name = String(m.name).replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 16) || 'Joueur';
    switch (m.t) {
      case 'create': {
        if (now - lastCreate < 3000) break; lastCreate = now;
        if (room) room.leave(me);
        room = new Room(makeCode(), false); rooms.set(room.code, room); room.add(me); seat(); room.broadcastLobby(); break;
      }
      case 'join': {
        if (now < joinBlockUntil) { ws.send(JSON.stringify({ t: 'error', msg: 'Trop d\'essais. Réessaie dans une minute.' })); break; }
        const r = rooms.get(String(m.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 10));
        if (!r || r.started || r.players.length >= 6) {
          if (++badJoins >= 8) { joinBlockUntil = now + 60000; badJoins = 0; }
          ws.send(JSON.stringify({ t: 'error', msg: 'Salon introuvable, complet ou déjà commencé.' })); break;
        }
        if (room) room.leave(me);
        room = r; r.add(me); seat(); r.broadcastLobby(); break;
      }
      case 'quick': {
        if (room) room.leave(me);
        if (!quickRoom || quickRoom.started || quickRoom.players.length >= 4) {
          quickRoom = new Room(makeCode(), true); rooms.set(quickRoom.code, quickRoom);
          const qr = quickRoom;
          setTimeout(() => { // complète avec des IA si personne n'arrive
            if (qr.started || !rooms.has(qr.code)) return;
            let k = 0; while (qr.players.length < 3) qr.add({ id: nextId++, name: BOT_NAMES[k++ % 6], bot: true, hand: [], score: 0, out: false, called: false });
            if (quickRoom === qr) quickRoom = null; qr.start();
          }, 15000);
        }
        room = quickRoom; room.add(me); seat(); room.broadcastLobby();
        if (room.players.length >= 4) { if (quickRoom === room) quickRoom = null; room.start(); }
        break;
      }
      case 'bot': {
        if (room && !room.started && room.hostId === me.id) {
          const used = room.players.map(p => p.name);
          const n = BOT_NAMES.find(b => !used.includes(b)) || 'IA';
          room.add({ id: nextId++, name: n, bot: true, hand: [], score: 0, out: false, called: false }); room.broadcastLobby();
        }
        break;
      }
      case 'start': if (room && room.hostId === me.id) room.start(); break;
      case 'play': if (room && room.g) room.play(idx(), m.id, m.suit); break;
      case 'draw': if (room && room.g) room.drawAct(idx()); break;
      case 'pass': if (room && room.g) room.pass(idx()); break;
      case 'call': if (room && room.g) room.call(idx()); break;
      case 'chat': if (room) for (const p of room.players) room.send(p, { t: 'chat', from: me.name, text: String(m.text || '').replace(/[\u0000-\u001f<>]/g, '').slice(0, 40) }); break;
      case 'leave': if (room) { room.leave(me); room = null; } break;
      case 'ping': ws.send('{"t":"pong"}'); break;
      case 'resume': {
        const r = rooms.get(String(m.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 10));
        const p = r && r.players.find(q => q.rt && q.rt === String(m.rt || '') && (q.away || !q.ws || q.ws.readyState !== 1));
        if (!p) { ws.send(JSON.stringify({ t: 'resume_failed', msg: 'La partie est terminée ou ta place a été reprise.' })); break; }
        if (room && room !== r) room.leave(me);
        if (p.ws && p.ws !== ws) { try { p.ws.close(); } catch (_) {} }
        me = p; room = r; seat(); r.resume(p, ws);
        break;
      }
      case 'live': {
        const list = [...rooms.values()].filter(r => r.started && r.isPublic && r.g && !r.g.gameOver).slice(0, 20)
          .map(r => ({ code: r.code, players: r.players.map(p => p.name), round: r.round || 1, spectators: r.spectators.size }));
        ws.send(JSON.stringify({ t: 'live', rooms: list })); break;
      }
      case 'watch': {
        const r = rooms.get(String(m.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 10));
        if (!r) { if (++badJoins >= 8) { joinBlockUntil = now + 60000; badJoins = 0; } ws.send(JSON.stringify({ t: 'error', msg: 'Partie introuvable ou terminée.' })); break; }
        if (r.spectators.size >= 30) { ws.send(JSON.stringify({ t: 'error', msg: 'Trop de spectateurs pour cette partie.' })); break; }
        if (watching) watching.spectators.delete(ws);
        watching = r; r.spectators.add(ws);
        ws.send(JSON.stringify({ t: 'watching', code: r.code, started: !!r.g }));
        if (r.g) r.sync();
        break;
      }
      case 'unwatch': if (watching) { watching.spectators.delete(ws); watching = null; } break;
    }
  });
  ws.on('close', () => {
    if (watching) watching.spectators.delete(ws);
    if (room && me.ws === ws) room.leave(me, true);
    const c = (ipConns.get(ip) || 1) - 1; if (c <= 0) ipConns.delete(ip); else ipConns.set(ip, c);
  });
});

setInterval(() => { // nettoyage des salons abandonnés
  for (const r of rooms.values()) if (!r.started && Date.now() - r.created > 3600e3) r.close();
}, 600e3);

// Redémarrage automatique quand une nouvelle version du code est récupérée (git pull de la tâche planifiée).
// L'hébergeur relance le serveur tout seul à la requête suivante.
{
  const fsx = require('fs');
  const watched = ['index.js', 'pay.js', 'accounts.js', 'web.js'].map(f => require('path').join(__dirname, f));
  const stamp = () => watched.map(f => { try { return fsx.statSync(f).mtimeMs; } catch (_) { return 0; } }).join(',');
  const start = stamp();
  setInterval(() => {
    if (stamp() !== start) { console.log('Nouvelle version détectée : redémarrage'); process.kill(process.pid, 'SIGTERM'); }
  }, 60000).unref();
}

server.listen(PORT, process.env.IP || undefined, () => console.log('Danxomè serveur sur le port ' + PORT));
