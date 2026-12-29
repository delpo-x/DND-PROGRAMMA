class_name LevelDialog
extends VBoxContainer
## Guided level up on the master's computer: every question of LevelUp.plan on
## one page, rebuilt at each answer. The phones show the same questions
## (web/levelup.js).

const LONG := 14  # options after which the list gets a search field and scrolls

var app
var id := ""
var cls := ""
var picks := {}
var search := {}
var scrolls := {}  # question: position of its own list


static func open(main, char_id: String) -> void:
	var ch: Dictionary = main.state.find_entity(char_id)
	if ch.is_empty():
		return
	var d := LevelDialog.new()
	d.app = main
	d.id = char_id
	d.add_theme_constant_override("separation", 10)
	d.custom_minimum_size = Vector2(0, 2000)  # the window takes all the height it can
	d._fill()
	main.show_modal("Passaggio di livello: %s" % ch.name, d, [
		["Annulla", main.close_modal],
		["Sali di livello", d._finish, UI.ACCENT],
	], 1000)
	d.custom_minimum_size = Vector2.ZERO


## Asks whether to open the next level to those who have the XP for it.
static func offer(main) -> void:
	var ready: Array = main.state.xp_ready().filter(func(r): return int(main.state.find_entity(r[0]).get("lvl_ready", 0)) < int(r[2]))
	if ready.is_empty():
		return
	var names := ", ".join(ready.map(func(r): return "%s (%d°)" % [r[1], r[2]]))
	main.show_modal("PE sufficienti per salire", UI.wrap_lbl("%s. Se dai il via, ogni giocatore fa i suoi passi dal telefono." % names, 22), [
		["Più tardi", main.close_modal],
		["Fai salire", func():
			for r in ready:
				main.state.grant_level([r[0]], int(r[2]))
			main.close_modal(), UI.ACCENT],
	], 640)


func _fill() -> void:
	var outer := get_parent() as ScrollContainer
	var at := outer.scroll_vertical if outer else 0
	UI.clear(self)
	var ch: Dictionary = app.state.find_entity(id)
	var p := LevelUp.plan(ch, cls, picks)
	if not p.ok:
		add_child(UI.wrap_lbl(p.error, 20, UI.RED))
		return
	cls = p.cls
	var names: Array = []
	var ids: Array = []
	for c in p.classes:
		if str(c[3]) == "":
			names.append("%s %d, diventa %d" % [c[1], c[2], int(c[2]) + 1] if int(c[2]) > 0 else "%s, classe nuova" % c[1])
			ids.append(c[0])
	add_child(UI.hbox([UI.lbl("Dal %d° al %d° livello come" % [p.from, p.to], 20), UI.option(names, ids.find(cls), func(i: int):
		cls = ids[i]
		picks = {}
		_later())], 10))
	for a in p.asks:
		picks[a.key] = a.sel
		add_child(_question(a))
	add_child(UI.lbl("Cosa cambia nella scheda", 22, UI.HEAD))
	if not p.missing.is_empty():
		add_child(UI.wrap_lbl("Manca ancora: %s" % ", ".join(p.missing), 18, UI.WARN))
	add_child(UI.wrap_lbl("• " + "\n• ".join(p.lines), 18))
	_gained(self, p.gained)
	if outer:
		outer.set_deferred("scroll_vertical", at)


## Rebuilds the page after the pressed control has finished its own work.
func _later() -> void:
	_fill.call_deferred()


static func _gained(box: Container, list: Array) -> void:
	if list.is_empty():
		return
	box.add_child(UI.lbl("Privilegi nuovi", 20, UI.HEAD))
	for g in list:
		box.add_child(UI.wrap_lbl("%s%s" % [g.n, ": " + str(g.t) if str(g.t) != "" else ""], 17))


func _question(a: Dictionary) -> Control:
	var head := "%s" % a.title
	if int(a.n) > 1:
		head += "  (%d di %d)" % [a.sel.size(), a.n]
	elif a.sel.is_empty() and int(a.min) > 0:
		head += "  (da scegliere)"
	var box := UI.vbox([UI.lbl(head, 20, UI.ACCENT if a.sel.size() >= int(a.min) else UI.WARN)], 4)
	if str(a.note) != "":
		box.add_child(UI.wrap_lbl(a.note, 16, UI.DIM))
	var rows: Container = UI.vbox([], 2)
	if a.opts.size() <= LONG and a.opts.all(func(o): return str(o[2]) == "" and str(o[1]).length() < 4):
		rows = UI.flow([], 6)
	if a.opts.size() > LONG:
		if not a.sel.is_empty():
			box.add_child(UI.wrap_lbl("Scelti: %s" % ", ".join(a.opts.filter(func(o): return a.sel.has(o[0])).map(func(o): return o[1])), 17))
		var se := UI.edit(str(search.get(a.key, "")), "Cerca per nome")
		se.text_changed.connect(func(t: String):
			search[a.key] = t
			_options(rows, a))
		box.add_child(se)
		var sc := UI.scroll(rows)
		sc.custom_minimum_size = Vector2(0, 260)
		sc.set_deferred("scroll_vertical", int(scrolls.get(a.key, 0)))
		sc.get_v_scroll_bar().value_changed.connect(func(v: float): scrolls[a.key] = int(v))
		box.add_child(sc)
	else:
		box.add_child(rows)
	_options(rows, a)
	return UI.card(box, UI.PANEL2, 12)


