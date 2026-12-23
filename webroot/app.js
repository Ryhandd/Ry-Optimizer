/* Ry Optimizer WebUI
 * Runs in the KernelSU / KSU Next / SukiSU / APatch / WebUI X / MMRL WebUI (global `ksu` API)
 * In a regular browser it falls back to demo data so the UI can be previewed.
 */
'use strict';

const CTL = '/data/adb/modules/ry_optimizer/scripts/ctl.sh';
const APP_PKG = 'com.ryhandd.ryoptimizer';
// IS_APP: running inside the Ry Optimizer app (root bridge through the module service).
// HAS_KSU: running inside a root manager WebUI (KernelSU / KSU Next / SukiSU / APatch / MMRL).
const IS_APP = typeof window.ryApp !== 'undefined';
const HAS_KSU = !IS_APP && typeof window.ksu !== 'undefined' && typeof window.ksu.exec === 'function';
const LIVE = IS_APP || HAS_KSU;
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
// ctl arguments: a command (may contain '-', e.g. wl-add) and package names
const SAFE = /^[A-Za-z0-9_.-]+$/;

/* ---------------- Shell bridge ---------------- */
let cbSeq = 0;
function exec(cmd, timeout = 20000) {
  return new Promise((resolve) => {
    const name = `__ry_${Date.now()}_${cbSeq++}`;
    let done = false;
    const finish = (r) => { if (done) return; done = true; clearTimeout(timer); resolve(r); };
    // If the manager never calls back, don't let the UI hang
    const timer = setTimeout(() => { window[name] = () => { delete window[name]; }; finish({ code: 124, stdout: '', stderr: 'timeout' }); }, timeout);
    window[name] = (code, stdout, stderr) => {
      delete window[name];
      finish({ code, stdout: stdout || '', stderr: stderr || '' });
    };
    try { if (IS_APP) window.ryApp.ctl(cmd, name); else window.ksu.exec(cmd, '{}', name); }
    catch (e) { delete window[name]; finish({ code: 1, stdout: '', stderr: String(e) }); }
  });
}
// Heavy commands (cache clean, stop) need more time
const SLOW = new Set(['ram', 'cache', 'all', 'stop', 'restart', 'start', 'freeze-now', 'thaw-now']);

