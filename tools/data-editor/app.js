let DB = { files: [], items: [], modules: [], recipes: [], hulls: [], weapons: {}, docs: {}, nextIds: {} };
let DRAFT = { items: {}, modules: {}, recipes: {}, hulls: {}, weapons: {}, docs: {}, raw: {} };
let STATE = {
  tab: 'items',
  search: '',
  filter1: '',
  filter2: '',
  sortKey: 'id',
  sortDir: 1,
  selectedId: null,
  docSection: {},
  rawFile: 'items.toml',
  rawDisk: {},
  checkFail: null, // what the data check said when it refused a save
};

function draftCount() {
  return pendingRecords().reduce((n, r) => n + (r.rows ? r.rows.length : 1), 0);
}

function updateDraftBadges() {
  pruneDrafts();
  const n = draftCount();
  if (n === 0) STATE.checkFail = null;
  const btn = document.getElementById('btnPending');
  btn.textContent = n > 0 ? `Pending Changes (${n})` : 'No changes';
  btn.disabled = n === 0;
  btn.className = n > 0 ? 'btn pending' : 'btn';

  const counts = {
    items: mergedItems().length,
    modules: mergedModules().length,
    recipes: mergedRecipes().length,
    hulls: mergedHulls().length,
    weapons: Object.keys((DB.weapons && DB.weapons.classes) || {}).length,
    raw: (DB.files || []).length,
  };
  document.querySelectorAll('.side .tab').forEach(tab => {
    const key = tab.dataset.tab;
    const dirty = key.startsWith('doc:') ? Boolean(DRAFT.docs[key.slice(4)]) : Object.keys(DRAFT[key] || {}).length > 0;
    let end = tab.querySelector('.end');
    if (!end) {
      end = document.createElement('span');
      end.className = 'end';
      end.style.cssText = 'display:flex;align-items:center;gap:8px';
      tab.appendChild(end);
    }
    end.innerHTML = `${dirty ? '<span class="dot"></span><span class="sr-only">has changes</span>' : ''}${counts[key] ? `<span class="count">${counts[key]}</span>` : ''}`;
  });
  markDocInputs();
  // Undo buttons show only while their record has a change
  document.querySelectorAll('[data-action="revert"]').forEach(b => {
    b.hidden = DRAFT[b.dataset.bucket]?.[b.dataset.key] === undefined;
  });
}

// The structured files' boxes carry a path instead of a value to compare with
function markDocInputs() {
  document.querySelectorAll('[data-doc-input][data-path]').forEach(el => {
    if (el.type === 'checkbox') return;
    const path = JSON.parse(el.dataset.path);
    const text = doc => JSON.stringify(getByPath(doc, path) ?? null);
    el.classList.toggle('changed', text(DB.docs?.[el.dataset.fname]) !== text(getDocView(el.dataset.fname)));
  });
}

/* ======================== PENDING CHANGES ======================== */
const BUCKET_FILE = {
  items: 'items.toml', modules: 'modules.toml', recipes: 'recipes.toml', hulls: 'hulls.toml', weapons: 'weapons.toml',
};

function baseRecord(bucket, key) {
  if (bucket === 'weapons') return DB.weapons?.classes?.[key];
  if (bucket === 'docs') return DB.docs?.[key];
  return (DB[bucket] || []).find(x => String(x.id) === String(key));
}

// A record as name -> value pairs, one per thing a person would call a field.
// Empty, false and missing all mean "not set".
function recordLeaves(bucket, rec) {
  const out = new Map();
  const put = (name, v) => {
    if (typeof v === 'string') v = v.trim();
    if (v == null || v === '' || v === false) return;
    if (typeof v === 'object') {
      const many = Array.isArray(v) && v.length > 1;
      for (const [k, c] of Object.entries(v)) {
        put(Array.isArray(v) ? (many ? `${name} ${Number(k) + 1}` : name) : name ? `${name}, ${humanize(k)}` : humanize(k), c);
      }
    } else out.set(name, v);
  };
  const names = PENDING_LABEL[bucket] || {};
  for (const [k, v] of Object.entries(rec || {})) {
    if (k === 'id' || k.startsWith('_')) continue;
    if (bucket === 'items' && k === 'price' && !Number(v)) continue;
    if (bucket === 'modules' && k === 'effects') {
      for (const a of moduleAttrs(rec)) out.set(`${a.label}${a.how === 'add' ? ' (added)' : ''}`, a.text);
    } else if (bucket === 'recipes' && (k === 'inputs' || k === 'outputs')) {
      const sum = {};
      for (const x of v || []) sum[x.item] = (sum[x.item] || 0) + Number(x.count || 0);
      for (const [item, count] of Object.entries(sum)) out.set(`${k === 'inputs' ? 'Input' : 'Output'}, ${item}`, count);
    } else if (bucket === 'hulls' && (k === 'stats' || k === 'capacitor')) {
      for (const [sk, sv] of Object.entries(v || {})) put(names[sk] || humanize(sk), sv);
    } else if (bucket === 'weapons' && (k === 'optimal_m' || k === 'falloff_m')) {
      put(names[k], `${fmtKm(v)} km`);
    } else {
      put(names[k] || humanize(k), v);
    }
  }
  return out;
}

const PENDING_LABEL = {
  items: {},
  modules: { ability: 'Special', item: 'Linked item', size: 'Weapon size' },
  recipes: { class: 'Category' },
  hulls: {
    maxHealth: 'Hull', maxShield: 'Shield', shieldRegen: 'Shield regen', maxCharge: 'Capacitor', chargeRate: 'Recharge',
    moduleSlots: 'Module slots', auxiliarySlots: 'Auxiliary slots', keystoneSlots: 'Keystone slots',
    cargoCapacity: 'Cargo', sensor: 'Sensors', scale: 'Model scale', sockets: 'Weapon mount', item: 'Linked item', bonuses: 'Bonus',
  },
  weapons: { optimal_m: 'Optimal', falloff_m: 'Falloff', shield_mult: 'Against shields', armor_mult: 'Against armor', anti_swarm: 'Anti-swarm' },
};

function diffRecord(bucket, base, cur) {
  const a = recordLeaves(bucket, base), b = recordLeaves(bucket, cur);
  const rows = [];
  for (const name of new Set([...a.keys(), ...b.keys()])) {
    const was = a.get(name), now = b.get(name);
    if (was !== now) rows.push({ name, was, now });
  }
  return rows;
}

// Everything not saved yet, one entry per record. No `rows` means the whole record is new.
function pendingRecords() {
  const out = [];
  for (const bucket of ['items', 'modules', 'recipes', 'hulls', 'weapons', 'docs']) {
    for (const [key, cur] of Object.entries(DRAFT[bucket])) {
      const base = baseRecord(bucket, key);
      const file = bucket === 'docs' ? key : BUCKET_FILE[bucket];
      const title = bucket === 'docs' ? docTitle(key) : bucket === 'weapons' ? weaponTitle(key, cur) : (cur.name || `New ${recordKindLabel(bucket).toLowerCase()}`);
      out.push({ bucket, key, file, title, rows: base ? diffRecord(bucket, base, cur) : null });
    }
  }
  for (const [key, text] of Object.entries(DRAFT.raw)) {
    const lines = t => `${String(t ?? '').split('\n').length} lines`;
    out.push({ bucket: 'raw', key, file: key, title: key, rows: [{ name: 'Text of the file', was: lines(STATE.rawDisk[key]), now: lines(text), edited: true }] });
  }
  return out;
}

// An edit typed back to what is on disk is no longer an edit
function pruneDrafts() {
  for (const r of pendingRecords()) {
    if (r.rows && r.rows.length === 0) delete DRAFT[r.bucket][r.key];
  }
}

function changeText(row) {
  if (row.edited) return 'Edited';
  if (row.was === undefined) return 'Added';
  if (row.now === undefined) return 'Removed';
  if (typeof row.was === 'number' && typeof row.now === 'number' && row.was !== 0) {
    const pct = ((row.now - row.was) / Math.abs(row.was)) * 100;
    return `${pct > 0 ? '+' : '−'}${Math.abs(pct) < 10 ? +Math.abs(pct).toFixed(1) : Math.abs(pct).toFixed(0)}%`;
  }
  return 'Edited';
}

function valueText(v) {
  if (v === undefined) return '–';
  if (v === true) return 'Yes';
  return typeof v === 'number' ? v.toLocaleString(undefined, { maximumFractionDigits: 6 }) : String(v);
}

function renderPending(app) {
  app.dataset.tab = 'pending';
  const recs = pendingRecords();
  const n = draftCount();
  const files = [...new Set(recs.map(r => r.file))];
  const renamed = recs.some(r => r.bucket === 'items' && r.rows?.some(x => x.name === 'Name'));
  if (!n) {
    app.innerHTML = '<div class="pending-page"><div class="pending-list"><h1>Pending Changes</h1><p class="dim">Nothing to save. Edits you make are listed here first.</p></div></div>';
    return;
  }
  const fail = STATE.checkFail;
  app.innerHTML = `
    <div class="pending-page">
      <div class="pending-list">
        <h1>Pending Changes</h1>
        ${recs.map(r => `
          <section class="pending-rec">
            <header>
              <h2>${esc(r.title)}</h2>
              <span class="dim spacer">${esc(r.file)}</span>
              <button type="button" class="btn quiet sm" data-action="revert" data-bucket="${esc(r.bucket)}" data-key="${esc(r.key)}" aria-label="Undo all changes to ${esc(r.title)}">Undo all</button>
            </header>
            ${r.rows ? `<table>
              <thead><tr><th scope="col" style="width:34%">Field</th><th scope="col" class="num">Was</th><th scope="col" class="num">Now</th><th scope="col" class="num" style="width:16%">Change</th></tr></thead>
              <tbody>${r.rows.map(x => `<tr>
                <th scope="row" title="${esc(x.name)}">${esc(x.name)}</th>
                <td class="num dim" title="${esc(valueText(x.was))}">${esc(valueText(x.was))}</td>
                <td class="num chg" title="${esc(valueText(x.now))}">${esc(valueText(x.now))}</td>
                <td class="num">${esc(changeText(x))}</td>
              </tr>`).join('')}</tbody>
            </table>` : '<p class="dim" style="padding:4px 12px">New record</p>'}
          </section>`).join('')}
      </div>
      <aside class="pending-side" aria-label="Save">
        ${fail ? `<section class="problem" role="alert"><h2>The data check found a problem</h2><p>Nothing was saved. Fix it, then save again.</p><pre>${esc(fail)}</pre></section>`
    : '<section class="sect"><h2>Before you save</h2><p class="dim">The data check runs as you save. If it finds a problem, the files stay as they were.</p></section>'}
        <section class="sect"><h2>Files written</h2>${files.map(f => `<div>${esc(f)}</div>`).join('')}
          ${renamed ? '<p class="dim">A renamed item is also renamed in every file that uses it.</p>' : ''}</section>
        <div class="actions">
          <button type="button" class="btn primary" data-action="save-all">Check and save</button>
          ${fail ? '<button type="button" class="btn" data-action="save-anyway">Save anyway</button>' : ''}
          <button type="button" class="btn quiet" data-action="discard-all">Discard all</button>
        </div>
      </aside>
    </div>`;
}

/* ======================== NAMES AND FORM ROWS ======================== */
const CLASS_NAME = { S: 'Small', M: 'Medium', L: 'Large', C: 'Capital' };
const SLOT_NAME = { weapon: 'Weapon', module: 'Module', auxiliary: 'Auxiliary', keystone: 'Keystone' };

function humanize(key) {
  const s = String(key ?? '').replace(/_/g, ' ').replace(/([a-z0-9])([A-Z])/g, '$1 $2').trim().toLowerCase();
  return (s ? s[0].toUpperCase() + s.slice(1) : '').replace(/\bnpc(s?)\b/i, 'NPC$1');
}

function docTitle(fname) {
  return fname === 'npcs.toml' ? 'NPCs' : humanize(fname.replace(/\.toml$/, ''));
}

function weaponTitle(key, c) {
  return humanize((c && c.label) || key);
}

function optionsHtml(pairs, cur) {
  const list = pairs.some(([v]) => String(v) === String(cur ?? '')) ? pairs : [...pairs, [cur, String(cur)]]; // never lose a value we do not know
  return list.map(([v, t]) => `<option value="${esc(v)}" ${String(v) === String(cur ?? '') ? 'selected' : ''}>${esc(t)}</option>`).join('');
}

function sameValue(a, b) {
  if (String(a ?? '') === String(b ?? '')) return true;
  return a !== '' && b !== '' && a != null && b != null && Number(a) === Number(b);
}

// One line of the inspector. `orig` is the value on disk: a changed line shows it struck out.
function propRow({ id, label, value = '', orig, unit = '', type = 'number', attrs = '', options = null }) {
  const changed = orig !== undefined && !sameValue(value, orig);
  const origAttr = orig !== undefined ? ` data-orig="${esc(orig ?? '')}"` : '';
  const cls = changed ? ' class="changed"' : '';
  const control = options
    ? `<select id="${esc(id)}"${cls}${origAttr}>${optionsHtml(options, value)}</select>`
    : `<input id="${esc(id)}"${cls} type="${type}"${type === 'number' ? ' step="any"' : ''} value="${esc(value ?? '')}"${origAttr}${attrs ? ' ' + attrs : ''}>`;
  if (type !== 'number' || options) return `<div class="prop wide"><label for="${esc(id)}">${esc(label)}</label>${control}</div>`;
  return `<div class="prop"><label for="${esc(id)}">${esc(label)}</label><s class="was"${changed ? '' : ' hidden'}>${esc(orig ?? '')}</s>${control}<span class="unit">${esc(unit)}</span></div>`;
}

function markChanged(el) {
  const orig = el.dataset.orig;
  if (orig === undefined) return;
  const changed = !sameValue(el.value, orig);
  el.classList.toggle('changed', changed);
  const was = el.parentElement?.querySelector('.was');
  if (was) was.hidden = !changed || orig === '';
}

function sect(title, body, right = '', id = '') {
  return `<section class="sect"${id ? ` id="${id}"` : ''}><div class="sect-head"><h2>${esc(title)}</h2>${right}</div>${body}</section>`;
}

function editorHead({ bucket, rec, inputId, placeholder, sub }) {
  return `<div class="editor-head">
      <div>
        <input class="title-input" id="${inputId}" aria-label="Name" placeholder="${esc(placeholder)}" value="${esc(rec.name || '')}">
        <div class="editor-sub">${esc(sub)}</div>
      </div>
      <button type="button" class="btn quiet sm" data-action="revert" data-bucket="${bucket}" data-key="${esc(rec.id)}"${DRAFT[bucket][rec.id] ? '' : ' hidden'}>Undo</button>
    </div>`;
}

function proseField(id, value) {
  return `<textarea class="prose" id="${id}" aria-label="Description" placeholder="Add a description">${esc(value)}</textarea>`;
}

function linkedItemHtml(name) {
  const it = mergedItems().find(i => i.name === name);
  return it ? `<button type="button" class="link" data-goto-tab="items" data-goto-id="${esc(it.id)}">Open ${esc(name)}</button>` : '';
}

function segHtml(name, label, pairs) {
  return `<div class="seg" role="group" aria-label="${esc(label)}">${pairs.map(([v, t]) =>
    `<button type="button" class="seg-btn" data-seg="${name}" data-value="${esc(v)}" aria-pressed="${STATE[name] === v}">${esc(t)}</button>`).join('')}</div>`;
}

function syncListTools(app) {
  const srch = document.getElementById('srch');
  if (srch && srch.value !== STATE.search) srch.value = STATE.search;
  const flt = document.getElementById('flt1');
  if (flt && flt.value !== STATE.filter1) flt.value = STATE.filter1;
  app.querySelectorAll('.seg-btn').forEach(b => b.setAttribute('aria-pressed', String(STATE[b.dataset.seg] === b.dataset.value)));
  syncSortHeaders(app);
}

// Lists always have a record open; the first one until another is picked
function pickSelected(all, rows) {
  let sel = all.find(r => r.id === STATE.selectedId) || null;
  if (!sel && rows.length) {
    sel = rows[0];
    STATE.selectedId = sel.id;
  }
  return sel;
}

function refreshSelectedRow(bucket, rec) {
  const tr = document.querySelector('tr.selected');
  if (!tr) return;
  updateRowIdCell(tr, bucket, rec, Boolean(DRAFT[bucket][rec.id]));
  tr.querySelectorAll('td[data-edit]').forEach(td => updateEditableCell(td, bucket, rec, td.dataset.edit));
  tr.querySelectorAll('td[data-live]').forEach(td => { td.innerHTML = liveCellHtml(rec, td.dataset.live); });
}

