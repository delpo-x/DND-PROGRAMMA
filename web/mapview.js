// Battle map for the phone and the shared screen: the map picture, its square
// grid and the pieces. One finger drags the map (or your own piece, which
// snaps to a square like on a checkers board), two fingers zoom.
(function (global) {
  'use strict';

  // Rulers and areas, in squares from the corner of the grid. Same rules as
  // scripts/map_measure.gd: tests/measure_cases.json keeps the two together.
  var EPS = 0.001;
  function unit(m) {
    var dx = m.x1 - m.x0, dy = m.y1 - m.y0, l = Math.hypot(dx, dy);
    return l > EPS ? { x: dx / l, y: dy / l, l: l } : { x: 1, y: 0, l: 0 };
  }
  var Measure = {
    NAMES: { line: 'Righello', cone: 'Cono', circle: 'Cerchio', square: 'Quadrato', beam: 'Linea' },
    snapStart: function (k, x, y) {
      var mid = { x: Math.floor(x) + 0.5, y: Math.floor(y) + 0.5 }, cor = { x: Math.round(x), y: Math.round(y) };
      if (k === 'square') return cor;
      if (k === 'circle' && Math.hypot(cor.x - x, cor.y - y) < Math.hypot(mid.x - x, mid.y - y)) return cor;
      return mid;
    },
    snapEnd: function (k, x, y) {
      if (k === 'line') return { x: Math.floor(x) + 0.5, y: Math.floor(y) + 0.5 };
      return { x: Math.round(x * 100) / 100, y: Math.round(y * 100) / 100 };
    },
    // {len: squares, m: metres, cells: {'x,y': 1}}: an area takes the squares
    // whose centre it covers; the ruler counts like movement
    area: function (m) {
      var dx = m.x1 - m.x0, dy = m.y1 - m.y0, cells = {}, x, y;
      var far = Math.round(Math.max(Math.abs(dx), Math.abs(dy)));
      if (m.k === 'line') return { len: far, m: far * 1.5, cells: cells };
      if (m.k === 'square') {
        var s = Math.min(200, Math.max(1, far)), sx = Math.round(m.x0) - (dx < 0 ? s : 0), sy = Math.round(m.y0) - (dy < 0 ? s : 0);
        for (y = sy; y < sy + s; y++) for (x = sx; x < sx + s; x++) cells[x + ',' + y] = 1;
        return { len: s, m: s * 1.5, cells: cells };
      }
      var u = unit(m), n = Math.min(200, Math.max(1, Math.round(u.l))), fx = Math.floor(m.x0), fy = Math.floor(m.y0);
      for (y = fy - n - 1; y <= fy + n + 1; y++) for (x = fx - n - 1; x <= fx + n + 1; x++) {
        var cx = x + 0.5 - m.x0, cy = y + 0.5 - m.y0, ahead = cx * u.x + cy * u.y, off = Math.abs(cx * u.y - cy * u.x);
        var inside = ahead > EPS && ahead <= n + EPS;
        if (m.k === 'circle' ? Math.hypot(cx, cy) <= n + EPS : m.k === 'cone' ? inside && off <= ahead / 2 + EPS : inside && off <= 0.5 + EPS) cells[x + ',' + y] = 1;
      }
      return { len: n, m: n * 1.5, cells: cells };
    },
    outline: function (m) {
      var u = unit(m), n = Measure.area(m).len, p = { x: -u.y, y: u.x };
      function at(a, b) { return { x: m.x0 + u.x * a + p.x * b, y: m.y0 + u.y * a + p.y * b }; }
      if (m.k === 'cone') return [at(0, 0), at(n, n / 2), at(n, -n / 2)];
      if (m.k === 'beam') return [at(0, 0.5), at(n, 0.5), at(n, -0.5), at(0, -0.5)];
      var ex = m.x1 < m.x0 ? -n : n, ey = m.y1 < m.y0 ? -n : n;
      return [{ x: m.x0, y: m.y0 }, { x: m.x0 + ex, y: m.y0 }, { x: m.x0 + ex, y: m.y0 + ey }, { x: m.x0, y: m.y0 + ey }];
    },
    metres: function (v) { return String(v).replace('.', ',') + ' m'; }
  };
  // Walls: same test as MapSight.lit in scripts/map_sight.gd
  var IN = 0.05, THIN = 0.005;
  function wallSet(map) {
    var l = (map && map.walls) || [];
    if (!l.length) return null;
    if (!map._walls) { map._walls = {}; l.forEach(function (k) { map._walls[k] = 1; }); }
    return map._walls;
  }
  function crosses(on, ax, ay, bx, by) {
    var dx = bx - ax, dy = by - ay;
    function clip(t, o, d, lo) {
      var hi = lo + 1 + THIN; lo -= THIN;
      if (Math.abs(d) < 0.000001) { if (o < lo || o > hi) t[1] = -1; return; }
      var u = (lo - o) / d, v = (hi - o) / d;
      t[0] = Math.max(t[0], Math.min(u, v)); t[1] = Math.min(t[1], Math.max(u, v));
    }
    for (var y = Math.floor(Math.min(ay, by) - THIN); y <= Math.floor(Math.max(ay, by) + THIN); y++)
      for (var x = Math.floor(Math.min(ax, bx) - THIN); x <= Math.floor(Math.max(ax, bx) + THIN); x++) {
        if (!on[x + ',' + y]) continue;
        var t = [0, 1];
        clip(t, ax, dx, x); clip(t, ay, dy, y);
        if (t[0] <= t[1]) return true;
      }
    return false;
  }
  function lit(on, fx, fy, x, y) {
    if (on[x + ',' + y]) return false;
    var edge = Math.abs(fx - Math.round(fx)) < IN || Math.abs(fy - Math.round(fy)) < IN;
    var from = edge ? [[IN, IN], [-IN, IN], [IN, -IN], [-IN, -IN]] : [[0, 0]];
    var to = [[IN, IN], [1 - IN, IN], [IN, 1 - IN], [1 - IN, 1 - IN], [0.5, 0.5]];
    return from.some(function (d) {
      var ox = fx + d[0], oy = fy + d[1];
      return !on[Math.floor(ox) + ',' + Math.floor(oy)] && to.some(function (e) { return !crosses(on, ox, oy, x + e[0], y + e[1]); });
    });
  }
  // The squares a shape takes on a map: the ones behind a wall are out.
  Measure.on = function (map, m) {
    var a = Measure.area(m), on = wallSet(map);
    if (on) Object.keys(a.cells).forEach(function (k) {
      var q = k.split(','), x = +q[0], y = +q[1];
      if (x < 0 || y < 0 || x >= map.cols || y >= map.rows || !lit(on, m.x0, m.y0, x, y)) delete a.cells[k];
    });
    return a;
  };
  var COVER = { 0: '', 2: 'mezza copertura (+2 CA)', 5: 'copertura tre quarti (+5 CA)', 99: 'dietro un muro' };
  Measure.cover = function (c) { return COVER[c] || ''; };
  var REMOTE_MS = 60000;  // a shape drawn by somebody else fades after a minute

  // Animations of the actions: same events and colours as scripts/map_fx.gd
  var COLORS = {
    Acido: '#9be15d', Contundente: '#e8dcc8', Forza: '#c58bff', Freddo: '#8fdcff', Fulmine: '#6fa8ff', Fuoco: '#ff8a2a', Necrotico: '#8f5fbf',
    Perforante: '#e8dcc8', Psichico: '#ff7ac8', Radioso: '#ffe27a', Tagliente: '#e8dcc8', Tuono: '#b8c8ff', Veleno: '#74c04a'
  };
  var LAND = { slash: 220, shot: 380, ray: 320, burst: 260, heal: 120, aura: 120 }, NUMBERS_MS = 1700, GAP_MS = 900, SLIDE_MS = 320;
  var calm = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  function dmgColor(t) { return COLORS[t] || '#ffd9a0'; }
  function hitLabel(h) {
    switch (h.r) {
      case 'dmg': case 'crit': return h.n > 0 ? ['-' + h.n + (h.r === 'crit' ? '!' : ''), dmgColor(h.t), h.r === 'crit'] : ['immune', '#cfc6b8'];
      case 'miss': return ['mancato', '#cfc6b8'];
      case 'save': return ['resiste', '#cfc6b8'];
      case 'heal': return ['+' + h.n, '#6fe08a'];
      case 'temp': return ['+' + h.n + ' temp.', '#8fdcff'];
      case 'cond': return [h.c, '#ffd27a'];
    }
    return ['', '#fff'];
  }
  function out(t) { return 1 - Math.pow(1 - t, 3); }

  // Big creatures take a block of t.s x t.s squares from t.x, t.y: same rules as
  // scripts/map_piece.gd.
  function side(t) { return t.s || 1; }
  function squaresOf(t) {
    var l = [];
    for (var y = 0; y < side(t); y++) for (var x = 0; x < side(t); x++) l.push((t.x + x) + ',' + (t.y + y));
    return l;
  }
  function takes(cells, t) { return squaresOf(t).some(function (k) { return cells[k]; }); }
  function gap(a, b) {
    return Math.max(0, 1 + Math.max(b.x - a.x - side(a), a.x - b.x - side(b), b.y - a.y - side(a), a.y - b.y - side(b)));
  }
  Measure.gap = gap;

  // Free drawing and pointed places: same colours and limits as scripts/map_ink.gd
  var TINTS = ['#ffd84a', '#ff5a46', '#66ccff', '#7ee08a', '#d79bff', '#ffffff'], INK_STEP = 0.12, INK_MAX = 600, MARK_MS = 4000, HOLD_MS = 600;

  function MapView(canvas, opts) {
    this.c = canvas;
    this.ctx = canvas.getContext('2d');
    this.opts = opts || {};
    this.map = null;
    this.img = null;
    this.url = '';
    this.zoom = 1; this.pan = { x: 0, y: 0 };
    this.fitNext = true;
    this.avatars = {};
    this.pointers = {};
    this.drag = null;       // {ref, x, y} own piece being moved
    this.tool = '';         // Measure kind in use, '' = move the pieces
    this.measure = null;    // own ruler or area {k, x0, y0, x1, y1}
    this.remote = {};       // the others' ones: id -> {who, m, until}
    this.tap = null;        // where the finger went down
    this.pending = null;    // {ref, x, y} move sent, waiting for the master
    this.fx = [];           // actions being animated: {ev, at}
    this.slide = {};        // ref -> {x, y, at}: pieces on their way
    this.ink = [];          // free drawing: {c, p: [x, y, x, y...]}
    this.inkMap = '';       // the map it belongs to
    this.sent = [];         // own strokes on their way to the master
    this.stroke = null;     // own stroke being drawn
    this.tint = 0;
    this.marks = [];        // places pointed at: {who, x, y, c, at}
    var self = this;
    canvas.style.touchAction = 'none';
    canvas.addEventListener('pointerdown', function (e) { self._down(e); });
    canvas.addEventListener('pointermove', function (e) { self._move(e); });
    canvas.addEventListener('pointerup', function (e) { self._up(e); });
    canvas.addEventListener('pointercancel', function (e) { self._up(e); });
    canvas.addEventListener('wheel', function (e) {
      e.preventDefault();
      var r = canvas.getBoundingClientRect();
      self.zoomBy(e.deltaY < 0 ? 1.12 : 1 / 1.12, e.clientX - r.left, e.clientY - r.top);
    }, { passive: false });
    window.addEventListener('resize', function () { self.resize(); if (!self.opts.onMove) self.fit(); });
  }

  MapView.prototype.set = function (map) {
    var self = this;
    if (!map) { this.map = null; this.draw(); return; }
    var newMap = !this.map || this.map.id !== map.id, was = {};
    if (!newMap && !calm) (this.map.tokens || []).forEach(function (t) { was[t.ref] = t; });
    if (newMap) { this.fx = []; this.slide = {}; this.marks = []; this.sent = []; this.stroke = null; }
    this.map = map;
    (map.tokens || []).forEach(function (t) {
      var o = was[t.ref];
      if (o && (o.x !== t.x || o.y !== t.y) && !(self.pending && self.pending.ref === t.ref)) self.slide[t.ref] = { x: o.x, y: o.y, at: Date.now() };
    });
    this._tick();
    if (this.pending) {
      // the master answered: drop the optimistic position
      var t = this._tok(this.pending.ref);
      if (!t || (t.x === this.pending.x && t.y === this.pending.y) || Date.now() - this.pending.t > 3000) this.pending = null;
    }
    if (newMap) { this.fitNext = true; this.remote = {}; this.setMeasure(null); }
    if (map.url !== this.url) {
      this.url = map.url;
      var im = new Image();
      im.onload = function () { if (self.url === map.url) { self.img = im; if (self.fitNext) self.fit(); self.draw(); } };
      im.src = map.url + '?v=' + encodeURIComponent(map.id);
      this.img = null;
    }
    if (this.fitNext && this.img) this.fit();
    this.draw();
  };

  // An action to show: {k, t, name, x, y, area, hits}
  MapView.prototype.animate = function (ev) {
    if (!this.map) return;
    var last = this.fx[this.fx.length - 1], now = Date.now();
    this.fx.push({ ev: ev, at: last ? Math.max(now, last.at + GAP_MS) : now });
    if (this.fx.length > 8) this.fx.shift();
    this._tick();
  };

  // Redraws while something moves.
  MapView.prototype._tick = function () {
    var self = this;
    if (this.ticking || !(this.fx.length || this.marks.length || Object.keys(this.slide).length)) return;
    this.ticking = true;
    requestAnimationFrame(function () { self.ticking = false; self.draw(); self._tick(); });
  };

  MapView.prototype._slid = function (t) {
    var s = this.slide[t.ref], k = s ? (Date.now() - s.at) / SLIDE_MS : 1;
    if (k >= 1) { delete this.slide[t.ref]; return t; }
    k = out(k);
    return { x: s.x + (t.x - s.x) * k, y: s.y + (t.y - s.y) * k };
  };

  MapView.prototype._effects = function (c) {
    var self = this, now = Date.now(), ctx = this.ctx;
    this.fx = this.fx.filter(function (f) { return now < f.at + (LAND[f.ev.k] || 200) + NUMBERS_MS; });
    ctx.save();
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    this.fx.forEach(function (f) { if (now >= f.at) self._effect(f.ev, now - f.at, c); });
    ctx.restore();
  };

  MapView.prototype._effect = function (ev, ms, c) {
    var ctx = this.ctx, self = this, land = LAND[ev.k] || 200, seen = ev.x >= 0;
    var go = calm ? 1 : Math.min(1, ms / land), after = Math.max(0, Math.min(1, (ms - land) / 450)), left = 1 - after;
    var col = ev.k === 'heal' ? '#6fe08a' : ev.k === 'aura' ? '#ffe9b0' : dmgColor(ev.t), from = this._center(ev.x, ev.y);
    function line(a, b, color, w, alpha) { ctx.globalAlpha = alpha; ctx.strokeStyle = color; ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke(); }
    if (ev.k === 'burst' && ev.area && ev.area.k && after < 1) {
      var m = ev.area, a = this._px({ x: m.x0, y: m.y0 }), grow = out(go);
      ctx.fillStyle = ctx.strokeStyle = col;
      ctx.beginPath();
      if (m.k === 'circle') ctx.arc(a.x, a.y, Math.hypot(m.x1 - m.x0, m.y1 - m.y0) * c * grow, 0, Math.PI * 2);
      else { Measure.outline(m).forEach(function (o) { var p = self._px(o); ctx.lineTo(a.x + (p.x - a.x) * grow, a.y + (p.y - a.y) * grow); }); ctx.closePath(); }
      ctx.globalAlpha = 0.5 * left; ctx.fill();
      ctx.globalAlpha = left; ctx.lineWidth = 4; ctx.stroke();
    }
    var done = {}, stack = {};
    (ev.hits || []).forEach(function (h) {
      if (h.x < 0) return;
      var big = ((h.s || 1) - 1) / 2;
      var p = self._center(h.x, h.y), d = Math.hypot(p.x - from.x, p.y - from.y);
      var way = seen && d > 0 ? { x: (p.x - from.x) / d, y: (p.y - from.y) / d } : { x: 0.7, y: -0.7 };
      var tip = { x: from.x + (p.x - from.x) * go, y: from.y + (p.y - from.y) * go };
      if (!done[h.ref]) {
        done[h.ref] = 1;
        if (ev.k === 'slash' && after < 1) {
          var ang = Math.atan2(way.y, way.x) - Math.PI / 2 - 0.2;
          ctx.globalAlpha = left; ctx.strokeStyle = col; ctx.lineWidth = Math.max(3, c * 0.11 * (1 - after * 0.6));
          ctx.beginPath(); ctx.arc(p.x - way.x * c * 0.35, p.y - way.y * c * 0.35, c * 0.62, ang, ang + go * 2.2); ctx.stroke();
        } else if (ev.k === 'shot' && seen && go < 1) {
          var tail = { x: tip.x - way.x * c * 0.7, y: tip.y - way.y * c * 0.7 };
          line(tail, tip, '#000', 6, 0.6); line(tail, tip, col, 3, 1);
          ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(tip.x, tip.y, Math.max(3, c * 0.07), 0, Math.PI * 2); ctx.fill();
        } else if (ev.k === 'ray' && seen && after < 1 && d > 0) {
          line(from, tip, col, Math.max(8, c * 0.26), 0.35 * left); line(from, tip, col, Math.max(3, c * 0.1), left); line(from, tip, '#fff', Math.max(1.5, c * 0.03), 0.9 * left);
        }
        if (go >= 1 && after < 1 && h.r !== 'miss' && h.r !== 'save') {
          ctx.globalAlpha = left; ctx.strokeStyle = col; ctx.lineWidth = Math.max(2, c * 0.1 * left);
          ctx.beginPath(); ctx.arc(p.x, p.y, c * (0.45 + big + (calm ? 0.1 : 0.5 * after)), 0, Math.PI * 2); ctx.stroke();
          if (!calm && (h.r === 'dmg' || h.r === 'crit')) { ctx.globalAlpha = 0.55 * left; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(p.x, p.y, c * (0.42 + big), 0, Math.PI * 2); ctx.fill(); }
        }
      }
      var l = hitLabel(h);
      if (ms < land || !l[0]) return;
      var n = stack[h.ref] = (stack[h.ref] || 0) + 1, t = (ms - land) / NUMBERS_MS;
      var fs = h.n ? Math.max(20, Math.min(44, c * (l[2] ? 0.62 : 0.46))) : Math.max(13, Math.min(24, c * 0.3));
      var y = p.y - c * (0.45 + 0.5 * (calm ? 1 : out(t))) + (n - 1) * fs * 1.05;
      ctx.globalAlpha = Math.max(0, Math.min(1, (1 - t) * 3));
      ctx.font = 'bold ' + Math.round(fs) + 'px sans-serif'; ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic';
      ctx.strokeStyle = '#000'; ctx.lineWidth = Math.max(4, fs / 5); ctx.strokeText(l[0], p.x, y);
      ctx.fillStyle = l[1]; ctx.fillText(l[0], p.x, y);
    });
    ctx.globalAlpha = 1;
  };

  MapView.prototype.setTool = function (k) {
    this.tool = k;
    this.setMeasure(null);
    this.draw();
  };

  MapView.prototype.setMeasure = function (m) {
    var had = !!this.measure;
    this.measure = m;
    if ((m || had) && this.opts.onMeasure) this.opts.onMeasure(m);
  };

  // A ruler or an area drawn by the master or by another player.
  MapView.prototype.setRemote = function (id, who, m) {
    var self = this;
    if (m && m.k) {
      this.remote[id] = { who: who, m: m, until: Date.now() + REMOTE_MS };
      setTimeout(function () { self.draw(); }, REMOTE_MS + 100);
    } else delete this.remote[id];
    this.draw();
  };

  MapView.prototype.setInk = function (mapId, l) {
    this.inkMap = mapId; this.ink = l || []; this.sent = [];
    this.draw();
  };

  // A place somebody points at. The master's brings the map there.
  MapView.prototype.mark = function (m) {
    if (!this.map) return;
    this.marks.push({ who: m.who, x: m.x, y: m.y, c: TINTS[m.c] || TINTS[0], at: Date.now() });
    if (this.marks.length > 8) this.marks.shift();
    var r = this.c.getBoundingClientRect(), p = this._px(m);
    if (m.go && r.width > 2 && !this.drag && !this.stroke && !this.drawing && (p.x < 20 || p.y < 20 || p.x > r.width - 20 || p.y > r.height - 20)) {
      this.pan.x += r.width / 2 - p.x; this.pan.y += r.height / 2 - p.y;
    }
    this.draw();
    this._tick();
  };

  MapView.prototype._point = function (p) {
    var b = this._board(p), m = this.map;
    function fit(v, top) { return Math.round(Math.max(0, Math.min(top, v)) * 100) / 100; }
    return { x: fit(b.x, m.cols), y: fit(b.y, m.rows) };
  };

  MapView.prototype._strokeTo = function (p) {
    var b = this._point(p), s = this.stroke, k = s.length;
    if (k && Math.hypot(b.x - s[k - 2], b.y - s[k - 1]) < INK_STEP) return;
    s.push(b.x, b.y);
    if (s.length >= INK_MAX) { this._strokeEnd(); this.stroke = [b.x, b.y]; }
  };

  MapView.prototype._strokeEnd = function () {
    var s = this.stroke;
    this.stroke = null;
    if (s && s.length && this.opts.onInk && this.opts.onInk(this.tint, s)) this.sent.push({ c: this.tint, p: s });
  };

  MapView.prototype._ink = function (c) {
    var self = this, ctx = this.ctx, l = (this.inkMap === this.map.id ? this.ink : []).concat(this.sent);
    if (this.stroke) l.push({ c: this.tint, p: this.stroke });
    var w = Math.max(3, c * 0.1);
    ctx.save();
    ctx.lineCap = ctx.lineJoin = 'round';
    l.forEach(function (s) {
      ctx.beginPath();
      for (var i = 0; i < s.p.length; i += 2) { var q = self._px({ x: s.p[i], y: s.p[i + 1] }); if (i) ctx.lineTo(q.x, q.y); else ctx.moveTo(q.x, q.y); }
      if (s.p.length === 2) ctx.lineTo(q.x + 0.1, q.y);
      ctx.strokeStyle = 'rgba(0,0,0,0.55)'; ctx.lineWidth = w + 3; ctx.stroke();
      ctx.strokeStyle = TINTS[s.c] || TINTS[0]; ctx.lineWidth = w; ctx.stroke();
    });
    ctx.restore();
  };

  MapView.prototype._marks = function (c) {
    var self = this, ctx = this.ctx, now = Date.now(), r = Math.max(c, 34), W = this.c.width / (window.devicePixelRatio || 1);
    this.marks = this.marks.filter(function (k) { return now - k.at < MARK_MS; });
    ctx.save();
    this.marks.forEach(function (k) {
      var p = self._px(k), t = now - k.at, fade = Math.max(0, Math.min(1, (MARK_MS - t) / 600));
      ctx.strokeStyle = k.c; ctx.lineWidth = 4;
      for (var i = 0; i < 2; i++) {
        var g = calm ? 0.35 + i * 0.35 : (t / 1100 + i * 0.5) % 1;
        ctx.globalAlpha = (1 - g) * fade; ctx.beginPath(); ctx.arc(p.x, p.y, r * (0.2 + 1.1 * g), 0, Math.PI * 2); ctx.stroke();
      }
      ctx.globalAlpha = fade;
      ctx.fillStyle = 'rgba(0,0,0,0.6)'; ctx.beginPath(); ctx.arc(p.x, p.y, r * 0.2, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = k.c; ctx.beginPath(); ctx.arc(p.x, p.y, r * 0.15, 0, Math.PI * 2); ctx.fill();
      if (!k.who) return;
      ctx.font = 'bold 16px sans-serif'; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
      var w = ctx.measureText(k.who).width + 14, x = Math.max(2, Math.min(W - w - 2, p.x - w / 2)), y = Math.max(2, p.y - r - 28);
      ctx.fillStyle = 'rgba(0,0,0,0.75)'; ctx.fillRect(x, y, w, 24);
      ctx.fillStyle = '#fff'; ctx.fillText(k.who, x + 7, y + 13);
    });
    ctx.restore();
  };

  // Doors: a leaf across the opening when shut, against its post when open.
  // Same drawing as in scripts/tab_map.gd.
  MapView.prototype._doors = function (c) {
    var self = this, ctx = this.ctx, d = this.map.doors || {}, on = wallSet(this.map) || {};
    Object.keys(d).forEach(function (k) {
      var q = k.split(','), x = +q[0], y = +q[1], n = 0;
      [[1, 0, -1], [-1, 0, -1], [0, 1, 1], [0, -1, 1]].forEach(function (o) { var j = (x + o[0]) + ',' + (y + o[1]); if (on[j] || j in d) n += o[2]; });
      var up = n > 0, along = 0.5, thick = 0.15, a0 = -along, a1 = along;
      if (d[k]) {
        // the second leaf of a wide door turns the other way
        var post = ((up ? x + ',' + (y - 1) : (x - 1) + ',' + y) in d) ? 0.42 : -0.42;
        a0 = post - 0.08; a1 = post + 0.08; thick = 0.5;
      }
      var a = self._px(up ? { x: x + 0.5 - thick, y: y + 0.5 + a0 } : { x: x + 0.5 + a0, y: y + 0.5 - thick });
      var b = self._px(up ? { x: x + 0.5 + thick, y: y + 0.5 + a1 } : { x: x + 0.5 + a1, y: y + 0.5 + thick });
      ctx.fillStyle = '#8c5421'; ctx.fillRect(a.x, a.y, b.x - a.x, b.y - a.y);
      ctx.strokeStyle = '#facc66'; ctx.lineWidth = 2; ctx.strokeRect(a.x, a.y, b.x - a.x, b.y - a.y);
    });
  };

  // The door under a finger, or near it when the squares are small.
  MapView.prototype._doorAt = function (p) {
    var self = this, best = null, far = Math.max(this.map.cell * this.zoom * 0.7, 20);
    Object.keys(this.map.doors || {}).forEach(function (k) {
      var q = k.split(','), o = self._center(+q[0], +q[1]), d = Math.hypot(o.x - p.x, o.y - p.y);
      if (d < far) { far = d; best = { x: +q[0], y: +q[1] }; }
    });
    return best;
  };

  // Names of the pieces an area takes.
  MapView.prototype.caught = function (m) {
    var cells = Measure.on(this.map, m).cells;
    return ((this.map && this.map.tokens) || []).filter(function (t) { return takes(cells, t); }).map(function (t) { return t.name; });
  };

  // The own area, when there is one: {name, m, refs of the pieces it takes}.
  MapView.prototype.area = function () {
    var m = this.measure;
    if (!m || m.k === 'line' || !this.map) return null;
    var a = Measure.on(this.map, m);
    return { name: Measure.NAMES[m.k], m: a.m, refs: (this.map.tokens || []).filter(function (t) { return takes(a.cells, t); }).map(function (t) { return t.ref; }) };
  };

  // Metres between the own piece and another one, or null.
  MapView.prototype.distance = function (t) {
    var me = ((this.map && this.map.tokens) || []).filter(function (o) { return o.me; })[0];
    return me && t !== me ? 1.5 * gap(me, t) : null;
  };

  MapView.prototype._tok = function (ref) {
    var ts = (this.map && this.map.tokens) || [];
    for (var i = 0; i < ts.length; i++) if (ts[i].ref === ref) return ts[i];
    return null;
  };

  MapView.prototype.resize = function () {
    var r = this.c.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    if (r.width < 2) return;
    var w = Math.round(r.width * dpr), h = Math.round(r.height * dpr);
    if (this.c.width !== w || this.c.height !== h) { this.c.width = w; this.c.height = h; }
    if (this.fitNext) this.fit();
    this.draw();
  };

  MapView.prototype.fit = function () {
    var m = this.map, r = this.c.getBoundingClientRect();
    if (!m || r.width < 2) return;
    this.fitNext = false;
    this.zoom = Math.min(r.width / m.w, r.height / m.h);
    this.pan = { x: (r.width - m.w * this.zoom) / 2, y: (r.height - m.h * this.zoom) / 2 };
    this.draw();
  };

  // Shows the own piece in the middle, close enough to tap squares.
  MapView.prototype.focusMe = function () {
    var m = this.map, r = this.c.getBoundingClientRect(), me = null;
    if (!m) return;
    (m.tokens || []).forEach(function (t) { if (t.me) me = t; });
    if (!me) { this.fit(); return; }
    this.zoom = Math.max(this.zoom, 56 / m.cell);
    var p = this._mid(me);
    this.pan.x += r.width / 2 - p.x; this.pan.y += r.height / 2 - p.y;
    this.draw();
  };

  MapView.prototype.zoomBy = function (f, x, y) {
    var r = this.c.getBoundingClientRect();
    if (x === undefined) { x = r.width / 2; y = r.height / 2; }
    var nz = Math.max(0.03, Math.min(8, this.zoom * f));
    this.pan.x = x - (x - this.pan.x) * (nz / this.zoom);
    this.pan.y = y - (y - this.pan.y) * (nz / this.zoom);
    this.zoom = nz;
    this.draw();
  };

  MapView.prototype._center = function (x, y) {
    var m = this.map;
    return { x: this.pan.x + (m.ox + (x + 0.5) * m.cell) * this.zoom, y: this.pan.y + (m.oy + (y + 0.5) * m.cell) * this.zoom };
  };

  // Middle of a piece on the canvas.
  MapView.prototype._mid = function (t) { return this._center(t.x + (side(t) - 1) / 2, t.y + (side(t) - 1) / 2); };

  // Top-left square of a piece held by its middle at that point.
  MapView.prototype._drop = function (t, p) {
    var b = this._board(p), h = (side(t) - 1) / 2;
    return { x: Math.floor(b.x - h), y: Math.floor(b.y - h), s: side(t) };
  };
  function onBoard(m, q) { return q.x >= 0 && q.y >= 0 && q.x + side(q) <= m.cols && q.y + side(q) <= m.rows; }

  MapView.prototype._square = function (px, py) {
    var m = this.map;
    return { x: Math.floor(((px - this.pan.x) / this.zoom - m.ox) / m.cell), y: Math.floor(((py - this.pan.y) / this.zoom - m.oy) / m.cell) };
  };

  // Point of the canvas in squares from the corner of the grid.
  MapView.prototype._board = function (p) {
    var m = this.map;
    return { x: ((p.x - this.pan.x) / this.zoom - m.ox) / m.cell, y: ((p.y - this.pan.y) / this.zoom - m.oy) / m.cell };
  };

  MapView.prototype._px = function (b) {
    var m = this.map;
    return { x: this.pan.x + (m.ox + b.x * m.cell) * this.zoom, y: this.pan.y + (m.oy + b.y * m.cell) * this.zoom };
  };

  MapView.prototype._pos = function (e) {
    var r = this.c.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  };

  MapView.prototype._down = function (e) {
    if (!this.map) return;
    this.c.setPointerCapture(e.pointerId);
    var p = this._pos(e);
    this.pointers[e.pointerId] = p;
    var ids = Object.keys(this.pointers);
    this.tap = ids.length === 1 ? p : null;
    clearTimeout(this.hold);
    if (ids.length === 1 && this.tool === 'mark') {
      if (this.opts.onMark) this.opts.onMark(this._point(p));
    } else if (ids.length === 1 && this.tool === 'ink') {
      this.stroke = [];
      this._strokeTo(p);
    } else if (ids.length === 1 && this.tool) {
      var b = this._board(p), s = Measure.snapStart(this.tool, b.x, b.y);
      this.drawing = { k: this.tool, x0: s.x, y0: s.y };
    } else if (ids.length === 1 && this.opts.onMove) {
      // a touch on the own piece starts moving it
      var ts = this.map.tokens || [], r = this.map.cell * this.zoom * 0.5;
      for (var i = 0; i < ts.length; i++) {
        if (!ts[i].me) continue;
        var c = this._mid(ts[i]);
        if (Math.hypot(c.x - p.x, c.y - p.y) <= Math.max(r * side(ts[i]), 22)) { this.drag = { ref: ts[i].ref, x: p.x, y: p.y }; break; }
      }
    }
    if (ids.length === 2) { this.drag = null; this.drawing = null; this.stroke = null; }
    // a finger held still on the map points at that place
    var self = this;
    if (ids.length === 1 && !this.tool && !this.drag && this.opts.onMark) this.hold = setTimeout(function () {
      if (self.tap === p && self.map) { self.tap = null; self.opts.onMark(self._point(p)); }
    }, HOLD_MS);
    this.draw();
  };

  MapView.prototype._move = function (e) {
    if (!this.pointers[e.pointerId]) return;
    var p = this._pos(e), old = this.pointers[e.pointerId];
    var ids = Object.keys(this.pointers);
    if (ids.length === 2) {
      var other = this.pointers[ids[0] == e.pointerId ? ids[1] : ids[0]];
      var d0 = Math.hypot(old.x - other.x, old.y - other.y), d1 = Math.hypot(p.x - other.x, p.y - other.y);
      if (d0 > 10) this.zoomBy(d1 / d0, (p.x + other.x) / 2, (p.y + other.y) / 2);
      this.pan.x += (p.x - old.x) / 2; this.pan.y += (p.y - old.y) / 2;
    } else if (this.stroke) {
      this._strokeTo(p);
    } else if (this.drawing) {
      var b = this._board(p), e1 = Measure.snapEnd(this.tool, b.x, b.y), d = this.drawing;
      this.setMeasure({ k: d.k, x0: d.x0, y0: d.y0, x1: e1.x, y1: e1.y });
    } else if (this.drag) {
      this.drag.x = p.x; this.drag.y = p.y;
    } else {
      this.pan.x += p.x - old.x; this.pan.y += p.y - old.y;
    }
    this.pointers[e.pointerId] = p;
    if (this.tap && Math.hypot(p.x - this.tap.x, p.y - this.tap.y) >= 8) this.tap = null;
    this.draw();
  };

  MapView.prototype._up = function (e) {
    if (!this.pointers[e.pointerId]) return;
    var p = this._pos(e);
    delete this.pointers[e.pointerId];
    this.drawing = null;
    clearTimeout(this.hold);
    if (e.type === 'pointercancel') this.stroke = null;
    this._strokeEnd();
    if (!this.map) return;
    // a tap on a piece: who it is and how far; on a door: open or shut
    var tapped = this.tap && Math.hypot(p.x - this.tap.x, p.y - this.tap.y) < 8;
    if (tapped) this.drag = null;  // the own piece may be under the finger too: it stays where it is
    if (!this.tool && tapped && this.opts.onPoint && this.opts.onPoint(this._board(p))) { this.drag = null; this.draw(); return; }
    if (!this.tool && this.opts.onTap && tapped) {
      var hit = this._square(p.x, p.y);
      var on = (this.map.tokens || []).filter(function (o) { return gap(o, hit) === 0; })[0];
      var door = on ? null : this._doorAt(p);
      if (on) this.opts.onTap(on, this.distance(on));
      else if (door && this.opts.onDoor) this.opts.onDoor(door);
    }
    if (this.drag) {
      var m = this.map, t = this._tok(this.drag.ref), sq = t && this._drop(t, p);
      this.drag = null;
      if (t && (sq.x !== t.x || sq.y !== t.y) && onBoard(m, sq)) {
        var busy = (m.tokens || []).some(function (o) { return o !== t && gap(o, sq) === 0; });
        if (busy) { if (this.opts.onBusy) this.opts.onBusy(); }
        else { this.pending = { ref: t.ref, x: sq.x, y: sq.y, t: Date.now() }; this.opts.onMove(sq.x, sq.y); }
      }
    }
    this.draw();
  };

  MapView.prototype._avatar = function (key) {
    if (!key) return null;
    var a = this.avatars[key], self = this;
    if (!a) {
      a = this.avatars[key] = new Image();
      a.onload = function () { self.draw(); };
      a.src = '/img/' + key + '.jpg';
    }
    return a.complete && a.naturalWidth ? a : null;
  };

  MapView.prototype.draw = function () {
    var ctx = this.ctx, dpr = window.devicePixelRatio || 1, W = this.c.width / dpr, H = this.c.height / dpr, m = this.map;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = '#0a0d11';
    ctx.fillRect(0, 0, W, H);
    if (!m) return;
    var z = this.zoom, c = m.cell * z, ox = this.pan.x + m.ox * z, oy = this.pan.y + m.oy * z;
    if (this.img) ctx.drawImage(this.img, this.pan.x, this.pan.y, m.w * z, m.h * z);
    else { ctx.fillStyle = '#9aabbb'; ctx.font = '16px sans-serif'; ctx.fillText('Carico la mappa...', 16, 28); }
    if (m.grid) {
      ctx.strokeStyle = 'rgba(0,0,0,0.45)'; ctx.lineWidth = 1;
      ctx.beginPath();
      for (var i = 0; i <= m.cols; i++) { ctx.moveTo(ox + i * c, oy); ctx.lineTo(ox + i * c, oy + m.rows * c); }
      for (var j = 0; j <= m.rows; j++) { ctx.moveTo(ox, oy + j * c); ctx.lineTo(ox + m.cols * c, oy + j * c); }
      ctx.stroke();
    }
    // walls (red), low obstacles (yellow), trees and pillars (green), chasms (blue): faint, plain while measuring
    var strong = this.tool ? 0.8 : 0.35;
    [['walls', '230,70,50'], ['low', '250,190,60'], ['tall', '90,205,90'], ['gaps', '90,140,255']].forEach(function (g) {
      ctx.strokeStyle = 'rgba(' + g[1] + ',' + strong + ')'; ctx.lineWidth = 1.5;
      (m[g[0]] || []).forEach(function (k) { if (g[0] === 'walls' && k in (m.doors || {})) return; var q = k.split(','); ctx.strokeRect(ox + q[0] * c + 1.5, oy + q[1] * c + 1.5, c - 3, c - 3); });
    });
    this._doors(c);
    // difficult terrain: brown hatching
    (m.difficult || []).forEach(function (k) {
      var q = String(k).split(','), X = ox + (+q[0]) * c, Y = oy + (+q[1]) * c;
      ctx.fillStyle = 'rgba(110,60,15,0.25)'; ctx.fillRect(X, Y, c, c);
      ctx.strokeStyle = 'rgba(60,28,5,0.55)'; ctx.lineWidth = 1; ctx.beginPath();
      for (var s = 1; s <= 3; s++) { ctx.moveTo(X + s * c / 3, Y); ctx.lineTo(X, Y + s * c / 3); }
      for (var s2 = 1; s2 < 3; s2++) { ctx.moveTo(X + c, Y + s2 * c / 3); ctx.lineTo(X + s2 * c / 3, Y + c); }
      ctx.stroke();
    });
    this._zones(c);
    this._fog(ox, oy, c);
    this._ink(c);
    var self = this, ts = (m.tokens || []).slice();
    // own turn: the squares still in reach (for a big piece, all the ones it would cover)
    var reach = {}, green = {}, mine = ts.filter(function (t) { return t.me; })[0];
    ctx.fillStyle = 'rgba(80,200,120,0.22)';
    (m.reach || []).forEach(function (k) {
      var q = k.split(',');
      reach[k] = 1;
      squaresOf({ x: +q[0], y: +q[1], s: mine && mine.s }).forEach(function (g) { green[g] = 1; });
    });
    Object.keys(green).forEach(function (k) {
      var q = k.split(',');
      ctx.fillRect(ox + q[0] * c + 1, oy + q[1] * c + 1, c - 2, c - 2);
    });
    // pieces: the own one is drawn last (on top)
    ts.sort(function (a, b) { return (a.me ? 1 : 0) - (b.me ? 1 : 0); });
    ts.forEach(function (t) {
      var at = self._slid(t), x = at.x, y = at.y;
      if (self.pending && self.pending.ref === t.ref) { x = self.pending.x; y = self.pending.y; }
      var n = side(t), p = self._mid({ x: x, y: y, s: n });
      if (self.drag && self.drag.ref === t.ref) {
        var sq = self._drop(t, self.drag);
        if (onBoard(m, sq)) {
          ctx.fillStyle = 'rgba(255,122,69,0.4)';
          ctx.fillRect(ox + sq.x * c, oy + sq.y * c, c * n, c * n);
        }
        // lifted above the finger so it stays visible
        p = { x: self.drag.x, y: self.drag.y - Math.max(0, 30 - c * 0.3) };
      }
      self._piece(t, p.x, p.y, Math.max(6, c * (n / 2 - 0.08)));
      if (self.drag && self.drag.ref === t.ref && (sq.x !== t.x || sq.y !== t.y)) {
        var far = (m.reach || []).length && !reach[sq.x + ',' + sq.y];
        self._shape({ k: 'line', x0: t.x + n / 2, y0: t.y + n / 2, x1: sq.x + n / 2, y1: sq.y + n / 2 }, far ? '#ff5470' : '#ff7a45', far ? 'Troppo lontano' : '', 46);
      }
    });
    Object.keys(this.remote).forEach(function (id) {
      var r = self.remote[id];
      if (Date.now() > r.until) delete self.remote[id];
      else self._shape(r.m, '#66ccff', r.who, 0);
    });
    if (this.measure) this._shape(this.measure, '#ff7a45', '', this.drawing ? 34 : 0);
    if (this.fx.length) this._effects(c);
    if (this.marks.length) this._marks(c);
  };

  // Limited sight: black where nobody has been, dark on what is only remembered,
  // a veil on dim light. Four dots a square, so that the edges are soft without
  // showing the square beyond.
  var VEIL = { 0: 255, 1: 158, 2: 76, 3: 0 };
  MapView.prototype._fog = function (ox, oy, c) {
    var m = this.map, f = m.fog, w = m.cols + 2, h = m.rows + 2;
    if (!f) return;
    if (this.fogKey !== m.id + f) {
      this.fogKey = m.id + f;
      var a = document.createElement('canvas'), b = document.createElement('canvas'), im;
      a.width = w; a.height = h; b.width = w * 4; b.height = h * 4;
      im = a.getContext('2d').createImageData(w, h);
      for (var y = 0; y < h; y++) for (var x = 0; x < w; x++) {
        var k = f.charAt(Math.max(0, Math.min(m.rows - 1, y - 1)) * m.cols + Math.max(0, Math.min(m.cols - 1, x - 1))), i = 4 * (y * w + x);
        im.data[i] = 5; im.data[i + 1] = 4; im.data[i + 2] = 8; im.data[i + 3] = VEIL[k];
      }
      a.getContext('2d').putImageData(im, 0, 0);
      var g = b.getContext('2d');
      g.imageSmoothingEnabled = false;
      g.drawImage(a, 0, 0, w * 4, h * 4);
      this.fogImg = b;
    }
    this.ctx.imageSmoothingEnabled = true;
    this.ctx.drawImage(this.fogImg, ox - c, oy - c, w * c, h * c);
  };

  // One ruler or area with its size; `lift` keeps the label above the finger.
  MapView.prototype._shape = function (s, col, who, lift) {
    var ctx = this.ctx, m = this.map, c = m.cell * this.zoom, self = this, ar = Measure.on(m, s);
    var a = this._px({ x: s.x0, y: s.y0 }), b = this._px({ x: s.x1, y: s.y1 });
    ctx.save();
    ctx.globalAlpha = 0.28; ctx.fillStyle = col;
    Object.keys(ar.cells).forEach(function (k) {
      var q = k.split(',');
      if (q[0] >= 0 && q[1] >= 0 && q[0] < m.cols && q[1] < m.rows) { var p = self._px({ x: +q[0], y: +q[1] }); ctx.fillRect(p.x, p.y, c, c); }
    });
    ctx.globalAlpha = 1; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
    ctx.beginPath();
    if (s.k === 'line') { ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); }
    else if (s.k === 'circle') ctx.arc(a.x, a.y, ar.len * c, 0, Math.PI * 2);
    else {
      Measure.outline(s).forEach(function (o, i) { var p = self._px(o); if (i) ctx.lineTo(p.x, p.y); else ctx.moveTo(p.x, p.y); });
      ctx.closePath();
    }
    ctx.strokeStyle = 'rgba(0,0,0,0.6)'; ctx.lineWidth = 6; ctx.stroke();
    ctx.strokeStyle = col; ctx.lineWidth = 3; ctx.stroke();
    ctx.strokeStyle = '#ff5470'; ctx.lineWidth = 4;
    (m.tokens || []).forEach(function (t) {
      if (!takes(ar.cells, t)) return;
      var p = self._mid(t);
      ctx.beginPath(); ctx.arc(p.x, p.y, Math.max(8, c * 0.5 * side(t)), 0, Math.PI * 2); ctx.stroke();
    });
    var txt = (who ? who + ': ' : '') + Measure.metres(ar.m), dpr = window.devicePixelRatio || 1;
    ctx.font = 'bold 17px sans-serif'; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    var w = ctx.measureText(txt).width + 14;
    var x = Math.max(2, Math.min(this.c.width / dpr - w - 2, b.x - w / 2)), y = Math.max(2, Math.min(this.c.height / dpr - 28, b.y - 34 - lift));
    ctx.fillStyle = 'rgba(0,0,0,0.8)'; ctx.fillRect(x, y, w, 26);
    ctx.fillStyle = '#fff'; ctx.fillText(txt, x + 7, y + 14);
    ctx.restore();
  };

  // What a spell left on the ground: its squares, an edge around them all, its name.
  var KINDS = { dark: '#7d5cff', fog: '#c3ced9', silence: '#58b4ff', wall: '#ffc24b' };
  MapView.prototype._zones = function (c) {
    var ctx = this.ctx, self = this;
    (this.map.zones || []).forEach(function (z) {
      var on = {}, col = KINDS[z.k] || COLORS[z.t] || '#a994ff', top = null;
      z.cells.forEach(function (k) { on[k] = 1; });
      ctx.save(); ctx.strokeStyle = col; ctx.fillStyle = col; ctx.lineWidth = Math.max(2, c * 0.05);
      ctx.globalAlpha = z.k === 'fog' ? 0.5 : (z.k === 'dark' ? 0.45 : 0.26);
      z.cells.forEach(function (k) { var q = k.split(','), p = self._px({ x: +q[0], y: +q[1] }); ctx.fillRect(p.x, p.y, c, c); if (!top || p.y < top.y || (p.y === top.y && p.x < top.x)) top = p; });
      ctx.globalAlpha = 0.95; ctx.beginPath();
      z.cells.forEach(function (k) {
        var q = k.split(','), x = +q[0], y = +q[1], p = self._px({ x: x, y: y });
        if (!on[x + ',' + (y - 1)]) { ctx.moveTo(p.x, p.y); ctx.lineTo(p.x + c, p.y); }
        if (!on[x + ',' + (y + 1)]) { ctx.moveTo(p.x, p.y + c); ctx.lineTo(p.x + c, p.y + c); }
        if (!on[(x - 1) + ',' + y]) { ctx.moveTo(p.x, p.y); ctx.lineTo(p.x, p.y + c); }
        if (!on[(x + 1) + ',' + y]) { ctx.moveTo(p.x + c, p.y); ctx.lineTo(p.x + c, p.y + c); }
      });
      ctx.stroke();
      if (top && c > 14) {
        ctx.font = '600 13px sans-serif'; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
        var w = ctx.measureText(z.name).width + 10;
        ctx.fillStyle = 'rgba(10,13,17,0.85)'; ctx.fillRect(top.x, top.y - 20, w, 19);
        ctx.fillStyle = '#fff'; ctx.fillText(z.name, top.x + 5, top.y - 10);
      }
      ctx.restore();
    });
  };

  MapView.prototype._piece = function (t, x, y, r) {
    if (t.away) this.ctx.globalAlpha = 0.35;  // out of this world for now
    this._disc(t, x, y, r);
    this.ctx.globalAlpha = 1;
  };

  MapView.prototype._disc = function (t, x, y, r) {
    var ctx = this.ctx, pc = t.kind === 'pc' || t.ally, down = t.status === 'A terra' || t.status === 'Morto' || t.status === 'Sconfitto';
    ctx.fillStyle = 'rgba(0,0,0,0.45)';
    ctx.beginPath(); ctx.arc(x + r * 0.08, y + r * 0.12, r, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = down ? '#3a4653' : (pc ? '#1f66a8' : '#a32a42');
    ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
    var av = r >= 12 ? this._avatar(t.img) : null;
    if (av) {
      ctx.save(); ctx.beginPath(); ctx.arc(x, y, r * 0.9, 0, Math.PI * 2); ctx.clip();
      ctx.drawImage(av, x - r * 0.9, y - r * 0.9, r * 1.8, r * 1.8);
      if (down) { ctx.fillStyle = 'rgba(0,0,0,0.5)'; ctx.fillRect(x - r, y - r, 2 * r, 2 * r); }
      ctx.restore();
    } else {
      ctx.fillStyle = '#fff';
      ctx.font = 'bold ' + Math.max(8, Math.round(r * 0.8)) + 'px sans-serif';
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(initials(t.name), x, y + 1);
    }
    ctx.lineWidth = Math.max(2, r * 0.1);
    ctx.strokeStyle = down ? '#5b6b7b' : (pc ? '#58b4ff' : '#ff5470');
    ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.stroke();
    if (t.cur) { ctx.lineWidth = Math.max(2.5, r * 0.13); ctx.strokeStyle = '#ff7a45'; ctx.beginPath(); ctx.arc(x, y, r * 1.2, 0, Math.PI * 2); ctx.stroke(); }
    if (t.me) { ctx.lineWidth = 2; ctx.strokeStyle = '#fff'; ctx.setLineDash([4, 3]); ctx.beginPath(); ctx.arc(x, y, r * 1.36, 0, Math.PI * 2); ctx.stroke(); ctx.setLineDash([]); }
    if (down) {
      ctx.strokeStyle = '#ff5470'; ctx.lineWidth = 3;
      ctx.beginPath(); ctx.moveTo(x - r * 0.6, y - r * 0.6); ctx.lineTo(x + r * 0.6, y + r * 0.6);
      ctx.moveTo(x - r * 0.6, y + r * 0.6); ctx.lineTo(x + r * 0.6, y - r * 0.6); ctx.stroke();
    }
  };

  function initials(n) {
    var p = String(n || '?').trim().split(/\s+/);
    var s = p[0].charAt(0).toUpperCase(), last = p[p.length - 1];
    if (p.length > 1) s += /^\d+$/.test(last) ? last : last.charAt(0).toUpperCase();
    else s += p[0].charAt(1) || '';
    return s;
  }

  MapView.hitLabel = hitLabel;
  MapView.TINTS = TINTS;
  global.MapView = MapView;
  global.MapMeasure = Measure;
})(window);
