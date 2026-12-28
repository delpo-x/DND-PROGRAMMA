class_name Reactions
## Reactions outside one's own turn: Shield, Uncanny Dodge, Deflect Attacks,
## Counterspell, Hellish Rebuke and the characters' opportunity attacks.
##
## A monster's action goes through act(). It is first tried on a copy of the
## session: when a reaction of a character would change the outcome, the game
## stops and asks (st.react_ask); the answer comes from the phone, from the
## master or from a timeout. The action is then resolved with the same dice.
## With nobody to ask everything happens at once, inside act().
##
## Things waiting are kept in st.react_queue, in order:
##   {kind "act", actor, action, targets, opts, done, asked, pre}
##   {kind "offer", ref, title, text, acts: [action], target, free}
##   {kind "call", done}

const SPELL_RANGE := 18.0  # Counterspell and Hellish Rebuke, in metres
const BLOWS := ["Contundente", "Perforante", "Tagliente"]
## Parts of the session a trial does not need.
const HEAVY := ["log", "chronicle", "quests", "requests", "claims"]


## A creature acts. done(result of Actions.resolve) is called when the outcome
## is known; the result has "cancelled" when the action never happened.
static func act(st, actor: String, a: Dictionary, targets: Array, opts: Dictionary, done: Callable) -> void:
	st.react_queue.append({"kind": "act", "actor": actor, "action": a, "targets": targets, "opts": opts, "done": done, "asked": {}, "used": {}, "pre": []})
	_pump(st)


## Calls `cb` once every reaction before it has been decided.
static func after(st, cb: Callable) -> void:
	st.react_queue.append({"kind": "call", "done": cb})
	_pump(st)


## A monster has moved away from `from`: the characters it leaves behind may
## strike it.
static func leaves(st, mover: String, from: Vector2i) -> void:
	var to: Vector2i = st.map_pos(mover)
	var m: Dictionary = st.find_entity(mover)
	if from.x < 0 or to.x < 0 or to == from or slippery(m) or st.turn_flag("disengage", mover):
		return
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	for tok in mp.get("tokens", []):
		var ref := str(tok.ref)
		if not ready(st, ref) or not Actions.target_visible(st, mover) or not MapLight.spots(st, ref, mover):
			continue
		var p := Vector2i(int(tok.x), int(tok.y))
		if MapSight.cover(mp, p, from) == MapSight.TOTAL:
			continue
		var acts: Array = Actions.phone_actions(st, ref).filter(func(a):
			var r := Actions.reach_m(a) + 0.01
			return str(a.group) == "Attacchi" and str(a.mode) == "attack" and not bool(a.ranged) and _far(p, from) <= r and _far(p, to) > r)
		if acts.is_empty():
			continue
		st.react_queue.append({"kind": "offer", "ref": ref, "title": "Attacco di opportunità", "target": mover, "free": true,
			"text": "%s si allontana da te." % m.name, "acts": acts.slice(0, 3)})
	_pump(st)


static func _far(a: Vector2i, b: Vector2i) -> float:
	return 1.5 * maxi(absi(a.x - b.x), absi(a.y - b.y))


## Monsters that leave without giving an opening ("Fuga agile", "Sorvolo").
static func slippery(m: Dictionary) -> bool:
	var n := Actions.norm(str(m.get("notes", "")))
	return n.contains("fuga agile") or n.contains("disimpegn") or n.contains("sorvol") or n.contains("flyby")


## The character can react now: in the fight, standing, able to act, reaction
## not used. With the computer as master its phone must be there to answer.
static func ready(st, ref: String) -> bool:
	if not st.is_pc(ref) or not st.in_combat(ref) or not bool(st.ini().active):
		return false
	var e: Dictionary = st.find_entity(ref)
	if e.is_empty() or int(e.get("hp", 0)) <= 0 or st.turn_flag("reacted", ref) or not Marks.can_react(st, ref):
		return false
	if st.ai_master and not st.online_chars.has(ref):
		return false
	return not GameState.INCAPACITATING.any(func(c): return Actions.has_cond(e, c))


# ------------------------------------------------------------------- queue
static func _pump(st) -> void:
	if st.react_busy:
		return  # called from inside: the loop below goes on
	st.react_busy = true
	while st.react_ask.is_empty() and not st.react_queue.is_empty():
		var it: Dictionary = st.react_queue.pop_front()
		match str(it.kind):
			"act":
				_run(st, it)
			"offer":
				_offer(st, it)
			_:
				it.done.call()
	st.react_busy = false


