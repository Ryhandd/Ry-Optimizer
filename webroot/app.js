/* Ry Optimizer WebUI
 * Berjalan di WebUI KernelSU / KSU Next / SukiSU / APatch / WebUI X / MMRL (API global `ksu`).
 * Di browser biasa otomatis memakai data demo agar tampilan bisa dicek.
 */
'use strict';

const CTL = '/data/adb/modules/ry_optimizer/scripts/ctl.sh';
const HAS_KSU = typeof window.ksu !== 'undefined' && typeof window.ksu.exec === 'function';
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const SAFE = /^[A-Za-z0-9_.]+$/;

/* ---------------- Shell bridge ---------------- */
let cbSeq = 0;
function exec(cmd, timeout = 20000) {
  return new Promise((resolve) => {
    const name = `__ry_${Date.now()}_${cbSeq++}`;
    let done = false;
    const finish = (r) => { if (done) return; done = true; clearTimeout(timer); resolve(r); };
    // Kalau manager tidak pernah memanggil callback, jangan biarkan UI macet
    const timer = setTimeout(() => { window[name] = () => { delete window[name]; }; finish({ code: 124, stdout: '', stderr: 'timeout' }); }, timeout);
    window[name] = (code, stdout, stderr) => {
      delete window[name];
      finish({ code, stdout: stdout || '', stderr: stderr || '' });
    };
    try { window.ksu.exec(cmd, '{}', name); }
    catch (e) { delete window[name]; finish({ code: 1, stdout: '', stderr: String(e) }); }
  });
}
// Perintah berat (bersih cache, stop) butuh waktu lebih lama
const SLOW = new Set(['ram', 'cache', 'all', 'stop', 'restart', 'start', 'freeze-now', 'thaw-now']);

async function ctl(...args) {
  if (!args.every((a) => SAFE.test(String(a)))) throw new Error('argumen tidak valid');
  if (!HAS_KSU) return Mock.run(args);
  const r = await exec(`sh ${CTL} ${args.join(' ')}`, SLOW.has(args[0]) ? 180000 : 20000);
  return r.stdout.trim();
}
async function api(...args) {
  let out = '';
  try { out = await ctl(...args); } catch { return null; }
  try { return JSON.parse(out); } catch { /* ambil baris JSON terakhir kalau ada teks lain */ }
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
  if (!need.length || !HAS_KSU || typeof window.ksu.getPackagesInfo !== 'function') return;
  try {
    const raw = window.ksu.getPackagesInfo(JSON.stringify(need));
    const arr = typeof raw === 'string' ? JSON.parse(raw) : raw;
    (arr || []).forEach((i) => { if (i && i.packageName && i.appLabel) labels[i.packageName] = i.appLabel; });
  } catch { /* API belum ada di manager ini: pakai nama dari package */ }
}

function avatar(p, cls = '') {
  const n = nameOf(p);
  const icon = HAS_KSU ? `<img src="ksu://icon/${esc(p)}" alt="" loading="lazy" onerror="this.remove()">` : '';
  return `<span class="avatar ${cls}" style="--h:${hue(p)}" aria-hidden="true">${esc(n.charAt(0).toUpperCase())}${icon}</span>`;
}

