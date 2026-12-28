class_name Zones
## Areas a spell leaves on the battle map: a cloud, a wall of fire, spirits
## around a cleric. Kept in ini().zones. Whoever enters one, or starts or ends
## a turn there, is struck without anybody having to remember it; the ground
## under it changes, and everything goes back when the spell ends.
##
## A zone: id, map, by (the caster), name, conc, act (the action that strikes),
## when ("enter", "start", "end"), cells ["x,y"], k x0 y0 x1 y1 (its shape),
## r (squares around the caster, for one that follows), foes, fog, dark,
## silence, halve, drift, first (damage at the start of a turn), steps (damage
## for each square crossed), round1 (it reaches one square around the point),
## left (turns of the caster before it ends), hit {ref: turn}, added {what it
## changed on the map}.

const TURNS := 10  # a minute


static func all(st) -> Array:
	return st.ini().get("zones", [])


static func has(st, by: String, spell: String) -> bool:
	return all(st).any(func(z): return str(z.by) == by and str(z.name) == spell)


static func wanted(a: Dictionary) -> bool:
	return Spells.flag(str(a.get("flags", "")), "z") != ""


static func key(q: Vector2i) -> String:
	return "%d,%d" % [q.x, q.y]


static func square(k: String) -> Vector2i:
	return Vector2i(int(k.get_slice(",", 0)), int(k.get_slice(",", 1)))


# ------------------------------------------------------------- birth and death
## Puts the area of an action on the map in play. `struck`: who has already
## taken its effect while it was being cast. Returns the lines to tell.
static func start(st, actor_id: String, a: Dictionary, shape: Dictionary, spell: String, struck: Array) -> Array:
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var flags := str(a.flags)
	var fl := flags.split(" ", false)
	var follow := fl.has("follow")
	if mp.is_empty() or (shape.is_empty() and not follow) or (follow and st.map_pos(actor_id).x < 0):
		return []
	drop(st, all(st).filter(func(z): return str(z.by) == actor_id and str(z.name) == spell))
	st.ini()["zone_n"] = int(st.ini().get("zone_n", 0)) + 1
	var act := a.duplicate(true)
	act.erase("spell")
	var z := {"id": int(st.ini().zone_n), "map": str(mp.id), "by": actor_id, "name": spell, "conc": bool(a.get("conc", false)) or a.has("spell"),
		"act": act, "when": Array(Spells.flag(flags, "z").split(",")), "left": 2 if fl.has("brief") else TURNS, "hit": {}, "added": {},
		"first": Spells.flag(flags, "zs"), "steps": Spells.flag(flags, "steps")}
	for f in ["foes", "fog", "dark", "silence", "halve", "drift", "rough", "solid", "clear", "lamp"]:
		if fl.has(f):
			z[f] = true
	if follow:
		z["r"] = maxi(1, roundi(float(str(a.area).lstrip("abcdefghijklmnopqrstuvwxyz")) / 1.5))
	else:
		for k in ["k", "x0", "y0", "x1", "y1"]:
			z[k] = shape[k]
	z["cells"] = _cells(st, mp, z)
	var list := all(st)
	list.append(z)
	st.ini()["zones"] = list
	_ground(st, z)
	for ref in struck:
		z.hit[str(ref)] = _now(st)
	return ["   %s resta sulla mappa: ci penso io a chi entra o ci finisce il turno" % spell if z.when != ["none"] else "   %s resta sulla mappa" % spell]


static func _now(st) -> String:
	return "%d:%s" % [int(st.ini().get("round", 1)), str(st.ini().get("current", ""))]


static func _cells(st, mp: Dictionary, z: Dictionary) -> Array:
	var n := GameState.map_size(mp)
	var out: Array = []
	if z.has("r"):
		var me: Rect2i = st.map_rect(str(z.by))
		if me.position.x < 0:
			return out
		var r := int(z.r)
		for q in MapPiece.cells(me.grow(r).intersection(Rect2i(Vector2i.ZERO, n))):
			if MapSight.lit(mp, MapPiece.center(me), q):
				out.append(key(q))
		return out
	var from := Vector2(float(z.x0), float(z.y0))
	for q in MapMeasure.area(str(z.k), from, Vector2(float(z.x1), float(z.y1))).cells:
		if q.x < 0 or q.y < 0 or q.x >= n.x or q.y >= n.y:
			continue
		if str(z.k) != "circle" or MapSight.lit(mp, from, q):
			out.append(key(q))
	return out


