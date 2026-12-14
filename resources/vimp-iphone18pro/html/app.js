(() => {
'use strict';

const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vimp-iphone18pro';
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
const pad = (n) => String(n).padStart(2, '0');
const CARDINALS = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];

function post(name, body) {
  if (typeof GetParentResourceName !== 'function') return Promise.resolve({ ok: true });
  return fetch(`https://${RES}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body || {}),
  }).then((r) => r.json()).catch(() => ({}));
}

// ---- Estado global ---------------------------------------------------------------------------------

const state = {
  open: false,
  currentApp: 'home',
  phoneTab: 'keypad',
  dial: '',
  account: {
    number: '555-0000',
    ownerName: 'Jugador',
    wallpaper: 'titanium-desert',
    finish: 'desert',
    ringtone: 'reflection',
    silent: false,
    darkMode: true,
  },
  telemetry: { hour: 12, minute: 0, x: 0, y: 0, z: 0, heading: 0, speedKmh: 0, inVehicle: false, health: 100, keyHint: 'M' },
  contacts: [],
  calls: [],
  messages: [],
  notes: [],
  youtubeSaved: [],
  youtubeTab: 'explore',
  youtubePlaying: null, // { videoId, title }
  ads: [],
  adFilter: 'Todos',
  places: [],
  alerts: [],
  canDispatch: true,
  selectedService: 'police',
  serviceTab: 'request',
  wallet: { balance: 0, transactions: [] },
  radio: { playing: false, station: null, volume: 0.45 },
  timer: { running: false, remainingMs: 0, lastTick: 0 },
  alarms: [],
  lastAlarmKey: '',
  selectedContactId: null,
  activeChatPeer: null,
  call: null,          // { callId, mode: 'outgoing'|'incoming'|'active', number, name, startedAt, muted, speaker, minimized }
  toast: null,         // { title, sub, icon, color, expiresAt }
  stopwatch: { running: false, elapsedMs: 0, lastTick: 0 },
};

// ---- Motor de sonido Web Audio API (sin archivos externos) -----------------------------------------

let audioCtx = null;
let ringInterval = null;

function getAudio() {
  if (!audioCtx) {
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (Ctx) audioCtx = new Ctx();
  }
  if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume().catch(() => {});
  return audioCtx;
}

function playTone(freq, durationMs, gainVal = 0.08, type = 'sine', delayMs = 0) {
  const ctx = getAudio();
  if (!ctx) return;
  const start = ctx.currentTime + delayMs / 1000;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(freq, start);
  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.exponentialRampToValueAtTime(gainVal, start + 0.015);
  gain.gain.exponentialRampToValueAtTime(0.0001, start + durationMs / 1000);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(start);
  osc.stop(start + durationMs / 1000 + 0.02);
}

const DTMF = {
  '1': [697, 1209], '2': [697, 1336], '3': [697, 1477],
  '4': [770, 1209], '5': [770, 1336], '6': [770, 1477],
  '7': [852, 1209], '8': [852, 1336], '9': [852, 1477],
  '*': [941, 1209], '0': [941, 1336], '#': [941, 1477],
};

function playDtmf(key) {
  if (state.account.silent) return;
  const pair = DTMF[key];
  if (!pair) return;
  playTone(pair[0], 95, 0.045, 'sine');
  playTone(pair[1], 95, 0.045, 'sine');
}

const RINGTONES = {
  reflection: [[659, 130, 0], [784, 130, 160], [1046, 220, 320], [880, 180, 560], [784, 260, 760]],
  radial: [[523, 120, 0], [659, 120, 150], [784, 120, 300], [1046, 260, 450]],
  silk: [[440, 220, 0], [554, 220, 240], [659, 320, 480]],
  arpeggio: [[587, 110, 0], [740, 110, 120], [880, 110, 240], [1175, 240, 360], [880, 140, 620]],
};

function playRingtoneOnce(name) {
  const seq = RINGTONES[name] || RINGTONES.reflection;
  for (const [f, d, at] of seq) playTone(f, d, 0.06, 'triangle', at);
}

function startRingLoop(mode) {
  stopRingLoop();
  if (state.account.silent) return;
  const tick = () => {
    if (mode === 'incoming') {
      playRingtoneOnce(state.account.ringtone);
    } else if (mode === 'outgoing') {
      playTone(440, 420, 0.035, 'sine', 0);
      playTone(480, 420, 0.035, 'sine', 0);
    }
  };
  tick();
  ringInterval = setInterval(tick, mode === 'incoming' ? 2300 : 2600);
}

function stopRingLoop() {
  if (ringInterval) {
    clearInterval(ringInterval);
    ringInterval = null;
  }
}

function playSmsSound() {
  if (state.account.silent) return;
  playTone(880, 110, 0.055, 'sine', 0);
  playTone(1175, 160, 0.055, 'sine', 110);
}

// ---- Helpers de contactos y formato ----------------------------------------------------------------

function contactNameFor(number) {
  const found = state.contacts.find((c) => c.number === number);
  return found ? found.name : number;
}

function contactColorFor(number) {
  const found = state.contacts.find((c) => c.number === number);
  return found && found.color ? found.color : '#0A84FF';
}

function initialsOf(name) {
  const parts = String(name || '?').trim().split(/\s+/);
  if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
  return String(name || '?').slice(0, 2).toUpperCase();
}

function formatDuration(sec) {
  sec = Math.max(0, Math.floor(sec || 0));
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${pad(m)}:${pad(s)}`;
}

function formatRelTime(ts) {
  if (!ts) return '';
  const diff = Math.max(0, Math.floor(Date.now() / 1000) - ts);
  if (diff < 60) return 'ahora';
  if (diff < 3600) return `${Math.floor(diff / 60)} min`;
  if (diff < 86400) return `${Math.floor(diff / 3600)} h`;
  return `${Math.floor(diff / 86400)} d`;
}

function formatDialDisplay(raw) {
  const d = raw.replace(/\D/g, '');
  if (d.length > 3 && d.length <= 7) return `${d.slice(0, 3)}-${d.slice(3)}`;
  return raw;
}

function normalizeNumber(raw) {
  const d = String(raw || '').replace(/\D/g, '');
  if (d.length === 7) return `${d.slice(0, 3)}-${d.slice(3)}`;
  if (d.length >= 4 && d.length <= 12) return d;
  return String(raw || '').trim();
}

// ---- Isla Dinámica (interna y externa) -------------------------------------------------------------

let toastTimer = null;
let extSmsTimer = null;

function showIslandToast(title, sub = '', kind = 'info') {
  const map = {
    success: { icon: '✓', color: 'green' },
    error: { icon: '!', color: 'red' },
    sms: { icon: '💬', color: 'blue' },
    info: { icon: 'i', color: 'blue' },
  };
  const cfg = map[kind] || map.info;
  state.toast = { title, sub, icon: cfg.icon, color: cfg.color };
  renderDynamicIsland();
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    state.toast = null;
    renderDynamicIsland();
  }, 3000);
}

let lastDiKey = '';

function setScreenDiMode(mode) {
  const scr = $('screen');
  scr.classList.toggle('di-state-pill', mode === 'pill');
  scr.classList.toggle('di-state-wide', mode === 'wide');
}

function renderDynamicIsland() {
  const di = $('dynamicIsland');
  const content = $('diContent');

  // 1. Llamada entrante (prioridad máxima si está minimizada o en cualquier pantalla)
  if (state.call && state.call.mode === 'incoming') {
    const key = `inc:${state.call.callId}:${state.call.name}:${state.call.number}`;
    setScreenDiMode('wide');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-expanded';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon green">📞</div>
          <div class="di-text-col">
            <div class="di-title">${esc(state.call.name)}</div>
            <div class="di-sub">Llamada entrante · ${esc(state.call.number)}</div>
          </div>
        </div>
        <div class="di-actions">
          <button class="di-btn decline" id="diDecline">✕</button>
          <button class="di-btn accept" id="diAccept">📞</button>
        </div>
      `;
      $('diDecline').onclick = (e) => { e.stopPropagation(); declineCall(); };
      $('diAccept').onclick = (e) => { e.stopPropagation(); acceptCall(); };
      di.onclick = () => { state.call.minimized = false; renderCallOverlay(); };
    }
    renderExternalIsland();
    return;
  }

  // 2. Notificación temporal / Toast
  if (state.toast) {
    const key = `toast:${state.toast.title}:${state.toast.sub}:${state.toast.color}`;
    setScreenDiMode('wide');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-toast';
      di.onclick = null;
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon ${state.toast.color}">${state.toast.icon}</div>
          <div class="di-text-col">
            <div class="di-title">${esc(state.toast.title)}</div>
            ${state.toast.sub ? `<div class="di-sub">${esc(state.toast.sub)}</div>` : ''}
          </div>
        </div>
      `;
    }
    renderExternalIsland();
    return;
  }

  // 3. Llamada activa o saliente
  if (state.call && (state.call.mode === 'active' || state.call.mode === 'outgoing')) {
    const secs = state.call.mode === 'active' ? (Date.now() - state.call.startedAt) / 1000 : 0;
    const label = state.call.mode === 'active' ? formatDuration(secs) : 'Llamando...';
    const key = `call:${state.call.callId}:${label}`;
    setScreenDiMode('pill');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-pill';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon green">📞</div>
          <div class="di-title">${esc(state.call.name)}</div>
        </div>
        <div class="di-timer">${label}</div>
      `;
      di.onclick = () => {
        state.call.minimized = false;
        renderCallOverlay();
      };
    }
    renderExternalIsland();
    return;
  }

  // 4. Temporizador activo
  if (state.timer.running && state.timer.remainingMs > 0) {
    const txt = formatDuration(Math.ceil(state.timer.remainingMs / 1000));
    const key = `timer:${txt}`;
    setScreenDiMode('pill');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-pill';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon orange">⏳</div>
          <div class="di-title">Timer</div>
        </div>
        <div class="di-timer" style="color:#ff9f0a">${txt}</div>
      `;
      di.onclick = () => openApp('alarms');
    }
    renderExternalIsland();
    return;
  }

  // 5. YouTube reproduciendo en segundo plano
  if (state.youtubePlaying) {
    const key = `yt:${state.youtubePlaying.videoId}`;
    setScreenDiMode('pill');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-pill';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon red">▶</div>
          <div class="di-title">${esc(state.youtubePlaying.title)}</div>
        </div>
        <div class="di-timer" style="color:#ff453a">YT</div>
      `;
      di.onclick = () => openApp('youtube');
    }
    renderExternalIsland();
    return;
  }

  // 6. Radio FM sonando
  if (state.radio.playing && state.radio.station) {
    const key = `radio:${state.radio.station.id}:${state.radio.station.name}`;
    setScreenDiMode('pill');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-pill';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon red">🎵</div>
          <div class="di-title">${esc(state.radio.station.name)}</div>
        </div>
        <div class="di-timer" style="color:#ff375f">FM</div>
      `;
      di.onclick = () => openApp('radio');
    }
    renderExternalIsland();
    return;
  }

  // 7. Cronómetro activo
  if (state.stopwatch.running) {
    const txt = formatStopwatch(state.stopwatch.elapsedMs);
    const key = `sw:${txt}`;
    setScreenDiMode('pill');
    if (key !== lastDiKey) {
      lastDiKey = key;
      di.className = 'dynamic-island di-pill';
      content.innerHTML = `
        <div class="di-left">
          <div class="di-dot-icon orange">⏱</div>
          <div class="di-title">Crono</div>
        </div>
        <div class="di-timer" style="color:#ff9f0a">${txt}</div>
      `;
      di.onclick = () => openApp('weather');
    }
    renderExternalIsland();
    return;
  }

  // 8. Reposo
  setScreenDiMode('idle');
  if (lastDiKey !== 'idle') {
    lastDiKey = 'idle';
    di.className = 'dynamic-island di-idle';
    di.onclick = null;
    content.innerHTML = '';
  }
  renderExternalIsland();
}