// Cells worked out from the record rather than typed
function liveCellHtml(rec, kind) {
  if (kind === 'attrs') return attrsHtml(rec);
  if (kind === 'special') return esc(rec.ability ? humanize(rec.ability.key) : '');
  const { inCost, outVal, margin } = recipeSums(rec);
  if (kind === 'cost') return inCost ? inCost.toLocaleString() : '–';
  if (kind === 'value') return outVal.toLocaleString();
  if (!inCost) return '–';
  return `<span class="${margin > 5 ? 'good' : margin < -5 ? 'bad' : ''}">${margin >= 0 ? '+' : '−'}${Math.abs(margin).toFixed(0)}%</span>`;
}

function mergedList(baseList, draftMap) {
  const byId = new Map((baseList || []).map(x => [x.id, x]));
  for (const [k, v] of Object.entries(draftMap)) byId.set(parseId(k), v);
  return [...byId.values()];
}
function mergedItems()   { return mergedList(DB.items, DRAFT.items); }
function mergedModules() { return mergedList(DB.modules, DRAFT.modules); }
function mergedRecipes() { return mergedList(DB.recipes, DRAFT.recipes); }
function mergedHulls()   { return mergedList(DB.hulls, DRAFT.hulls); }

function nextAllocId(kind) {
  const baseNext = DB.nextIds[kind] || 1;
  const draftMap = kind === 'item' ? DRAFT.items : kind === 'module' ? DRAFT.modules : kind === 'hull' ? DRAFT.hulls : DRAFT.recipes;
  let mx = baseNext - 1;
  for (const k of Object.keys(draftMap)) mx = Math.max(mx, Number(k));
  return mx + 1;
}

const announce = (() => {
  const lastByKey = new Map();
  const queues = { polite: [], assertive: [] };
  const busy = { polite: false, assertive: false };
  function flush(kind) {
    const q = queues[kind];
    if (!q.length) { busy[kind] = false; return; }
    busy[kind] = true;
    const text = q.shift();
    const node = document.getElementById(kind === 'assertive' ? 'sr-alert' : 'sr-status');
    if (node) {
      if (node.textContent === text) {
        node.textContent = '';
        if (typeof requestAnimationFrame === 'function') {
          requestAnimationFrame(() => { node.textContent = text; });
        } else {
          setTimeout(() => { node.textContent = text; }, 0);
        }
      } else {
        node.textContent = text;
      }
    }
    setTimeout(() => flush(kind), 60);
  }
  return function announce(msg, { assertive = false, key = null } = {}) {
    const text = String(msg ?? '').trim();
    if (!text) return;
    if (key !== null) {
      if (lastByKey.get(key) === text) return;
      lastByKey.set(key, text);
    }
    const kind = assertive ? 'assertive' : 'polite';
    queues[kind].push(text);
    if (!busy[kind]) flush(kind);
  };
})();

function toast(msg, isErr = false) {
  const el = document.getElementById('toast');
  el.textContent = msg;
  el.className = isErr ? 'show err' : 'show';
  clearTimeout(el._t);
  el._t = setTimeout(() => { el.className = ''; }, 2800);
  announce(msg, { assertive: Boolean(isErr) });
}

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function sanitizeDomId(raw) {
  const str = String(raw ?? '');
  const clean = str.trim().replace(/[^A-Za-z0-9_-]+/g, '-').replace(/^-+|-+$/g, '') || 'field';
  if (clean === str && /^[A-Za-z0-9_-]+$/.test(str)) return clean;
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return `${clean}-${(h >>> 0).toString(36)}`;
}

function renderFormField({ id, label = '', labelHtml, controlHtml, hint = '', extraHtml = '', className = 'field', style = '' }) {
  const fieldId = id ? String(id) : `fld_${sanitizeDomId(label || 'control')}`;
  const lbl = labelHtml !== undefined ? labelHtml : esc(label);
  const hintHtml = hint ? `<span class="field-hint">${esc(hint)}</span>` : '';
  const styleAttr = style ? ` style="${style}"` : '';
  return `<div class="${className}"${styleAttr}><label for="${esc(fieldId)}">${lbl}</label>${controlHtml}${extraHtml}${hintHtml}</div>`;
}

function fieldInput({ id, label = '', labelHtml, value = '', type = 'text', className = '', attrs = '', hint = '', extraHtml = '', fieldStyle = '' }) {
  const fieldId = id ? String(id) : `fld_${sanitizeDomId(label || 'input')}`;
  const clsAttr = className ? ` class="${className}"` : '';
  const typeAttr = type && type !== 'text' ? ` type="${type}"` : '';
  const extra = attrs ? ` ${attrs}` : '';
  const controlHtml = `<input id="${esc(fieldId)}"${clsAttr}${typeAttr} value="${esc(value)}"${extra}>`;
  return renderFormField({ id: fieldId, label, labelHtml, controlHtml, hint, extraHtml, style: fieldStyle });
}

function fieldTextarea({ id, label = '', labelHtml, value = '', className = '', attrs = '', hint = '', fieldStyle = '' }) {
  const fieldId = id ? String(id) : `fld_${sanitizeDomId(label || 'textarea')}`;
  const clsAttr = className ? ` class="${className}"` : '';
  const extra = attrs ? ` ${attrs}` : '';
  const controlHtml = `<textarea id="${esc(fieldId)}"${clsAttr}${extra}>${esc(value)}</textarea>`;
  return renderFormField({ id: fieldId, label, labelHtml, controlHtml, hint, style: fieldStyle });
}

function fieldSelect({ id, label = '', labelHtml, optionsHtml = '', className = '', attrs = '', hint = '', fieldStyle = '' }) {
  const fieldId = id ? String(id) : `fld_${sanitizeDomId(label || 'select')}`;
  const clsAttr = className ? ` class="${className}"` : '';
  const extra = attrs ? ` ${attrs}` : '';
  const controlHtml = `<select id="${esc(fieldId)}"${clsAttr}${extra}>${optionsHtml}</select>`;
  return renderFormField({ id: fieldId, label, labelHtml, controlHtml, hint, style: fieldStyle });
}

function parseId(raw) {
  if (typeof raw === 'number') return raw;
  const s = String(raw ?? '');
  if (s !== '' && Number.isFinite(Number(s))) return Number(s);
  return s;
}

function fmtKm(v) {
  if (v == null || v === '') return '';
  const n = Number(v);
  return Number.isFinite(n) ? String(+(n / 1000).toFixed(3)) : String(v);
}

function fmtLocaleNum(v, fallbackHtml = '') {
  if (v == null || v === '' || v === 0) return fallbackHtml;
  const n = Number(v);
  return Number.isFinite(n) ? esc(n.toLocaleString()) : esc(v);
}

function fmtStatNum(v, fallback = 0) {
  if (v == null || v === '') return esc(Number(fallback).toLocaleString());
  const n = Number(v);
  return Number.isFinite(n) ? esc(n.toLocaleString()) : esc(v);
}

function cssEscape(val) {
  const s = String(val ?? '');
  if (typeof CSS !== 'undefined' && typeof CSS.escape === 'function') return CSS.escape(s);
  return s.replace(/["\\]/g, '\\$&');
}

function itemPriceMap() {
  const m = {};
  for (const it of mergedItems()) m[it.name] = Number(it.price || 0);
  return m;
}

const CSRF_TOKEN = document.querySelector('meta[name="csrf-token"]')?.getAttribute('content') || '';

async function api(url, opts = {}) {
  const method = (opts.method || 'GET').toUpperCase();
  const headers = new Headers(opts.headers || {});
  if (method === 'POST') {
    headers.set('X-CSRF-Token', CSRF_TOKEN);
    if (!headers.has('Content-Type')) {
      headers.set('Content-Type', 'application/json');
    }
  }
  const res = await fetch(url, { ...opts, headers });
  const data = await res.json();
  if (!res.ok) throw Object.assign(new Error(data.error || `HTTP ${res.status}`), { data });
  return data;
}

async function reloadAll() {
  if (draftCount() > 0 && !confirm(`Discard ${draftCount()} pending changes and reload from disk?`)) return;
  try {
    DB = await api('/api/data');
    clearDrafts();
    markActiveTab();
    if (STATE.tab === 'raw') await loadRawFile(STATE.rawFile);
    render();
  } catch (e) {
    toast(e.message, true);
  }
}

function refreshItemDatalist() {
  const dl = document.getElementById('allItemNames');
  dl.innerHTML = mergedItems().map(it => `<option value="${esc(it.name)}">`).join('');
}

async function saveAllDrafts(check = true) {
  if (draftCount() === 0) return;
  try {
    const items = Object.values(DRAFT.items);
    for (const it of items) {
      if (!it.name || !it.group) throw new Error(`${it.name || 'The new item'} needs a name and a group`);
    }
    const modules = Object.values(DRAFT.modules);
    for (const m of modules) {
      if (!m.name) throw new Error('The new module needs a name');
      if (!m.item) m.item = m.name;
    }
    const recipes = Object.values(DRAFT.recipes);
    for (const r of recipes) {
      if (!r.name || !r.class) throw new Error(`${r.name || 'The new recipe'} needs a name and a category`);
    }
    const hulls = Object.values(DRAFT.hulls);
    for (const h of hulls) {
      if (!h.name || !h.item) throw new Error(`${h.name || 'The new ship'} needs a name and a linked item`);
    }
    const weapons = Object.entries(DRAFT.weapons).map(([key, fields]) => ({ key, fields }));
    const n = draftCount();
    const res = await api('/api/save-all', {
      method: 'POST',
      body: JSON.stringify({ items, modules, recipes, hulls, weapons, docs: DRAFT.docs, raw: DRAFT.raw, check }),
    });
    DB = res.data;
    clearDrafts();
    if (STATE.tab === 'raw') await loadRawFile(STATE.rawFile);
    render();
    const renames = (res.cascades || []).length;
    const saved = `Saved ${n} change${n === 1 ? '' : 's'}${renames ? `, ${renames} renamed everywhere` : ''}`;
    if (!check) toast(`${saved} without the data check`);
    else if (res.check && !res.check.ok) toast(`${saved}, but the data check could not run: ${res.check.output}`, true);
    else toast(saved);
  } catch (e) {
    if (e.data && e.data.check) {
      STATE.checkFail = e.data.check.output || 'The check gave no details.';
      activateTab('pending');
    }
    toast(e.message, true);
  }
}

function clearDrafts() {
  DRAFT = { items: {}, modules: {}, recipes: {}, hulls: {}, weapons: {}, docs: {}, raw: {} };
  STATE.rawDisk = {};
  refreshItemDatalist();
  updateDraftBadges();
}

async function discardAllDrafts() {
  if (!confirm(`Discard all ${draftCount()} pending changes?`)) return;
  clearDrafts();
  if (STATE.tab === 'raw') await loadRawFile(STATE.rawFile);
  render();
  toast('Changes discarded');
}

function revertSingle(bucket, key) {
  if (!DRAFT[bucket]) return;
  delete DRAFT[bucket][key];
  refreshItemDatalist();
  updateDraftBadges();
  render();
  toast('Change undone');
}

window.addEventListener('keydown', e => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') {
    e.preventDefault();
    if (draftCount() > 0) saveAllDrafts();
  }
});

window.addEventListener('beforeunload', e => {
  if (draftCount() > 0) { e.preventDefault(); e.returnValue = ''; }
});

const TOOL_NAME = { 'data-check': 'Data check', 'duel-sim': 'Weapon duels', economy: 'Economy' };

async function runTool(kind) {
  const name = TOOL_NAME[kind] || kind;
  const drawer = document.getElementById('termDrawer');
  const title = document.getElementById('termTitle');
  const out = document.getElementById('termOut');
  drawer.classList.add('open');
  title.textContent = `${name} is running`;
  title.style.color = '';
  out.textContent = '';
  try {
    const res = await api('/api/validate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ kind }),
    });
    const summary = res.ok ? `${name} finished with no problems` : `${name} found a problem`;
    title.textContent = summary;
    title.style.color = res.ok ? '' : 'var(--red)';
    out.textContent = res.output || '(no output)';
    announce(summary, { assertive: !res.ok });
  } catch (e) {
    title.textContent = `${name} could not run`;
    title.style.color = 'var(--red)';
    out.textContent = e.message;
    announce(`${name} could not run: ${e.message}`, { assertive: true });
  }
}

// Drag-resizable bottom terminal drawer (remembers height in localStorage)
(() => {
  const drawer = document.getElementById('termDrawer');
  const resizer = document.getElementById('termResizer');
  if (!drawer || !resizer) return;
  const saved = Number(localStorage.getItem('meridian_term_height'));
  if (saved >= 80) drawer.style.height = saved + 'px';

  let startY = 0, startH = 0, dragging = false;
  resizer.addEventListener('mousedown', e => {
    dragging = true;
    startY = e.clientY;
    startH = drawer.getBoundingClientRect().height;
    resizer.classList.add('dragging');
    document.body.style.cursor = 'ns-resize';
    document.body.style.userSelect = 'none';
    e.preventDefault();
  });
  window.addEventListener('mousemove', e => {
    if (!dragging) return;
    const maxH = Math.max(120, window.innerHeight - 120);
    const nextH = Math.max(80, Math.min(maxH, Math.round(startH + (startY - e.clientY))));
    drawer.style.height = nextH + 'px';
  });
  window.addEventListener('mouseup', () => {
    if (!dragging) return;
    dragging = false;
    resizer.classList.remove('dragging');
    document.body.style.cursor = '';
    document.body.style.userSelect = '';
    localStorage.setItem('meridian_term_height', String(Math.round(drawer.getBoundingClientRect().height)));
  });
})();

async function activateTab(tab) {
  STATE.tab = tab;
  STATE.search = '';
  STATE.filter1 = '';
  STATE.filter2 = '';
  STATE.sortKey = 'id';
  STATE.sortDir = 1;
  STATE.selectedId = null;
  markActiveTab();
  if (tab === 'raw') await loadRawFile(STATE.rawFile);
  render(true);
}

function markActiveTab() {
  document.querySelectorAll('.side .tab').forEach(b => {
    if (b.dataset.tab === STATE.tab) b.setAttribute('aria-current', 'page');
    else b.removeAttribute('aria-current');
  });
}

// Open one record, from a search result or a link in another record
async function goTo({ gotoTab, gotoId, gotoSection }) {
  await activateTab(gotoTab);
  if (gotoSection) STATE.docSection[gotoTab.slice(4)] = gotoSection;
  if (gotoId) STATE.selectedId = parseId(gotoId);
  render();
  document.querySelector('tbody tr.selected')?.scrollIntoView({ block: 'center' });
}

/* ======================== SEARCH EVERYTHING ======================== */
function searchAll(q) {
  const has = (...parts) => parts.join(' ').toLowerCase().includes(q);
  const byName = (list, tab, sub) => list
    .filter(r => has(r.name, sub(r)) || String(r.id) === q)
    .sort((a, b) => Number(has(b.name)) - Number(has(a.name)))
    .map(r => ({ tab, id: r.id, name: r.name, sub: sub(r) }));
  const docs = [];
  for (const [fname, doc] of Object.entries(DB.docs || {})) {
    if (!document.querySelector(`.side .tab[data-tab="${cssEscape('doc:' + fname)}"]`)) continue;
    for (const s of collectDocSections(getDocView(fname))) {
      if (has(s.label, JSON.stringify(getByPath(getDocView(fname), s.path)))) docs.push({ tab: 'doc:' + fname, section: s.id, name: s.label, sub: docTitle(fname) });
    }
  }
  return [
    ['Ships', byName(mergedHulls(), 'hulls', h => h.role || '')],
    ['Equipment', byName(mergedModules(), 'modules', m => SLOT_NAME[m.slot] || m.slot || '')],
    ['Weapons', Object.entries(DB.weapons?.classes || {}).filter(([k, c]) => has(k, c.label)).map(([k, c]) => ({ tab: 'weapons', id: k, name: weaponTitle(k, c), sub: 'Weapon class' }))],
    ['Items', byName(mergedItems(), 'items', i => i.group || '')],
    ['Recipes', byName(mergedRecipes(), 'recipes', r => recipeClassLabel(r.class))],
    ['Other files', docs],
  ].filter(([, list]) => list.length);
}

