extends SceneTree
# Dnd The Game, fights on the phones: actions per turn and walls on the map.
# godot --headless --path . -s tests/combat_rules_test.gd

var fails := 0


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func _init() -> void:
	var st := GameState.new()
	st.persist = false
	st.new_campaign("prova")
	var f := st.add_character("Bruno", "")
	st.update_character(f.id, {"cls": "Guerriero", "level": 5, "speed": 9, "hp": 40, "hp_max": 40,
		"attacks": [{"name": "Spada lunga", "bonus": 6, "damage": "1d8+3"}, {"name": "Pugnale", "bonus": 6, "damage": "1d4+3"}],
		"spells": []})
	var m := st.add_monster({"name": "Ogre", "ac": 11, "hp": 200, "init_mod": -1, "notes": "Clava +6, 2d8+4"})
	st.combat_start([f.id, m.id])
	# Bruno's turn
	var guard := 0
	while str(st.current_combatant().get("ref", "")) != f.id and guard < 5:
		st.next_turn()
		guard += 1
	st.find_entity(m.id)["revealed"] = true
	var acts := Actions.phone_actions(st, f.id)
	var sword := -1
	var dagger := -1
	for i in acts.size():
		if acts[i].name == "Spada lunga":
			sword = i
		if acts[i].name == "Pugnale":
			dagger = i
	var msg := {"name": "Spada lunga", "i": sword, "targets": [m.id]}
	check("attack 1 of 2", Actions.phone_act(st, f.id, msg).ok)
	check("attack 2 of 2 (Extra Attack)", Actions.phone_act(st, f.id, msg).ok)
	var third := Actions.phone_act(st, f.id, msg)
	check("third attack refused", not third.ok, third.get("error", ""))
	var off := Actions.phone_act(st, f.id, {"name": "Pugnale", "i": dagger, "targets": [m.id]})
	check("light weapon in the other hand as bonus action", off.ok, off.get("error", ""))
	var off2 := Actions.phone_act(st, f.id, {"name": "Pugnale", "i": dagger, "targets": [m.id]})
	check("bonus action only once", not off2.ok)
	var tr := Actions.phone_turn(st, f.id)
	check("phone sees nothing left", tr.actions.all(func(a): return a.ok == false or a.name in ["Azione impetuosa", "Recuperare energie"]), tr.actions.filter(func(a): return a.ok != false).map(func(a): return a.name))
	check("Scatto needs the action", not st.maneuver(f.id, "dash").ok)
	st.next_turn()
	st.next_turn()
	check("new turn: action again", Actions.phone_act(st, f.id, msg).ok)

	# obstacles on a drawn map
	var info := SceneArt.make_map("cantina", 24, 16)
	check("cellar has walls and props", info.blocked.size() > 60, info.blocked.size())
	check("border wall blocked", info.blocked.has("0,0"))
	var mp := st.add_map("Scena: Cantina", info.img)
	mp["blocked"] = info.blocked
	mp["difficult"] = info.difficult
	mp["tokens"] = []
	st.set_map_active(str(mp.id))
	check("no piece on a wall", not st.place_token(str(mp.id), f.id, 0, 0))
	check("piece on the floor", st.place_token(str(mp.id), f.id, 6, 8))
	st.place_token(str(mp.id), m.id, 12, 8)
	var e := st.player_move(f.id, 0, 8)
	check("move into the wall refused", e != "", e)
	var far := st.player_move(f.id, 6 + 7, 8 - 6)
	check("too far refused", far != "", far)
	check("short move ok", st.player_move(f.id, 7, 8) == "")
	var mp2 := mp.duplicate(true)
	mp2["blocked"] = ["8,7", "8,8", "8,9"]
	mp2["difficult"] = []
	check("path around a wall", GameState.path_cost(mp2, Vector2i(7, 8), Vector2i(9, 8)) == 4, GameState.path_cost(mp2, Vector2i(7, 8), Vector2i(9, 8)))
	check("no path onto a wall", GameState.path_cost(mp2, Vector2i(7, 8), Vector2i(8, 8)) == -1)
	print("FAILS ", fails)
	quit(1 if fails else 0)