function renderExternalIsland(smsPreview = null) {
  const ext = $('externalIsland');
  if (state.open) {
    ext.classList.add('hidden');
    return;
  }
  const key = state.telemetry.keyHint || 'M';
  if (state.call) {
    ext.classList.remove('hidden');
    $('extIslandIcon').className = 'ext-island-icon';
    $('extIslandIcon').textContent = '📞';
    $('extIslandWave').classList.remove('hidden');
    if (state.call.mode === 'incoming') {
      $('extIslandTitle').textContent = `Llamada de ${state.call.name}`;
      $('extIslandSub').textContent = `${state.call.number} · Pulsa [${key}] para contestar`;
    } else if (state.call.mode === 'active') {
      const secs = (Date.now() - state.call.startedAt) / 1000;
      $('extIslandTitle').textContent = `En llamada · ${state.call.name}`;
      $('extIslandSub').textContent = `${formatDuration(secs)} · Pulsa [${key}] para ver`;
    } else {
      $('extIslandTitle').textContent = `Llamando a ${state.call.name}`;
      $('extIslandSub').textContent = `Esperando respuesta...`;
    }
    return;
  }
  if (smsPreview) {
    ext.classList.remove('hidden');
    $('extIslandIcon').className = 'ext-island-icon sms';
    $('extIslandIcon').textContent = '💬';
    $('extIslandWave').classList.add('hidden');
    $('extIslandTitle').textContent = smsPreview.title;
    $('extIslandSub').textContent = `${smsPreview.body} · [${key}]`;
    clearTimeout(extSmsTimer);
    extSmsTimer = setTimeout(() => {
      if (!state.call) ext.classList.add('hidden');
    }, 4500);
    return;
  }
  ext.classList.add('hidden');
}

// ---- Navegación de Apps ----------------------------------------------------------------------------

function openApp(appName) {
  state.currentApp = appName;
  document.querySelectorAll('.view').forEach((v) => v.classList.remove('active'));
  const target = $(`view-${appName}`);
  if (target) target.classList.add('active');

  if (appName === 'phone') renderPhoneApp();
  if (appName === 'contacts') {
    showContactsPane('contactsListPane');
    renderContacts();
  }
  if (appName === 'messages') {
    showMessagesPane('msgThreadsPane');
    renderThreads();
  }
  if (appName === 'notes') {
    showNotesPane('notesListPane');
    renderNotes();
  }
  if (appName === 'weather') renderTelemetry();
  if (appName === 'youtube') renderYoutube();
  if (appName === 'ads') { showAdsPane('adsListPane'); renderAds(); }
  if (appName === 'services') renderServices();
  if (appName === 'maps') renderPlaces();
  if (appName === 'radio') renderRadio();
  if (appName === 'alarms') { renderTimer(); renderAlarms(); }
  if (appName === 'wallet') renderWallet();
  if (appName === 'settings') renderSettings();
}

// ---- Apariencia y Telemetría -----------------------------------------------------------------------

function applyAccountUI() {
  const ip = $('iphone');
  ip.className = `iphone finish-${state.account.finish || 'desert'}${state.account.darkMode ? ' dark-mode' : ''}`;
  const scr = $('screen');
  const diPill = scr.classList.contains('di-state-pill');
  const diWide = scr.classList.contains('di-state-wide');
  scr.className = `screen wp-${state.account.wallpaper || 'titanium-desert'}${diPill ? ' di-state-pill' : ''}${diWide ? ' di-state-wide' : ''}`;
  $('statusSilentDot').classList.toggle('hidden', !state.account.silent);
  $('homePhoneNumber').textContent = state.account.number;
  $('homeOwnerName').textContent = state.account.ownerName;
  $('myCardName').textContent = state.account.ownerName;
  $('myCardNumber').textContent = state.account.number;
  $('myCardAvatar').textContent = initialsOf(state.account.ownerName);
  $('setMyNumber').textContent = state.account.number;
  updateBadges();
}

function renderTelemetry() {
  const t = state.telemetry;
  const hhmm = `${pad(t.hour)}:${pad(t.minute)}`;
  const card = CARDINALS[Math.round(((t.heading % 360) / 45)) % 8];
  const modeStr = t.inVehicle ? `En vehículo · ${t.speedKmh} km/h` : `A pie · ${t.speedKmh} km/h`;

  $('statusTime').textContent = hhmm;
  $('homeClockBig').textContent = hhmm;
  $('homeHeading').textContent = `${card} ${t.heading}°`;
  $('homeSpeed').textContent = modeStr;

  $('wTime').textContent = hhmm;
  $('wStatus').textContent = modeStr;
  $('wCoords').textContent = `${t.x}, ${t.y}, ${t.z}`;
  $('wHeading').textContent = `${t.heading}° (${card})`;
  $('wHealth').textContent = `${t.health}%`;
  if ($('mapsCurrentCoords')) {
    $('mapsCurrentCoords').textContent = `${t.x}, ${t.y}, ${t.z}`;
    $('mapsCurrentDir').textContent = `${card} ${t.heading}°`;
  }
  checkGameAlarms(t.hour, t.minute);
}

function updateBadges() {
  const unreadMsgs = state.messages.filter((m) => m.receiver_number === state.account.number && !m.is_read).length;
  const bMsg = $('badge-messages');
  bMsg.textContent = unreadMsgs > 99 ? '99+' : String(unreadMsgs);
  bMsg.classList.toggle('hidden', unreadMsgs === 0);

  const missedCalls = state.calls.filter((c) => c.callee_number === state.account.number && c.status === 'missed').slice(0, 9).length;
  const bPh = $('badge-phone');
  bPh.textContent = String(missedCalls);
  bPh.classList.toggle('hidden', missedCalls === 0);
}

// ---- APP: TELÉFONO y LLAMADAS ----------------------------------------------------------------------

const KEYPAD_KEYS = [
  ['1', ''], ['2', 'ABC'], ['3', 'DEF'],
  ['4', 'GHI'], ['5', 'JKL'], ['6', 'MNO'],
  ['7', 'PQRS'], ['8', 'TUV'], ['9', 'WXYZ'],
  ['*', ''], ['0', '+'], ['#', ''],
];

function buildKeypad() {
  const grid = $('keypadGrid');
  grid.innerHTML = '';
  for (const [num, abc] of KEYPAD_KEYS) {
    const btn = document.createElement('button');
    btn.className = 'kp-btn';
    btn.innerHTML = `<span class="kp-num">${num}</span><span class="kp-abc">${abc}</span>`;
    btn.onclick = () => {
      playDtmf(num);
      if (state.dial.length < 12) {
        state.dial += num;
        renderDial();
      }
    };
    grid.appendChild(btn);
  }
}

function renderDial() {
  $('dialNumber').textContent = formatDialDisplay(state.dial);
  $('dialAddContact').classList.toggle('hidden', state.dial.length < 4);
}

function setPhoneTab(tab) {
  state.phoneTab = tab;
  const titles = { keypad: 'Teclado', recents: 'Recientes', favorites: 'Favoritos' };
  $('phoneHeaderTitle').textContent = titles[tab] || 'Teléfono';
  document.querySelectorAll('.phone-sub').forEach((s) => s.classList.remove('active'));
  $(`phone-tab-${tab}`).classList.add('active');
  document.querySelectorAll('[data-phone-tab]').forEach((b) => b.classList.toggle('active', b.dataset.phoneTab === tab));
  renderPhoneApp();
}