/* ---------------- Toast & sheet ---------------- */
let toastT;
function toast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.classList.add('show');
  clearTimeout(toastT);
  toastT = setTimeout(() => t.classList.remove('show'), 2600);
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
  hist: { cpu: [], temp: [], ram: [] }, polling: false, appsAt: 0,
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
const MODE_TXT = { always: 'Selalu', game: 'Saat game', off: 'Mati' };
const METHOD_TXT = { am: 'ActivityManager', cgroup: 'cgroup v2', signal: 'SIGSTOP' };
const PROFILE_TXT = { off: 'Tanpa profil', balanced: 'Seimbang', max: 'Maksimal' };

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
  // CPU dari selisih /proc/stat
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
  const t = Math.round(tempC(d.temp));
  if (hadPrev) push('cpu', S.cpu);
  push('ram', ram); push('temp', t);

  const running = d.daemon === 1, enabled = d.enabled === 1 && d.mode !== 'off';
  $('#btnStart').hidden = running;
  // Daemon mati padahal tidak di-stop pengguna: nyalakan otomatis sekali
  if (!running && !d.stopped && !S.autoStarted) { S.autoStarted = true; startDaemon(true); }
  const pill = $('#daemonPill');
  pill.className = 'daemon-pill ' + (!running ? 'off' : enabled ? 'on' : 'paused');
  $('#daemonText').textContent = !running ? 'Daemon mati' : enabled ? 'Aktif' : 'Dijeda';

  const game = d.game || '';
  document.body.classList.toggle('is-game', !!game && running);
  $('#hero').classList.toggle('is-off', !enabled || !running);
  const sw = $('#masterSwitch');
  if (document.activeElement !== sw) sw.checked = d.enabled === 1;
  $('#heroTitle').textContent = !running ? 'Daemon belum berjalan'
    : !enabled ? 'Mode Fokus dijeda' : game ? 'Semua tenaga untuk game' : 'Hanya aplikasi aktif yang bekerja';

  const fz = d.frozen || [];
  animateNum($('#frozenCount'), fz.length);
  const runCount = Math.max(fz.length, S.apps.filter((a) => a.r).length, 1);
  $('#coreFill').style.strokeDashoffset = 326.7 * (1 - clamp(fz.length / runCount, 0, 1));

  const fg = (d.visible || [])[0];
  $('#fgApp').innerHTML = fg ? `${avatar(fg)}<span>${esc(nameOf(fg))}</span>` : '<span class="muted">Sistem / Launcher</span>';
  if (d.visible && d.visible.length > 1) $('#fgApp').insertAdjacentHTML('beforeend', `<span class="muted">+${d.visible.length - 1}</span>`);
  $('#modeText').textContent = MODE_TXT[d.mode] || '—';
  $('#methodText').textContent = METHOD_TXT[d.method] || '—';
  $('#subtitle').textContent = game ? `Game: ${nameOf(game)}` : `${fz.length} aplikasi dibekukan`;

  const gb = $('#gameBanner');
  gb.hidden = !(game && running);
  if (game) { $('#gameName').textContent = nameOf(game); $('#gameProfile').textContent = PROFILE_TXT[S.conf.GAME_PROFILE] || 'Seimbang'; }

  $('#cpuVal').innerHTML = `${S.cpu}<small>%</small>`;
  setRing('cpu', S.cpu, S.cpu > 85 ? 'hot' : S.cpu > 65 ? 'warn' : '');
  $('#ramVal').innerHTML = `${ram}<small>%</small>`;
  setRing('ram', ram, ram > 88 ? 'hot' : ram > 72 ? 'warn' : '');
  $('#tempVal').innerHTML = `${t || '–'}<small>°C</small>`;
  setRing('temp', clamp((t - 20) / 70 * 100, 0, 100), t > 70 ? 'hot' : t > 55 ? 'warn' : '');

  const b = d.bat || {};
  const charging = /charg/i.test(b.status) && !/dis|not/i.test(b.status);
  const fill = $('#batFill');
  fill.style.width = `${clamp(b.cap, 0, 100)}%`;
  fill.className = charging ? 'chg' : b.cap <= 15 ? 'low' : '';
  $('#batPct').textContent = `${b.cap}%`;
  let ma = Math.abs(Number(b.cur) || 0); if (ma > 20000) ma /= 1000;
  const bt = tempC(b.temp);
  $('#batMeta').textContent = `${charging ? 'Mengisi' : 'Baterai'} · ${Math.round(ma)} mA · ${bt.toFixed(1)}°C`;

  $('#totRam').textContent = fmtKB(d.totals && d.totals.ram);
  $('#totCache').textContent = fmtKB(d.totals && d.totals.cache);
}

