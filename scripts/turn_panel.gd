extends VBoxContainer
## Turn panel (Initiative tab): what the current combatant does, on whom, and
## the roll with every effect applied (see Actions). Two clicks are enough:
## the action, then the big button; the target is already chosen. A monster
## can play its whole turn by itself. "Ritocca" opens the numbers.

var app
var p_actor := ""
var p_name := ""  # name of the chosen action
var p_edit: Dictionary = {}  # chosen action, with the master's changes
var p_targets: Dictionary = {}  # ref -> true
var p_adv := "auto"
var p_push := false        # mastery Push: shove the target
var p_slot := 0
var p_pick := ""  # answer to what the spell asks (the type of damage, the animal...)
var p_shape: Dictionary = {}  # where the app would put the area
var p_tab := ""  # open group of actions
var p_open := false  # the numbers of the action are shown
var p_result: Array = []
var p_result_title := ""
var playing := false  # a monster is acting by itself
var result_box: Control = null  # shown after a roll; scrolled into view

const GROUPS := [["Attacchi", "Attacchi"], ["Incantesimi", "Incantesimi"], ["Speciali", "Capacità"], ["Azioni", "Altre azioni"], ["Personalizzata", "Libera"]]
const MODES := ["attack", "save", "auto", "heal", "effect"]
const ADV := ["auto", "adv", "none", "dis"]


func setup(a) -> void:
	app = a
	add_theme_constant_override("separation", 8)


## Rebuilt on every change (the HP shown on the targets stay fresh), except
## while the master is typing in one of its fields.
func refresh(force := false) -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if not force and fo != null and is_ancestor_of(fo) and fo is LineEdit:
		return
	UI.clear(self)
	var st: GameState = app.state
	var ini: Dictionary = st.ini()
	var cur: Dictionary = st.current_combatant()
	if not ini.active or cur.is_empty():
		return
	var actor_id := str(cur.ref)
	var actor := st.find_entity(actor_id)
	if actor.is_empty():
		return
	var acts := Actions.list_for(st, actor_id)
	var still := false
	for a in acts:
		if a.name == p_name:
			still = true
	if actor_id != p_actor or not still:
		p_actor = actor_id
		p_open = false
		# a creature without attacks starts from the blank action, not from Dodge
		_choose(acts[0] if str(acts[0].group) != "Azioni" else acts[-1])
	var pc := st.is_pc(actor_id)
	var box := UI.vbox([], 12)
	box.add_child(_head(actor, pc))
	if not pc and not MonsterAI.foes(st, actor_id).is_empty() and st.holder(actor_id) == "":
		box.add_child(_auto_row(actor))
	box.add_child(_tabs(acts))
	box.add_child(_choices(acts, actor, actor_id))
	box.add_child(_chosen(actor, actor_id, pc))
	result_box = null
	if not p_result.is_empty():
		result_box = _result_box()
		box.add_child(result_box)
	add_child(UI.edge(UI.card(box, UI.PANEL, 16), UI.INFO if st.side(actor_id) == "pc" else UI.RED))


## The monster plays alone: once, or at every turn of the fight.
func _auto_row(actor: Dictionary) -> Control:
	var st: GameState = app.state
	var go := UI.color_btn("Gioca il turno di %s" % actor.name, UI.ACCENT, play_foe, 60)
	go.add_theme_font_size_override("font_size", 24)
	go.disabled = playing
	var every := UI.check("Tutti i nemici giocano da soli", bool(st.data.get("foes_auto", false)), func(on):
		st.data["foes_auto"] = on
		st.touch())
	every.tooltip_text = "Al loro turno scelgono bersaglio e attacco, si muovono, tirano e passano il turno"
	return UI.hbox([go, every], 18)


## Moves, picks and rolls for the monster whose turn it is.
func play_foe(then := Callable()) -> void:
	var st: GameState = app.state
	var ref := str(st.current_combatant().get("ref", ""))
	if playing or ref == "" or st.is_pc(ref):
		return
	playing = true
	MonsterAI.play(st, ref, st.rng if "rng" in st else RandomNumberGenerator.new(), func(title, lines):
		playing = false
		p_result = lines
		p_result_title = title
		if is_inside_tree():
			refresh(true)
		if then.is_valid():
			then.call())


