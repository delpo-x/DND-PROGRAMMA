extends SceneTree
# Limited sight on the battle map: lines of sight, light and darkness,
# darkvision, explored squares, and what each phone receives.
# godot --headless --path . -s tests/light_test.gd

var fails := 0
var st: GameState
var mp: Dictionary


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func code(who: String, x: int, y: int) -> String:
	return MapLight.code_at(mp, MapLight.codes(st, who), x, y)


func refs(who: String) -> Array:
	return st.player_view(who).map.tokens.map(func(t): return t.ref)


func _init() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Test luce")
	var img := Image.create(960, 640, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.4, 0.3))
	mp = st.add_map("Cripta", img)
	st.update_map(mp.id, {"cell": 40.0, "ox": 0.0, "oy": 0.0})  # 24 x 16
	var n := GameState.map_size(mp)
	check("board", n == Vector2i(24, 16), n)
	geometry(n)

	# two rooms: a wall on column 10 with a door at row 8
	mp["walls"] = []
	mp["blocked"] = []
	for y in 16:
		if y != 8:
			st.set_terrain(mp.id, 10, y, "wall")
	st.set_terrain(mp.id, 18, 3, "low")
	var a: Dictionary = st.add_character("Aria", "")
	var b: Dictionary = st.add_character("Bruno", "")
	var gob: Dictionary = st.add_monster({"name": "Goblin", "revealed": true, "notes": "Scimitarra +4, 1d6+2"})
	var orc: Dictionary = st.add_monster({"name": "Orco", "revealed": false})
	st.place_token(mp.id, a.id, 3, 3)
	st.place_token(mp.id, b.id, 16, 12)
	st.place_token(mp.id, gob.id, 20, 3)
	st.place_token(mp.id, orc.id, 5, 3)
	st.set_map_active(mp.id)
	check("no limits unless asked", st.player_view(a.id).map.fog == "" and refs(a.id).has(gob.id))
	st.set_vision(mp.id, {"vision": "own"})
	check("a code for every square", str(st.player_view(a.id).map.fog).length() == 24 * 16)
	check("own room in sight", code(a.id, 8, 14) == MapLight.CLEAR and code(a.id, 0, 0) == MapLight.CLEAR)
	check("face of the wall seen, room behind it not", code(a.id, 10, 3) == MapLight.CLEAR and code(a.id, 15, 3) == MapLight.NEVER)
	check("goblin hidden from Aria, shown to Bruno", not refs(a.id).has(gob.id) and refs(b.id).has(gob.id))
	check("companions always shown", refs(a.id).has(b.id))
	check("hidden monsters stay hidden", not refs(a.id).has(orc.id))
	check("terrain behind the wall not sent", st.player_view(a.id).map.low.is_empty() and st.player_view(b.id).map.low == ["18,3"])
	check("shared screen sees with the group", st.screen_view().map.tokens.size() == 3)
	st.set_vision(mp.id, {"vision": "party"})
	check("group sight", refs(a.id).has(gob.id) and code(a.id, 20, 3) == MapLight.CLEAR)
	st.set_vision(mp.id, {"vision": "own"})

	# exploring: what was seen stays, dark, without its creatures
	check("unseen square refused", st.player_move(a.id, 20, 10).contains("visto"))
	st.place_token(mp.id, a.id, 11, 8)
	check("through the door", refs(a.id).has(gob.id) and code(a.id, 20, 3) == MapLight.CLEAR)
	st.place_token(mp.id, a.id, 3, 3)
	check("room remembered, goblin gone", code(a.id, 20, 3) == MapLight.KNOWN and not refs(a.id).has(gob.id))
	check("explored square may be reached", st.player_move(a.id, 9, 8) == "")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(mp))
	check("memory survives saving", MapLight._bits(str(saved.seen[a.id]), 384) == MapLight._bits(str(mp.seen[a.id]), 384))
	st.place_token(mp.id, a.id, 3, 3)
	st.forget_map(mp.id)
	check("map forgotten", code(a.id, 20, 3) == MapLight.NEVER)

	# monsters nobody has met are not named anywhere
	st.place_token(mp.id, b.id, 4, 4)
	st.forget_map(mp.id)
	st.combat_start([a.id, b.id, gob.id])
	var order: Array = st.player_view(a.id).init.order.map(func(o): return o.name)
	check("unmet monster not in the turn order", order.size() == 2 and not order.has("Goblin"), order)
	check("nor in the list", st.player_view(a.id).monsters.is_empty())
	st.place_token(mp.id, b.id, 11, 8)
	check("met by one, known to all", st.player_view(a.id).init.order.size() == 3)
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	var targets := func(who: String) -> Array: return Actions.phone_turn(st, who).targets.map(func(t): return t.ref)
	check("not a target for who does not see it", not targets.call(a.id).has(gob.id))
	var reach: Array = st.player_view(a.id).map.reach
	check("reach only on explored squares", reach.size() > 10 and reach.all(func(k): return code(a.id, int(k.split(",")[0]), int(k.split(",")[1])) != MapLight.NEVER))
	var ev := {"k": "slash", "t": "", "by": gob.id, "name": "Scimitarra", "x": 20, "y": 3, "area": {}, "hits": [{"ref": a.id, "x": 3, "y": 3, "r": "dmg", "n": 3, "t": ""}]}
	check("blow from the dark: no origin", Actions.public_fx(st, ev, a.id).x == -1 and Actions.public_fx(st, ev, b.id).x == 20)

	# darkness, darkvision and lights
	st.place_token(mp.id, a.id, 14, 3)
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	check("target in full light", targets.call(a.id).has(gob.id))
	st.set_vision(mp.id, {"ambient": "dim"})
	check("dim light", code(a.id, 20, 3) == MapLight.DIM and targets.call(a.id).has(gob.id))
	st.set_vision(mp.id, {"ambient": "dark"})
	check("darkness: only the squares around", code(a.id, 15, 4) == MapLight.DIM and code(a.id, 17, 3) < MapLight.DIM and not targets.call(a.id).has(gob.id))
	var bow := {"name": "Arco lungo", "mode": "attack", "bonus": 5, "dmg": "1d8", "ranged": true, "note": ""}
	var adv := func(from: String, to: String) -> Array: return Actions.attack_adv(st, from, bow, to, Actions.map_check(st, from, bow, to))
	check("shooting into the dark: disadvantage", adv.call(a.id, gob.id)[0] == -1, adv.call(a.id, gob.id)[1])
	a.race = "Elfo dei boschi"
	st.touch()
	check("darkvision 18 m: dark as dim", code(a.id, 20, 3) == MapLight.DIM and code(a.id, 23, 13) < MapLight.DIM)
	check("no disadvantage with darkvision", adv.call(a.id, gob.id)[0] == 0)
	a.race = "Umano"
	check("torch", st.set_light(a.id, "torcia") and code(a.id, 18, 3) == MapLight.CLEAR and code(a.id, 21, 3) == MapLight.DIM and code(a.id, 23, 3) < MapLight.DIM)
	check("light stopped by the wall", code(a.id, 9, 3) != MapLight.CLEAR and code(a.id, 9, 3) != MapLight.DIM)
	check("unknown light refused", not st.set_light(a.id, "sole"))
	st.set_light(a.id, "")
	st.set_light(gob.id, "torcia")
	check("whoever carries a light is seen from afar", refs(a.id).has(gob.id))
	st.set_light(gob.id, "")
	st.set_terrain(mp.id, 20, 5, "torch")
	check("fixed light", refs(a.id).has(gob.id) and code(a.id, 20, 5) == MapLight.CLEAR and not GameState.is_blocked(mp, 20, 5))
	st.set_terrain(mp.id, 20, 5, "")
	check("fixed light taken away", mp.lights.is_empty() and not refs(a.id).has(gob.id))
	st.set_vision(mp.id, {"ambient": ""})
	st.toggle_condition(a.id, "Accecato")
	check("blinded", not refs(a.id).has(gob.id) and code(a.id, 15, 3) == MapLight.DIM)
	st.toggle_condition(a.id, "Accecato")
	check("reveal the ones on the map", st.reveal_on_map(mp.id) == 1 and bool(orc.revealed))

	for c in [["Elfo", 18], ["Mezzelfo", 18], ["Nano delle colline", 36], ["Umano", 0], ["Halfling", 0], ["Mezzorco", 18], ["Orco", 36], ["Drow", 36], ["Gnomo", 18], ["Uomo di Gondor", 0], ["Hobbit", 0], ["Tiefling", 18], ["Goliath", 0]]:
		check("darkvision " + c[0], MapLight.darkvision({"race": c[0]}) == c[1], MapLight.darkvision({"race": c[0]}))
	check("darkvision written on the sheet", MapLight.darkvision({"race": "Umano", "darkvision": 9}) == 9)
	var next: Dictionary = st.add_map("Altra", img)
	check("the next map keeps the kind of sight", str(next.get("vision", "")) == "own")
	st.set_vision(mp.id, {"vision": ""})
	check("switched off", st.player_view(a.id).map.fog == "" and refs(a.id).has(gob.id))
	st.delete_map(mp.id)
	st.delete_map(next.id)
	print("light test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit()


## Seen from a square = not in total cover from it, on random walls.
func geometry(n: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var wrong := 0
	var worst := 0
	for round in 6:
		var walls: Array = []
		for i in 30 + round * 12:
			walls.append("%d,%d" % [rng.randi_range(0, n.x - 1), rng.randi_range(0, n.y - 1)])
		mp["walls"] = walls
		var on := MapSight.squares(mp, "walls")
		var from := Vector2i(rng.randi_range(0, n.x - 1), rng.randi_range(0, n.y - 1))
		while on.has(from):
			from = Vector2i(rng.randi_range(0, n.x - 1), rng.randi_range(0, n.y - 1))
		var t0 := Time.get_ticks_usec()
		var f := MapLight.field(mp, from, 99)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		for y in n.y:
			for x in n.x:
				if (MapSight.cover(mp, from, Vector2i(x, y)) != MapSight.TOTAL) != (f[y * n.x + x] == 1):
					wrong += 1
	check("in sight = can be targeted", wrong == 0, wrong)
	check("sight worked out in time", worst < 400000, "%.1f ms" % (worst / 1000.0))
