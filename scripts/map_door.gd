class_name MapDoor
## Doors on the battle map: mp.doors = {"x,y": kind}, one square each. A door
## that is not open also sits in `walls` and `blocked`, so steps, sight, cover,
## light and spells stop there like at any wall (MapSight) with no other rule.
##   open    everybody goes through
##   shut    whoever stands next to it opens it, players from the phone too
##   lock    the same on the phones, but only the master opens it
##   secret  for the players it is a wall like the others until it is open
## Neighbouring squares of the same kind are one wide door: they move together.

const KINDS := {"door": "shut", "lock": "lock", "secret": "secret"}  # as painted by the master
const AROUND := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func key(q: Vector2i) -> String:
	return "%d,%d" % [q.x, q.y]


static func square(k: String) -> Vector2i:
	var p := k.split(",")
	return Vector2i(int(p[0]), int(p[1]))


## Kind of the door on a square, "" when there is none.
static func at(mp: Dictionary, q: Vector2i) -> String:
	return str(mp.get("doors", {}).get(key(q), ""))


static func leaves(mp: Dictionary, q: Vector2i) -> Array:
	var kind := at(mp, q)
	var out: Array = [q]
	var i := 0
	while i < out.size() and kind != "":
		for d in AROUND:
			var o: Vector2i = out[i] + d
			if not out.has(o) and at(mp, o) == kind:
				out.append(o)
		i += 1
	return out


static func _swing(mp: Dictionary, q: Vector2i, kind: String) -> void:
	var k := key(q)
	mp.doors[k] = kind
	for list in ["walls", "blocked"]:
		var l: Array = mp.get(list, [])
		l.erase(k)
		if kind != "open":
			l.append(k)
		mp[list] = l


## Opens or shuts the door on a square. "" = done.
static func toggle(st, map_id: String, q: Vector2i) -> String:
	var mp: Dictionary = st.find_map(map_id)
	var kind := at(mp, q)
	if kind == "":
		return "Lì non c'è nessuna porta"
	var all := leaves(mp, q)
	if kind == "open":
		for t in mp.tokens:
			if MapPiece.caught(MapPiece.rect(st, t), all):
				return "Non si chiude: c'è qualcuno sulla soglia"
	for o in all:
		_swing(mp, o, "shut" if kind == "open" else "open")
	st.touch()
	return ""


## The same from a phone: the character has to be next to the door, on their
## own turn in a fight. "" = done. A secret door answers like bare wall.
static func player_use(st, char_id: String, q: Vector2i) -> String:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var kind := at(mp, q)
	if kind in ["", "secret"] or MapLight.code_at(mp, MapLight.codes(st, char_id), q.x, q.y) == MapLight.NEVER:
		return "Lì non c'è nessuna porta"
	var e: Dictionary = st.find_entity(char_id)
	if int(e.get("hp", 0)) <= 0 or GameState.INCAPACITATING.any(func(c): return Actions.has_cond(e, c)):
		return "Adesso non puoi farlo"
	var me: Rect2i = st.map_rect(char_id)
	if me.position.x < 0 or not leaves(mp, q).any(func(o): return MapPiece.gap(me, Rect2i(o, Vector2i.ONE)) <= 1):
		return "Sei troppo lontano dalla porta"
	if st._fighting(char_id) and str(st.current_combatant().get("ref", "")) != char_id:
		return "Aspetta il tuo turno"
	if kind == "lock":
		return "La porta è chiusa a chiave"
	return toggle(st, str(mp.id), q)


## What the players know: {"x,y": 1 open, 0 shut}.
static func for_players(mp: Dictionary, view: String) -> Dictionary:
	var doors: Dictionary = mp.get("doors", {})
	var out := {}
	for k in MapLight.explored(mp, view, doors.keys()):
		if doors[k] != "secret":
			out[k] = 1 if doors[k] == "open" else 0
	return out


## Whether the wall around a door runs up and down, to draw it that way.
static func upright(mp: Dictionary, q: Vector2i) -> bool:
	var walls := MapSight.squares(mp, "walls")
	var n := 0
	for i in 4:
		if walls.has(q + AROUND[i]) or at(mp, q + AROUND[i]) != "":
			n += -1 if i < 2 else 1
	return n > 0