func _tabs(acts: Array) -> Control:
	var row := UI.hbox([], 6)
	for g in GROUPS:
		var n := acts.filter(func(a): return str(a.group) == g[0]).size()
		if n == 0:
			continue
		var b := UI.btn(str(g[1]) if g[0] == "Personalizzata" else "%s  %d" % [g[1], n], func():
			p_tab = g[0]
			refresh(true), 44)
		b.toggle_mode = true
		b.set_pressed_no_signal(p_tab == g[0])
		row.add_child(b)
	return row


func _choices(acts: Array, actor: Dictionary, actor_id: String) -> Control:
	var st: GameState = app.state
	var choices := UI.flow([], 6)
	for a in acts:
		if str(a.group) != p_tab:
			continue
		var on: bool = a.name == p_name
		var b := UI.color_btn(_action_label(a), UI.MAGIC if a.group == "Incantesimi" else (UI.RED if a.group == "Attacchi" else UI.PANEL2), _pick.bind(a), 48)
		if on:
			UI.paint(b, UI.ACCENT)
		elif Actions.action_cost(st, actor_id, a) == "":
			b.modulate.a = 0.45  # already used this turn: the master can still do it
		b.tooltip_text = str(a.get("note", ""))
		choices.add_child(b)
	if p_tab == "Azioni":
		for mv in [["dash", "Scatto", "Raddoppia il movimento di questo turno"], ["disengage", "Disimpegno", "Si allontana senza attacchi di opportunità"],
				["stand", "Rialzati", "Costa metà del movimento"]]:
			if mv[0] == "stand" and not Actions.has_cond(actor, "Prono"):
				continue
			var done := st.turn_flag(mv[0], actor_id)
			var m := UI.color_btn(str(mv[1]) + (": fatto" if done else ""), UI.PANEL2, _maneuver.bind(str(mv[0])), 48)
			m.tooltip_text = str(mv[2])
			m.disabled = done
			choices.add_child(m)
	return choices


## The chosen action in one place: what it asks, on whom, the button.
func _chosen(actor: Dictionary, actor_id: String, pc: bool) -> Control:
	var st: GameState = app.state
	var box := UI.vbox([], 10)
	var ask: Array = Actions.picks(str(p_edit.get("pick", "")))
	if not ask.is_empty():
		if not ask.has(p_pick):
			p_pick = str(ask[0])
		var row := UI.flow([UI.lbl(Actions.pick_title(str(p_edit.pick)), 18, UI.DIM)], 6)
		for o in ask:
			var b := UI.btn(str(o), func():
				p_pick = str(o)
				refresh(true), 42)
			b.toggle_mode = true
			b.set_pressed_no_signal(p_pick == str(o))
			row.add_child(b)
		box.add_child(row)
	if int(p_edit.get("lvl", -1)) >= 1 and pc:
		box.add_child(_slots(actor))
	if not str(p_edit.get("flags", "")).split(" ").has("me"):
		box.add_child(_targets_box(actor_id))
	var names: Array = []
	for ref in p_targets:
		names.append(str(st.find_entity(ref).get("name", "?")))
	var many := names.size() > 3
	var go := UI.color_btn(p_name + ("" if names.is_empty() or names == [str(actor.name)] else " su " + ("%d bersagli" % names.size() if many else ", ".join(names))), UI.ACCENT, _execute, 60)
	go.add_theme_font_size_override("font_size", 24)
	go.custom_minimum_size.x = 340
	var more := UI.btn("Ritocca i numeri", func():
		p_open = not p_open
		refresh(true), 48)
	more.toggle_mode = true
	more.set_pressed_no_signal(p_open)
	var line := UI.flow([go, more], 10)
	for f in ClassActs.follow_ups(st, actor_id, Actions.list_for(st, actor_id)) if pc else []:
		line.add_child(UI.color_btn("Aggiungi %s" % f.name, UI.WARN, _follow.bind(f), 48))
	box.add_child(line)
	var info := _info(pc)
	if info != "":
		box.add_child(UI.wrap_lbl(info, 17, UI.DIM))
	if p_open:
		box.add_child(UI.card(_details(actor, pc), UI.BG, 12))
	return box