## Difficult ground, walls and light under the area, remembered so that they
## can be taken away without touching what the master had painted.
static func _ground(st, z: Dictionary) -> void:
	var mp: Dictionary = st.find_map(str(z.map))
	if mp.is_empty():
		return
	var into: Array = []
	if bool(z.get("rough", false)):
		into = ["difficult"]
	if bool(z.get("solid", false)):
		into = ["blocked"] if bool(z.get("clear", false)) else ["blocked", "walls"]
	for what in into:
		var l: Array = mp.get(what, [])
		var mine: Array = z.added.get(what, [])
		for k in z.cells:
			if l.has(k) or (what != "difficult" and mp.tokens.any(func(t): return MapPiece.rect(st, t).has_point(square(k)))):
				continue
			l.append(k)
			mine.append(k)
		mp[what] = l
		z.added[what] = mine
	if bool(z.get("lamp", false)) and not z.added.has("lamp"):
		var ls: Array = mp.get("lights", [])
		ls.append({"x": floori(float(z.x0)), "y": floori(float(z.y0)), "b": 12, "d": 12, "z": int(z.id)})
		mp["lights"] = ls
		z.added["lamp"] = true


static func _unground(st, z: Dictionary) -> void:
	var mp: Dictionary = st.find_map(str(z.map))
	if mp.is_empty():
		return
	for what in ["difficult", "blocked", "walls"]:
		var mine: Array = z.added.get(what, [])
		if not mine.is_empty():
			mp[what] = mp.get(what, []).filter(func(k): return not mine.has(k))
	if z.added.has("lamp"):
		mp["lights"] = mp.get("lights", []).filter(func(l): return int(l.get("z", -1)) != int(z.id))
	z.added = {}


static func drop(st, gone: Array) -> void:
	if gone.is_empty():
		return
	for z in gone:
		_unground(st, z)
	st.ini()["zones"] = all(st).filter(func(z): return not gone.has(z))
	for z in all(st):  # two areas over the same squares
		_ground(st, z)


## Areas whose caster is gone or has stopped concentrating. Called at every
## change of the state.
static func sweep(st) -> void:
	if all(st).is_empty():
		return
	drop(st, all(st).filter(func(z) -> bool:
		var by: Dictionary = st.find_entity(str(z.by))
		if by.is_empty() or st.find_map(str(z.map)).is_empty():
			return true
		return (bool(z.conc) and str(by.get("concentration", "")) != str(z.name)) or (z.has("r") and int(by.get("hp", 0)) <= 0)))


## What stays when a fight starts or ends.
static func lasting(st) -> Array:
	drop(st, all(st).filter(func(z): return not bool(z.conc)))
	return all(st)


## A change that matters to who sees what.
static func sig(st) -> Array:
	return all(st).filter(func(z): return z.has("dark") or z.has("fog")).map(func(z): return [z.id, z.cells.hash()])


# ---------------------------------------------------------------- who is there
static func inside(st, z: Dictionary, ref: String, r := Rect2i(-1, -1, 1, 1)) -> bool:
	if str(z.map) != str(st.data.get("map_active", "")):
		return false
	if r.position.x < 0:
		r = st.map_rect(ref)
	return r.position.x >= 0 and MapPiece.cells(r).any(func(q): return z.cells.has(key(q)))


static func _spares(st, z: Dictionary, ref: String) -> bool:
	return (z.has("r") and str(z.by) == ref) or (bool(z.get("foes", false)) and st.friends(str(z.by), ref))


static func _in(st, ref: String, what: String) -> bool:
	return all(st).any(func(z): return bool(z.get(what, false)) and inside(st, z, ref))


