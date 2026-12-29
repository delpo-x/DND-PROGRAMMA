/* Codice comune alle pagine Giocatore e Schermo condiviso. */
(function (global) {
  'use strict';
  // Optional browser features (audio unlock, vibration, crypto...) may be missing:
  // keep the last failures for diagnosis instead of stopping the page.
  function softFail(where, err) {
    if (!global.__softErrors) global.__softErrors = [];
    var log = global.__softErrors;
    log.push(where + ': ' + err);
    if (log.length > 20) log.shift();
  }
  var ABILITIES = [['FOR', 'Forza'], ['DES', 'Destrezza'], ['COS', 'Costituzione'], ['INT', 'Intelligenza'], ['SAG', 'Saggezza'], ['CAR', 'Carisma']];
  var SKILLS = [
    ['acrobazia', 'Acrobazia', 'DES'], ['addestrare', 'Addestrare Animali', 'SAG'], ['arcano', 'Arcano', 'INT'],
    ['atletica', 'Atletica', 'FOR'], ['furtivita', 'Furtività', 'DES'], ['indagare', 'Indagare', 'INT'],
    ['inganno', 'Inganno', 'CAR'], ['intimidire', 'Intimidire', 'CAR'], ['intrattenere', 'Intrattenere', 'CAR'],
    ['intuizione', 'Intuizione', 'SAG'], ['medicina', 'Medicina', 'SAG'], ['natura', 'Natura', 'INT'],
    ['percezione', 'Percezione', 'SAG'], ['persuasione', 'Persuasione', 'CAR'], ['rapidita', 'Rapidità di Mano', 'DES'],
    ['religione', 'Religione', 'INT'], ['sopravvivenza', 'Sopravvivenza', 'SAG'], ['storia', 'Storia', 'INT']
  ];
  function abName(id) { for (var i = 0; i < ABILITIES.length; i++) if (ABILITIES[i][0] === id) return ABILITIES[i][1]; return id; }
  function skill(id) { for (var i = 0; i < SKILLS.length; i++) if (SKILLS[i][0] === id) return SKILLS[i]; return null; }
  function abMod(score) { return Math.floor((Number(score || 10) - 10) / 2); }
  function fmtMod(m) { m = Number(m) || 0; return (m >= 0 ? '+' : '') + m; }
  function skillMod(ch, id) {
    var s = skill(id); if (!s || !ch) return 0;
    var lv = Number((ch.skills || {})[id] || 0);
    return abMod((ch.ab || {})[s[2]]) + prof(ch) * Math.min(2, Math.max(0, lv));
  }
  // proficiency bonus of the sheet: 2 only when missing (0 is a valid value)
  function prof(ch) { return (ch.prof === undefined || ch.prof === null || ch.prof === '') ? 2 : (Number(ch.prof) || 0); }
  function saveMod(ch, ab) {
    if (!ch) return 0;
    return abMod((ch.ab || {})[ab]) + ((ch.saves || []).indexOf(ab) >= 0 ? prof(ch) : 0);
  }
  function initMod(ch) { return ch ? abMod((ch.ab || {}).DES) + Number(ch.init_bonus || 0) : 0; }

  function esc(s) {
    return String(s === undefined || s === null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function $(id) { return document.getElementById(id); }

  function store(key, val) {
    try { if (val === undefined) return localStorage.getItem(key); localStorage.setItem(key, val); } catch (e) {
      softFail('Tavolo storage', e); global.__mem = global.__mem || {}; if (val === undefined) return global.__mem[key] || null; global.__mem[key] = val;
    }
    return null;
  }

  // Collegamento WebSocket al tablet del master, con riconnessione automatica.
  function Link(role, onMessage, onStatus) {
    this.role = role; this.onMessage = onMessage; this.onStatus = onStatus || function () {};
    this.ws = null; this.timer = 0; this.tokenKey = role === 'screen' ? 'dnd_tavolo_screen' : (role === 'spectator' ? 'dnd_tavolo_spect' : 'dnd_tavolo_token');
    this.lastRx = Date.now(); this.hiddenAt = 0;
    var self = this;
    // iPhone: after a pause in the background the WebSocket still looks open but is dead,
    // and what is sent is lost without errors. It is replaced.
    document.addEventListener('visibilitychange', function () {
      if (document.hidden) { self.hiddenAt = Date.now(); return; }
      if (self.hiddenAt && Date.now() - self.hiddenAt > 4000) self.connect(); else self.ensure();
      self.hiddenAt = 0;
    });
    window.addEventListener('pageshow', function (ev) { if (ev.persisted) self.connect(); else self.ensure(); });
    window.addEventListener('online', function () { self.connect(); });
    // the master answers every ping: no message for 40 s = dead connection
    setInterval(function () {
      if (document.hidden) return;
      if (self.ws && self.ws.readyState === 1 && Date.now() - self.lastRx > 40000) { self.connect(); return; }
      self.send({ t: 'ping' });
    }, 15000);
    this.connect();
  }
  // Token brought from the plain page to the secure one (#t=...): different
  // pages keep different storage, the phone keeps its character.
  (function () {
    var m = /[#&]t=([A-Za-z0-9_-]+)/.exec(location.hash);
    if (m) { store('dnd_tavolo_token', m[1]); history.replaceState(null, '', location.pathname + location.search); }
  })();
  Link.prototype.url = function () {
    var sec = location.protocol === 'https:';
    var port = Number(location.port || (sec ? 443 : 80)) + 1;
    return (sec ? 'wss://' : 'ws://') + location.hostname + ':' + port + '/';
  };
  // If the secure connection fails before ever opening, the browser has not accepted the certificate
  // of the connection port yet. A banner leads there once.
  Link.prototype.certHelp = function () {
    if (location.protocol !== 'https:' || this.opened || document.getElementById('certHelp')) return;
    var port = Number(location.port || 443) + 1;
    var d = document.createElement('div');
    d.id = 'certHelp';
    d.style.cssText = 'position:fixed;left:8px;right:8px;bottom:8px;z-index:99;background:#222a33;color:#e6ebf0;border:1px solid #5b6b7b;border-radius:10px;padding:12px;font-size:16px';
    var a = document.createElement('a');
    a.style.color = '#ff9a6b';
    a.href = 'https://' + location.hostname + ':' + port + '/';
    a.textContent = 'Tocca qui';
    d.append('Non riesco a collegarmi al tavolo in modo sicuro. ', a, ', accetta l\'avviso del browser (Avanzate, Procedi), poi torna indietro e ricarica la pagina.');
    document.body.appendChild(d);
  };
  Link.prototype.ensure = function () {
    if (!this.ws || this.ws.readyState > 1) this.connect();
  };
  Link.prototype.connect = function () {
    var self = this;
    clearTimeout(this.timer);
    try { if (this.ws) { this.ws.onclose = null; this.ws.close(); } } catch (e) { softFail('Tavolo', e); }
    this.onStatus('connecting');
    var ws;
    try { ws = new WebSocket(this.url()); } catch (e) { softFail('Tavolo socket', e); this.timer = setTimeout(function () { self.connect(); }, 2000); return; }
    this.ws = ws;
    ws.onopen = function () {
      self.opened = true;
      var h = document.getElementById('certHelp'); if (h) h.remove();
      self.lastRx = Date.now();
      self.onStatus('open');
      ws.send(JSON.stringify({ t: 'hello', role: self.role, token: store(self.tokenKey) || '' }));
    };
    ws.onmessage = function (ev) {
      self.lastRx = Date.now();
      var m; try { m = JSON.parse(ev.data); } catch { return; }
      if (m.t === 'welcome' && m.token) store(self.tokenKey, m.token);
      self.onMessage(m);
    };
    ws.onclose = function () {
      self.fails = (self.fails || 0) + 1;
      if (self.fails >= 2) self.certHelp();
      self.onStatus('closed');
      self.timer = setTimeout(function () { self.connect(); }, 1500);
    };
    ws.onerror = function () { try { ws.close(); } catch (e) { softFail('Tavolo', e); } };
  };
  Link.prototype.send = function (obj) {
    if (this.ws && this.ws.readyState === 1) { this.ws.send(JSON.stringify(obj)); return true; }
    return false;
  };

  // Suono e vibrazione per le notifiche (il suono parte dopo il primo tocco).
  var audio = null;
  function unlockAudio() {
    if (!audio) { try { var AC = window.AudioContext || window.webkitAudioContext; if (AC) audio = new AC(); } catch { audio = null; } }
    if (!audio) return;
    try { if (audio.state !== 'running') audio.resume(); } catch (e) { softFail('Tavolo', e); }
    // iOS: a silent sample started inside the tap unlocks the context.
    try { var b = audio.createBuffer(1, 1, 22050), s = audio.createBufferSource(); s.buffer = b; s.connect(audio.destination); s.start(0); } catch (e) { softFail('Tavolo', e); }
  }
  // iPhone: let sound play even with the ring/silent switch on (Safari 17+).
  try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch (e) { softFail('Tavolo', e); }
  document.addEventListener('touchstart', unlockAudio, { passive: true });
  document.addEventListener('touchend', unlockAudio, { passive: true });
  document.addEventListener('click', unlockAudio);
  function beep(freq, dur) {
    if (!audio) return;
    try {
      if (audio.state !== 'running') audio.resume();
      var o = audio.createOscillator(), g = audio.createGain();
      o.frequency.value = freq || 660; o.type = 'triangle';
      g.gain.setValueAtTime(0.0001, audio.currentTime);
      g.gain.exponentialRampToValueAtTime(0.25, audio.currentTime + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, audio.currentTime + (dur || 0.35));
      o.connect(g); g.connect(audio.destination); o.start(); o.stop(audio.currentTime + (dur || 0.35) + 0.05);
    } catch (e) { softFail('Tavolo', e); }
  }
  function buzz(pattern) { try { if (navigator.vibrate) navigator.vibrate(pattern); } catch (e) { softFail('Tavolo', e); } }

  // Testo di una voce del registro pubblico.
  function rollLine(e) {
    if (e.secret) return '<span class="who">Master</span> <span class="dim">' + esc(e.text || 'Il master ha tirato in segreto') + '</span>';
    var dice = (e.dice || []).map(function (d) {
      var cls = d.drop ? 'die drop' : (d.s === 20 && d.v === 20 ? 'die nat20' : (d.s === 20 && d.v === 1 ? 'die nat1' : 'die'));
      return '<span class="' + cls + '" title="d' + d.s + '">' + d.v + '</span>';
    }).join('');
    var out = '<span class="who">' + esc(e.who) + '</span> ';
    if (e.reason) out += '<span class="reason">' + esc(e.reason) + '</span> ';
    else out += '<span class="reason">' + esc(e.kind) + '</span> ';
    out += '<span class="formula">' + esc(e.formula || '') + (e.mod_hidden ? ' <span class="dim">(mod. nascosto)</span>' : '') + '</span> ';
    out += dice + ' <b class="total">= ' + e.total + '</b>';
    if (e.manual) out += ' <span class="realdice">dadi veri</span>';
    if (e.outcome === 'success') out += ' <span class="ok">Riuscita</span>';
    if (e.outcome === 'fail') out += ' <span class="ko">Fallita</span>';
    if (e.nat === 20) out += ' <span class="nat20t">20 naturale!</span>';
    if (e.nat === 1) out += ' <span class="nat1t">1 naturale</span>';
    return out;
  }

  function statusClass(s) {
    return { 'Illeso': 'st-ok', 'Ferito': 'st-hurt', 'Gravemente ferito': 'st-bad', 'A terra': 'st-down' }[s] || '';
  }

  // Effetti a tutto schermo: lampo per critico / fallimento, scossa di un elemento,
  // banner animato per il cambio di turno. Gli elementi vengono creati al primo uso.
  function fxEl(id) {
    var el = document.getElementById(id);
    if (!el) { el = document.createElement('div'); el.id = id; document.body.appendChild(el); }
    return el;
  }
  function restart(el, cls) { el.classList.remove(cls); void el.offsetWidth; el.classList.add(cls); }
  function flash(kind, shakeEl) {
    var el = fxEl('fx');
    el.className = ''; void el.offsetWidth; el.className = kind;
    if (shakeEl) restart(shakeEl, 'shake');
  }
  // Death saves of a character at 0 PF as marks: green check = success, red cross = failure.
  function deathMarks(d) {
    var row = function (n, cls, mark, name) {
      var h = '<span class="dsm ' + cls + '" role="img" aria-label="' + name + ': ' + n + ' su 3">';
      for (var i = 0; i < 3; i++) h += '<i class="' + (i < n ? 'on' : '') + '">' + (i < n ? mark : '') + '</i>';
      return h + '</span>';
    };
    return row(d.ok, 'ok', '✓', 'Successi') + row(d.ko, 'ko', '✕', 'Fallimenti');
  }
  // Small version for the initiative lists.
  function deathTag(d) {
    if (!d || !d.st) return '';
    return '<span class="dstag">' + (d.st === 'morto' ? 'Morto' : d.st === 'stabile' ? 'Stabile' : deathMarks(d)) + '</span>';
  }
  // Turn timer: the PC sends the seconds left, the page counts down by itself
  // between one message and the next. One clock per page.
  var clk = { v: null, at: 0, el: null, timer: 0, warned: '' };
  function clockLeft() {
    return Math.max(0, clk.v.left - (clk.v.stop ? 0 : (Date.now() - clk.at) / 1000));
  }
  function clockDraw() {
    var v = clk.v, el = clk.el;
    if (!v || !el) return;
    var left = clockLeft(), s = Math.ceil(left), txt = Math.floor(s / 60) + ':' + ('0' + s % 60).slice(-2);
    el.classList.toggle('low', left <= 10);
    el.classList.toggle('stop', !!v.stop);
    el.classList.toggle('mine', !!v.me);
    if (el.lastText !== txt) { el.lastText = txt; el.textContent = txt; }
    el.title = v.stop ? 'Tempo fermo' : 'Tempo per la mossa di ' + v.name;
    el.setAttribute('aria-label', el.title + ': ' + txt);
    el.style.setProperty('--p', Math.min(100, 100 * left / (v.total || 1)) + '%');
    if (left > 10) clk.warned = '';
    if (v.me && !v.stop && left > 0 && left <= 10 && !clk.warned) { clk.warned = '1'; buzz([80, 60, 80]); beep(880, 0.25); }
  }
  function clock(el, v) {
    clearInterval(clk.timer);
    clk.v = v && v.name ? v : null; clk.at = Date.now(); clk.el = el;
    el.classList.toggle('hidden', !clk.v);
    if (!clk.v) { clk.warned = ''; return; }
    clockDraw();
    clk.timer = setInterval(clockDraw, 200);
  }

  function turnBanner(title, sub, img) {
    var el = fxEl('turnFx');
    el.replaceChildren();
    if (img) {
      var pic = document.createElement('img');
      pic.src = '/img/' + encodeURIComponent(img) + '.jpg';
      pic.alt = '';
      el.appendChild(pic);
    }
    var box = document.createElement('div'), small = document.createElement('small');
    small.textContent = sub || '';
    box.append(small, title);
    el.appendChild(box);
    restart(el, 'show');
  }
  // Ritratto piccolo per le liste (vuoto se non c'e' un'immagine).
  function avatar(img) { return img ? '<img class="av" src="/img/' + esc(img) + '.jpg" alt="" width="44" height="44" loading="lazy">' : ''; }

  // The master's PC sends each spoken sentence as a WAV (/voce/<file>), played here in order.
  // Browsers allow sound only after a tap, so the button both switches the voice and unlocks it.
  // host: where the button goes; without it the page switches the voice itself, with set().
  function NarratorVoice(key, defaultOn, host) {
    var self = this;
    this.key = key;
    var saved = store(key);
    this.on = saved ? saved === '1' : !!defaultOn;
    this.unlocked = false;
    this.queue = [];
    this.audio = new Audio();
    this.audio.addEventListener('ended', function () { self.next(); });
    this.audio.addEventListener('error', function () { self.next(); });
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'voicebtn';
    b.addEventListener('click', function () {
      self.set(self.unlocked ? !self.on : true);
    });
    this.btn = b;
    if (host) { b.classList.add('hidden'); host.appendChild(b); }
    this.paint();
  }
  NarratorVoice.prototype.set = function (on) {
    if (!this.unlocked) { this.unlocked = true; this.audio.play().catch(function () {}); }
    this.on = on;
    store(this.key, on ? '1' : '0');
    if (!on) { this.queue = []; this.audio.pause(); }
    this.paint();
  };
  // only the game with the computer as master has a voice to send
  NarratorVoice.prototype.available = function (yes) { this.btn.classList.toggle('hidden', !yes); };
  NarratorVoice.prototype.paint = function () {
    var live = this.on && this.unlocked;
    this.btn.textContent = live ? 'Voce accesa' : (this.on ? 'Tocca per la voce' : 'Voce spenta');
    this.btn.setAttribute('aria-pressed', live ? 'true' : 'false');
    this.btn.setAttribute('aria-label', this.btn.textContent + ': voce del narratore');
  };
  NarratorVoice.prototype.add = function (file) {
    if (!this.on || !this.unlocked || !/^v[0-9]+_[0-9]+\.wav$/.test(String(file))) return;
    this.queue.push('/voce/' + file);
    if (this.queue.length > 30) this.queue.shift();
    if (this.audio.paused || this.audio.ended) this.next();
  };
  NarratorVoice.prototype.next = function () {
    var url = this.queue.shift();
    if (!url || !this.on) return;
    this.audio.src = url;
    this.audio.play().catch(function (e) { softFail('Voce', e); });
  };

  global.T = {
    ABILITIES: ABILITIES, SKILLS: SKILLS, abName: abName, skill: skill, abMod: abMod, fmtMod: fmtMod,
    skillMod: skillMod, saveMod: saveMod, initMod: initMod, esc: esc, $: $, store: store, Link: Link, NarratorVoice: NarratorVoice,
    beep: beep, buzz: buzz, rollLine: rollLine, statusClass: statusClass, flash: flash, turnBanner: turnBanner, clock: clock, deathMarks: deathMarks, deathTag: deathTag, avatar: avatar
  };
})(window);

/* L'HTML nasce al volo: un osservatore aggiunge nomi, ruoli e stati quando il contenuto cambia.
   Nelle finestre Esc chiude, Tab resta dentro e il fuoco torna a chi le ha aperte. */
(function () {
  'use strict';
  var LIVE = { toast: 'status', result: 'status', banner: 'status', turnFx: 'status', lastRoll: 'status' };

  function nameOf(el) {
    if (el.getAttribute('aria-label') || el.getAttribute('aria-labelledby')) return 'x';
    if (el.labels && el.labels.length && el.labels[0].textContent.trim()) return 'x';
    if (el.id && document.querySelector('label[for="' + el.id + '"]')) return 'x';
    return '';
  }
  // Testo dell'etichetta che sta accanto al campo (prima, nella riga o nella scheda).
  function nearLabel(el) {
    var p = el.previousElementSibling;
    while (p && !/^(LABEL|SPAN|B|STRONG|H2|H3|DIV)$/.test(p.tagName)) p = p.previousElementSibling;
    if (p && p.textContent.trim() && p.tagName !== 'DIV') return p.textContent.trim();
    var row = el.closest('.skillrow, .card, .row, div');
    if (row) {
      var l = row.querySelector('label, .nm, .lbl, b');
      if (l && l !== el && !l.contains(el) && l.textContent.trim()) return l.textContent.trim();
    }
    return el.getAttribute('placeholder') || el.getAttribute('title') || '';
  }
  function fixControls(root) {
    root.querySelectorAll('input:not([type=hidden]), select, textarea').forEach(function (el) {
      if (nameOf(el)) return;
      var t = nearLabel(el);
      if (!t && el.getAttribute('data-k') === 'notes') t = 'Note';
      if (t) el.setAttribute('aria-label', t.replace(/\s+/g, ' ').slice(0, 80));
    });
    root.querySelectorAll('svg:not([aria-hidden])').forEach(function (s) {
      if (!s.getAttribute('aria-label') && !s.getAttribute('role')) s.setAttribute('aria-hidden', 'true');
    });
    root.querySelectorAll('canvas:not([role])').forEach(function (c) {
      c.setAttribute('role', 'img');
      c.setAttribute('aria-label', c.id === 'tray' ? 'Vassoio dei dadi: il risultato e\' scritto sotto' : 'Mappa di battaglia');
    });
    root.querySelectorAll('.seg button, button.tact, button.ttarget, button.tslot, button.insp').forEach(pressed);
  }
  function pressed(b) {
    var on = b.classList.contains('sel') ? 'true' : 'false';
    if (b.getAttribute('aria-pressed') !== on) b.setAttribute('aria-pressed', on);
  }
  function tabs() {
    document.querySelectorAll('#tabs button').forEach(function (b) {
      if (b.classList.contains('sel')) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current');
    });
  }
  function focusable(m) {
    return [].slice.call(m.querySelectorAll('a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), summary, [tabindex="0"]')).filter(function (e) { return e.offsetParent !== null; });
  }
  function topModal() { return [].slice.call(document.querySelectorAll('.modal:not(.hidden)')).sort(function (a, b) { return (+getComputedStyle(a).zIndex || 0) - (+getComputedStyle(b).zIndex || 0); }).pop(); }
  // Tab stays inside the open window
  function trap(ev, m) {
    var f = focusable(m), at = document.activeElement;
    if (!f.length) { ev.preventDefault(); return; }
    var first = f[0], last = f[f.length - 1];
    if (!m.contains(at)) { ev.preventDefault(); first.focus(); }
    else if (ev.shiftKey && at === first) { ev.preventDefault(); last.focus(); }
    else if (!ev.shiftKey && at === last) { ev.preventDefault(); first.focus(); }
  }
  function modal(m) {
    if (!m.getAttribute('role')) { m.setAttribute('role', 'dialog'); m.setAttribute('aria-modal', 'true'); }
    var open = !m.classList.contains('hidden');
    if (open && !m._a11yOpen) {
      m._a11yOpen = true;
      m._back = document.activeElement;
      var h = m.querySelector('h2, h3, .lbl, b');
      if (h && h.textContent.trim()) m.setAttribute('aria-label', h.textContent.trim().slice(0, 80));
      setTimeout(function () {
        var f = m.querySelector('button:not([disabled]), input, select, textarea');
        if (f && !m.contains(document.activeElement)) f.focus({ preventScroll: true });
      }, 30);
    } else if (!open && m._a11yOpen) {
      m._a11yOpen = false;
      if (m._back && m._back !== document.body && document.contains(m._back)) m._back.focus({ preventScroll: true });
    }
  }
  function live() {
    for (var id in LIVE) {
      var el = document.getElementById(id);
      if (el && !el.getAttribute('role')) { el.setAttribute('role', LIVE[id]); el.setAttribute('aria-live', 'polite'); }
    }
  }
  function conn() {
    var d = document.getElementById('conn');
    if (!d) return;
    var t = d.classList.contains('open') ? 'Collegato al tavolo' : (d.classList.contains('closed') ? 'Non collegato al tavolo' : 'Connessione in corso');
    if (d.getAttribute('aria-label') !== t) { d.setAttribute('role', 'img'); d.setAttribute('aria-label', t); d.title = t; }
  }
  var queued = false;
  function sweep() {
    queued = false;
    fixControls(document.body);
    tabs();
    live();
    conn();
    document.querySelectorAll('.modal').forEach(modal);
  }
  function later() { if (!queued) { queued = true; setTimeout(sweep, 30); } }  // not rAF: paused in background tabs
  function start() {
    sweep();
    new MutationObserver(later).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'disabled'] });
    // Esc chiude la finestra aperta se ha un comando per annullare
    document.addEventListener('keydown', function (ev) {
      if (ev.key !== 'Escape' && ev.key !== 'Tab') return;
      var m = topModal();
      if (!m) return;
      if (ev.key === 'Tab') { trap(ev, m); return; }
      var c = [].slice.call(m.querySelectorAll('button')).filter(function (b) { return /annulla|chiudi|più tardi|piu' tardi|dopo/i.test(b.textContent); })[0];
      if (c) { c.click(); ev.preventDefault(); }
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();