function animateNum(el, to) {
  const from = Number(el.textContent) || 0;
  if (from === to) return;
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) { el.textContent = to; return; }
  const t0 = performance.now(), dur = 450;
  const step = (t) => {
    const k = Math.min(1, (t - t0) / dur), e = 1 - Math.pow(1 - k, 3);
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
    ['Total', fmtKB(m.MemTotal)], ['Tersedia', fmtKB(m.MemAvailable)], ['Cached', fmtKB((m.Cached || 0) + (m.Buffers || 0))],
    ['Swap / ZRAM', m.SwapTotal ? `${fmtKB(m.SwapTotal - m.SwapFree)} / ${fmtKB(m.SwapTotal)}` : 'tidak ada'],
    ['Load average', d.load], ['Uptime', uptime(d.uptime)],
  ].map(([k, v]) => `<dt>${k}</dt><dd>${esc(v)}</dd>`).join('');

  const fz = d.frozen || [];
  $('#frzPids').textContent = `${d.frozenPids || 0} proses`;
  $('#frzList').innerHTML = fz.length
    ? fz.map((p) => `<li>${avatar(p)}<span>${esc(nameOf(p))}</span></li>`).join('')
    : '<li class="none">Belum ada aplikasi yang dibekukan.</li>';
}
function uptime(s) {
  s = Number(s) || 0;
  const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
  return `${d ? d + ' hari ' : ''}${h} jam ${m} mnt`;
}
function renderInfo() {
  const i = S.info; if (!i) return;
  $('#verText').textContent = i.version || '';
  $('#devKv').innerHTML = [
    ['Perangkat', `${i.brand} ${i.model}`], ['Android', `${i.android} (API ${i.sdk})`], ['SoC', i.soc || '—'],
    ['Kernel', i.kernel], ['Root', i.root], ['Modul', i.version],
    ['Freezer AM', i.support.am ? 'didukung' : 'tidak'], ['cgroup v2 freezer', i.support.cgroup ? 'didukung' : 'tidak'],
  ].map(([k, v]) => `<dt>${k}</dt><dd>${esc(v)}</dd>`).join('');
  const am = $('.seg[data-key="FREEZE_METHOD"] [data-v="am"]'), cg = $('.seg[data-key="FREEZE_METHOD"] [data-v="cgroup"]');
  am.disabled = !i.support.am; cg.disabled = !i.support.cgroup;
}

/* ---------------- Apps ---------------- */
async function loadApps(silent) {
  const list = await api('apps');
  if (!Array.isArray(list)) { if (!silent) toast('Gagal memuat daftar aplikasi'); return; }
  S.appsAt = Date.now();
  resolveLabels(list.map((a) => a.p));
  S.apps = list.sort((a, b) => nameOf(a.p).localeCompare(nameOf(b.p), 'id', { sensitivity: 'base' }));
  if (S.page === 'apps') renderApps();
}

function renderApps() {
  const q = S.query.trim().toLowerCase();
  const f = S.filter;
  const all = S.apps;
  $('#cAll').textContent = all.length;
  $('#cRun').textContent = all.filter((a) => a.r).length;
  $('#cFrz').textContent = all.filter((a) => a.f).length;
  $('#cWl').textContent = all.filter((a) => a.w).length;
  $('#cGame').textContent = all.filter((a) => a.g).length;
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
      a.f ? '<span class="tag frz">Beku</span>' : a.r ? '<span class="tag run">Berjalan</span>' : '',
      a.s ? '<span class="tag sys">Dilindungi sistem</span>' : '',
    ].join('');
    return `<li class="app" data-p="${esc(a.p)}">
      ${avatar(a.p)}
      <div class="app-main"><span class="app-name">${esc(n)}</span><span class="app-pkg">${esc(a.p)}</span>${tags ? `<div class="app-tags">${tags}</div>` : ''}</div>
      <div class="app-btns">
        <button class="tbtn wl" data-act="wl" aria-pressed="${!!a.w}" aria-label="Kecualikan ${esc(n)} dari pembekuan"><svg class="ic" aria-hidden="true"><use href="#i-shield"/></svg></button>
        <button class="tbtn gm" data-act="game" aria-pressed="${!!a.g}" aria-label="Tandai ${esc(n)} sebagai game"><svg class="ic" aria-hidden="true"><use href="#i-game"/></svg></button>
      </div></li>`;
  }).join('');

  const sug = SUGGEST.filter((p) => all.some((a) => a.p === p && !a.w));
  const sb = $('#suggestBtn');
  sb.hidden = sug.length === 0 || f !== 'all' || !!q;
  if (sug.length) $('#suggestText').textContent = `${sug.length} terpasang: ${sug.slice(0, 3).map(nameOf).join(', ')}${sug.length > 3 ? ', …' : ''}`;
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
    toast('Gagal menyimpan'); return;
  }
  const n = nameOf(p);
  toast(act === 'wl' ? (on ? `${n} tidak akan dibekukan` : `${n} bisa dibekukan lagi`) : (on ? `${n} ditandai sebagai game` : `${n} bukan game lagi`));
  if (S.filter !== 'all') renderApps(); else { $('#cWl').textContent = S.apps.filter((x) => x.w).length; $('#cGame').textContent = S.apps.filter((x) => x.g).length; }
}