function bindSearchAll() {
  const box = document.getElementById('find');
  const input = document.getElementById('findAll');
  const pop = document.getElementById('findResults');
  if (!box || !input || !pop) return;
  const show = () => {
    const q = input.value.trim().toLowerCase();
    pop.hidden = !q;
    if (!q) return;
    const groups = searchAll(q);
    pop.innerHTML = groups.map(([title, list]) => `<div class="side-label">${esc(title)}${list.length > 6 ? `, first 6 of ${list.length}` : ''}</div>${list.slice(0, 6).map(r =>
      `<button type="button" data-goto-tab="${esc(r.tab)}" data-goto-id="${esc(r.id ?? '')}" data-goto-section="${esc(r.section ?? '')}"><span class="spacer">${esc(r.name)}</span><span class="dim">${esc(r.sub)}</span></button>`).join('')}`).join('')
      || '<div class="side-label">Nothing matches</div>';
  };
  input.addEventListener('input', show);
  input.addEventListener('focus', show);
  box.addEventListener('keydown', e => {
    const hits = [...pop.querySelectorAll('button')];
    const at = hits.indexOf(document.activeElement);
    if (e.key === 'Escape') { pop.hidden = true; input.focus(); pop.hidden = true; }
    else if (e.key === 'Enter' && at < 0 && !pop.hidden && hits[0]) { e.preventDefault(); hits[0].click(); }
    else if (e.key === 'ArrowDown' && hits.length) { e.preventDefault(); hits[Math.min(at + 1, hits.length - 1)].focus(); }
    else if (e.key === 'ArrowUp' && at >= 0) { e.preventDefault(); (hits[at - 1] || input).focus(); }
  });
  document.addEventListener('click', e => {
    const goto = e.target.closest('[data-goto-tab]');
    if (goto) {
      goTo(goto.dataset);
      input.value = '';
    }
    if (goto || !box.contains(e.target)) pop.hidden = true;
    const tools = document.getElementById('toolsMenu');
    if (tools && (!tools.contains(e.target) || e.target.closest('.menu-pop'))) tools.open = false;
  });
  window.addEventListener('keydown', e => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); input.focus(); input.select(); }
  });
}

document.querySelectorAll('.side .tab').forEach(btn => {
  btn.addEventListener('click', () => activateTab(btn.dataset.tab));
});

document.getElementById('btnPending')?.addEventListener('click', () => activateTab('pending'));
document.getElementById('btnReload')?.addEventListener('click', reloadAll);
document.getElementById('btnCloseTerm')?.addEventListener('click', () => {
  document.getElementById('termDrawer')?.classList.remove('open');
});
document.querySelectorAll('[data-tool]').forEach(btn => {
  btn.addEventListener('click', () => runTool(btn.dataset.tool));
});

function sortBy(key) {
  if (STATE.sortKey === key) STATE.sortDir *= -1;
  else { STATE.sortKey = key; STATE.sortDir = 1; }
  render(false, { focusSortKey: key });
}

function render(resetScroll = false, opts = {}) {
  const prevWrap = !resetScroll ? document.querySelector('.table-wrap') : null;
  const savedTop = prevWrap ? prevWrap.scrollTop : 0;
  const savedLeft = prevWrap ? prevWrap.scrollLeft : 0;
  const app = document.getElementById('app');
  if (STATE.tab === 'items') renderItems(app);
  else if (STATE.tab === 'modules') renderModules(app);
  else if (STATE.tab === 'recipes') renderRecipes(app);
  else if (STATE.tab === 'hulls') renderHulls(app);
  else if (STATE.tab === 'weapons') renderWeapons(app);
  else if (STATE.tab.startsWith('doc:')) renderStructuredDoc(app, STATE.tab.slice(4));
  else if (STATE.tab === 'raw') renderRaw(app);
  else if (STATE.tab === 'pending') renderPending(app);
  updateDraftBadges();
  const nextWrap = document.querySelector('.table-wrap');
  if (nextWrap) {
    nextWrap.scrollTop = resetScroll ? 0 : savedTop;
    nextWrap.scrollLeft = resetScroll ? 0 : savedLeft;
  }
  if (opts && opts.focusSortKey) {
    const sortBtn = app.querySelector(`.sort-btn[data-sort-key="${cssEscape(opts.focusSortKey)}"]`);
    if (sortBtn && document.activeElement !== sortBtn) sortBtn.focus();
  }
}

function syncSortHeaders(app) {
  if (!app || typeof app.querySelectorAll !== 'function') return;
  app.querySelectorAll('th.sortable .sort-btn[data-sort-key]').forEach(btn => {
    const th = typeof btn.closest === 'function' ? btn.closest('th') : null;
    if (!th || typeof th.setAttribute !== 'function') return;
    const key = btn.dataset.sortKey;
    const ariaSort = STATE.sortKey === key ? (STATE.sortDir === 1 ? 'ascending' : 'descending') : 'none';
    if (typeof th.getAttribute !== 'function' || th.getAttribute('aria-sort') !== ariaSort) {
      th.setAttribute('aria-sort', ariaSort);
    }
  });
}

const FIELD_LABEL = {
  items: {
    name: 'Name',
    group: 'Group',
    volume: 'Volume',
    mass: 'Mass',
    price: 'Price',
    description: 'Description',
  },
  modules: {
    name: 'Name',
    slot: 'Slot',
    class: 'Class',
  },
  recipes: {
    name: 'Name',
    class: 'Category',
    duration: 'Duration',
  },
  hulls: {
    name: 'Name',
    class: 'Class',
    role: 'Role',
    hp: 'Hull HP',
    shd: 'Shield',
    cargoCapacity: 'Cargo',
    moduleSlots: 'Slots',
  },
};

function recordKindLabel(bucket) {
  if (bucket === 'items') return 'Item';
  if (bucket === 'modules') return 'Module';
  if (bucket === 'recipes') return 'Recipe';
  if (bucket === 'hulls') return 'Ship';
  return 'Record';
}

function recordDisplayLabel(bucket, rec) {
  const kind = recordKindLabel(bucket);
  const name = (rec && rec.name) ? String(rec.name).trim() : '';
  return name || `${kind} ${rec.id}`;
}

function cellEditLabel(bucket, rec, field) {
  const col = (FIELD_LABEL[bucket] && FIELD_LABEL[bucket][field]) || field;
  return `Edit ${col} for ${recordDisplayLabel(bucket, rec)}`;
}

function renderSortTh(key, label, opts = {}) {
  const ariaSort = STATE.sortKey === key ? (STATE.sortDir === 1 ? 'ascending' : 'descending') : 'none';
  const styleAttr = opts.width ? ` style="width:${esc(opts.width)}"` : '';
  return `<th scope="col" class="sortable${opts.num ? ' num' : ''}" aria-sort="${ariaSort}"${styleAttr}><button type="button" class="sort-btn" data-sort-key="${esc(key)}">${esc(label)}</button></th>`;
}

function rowNameHtml(rec, dirty) {
  return `${dirty ? '<span class="dirty-dot"></span><span class="sr-only">Changed: </span>' : ''}${esc(rec.name || '(no name yet)')}`;
}

function renderRowSelectButtonHtml(bucket, rec, dirty, isSelected) {
  return `<button type="button" class="row-select-btn" data-row-id="${esc(rec.id)}" aria-pressed="${isSelected ? 'true' : 'false'}">${rowNameHtml(rec, dirty)}</button>`;
}

function renderRowIdCell(bucket, rec, dirty, isSelected) {
  return `<td class="row-id-cell">${renderRowSelectButtonHtml(bucket, rec, dirty, isSelected)}</td>`;
}

function renderRow(bucket, rec, sel, cells) {
  const isSel = Boolean(sel && sel.id === rec.id);
  return `<tr data-id="${esc(rec.id)}" class="${isSel ? 'selected' : ''}"${isSel ? ' aria-current="true"' : ''}>${renderRowIdCell(bucket, rec, Boolean(DRAFT[bucket][rec.id]), isSel)}${cells}</tr>`;
}

function liveCell(rec, kind, cls = '') {
  return `<td data-live="${kind}"${cls ? ` class="${cls}"` : ''}>${liveCellHtml(rec, kind)}</td>`;
}

function sortRows(rows, getv = (o, k) => o[k] ?? '') {
  return rows.sort((a, b) => {
    const va = getv(a, STATE.sortKey), vb = getv(b, STATE.sortKey);
    if (typeof va === 'number' || typeof vb === 'number') return (Number(va || 0) - Number(vb || 0)) * STATE.sortDir;
    return String(va).localeCompare(String(vb)) * STATE.sortDir;
  });
}

function renderEditableCell(bucket, rec, field, opts = {}) {
  const tdCls = opts.cls ? `${opts.cls} editable` : 'editable';
  const titleAttr = opts.title ? ` title="${esc(opts.title)}"` : '';
  return `<td class="${tdCls}" data-bucket="${esc(bucket)}" data-id="${esc(rec.id)}" data-edit="${esc(field)}"${titleAttr}>${formatCellHtml(bucket, rec, field, opts)}</td>`;
}

function updateRowIdCell(tr, bucket, rec, dirty) {
  const btn = tr?.querySelector('button.row-select-btn');
  if (btn) btn.innerHTML = rowNameHtml(rec, dirty);
}

function updateEditableCell(td, bucket, rec, field, opts = {}) {
  if (!td || td.classList.contains('editing')) return;
  const btn = td.querySelector('button.cell-btn');
  if (btn) {
    btn.innerHTML = opts.valueHtml !== undefined ? opts.valueHtml : formatCellValueHtml(bucket, rec, field);
    btn.setAttribute('aria-label', cellEditLabel(bucket, rec, field));
  } else {
    td.innerHTML = formatCellHtml(bucket, rec, field, opts);
  }
  if (opts.title !== undefined) td.title = opts.title;
}

/* ======================== ITEMS TAB ======================== */
function mountListShell(app, { tab, title, tools, addLabel, tableLabel, head, editorLabel, onAdd }) {
  app.dataset.tab = tab;
  app.innerHTML = `
    <section class="list-pane" aria-labelledby="view-heading">
      <div class="toolbar">
        <h1 id="view-heading">${esc(title)}</h1>
        ${tools}
        <input class="search" id="srch" type="search" aria-label="Filter ${esc(title.toLowerCase())}" placeholder="Filter ${esc(title.toLowerCase())}" value="${esc(STATE.search)}">
        <button type="button" class="btn" id="btnNew" aria-label="${esc(addLabel)}">New</button>
      </div>
      <div class="table-wrap" tabindex="0" role="region" aria-label="${esc(tableLabel)}">
        <table><thead><tr>${head}</tr></thead><tbody id="listBody"></tbody></table>
      </div>
    </section>
    <aside class="editor-pane" id="${tab}Editor" aria-label="${esc(editorLabel)}"></aside>
  `;
  bindToolbar();
  document.getElementById('btnNew').onclick = onAdd;
}

function addRecord(bucket, rec, nameId) {
  DRAFT[bucket][rec.id] = rec;
  STATE.selectedId = rec.id;
  render();
  document.querySelector('tbody tr.selected')?.scrollIntoView({ block: 'nearest' });
  document.getElementById(nameId)?.focus();
}

function renderItems(app) {
  const all = mergedItems();
  const groups = [...new Set(all.map(i => i.group))];
  const q = STATE.search.toLowerCase();
  const rows = sortRows(all.filter(it => {
    if (STATE.filter1 && it.group !== STATE.filter1) return false;
    return !q || `${it.id} ${it.name} ${it.group} ${it.description || ''}`.toLowerCase().includes(q);
  }));
  const sel = pickSelected(all, rows);
  if (app.dataset.tab !== 'items') {
    mountListShell(app, {
      tab: 'items', title: 'Items', addLabel: 'New item', tableLabel: 'Items table', editorLabel: 'Selected item',
      tools: '<select id="flt1" aria-label="Group"></select>',
      head: renderSortTh('name', 'Name', { width: '25%' }) + renderSortTh('group', 'Group', { width: '17%' })
        + renderSortTh('volume', 'Volume m³', { num: true, width: '11%' }) + renderSortTh('mass', 'Mass t', { num: true, width: '9%' })
        + renderSortTh('price', 'Price', { num: true, width: '10%' }) + '<th scope="col">Description</th>',
      onAdd: () => addRecord('items', { id: nextAllocId('item'), name: '', group: STATE.filter1 || 'Equipment', mass: 10, volume: 12.5, price: 1000, description: '' }, 'f_name'),
    });
  }
  const flt = document.getElementById('flt1');
  if (flt) flt.innerHTML = optionsHtml([['', 'All groups'], ...groups.map(g => [g, g])], STATE.filter1);
  syncListTools(app);
  document.getElementById('listBody').innerHTML = rows.map(it => renderRow('items', it, sel,
    renderEditableCell('items', it, 'group')
    + renderEditableCell('items', it, 'volume', { cls: 'num' })
    + renderEditableCell('items', it, 'mass', { cls: 'num' })
    + renderEditableCell('items', it, 'price', { cls: 'num' })
    + renderEditableCell('items', it, 'description', { cls: 'dim' }))).join('');
  if (sel) renderItemForm(sel);
}

// An item and its equipment entry often carry the same description, or the item
// has none and shows the equipment's. Only then does editing one change the other:
// many uniques have a text of their own on each side.
function sharesDescription(it, mod) {
  const text = (bucket, rec) => (baseRecord(bucket, rec.id)?.description || '').trim();
  return Boolean(it && mod) && (!text('items', it) || text('items', it) === text('modules', mod));
}

function syncLinkedDescription(sourceBucket, rec) {
  const fromItem = sourceBucket === 'items';
  const it = fromItem ? rec : mergedItems().find(i => i.name === rec.item);
  const mod = fromItem ? mergedModules().find(m => m.item === rec.name) : rec;
  if (!sharesDescription(it, mod)) return;
  const [bucket, partner] = fromItem ? ['modules', mod] : ['items', it];
  const partnerBase = (baseRecord(bucket, partner.id)?.description || '').trim();
  if (!fromItem && !partnerBase) return; // the item shows the equipment's text already
  const want = (rec.description || '').trim() || (fromItem ? partnerBase : '');
  if ((partner.description || '').trim() !== want) DRAFT[bucket][partner.id] = { ...partner, description: want };
}

function renderItemForm(it) {
  const groups = [...new Set(mergedItems().map(i => i.group))];
  const base = baseRecord('items', it.id);
  const linkedMod = mergedModules().find(m => m.item === it.name);
  const orig = (v) => (base ? v ?? '' : undefined);
  const volume = r => r.volume ?? r.mass ?? 0;
  document.getElementById('itemsEditor').innerHTML = `
    ${editorHead({ bucket: 'items', rec: it, inputId: 'f_name', placeholder: 'Item name', sub: `Item ${it.id}` })}
    ${proseField('f_desc', it.description || (linkedMod && linkedMod.description) || '')}
    ${linkedMod ? `<p class="dim" style="font-size:12px;margin-top:-10px">${sharesDescription(it, linkedMod) ? 'Shared with the equipment entry.' : 'The equipment entry has its own text.'} <button type="button" class="link" data-goto-tab="modules" data-goto-id="${esc(linkedMod.id)}">Open it</button></p>` : ''}
    ${sect('Trade',
    propRow({ id: 'f_price', label: 'Price', unit: 'cr', value: it.price ?? 0, orig: orig(base?.price ?? 0) })
      + propRow({ id: 'f_volume', label: 'Volume', unit: 'm³', value: volume(it), orig: orig(base && volume(base)) })
      + propRow({ id: 'f_mass', label: 'Mass', unit: 't', value: it.mass ?? 0, orig: orig(base?.mass ?? 0) }))}
    ${sect('Details', propRow({ id: 'f_group', label: 'Group', type: 'text', value: it.group, orig: orig(base?.group), attrs: 'list="grpList"' })
      + `<datalist id="grpList">${groups.map(g => `<option value="${esc(g)}">`).join('')}</datalist>`)}
    ${sect('Tooltip', '<div class="tt-card" id="ttPrev"></div>')}
    ${sect('Used by', '<div class="uses" id="fkRefs"></div>')}
  `;
  const syncItem = () => {
    const cur = {
      ...it, // what has no box here: prize, found
      name: document.getElementById('f_name').value,
      group: document.getElementById('f_group').value,
      volume: Number(document.getElementById('f_volume').value || 0),
      mass: Number(document.getElementById('f_mass').value || 0),
      price: Number(document.getElementById('f_price').value || 0),
      description: document.getElementById('f_desc').value,
    };
    // A description borrowed from the module stays the module's until it is edited
    const borrowed = !it.description && linkedMod && cur.description === (linkedMod.description || '');
    if (borrowed) cur.description = it.description;
    DRAFT.items[it.id] = cur;
    syncLinkedDescription('items', cur);
    refreshItemDatalist();
    updateDraftBadges();
    updatePrev(cur);
    refreshSelectedRow('items', cur);
  };
  const updatePrev = (u) => {
    const d = (u.description || (linkedMod && linkedMod.description) || '').trim();
    const priceNum = Number(u.price);
    const price = Number.isFinite(priceNum) && priceNum > 0 ? priceNum.toLocaleString() + ' cr'
      : (u.price && !Number.isFinite(priceNum) ? String(u.price) : 'Untraded');
    document.getElementById('ttPrev').innerHTML = `
      <div><div class="tt-name">${esc(u.name || 'Unnamed item')}</div><div class="dim">${esc(u.group || 'Item')}</div></div>
      ${d ? `<div>${esc(d)}</div>` : ''}
      <div class="tt-foot">${esc(volume(u))} m³, ${esc(u.mass ?? 0)} t, ${esc(price)}</div>
    `;
  };
  ['f_name', 'f_group', 'f_volume', 'f_mass', 'f_price', 'f_desc'].forEach(id => document.getElementById(id).addEventListener('input', syncItem));
  updatePrev(it);
  const name = (base || it).name;
  const link = (tab, r, note) => `<div><button type="button" class="link" data-goto-tab="${tab}" data-goto-id="${esc(r.id)}">${esc(r.name)}</button> <span class="dim">${note}</span></div>`;
  const uses = [
    ...mergedRecipes().filter(r => (r.outputs || []).some(x => x.item === name)).map(r => link('recipes', r, 'makes it')),
    ...mergedRecipes().filter(r => (r.inputs || []).some(x => x.item === name)).map(r => link('recipes', r, 'needs it')),
    ...mergedModules().filter(m => m.item === name).map(m => link('modules', m, 'equipment')),
    ...mergedHulls().filter(h => h.item === name).map(h => link('hulls', h, 'ship')),
  ];
  document.getElementById('fkRefs').innerHTML = uses.length
    ? uses.slice(0, 12).join('') + (uses.length > 12 ? `<span class="dim">and ${uses.length - 12} more</span>` : '')
    : '<span class="dim">No recipe, ship or equipment</span>';
}

