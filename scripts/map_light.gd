class_name MapLight
## What each character sees on the battle map: lines of sight stopped by walls,
## light and darkness, darkvision, and the squares already explored.
## A map keeps:
##   vision   "" everything shown, "own" each player sees what their character
##            sees, "party" everybody sees what the group sees
##   ambient  "" full light, "dim" dim light, "dark" darkness
##   lights   fixed lights: [{x, y, b, d}], squares of bright and of dim light
##   seen     character id -> explored squares, one bit each, in base64
##   met      monsters at least one character has seen on this map
## Sight follows the same corner-to-corner lines as MapSight.cover: whoever can
## be shot at can be seen, and the other way round.

const NEVER := "0"     # never seen
const KNOWN := "1"     # explored, not in sight now
const DIM := "2"       # in sight, in dim light
const CLEAR := "3"     # in sight, clearly

const VISION := [["", "Visione: tutta la mappa"], ["own", "Visione: ognuno la sua"], ["party", "Visione: tutto il gruppo"]]
const AMBIENT := [["", "Luce piena"], ["dim", "Penombra"], ["dark", "Buio"]]
## Lights somebody carries: key, name, squares of bright and of dim light.
const CARRIED := [["", "Nessuna luce", 0, 0], ["candela", "Candela (1,5 + 1,5 m)", 1, 1], ["torcia", "Torcia, trucchetto Luce (6 + 6 m)", 4, 4],
	["lampada", "Lampada (4,5 + 9 m)", 3, 6], ["lanterna", "Lanterna (9 + 9 m)", 6, 6]]
## Darkvision in metres by species (Player's Handbook 2024); the first match wins.
const SPECIES := [["drow|duergar|svirfneblin|elfo oscuro|gnomo delle profondit", 36], ["mezzorco|mezz'orco|half-orc", 18],
	["nano|nana|dwarf|orco|orchessa|orc", 36], ["mezzelfo|mezzelfa|mezz'elfo|half-elf|elfo|elfa|elf|gnomo|gnoma|gnome|tiefling|aasimar|dragonide|dragonborn|goblin|hobgoblin|bugbear|coboldo|kobold", 18]]
const IN := 0.05
const EPS := 0.005

static var _fields := {}   # [walls, size, square, radius] -> squares with a free line
static var _species: Array = []


static func on(mp: Dictionary) -> bool:
	return not mp.is_empty() and str(mp.get("vision", "")) != ""


# ---------------------------------------------------------------- creatures
## Darkvision in metres: the one on the sheet or the one of the species.
static func darkvision(e: Dictionary) -> int:
	if _species.is_empty():
		for s in SPECIES:
			_species.append([RegEx.create_from_string("(?<![a-zà-ù])(%s)(?![a-zà-ù])" % s[0]), s[1]])
	var best := int(e.get("darkvision", 0))
	var race := str(e.get("race", "")).to_lower()
	for s in _species:
		if s[0].search(race):
			return maxi(best, s[1])
	return best


## Darkvision with the spells on the creature.
static func night_eyes(st, ref: String) -> int:
	var best := darkvision(st.find_entity(ref))
	for m in Marks.of(st, ref):
		best = maxi(best, int(m.get("night", 0)))
	return best


static func carried(e: Dictionary) -> Array:
	for c in CARRIED:
		if c[0] == str(e.get("light", "")):
			return c
	return CARRIED[0]


# ------------------------------------------------------------ lines of sight
static func _grid(mp: Dictionary, n: Vector2i) -> PackedByteArray:
	var g := PackedByteArray()
	g.resize(n.x * n.y)
	for q in MapSight.squares(mp, "walls"):
		if q.x >= 0 and q.y >= 0 and q.x < n.x and q.y < n.y:
			g[q.y * n.x + q.x] = 1
	return g