function renderPhoneApp() {
  renderDial();
  // Recientes
  const rList = $('recentsList');
  if (!state.calls.length) {
    rList.innerHTML = '<div class="empty-state">No hay llamadas recientes.</div>';
  } else {
    rList.innerHTML = state.calls.map((c) => {
      const outgoing = c.caller_number === state.account.number;
      const peer = outgoing ? c.callee_number : c.caller_number;
      const name = contactNameFor(peer);
      const missed = !outgoing && (c.status === 'missed' || c.status === 'declined');
      const icon = outgoing ? '↗' : (missed ? '↙' : '↙');
      const statusLabel = c.status === 'answered'
        ? (outgoing ? `Saliente · ${formatDuration(c.duration)}` : `Entrante · ${formatDuration(c.duration)}`)
        : (c.status === 'missed' ? 'Perdida' : (c.status === 'declined' ? 'Rechazada' : 'Cancelada'));
      const isSaved = state.contacts.some((x) => x.number === peer);
      return `
        <div class="list-row" data-call-num="${esc(peer)}">
          <div class="avatar" style="background:${contactColorFor(peer)}">${esc(initialsOf(name))}</div>
          <div class="row-main">
            <div class="row-title" style="${missed ? 'color:var(--red)' : ''}">${esc(name)}</div>
            <div class="row-sub">${icon} ${esc(statusLabel)}</div>
          </div>
          <div class="row-right" style="display:flex;align-items:center;gap:6px">
            <span>${esc(formatRelTime(c.created_at))}</span>
            ${!isSaved ? `<button class="pill-btn" data-save-num="${esc(peer)}" title="Guardar contacto">＋</button>` : ''}
          </div>
        </div>
      `;
    }).join('');
    rList.querySelectorAll('[data-save-num]').forEach((btn) => {
      btn.onclick = (e) => {
        e.stopPropagation();
        openApp('contacts');
        openContactForm(null, btn.dataset.saveNum);
      };
    });
    rList.querySelectorAll('[data-call-num]').forEach((el) => {
      el.onclick = () => startCall(el.dataset.callNum);
    });
  }

  // Favoritos
  const fList = $('favoritesList');
  const favs = state.contacts.filter((c) => c.favorite);
  if (!favs.length) {
    fList.innerHTML = '<div class="empty-state">Marca contactos con ★ para verlos aquí.</div>';
  } else {
    fList.innerHTML = favs.map((c) => `
      <div class="list-row" data-fav-num="${esc(c.number)}">
        <div class="avatar" style="background:${c.color || '#0A84FF'}">${esc(initialsOf(c.name))}</div>
        <div class="row-main">
          <div class="row-title">${esc(c.name)}</div>
          <div class="row-sub">${esc(c.number)}</div>
        </div>
        <div class="row-right" style="color:var(--green);font-size:16px">📞</div>
      </div>
    `).join('');
    fList.querySelectorAll('[data-fav-num]').forEach((el) => {
      el.onclick = () => startCall(el.dataset.favNum);
    });
  }
}

function startCall(number) {
  const clean = normalizeNumber(number);
  if (!clean) return;
  post('callStart', { number: clean });
}

function acceptCall() {
  if (!state.call) return;
  post('callAccept', { callId: state.call.callId });
}

function declineCall() {
  if (!state.call) return;
  post('callDecline', { callId: state.call.callId });
}

function hangupCall() {
  if (!state.call) return;
  post('callHangup', { callId: state.call.callId });
}

function renderCallOverlay() {
  const ov = $('callOverlay');
  if (!state.call || state.call.minimized) {
    ov.classList.add('hidden');
    return;
  }
  ov.classList.remove('hidden');
  $('callAvatar').textContent = initialsOf(state.call.name);
  $('callAvatar').style.background = contactColorFor(state.call.number);
  $('callName').textContent = state.call.name;

  if (state.call.mode === 'incoming') {
    $('callStatusText').textContent = `Llamada entrante · ${state.call.number}`;
    $('callControlsIncoming').classList.remove('hidden');
    $('callControlsActive').classList.add('hidden');
  } else if (state.call.mode === 'outgoing') {
    $('callStatusText').textContent = `Llamando a ${state.call.number}...`;
    $('callControlsIncoming').classList.add('hidden');
    $('callControlsActive').classList.remove('hidden');
  } else {
    const secs = (Date.now() - state.call.startedAt) / 1000;
    $('callStatusText').textContent = formatDuration(secs);
    $('callControlsIncoming').classList.add('hidden');
    $('callControlsActive').classList.remove('hidden');
  }
  $('btnCallMute').classList.toggle('active', !!state.call.muted);
  $('btnCallSpeaker').classList.toggle('active', !!state.call.speaker);
}

// ---- APP: CONTACTOS --------------------------------------------------------------------------------

function showContactsPane(id) {
  ['contactsListPane', 'contactDetailPane', 'contactFormPane'].forEach((p) => {
    $(p).classList.toggle('active', p === id);
  });
}

function renderContacts() {
  const q = ($('contactSearch').value || '').trim().toLowerCase();
  const list = $('contactsList');
  const filtered = state.contacts.filter((c) => !q || c.name.toLowerCase().includes(q) || c.number.toLowerCase().includes(q));
  if (!filtered.length) {
    list.innerHTML = `<div class="empty-state">${q ? 'Sin resultados.' : 'Aún no tienes contactos. Pulsa ＋ para añadir uno.'}</div>`;
    return;
  }
  list.innerHTML = filtered.map((c) => `
    <div class="list-row" data-cid="${c.id}">
      <div class="avatar" style="background:${c.color || '#0A84FF'}">${esc(initialsOf(c.name))}</div>
      <div class="row-main">
        <div class="row-title">${esc(c.name)} ${c.favorite ? '<span style="color:#ffd60a">★</span>' : ''}</div>
        <div class="row-sub">${esc(c.number)}</div>
      </div>
    </div>
  `).join('');
  list.querySelectorAll('[data-cid]').forEach((el) => {
    el.onclick = () => openContactDetail(Number(el.dataset.cid));
  });
}

function openContactDetail(id) {
  const c = state.contacts.find((x) => x.id === id);
  if (!c) return;
  state.selectedContactId = id;
  $('cdAvatar').textContent = initialsOf(c.name);
  $('cdAvatar').style.background = c.color || '#0A84FF';
  $('cdName').textContent = c.name;
  $('cdNumber').textContent = c.number;
  $('cdNotes').textContent = c.notes || 'Sin notas';
  $('cdFavBtn').innerHTML = `<span>${c.favorite ? '★' : '☆'}</span>${c.favorite ? 'Favorito' : 'Añadir fav'}`;
  showContactsPane('contactDetailPane');
}

function openContactForm(contact = null, presetNumber = '') {
  $('contactFormTitle').textContent = contact ? 'Editar contacto' : 'Nuevo contacto';
  $('cfId').value = contact ? String(contact.id) : '';
  $('cfName').value = contact ? contact.name : '';
  $('cfNumber').value = contact ? contact.number : presetNumber;
  $('cfNotes').value = contact ? (contact.notes || '') : '';
  $('cfFavorite').checked = contact ? !!contact.favorite : false;
  showContactsPane('contactFormPane');
}

// ---- APP: MENSAJES ---------------------------------------------------------------------------------

function showMessagesPane(id) {
  ['msgThreadsPane', 'msgChatPane'].forEach((p) => $(p).classList.toggle('active', p === id));
}

function renderThreads() {
  const map = new Map();
  for (const m of state.messages) {
    const peer = m.sender_number === state.account.number ? m.receiver_number : m.sender_number;
    const prev = map.get(peer) || { peer, last: m, unread: 0 };
    if (m.created_at >= prev.last.created_at) prev.last = m;
    if (m.receiver_number === state.account.number && !m.is_read) prev.unread += 1;
    map.set(peer, prev);
  }
  const threads = [...map.values()].sort((a, b) => b.last.created_at - a.last.created_at);
  const list = $('threadsList');
  if (!threads.length) {
    list.innerHTML = '<div class="empty-state">No hay conversaciones. Pulsa ✎ para enviar un mensaje.</div>';
    return;
  }
  list.innerHTML = threads.map((t) => {
    const name = contactNameFor(t.peer);
    return `
      <div class="list-row" data-peer="${esc(t.peer)}">
        <div class="avatar" style="background:${contactColorFor(t.peer)}">${esc(initialsOf(name))}</div>
        <div class="row-main">
          <div class="row-title">${esc(name)}</div>
          <div class="row-sub">${esc(t.last.body)}</div>
        </div>
        <div class="row-right">
          <div>${esc(formatRelTime(t.last.created_at))}</div>
          ${t.unread ? `<span style="display:inline-block;margin-top:3px;width:9px;height:9px;border-radius:50%;background:var(--blue)"></span>` : ''}
        </div>
      </div>
    `;
  }).join('');
  list.querySelectorAll('[data-peer]').forEach((el) => {
    el.onclick = () => openChat(el.dataset.peer);
  });
}

function openChat(rawPeerNumber) {
  const peerNumber = normalizeNumber(rawPeerNumber);
  if (!peerNumber) return;
  state.activeChatPeer = peerNumber;
  $('chatPeerName').textContent = contactNameFor(peerNumber);
  $('chatPeerNumber').textContent = peerNumber;
  // Marcar leídos localmente y en servidor
  let changed = false;
  for (const m of state.messages) {
    if (m.sender_number === peerNumber && m.receiver_number === state.account.number && !m.is_read) {
      m.is_read = true;
      changed = true;
    }
  }
  if (changed) {
    post('messagesMarkRead', { peer: peerNumber });
    updateBadges();
  }
  showMessagesPane('msgChatPane');
  renderChatMessages();
}