/* ======================== MODULES TAB ======================== */
// A module's attributes, added amounts first, each with the game's own name for the stat
function moduleAttrs(m) {
  const out = [];
  for (const how of ['add', 'scale']) {
    for (const [key, v] of Object.entries(m?.effects?.[how] || {})) {
      const stat = DB.stats?.[key] || {};
      const n = Number(v);
      const pct = how === 'scale' ? (n - 1) * 100 : stat.percent ? n * 100 : null;
      const amount = pct === null ? n : +pct.toFixed(2);
      const sign = amount < 0 ? '−' : '+';
      const unit = pct !== null ? '%' : stat.unit || '';
      out.push({
        key, how, label: stat.label || humanize(key), amount,
        percent: pct !== null,
        text: Number.isFinite(n) ? `${sign}${Math.abs(amount).toLocaleString()}${unit}` : String(v),
        good: stat.less ? amount < 0 : amount > 0,
      });
    }
  }
  return out;
}

function attrsHtml(m) {
  const weapon = m.weapon ? `<span><span class="dim">Fires</span> <b>${esc(humanize(m.weapon))}</b></span>` : '';
  const tool = m.tool ? `<span><span class="dim">Tool</span> <b>${esc(humanize(m.tool.kind))}</b></span>` : '';
  return `<span class="attrs">${weapon}${tool}${moduleAttrs(m).map(a =>
    `<span><span class="dim">${esc(a.label)}</span> <b class="${a.good ? 'good' : 'bad'}">${esc(a.text)}</b></span>`).join('')}</span>`;
}

function renderModules(app) {
  const all = mergedModules();
  const q = STATE.search.toLowerCase();
  const sizeOf = m => m.class || m.size || 'S';
  const rows = sortRows(all.filter(m => {
    if (STATE.filter1 && m.slot !== STATE.filter1) return false;
    if (STATE.filter2 && sizeOf(m) !== STATE.filter2) return false;
    if (!q) return true;
    return `${m.id} ${m.name} ${m.slot} ${m.description || ''} ${m.weapon || ''} ${m.ability?.key || ''} ${moduleAttrs(m).map(a => a.label).join(' ')}`.toLowerCase().includes(q);
  }), (m, k) => k === 'class' ? 'SMLC'.indexOf(sizeOf(m)) : k === 'special' ? (m.ability?.key || '') : (m[k] ?? ''));
  const sel = pickSelected(all, rows);
  if (app.dataset.tab !== 'modules') {
    mountListShell(app, {
      tab: 'modules', title: 'Equipment', addLabel: 'New module', tableLabel: 'Equipment table', editorLabel: 'Selected equipment',
      tools: segHtml('filter1', 'Slot', [['', 'All'], ['weapon', 'Weapons'], ['module', 'Modules'], ['auxiliary', 'Auxiliary'], ['keystone', 'Keystones']])
        + `<select id="flt2" aria-label="Class">${optionsHtml([['', 'All classes'], ...Object.entries(CLASS_NAME)], STATE.filter2)}</select>`,
      head: renderSortTh('name', 'Name', { width: '21%' }) + renderSortTh('slot', 'Slot', { width: '10%' }) + renderSortTh('class', 'Class', { width: '9%' })
        + '<th scope="col">Attributes</th>' + renderSortTh('special', 'Special', { width: '12%' }),
      onAdd: () => addRecord('modules', { id: nextAllocId('module'), name: '', item: '', slot: STATE.filter1 || 'module', class: 'M', description: '', effects: {}, _createItem: true }, 'm_name'),
    });
  }
  syncListTools(app);
  document.getElementById('listBody').innerHTML = rows.map(m => renderRow('modules', m, sel,
    renderEditableCell('modules', m, 'slot') + renderEditableCell('modules', m, 'class') + liveCell(m, 'attrs') + liveCell(m, 'special'))).join('');
  if (sel) renderModuleForm(sel);
}

function attrRowHtml(a) {
  const keys = new Set(Object.keys(DB.stats || {}));
  for (const m of DB.modules || []) for (const how of ['add', 'scale']) for (const k of Object.keys(m.effects?.[how] || {})) keys.add(k);
  const pairs = [...keys].map(k => [k, DB.stats?.[k]?.label || humanize(k)]).sort((x, y) => x[1].localeCompare(y[1]));
  const unit = a.percent && a.how === 'add' ? '% flat' : DB.stats?.[a.key]?.unit?.trim() || 'flat';
  return `<div class="attr-row">
      <select class="k" aria-label="Attribute" data-attr-input="1">${optionsHtml([['', 'Choose one'], ...pairs], a.key)}</select>
      <input class="v ${a.good ? 'good' : 'bad'}" type="number" step="any" aria-label="Amount" value="${esc(Number.isFinite(a.amount) ? a.amount : a.text)}" data-attr-input="1">
      <select class="how" aria-label="Unit" title="% changes the stat in proportion. The other choice adds a fixed amount." data-attr-input="1">${optionsHtml([['scale', '%'], ['add', unit]], a.how)}</select>
      <button type="button" class="icon-btn" aria-label="Remove ${esc(a.label || 'attribute')}" data-action="remove-attr">×</button>
    </div>`;
}

function addAttrRow() {
  const tmp = document.createElement('div');
  tmp.innerHTML = attrRowHtml({ key: '', how: 'scale', amount: 10, percent: true, good: true });
  const row = tmp.firstElementChild;
  document.getElementById('modAttrs').appendChild(row);
  row.querySelector('.k').focus();
}

function readAttrs() {
  const effects = {};
  document.querySelectorAll('#modAttrs .attr-row').forEach(r => {
    const key = r.querySelector('.k').value;
    const how = r.querySelector('.how').value;
    const raw = r.querySelector('.v').value;
    if (!key || raw === '' || Number.isNaN(Number(raw))) return;
    const n = Number(raw);
    const val = how === 'scale' ? 1 + n / 100 : DB.stats?.[key]?.percent ? n / 100 : n;
    (effects[how] ||= {})[key] = +val.toFixed(6);
  });
  return effects;
}

// The boxes of an ability or a tool. Its kind "none" takes the whole thing off the module.
const EXTRA_FIELDS = {
  ability: [['magnitude', 'Strength', '×'], ['duration', 'Lasts', 's'], ['cooldown', 'Cooldown', 's']],
  tool: [['cycle', 'Cycle', 's'], ['units', 'Units a cycle', ''], ['wake', 'Wake', '']],
};
const EXTRA_KIND = { ability: 'key', tool: 'kind' };

function extraHtml(name, m, base) {
  const kindKey = EXTRA_KIND[name];
  const cur = m[name] || {};
  const was = base ? base[name] || {} : undefined;
  const kinds = [...new Set((DB.modules || []).map(x => x[name]?.[kindKey]).filter(Boolean))].map(k => [k, humanize(k)]).sort((a, b) => a[1].localeCompare(b[1]));
  return propRow({ id: `m_${name}`, label: 'Kind', value: cur[kindKey] || '', orig: was && (was[kindKey] || ''), options: [['', 'None'], ...kinds] })
    + `<div id="m_${name}_fields"${cur[kindKey] ? '' : ' hidden'}>${EXTRA_FIELDS[name].map(([k, label, unit]) =>
      propRow({ id: `m_${name}_${k}`, label, unit, value: cur[k] ?? '', orig: was && (was[k] ?? '') })).join('')}</div>`;
}

function readExtra(name, m) {
  const kind = document.getElementById(`m_${name}`).value;
  document.getElementById(`m_${name}_fields`).hidden = !kind;
  if (!kind) return undefined;
  const out = { ...m[name], [EXTRA_KIND[name]]: kind };
  for (const [k] of EXTRA_FIELDS[name]) {
    const v = document.getElementById(`m_${name}_${k}`).value;
    if (v === '') delete out[k]; else out[k] = Number(v);
  }
  return out;
}

let activeModBase = null;
function syncActiveModule() {
  if (!activeModBase) return;
  const m = activeModBase;
  const val = id => document.getElementById(id).value.trim();
  const payload = { ...m, name: document.getElementById('m_name').value, slot: val('m_slot'), description: document.getElementById('m_desc').value };
  payload.item = val('m_item') || payload.name;
  for (const [id, key] of [['m_class', 'class'], ['m_size', 'size'], ['m_weapon', 'weapon']]) {
    if (val(id)) payload[key] = val(id); else delete payload[key];
  }
  payload.effects = readAttrs();
  for (const name of ['ability', 'tool']) {
    const extra = readExtra(name, m);
    if (extra) payload[name] = extra; else delete payload[name];
  }
  document.getElementById('secWeapon').hidden = payload.slot !== 'weapon';
  const mk = document.getElementById('m_mkItem');
  if (mk) payload._createItem = mk.checked;
  DRAFT.modules[m.id] = payload;
  syncLinkedDescription('modules', payload);
  updateDraftBadges();
  refreshSelectedRow('modules', payload);
}

function renderModuleForm(m) {
  activeModBase = m;
  const base = baseRecord('modules', m.id);
  const orig = k => (base ? base[k] ?? '' : undefined);
  const classes = Object.entries(CLASS_NAME);
  const weapons = [...new Set((DB.modules || []).map(x => x.weapon).filter(Boolean))].sort();
  const quiet = (action, text) => `<button type="button" class="btn quiet sm" data-action="${action}">${text}</button>`;
  document.getElementById('modulesEditor').innerHTML = `
    ${editorHead({ bucket: 'modules', rec: m, inputId: 'm_name', placeholder: 'Module name', sub: `Equipment ${m.id}` })}
    ${proseField('m_desc', m.description || '')}
    <section class="sect" id="secWeapon"${m.slot === 'weapon' ? '' : ' hidden'}>
      <div class="sect-head"><h2>Weapon</h2></div>
      ${propRow({ id: 'm_weapon', label: 'Fires', type: 'text', value: m.weapon || '', orig: orig('weapon'), attrs: 'list="wepList"' })}
      <datalist id="wepList">${weapons.map(w => `<option value="${esc(w)}">`).join('')}</datalist>
      ${propRow({ id: 'm_size', label: 'Size', value: m.size || '', orig: orig('size'), options: [['', 'None'], ...classes] })}
    </section>
    ${sect('Attributes', `<div id="modAttrs">${moduleAttrs(m).map(attrRowHtml).join('')}</div>`, quiet('add-attr', 'Add'))}
    ${sect('Special', extraHtml('ability', m, base))}
    ${sect('Tool', extraHtml('tool', m, base))}
    ${sect('Details',
    propRow({ id: 'm_slot', label: 'Slot', value: m.slot, orig: orig('slot'), options: Object.entries(SLOT_NAME) })
      + propRow({ id: 'm_class', label: 'Class', value: m.class || '', orig: orig('class'), options: [['', 'Default'], ...classes] })
      + propRow({ id: 'm_item', label: 'Linked item', type: 'text', value: m.item, orig: orig('item'), attrs: 'list="allItemNames"' })
      + (base ? linkedItemHtml(m.item) : `<label class="check"><input type="checkbox" id="m_mkItem" ${m._createItem !== false ? 'checked' : ''}> Create the item too</label>`))}
  `;
  ['m_name', 'm_item', 'm_weapon', 'm_desc', 'm_slot', 'm_class', 'm_size', 'm_mkItem', 'm_ability', 'm_tool',
    ...Object.entries(EXTRA_FIELDS).flatMap(([name, list]) => list.map(([k]) => `m_${name}_${k}`))].forEach(id => {
    const el = document.getElementById(id);
    if (el) el.addEventListener(el.type === 'checkbox' ? 'change' : 'input', syncActiveModule);
  });
}

/* ======================== RECIPES TAB ======================== */
const RECIPE_CLASS_LABEL = {
  Powerplant: 'Power',
  Refinery: 'Refining',
  Factory: 'Manufacturing',
  Hullworks: 'Shipbuilding',
};
function recipeClassLabel(c) { return RECIPE_CLASS_LABEL[c] || c; }

function recipeSums(r) {
  const prices = itemPriceMap();
  const sum = list => (list || []).reduce((s, x) => s + (prices[x.item] || 0) * Number(x.count || 0), 0);
  const inCost = sum(r.inputs), outVal = sum(r.outputs);
  return { inCost, outVal, margin: inCost > 0 ? ((outVal - inCost) / inCost) * 100 : 0 };
}

function renderRecipes(app) {
  const all = mergedRecipes();
  const q = STATE.search.toLowerCase();
  const rows = sortRows(all.filter(r => {
    if (STATE.filter1 && r.class !== STATE.filter1) return false;
    return !q || `${r.id} ${r.name} ${r.class} ${recipeClassLabel(r.class)} ${[...(r.inputs || []), ...(r.outputs || [])].map(x => x.item).join(' ')}`.toLowerCase().includes(q);
  }), (r, k) => k === 'cost' ? recipeSums(r).inCost : k === 'value' ? recipeSums(r).outVal : k === 'margin' ? recipeSums(r).margin : (r[k] ?? ''));
  const sel = pickSelected(all, rows);
  if (app.dataset.tab !== 'recipes') {
    mountListShell(app, {
      tab: 'recipes', title: 'Recipes', addLabel: 'New recipe', tableLabel: 'Recipes table', editorLabel: 'Selected recipe',
      tools: segHtml('filter1', 'Category', [['', 'All'], ...[...new Set(all.map(r => r.class))].map(c => [c, recipeClassLabel(c)])]),
      head: renderSortTh('name', 'Name') + renderSortTh('class', 'Category', { width: '17%' }) + renderSortTh('duration', 'Time s', { num: true, width: '10%' })
        + renderSortTh('cost', 'Inputs cr', { num: true, width: '13%' }) + renderSortTh('value', 'Outputs cr', { num: true, width: '13%' }) + renderSortTh('margin', 'Margin', { num: true, width: '11%' }),
      onAdd: () => addRecord('recipes', { id: nextAllocId('recipe'), name: '', class: STATE.filter1 || 'Factory', duration: 20, inputs: [], outputs: [] }, 'r_name'),
    });
  }
  syncListTools(app);
  document.getElementById('listBody').innerHTML = rows.map(r => renderRow('recipes', r, sel,
    renderEditableCell('recipes', r, 'class') + renderEditableCell('recipes', r, 'duration', { cls: 'num' })
    + liveCell(r, 'cost', 'num') + liveCell(r, 'value', 'num') + liveCell(r, 'margin', 'num'))).join('');
  if (sel) renderRecipeForm(sel);
}

function ioRowInnerHtml(kind = 'Recipe', item = '', count = 1) {
  const lower = kind.toLowerCase();
  const cntLabel = item ? `${kind} quantity for ${item}` : `${kind} quantity`;
  const rmLabel = item ? `Remove ${lower} ${item}` : `Remove ${lower} row`;
  return `
      <input list="allItemNames" class="k" aria-label="${esc(kind)} item name" placeholder="Item name" value="${esc(item)}" data-io-input="1">
      <input class="cnt v" type="number" min="1" step="1" aria-label="${esc(cntLabel)}" value="${esc(count)}" data-io-input="1">
      <button type="button" class="icon-btn" aria-label="${esc(rmLabel)}" data-action="remove-io">×</button>
  `;
}

function ioRowsHtml(list, kind = 'Recipe') {
  return (list || []).map(x => `
    <div class="kv-row">${ioRowInnerHtml(kind, x.item, x.count)}</div>
  `).join('');
}