## A smite or a stunning blow right after the hit, on the same target.
func _follow(f: Dictionary) -> void:
	for a in Actions.list_for(app.state, p_actor):
		if a.name == f.name:
			_choose(a)
			p_targets = {str(f.on): true}
			_execute()
			return


func _slots(actor: Dictionary) -> Control:
	Rules.sync_slots(actor)
	var row := UI.flow([UI.lbl("Slot", 18, UI.DIM)], 6)
	var any := false
	for l in range(int(p_edit.lvl), 10):
		var top := int(actor.slots_max[l - 1])
		if top == 0:
			continue
		any = true
		var free := top - int(actor.slots_used[l - 1])
		var b := UI.btn("%d° livello, %d liberi" % [l, free], func():
			p_slot = l
			refresh(true), 42)
		b.toggle_mode = true
		b.set_pressed_no_signal(p_slot == l)
		row.add_child(b)
	return row if any else UI.lbl("Nessuno slot di questo livello", 18, UI.RED)


func _head(actor: Dictionary, pc: bool) -> Control:
	var head := UI.hbox([], 12)
	head.add_child(Art.avatar(Art.key_for(actor, "pc" if pc else "monster"), 64, str(actor.name)))
	var who := UI.engrave(UI.lbl(str(actor.name), 32, UI.HEAD))
	var facts := "PF %d/%d   CA %d   %s" % [int(actor.hp), int(actor.hp_max), int(actor.ac), Actions.economy_text(app.state, str(actor.id))]
	head.add_child(UI.vbox([who, UI.lbl(facts.strip_edges(), 18, UI.DIM)], 0))
	if str(actor.get("conditions", "")) != "":
		head.add_child(UI.lbl(str(actor.conditions), 18, UI.MAGIC))
	head.add_child(UI.spacer())
	if str(actor.get("concentration", "")) != "":
		head.add_child(UI.lbl("Concentrato su %s" % actor.concentration, 18, UI.INFO))
		head.add_child(UI.btn("Fine concentrazione", _end_concentration.bind(str(actor.id)), 44))
	return head


## Scatto, Disimpegno, Rialzati: at once, without targets or dice.
func _maneuver(kind: String) -> void:
	var st: GameState = app.state
	var r := st.maneuver(p_actor, kind)
	if not r.ok:
		app.toast(str(r.error))
		return
	p_result = [str(r.line)]
	p_result_title = "Round %d - %s" % [int(st.ini().round), st.find_entity(p_actor).name]
	refresh(true)


func _end_concentration(id: String) -> void:
	var e: Dictionary = app.state.find_entity(id)
	if not e.is_empty():
		e.concentration = ""
		app.state.touch()


func _action_label(a: Dictionary) -> String:
	var t := str(a.name)
	match str(a.mode):
		"attack":
			t += "  %+d" % int(a.bonus)
			if int(a.times) > 1:
				t += " x%d" % int(a.times)
		"save":
			t += "  TS %s CD %d" % [str(a.save).capitalize(), int(a.dc)]
		"heal":
			t += "  cura"
	if str(a.dmg) != "" and str(a.mode) != "effect":
		t += "  " + str(a.dmg)
	if int(a.lvl) == 0:
		t += "  (trucchetto)"
	elif int(a.lvl) > 0:
		t += "  (%d°)" % int(a.lvl)
	if bool(a.conc):
		t += "  [C]"
	return t


func _pick(a: Dictionary) -> void:
	_choose(a)
	refresh(true)