## Nobody sees into or out of thick fog and magical darkness.
static func veiled(st, ref: String) -> bool:
	return _in(st, ref, "fog") or _in(st, ref, "dark")


static func silent(st, ref: String) -> bool:
	return _in(st, ref, "silence")


static func slowed(st, ref: String) -> bool:
	return all(st).any(func(z): return bool(z.get("halve", false)) and not _spares(st, z, ref) and inside(st, z, ref))


# -------------------------------------------------------------------- striking
## The effect of the area on one creature, at most once in every turn.
static func strike(st, z: Dictionary, ref: String, lines: Array) -> void:
	var e: Dictionary = st.find_entity(ref)
	if e.is_empty() or _spares(st, z, ref) or str(z.hit.get(ref, "")) == _now(st) or (int(e.get("hp", 0)) <= 0 and not st.is_pc(ref)):
		return
	z.hit[ref] = _now(st)
	var a: Dictionary = z.act
	lines.append("%s: %s" % [z.name, e.name])
	if str(a.mode) == "effect":
		return
	var by := str(z.by)
	var n := _roll(st, z, str(a.dmg))
	var n2 := _roll(st, z, str(a.get("dmg2", "")))
	if str(a.mode) == "auto":
		if n > 0:
			Actions._apply_damage(st, ref, n, str(a.type), lines)
		Actions._impose(st, by, ref, a, str(a.cond), str(z.name), lines)
	elif not Actions._save(st, ref, str(a.save), int(a.dc), str(a.type), bool(a.half), "", str(z.name), lines, n, str(a.get("type2", "")), n2):
		if not Actions.has_cond(e, str(a.cond)) or str(a.cond) == "":
			Actions._impose(st, by, ref, a, str(a.cond), str(z.name), lines)


static func _roll(st, z: Dictionary, dmg: String) -> int:
	if dmg == "":
		return 0
	var r := Actions.roll(st.rng, dmg)
	st.add_roll({"who": st.find_entity(str(z.by)).get("name", "?"), "who_id": str(z.by), "who_type": Actions._who_type(st, str(z.by)),
		"kind": "Danni", "dice": r.dice, "mod": int(r.mod), "reason": str(z.name), "formula": dmg}, false)
	return int(r.total)


## Runs something that may strike: collects the lines and shows the animation.
static func _with(st, name: String, what: Callable) -> Array:
	var lines: Array = []
	var before: Array = Actions._shown
	Actions._shown = []
	st.busy += 1
	what.call(lines)
	st.busy -= 1
	if not Actions._shown.is_empty():
		st.fx.emit({"k": "burst", "t": "", "name": name, "by": "", "x": -1, "y": -1, "area": {}, "hits": Actions._shown.duplicate(true)})
	Actions._shown = before
	return lines


## A creature starts ("start") or ends ("end") its turn.
static func turn(st, ref: String, when: String) -> Array:
	if all(st).is_empty() or ref == "":
		return []
	return _with(st, "", func(lines: Array):
		for z in all(st).duplicate():
			if when == "start" and str(z.by) == ref:
				z.left = int(z.left) - 1
				if int(z.left) <= 0:
					lines.append("%s finisce" % z.name)
					drop(st, [z])
					continue
				if bool(z.get("drift", false)):
					_drift(st, z, lines)
			if not inside(st, z, ref) or _spares(st, z, ref):
				continue
			if when == "start" and str(z.first) != "":
				lines.append("%s: %s" % [z.name, st.find_entity(ref).name])
				Actions._apply_damage(st, ref, _roll(st, z, str(z.first).get_slice(":", 0)), str(z.first).get_slice(":", 1), lines)
			if z.when.has(when):
				strike(st, z, ref, lines))


## A cloud rolls 3 m away from whoever made it.
static func _drift(st, z: Dictionary, lines: Array) -> void:
	var me: Rect2i = st.map_rect(str(z.by))
	if me.position.x < 0 or z.has("r"):
		return
	var way := Vector2(float(z.x0), float(z.y0)) - MapPiece.center(me)
	way = (way.normalized() if way.length() > 0.1 else Vector2.RIGHT) * 2.0
	_shift(st, z, func():
		z.x0 = float(z.x0) + way.x
		z.x1 = float(z.x1) + way.x
		z.y0 = float(z.y0) + way.y
		z.y1 = float(z.y1) + way.y, lines)


