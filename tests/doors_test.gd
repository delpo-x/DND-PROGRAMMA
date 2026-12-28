extends SceneTree
# Doors, pointed places and free drawing on the battle map, with the messages
# of the phones. godot --headless --path . -s tests/doors_test.gd

const Net := preload("res://scripts/net.gd")

var fails := 0
var st: GameState
var mp: Dictionary
var net
var said: Array = []


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func phone(cid: String, msg: Dictionary, role := "player") -> void:
	net.clients[7] = {"ws": WebSocketPeer.new(), "role": role, "char_id": cid, "token": "testtoken7", "open": false}
	net._on_message(7, msg)


func door(x: int, y: int) -> String:
	return MapDoor.at(mp, Vector2i(x, y))


func _init() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Test porte")
	var img := Image.create(960, 640, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.4, 0.3))
	mp = st.add_map("Cripta", img)
	st.update_map(mp.id, {"cell": 40.0, "ox": 0.0, "oy": 0.0})  # 24 x 16
	net = Net.new()
	net.state = st
	net.marked.connect(func(who, at, tint): said.append([who, at, tint]))
	var a: Dictionary = st.add_character("Aria", "")
	var b: Dictionary = st.add_character("Bruno", "")
	var gob: Dictionary = st.add_monster({"name": "Goblin", "revealed": true, "notes": "Scimitarra +4, 1d6+2"})
	# a wall on column 10: a wide door at rows 7-8, a locked one at 2, a secret one at 13
	for y in 16:
		st.set_terrain(mp.id, 10, y, {2: "lock", 7: "door", 8: "door", 13: "secret"}.get(y, "wall"))
	st.place_token(mp.id, a.id, 9, 8)
	st.place_token(mp.id, b.id, 3, 3)
	st.place_token(mp.id, gob.id, 14, 8)
	st.set_map_active(mp.id)
	check("board as it comes from a save", GameState.map_size(mp) == Vector2i(24, 16) and mp.doors.size() == 4)

	# shut: a wall for everything
	check("no way through", GameState.path_cost(mp, Vector2i(9, 8), Vector2i(11, 8)) == -1)
	check("no line of sight, no attack", st.map_cover(a.id, gob.id) == MapSight.TOTAL)
	check("areas stop", not MapSight.lit(mp, Vector2(8.5, 8.5), Vector2i(12, 8)))
	st.set_vision(mp.id, {"vision": "own"})
	check("the room behind stays dark", MapLight.code_at(mp, MapLight.codes(st, a.id), 14, 8) == MapLight.NEVER)
	check("players know the doors they saw", st.player_view(a.id).map.doors == {"10,2": 0, "10,7": 0, "10,8": 0}, st.player_view(a.id).map.doors)
	check("a secret one is a wall", st.player_view(a.id).map.walls.has("10,13"))
	check("saved and read again", JSON.parse_string(JSON.stringify(mp)).doors == mp.doors)

	# from the phone
	phone(b.id, {"t": "door", "x": 10, "y": 8})
	check("too far away", door(10, 8) == "shut")
	phone(a.id, {"t": "door", "x": 10, "y": 8}, "screen")
	check("only players", door(10, 8) == "shut")
	phone(a.id, {"t": "door", "x": 10, "y": 8})
	check("both leaves open", door(10, 8) == "open" and door(10, 7) == "open")
	check("way, sight and areas free", GameState.path_cost(mp, Vector2i(9, 8), Vector2i(11, 8)) == 2 and st.map_cover(a.id, gob.id) == 0 and MapSight.lit(mp, Vector2(8.5, 8.5), Vector2i(12, 8)))
	check("the room behind shows", MapLight.code_at(mp, MapLight.codes(st, a.id), 14, 8) == MapLight.CLEAR)
	check("the phone knows it is open", st.player_view(a.id).map.doors["10,8"] == 1 and not st.player_view(a.id).map.walls.has("10,8"))
	st.place_token(mp.id, gob.id, 10, 7)
	check("not on somebody's toes", MapDoor.player_use(st, a.id, Vector2i(10, 8)) != "" and door(10, 8) == "open")
	st.place_token(mp.id, gob.id, 14, 8)
	check("shut again", MapDoor.player_use(st, a.id, Vector2i(10, 8)) == "" and door(10, 7) == "shut" and mp.walls.count("10,8") == 1 and mp.blocked.count("10,8") == 1)
	st.place_token(mp.id, a.id, 9, 2)
	check("locked", MapDoor.player_use(st, a.id, Vector2i(10, 2)).contains("chiave") and door(10, 2) == "lock")
	check("the master opens it", MapDoor.toggle(st, mp.id, Vector2i(10, 2)) == "" and door(10, 2) == "open")
	st.place_token(mp.id, a.id, 9, 13)
	check("a secret door answers like a wall", MapDoor.player_use(st, a.id, Vector2i(10, 13)) == MapDoor.player_use(st, a.id, Vector2i(10, 12)) and door(10, 13) == "secret")
	MapDoor.toggle(st, mp.id, Vector2i(10, 13))
	check("found: the players see it", st.player_view(a.id).map.doors.get("10,13") == 1)
	st.place_token(mp.id, a.id, 9, 8)
	a.hp = 0
	check("not from the ground", MapDoor.player_use(st, a.id, Vector2i(10, 8)) != "")
	a.hp = 10
	st.ini().active = true
	st.ini().combatants = [{"id": "c1", "ref": b.id, "score": 20}, {"id": "c2", "ref": a.id, "score": 10}]
	st.ini().current = "c1"
	check("in a fight, on one's own turn", MapDoor.player_use(st, a.id, Vector2i(10, 8)).contains("turno"))
	st.ini().current = "c2"
	check("now it is", MapDoor.player_use(st, a.id, Vector2i(10, 8)) == "" and st.move_reach(a.id).has("11,8"))
	st.ini().active = false
	st.set_terrain(mp.id, 10, 2, "wall")
	st.set_terrain(mp.id, 10, 13, "")
	check("painted over", door(10, 2) == "" and mp.walls.has("10,2") and door(10, 13) == "" and not mp.walls.has("10,13"))
	Viaggio.apply_terrain(mp, {"muri": ["5,5"], "porte": ["5,6"], "porte_segrete": ["5,7", "99,1"]})
	check("doors of a campaign", mp.doors == {"5,6": "shut", "5,7": "secret"} and mp.blocked.has("5,6") and mp.walls.size() == 3)

	# pointing
	phone(a.id, {"t": "mark", "x": 3.5, "y": 4.25})
	check("place pointed at", said == [["Aria", Vector2(3.5, 4.25), 1]], said)
	net._on_message(7, {"t": "mark", "x": 3.5, "y": 4.25})
	check("not twice in a row", said.size() == 1)
	phone(a.id, {"t": "mark", "x": "qui"})
	phone(a.id, {"t": "mark", "x": INF, "y": 1})
	phone("", {"t": "mark", "x": 1, "y": 1})
	check("nonsense ignored", said.size() == 1)
	phone(b.id, {"t": "mark", "x": 900, "y": -4})
	check("kept on the board", said[1] == ["Bruno", Vector2(24, 0), 2], said)

	# drawing
	phone(a.id, {"t": "ink", "k": "add", "c": 2, "p": [1, 1, 2, 2, 3, 1]})
	phone(b.id, {"t": "ink", "k": "add", "c": 99, "p": [5, 5, 6, 5]})
	MapInk.add(st, mp.id, "", 0, [8, 8, 9, 9], true)
	MapInk.add(st, mp.id, "", 0, [8, 2, 9, 2])
	var ink := MapInk.of(st, mp.id)
	check("strokes kept", ink.size() == 4 and ink[0].by == a.id and ink[1].c == 5, ink)
	check("the master's private one is not sent", MapInk.for_players(st).size() == 3 and not str(MapInk.for_players(st)).contains(a.id))
	for bad in [null, "x", [], [1], [1, "a"], [NAN, 1], range(MapInk.MAX_STROKE + 2)]:
		phone(a.id, {"t": "ink", "k": "add", "c": 0, "p": bad})
	check("nonsense not drawn", MapInk.of(st, mp.id).size() == 4)
	phone(a.id, {"t": "ink", "k": "clear"})
	check("each one clears their own", MapInk.of(st, mp.id).map(func(s): return s.by) == [b.id, "", ""])
	phone(a.id, {"t": "ink", "k": "undo"})
	check("nothing of one's own left", MapInk.of(st, mp.id).size() == 3)
	MapInk.rub(st, mp.id, Vector2(5.5, 5.2))
	check("rubbed out", MapInk.of(st, mp.id).size() == 2)
	st.undo_reset()
	st._last_touch = -100000
	st.set_terrain(mp.id, 1, 1, "wall")
	st.undo_tick(true)
	MapInk.add(st, mp.id, "", 0, [1, 1])
	st.undo()
	check("undoing something else leaves the drawing", MapInk.of(st, mp.id).size() == 3 and not st.find_map(mp.id).walls.has("1,1"))
	var full := range(MapInk.MAX_STROKE).map(func(i): return i % 10)
	var n := 0
	while MapInk.add(st, mp.id, a.id, 1, full):
		n += 1
	check("a map gets full", n == 19, n)
	MapInk.clear(st, mp.id)
	check("all gone", MapInk.of(st, mp.id).is_empty())
	MapInk.add(st, mp.id, "", 0, [1, 1])
	st.delete_map(mp.id)
	check("gone with the map", st.data.ink.is_empty())
	net.free()
	print("doors test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit(1 if fails else 0)