## Whether the line a-b meets a wall, leaving out the squares sa and sb. Row by
## row: the same answer as MapSight.crosses.
static func _shut(g: PackedByteArray, n: Vector2i, a: Vector2, b: Vector2, sa: int, sb: int) -> bool:
	var d := b - a
	var ax := a.x
	var ay := a.y
	var by := b.y
	var dx := d.x
	var dy := d.y
	for y in range(maxi(0, floori(minf(ay, by) - EPS)), mini(n.y - 1, floori(maxf(ay, by) + EPS)) + 1):
		var t0 := 0.0
		var t1 := 1.0
		if absf(dy) > 0.000001:
			var u := (y - EPS - ay) / dy
			var v := (y + 1.0 + EPS - ay) / dy
			t0 = maxf(0.0, minf(u, v))
			t1 = minf(1.0, maxf(u, v))
			if t0 > t1:
				continue
		var xa := ax + dx * t0
		var xb := ax + dx * t1
		if xa > xb:
			var s := xa
			xa = xb
			xb = s
		for i in range(y * n.x + maxi(0, ceili(xa - 1.0 - EPS)), y * n.x + mini(n.x - 1, floori(xb + EPS)) + 1):
			if g[i] == 1 and i != sa and i != sb:
				return true
	return false


## Squares within r of `from` that a free line reaches: 1 each. The face of a
## wall is seen, what is behind it is not.
static func field(mp: Dictionary, from: Vector2i, r: int) -> PackedByteArray:
	var n := GameState.map_size(mp)
	var key := [mp.get("walls", []).hash(), n, from, r]
	if _fields.has(key):
		return _fields[key]
	if _fields.size() > 300:
		_fields.clear()
	var out := PackedByteArray()
	out.resize(n.x * n.y)
	var g := _grid(mp, n)
	var bare := not g.has(1)
	var sa := from.y * n.x + from.x
	var c := [IN, 1.0 - IN]
	for y in range(maxi(0, from.y - r), mini(n.y - 1, from.y + r) + 1):
		for x in range(maxi(0, from.x - r), mini(n.x - 1, from.x + r) + 1):
			var i := y * n.x + x
			if bare or i == sa:
				out[i] = 1
				continue
			var adx := absi(x - from.x)
			var ady := absi(y - from.y)
			if adx <= 1 and ady <= 1:
				# side by side: only two walls meeting at the corner hide it
				out[i] = 0 if adx == 1 and ady == 1 and g[from.y * n.x + x] == 1 and g[y * n.x + from.x] == 1 else 1
				continue
			var free := false
			for k in 16:
				if not _shut(g, n, Vector2(from.x + c[k & 1], from.y + c[(k >> 1) & 1]), Vector2(x + c[(k >> 2) & 1], y + c[k >> 3]), sa, i):
					free = true
					break
			out[i] = 1 if free else 0
	_fields[key] = out
	return out


## Light on every square: 0 dark, 1 dim, 2 bright.
static func levels(st, mp: Dictionary) -> PackedByteArray:
	var n := GameState.map_size(mp)
	var out := PackedByteArray()
	out.resize(n.x * n.y)
	var base: int = {"dark": 0, "dim": 1}.get(str(mp.get("ambient", "")), 2)
	out.fill(base)
	if base == 2:
		return out
	var all: Array = mp.get("lights", []).map(func(l): return [int(l.x), int(l.y), int(l.b), int(l.d)])
	for t in mp.tokens:
		var c := carried(st.find_entity(str(t.ref)))
		if int(c[2]) > 0:
			var half := (MapPiece.space(st.find_entity(str(t.ref))) - 1) / 2
			all.append([int(t.x) + half, int(t.y) + half, c[2], c[3]])
	for l in all:
		if l[0] < 0 or l[1] < 0 or l[0] >= n.x or l[1] >= n.y:
			continue
		var r: int = l[2] + l[3]
		var f := field(mp, Vector2i(l[0], l[1]), r)
		for y in range(maxi(0, l[1] - r), mini(n.y - 1, l[1] + r) + 1):
			for x in range(maxi(0, l[0] - r), mini(n.x - 1, l[0] + r) + 1):
				var i: int = y * n.x + x
				if f[i] == 1 and out[i] < 2:
					var d := Vector2(x - l[0], y - l[1]).length()
					if d <= l[2] + 0.5:
						out[i] = 2
					elif d <= r + 0.5:
						out[i] = maxi(out[i], 1)
	return out