async function ctl(...args) {
  if (!args.every((a) => SAFE.test(String(a)))) throw new Error('invalid argument');
  if (!LIVE) return Mock.run(args);
  const cmd = IS_APP ? args.join(' ') : `sh ${CTL} ${args.join(' ')}`;
  const r = await exec(cmd, SLOW.has(args[0]) ? 180000 : 20000);
  if (IS_APP) setBridgeDown(r.code === 503);
  return r.stdout.trim();
}
async function api(...args) {
  let out = '';
  try { out = await ctl(...args); } catch { return null; }
  try { return JSON.parse(out); } catch { /* fall back to the last JSON line if there is other output */ }
  const line = out.split('\n').reverse().find((l) => /^[[{]/.test(l.trim()));
  try { return line ? JSON.parse(line) : null; } catch { return null; }
}

/* ---------------- Utils ---------------- */
const fmtKB = (kb) => {
  kb = Math.max(0, Number(kb) || 0);
  if (kb >= 1048576) return (kb / 1048576).toFixed(kb >= 10485760 ? 1 : 2) + ' GB';
  return Math.round(kb / 1024) + ' MB';
};
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const hue = (s) => { let h = 0; for (const c of s) h = (h * 31 + c.charCodeAt(0)) % 360; return h; };
const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };
// Translation: first the English text, then values for {0}, {1}... Dictionary in i18n.js; English is the fallback.
const LANG = document.documentElement.lang;
const t = (s, ...v) => {
  const x = (LANG === 'id' && window.RY_ID && window.RY_ID[s]) || s;
  return v.length ? x.replace(/\{(\d)\}/g, (_, i) => v[i]) : x;
};
const apps_ = (n) => t(n === 1 ? '{0} app' : '{0} apps', n);
const css = (v) => getComputedStyle(document.documentElement).getPropertyValue(v).trim();

const KNOWN = {
  'com.whatsapp': 'WhatsApp', 'com.whatsapp.w4b': 'WhatsApp Business', 'org.telegram.messenger': 'Telegram',
  'com.discord': 'Discord', 'com.instagram.android': 'Instagram', 'com.facebook.katana': 'Facebook',
  'com.facebook.orca': 'Messenger', 'com.facebook.lite': 'Facebook Lite', 'com.zhiliaoapp.musically': 'TikTok',
  'com.ss.android.ugc.trill': 'TikTok', 'com.spotify.music': 'Spotify', 'com.twitter.android': 'X',
  'com.snapchat.android': 'Snapchat', 'jp.naver.line.android': 'LINE', 'com.mobile.legends': 'Mobile Legends',
  'com.dts.freefireth': 'Free Fire', 'com.dts.freefiremax': 'Free Fire MAX', 'com.tencent.ig': 'PUBG Mobile',
  'com.miHoYo.GenshinImpact': 'Genshin Impact', 'com.HoYoverse.hkrpgoversea': 'Honkai: Star Rail',
  'com.roblox.client': 'Roblox', 'com.mojang.minecraftpe': 'Minecraft', 'com.garena.game.codm': 'CODM',
  'com.activision.callofduty.shooter': 'Call of Duty', 'com.termux': 'Termux', 'com.shopee.id': 'Shopee',
  'com.tokopedia.tkpd': 'Tokopedia', 'com.gojek.app': 'Gojek', 'com.grabtaxi.passenger': 'Grab',
  'id.dana': 'DANA', 'com.google.android.youtube': 'YouTube', 'com.netflix.mediaclient': 'Netflix',
  'com.android.chrome': 'Chrome', 'com.google.android.apps.maps': 'Maps', 'com.google.android.apps.photos': 'Photos',
  'com.supercell.clashofclans': 'Clash of Clans', 'com.levelinfinite.sgameGlobal': 'Honor of Kings',
  'com.riotgames.league.wildrift': 'Wild Rift', 'org.thunderdog.challegram': 'Telegram X',
  'com.microsoft.teams': 'Teams', 'us.zoom.videomeetings': 'Zoom', 'com.truecaller': 'Truecaller',
};
const SUGGEST = ['com.whatsapp', 'com.whatsapp.w4b', 'org.telegram.messenger', 'org.thunderdog.challegram', 'com.discord',
  'com.instagram.android', 'com.facebook.katana', 'com.facebook.orca', 'com.facebook.lite', 'com.zhiliaoapp.musically',
  'com.ss.android.ugc.trill', 'com.spotify.music', 'jp.naver.line.android', 'com.snapchat.android', 'com.twitter.android',
  'com.microsoft.teams', 'us.zoom.videomeetings'];
const SKIP_WORDS = new Set(['com', 'org', 'net', 'id', 'co', 'io', 'app', 'apps', 'android', 'mobile', 'client', 'free', 'lite', 'pro', 'global', 'release', 'main', 'game', 'games']);

const labels = {};
function prettyName(p) {
  if (KNOWN[p]) return KNOWN[p];
  const parts = p.split('.').filter((x) => !SKIP_WORDS.has(x.toLowerCase()) && x.length > 1);
  const w = parts.length ? parts[parts.length - 1] : p.split('.').pop();
  return w.replace(/[_-]+/g, ' ').replace(/([a-z])([A-Z])/g, '$1 $2').replace(/^./, (c) => c.toUpperCase());
}
const nameOf = (p) => labels[p] || prettyName(p);

function resolveLabels(pkgs) {
  const need = pkgs.filter((p) => !labels[p]);
  if (!need.length) return;
  const src = IS_APP ? (j) => window.ryApp.labels(j)
    : HAS_KSU && typeof window.ksu.getPackagesInfo === 'function' ? (j) => window.ksu.getPackagesInfo(j) : null;
  if (!src) return;
  try {
    const raw = src(JSON.stringify(need));
    const arr = typeof raw === 'string' ? JSON.parse(raw) : raw;
    (arr || []).forEach((i) => { if (i && i.packageName && i.appLabel) labels[i.packageName] = i.appLabel; });
  } catch { /* this manager has no such API: use the package name */ }
}

function avatar(p, cls = '') {
  const n = nameOf(p);
  const url = IS_APP ? `https://ry.app/icon/${esc(p)}` : HAS_KSU ? `ksu://icon/${esc(p)}` : '';
  const icon = url ? `<img src="${url}" alt="" loading="lazy" onerror="this.remove()">` : '';
  return `<span class="avatar ${cls}" style="--h:${hue(p)}" aria-hidden="true">${esc(n.charAt(0).toUpperCase())}${icon}</span>`;
}

/* ---------------- Toast & sheet ---------------- */
let toastT;
function toast(msg) {
  const el = $('#toast');
  el.textContent = msg;
  el.classList.add('show');
  clearTimeout(toastT);
  toastT = setTimeout(() => el.classList.remove('show'), 2600);
}

let lastFocus = null;
function openSheet(title, body, buttons = []) {
  lastFocus = document.activeElement;
  $('#sheetTitle').textContent = title;
  $('#sheetBody').innerHTML = body;
  const foot = $('#sheetFoot');
  foot.innerHTML = '';
  buttons.forEach((b) => {
    const el = document.createElement('button');
    el.className = b.kind === 'secondary' ? 'btn-s' : `btn-p${b.danger ? ' danger' : ''}`;
    el.textContent = b.label;
    el.addEventListener('click', () => b.onClick ? b.onClick() : closeSheet());
    foot.appendChild(el);
  });
  const s = $('#sheet'), sc = $('#scrim');
  s.hidden = false; sc.hidden = false;
  requestAnimationFrame(() => { s.classList.add('show'); sc.classList.add('show'); });
  setTimeout(() => (foot.querySelector('.btn-p') || $('#sheetClose')).focus(), 60);
}
function closeSheet() {
  const s = $('#sheet'), sc = $('#scrim');
  s.classList.remove('show'); sc.classList.remove('show');
  setTimeout(() => { s.hidden = true; sc.hidden = true; }, 300);
  if (lastFocus && lastFocus.focus) lastFocus.focus();
}

/* ---------------- State ---------------- */
const S = {
  conf: {}, live: null, info: null, apps: [], page: 'home',
  prevCpu: null, cpu: 0, filter: 'all', query: '',
  hist: { cpu: [], temp: [], ram: [] }, polling: false, appsAt: 0, tick: 0,
};
const HIST_N = 60;

/* ---------------- Navigation ---------------- */
function go(page) {
  S.page = page;
  $$('.tabbar button').forEach((b) => {
    const on = b.dataset.page === page;
    b.classList.toggle('is-active', on);
    b.setAttribute('aria-selected', on);
  });
  $$('.page').forEach((p) => {
    const on = p.id === `page-${page}`;
    p.hidden = !on;
    p.classList.toggle('is-active', on);
  });
  window.scrollTo({ top: 0 });
  if (page === 'apps') loadApps();
  if (page === 'mon') { drawCharts(); renderMonitor(); }
  if (page === 'set') loadConf();
  history.replaceState(null, '', `#${page}`);
}

/* ---------------- Live status ---------------- */
function tempC(v) {
  v = Number(v) || 0;
  if (v > 1000) v /= 1000; else if (v > 200) v /= 10;
  return v;
}
function setRing(name, pct, level) {
  const r = $(`.ring[data-ring="${name}"]`);
  r.querySelector('.ring-fill').style.strokeDashoffset = 113.1 * (1 - clamp(pct, 0, 100) / 100);
  r.dataset.level = level;
}
const MODE_TXT = { always: t('Always'), game: t('In game'), off: t('Off') };
const METHOD_TXT = { am: 'ActivityManager', cgroup: 'cgroup v2', signal: 'SIGSTOP' };
const PROFILE_TXT = { off: t('No profile'), balanced: t('Balanced'), max: t('Max') };

async function poll() {
  if (S.polling || document.hidden) return;
  if (S.page !== 'home' && S.page !== 'mon') return;
  S.polling = true;
  try {
    const d = await api('live');
    if (d) { S.live = d; renderLive(); if (S.page === 'mon') renderMonitor(); }
    if (S.page === 'home' && Date.now() - S.appsAt > 20000) loadApps(true);
  } finally { S.polling = false; }
}

function renderLive() {
  const d = S.live;
  // CPU usage from /proc/stat deltas
  const c = d.cpu || [];
  const total = c.reduce((a, b) => a + b, 0), idle = (c[3] || 0) + (c[4] || 0);
  const hadPrev = !!S.prevCpu;
  if (hadPrev) {
    const dt = total - S.prevCpu.total, di = idle - S.prevCpu.idle;
    S.cpu = dt > 0 ? clamp(Math.round((1 - di / dt) * 100), 0, 100) : S.cpu;
  }
  S.prevCpu = { total, idle };
  const m = d.mem || {};
  const ram = m.MemTotal ? Math.round((1 - m.MemAvailable / m.MemTotal) * 100) : 0;
  const temp = Math.round(tempC(d.temp));
  if (hadPrev) push('cpu', S.cpu);
  push('ram', ram); push('temp', temp);

  const running = d.daemon === 1, enabled = d.enabled === 1 && d.mode !== 'off';
  $('#btnStart').hidden = running;
  // Daemon is down but the user didn't stop it: start it once automatically
  if (!running && !d.stopped && !S.autoStarted) { S.autoStarted = true; startDaemon(true); }
  const pill = $('#daemonPill');
  pill.className = 'daemon-pill ' + (!running ? 'off' : enabled ? 'on' : 'paused');
  $('#daemonText').textContent = !running ? t('Daemon off') : enabled ? t('Active') : t('Paused');

  const game = d.game || '';
  document.body.classList.toggle('is-game', !!game && running);
  $('#hero').classList.toggle('is-off', !enabled || !running);
  const sw = $('#masterSwitch');
  if (document.activeElement !== sw) sw.checked = d.enabled === 1;
  $('#heroTitle').textContent = !running ? t('Daemon is not running')
    : !enabled ? t('Focus Mode paused') : game ? t('Full power to your game') : t('Only the app in use is running');

  const fz = d.frozen || [];
  animateNum($('#frozenCount'), fz.length);
  const runCount = Math.max(fz.length, S.apps.filter((a) => a.r).length, 1);
  $('#coreFill').style.strokeDashoffset = 326.7 * (1 - clamp(fz.length / runCount, 0, 1));

  const fg = (d.visible || [])[0];
  $('#fgApp').innerHTML = fg ? `${avatar(fg)}<span>${esc(nameOf(fg))}</span>` : `<span class="muted">${t('System / Launcher')}</span>`;
  if (d.visible && d.visible.length > 1) $('#fgApp').insertAdjacentHTML('beforeend', `<span class="muted">+${d.visible.length - 1}</span>`);
  $('#modeText').textContent = MODE_TXT[d.mode] || '—';
  $('#methodText').textContent = METHOD_TXT[d.method] || '—';
  $('#subtitle').textContent = game ? t('Game: {0}', nameOf(game)) : t('{0} frozen', apps_(fz.length));

  const gb = $('#gameBanner');
  gb.hidden = !(game && running);
  if (game) { $('#gameName').textContent = nameOf(game); $('#gameProfile').textContent = d.hot ? t('Cooling down') : PROFILE_TXT[d.prof || S.conf.GAME_PROFILE] || t('Balanced'); }

  $('#cpuVal').innerHTML = `${S.cpu}<small>%</small>`;
  setRing('cpu', S.cpu, S.cpu > 85 ? 'hot' : S.cpu > 65 ? 'warn' : '');
  $('#ramVal').innerHTML = `${ram}<small>%</small>`;
  setRing('ram', ram, ram > 88 ? 'hot' : ram > 72 ? 'warn' : '');
  $('#tempVal').innerHTML = `${temp || '–'}<small>°C</small>`;
  setRing('temp', clamp((temp - 20) / 70 * 100, 0, 100), temp > 70 ? 'hot' : temp > 55 ? 'warn' : '');

  const b = d.bat || {};
  const charging = /charg/i.test(b.status) && !/dis|not/i.test(b.status);
  const fill = $('#batFill');
  fill.style.width = `${clamp(b.cap, 0, 100)}%`;
  fill.className = charging ? 'chg' : b.cap <= 15 ? 'low' : '';
  $('#batPct').textContent = `${b.cap}%`;
  let ma = Math.abs(Number(b.cur) || 0); if (ma > 20000) ma /= 1000;
  const bt = tempC(b.temp);
  $('#batMeta').textContent = `${charging ? t('Charging') : t('Battery')} · ${Math.round(ma)} mA · ${bt.toFixed(1)}°C`;

  $('#totRam').textContent = fmtKB(d.totals && d.totals.ram);
  $('#totCache').textContent = fmtKB(d.totals && d.totals.cache);
}

function animateNum(el, to) {
  const from = Number(el.textContent) || 0;
  if (from === to) return;
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) { el.textContent = to; return; }
  const t0 = performance.now(), dur = 450;
  const step = (now) => {
    const k = Math.min(1, (now - t0) / dur), e = 1 - Math.pow(1 - k, 3);
    el.textContent = Math.round(from + (to - from) * e);
    if (k < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

function push(k, v) { const a = S.hist[k]; a.push(v); if (a.length > HIST_N) a.shift(); }

/* ---------------- Monitor ---------------- */
function drawChart(cv, data, color, max, unit) {
  const dpr = window.devicePixelRatio || 1;
  if (!cv.dataset.h) cv.dataset.h = cv.getAttribute('height');
  const w = cv.clientWidth, h = Number(cv.dataset.h);
  if (!w) return;
  cv.width = w * dpr; cv.height = h * dpr; cv.style.height = h + 'px';
  const g = cv.getContext('2d');
  g.scale(dpr, dpr);
  g.clearRect(0, 0, w, h);
  const pad = 4, line = css('--line'), muted = css('--text-3');
  g.strokeStyle = line; g.lineWidth = 1; g.setLineDash([3, 4]);
  for (let i = 1; i < 4; i++) { const y = Math.round(h * i / 4) + .5; g.beginPath(); g.moveTo(0, y); g.lineTo(w, y); g.stroke(); }
  g.setLineDash([]);
  g.fillStyle = muted; g.font = `10px ${css('--mono')}`; g.fillText(`${max}${unit}`, 2, 11);
  if (data.length < 2) return;
  const n = HIST_N - 1, x = (i) => w - (data.length - 1 - i) * (w / n), y = (v) => h - pad - (clamp(v, 0, max) / max) * (h - pad * 2);
  g.beginPath();
  data.forEach((v, i) => {
    if (!i) { g.moveTo(x(i), y(v)); return; }
    const px = x(i - 1), py = y(data[i - 1]), cx = (px + x(i)) / 2;
    g.bezierCurveTo(cx, py, cx, y(v), x(i), y(v));
  });
  const grad = g.createLinearGradient(0, 0, 0, h);
  grad.addColorStop(0, color + '55'); grad.addColorStop(1, color + '00');
  g.strokeStyle = color; g.lineWidth = 2; g.stroke();
  g.lineTo(x(data.length - 1), h); g.lineTo(x(0), h); g.closePath();
  g.fillStyle = grad; g.fill();
  const lx = x(data.length - 1), ly = y(data[data.length - 1]);
  g.beginPath(); g.arc(lx - 3, ly, 3.5, 0, Math.PI * 2); g.fillStyle = color; g.fill();
}
const hex6 = (c) => (/^#[0-9a-f]{6}$/i.test(c) ? c : '#67e8f9');
function drawCharts() {
  drawChart($('#cpuChart'), S.hist.cpu, hex6(css('--ice')), 100, '%');
  drawChart($('#tempChart'), S.hist.temp, hex6(css('--warn')), 100, '°');
  drawChart($('#ramChart'), S.hist.ram, hex6(css('--volt')), 100, '%');
}

function renderMonitor() {
  const d = S.live; if (!d) return;
  drawCharts();
  $('#cpuNow').textContent = `${S.cpu}%`;
  $('#tempNow').textContent = `${S.hist.temp.at(-1) ?? 0}°C`;
  $('#ramNow').textContent = `${S.hist.ram.at(-1) ?? 0}%`;
  $('#gpuNow').textContent = d.gpu != null ? `GPU ${d.gpu}%` : '';

  const max = (S.info && S.info.maxfreq) || [];
  const cores = $('#cores');
  const fr = d.freq || [];
  if (cores.children.length !== fr.length) {
    cores.innerHTML = fr.map((_, i) => `<div class="core-row"><span class="lbl">cpu${i}</span><div class="core-bar"><span></span></div><span class="val"></span></div>`).join('');
  }
  fr.forEach((f, i) => {
    const row = cores.children[i], mx = max[i] || Math.max(...fr) || 1;
    row.querySelector('.core-bar span').style.transform = `scaleX(${clamp(f / mx, 0, 1)})`;
    row.querySelector('.val').textContent = f ? `${Math.round(f / 1000)} MHz` : 'offline';
  });

  const m = d.mem || {};
  $('#memKv').innerHTML = [
    [t('Total'), fmtKB(m.MemTotal)], [t('Available'), fmtKB(m.MemAvailable)], [t('Cached'), fmtKB((m.Cached || 0) + (m.Buffers || 0))],
    ['Swap / ZRAM', m.SwapTotal ? `${fmtKB(m.SwapTotal - m.SwapFree)} / ${fmtKB(m.SwapTotal)}` : t('none')],
    [t('Load average'), d.load], [t('Uptime'), uptime(d.uptime)],
  ].map(([k, v]) => `<dt>${k}</dt><dd>${esc(v)}</dd>`).join('');

  const fz = d.frozen || [];
  $('#frzPids').textContent = t('{0} processes', d.frozenPids || 0);
  $('#frzList').innerHTML = fz.length
    ? fz.map((p) => `<li>${avatar(p)}<span>${esc(nameOf(p))}</span></li>`).join('')
    : `<li class="none">${t('No apps are frozen yet.')}</li>`;
}
function uptime(s) {
  s = Number(s) || 0;
  const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
  return `${d ? d + 'd ' : ''}${h}h ${m}m`;
}
function renderInfo() {
  const i = S.info; if (!i) return;
  $('#verText').textContent = i.version || '';
  $('#devKv').innerHTML = [
    [t('Device'), `${i.brand} ${i.model}`], ['Android', `${i.android} (API ${i.sdk})`], ['SoC', i.soc || '—'],
    [t('Kernel'), i.kernel], ['Root', i.root], [t('Module'), i.version],
    ['Freezer AM', i.support.am ? t('supported') : t('no')], ['cgroup v2 freezer', i.support.cgroup ? t('supported') : t('no')],
  ].map(([k, v]) => `<dt>${k}</dt><dd>${esc(v)}</dd>`).join('');
  const am = $('.seg[data-key="FREEZE_METHOD"] [data-v="am"]'), cg = $('.seg[data-key="FREEZE_METHOD"] [data-v="cgroup"]');
  am.disabled = !i.support.am; cg.disabled = !i.support.cgroup;
}

/* ---------------- Apps ---------------- */
async function loadApps(silent) {
  const list = await api('apps');
  if (!Array.isArray(list)) { if (!silent) toast(t('Could not load the app list')); return; }
  S.appsAt = Date.now();
  resolveLabels(list.map((a) => a.p));
  S.apps = list.sort((a, b) => nameOf(a.p).localeCompare(nameOf(b.p), 'en', { sensitivity: 'base' }));
  if (S.page === 'apps') renderApps();
}

/* System apps: opt-in, loaded only when the filter is opened */
async function loadSys() {
  const list = await api('sysapps');
  if (!Array.isArray(list)) { toast(t('Could not load the app list')); return; }
  resolveLabels(list.map((a) => a.p));
  S.sys = list.sort((a, b) => nameOf(a.p).localeCompare(nameOf(b.p), LANG, { sensitivity: 'base' }));
  if (S.page === 'apps' && S.filter === 'sys') renderApps();
}
function renderSys(q) {
  const rows = (S.sys || []).filter((a) => !q || a.p.toLowerCase().includes(q) || nameOf(a.p).toLowerCase().includes(q));
  $('#appEmpty').hidden = rows.length > 0 || !S.sys;
  $('#appList').innerHTML = rows.map((a) => {
    const n = nameOf(a.p);
    const tags = [
      a.f ? `<span class="tag frz">${t('Frozen')}</span>` : a.r ? `<span class="tag run">${t('Running')}</span>` : '',
      a.s ? `<span class="tag sys">${t('System protected')}</span>` : '',
    ].join('');
    return `<li class="app" data-p="${esc(a.p)}">
      ${avatar(a.p)}
      <div class="app-main"><span class="app-name">${esc(n)}</span><span class="app-pkg">${esc(a.p)}</span>${tags ? `<div class="app-tags">${tags}</div>` : ''}</div>
      <div class="app-btns">
        <button class="tbtn wl" data-act="sys" aria-pressed="${!!a.z}" aria-label="${esc(t('Freeze {0} in the background', n))}"><svg class="ic" aria-hidden="true"><use href="#i-snow"/></svg></button>
      </div></li>`;
  }).join('');
}
async function toggleSys(p, sure) {
  const a = (S.sys || []).find((x) => x.p === p); if (!a) return;
  const n = nameOf(p), on = !a.z;
  if (on && !sure && !S.sysWarned) {
    openSheet(t('Freeze a system app?'), `<p style="margin:0">${t('While frozen, {0} can not sync, notify or do anything in the background until you open it. Only pick apps you know. You can turn this off here at any time.', `<b>${esc(n)}</b>`)}</p>`,
      [{ label: t('Cancel'), kind: 'secondary' }, { label: t('Freeze'), onClick: () => { S.sysWarned = true; closeSheet(); toggleSys(p, true); } }]);
    return;
  }
  const r = await api(on ? 'sys-add' : 'sys-del', p);
  if (!r || !r.ok) { toast(t((r && r.error) || 'Could not save')); return; }
  a.z = on ? 1 : 0; if (!on) a.f = 0;
  renderApps();
  toast(on ? t('{0} can be frozen now', n) : t('{0} will never be frozen', n));
}

function renderApps() {
  const q = S.query.trim().toLowerCase();
  const f = S.filter;
  const all = S.apps;
  $('#sysNote').hidden = f !== 'sys';
  $('#appNote').hidden = f === 'sys';
  $('#cAll').textContent = all.length;
  $('#cRun').textContent = all.filter((a) => a.r).length;
  $('#cFrz').textContent = all.filter((a) => a.f).length;
  $('#cWl').textContent = all.filter((a) => a.w).length;
  $('#cGame').textContent = all.filter((a) => a.g).length;
  if (f === 'sys') { $('#suggestBtn').hidden = true; renderSys(q); return; }
  const rows = all.filter((a) => {
    if (f === 'run' && !a.r) return false;
    if (f === 'frz' && !a.f) return false;
    if (f === 'wl' && !a.w) return false;
    if (f === 'game' && !a.g) return false;
    return !q || a.p.toLowerCase().includes(q) || nameOf(a.p).toLowerCase().includes(q);
  });
  $('#appEmpty').hidden = rows.length > 0;
  $('#appList').innerHTML = rows.map((a) => {
    const n = nameOf(a.p);
    const tags = [
      a.f ? `<span class="tag frz">${t('Frozen')}</span>` : a.r ? `<span class="tag run">${t('Running')}</span>` : '',
      a.s ? `<span class="tag sys">${t('System protected')}</span>` : '',
    ].join('');
    return `<li class="app" data-p="${esc(a.p)}">
      ${avatar(a.p)}
      <div class="app-main"><span class="app-name">${esc(n)}</span><span class="app-pkg">${esc(a.p)}</span>${tags ? `<div class="app-tags">${tags}</div>` : ''}</div>
      <div class="app-btns">
        <button class="tbtn wl" data-act="wl" aria-pressed="${!!a.w}" aria-label="${esc(t('Never freeze {0}', n))}"><svg class="ic" aria-hidden="true"><use href="#i-shield"/></svg></button>
        <button class="tbtn gm" data-act="game" aria-pressed="${!!a.g}" aria-label="${esc(t('Mark {0} as a game', n))}"><svg class="ic" aria-hidden="true"><use href="#i-game"/></svg></button>
      </div></li>`;
  }).join('');

  const sug = SUGGEST.filter((p) => all.some((a) => a.p === p && !a.w));
  const sb = $('#suggestBtn');
  sb.hidden = sug.length === 0 || f !== 'all' || !!q;
  if (sug.length) $('#suggestText').textContent = t('{0} installed: {1}', sug.length, sug.slice(0, 3).map(nameOf).join(', ') + (sug.length > 3 ? ', …' : ''));
}

async function toggleApp(p, act, btn) {
  const a = S.apps.find((x) => x.p === p); if (!a) return;
  const key = act === 'wl' ? 'w' : 'g';
  const on = !a[key];
  a[key] = on ? 1 : 0;
  btn.setAttribute('aria-pressed', on);
  const r = await api(`${act}-${on ? 'add' : 'del'}`, p);
  if (!r || !r.ok) {
    a[key] = on ? 0 : 1; btn.setAttribute('aria-pressed', !on);
    toast(t('Could not save')); return;
  }
  const n = nameOf(p);
  toast(act === 'wl' ? (on ? t('{0} will never be frozen', n) : t('{0} can be frozen again', n)) : (on ? t('{0} marked as a game', n) : t('{0} is no longer a game', n)));
  if (S.filter !== 'all') renderApps(); else { $('#cWl').textContent = S.apps.filter((x) => x.w).length; $('#cGame').textContent = S.apps.filter((x) => x.g).length; }
}

function suggestSheet() {
  const sug = SUGGEST.filter((p) => S.apps.some((a) => a.p === p && !a.w));
  openSheet(t('Protect these apps?'),
    `<p style="margin:0 0 12px">${t('These apps keep running in the background, so their notifications always arrive on time.')}</p>
     <ul class="pick-list">${sug.map((p) => `<li>${avatar(p)}${esc(nameOf(p))}</li>`).join('')}</ul>`,
    [{ label: t('Cancel'), kind: 'secondary' }, {
      label: t('Protect {0} apps', sug.length), onClick: async () => {
        const r = await api('wl-add', ...sug);
        closeSheet();
        if (r && r.ok) { S.apps.forEach((a) => { if (sug.includes(a.p)) a.w = 1; }); renderApps(); toast(t('{0} apps protected', sug.length)); }
        else toast(t('Could not save'));
      },
    }]);
}

/* ---------------- Settings ---------------- */
async function loadConf() {
  const c = await api('conf');
  if (!c || !c.ENABLED) return;
  S.conf = c; S.confOk = true;
  $('#masterSwitch').checked = c.ENABLED === '1';
  $$('.seg[data-key]').forEach((seg) => {
    const v = c[seg.dataset.key];
    $$('button', seg).forEach((b) => b.setAttribute('aria-checked', b.dataset.v === v));
  });
  $$('input[type="checkbox"][data-key]').forEach((i) => { i.checked = c[i.dataset.key] === '1'; });
  $$('input[type="range"][data-key]').forEach((i) => { if (c[i.dataset.key] != null) i.value = c[i.dataset.key]; rangeUI(i); });
  if (S.live) $('#methodHelp').textContent = t('Active: {0}. Auto picks the safest method for your device.', METHOD_TXT[S.live.method] || '—');
}
function rangeUI(i) {
  const p = (i.value - i.min) / (i.max - i.min) * 100;
  i.style.setProperty('--p', `${p}%`);
  const unit = i.dataset.unit || '';
  i.nextElementSibling.textContent = unit === '%' ? `${i.value}%` : `${i.value} ${t(unit)}`;
}
async function setConf(k, v, msg) {
  // Never save anything before the real settings are loaded (keeps UI defaults from being saved)
  if (!S.confOk) { await loadConf(); if (!S.confOk) { toast(t('Settings not loaded yet, try again')); return false; } }
  const r = await api('set', k, String(v));
  if (r && r.ok) { S.conf[k] = String(v); if (msg) toast(msg); return true; }
  toast(t('Could not save the setting')); return false;
}

/* ---------------- Theme ---------------- */
function applyTheme(t) {
  const light = t === 'light' || (t === 'auto' && matchMedia('(prefers-color-scheme: light)').matches);
  document.documentElement.dataset.theme = light ? 'light' : 'dark';
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.content = light ? '#eef2f6' : '#07090c';
  if (IS_APP && window.ryApp.setTheme) { try { window.ryApp.setTheme(light); } catch { /* older app version */ } }
  if (S.page === 'mon') drawCharts();
}
function themePref() { try { return localStorage.getItem('ry_theme') || 'auto'; } catch { return 'auto'; } }
function setTheme(v) {
  try { localStorage.setItem('ry_theme', v); } catch { /* storage disabled */ }
  applyTheme(v);
  $$('#themeSeg button').forEach((b) => b.setAttribute('aria-checked', b.dataset.v === v));
  toast(v === 'auto' ? t('Theme follows the system') : v === 'light' ? t('Light theme') : t('Dark theme'));
}

/* ---------------- Language ---------------- */
// The page is English; for Indonesian every static text and label is swapped once at start.
function translatePage() {
  if (LANG !== 'id') return;
  const walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  const norm = (s) => s.replace(/\s+/g, ' ').trim();
  while (walk.nextNode()) {
    const n = walk.currentNode, key = norm(n.nodeValue);
    if (!key || n.parentNode.nodeName === 'SCRIPT') continue;
    const x = window.RY_ID && window.RY_ID[key];
    if (x) n.nodeValue = n.nodeValue.replace(/^(\s*)[\s\S]*?(\s*)$/, (_, a, b) => a + x + b);
  }
  $$('[aria-label], [placeholder]').forEach((el) => ['aria-label', 'placeholder'].forEach((k) => {
    const v = el.getAttribute(k); if (v) el.setAttribute(k, t(v));
  }));
}
function setLang(v) {
  if (v === LANG) return;
  try { localStorage.setItem('ry_lang', v); } catch { return; }
  location.reload();
}

/* ---------------- Backup ---------------- */
async function doBackup() {
  const r = await api('backup');
  toast(r && r.ok ? t('Backup saved: {0}', r.file) : t((r && r.error) || 'Could not write the backup file'));
}
function askRestore() {
  openSheet(t('Restore the backup?'), `<p style="margin:0">${t('Your current settings, protected apps and games are replaced by the ones in {0}.', '<b>Download/RyOptimizer-backup.txt</b>')}</p>`,
    [{ label: t('Cancel'), kind: 'secondary' }, { label: t('Restore'), onClick: async () => {
      closeSheet();
      const r = await api('restore');
      if (!r || !r.ok) { toast(t((r && r.error) || 'Could not restore the backup')); return; }
      toast(r.skipped ? t('Restored {0} items, {1} invalid ones skipped', r.items, r.skipped) : t('Restored {0} items', r.items));
      S.sys = null;
      await Promise.all([loadConf(), loadApps(true)]);
    } }]);
}

/* ---------------- Games & tiles (app only) ---------------- */
// Android knows which apps are games. Send them to the module once per start; it skips
// the ones the user unmarked. In chunks, so a big library still fits in one command.
async function detectGames() {
  if (!IS_APP || typeof window.ryApp.games !== 'function' || S.conf.AUTO_GAME === '0') return;
  let list = [];
  try { list = JSON.parse(window.ryApp.games()); } catch { return; }
  const known = new Set(S.apps.filter((a) => a.g).map((a) => a.p));
  list = list.filter((p) => SAFE.test(p) && !known.has(p));
  let added = 0;
  for (let i = 0; i < list.length; i += 40) {
    const r = await api('game-auto', ...list.slice(i, i + 40));
    added += (r && r.added) || 0;
  }
  if (added) { toast(t(added === 1 ? '{0} new game detected' : '{0} new games detected', added)); loadApps(true); }
}
function addTile(name) {
  let ok = false;
  try { ok = window.ryApp.addTile(name); } catch { /* older app */ }
  if (!ok) toast(t('Edit your Quick Settings panel and drag the tile in'));
}

/* ---------------- App: root service status ---------------- */
function setBridgeDown(down) {
  const b = $('#bridgeBanner');
  if (b) b.hidden = !down;
}

/* Opened from a root manager: if the Ry Optimizer app is installed, open the app instead. */
async function redirectToApp() {
  if (!HAS_KSU) return false;
  try { if (localStorage.getItem('ry_stay_webui') === '1') return false; } catch { /* ignore */ }
  const has = await exec(`pm path ${APP_PKG} 2>/dev/null`, 6000);
  if (!/package:/.test(has.stdout)) return false;
  const r = await exec(`sh ${CTL} bridge >/dev/null 2>&1; am start -n ${APP_PKG}/.MainActivity 2>&1`, 8000);
  if (/Error|Exception/.test(r.stdout)) return false;
  if (typeof window.ksu.exit === 'function') { window.ksu.exit(); return true; }
  return false;
}

/* ---------------- Actions ---------------- */
async function startDaemon(silent) {
  const b = $('#btnStart');
  if (b.classList.contains('is-busy')) return;
  b.classList.add('is-busy');
  $('#daemonText').textContent = t('Starting…');
  const r = await api('start');
  b.classList.remove('is-busy');
  if (r && r.ok) { if (!silent) toast(t('Daemon is running')); }
  else toast(t((r && r.error) || 'Could not start the daemon. Open Settings › View log'));
  S.polling = false; poll();
}

async function runClean(btn, type) {
  if (btn.classList.contains('is-busy')) return;
  btn.classList.add('is-busy'); btn.setAttribute('aria-busy', 'true');
  const t0 = Date.now();
  const r = await api(type);
  await new Promise((res) => setTimeout(res, Math.max(0, 700 - (Date.now() - t0))));
  btn.classList.remove('is-busy'); btn.removeAttribute('aria-busy');
  if (!r || !r.ok) { toast(t((r && r.error) || 'Cleaning failed')); return; }
  if (type === 'ram') {
    const x = r.ram;
    openSheet(t('RAM cleared'), resultHTML(x.freed, t('freed'), [
      [fmtKB(x.after), t('RAM available')], [x.killed, t('background apps stopped')]]), [{ label: 'OK' }]);
  } else {
    const x = r.cache;
    openSheet(t('Cache cleared'), resultHTML(x.freed, t('of storage freed'), [
      [fmtKB(x.after), t('free storage')], [t('Safe'), t('protected apps untouched')]]), [{ label: 'OK' }]);
  }
  poll();
}
function resultHTML(kb, sub, grid) {
  const txt = fmtKB(kb).split(' ');
  return `<div class="result"><div class="check-burst"><svg class="ic" aria-hidden="true"><use href="#i-check"/></svg></div>
    <div class="result-big">+${txt[0]}<small>${txt[1]}</small></div><p class="result-sub">${sub}</p>
    <div class="result-grid">${grid.map(([b, s]) => `<div><b>${esc(b)}</b><span>${esc(s)}</span></div>`).join('')}</div></div>`;
}

async function showLog() {
  const txt = await ctl('log', '200');
  openSheet(t('Daemon log'), `<pre class="log-box">${esc(txt || t('Log is empty.'))}</pre>`, [
    { label: t('Clear log'), kind: 'secondary', onClick: async () => { await ctl('clearlog'); closeSheet(); toast(t('Log cleared')); } },
    { label: t('Close') },
  ]);
  const b = $('#sheetBody'); b.scrollTop = b.scrollHeight;
}

/* ---------------- Wiring ---------------- */
function buildTicks() {
  const g = $('#coreTicks'); let h = '';
  for (let i = 0; i < 48; i++) {
    const a = i / 48 * Math.PI * 2, r1 = 42, r2 = i % 4 ? 44 : 46;
    h += `<line x1="${60 + r1 * Math.cos(a)}" y1="${60 + r1 * Math.sin(a)}" x2="${60 + r2 * Math.cos(a)}" y2="${60 + r2 * Math.sin(a)}"/>`;
  }
  g.innerHTML = h;
}

function wire() {
  $$('.tabbar button').forEach((b) => b.addEventListener('click', () => go(b.dataset.page)));
  $('.tabbar').addEventListener('keydown', (e) => {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
    const tabs = $$('.tabbar button'), i = tabs.indexOf(document.activeElement);
    if (i < 0) return;
    const n = tabs[(i + (e.key === 'ArrowRight' ? 1 : tabs.length - 1)) % tabs.length];
    n.focus(); go(n.dataset.page);
  });

  $('#masterSwitch').addEventListener('change', async (e) => {
    const on = e.target.checked;
    if (await setConf('ENABLED', on ? 1 : 0, on ? t('Focus Mode on') : t('Focus Mode paused, everything thawed'))) setTimeout(poll, 900);
    else e.target.checked = !on;
  });

  $('#actRam').addEventListener('click', (e) => runClean(e.currentTarget, 'ram'));
  $('#actCache').addEventListener('click', (e) => runClean(e.currentTarget, 'cache'));
  $('#actFreeze').addEventListener('click', async () => {
    const r = await api('freeze-now');
    toast(r && r.ok ? t('Freezing all background apps…') : t((r && r.error) || 'Daemon is not responding'));
    setTimeout(poll, 1200);
  });
  $('#actThaw').addEventListener('click', async () => {
    const r = await api('thaw-now');
    toast(r && r.ok ? t('Thawed. Freezing again after {0} seconds', S.conf.GRACE || 8) : t((r && r.error) || 'Daemon is not responding'));
    setTimeout(poll, 1200);
  });

  $('#appSearch').addEventListener('input', debounce((e) => { S.query = e.target.value; renderApps(); }, 120));
  $('#appFilters').addEventListener('click', (e) => {
    const c = e.target.closest('.chip'); if (!c) return;
    S.filter = c.dataset.f;
    $$('.chip').forEach((x) => { const on = x === c; x.classList.toggle('is-on', on); x.setAttribute('aria-pressed', on); });
    renderApps();
    if (S.filter === 'sys') loadSys();
  });
  $('#appList').addEventListener('click', (e) => {
    const b = e.target.closest('.tbtn'); if (!b) return;
    const p = b.closest('.app').dataset.p;
    if (b.dataset.act === 'sys') toggleSys(p); else toggleApp(p, b.dataset.act, b);
  });
  $('#suggestBtn').addEventListener('click', suggestSheet);

  $('#themeSeg').addEventListener('click', (e) => {
    const b = e.target.closest('button'); if (b) setTheme(b.dataset.v);
  });
  $('#langSeg').addEventListener('click', (e) => {
    const b = e.target.closest('button'); if (b) setLang(b.dataset.v);
  });
  $('#btnBackup').addEventListener('click', doBackup);
  $('#btnRestore').addEventListener('click', askRestore);
  $('#tileRow').hidden = !IS_APP;
  $('#tileFocus').addEventListener('click', () => addTile('focus'));
  $('#tileBoost').addEventListener('click', () => addTile('boost'));
  const stay = $('#stayWebui');
  stay.closest('.row').hidden = !HAS_KSU;
  try { stay.checked = localStorage.getItem('ry_stay_webui') === '1'; } catch { /* ignore */ }
  stay.addEventListener('change', () => {
    try { localStorage.setItem('ry_stay_webui', stay.checked ? '1' : '0'); } catch { /* ignore */ }
    toast(stay.checked ? t('Staying in this WebUI') : t('The Ry Optimizer app will open automatically'));
  });
  $$('.seg[data-key]').forEach((seg) => {
    seg.addEventListener('click', async (e) => {
      const b = e.target.closest('button'); if (!b || b.disabled) return;
      const prev = $('[aria-checked="true"]', seg);
      $$('button', seg).forEach((x) => x.setAttribute('aria-checked', x === b));
      if (!(await setConf(seg.dataset.key, b.dataset.v, t('Setting saved'))) && prev) {
        $$('button', seg).forEach((x) => x.setAttribute('aria-checked', x === prev));
      }
    });
    seg.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
      const bs = $$('button:not(:disabled)', seg), i = bs.indexOf(document.activeElement);
      if (i < 0) return;
      e.preventDefault();
      const n = bs[(i + (e.key === 'ArrowRight' ? 1 : bs.length - 1)) % bs.length];
      n.focus(); n.click();
    });
  });
  $$('input[type="checkbox"][data-key]').forEach((i) => i.addEventListener('change', async () => {
    if (!(await setConf(i.dataset.key, i.checked ? 1 : 0, t('Setting saved')))) i.checked = !i.checked;
  }));
  $$('input[type="range"][data-key]').forEach((i) => {
    i.addEventListener('input', () => rangeUI(i));
    i.addEventListener('change', () => setConf(i.dataset.key, i.value, t('Setting saved')));
  });

  $('#btnStart').addEventListener('click', () => startDaemon(false));
  $('#btnRestart').addEventListener('click', async (e) => {
    const b = e.currentTarget;
    if (b.classList.contains('is-busy')) return;
    b.classList.add('is-busy');
    toast(t('Restarting daemon…'));
    const r = await api('restart');
    b.classList.remove('is-busy');
    toast(r && r.ok ? t('Daemon is running again') : t((r && r.error) || 'Restart failed, check the log'));
    poll();
  });
  $('#btnLog').addEventListener('click', showLog);
  $('#btnStop').addEventListener('click', () => openSheet(t('Stop the daemon?'),
    `<p style="margin:0">${t('All apps are thawed, and the game profile and kernel tweaks are restored to their original values. The daemon starts again after a reboot, or when you tap Restart daemon.')}</p>`,
    [{ label: t('Cancel'), kind: 'secondary' }, {
      label: t('Stop'), danger: true, onClick: async () => { closeSheet(); toast(t('Stopping…')); await api('stop'); toast(t('Daemon stopped')); poll(); },
    }]));

  $('#sheetClose').addEventListener('click', closeSheet);
  $('#scrim').addEventListener('click', closeSheet);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !$('#sheet').hidden) closeSheet(); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });
  window.addEventListener('resize', debounce(() => { if (S.page === 'mon') drawCharts(); }, 150));
  matchMedia('(prefers-color-scheme: light)').addEventListener?.('change', () => { if (themePref() === 'auto') applyTheme('auto'); });
}