static func _ask(st, it: Dictionary, ref: String, title: String, text: String, options: Array) -> void:
	st.react_serial += 1
	st.react_ask = {"id": st.react_serial, "ref": ref, "title": title, "text": text, "options": options, "item": it,
		"until": Time.get_ticks_msec() + int(st.REACT_SECONDS * 1000)}
	st.touch()
	st.react_changed.emit()


## The answer: the key of an option, "" for no reaction.
static func answer(st, key: String) -> void:
	var q: Dictionary = st.react_ask
	if q.is_empty() or st.react_busy:
		return
	st.react_ask = {}
	var it: Dictionary = q.item
	var picked: Array = q.options.filter(func(o): return str(o.key) == key)
	if str(it.kind) == "act":
		if not picked.is_empty():
			_use(st, it, str(q.ref), picked[0])
		st.react_queue.push_front(it)
	elif not picked.is_empty() and ready(st, str(it.ref)):
		st.set_turn_flag("reacted", str(it.ref))
		var res: Dictionary = Actions.resolve(st, str(it.ref), picked[0].action, [str(it.target)],
			{"slot": int(picked[0].get("slot", 0)), "free": bool(it.free)})
		var who := str(st.find_entity(str(it.ref)).name)
		var told: Array = Actions.public_lines(st, res.lines) if res.ok else [str(res.error)]
		st.map_event.emit(str(it.title), ["%s usa la reazione." % who] + told)
		st.react_told.emit(str(it.ref), "Reazione: " + str(it.title), told)
	st.touch()
	st.react_changed.emit()
	_pump(st)


## Nobody waits any longer: every question gets a no (next turn).
static func flush(st) -> void:
	for i in 50:
		if st.react_ask.is_empty() or st.react_busy:
			return
		answer(st, "")


## Everything waiting is forgotten (undo, another campaign, end of the fight).
static func clear(st) -> void:
	st.react_queue.clear()
	if not st.react_ask.is_empty():
		st.react_ask = {}
		st.react_changed.emit()


## What the phone of `ref` shows, {} when it is not asked anything.
static func view(st, ref: String) -> Dictionary:
	var q: Dictionary = st.react_ask
	if q.is_empty() or str(q.ref) != ref:
		return {}
	return {"id": q.id, "title": q.title, "text": q.text,
		"left": maxi(1, ceili((int(q.until) - Time.get_ticks_msec()) / 1000.0)) if st.ai_master else 0,
		"options": q.options.map(func(o): return {"key": o.key, "name": o.name, "info": o.info})}


# --------------------------------------------------------- a monster's action
static func _run(st, it: Dictionary) -> void:
	var actor: Dictionary = st.find_entity(str(it.actor))
	if bool(st.ini().active) and (actor.is_empty() or int(actor.get("hp", 0)) <= 0
			or GameState.INCAPACITATING.any(func(c): return Actions.has_cond(actor, c))) and bool(it.opts.get("live", false)):
		it.done.call({"ok": false, "error": "non può più agire", "lines": [], "cancelled": true})
		return
	if bool(it.opts.get("opportunity", false)):
		var t: Dictionary = st.find_entity(str(it.targets[0]))
		if t.is_empty() or int(t.get("hp", 0)) <= 0 or st.turn_flag("reacted", str(it.actor)):
			return
	if not it.has("dice"):
		it["dice"] = st.rng.state
	if not st.is_pc(str(it.actor)) and bool(st.ini().active) and _question(st, it):
		return
	if bool(it.get("stopped", false)):
		_tell(st, it, it.pre)
		it.done.call({"ok": true, "error": "", "lines": it.pre, "cancelled": true})
		return
	if bool(it.opts.get("opportunity", false)):
		st.set_turn_flag("reacted", str(it.actor))
	var before := {}
	for t in it.targets:
		before[str(t)] = _life(st, str(t))
	var now: int = st.rng.state
	st.rng.state = it.dice
	var res: Dictionary = Actions.resolve(st, str(it.actor), it.action, it.targets, it.opts)
	if now != int(it.dice):
		st.rng.state = now
	res.lines = it.pre + res.lines
	_tell(st, it, res.lines)
	it.done.call(res)
	if not st.is_pc(str(it.actor)):
		_rebukes(st, it, before)


static func _tell(st, it: Dictionary, lines: Array) -> void:
	for ref in it.get("used", {}):
		st.react_told.emit(ref, "Reazione: " + str(it.used[ref]), Actions.public_lines(st, lines))


