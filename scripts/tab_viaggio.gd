extends VBoxContainer
## "Viaggio" tab, master only: nothing here goes to the phones
## except the checks and the text sent to the shared screen.

var app
var counters: HFlowContainer
var effects_lbl: Label
var split: HSplitContainer
var world: WorldMap
var panel: VBoxContainer
var empty_box: VBoxContainer
var world_scroll: ScrollContainer
var zoom := 2.5
var _sig := ""


class WorldMap extends Control:
	var tab
	var tex: Texture2D
	var tex_id := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		resized.connect(queue_redraw)

	func scale_f() -> float:
		return size.x / float(tex.get_width()) if tex else 1.0

	func _draw() -> void:
		if tex == null:
			return
		var st = tab.app.state
		var f := scale_f()
		draw_texture_rect(tex, Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()) * f), false)
		var v: Dictionary = Viaggio.state(st)
		for c in v.giocati:
			draw_rect(_r(st, str(c), f), Color(0, 0, 0, 0.35))
		for c in v.percorso:
			draw_rect(_r(st, str(c), f).grow(-3 * f), Color(0.95, 0.8, 0.3, 0.9), false, maxf(2.0, 5 * f))
		for c in Viaggio.neighbours(st, str(v.casella)):
			draw_rect(_r(st, str(c), f).grow(-6 * f), Color(0.3, 0.6, 1.0, 0.95), false, maxf(2.0, 8 * f))
		draw_rect(_r(st, str(v.casella), f), Color(0.2, 0.85, 0.35, 0.3))
		draw_rect(_r(st, str(v.casella), f), Color(0.2, 0.85, 0.35, 1), false, maxf(3.0, 10 * f))
		if str(v.aperto) != "":
			draw_rect(_r(st, str(v.aperto), f).grow(4 * f), Color(1, 1, 1, 1), false, maxf(2.0, 6 * f))

	func _r(st, cell: String, f: float) -> Rect2:
		var r: Rect2 = Viaggio.cell_rect(st, cell)
		return Rect2(r.position * f, r.size * f)

	func _gui_input(e: InputEvent) -> void:
		var pressed: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed)
		if not pressed or tex == null:
			return
		var cell: String = Viaggio.cell_at(tab.app.state, e.position / scale_f())
		if cell != "":
			Viaggio.open_cell(tab.app.state, cell)
			accept_event()


