class_name AreaAim
## Puts the area of a spell on the map by itself: where it takes most enemies
## and spares friends. The player only confirms, or taps another place.


## Whether an action needs a place on the map in play.
static func wanted(st, ref: String, a: Dictionary) -> bool:
	if st.map_pos(ref).x < 0 or str(a.get("area", "")) == "":
		return false
	var fl := str(a.flags).split(" ")
	return (str(a.mode) == "save" and int(a.targets) == 0 or Zones.wanted(a)) and not fl.has("friends") and not fl.has("follow")


## [kind, size in squares]
static func size_of(a: Dictionary) -> Array:
	var z := str(a.area)
	var k := z.rstrip("0123456789.")
	return [k if k in MapMeasure.KINDS else "circle", maxf(1.0, roundf(float(z.substr(k.length())) / 1.5))]


static func _shape(k: String, n: float, from: Vector2, to: Vector2) -> Dictionary:
	if k == "square":
		var c := (to - Vector2.ONE * n / 2.0).round()
		return {"k": k, "x0": c.x, "y0": c.y, "x1": c.x + n, "y1": c.y + n}
	if k == "circle":
		return {"k": k, "x0": to.x, "y0": to.y, "x1": to.x + n, "y1": to.y}
	var d := to - from
	var e := from + (d.normalized() if d.length() > 0.01 else Vector2.RIGHT) * n
	return {"k": k, "x0": from.x, "y0": from.y, "x1": snappedf(e.x, 0.01), "y1": snappedf(e.y, 0.01)}


## Creatures an area takes, walls included: [ref, ...]. `viewer` "" = the master.
static func caught(st, ref: String, a: Dictionary, shape: Dictionary, viewer := "") -> Array:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	if mp.is_empty() or shape.is_empty():
		return []
	var from := MapMeasure.from(shape)
	var cells := {}
	for q in MapMeasure.area(str(shape.k), from, MapMeasure.to(shape)).cells:
		cells[q] = true
	var fl := str(a.flags).split(" ")
	var out: Array = []
	for t in mp.tokens:
		var id := str(t.ref)
		var e: Dictionary = st.find_entity(id)
		if e.is_empty() or (int(e.get("hp", 0)) <= 0 and not st.is_pc(id)) or Marks.absent(st, id):
			continue
		if (id == ref and (fl.has("self") or fl.has("foes"))) or (fl.has("foes") and st.friends(id, ref)):
			continue
		if viewer != "" and not (Actions.target_visible(st, id) and MapLight.spots(st, viewer, id)):
			continue
		if bool(st.ini().active) and not st.in_combat(id):
			continue
		if MapPiece.cells(MapPiece.rect(st, t)).any(func(q): return cells.has(q) and (str(shape.k) == "square" or MapSight.lit(mp, from, q))):
			out.append(id)
	return out


## The best place: {shape, targets}. With `at` (a point in squares) it goes there.
static func best(st, ref: String, a: Dictionary, viewer := "", at := Vector2(-1, -1)) -> Dictionary:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var me: Rect2i = st.map_rect(ref)
	if mp.is_empty() or me.position.x < 0:
		return {}
	var ks := size_of(a)
	var k := str(ks[0])
	var n := float(ks[1])
	var mine := MapPiece.center(me)
	var own := Actions.from_self(a) or k == "cone" or (k == "beam" and Spells.flag(str(a.flags), "z") == "")
	var reach := float(a.range[1]) / 1.5 if a.range.size() == 2 else 60.0
	var tries: Array = []
	if own and k == "circle":
		tries = [mine]
	elif at.x >= 0:
		if own or mine.distance_to(at) <= reach + 0.75:
			tries = [at]
		else:
			tries = [mine + (at - mine).normalized() * reach]
	else:
		var foes: Array = []
		for t in mp.tokens:
			var id := str(t.ref)
			if not st.friends(id, ref) and int(st.find_entity(id).get("hp", 0)) > 0 and (viewer == "" or (Actions.target_visible(st, id) and MapLight.spots(st, viewer, id))):
				foes.append(MapPiece.center(MapPiece.rect(st, t)))
		foes.sort_custom(func(x, y): return mine.distance_squared_to(x) < mine.distance_squared_to(y))
		foes = foes.slice(0, 10)
		for i in foes.size():
			tries.append(foes[i])
			for j in range(i + 1, foes.size()):
				if foes[i].distance_to(foes[j]) <= 2.0 * n + 1.0:
					tries.append((foes[i] + foes[j]) / 2.0)
			# a step to the side, to leave a friend out
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				tries.append(foes[i] + d * maxf(1.0, n - 1.0))
		if tries.is_empty():
			tries = [mine + Vector2(minf(reach, n + 2.0), 0)]
	var win := {}
	var top := -INF
	for p in tries:
		if not own and mine.distance_to(p) > reach + 0.75:
			continue
		var s := _shape(k, n, mine if own else p, p if k != "beam" or own else p + Vector2.RIGHT)
		if k == "circle" and not own:
			var c := MapMeasure.snap_start("circle", p)
			s = _shape(k, n, c, c)
		var hit := caught(st, ref, a, s, viewer)
		var score := -0.01 * mine.distance_to(p)
		for id in hit:
			score += 1.0 if not st.friends(id, ref) else -3.0
		if score > top:
			top = score
			win = {"shape": s, "targets": hit}
	return win