## Picks an action and sensible targets: the first enemy still standing,
## the most wounded ally for a healing, oneself for a buff; nobody for an
## area (the master ticks who is caught in it).
func _choose(a: Dictionary) -> void:
	var st: GameState = app.state
	p_name = str(a.name)
	p_tab = str(a.group)
	p_edit = a.duplicate(true)
	p_adv = "auto"
	p_slot = int(a.lvl)
	p_pick = ""
	p_shape = {}
	if p_slot >= 1 and st.is_pc(p_actor):
		var ch := st.find_entity(p_actor)
		Rules.sync_slots(ch)
		for l in range(p_slot, 10):
			if int(ch.slots_used[l - 1]) < int(ch.slots_max[l - 1]):
				p_slot = l
				break
	p_targets = {}
	var mode := str(a.mode)
	var friendly := mode == "heal" or (mode == "effect" and str(a.cond) in ["", "Invisibile"])
	if str(a.get("flags", "")).split(" ").has("foe"):
		friendly = false
	if AreaAim.wanted(st, p_actor, a) and app.tab_map.view.caught().is_empty():
		var put := AreaAim.best(st, p_actor, a)
		p_shape = put.get("shape", {})
		for ref in put.get("targets", []):
			p_targets[ref] = true
		return
	if int(a.targets) == 0 and not friendly:
		for ref in app.tab_map.view.caught():
			p_targets[ref] = true
		return
	if friendly and mode != "heal":
		p_targets[p_actor] = true
		return
	var best := ""
	var best_ratio := 2.0
	var best_far := 0.0
	for c in st.ini().combatants:
		var e := st.find_entity(c.ref)
		if e.is_empty():
			continue
		var ally: bool = st.friends(str(c.ref), p_actor)
		if mode == "heal":
			var ratio := float(e.hp) / maxf(1.0, float(e.hp_max))
			if ally and ratio < best_ratio:
				best = c.ref
				best_ratio = ratio
		elif not ally and int(e.hp) > 0 and st.sees(p_actor, c.ref):
			# the nearest one; without a map, the first
			var far := st.map_dist_m(p_actor, str(c.ref))
			far = far if far >= 0.0 else 999.0
			if best == "" or far < best_far:
				best = c.ref
				best_far = far
	if best != "":
		p_targets[best] = true


func _set_mode(i: int) -> void:
	p_edit.mode = MODES[i]
	refresh(true)


func _details(_actor: Dictionary, _pc: bool) -> Control:
	var a := p_edit
	var f := UI.flow([], 8)
	f.add_child(UI.option(["Tiro per colpire", "Tiro salvezza", "Colpisce sempre", "Cura", "Solo effetto"], MODES.find(str(a.mode)), _set_mode, 190))
	match str(a.mode):
		"attack":
			f.add_child(UI.lbl("Bonus", 18, UI.DIM))
			f.add_child(UI.spin(-10, 30, int(a.bonus), func(v): p_edit.bonus = v, 90))
			f.add_child(UI.lbl("Attacchi", 18, UI.DIM))
			f.add_child(UI.spin(1, 10, int(a.times), func(v): p_edit.times = v, 80))
			f.add_child(UI.option(["Vantaggio: automatico", "Vantaggio", "Normale", "Svantaggio"], ADV.find(p_adv), func(i): p_adv = ADV[i], 220))
		"save":
			var abl: Array = Rules.ABILITIES
			f.add_child(UI.lbl("TS di", 18, UI.DIM))
			f.add_child(UI.option(abl.map(func(x): return Actions.ABILITY_NAMES.get(x, x)), maxi(0, abl.find(str(a.save))), func(i): p_edit.save = abl[i], 170))
			f.add_child(UI.lbl("CD", 18, UI.DIM))
			f.add_child(UI.spin(1, 30, int(a.dc), func(v): p_edit.dc = v, 80))
			f.add_child(UI.check("Metà danni se lo supera", bool(a.half), func(on): p_edit.half = on))
		"auto":
			f.add_child(UI.lbl("Volte", 18, UI.DIM))
			f.add_child(UI.spin(1, 10, int(a.times), func(v): p_edit.times = v, 80))
	if str(a.mode) != "effect":
		f.add_child(UI.lbl("Cura" if str(a.mode) == "heal" else "Danni", 18, UI.DIM))
		f.add_child(UI.edit(str(a.dmg), "es. 2d6+3", func(t): p_edit.dmg = t, 120))
		if str(a.mode) != "heal":
			f.add_child(_type_opt(str(a.type), "type"))
			f.add_child(UI.lbl("+", 18, UI.DIM))
			f.add_child(UI.edit(str(a.dmg2), "altri danni", func(t): p_edit.dmg2 = t, 110))
			f.add_child(_type_opt(str(a.type2), "type2"))
	if str(a.mode) != "heal":
		var conds: Array = ["Nessuna condizione"]
		for c in Rules.CONDITIONS:
			conds.append(c[0])
		if str(a.cond) != "" and not conds.has(str(a.cond)):
			conds.append(str(a.cond))
		var lab: String = {"attack": "Se colpisce:", "save": "Se fallisce:", "auto": "Applica:", "effect": "Applica:"}.get(str(a.mode), "")
		f.add_child(UI.lbl(lab, 18, UI.DIM))
		f.add_child(UI.option(conds, maxi(0, conds.find(str(a.cond))), func(i): p_edit.cond = "" if i == 0 else conds[i], 210))
	var mastery := str(a.get("mastery", ""))
	if mastery == "push":
		f.add_child(UI.check("Spingi di 3 m", p_push, func(on): p_push = on))
	return f