function suggestSheet() {
  const sug = SUGGEST.filter((p) => S.apps.some((a) => a.p === p && !a.w));
  openSheet('Kecualikan aplikasi ini?',
    `<p style="margin:0 0 12px">Aplikasi berikut akan tetap berjalan di latar, jadi notifikasinya selalu masuk tepat waktu.</p>
     <ul class="pick-list">${sug.map((p) => `<li>${avatar(p)}${esc(nameOf(p))}</li>`).join('')}</ul>`,
    [{ label: 'Batal', kind: 'secondary' }, {
      label: `Kecualikan ${sug.length} aplikasi`, onClick: async () => {
        const r = await api('wl-add', ...sug);
        closeSheet();
        if (r && r.ok) { S.apps.forEach((a) => { if (sug.includes(a.p)) a.w = 1; }); renderApps(); toast(`${sug.length} aplikasi dikecualikan`); }
        else toast('Gagal menyimpan');
      },
    }]);
}

/* ---------------- Settings ---------------- */
async function loadConf() {
  const c = await api('conf');
  if (!c) return;
  S.conf = c;
  $('#masterSwitch').checked = c.ENABLED === '1';
  $$('.seg').forEach((seg) => {
    const v = c[seg.dataset.key];
    $$('button', seg).forEach((b) => b.setAttribute('aria-checked', b.dataset.v === v));
  });
  $$('input[type="checkbox"][data-key]').forEach((i) => { i.checked = c[i.dataset.key] === '1'; });
  $$('input[type="range"][data-key]').forEach((i) => { if (c[i.dataset.key] != null) i.value = c[i.dataset.key]; rangeUI(i); });
  if (S.live) $('#methodHelp').textContent = `Aktif: ${METHOD_TXT[S.live.method] || '—'}. Auto memilih cara paling aman untuk perangkatmu.`;
}
function rangeUI(i) {
  const p = (i.value - i.min) / (i.max - i.min) * 100;
  i.style.setProperty('--p', `${p}%`);
  const unit = i.dataset.unit || '';
  i.nextElementSibling.textContent = unit === '%' ? `${i.value}%` : `${i.value} ${unit}`;
}
async function setConf(k, v, msg) {
  const r = await api('set', k, String(v));
  if (r && r.ok) { S.conf[k] = String(v); if (msg) toast(msg); return true; }
  toast('Gagal menyimpan setelan'); return false;
}

/* ---------------- Actions ---------------- */
async function startDaemon(silent) {
  const b = $('#btnStart');
  if (b.classList.contains('is-busy')) return;
  b.classList.add('is-busy');
  $('#daemonText').textContent = 'Menyalakan…';
  const r = await api('start');
  b.classList.remove('is-busy');
  if (r && r.ok) { if (!silent) toast('Daemon berjalan'); }
  else toast((r && r.error) || 'Daemon gagal dijalankan. Buka Setelan › Lihat log');
  S.polling = false; poll();
}

