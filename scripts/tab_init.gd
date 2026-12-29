extends VBoxContainer
## Initiative: whose turn it is and what they do, the ranking with scores,
## damage and healing. A fight starts by itself: the monsters roll, the
## phones ask the players, and the first turn opens when all have a score.

var app
var head_lbl: Label
var diff_lbl: Label  # encounter difficulty of the fight
var list: VBoxContainer
var panel  # turn panel: what the current combatant does (turn_panel.gd)
var amounts: Dictionary = {}
var clock: Control  # turn timer (clock_row.gd)
var last_turn := ""  # "round:combatant id" shown last time, to animate changes
var last_hp: Dictionary = {}  # ref -> hp shown last time
var btn_next: Button
var btn_new: Button
var btn_miss: Button
var in_fight: Array = []  # buttons that make sense only during a fight
var opening := false  # the first turn opens when every score is in
var foe_turn := ""  # turn already played by the app ("Tutti i nemici giocano da soli")

const FOE_WAIT := 1.2  # seconds before a monster acts, and before it passes


func setup(a) -> void:
	app = a
	head_lbl = UI.engrave(UI.lbl("", 30, UI.HEAD))
	head_lbl.clip_text = true
	head_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_lbl.custom_minimum_size = Vector2(200, 0)
	btn_new = UI.color_btn("Nuovo combattimento", UI.ACCENT, _new_combat, 60)
	btn_next = UI.color_btn("Turno successivo", UI.ACCENT, func(): app.state.next_turn(), 60)
	btn_next.add_theme_font_size_override("font_size", 24)
	btn_miss = UI.color_btn("Tira per chi manca", UI.WARN, func(): app.state.roll_monster_initiative(true, true), 60)
	btn_miss.tooltip_text = "Tira l'iniziativa di chi non ha ancora risposto dal telefono"
	var back := UI.btn("Turno precedente", func(): app.state.prev_turn(), 60)
	add_child(UI.hbox([head_lbl, btn_miss, back, btn_next, btn_new], 10))
	var add := UI.btn("Aggiungi combattente", _add_dialog, 46)
	var stop := UI.color_btn("Termina combattimento", UI.RED, _end_dialog, 46)
	clock = preload("res://scripts/clock_row.gd").new()
	clock.setup(app.state)
	clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(UI.flow([add, stop, clock], 10))
	in_fight = [back, btn_next, add, stop]
	diff_lbl = UI.wrap_lbl("", 18)
	panel = preload("res://scripts/turn_panel.gd").new()
	panel.setup(app)
	list = UI.vbox([], 6)
	add_child(UI.scroll(UI.vbox([panel, diff_lbl, list], 12)))


## Everybody has a score: the fight opens. And monsters that play alone.
func _automatic() -> void:
	var st: GameState = app.state
	var ini: Dictionary = st.ini()
	if not ini.active or ini.combatants.is_empty():
		opening = false
		return
	var cur: Dictionary = st.current_combatant()
	if cur.is_empty():
		if opening and _missing() == 0:
			opening = false
			st.next_turn.call_deferred()
		return
	opening = false
	var key := "%d:%s" % [int(ini.round), str(cur.id)]
	if not bool(st.data.get("foes_auto", false)) or key == foe_turn or st.side(str(cur.ref)) != "foe" or st.is_pc(str(cur.ref)):
		return
	foe_turn = key
	await get_tree().create_timer(FOE_WAIT).timeout
	if not _still(key):
		return
	panel.play_foe(func():
		await get_tree().create_timer(FOE_WAIT * 1.5).timeout
		if _still(key):
			st.next_turn())


## The same turn is still open and the master has not switched the help off.
func _still(key: String) -> bool:
	var st: GameState = app.state
	return is_inside_tree() and bool(st.ini().active) and bool(st.data.get("foes_auto", false)) and key == "%d:%s" % [int(st.ini().round), str(st.current_combatant().get("id", ""))]


func _missing() -> int:
	return app.state.ini().combatants.filter(func(c): return int(c.score) == Rules.NO_SCORE).size()


