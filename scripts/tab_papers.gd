extends HBoxContainer
## Sheets shown to the players and private messages (Papers).

const SHOWN := Color(0.18, 0.42, 0.25)

var app
var sheets: VBoxContainer
var people: HFlowContainer
var talk: VBoxContainer
var talk_scroll: ScrollContainer
var write_edit: LineEdit
var send_btn: Button
var who := ""  # character whose messages are open
var _pics := {}  # file -> small texture
var _talk_sig := ""


func setup(a) -> void:
	app = a
	add_theme_constant_override("separation", 12)
	sheets = UI.vbox([], 8)
	var left := UI.vbox([
		UI.hbox([UI.title("Fogli per i giocatori"), UI.spacer(), UI.color_btn("Nuovo foglio", SHOWN, _form.bind(""), 50)]),
		UI.wrap_lbl("Un'immagine, un testo o tutti e due: una lettera, il ritratto di un PNG, un simbolo. Si apre sul telefono di chi scegli tu.", 17, UI.DIM),
		UI.scroll(sheets)], 8)
	people = UI.flow([], 8)
	talk = UI.vbox([], 6)
	talk_scroll = UI.scroll(talk)
	write_edit = UI.edit("", "Scrivi un messaggio")
	write_edit.max_length = Papers.MAX_MESSAGE
	write_edit.keep_editing_on_text_submit = true
	write_edit.text_submitted.connect(func(_t): _send())
	send_btn = UI.color_btn("Invia", SHOWN, _send, 48)
	var right := UI.vbox([
		UI.title("Messaggi privati"),
		UI.wrap_lbl("Li legge solo il giocatore scelto. Non vanno sullo schermo condiviso né nella cronaca.", 17, UI.DIM),
		people, talk_scroll, UI.hbox([write_edit, send_btn])], 8)
	for side in [[left, 1.25], [right, 1.0]]:
		var c := UI.card(side[0], UI.PANEL, 14)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = side[1]
		add_child(c)
	# also while the master is writing, when the tabs are not redrawn
	app.state.whispered.connect(func(_c, _m): if is_visible_in_tree(): _refresh_talk())


func refresh() -> void:
	_refresh_sheets()
	_refresh_talk()


# -------------------------------------------------------------------- sheets
func _names(ids: Array) -> String:
	return ", ".join(ids.map(func(c): return str(app.state.find_entity(str(c)).get("name", ""))).filter(func(n): return n != ""))


func _status(h: Dictionary) -> String:
	var txt := "Non mostrato"
	if h.to.has("*"):
		txt = "Mostrato a tutti"
	elif _names(h.to) != "":
		txt = "Mostrato a " + _names(h.to)
	var seen := _names(h.seen)
	if seen != "":
		txt += ". Letto da " + seen
	return txt


func _refresh_sheets() -> void:
	UI.clear(sheets)
	var st: GameState = app.state
	var all: Array = st.data.get("handouts", [])
	if all.is_empty():
		sheets.add_child(UI.wrap_lbl("Ancora nessun foglio.", 20, UI.DIM))
	for i in range(all.size() - 1, -1, -1):
		var h: Dictionary = all[i]
		var id := str(h.id)
		var shown: bool = not h.to.is_empty()
		var title := UI.lbl(str(h.title), 23, Color.WHITE)
		title.clip_text = true
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var info := UI.vbox([title, UI.wrap_lbl(_status(h) + (". Sullo schermo condiviso" if bool(h.screen) else ""), 17, UI.GREEN if shown or bool(h.screen) else UI.DIM)], 4)
		if str(h.text) != "":
			var t := str(h.text).replace("\n", " ")
			info.add_child(UI.wrap_lbl(t.left(140) + ("…" if t.length() > 140 else ""), 17, UI.DIM))
		var top := UI.hbox([UI.expand(info)], 12)
		var pic := _picture(str(h.file))
		if pic:
			top.add_child(pic)
			top.move_child(pic, 0)
		var row := UI.flow([
			UI.color_btn("Mostra a tutti", SHOWN, func(): Papers.show_to(st, id, ["*"]), 46),
			UI.btn("Scegli a chi", _choose.bind(id), 46),
			UI.btn("Togli dallo schermo" if bool(h.screen) else "Sullo schermo", func(): Papers.on_screen(st, id, not bool(h.screen)), 46)])
		if shown:
			row.add_child(UI.btn("Ritira", func(): Papers.show_to(st, id, []), 46))
		row.add_child(UI.btn("Modifica", _form.bind(id), 46))
		row.add_child(UI.color_btn("Elimina", Color(0.35, 0.12, 0.1), func(): app.confirm("Eliminare il foglio \"%s\"? Sparisce anche dai telefoni e non si può annullare." % h.title, func(): Papers.remove(st, id)), 46))
		sheets.add_child(UI.card(UI.vbox([top, row], 8), Color(0.16, 0.13, 0.1), 10))


func _picture(file: String) -> Control:
	if file == "":
		return null
	if not _pics.has(file):
		var img := Image.load_from_file(Papers.path(file)) if FileAccess.file_exists(Papers.path(file)) else null
		if img == null:
			return UI.lbl("Immagine\nmancante", 15, UI.RED)
		var f := 96.0 / maxi(img.get_width(), img.get_height())
		img.resize(maxi(1, int(img.get_width() * f)), maxi(1, int(img.get_height() * f)), Image.INTERPOLATE_LANCZOS)
		if _pics.size() > 60:
			_pics.clear()
		_pics[file] = ImageTexture.create_from_image(img)
	var r := TextureRect.new()
	r.texture = _pics[file]
	r.custom_minimum_size = Vector2(96, 96)
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


