extends SceneTree
# Turn timer: countdown, warning, end of the turn, pause, who has it.
# godot --headless --path . -s tests/clock_test.gd

var fails := 0
var rang: Array = []


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func cur(st: GameState) -> String:
	return str(st.current_combatant().get("ref", ""))


func to_turn(st: GameState, id: String) -> void:
	for i in 5:
		if cur(st) != id:
			st.next_turn()


func _init() -> void:
	var st := GameState.new()
	st.persist = false
	st.new_campaign("Prova")
	st.turn_clock.connect(func(ref, what): rang.append([ref, what]))
	var a := str(st.add_character("Aria", "").id)
	var b := str(st.add_character("Pip", "").id)
	for id in [a, b]:
		st.update_character(id, {"hp": 20, "hp_max": 20, "ac": 12, "cls": "Mago", "level": 5, "spells": [{"name": "Scudo", "lvl": 1, "prep": true}]})
	var g = st.add_monster({"name": "Orco", "hp": 30, "ac": 11, "notes": "Ascia +6, 1d12+4"})
	st.turn_tick(0.0)
	st.combat_start([a, b, str(g.id)])
	to_turn(st, a)
	st.turn_tick(500.0)
	check("off by default", cur(st) == a and st.clock_view(a).is_empty())
	st.set_turn_timer(60, true)
	st.turn_tick(20.0)
	var v := st.clock_view(a)
	check("counts down", v.left == 40.0 and v.total == 60 and v.me and not v.stop, v)
	check("the others see it too", not st.clock_view(b).me and st.screen_view().init.clock.name == "Aria" and st.player_view(b).init.clock.left == 40.0)
	st.turn_tick(31.0)
	st.turn_tick(1.0)
	check("one warning at ten seconds", rang == [[a, "warn"]], rang)
	st.clock_pause(true)
	st.turn_tick(100.0)
	check("pause", cur(st) == a and st.clock_view(a).stop)
	st.clock_pause(false)
	st.clock_add(30)
	st.turn_tick(5.0)
	check("more time", is_equal_approx(st.clock_left, 33.0), st.clock_left)
	st.turn_tick(100.0, true)
	check("stands still while the narrator speaks", is_equal_approx(st.clock_left, 33.0) and st.clock_view(a).stop)
	st.turn_tick(34.0)
	check("time over: the turn passes", cur(st) != a and rang.back() == [a, "end"], rang)
	to_turn(st, str(g.id))
	st.turn_tick(500.0)
	check("monsters have no timer", cur(st) == str(g.id) and st.clock_view(a).is_empty())
	to_turn(st, b)
	st.turn_tick(0.0)
	check("a new turn has the full time", st.clock_view(b).left == 60.0)
	st.find_entity(b).hp = 0
	st.turn_tick(500.0)
	check("nor the fallen", cur(st) == b and st.clock_view(b).is_empty())
	st.find_entity(b).hp = 20
	# a reaction being asked stops the clock
	st.react_ask = {"ref": a}
	st.turn_tick(30.0)
	check("stops while someone reacts", st.clock_left == 60.0 and st.clock_view(b).stop)
	st.react_ask = {}
	# only a warning
	st.set_turn_timer(30, false)
	rang.clear()
	st.turn_tick(40.0)
	st.turn_tick(40.0)
	check("told once, the turn stays", cur(st) == b and rang == [[b, "end"]], rang)
	# opened again with a fight under way: it waits for the master
	st.set_turn_timer(30, true)
	st._clock_key = "?"
	st.turn_tick(100.0)
	check("a reopened fight waits", cur(st) == b and st.clock_paused)
	st.clock_pause(false)
	st.turn_tick(31.0)
	check("then goes on", cur(st) != b)
	check("time in words", GameState.clock_text(90.0) == "1:30" and GameState.clock_text(4.2) == "0:05")
	var row = load("res://scripts/clock_row.gd").new()
	row.setup(st)
	to_turn(st, a)
	row._process(0.0)
	check("master row", row.opt.get_item_text(row.opt.selected) == "30 secondi" and row.lbl.text == "Aria  0:30", row.lbl.text)
	row.btn_pause.pressed.emit()
	row._process(0.0)
	check("pause button", st.clock_paused and row.btn_pause.text == "Riprendi")
	row.opt.select(0)
	row._set_timer()
	row._process(0.0)
	check("switched off", st.turn_secs() == 0 and not row.lbl.visible and st.clock_view(a).is_empty())
	row.free()
	print("clock test: %s" % ("OK" if fails == 0 else "%d FAILS" % fails))
	quit(1 if fails else 0)