function renderChatMessages() {
  const peer = state.activeChatPeer;
  if (!peer) return;
  const msgs = state.messages.filter((m) =>
    (m.sender_number === state.account.number && m.receiver_number === peer) ||
    (m.sender_number === peer && m.receiver_number === state.account.number)
  );
  const box = $('chatMessages');
  if (!msgs.length) {
    box.innerHTML = '<div class="empty-state">Empieza la conversación con ' + esc(contactNameFor(peer)) + '.</div>';
    return;
  }
  box.innerHTML = msgs.map((m) => {
    const me = m.sender_number === state.account.number;
    const gpsMatch = m.body.match(/^\[GPS:(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)\]\s*(.*)$/);
    const ytId = extractYoutubeId(m.body);
    let inner = esc(m.body);
    if (gpsMatch) {
      inner = `<div>${esc(gpsMatch[3] || 'Ubicación compartida')}</div>
        <div class="gps-card" data-gps-x="${gpsMatch[1]}" data-gps-y="${gpsMatch[2]}">
          <span>📍 ${gpsMatch[1]}, ${gpsMatch[2]}</span><span>Marcar ›</span>
        </div>`;
    } else if (ytId) {
      inner = `<div>${esc(m.body)}</div>
        <div class="gps-card" data-open-yt="${esc(ytId)}">
          <span>▶ Video de YouTube</span><span>Ver ›</span>
        </div>`;
    }
    return `<div class="bubble ${me ? 'me' : 'them'}">${inner}<div class="bubble-time">${esc(formatRelTime(m.created_at))}</div></div>`;
  }).join('');
  box.querySelectorAll('[data-gps-x]').forEach((el) => {
    el.onclick = () => post('setWaypoint', { x: Number(el.dataset.gpsX), y: Number(el.dataset.gpsY) });
  });
  box.querySelectorAll('[data-open-yt]').forEach((el) => {
    el.onclick = () => {
      openApp('youtube');
      playYoutubeVideo(el.dataset.openYt, 'Video compartido');
    };
  });
  box.scrollTop = box.scrollHeight;
}

// ---- APP: NOTAS ------------------------------------------------------------------------------------

function showNotesPane(id) {
  ['notesListPane', 'noteEditorPane'].forEach((p) => $(p).classList.toggle('active', p === id));
}

function renderNotes() {
  const list = $('notesList');
  if (!state.notes.length) {
    list.innerHTML = '<div class="empty-state">No tienes notas guardadas. Pulsa ＋ para crear una.</div>';
    return;
  }
  list.innerHTML = state.notes.map((n) => `
    <div class="list-row" data-nid="${n.id}">
      <div class="row-main">
        <div class="row-title">${esc(n.title)}</div>
        <div class="row-sub">${esc(n.content || 'Sin contenido')}</div>
      </div>
      <div class="row-right">${esc(formatRelTime(n.updated_at))}</div>
    </div>
  `).join('');
  list.querySelectorAll('[data-nid]').forEach((el) => {
    el.onclick = () => {
      const note = state.notes.find((x) => x.id === Number(el.dataset.nid));
      if (!note) return;
      $('noteId').value = String(note.id);
      $('noteTitle').value = note.title;
      $('noteContent').value = note.content;
      $('btnNoteDelete').classList.remove('hidden');
      showNotesPane('noteEditorPane');
    };
  });
}

// ---- APP: CALCULADORA ------------------------------------------------------------------------------

const calc = { cur: '0', prev: null, op: null, fresh: true };

function buildCalculator() {
  const keys = [
    ['AC', 'fn'], ['±', 'fn'], ['%', 'fn'], ['÷', 'op'],
    ['7', ''], ['8', ''], ['9', ''], ['×', 'op'],
    ['4', ''], ['5', ''], ['6', ''], ['−', 'op'],
    ['1', ''], ['2', ''], ['3', ''], ['+', 'op'],
    ['0', 'zero'], ['.', ''], ['=', 'op'],
  ];
  const grid = $('calcGrid');
  grid.innerHTML = '';
  for (const [lbl, cls] of keys) {
    const b = document.createElement('button');
    b.className = `c-btn ${cls}`;
    b.textContent = lbl;
    b.onclick = () => calcPress(lbl);
    grid.appendChild(b);
  }
}

function calcPress(k) {
  if (k === 'AC') {
    calc.cur = '0'; calc.prev = null; calc.op = null; calc.fresh = true;
  } else if (k === '±') {
    calc.cur = String(-parseFloat(calc.cur || '0'));
  } else if (k === '%') {
    calc.cur = String(parseFloat(calc.cur || '0') / 100);
  } else if (['+', '−', '×', '÷'].includes(k)) {
    if (calc.op && !calc.fresh) calcEval();
    calc.prev = parseFloat(calc.cur);
    calc.op = k;
    calc.fresh = true;
  } else if (k === '=') {
    calcEval();
    calc.op = null;
  } else if (k === '.') {
    if (calc.fresh) { calc.cur = '0.'; calc.fresh = false; }
    else if (!calc.cur.includes('.')) calc.cur += '.';
  } else {
    if (calc.fresh || calc.cur === '0') { calc.cur = k; calc.fresh = false; }
    else if (calc.cur.length < 11) calc.cur += k;
  }
  $('calcExpr').textContent = calc.op ? `${calc.prev} ${calc.op}` : '';
  $('calcVal').textContent = calc.cur;
}

function calcEval() {
  if (calc.prev === null || !calc.op) return;
  const a = calc.prev;
  const b = parseFloat(calc.cur);
  let r = b;
  if (calc.op === '+') r = a + b;
  else if (calc.op === '−') r = a - b;
  else if (calc.op === '×') r = a * b;
  else if (calc.op === '÷') r = b === 0 ? 'Error' : a / b;
  calc.cur = typeof r === 'number' ? String(Number(r.toFixed(6))) : r;
  calc.prev = typeof r === 'number' ? r : null;
  calc.fresh = true;
}

// ---- CRONÓMETRO (integrado con Isla Dinámica) ------------------------------------------------------

function formatStopwatch(ms) {
  const tenths = Math.floor(ms / 100) % 10;
  const totalSec = Math.floor(ms / 1000);
  const m = Math.floor(totalSec / 60);
  const s = totalSec % 60;
  return `${pad(m)}:${pad(s)}.${tenths}`;
}

function renderStopwatch() {
  $('swDisplay').textContent = formatStopwatch(state.stopwatch.elapsedMs);
  $('btnSwToggle').textContent = state.stopwatch.running ? 'Pausar' : 'Iniciar';
}

// ---- APP: YOUTUBE ----------------------------------------------------------------------------------

const YT_FEATURED = [
  { videoId: 'QdBZY2fkU-0', title: 'Grand Theft Auto VI — Trailer 1', channel: 'Rockstar Games' },
  { videoId: 'VQRLujxTm3c', title: 'Grand Theft Auto VI — Trailer 2', channel: 'Rockstar Games' },
  { videoId: 'jfKfPfyJRdk', title: 'lofi hip hop radio — beats to relax/study to', channel: 'Lofi Girl' },
  { videoId: '4xDzrJKXOOY', title: 'synthwave radio — beats to chill/game to', channel: 'Lofi Girl' },
  { videoId: 'MV_3Dpw-BRY', title: 'Kavinsky — Nightcall (Drive OST)', channel: 'Vice Radio' },
];

function extractYoutubeId(input) {
  const s = String(input || '').trim();
  if (/^[A-Za-z0-9_-]{11}$/.test(s)) return s;
  const patterns = [
    /(?:youtube\.com\/watch\?(?:.*&)?v=)([A-Za-z0-9_-]{11})/,
    /(?:youtu\.be\/)([A-Za-z0-9_-]{11})/,
    /(?:youtube\.com\/shorts\/)([A-Za-z0-9_-]{11})/,
    /(?:youtube\.com\/embed\/)([A-Za-z0-9_-]{11})/,
    /(?:youtube\.com\/live\/)([A-Za-z0-9_-]{11})/,
  ];
  for (const re of patterns) {
    const m = s.match(re);
    if (m) return m[1];
  }
  return '';
}

function playYoutubeVideo(videoId, title) {
  if (!videoId) {
    showIslandToast('Enlace no válido', 'Pega una URL o ID de YouTube', 'error');
    return;
  }
  const saved = state.youtubeSaved.find((v) => v.video_id === videoId);
  const feat = YT_FEATURED.find((v) => v.videoId === videoId);
  const label = title || (saved && saved.title) || (feat && feat.title) || `Video ${videoId}`;
  state.youtubePlaying = { videoId, title: label };
  $('ytIframe').src = `https://www.youtube.com/embed/${encodeURIComponent(videoId)}?autoplay=1&rel=0&playsinline=1`;
  $('ytNowTitle').textContent = label;
  $('ytPlayerWrap').classList.remove('hidden');
  $('btnYtStopTop').classList.remove('hidden');
  renderDynamicIsland();
}

function stopYoutubeVideo() {
  state.youtubePlaying = null;
  $('ytIframe').src = '';
  $('ytPlayerWrap').classList.add('hidden');
  $('btnYtStopTop').classList.add('hidden');
  renderDynamicIsland();
}

