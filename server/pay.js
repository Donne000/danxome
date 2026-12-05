// Paiements Mobile Money via SasPay (https://docs.saspay.me) — sans base de données :
// l'identifiant de commande contient le produit, et le montant est revérifié auprès de SasPay.
const crypto = require('crypto');
const accounts = require('./accounts');

const PRODUCTS = {
  sac300:     { price: 300,  label: 'Petit sac de cauris' },
  sac1000:    { price: 1000, label: 'Grand sac de cauris' },
  tresor3000: { price: 3000, label: 'Trésor royal' },
  pass1000:   { price: 1000, label: 'Pass Roi (30 jours)' },
  grands1500: { price: 1500, label: 'Pack Grands Rois' },
  royaume3000:{ price: 3000, label: 'Royaume complet' },
};
const DIAL = { '229': 'BJ', '225': 'CI', '221': 'SN', '228': 'TG', '226': 'BF', '223': 'ML', '227': 'NE', '237': 'CM' };

const key = () => process.env.SASPAY_SECRET_KEY || '';
const base = () => (process.env.SASPAY_BASE_URL || (key().startsWith('sk_test_') ? 'https://sandbox-api.saspay.me/api/v1' : 'https://api.saspay.me/api/v1')).replace(/\/$/, '');

async function sas(method, path, body, idem) {
  const r = await fetch(base() + path, {
    method,
    headers: { authorization: 'Bearer ' + key(), accept: 'application/json', ...(body ? { 'content-type': 'application/json' } : {}), ...(idem ? { 'idempotency-key': idem } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(25000),
  });
  const j = await r.json().catch(() => null);
  if (!r.ok || (j && j.success === false)) {
    const msg = j?.data?.detail || j?.data?.message || j?.message || ('HTTP ' + r.status);
    console.warn('SasPay', method, path, r.status, JSON.stringify(j));
    throw new Error(msg);
  }
  return j?.data ?? j;
}

function status(s) {
  const v = String(s ?? '').toUpperCase();
  if (['SUCCESS', 'SUCCESSFUL', 'PAID', 'COMPLETED', 'COMPLETE', 'SUCCEEDED', 'APPROVED', 'CONFIRMED', 'VALIDATED'].includes(v)) return 'SUCCEEDED';
  if (['FAILED', 'FAILURE', 'CANCELLED', 'CANCELED', 'EXPIRED', 'REJECTED', 'DECLINED', 'ERROR'].includes(v)) return 'FAILED';
  return 'PENDING';
}

// ---- limites anti-abus (mémoire) ----
const hits = new Map();
function limited(key, max, windowMs) {
  const now = Date.now(); const arr = (hits.get(key) || []).filter(x => now - x < windowMs);
  if (arr.length >= max) { hits.set(key, arr); return true; }
  arr.push(now); hits.set(key, arr); return false;
}
setInterval(() => { const now = Date.now(); for (const [k, a] of hits) if (!a.some(x => now - x < 3600e3)) hits.delete(k); }, 600e3).unref();
const ipOf = req => String(req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').split(',')[0].trim();

function readBody(req) {
  return new Promise((ok, ko) => {
    let b = '';
    req.on('data', c => { b += c; if (b.length > 10000) req.destroy(); });
    req.on('end', () => { try { ok(JSON.parse(b || '{}')); } catch (e) { ko(e); } });
    req.on('error', ko);
  });
}

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' });
  res.end(JSON.stringify(obj));
}

async function init(req, res) {
  try {
    if (!/^sk_(test|live)_/.test(key())) return send(res, 503, { error: 'Paiement bientôt disponible.' });
    if (limited('ip:' + ipOf(req), 15, 3600e3)) return send(res, 429, { error: 'Trop de tentatives. Réessaie dans une heure.' });
    const acc = accounts.auth(req);
    if (!acc) return send(res, 401, { error: 'Connecte-toi d\'abord (relance l\'appli).' });
    const b = await readBody(req);
    const p = PRODUCTS[b.product];
    if (!p) return send(res, 400, { error: 'Produit inconnu' });
    let digits = String(b.phone || '').replace(/\D/g, '');
    if (digits.length === 10 && digits.startsWith('01')) digits = '229' + digits; // numéro béninois local
    const dial = Object.keys(DIAL).find(d => digits.startsWith(d));
    if (!dial) return send(res, 400, { error: 'Numéro Mobile Money invalide (ex. 01 XX XX XX XX)' });
    if (digits.length > 15) return send(res, 400, { error: 'Numéro Mobile Money invalide' });
    if (limited('tel:' + digits, 5, 3600e3)) return send(res, 429, { error: 'Trop de demandes pour ce numéro. Réessaie plus tard.' });
    const country = DIAL[dial];
    const op = String(b.operator || 'mtn').toLowerCase().replace(/[^a-z]/g, '');
    const player = acc.id;
    const order = `${b.product}.${player}.${crypto.randomBytes(5).toString('hex')}`;
    const name = String(acc.name || 'Joueur').slice(0, 30);
    const d = await sas('POST', '/payments/softpay/', {
      amount: p.price.toFixed(2),
      currency: 'XOF',
      country,
      network: `${op}_${country}`.toLowerCase(),
      description: `Danxomè — ${p.label}`,
      customer: { email: `${player.toLowerCase()}@joueurs.danxome.bj`, first_name: name, last_name: 'Danxomè', phone: '+' + digits },
      metadata: { danxome_order: order },
      return_url: 'https://danxomejeu.alwaysdata.net/merci',
    }, order);
    send(res, 200, { order, ref: d.id, status: status(d.status), checkoutUrl: d.checkout_url || null, price: p.price });
  } catch (e) {
    send(res, 502, { error: e.message || 'Erreur de paiement' });
  }
}

async function check(req, res, url) {
  try {
    if (limited('chk:' + ipOf(req), 200, 3600e3)) return send(res, 429, { error: 'Trop de vérifications' });
    const ref = String(url.searchParams.get('ref') || '').replace(/[^A-Za-z0-9_\-]/g, '');
    const order = String(url.searchParams.get('order') || '');
    const acc = accounts.auth(req);
    if (!acc) return send(res, 401, { error: 'Session expirée' });
    const [product, owner] = order.split('.');
    if (owner !== acc.id) return send(res, 403, { error: 'Commande d\'un autre joueur' });
    const p = PRODUCTS[product];
    if (!ref || !p) return send(res, 400, { error: 'Commande inconnue' });
    const d = await sas('GET', `/payments/${ref}/verify/`);
    const pick = (...ks) => { for (const k of ks) { const v = d?.[k] ?? d?.transaction?.[k] ?? d?.payment?.[k]; if (v != null && v !== '') return v; } return null; };
    let st = status(pick('status', 'payment_status', 'transaction_status', 'state'));
    const amount = Number(pick('amount'));
    const meta = pick('metadata');
    // Anti-fraude : le montant payé et la commande doivent correspondre au produit.
    if (st === 'SUCCEEDED') {
      if (Number.isFinite(amount) && amount > 0 && amount + 0.5 < p.price) st = 'FAILED';
      if (meta && meta.danxome_order && meta.danxome_order !== order) st = 'FAILED';
    }
    let delivered = false;
    if (st === 'SUCCEEDED') delivered = accounts.grant(acc, order);
    send(res, 200, { status: st, product, delivered, profile: accounts.pub(acc) });
  } catch (e) {
    send(res, 502, { error: e.message || 'Vérification impossible' });
  }
}

module.exports = { init, check, PRODUCTS };