func setup(a) -> void:
	app = a
	counters = UI.flow([], 10)
	add_child(counters)
	effects_lbl = UI.wrap_lbl("", 16, UI.DIM)
	add_child(effects_lbl)
	empty_box = UI.vbox([UI.title("Nessun viaggio in questa campagna"),
		UI.wrap_lbl("Per una campagna a caselle importa il suo zip («Campagna per app») da Campagne, «Importa campagna da file». Entrano campagna, mappa del mondo e mappe degli scontri.", 18, UI.DIM)])
	add_child(empty_box)
	split = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	world = WorldMap.new()
	world.tab = self
	world_scroll = UI.scroll(world)
	world_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	world_scroll.resized.connect(fit_world)
	var bar := UI.flow([UI.btn("Più piccola", _zoom_by.bind(-0.5), 48), UI.btn("Più grande", _zoom_by.bind(0.5), 48),
		UI.btn("Dove siamo", center_world, 48)], 8)
	var left := UI.vbox([bar, world_scroll], 6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.1
	split.add_child(left)
	panel = UI.vbox([], 8)
	var ps := UI.scroll(panel)
	ps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(ps)


## Size of the world picture: the width of its frame times the zoom.
func fit_world() -> void:
	if world.tex == null:
		return
	var w := maxf(world_scroll.size.x * zoom, 1.0)
	world.custom_minimum_size = Vector2(w, w * world.tex.get_height() / world.tex.get_width())
	world.queue_redraw()


func _zoom_by(step: float) -> void:
	zoom = clampf(zoom + step, 1.0, 4.0)
	center_world()


## Scrolls the picture to the square the party is on.
func center_world() -> void:
	fit_world()
	await get_tree().process_frame
	await get_tree().process_frame
	var r: Rect2 = Viaggio.cell_rect(app.state, str(Viaggio.state(app.state).casella))
	var at := r.get_center() * world.scale_f() - world_scroll.size / 2.0
	world_scroll.scroll_horizontal = int(at.x)
	world_scroll.scroll_vertical = int(at.y)


func refresh() -> void:
	var st: GameState = app.state
	var on := Viaggio.active(st)
	empty_box.visible = not on
	split.visible = on
	counters.visible = on
	effects_lbl.visible = on
	if not on:
		return
	var tex_id := str(st.data.id)
	if world.tex_id != tex_id:
		world.tex_id = tex_id
		var img := Image.load_from_file(Viaggio.dir_of(tex_id) + "/mondo.jpg")
		world.tex = ImageTexture.create_from_image(img) if img else null
		center_world()
	world.queue_redraw()
	var v: Dictionary = Viaggio.state(st)
	var sig := JSON.stringify([v, st.data.get("viaggio_lettura", {}), st.characters().size()])
	if sig == _sig:
		return
	_sig = sig
	_counters(st, v)
	_panel(st, v)


# Counters
func _counters(st: GameState, v: Dictionary) -> void:
	UI.clear(counters)
	counters.add_child(_stepper("Ombra", "ombra", int(v.ombra), "%d / 12" % int(v.ombra)))
	var nxt := Viaggio.tappe_to_next(st)
	var hint := ""
	if nxt == 0:
		hint = "  (può salire al %d°)" % Viaggio.level_for(st, float(v.tappe))
	elif nxt > 0:
		hint = "  (al %d° ne mancano %s)" % [int(v.livello) + 1, Viaggio.tappe_txt(nxt)]
	counters.add_child(_stepper("Tappe", "tappe", float(v.tappe), "%s%s" % [Viaggio.tappe_txt(float(v.tappe)), hint], 0.5))
	counters.add_child(_stepper("Livello", "livello", int(v.livello), str(int(v.livello))))
	counters.add_child(_stepper("Corruzione", "corruzione", int(v.corruzione), str(int(v.corruzione))))
	# counters of this book only, e.g. {"chiave": "favore", "nome": "Favore"}
	var own: Array = Viaggio.extra_counters(st)
	for c in own:
		counters.add_child(_stepper(str(c.nome), str(c.chiave), int(v.get(c.chiave, 0)), str(int(v.get(c.chiave, 0)))))
	var t := Viaggio.tier(st)
	counters.add_child(UI.card(UI.lbl("Scaglione %s · CD +%d" % [str(t.get("nome", "I")), int(t.get("bonus_cd", 0))], 18), UI.PANEL, 8))
	var fx: Array = []
	for e in Viaggio.effects(st, "ombra"):
		fx.append("Ombra: " + e)
	for e in Viaggio.effects(st, "corruzione"):
		fx.append("Corruzione: " + e)
	for c in own:
		for e in Viaggio.effects(st, str(c.chiave)):
			fx.append("%s: %s" % [str(c.nome), e])
	effects_lbl.text = "\n".join(fx)
	effects_lbl.visible = not fx.is_empty()


func _stepper(label: String, key: String, val: float, shown: String, step := 1.0) -> Control:
	var st: GameState = app.state
	return UI.card(UI.hbox([UI.lbl(label, 17, UI.DIM), UI.lbl(shown, 20),
		UI.btn("−", func(): Viaggio.set_counter(st, key, val - step), 44, 44),
		UI.btn("+", func(): Viaggio.set_counter(st, key, val + step), 44, 44)], 6), UI.PANEL, 6)


# Event
func _panel(st: GameState, v: Dictionary) -> void:
	UI.clear(panel)
	var cell := str(v.aperto) if str(v.aperto) != "" else str(v.casella)
	var ev := Viaggio.event_at(st, cell)
	if ev.is_empty():
		panel.add_child(UI.wrap_lbl("Tocca una casella della mappa.", 18, UI.DIM))
		return
	var here := cell == str(v.casella)
	var done: bool = v.giocati.has(cell)
	panel.add_child(UI.wrap_lbl("%s · %s · %s · %s%s" % [cell, str(ev.get("codice", "")), str(ev.get("luogo", "")), _tappe_txt(float(ev.get("tappe", 0))),
		"  · già giocato" if done else ""], 16, UI.DIM))
	panel.add_child(UI.title(str(ev.get("titolo", ""))))
	var row := UI.flow([], 8)
	if not here:
		row.add_child(UI.color_btn("Il gruppo va qui", UI.ACCENT, func(): Viaggio.move_to(st, cell), 48))
	if not done:
		row.add_child(UI.color_btn("Chiudi evento (+%s)" % Viaggio.tappe_txt(float(ev.get("tappe", 0))), UI.PANEL2, func(): _close(cell), 48))
	if not str(v.casella).is_empty() and not here:
		row.add_child(UI.btn("Torna alla casella attuale", func(): Viaggio.open_cell(st, str(v.casella)), 48))
	panel.add_child(row)
	var box: Dictionary = ev.get("riquadro", {})
	if not box.is_empty():
		var lines: Array = []
		for k in [["obiettivo", "Obiettivo"], ["luoghi", "Luoghi"], ["png", "PNG"], ["prove", "Prove"], ["segreto", "Segreto"], ["momenti", "Momenti"], ["fine", "Fine"]]:
			if str(box.get(k[0], "")) != "":
				lines.append("[b]%s:[/b] %s" % [k[1], _bb(str(box[k[0]]))])
		panel.add_child(UI.card(_rich("\n".join(lines)), UI.PANEL, 10))
		_links(st, JSON.stringify(box))
	var checks: Array = ev.get("prove", [])
	if not checks.is_empty():
		var cb := UI.flow([UI.lbl("Prove ai telefoni:", 17, UI.HEAD)], 8)
		for p in checks:
			var pp: Dictionary = p
			cb.add_child(UI.color_btn("%s CD %d" % [str(pp.get("nome", pp.get("param", ""))), Viaggio.dc(st, int(pp.get("cd", 10)))], UI.INFO,
				func(): app.toast(Viaggio.send_check(st, pp)), 48))
		panel.add_child(cb)
	var th := Viaggio.threats(st, ev)
	if not th.is_empty():
		var lines: Array = []
		for t in th:
			lines.append("[b]%s:[/b] %s" % [t.name, t.line if t.line != "" else "nessuna per questo scaglione"])
		panel.add_child(UI.lbl("Minacce (scaglione %s)" % str(Viaggio.tier(st).get("nome", "I")), 18, UI.HEAD))
		panel.add_child(_rich("\n".join(lines)))
	var maps := Viaggio.fights(st, ev)
	if maps.is_empty() and not th.is_empty():
		maps = [{}]
	for f in maps:
		var fd: Dictionary = f
		var moment := str(fd.get("titolo", ""))
		if not fd.is_empty():
			panel.add_child(UI.lbl("Mappa: %s%s" % [str(fd.get("sottotitolo", "")), " (%s)" % moment.to_lower() if moment != "" else ""], 18, UI.ACCENT))
		panel.add_child(UI.flow([UI.color_btn("Prepara scontro" if moment == "" else "Prepara: %s" % moment.to_lower(), UI.RED, func(): _fight(ev, fd), 48)]))
		for t in fd.get("note", []):
			panel.add_child(_rich("•  " + _bb(str(t))))
	var showing: Dictionary = st.data.get("viaggio_lettura", {})
	if not showing.is_empty():
		panel.add_child(UI.flow([UI.lbl("Sullo schermo: %s" % str(showing.get("title", "")), 16, UI.DIM),
			UI.btn("Togli dallo schermo", func(): Viaggio.read_to_screen(st, "", ""), 44)]))
	for b in ev.get("corpo", []):
		_block(st, ev, b)
	var tracks: Array = []
	for pz in Viaggio.book(st).get("piste", []):
		if cell in pz.get("caselle", []):
			tracks.append(pz)
	for pz in tracks:
		panel.add_child(UI.lbl("Pista: %s" % str(pz.get("pista", "")), 18, UI.ACCENT))
		var fl := UI.flow([], 6)
		for c in pz.get("caselle", []):
			var cc := str(c)
			var cev := Viaggio.event_at(st, cc)
			var b := UI.btn("%s %s" % [cc, str(cev.get("codice", ""))], func(): Viaggio.open_cell(st, cc), 44)
			b.disabled = cc == cell
			fl.add_child(b)
		panel.add_child(fl)


func _tappe_txt(n: float) -> String:
	if n <= 0.0:
		return "nessuna tappa"
	return "%s %s" % [Viaggio.tappe_txt(n), "tappa" if n <= 1.0 else "tappe"]


func _block(st: GameState, ev: Dictionary, b: Dictionary) -> void:
	match str(b.get("tipo", "")):
		"titolo":
			panel.add_child(UI.lbl(str(b.get("testo", "")), 20 if int(b.get("livello", 1)) <= 1 else 18, UI.ACCENT))
		"leggere":
			var paras: Array = b.get("paragrafi", [])
			var txt := "\n\n".join(paras.map(func(x): return _bb(str(x))))
			var plain := "\n\n".join(paras.map(func(x): return str(x).replace("**", "")))
			var box := UI.vbox([_rich("[i]%s[/i]" % txt),
				UI.flow([UI.color_btn("Leggi allo schermo", UI.PANEL2, func(): Viaggio.read_to_screen(st, str(ev.get("titolo", "")), plain), 44)])], 6)
			panel.add_child(UI.card(box, UI.PANEL2, 12))
		"testo":
			_text_with_links(st, str(b.get("testo", "")))
		"elenco":
			var lines: Array = []
			for x in b.get("voci", []):
				lines.append("•  " + _bb(str(x)))
			panel.add_child(_rich("\n".join(lines)))
			for x in b.get("voci", []):
				_links(st, str(x))
		"tabella":
			var lines: Array = []
			var head: Array = b.get("intestazione", b.get("colonne", []))
			if not head.is_empty():
				lines.append("[b]%s[/b]" % " | ".join(head.map(func(x): return str(x))))
			for r in b.get("righe", []):
				lines.append(" | ".join((r as Array).map(func(x): return _bb(str(x)))) if r is Array else _bb(str(r)))
			panel.add_child(_rich("\n".join(lines)))
		_:
			if b.has("testo"):
				_text_with_links(st, str(b.testo))


func _text_with_links(st: GameState, t: String) -> void:
	panel.add_child(_rich(_bb(t)))
	_links(st, t)


## [AG4] in the book points to another event: a button opens its square.
func _links(st: GameState, t: String) -> void:
	var re := RegEx.new()
	re.compile("\\[([A-Z]{2}\\d+)\\]")
	var fl := UI.flow([], 6)
	for m in re.search_all(t):
		var code := m.get_string(1)
		var ev = Viaggio.book(st).get("eventi", {}).get(code, {})
		if ev is Dictionary and str(ev.get("casella", "")) != "":
			var cell := str(ev.casella)
			fl.add_child(UI.btn("%s %s" % [code, str(ev.get("titolo", ""))], func(): Viaggio.open_cell(st, cell), 44))
	if fl.get_child_count() > 0:
		panel.add_child(fl)
	else:
		fl.queue_free()


func _bb(t: String) -> String:
	t = t.replace("[", "[lb]")
	var re := RegEx.new()
	re.compile("\\*\\*(.+?)\\*\\*")
	return re.sub(t, "[b]$1[/b]", true)


func _rich(bb: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = false
	r.add_theme_font_size_override("normal_font_size", 18)
	r.add_theme_font_size_override("bold_font_size", 18)
	r.add_theme_font_size_override("italics_font_size", 18)
	r.text = bb
	return r


# Actions
func _close(cell: String) -> void:
	var st: GameState = app.state
	var lv := Viaggio.close_event(st, cell)
	var cur := int(Viaggio.state(st).livello)
	if lv > cur and st.level_by() == "tappe":
		app.confirm("Con %s tappe il gruppo può salire al livello %d. Alzo il livello del viaggio?\nPoi scegli chi sale: ogni giocatore fa i suoi passi dal telefono." % [Viaggio.tappe_txt(float(Viaggio.state(st).tappe)), lv],
			func():
				Viaggio.set_counter(st, "livello", lv)
				app.toast("Livello %d: scaglione %s" % [lv, str(Viaggio.tier(st).get("nome", ""))])
				if st.characters().any(func(c): return int(c.level) < lv):
					LevelDialog.group(app, lv))


func _fight(ev: Dictionary, fight := {}) -> void:
	app.confirm("Preparo lo scontro di «%s»?\nCopio i nemici per lo scaglione attuale e, se c'è, apro la mappa con muri, ripari e segnalini." % str(fight.get("sottotitolo", ev.get("titolo", ""))), func():
		app.toast(Viaggio.prepare_fight(app.state, ev, fight))
		app.net.broadcast_state())