function renderYoutube() {
  $('ytSavedCount').textContent = String(state.youtubeSaved.length);
  document.querySelectorAll('[data-yt-tab]').forEach((b) => {
    b.classList.toggle('active', b.dataset.ytTab === state.youtubeTab);
  });
  const list = $('ytList');
  if (state.youtubeTab === 'explore') {
    list.innerHTML = YT_FEATURED.map((v) => `
      <div class="yt-card" data-yt-play="${esc(v.videoId)}" data-yt-title="${esc(v.title)}">
        <img class="yt-thumb" src="https://i.ytimg.com/vi/${esc(v.videoId)}/mqdefault.jpg" alt="" />
        <div class="yt-card-info">
          <div class="yt-card-title">${esc(v.title)}</div>
          <div class="yt-card-sub">${esc(v.channel)}</div>
        </div>
      </div>
    `).join('');
  } else {
    if (!state.youtubeSaved.length) {
      list.innerHTML = '<div class="empty-state">No tienes videos guardados. Reproduce uno y pulsa ★ Guardar.</div>';
      return;
    }
    list.innerHTML = state.youtubeSaved.map((v) => `
      <div class="yt-card" data-yt-play="${esc(v.video_id)}" data-yt-title="${esc(v.title)}">
        <img class="yt-thumb" src="https://i.ytimg.com/vi/${esc(v.video_id)}/mqdefault.jpg" alt="" />
        <div class="yt-card-info">
          <div class="yt-card-title">${esc(v.title)}</div>
          <div class="yt-card-sub">youtube.com/watch?v=${esc(v.video_id)}</div>
        </div>
        <button class="yt-del" data-yt-del="${v.id}" title="Eliminar">✕</button>
      </div>
    `).join('');
    list.querySelectorAll('[data-yt-del]').forEach((btn) => {
      btn.onclick = (e) => {
        e.stopPropagation();
        post('youtubeDelete', { id: Number(btn.dataset.ytDel) });
      };
    });
  }
  list.querySelectorAll('[data-yt-play]').forEach((card) => {
    card.onclick = () => playYoutubeVideo(card.dataset.ytPlay, card.dataset.ytTitle);
  });
}

// ---- APP: ANUNCIOS / MERCADO -----------------------------------------------------------------------

function showAdsPane(id) {
  ['adsListPane', 'adFormPane'].forEach((p) => $(p).classList.toggle('active', p === id));
}

function renderAds() {
  document.querySelectorAll('[data-ad-cat]').forEach((b) => {
    b.classList.toggle('active', b.dataset.adCat === state.adFilter);
  });
  const list = $('adsList');
  const items = state.ads.filter((a) => state.adFilter === 'Todos' || a.category === state.adFilter);
  if (!items.length) {
    list.innerHTML = '<div class="empty-state">No hay anuncios en esta categoría. Pulsa ＋ para publicar uno.</div>';
    return;
  }
  list.innerHTML = items.map((a) => {
    const mine = a.owner_number === state.account.number;
    const priceTxt = a.price > 0 ? `$${Number(a.price).toLocaleString('es-ES')}` : 'A convenir';
    return `
      <div class="ad-card">
        <div class="ad-head">
          <span class="ad-cat">${esc(a.category)}</span>
          <span class="ad-price">${esc(priceTxt)}</span>
        </div>
        <div class="ad-title">${esc(a.title)}</div>
        <div class="ad-desc">${esc(a.description)}</div>
        <div class="ad-foot">
          <span class="ad-author">${esc(a.author_name)} · ${esc(formatRelTime(a.created_at))}</span>
          <div class="ad-btns">
            ${mine
              ? `<button class="pill-btn yt-stop" data-ad-del="${a.id}">Eliminar</button>`
              : `<button class="pill-btn" data-ad-msg="${esc(a.owner_number)}">💬</button>
                 <button class="pill-btn primary" data-ad-call="${esc(a.owner_number)}">📞 Llamar</button>`}
          </div>
        </div>
      </div>
    `;
  }).join('');
  list.querySelectorAll('[data-ad-del]').forEach((b) => {
    b.onclick = () => post('adDelete', { id: Number(b.dataset.adDel) });
  });
  list.querySelectorAll('[data-ad-call]').forEach((b) => {
    b.onclick = () => startCall(b.dataset.adCall);
  });
  list.querySelectorAll('[data-ad-msg]').forEach((b) => {
    b.onclick = () => { openApp('messages'); openChat(b.dataset.adMsg); };
  });
}

// ---- APP: SERVICIOS / EMERGENCIAS ------------------------------------------------------------------

const SVC_LABELS = { police: '🚓 Policía 911', ems: '🚑 EMS', mechanic: '🔧 Mecánico', taxi: '🚕 Taxi', staff: '🛡️ Staff' };

function renderServices() {
  const openCount = state.alerts.filter((a) => a.status === 'open').length;
  $('svcAlertCount').textContent = String(openCount);
  document.querySelectorAll('[data-svc-tab]').forEach((b) => {
    b.classList.toggle('active', b.dataset.svcTab === state.serviceTab);
  });
  $('svc-tab-request').classList.toggle('active', state.serviceTab === 'request');
  $('svc-tab-dispatch').classList.toggle('active', state.serviceTab === 'dispatch');
  document.querySelectorAll('[data-svc]').forEach((b) => {
    b.classList.toggle('active', b.dataset.svc === state.selectedService);
  });

  const list = $('svcAlertsList');
  if (!state.alerts.length) {
    list.innerHTML = '<div class="empty-state">No hay alertas registradas.</div>';
    return;
  }
  list.innerHTML = state.alerts.map((a) => `
    <div class="ad-card" style="${a.status === 'done' ? 'opacity:0.55' : ''}">
      <div class="ad-head">
        <span class="ad-cat" style="color:var(--red)">${esc(SVC_LABELS[a.service] || a.service)}</span>
        <span class="ad-author">${a.status === 'done' ? '✓ Atendida' : esc(formatRelTime(a.created_at))}</span>
      </div>
      <div class="ad-title">${esc(a.caller_name)} (${esc(a.caller_number)})</div>
      <div class="ad-desc">${esc(a.message)}</div>
      <div class="ad-foot">
        <span class="ad-author">📍 ${Number(a.x).toFixed(0)}, ${Number(a.y).toFixed(0)}</span>
        <div class="ad-btns">
          <button class="pill-btn" data-svc-gps="${a.x},${a.y}">📍 GPS</button>
          <button class="pill-btn" data-svc-call="${esc(a.caller_number)}">📞</button>
          ${state.canDispatch && a.status === 'open' ? `<button class="pill-btn primary" data-svc-done="${a.id}">✓</button>` : ''}
        </div>
      </div>
    </div>
  `).join('');
  list.querySelectorAll('[data-svc-gps]').forEach((b) => {
    b.onclick = () => {
      const [x, y] = b.dataset.svcGps.split(',').map(Number);
      post('setWaypoint', { x, y });
    };
  });
  list.querySelectorAll('[data-svc-call]').forEach((b) => {
    b.onclick = () => startCall(b.dataset.svcCall);
  });
  list.querySelectorAll('[data-svc-done]').forEach((b) => {
    b.onclick = () => post('serviceResolve', { id: Number(b.dataset.svcDone) });
  });
}

// ---- APP: MAPAS / GPS ------------------------------------------------------------------------------

function renderPlaces() {
  const list = $('placesList');
  if (!state.places.length) {
    list.innerHTML = '<div class="empty-state">No tienes lugares guardados. Pulsa ＋ para guardar tu posición actual.</div>';
    return;
  }
  const icons = { Casa: '🏠', Trabajo: '💼', Taller: '🔧', Punto: '📍', Otro: '⭐' };
  list.innerHTML = state.places.map((p) => {
    const dist = Math.round(Math.hypot((p.x || 0) - (state.telemetry.x || 0), (p.y || 0) - (state.telemetry.y || 0)));
    return `
      <div class="list-row" data-place-gps="${p.x},${p.y}">
        <div class="avatar" style="background:var(--green)">${icons[p.category] || '📍'}</div>
        <div class="row-main">
          <div class="row-title">${esc(p.name)}</div>
          <div class="row-sub">${esc(p.category)} · ${dist} m · (${Number(p.x).toFixed(0)}, ${Number(p.y).toFixed(0)})</div>
        </div>
        <button class="yt-del" data-place-del="${p.id}" title="Eliminar">✕</button>
      </div>
    `;
  }).join('');
  list.querySelectorAll('[data-place-del]').forEach((b) => {
    b.onclick = (e) => { e.stopPropagation(); post('placeDelete', { id: Number(b.dataset.placeDel) }); };
  });
  list.querySelectorAll('[data-place-gps]').forEach((row) => {
    row.onclick = () => {
      const [x, y] = row.dataset.placeGps.split(',').map(Number);
      post('setWaypoint', { x, y });
    };
  });
}

// ---- APP: RADIO FM ---------------------------------------------------------------------------------

const RADIO_STATIONS = [
  { id: 'groove', name: 'Groove Salad', genre: 'Ambient / Chillout', url: 'https://ice1.somafm.com/groovesalad-128-mp3' },
  { id: 'vapor', name: 'Vaporwaves', genre: 'Synthwave / Vice Vibes', url: 'https://ice1.somafm.com/vaporwaves-128-mp3' },
  { id: 'defcon', name: 'DEF CON Radio', genre: 'Electronic / Techno', url: 'https://ice1.somafm.com/defcon-128-mp3' },
  { id: 'indie', name: 'Indie Pop Rocks!', genre: 'Indie / Alternative', url: 'https://ice1.somafm.com/indiepop-128-mp3' },
  { id: 'lush', name: 'Lush FM', genre: 'Dream Pop / Vocals', url: 'https://ice1.somafm.com/lush-128-mp3' },
  { id: 'metal', name: 'Metal Detector', genre: 'Rock / Metal', url: 'https://ice1.somafm.com/metal-128-mp3' },
];

function playRadioStation(station) {
  const audio = $('radioAudio');
  if (!station || !station.url) return;
  if (state.youtubePlaying) stopYoutubeVideo();
  state.radio.station = station;
  state.radio.playing = true;
  audio.src = station.url;
  audio.volume = state.account.silent ? 0 : state.radio.volume;
  audio.play().catch(() => {
    showIslandToast('Error de emisora', 'No se pudo cargar el stream', 'error');
  });
  renderRadio();
  renderDynamicIsland();
}