async function init() {
  translatePage();
  applyTheme(themePref());
  $$('#langSeg button').forEach((b) => b.setAttribute('aria-checked', b.dataset.v === LANG));
  $$('#themeSeg button').forEach((b) => b.setAttribute('aria-checked', b.dataset.v === themePref()));
  if (await redirectToApp()) return;
  buildTicks();
  wire();
  const start = (location.hash || '#home').slice(1);
  const [info] = await Promise.all([api('info'), loadConf()]);
  S.info = info; renderInfo();
  await loadApps(true);
  await poll();
  setTimeout(poll, 600);
  detectGames();
  // Home refreshes every 3 s, Monitor every 2 s (charts); nothing runs while hidden
  setInterval(() => { S.tick++; if (S.tick % (S.page === 'mon' ? 2 : 3) === 0) poll(); }, 1000);
  if (['apps', 'mon', 'set'].includes(start)) go(start);
}

/* ---------------- Demo data (browser without root) ---------------- */
const Mock = (() => {
  const conf = { ENABLED: '1', FREEZE_MODE: 'always', FREEZE_METHOD: 'auto', GRACE: '8', TICK: '4', PROTECT_MEDIA: '1', PROTECT_FGS: '0', THAW_INTERVAL: '0', GAME_PROFILE: 'balanced', GAME_BOOST_RAM: '1', KERNEL_TWEAK: '1', AUTO_RAM: '1', RAM_THRESHOLD: '15', AUTO_CACHE_HOURS: '12', THERMAL_LIMIT: '43', AUTO_GAME: '1' };
  const pk = ['com.whatsapp', 'com.instagram.android', 'com.facebook.katana', 'com.discord', 'org.telegram.messenger', 'com.zhiliaoapp.musically',
    'com.spotify.music', 'com.mobile.legends', 'com.dts.freefireth', 'com.tencent.ig', 'com.shopee.id', 'com.tokopedia.tkpd', 'com.gojek.app',
    'com.grabtaxi.passenger', 'id.dana', 'com.netflix.mediaclient', 'com.termux', 'com.miHoYo.GenshinImpact', 'com.twitter.android',
    'com.canva.editor', 'com.duolingo', 'com.bca', 'id.co.bri.brimo', 'com.mi.android.globalFileexplorer', 'com.roblox.client', 'com.truecaller'];
  const wl = new Set(['com.termux']), games = new Set(['com.mobile.legends', 'com.dts.freefireth', 'com.tencent.ig', 'com.miHoYo.GenshinImpact', 'com.roblox.client']);
  const running = new Set(pk.filter((_, i) => i % 3 !== 2));
  const sys = [['com.google.android.youtube', 1, 0], ['com.android.chrome', 0, 0], ['com.google.android.apps.maps', 0, 0], ['com.google.android.apps.photos', 0, 1]];
  let frozen = new Set(['com.instagram.android', 'com.facebook.katana', 'com.zhiliaoapp.musically', 'com.shopee.id', 'com.tokopedia.tkpd', 'com.gojek.app', 'com.netflix.mediaclient', 'com.canva.editor', 'com.duolingo']);
  let stat = [180000, 2000, 90000, 900000, 3000, 0, 1200, 0], avail = 3400000, temp = 41000, tot = { ram: 1824000, cache: 3120000 }, t = 0;
  const visible = ['com.whatsapp'];
  const ok = '{"ok":true}';
  return {
    run(a) {
      const [c, ...r] = a;
      switch (c) {
        case 'conf': return JSON.stringify(conf);
        case 'set': conf[r[0]] = r[1]; return ok;
        case 'info': return JSON.stringify({ model: 'Demo Phone', brand: 'Browser', android: '14', sdk: 34, kernel: '5.15.123-android14-ry', soc: 'SM8550', root: 'KernelSU Next', version: 'v1.2.0', maxfreq: [2016000, 2016000, 2016000, 2803000, 2803000, 2803000, 2803000, 3187000], support: { am: 1, cgroup: 1 } });
        case 'apps': return JSON.stringify(pk.map((p) => ({ p, w: +wl.has(p), g: +games.has(p), f: +frozen.has(p), r: +running.has(p), s: 0 })));
        case 'wl-add': r.forEach((p) => { wl.add(p); frozen.delete(p); }); return ok;
        case 'wl-del': r.forEach((p) => wl.delete(p)); return ok;
        case 'game-add': r.forEach((p) => games.add(p)); return ok;
        case 'game-del': r.forEach((p) => games.delete(p)); return ok;
        case 'sysapps': return JSON.stringify(sys.map(([p, z, s]) => ({ p, z, f: z, r: 1, s })));
        case 'sys-add': case 'sys-del': sys.forEach((x) => { if (r.includes(x[0])) x[1] = +(c === 'sys-add'); }); return ok;
        case 'backup': return '{"ok":true,"file":"Download/RyOptimizer-backup.txt","items":41}';
        case 'restore': return '{"ok":true,"items":41,"skipped":0}';
        case 'freeze-now': running.forEach((p) => { if (!wl.has(p) && !visible.includes(p)) frozen.add(p); }); return ok;
        case 'thaw-now': frozen = new Set(); return ok;
        case 'ram': { const f = 600000 + Math.random() * 500000; avail += f; tot.ram += f; return JSON.stringify({ ok: true, type: 'ram', ram: { before: avail - f, after: avail, freed: Math.round(f), killed: 11 } }); }
        case 'cache': { const f = 400000 + Math.random() * 900000; tot.cache += f; return JSON.stringify({ ok: true, type: 'cache', cache: { before: 52000000, after: 52000000 + f, freed: Math.round(f) } }); }
        case 'log': return '12-07 10:01:22 Daemon started (pid 4821, method am, mode always)\n12-07 10:01:30 Froze 14 processes\n12-07 10:04:02 Game detected: com.mobile.legends (profile balanced)\n12-07 10:04:02 Froze 3 processes';
        case 'live': {
          t++;
          const busy = 600 + Math.random() * 700;
          stat = [stat[0] + busy, stat[1] + 5, stat[2] + busy * .4, stat[3] + 1400 - busy * .6, stat[4] + 4, 0, stat[6] + 3, 0];
          avail = clamp(avail + (Math.random() - .55) * 90000, 1200000, 5600000);
          temp = clamp(temp + (Math.random() - .45) * 1400, 36000, 68000);
          const on = conf.ENABLED === '1' && conf.FREEZE_MODE !== 'off';
          return JSON.stringify({
            daemon: 1, enabled: +conf.ENABLED, mode: conf.FREEZE_MODE, method: 'am',
            mem: { MemTotal: 7864320, MemAvailable: Math.round(avail), SwapTotal: 4194304, SwapFree: 2900000, Cached: 1900000, Buffers: 60000 },
            cpu: stat.map(Math.round), freq: [1785600, 1785600, 1324800, 2803200, 2419200, 2803200, 1996800, 3187200].map((f) => Math.round(f * (.55 + Math.random() * .45))),
            temp: Math.round(temp), bat: { cap: 78, temp: 352, status: 'Discharging', cur: -684000, volt: 4012000 }, gpu: Math.round(40 + Math.random() * 40),
            frozen: on ? [...frozen] : [], frozenPids: on ? frozen.size * 2 + 3 : 0, visible, game: '', uptime: 86400 + t * 2, load: '3.42', totals: tot,
          });
        }
        default: return ok;
      }
    },
  };
})();

init();

/* Android back button (app): close the sheet, then go Home, then exit */
window.ryBack = () => {
  if (!$('#sheet').hidden) { closeSheet(); return true; }
  if (S.page !== 'home') { go('home'); return true; }
  return false;
};
