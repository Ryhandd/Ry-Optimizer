// Every text in index.html, t('...') in app.js and error in ctl.sh/clean.sh needs an Indonesian entry.
// Usage: node tests/check_i18n.js
const fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..'), rd = (f) => fs.readFileSync(path.join(root, f), 'utf8');
global.window = {}; eval(rd('webroot/i18n.js'));
const dict = window.RY_ID, need = new Map();
const ent = (s) => s.replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>');
const add = (s, from) => { s = ent(s).replace(/\s+/g, ' ').trim(); if (/[a-z]/i.test(s)) need.set(s, from); };
const body = rd('webroot/index.html').split('<body>')[1].replace(/<script[\s\S]*?<\/script>/g, '').replace(/<!--[\s\S]*?-->/g, '');
for (const m of body.matchAll(/>([^<]+)</g)) add(m[1], 'index.html');
for (const m of body.matchAll(/(?:aria-label|placeholder)="([^"]+)"/g)) add(m[1], 'index.html');
const js = rd('webroot/app.js').split('const Mock =')[0];
for (const m of js.matchAll(/\bt\(([^;]*?)\)/g)) for (const q of m[1].matchAll(/'((?:[^'\\]|\\.)*)'/g)) add(q[1], 'app.js');
for (const f of ['scripts/ctl.sh', 'scripts/clean.sh']) for (const m of rd(f).matchAll(/"error\\?":\\?"([^"\\$]+)/g)) add(m[1], f);
// Names and technical words that are the same in every language
const same = new Set(['Ry Optimizer', 'Ryhandd', 'CPU', 'RAM', 'AM', 'cgroup', 'English', 'Indonesia', '0 MB', '0°C', '°C', '40°C', '43°C', '46°C', 'game', 'off',
  'invalid key', 'invalid value', 'unknown type', 'Daemon failed to start.', 'MB', 'b', '<b>${esc(n)}</b>', '<b>Download/RyOptimizer-backup.txt</b>']);
const missing = [...need].filter(([s]) => !(s in dict) && !same.has(s));
const ph = Object.entries(dict).filter(([k, v]) => String(k.match(/\{\d\}/g) || '') !== String(v.match(/\{\d\}/g) || ''));
missing.forEach(([s, f]) => console.log(`missing (${f}): ${s}`));
ph.forEach(([k]) => console.log(`placeholders differ: ${k}`));
if (missing.length || ph.length) process.exit(1);
console.log(`i18n ok: ${need.size} texts, all translated`);