function stopRadio() {
  const audio = $('radioAudio');
  audio.pause();
  audio.src = '';
  state.radio.playing = false;
  renderRadio();
  renderDynamicIsland();
}

function renderRadio() {
  const playing = state.radio.playing && state.radio.station;
  $('radioDisc').classList.toggle('spinning', !!playing);
  $('radioNowName').textContent = playing ? state.radio.station.name : 'Radio apagada';
  $('radioNowGenre').textContent = playing ? state.radio.station.genre : 'Elige una emisora';
  $('btnRadioToggle').textContent = playing ? 'Pausar' : 'Reproducir';
  $('btnRadioStopTop').classList.toggle('hidden', !playing);
  $('radioVolume').value = String(Math.round(state.radio.volume * 100));
  $('radioVolPct').textContent = `${Math.round(state.radio.volume * 100)}%`;

  const list = $('radioList');
  list.innerHTML = RADIO_STATIONS.map((s) => {
    const active = playing && state.radio.station.id === s.id;
    return `
      <div class="list-row" data-radio-id="${s.id}" style="${active ? 'border-color:#ff375f' : ''}">
        <div class="avatar" style="background:${active ? '#ff375f' : '#3a3a44'}">${active ? '♫' : '📻'}</div>
        <div class="row-main">
          <div class="row-title">${esc(s.name)}</div>
          <div class="row-sub">${esc(s.genre)}</div>
        </div>
        <div class="row-right">${active ? 'EN VIVO' : '▶'}</div>
      </div>
    `;
  }).join('');
  list.querySelectorAll('[data-radio-id]').forEach((el) => {
    el.onclick = () => {
      const st = RADIO_STATIONS.find((x) => x.id === el.dataset.radioId);
      if (st) playRadioStation(st);
    };
  });
}

// ---- APP: ALARMAS Y TEMPORIZADOR -------------------------------------------------------------------

function loadAlarms() {
  try {
    const raw = localStorage.getItem('vimp_phone_alarms');
    if (raw) state.alarms = JSON.parse(raw) || [];
  } catch {}
}
function saveAlarms() {
  try { localStorage.setItem('vimp_phone_alarms', JSON.stringify(state.alarms)); } catch {}
}

function triggerAlarmSound(title, sub) {
  if (!state.account.silent) {
    for (let i = 0; i < 3; i++) {
      playTone(880, 160, 0.08, 'triangle', i * 320);
      playTone(1175, 160, 0.08, 'triangle', i * 320 + 140);
    }
  }
  showIslandToast(title, sub, 'info');
  if (!state.open) renderExternalIsland({ title, body: sub });
}

function checkGameAlarms(hour, minute) {
  const key = `${pad(hour)}:${pad(minute)}`;
  if (key === state.lastAlarmKey) return;
  state.lastAlarmKey = key;
  for (const a of state.alarms) {
    if (a.enabled && a.hour === hour && a.minute === minute) {
      triggerAlarmSound(`⏰ Alarma ${key}`, a.label || 'Hora del juego');
    }
  }
}

function renderTimer() {
  $('timerDisplay').textContent = formatDuration(Math.ceil(state.timer.remainingMs / 1000));
  $('btnTimerToggle').textContent = state.timer.running ? 'Pausar' : 'Iniciar';
}

function renderAlarms() {
  const list = $('alarmsList');
  if (!state.alarms.length) {
    list.innerHTML = '<div class="empty-state">No hay alarmas programadas.</div>';
    return;
  }
  list.innerHTML = state.alarms.map((a, idx) => `
    <div class="list-row">
      <div class="row-main">
        <div class="row-title" style="font-size:18px">${pad(a.hour)}:${pad(a.minute)}</div>
        <div class="row-sub">${esc(a.label || 'Alarma')}</div>
      </div>
      <input type="checkbox" data-alarm-toggle="${idx}" ${a.enabled ? 'checked' : ''} style="width:18px;height:18px;accent-color:var(--green)" />
      <button class="yt-del" data-alarm-del="${idx}">✕</button>
    </div>
  `).join('');
  list.querySelectorAll('[data-alarm-toggle]').forEach((cb) => {
    cb.onchange = () => {
      state.alarms[Number(cb.dataset.alarmToggle)].enabled = cb.checked;
      saveAlarms();
    };
  });
  list.querySelectorAll('[data-alarm-del]').forEach((btn) => {
    btn.onclick = () => {
      state.alarms.splice(Number(btn.dataset.alarmDel), 1);
      saveAlarms();
      renderAlarms();
    };
  });
}

// ---- APP: CARTERA / APPLE PAY ----------------------------------------------------------------------

function renderWallet() {
  $('walletBalance').textContent = `$${Number(state.wallet.balance || 0).toLocaleString('es-ES')}`;
  $('walletOwner').textContent = state.account.ownerName;
  $('walletNumber').textContent = state.account.number;
  const list = $('walletTxList');
  const txs = state.wallet.transactions || [];
  if (!txs.length) {
    list.innerHTML = '<div class="empty-state">Aún no hay movimientos en tu cuenta.</div>';
    return;
  }
  list.innerHTML = txs.map((tx) => {
    const incoming = tx.to_number === state.account.number;
    const peer = incoming ? tx.from_number : tx.to_number;
    const label = peer === 'SYSTEM' ? 'Sistema' : contactNameFor(peer);
    return `
      <div class="list-row">
        <div class="avatar" style="background:${incoming ? 'var(--green)' : 'var(--blue)'}">${incoming ? '↙' : '↗'}</div>
        <div class="row-main">
          <div class="row-title">${esc(label)}</div>
          <div class="row-sub">${esc(tx.note || (incoming ? 'Transferencia recibida' : 'Transferencia enviada'))} · ${esc(formatRelTime(tx.created_at))}</div>
        </div>
        <div class="row-right" style="font-size:13px;font-weight:700;color:${incoming ? 'var(--green)' : 'var(--text)'}">
          ${incoming ? '+' : '-'}$${Number(tx.amount).toLocaleString('es-ES')}
        </div>
      </div>
    `;
  }).join('');
}

// ---- APP: AJUSTES ----------------------------------------------------------------------------------

function renderSettings() {
  $('setMyNumber').textContent = state.account.number;
  $('setSilent').checked = !!state.account.silent;
  $('setDarkMode').checked = !!state.account.darkMode;
  $('setRingtone').value = state.account.ringtone || 'reflection';
  document.querySelectorAll('#finishSwatches .swatch').forEach((s) => {
    s.classList.toggle('active', s.dataset.finish === state.account.finish);
  });
  document.querySelectorAll('#wallpaperGrid .wp-thumb').forEach((w) => {
    w.classList.toggle('active', w.dataset.wp === state.account.wallpaper);
  });
}

function saveSettings(partial) {
  Object.assign(state.account, partial);
  applyAccountUI();
  renderSettings();
  post('settingsSave', partial);
}

// ---- Eventos UI ------------------------------------------------------------------------------------

