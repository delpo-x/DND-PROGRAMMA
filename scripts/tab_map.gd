extends VBoxContainer
## Battle maps: a picture (from a PDF or an image file) with its square grid,
## and one piece per character or monster that moves square by square like
## checkers. The map marked "in gioco" is shown on the shared screen and on
## the phones, where each player can move their own piece.

var app
var map_opt: OptionButton
var show_btn: Button
var cell_spin: SpinBox
var ox_spin: SpinBox
var oy_spin: SpinBox
var grid_chk: CheckBox
var view: MapView
var tool_opt: OptionButton
var paint_opt: OptionButton
var vision_opt: OptionButton
var ambient_opt: OptionButton
var eyes_opt: OptionButton
var reveal_btn: Button
var forget_btn: Button
var vision_row: Control
var _eyes: Array = [""]  # whose eyes the map is seen through: "" master, "*" the group, a character
var share_chk: CheckBox
var measure_lbl: Label
var ink_opt: OptionButton
var ink_clear: Button
var side: VBoxContainer
var empty_lbl: Label
var body: HBoxContainer
var cur_id := ""
var _map_ids: Array = []
var _sig := ""


func setup(a) -> void:
	app = a
	map_opt = UI.option([], 0, _on_pick, 260)
	map_opt.accessibility_name = "Mappa da mostrare"
	show_btn = UI.btn("Mostra ai giocatori", _toggle_show, 48)
	add_child(UI.flow([
		map_opt,
		UI.color_btn("Da PDF…", UI.PANEL2, _import_pdf, 48),
		UI.color_btn("Da immagine…", UI.PANEL2, _import_image, 48),
		show_btn,
		UI.btn("Rinomina", _rename, 48),
		UI.color_btn("Elimina", UI.RED, _delete, 48),
	]))
	cell_spin = _fspin(4, 1000, 0.25, func(v): _set_grid("cell", v))
	ox_spin = _fspin(-1000, 1000, 0.5, func(v): _set_grid("ox", v))
	oy_spin = _fspin(-1000, 1000, 0.5, func(v): _set_grid("oy", v))
	grid_chk = UI.check("Griglia visibile", true, func(on): if cur_id != "": app.state.update_map(cur_id, {"grid": on}))
	tool_opt = UI.option(["Sposta pedine", "Righello", "Cono", "Cerchio", "Quadrato", "Linea (1,5 m)", "Segnala un punto", "Disegna a mano", "Gomma"], 0, _on_tool, 200)
	tool_opt.accessibility_name = "Strumento sulla mappa"
	share_chk = UI.check("Visibile ai giocatori", true, func(_on): _share())
	measure_lbl = UI.lbl("", 18, UI.ACCENT)
	ink_opt = UI.option(MapInk.TINT_NAMES.map(func(n): return "Colore: " + n.to_lower()), 0, func(i): view.ink_tint = i, 190)
	ink_opt.accessibility_name = "Colore del disegno"
	ink_clear = UI.btn("Cancella tutti i disegni", func():
		var id := cur_id
		app.confirm("Cancellare tutti i disegni su questa mappa, anche quelli dei giocatori? Non si può annullare.", func(): MapInk.clear(app.state, id)), 48)
	ink_opt.hide()
	ink_clear.hide()
	paint_opt = UI.option(["Disegna terreno: no", "Muro (ferma tutto)", "Porta chiusa", "Porta chiusa a chiave", "Porta segreta", "Riparo basso (mezza copertura)", "Albero o colonna (tre quarti)", "Vuoto (ferma i passi)", "Terreno difficile", "Torcia fissa (luce 6 + 6 m)", "Falò (luce 12 + 12 m)", "Cancella terreno e luci"], 0,
		func(i): view.set_paint(["", "wall", "door", "lock", "secret", "low", "tall", "gap", "difficult", "torch", "blaze", "clear"][i]), 260)
	paint_opt.accessibility_name = "Disegna terreno sulla mappa"
	vision_opt = UI.option(MapLight.VISION.map(func(v): return v[1]), 0, func(i): app.state.set_vision(cur_id, {"vision": MapLight.VISION[i][0]}), 250)
	vision_opt.accessibility_name = "Che cosa vedono i giocatori sulla mappa"
	add_child(UI.flow([
		UI.lbl("Lato casella (px)", 18, UI.DIM), cell_spin,
		UI.lbl("Inizio X", 18, UI.DIM), ox_spin, UI.lbl("Y", 18, UI.DIM), oy_spin,
		UI.btn("Rileva griglia", _detect, 48), grid_chk, vision_opt,
		paint_opt,
		UI.named(UI.btn("−", func(): view.zoom_by(1.0 / 1.25), 48, 48), "Rimpicciolisci la mappa"),
		UI.named(UI.btn("+", func(): view.zoom_by(1.25), 48, 48), "Ingrandisci la mappa"),
		UI.btn("Adatta", func(): view.fit(), 48),
		UI.lbl("Strumento", 18, UI.DIM), tool_opt, share_chk, ink_opt, ink_clear, measure_lbl,
	]))
	ambient_opt = UI.option(MapLight.AMBIENT.map(func(v): return v[1]), 0, func(i): app.state.set_vision(cur_id, {"ambient": MapLight.AMBIENT[i][0]}), 150)
	ambient_opt.accessibility_name = "Luce sulla mappa"
	eyes_opt = UI.option(["Vista del master"], 0, func(i): view.set_eyes(_eyes[i]), 220)
	eyes_opt.accessibility_name = "Guarda la mappa con gli occhi di"
	reveal_btn = UI.btn("Rivela i nemici sulla mappa", _reveal, 48)
	forget_btn = UI.btn("Dimentica l'esplorato", _forget, 48)
	vision_row = UI.flow([ambient_opt, eyes_opt, reveal_btn, forget_btn])
	add_child(vision_row)
	body = UI.hbox([], 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view = MapView.new()
	view.app = app
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.clip_contents = true
	view.on_measure = _share
	view.hide_ink = func(): return not share_chk.button_pressed
	app.net.measured.connect(view.set_remote)
	app.net.marked.connect(view.add_mark)
	body.add_child(view)
	side = UI.vbox([], 6)
	var sc := UI.scroll(side)
	sc.custom_minimum_size = Vector2(300, 0)
	sc.size_flags_horizontal = Control.SIZE_FILL
	body.add_child(sc)
	add_child(body)
	empty_lbl = UI.wrap_lbl("Nessuna mappa. Importa una mappa da un PDF (le mappe sono immagini dentro il PDF) o da un'immagine PNG/JPG, " +
		"poi controlla che la griglia combaci con le caselle e metti le pedine.", 20, UI.DIM)
	add_child(empty_lbl)


func _fspin(minv: float, maxv: float, step: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.custom_minimum_size = Vector2(120, 48)
	s.select_all_on_focus = true
	s.value_changed.connect(cb)
	return s


func _on_tool(i: int) -> void:
	view.tool = ([""] + MapMeasure.KINDS + ["mark", "ink", "rub"])[i]
	ink_opt.visible = view.tool == "ink"
	ink_clear.visible = view.tool in ["ink", "rub"]
	view.measure = {}
	if view.tool != "":
		paint_opt.select(0)
		view.paint = ""
	view.queue_redraw()
	_share()


## Text of the master's ruler or area, and the shape itself on the players'
## maps. Never when it starts from a monster they have not seen.
func _share() -> void:
	var st: GameState = app.state
	var m := view.measure
	measure_lbl.text = view.measure_text(m)
	if m.is_empty() and view.tool != "":
		measure_lbl.text = {"mark": "Tocca il punto da mostrare a tutti.", "ink": "Disegna sulla mappa. Tasto destro premuto per spostarla.",
			"rub": "Tocca un disegno per cancellarlo."}.get(view.tool, "Trascina sulla mappa. Tasto destro premuto per spostarla.")
	var show := not m.is_empty() and share_chk.button_pressed and cur_id == str(st.data.map_active)
	if show:
		var from := MapMeasure.from(m)
		var t := st.token_at(st.find_map(cur_id), floori(from.x), floori(from.y))
		if not t.is_empty() and not st.is_pc(str(t.ref)) and not bool(st.find_entity(t.ref).get("revealed", false)):
			show = false
	app.net.share_measure(0, "Master", m if show else {})


func refresh() -> void:
	var st: GameState = app.state
	var maps: Array = st.data.get("maps", [])
	if cur_id != "" and st.find_map(cur_id).is_empty():
		cur_id = ""
	if cur_id == "" and maps.size() > 0:
		cur_id = str(st.data.map_active) if str(st.data.map_active) != "" else str(maps[-1].id)
	# map picker (rebuilt only when the list changes)
	var ids: Array = maps.map(func(m): return str(m.id) + "|" + str(m.name))
	if ids != _map_ids:
		_map_ids = ids
		map_opt.clear()
		for m in maps:
			map_opt.add_item(str(m.name))
	for i in maps.size():
		if maps[i].id == cur_id:
			map_opt.select(i)
	var mp := st.find_map(cur_id)
	var has := not mp.is_empty()
	body.visible = has
	empty_lbl.visible = not has
	map_opt.disabled = not has
	var live: bool = has and str(st.data.map_active) == cur_id
	show_btn.text = "In gioco ✔ (togli)" if live else "Mostra ai giocatori"
	show_btn.modulate = Color(0.6, 1.0, 0.6) if live else Color.WHITE
	if has:
		cell_spin.set_value_no_signal(float(mp.cell))
		ox_spin.set_value_no_signal(float(mp.ox))
		oy_spin.set_value_no_signal(float(mp.oy))
		grid_chk.set_pressed_no_signal(bool(mp.grid))
	_refresh_vision(mp, live)
	view.set_map(mp)
	_refresh_side(mp)


## Sight and light of the map. Looking through the players' eyes needs the map
## in play, because only there sight is worked out.
func _refresh_vision(mp: Dictionary, live: bool) -> void:
	var st: GameState = app.state
	var limited := MapLight.on(mp)
	for i in MapLight.VISION.size():
		if MapLight.VISION[i][0] == str(mp.get("vision", "")):
			vision_opt.select(i)
	for i in MapLight.AMBIENT.size():
		if MapLight.AMBIENT[i][0] == str(mp.get("ambient", "")):
			ambient_opt.select(i)
	vision_opt.disabled = mp.is_empty()
	vision_row.visible = limited
	eyes_opt.visible = limited and live
	var ids: Array = ["", "*"]
	var names: Array = ["Vista del master", "Come il gruppo"]
	for ch in st.characters():
		ids.append(str(ch.id))
		names.append("Come " + str(ch.name))
	var at := maxi(0, ids.find(view.eyes)) if eyes_opt.visible else 0
	if ids != _eyes or eyes_opt.item_count != names.size():
		eyes_opt.clear()
		for nm in names:
			eyes_opt.add_item(nm)
	_eyes = ids
	for i in names.size():
		eyes_opt.set_item_text(i, names[i])
	eyes_opt.select(at)
	view.eyes = ids[at]


func _reveal() -> void:
	var n: int = app.state.reveal_on_map(cur_id)
	app.toast("Nemici rivelati: %d. I giocatori li vedono solo quando li incontrano" % n if n > 0 else "I nemici sulla mappa sono già rivelati")


func _forget() -> void:
	app.confirm("Coprire di nuovo tutta la mappa? I giocatori rivedranno solo ciò che i personaggi hanno davanti adesso.", func(): app.state.forget_map(cur_id))


func _refresh_side(mp: Dictionary) -> void:
	var st: GameState = app.state
	var on := {}
	if not mp.is_empty():
		for t in mp.tokens:
			on[t.ref] = true
	# rebuild only when something shown here changed
	var sig := str(cur_id) + str(on.keys()) + str(view.selected)
	for e in st.characters() + st.monsters():
		sig += str(e.id) + str(e.name) + str(e.get("revealed", true)) + str(e.get("light", "")) + str(MapPiece.space(e))
	sig += str(mp.get("ambient", "")) + str(mp.get("vision", ""))
	if sig == _sig:
		return
	_sig = sig
	UI.clear(side)
	if mp.is_empty():
		return
	side.add_child(UI.lbl("Pedine", 22, UI.HEAD))
	side.add_child(UI.wrap_lbl("Trascina le pedine sulle caselle. Rotellina o +/− per lo zoom, trascina il vuoto per spostare la mappa. Tasto destro su una pedina = togli. Clic su una porta = apri o chiudi. Tieni premuto un punto per segnalarlo a tutti.", 15, UI.DIM))
	if not st.characters().is_empty():
		side.add_child(UI.btn("Metti tutto il gruppo", _place_party, 44))
	for e in st.characters() + st.monsters():
		var ref: String = e.id
		var pc := st.is_pc(ref)
		var nm := str(e.name)
		if not pc and not bool(e.get("revealed", false)):
			nm += " (nascosto)"
		var l := UI.lbl(nm, 18, UI.INFO if st.side(ref) == "pc" else UI.RED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		var b: Button
		if on.has(ref):
			b = UI.btn("Togli", func(): st.remove_token(cur_id, ref), 40, 80)
		else:
			b = UI.btn("Metti", func(): _place(ref), 40, 80)
		var row := UI.hbox([l, b], 6)
		if ref == view.selected:
			var box := UI.vbox([row], 4)
			var so := UI.option(MapPiece.SIZES.map(func(c): return c[1]), MapPiece.space(e) - 1, func(i): _resize(ref, i + 1), 240)
			so.accessibility_name = "Taglia di " + str(e.name)
			box.add_child(so)
			if MapLight.on(mp) and str(mp.get("ambient", "")) != "":
				var held := MapLight.CARRIED.map(func(c): return c[0]).find(str(e.get("light", "")))
				var lo := UI.option(MapLight.CARRIED.map(func(c): return c[1]), maxi(0, held), func(i): st.set_light(ref, MapLight.CARRIED[i][0]), 240)
				lo.accessibility_name = "Luce portata da " + str(e.name)
				box.add_child(lo)
			side.add_child(UI.card(box, UI.PANEL2, 4))
		else:
			side.add_child(row)


## Larger or smaller piece (Ingrandire, a wrong size in the bestiary).
func _resize(ref: String, s: int) -> void:
	if not app.state.set_space(ref, s):
		app.toast("Non c'è posto sulla mappa per una pedina così grande")
		_sig = ""
		app.ui_dirty = true


func _place(ref: String) -> void:
	var c := view.center_square()
	var p: Vector2i = app.state.free_square(cur_id, c.x, c.y, ref)
	if p.x < 0:
		app.toast("Sulla mappa non c'è posto")
		return
	app.state.place_token(cur_id, ref, p.x, p.y)
	view.selected = ref


func _place_party() -> void:
	for ch in app.state.characters():
		var on := false
		for t in app.state.find_map(cur_id).tokens:
			if t.ref == ch.id:
				on = true
		if not on:
			_place(ch.id)


func _on_pick(i: int) -> void:
	var maps: Array = app.state.data.get("maps", [])
	if i >= 0 and i < maps.size():
		cur_id = maps[i].id
		view.fit_next = true
		refresh()


func _toggle_show() -> void:
	if cur_id == "":
		return
	var st: GameState = app.state
	st.set_map_active("" if str(st.data.map_active) == cur_id else cur_id)


func _set_grid(k: String, v: float) -> void:
	if cur_id != "":
		app.state.update_map(cur_id, {k: v})


func _detect() -> void:
	var mp: Dictionary = app.state.find_map(cur_id)
	if mp.is_empty():
		return
	var img := Image.load_from_file(GameState.map_path(mp.file))
	var g := MapGrid.detect(img)
	if g.is_empty():
		app.toast("Griglia non trovata: imposta a mano il lato della casella")
		return
	app.state.update_map(cur_id, {"cell": g.cell, "ox": g.ox, "oy": g.oy, "grid": true})
	var n := GameState.map_size(app.state.find_map(cur_id))
	app.toast("Griglia trovata: %d × %d caselle" % [n.x, n.y])


func _rename() -> void:
	var mp: Dictionary = app.state.find_map(cur_id)
	if mp.is_empty():
		return
	var e := UI.edit(str(mp.name), "Nome della mappa")
	app.show_modal("Rinomina mappa", e, [
		["Annulla", app.close_modal],
		["Salva", func():
			app.state.update_map(cur_id, {"name": e.text})
			app.close_modal(), UI.ACCENT],
	])


func _delete() -> void:
	if cur_id == "":
		return
	var id := cur_id
	app.confirm("Eliminare la mappa \"%s\" e le sue pedine?" % app.state.find_map(id).name, func():
		app.state.delete_map(id)
		cur_id = "")


# ------------------------------------------------------------------ import
func _added(mp: Dictionary) -> void:
	if mp.is_empty():
		app.toast("Impossibile salvare la mappa")
		return
	cur_id = mp.id
	view.fit_next = true
	var n := GameState.map_size(mp)
	if bool(mp.get("auto_grid", false)):
		app.toast("Mappa importata: griglia di %d × %d caselle trovata" % [n.x, n.y])
	else:
		app.toast("Mappa importata: griglia non trovata, regola il lato della casella")
	refresh()


func _import_image() -> void:
	app.pick_image("Scegli l'immagine della mappa", func(img: Image, fname: String):
		_added(app.state.add_map(fname.get_basename().replace("_", " "), img)))


func _import_pdf() -> void:
	app.pick_pdf("Scegli il PDF con la mappa", func(bytes: PackedByteArray, fname: String):
		var r := PdfImages.list(bytes)
		if str(r.error) != "":
			app.toast(str(r.error))
			return
		var imgs: Array = r.images
		if imgs.is_empty():
			app.toast("Nessuna immagine grande nel PDF: se la mappa è disegnata a linee, importa uno screenshot")
			return
		_pdf_chooser(bytes, fname, imgs.slice(0, 12)))


## Grid of thumbnails of the biggest pictures of the PDF: a tap imports one.
func _pdf_chooser(bytes: PackedByteArray, fname: String, imgs: Array) -> void:
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for it in imgs:
		var img := PdfImages.decode(bytes, it.ref)
		if img == null:
			continue
		var th: Image = img.duplicate()
		var f := 180.0 / maxf(th.get_width(), th.get_height())
		th.resize(maxi(1, int(th.get_width() * f)), maxi(1, int(th.get_height() * f)), Image.INTERPOLATE_BILINEAR)
		var b := Button.new()
		b.icon = ImageTexture.create_from_image(th)
		b.text = "Pag. %d  %d×%d" % [it.page, it.w, it.h]
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(190, 230)
		var page: int = it.page
		b.pressed.connect(func():
			app.close_modal()
			_added(app.state.add_map("%s p.%d" % [fname.get_basename().replace("_", " "), page], img)))
		g.add_child(b)
	if g.get_child_count() == 0:
		app.toast("Le immagini di questo PDF sono in un formato non supportato: importa uno screenshot")
		return
	var sc := UI.scroll(g)
	sc.custom_minimum_size = Vector2(0, 520)
	app.show_modal("Quale immagine è la mappa?", sc, [["Annulla", app.close_modal]], 860)


# ------------------------------------------------------------------ view
class MapView extends Control:
	var app
	var mp: Dictionary = {}
	var tex: Texture2D
	var tex_file := ""
	var zoom := 1.0
	var pan := Vector2.ZERO
	var fit_next := true
	var fitted := true            # nobody has zoomed or moved it: it follows the space
	var selected := ""
	var drag_ref := ""
	var drag_pos := Vector2.ZERO
	var panning := false
	var moved := 0.0
	var paint := ""               # ground being painted: wall, low, difficult, clear
	var _painting := false
	var tool := ""                # MapMeasure kind being used, "" = move the pieces
	var measure := {}             # {k, x0, y0, x1, y1} of the master
	var remote := {}              # peer -> {who, m, until} drawn on the phones
	var on_measure := Callable()
	var hide_ink := Callable()    # whether what the master draws stays private
	var eyes := ""                # "" the master sees everything, "*" as the group, or a character id
	var _fog_tex: ImageTexture
	var _fog_key := ""
	var _measuring := false
	var ink_tint := 0
	var _stroke: Array = []       # x, y, x, y... being drawn by the master
	var _marks: Array = []        # [who, at, colour, since] places pointed at
	var _hold := 0                # when the finger went down on the empty map
	var _hold_at := Vector2.ZERO

	const REMOTE_MS := 60000
	const SLIDE_MS := 320.0

	var fx := MapFx.new()
	var _seen := {}               # ref -> square, to slide the pieces that moved
	var _slide := {}              # ref -> [from, since]

	## An action to animate (GameState.fx), when this map is the one in play.
	func animate(ev: Dictionary) -> void:
		if not mp.is_empty() and str(mp.id) == str(app.state.data.get("map_active", "")):
			fx.add(ev)
			queue_redraw()

	func _process(_dt: float) -> void:
		if fx.alive() or not _slide.is_empty() or not _marks.is_empty():
			queue_redraw()
		if _hold > 0 and Time.get_ticks_msec() - _hold > 600:
			_hold = 0
			if moved < 6.0:
				moved = 99.0  # not a click any more
				_mark(_hold_at)

	## A place pointed at by somebody, on this map when it is the one in play.
	func add_mark(who: String, at: Vector2, tint: int) -> void:
		if not mp.is_empty() and str(mp.id) == str(app.state.data.get("map_active", "")):
			_marks.append([who, at, Color(MapInk.TINTS[tint]), Time.get_ticks_msec()])

	func _mark(p: Vector2) -> void:
		var n := GameState.map_size(mp)
		var at := board_at(p).clamp(Vector2.ZERO, Vector2(n)).snappedf(0.01)
		if str(mp.id) == str(app.state.data.get("map_active", "")):
			add_mark("", at, 0)
			app.net.share_mark(0, "Master", at, 0)
		else:
			app.toast("I giocatori non vedono questa mappa: premi prima «Mostra ai giocatori»")

	func _draw_marks(c: float) -> void:
		var now := Time.get_ticks_msec()
		_marks = _marks.filter(func(m): return now - int(m[3]) < MapInk.MARK_MS)
		for m in _marks:
			var p := _to_screen(m[1])
			var t := float(now - int(m[3]))
			var fade := clampf((MapInk.MARK_MS - t) / 600.0, 0.0, 1.0)
			var r := maxf(c, 34.0)
			for i in 2:
				var k := fposmod(t / 1100.0 + i * 0.5, 1.0)
				draw_arc(p, r * (0.2 + 1.1 * k), 0, TAU, 40, Color(m[2], (1.0 - k) * fade), 4.0, true)
			draw_circle(p, r * 0.2, Color(0, 0, 0, 0.6 * fade))
			draw_circle(p, r * 0.15, Color(m[2], fade))
			if str(m[0]) != "":
				var w := ThemeDB.fallback_font.get_string_size(str(m[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
				draw_rect(Rect2(p + Vector2(-w / 2.0 - 6, -r - 28), Vector2(w + 12, 26)), Color(0, 0, 0, 0.75 * fade))
				draw_string(ThemeDB.fallback_font, p + Vector2(-w / 2.0, -r - 9), str(m[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, fade))

	func _draw_stroke(p: Array, col: Color, c: float) -> void:
		var pts := PackedVector2Array()
		for i in range(0, p.size(), 2):
			pts.append(_to_screen(Vector2(p[i], p[i + 1])))
		var w := maxf(3.0, c * 0.1)
		if pts.size() == 1:
			draw_circle(pts[0], w, col)
			return
		draw_polyline(pts, Color(0, 0, 0, 0.55 * col.a), w + 3.0, true)
		draw_polyline(pts, col, w, true)

	func _stroke_to(at: Vector2) -> void:
		var n := GameState.map_size(mp)
		var b := board_at(at).clamp(Vector2.ZERO, Vector2(n)).snappedf(0.01)
		var k := _stroke.size()
		if k > 0 and b.distance_to(Vector2(_stroke[k - 2], _stroke[k - 1])) < MapInk.STEP:
			return
		_stroke.append_array([b.x, b.y])
		if _stroke.size() >= MapInk.MAX_STROKE:
			_stroke_end()
			_stroke = [b.x, b.y]
		queue_redraw()

	func _stroke_end() -> void:
		if not _stroke.is_empty() and not MapInk.add(app.state, str(mp.id), "", ink_tint, _stroke, not hide_ink.is_null() and hide_ink.call()):
			app.toast("Troppi disegni sulla mappa: cancellane qualcuno")
		_stroke = []

	## A leaf across the opening when shut, against its post when open. Locked:
	## a keyhole. Secret: dashed, like the wall it pretends to be.
	func _draw_door(q: Vector2i, kind: String, c: float) -> void:
		var up := MapDoor.upright(mp, q)
		var along := Vector2(0, 1) if up else Vector2(1, 0)
		var across := Vector2(along.y, along.x)
		var mid := Vector2(q) + Vector2(0.5, 0.5)
		var wood := Color(0.55, 0.33, 0.13)
		var rim := Color(0.98, 0.8, 0.4)
		if kind == "secret":
			draw_dashed_line(_to_screen(mid - along * 0.5), _to_screen(mid + along * 0.5), Color(0.85, 0.6, 1.0), maxf(3.0, c * 0.14), maxf(4.0, c * 0.16))
			return
		var a := mid - along * 0.5 - across * 0.15
		var b := mid + along * 0.5 + across * 0.15
		if kind == "open":
			# the second leaf of a wide door turns the other way
			var post := 0.42 if MapDoor.at(mp, q - Vector2i(along)) != "" else -0.42
			a = mid + along * (post - 0.08) - across * 0.5
			b = mid + along * (post + 0.08) + across * 0.5
		var r := Rect2(_to_screen(a), _to_screen(b) - _to_screen(a)).abs()
		draw_rect(r, wood)
		draw_rect(r, rim, false, 2.0)
		if kind == "lock":
			draw_circle(_to_screen(mid), maxf(3.0, c * 0.11), rim)
			draw_circle(_to_screen(mid), maxf(1.5, c * 0.05), Color(0.1, 0.05, 0.02))

	## Where to draw a piece: on its way from the square it has just left.
	func _slid(ref: String, x: int, y: int) -> Vector2:
		var to := Vector2(x, y)
		if _seen.has(ref) and _seen[ref] != to and ref != drag_ref:
			_slide[ref] = [_seen[ref], Time.get_ticks_msec()]
		_seen[ref] = to
		if not _slide.has(ref):
			return to
		var t := (Time.get_ticks_msec() - int(_slide[ref][1])) / SLIDE_MS
		if t >= 1.0:
			_slide.erase(ref)
			return to
		return (_slide[ref][0] as Vector2).lerp(to, ease(t, 0.4))

	func set_remote(id: int, who: String, m: Dictionary) -> void:
		if m.is_empty():
			remote.erase(id)
		else:
			remote[id] = {"who": who, "m": m, "until": Time.get_ticks_msec() + REMOTE_MS}
		queue_redraw()

	## Point of the screen in squares from the corner of the grid.
	func board_at(p: Vector2) -> Vector2:
		return ((p - pan) / zoom - _origin()) / _cell()

	func _to_screen(b: Vector2) -> Vector2:
		return pan + (_origin() + b * _cell()) * zoom

	func set_eyes(who: String) -> void:
		eyes = who
		queue_redraw()

	## What the chosen eyes see, "" for the master's own view.
	func _codes() -> String:
		if eyes == "" or not MapLight.on(mp) or str(mp.id) != str(app.state.data.get("map_active", "")):
			return ""
		return MapLight.codes(app.state, "" if eyes == "*" else eyes)

	## Black where nobody has been, dark on what is only remembered. Four dots a
	## square, so that the edges are soft without showing the square beyond.
	func _draw_fog(codes: String, o: Vector2, c: float) -> void:
		var n := GameState.map_size(mp)
		if _fog_key != codes + str(n):
			_fog_key = codes + str(n)
			var im := Image.create(n.x + 2, n.y + 2, false, Image.FORMAT_RGBA8)
			for y in n.y + 2:
				for x in n.x + 2:
					var k := codes[clampi(y - 1, 0, n.y - 1) * n.x + clampi(x - 1, 0, n.x - 1)]
					im.set_pixel(x, y, Color(0.02, 0.015, 0.03, {"0": 1.0, "1": 0.62, "2": 0.3}.get(k, 0.0)))
			im.resize((n.x + 2) * 4, (n.y + 2) * 4, Image.INTERPOLATE_NEAREST)
			_fog_tex = ImageTexture.create_from_image(im)
		draw_texture_rect(_fog_tex, Rect2(o - Vector2(c, c), Vector2(n.x + 2, n.y + 2) * c), false)

	func set_paint(kind: String) -> void:
		paint = kind
		queue_redraw()

	func _paint_at(p: Vector2) -> void:
		var sq := square_at(p)
		app.state.set_terrain(str(mp.id), sq.x, sq.y, "" if paint == "clear" else paint)
		queue_redraw()

	## The area drawn by the master on the map in play, {} when there is none.
	func shape() -> Dictionary:
		var live: bool = not mp.is_empty() and str(mp.id) == str(app.state.data.get("map_active", ""))
		return measure if live and not measure.is_empty() and str(measure.k) != "line" else {}

	## Pieces caught by it.
	func caught() -> Array:
		var m := shape()
		if m.is_empty():
			return []
		var cells: Array = MapSight.area(mp, m).cells
		return mp.tokens.filter(func(t): return MapPiece.caught(MapPiece.rect(app.state, t), cells)).map(func(t): return str(t.ref))

	## "Cono 9 m: prende Aria, Goblin" (every piece, hidden ones too: master only).
	func measure_text(m: Dictionary) -> String:
		if m.is_empty() or mp.is_empty():
			return ""
		var a := MapSight.area(mp, m)
		var txt := "%s %s m" % [MapMeasure.NAMES[m.k], GameState._m(a.m)]
		if m.k == "line":
			return txt + (" (1 casella)" if a.len == 1 else " (%d caselle)" % a.len)
		var hit: Array = []
		for t in mp.tokens:
			var e: Dictionary = app.state.find_entity(t.ref)
			if not e.is_empty() and MapPiece.caught(MapPiece.rect(app.state, t), a.cells):
				hit.append(str(e.name))
		return txt + (": prende " + ", ".join(hit) if not hit.is_empty() else ": nessuna pedina")

	func _draw_measure(m: Dictionary, col: Color, who: String) -> void:
		var a := MapMeasure.from(m)
		var b := MapMeasure.to(m)
		var ar := MapSight.area(mp, m)
		var n := GameState.map_size(mp)
		var c := _cell() * zoom
		for q in ar.cells:
			if q.x >= 0 and q.y >= 0 and q.x < n.x and q.y < n.y:
				draw_rect(Rect2(_to_screen(Vector2(q)), Vector2(c, c)), Color(col, 0.28))
		if m.k == "line":
			draw_line(_to_screen(a), _to_screen(b), Color(0, 0, 0, 0.6), 7.0, true)
			draw_line(_to_screen(a), _to_screen(b), col, 4.0, true)
			draw_circle(_to_screen(b), 5.0, col)
		elif m.k == "circle":
			draw_arc(_to_screen(a), ar.len * c, 0, TAU, 72, col, 3.0, true)
		else:
			var pts := PackedVector2Array()
			for p in MapMeasure.outline(m.k, a, b):
				pts.append(_to_screen(p))
			pts.append(pts[0])
			draw_polyline(pts, col, 3.0, true)
		for t in mp.tokens:
			var r := MapPiece.rect(app.state, t)
			if MapPiece.caught(r, ar.cells):
				draw_arc(_to_screen(MapPiece.center(r)), c * 0.5 * r.size.x, 0, TAU, 40, Color(1, 0.35, 0.1), 4.0, true)
		var txt := ("%s: " % who if who != "" else "") + GameState._m(ar.m) + " m"
		var font := ThemeDB.fallback_font
		var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		var at := (_to_screen(b) + Vector2(12, -34)).clamp(Vector2.ZERO, (size - sz - Vector2(12, 4)).max(Vector2.ZERO))
		draw_rect(Rect2(at, sz + Vector2(12, 4)), Color(0, 0, 0, 0.75))
		draw_string(font, at + Vector2(6, sz.y - 3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)

	func set_map(m: Dictionary) -> void:
		if str(m.get("id", "")) != str(mp.get("id", "")):
			measure = {}
			_stroke = []
			_marks = []
			_seen = {}
			_slide = {}
			if on_measure.is_valid():
				on_measure.call_deferred()
		mp = m
		if mp.is_empty():
			tex = null
			tex_file = ""
		elif str(mp.file) != tex_file:
			tex_file = str(mp.file)
			var img := Image.load_from_file(GameState.map_path(tex_file))
			tex = ImageTexture.create_from_image(img) if img else null
			fit_next = true
		if fit_next and size.x > 10:
			fit()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and (fit_next or fitted) and not mp.is_empty():
			fit()

	func fit() -> void:
		if mp.is_empty() or size.x < 10:
			return
		fit_next = false
		fitted = true
		zoom = minf(size.x / float(mp.w), size.y / float(mp.h))
		pan = (size - Vector2(float(mp.w), float(mp.h)) * zoom) / 2.0
		queue_redraw()

	func zoom_by(f: float, at := Vector2(-1, -1)) -> void:
		if at.x < 0:
			at = size / 2.0
		fitted = false
		var nz := clampf(zoom * f, 0.05, 8.0)
		pan = at - (at - pan) * (nz / zoom)
		zoom = nz
		queue_redraw()

	func _cell() -> float:
		return float(mp.cell)

	func _origin() -> Vector2:
		return Vector2(fposmod(float(mp.ox), _cell()), fposmod(float(mp.oy), _cell()))

	func square_at(p: Vector2) -> Vector2i:
		var img_p := (p - pan) / zoom - _origin()
		return Vector2i(floori(img_p.x / _cell()), floori(img_p.y / _cell()))

	func square_center(x: int, y: int) -> Vector2:
		return pan + (_origin() + Vector2(x + 0.5, y + 0.5) * _cell()) * zoom

	func center_square() -> Vector2i:
		if mp.is_empty():
			return Vector2i.ZERO
		return square_at(size / 2.0)

	func _token_at(p: Vector2) -> String:
		var q := board_at(p)
		for t in mp.tokens:
			var r := MapPiece.rect(app.state, t)
			if MapPiece.center(r).distance_to(q) <= 0.45 * r.size.x:
				return str(t.ref)
		return ""

	## Top-left square of a piece held by its middle at that point of the screen.
	func _drop_square(ref: String, p: Vector2) -> Vector2i:
		return MapPiece.anchor(board_at(p), MapPiece.space(app.state.find_entity(ref)))

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.FIELD)
		if mp.is_empty() or tex == null:
			return
		draw_texture_rect(tex, Rect2(pan, Vector2(float(mp.w), float(mp.h)) * zoom), false)
		var n := GameState.map_size(mp)
		var o := pan + _origin() * zoom
		var c := _cell() * zoom
		if bool(mp.grid):
			var col := Color(0.0, 0.0, 0.0, 0.45)
			for i in n.x + 1:
				draw_line(o + Vector2(i * c, 0), o + Vector2(i * c, n.y * c), col, 1.0)
			for j in n.y + 1:
				draw_line(o + Vector2(0, j * c), o + Vector2(n.x * c, j * c), col, 1.0)
		else:
			draw_rect(Rect2(o, Vector2(n.x, n.y) * c), Color(0, 0, 0, 0.35), false, 1.0)
		# walls and low obstacles: plain to see while painting, faint otherwise
		for kind in [["walls", Color(0.85, 0.2, 0.15)], ["low", Color(0.95, 0.7, 0.2)], ["tall", Color(0.35, 0.8, 0.35)], ["gaps", Color(0.35, 0.55, 1.0)]]:
			for k in (MapSight.gaps(mp) if kind[0] == "gaps" else mp.get(kind[0], [])):
				if kind[0] == "walls" and mp.get("doors", {}).has(k):
					continue
				var w := str(k).split(",")
				var wr := Rect2(o + Vector2(int(w[0]), int(w[1])) * c, Vector2(c, c)).grow(-1.0)
				if paint != "":
					draw_rect(wr, Color(kind[1], 0.45))
				draw_rect(wr, Color(kind[1], 0.9 if paint != "" else 0.35), false, 2.0)
		for k in mp.get("doors", {}):
			_draw_door(MapDoor.square(k), str(mp.doors[k]), c)
		_draw_zones(mp, o, c)
		for k in mp.get("difficult", []):
			var q := str(k).split(",")
			var r0 := Rect2(o + Vector2(int(q[0]), int(q[1])) * c, Vector2(c, c))
			draw_rect(r0, Color(0.43, 0.24, 0.06, 0.28))
			for s in [1, 2, 3]:
				draw_line(r0.position + Vector2(s * c / 3.0, 0), r0.position + Vector2(0, s * c / 3.0), Color(0.24, 0.11, 0.02, 0.6), 1.0)
			for s in [1, 2]:
				draw_line(r0.position + Vector2(c, s * c / 3.0), r0.position + Vector2(s * c / 3.0, c), Color(0.24, 0.11, 0.02, 0.6), 1.0)
		# fixed lights
		for l in mp.get("lights", []):
			var lp := square_center(int(l.x), int(l.y))
			draw_circle(lp, c * 0.3, Color(1, 0.75, 0.2, 0.35))
			draw_circle(lp, c * 0.14, Color(1, 0.85, 0.4))
			if paint in ["torch", "blaze"]:
				draw_arc(lp, (int(l.b) + int(l.d) + 0.5) * c, 0, TAU, 48, Color(1, 0.8, 0.3, 0.7), 1.5, true)
		var codes := _codes()
		if codes != "":
			_draw_fog(codes, o, c)
		for s in MapInk.of(app.state, str(mp.id)):
			_draw_stroke(s.p, Color(Color(MapInk.TINTS[int(s.c)]), 0.5 if bool(s.hide) else 1.0), c)
		if not _stroke.is_empty():
			_draw_stroke(_stroke, Color(MapInk.TINTS[ink_tint]), c)
		# places of the scene, for the master only (never sent to the phones)
		for s in (mp.get("signs", []) if codes == "" else []):
			var at := _to_screen(Vector2(float(s.x) + 0.5, float(s.y) + 0.5))
			var fs := int(clampf(c * 0.36, 11, 20))
			var w: float = ThemeDB.fallback_font.get_string_size(str(s.t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_rect(Rect2(at - Vector2(w / 2.0 + 4, fs * 0.75), Vector2(w + 8, fs * 1.5)), Color(0, 0, 0, 0.6))
			draw_string(ThemeDB.fallback_font, at + Vector2(-w / 2.0, fs * 0.36), str(s.t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.93, 0.7))
		var st: GameState = app.state
		var cur_ref := ""
		if bool(st.ini().active):
			cur_ref = str(st.current_combatant().get("ref", ""))
		for t in mp.tokens:
			var e := st.find_entity(t.ref)
			if e.is_empty():
				continue
			if codes != "" and not st.is_pc(str(t.ref)) and not (bool(e.get("revealed", false)) and MapLight.any_in_sight(mp, codes, MapPiece.rect(st, t))):
				continue
			var s := MapPiece.space(e)
			var half := Vector2.ONE * s / 2.0
			var p := _to_screen(_slid(str(t.ref), int(t.x), int(t.y)) + half)
			var to := _drop_square(str(t.ref), drag_pos)
			if t.ref == drag_ref:
				# where it will land, and the piece under the finger
				if Rect2i(Vector2i.ZERO, n).encloses(Rect2i(to.x, to.y, s, s)):
					draw_rect(Rect2(o + Vector2(to) * c, Vector2(c, c) * s), Color(UI.ACCENT, 0.32))
				p = drag_pos
			_draw_token(e, st.side(str(t.ref)) == "pc", p, c * (0.5 * s - 0.08), t.ref == cur_ref, t.ref == selected)
			if t.ref == drag_ref:
				var far := maxi(absi(to.x - int(t.x)), absi(to.y - int(t.y)))
				if far > 0:
					_draw_measure({"k": "line", "x0": int(t.x) + half.x, "y0": int(t.y) + half.y, "x1": to.x + half.x, "y1": to.y + half.y}, UI.ACCENT, "")
		if str(mp.id) == str(st.data.get("map_active", "")):
			for id in remote.keys():
				if Time.get_ticks_msec() > int(remote[id].until):
					remote.erase(id)
				else:
					_draw_measure(remote[id].m, UI.INFO, remote[id].who)
		if not measure.is_empty():
			_draw_measure(measure, UI.WARN, "")
		fx.draw(self, _to_screen, c)
		_draw_marks(c)

	## What the spells left on the ground, with an edge and the name.
	func _draw_zones(mp: Dictionary, o: Vector2, c: float) -> void:
		for z in Zones.all(app.state):
			if str(z.map) != str(mp.id) or z.cells.is_empty():
				continue
			var col := UI.MAGIC
			if z.has("fog"):
				col = Color(0.76, 0.81, 0.85)
			elif z.has("silence"):
				col = UI.INFO
			elif z.has("solid"):
				col = UI.WARN
			elif str(z.act.get("type", "")) == "Fuoco":
				col = UI.ACCENT
			var on := {}
			for k in z.cells:
				on[Zones.square(str(k))] = true
			var top := Vector2(INF, INF)
			for q: Vector2i in on:
				var p := o + Vector2(q) * c
				draw_rect(Rect2(p, Vector2(c, c)), Color(col, 0.26))
				for e in [[Vector2i.UP, Vector2.ZERO, Vector2(c, 0)], [Vector2i.DOWN, Vector2(0, c), Vector2(c, c)], [Vector2i.LEFT, Vector2.ZERO, Vector2(0, c)], [Vector2i.RIGHT, Vector2(c, 0), Vector2(c, c)]]:
					if not on.has(q + e[0]):
						draw_line(p + e[1], p + e[2], col, 2.0)
				if p.y < top.y or (p.y == top.y and p.x < top.x):
					top = p
			var f := UI.display_font()
			var w := f.get_string_size(str(z.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_rect(Rect2(top - Vector2(0, 22), Vector2(w + 10, 21)), Color(UI.BG, 0.88))
			draw_string(f, top + Vector2(5, -6), str(z.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.HEAD)

	func _draw_token(e: Dictionary, pc: bool, p: Vector2, r: float, cur: bool, sel: bool) -> void:
		var fill := UI.INFO.darkened(0.45) if pc else UI.RED.darkened(0.45)
		var down := int(e.get("hp", 1)) <= 0
		if down:
			fill = Color(0.3, 0.3, 0.3)
		if not pc and not bool(e.get("revealed", false)):
			fill.a = 0.55
		draw_circle(p + Vector2(r * 0.08, r * 0.12), r, Color(0, 0, 0, 0.45))
		draw_circle(p, r, fill)
		var key := Art.key_for(e, "pc" if pc else "monster")
		var at: Texture2D = Art.texture(key) if key != "" and r >= 14 else null
		if at:
			var s := r * 1.3
			draw_texture_rect(at, Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(1, 1, 1, fill.a))
		else:
			var font := ThemeDB.fallback_font
			var fs := maxi(8, int(r * 0.85))
			var txt := _initials(str(e.name))
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, p + Vector2(-tw / 2.0, fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		draw_arc(p, r, 0, TAU, 32, UI.INFO if pc else UI.RED, maxf(2.0, r * 0.1), true)
		if cur:
			draw_arc(p, r * 1.18, 0, TAU, 40, UI.ACCENT, maxf(2.5, r * 0.12), true)
		if sel:
			draw_arc(p, r * 1.32, 0, TAU, 40, Color.WHITE, 2.0, true)
		if down:
			draw_line(p - Vector2(r, r) * 0.6, p + Vector2(r, r) * 0.6, Color(0.9, 0.1, 0.1), 3.0)
			draw_line(p + Vector2(-r, r) * 0.6, p + Vector2(r, -r) * 0.6, Color(0.9, 0.1, 0.1), 3.0)

	static func _initials(n: String) -> String:
		var parts := n.strip_edges().split(" ", false)
		if parts.is_empty():
			return "?"
		var s := parts[0].left(1).to_upper()
		var last := parts[-1]
		if parts.size() > 1 and last.is_valid_int():
			s += last
		elif parts.size() > 1:
			s += last.left(1).to_upper()
		else:
			s += parts[0].substr(1, 1)
		return s

	func _measure_to(at: Vector2) -> void:
		if measure.is_empty():
			return
		var p := MapMeasure.snap_end(tool, board_at(at))
		measure.x1 = snappedf(p.x, 0.01)
		measure.y1 = snappedf(p.y, 0.01)
		queue_redraw()
		if on_measure.is_valid():
			on_measure.call()

	func _gui_input(ev: InputEvent) -> void:
		if mp.is_empty():
			return
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				zoom_by(1.12, mb.position)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				zoom_by(1.0 / 1.12, mb.position)
			elif mb.button_index == MOUSE_BUTTON_RIGHT and (tool != "" or paint != ""):
				panning = mb.pressed
			elif mb.button_index == MOUSE_BUTTON_LEFT and tool == "mark":
				if mb.pressed:
					_mark(mb.position)
			elif mb.button_index == MOUSE_BUTTON_LEFT and tool == "rub":
				if mb.pressed:
					MapInk.rub(app.state, str(mp.id), board_at(mb.position), maxf(0.35, 14.0 / (_cell() * zoom)))
			elif mb.button_index == MOUSE_BUTTON_LEFT and tool == "ink":
				if mb.pressed:
					_stroke = []
					_stroke_to(mb.position)
				else:
					_stroke_end()
			elif mb.button_index == MOUSE_BUTTON_LEFT and tool != "":
				if mb.pressed:
					var p := MapMeasure.snap_start(tool, board_at(mb.position))
					measure = {"k": tool, "x0": p.x, "y0": p.y, "x1": p.x, "y1": p.y}
				_measuring = mb.pressed
				_measure_to(mb.position)
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var ref := _token_at(mb.position)
				if ref != "":
					app.state.remove_token(str(mp.id), ref)
			elif mb.button_index == MOUSE_BUTTON_LEFT and paint != "":
				_painting = mb.pressed
				if mb.pressed:
					_paint_at(mb.position)
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					moved = 0.0
					drag_ref = _token_at(mb.position)
					drag_pos = mb.position
					panning = drag_ref == ""
					_hold = Time.get_ticks_msec() if panning else 0
					_hold_at = mb.position
				else:
					_hold = 0
					var door := square_at(mb.position)
					if drag_ref != "":
						_seen.erase(drag_ref)  # it is already there, under the mouse
						var sq := _drop_square(drag_ref, mb.position)
						var ref := drag_ref
						drag_ref = ""
						selected = ref
						if moved > 4.0 and not app.state.drag_token(str(mp.id), ref, sq.x, sq.y):
							app.toast("Lì la pedina non ci sta: casella occupata, muro o bordo della mappa")
						app.ui_dirty = true
					elif moved < 6.0 and MapDoor.at(mp, door) != "":
						var err := MapDoor.toggle(app.state, str(mp.id), door)
						if err != "":
							app.toast(err)
					elif moved < 4.0 and selected != "":
						selected = ""
						app.ui_dirty = true
					panning = false
					queue_redraw()
			accept_event()
		elif ev is InputEventMouseMotion:
			var mm: InputEventMouseMotion = ev
			moved += mm.relative.length()
			if not _stroke.is_empty() and mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_stroke_to(mm.position)
			elif _measuring:
				_measure_to(mm.position)
			elif _painting:
				_paint_at(mm.position)
			elif drag_ref != "":
				drag_pos = mm.position
				queue_redraw()
			elif panning:
				fitted = false
				pan += mm.relative
				queue_redraw()
			accept_event()
		elif ev is InputEventMagnifyGesture:
			var mg: InputEventMagnifyGesture = ev
			zoom_by(mg.factor, mg.position)
			accept_event()
		elif ev is InputEventPanGesture:
			var pg: InputEventPanGesture = ev
			fitted = false
			pan -= pg.delta * 20.0
			queue_redraw()
			accept_event()