async function runClean(btn, type) {
  if (btn.classList.contains('is-busy')) return;
  btn.classList.add('is-busy'); btn.setAttribute('aria-busy', 'true');
  const t0 = Date.now();
  const r = await api(type);
  await new Promise((res) => setTimeout(res, Math.max(0, 700 - (Date.now() - t0))));
  btn.classList.remove('is-busy'); btn.removeAttribute('aria-busy');
  if (!r || !r.ok) { toast((r && r.error) || 'Gagal membersihkan'); return; }
  if (type === 'ram') {
    const x = r.ram;
    openSheet('RAM dibersihkan', resultHTML(x.freed, 'dibebaskan', [
      [fmtKB(x.after), 'RAM tersedia'], [x.killed, 'aplikasi latar dihentikan']]), [{ label: 'Oke' }]);
  } else {
    const x = r.cache;
    openSheet('Cache dibersihkan', resultHTML(x.freed, 'ruang kosong bertambah', [
      [fmtKB(x.after), 'penyimpanan kosong'], ['Dalam', 'tanpa dalvik-cache']]), [{ label: 'Oke' }]);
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
  const t = await ctl('log', '200');
  openSheet('Log daemon', `<pre class="log-box">${esc(t || 'Log kosong.')}</pre>`, [
    { label: 'Hapus log', kind: 'secondary', onClick: async () => { await ctl('clearlog'); closeSheet(); toast('Log dihapus'); } },
    { label: 'Tutup' },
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
    if (await setConf('ENABLED', on ? 1 : 0, on ? 'Mode Fokus aktif' : 'Mode Fokus dijeda, semua dicairkan')) setTimeout(poll, 900);
    else e.target.checked = !on;
  });

  $('#actRam').addEventListener('click', (e) => runClean(e.currentTarget, 'ram'));
  $('#actCache').addEventListener('click', (e) => runClean(e.currentTarget, 'cache'));
  $('#actFreeze').addEventListener('click', async () => {
    const r = await api('freeze-now');
    toast(r && r.ok ? 'Membekukan semua aplikasi latar…' : (r && r.error) || 'Daemon tidak merespons');
    setTimeout(poll, 1200);
  });
  $('#actThaw').addEventListener('click', async () => {
    const r = await api('thaw-now');
    toast(r && r.ok ? `Dicairkan. Beku lagi setelah ${S.conf.GRACE || 8} detik` : (r && r.error) || 'Daemon tidak merespons');
    setTimeout(poll, 1200);
  });

  $('#appSearch').addEventListener('input', debounce((e) => { S.query = e.target.value; renderApps(); }, 120));
  $('#appFilters').addEventListener('click', (e) => {
    const c = e.target.closest('.chip'); if (!c) return;
    S.filter = c.dataset.f;
    $$('.chip').forEach((x) => { const on = x === c; x.classList.toggle('is-on', on); x.setAttribute('aria-pressed', on); });
    renderApps();
  });
  $('#appList').addEventListener('click', (e) => {
    const b = e.target.closest('.tbtn'); if (!b) return;
    toggleApp(b.closest('.app').dataset.p, b.dataset.act, b);
  });
  $('#suggestBtn').addEventListener('click', suggestSheet);

  $$('.seg').forEach((seg) => {
    seg.addEventListener('click', async (e) => {
      const b = e.target.closest('button'); if (!b || b.disabled) return;
      const prev = $('[aria-checked="true"]', seg);
      $$('button', seg).forEach((x) => x.setAttribute('aria-checked', x === b));
      if (!(await setConf(seg.dataset.key, b.dataset.v, 'Setelan disimpan')) && prev) {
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
    if (!(await setConf(i.dataset.key, i.checked ? 1 : 0, 'Setelan disimpan'))) i.checked = !i.checked;
  }));
  $$('input[type="range"][data-key]').forEach((i) => {
    i.addEventListener('input', () => rangeUI(i));
    i.addEventListener('change', () => setConf(i.dataset.key, i.value, 'Setelan disimpan'));
  });

  $('#btnStart').addEventListener('click', () => startDaemon(false));
  $('#btnRestart').addEventListener('click', async (e) => {
    const b = e.currentTarget;
    if (b.classList.contains('is-busy')) return;
    b.classList.add('is-busy');
    toast('Merestart daemon…');
    const r = await api('restart');
    b.classList.remove('is-busy');
    toast(r && r.ok ? 'Daemon berjalan lagi' : (r && r.error) || 'Restart gagal, lihat log');
    poll();
  });
  $('#btnLog').addEventListener('click', showLog);
  $('#btnStop').addEventListener('click', () => openSheet('Hentikan daemon?',
    '<p style="margin:0">Semua aplikasi dicairkan, profil game dan tweak kernel dikembalikan ke nilai asli. Daemon akan aktif lagi setelah reboot, atau tekan Restart daemon.</p>',
    [{ label: 'Batal', kind: 'secondary' }, {
      label: 'Stop', danger: true, onClick: async () => { closeSheet(); toast('Menghentikan…'); await api('stop'); toast('Daemon dihentikan'); poll(); },
    }]));

  $('#sheetClose').addEventListener('click', closeSheet);
  $('#scrim').addEventListener('click', closeSheet);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !$('#sheet').hidden) closeSheet(); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });
  window.addEventListener('resize', debounce(() => { if (S.page === 'mon') drawCharts(); }, 150));
  matchMedia('(prefers-color-scheme: light)').addEventListener?.('change', () => S.page === 'mon' && drawCharts());
}

async function init() {
  buildTicks();
  wire();
  const start = (location.hash || '#home').slice(1);
  const [info] = await Promise.all([api('info'), loadConf()]);
  S.info = info; renderInfo();
  await loadApps(true);
  await poll();
  setTimeout(poll, 600);
  setInterval(poll, 2000);
  if (['apps', 'mon', 'set'].includes(start)) go(start);
}

