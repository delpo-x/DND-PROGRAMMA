class_name MapSight
## Walls and cover on the battle map. A map keeps lists of "x,y" squares:
##   blocked  nobody walks through (walls, furniture, deep water)
##   walls    also stop sight, shots and spells (total cover)
##   low      furniture, rocks, crates: shots pass, with half cover
##   tall     trees, pillars: shots pass, with three-quarters cover
## A square only in `blocked` (a chasm, deep water) stops steps and nothing else.
## Cover follows the grid rule of the Dungeon Master's Guide: from the best
## corner of the attacker's square, lines to the four corners of the target's.
## web/mapview.js repeats lit() for the phones: tests/measure_cases.json keeps
## the two together.

const TOTAL := 99
const IN := 0.05  # the corners are taken just inside their square
const EPS := 0.005
const NAMES := {0: "", 2: "mezza copertura", 5: "copertura tre quarti", TOTAL: "copertura totale"}

static var _sets := {}  # hash of a list -> {Vector2i: true}


## The squares of a list, ready for fast look-ups.
static func squares(mp: Dictionary, key: String) -> Dictionary:
	var l: Array = mp.get(key, [])
	if l.is_empty():
		return {}
	var h := l.hash()
	if not _sets.has(h):
		if _sets.size() > 40:
			_sets.clear()
		var d := {}
		for k in l:
			var p := str(k).split(",")
			d[Vector2i(int(p[0]), int(p[1]))] = true
		_sets[h] = d
	return _sets[h]


## Whether the segment a-b touches one of the squares (skip = never counted).
static func crosses(on: Dictionary, a: Vector2, b: Vector2, skip := []) -> bool:
	if on.is_empty():
		return false
	var d := b - a
	for y in range(floori(minf(a.y, b.y) - EPS), floori(maxf(a.y, b.y) + EPS) + 1):
		for x in range(floori(minf(a.x, b.x) - EPS), floori(maxf(a.x, b.x) + EPS) + 1):
			var q := Vector2i(x, y)
			if not on.has(q) or skip.has(q):
				continue
			var t0 := 0.0
			var t1 := 1.0
			for ax in 2:
				var lo: float = q[ax] - EPS
				var hi: float = q[ax] + 1.0 + EPS
				if absf(d[ax]) < 0.000001:
					if a[ax] < lo or a[ax] > hi:
						t1 = -1.0
				else:
					var u: float = (lo - a[ax]) / d[ax]
					var v: float = (hi - a[ax]) / d[ax]
					t0 = maxf(t0, minf(u, v))
					t1 = minf(t1, maxf(u, v))
			if t0 <= t1:
				return true
	return false


static func _corners(q: Vector2i) -> Array:
	var o := Vector2(q)
	return [o + Vector2(IN, IN), o + Vector2(1.0 - IN, IN), o + Vector2(IN, 1.0 - IN), o + Vector2(1.0 - IN, 1.0 - IN)]


## Cover of a creature on square b against one on square a: 0, 2 (half),
## 5 (three quarters) or TOTAL.
static func cover(mp: Dictionary, a: Vector2i, b: Vector2i) -> int:
	var walls := squares(mp, "walls")
	var low := squares(mp, "low")
	var tall := squares(mp, "tall")
	if a == b or (walls.is_empty() and low.is_empty() and tall.is_empty()):
		return 0
	if maxi(absi(a.x - b.x), absi(a.y - b.y)) == 1:
		# side by side: only two walls meeting at the corner keep them apart
		var pinched: bool = a.x != b.x and a.y != b.y and walls.has(Vector2i(a.x, b.y)) and walls.has(Vector2i(b.x, a.y))
		return TOTAL if pinched else 0
	var best := TOTAL
	var skip := [a, b]
	for p in _corners(a):
		var hard := 0
		var firm := 0
		var soft := 0
		for q in _corners(b):
			if crosses(walls, p, q, skip):
				hard += 1
			elif crosses(tall, p, q, skip):
				firm += 1
			elif crosses(low, p, q, skip):
				soft += 1
		var c := 0
		if hard == 4:
			c = TOTAL
		elif hard == 3 or hard + firm >= 3 or firm >= 2:
			c = 5
		elif hard > 0 or firm + soft >= 2:
			c = 2
		best = mini(best, c)
		if best == 0:
			break
	return best


## Squares nobody can step on but everybody sees across: chasms, deep water.
static func gaps(mp: Dictionary) -> Array:
	var walls := squares(mp, "walls")
	var low := squares(mp, "low")
	var tall := squares(mp, "tall")
	return squares(mp, "blocked").keys().filter(func(q): return not walls.has(q) and not low.has(q) and not tall.has(q)).map(func(q): return "%d,%d" % [q.x, q.y])


## Whether an area starting at `from` (in squares) reaches a square: some
## straight line gets there without meeting a wall (PHB, areas of effect).
static func lit(mp: Dictionary, from: Vector2, q: Vector2i) -> bool:
	var walls := squares(mp, "walls")
	if walls.is_empty():
		return true
	if walls.has(q):
		return false
	var ends := _corners(q)
	ends.append(Vector2(q) + Vector2(0.5, 0.5))
	for o in _origins(walls, from):
		for e in ends:
			if not crosses(walls, o, e):
				return true
	return false


## A point on a corner of the grid belongs to every open square around it.
static func _origins(walls: Dictionary, p: Vector2) -> Array:
	var out: Array = []
	var edge := absf(p.x - roundf(p.x)) < IN or absf(p.y - roundf(p.y)) < IN
	for d in ([Vector2(IN, IN), Vector2(-IN, IN), Vector2(IN, -IN), Vector2(-IN, -IN)] if edge else [Vector2.ZERO]):
		if not walls.has(Vector2i((p + d).floor())):
			out.append(p + d)
	return out


## The squares a shape really takes on this map: the ones behind a wall are out.
static func area(mp: Dictionary, m: Dictionary) -> Dictionary:
	var a := MapMeasure.area(str(m.k), MapMeasure.from(m), MapMeasure.to(m))
	if not mp.get("walls", []).is_empty():
		var n := GameState.map_size(mp)
		a.cells = a.cells.filter(func(q): return q.x >= 0 and q.y >= 0 and q.x < n.x and q.y < n.y and lit(mp, MapMeasure.from(m), q))
	return a