function addIoRow(containerId) {
  const kind = containerId === 'recOut' ? 'Output' : 'Input';
  const div = document.createElement('div');
  div.className = 'kv-row';
  div.innerHTML = ioRowInnerHtml(kind, '', 1);
  document.getElementById(containerId).appendChild(div);
  syncActiveRecipe();
}

function readIo(containerId) {
  const out = [];
  document.querySelectorAll(`#${containerId} .kv-row`).forEach(r => {
    const item = r.querySelector('.k').value.trim();
    const count = Math.max(1, parseInt(r.querySelector('.v').value || '1', 10));
    if (item) out.push({ item, count });
  });
  return out;
}

let activeRecBase = null;
function syncActiveRecipe() {
  if (!activeRecBase) return;
  const payload = {
    ...activeRecBase,
    name: document.getElementById('r_name').value,
    class: document.getElementById('r_class').value,
    duration: Number(document.getElementById('r_dur').value || 10),
    inputs: readIo('recIn'),
    outputs: readIo('recOut'),
  };
  DRAFT.recipes[payload.id] = payload;
  updateDraftBadges();
  refreshSelectedRow('recipes', payload);
}

function renderRecipeForm(r) {
  activeRecBase = r;
  const base = baseRecord('recipes', r.id);
  const classes = [...new Set([...Object.keys(RECIPE_CLASS_LABEL), ...mergedRecipes().map(x => x.class)])];
  const add = (target, what) => `<button type="button" class="btn quiet sm" data-action="add-io" data-target="${target}" aria-label="Add ${what}">Add</button>`;
  document.getElementById('recipesEditor').innerHTML = `
    ${editorHead({ bucket: 'recipes', rec: r, inputId: 'r_name', placeholder: 'Recipe name', sub: `Recipe ${r.id}` })}
    ${sect('Inputs', `<div id="recIn">${ioRowsHtml(r.inputs, 'Input')}</div>`, add('recIn', 'an input'))}
    ${sect('Outputs', `<div id="recOut">${ioRowsHtml(r.outputs, 'Output')}</div>`, add('recOut', 'an output'))}
    ${sect('Details',
    propRow({ id: 'r_dur', label: 'Time', unit: 's', value: r.duration ?? 10, orig: base && (base.duration ?? 10) })
      + propRow({ id: 'r_class', label: 'Category', value: r.class, orig: base?.class, options: classes.map(c => [c, recipeClassLabel(c)]) }))}
  `;
  ['r_name', 'r_class', 'r_dur'].forEach(id => document.getElementById(id).addEventListener('input', syncActiveRecipe));
}

/* ======================== SHIPS (HULLS) TAB ======================== */
let activeHullBase = null;

function renderHulls(app) {
  const all = mergedHulls();
  const q = STATE.search.toLowerCase();
  const rows = sortRows(all.filter(h => {
    if (STATE.filter1 && h.class !== STATE.filter1) return false;
    return !q || `${h.id} ${h.name} ${h.role || ''} ${h.item || ''} ${h.description || ''}`.toLowerCase().includes(q);
  }), (h, k) => k === 'hp' ? (h.stats?.maxHealth || 0) : k === 'shd' ? (h.stats?.maxShield || 0)
    : k === 'class' ? 'SMLC'.indexOf(h.class) : k === 'cargoCapacity' ? (h.cargoCapacity || 2400) : (h[k] ?? ''));
  const sel = pickSelected(all, rows);
  if (app.dataset.tab !== 'hulls') {
    mountListShell(app, {
      tab: 'hulls', title: 'Ships', addLabel: 'New ship', tableLabel: 'Ships table', editorLabel: 'Selected ship',
      tools: segHtml('filter1', 'Class', [['', 'All'], ...Object.entries(CLASS_NAME)]),
      head: renderSortTh('name', 'Name', { width: '19%' }) + renderSortTh('class', 'Class', { width: '12%' }) + renderSortTh('role', 'Role')
        + renderSortTh('hp', 'Hull', { num: true, width: '11%' }) + renderSortTh('shd', 'Shield', { num: true, width: '11%' })
        + renderSortTh('cargoCapacity', 'Cargo t', { num: true, width: '12%' }) + renderSortTh('moduleSlots', 'Slots', { num: true, width: '11%' }),
      onAdd: () => addRecord('hulls', {
        id: nextAllocId('hull'), name: '', class: STATE.filter1 || 'S', role: '', description: '', item: '',
        moduleSlots: 4, scale: 0.015,
        stats: { maxHealth: 800, maxShield: 200, shieldRegen: 8 },
        capacitor: { maxCharge: 35, chargeRate: 22 },
        sockets: [{ ...NEW_SOCKET }],
      }, 'h_name'),
    });
  }
  syncListTools(app);
  document.getElementById('listBody').innerHTML = rows.map(h => renderRow('hulls', h, sel,
    renderEditableCell('hulls', h, 'class') + renderEditableCell('hulls', h, 'role', { cls: 'dim' })
    + ['hp', 'shd', 'cargoCapacity', 'moduleSlots'].map(f => renderEditableCell('hulls', h, f, { cls: 'num' })).join(''))).join('');
  if (sel) renderHullForm(sel);
}

const NEW_SOCKET = { pairId: 'ForeOuter', zone: 'Fore', surfaceBand: 'Top', mountSizeClass: 'M', mountRole: 'Line', z: 0.7, xFactor: 0.45 };

function mountName(v) {
  return humanize(v).replace(/\bpd\b/, 'point defense');
}

function mountSummaryHtml(s) {
  return `<span>${esc(mountName(s.pairId))}</span><span class="dim">${esc(mountName(s.mountRole))}</span><span>${esc(CLASS_NAME[s.mountSizeClass] || s.mountSizeClass)}</span>`;
}

function socketRowsHtml(sockets, open = false) {
  const pick = (cls, label, list, cur) => `<label class="prop wide"><span class="dim" style="flex:0 0 88px">${label}</span><select class="${cls}" data-sock-input="1">${optionsHtml(list, cur)}</select></label>`;
  const named = list => list.map(v => [v, mountName(v)]);
  const num = (cls, label, value) => `<label class="prop"><span class="dim spacer">${label}</span><input class="${cls}" type="number" step="0.01" value="${esc(value)}" data-sock-input="1"></label>`;
  return (sockets || []).map(s => `
    <details class="mount sock-row" data-sock="${esc(JSON.stringify(s))}"${open ? ' open' : ''}>
      <summary>${mountSummaryHtml(s)}</summary>
      <div class="fields">
        ${pick('s_pair', 'Position', named(['ForeOuter', 'ForeHeavy', 'ForePdOuter', 'MidOuter', 'MidHeavy', 'MidPd', 'AftPd']), s.pairId)}
        ${pick('s_role', 'Role', named(['Line', 'Heavy', 'PointDefense']), s.mountRole)}
        ${pick('s_size', 'Size', Object.entries(CLASS_NAME), s.mountSizeClass)}
        ${pick('s_zone', 'Zone', named(['Fore', 'Mid', 'Aft']), s.zone)}
        ${pick('s_band', 'Side', named(['Top', 'Bottom']), s.surfaceBand)}
        ${num('s_z', 'Along the hull', s.z ?? 0)}
        ${num('s_x', 'Out from the centre', s.xFactor ?? 0.5)}
        <button type="button" class="btn quiet sm" data-action="remove-sock">Remove mount</button>
      </div>
    </details>`).join('');
}

function addHullSocket() {
  const tmp = document.createElement('div');
  tmp.innerHTML = socketRowsHtml([NEW_SOCKET], true);
  document.getElementById('hullSockets').appendChild(tmp.firstElementChild);
  syncActiveHull();
}

function syncActiveHull() {
  if (!activeHullBase) return;
  const h = activeHullBase;
  const numOpt = id => { const v = document.getElementById(id).value.trim(); return v === '' ? null : Number(v); };
  const stats = {
    maxHealth: Number(document.getElementById('h_hp').value || 0),
    maxShield: Number(document.getElementById('h_shd').value || 0),
    shieldRegen: Number(document.getElementById('h_reg').value || 0),
  };
  const armor = numOpt('h_arm');
  if (armor !== null && armor > 0) stats.armor = armor;
  const bonuses = { ...h.bonuses }; // what has no box here: the rates of single tools
  for (const [elId, key] of [['h_bmine', 'miningRate'], ['h_bwarp', 'warpSpool']]) {
    const v = numOpt(elId);
    if (v !== null && v !== 1) bonuses[key] = v; else delete bonuses[key];
  }
  const sockets = [...document.querySelectorAll('#hullSockets .sock-row')].map(row => ({
    ...JSON.parse(row.dataset.sock || '{}'), // what has no box here: centre, arc, padRadius
    pairId: row.querySelector('.s_pair').value,
    zone: row.querySelector('.s_zone').value,
    surfaceBand: row.querySelector('.s_band').value,
    mountSizeClass: row.querySelector('.s_size').value,
    mountRole: row.querySelector('.s_role').value,
    z: Number(row.querySelector('.s_z').value || 0),
    xFactor: Number(row.querySelector('.s_x').value || 0.5),
  }));
  const payload = {
    ...h,
    id: h.id,
    name: document.getElementById('h_name').value.trim(),
    class: document.getElementById('h_cls').value,
    role: document.getElementById('h_role').value.trim(),
    item: document.getElementById('h_item').value.trim(),
    description: document.getElementById('h_desc').value.trim(),
    moduleSlots: Number(document.getElementById('h_mslots').value || 3),
    auxiliarySlots: numOpt('h_aslots'),
    keystoneSlots: numOpt('h_kslots'),
    cargoCapacity: numOpt('h_cargo'),
    sensor: numOpt('h_sensor') ?? 1,
    scale: Number(document.getElementById('h_scale').value || 0.015),
    lanceFrame: document.getElementById('h_lance').checked || undefined,
    planetFrame: document.getElementById('h_planet').checked || undefined,
    stats,
    capacitor: {
      maxCharge: Number(document.getElementById('h_cap').value || 20),
      chargeRate: Number(document.getElementById('h_capr').value || 15),
    },
    bonuses: Object.keys(bonuses).length ? bonuses : undefined,
    sockets,
  };
  document.querySelectorAll('#hullSockets .sock-row').forEach((row, i) => { row.querySelector('summary').innerHTML = mountSummaryHtml(sockets[i]); });
  DRAFT.hulls[h.id] = payload;
  updateDraftBadges();
  refreshSelectedRow('hulls', payload);
}

function renderHullForm(h) {
  activeHullBase = h;
  const base = baseRecord('hulls', h.id);
  const row = (id, label, get, unit = '', attrs = '') => propRow({ id, label, unit, attrs, value: get(h) ?? '', orig: base && (get(base) ?? '') });
  const text = (id, label, key, attrs = '') => propRow({ id, label, type: 'text', attrs, value: h[key] || '', orig: base && (base[key] || '') });
  document.getElementById('hullsEditor').innerHTML = `
    ${editorHead({ bucket: 'hulls', rec: h, inputId: 'h_name', placeholder: 'Ship name', sub: `Ship ${h.id}` })}
    ${proseField('h_desc', h.description || '')}
    ${sect('Defence', row('h_hp', 'Hull', s => s.stats?.maxHealth) + row('h_shd', 'Shield', s => s.stats?.maxShield)
      + row('h_reg', 'Shield regen', s => s.stats?.shieldRegen, '/s') + row('h_arm', 'Armor', s => s.stats?.armor, '', 'placeholder="0"'))}
    ${sect('Power', row('h_cap', 'Capacitor', s => s.capacitor?.maxCharge) + row('h_capr', 'Recharge', s => s.capacitor?.chargeRate, '/s'))}
    ${sect('Fitting', row('h_mslots', 'Module slots', s => s.moduleSlots ?? 3) + row('h_aslots', 'Auxiliary slots', s => s.auxiliarySlots, '', 'placeholder="0"')
      + row('h_kslots', 'Keystone slots', s => s.keystoneSlots, '', 'placeholder="0"') + row('h_cargo', 'Cargo', s => s.cargoCapacity, 't', 'placeholder="2400"')
      + row('h_sensor', 'Sensors', s => s.sensor ?? 1, '×'))}
    ${sect('Weapon mounts', `<div id="hullSockets">${socketRowsHtml(h.sockets)}</div>`, '<button type="button" class="btn quiet sm" data-action="add-sock">Add</button>')}
    ${sect('Bonuses', row('h_bmine', 'Harvest speed', s => s.bonuses?.miningRate, '×', 'placeholder="1"') + row('h_bwarp', 'Warp spool', s => s.bonuses?.warpSpool, '×', 'placeholder="1"')
      + `<label class="prop tick" for="h_lance"><span class="dim spacer">Can carry a moon lance</span><input type="checkbox" id="h_lance" ${h.lanceFrame ? 'checked' : ''}></label>
      <label class="prop tick" for="h_planet"><span class="dim spacer">Can carry a planet lance</span><input type="checkbox" id="h_planet" ${h.planetFrame ? 'checked' : ''}></label>`)}
    ${sect('Details',
    propRow({ id: 'h_cls', label: 'Class', value: h.class, orig: base?.class, options: Object.entries(CLASS_NAME) })
      + text('h_role', 'Role', 'role') + text('h_item', 'Linked item', 'item', 'list="allItemNames"')
      + row('h_scale', 'Model scale', s => s.scale ?? 0.015) + linkedItemHtml(h.item))}
  `;
  ['h_name', 'h_cls', 'h_role', 'h_item', 'h_desc', 'h_hp', 'h_shd', 'h_reg', 'h_arm', 'h_cap', 'h_capr', 'h_mslots', 'h_aslots', 'h_kslots', 'h_cargo', 'h_scale', 'h_bmine', 'h_sensor', 'h_bwarp'].forEach(id => {
    document.getElementById(id).addEventListener('input', syncActiveHull);
  });
  ['h_lance', 'h_planet'].forEach(id => document.getElementById(id).addEventListener('change', syncActiveHull));
}