function bindEvents() {
  document.querySelectorAll('[data-open]').forEach((el) => {
    el.onclick = () => openApp(el.dataset.open);
  });
  document.querySelectorAll('[data-phone-tab]').forEach((el) => {
    el.onclick = () => setPhoneTab(el.dataset.phoneTab);
  });

  $('homeBar').onclick = () => {
    if (state.call && !state.call.minimized) {
      state.call.minimized = true;
      renderCallOverlay();
      renderDynamicIsland();
      return;
    }
    openApp('home');
  };

  $('hwPowerBtn').onclick = () => post('close');
  $('hwActionBtn').onclick = () => {
    const nextSilent = !state.account.silent;
    saveSettings({ silent: nextSilent });
    showIslandToast(nextSilent ? 'Modo silencio activado' : 'Sonido activado', '', nextSilent ? 'error' : 'success');
  };

  const copyMyNum = () => {
    const num = state.account.number;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(num).catch(() => {});
    }
    showIslandToast('Número copiado', num, 'success');
  };
  $('widgetMyNumber').onclick = copyMyNum;
  $('btnCopyMyNumber').onclick = copyMyNum;
  $('widgetWorld').onclick = () => openApp('weather');

  // Teléfono
  $('btnDialBack').onclick = () => { state.dial = state.dial.slice(0, -1); renderDial(); };
  $('btnDialCall').onclick = () => { if (state.dial) startCall(state.dial); };
  $('dialAddContact').onclick = () => {
    openApp('contacts');
    openContactForm(null, formatDialDisplay(state.dial));
  };

  // Overlay llamada
  $('btnCallAccept').onclick = acceptCall;
  $('btnCallDecline').onclick = declineCall;
  $('btnCallHangup').onclick = hangupCall;
  $('btnCallMinimize').onclick = () => {
    if (!state.call) return;
    state.call.minimized = true;
    renderCallOverlay();
    renderDynamicIsland();
  };
  $('btnCallMute').onclick = () => {
    if (!state.call) return;
    state.call.muted = !state.call.muted;
    post('callMute', { muted: state.call.muted });
    renderCallOverlay();
  };
  $('btnCallSpeaker').onclick = () => {
    if (!state.call) return;
    state.call.speaker = !state.call.speaker;
    post('callSpeaker', { speaker: state.call.speaker });
    renderCallOverlay();
  };

  // Contactos
  $('contactSearch').oninput = renderContacts;
  $('btnNewContact').onclick = () => openContactForm(null, '');
  $('btnContactBack').onclick = () => showContactsPane('contactsListPane');
  $('btnContactFormCancel').onclick = () => showContactsPane('contactsListPane');
  $('btnContactEdit').onclick = () => {
    const c = state.contacts.find((x) => x.id === state.selectedContactId);
    if (c) openContactForm(c);
  };
  $('btnContactFormSave').onclick = () => {
    post('contactSave', {
      id: $('cfId').value ? Number($('cfId').value) : null,
      name: $('cfName').value,
      number: $('cfNumber').value,
      notes: $('cfNotes').value,
      favorite: $('cfFavorite').checked,
    });
    showContactsPane('contactsListPane');
  };
  $('cdCallBtn').onclick = () => {
    const c = state.contacts.find((x) => x.id === state.selectedContactId);
    if (c) startCall(c.number);
  };
  $('cdMsgBtn').onclick = () => {
    const c = state.contacts.find((x) => x.id === state.selectedContactId);
    if (c) { openApp('messages'); openChat(c.number); }
  };
  $('cdFavBtn').onclick = () => {
    if (state.selectedContactId) post('contactToggleFavorite', { id: state.selectedContactId });
  };
  $('cdDeleteBtn').onclick = () => {
    if (state.selectedContactId) {
      post('contactDelete', { id: state.selectedContactId });
      showContactsPane('contactsListPane');
    }
  };

  // Mensajes
  $('btnNewMsg').onclick = () => {
    $('newMsgBar').classList.toggle('hidden');
    if (!$('newMsgBar').classList.contains('hidden')) $('newMsgNumber').focus();
  };
  $('btnOpenNewThread').onclick = () => {
    const num = ($('newMsgNumber').value || '').trim();
    if (!num) return;
    $('newMsgBar').classList.add('hidden');
    $('newMsgNumber').value = '';
    openChat(num);
  };
  $('btnChatBack').onclick = () => { state.activeChatPeer = null; showMessagesPane('msgThreadsPane'); renderThreads(); };
  $('btnChatCall').onclick = () => { if (state.activeChatPeer) startCall(state.activeChatPeer); };
  const sendMsg = () => {
    const body = ($('chatInput').value || '').trim();
    if (!body || !state.activeChatPeer) return;
    $('chatInput').value = '';
    post('messageSend', { to: state.activeChatPeer, body });
  };
  $('btnChatSend').onclick = sendMsg;
  $('chatInput').onkeydown = (e) => { if (e.key === 'Enter') sendMsg(); };
  $('btnSendGps').onclick = () => {
    if (state.activeChatPeer) post('shareLocation', { to: state.activeChatPeer });
  };

  // Notas
  $('btnNewNote').onclick = () => {
    $('noteId').value = '';
    $('noteTitle').value = '';
    $('noteContent').value = '';
    $('btnNoteDelete').classList.add('hidden');
    showNotesPane('noteEditorPane');
  };
  $('btnNoteBack').onclick = () => showNotesPane('notesListPane');
  $('btnNoteSave').onclick = () => {
    post('noteSave', {
      id: $('noteId').value ? Number($('noteId').value) : null,
      title: $('noteTitle').value,
      content: $('noteContent').value,
    });
    showNotesPane('notesListPane');
  };
  $('btnNoteDelete').onclick = () => {
    const id = Number($('noteId').value);
    if (id) post('noteDelete', { id });
    showNotesPane('notesListPane');
  };

  // Cronómetro
  $('btnSwToggle').onclick = () => {
    state.stopwatch.running = !state.stopwatch.running;
    if (state.stopwatch.running) state.stopwatch.lastTick = performance.now();
    renderStopwatch();
    renderDynamicIsland();
  };
  $('btnSwReset').onclick = () => {
    state.stopwatch.running = false;
    state.stopwatch.elapsedMs = 0;
    renderStopwatch();
    renderDynamicIsland();
  };

  // YouTube
  const playFromInput = () => {
    const raw = ($('ytUrlInput').value || '').trim();
    const id = extractYoutubeId(raw);
    if (!id) {
      showIslandToast('Enlace no válido', 'Pega una URL o ID de YouTube', 'error');
      return;
    }
    $('ytUrlInput').value = '';
    playYoutubeVideo(id);
  };
  $('btnYtPlayUrl').onclick = playFromInput;
  $('ytUrlInput').onkeydown = (e) => { if (e.key === 'Enter') playFromInput(); };
  $('btnYtStop').onclick = stopYoutubeVideo;
  $('btnYtStopTop').onclick = stopYoutubeVideo;
  $('btnYtSaveCurrent').onclick = () => {
    if (!state.youtubePlaying) return;
    post('youtubeSave', { videoId: state.youtubePlaying.videoId, title: state.youtubePlaying.title });
  };
  $('btnYtCopyCurrent').onclick = () => {
    if (!state.youtubePlaying) return;
    const url = `https://youtu.be/${state.youtubePlaying.videoId}`;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(url).catch(() => {});
    }
    showIslandToast('Enlace copiado', url, 'success');
  };
  document.querySelectorAll('[data-yt-tab]').forEach((b) => {
    b.onclick = () => {
      state.youtubeTab = b.dataset.ytTab;
      renderYoutube();
    };
  });

  // Anuncios
  $('btnNewAd').onclick = () => {
    $('adTitle').value = '';
    $('adPrice').value = '';
    $('adDesc').value = '';
    showAdsPane('adFormPane');
  };
  $('btnAdCancel').onclick = () => showAdsPane('adsListPane');
  $('btnAdSubmit').onclick = () => {
    post('adCreate', {
      category: $('adCategory').value,
      title: $('adTitle').value,
      price: Number($('adPrice').value) || 0,
      description: $('adDesc').value,
    });
    showAdsPane('adsListPane');
  };
  document.querySelectorAll('[data-ad-cat]').forEach((b) => {
    b.onclick = () => { state.adFilter = b.dataset.adCat; renderAds(); };
  });

  // Servicios
  document.querySelectorAll('[data-svc-tab]').forEach((b) => {
    b.onclick = () => { state.serviceTab = b.dataset.svcTab; renderServices(); };
  });
  document.querySelectorAll('[data-svc]').forEach((b) => {
    b.onclick = () => { state.selectedService = b.dataset.svc; renderServices(); };
  });
  $('btnSendService').onclick = () => {
    post('serviceAlert', { service: state.selectedService, message: $('svcMessage').value });
    $('svcMessage').value = '';
  };

  // Mapas
  $('btnToggleNewPlace').onclick = () => {
    $('newPlaceBox').classList.toggle('hidden');
    if (!$('newPlaceBox').classList.contains('hidden')) $('placeName').focus();
  };
  $('btnSavePlace').onclick = () => {
    const name = ($('placeName').value || '').trim();
    if (!name) return;
    post('placeSaveCurrent', { name, category: $('placeCategory').value });
    $('placeName').value = '';
    $('newPlaceBox').classList.add('hidden');
  };

  // Radio FM
  $('btnRadioToggle').onclick = () => {
    if (state.radio.playing) stopRadio();
    else playRadioStation(state.radio.station || RADIO_STATIONS[0]);
  };
  $('btnRadioStopTop').onclick = stopRadio;
  $('radioVolume').oninput = (e) => {
    state.radio.volume = Math.max(0, Math.min(1, Number(e.target.value) / 100));
    $('radioAudio').volume = state.account.silent ? 0 : state.radio.volume;
    $('radioVolPct').textContent = `${Math.round(state.radio.volume * 100)}%`;
  };
  $('btnRadioCustomPlay').onclick = () => {
    const url = ($('radioCustomUrl').value || '').trim();
    if (!/^https?:\/\//i.test(url)) {
      showIslandToast('URL inválida', 'Debe empezar con https://', 'error');
      return;
    }
    $('radioCustomUrl').value = '';
    playRadioStation({ id: 'custom', name: 'Emisora personalizada', genre: url.slice(0, 32), url });
  };

  // Alarmas y Temporizador
  document.querySelectorAll('[data-timer-sec]').forEach((b) => {
    b.onclick = () => {
      state.timer.remainingMs = Number(b.dataset.timerSec) * 1000;
      state.timer.running = true;
      state.timer.lastTick = performance.now();
      renderTimer();
      renderDynamicIsland();
    };
  });
  $('btnTimerToggle').onclick = () => {
    if (state.timer.remainingMs <= 0) state.timer.remainingMs = 60000;
    state.timer.running = !state.timer.running;
    if (state.timer.running) state.timer.lastTick = performance.now();
    renderTimer();
    renderDynamicIsland();
  };
  $('btnTimerReset').onclick = () => {
    state.timer.running = false;
    state.timer.remainingMs = 0;
    renderTimer();
    renderDynamicIsland();
  };
  $('btnAddAlarm').onclick = () => {
    const h = Math.floor(Number($('alarmHour').value));
    const m = Math.floor(Number($('alarmMin').value));
    if (isNaN(h) || h < 0 || h > 23 || isNaN(m) || m < 0 || m > 59) {
      showIslandToast('Hora inválida', 'Usa formato 00-23 y 00-59', 'error');
      return;
    }
    state.alarms.push({ hour: h, minute: m, label: ($('alarmLabel').value || '').trim() || 'Alarma', enabled: true });
    $('alarmLabel').value = '';
    saveAlarms();
    renderAlarms();
    showIslandToast('Alarma guardada', `${pad(h)}:${pad(m)} (hora del juego)`, 'success');
  };

  // Cartera / Apple Pay
  $('btnPaySend').onclick = () => {
    const to = normalizeNumber($('payTo').value);
    const amount = Math.floor(Number($('payAmount').value) || 0);
    const note = ($('payNote').value || '').trim();
    if (!to || amount <= 0) {
      showIslandToast('Datos inválidos', 'Revisa el número y la cantidad', 'error');
      return;
    }
    post('walletTransfer', { to, amount, note });
    $('payAmount').value = '';
    $('payNote').value = '';
  };

  // Ajustes
  document.querySelectorAll('#finishSwatches .swatch').forEach((s) => {
    s.onclick = () => saveSettings({ finish: s.dataset.finish });
  });
  document.querySelectorAll('#wallpaperGrid .wp-thumb').forEach((w) => {
    w.onclick = () => saveSettings({ wallpaper: w.dataset.wp });
  });
  $('setSilent').onchange = (e) => saveSettings({ silent: e.target.checked });
  $('setDarkMode').onchange = (e) => saveSettings({ darkMode: e.target.checked });
  $('setRingtone').onchange = (e) => {
    saveSettings({ ringtone: e.target.value });
    if (!state.account.silent) playRingtoneOnce(e.target.value);
  };

  // Cerrar con Escape y marcado con teclado físico en el Teclado numérico
  window.addEventListener('keydown', (e) => {
    if (!state.open) return;
    if (e.key === 'Escape') {
      post('close');
      return;
    }
    const tag = document.activeElement && document.activeElement.tagName;
    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;
    if (state.currentApp === 'phone' && state.phoneTab === 'keypad' && !state.call) {
      if (/^[0-9*#]$/.test(e.key) && state.dial.length < 12) {
        playDtmf(e.key);
        state.dial += e.key;
        renderDial();
      } else if (e.key === 'Backspace' && state.dial.length) {
        state.dial = state.dial.slice(0, -1);
        renderDial();
      } else if (e.key === 'Enter' && state.dial.length >= 4) {
        startCall(state.dial);
      }
    }
  });
}

