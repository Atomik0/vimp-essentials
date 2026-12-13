// vimp-notify's page: a stack of notifications. The text is set as text, never as HTML.
const stack = document.getElementById('stack');
const kinds = { info: '#27d3c3', success: '#3ee0a1', warning: '#ffc247', error: '#ff5a3c' };
const titles = { info: 'Info', success: 'Done', warning: 'Careful', error: 'Error' };
let max = 5;
let paused = false;
const live = [];

function remove(t) {
  if (t.gone) return;
  t.gone = true;
  clearTimeout(t.timer);
  t.el.classList.add('out');
  setTimeout(() => t.el.remove(), 230);
  const i = live.indexOf(t);
  if (i >= 0) live.splice(i, 1);
}

function arm(t) {
  t.started = Date.now();
  t.timer = setTimeout(() => remove(t), t.left);
  t.bar.style.transition = `transform ${t.left}ms linear`;
  requestAnimationFrame(() => (t.bar.style.transform = 'scaleX(0)'));
}

function show(m) {
  const kind = kinds[m.kind] ? m.kind : 'info';
  const el = document.createElement('div');
  el.className = 'toast';
  el.style.setProperty('--kind', kinds[kind]);
  const title = document.createElement('div');
  title.className = 'title';
  title.textContent = m.title || titles[kind];
  const text = document.createElement('div');
  text.className = 'text';
  text.textContent = String(m.text || '');
  const bar = document.createElement('div');
  bar.className = 'life';
  el.append(title, text, bar);
  stack.append(el);
  const t = { el, bar, left: Math.max(1000, Math.min(30000, Number(m.ms) || 5000)), gone: false };
  live.push(t);
  while (live.length > max) remove(live[0]);
  if (!paused) arm(t);
}

// The page is as large as the game's window: offsets and size follow its height, as on a 1080p screen (as VI:MP's
// own interface and vimp-speedometer do).
let setup = { position: 'top-center', offsetX: 32, offsetY: 56, scale: 1 };
function place() {
  const u = window.innerHeight / 1080 || 1;
  stack.className = ['top-right', 'top-left', 'top-center', 'center-right', 'center-left', 'bottom-right', 'bottom-left', 'bottom-center']
    .includes(setup.position) ? setup.position : 'top-center';
  if (paused) stack.classList.add('paused');
  const s = document.documentElement.style;
  s.setProperty('--ox', (Number(setup.offsetX) || 0) * u + 'px');
  s.setProperty('--oy', (Number(setup.offsetY) || 0) * u + 'px');
  s.setProperty('--scale', String((Number(setup.scale) || 1) * u));
}
window.addEventListener('resize', place);
place();

function pause(on) {
  if (on === paused) return;
  paused = on;
  stack.classList.toggle('paused', on);
  for (const t of live) {
    if (on) {
      clearTimeout(t.timer);
      t.left = Math.max(500, t.left - (Date.now() - t.started));
      const shown = getComputedStyle(t.bar).transform;
      t.bar.style.transition = 'none';
      t.bar.style.transform = shown === 'none' ? 'scaleX(1)' : shown;
    } else {
      arm(t);
    }
  }
}

window.addEventListener('message', (e) => {
  const m = e.data || {};
  if (m.type === 'setup') {
    setup = { position: m.position, offsetX: m.offsetX, offsetY: m.offsetY, scale: m.scale };
    place();
    max = Math.max(1, Number(m.max) || 5);
    if (m.colours && typeof m.colours === 'object')
      for (const k of Object.keys(kinds)) if (typeof m.colours[k] === 'string') kinds[k] = m.colours[k];
  } else if (m.type === 'notify') {
    show(m);
  } else if (m.type === 'pause') {
    pause(!!m.paused);
  }
});