/* ======================== STRUCTURED TOML DOC TABS ======================== */
// Field metadata: unit conversions (scale = display / stored), readable labels, hints, and wide layout
const FIELD_META = {
  'zones.toml': {
    detect_range:     { label: 'Detect Range (km)', scale: 10, hint: 'Base sensor signature range (1 GU = 10 km; ~374M km = 2.5 AU).' },
    identify_range:   { label: 'Identify Range (km)', scale: 10, hint: 'Auto-discovery distance when approaching the zone.' },
    stream_range:     { label: 'Stream Range (km)', scale: 10, hint: 'Distance at which volumetric clouds/anomalies spawn.' },
    scan_interval:    { label: 'Scan Interval (s)', hint: 'Seconds between sensor proximity checks.' },
    respawn_after:    { label: 'Respawn After (s)', hint: 'Min / max game seconds before a depleted zone reforms.' },
    radius:           { label: 'Cloud Radius (km)', scale: 10, hint: 'Min / max harvestable zone radius.' },
    core_radius:      { label: 'Core Radius (km)', scale: 10, hint: 'Inner high-yield radiation core radius.' },
    capacity:         { label: 'Capacity (units)', hint: 'Min / max resource units before depletion.' },
    move_speed_bonus: { label: 'Move Speed Bonus (×)', hint: 'Extra scoop speed when orbiting/flying inside the cloud.' },
    max_yield_mult:   { label: 'Max Yield Mult (×)', hint: 'Peak yield multiplier near the radiation core.' },
    safe_heat:        { label: 'Safe Heat (0–1)', hint: 'Normalized core proximity below which no hull burn occurs.' },
    shield_drain:     { label: 'Shield Drain (/s)', hint: 'Shield HP drained per second inside the hot core.' },
    hull_burn:        { label: 'Hull Burn (/s)', hint: 'Hull HP burned per second once shields drop.' },
    min_hostility:    { label: 'Min Hostility (0–4)' },
    max_hostility:    { label: 'Max Hostility (0–4)' },
  },
  'salvage.toml': {
    sites_per_system:  { label: 'Sites / System (count)', hint: 'Min / max salvage sites generated per star system.' },
    detect_range:      { label: 'Detect Range (km)', scale: 10, hint: 'Base sensor signature range (1 GU = 10 km).' },
    identify_range:    { label: 'Identify Range (km)', scale: 10, hint: 'Distance at which site type is identified.' },
    stream_range:      { label: 'Stream Range (km)', scale: 10, hint: 'Distance at which physical hulks & caches spawn.' },
    salvage_range:     { label: 'Salvage Range (km)', scale: 10, hint: 'Tractor Beam reach beyond target hull surface.' },
    cache_scan_range:  { label: 'Cache Scan Range (km)', scale: 10, hint: 'Close-range distance needed to unlock a cargo cache.' },
    cache_scan_time:   { label: 'Cache Scan Time (s)', hint: 'Seconds held within scan range to unlock a cache.' },
    scan_interval:     { label: 'Scan Interval (s)', hint: 'Seconds between site proximity checks.' },
    guard_spawn_range: { label: 'Guard Spawn Range (km)', scale: 10, hint: 'Distance at which pirate site guards activate.' },
    respawn_after:     { label: 'Respawn After (s)', hint: 'Min / max game seconds before a cleared site respawns.' },
    battle_chance:     { label: 'Battle Wreck Chance (0–1)', hint: 'Probability a border-war raid leaves persistent wreckage.' },
    battles_per_system:{ label: 'Max Battle Wrecks / Sys', hint: 'Cap on concurrent battle wreckage sites per system.' },
    battle_lifetime:   { label: 'Battle Wreck Lifetime (s)', hint: 'Seconds before unvisited battle wreckage despawns.' },
    guard_chance:      { label: 'Guard Chance (0–1)' },
    module_chance:     { label: 'Module Drop Chance (0–1)' },
    bpc_chance:        { label: 'BPC Drop Chance (0–1)' },
    min_hostility:     { label: 'Min Hostility (0–4)' },
    max_hostility:     { label: 'Max Hostility (0–4)' },
  },
  'missions.toml': {
    maxOffers:         { label: 'Max Board Offers (count)', hint: 'Max bounty listings shown on a station board at once.' },
    maxContracts:      { label: 'Max Active Bounties (count)', hint: 'Max bounties the player can hold simultaneously.' },
    refillDelay:       { label: 'Slot Refill Delay (s)', hint: 'Seconds an accepted offer slot stays empty before refilling.' },
    chaseBonus:        { label: 'Chase Bonus (+s)', hint: 'Extra seconds added to the timer when a fleeing target jumps away.' },
    range:             { label: 'Max Range (jumps)', hint: 'Maximum jump distance for spawned targets or destinations.' },
    postRange:         { label: 'Post Range (jumps)', hint: 'How many jumps away a station can post bounties for.' },
    postHereChance:    { label: 'Post Here Chance (0–1)', hint: 'Probability a new bounty spawns in the current system instead of a neighbor.' },
    warnAt:            { label: 'Low-Time Warning (s)', hint: 'Seconds remaining when the HUD warns the bounty is about to expire.' },
    nemesisPostChance: { label: 'Nemesis Chance (0–1)', hint: 'Probability an escaped bounty returns as a high-payout Nemesis.' },
    base:              { label: 'Base (s / cr)', hint: 'Base time (s) or base credit payout (cr) before scaling.' },
    perTier:           { label: 'Per-Tier Bonus (+s)', hint: 'Extra seconds added per bounty difficulty tier.' },
    perJump:           { label: 'Per-Jump (+s / +cr)', hint: 'Added per jump along the route.' },
    perTonne:          { label: 'Pay / Tonne (cr/t)', hint: 'Extra credits paid per tonne of courier cargo.' },
    interval:          { label: 'Check Interval (s)', hint: 'Seconds between wander or ambush rolls.' },
    chance:            { label: 'Trigger Chance (0–1)', hint: 'Probability the target jumps to an adjacent system each interval.' },
    requisitionPrice:  { label: 'Requisition Price (commendations)', hint: 'Commendation cost at faction offices to claim anointed prize gear by slot.' },
    minHostility:      { label: 'Min Hostility (0–4)', hint: 'Minimum system hostility tier where pirate revenge squads ambush.' },
    distance:          { label: 'Spawn Distance (km)', scale: 10, hint: 'Distance from player where a revenge squad warps in.' },
    offersPerStation:  { label: 'Offers / Station (count)', hint: 'Number of contract offers generated per station.' },
    refresh:           { label: 'Board Refresh (s)', hint: 'Seconds before unaccepted contracts rotate out.' },
    maxActive:         { label: 'Max Active Contracts (count)', hint: 'Maximum simultaneous station contracts the player can accept.' },
    standing:          { label: 'Standing Gain', hint: 'Faction standing awarded on completion.' },
    weights:           { label: 'Contract Type Weights', hint: 'Relative spawn weights per contract kind (normalized automatically).' },
    packages:          { label: 'Packages (crates)', hint: 'Min / max sealed cargo crates to haul.' },
    collateral:        { label: 'Collateral (× pay)', hint: 'Deposit multiplier held up front and forfeited on failure.' },
    value:             { label: 'Order Value (cr)', hint: 'Min / max base market value of requested items.' },
    premium:           { label: 'Pay Premium (× value)', hint: 'Payout multiplier over base market price.' },
    rebuildPremium:    { label: 'Rebuild Premium (× value)', hint: 'Higher multiplier when the station urgently needs rebuild parts.' },
    units:             { label: 'Ore Quota (units)', hint: 'Min / max ore units requested.' },
    localPremium:      { label: 'Local Premium (× value)', hint: 'Payout multiplier for ores found in the local system.' },
    rarePremium:       { label: 'Rare Premium (× value)', hint: 'Payout multiplier for out-of-system rare ores.' },
    perAmbush:         { label: 'Per-Ambush Bonus (cr)', hint: 'Extra credits paid for each pirate ambush wave.' },
    ambushes:          { label: 'Ambushes (waves)', hint: 'Min / max ambush waves during the escort.' },
    pirates:           { label: 'Pirates / Wave (ships)', hint: 'Min / max hostile ships spawned per ambush.' },
    traderHealth:      { label: 'Trader HP (× base)', hint: 'Hull HP multiplier for the escorted freighter.' },
    cruiseSpeed:       { label: 'Cruise Speed (GU/s)', hint: 'Escort convoy travel speed.' },
    maxDistance:       { label: 'Max Distance (km)', scale: 10, hint: 'Max separation from the escorted ship before warning.' },
    leash:             { label: 'Leash Range (km)', scale: 10, hint: 'Distance beyond which the escort leash timer counts down.' },
    leashSeconds:      { label: 'Leash Grace (s)', hint: 'Seconds allowed outside leash range before failing the escort.' },
    time:              { label: 'Time Limit (s)', hint: 'Seconds allowed to complete the contract.' },
    credits:           { label: 'Reward (cr)' },
    commendations:     { label: 'Commendations' },
    prize:             { label: 'Prize Drop Chance (0–1+)' },
    weaponShare:       { label: 'Weapon Share (0–1)', hint: 'Chance a dropped prize is a weapon instead of a module.' },
    flee:              { label: 'Flee Threshold (0–1)', hint: 'Hull fraction at which the target attempts to warp away.' },
  },
  'professions.toml': {
    perk_label:  { label: 'Perk Label', wide: true, hint: 'Display format string shown in the Career tab (%d = perk percentage).' },
    perk_step:   { label: 'Perk Step / Rank (×)', hint: 'Bonus gained per rank above Novice (e.g. 0.08 = +8% per rank).' },
    description: { label: 'Description', wide: true },
  },
};

function getFieldMeta(fname, key) {
  return (FIELD_META[fname] && FIELD_META[fname][key]) || {};
}

function weightSumBarHtml(items, field = 'weight', target = 1.0) {
  if (!Array.isArray(items) || items.length === 0) return '';
  if (!items.some(x => x && typeof x[field] === 'number')) return '';
  const sum = items.reduce((acc, x) => acc + Number((x && x[field]) || 0), 0);
  const exact = Math.abs(sum - target) < 0.005;
  const note = field === 'weight'
    ? (exact ? 'adds up to 1' : 'relative to each other')
    : 'average drops each time';
  return `<div class="sum-bar">
    <span>${field === 'weight' ? 'Total weight' : 'Total chance'}: <strong>${sum.toFixed(2)}</strong></span>
    <span>${note}</span>
  </div>`;
}

function getDocDraft(fname) {
  if (!DRAFT.docs[fname]) {
    DRAFT.docs[fname] = JSON.parse(JSON.stringify((DB.docs && DB.docs[fname]) || {}));
  }
  return DRAFT.docs[fname];
}

function getDocView(fname) {
  return DRAFT.docs[fname] || (DB.docs && DB.docs[fname]) || {};
}

function rgbToHex(arr) {
  const c = v => Math.max(0, Math.min(255, Math.round(Number(v || 0) * 255))).toString(16).padStart(2, '0');
  return '#' + c(arr[0]) + c(arr[1]) + c(arr[2]);
}

function hexToRgb(hex) {
  const h = hex.replace('#', '');
  return [
    +(parseInt(h.slice(0, 2), 16) / 255).toFixed(2),
    +(parseInt(h.slice(2, 4), 16) / 255).toFixed(2),
    +(parseInt(h.slice(4, 6), 16) / 255).toFixed(2),
  ];
}

function isRgbArray(key, val) {
  return (key === 'color' || key === 'accent') && Array.isArray(val) && val.length === 3 && val.every(x => typeof x === 'number');
}

function isItemKey(key) {
  return key === 'item' || key === 'secondary';
}

function setByPath(root, path, value) {
  let cur = root;
  for (let i = 0; i < path.length - 1; i++) cur = cur[path[i]];
  cur[path[path.length - 1]] = value;
}

function getByPath(root, path) {
  let cur = root;
  for (const seg of path) { if (cur == null) return undefined; cur = cur[seg]; }
  return cur;
}

function docSet(fname, path, val, rerender = false) {
  const doc = getDocDraft(fname);
  setByPath(doc, path, val);
  updateDraftBadges();
  if (rerender) render();
}

function docRemoveAt(fname, path, idx) {
  const doc = getDocDraft(fname);
  const arr = getByPath(doc, path);
  if (Array.isArray(arr)) arr.splice(idx, 1);
  updateDraftBadges();
  render();
}

function docAddRow(fname, path, sample) {
  const doc = getDocDraft(fname);
  const arr = getByPath(doc, path);
  if (!Array.isArray(arr)) return;
  let next;
  if (sample && typeof sample === 'object' && !Array.isArray(sample)) {
    next = {};
    for (const [k, v] of Object.entries(sample)) {
      if (typeof v === 'number') next[k] = k === 'chance' ? 0.25 : k === 'weight' ? 0.5 : 1;
      else if (typeof v === 'boolean') next[k] = false;
      else if (Array.isArray(v)) next[k] = [...v];
      else if (typeof v === 'object' && v) next[k] = { ...v };
      else next[k] = '';
    }
  } else if (typeof sample === 'number') next = 0;
  else next = '';
  arr.push(next);
  updateDraftBadges();
  render();
}

function collectDocSections(doc) {
  const sections = [];
  for (const [k, v] of Object.entries(doc || {})) {
    if (v && typeof v === 'object' && !Array.isArray(v)) {
      const children = Object.entries(v);
      // Expand map-of-subtables (like role.*, composition.*, archetypes.*, hostility.levels.*)
      const allSubObj = children.length > 0 && children.every(([, cv]) => cv && typeof cv === 'object' && !Array.isArray(cv));
      if (allSubObj && ['role', 'composition', 'archetypes', 'roles'].includes(k)) {
        for (const [ck] of children) sections.push({ id: `${k}.${ck}`, label: humanize(ck), path: [k, ck] });
      } else {
        sections.push({ id: k, label: humanize(k), path: [k] });
      }
    } else {
      sections.push({ id: k, label: humanize(k), path: [k] });
    }
  }
  return sections;
}

function renderValueEditor(fname, path, key, val, headingLevel = 3) {
  const hTag = 'h' + Math.min(6, Math.max(2, headingLevel));
  const childH = Math.min(6, headingLevel + 1);
  const grandChildH = Math.min(6, headingLevel + 2);
  const pJson = esc(JSON.stringify(path));
  const fAttr = esc(fname);
  const meta = getFieldMeta(fname, key);
  const label = meta.label || humanize(key);
  const hint = meta.hint || '';
  const hintHtml = hint ? `<span class="field-hint">${esc(hint)}</span>` : '';
  const scale = meta.scale || 1;
  const fieldStyle = meta.wide ? 'grid-column:1/-1' : '';
  const wideStyle = meta.wide ? ' style="grid-column:1/-1"' : '';
  const fid = `doc_${sanitizeDomId(`${fname}/${path.join('/')}`)}`;

  if (typeof val === 'boolean') {
    return `<div class="field"${wideStyle}><label for="${esc(fid)}"><input id="${esc(fid)}" type="checkbox" ${val?'checked':''} data-doc-input="bool" data-fname="${fAttr}" data-path="${pJson}"> ${esc(label)}</label>${hintHtml}</div>`;
  }
  if (typeof val === 'number') {
    const disp = scale !== 1 ? +(val * scale).toFixed(3) : val;
    const step = scale !== 1 ? 'any' : (Number.isInteger(val) ? '1' : 'any');
    const rerenderAttr = (key === 'weight' || key === 'chance') ? ' data-rerender-change="1"' : '';
    return fieldInput({
      id: fid,
      label,
            type: 'number',
      value: disp,
      attrs: `step="${step}" data-doc-input="num" data-fname="${fAttr}" data-path="${pJson}" data-scale="${esc(scale)}"${rerenderAttr}`,
      hint,
      fieldStyle,
    });
  }
  if (typeof val === 'string') {
    const listAttr = isItemKey(key) || (path[0] === 'materials') ? ' list="allItemNames"' : '';
    if (val.length > 70 || key === 'description') {
      return fieldTextarea({
        id: fid,
        label,
        value: val,
        attrs: `data-doc-input="str" data-fname="${fAttr}" data-path="${pJson}"`,
        hint,
        fieldStyle: 'grid-column:1/-1',
      });
    }
    return fieldInput({
      id: fid,
      label,
      value: val,
      attrs: `${listAttr.trim()} data-doc-input="str" data-fname="${fAttr}" data-path="${pJson}"`.trim(),
      hint,
      fieldStyle,
    });
  }
  if (isRgbArray(key, val)) {
    return renderFormField({
      id: fid,
      label,
      controlHtml: `<div class="color-pair">
      <input id="${esc(fid)}" type="color" value="${esc(rgbToHex(val))}" data-doc-input="rgb" data-fname="${fAttr}" data-path="${pJson}">
      <span class="dim">[${esc(val.join(', '))}]</span>
    </div>`,
      hint,
    });
  }
  if (Array.isArray(val)) {
    if (val.length === 2 && val.every(x => typeof x === 'number')) {
      const d0 = scale !== 1 ? +(val[0] * scale).toFixed(3) : val[0];
      const d1 = scale !== 1 ? +(val[1] * scale).toFixed(3) : val[1];
      return `<div class="field"${wideStyle}><span class="field-label">${esc(label)} (min / max)</span><div class="row2">
        <input type="number" step="any" aria-label="${esc(label)} minimum" value="${esc(d0)}" data-doc-input="num" data-fname="${fAttr}" data-path="${esc(JSON.stringify([...path, 0]))}" data-scale="${esc(scale)}">
        <input type="number" step="any" aria-label="${esc(label)} maximum" value="${esc(d1)}" data-doc-input="num" data-fname="${fAttr}" data-path="${esc(JSON.stringify([...path, 1]))}" data-scale="${esc(scale)}">
      </div>${hintHtml}</div>`;
    }
    if (val.every(x => typeof x === 'string')) {
      const useItems = path[0] === 'rarity' || key === 'items' || key === 'modules' || key === 'rare_modules';
      return `<div class="doc-card" style="grid-column:1/-1">
        <div class="doc-card-head"><${hTag}>${esc(label)}, ${val.length}</${hTag}><button type="button" class="btn sm" data-doc-action="add-row" data-fname="${fAttr}" data-path="${pJson}" data-sample="${esc(JSON.stringify(''))}">Add</button></div>
        ${hintHtml}
        <div class="doc-rows">${val.map((s, idx) => `
          <div class="doc-row">
            <input class="${useItems?'item-in':''}" ${useItems?'list="allItemNames"':''} aria-label="${esc(label)} item ${idx + 1}" value="${esc(s)}" data-doc-input="str" data-fname="${fAttr}" data-path="${esc(JSON.stringify([...path, idx]))}">
            <button type="button" class="btn quiet sm" aria-label="Remove ${esc(label)} item ${idx + 1}" data-doc-action="remove-at" data-fname="${fAttr}" data-path="${pJson}" data-idx="${esc(idx)}">×</button>
          </div>
        `).join('')}</div>
      </div>`;
    }
    if (val.every(x => x && typeof x === 'object' && !Array.isArray(x))) {
      const sample = val[0] || { item: '', weight: 1 };
      const sampleAttr = esc(JSON.stringify(sample));
      const isCompact = ['drops', 'ores', 'loot', 'pool'].includes(key);
      const sumBar = weightSumBarHtml(val, 'weight') || weightSumBarHtml(val, 'chance');
      if (isCompact) {
        return `<div class="doc-card" style="grid-column:1/-1">
          <div class="doc-card-head"><${hTag}>${esc(label)}, ${val.length}</${hTag}><button type="button" class="btn sm" data-doc-action="add-row" data-fname="${fAttr}" data-path="${pJson}" data-sample="${sampleAttr}">Add row</button></div>
          <div class="doc-rows">${val.map((row, idx) => `
            <div class="doc-row">
              ${Object.entries(row).map(([rk, rv]) => {
                const rp = esc(JSON.stringify([...path, idx, rk]));
                const rfid = `doc_${sanitizeDomId(`${fname}/${[...path, idx, rk].join('/')}`)}`;
                if (typeof rv === 'boolean') return `<label for="${esc(rfid)}"><input id="${esc(rfid)}" type="checkbox" ${rv?'checked':''} data-doc-input="bool" data-fname="${fAttr}" data-path="${rp}"> ${esc(humanize(rk))}</label>`;
                if (typeof rv === 'number') return `<label for="${esc(rfid)}">${esc(humanize(rk))}</label><input id="${esc(rfid)}" class="num-in" type="number" step="any" value="${esc(rv)}" data-doc-input="num" data-fname="${fAttr}" data-path="${rp}" data-scale="1"${(rk==='weight'||rk==='chance')?' data-rerender-change="1"':''}>`;
                return `<label for="${esc(rfid)}">${esc(humanize(rk))}</label><input id="${esc(rfid)}" class="${isItemKey(rk)?'item-in':''}" ${isItemKey(rk)?'list="allItemNames"':''} value="${esc(rv)}" data-doc-input="str" data-fname="${fAttr}" data-path="${rp}">`;
              }).join('')}
              <button type="button" class="btn quiet sm" aria-label="Remove ${esc(label)} row ${idx + 1}" data-doc-action="remove-at" data-fname="${fAttr}" data-path="${pJson}" data-idx="${esc(idx)}">×</button>
            </div>
          `).join('')}</div>
          ${sumBar}
        </div>`;
      }
      return `<div class="doc-card" style="grid-column:1/-1">
        <div class="doc-card-head"><${hTag}>${esc(label)}, ${val.length}</${hTag}><button type="button" class="btn sm" data-doc-action="add-row" data-fname="${fAttr}" data-path="${pJson}" data-sample="${sampleAttr}">Add entry</button></div>
        ${val.map((row, idx) => `
          <div class="doc-card">
            <div class="doc-card-head">
              <h${childH}>#${idx + 1} ${esc(row.name || row.title || row.id || '')}</h${childH}>
              <button type="button" class="btn quiet sm" data-doc-action="remove-at" data-fname="${fAttr}" data-path="${pJson}" data-idx="${esc(idx)}">Remove</button>
            </div>
            <div class="doc-grid">${Object.entries(row).map(([rk, rv]) => renderValueEditor(fname, [...path, idx, rk], rk, rv, grandChildH)).join('')}</div>
          </div>
        `).join('')}
        ${sumBar}
      </div>`;
    }
    return fieldInput({
      id: fid,
      label,
            value: JSON.stringify(val),
      attrs: `data-doc-input="json" data-fname="${fAttr}" data-path="${pJson}"`,
      hint,
    });
  }
  if (val && typeof val === 'object') {
    const numEntries = Object.values(val).filter(x => typeof x === 'number');
    const weightObjSum = key === 'weights' && numEntries.length > 0
      ? `<div class="sum-bar"><span>Total weight: <strong>${numEntries.reduce((a, b) => a + b, 0).toFixed(2)}</strong></span><span>relative to each other</span></div>`
      : '';
    return `<div class="doc-card" style="grid-column:1/-1">
      <div class="doc-card-head"><${hTag}>${esc(label)}</${hTag}></div>
      ${hintHtml}
      <div class="doc-grid">${Object.entries(val).map(([ck, cv]) => renderValueEditor(fname, [...path, ck], ck, cv, childH)).join('')}</div>
      ${weightObjSum}
    </div>`;
  }
  return '';
}

