class_name MapInk
## Free drawing and pointing on the battle map. Strokes are kept in the
## campaign as ink = {map id: [{by, c, p, hide}]}:
##   by    character id, "" = the master
##   c     colour, index in TINTS
##   p     points one after the other: x0, y0, x1, y1... in squares
##   hide  only the master sees it
## The phones get them in a message of their own (Net), only when they change.
## A pointed place (a "mark") is shown for a few seconds and never kept.

const TINTS := ["#ffd84a", "#ff5a46", "#66ccff", "#7ee08a", "#d79bff", "#ffffff"]  # same in web/mapview.js
const TINT_NAMES := ["Giallo", "Rosso", "Azzurro", "Verde", "Viola", "Bianco"]
const STEP := 0.12         # squares between two points of a stroke
const MAX_STROKE := 600    # numbers in one stroke
const MAX_MAP := 12000     # numbers on one map
const MARK_MS := 4000


static func of(st, map_id: String) -> Array:
	return st.data.get("ink", {}).get(map_id, [])


## Points received from a phone, checked: [] when they make no sense.
static func clean(p: Variant, board: Vector2i) -> Array:
	if not (p is Array) or p.size() < 2 or p.size() > MAX_STROKE or p.size() % 2 == 1:
		return []
	var out: Array = []
	for i in p.size():
		if not (p[i] is float or p[i] is int) or not is_finite(float(p[i])):
			return []
		out.append(snappedf(clampf(float(p[i]), 0.0, float(board.x if i % 2 == 0 else board.y)), 0.01))
	return out


## False when the stroke is not valid or the map is full.
static func add(st, map_id: String, by: String, c: int, p: Variant, hide := false) -> bool:
	var mp: Dictionary = st.find_map(map_id)
	var pts := clean(p, GameState.map_size(mp)) if not mp.is_empty() else []
	var all := of(st, map_id)
	if pts.is_empty() or all.reduce(func(a, s): return a + s.p.size(), pts.size()) > MAX_MAP:
		return false
	all.append({"by": by, "c": clampi(c, 0, TINTS.size() - 1), "p": pts, "hide": hide})
	st.data.ink[map_id] = all
	st.touch_quiet()
	return true


static func _keep(st, map_id: String, l: Array) -> void:
	if l.size() != of(st, map_id).size():
		st.data.ink[map_id] = l
		st.touch_quiet()


## Takes away the last stroke of one hand.
static func undo(st, map_id: String, by: String) -> void:
	var l := of(st, map_id).duplicate()
	for i in range(l.size() - 1, -1, -1):
		if str(l[i].by) == by:
			l.remove_at(i)
			break
	_keep(st, map_id, l)


## Takes away all the strokes of one hand, "*" = everybody's.
static func clear(st, map_id: String, by := "*") -> void:
	_keep(st, map_id, of(st, map_id).filter(func(s): return by != "*" and str(s.by) != by))


## Takes away the stroke under a point (in squares), the last one drawn first.
static func rub(st, map_id: String, at: Vector2, near := 0.35) -> void:
	var l := of(st, map_id).duplicate()
	for i in range(l.size() - 1, -1, -1):
		var p: Array = l[i].p
		for j in range(0, maxi(p.size() - 2, 1), 2):
			var a := Vector2(p[j], p[j + 1])
			var b := Vector2(p[j + 2], p[j + 3]) if p.size() > 2 else a
			if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) <= near:
				l.remove_at(i)
				_keep(st, map_id, l)
				return


## The strokes of the map in play that the players may see; m = the master's.
static func for_players(st) -> Array:
	return of(st, str(st.data.get("map_active", ""))).filter(func(s): return not bool(s.hide)) \
		.map(func(s): return {"c": int(s.c), "p": s.p, "m": 1 if str(s.by) == "" else 0})


## The usual colour of a character; the master is yellow.
static func tint(st, ref: String) -> int:
	var i: int = st.characters().map(func(c): return str(c.id)).find(ref)
	return 0 if i < 0 else 1 + i % (TINTS.size() - 1)