func _options(rows: Container, a: Dictionary) -> void:
	UI.clear(rows)
	var q := Actions.norm(str(search.get(a.key, "")))
	var group := ""
	for o in a.opts:
		if q != "" and not Actions.norm(o[1]).contains(q) and not a.sel.has(o[0]):
			continue
		if str(o[4]) != group:
			group = str(o[4])
			rows.add_child(UI.lbl(group, 17, UI.HEAD))
		var v := str(o[0])
		var txt := str(o[1])
		var why := str(o[3]) if str(o[3]) != "" else str(o[2])
		var cb := UI.check(txt + ("  -  " + why if why != "" else ""), a.sel.has(v), func(on): _pick(a, v, on))
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if not rows is HFlowContainer else TextServer.AUTOWRAP_OFF
		cb.add_theme_font_size_override("font_size", 17)
		cb.disabled = str(o[3]) != ""
		rows.add_child(cb)


func _pick(a: Dictionary, v: String, on: bool) -> void:
	var sel: Array = a.sel.duplicate()
	sel.erase(v)
	if on:
		if int(a.n) == 1:
			sel = []
		elif sel.size() >= int(a.n):
			app.toast("Ne puoi scegliere %d: prima togline uno" % int(a.n))
			_later()
			return
		sel.append(v)
	picks[a.key] = sel
	_later()


func _finish() -> void:
	var r: Dictionary = app.state.level_up(id, cls, picks)
	if not r.ok:
		app.toast(r.error)
		return
	var ch: Dictionary = app.state.find_entity(id)
	var box := UI.vbox([UI.wrap_lbl("• " + "\n• ".join(r.lines), 19)], 8)
	_gained(box, r.gained)
	var main = app
	var who := id
	var buttons: Array = [["Chiudi", main.close_modal]]
	if int(ch.level) < 20:
		buttons.append(["Un altro livello", func(): LevelDialog.open(main, who), UI.PANEL2])
	main.show_modal("%s è al %d° livello" % [ch.name, int(ch.level)], box, buttons, 900)


# ------------------------------------------------------------- the group
## The master lets the group climb: from now each phone can follow the steps.
static func group(main, target := 0) -> void:
	var st: GameState = main.state
	var box := UI.vbox([UI.wrap_lbl("Chi scegli trova sul telefono il pulsante \"Sali di livello\" e fa da solo i suoi passi. Per chi non ha il telefono usa \"Passa di livello\" nella sua scheda.", 18, UI.DIM)], 10)
	var rows := {}
	for ch in st.characters():
		var lv := int(ch.level)
		if lv >= 20:
			continue
		var cb := UI.check("%s, oggi al %d°" % [ch.name, lv], target == 0 or lv < target)
		var to := UI.spin(lv + 1, 20, maxi(lv + 1, target), Callable(), 100)
		UI.named(to, "Livello da raggiungere per %s" % str(ch.name))
		rows[ch.id] = [cb, to]
		box.add_child(UI.hbox([UI.expand(cb), UI.lbl("fino al livello", 18, UI.DIM), to], 10))
	if rows.is_empty():
		main.toast("Nessun personaggio può salire di livello")
		return
	main.show_modal("Fai salire il gruppo", box, [
		["Annulla", main.close_modal],
		["Dai il via", func():
			var names: Array = []
			for cid in rows:
				if rows[cid][0].button_pressed:
					names.append_array(st.grant_level([cid], UI.spin_value(rows[cid][1])))
			main.close_modal()
			main.toast("Possono salire di livello: %s" % ", ".join(names) if not names.is_empty() else "Nessuno scelto"), UI.ACCENT],
	], 760)


## Features collected level after level.
static func features(main, char_id: String) -> void:
	var ch: Dictionary = main.state.find_entity(char_id)
	var box := UI.vbox([], 8)
	for f in ch.get("feats", []):
		box.add_child(UI.wrap_lbl("%s  (%s)%s" % [f.n, f.l, "\n" + str(f.t) if str(f.t) != "" else ""], 18))
	main.show_modal("Privilegi di %s" % ch.name, box, [["Chiudi", main.close_modal]], 900)