## Asks the first character with a useful reaction. True when it did.
static func _question(st, it: Dictionary) -> bool:
	var a: Dictionary = it.action
	var foe: Dictionary = st.find_entity(str(it.actor))
	var shown := str(foe.get("name", "")) if Actions.target_visible(st, str(it.actor)) else "Un nemico"
	var willing: Array = st.ini().combatants.map(func(c): return str(c.ref)).filter(func(r): return ready(st, r) and not it.asked.has(r))
	if willing.is_empty() or bool(it.get("stopped", false)):
		return false
	if str(a.get("group", "")) == "Incantesimi" and Actions.target_visible(st, str(it.actor)) and not it.has("dared"):
		for ref in willing:
			var c := _spell(st, ref, "Controincantesimo")
			if c.is_empty() or not _within(st, ref, str(it.actor)) or it.get("countered", {}).has(ref):
				continue
			var tried: Dictionary = it.get("countered", {})
			tried[ref] = true
			it["countered"] = tried
			_ask(st, it, ref, "Reazione", "%s sta lanciando %s." % [shown, a.name], [{"key": "counter", "name": str(c.name), "action": c, "slot": c.use,
				"info": "Slot di %d°: se fallisce un TS Costituzione CD %d, l'incantesimo svanisce" % [c.use, int(c.dc)]}])
			return true
		it["dared"] = true
	if not str(a.get("mode", "")) in ["attack", "auto"]:
		return false
	var base := {}
	for ref in willing:
		if not it.targets.has(ref):
			continue
		var ways := _guards(st, ref, a)
		if ways.is_empty():
			continue
		if base.is_empty():
			base = _try(st, it, "", {})
		var hurt: int = _life(st, ref) - int(base.life.get(ref, 0))
		if hurt <= 0:
			continue
		ways = ways.filter(func(o): return _life(st, ref) - int(_try(st, it, ref, o).life.get(ref, 0)) < hurt)
		if ways.is_empty():
			continue
		it.asked[ref] = true
		var name := str(st.find_entity(ref).name)
		var hits: Array = Actions.public_lines(st, base.lines).filter(func(l):
			return str(l).contains("contro %s:" % name) and (str(l).contains("colpito") or str(l).contains("CRITICO")))
		var text := "\n".join(hits.map(func(l): return Actions._re_bonus.sub(str(l), "", true)))
		_ask(st, it, ref, "%s ti colpisce" % shown, text if text != "" else str(a.name), ways)
		return true
	return false


## Hit points and temporary ones: what a reaction can spare.
static func _life(st, ref: String) -> int:
	var e: Dictionary = st.find_entity(ref)
	return int(e.get("hp", 0)) + int(e.get("hp_temp", 0))


## The action on a copy of the session, with `ref` using the reaction `o`.
static func _try(st, it: Dictionary, ref: String, o: Dictionary) -> Dictionary:
	var sim := GameState.new()
	sim.persist = false
	for k in st.data:
		var v = st.data[k]
		if HEAVY.has(k):
			sim.data[k] = {} if v is Dictionary else []
		else:
			sim.data[k] = v.duplicate(true) if v is Dictionary or v is Array else v
	if ref != "":
		_guard(sim, ref, o)
	sim.rng.state = it.dice
	var res: Dictionary = Actions.resolve(sim, str(it.actor), it.action, it.targets, it.opts)
	var life := {}
	for t in it.targets:
		life[str(t)] = _life(sim, str(t))
	return {"life": life, "lines": res.lines}


## A prepared reaction spell of the character with a slot to cast it, with
## the slot in "use"; {} when there is none.
static func _spell(st, ref: String, name: String) -> Dictionary:
	var row := Spells.find(name)
	var e: Dictionary = st.find_entity(ref)
	for a in Actions.phone_actions(st, ref):
		if int(a.lvl) < 1 or Spells.find(str(a.name)) != row or Marks.raging(st, ref):
			continue
		Rules.sync_slots(e)
		for l in range(int(a.lvl), 10):
			if int(e.slots_used[l - 1]) < int(e.slots_max[l - 1]):
				var b: Dictionary = a.duplicate(true)
				b["use"] = l
				return b
	return {}


static func _within(st, ref: String, other: String) -> bool:
	var d: float = st.map_dist_m(ref, other)
	return d < 0 or (d <= SPELL_RANGE + 0.01 and st.sees(ref, other) and MapLight.spots(st, ref, other))


