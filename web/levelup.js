/* Guided level up on the phone: one question per page, a summary, then the
   confirmation. The questions come from the master's computer (LevelUp.plan in
   scripts/level_up.gd); here only the answers are kept. */
(function () {
  'use strict';
  var T = window.T, esc = T.esc, $ = T.$;
  function plain(s) { return String(s).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, ''); }

  window.LevelGuide = function (link, toast) {
    var me = null, plan = null, picks = {}, cls = '', page = '', search = {}, waiting = false, goNext = false, done = null, other = false;

    function open() { return !$('lvlModal').classList.contains('hidden'); }
    function ask() { waiting = true; link.send({ t: 'lvl', cls: cls, picks: picks }); }
    function show() {
      picks = {}; cls = ''; page = ''; search = {}; plan = null; done = null; other = false; goNext = false;
      $('lvlBox').innerHTML = '<p class="dim">Preparo i passi...</p>';
      $('lvlModal').classList.remove('hidden');
      ask();
    }
    function hide() { $('lvlModal').classList.add('hidden'); }

    // pages: class (when there is something to choose), the questions, the summary
    function pages() {
      var p = plan.classes.some(function (c) { return c[0] !== plan.cls && !c[3]; }) ? ['#cls'] : [];
      return p.concat(plan.asks.map(function (a) { return a.key; }), ['#end']);
    }
    function question(key) { return plan.asks.filter(function (a) { return a.key === key; })[0]; }

    function optHtml(a, o) {
      var on = a.sel.indexOf(o[0]) >= 0;
      return '<button class="lopt' + (on ? ' on' : '') + '" data-v="' + esc(o[0]) + '" aria-pressed="' + on + '"' + (o[3] ? ' disabled' : '') + '><b>' + esc(o[1]) + '</b>' +
        (o[2] || o[3] ? '<small>' + esc(o[3] ? (o[3].charAt(0).toUpperCase() + o[3].slice(1)) + (o[2] ? '. ' + o[2] : '') : o[2]) + '</small>' : '') + '</button>';
    }
    function listHtml(a) {
      var q = plain(search[a.key] || ''), h = '', group = '';
      a.opts.forEach(function (o) {
        if (q && plain(o[1] + ' ' + o[2]).indexOf(q) < 0 && a.sel.indexOf(o[0]) < 0) return;
        if (o[4] !== group) { group = o[4]; h += '<h3>' + esc(group) + '</h3>'; }
        h += optHtml(a, o);
      });
      return h || '<p class="dim">Niente con questo nome.</p>';
    }
    function count(a) {
      if (a.n === 1) return a.min === 0 ? 'Facoltativo' : 'Scegline una';
      return 'Scelti ' + a.sel.length + ' di ' + a.n;
    }

    function render() {
      var box = $('lvlBox'), h = '';
      if (done) {
        box.innerHTML = '<div class="lbody"><h2 tabindex="-1">Sei al ' + plan.to + '° livello</h2>' + summary(done.lines, done.gained) + '</div><div class="lbar"><button class="primary" data-go="close">Chiudi</button></div>';
        return;
      }
      if (!plan) return;
      if (!plan.ok) {
        box.innerHTML = '<div class="lbody"><h2>Passaggio di livello</h2><p>' + esc(plan.error) + '</p></div><div class="lbar"><button data-go="close">Chiudi</button></div>';
        return;
      }
      var ps = pages(), i = Math.max(0, ps.indexOf(page));
      page = ps[i];
      var a = question(page);
      h = '<div class="lhead"><span>Livello ' + plan.to + ' · ' + esc(plan.cls_name) + ' ' + plan.cls_lv + '</span><span>' + (i + 1) + ' di ' + ps.length + '</span><button data-go="close" aria-label="Chiudi, i passi si rifanno da capo">Chiudi</button></div>' +
        '<div class="lprog"><i style="width:' + Math.round((i + 1) * 100 / ps.length) + '%"></i></div><div class="lbody">';
      if (page === '#cls') {
        var mine = plan.classes.filter(function (c) { return c[2] > 0; }), rest = plan.classes.filter(function (c) { return c[2] === 0; });
        h += '<h2 tabindex="-1">In quale classe?</h2>' + mine.map(clsHtml).join('') +
          (other || !mine.some(function (c) { return c[0] === plan.cls; }) ? '<h3>Una classe nuova, dal 1° livello</h3>' + rest.map(clsHtml).join('') : '<button data-go="other">Prendi una seconda classe</button>');
      } else if (page === '#end') {
        h += '<h2 tabindex="-1">Riepilogo</h2>' + (plan.missing.length ? '<p class="lwarn">Manca ancora: ' + esc(plan.missing.join(', ')) + '</p>' : '') + summary(plan.lines, plan.gained);
      } else {
        h += '<h2 tabindex="-1">' + esc(a.title) + '</h2>' + (a.note ? '<p class="dim">' + esc(a.note) + '</p>' : '') + '<p class="lcount">' + count(a) + '</p>' +
          (a.opts.length > 14 ? '<input id="lvlSearch" type="search" placeholder="Cerca per nome" aria-label="Cerca per nome" autocomplete="off" value="' + esc(search[a.key] || '') + '">' : '') +
          '<div class="lopts' + (a.opts.length > 10 && !a.opts[0][2] ? ' lgrid' : '') + '" id="lvlOpts">' + listHtml(a) + '</div>';
      }
      h += '</div><div class="lbar">' + (i > 0 ? '<button data-go="back">Indietro</button>' : '') +
        (page === '#end' ? '<button class="primary" data-go="do"' + (plan.missing.length ? ' disabled' : '') + '>Sali al ' + plan.to + '° livello</button>' :
          '<button class="primary" data-go="next">' + (a && a.min === 0 && a.sel.length < a.n ? (a.sel.length ? 'Avanti così' : 'Salta') : 'Avanti') + '</button>') + '</div>';
      box.innerHTML = h;
    }
    function clsHtml(c) {
      var on = c[0] === plan.cls;
      return '<button class="lopt' + (on ? ' on' : '') + '" data-cls="' + c[0] + '" aria-pressed="' + on + '"' + (c[3] ? ' disabled' : '') + '><b>' + esc(c[1]) + (c[2] ? ' ' + c[2] + ', diventa ' + (c[2] + 1) : '') + '</b>' + (c[3] ? '<small>' + esc(c[3].charAt(0).toUpperCase() + c[3].slice(1)) + '</small>' : '') + '</button>';
    }
    function summary(lines, gained) {
      return '<ul class="lsum">' + lines.map(function (l) { return '<li>' + esc(l) + '</li>'; }).join('') + '</ul>' +
        (gained.length ? '<h3>Privilegi nuovi</h3>' + gained.map(function (g) { return '<p class="lgain"><b>' + esc(g.n) + '</b>' + (g.t ? '<br>' + esc(g.t) : '') + '</p>'; }).join('') : '');
    }
    // after a change of page: from the top, with the title read out
    function turn(to) {
      page = to;
      render();
      var t = $('lvlBox').querySelector('h2');
      if (t) t.focus({ preventScroll: true });
    }
    function step(d) {
      var ps = pages(), i = ps.indexOf(page);
      turn(ps[Math.max(0, Math.min(ps.length - 1, i + d))]);
    }

    $('lvlBox').addEventListener('input', function (ev) {
      if (ev.target.id !== 'lvlSearch') return;
      search[page] = ev.target.value;
      $('lvlOpts').innerHTML = listHtml(question(page));
    });
    $('lvlBox').addEventListener('click', function (ev) {
      var b = ev.target.closest('button');
      if (!b) return;
      var go = b.getAttribute('data-go'), v = b.getAttribute('data-v'), c = b.getAttribute('data-cls');
      if (go === 'close') return hide();
      if (go === 'back') return waiting ? null : step(-1);
      if (go === 'other') { other = true; return render(); }
      if (go === 'do') { b.disabled = true; return link.send({ t: 'lvl_do', cls: cls || plan.cls, picks: picks }); }
      if (go === 'next') {
        var a = question(page);
        if (a && a.sel.length < a.min) return toast(a.n === 1 ? 'Prima scegli' : 'Scegline ' + a.n + ', per ora sono ' + a.sel.length);
        if (waiting) { goNext = true; return; }
        return step(1);
      }
      if (c) {
        if (c !== plan.cls) { cls = c; picks = {}; ask(); }
        return;
      }
      if (v !== null) {
        var q = question(page), at = q.sel.indexOf(v), top = $('lvlBox').querySelector('.lbody').scrollTop;
        if (at >= 0) { if (q.n > 1 || q.min === 0) q.sel.splice(at, 1); else return; }
        else if (q.sel.length < q.n) q.sel.push(v);
        else if (q.n === 1) q.sel = [v];
        else return toast('Ne puoi scegliere ' + q.n + ': prima togline uno');
        picks[page] = q.sel.slice();
        render();
        $('lvlBox').querySelector('.lbody').scrollTop = top;
        ask();
      }
    });

    return {
      update: function (m) {
        me = m;
        var can = (m.lvl_ready || 0) > m.level;
        document.querySelectorAll('.lvlbtn').forEach(function (b) {
          b.classList.toggle('hidden', !can);
          b.textContent = 'Sali al ' + (m.level + 1) + '° livello';
          b.onclick = show;
        });
        if (!can && open() && !done) hide();
        var p = m.progress, box = $('lvlProg');
        if (box) {
          box.classList.toggle('hidden', !p);
          if (p) {
            box.querySelector('span').textContent = p.text;
            box.querySelector('i').style.width = Math.round(p.part * 100) + '%';
          }
        }
      },
      onPlan: function (p) {
        waiting = false;
        if (!open()) return;
        var first = !plan, body = $('lvlBox').querySelector('.lbody'), top = body ? body.scrollTop : 0, typing = document.activeElement && document.activeElement.id === 'lvlSearch';
        plan = p;
        if (first && p.ok) page = pages()[0];
        // answers to questions that are no longer asked go away
        if (p.ok) Object.keys(picks).forEach(function (k) { if (!question(k)) delete picks[k]; else picks[k] = question(k).sel.slice(); });
        if (goNext) { goNext = false; return step(1); }
        render();
        body = $('lvlBox').querySelector('.lbody');
        if (body) body.scrollTop = top;
        if (typing && $('lvlSearch')) { var s = $('lvlSearch'); s.focus({ preventScroll: true }); s.setSelectionRange(s.value.length, s.value.length); }
      },
      onDone: function (m) {
        if (!m.ok) { toast(m.error); return ask(); }
        done = m;
        T.buzz([60, 60, 160]);
        if (!open()) return;
        render();
        $('lvlBox').querySelector('h2').focus({ preventScroll: true });
      }
    };
  };
})();