## What a character makes out: 0 nothing, 1 as in dim light, 2 clearly.
## Whoever is blind or in the dark still knows the squares around them. A big
## creature looks out from the four corners of the place it takes.
static func sight(st, mp: Dictionary, ref: String) -> PackedByteArray:
	var n := GameState.map_size(mp)
	var out := PackedByteArray()
	out.resize(n.x * n.y)
	var me := _rect(st, mp, ref)
	var p := me.position
	if p.x < 0 or not Rect2i(Vector2i.ZERO, n).encloses(me):
		return out
	var e: Dictionary = st.find_entity(ref)
	var f := field(mp, p, maxi(n.x, n.y))
	if me.size.x > 1:
		f = f.duplicate()
		for q in [Vector2i(me.end.x - 1, p.y), Vector2i(p.x, me.end.y - 1), me.end - Vector2i.ONE]:
			var g := field(mp, q, maxi(n.x, n.y))
			for i in f.size():
				f[i] |= g[i]
	var last := me.end - Vector2i.ONE
	if not Actions.has_cond(e, "Accecato"):
		var lv := levels(st, mp)
		var dv := night_eyes(st, ref) / 1.5
		for i in out.size():
			if f[i] == 1:
				var v := lv[i]
				if v < 2 and dv > 0 and Vector2(i % n.x - clampi(i % n.x, p.x, last.x), i / n.x - clampi(i / n.x, p.y, last.y)).length() <= dv + 0.5:
					v += 1
				out[i] = v
	for y in range(maxi(0, p.y - 1), mini(n.y - 1, last.y + 1) + 1):
		for x in range(maxi(0, p.x - 1), mini(n.x - 1, last.x + 1) + 1):
			var i := y * n.x + x
			if f[i] == 1 and out[i] == 0:
				out[i] = 1
	return out


static func _rect(st, mp: Dictionary, ref: String) -> Rect2i:
	for t in mp.get("tokens", []):
		if str(t.ref) == ref:
			return MapPiece.rect(st, t)
	return Rect2i(-1, -1, 1, 1)


# ------------------------------------------------------ memory and the views
static func _signature(st, mp: Dictionary) -> int:
	var s: Array = [str(st.data.get("id", "")), mp.id, mp.vision, mp.get("ambient", ""), mp.get("lights", []), mp.get("walls", []).hash(), GameState.map_size(mp),
		mp.get("seen", {}), mp.get("met", [])]
	for t in mp.tokens:
		var e: Dictionary = st.find_entity(str(t.ref))
		s.append([t.ref, int(t.x), int(t.y), MapPiece.space(e), e.get("light", ""), e.get("revealed", true), e.get("race", ""), e.get("darkvision", 0), str(e.get("conditions", "")).contains("Accecato")])
	return s.hash()


## Brings sight up to date after a change and remembers what has been explored.
static func look(st) -> void:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if not on(mp):
		st.look = {}
		return
	if int(st.look.get("sig", 0)) == _signature(st, mp) and not st.look.is_empty():
		return
	var n := GameState.map_size(mp)
	var size := n.x * n.y
	var eyes := {}
	var party := PackedByteArray()
	party.resize(size)
	var seen: Dictionary = mp.get("seen", {})
	for t in mp.tokens:
		var ref := str(t.ref)
		if not st.is_pc(ref):
			continue
		var s := sight(st, mp, ref)
		eyes[ref] = s
		var bits := _bits(str(seen.get(ref, "")), size)
		for i in size:
			if s[i] > 0:
				bits[i >> 3] |= 1 << (i & 7)
				party[i] = maxi(party[i], s[i])
		seen[ref] = Marshalls.raw_to_base64(bits)
	mp["seen"] = seen
	var met: Array = mp.get("met", [])
	for t in mp.tokens:
		var ref := str(t.ref)
		if not st.is_pc(ref) and not met.has(ref) and bool(st.find_entity(ref).get("revealed", false)) \
				and MapPiece.cells(MapPiece.rect(st, t)).any(func(q): return q.x < n.x and q.y < n.y and party[q.y * n.x + q.x] > 0):
			met.append(ref)
	mp["met"] = met
	st.look = {"sig": _signature(st, mp), "map": mp.id, "eyes": eyes, "party": party, "codes": {}}


