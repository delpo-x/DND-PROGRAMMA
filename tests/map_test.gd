extends SceneTree
# Battle maps: grid detection on drawn grids, pieces moving square by square
# (one per square, like checkers), what players see, and the player's move.
# godot --headless --path . -s tests/map_test.gd

var fails := 0


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


## A parchment-like picture with a grid of `cell` px starting at (ox, oy).
func grid_image(w: int, h: int, cell: float, ox: float, oy: float, seed_n: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.85, 0.78, 0.62))
	for i in 60:  # rooms, rocks, stains
		var r := Rect2i(rng.randi_range(0, w), rng.randi_range(0, h), rng.randi_range(20, 300), rng.randi_range(20, 300))
		img.fill_rect(r, Color(rng.randf_range(0.2, 0.9), rng.randf_range(0.2, 0.8), rng.randf_range(0.1, 0.6)))
	var x := ox
	while x < w:
		img.fill_rect(Rect2i(int(x), 0, 2, h), Color(0.25, 0.2, 0.15))
		x += cell
	var y := oy
	while y < h:
		img.fill_rect(Rect2i(0, int(y), w, 2), Color(0.25, 0.2, 0.15))
		y += cell
	for i in 4000:  # paper grain
		img.set_pixel(rng.randi_range(0, w - 1), rng.randi_range(0, h - 1), Color(rng.randf(), rng.randf(), rng.randf()))
	return img


