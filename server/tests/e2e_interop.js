// Prüft, dass Browser (e2e.js, WebCrypto) und PHP-Referenz dasselbe Verfahren sprechen. Aufruf: node e2e_interop.js <arbeitsordner>
const fs = require('fs'), path = require('path');
require(path.join(__dirname, '../public/assets/e2e.js'));
const E = globalThis.MWE2E, dir = process.argv[2];
(async () => {
  const kp = await crypto.subtle.generateKey({ name: 'X25519' }, true, ['deriveBits']);
  const pub = E.b64(new Uint8Array(await crypto.subtle.exportKey('raw', kp.publicKey)));
  const jwk = await crypto.subtle.exportKey('jwk', kp.privateKey);
  const phpPub = fs.readFileSync(path.join(dir, 'php.pub'), 'utf8').trim();
  // Browser → PHP
  fs.writeFileSync(path.join(dir, 'from-js.json'), await E.seal('Grüße aus dem Browser 🥾', [pub, phpPub]));
  fs.writeFileSync(path.join(dir, 'js.pub'), pub);
  fs.writeFileSync(path.join(dir, 'js.jwk'), JSON.stringify(jwk));
  // PHP → Browser (wenn vorhanden)
  const p = path.join(dir, 'from-php.json');
  if (fs.existsSync(p)) {
    const out = await E.openWith(fs.readFileSync(p, 'utf8'), { priv: await crypto.subtle.importKey('jwk', JSON.parse(fs.readFileSync(path.join(dir, 'js.jwk.prev'), 'utf8')), { name: 'X25519' }, false, ['deriveBits']), pub: fs.readFileSync(path.join(dir, 'js.pub.prev'), 'utf8') });
    console.log('JS öffnet PHP:', out ? new TextDecoder().decode(out) : null);
  }
  const f = await E.sealFile(new TextEncoder().encode('DATEI'));
  console.log('Datei rund:', new TextDecoder().decode(await E.openFile(f.blob, f.key, f.nonce)));
})().catch(e => { console.error(e); process.exit(1); });