## Bits of the explored squares; empty when the board has changed size.
static func _bits(b64: String, size: int) -> PackedByteArray:
	var b := Marshalls.base64_to_raw(b64) if b64 != "" else PackedByteArray()
	if b.size() != (size + 7) / 8:
		b = PackedByteArray()
		b.resize((size + 7) / 8)
	return b


## The map as one player sees it: a character per square, row by row (NEVER,
## KNOWN, DIM, CLEAR). "" when the whole map is shown. "" as character, or one
## without a piece on the map, looks through the eyes of the whole group.
static func codes(st, char_id: String) -> String:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if not on(mp):
		return ""
	look(st)
	var own: bool = str(mp.vision) == "own" and st.look.eyes.has(char_id)
	var key := char_id if own else ""
	if st.look.codes.has(key):
		return st.look.codes[key]
	var now: PackedByteArray = st.look.eyes[char_id] if own else st.look.party
	var out := PackedByteArray()
	out.resize(now.size())
	out.fill(48)
	for ref in mp.seen:
		if own and ref != char_id:
			continue
		var bits := _bits(str(mp.seen[ref]), now.size())
		for i in now.size():
			if bits[i >> 3] & (1 << (i & 7)):
				out[i] = 49
	for i in now.size():
		if now[i] > 0:
			out[i] = 49 + now[i]
	var s := out.get_string_from_ascii()
	st.look.codes[key] = s
	return s


static func code_at(mp: Dictionary, view: String, x: int, y: int) -> String:
	var n := GameState.map_size(mp)
	if view == "":
		return CLEAR
	return view[y * n.x + x] if x >= 0 and y >= 0 and x < n.x and y < n.y else NEVER


static func in_sight(mp: Dictionary, view: String, x: int, y: int) -> bool:
	return code_at(mp, view, x, y) >= DIM


## A big creature shows as soon as one of its squares does.
static func any_in_sight(mp: Dictionary, view: String, r: Rect2i) -> bool:
	return view == "" or MapPiece.cells(r).any(func(q): return in_sight(mp, view, q.x, q.y))


## Keeps the "x,y" squares a player has already seen.
static func explored(mp: Dictionary, view: String, l: Array) -> Array:
	if view == "":
		return l
	return l.filter(func(k):
		var p := str(k).split(",")
		return code_at(mp, view, int(p[0]), int(p[1])) != NEVER)


## Whether a character's player has a creature in sight right now.
static func spots(st, char_id: String, ref: String) -> bool:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if not on(mp) or st.is_pc(ref):
		return true
	var r := _rect(st, mp, ref)
	return r.position.x < 0 or any_in_sight(mp, codes(st, char_id), r)


## Whether the players know a revealed monster is there: with limited sight it
## takes at least one character who has seen it on this map.
static func known(st, ref: String) -> bool:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if not on(mp) or _rect(st, mp, ref).position.x < 0:
		return true
	look(st)
	return mp.met.has(ref)


## Whether darkness hides the target from a character (PHB: attacks against
## what one cannot see have disadvantage). Monsters are taken to see.
static func blind_to(st, ref: String, target: String) -> bool:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if not on(mp) or not st.is_pc(ref):
		return false
	var a := _rect(st, mp, ref)
	var b := _rect(st, mp, target)
	if a.position.x < 0 or b.position.x < 0:
		return false
	var dv := night_eyes(st, ref) / 1.5
	var lv := levels(st, mp)
	var w := GameState.map_size(mp).x
	# it takes one square of the target in the light, or within darkvision
	return not MapPiece.cells(b).any(func(q):
		return lv[q.y * w + q.x] > 0 or (dv > 0 and Vector2(q - q.clamp(a.position, a.end - Vector2i.ONE)).length() <= dv + 0.5))