## Moves an area and strikes whoever it reaches.
static func _shift(st, z: Dictionary, how: Callable, lines: Array) -> void:
	var mp: Dictionary = st.find_map(str(z.map))
	var was: Array = z.cells
	_unground(st, z)
	how.call()
	z.cells = _cells(st, mp, z)
	_ground(st, z)
	if not z.when.has("enter"):
		return
	for t in mp.get("tokens", []).duplicate():
		var qs := MapPiece.cells(MapPiece.rect(st, t))
		if qs.any(func(q): return z.cells.has(key(q))) and not qs.any(func(q): return was.has(key(q))):
			strike(st, z, str(t.ref), lines)


## A creature has gone from one square to another. Along the way the areas it
## crosses strike it; one that is held or falls stays where that happened.
## `jump`: it did not cross what is in between.
static func walked(st, ref: String, from: Vector2i, jump := false) -> Array:
	if all(st).is_empty() or from.x < 0:
		return []
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var now: Rect2i = st.map_rect(ref)
	if now.position.x < 0:
		return []
	return _with(st, "", func(lines: Array):
		var way: Array = [now.position] if jump else path(mp, from, now.position, now.size.x)
		var last := Rect2i(from, now.size)
		for p in way:
			var r := Rect2i(p, now.size)
			for z in all(st).duplicate():
				if not inside(st, z, ref, r):
					continue
				if str(z.steps) != "" and not jump:
					Actions._apply_damage(st, ref, _roll(st, z, str(z.steps).get_slice(":", 0)), str(z.steps).get_slice(":", 1), lines)
				if z.when.has("enter") and not inside(st, z, ref, last):
					strike(st, z, ref, lines)
			last = r
			var e: Dictionary = st.find_entity(ref)
			if p != now.position and (e.is_empty() or int(e.get("hp", 0)) <= 0 or Actions.has_cond(e, "Trattenuto") or Actions.has_cond(e, "Paralizzato")):
				st.place_token(str(mp.id), ref, p.x, p.y)
				lines.append("   %s si ferma lì" % e.get("name", "?"))
				break
		for z in all(st).duplicate():
			if z.has("r") and str(z.by) == ref:
				_shift(st, z, func(): pass, lines))


## The squares a creature crosses, by the cheapest way: [next, ..., to].
static func path(mp: Dictionary, from: Vector2i, to: Vector2i, s: int) -> Array:
	var out: Array = [to]
	var best: Dictionary = GameState._spread(mp, from, 400, to, s)
	if not best.has(to):
		return out
	var g := MapPiece.ground(mp, s)
	var p := to
	while p != from and out.size() < 400:
		var found := false
		# the straight way first, when it costs the same
		var steps: Array = [Vector2i(signi(from.x - p.x), signi(from.y - p.y))]
		for y in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				steps.append(Vector2i(x, y))
		for d in steps:
			var q: Vector2i = p + d
			if d != Vector2i.ZERO and best.has(q) and int(best[q]) + MapPiece.step(g, q, p, s) == int(best[p]) and MapPiece.step(g, q, p, s) > 0:
				p = q
				found = true
				break
		if not found:
			break
		if p != from:
			out.push_front(p)
	return out


## The areas as a phone or the shared screen draws them.
static func public(st, mp: Dictionary, view: String) -> Array:
	var out: Array = []
	for z in all(st):
		if str(z.map) != str(mp.id):
			continue
		var cells := MapLight.explored(mp, view, z.cells)
		if cells.is_empty():
			continue
		out.append({"id": int(z.id), "name": str(z.name), "t": str(z.act.get("type", "")), "cells": cells,
			"k": "dark" if z.has("dark") else ("fog" if z.has("fog") else ("wall" if z.has("solid") else ("silence" if z.has("silence") else "")))})
	return out