func refresh() -> void:
	panel.refresh()
	var ini: Dictionary = app.state.ini()
	var cur: Dictionary = app.state.current_combatant()
	var miss := _missing() if ini.active else 0
	if not ini.active:
		head_lbl.text = "Nessun combattimento in corso"
	elif cur.is_empty():
		head_lbl.text = "Aspetto l'iniziativa di %d" % miss if miss > 0 else "Pronti: tutti hanno l'iniziativa"
	else:
		head_lbl.text = "Round %d, tocca a %s" % [int(ini.round), cur.get("name", "?")]
	for b in in_fight:
		b.visible = ini.active
	btn_new.visible = not ini.active
	btn_miss.visible = ini.active and miss > 0
	btn_next.text = "Turno successivo" if not cur.is_empty() else "Comincia"
	clock.visible = ini.active
	diff_lbl.visible = not ini.combatants.is_empty()
	UI.difficulty_line(diff_lbl, app.state.combat_encounter())
	_automatic()
	UI.clear(list)
	if ini.combatants.is_empty():
		list.add_child(UI.wrap_lbl("Premi \"Nuovo combattimento\" e scegli chi combatte. L'app tira l'iniziativa dei mostri, la chiede ai telefoni e apre il primo turno da sola.", 22, UI.DIM))
		return
	for c in ini.combatants:
		var e: Dictionary = app.state.find_entity(c.ref)
		if e.is_empty():
			continue
		var is_cur: bool = c.id == ini.current
		var row := UI.hbox([], 5)
		var img_key := Art.key_for(e, c.type)
		var ally: bool = app.state.side(str(c.ref)) == "pc"
		var score := int(c.score)
		var sp := UI.spin(-10, 60, score if score != Rules.NO_SCORE else 0, func(v): app.state.set_score(c.id, v), 84)
		sp.tooltip_text = "Iniziativa (bonus %s)" % Rules.fmt_mod(c.mod)
		UI.named(sp, "Iniziativa di %s" % e.name)
		if score == Rules.NO_SCORE:
			sp.get_line_edit().text = ""
			sp.get_line_edit().placeholder_text = "?"
		row.add_child(sp)
		row.add_child(Art.avatar(img_key, 50, str(e.name)))
		var name_box := UI.vbox([], 0)
		name_box.add_child(UI.engrave(UI.lbl(str(e.name), 23, UI.HEAD if is_cur else UI.TEXT)))
		var sub := "Personaggio" if c.type == "pc" else str(e.get("kind", "Mostro"))
		if c.type == "monster" and ally:
			sub += ", alleato"
		if c.type == "monster" and not bool(e.get("revealed", false)):
			sub += ", nascosto"
		name_box.add_child(UI.lbl(sub, 16, (UI.INFO if ally else UI.RED).lerp(UI.TEXT, 0.35)))
		name_box.custom_minimum_size = Vector2(190, 0)
		row.add_child(name_box)
		var hp_text := "PF %d/%d" % [int(e.hp), int(e.hp_max)]
		if int(e.get("hp_temp", 0)) > 0:
			hp_text += " +%d" % int(e.hp_temp)
		var hp_col := UI.RED if int(e.hp) <= 0 else (UI.WARN if int(e.hp) * 2 <= int(e.hp_max) else UI.TEXT)
		var hp_l := UI.lbl(hp_text, 22, hp_col)
		hp_l.custom_minimum_size = Vector2(116, 0)
		row.add_child(hp_l)
		row.add_child(UI.lbl("CA %d" % int(e.ac), 22))
		# the status may be long ("Sconfitto", conditions...): it takes the free
		# space and is cut, so the row never grows past the window
		var status := UI.lbl(app.state.status_of(e), 18, UI.DIM)
		status.clip_text = true
		status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status.tooltip_text = status.text
		status.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(status)
		var amt := UI.spin(1, 999, int(amounts.get(c.ref, 5)), func(v): amounts[c.ref] = v, 76)
		row.add_child(amt)
		row.add_child(CombatUI.damage_btn(app, c.ref, func(): return UI.spin_value(amt), 52))
		row.add_child(UI.color_btn("Cura", UI.GREEN, func(): app.state.change_hp(c.ref, UI.spin_value(amt)), 52))
		var cm: MenuButton = app.tab_players._cond_menu(e)
		cm.text = "Cond."
		cm.custom_minimum_size.y = 52
		row.add_child(cm)
		if c.type == "monster":
			row.add_child(UI.btn("Nemico" if ally else "Alleato", func(): app.state.update_monster(c.ref, {"ally": not bool(e.get("ally", false))}), 52))
		row.add_child(UI.btn("Rimuovi", func(): app.state.combat_remove(c.id), 52))
		var content: Control = row
		var conds := str(e.get("conditions", "")).strip_edges()
		var extra: Array = [row]
		var defs := Rules.defenses_text(e)
		if conds != "" or defs != "":
			var info := (("Condizioni: " + conds + "   ") if conds != "" else "") + defs
			extra.append(UI.lbl(info.strip_edges(), 16, UI.MAGIC))
		if c.type == "pc" and int(e.hp) <= 0:
			# Same death-save controls as the Players tab.
			extra.append(app.tab_players._death_row(e))
		if extra.size() > 1:
			content = UI.vbox(extra, 6)
		var card := UI.card(content, UI.PANEL2 if is_cur else UI.PANEL, 10)
		list.add_child(card)
		if is_cur:
			_pulse(card)
		var hp_now := int(e.hp)
		if last_hp.has(c.ref) and int(last_hp[c.ref]) != hp_now:
			_hp_flash(card, hp_now < int(last_hp[c.ref]))
		last_hp[c.ref] = hp_now
		if is_cur:
			var key := "%d:%s" % [int(ini.round), str(c.id)]
			if key != last_turn:
				if last_turn != "" and is_visible_in_tree():
					app.turn_banner(str(e.name), "Round %d, tocca a" % int(ini.round), img_key)
				last_turn = key