func _init() -> void:
	for case in [[1500, 1100, 57.3, 23.0, 11.0], [2400, 1800, 70.0, 0.0, 35.0], [900, 1300, 31.5, 9.0, 4.0]]:
		var img := grid_image(case[0], case[1], case[2], case[3], case[4], 7)
		var t0 := Time.get_ticks_msec()
		var g := MapGrid.detect(img)
		var ms := Time.get_ticks_msec() - t0
		var ok: bool = not g.is_empty() and absf(float(g.cell) - case[2]) < case[2] * 0.02
		# the found start must sit on a drawn line (within 3 px, modulo the step)
		if ok:
			var dx := fposmod(float(g.ox) - case[3] + 1.0, case[2])
			var dy := fposmod(float(g.oy) - case[4] + 1.0, case[2])
			ok = minf(dx, case[2] - dx) < 3.5 and minf(dy, case[2] - dy) < 3.5
		check("grid %sx%s step %s" % [case[0], case[1], case[2]], ok, "%s %dms" % [g, ms])
	var plain := Image.create(800, 600, false, Image.FORMAT_RGB8)
	plain.fill(Color(0.5, 0.4, 0.3))
	check("no grid on a plain picture", MapGrid.detect(plain).is_empty())

	var st := GameState.new()
	st.persist = false
	st.new_campaign("Test mappe")
	var a: Dictionary = st.add_character("Aria", "")
	var b: Dictionary = st.add_character("Bruno", "")
	var gob: Dictionary = st.add_monster({"name": "Goblin", "revealed": true})
	var orc: Dictionary = st.add_monster({"name": "Orco", "revealed": false})
	var mp: Dictionary = st.add_map("Cripta", grid_image(1500, 1100, 57.3, 23.0, 11.0, 3))
	check("map added with grid", not mp.is_empty() and bool(mp.auto_grid) and FileAccess.file_exists(GameState.map_path(mp.file)))
	var n := GameState.map_size(mp)
	check("squares", n.x >= 25 and n.y >= 18, n)
	check("place", st.place_token(mp.id, a.id, 2, 3) and st.place_token(mp.id, gob.id, 5, 5) and st.place_token(mp.id, orc.id, 6, 6))
	check("one piece per square", not st.place_token(mp.id, b.id, 2, 3))
	check("outside refused", not st.place_token(mp.id, b.id, n.x, 0) and not st.place_token(mp.id, b.id, -1, 0))
	check("free square next to taken one", st.free_square(mp.id, 2, 3) != Vector2i(2, 3))
	check("nothing shown before 'in gioco'", st.player_view(a.id).map == null)
	st.set_map_active(mp.id)
	var pv: Dictionary = st.player_view(a.id).map
	var refs: Array = pv.tokens.map(func(t): return t.ref)
	check("players see pieces but not the hidden orc", refs.has(a.id) and refs.has(gob.id) and not refs.has(orc.id), refs)
	check("url", str(pv.url) == "/mappa/%s.jpg" % mp.file)
	check("player moves own piece", st.player_move(a.id, 3, 3) == "" and int(mp.tokens[0].x) == 3)
	check("player can't move onto goblin", st.player_move(a.id, 5, 5) != "")
	check("player without piece refused", st.player_move(b.id, 1, 1) != "")
	# distances (PHB 2024: 1.5 m a square, diagonals too), reach and range
	check("distance", is_equal_approx(st.map_dist_m(a.id, gob.id), 3.0), st.map_dist_m(a.id, gob.id))
	var sword := {"name": "Spada", "mode": "attack", "bonus": 5, "dmg": "1d8", "ranged": false, "note": ""}
	var r1: Dictionary = Actions.resolve(st, a.id, sword, [gob.id])
	check("melee out of reach refused", not r1.ok and str(r1.error).contains("fuori portata"), r1)
	var halberd := sword.duplicate()
	halberd.name = "Alabarda"
	check("reach weapon hits at 3 m", Actions.resolve(st, a.id, halberd, [gob.id]).ok)
	var bow := {"name": "Arco corto", "mode": "attack", "bonus": 5, "dmg": "1d6", "ranged": true, "note": "gittata 1,5/3 m"}
	check("range: beyond normal = disadvantage", Actions.map_check(st, a.id, bow, gob.id)[1].size() == 1)
	bow.note = "gittata 24/96 m"
	check("range ft parsed", Actions.range_of({"name": "", "note": "range 80/320 ft."}) == [24.0, 96.0])
	check("no range in damage dice", Actions.range_of({"name": "", "note": "1d8/1d10 versatile"}).is_empty())
	gob.hp = 7
	st.place_token(mp.id, a.id, 4, 4)
	check("enemy within 1.5 m: disadvantage at range", str(Actions.map_check(st, a.id, bow, gob.id)[1]).contains("1,5 m"))
	check("melee in reach", Actions.resolve(st, a.id, sword, [gob.id]).ok)
	# movement in a fight: own turn only, as far as the speed
	st.place_token(mp.id, a.id, 0, 0)
	st.place_token(mp.id, b.id, 0, 10)
	gob.hp = 7
	st.combat_start([a.id, b.id, gob.id])
	st.next_turn()
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	a.speed = 9
	check("not your turn", st.player_move(b.id, 0, 11).contains("turno"))
	check("move 4 squares", st.player_move(a.id, 4, 0) == "")
	check("only 2 squares left", st.player_move(a.id, 7, 0).contains("3 m"), st.player_move(a.id, 7, 0))
	check("diagonal costs 1", st.player_move(a.id, 6, 2) == "")
	st.next_turn()
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	st.toggle_condition(a.id, "Afferrato")
	check("grappled: speed 0", st.player_move(a.id, 6, 3) != "")
	st.toggle_condition(a.id, "Afferrato")
	check("new turn: full movement", st.player_move(a.id, 12, 2) == "")
	# difficult terrain, Scatto, Rialzati, attacks of opportunity
	st.set_terrain(mp.id, 14, 2, "difficult")
	check("difficult costs double", GameState.path_cost(mp, Vector2i(12, 2), Vector2i(15, 2)) == 4)
	check("shown to players", st.player_view(a.id).map.difficult.has("14,2"))
	check("no movement left", st.player_move(a.id, 13, 2) != "")
	check("dash", bool(st.maneuver(a.id, "dash").ok) and st.move_left(a.id) == 6)
	check("dash once", not bool(st.maneuver(a.id, "dash").ok))
	check("move after dash", st.player_move(a.id, 15, 2) == "" and st.move_left(a.id) == 2)
	st.toggle_condition(a.id, "Prono")
	check("stand costs half speed: not enough", not bool(st.maneuver(a.id, "stand").ok))
	st.next_turn()
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	check("phone turn shows prone", bool(Actions.phone_turn(st, a.id).move.prone))
	check("stand up", bool(st.maneuver(a.id, "stand").ok) and not Actions.has_cond(a, "Prono") and st.move_left(a.id) == 3)
	gob.hp = 7
	gob.notes = "Scimitarra +4, 1d6+2"
	st.place_token(mp.id, gob.id, 16, 2)
	a.hp = 50
	a.hp_max = 50
	check("leaving reach provokes", st.player_move(a.id, 14, 3) == "" and st.turn_flag("reacted", gob.id))
	st.next_turn()
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	st.place_token(mp.id, gob.id, 15, 3)
	check("disengage", bool(st.maneuver(a.id, "disengage").ok))
	var rx: Dictionary = st.ini().get("reacted", {})
	rx.erase(gob.id)
	check("no attack after disengage", st.player_move(a.id, 12, 3) == "" and not st.turn_flag("reacted", gob.id))
	# a monster walks toward a character, around difficult squares when it can
	st.place_token(mp.id, gob.id, 20, 3)
	gob.speed = 9
	var spent := st.monster_approach(gob.id, a.id, 1)
	check("monster approaches", spent == 6 and st.map_dist_m(gob.id, a.id) <= 3.01, [spent, st.map_dist_m(gob.id, a.id)])
	check("master helper", st.monster_auto_move(gob.id) != "")
	# squares in reach: exactly the ones player_move accepts, own turn only
	st.next_turn()
	while str(st.current_combatant().get("ref", "")) != a.id:
		st.next_turn()
	for wall in [false, true]:
		if wall:
			mp["blocked"] = ["13,2", "13,3", "13,4", "11,5"]
		var reach: Array = st.move_reach(a.id)
		var here := st.map_pos(a.id)
		var wrong: Array = []
		for y in n.y:
			for x in n.x:
				var cost := GameState.path_cost(mp, here, Vector2i(x, y))
				if Vector2i(x, y) != here and (cost >= 0 and cost <= st.move_left(a.id)) != reach.has("%d,%d" % [x, y]):
					wrong.append([x, y])
		check("squares in reach%s" % (" with walls" if wall else ""), wrong.is_empty() and reach.size() > 20, [reach.size(), wrong])
	check("reach only for the one whose turn it is", st.player_view(b.id).map.reach.is_empty() and not st.player_view(a.id).map.reach.is_empty())
	mp.erase("blocked")
	st.combat_end()
	check("no reach outside a fight", st.move_reach(a.id).is_empty())
	# rulers and spell areas: same squares as the phone page
	for c in JSON.parse_string(FileAccess.get_file_as_string("res://tests/measure_cases.json")):
		var m := MapMeasure.clean(c.m, n)
		mp["walls"] = c.get("walls", [])
		var ar := MapSight.area(mp, m)
		var got: Array = ar.cells.map(func(q): return "%d,%d" % [q.x, q.y])
		got.sort()
		var want: Array = c.cells
		want.sort()
		check(c.name, int(ar.len) == int(c.len) and got == want, "" if got == want else got)
	mp["walls"] = []
	walls_and_weapons(st, mp, a, b, gob)
	check("bad shapes refused", MapMeasure.clean({"k": "star", "x0": 0, "y0": 0, "x1": 1, "y1": 1}, n).is_empty()
		and MapMeasure.clean({"k": "line", "x0": "a", "y0": 0, "x1": 1, "y1": 1}, n).is_empty() and MapMeasure.clean(null, n).is_empty())
	st.update_map(mp.id, {"cell": 400.0})
	var n2 := GameState.map_size(mp)
	var inside := true
	for t in mp.tokens:
		inside = inside and int(t.x) < n2.x and int(t.y) < n2.y
	check("pieces kept on a smaller board", inside, n2)
	st.delete_monster(gob.id)
	check("deleted monster leaves the map", mp.tokens.filter(func(t): return t.ref == gob.id).is_empty())
	var file: String = mp.file
	st.delete_map(mp.id)
	check("map deleted", st.data.maps.is_empty() and str(st.data.map_active) == "" and not FileAccess.file_exists(GameState.map_path(file)))
	print("map test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit()


## Walls, cover, thrown weapons and ranges.
func walls_and_weapons(st: GameState, mp: Dictionary, a: Dictionary, b: Dictionary, gob: Dictionary) -> void:
	mp["difficult"] = []
	gob.hp = 500
	gob.hp_max = 500
	gob.ac = 10
	st.place_token(mp.id, b.id, 0, 12)
	st.place_token(mp.id, a.id, 5, 5)
	st.place_token(mp.id, gob.id, 9, 5)
	var A := Vector2i(5, 5)
	var B := Vector2i(9, 5)
	check("open ground: no cover", MapSight.cover(mp, A, B) == 0)
	st.set_terrain(mp.id, 7, 5, "low")
	check("low obstacle: half cover", MapSight.cover(mp, A, B) == 2, MapSight.cover(mp, A, B))
	check("low obstacle stops walking", GameState.is_blocked(mp, 7, 5))
	for y in range(3, 8):
		st.set_terrain(mp.id, 7, y, "wall")
	check("wall replaces the low obstacle", not mp.low.has("7,5") and mp.walls.has("7,5"))
	check("wall: total cover", MapSight.cover(mp, A, B) == MapSight.TOTAL)
	check("the same both ways", MapSight.cover(mp, B, A) == MapSight.TOTAL)
	check("players get the walls", st.player_view(a.id).map.walls.has("7,5"))
	var bow := {"name": "Arco lungo", "bonus": 30, "damage": "1d8"}
	var jav := {"name": "Giavellotto", "bonus": 30, "damage": "1d6"}
	var club := {"name": "Randello", "bonus": 30, "damage": "1d4"}
	st.update_character(a.id, {"attacks": [bow, jav, club], "ab": {"FOR": 16, "DES": 14}, "prof": 2})
	var acts := {}
	for x in Actions.list_for(st, a.id):
		acts[x.name] = x
	check("longbow range from the table", Actions.range_of(acts["Arco lungo"]) == [45, 180], Actions.range_of(acts["Arco lungo"]))
	var res := Actions.resolve(st, a.id, acts["Arco lungo"], [gob.id])
	check("no shot through a wall", not res.ok and str(res.error).contains("muro"), res)
	var spell := Actions.blank_action()
	spell.name = "Palla di fuoco"
	spell.mode = "save"
	spell.save = "DES"
	spell.dc = 15
	spell.dmg = "1d6"
	spell.targets = 0
	var burst := {"k": "circle", "x0": 5.0, "y0": 5.0, "x1": 11.0, "y1": 5.0}
	check("area stopped by the wall", not Actions.resolve(st, a.id, spell, [gob.id], {"shape": burst}).ok)
	check("area without a drawing is up to the table", Actions.resolve(st, a.id, spell, [gob.id]).ok)
	# a tree gives three quarters, a chasm stops the steps and nothing else
	for y in range(3, 8):
		st.set_terrain(mp.id, 7, y, "")
	st.set_terrain(mp.id, 7, 5, "tall")
	check("tree: three quarters", MapSight.cover(mp, A, B) == 5 and GameState.is_blocked(mp, 7, 5), MapSight.cover(mp, A, B))
	st.set_terrain(mp.id, 7, 5, "gap")
	check("chasm: no cover, no way", MapSight.cover(mp, A, B) == 0 and GameState.is_blocked(mp, 7, 5) and not mp.tall.has("7,5"))
	check("players see the chasm", st.player_view(a.id).map.gaps == ["7,5"])
	for y in range(3, 8):
		st.set_terrain(mp.id, 7, y, "wall")
	# doorway: the middle square opens
	st.set_terrain(mp.id, 7, 5, "")
	check("doorway cleared", not GameState.is_blocked(mp, 7, 5) and not mp.walls.has("7,5"))
	check("shot through a doorway", MapSight.cover(mp, A, B) < MapSight.TOTAL)
	# two walls touching at a corner leave no way between
	for y in range(3, 8):
		st.set_terrain(mp.id, 7, y, "")
	st.set_terrain(mp.id, 5, 6, "wall")
	st.set_terrain(mp.id, 6, 5, "wall")
	check("no squeezing between two corners", GameState.path_cost(mp, A, Vector2i(6, 6)) > 1)
	check("nor hitting through them", MapSight.cover(mp, A, Vector2i(6, 6)) == MapSight.TOTAL)
	st.set_terrain(mp.id, 5, 6, "")
	st.set_terrain(mp.id, 6, 5, "")
	# half cover raises the armour class: 10 + 2, always hit by +30 but told
	st.set_terrain(mp.id, 7, 5, "low")
	res = Actions.resolve(st, a.id, acts["Arco lungo"], [gob.id])
	check("half cover told in the result", res.ok and str(res.lines).contains("mezza copertura +2"), res.lines)
	st.set_terrain(mp.id, 7, 5, "")
	# thrown and melee weapons
	check("javelin thrown at 6 m", Actions.map_check(st, a.id, acts["Giavellotto"], gob.id)[0] == "" and Actions.map_check(st, a.id, acts["Giavellotto"], gob.id)[3] == true)
	check("club does not reach 6 m", not Actions.resolve(st, a.id, acts["Randello"], [gob.id]).ok)
	st.place_token(mp.id, gob.id, 6, 5)
	var close := Actions.map_check(st, a.id, acts["Giavellotto"], gob.id)
	check("javelin used in melee up close", close[3] == false and close[1].is_empty(), close)
	check("unarmed strike and grapple for all", acts.has("Colpo senz'armi") and acts.has("Afferrare") and acts.has("Spingere a terra"), acts.keys())
	check("grapple DC 8 + Strength + proficiency", int(acts["Afferrare"].dc) == 13, acts["Afferrare"].dc)
	check("grapple resolves", Actions.resolve(st, a.id, acts["Afferrare"], [gob.id]).ok)
	# every weapon answers to all its names
	var lost: Array = []
	for w in Weapons.LIST:
		for alias in str(w[0]).split("|"):
			if Weapons.find(alias + " +1") != w:
				lost.append(alias)
	check("weapon names", lost.is_empty() and Weapons.LIST.size() == 38, [lost, Weapons.LIST.size()])
	check("no weapon in other words", Weapons.find("Morso").is_empty() and Weapons.find("Arcobaleno").is_empty())
	st.place_token(mp.id, gob.id, 20, 3)
	mp["walls"] = []
	mp["low"] = []
	mp["blocked"] = []
