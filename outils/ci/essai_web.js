// Ouvre la version web dans Chromium et vérifie qu'elle démarre sans erreur.
// node outils/ci/essai_web.js build/web capture.png
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const racine = path.resolve(process.argv[2]);
const capture = process.argv[3] || 'web.png';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };

const serveur = http.createServer((req, res) => {
  const nom = path.join(racine, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  const fichier = nom.endsWith(path.sep) ? nom + 'index.html' : nom;
  if (!fichier.startsWith(racine + path.sep) || !fs.existsSync(fichier)) { res.writeHead(404).end(); return; }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(fichier)] || 'application/octet-stream', 'Content-Length': fs.statSync(fichier).size });
  fs.createReadStream(fichier).pipe(res);
});

(async () => {
  await new Promise((ok) => serveur.listen(0, '127.0.0.1', ok));
  const navigateur = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const erreurs = [];
  try {
    const page = await navigateur.newPage({ viewport: { width: 960, height: 540 } });
    page.on('pageerror', (e) => erreurs.push(String(e)));
    page.on('console', (m) => {
      const t = m.text();
      console.log('[' + m.type() + '] ' + t);
      if (/SCRIPT ERROR|Parse Error|Failed to load script/.test(t)) erreurs.push(t);
    });
    await page.goto(`http://127.0.0.1:${serveur.address().port}/index.html`);
    // La page cache « chargement » une fois le moteur lancé ; sinon elle y écrit la raison.
    await page.waitForFunction(() => document.getElementById('chargement').hidden
      || document.getElementById('message').textContent.startsWith('Impossible'), null, { timeout: 180000 });
    if (!await page.evaluate(() => document.getElementById('chargement').hidden)) {
      erreurs.push(await page.textContent('#message'));
    }
    await page.waitForTimeout(15000);
    await page.screenshot({ path: capture, timeout: 120000 });
  } finally {
    await navigateur.close();
    serveur.close();
  }
  if (erreurs.length) { console.error('ÉCHEC\n' + erreurs.join('\n')); process.exit(1); }
  console.log('La version web démarre.');
})().catch((e) => { console.error(e); process.exit(1); });