// ---- Tick para cronómetro y temporizador de llamada ------------------------------------------------

setInterval(() => {
  if (state.stopwatch.running) {
    const now = performance.now();
    state.stopwatch.elapsedMs += now - state.stopwatch.lastTick;
    state.stopwatch.lastTick = now;
    if (state.currentApp === 'weather') renderStopwatch();
    if (!state.call && !state.toast) renderDynamicIsland();
  }
  if (state.timer.running) {
    const now = performance.now();
    state.timer.remainingMs = Math.max(0, state.timer.remainingMs - (now - state.timer.lastTick));
    state.timer.lastTick = now;
    if (state.currentApp === 'alarms') renderTimer();
    if (state.timer.remainingMs <= 0) {
      state.timer.running = false;
      if (state.currentApp === 'alarms') renderTimer();
      triggerAlarmSound('⏳ Temporizador finalizado', 'El tiempo ha terminado');
    } else if (!state.call && !state.toast) {
      renderDynamicIsland();
    }
  }
  if (state.call && state.call.mode === 'active') {
    if (!state.call.minimized) renderCallOverlay();
    renderDynamicIsland();
  }
}, 200);

// ---- Mensajes desde client.lua (NUI) ---------------------------------------------------------------

window.addEventListener('message', (e) => {
  const m = e.data;
  if (!m || !m.type) return;

  if (m.telemetry) {
    Object.assign(state.telemetry, m.telemetry);
    renderTelemetry();
  }

  switch (m.type) {
    case 'open':
      state.open = true;
      $('phoneStage').classList.remove('hidden');
      renderCallOverlay();
      renderDynamicIsland();
      break;

    case 'close':
      state.open = false;
      $('phoneStage').classList.add('hidden');
      renderExternalIsland();
      break;

    case 'sync':
      if (m.data) {
        if (m.data.account) Object.assign(state.account, m.data.account);
        state.contacts = m.data.contacts || [];
        state.calls = m.data.calls || [];
        state.messages = m.data.messages || [];
        state.notes = m.data.notes || [];
        state.youtubeSaved = m.data.youtube || [];
        state.ads = m.data.ads || [];
        state.places = m.data.places || [];
        state.alerts = m.data.alerts || [];
        if (m.data.canDispatch !== undefined) state.canDispatch = !!m.data.canDispatch;
        if (m.data.wallet) state.wallet = m.data.wallet;
        applyAccountUI();
        if (state.currentApp === 'phone') renderPhoneApp();
        if (state.currentApp === 'contacts') renderContacts();
        if (state.currentApp === 'messages') {
          if (state.activeChatPeer) renderChatMessages(); else renderThreads();
        }
        if (state.currentApp === 'notes') renderNotes();
        if (state.currentApp === 'youtube') renderYoutube();
        if (state.currentApp === 'ads') renderAds();
        if (state.currentApp === 'services') renderServices();
        if (state.currentApp === 'maps') renderPlaces();
        if (state.currentApp === 'wallet') renderWallet();
        if (state.currentApp === 'settings') renderSettings();
      }
      break;

    case 'contacts':
      state.contacts = m.contacts || [];
      if (state.currentApp === 'contacts') {
        renderContacts();
        if (state.selectedContactId && $('contactDetailPane').classList.contains('active')) {
          openContactDetail(state.selectedContactId);
        }
      }
      if (state.currentApp === 'phone') renderPhoneApp();
      break;

    case 'calls':
      state.calls = m.calls || [];
      updateBadges();
      if (state.currentApp === 'phone') renderPhoneApp();
      break;

    case 'notes':
      state.notes = m.notes || [];
      if (state.currentApp === 'notes') renderNotes();
      break;

    case 'youtube':
      state.youtubeSaved = m.videos || [];
      if (state.currentApp === 'youtube') renderYoutube();
      break;

    case 'ads':
      state.ads = m.ads || [];
      if (state.currentApp === 'ads') renderAds();
      break;

    case 'places':
      state.places = m.places || [];
      if (state.currentApp === 'maps') renderPlaces();
      break;

    case 'alerts':
      state.alerts = m.alerts || [];
      if (state.currentApp === 'services') renderServices();
      break;

    case 'serviceIncoming':
      if (m.alert) {
        playSmsSound();
        const title = `🚨 ${m.alert.serviceLabel}`;
        const sub = `${m.alert.callerName}: ${m.alert.message}`;
        if (state.open) showIslandToast(title, sub, 'error');
        else renderExternalIsland({ title, body: sub });
      }
      break;

    case 'wallet':
      if (m.wallet) state.wallet = m.wallet;
      if (state.currentApp === 'wallet') renderWallet();
      break;

    case 'settings':
      if (m.settings) Object.assign(state.account, m.settings);
      applyAccountUI();
      if (state.currentApp === 'settings') renderSettings();
      break;

    case 'message':
      if (m.message) {
        state.messages.push(m.message);
        updateBadges();
        if (m.incoming) {
          playSmsSound();
          const title = m.senderName || contactNameFor(m.message.sender_number);
          if (state.open) {
            if (state.currentApp === 'messages' && state.activeChatPeer === m.message.sender_number) {
              m.message.is_read = true;
              post('messagesMarkRead', { peer: m.message.sender_number });
              updateBadges();
              renderChatMessages();
            } else {
              showIslandToast(title, m.message.body, 'sms');
              if (state.currentApp === 'messages') renderThreads();
            }
          } else {
            renderExternalIsland({ title: `Mensaje de ${title}`, body: m.message.body });
          }
        } else {
          if (state.currentApp === 'messages') {
            if (state.activeChatPeer) renderChatMessages(); else renderThreads();
          }
        }
      }
      break;

    case 'callOutgoing':
      state.call = {
        callId: m.call.callId,
        mode: 'outgoing',
        number: m.call.number,
        name: m.call.name || contactNameFor(m.call.number),
        startedAt: Date.now(),
        muted: false,
        speaker: false,
        minimized: false,
      };
      startRingLoop('outgoing');
      renderCallOverlay();
      renderDynamicIsland();
      break;

    case 'callIncoming':
      if (m.keyHint) state.telemetry.keyHint = m.keyHint;
      state.call = {
        callId: m.call.callId,
        mode: 'incoming',
        number: m.call.number,
        name: m.call.name || contactNameFor(m.call.number),
        startedAt: Date.now(),
        muted: false,
        speaker: false,
        minimized: false,
      };
      startRingLoop('incoming');
      renderCallOverlay();
      renderDynamicIsland();
      break;

    case 'callConnected':
      stopRingLoop();
      if (state.youtubePlaying) stopYoutubeVideo();
      if (state.radio.playing) stopRadio();
      state.call = {
        callId: m.call.callId,
        mode: 'active',
        number: m.call.number,
        name: m.call.name || contactNameFor(m.call.number),
        startedAt: Date.now(),
        muted: false,
        speaker: false,
        minimized: false,
      };
      renderCallOverlay();
      renderDynamicIsland();
      break;

    case 'callEnded':
      stopRingLoop();
      state.call = null;
      renderCallOverlay();
      if (m.info && m.info.reason) {
        showIslandToast('Llamada finalizada', m.info.reason, 'info');
      } else {
        renderDynamicIsland();
      }
      break;

    case 'toast':
      showIslandToast(m.text || '', '', m.kind || 'info');
      break;
  }
});

// ---- Arranque --------------------------------------------------------------------------------------

loadAlarms();
buildKeypad();
buildCalculator();
bindEvents();
applyAccountUI();
renderTelemetry();
renderStopwatch();
renderRadio();
renderTimer();
renderAlarms();

// Modo vista previa en navegador (fuera de VI:MP)
if (typeof GetParentResourceName !== 'function') {
  state.open = true;
  state.account.number = '555-8421';
  state.account.ownerName = 'Vista Previa';
  state.contacts = [
    { id: 1, name: 'Carlos Méndez', number: '555-2048', favorite: true, notes: 'Taller Los Santos', color: '#0A84FF' },
    { id: 2, name: 'Elena Vargas', number: '555-9130', favorite: false, notes: '', color: '#BF5AF2' },
  ];
  applyAccountUI();
  $('phoneStage').classList.remove('hidden');
}
})();