## Who receives the sheet; whoever is left out no longer has it.
func _choose(id: String) -> void:
	var st: GameState = app.state
	var h := Papers.find(st, id)
	if h.is_empty():
		return
	if st.characters().is_empty():
		app.toast("Non ci sono ancora personaggi")
		return
	var boxes := {}
	var list := UI.vbox([], 6)
	for c in st.characters():
		boxes[str(c.id)] = UI.check(str(c.name), Papers.shown_to(h, str(c.id)))
		list.add_child(boxes[str(c.id)])
	app.show_modal("A chi mostro \"%s\"?" % h.title, list, [
		["Annulla", app.close_modal],
		["Mostra", func():
			Papers.show_to(st, id, boxes.keys().filter(func(c): return boxes[c].button_pressed))
			app.close_modal(), SHOWN]], 560)


## New sheet (id "") or changes to one. The picture waits in `pick` until saved.
func _form(id: String, title_text := "", body_text := "", pick := {}) -> void:
	var st: GameState = app.state
	var h := Papers.find(st, id)
	if pick.is_empty():
		pick = {"img": null, "name": "", "drop": false}
		title_text = str(h.get("title", ""))
		body_text = str(h.get("text", ""))
	var title := UI.edit(title_text, "Titolo (es. Lettera del sindaco)")
	title.max_length = Papers.MAX_TITLE
	var text := TextEdit.new()
	text.text = body_text
	text.placeholder_text = "Testo da leggere (facoltativo se c'è un'immagine)"
	text.custom_minimum_size = Vector2(0, 210)
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var has: bool = pick.img != null or (str(h.get("file", "")) != "" and not pick.drop)
	var state_lbl := UI.lbl(str(pick.name) if pick.img != null else ("C'è già un'immagine" if has else "Nessuna immagine"), 18, UI.DIM)
	state_lbl.clip_text = true
	var row := UI.hbox([UI.btn("Cambia immagine" if has else "Scegli immagine", func():
		app.pick_image("Immagine del foglio", func(img, nm): _form(id, title.text, text.text, {"img": img, "name": nm, "drop": false})), 48)])
	if has:
		row.add_child(UI.btn("Togli", func(): _form(id, title.text, text.text, {"img": null, "name": "", "drop": true}), 48))
	row.add_child(UI.expand(state_lbl))
	var save := func(to: Array) -> void:
		var made := id
		var ok := false
		if h.is_empty():
			made = str(Papers.add(st, title.text, text.text, pick.img).get("id", ""))
			ok = made != ""
		else:
			ok = Papers.edit(st, id, title.text, text.text, pick.img, pick.drop)
		if not ok:
			app.toast("Serve un testo o un'immagine")
			return
		if not to.is_empty():
			Papers.show_to(st, made, to)
		app.close_modal()
	var buttons := [["Annulla", app.close_modal], ["Salva", save.bind([])]]
	if h.is_empty():
		buttons.append(["Salva e mostra a tutti", save.bind(["*"]), SHOWN])
	app.show_modal("Nuovo foglio" if h.is_empty() else "Modifica foglio", UI.vbox([title, row, text], 10), buttons)


# ------------------------------------------------------------------ messages
func _refresh_talk() -> void:
	var st: GameState = app.state
	var chars := st.characters()
	if not chars.any(func(c): return str(c.id) == who):
		# start from whoever has written
		who = ""
		for c in chars:
			if who == "" or (int(Papers.thread(st, str(c.id)).master) > 0 and int(Papers.thread(st, who).master) == 0):
				who = str(c.id)
	if who != "":
		Papers.read(st, who, true)
	var w := Papers.thread(st, who)
	var sig := str([st.data.id, who, w.l.size(), w.l[-1] if not w.l.is_empty() else "", w.player, chars.map(func(c): return [c.id, c.name, Papers.thread(st, str(c.id)).master])])
	if sig == _talk_sig:
		return  # nothing new: the master may be reading further up
	_talk_sig = sig
	UI.clear(people)
	for c in chars:
		var id := str(c.id)
		var n := int(Papers.thread(st, id).master)
		var txt := str(c.name) + (" (%d)" % n if n > 0 else "")
		var pick := func(): _open(id)
		people.add_child(UI.color_btn(txt, Color(0.42, 0.31, 0.1), pick, 46) if id == who else UI.btn(txt, pick, 46))
	UI.clear(talk)
	write_edit.editable = who != ""
	send_btn.disabled = who == ""
	if who == "":
		talk.add_child(UI.wrap_lbl("Servono dei personaggi: aggiungili nella scheda Giocatori.", 18, UI.DIM))
		return
	var nm := str(st.find_entity(who).name)
	if w.l.is_empty():
		talk.add_child(UI.wrap_lbl("Nessun messaggio con %s." % nm, 18, UI.DIM))
	for e in w.l:
		var mine := bool(e.m)
		var box := UI.card(UI.vbox([UI.lbl("%s, %s" % ["Tu" if mine else nm, e.t], 14, UI.DIM), UI.wrap_lbl(str(e.x), 19)], 2),
			Color(0.24, 0.18, 0.09) if mine else Color(0.12, 0.17, 0.25), 8)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(60, 0)
		talk.add_child(UI.hbox([gap, box] if mine else [box, gap], 0))
	if int(w.player) > 0 and bool(w.l[-1].m):
		talk.add_child(UI.lbl("%s non l'ha ancora letto" % nm, 14, UI.DIM))
	# to the last line, once the labels know their height
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(talk_scroll):
		talk_scroll.scroll_vertical = int(talk_scroll.get_v_scroll_bar().max_value)


func _open(id: String) -> void:
	who = id
	_refresh_talk()


func _send() -> void:
	if who == "" or not Papers.write(app.state, who, write_edit.text, true):
		return
	write_edit.clear()