func _new_combat() -> void:
	var box := UI.vbox([], 6)
	var checks: Dictionary = {}
	box.add_child(UI.lbl("Personaggi", 22, UI.HEAD))
	for c in app.state.characters():
		var cb := UI.check(str(c.name), true)
		checks[c.id] = cb
		box.add_child(cb)
	box.add_child(UI.lbl("Mostri e PNG", 22, UI.HEAD))
	for m in app.state.monsters():
		var cb := UI.check("%s  (PF %d/%d)%s" % [m.name, int(m.hp), int(m.hp_max), "" if m.revealed else "  - nascosto"], int(m.hp) > 0)
		checks[m.id] = cb
		box.add_child(cb)
	app.show_modal("Nuovo combattimento", box, [
		["Annulla", app.close_modal],
		["Inizia", _start_combat.bind(checks), UI.ACCENT],
	])


func _start_combat(checks: Dictionary) -> void:
	var refs: Array = []
	for id in checks:
		if checks[id].button_pressed:
			refs.append(id)
	app.close_modal()
	app.state.combat_start(refs)
	opening = true
	app.state.roll_monster_initiative(true)
	app.state.request_player_initiative()


func _add_one(id: String) -> void:
	app.state.combat_add(id)
	app.close_modal()


func _add_dialog() -> void:
	var box := UI.vbox([], 6)
	var any := false
	for e in app.state.characters() + app.state.monsters():
		if app.state.in_combat(e.id):
			continue
		any = true
		box.add_child(UI.btn("Aggiungi %s" % e.name, _add_one.bind(str(e.id)), 52))
	if not any:
		box.add_child(UI.wrap_lbl("Tutti sono già in combattimento. Aggiungi nuovi mostri dal Bestiario.", 20, UI.DIM))
	app.show_modal("Aggiungi combattente", box)


## The card of whoever is acting: an ember edge that lights up once.
func _pulse(card: PanelContainer) -> void:
	UI.edge(card, UI.ACCENT)


## Quick red (damage) or green (healing) flash on a row whose PF changed.
func _hp_flash(card: Control, damage: bool) -> void:
	card.self_modulate = Color(1.8, 0.6, 0.5) if damage else Color(0.7, 1.7, 0.8)
	var tw := card.create_tween()
	tw.tween_property(card, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if damage:
		var base := card.position.x
		var sh := card.create_tween()
		for dx in [8, -7, 5, -3, 0]:
			sh.tween_property(card, "position:x", base + dx, 0.05)


## End of the fight: XP of the defeated, and of the foes the party got past
## without killing them. Then, with enough XP, the way to the next level.
func _end_dialog() -> void:
	var st: GameState = app.state
	var xp := 0
	var n := 0
	for id in st.ini().get("defeated", []) + st.ini().get("overcome", []):
		var m := st.find_entity(str(id))
		if not m.is_empty():
			xp += int(m.get("xp", 0))
			n += 1
	var got := UI.wrap_lbl("", 22)
	var chosen := {}
	var left := st.foes_left()
	var heads := maxi(1, st.characters().size())
	var show := func():
		var tot := xp
		for f in left:
			if chosen.has(f.id):
				tot += int(f.xp)
		got.text = "%s\nPE: %s, cioè %s a testa." % [("Nemici sconfitti: %d." % n) if n > 0 else "Nessun nemico sconfitto.", Rules.fmt_thousands(tot), Rules.fmt_thousands(int(tot / heads))]
	var box := UI.vbox([got], 8)
	if not left.is_empty():
		box.add_child(UI.wrap_lbl("Nemici ancora in piedi. Spunta quelli superati in altro modo: fuggiti, arresi, ingannati, risparmiati. Valgono gli stessi PE di una vittoria.", 18, UI.DIM))
		var boxes: Array = []
		var all := UI.check("Tutti", false, func(on):
			for c in boxes:
				c.button_pressed = on)
		if left.size() > 1:
			box.add_child(all)
		for f in left:
			var c := UI.check("%s (%s PE)" % [f.name, Rules.fmt_thousands(int(f.xp))], false, func(on):
				if on:
					chosen[f.id] = true
				else:
					chosen.erase(f.id)
				show.call())
			boxes.append(c)
			box.add_child(c)
	show.call()
	app.show_modal("Terminare il combattimento?", box, [
		["Annulla", app.close_modal],
		["Termina", func():
			for id in chosen:
				st.foe_overcome(id)
			app.close_modal()
			st.combat_end()
			LevelDialog.offer(app), UI.RED],
	], 640)
