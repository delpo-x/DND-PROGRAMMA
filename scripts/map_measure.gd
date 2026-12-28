class_name MapMeasure
## Rulers and areas on the battle map: how far a point is and which squares a
## spell takes. Points are in squares from the corner of the grid, so the
## centre of the first square is (0.5, 0.5). web/mapview.js (Measure) follows
## the same rules: tests/measure_cases.json keeps the two together.

const KINDS := ["line", "cone", "circle", "square", "beam"]
const NAMES := {"line": "Righello", "cone": "Cono", "circle": "Cerchio", "square": "Quadrato", "beam": "Linea"}
const EPS := 0.001
const MAX_LEN := 200


## Start point on the board: a circle grows from a centre or a corner, a
## square from a corner, everything else from the centre of a square.
static func snap_start(k: String, p: Vector2) -> Vector2:
	var mid := p.floor() + Vector2(0.5, 0.5)
	var corner := p.round()
	if k == "square":
		return corner
	if k == "circle" and corner.distance_to(p) < mid.distance_to(p):
		return corner
	return mid


## The far end: the ruler jumps from square to square, areas follow the
## pointer (their size is rounded to whole squares in area()).
static func snap_end(k: String, p: Vector2) -> Vector2:
	return p.floor() + Vector2(0.5, 0.5) if k == "line" else p


## {len: size in squares, m: metres, cells: Array[Vector2i]}. The ruler counts
## like movement (a diagonal is one square); an area takes the squares whose
## centre it covers.
static func area(k: String, a: Vector2, b: Vector2) -> Dictionary:
	var d := b - a
	var cells: Array = []
	if k == "line":
		var n := roundi(maxf(absf(d.x), absf(d.y)))
		return {"len": n, "m": 1.5 * n, "cells": cells}
	if k == "square":
		var side := clampi(roundi(maxf(absf(d.x), absf(d.y))), 1, MAX_LEN)
		var x0 := roundi(a.x) - (side if d.x < 0 else 0)
		var y0 := roundi(a.y) - (side if d.y < 0 else 0)
		for y in range(y0, y0 + side):
			for x in range(x0, x0 + side):
				cells.append(Vector2i(x, y))
		return {"len": side, "m": 1.5 * side, "cells": cells}
	var size := clampi(roundi(d.length()), 1, MAX_LEN)
	var u := d.normalized() if d.length() > EPS else Vector2.RIGHT
	for y in range(floori(a.y) - size - 1, floori(a.y) + size + 2):
		for x in range(floori(a.x) - size - 1, floori(a.x) + size + 2):
			var c := Vector2(x + 0.5, y + 0.5) - a
			var ahead := c.dot(u)
			var off := absf(c.cross(u))
			var hit := false
			match k:
				"circle":
					hit = c.length() <= size + EPS
				"cone":  # as wide as it is long at every point
					hit = ahead > EPS and ahead <= size + EPS and off <= ahead / 2.0 + EPS
				"beam":  # one square wide
					hit = ahead > EPS and ahead <= size + EPS and off <= 0.5 + EPS
			if hit:
				cells.append(Vector2i(x, y))
	return {"len": size, "m": 1.5 * size, "cells": cells}


## Outline of a cone, square or beam, in squares (empty for ruler and circle).
static func outline(k: String, a: Vector2, b: Vector2) -> PackedVector2Array:
	var d := b - a
	var size := float(area(k, a, b).len)
	var u := d.normalized() if d.length() > EPS else Vector2.RIGHT
	var side := Vector2(-u.y, u.x)
	match k:
		"cone":
			return PackedVector2Array([a, a + u * size + side * size / 2.0, a + u * size - side * size / 2.0])
		"beam":
			return PackedVector2Array([a + side / 2.0, a + u * size + side / 2.0, a + u * size - side / 2.0, a - side / 2.0])
		"square":
			var e := Vector2(-size if d.x < 0 else size, -size if d.y < 0 else size)
			return PackedVector2Array([a, a + Vector2(e.x, 0), a + e, a + Vector2(0, e.y)])
	return PackedVector2Array()


## A shape received from a phone, checked: {} when it makes no sense.
static func clean(m: Variant, board: Vector2i) -> Dictionary:
	if not (m is Dictionary) or not KINDS.has(str(m.get("k", ""))):
		return {}
	var out := {"k": str(m.k)}
	for key in ["x0", "y0", "x1", "y1"]:
		var v = m.get(key)
		if not (v is float or v is int) or not is_finite(float(v)):
			return {}
		var top := float(board.x if key.begins_with("x") else board.y)
		out[key] = snappedf(clampf(float(v), -top, 2.0 * top), 0.01)
	return out


static func from(m: Dictionary) -> Vector2:
	return Vector2(float(m.x0), float(m.y0))


static func to(m: Dictionary) -> Vector2:
	return Vector2(float(m.x1), float(m.y1))