function mountStructuredDocShell(app, fname, navHtml, paneHtml) {
  app.dataset.tab = 'doc:' + fname;
  app.innerHTML = `
    <div class="doc-layout">
      <aside class="doc-nav" aria-label="${esc(fname)} sections">
        <div class="toolbar">
          <h1>${esc(docTitle(fname))}</h1>
          <input class="search" id="srch" type="search" aria-label="Filter ${esc(docTitle(fname))}" placeholder="Filter" value="${esc(STATE.search)}">
        </div>
        <div class="doc-nav-list" id="docNavList">${navHtml}</div>
      </aside>
      <section class="doc-pane" id="docPane" aria-labelledby="view-heading">${paneHtml}</section>
    </div>
  `;
  bindToolbar();
}

function renderStructuredDoc(app, fname) {
  const doc = getDocView(fname);
  const dirty = Boolean(DRAFT.docs[fname]);
  const allSections = collectDocSections(doc);
  const q = STATE.search.toLowerCase();
  const sections = allSections.filter(s => {
    if (!q) return true;
    const val = getByPath(doc, s.path);
    return s.label.toLowerCase().includes(q) || JSON.stringify(val).toLowerCase().includes(q);
  });
  let activeId = STATE.docSection[fname];
  if (!sections.some(s => s.id === activeId)) activeId = sections[0]?.id || null;
  STATE.docSection[fname] = activeId;
  const active = sections.find(s => s.id === activeId) || null;
  const activeVal = active ? getByPath(doc, active.path) : null;

  const navHtml = sections.map(s => `<button type="button" class="doc-nav-item ${s.id===activeId?'active':''}"${s.id===activeId?' aria-current="true"':''} data-doc-action="select-section" data-fname="${esc(fname)}" data-section="${esc(s.id)}">
    <span>${esc(s.label)}</span>
  </button>`).join('');
  const paneHtml = `
    <div class="doc-head">
      <h2 id="view-heading" style="font-size:22px">${esc(active ? active.label : docTitle(fname))}</h2>
      <span class="dim spacer">${esc(fname)}</span>
      <button type="button" class="btn quiet sm" data-action="revert" data-bucket="docs" data-key="${esc(fname)}"${dirty ? '' : ' hidden'}>Undo changes to this file</button>
    </div>
    ${active ? (
      activeVal && typeof activeVal === 'object' && !Array.isArray(activeVal)
        ? `<div class="doc-grid">${Object.entries(activeVal).map(([k, v]) => renderValueEditor(fname, [...active.path, k], k, v, 3)).join('')}</div>`
        : `<div class="doc-grid">${renderValueEditor(fname, active.path, active.label, activeVal, 3)}</div>`
    ) : '<div class="empty">Nothing matches the filter.</div>'}
  `;

  if (app.dataset.tab !== 'doc:' + fname) {
    mountStructuredDocShell(app, fname, navHtml, paneHtml);
  } else {
    const srch = document.getElementById('srch');
    if (srch && srch.value !== STATE.search) srch.value = STATE.search;
    const navList = document.getElementById('docNavList');
    if (navList) navList.innerHTML = navHtml;
    const pane = document.getElementById('docPane');
    if (pane) pane.innerHTML = paneHtml;
  }
}

/* ======================== WEAPONS TAB ======================== */
const WEAPON_NUMS = [
  ['optimal_m', 'Optimal', 'w_opt'], ['falloff_m', 'Falloff', 'w_fall'], ['tracking', 'Tracking', 'w_trk'],
  ['shield_mult', 'Against shields', 'w_shd'], ['armor_mult', 'Against armor', 'w_arm'],
];

function weaponView(key) {
  return DRAFT.weapons[key] || DB.weapons.classes[key];
}

function weaponReachMax() {
  const far = Object.keys(DB.weapons.classes || {}).map(k => Number(weaponView(k).optimal_m || 0) + Number(weaponView(k).falloff_m || 0)).filter(Number.isFinite);
  return Math.max(1000, ...far);
}

function weaponReachHtml(c, max) {
  const opt = Number(c.optimal_m) || 0, fall = Number(c.falloff_m) || 0;
  return `<div class="reach" role="img" aria-label="Full damage to ${esc(fmtKm(opt))} km, fading out by ${esc(fmtKm(opt + fall))} km"><i style="width:${(opt / max * 100).toFixed(1)}%"></i><i style="width:${(fall / max * 100).toFixed(1)}%"></i></div>`;
}

function weaponTraits(c) {
  return [c.guided ? 'Guided' : '', c.anti_swarm ? 'Anti-swarm' : ''].filter(Boolean).join(', ');
}

function weaponBalanceText(c) {
  const prod = Number(c.shield_mult || 0) * Number(c.armor_mult || 0);
  if (!Number.isFinite(prod)) return '';
  const verdict = prod > 1.15 ? 'strong' : prod < 0.9 ? 'weak' : 'balanced';
  return `Shields × armor is ${prod.toFixed(2)}, ${verdict} overall (0.90 to 1.15 is balanced).`;
}

function multTone(field, v) {
  if (field !== 'shield_mult' && field !== 'armor_mult') return '';
  return Number(v) > 1 ? 'good' : Number(v) < 1 ? 'bad' : '';
}

function renderWeapons(app) {
  app.dataset.tab = 'weapons';
  const keys = Object.keys(DB.weapons.classes || {});
  if (!keys.includes(STATE.selectedId)) STATE.selectedId = keys[0] ?? null;
  const max = weaponReachMax();
  const cell = (key, c, [field, label, cls]) => {
    const show = r => (field.endsWith('_m') ? fmtKm(r[field]) : r[field] ?? '');
    const value = show(c), orig = show(DB.weapons.classes[key]);
    return `<td class="num"><input class="${cls} ${multTone(field, value)}${sameValue(value, orig) ? '' : ' changed'}" type="number" step="any" aria-label="${esc(weaponTitle(key, c))} ${label.toLowerCase()}" value="${esc(value)}" data-orig="${esc(orig)}" data-wfield="${field}"></td>`;
  };
  app.innerHTML = `
    <section class="list-pane" aria-labelledby="view-heading">
      <div class="toolbar"><h1 id="view-heading">Weapon classes</h1><span class="dim">1 is neutral for tracking and damage</span></div>
      <div class="table-wrap">
        <table class="wep-table">
          <thead><tr>
            <th scope="col" style="width:12%">Class</th>
            <th scope="col" class="num" style="width:9%">Optimal km</th><th scope="col" class="num" style="width:9%">Falloff km</th>
            <th scope="col">Reach, 0 to <span id="wepReachMax">${esc(fmtKm(max))}</span> km</th>
            <th scope="col" class="num" style="width:9%">Tracking ×</th><th scope="col" class="num" style="width:9%">Shields ×</th><th scope="col" class="num" style="width:9%">Armor ×</th>
            <th scope="col" style="width:11%">Traits</th><th scope="col" style="width:80px"><span class="sr-only">Undo</span></th>
          </tr></thead>
          <tbody>${keys.map(key => {
    const c = weaponView(key);
    const isSel = STATE.selectedId === key;
    return `<tr data-wkey="${esc(key)}" class="${isSel ? 'selected' : ''}"${isSel ? ' aria-current="true"' : ''}>
              <td class="row-id-cell"><button type="button" class="row-select-btn" data-wselect="1" aria-pressed="${isSel}">${esc(weaponTitle(key, c))}</button></td>
              ${cell(key, c, WEAPON_NUMS[0])}${cell(key, c, WEAPON_NUMS[1])}
              <td class="w_reach">${weaponReachHtml(c, max)}</td>
              ${WEAPON_NUMS.slice(2).map(f => cell(key, c, f)).join('')}
              <td class="w_traits">${esc(weaponTraits(c))}</td>
              <td><button type="button" class="btn quiet sm" data-action="revert" data-bucket="weapons" data-key="${esc(key)}"${DRAFT.weapons[key] ? '' : ' hidden'} aria-label="Undo changes to ${esc(weaponTitle(key, c))}">Undo</button></td>
            </tr>`;
  }).join('')}</tbody>
        </table>
        <section class="wep-detail" id="wepDetail" aria-label="Selected weapon class"></section>
      </div>
    </section>`;
  renderWeaponDetail();
}

function renderWeaponDetail() {
  const key = STATE.selectedId;
  if (key == null || !DB.weapons.classes?.[key]) return;
  const c = weaponView(key);
  document.getElementById('wepDetail').innerHTML = `
    <div style="flex:1 1 340px"><h2><label for="wepDesc">Description</label></h2>
      <textarea id="wepDesc" data-wfield="description">${esc(c.description || '')}</textarea></div>
    <div style="flex:1 1 260px"><h2>Traits</h2>
      <label class="check"><input type="checkbox" data-wfield="guided" ${c.guided ? 'checked' : ''}> Guided</label>
      <label class="check"><input type="checkbox" data-wfield="anti_swarm" ${c.anti_swarm ? 'checked' : ''}> Anti-swarm</label>
      <p class="dim" id="wepBalance">${esc(weaponBalanceText(c))}</p></div>`;
}

function selectWeapon(key) {
  if (STATE.selectedId === key) return;
  STATE.selectedId = key;
  document.querySelectorAll('tr[data-wkey]').forEach(tr => {
    const on = tr.dataset.wkey === key;
    tr.classList.toggle('selected', on);
    if (on) tr.setAttribute('aria-current', 'true'); else tr.removeAttribute('aria-current');
    tr.querySelector('.row-select-btn').setAttribute('aria-pressed', String(on));
  });
  renderWeaponDetail();
}

function syncWeapon(el) {
  const row = el.closest('tr[data-wkey]');
  const key = row ? row.dataset.wkey : STATE.selectedId;
  const field = el.dataset.wfield;
  const cur = { ...weaponView(key) };
  if (el.type === 'checkbox') cur[field] = el.checked;
  else if (field === 'description') cur[field] = el.value;
  else if (el.value === '') return; // half typed
  else cur[field] = field.endsWith('_m') ? Math.round(Number(el.value) * 1000) : Number(el.value);
  DRAFT.weapons[key] = cur;
  updateDraftBadges();
  if (row) {
    el.classList.remove('good', 'bad');
    const tone = multTone(field, el.value);
    if (tone) el.classList.add(tone);
  }
  const max = weaponReachMax();
  document.getElementById('wepReachMax').textContent = fmtKm(max);
  document.querySelectorAll('tr[data-wkey]').forEach(tr => {
    const c = weaponView(tr.dataset.wkey);
    tr.querySelector('.w_reach').innerHTML = weaponReachHtml(c, max);
    tr.querySelector('.w_traits').textContent = weaponTraits(c);
  });
  if (key === STATE.selectedId) document.getElementById('wepBalance').textContent = weaponBalanceText(cur);
}

/* ======================== RAW TOML TAB ======================== */
async function loadRawFile(fname) {
  STATE.rawFile = fname;
  if (STATE.rawDisk[fname] !== undefined) return;
  try {
    const res = await api('/api/raw/' + encodeURIComponent(fname));
    STATE.rawDisk[res.file] = res.content;
  } catch (e) { toast(e.message, true); }
}

function updateRawStatus() {
  const sel = document.getElementById('rawSel');
  if (sel && sel.options) {
    for (const opt of sel.options) {
      const label = `${DRAFT.raw[opt.value] !== undefined ? '● ' : ''}${opt.value}`;
      if (opt.textContent !== label) opt.textContent = label;
    }
  }
}

function mountRawShell(app, fname, dirty, content, filesKey) {
  app.dataset.tab = 'raw';
  app.innerHTML = `
    <section class="raw-wrap" aria-labelledby="view-heading">
      <div class="toolbar">
        <h1 id="view-heading">Raw TOML</h1>
        <select id="rawSel" aria-label="Select TOML data file">
          ${(DB.files || []).map(f => `<option value="${esc(f)}" ${fname===f?'selected':''}>${DRAFT.raw[f]!==undefined?'● ':''}${esc(f)}</option>`).join('')}
        </select>
        <button type="button" class="btn quiet sm" data-action="revert" data-bucket="raw" data-key="${esc(fname)}"${dirty ? '' : ' hidden'} id="btnRawRevert">Undo changes to this file</button>
      </div>
      <textarea class="raw-text" id="rawText" aria-label="Raw TOML contents of res/data/${esc(fname)}" spellcheck="false">${esc(content)}</textarea>
    </section>
  `;
  const sel = document.getElementById('rawSel');
  if (sel) {
    sel.dataset.filesKey = filesKey;
    sel.onchange = async e => {
      await loadRawFile(e.target.value);
      render();
    };
  }
  const ta = document.getElementById('rawText');
  if (ta) {
    ta.oninput = () => {
      const curFile = STATE.rawFile;
      if (ta.value === STATE.rawDisk[curFile]) delete DRAFT.raw[curFile];
      else DRAFT.raw[curFile] = ta.value;
      updateRawStatus();
      updateDraftBadges();
    };
  }
}

