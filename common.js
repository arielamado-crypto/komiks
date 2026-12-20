// =====================================================================
//  KOMIKS SHOP - shared helpers (reader + admin)
//  Developer: Sir Ariel L. Amado
// =====================================================================
const CFG = window.KOMIKS_CONFIG || {};
const NOT_CONFIGURED = !CFG.SUPABASE_URL || /YOUR-PROJECT/.test(CFG.SUPABASE_URL) || /YOUR-/.test(CFG.SUPABASE_ANON_KEY || 'YOUR-');
const sb = NOT_CONFIGURED ? null : supabase.createClient(CFG.SUPABASE_URL, CFG.SUPABASE_ANON_KEY);
const BUCKET = 'komiks';

const $ = id => document.getElementById(id);
const val = id => ($(id) ? $(id).value.trim() : '');
const pad = n => String(n).padStart(3, '0');

function showNotConfigured() {
  document.body.innerHTML = `<div class="wrap"><div class="panel" style="max-width:520px;margin:60px auto">
    <h1>Almost there!</h1>
    <p>Open <b>config.js</b> and put your Supabase <b>Project URL</b> and <b>anon / publishable key</b>.</p>
    <p class="muted">See README.md, steps 1 to 4.</p></div></div>`;
}

function pubUrl(path) {
  if (!path || !sb) return '';
  return sb.storage.from(BUCKET).getPublicUrl(path).data.publicUrl;
}

// ---------- base64 ----------
function b64e(buf) {
  const b = new Uint8Array(buf); let s = '';
  for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
  return btoa(s);
}
function b64d(s) {
  const bin = atob(s); const u = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
  return u;
}

// ---------- AES-GCM encryption ----------
async function newKeyB64() {
  const k = await crypto.subtle.generateKey({ name: 'AES-GCM', length: 256 }, true, ['encrypt', 'decrypt']);
  return b64e(await crypto.subtle.exportKey('raw', k));
}
function importKey(b64) {
  return crypto.subtle.importKey('raw', b64d(b64), 'AES-GCM', false, ['encrypt', 'decrypt']);
}
async function encryptBytes(key, data) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, data);
  const out = new Uint8Array(12 + ct.byteLength);
  out.set(iv); out.set(new Uint8Array(ct), 12);
  return out;
}
function decryptBytes(key, buf) {
  const u = new Uint8Array(buf);
  return crypto.subtle.decrypt({ name: 'AES-GCM', iv: u.slice(0, 12) }, key, u.slice(12));
}

// ---------- UI helpers ----------
function esc(s) {
  return String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}
function peso(n) {
  return '₱' + Number(n || 0).toLocaleString('en-PH', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
}
function rpcErr(e) {
  return (e && (e.message || e.error_description || e.details)) || 'Something went wrong. Check your internet.';
}
function toast(msg, type = '') {
  let box = $('toast');
  if (!box) { box = document.createElement('div'); box.id = 'toast'; document.body.appendChild(box); }
  const t = document.createElement('div');
  t.className = 'toast ' + type; t.textContent = msg;
  box.appendChild(t);
  setTimeout(() => t.remove(), 4200);
}
async function copyText(text) {
  try { await navigator.clipboard.writeText(text); toast('Copied!', 'ok'); }
  catch (e) {
    const ta = document.createElement('textarea'); ta.value = text; document.body.appendChild(ta);
    ta.select(); document.execCommand('copy'); ta.remove(); toast('Copied!', 'ok');
  }
}
function modal(html, wide) {
  const r = $('modalRoot');
  r.innerHTML = `<div class="modal-bg" onclick="if(event.target===this)closeModal()">
    <div class="modal panel ${wide ? 'wide' : ''}"><button class="x" onclick="closeModal()" aria-label="Close">×</button>${html}</div></div>`;
  return r.querySelector('.modal');
}