## Ways to soften a blow: [{key, name, info, ...}].
static func _guards(st, ref: String, a: Dictionary) -> Array:
	var out: Array = []
	var e: Dictionary = st.find_entity(ref)
	var sh := _spell(st, ref, "Scudo")
	if not sh.is_empty():
		out.append({"key": "shield", "name": str(sh.name), "action": sh, "slot": sh.use,
			"info": "Slot di %d°: +5 CA fino al tuo prossimo turno. Basta a evitare danni." % sh.use})
	if str(a.get("mode", "")) != "attack":
		return out
	if Actions.class_level(e, ["ladr", "rogue"]) >= 5:
		out.append({"key": "dodge", "name": "Schivata prodigiosa", "info": "Dimezzi i danni di questo colpo"})
	var monk := Actions.class_level(e, ["monac", "monk"])
	if monk >= 13 or monk >= 3 and (BLOWS.has(str(a.get("type", ""))) or str(a.get("type", "")) == ""):
		var plus := monk + Rules.mod(e.get("ab", {}).get("DES", 10))
		out.append({"key": "deflect", "name": "Deviare attacchi", "plus": plus, "info": "Togli 1d10+%d ai danni di questo colpo" % plus})
	return out


## Puts the chosen defence in place. Returns the lines to tell.
static func _guard(st, ref: String, o: Dictionary) -> Array:
	var name := str(st.find_entity(ref).name)
	var lines: Array = ["%s usa la reazione: %s" % [name, o.name]]
	st.set_turn_flag("reacted", ref)
	match str(o.key):
		"shield":
			Actions.resolve(st, ref, o.action, [ref], {"slot": int(o.slot)})
		"dodge":
			Marks.add(st, {"on": ref, "by": ref, "name": str(o.name), "soft": "half", "until": [ref, "start", 1]})
		"deflect":
			var r := Actions.roll(st.rng, "1d10+%d" % int(o.plus))
			st.add_roll({"who": name, "who_id": ref, "who_type": "pc", "kind": "Libero", "dice": r.dice, "mod": int(r.mod),
				"reason": str(o.name), "formula": "1d10+%d" % int(o.plus)}, false)
			Marks.add(st, {"on": ref, "by": ref, "name": str(o.name), "soft": str(int(r.total)), "until": [ref, "start", 1]})
	return lines


static func _use(st, it: Dictionary, ref: String, o: Dictionary) -> void:
	if not ready(st, ref):
		return
	# dice of its own: those of the attack stay as they were
	st.rng.seed = hash([it.dice, ref, st.react_serial])
	it.used[ref] = str(o.name)
	if str(o.key) != "counter":
		it.pre.append_array(_guard(st, ref, o))
		return
	st.set_turn_flag("reacted", ref)
	var res: Dictionary = Actions.resolve(st, ref, o.action, [str(it.actor)], {"slot": int(o.slot)})
	it.pre.append("%s usa la reazione: %s" % [st.find_entity(ref).name, o.name])
	it.pre.append_array(res.lines if res.ok else [str(res.error)])
	if res.get("failed", []).has(str(it.actor)):
		it["stopped"] = true
		it.pre.append("%s: l'incantesimo svanisce" % it.action.name)


# --------------------------------------------------------------- afterwards
## Whoever was hurt may answer with Hellish Rebuke.
static func _rebukes(st, it: Dictionary, before: Dictionary) -> void:
	for ref in before:
		if not ready(st, ref) or _life(st, ref) >= int(before[ref]) or int(st.find_entity(str(it.actor)).get("hp", 0)) <= 0:
			continue
		var s := _spell(st, ref, "Intimorire infernale")
		if s.is_empty() or not Actions.target_visible(st, str(it.actor)) or not _within(st, ref, str(it.actor)):
			continue
		st.react_queue.push_front({"kind": "offer", "ref": ref, "title": str(s.name), "target": str(it.actor), "free": false,
			"text": "%s ti ha ferito." % st.find_entity(str(it.actor)).name, "acts": [s]})


static func _offer(st, it: Dictionary) -> void:
	if not ready(st, str(it.ref)) or int(st.find_entity(str(it.target)).get("hp", 0)) <= 0:
		return
	var options: Array = []
	for i in it.acts.size():
		var a: Dictionary = it.acts[i]
		var info := "%+d a colpire, %s" % [int(a.bonus), a.dmg]
		if str(a.mode) == "save":
			info = "Slot di %d°: %s danni, TS %s CD %d per dimezzare" % [int(a.use), Actions.add_dice(str(a.dmg), str(a.upcast), int(a.use) - int(a.lvl)), Actions.ABILITY_NAMES.get(str(a.save), a.save), int(a.dc)]
		options.append({"key": "a%d" % i, "name": str(a.name), "info": info, "action": a, "slot": int(a.get("use", 0))})
	_ask(st, it, str(it.ref), str(it.title), str(it.text), options)