## What the dice will do, in words.
func _info(pc: bool) -> String:
	var a := p_edit
	var info: Array = []
	var mastery := str(a.get("mastery", ""))
	if mastery != "":
		info.append("Padronanza, %s: %s" % Weapons.MASTERY[mastery])
	var hs: Dictionary = a.get("hit_save", {})
	if not hs.is_empty():
		info.append("Se colpisce: TS %s CD %d%s" % [Actions.ABILITY_NAMES.get(str(hs.save), hs.save), int(hs.dc), (" o " + str(hs.cond).to_lower()) if str(hs.cond) != "" else ""])
	if bool(a.get("conc", false)):
		info.append("Richiede concentrazione")
	if int(a.get("lvl", -1)) >= 1 and pc and str(a.get("upcast", "")) != "":
		info.append("+%s per ogni livello di slot in più" % a.upcast)
	if bool(a.get("up_times", false)):
		info.append("+1 dardo o raggio per ogni livello di slot in più")
	if str(a.get("note", "")) != "":
		info.append(str(a.note))
	return ". ".join(info)


func _type_opt(cur: String, key: String) -> OptionButton:
	var items: Array = ["Tipo..."]
	items.append_array(Rules.DAMAGE_TYPES)
	return UI.option(items, maxi(0, items.find(cur)), func(i): p_edit[key] = "" if i == 0 else items[i], 150)


## One target: a click replaces the other. Several: each click adds or removes.
func _toggle_target(on: bool, ref: String) -> void:
	if on:
		if int(p_edit.get("targets", 1)) == 1 and int(p_edit.get("times", 1)) <= 1:
			p_targets = {}
		p_targets[ref] = true
	else:
		p_targets.erase(ref)
	p_shape = {}
	refresh(true)


func _targets_box(actor_id: String) -> Control:
	var st: GameState = app.state
	var hint := ""
	var n := int(p_edit.get("targets", 1))
	if n == 0:
		hint = "Area già piazzata sui bersagli migliori: tocca per correggere" if not p_shape.is_empty() else "Area: scegli chi è colpito"
	elif n > 1:
		hint = "Fino a %d bersagli" % n
	elif int(p_edit.get("times", 1)) > 1 and str(p_edit.mode) in ["attack", "auto"]:
		hint = "Con più bersagli i colpi si dividono a turno"
	var f := UI.flow([], 6)
	var enemies: Array = []
	var allies: Array = []
	for c in st.ini().combatants:
		if st.find_entity(c.ref).is_empty() or Marks.absent(st, str(c.ref)):
			continue
		if st.friends(str(c.ref), actor_id):
			allies.append(c.ref)
		else:
			enemies.append(c.ref)
	var good := str(p_edit.mode) == "heal" or bool(p_edit.get("friendly", false))
	for ref in (allies + enemies if good else enemies + allies):
		f.add_child(_target(str(ref), actor_id))
	var col := UI.vbox([], 6)
	if hint != "":
		col.add_child(UI.lbl(hint, 17, UI.DIM))
	col.add_child(f)
	if str(p_edit.mode) == "attack" and p_targets.size() == 1 and p_adv == "auto":
		var t := str(p_targets.keys()[0])
		var aa := Actions.attack_adv(st, actor_id, p_edit, t, Actions.map_check(st, actor_id, p_edit, t))
		if int(aa[0]) != 0:
			col.add_child(UI.lbl("Tirerà con %s (%s)" % ["vantaggio" if int(aa[0]) > 0 else "svantaggio", ", ".join(aa[1])], 17, UI.WARN))
	return col