/* ---------------- Demo data (browser tanpa root) ---------------- */
const Mock = (() => {
  const conf = { ENABLED: '1', FREEZE_MODE: 'always', FREEZE_METHOD: 'auto', GRACE: '8', TICK: '4', PROTECT_MEDIA: '1', PROTECT_FGS: '0', THAW_INTERVAL: '0', GAME_PROFILE: 'balanced', GAME_BOOST_RAM: '1', KERNEL_TWEAK: '1', AUTO_RAM: '1', RAM_THRESHOLD: '15', AUTO_CACHE_HOURS: '12' };
  const pk = ['com.whatsapp', 'com.instagram.android', 'com.facebook.katana', 'com.discord', 'org.telegram.messenger', 'com.zhiliaoapp.musically',
    'com.spotify.music', 'com.mobile.legends', 'com.dts.freefireth', 'com.tencent.ig', 'com.shopee.id', 'com.tokopedia.tkpd', 'com.gojek.app',
    'com.grabtaxi.passenger', 'id.dana', 'com.netflix.mediaclient', 'com.termux', 'com.miHoYo.GenshinImpact', 'com.twitter.android',
    'com.canva.editor', 'com.duolingo', 'com.bca', 'id.co.bri.brimo', 'com.mi.android.globalFileexplorer', 'com.roblox.client', 'com.truecaller'];
  const wl = new Set(['com.termux']), games = new Set(['com.mobile.legends', 'com.dts.freefireth', 'com.tencent.ig', 'com.miHoYo.GenshinImpact', 'com.roblox.client']);
  const running = new Set(pk.filter((_, i) => i % 3 !== 2));
  let frozen = new Set(['com.instagram.android', 'com.facebook.katana', 'com.zhiliaoapp.musically', 'com.shopee.id', 'com.tokopedia.tkpd', 'com.gojek.app', 'com.netflix.mediaclient', 'com.canva.editor', 'com.duolingo']);
  let stat = [180000, 2000, 90000, 900000, 3000, 0, 1200, 0], avail = 3400000, temp = 41000, tot = { ram: 1824000, cache: 3120000 }, t = 0;
  const visible = ['com.mobile.legends'];
  const ok = '{"ok":true}';
  return {
    run(a) {
      const [c, ...r] = a;
      switch (c) {
        case 'conf': return JSON.stringify(conf);
        case 'set': conf[r[0]] = r[1]; return ok;
        case 'info': return JSON.stringify({ model: 'Demo Phone', brand: 'Browser', android: '14', sdk: 34, kernel: '5.15.123-android14-ry', soc: 'SM8550', root: 'KernelSU Next', version: 'v1.0.0', maxfreq: [2016000, 2016000, 2016000, 2803000, 2803000, 2803000, 2803000, 3187000], support: { am: 1, cgroup: 1 } });
        case 'apps': return JSON.stringify(pk.map((p) => ({ p, w: +wl.has(p), g: +games.has(p), f: +frozen.has(p), r: +running.has(p), s: 0 })));
        case 'wl-add': r.forEach((p) => { wl.add(p); frozen.delete(p); }); return ok;
        case 'wl-del': r.forEach((p) => wl.delete(p)); return ok;
        case 'game-add': r.forEach((p) => games.add(p)); return ok;
        case 'game-del': r.forEach((p) => games.delete(p)); return ok;
        case 'freeze-now': running.forEach((p) => { if (!wl.has(p) && !visible.includes(p)) frozen.add(p); }); return ok;
        case 'thaw-now': frozen = new Set(); return ok;
        case 'ram': { const f = 600000 + Math.random() * 500000; avail += f; tot.ram += f; return JSON.stringify({ ok: true, type: 'ram', ram: { before: avail - f, after: avail, freed: Math.round(f), killed: 11 } }); }
        case 'cache': { const f = 400000 + Math.random() * 900000; tot.cache += f; return JSON.stringify({ ok: true, type: 'cache', cache: { before: 52000000, after: 52000000 + f, freed: Math.round(f) } }); }
        case 'log': return '12-07 10:01:22 Daemon mulai (pid 4821, metode am, mode always)\n12-07 10:01:30 Bekukan 14 proses\n12-07 10:04:02 Game terdeteksi: com.mobile.legends (profil balanced)\n12-07 10:04:02 Bekukan 3 proses';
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
            frozen: on ? [...frozen] : [], frozenPids: on ? frozen.size * 2 + 3 : 0, visible, game: on ? 'com.mobile.legends' : '', uptime: 86400 + t * 2, load: '3.42', totals: tot,
          });
        }
        default: return ok;
      }
    },
  };
})();

init();