function renderRaw(app) {
  const fname = STATE.rawFile;
  const dirty = DRAFT.raw[fname] !== undefined;
  const content = dirty ? DRAFT.raw[fname] : (STATE.rawDisk[fname] ?? '');
  const filesKey = JSON.stringify(DB.files || []);

  if (app.dataset.tab !== 'raw') {
    mountRawShell(app, fname, dirty, content, filesKey);
    return;
  }

  const sel = document.getElementById('rawSel');
  if (sel) {
    if (sel.dataset.filesKey !== filesKey) {
      sel.innerHTML = (DB.files || []).map(f => `<option value="${esc(f)}">${DRAFT.raw[f]!==undefined?'● ':''}${esc(f)}</option>`).join('');
      sel.dataset.filesKey = filesKey;
    }
    if (sel.value !== fname) sel.value = fname;
  }

  document.getElementById('btnRawRevert').dataset.key = fname;
  updateRawStatus();

  const ta = document.getElementById('rawText');
  if (ta) {
    const expectedLabel = `Raw TOML contents of res/data/${fname}`;
    if (typeof ta.setAttribute === 'function' && (typeof ta.getAttribute !== 'function' || ta.getAttribute('aria-label') !== expectedLabel)) {
      ta.setAttribute('aria-label', expectedLabel);
    }
    if (ta.value !== content) ta.value = content;
  }
}

function bindToolbar() {
  const s = document.getElementById('srch');
  if (s) s.oninput = e => { STATE.search = e.target.value; render(); };
  for (const [id, key] of [['flt1', 'filter1'], ['flt2', 'filter2']]) {
    const f = document.getElementById(id);
    if (f) f.onchange = e => { STATE[key] = e.target.value; render(); };
  }
}

function selectRow(id) {
  if (STATE.selectedId === id) return;
  STATE.selectedId = id;
  document.querySelectorAll('tbody tr.selected').forEach(tr => {
    tr.classList.remove('selected');
    tr.removeAttribute('aria-current');
    tr.querySelector('button.row-select-btn')?.setAttribute('aria-pressed', 'false');
  });
  const tr = document.querySelector(`tbody tr[data-id="${cssEscape(id)}"]`);
  if (tr) {
    tr.classList.add('selected');
    tr.setAttribute('aria-current', 'true');
    tr.querySelector('button.row-select-btn')?.setAttribute('aria-pressed', 'true');
  }
  if (STATE.tab === 'items') {
    const it = mergedItems().find(x => x.id === id);
    if (it) renderItemForm(it);
  } else if (STATE.tab === 'modules') {
    const m = mergedModules().find(x => x.id === id);
    if (m) renderModuleForm(m);
  } else if (STATE.tab === 'recipes') {
    const r = mergedRecipes().find(x => x.id === id);
    if (r) renderRecipeForm(r);
  } else if (STATE.tab === 'hulls') {
    const h = mergedHulls().find(x => x.id === id);
    if (h) renderHullForm(h);
  }
}

function getRecord(bucket, id) {
  const list = bucket === 'items' ? mergedItems() : bucket === 'modules' ? mergedModules() : bucket === 'hulls' ? mergedHulls() : mergedRecipes();
  return list.find(x => x.id === id) || null;
}

function formatCellText(bucket, rec, field) {
  if (bucket === 'items') {
    if (field === 'volume') return esc(rec.volume ?? rec.mass ?? 0);
    if (field === 'mass') return esc(rec.mass ?? 0);
    if (field === 'price') return fmtLocaleNum(rec.price, '–');
    if (field === 'description') return esc(rec.description || mergedModules().find(m => m.item === rec.name)?.description || '');
  } else if (bucket === 'modules') {
    if (field === 'slot') return esc(SLOT_NAME[rec.slot] || rec.slot);
    if (field === 'class') return esc(CLASS_NAME[rec.class || rec.size || 'S'] || rec.class);
  } else if (bucket === 'recipes') {
    if (field === 'class') return esc(recipeClassLabel(rec.class));
    if (field === 'duration') return esc(rec.duration ?? 0);
  } else if (bucket === 'hulls') {
    if (field === 'class') return esc(CLASS_NAME[rec.class] || rec.class);
    if (field === 'hp') return fmtStatNum(rec.stats?.maxHealth, 0);
    if (field === 'shd') return fmtStatNum(rec.stats?.maxShield, 0);
    if (field === 'cargoCapacity') return fmtStatNum(rec.cargoCapacity || 2400);
    if (field === 'moduleSlots') return `${esc(rec.moduleSlots || 0)}${rec.auxiliarySlots ? ' + ' + esc(rec.auxiliarySlots) : ''}${rec.keystoneSlots ? ' + ' + esc(rec.keystoneSlots) : ''}`;
  }
  return esc(rec[field] ?? '');
}

// A cell's text, amber while it differs from what is on disk
function formatCellValueHtml(bucket, rec, field) {
  const text = formatCellText(bucket, rec, field);
  const base = DRAFT[bucket][rec.id] ? baseRecord(bucket, rec.id) : null;
  return base && formatCellText(bucket, base, field) !== text ? `<span class="chg">${text}</span>` : text;
}

function formatCellHtml(bucket, rec, field, opts = {}) {
  const inner = opts.valueHtml !== undefined ? opts.valueHtml : formatCellValueHtml(bucket, rec, field);
  const label = cellEditLabel(bucket, rec, field);
  return `<button type="button" class="cell-btn" aria-label="${esc(label)}">${inner}</button>`;
}

function cellClick(ev, td, bucket, id, field) {
  ev.stopPropagation();
  if (!td || td.classList.contains('editing')) return;
  selectRow(id);
  openInlineCell(td, bucket, id, field);
}

function openInlineCell(td, bucket, id, field) {
  const rec = getRecord(bucket, id);
  if (!rec) return;
  td.classList.add('editing');
  const tr = td.closest('tr');
  tr?.scrollIntoView({ block: 'nearest' });

  const isNum = (bucket === 'items' && (field === 'volume' || field === 'mass' || field === 'price'))
    || (bucket === 'recipes' && field === 'duration')
    || (bucket === 'hulls' && (field === 'hp' || field === 'shd' || field === 'cargoCapacity' || field === 'moduleSlots'));
  const origVal = bucket === 'items' && field === 'volume'
    ? (rec.volume ?? rec.mass ?? 0)
    : (bucket === 'modules' && field === 'class' ? (rec.class || rec.size || 'S')
      : (bucket === 'hulls' && field === 'hp' ? (rec.stats?.maxHealth ?? 0)
        : (bucket === 'hulls' && field === 'shd' ? (rec.stats?.maxShield ?? 0)
          : (bucket === 'hulls' && field === 'cargoCapacity' ? (rec.cargoCapacity ?? 2400)
            : (rec[field] ?? '')))));

  let input;
  if (bucket === 'modules' && field === 'slot') {
    input = document.createElement('select');
    input.className = 'cell-input';
    ['module', 'weapon', 'auxiliary', 'keystone'].forEach(opt => {
      const o = document.createElement('option');
      o.value = opt; o.textContent = SLOT_NAME[opt] || CLASS_NAME[opt] || opt;
      if (origVal === opt) o.selected = true;
      input.appendChild(o);
    });
  } else if ((bucket === 'modules' || bucket === 'hulls') && field === 'class') {
    input = document.createElement('select');
    input.className = 'cell-input';
    ['S', 'M', 'L', 'C'].forEach(opt => {
      const o = document.createElement('option');
      o.value = opt; o.textContent = SLOT_NAME[opt] || CLASS_NAME[opt] || opt;
      if (origVal === opt) o.selected = true;
      input.appendChild(o);
    });
  } else if (bucket === 'recipes' && field === 'class') {
    input = document.createElement('select');
    input.className = 'cell-input';
    ['Refinery', 'Factory', 'Hullworks', 'Powerplant'].forEach(opt => {
      const o = document.createElement('option');
      o.value = opt; o.textContent = recipeClassLabel(opt);
      if (origVal === opt) o.selected = true;
      input.appendChild(o);
    });
  } else {
    input = document.createElement('input');
    input.className = 'cell-input' + (isNum ? ' num' : '');
    input.type = isNum ? 'number' : 'text';
    if (isNum) input.step = 'any';
    if (bucket === 'items' && field === 'group') input.setAttribute('list', 'grpList');
    input.value = origVal;
  }
  input.setAttribute('aria-label', cellEditLabel(bucket, rec, field));

  const fieldLabels = {
    name: 'Name',
    group: 'Group',
    volume: 'Volume',
    mass: 'Mass',
    price: 'Price',
    description: 'Description',
    slot: 'Slot',
    class: bucket === 'recipes' ? 'Category' : 'Class',
    duration: 'Duration',
    role: 'Role',
    hp: 'Hull HP',
    shd: 'Shield HP',
    cargoCapacity: 'Cargo Capacity',
    moduleSlots: 'Module Slots',
  };
  const recLabel = rec.name ? `${rec.name} (#${id})` : `#${id}`;
  input.setAttribute('aria-label', `${fieldLabels[field] || field} for ${recLabel}`);

  td.innerHTML = '';
  td.appendChild(input);
  input.focus();
  if (input.select) input.select();

  let done = false;
  const applyVal = (raw) => {
    const val = isNum ? Number(raw || 0) : raw;
    const cur = { ...(DRAFT[bucket][id] || rec) };
    if (bucket === 'modules' && field === 'class') {
      if (cur.slot === 'weapon') cur.size = val;
      else cur.class = val;
    } else if (bucket === 'hulls' && field === 'hp') {
      cur.stats = { ...(cur.stats || {}), maxHealth: val };
    } else if (bucket === 'hulls' && field === 'shd') {
      cur.stats = { ...(cur.stats || {}), maxShield: val };
    } else {
      cur[field] = val;
    }
    DRAFT[bucket][id] = cur;
    if (field === 'description') syncLinkedDescription(bucket, cur);
    if (bucket === 'items') refreshItemDatalist();
    updateDraftBadges();
    refreshSelectedRow(bucket, cur);
    // Keep side editor synced live if this row is selected
    if (STATE.selectedId === id) {
      if (bucket === 'items') renderItemForm(cur);
      else if (bucket === 'modules') renderModuleForm(cur);
      else if (bucket === 'recipes') renderRecipeForm(cur);
      else if (bucket === 'hulls') renderHullForm(cur);
    }
    return cur;
  };

  const commit = (cancel = false, restoreFocus = false) => {
    if (done) return;
    done = true;
    td.classList.remove('editing');
    if (cancel) {
      td.innerHTML = formatCellHtml(bucket, getRecord(bucket, id) || rec, field);
      if (restoreFocus) td.querySelector('button.cell-btn')?.focus();
      return;
    }
    const changed = String(input.value) !== String(origVal);
    const updated = changed ? applyVal(input.value) : (getRecord(bucket, id) || rec);
    td.innerHTML = formatCellHtml(bucket, updated, field);
    if (restoreFocus) td.querySelector('button.cell-btn')?.focus();
  };

  const moveTo = (targetTd) => {
    if (!targetTd) return;
    const targetTr = targetTd.closest('tr');
    const targetId = parseId(targetTr.dataset.id);
    const targetField = targetTd.dataset.edit;
    selectRow(targetId);
    openInlineCell(targetTd, bucket, targetId, targetField);
  };

  input.addEventListener('keydown', e => {
    if (e.key === 'Escape') {
      e.preventDefault();
      commit(true, true);
    } else if (e.key === 'Enter') {
      e.preventDefault();
      const siblingTr = e.shiftKey ? tr?.previousElementSibling : tr?.nextElementSibling;
      const nextTd = siblingTr?.querySelector(`td.editable[data-edit="${cssEscape(field)}"]`);
      commit(false, !nextTd);
      if (nextTd) moveTo(nextTd);
    } else if (e.key === 'Tab') {
      e.preventDefault();
      const editables = [...document.querySelectorAll('tbody td.editable')];
      const idx = editables.indexOf(td);
      const nextTd = editables[idx + (e.shiftKey ? -1 : 1)];
      commit(false, !nextTd);
      if (nextTd) moveTo(nextTd);
    }
  });

  input.addEventListener('blur', () => commit(false));
  if (input.tagName === 'SELECT') {
    input.addEventListener('change', () => applyVal(input.value));
  }
}

/* ======================== DELEGATED EVENT LISTENERS ======================== */
function bindDelegatedListeners() {
  const app = document.getElementById('app');
  if (!app || app._delegatedBound) return;
  app._delegatedBound = true;

  app.addEventListener('click', e => {
    const sortBtn = e.target.closest('button.sort-btn[data-sort-key]');
    if (sortBtn) {
      sortBy(sortBtn.dataset.sortKey);
      return;
    }

    const actionEl = e.target.closest('[data-action]');
    if (actionEl) {
      const action = actionEl.dataset.action;
      if (action === 'revert') {
        const bucket = actionEl.dataset.bucket;
        const rawKey = actionEl.dataset.key;
        const key = (bucket === 'weapons' || bucket === 'docs' || bucket === 'raw') ? rawKey : parseId(rawKey);
        revertSingle(bucket, key);
      } else if (action === 'save-all') {
        saveAllDrafts();
      } else if (action === 'save-anyway') {
        saveAllDrafts(false);
      } else if (action === 'discard-all') {
        discardAllDrafts();
      } else if (action === 'add-attr') {
        addAttrRow();
      } else if (action === 'remove-attr') {
        actionEl.closest('.attr-row')?.remove();
        syncActiveModule();
      } else if (action === 'add-io') {
        addIoRow(actionEl.dataset.target);
      } else if (action === 'remove-io') {
        actionEl.closest('.kv-row')?.remove();
        syncActiveRecipe();
      } else if (action === 'add-sock') {
        addHullSocket();
      } else if (action === 'remove-sock') {
        actionEl.closest('.sock-row')?.remove();
        syncActiveHull();
      }
      return;
    }

    const docActionEl = e.target.closest('[data-doc-action]');
    if (docActionEl) {
      const act = docActionEl.dataset.docAction;
      const fname = docActionEl.dataset.fname;
      if (act === 'select-section') {
        STATE.docSection[fname] = docActionEl.dataset.section;
        render();
      } else if (act === 'add-row') {
        docAddRow(fname, JSON.parse(docActionEl.dataset.path), JSON.parse(docActionEl.dataset.sample));
      } else if (act === 'remove-at') {
        docRemoveAt(fname, JSON.parse(docActionEl.dataset.path), Number(docActionEl.dataset.idx));
      }
      return;
    }

    const cellBtn = e.target.closest('button.cell-btn');
    if (cellBtn) {
      const editableTd = cellBtn.closest('td.editable[data-bucket][data-id][data-edit]');
      if (editableTd) {
        cellClick(e, editableTd, editableTd.dataset.bucket, parseId(editableTd.dataset.id), editableTd.dataset.edit);
        return;
      }
    }

    const seg = e.target.closest('.seg-btn');
    if (seg) {
      STATE[seg.dataset.seg] = seg.dataset.value;
      render(true);
      return;
    }

    const wepRow = e.target.closest('tr[data-wkey]');
    if (wepRow) {
      selectWeapon(wepRow.dataset.wkey);
      return;
    }

    const row = e.target.closest('tbody tr[data-id]');
    if (row && !e.target.closest('td.editing')) selectRow(parseId(row.dataset.id));
  });

  app.addEventListener('input', e => {
    const target = e.target;
    markChanged(target);

    if (target.dataset.attrInput) {
      syncActiveModule();
      return;
    }
    if (target.dataset.ioInput) {
      syncActiveRecipe();
      return;
    }
    if (target.dataset.sockInput && target.tagName !== 'SELECT') {
      syncActiveHull();
      return;
    }

    if (target.dataset.wfield) {
      syncWeapon(target);
      return;
    }

    const docKind = target.dataset.docInput;
    if (docKind) {
      const fname = target.dataset.fname;
      const path = JSON.parse(target.dataset.path);
      if (docKind === 'num') {
        const scale = Number(target.dataset.scale || 1);
        const val = scale !== 1 ? Number(target.value) / scale : Number(target.value);
        docSet(fname, path, val);
      } else if (docKind === 'str') {
        docSet(fname, path, target.value);
      } else if (docKind === 'rgb') {
        docSet(fname, path, hexToRgb(target.value), true);
      }
    }
  });

  app.addEventListener('change', e => {
    const target = e.target;

    if (target.dataset.sockInput && target.tagName === 'SELECT') {
      syncActiveHull();
      return;
    }

    const docKind = target.dataset.docInput;
    if (docKind) {
      const fname = target.dataset.fname;
      const path = JSON.parse(target.dataset.path);
      if (docKind === 'bool') {
        docSet(fname, path, target.checked);
      } else if (docKind === 'num' && target.dataset.rerenderChange === '1') {
        render();
      } else if (docKind === 'json') {
        try {
          docSet(fname, path, JSON.parse(target.value));
        } catch {
          toast('Invalid JSON array', true);
        }
      }
    }
  });
}

bindDelegatedListeners();
bindSearchAll();
reloadAll();
