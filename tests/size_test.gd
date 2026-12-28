extends SceneTree
# Big creatures on the battle map: the squares they take, distances, cover,
# walking, sight, areas, what the phones receive.
# godot --headless --path . -s tests/size_test.gd

var fails := 0
var st: GameState
var mp: Dictionary


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func clear_ground() -> void:
	for k in ["walls", "low", "tall", "blocked", "difficult"]:
		mp[k] = []


## Walls everywhere on column x, but not on these rows.
func wall(x: int, doors: Array) -> void:
	for y in 16:
		if not doors.has(y):
			st.set_terrain(mp.id, x, y, "wall")


func _init() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Test taglie")
	var img := Image.create(960, 640, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.4, 0.3))
	mp = st.add_map("Campo", img)
	st.update_map(mp.id, {"cell": 40.0, "ox": 0.0, "oy": 0.0})  # 24 x 16
	st.set_map_active(mp.id)
	names()
	geometry()
	placing()
	walking()
	fighting()
	sight()
	print("size test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit(1 if fails else 0)


func names() -> void:
	for c in [["Goblin", 1], ["Ogre 2", 2], ["Orco", 1], ["Troll", 2], ["Cacciatore di troll", 1], ["Drago rosso adulto", 3], ["Ancient Red Dragon", 4],
			["Cucciolo di drago rosso", 1], ["Giovane drago rosso", 2], ["Drago blu antico", 4], ["Gigante delle colline", 3], ["Ragno gigante", 2], ["Ratto gigante", 1],
			["Minotauro", 2], ["Minotaur Skeleton", 2], ["Roc", 4], ["Rocco il fabbro", 1], ["Oni", 2], ["Onirico", 1], ["Lupo", 1], ["Lupo crudele", 2],
			["Yuan-ti Abomination", 2], ["Centaur", 2], ["Allosaurus", 2], ["Capo Ogre", 2], ["Leonardo", 1], ["Fire Elemental", 2], ["Tarrasque", 4], ["Orca", 3]]:
		check("size of " + c[0], MapPiece.guess(c[0]) == c[1], MapPiece.guess(c[0]))
	check("size written in the notes", MapPiece.guess("Bestione", "Taglia Enorme, lento") == 3 and MapPiece.guess("Grog", "una grande ascia") == 1)
	check("asked size wins", int(st.add_monster({"name": "Ogre", "space": 1}).space) == 1)


func geometry() -> void:
	var a := Rect2i(2, 2, 2, 2)
	check("gap: side by side", MapPiece.gap(a, Rect2i(4, 2, 1, 1)) == 1 and MapPiece.gap(Rect2i(1, 1, 1, 1), a) == 1)
	check("gap: overlapping", MapPiece.gap(a, Rect2i(3, 3, 3, 3)) == 0)
	check("gap: far, both ways", MapPiece.gap(a, Rect2i(9, 3, 1, 1)) == 6 and MapPiece.gap(Rect2i(9, 3, 1, 1), a) == 6)
	for i in 200:  # one square each: the distance of always
		var p := Vector2i(randi() % 20, randi() % 20)
		var q := Vector2i(randi() % 20, randi() % 20)
		if MapPiece.gap(Rect2i(p, Vector2i.ONE), Rect2i(q, Vector2i.ONE)) != maxi(absi(p.x - q.x), absi(p.y - q.y)):
			check("gap of single squares", false, [p, q])
	check("anchor", MapPiece.anchor(Vector2(5.5, 5.5), 1) == Vector2i(5, 5) and MapPiece.anchor(Vector2(6.1, 6.1), 2) == Vector2i(5, 5) and MapPiece.anchor(Vector2(6.5, 6.5), 3) == Vector2i(5, 5))


func placing() -> void:
	var a: Dictionary = st.add_character("Aria", "")
	var og: Dictionary = st.add_monster({"name": "Ogre", "revealed": true})
	check("placed", st.place_token(mp.id, og.id, 5, 5) and st.map_rect(og.id) == Rect2i(5, 5, 2, 2))
	check("its four squares are taken", not st.place_token(mp.id, a.id, 6, 6) and st.token_at(mp, 6, 6).ref == og.id and st.token_at(mp, 7, 6).is_empty())
	check("next to it", st.place_token(mp.id, a.id, 7, 6) and st.map_dist_m(a.id, og.id) == 1.5)
	check("not over the edge", not st.place_token(mp.id, og.id, 23, 3) and st.place_token(mp.id, og.id, 22, 14))
	check("moves over its own squares", st.place_token(mp.id, og.id, 21, 14))
	st.set_terrain(mp.id, 11, 11, "wall")
	check("not on a wall", not st.place_token(mp.id, og.id, 10, 10) and st.place_token(mp.id, og.id, 12, 11))
	st.place_token(mp.id, og.id, 7, 7)
	check("grows and stays off the others", st.set_space(og.id, 4) and not st.map_rect(og.id).intersects(st.map_rect(a.id)) and st.map_rect(og.id).size.x == 4, st.map_rect(og.id))
	check("phone gets the side", st.player_view(a.id).map.tokens.filter(func(t): return t.ref == og.id)[0].s == 4)
	for x in 24:
		for y in 16:
			if (x + y) % 2:
				st.set_terrain(mp.id, x, y, "low")
	st.set_space(og.id, 1)
	check("no room to grow: nothing changes", not st.set_space(og.id, 2) and MapPiece.space(og) == 1)
	clear_ground()
	st.set_space(og.id, 2)
	st.place_token(mp.id, og.id, 22, 14)
	st.update_map(mp.id, {"cell": 80.0})
	check("kept on a smaller board", Rect2i(Vector2i.ZERO, GameState.map_size(mp)).encloses(st.map_rect(og.id)), st.map_rect(og.id))
	st.update_map(mp.id, {"cell": 40.0})
	var txt := JSON.stringify(st.data)
	var st2 := GameState.new()
	st2.persist = false
	st2.data = JSON.parse_string(txt)
	st2.data = st2._normalize(st2.data)
	check("saved and read back", typeof(st2.find_entity(og.id).space) == TYPE_INT and st2.map_rect(og.id) == st.map_rect(og.id))
	st2.find_entity(og.id).erase("space")
	st2.data = st2._normalize(st2.data)
	check("old campaign: pieces on a map stay as they are", MapPiece.space(st2.find_entity(og.id)) == 1)
	st2.data.maps[0].tokens = []
	st2.find_entity(og.id).erase("space")
	st2.data = st2._normalize(st2.data)
	check("old campaign: the others get their size", MapPiece.space(st2.find_entity(og.id)) == 2)
	st.remove_token(mp.id, a.id)


func walking() -> void:
	clear_ground()
	check("open ground: as many squares as ever", GameState.path_cost(mp, Vector2i(2, 2), Vector2i(8, 5), 2) == 6)
	wall(10, [7])
	check("one-square door: squeezes, dearer", GameState.path_cost(mp, Vector2i(6, 7), Vector2i(12, 7), 2) > 6, GameState.path_cost(mp, Vector2i(6, 7), Vector2i(12, 7), 2))
	check("one-square door: too narrow for a Huge one", GameState.path_cost(mp, Vector2i(5, 7), Vector2i(12, 7), 3) == -1)
	check("small ones pass as before", GameState.path_cost(mp, Vector2i(6, 7), Vector2i(12, 7)) == 6)
	clear_ground()
	wall(10, [7, 8])
	check("two-square door: walks through", GameState.path_cost(mp, Vector2i(6, 7), Vector2i(12, 7), 2) == 6)
	check("two-square door: a Huge one squeezes", GameState.path_cost(mp, Vector2i(5, 7), Vector2i(12, 7), 3) > 7)
	st.set_terrain(mp.id, 3, 3, "difficult")
	check("difficult under one square only", GameState.path_cost(mp, Vector2i(1, 3), Vector2i(2, 3), 2) == 2)
	clear_ground()
	wall(10, [7])
	var og: Dictionary = st.monsters()[-1]
	var a: Dictionary = st.characters()[0]
	st.place_token(mp.id, og.id, 7, 7)
	var walk: Dictionary = st.walk_map(og.id)
	check("cannot stop in the narrow door", walk.has(Vector2i(10, 7)) and walk[Vector2i(10, 7)].size() == 3)
	st.place_token(mp.id, a.id, 14, 7)
	st.monster_approach(og.id, a.id, 1)
	var steps := 0
	while st.map_dist_m(og.id, a.id) > 1.5 and steps < 4:
		st.monster_approach(og.id, a.id, 1)
		steps += 1
	check("walks up to the target and stands on free squares", st.map_dist_m(og.id, a.id) == 1.5 and GameState._fits(mp, st.map_rect(og.id), [st.map_rect(a.id)]), st.map_rect(og.id))
	# a big character on its own turn
	clear_ground()
	st.set_space(a.id, 2)
	st.place_token(mp.id, og.id, 18, 12)
	st.place_token(mp.id, a.id, 2, 2)
	st.combat_start([a.id])
	st.next_turn()
	var reach: Array = st.player_view(a.id).map.reach
	check("reach of a big piece keeps to the board", reach.has("6,6") and not reach.has("23,2"), reach.size())
	check("moves where it fits", st.player_move(a.id, 5, 4) == "" and st.map_rect(a.id) == Rect2i(5, 4, 2, 2))
	st.set_terrain(mp.id, 7, 5, "wall")
	check("told when it does not fit", st.player_move(a.id, 6, 5).contains("2 × 2"), st.player_move(a.id, 6, 5))
	st.combat_end()
	st.set_space(a.id, 1)
	clear_ground()


func fighting() -> void:
	var a: Dictionary = st.characters()[0]
	var og: Dictionary = st.monsters()[-1]
	st.set_space(og.id, 3)
	st.place_token(mp.id, og.id, 10, 5)
	st.place_token(mp.id, a.id, 13, 7)
	check("beside a Huge one", st.map_dist_m(a.id, og.id) == 1.5)
	st.place_token(mp.id, a.id, 17, 6)
	for y in [5, 6]:
		st.set_terrain(mp.id, 14, y, "wall")
	check("half hidden: seen, no full cover", st.map_cover(a.id, og.id) != MapSight.TOTAL and st.sees(a.id, og.id), st.map_cover(a.id, og.id))
	for y in range(0, 14):
		st.set_terrain(mp.id, 14, y, "wall")
	check("behind the whole wall", st.map_cover(a.id, og.id) == MapSight.TOTAL)
	clear_ground()
	var hit := MapPiece.caught(st.map_rect(og.id), MapSight.area(mp, {"k": "square", "x0": 12, "y0": 7, "x1": 14, "y1": 9}).cells)
	check("an area on one corner takes it", hit)
	check("an area beside it does not", not MapPiece.caught(st.map_rect(og.id), MapSight.area(mp, {"k": "square", "x0": 13, "y0": 5, "x1": 15, "y1": 7}).cells))
	var ev := Actions._middle(st, og.id)
	check("animations on its middle", ev == Vector2(11, 6), ev)
	st.place_token(mp.id, a.id, 13, 6)
	var lines: Array = []
	Actions._push(st, a.id, og.id, 3.0, lines)
	check("pushed as a block", st.map_rect(og.id).position == Vector2i(8, 5), [st.map_rect(og.id), lines])


func sight() -> void:
	clear_ground()
	var a: Dictionary = st.characters()[0]
	var og: Dictionary = st.monsters()[-1]
	wall(10, [8])
	st.place_token(mp.id, a.id, 3, 8)
	st.place_token(mp.id, og.id, 14, 5)  # rows 5-7, only the last one near the line of the door
	st.set_vision(mp.id, {"vision": "own"})
	var seen := func() -> bool: return st.player_view(a.id).map.tokens.any(func(t): return t.ref == og.id)
	var code := func(x: int, y: int) -> String: return MapLight.code_at(mp, MapLight.codes(st, a.id), x, y)
	check("hidden square, visible square", code.call(14, 5) == MapLight.NEVER and code.call(15, 8) == MapLight.CLEAR)
	st.place_token(mp.id, og.id, 14, 1)
	check("out of sight", not seen.call())
	st.place_token(mp.id, og.id, 14, 6)
	check("one square in sight is enough", seen.call())
	var f := MapLight.sight(st, mp, a.id)
	st.place_token(mp.id, a.id, 3, 7)
	st.set_space(a.id, 2)
	var g := MapLight.sight(st, mp, a.id)
	var more := 0
	for i in f.size():
		more += int(g[i] > 0)
	check("a big character looks from all its corners", more > 0 and code.call(3, 7) == MapLight.CLEAR and code.call(4, 8) == MapLight.CLEAR)
	st.set_vision(mp.id, {"ambient": "dark"})
	check("in the dark it knows what is around it", code.call(5, 9) != MapLight.NEVER and code.call(2, 6) != MapLight.NEVER)
	st.set_light(a.id, "torcia")
	check("its torch lights both sides", code.call(6, 8) == MapLight.CLEAR and code.call(1, 8) == MapLight.CLEAR)
