// Version web du jeu (iPhone, ordinateur) servie sur /jouer/
// Le build web est publié par GitHub Actions dans la dernière release (danxome-web.tar.gz) ;
// ce module le télécharge et le met à jour tout seul.
const fs = require('fs');
const path = require('path');
const os = require('os');
const { execFile } = require('child_process');

const ROOT = path.join(os.homedir(), 'danxome-web');
const CUR = path.join(ROOT, 'current');
const TAG = path.join(ROOT, 'tag.txt');
const REPO = 'Donne000/danxome';

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json', '.wasm': 'application/wasm', '.css': 'text/css', '.png': 'image/png', '.jpg': 'image/jpeg',
  '.webp': 'image/webp', '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.mp4': 'video/mp4', '.mp3': 'audio/mpeg',
  '.wav': 'audio/wav', '.ogg': 'audio/ogg', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.bin': 'application/octet-stream',
  '.frag': 'text/plain', '.txt': 'text/plain; charset=utf-8',
};

let busy = false;
async function update() {
  if (busy) return;
  busy = true;
  try {
    fs.mkdirSync(ROOT, { recursive: true });
    // pas d'API GitHub (limitée sur les IP partagées) : on lit la redirection du lien « latest »
    const url = `https://github.com/${REPO}/releases/latest/download/danxome-web.tar.gz`;
    const r = await fetch(url, { redirect: 'manual', headers: { 'User-Agent': 'danxome-server' } });
    const loc = r.headers.get('location') || '';
    const mt = loc.match(/\/download\/([^/]+)\//);
    if (!mt) return;
    const rel = { tag_name: mt[1] };
    const asset = { browser_download_url: loc };
    let cur = '';
    try { cur = fs.readFileSync(TAG, 'utf8').trim(); } catch (_) {}
    if (cur === rel.tag_name && fs.existsSync(path.join(CUR, 'index.html'))) return;
    const d = await fetch(asset.browser_download_url, { headers: { 'User-Agent': 'danxome-server' } });
    if (!d.ok) return;
    const buf = Buffer.from(await d.arrayBuffer());
    const tgz = path.join(ROOT, 'web.tar.gz');
    fs.writeFileSync(tgz, buf);
    const next = path.join(ROOT, 'next');
    fs.rmSync(next, { recursive: true, force: true });
    fs.mkdirSync(next, { recursive: true });
    await new Promise((ok, ko) => execFile('tar', ['xzf', tgz, '-C', next], e => (e ? ko(e) : ok())));
    if (!fs.existsSync(path.join(next, 'index.html'))) return;
    const old = path.join(ROOT, 'old');
    fs.rmSync(old, { recursive: true, force: true });
    if (fs.existsSync(CUR)) fs.renameSync(CUR, old);
    fs.renameSync(next, CUR);
    fs.writeFileSync(TAG, rel.tag_name);
    fs.rmSync(tgz, { force: true });
    console.log('[web] version', rel.tag_name, 'installée');
  } catch (e) {
    console.log('[web] mise à jour impossible :', e.message);
  } finally {
    busy = false;
  }
}

function serve(req, res) {
  const u = new URL(req.url, 'http://x');
  if (u.pathname === '/jouer') {
    res.writeHead(301, { Location: '/jouer/' + u.search });
    return res.end();
  }
  let rel = decodeURIComponent(u.pathname.slice('/jouer/'.length));
  if (!rel || rel.endsWith('/')) rel += 'index.html';
  const file = path.normalize(path.join(CUR, rel));
  if (!file.startsWith(CUR + path.sep)) {
    res.writeHead(403);
    return res.end();
  }
  fs.stat(file, (err, st) => {
    let f = file;
    if (err || !st.isFile()) {
      // routes de l'appli → index.html
      if (path.extname(rel) && rel !== 'index.html') {
        res.writeHead(404);
        return res.end('Introuvable');
      }
      f = path.join(CUR, 'index.html');
      if (!fs.existsSync(f)) {
        res.writeHead(503, { 'Content-Type': 'text/html; charset=utf-8', 'Retry-After': '60' });
        update();
        return res.end('<meta charset=utf-8><body style="background:#120C08;color:#F4EAD6;font-family:system-ui;text-align:center;padding:60px">' +
          '<h2 style="color:#E2B04A">DANXOMÈ</h2><p>La version web se prépare… Réessaie dans une minute.</p>');
      }
    }
    const ext = path.extname(f).toLowerCase();
    fs.stat(f, (e2, st2) => {
      const lm = st2 ? st2.mtime.toUTCString() : new Date().toUTCString();
      // toujours revérifier auprès du serveur : chaque mise à jour du jeu arrive tout de suite
      if (st2 && req.headers['if-modified-since'] === lm) {
        res.writeHead(304, { 'Cache-Control': 'no-cache', 'Last-Modified': lm });
        return res.end();
      }
      res.writeHead(200, {
        'Content-Type': TYPES[ext] || 'application/octet-stream',
        'Cache-Control': 'no-cache',
        'Last-Modified': lm,
        'X-Content-Type-Options': 'nosniff',
      });
      fs.createReadStream(f).pipe(res);
    });
  });
}

update();
setInterval(update, 5 * 60 * 1000);

module.exports = { serve, update };
