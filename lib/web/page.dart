/// The browser version of the app: one page that talks to the phone's JSON
/// API. The server fills in __LANG__, __DIR__, __TITLE__ and __META__
/// (translations and office settings as JSON).
const webPage = r'''<!DOCTYPE html>
<html lang="__LANG__" dir="__DIR__">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>__TITLE__</title>
<style>
  :root { --blue: #1565c0; --blue2: #42a5f5; --bg: #f3f6fb; --line: #e1e7f0; --text: #1b2430; --muted: #66738a;
          --red: #c62828; --green: #2e7d32; --card: #fff; }
  * { box-sizing: border-box; }
  html, body { height: 100%; }
  body { margin: 0; font-family: system-ui, -apple-system, "Segoe UI", Tahoma, "Noto Sans Arabic", sans-serif;
         background: var(--bg); color: var(--text); font-size: 15px; }
  a { color: var(--blue); text-decoration: none; }
  header { background: linear-gradient(135deg, var(--blue), var(--blue2)); color: #fff; padding: 12px 20px;
           display: flex; align-items: center; gap: 12px; position: sticky; top: 0; z-index: 5; }
  header h1 { margin: 0; font-size: 19px; font-weight: 600; flex: 1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  header small { opacity: .85; font-weight: 400; }
  .layout { display: flex; min-height: calc(100% - 56px); }
  nav { width: 210px; flex: none; background: #fff; border-inline-end: 1px solid var(--line); padding: 10px 8px; }
  nav a { display: flex; align-items: center; gap: 10px; padding: 10px 12px; border-radius: 10px; color: var(--text); margin-bottom: 2px; }
  nav a .dot { width: 10px; height: 10px; border-radius: 50%; flex: none; }
  nav a.on { background: #e8f0fb; color: var(--blue); font-weight: 600; }
  main { flex: 1; padding: 20px; min-width: 0; }
  .wrap { max-width: 1200px; margin: 0 auto; }
  h2 { margin: 0 0 14px; font-size: 21px; display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
  h2 .grow { flex: 1; }
  h2 button, h2 .btn { font-size: 15px; font-weight: 500; }
  h3 { margin: 0 0 10px; font-size: 16px; }
  .card { background: var(--card); border: 1px solid var(--line); border-radius: 14px; padding: 16px; margin-bottom: 14px; }
  .bar { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
  .grow { flex: 1; }
  button, .btn { font: inherit; border: 0; border-radius: 10px; padding: 9px 14px; cursor: pointer; background: var(--blue);
                 color: #fff; display: inline-flex; align-items: center; justify-content: center; gap: 6px; white-space: nowrap; }
  button.light, .btn.light { background: #e8f0fb; color: var(--blue); }
  button.ghost { background: rgba(255,255,255,.18); }
  button.danger { background: #fdecea; color: var(--red); }
  button.big { padding: 14px 18px; font-size: 18px; width: 100%; }
  button.chip { background: #fff; color: var(--text); border: 1px solid var(--line); padding: 7px 12px; border-radius: 20px; }
  button.chip.on { background: var(--blue); color: #fff; border-color: var(--blue); }
  button:disabled { opacity: .55; cursor: default; }
  input, select, textarea { font: inherit; padding: 9px 11px; border: 1px solid var(--line); border-radius: 10px; background: #fff; color: var(--text); min-width: 0; }
  input:focus, select:focus, textarea:focus { outline: 2px solid #90caf9; border-color: transparent; }
  input[type=checkbox] { width: 18px; height: 18px; }
  label.f { display: flex; flex-direction: column; gap: 4px; font-size: 13px; color: var(--muted); }
  label.f input, label.f select, label.f textarea { font-size: 15px; color: var(--text); }
  label.c { display: flex; align-items: center; gap: 8px; }
  .form { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 12px; }
  .form .wide { grid-column: 1 / -1; }
  table { width: 100%; border-collapse: collapse; }
  th, td { padding: 9px 10px; border-bottom: 1px solid var(--line); text-align: start; vertical-align: middle; }
  th { color: var(--muted); font-weight: 600; font-size: 13px; background: #fafcff; position: sticky; top: 0; }
  td.n, th.n { text-align: end; font-variant-numeric: tabular-nums; white-space: nowrap; }
  tr.click { cursor: pointer; }
  tr.click:hover td { background: #f6f9fe; }
  .scroll { overflow: auto; max-height: 68vh; border: 1px solid var(--line); border-radius: 10px; background: #fff; }
  .muted { color: var(--muted); }
  .red { color: var(--red); }
  .green { color: var(--green); }
  .tag { font-size: 12px; padding: 2px 8px; border-radius: 10px; background: #eef2f7; color: var(--muted); }
  .tag.red { background: #fdecea; color: var(--red); }
  .tag.green { background: #e8f5e9; color: var(--green); }
  .kv { display: flex; justify-content: space-between; gap: 12px; padding: 5px 0; }
  .kv.b { font-weight: 700; font-size: 17px; }
  .stats { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 12px; margin-bottom: 14px; }
  .stat { background: linear-gradient(135deg, var(--blue), var(--blue2)); color: #fff; border-radius: 14px; padding: 16px; }
  .stat small { opacity: .85; display: block; margin-bottom: 4px; }
  .stat b { font-size: 22px; }
  .stat.warn { background: linear-gradient(135deg, #ef6c00, #ffa726); }
  .footnote { display: block; margin-top: 22px; text-align: center; font-size: 12px; color: var(--muted, #6b7785); text-decoration: underline; }
  .tiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 12px; }
  .tile { background: #fff; border: 1px solid var(--line); border-radius: 14px; padding: 18px 10px; text-align: center; color: var(--text); font-weight: 600; }
  .tile span { display: block; width: 44px; height: 44px; border-radius: 12px; margin: 0 auto 10px; }
  .sell { display: grid; grid-template-columns: 1fr 400px; gap: 14px; align-items: start; }
  .pgrid { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 8px; max-height: 64vh; overflow: auto; padding: 2px; }
  .pbtn { background: #fff; color: var(--text); border: 1px solid var(--line); border-radius: 12px; padding: 10px; min-height: 92px;
          flex-direction: column; justify-content: space-between; text-align: center; white-space: normal; }
  .pbtn:hover { border-color: var(--blue2); }
  .pbtn b { color: var(--blue); }
  .pbtn.out { background: #fdecea; }
  .cart td { padding: 6px 4px; }
  .cart input { width: 70px; padding: 6px; text-align: center; }
  .qty { display: inline-flex; align-items: center; gap: 4px; }
  .qty button { padding: 4px 9px; }
  .totals { background: #e8f0fb; border-radius: 12px; padding: 10px 14px; margin: 10px 0; }
  .chart { display: flex; align-items: flex-end; gap: 3px; height: 150px; padding-top: 6px; }
  .chart div { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; height: 100%; min-width: 0; }
  .chart i { display: block; width: 100%; max-width: 38px; border-radius: 5px 5px 2px 2px; background: linear-gradient(0deg, var(--blue), var(--blue2)); }
  .chart small { font-size: 11px; color: var(--muted); margin-top: 4px; height: 14px; }
  .modal { position: fixed; inset: 0; background: rgba(15, 25, 40, .45); display: flex; align-items: center; justify-content: center; z-index: 20; padding: 16px; }
  .modal > div { background: #fff; border-radius: 16px; padding: 20px; width: 100%; max-width: 560px; max-height: 90vh; overflow: auto; }
  .modal .actions { display: flex; gap: 8px; justify-content: flex-end; margin-top: 16px; flex-wrap: wrap; }
  #toast { position: fixed; bottom: 20px; inset-inline-start: 50%; transform: translateX(-50%); background: #263238; color: #fff;
           padding: 12px 18px; border-radius: 12px; z-index: 30; max-width: 90vw; white-space: pre-line; }
  [dir=rtl] #toast { transform: translateX(50%); }
  #toast.err { background: var(--red); }
  #login { max-width: 360px; margin: 60px auto; text-align: center; }
  #login input { width: 100%; text-align: center; font-size: 28px; letter-spacing: 8px; margin: 14px 0; }
  #login button { width: 100%; }
  .empty { text-align: center; color: var(--muted); padding: 30px; }
  .tag.orange { background: #fff3e0; color: #e65100; }
  .stat.red { background: linear-gradient(135deg, #c62828, #ef5350); }
  .stat.green { background: linear-gradient(135deg, #2e7d32, #66bb6a); }
  .stat.click { cursor: pointer; }
  .units { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 10px; }
  .unit { border-radius: 12px; padding: 12px; color: #fff; cursor: pointer; }
  .unit b { display: block; font-size: 16px; }
  .unit small { opacity: .9; }
  .unit.free { background: #2e7d32; } .unit.busy { background: #1565c0; }
  .sec { color: var(--blue); font-weight: 600; margin: 14px 0 8px; grid-column: 1 / -1; border-bottom: 1px solid var(--line); padding-bottom: 4px; }
  .row-overdue td:first-child { border-inline-start: 4px solid var(--red); }
  .row-soon td:first-child { border-inline-start: 4px solid #ef6c00; }
  .row-later td:first-child { border-inline-start: 4px solid var(--green); }
  [hidden] { display: none !important; }
  @media (max-width: 900px) {
    .layout { flex-direction: column; }
    nav { width: auto; display: flex; overflow-x: auto; border-inline-end: 0; border-bottom: 1px solid var(--line); padding: 6px; }
    nav a { white-space: nowrap; margin: 0 2px; }
    .sell { grid-template-columns: 1fr; }
    main { padding: 12px; }
  }
</style>
</head>
<body>
<header>
  <h1><span id="office"></span> <small id="appname"></small></h1>
  <button id="logout" class="ghost" hidden></button>
</header>
<div id="login" class="card" hidden>
  <h2 id="loginTitle" style="justify-content:center"></h2>
  <form id="loginForm">
    <input id="pin" type="password" inputmode="numeric" autocomplete="off" maxlength="6">
    <button type="submit" id="loginBtn"></button>
  </form>
</div>
<div class="layout" id="shell" hidden>
  <nav id="nav"></nav>
  <main><div class="wrap" id="view"></div></main>
</div>
<div id="toast" hidden></div>
<script>
'use strict';
let M = __META__;
const T = M.t;
const t = (k) => T[k] || k;
const $ = (id) => document.getElementById(id);

// ------------------------------------------------------------------ helpers
function h(tag, props, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'class') el.className = v;
    else if (k === 'style') el.style.cssText = v;
    else if (k === 'value') el.value = v;
    else if (k === 'checked') el.checked = !!v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  add(el, kids);
  return el;
}
// Like replaceChildren, but skips null and false (replaceChildren would print them).
function fill(el, ...kids) { el.replaceChildren(); return add(el, kids); }
function add(el, kids) {
  for (const k of kids.flat(9)) {
    if (k == null || k === false) continue;
    el.appendChild(k instanceof Node ? k : document.createTextNode(String(k)));
  }
  return el;
}
const nf = (d) => new Intl.NumberFormat('en', { minimumFractionDigits: d, maximumFractionDigits: d });
function money(v) {
  const n = nf(M.decimals).format(Number(v) || 0);
  return M.rtl ? n + ' ' + M.currency : M.currency + ' ' + n;
}
const num = (v) => { const x = Number(v) || 0; return Number.isInteger(x) ? String(x) : String(Math.round(x * 1000) / 1000); };
const r2 = (v) => Math.round((Number(v) || 0) * 100) / 100;
const dt = (iso) => iso ? iso.slice(0, 10).replaceAll('-', '/') + '  ' + iso.slice(11, 16) : '';
const day = (iso) => iso ? iso.slice(0, 10).replaceAll('-', '/') : '';
const parse = (s) => {
  let v = String(s ?? '').trim().replace(/[٠-٩]/g, (c) => c.charCodeAt(0) - 0x660).replace('٫', '.');
  if (v.includes(',') && !v.includes('.')) v = v.replace(',', '.'); else v = v.replaceAll(',', '');
  const n = parseFloat(v);
  return isNaN(n) ? null : n;
};
const ymd = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');

let toastTimer;
function toast(msg, err) {
  const el = $('toast');
  el.textContent = msg;
  el.className = err ? 'err' : '';
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (el.hidden = true), err ? 6000 : 3000);
}

class SignIn extends Error {}
async function api(path, body) {
  const opts = { credentials: 'same-origin', headers: { 'X-QA': '1' } };
  if (body !== undefined) {
    opts.method = 'POST';
    opts.headers['Content-Type'] = 'application/json';
    opts.body = JSON.stringify(body);
  }
  const r = await fetch(path, opts);
  if (r.status === 401) { showLogin(); throw new SignIn(); }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(j.error ? t(j.error) : t('web_error'));
  return j;
}
// Runs an action and shows its error, if any, as a toast.
async function run(fn) {
  try { return await fn(); } catch (e) { if (!(e instanceof SignIn)) toast(e.message || t('web_error'), true); }
}

function modal(title, body, buttons) {
  return new Promise((resolve) => {
    const close = (v) => { m.remove(); resolve(v); };
    const m = h('div', { class: 'modal', onclick: (e) => { if (e.target === m) close(null); } },
      h('div', {}, h('h3', {}, title), body,
        h('div', { class: 'actions' }, buttons.map(([label, value, cls]) =>
          h('button', { class: cls || (value ? '' : 'light'), type: 'button', onclick: () => close(value) }, label)))));
    document.body.appendChild(m);
    const first = m.querySelector('input, select, textarea');
    if (first) first.focus();
    m.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') close(null);
      if (e.key === 'Enter' && e.target.tagName === 'INPUT') { e.preventDefault(); close(buttons[buttons.length - 1][1]); }
    });
  });
}
const confirmBox = (text) => modal(text, null, [[t('cancel'), null], [t('ok'), true, 'danger']]);

const field = (label, input, cls) => h('label', { class: 'f' + (cls ? ' ' + cls : '') }, label, input);
const kv = (k, v, cls) => h('div', { class: 'kv' + (cls ? ' ' + cls : '') }, h('span', {}, k), h('span', {}, v));
const empty = () => h('div', { class: 'empty' }, t('nothing'));
function table(cols, rows, onclick) {
  if (!rows.length) return empty();
  return h('div', { class: 'scroll' }, h('table', {},
    h('thead', {}, h('tr', {}, cols.map(([label, n]) => h('th', { class: n ? 'n' : null }, label)))),
    h('tbody', {}, rows.map((r) => h('tr', { class: onclick ? 'click' : null, onclick: onclick ? () => onclick(r) : null },
      cols.map(([, n, f]) => { const v = f(r); return h('td', { class: n ? 'n' : null }, v); }))))));
}
function chart(series, monthly) {
  const max = Math.max(0, ...series.map((s) => s.total));
  const every = series.length <= 16 ? 1 : Math.ceil(series.length / 8);
  return h('div', { class: 'chart' }, series.map((s, i) => h('div', { title: (monthly ? s.date.slice(0, 7) : day(s.date)) + '  ' + money(s.total) },
    h('i', { style: 'height:' + (max ? Math.max(2, s.total / max * 100) : 2) + '%' }),
    h('small', {}, i % every ? '' : String(Number(monthly ? s.date.slice(5, 7) : s.date.slice(8, 10)))))));
}

// A period picker: today / week / month / year / custom.
function periodBar(state, onchange) {
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const presets = {
    today: () => [today, today],
    this_week: () => {
      const start = M.rtl ? 6 : 1;
      const back = (today.getDay() - start + 7) % 7;
      return [new Date(today.getFullYear(), today.getMonth(), today.getDate() - back), today];
    },
    this_month: () => [new Date(now.getFullYear(), now.getMonth(), 1), new Date(now.getFullYear(), now.getMonth() + 1, 0)],
    this_year: () => [new Date(now.getFullYear(), 0, 1), new Date(now.getFullYear(), 11, 31)],
  };
  if (!state.from) { const [f, to] = presets[state.preset || 'this_month'](); state.preset = state.preset || 'this_month'; state.from = ymd(f); state.to = ymd(to); }
  const from = h('input', { type: 'date', value: state.from, onchange: () => { state.preset = 'custom'; state.from = from.value; onchange(); } });
  const to = h('input', { type: 'date', value: state.to, onchange: () => { state.preset = 'custom'; state.to = to.value; onchange(); } });
  return h('div', { class: 'bar', style: 'margin-bottom:12px' },
    Object.keys(presets).map((k) => h('button', { class: 'chip' + (state.preset === k ? ' on' : ''), onclick: () => {
      const [f, e] = presets[k](); state.preset = k; state.from = ymd(f); state.to = ymd(e); onchange();
    } }, t(k))),
    h('span', { class: 'muted', style: 'margin-inline-start:8px' }, t('from')), from, h('span', { class: 'muted' }, t('to')), to);
}
const q = (s) => '?from=' + s.from + '&to=' + s.to;

// ------------------------------------------------------------------ shell
const pages = [
  ['home', '#1565C0'], ['properties', '#1565C0', 'list/properties'], ['owners', '#5E35B1', 'list/owners'],
  ['tenants', '#0288D1', 'list/tenants'], ['units', '#00838F', 'list/units'], ['leases', '#00897B'],
  ['rent_status', '#C62828'], ['receipts', '#2E7D32'], ['payment_vouchers', '#EF6C00', 'list/vouchers'],
  ['owner_payouts', '#6D4C41', 'list/owner_payouts'], ['tax_invoices', '#3949AB', 'invoices'],
  ['maintenance_requests', '#546E7A', 'list/maintenance'], ['cash_custody', '#D81B60', 'list/custody_moves'],
  ['reports', '#2E7D32'], ['settings', '#455A64'],
];
const hashOf = (p) => '#/' + (p[2] || p[0]);
// Which menu item each page belongs to.
const owner = { property: 'list/properties', lease: 'leases', newlease: 'leases', receive: 'receipts', report: 'reports',
  'list/custodians': 'list/custody_moves' };
function showLogin() {
  $('shell').hidden = true; $('logout').hidden = true; $('login').hidden = false;
  setTimeout(() => $('pin').focus(), 0);
}
function showApp() {
  $('login').hidden = true; $('shell').hidden = false; $('logout').hidden = false;
  route();
}
function header() {
  $('office').textContent = M.office;
  $('appname').textContent = t('app');
  document.title = M.office + ' • ' + t('app');
}
header();
$('logout').textContent = t('web_logout');
$('loginTitle').textContent = t('web_login');
$('pin').placeholder = t('web_pin');
$('loginBtn').textContent = t('web_login_btn');
$('loginForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  const r = await fetch('/api/login', { method: 'POST', credentials: 'same-origin',
    headers: { 'X-QA': '1', 'Content-Type': 'application/json' }, body: JSON.stringify({ pin: $('pin').value }) });
  if (r.ok) { $('pin').value = ''; showApp(); return; }
  const j = await r.json().catch(() => ({}));
  toast(t(j.error || 'web_bad_pin'), true);
  $('pin').select();
});
$('logout').onclick = async () => { await api('/api/logout', {}).catch(() => {}); showLogin(); };
window.addEventListener('hashchange', route);

const views = {};
const back = () => M.rtl ? '› ' : '‹ ';
let page = 0; // guards against an older page rendering over a newer one
async function route() {
  const parts = (location.hash.slice(2) || 'home').split('/');
  const name = parts[0];
  const key = name === 'list' || name === 'edit' ? 'list/' + parts[1] : name;
  const current = owner[key] || key;
  fill($('nav'), ...pages.map((p) => h('a', { href: hashOf(p), class: current === (p[2] || p[0]) ? 'on' : null },
    h('span', { class: 'dot', style: 'background:' + p[1] }), t(p[0]))));
  const fn = views[name] || views.home;
  const mine = ++page;
  const view = $('view');
  try {
    const el = await fn(...parts.slice(1));
    if (mine === page) fill(view, el);
  } catch (e) {
    if (!(e instanceof SignIn) && mine === page) fill(view, h('div', { class: 'card red' }, e.message || t('web_error')));
  }
}
const go = (hash) => { if (location.hash === hash) route(); else location.hash = hash; };
const pdf = (url) => window.open(url, '_blank');
const tag = (tg) => tg ? h('span', { class: 'tag ' + (tg[1] || '') }, tg[0]) : null;
const stateTag = (s) => h('span', { class: 'tag ' + ({ active: 'green', expired: 'orange', terminated: 'red' }[s] || '') }, t(s));
const dueTag = (s) => h('span', { class: 'tag ' + ({ overdue: 'red', soon: 'orange', later: 'green', paid: 'green' }[s] || '') },
  t({ overdue: 'overdue', soon: 'due_in_30_days', later: 'regular', paid: 'paid' }[s]));
function search(onq) {
  return h('input', { type: 'search', placeholder: t('search'), style: 'min-width:220px', oninput: (e) => onq(e.target.value.trim().toLowerCase()) });
}
const has = (q, ...vals) => !q || vals.some((v) => String(v ?? '').toLowerCase().includes(q));

// ------------------------------------------------------------------ home
views.home = async () => {
  const s = await api('/api/home');
  const stat = (label, value, cls, hash) => h('div', { class: 'stat ' + (cls || '') + (hash ? ' click' : ''), onclick: hash ? () => go(hash) : null },
    h('small', {}, label), h('b', {}, value));
  return h('div', {},
    h('div', { class: 'stats' },
      stat(t('properties'), s.properties, '', '#/list/properties'), stat(t('units'), s.units, '', '#/list/units'),
      stat(t('rented'), s.rented, 'green', '#/leases'), stat(t('vacant'), Math.max(0, s.units - s.rented)),
      stat(t('overdue'), money(s.overdue), 'red', '#/rent_status'), stat(t('due_in_30_days'), money(s.soon), 'warn', '#/rent_status')),
    h('div', { class: 'bar', style: 'margin-bottom:14px' },
      h('a', { class: 'btn', href: '#/newlease' }, '+ ' + t('new_lease')),
      h('a', { class: 'btn light', href: '#/receive' }, '+ ' + t('new_receipt'))),
    h('div', { class: 'tiles' }, pages.slice(1).map((p) => h('a', { class: 'tile', href: hashOf(p) }, h('span', { style: 'background:' + p[1] }), t(p[0])))));
};

// ------------------------------------------------------------------ generic records
views.list = async (tbl, filterKey, filterVal) => {
  const spec = await api('/api/spec?table=' + tbl);
  const filter = filterKey ? '&' + encodeURIComponent(filterKey) + '=' + encodeURIComponent(filterVal) : '';
  const rows = await api('/api/list?table=' + tbl + filter);
  const box = h('div', {});
  let q = '';
  const draw = () => fill(box, listTable(rows.filter((r) => has(q, r.title, r.subtitle))));
  function listTable(list) {
    if (!list.length) return empty();
    return h('div', { class: 'scroll' }, h('table', {}, h('tbody', {}, list.map((r) =>
      h('tr', { class: 'click', onclick: () => go(tbl === 'properties' ? '#/property/' + r.id : '#/edit/' + tbl + '/' + r.id) },
        h('td', {}, h('b', {}, r.title), h('div', { class: 'muted', style: 'font-size:13px' }, r.subtitle)),
        h('td', { class: 'n' }, tag(r.tag), spec.print ? h('button', { class: 'light', style: 'margin-inline-start:6px',
          onclick: (e) => { e.stopPropagation(); pdf('/api/print?table=' + tbl + '&id=' + r.id); } }, t('print')) : null))))));
  }
  draw();
  return h('div', {},
    h('h2', {}, t(spec.title), h('span', { class: 'muted', style: 'font-size:14px' }, '(' + rows.length + ')'), h('span', { class: 'grow' }),
      tbl === 'custody_moves' ? h('a', { class: 'btn light', href: '#/list/custodians' }, t('custodians')) : null,
      search((v) => { q = v; draw(); }),
      h('a', { class: 'btn', href: '#/edit/' + tbl + '/new' + (filterKey ? '/' + filterKey + '/' + filterVal : '') }, '+ ' + t(spec.one))),
    box);
};

views.edit = async (table, id, presetKey, presetVal) => {
  const spec = await api('/api/spec?table=' + table);
  const isNew = id === 'new';
  const row = isNew ? {} : await api('/api/record?table=' + table + '&id=' + id);
  if (isNew && presetKey) row[presetKey] = Number(presetVal);
  const inputs = {};
  const kids = [];
  let section = null;
  const sections = new Set(spec.fields.map((f) => f.section));
  for (const f of spec.fields) {
    if (sections.size > 1 && f.section !== section) { section = f.section; kids.push(h('div', { class: 'sec' }, t(section))); }
    const v = row[f.key] ?? (isNew ? f.initial : null);
    let el;
    if (f.type === 'choice' || f.type === 'ref') {
      el = h('select', {}, h('option', { value: '' }, '—'), f.options.map(([val, label]) => h('option', { value: val }, label)));
      el.value = v == null ? '' : String(v);
    } else if (f.type === 'multiline') el = h('textarea', { rows: 3 }, v ?? '');
    else if (f.type === 'check') el = h('input', { type: 'checkbox', checked: v === 1 || v === true });
    else el = h('input', { type: f.type === 'date' ? 'date' : f.type === 'email' ? 'email' : f.type === 'phone' ? 'tel' : 'text',
      inputmode: f.type === 'number' || f.type === 'integer' ? 'decimal' : null, value: v ?? '' });
    inputs[f.key] = el;
    const label = t(f.label) + (f.required ? ' *' : '');
    kids.push(f.type === 'check' ? h('label', { class: 'c' }, el, label) : field(label, el, f.type === 'multiline' ? 'wide' : null));
  }
  const save = async () => {
    const data = { id: isNew ? null : Number(id) };
    for (const [k, el] of Object.entries(inputs)) data[k] = el.type === 'checkbox' ? el.checked : el.value;
    const r = await run(() => api('/api/save', { table, row: data }));
    if (r) { toast(t('saved')); history.back(); }
  };
  const del = async () => {
    if (!await confirmBox(t('delete_confirm'))) return;
    if (await run(() => api('/api/delete', { table, id: Number(id) }))) { toast(t('deleted')); history.back(); }
  };
  return h('div', {},
    h('h2', {}, h('a', { href: 'javascript:history.back()' }, back()), isNew ? t(spec.one) : t('edit') + ': ' + t(spec.title)),
    h('div', { class: 'card' }, h('div', { class: 'form' }, kids),
      h('div', { class: 'bar', style: 'margin-top:16px' }, h('span', { class: 'grow' }),
        !isNew && spec.print ? h('button', { class: 'light', onclick: () => pdf('/api/print?table=' + table + '&id=' + id) }, t('print')) : null,
        !isNew && spec.canDelete ? h('button', { class: 'danger', onclick: del }, t('delete')) : null,
        h('button', { onclick: save }, t('save')))));
};

// ------------------------------------------------------------------ property with its units
views.property = async (id) => {
  const [p, units, leases] = await Promise.all([api('/api/record?table=properties&id=' + id),
    api('/api/list?table=units&property_id=' + id), api('/api/leases')]);
  const active = {};
  for (const l of leases) if (l.property_id === Number(id) && l.status === 'active') active[l.unit_id] = l;
  const rented = units.filter((u) => active[u.id]).length;
  return h('div', {},
    h('h2', {}, h('a', { href: '#/list/properties' }, back()), p.name, h('span', { class: 'grow' }),
      h('a', { class: 'btn light', href: '#/edit/properties/' + id }, t('edit')),
      h('a', { class: 'btn', href: '#/edit/units/new/property_id/' + id }, '+ ' + t('new_unit'))),
    h('div', { class: 'stats' },
      h('div', { class: 'stat' }, h('small', {}, t('units')), h('b', {}, units.length)),
      h('div', { class: 'stat green' }, h('small', {}, t('rented')), h('b', {}, rented)),
      h('div', { class: 'stat warn' }, h('small', {}, t('vacant')), h('b', {}, units.length - rented))),
    h('div', { class: 'card' }, kv(t('city'), p.city || ''), kv(t('property_address'), p.address || ''), kv(t('deed_no'), p.deed_no || '')),
    units.length ? h('div', { class: 'units' }, units.map((u) => {
      const l = active[u.id];
      return h('div', { class: 'unit ' + (l ? 'busy' : 'free'), onclick: () => go(l ? '#/lease/' + l.id : '#/newlease/' + id + '/' + u.id) },
        h('b', {}, u.title), h('small', {}, l ? l.tenant : t('vacant')));
    })) : empty());
};

// ------------------------------------------------------------------ leases
views.leases = async () => {
  const rows = await api('/api/leases');
  const filters = ['all', 'active', 'expired', 'ending_soon', 'renewed', 'terminated'];
  let f = 'active', q = '';
  const box = h('div', {}), chips = h('div', { class: 'bar', style: 'margin-bottom:12px' });
  const keep = (l) => f === 'all' || (f === 'ending_soon' ? l.ending_soon : l.state === f);
  function cells() {
    return [[t('lease_no'), 0, (l) => l.no || l.id], [t('tenant'), 0, (l) => l.tenant], [t('property'), 0, (l) => l.property],
      [t('unit'), 0, (l) => l.unit], [t('start'), 0, (l) => day(l.start)], [t('end'), 0, (l) => day(l.end)],
      [t('total'), 1, (l) => money(l.total)], [t('remaining'), 1, (l) => money(l.total - l.paid)], [t('status'), 0, (l) => stateTag(l.state)]];
  }
  const redraw = () => {
    fill(chips, filters.map((k) => h('button', { class: 'chip' + (f === k ? ' on' : ''), onclick: () => { f = k; redraw(); } }, t(k))));
    fill(box, table(cells(), rows.filter((l) => keep(l) && has(q, l.no, l.tenant, l.property, l.unit)), (l) => go('#/lease/' + l.id)));
  };
  redraw();
  return h('div', {},
    h('h2', {}, t('leases'), h('span', { class: 'grow' }), search((v) => { q = v; redraw(); }),
      h('a', { class: 'btn', href: '#/newlease' }, '+ ' + t('new_lease'))),
    chips, box);
};

views.lease = async (id) => {
  const d = await api('/api/lease?id=' + id);
  const l = d.lease;
  const total = d.plan.reduce((a, i) => a + i.amount, 0), paid = d.plan.reduce((a, i) => a + i.paid, 0);
  const terminate = async () => {
    const date = h('input', { type: 'date', value: M.today });
    if (!await modal(t('terminate_on'), field(t('date'), date), [[t('cancel'), null], [t('terminate'), true, 'danger']])) return;
    if (await run(() => api('/api/lease/terminate', { id: Number(id), date: date.value }))) route();
  };
  return h('div', {},
    h('h2', {}, h('a', { href: '#/leases' }, back()), t('lease_contract') + ' ' + (l.no || l.id), stateTag(l.state), h('span', { class: 'grow' }),
      h('button', { class: 'light', onclick: () => pdf('/api/lease/pdf?id=' + id) }, t('print')),
      l.status === 'active' ? h('button', { class: 'danger', onclick: terminate }, t('terminate')) : null,
      l.status === 'active' ? h('a', { class: 'btn', href: '#/receive/' + id }, '+ ' + t('new_receipt')) : null),
    h('div', { class: 'stats' },
      h('div', { class: 'stat' }, h('small', {}, t('total')), h('b', {}, money(total))),
      h('div', { class: 'stat green' }, h('small', {}, t('paid')), h('b', {}, money(paid))),
      h('div', { class: 'stat red' }, h('small', {}, t('remaining')), h('b', {}, money(total - paid)))),
    h('div', { class: 'card' }, h('div', { class: 'form' },
      kv(t('tenant'), l.tenant), kv(t('mobile'), l.tenant_mobile || ''), kv(t('property'), l.property), kv(t('unit'), l.unit),
      kv(t('start'), day(l.start)), kv(t('end'), day(l.end)), kv(t('annual_rent'), money(l.annual_rent)), kv(t('purpose'), t(l.purpose)))),
    h('h3', {}, t('payment_schedule')),
    table([['#', 0, (i) => i.seq], [t('due_date'), 0, (i) => day(i.due)], [t('rent'), 1, (i) => money(i.rent)],
      [t('commission'), 1, (i) => money(i.commission)], [t('vat'), 1, (i) => money(i.vat)], [t('total'), 1, (i) => money(i.amount)],
      [t('paid'), 1, (i) => money(i.paid)], [t('status'), 0, (i) => dueTag(i.state)]], d.plan),
    h('h3', { style: 'margin-top:16px' }, t('receipts')),
    receiptsTable(d.receipts));
};

views.newlease = async (propertyId, unitId) => {
  const o = await api('/api/lease/options');
  const sel = (list, label) => h('select', {}, h('option', { value: '' }, '—'), list.map((r) => h('option', { value: r.id }, label(r))));
  const f = {
    property_id: sel(o.properties, (p) => p.name),
    unit_id: h('select', {}),
    tenant_id: sel(o.tenants, (x) => x.name),
    no: h('input', {}), purpose: h('select', {}, ['residential', 'commercial'].map((p) => h('option', { value: p }, t(p)))),
    sign_date: h('input', { type: 'date', value: M.today }), start: h('input', { type: 'date', value: M.today }),
    months: h('input', { value: 12, inputmode: 'numeric' }), every_months: h('input', { value: 6, inputmode: 'numeric' }),
    annual_rent: h('input', { inputmode: 'decimal' }), increase_pct: h('input', { inputmode: 'decimal' }),
    commission_annual: h('input', { inputmode: 'decimal' }), commission_fixed: h('input', { inputmode: 'decimal' }),
    water: h('input', { inputmode: 'decimal' }), services: h('input', { inputmode: 'decimal' }), deposit: h('input', { inputmode: 'decimal' }),
    vat_mode: h('select', {}, ['none', 'rent', 'commission', 'both'].map((m) => h('option', { value: m }, t('vat_' + m)))),
    electricity_reading: h('input', {}), terms: h('textarea', { rows: 4 }, o.terms || ''),
  };
  const units = () => {
    const pid = Number(f.property_id.value);
    fill(f.unit_id, h('option', { value: '' }, '—'), o.units.filter((u) => u.property_id === pid)
      .map((u) => h('option', { value: u.id }, u.name + (u.busy ? '  (' + t('rented') + ')' : ''))));
  };
  const pickUnit = () => {
    const u = o.units.find((x) => x.id === Number(f.unit_id.value));
    if (!u) return;
    if (u.rent) f.annual_rent.value = u.rent;
    if (u.every_months) f.every_months.value = u.every_months;
    preview();
  };
  f.property_id.onchange = () => { units(); preview(); };
  f.unit_id.onchange = pickUnit;
  const plan = h('div', {});
  let timer;
  const data = () => { const d = {}; for (const [k, el] of Object.entries(f)) d[k] = el.value; return d; };
  const preview = () => { clearTimeout(timer); timer = setTimeout(async () => {
    try {
      const rows = await api('/api/lease/preview', data());
      const sum = rows.reduce((a, i) => a + i.amount, 0);
      fill(plan, table([['#', 0, (i) => i.seq], [t('due_date'), 0, (i) => day(i.due)], [t('rent'), 1, (i) => money(i.rent)],
        [t('commission'), 1, (i) => money(i.commission)], [t('vat'), 1, (i) => money(i.vat)], [t('total'), 1, (i) => money(i.amount)]], rows),
        h('div', { class: 'totals' }, kv(t('total'), money(sum), 'b')));
    } catch (e) { fill(plan, h('div', { class: 'muted' }, e.message)); }
  }, 250); };
  for (const k of ['start', 'months', 'every_months', 'annual_rent', 'increase_pct', 'commission_annual', 'commission_fixed', 'water', 'services', 'deposit', 'vat_mode'])
    f[k].addEventListener('input', preview);
  if (propertyId) { f.property_id.value = propertyId; units(); }
  if (unitId) { f.unit_id.value = unitId; pickUnit(); }
  const save = async () => {
    const r = await run(() => api('/api/lease', data()));
    if (r) { toast(t('saved')); go('#/lease/' + r.id); }
  };
  return h('div', {},
    h('h2', {}, h('a', { href: 'javascript:history.back()' }, back()), t('new_lease')),
    h('div', { class: 'card' }, h('div', { class: 'form' },
      h('div', { class: 'sec' }, t('property_unit_info')),
      field(t('property') + ' *', f.property_id), field(t('unit') + ' *', f.unit_id), field(t('lease_no'), f.no), field(t('purpose'), f.purpose),
      field(t('electricity_reading'), f.electricity_reading),
      h('div', { class: 'sec' }, t('tenant_info')),
      field(t('tenant') + ' *', f.tenant_id), h('a', { class: 'btn light', href: '#/edit/tenants/new', style: 'align-self:end' }, '+ ' + t('new_tenant')),
      h('div', { class: 'sec' }, t('lease_dates')),
      field(t('sign_date'), f.sign_date), field(t('start'), f.start), field(t('months'), f.months), field(t('pay_every_months'), f.every_months),
      h('div', { class: 'sec' }, t('financial_settings')),
      field(t('annual_rent') + ' *', f.annual_rent), field(t('increase_pct'), f.increase_pct), field(t('commission_annual'), f.commission_annual),
      field(t('commission_fixed'), f.commission_fixed), field(t('water'), f.water), field(t('services'), f.services), field(t('deposit'), f.deposit),
      field(t('vat_mode'), f.vat_mode), field(t('lease_terms'), f.terms, 'wide'))),
    h('h3', {}, t('payment_schedule')), plan,
    h('div', { class: 'bar', style: 'margin-top:14px' }, h('span', { class: 'grow' }), h('button', { onclick: save }, t('save'))));
};

// ------------------------------------------------------------------ rent status
views.rent_status = async () => {
  const rows = await api('/api/rent_status');
  let f = 'all', q = '';
  const box = h('div', {}), stats = h('div', { class: 'stats' });
  const sum = (s) => rows.filter((r) => s === 'all' || r.state === s).reduce((a, r) => a + r.left, 0);
  const draw = () => {
    fill(stats, [['overdue', 'red'], ['soon', 'warn'], ['later', 'green'], ['all', '']].map(([s, cls]) =>
      h('div', { class: 'stat click ' + cls, style: f === s ? 'outline:3px solid #90caf9' : null, onclick: () => { f = s; draw(); } },
        h('small', {}, t({ overdue: 'overdue', soon: 'due_in_30_days', later: 'regular', all: 'all' }[s])), h('b', {}, money(sum(s))))));
    const list = rows.filter((r) => (f === 'all' || r.state === f) && has(q, r.tenant, r.property, r.unit, r.lease_no));
    if (!list.length) return fill(box, empty());
    fill(box, h('div', { class: 'scroll' }, h('table', {},
      h('thead', {}, h('tr', {}, [t('due_date'), t('tenant'), t('property'), t('unit'), t('mobile'), t('remaining'), t('status'), ''].map((x, i) => h('th', { class: i === 5 ? 'n' : null }, x)))),
      h('tbody', {}, list.map((r) => h('tr', { class: 'click row-' + r.state, onclick: () => go('#/lease/' + r.lease_id) },
        h('td', {}, day(r.due)), h('td', {}, r.tenant), h('td', {}, r.property), h('td', {}, r.unit), h('td', {}, r.mobile || ''),
        h('td', { class: 'n' }, money(r.left)),
        h('td', {}, dueTag(r.state), r.state === 'overdue' ? h('span', { class: 'muted', style: 'margin-inline-start:6px;font-size:12px' }, t('days_late').replace('{n}', r.late)) : null),
        h('td', {}, h('button', { class: 'light', onclick: (e) => { e.stopPropagation(); go('#/receive/' + r.lease_id); } }, t('receive')))))))));
  };
  draw();
  return h('div', {}, h('h2', {}, t('rent_status'), h('span', { class: 'grow' }), search((v) => { q = v; draw(); })), stats, box);
};

// ------------------------------------------------------------------ receipts
function receiptsTable(list) {
  return table([['#', 0, (r) => r.id], [t('date'), 0, (r) => day(r.date)], [t('received_from'), 0, (r) => r.tenant || ''],
    [t('lease'), 0, (r) => r.lease_no || ''], [t('method'), 0, (r) => t(r.method)], [t('amount'), 1, (r) => money(r.amount)],
    ['', 0, (r) => r.voided ? h('span', { class: 'tag red' }, t('voided')) : null]], list, (r) => receiptMenu(r));
}
async function receiptMenu(r) {
  const v = await modal(t('receipt_voucher') + ' #' + r.id, h('div', {}, kv(t('received_from'), r.tenant || ''), kv(t('amount'), money(r.amount), 'b')),
    [[t('cancel'), null], ...(r.voided ? [] : [[t('void_receipt'), 'void', 'danger']]), [t('print'), 'print']]);
  if (v === 'print') pdf('/api/receipt/pdf?id=' + r.id);
  if (v === 'void' && await confirmBox(t('void_receipt_confirm'))) {
    if (await run(() => api('/api/receipt/void', { id: r.id }))) { toast(t('saved')); route(); }
  }
}
views.receipts = async () => {
  const rows = await api('/api/receipts');
  let q = '';
  const box = h('div', {});
  const draw = () => fill(box, receiptsTable(rows.filter((r) => has(q, r.id, r.tenant, r.lease_no, r.property))));
  draw();
  return h('div', {}, h('h2', {}, t('receipts'), h('span', { class: 'grow' }), search((v) => { q = v; draw(); }),
    h('a', { class: 'btn', href: '#/receive' }, '+ ' + t('new_receipt'))), box);
};

views.receive = async (leaseId) => {
  const leases = (await api('/api/leases')).filter((l) => (l.status !== 'terminated' && l.total - l.paid > 0.004) || String(l.id) === leaseId);
  const f = {
    lease_id: h('select', {}, h('option', { value: '' }, t('no_lease')),
      leases.map((l) => h('option', { value: l.id }, (l.no || l.id) + ' · ' + l.tenant + ' · ' + l.property + ' / ' + l.unit))),
    payer: h('input', {}), date: h('input', { type: 'date', value: M.today }), amount: h('input', { inputmode: 'decimal' }),
    method: h('select', {}, ['cash', 'transfer', 'card', 'cheque'].map((m) => h('option', { value: m }, t(m)))),
    ref: h('input', {}), note: h('input', {}),
  };
  const due = h('div', {});
  const payerRow = field(t('received_from') + ' *', f.payer);
  const pick = async () => {
    payerRow.hidden = !!f.lease_id.value;
    if (!f.lease_id.value) return fill(due);
    const d = await api('/api/lease?id=' + f.lease_id.value);
    const open = d.plan.filter((i) => i.left > 0.004);
    const now = open.filter((i) => i.state !== 'later').reduce((a, i) => a + i.left, 0);
    f.amount.value = r2(now > 0 ? now : (open[0] ? open[0].left : 0)) || '';
    fill(due, open.length ? table([['#', 0, (i) => i.seq], [t('due_date'), 0, (i) => day(i.due)], [t('remaining'), 1, (i) => money(i.left)],
      [t('status'), 0, (i) => dueTag(i.state)]], open) : empty());
  };
  f.lease_id.onchange = pick;
  if (leaseId) f.lease_id.value = leaseId;
  await pick();
  const save = async () => {
    const data = {}; for (const [k, el] of Object.entries(f)) data[k] = el.value;
    const r = await run(() => api('/api/receipt', data));
    if (r) { toast(t('saved')); pdf('/api/receipt/pdf?id=' + r.id); go('#/receipts'); }
  };
  return h('div', {},
    h('h2', {}, h('a', { href: 'javascript:history.back()' }, back()), t('new_receipt')),
    h('div', { class: 'card' }, h('div', { class: 'form' }, field(t('lease'), f.lease_id, 'wide'), payerRow, field(t('date'), f.date),
      field(t('amount') + ' *', f.amount), field(t('method'), f.method), field(t('reference'), f.ref), field(t('note'), f.note))),
    h('h3', {}, t('open_installments')), due,
    h('div', { class: 'bar', style: 'margin-top:14px' }, h('span', { class: 'grow' }), h('button', { onclick: save }, t('save'))));
};

// ------------------------------------------------------------------ tax invoices
views.invoices = async () => {
  const rows = await api('/api/invoices');
  const z = { reported: 'green', rejected: 'red', pending: 'orange' };
  return h('div', {}, h('h2', {}, t('tax_invoices')),
    rows.length ? table([['#', 0, (i) => (i.type === '381' ? 'CN-' : 'INV-') + i.id], [t('date'), 0, (i) => day(i.date)],
      [t('buyer'), 0, (i) => i.buyer || ''], [t('lease'), 0, (i) => i.lease_no || ''], [t('net'), 1, (i) => money(i.net)],
      [t('vat'), 1, (i) => money(i.vat)], [t('total'), 1, (i) => money(i.total)],
      ['ZATCA', 0, (i) => i.zatca ? h('span', { class: 'tag ' + (z[i.zatca] || '') }, t('zatca_status_' + i.zatca)) : '']],
    rows, (i) => pdf('/api/invoice/pdf?id=' + i.id)) : h('div', { class: 'card muted' }, t('no_invoices')));
};

// ------------------------------------------------------------------ reports
views.reports = async () => {
  const list = await api('/api/reports');
  return h('div', {}, h('h2', {}, t('reports')),
    h('div', { class: 'tiles' }, list.map((r) => h('a', { class: 'tile', href: '#/report/' + r.kind }, h('span', { style: 'background:#2E7D32' }), t(r.key)))));
};
const reportState = {};
views.report = async (kind) => {
  const list = await api('/api/reports');
  const k = list.find((r) => r.kind === kind);
  if (!k) return empty();
  const st = reportState[kind] || (reportState[kind] = {});
  const out = h('div', {});
  const party = k.party ? h('select', {}) : null;
  if (party) {
    const ps = await api('/api/parties?kind=' + k.party);
    fill(party, h('option', { value: '' }, '—'), ps.map((p) => h('option', { value: p.id }, p.name)));
    if (st.party) party.value = st.party;
    party.onchange = () => { st.party = party.value; load(); };
  }
  const url = (base) => base + '?kind=' + kind + (k.period ? '&from=' + st.from + '&to=' + st.to : '') + (st.party ? '&party=' + st.party : '');
  async function load() {
    if (k.party && !st.party) return fill(out, h('div', { class: 'card muted' }, t('pick_' + k.party)));
    try {
      const d = await api(url('/api/report'));
      fill(out,
        d.subtitle ? h('h3', {}, d.subtitle) : null,
        d.tables.map((tb) => h('div', { class: 'card' }, tb.caption ? h('h3', {}, tb.caption) : null,
          tb.rows.length ? h('div', { class: 'scroll' }, h('table', {},
            h('thead', {}, h('tr', {}, tb.headers.map((x, i) => h('th', { class: tb.numeric.includes(i) ? 'n' : null }, x)))),
            h('tbody', {}, tb.rows.map((r) => h('tr', {}, r.map((c, i) => h('td', { class: tb.numeric.includes(i) ? 'n' : null }, c)))),
              tb.total ? h('tr', { style: 'font-weight:700' }, tb.total.map((c, i) => h('td', { class: tb.numeric.includes(i) ? 'n' : null }, c))) : null))) : empty())),
        d.totals.length ? h('div', { class: 'totals' }, d.totals.map(([a, b], i) => kv(a, b, i === d.totals.length - 1 ? 'b' : null))) : null);
    } catch (e) { if (!(e instanceof SignIn)) fill(out, h('div', { class: 'card red' }, e.message)); }
  }
  const bar = k.period ? periodBar(st, () => { route(); }) : null;
  await load();
  return h('div', {},
    h('h2', {}, h('a', { href: '#/reports' }, back()), t(k.key), h('span', { class: 'grow' }),
      h('button', { class: 'light', onclick: () => { if (!k.party || st.party) pdf(url('/api/report/pdf')); } }, t('print'))),
    bar, party ? h('div', { class: 'bar', style: 'margin-bottom:12px' }, field(t(k.party), party)) : null, out);
};

// ------------------------------------------------------------------ settings
views.settings = async () => {
  const s = await api('/api/settings');
  const f = {};
  const inp = (k, attrs) => (f[k] = h('input', Object.assign({ value: s[k] || '' }, attrs || {})));
  f.lease_terms = h('textarea', { rows: 5 }, s.lease_terms || '');
  f.footer = h('textarea', { rows: 2 }, s.footer || '');
  return h('div', {},
    h('h2', {}, t('settings')),
    h('div', { class: 'card' },
      h('h3', {}, t('office_info')),
      h('div', { class: 'form' },
        field(t('office_name'), inp('office_name')), field(t('office_slogan'), inp('office_slogan')),
        field(t('office_phone'), inp('office_phone')), field(t('office_cr'), inp('office_cr')),
        field(t('office_address'), inp('office_address'), 'wide'), field(t('vat_number'), inp('tax_number')),
        field(t('vat_rate'), inp('vat_rate', { inputmode: 'decimal' })), field(t('currency'), inp('currency')),
        field(t('lease_terms'), f.lease_terms, 'wide'), field(t('footer'), f.footer, 'wide')),
      h('div', { class: 'bar', style: 'margin-top:14px' }, h('span', { class: 'muted grow' }, t('web_settings_hint')),
        h('button', { onclick: async () => {
          const data = {};
          for (const [k, el] of Object.entries(f)) data[k] = el.value;
          const m = await run(() => api('/api/settings', data));
          if (m) { M = Object.assign(M, m); header(); toast(t('saved')); }
        } }, t('save')))),
    h('div', { class: 'card' }, h('h3', {}, t('backup')),
      h('div', { class: 'bar' }, h('a', { class: 'btn', href: '/api/backup' }, t('download_backup')))));
};

// ------------------------------------------------------------------ start
api('/api/home').then(showApp).catch((e) => { if (!(e instanceof SignIn)) showLogin(); });
</script>
</body>
</html>
''';