func _target(ref: String, actor_id: String) -> Button:
	var st: GameState = app.state
	var e := st.find_entity(ref)
	var txt := "%s\nPF %d/%d   CA %d" % [e.name, int(e.hp), int(e.hp_max), int(e.ac)]
	if ref != actor_id and st.map_dist_m(actor_id, ref) >= 0:
		var cov := st.map_cover(actor_id, ref)
		txt += "   %s m%s" % [GameState._m(st.map_dist_m(actor_id, ref)), (", " + str(MapSight.NAMES[cov])) if cov > 0 else ""]
	var b := UI.color_btn(txt, UI.INFO if st.friends(ref, actor_id) == (st.side(actor_id) == "pc") else UI.RED, Callable(), 60)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 17)
	b.toggle_mode = true
	var on := p_targets.has(ref)
	b.set_pressed_no_signal(on)
	if on:
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		sb.bg_color = UI.PANEL2.lerp(UI.ACCENT, 0.3)
		sb.border_color = UI.ACCENT
		sb.set_border_width_all(2)
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, sb)
	if int(e.hp) <= 0:
		b.modulate.a = 0.5
	b.toggled.connect(_toggle_target.bind(ref))
	return b


func _result_box() -> Control:
	var res := UI.vbox([UI.engrave(UI.lbl(p_result_title, 20, UI.HEAD))], 2)
	for l in p_result:
		var s := str(l)
		var col := UI.TEXT
		if s.contains("CRITICO") or s.contains("SCONFITTO") or s.contains("A TERRA"):
			col = UI.WARN
		elif s.contains("mancato") or s.contains("perde la concentrazione"):
			col = UI.DIM
		elif s.begins_with("Nota"):
			col = UI.INFO
		elif s.contains("subisce"):
			col = UI.RED.lerp(Color.WHITE, 0.45)
		elif s.contains("recupera"):
			col = UI.GREEN
		res.add_child(UI.wrap_lbl(s, 18, col))
	return UI.card(res, UI.BG, 12)


## Outcome of an action a player ran from their phone.
func show_result(_actor_id: String, title: String, lines: Array) -> void:
	p_result = lines
	p_result_title = title + "  (dal telefono)"
	refresh(true)


func _execute() -> void:
	var st: GameState = app.state
	var targets: Array = []
	# initiative order, so darts and rays follow what the master sees
	for c in st.ini().combatants:
		if p_targets.has(c.ref):
			targets.append(c.ref)
	var actor_name := str(st.find_entity(p_actor).get("name", "?"))
	var title := "Round %d - %s: %s" % [int(st.ini().round), actor_name, p_name]
	Reactions.act(st, p_actor, p_edit.duplicate(true), targets, {"adv": p_adv, "slot": p_slot, "shape": p_shape if not p_shape.is_empty() else app.tab_map.view.shape(),
		"pick": p_pick, "push": p_push},
		func(res): _done(title, res))


## The outcome, at once or after the reactions of the characters.
func _done(title: String, res: Dictionary) -> void:
	if not res.ok:
		app.toast(str(res.error))
		return
	p_result = res.lines
	p_result_title = title
	refresh(true)
	# bring the outcome into view (the panel sits in the tab's scroll area)
	await get_tree().process_frame
	await get_tree().process_frame
	var sc := get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null and is_instance_valid(result_box):
		(sc as ScrollContainer).ensure_control_visible(result_box)
