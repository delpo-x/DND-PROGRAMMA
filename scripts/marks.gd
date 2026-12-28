class_name Marks
## Effects that last for a while on a creature in the fight: a blessing, a
## slowed foe, advantage on the next attack, a condition tied to somebody's
## concentration. Kept in ini().marks and applied by Actions and GameState.
##
## A mark is a Dictionary. "on" (who has it), "by" (who made it), "name", and
## any of:
##   atk / save     dice added to its attack rolls / saving throws ("1d4", "-1d4")
##   ac, ac_min     bonus to Armour Class, lowest Armour Class
##   speed, half, fast   metres of speed, speed halved, speed doubled
##   vs             1 / -1: attacks against it have advantage / disadvantage
##   own            1 / -1: its own attacks have it
##   only           the vs or own part counts only for this other creature
##   except         the own part counts against everybody but its maker
##   ward           dice taken from the attack rolls against it
##   once           gone after the first attack it changed
##   save_adv, save_dis   abilities ("DES") with (dis)advantage on the saves
##   rider          extra damage of the maker's weapon hits on it ("1d6 Forza")
##   own_rider      extra damage of its own weapon hits
##   resist         damage types halved
##   noreact        no reactions
##   cond           a condition that goes away with the mark
##   allies         the vs part counts only for the maker's own side, not the maker
##   strong         own_rider counts only for attacks made with Strength
##   alert          gone when its creature falls or can't act ("still": or can't move)
##   soft           "half" or a number: the next blow that hits hurts less
##   darts          Magic Missile does nothing
##   rep            {save, dc, then}: tries again at the end of its turns;
##                  "then" replaces the condition at the second failure
##   wake           damage ends it
##   conc           spell the maker must keep concentrating on
##   until          [creature, "start" or "end", n]: ends at the nth such moment
##   again          {slot, cast}: the spell can be used again without a slot

## What a spell leaves on its targets, by the name written in its flags.
const KINDS := {
	"bless": {"atk": "1d4", "save": "1d4"}, "bane": {"atk": "-1d4", "save": "-1d4"},
	"glow": {"vs": 1, "once": true, "for": "mine"}, "fairy": {"vs": 1},
	"mark": {"rider": "1d6 Forza"}, "hex": {"rider": "1d6 Necrotico"},
	"shield": {"ac": 5, "darts": true, "for": "start"},
	"dodge": {"vs": -1, "save_adv": "DES", "alert": true, "still": true, "for": "start"},
	"help": {"vs": 1, "once": true, "allies": true, "for": "start"},
	"rage": {"name": "Ira", "resist": "Contundente, Perforante, Tagliente", "save_adv": "FOR", "own_rider": "2", "strong": true, "alert": true, "for": "mine"}, "ac2": {"ac": 2}, "bark": {"ac_min": 17}, "mage": {"ac_min": 13},
	"haste": {"ac": 2, "fast": true, "save_adv": "DES"},
	"slow": {"ac": -2, "half": true, "noreact": true, "save_malus": "DES"},
	"frost": {"speed": -3, "for": "start"}, "noreact": {"noreact": true, "for": "its_start"},
	"mock": {"own": -1, "once": true, "for": "its"}, "blur": {"vs": -1},
	"favor": {"own_rider": "1d4 Radioso"}, "stone": {"resist": "Contundente, Perforante, Tagliente"},
	"foresight": {"own": 1, "vs": -1, "save_adv": "FOR DES COS INT SAG CAR"},
	"holy": {"vs": -1, "save_adv": "FOR DES COS INT SAG CAR"}, "fast3": {"speed": 3},
	"weapon1": {"atk": "1", "own_rider": "1"}, "faith": {"vs": -1},
	"beacon": {"save_adv": "SAG"}, "dance": {"vs": 1, "own": -1, "save_dis": "DES"},
	"ward": {"ward": "-1d4"}, "sliver": {"save": "-1d4", "for": "mine"}, "static": {"atk": "-1d6"},
	"duel": {"own": -1, "except": true}, "bond": {"ac": 1, "save": "1", "resist": "Acido Contundente Forza Freddo Fulmine Fuoco Necrotico Perforante Psichico Radioso Tagliente Tuono Veleno"}, "crusade": {"own_rider": "1d4 Radioso"}}


static func all(st) -> Array:
	return st.ini().get("marks", [])


static func of(st, ref: String) -> Array:
	return all(st).filter(func(m): return str(m.on) == ref)


static func add(st, m: Dictionary) -> void:
	# the same effect from the same hand does not stack: it starts again
	var list := all(st).filter(func(x): return not (str(x.on) == str(m.on) and str(x.by) == str(m.by)
		and str(x.name) == str(m.name) and str(x.get("cond", "")) == str(m.get("cond", ""))))
	list.append(m)
	st.ini()["marks"] = list


## When an effect ends, as written in the spell: "start" / "mine" = the start /
## end of the maker's next turn, "its_start" / "its" = the target's.
static func until(st, by: String, on: String, when: String) -> Array:
	var ref := on if when.begins_with("its") else by
	var end := when in ["mine", "its"]
	# a turn under way ends first, and that end does not count
	var n := 2 if end and str(st.current_combatant().get("ref", "")) == ref else 1
	return [ref, "end" if end else "start", n]


## A mark of KINDS put on `on` by `by`.
static func put(st, kind: String, by: String, on: String, spell: String, conc := false) -> void:
	if not KINDS.has(kind):
		return
	var m: Dictionary = KINDS[kind].duplicate()
	m.merge({"on": on, "by": by, "name": spell})
	if kind == "mage":
		m.ac_min = 13 + Rules.mod(st.find_entity(on).get("ab", {}).get("DES", 10))
	if kind == "rage":
		m.own_rider = str(Actions.rage_damage(st.find_entity(on)))
	if m.has("for"):
		m["until"] = until(st, by, on, str(m["for"]))
		m.erase("for")
	elif conc:
		m["conc"] = spell
	add(st, m)


## Takes marks away, and the conditions that came with them.
static func drop(st, gone: Array) -> Array:
	if gone.is_empty():
		return []
	st.ini()["marks"] = all(st).filter(func(m): return not gone.has(m))
	var lines: Array = []
	for m in gone:
		var c := str(m.get("cond", ""))
		var e: Dictionary = st.find_entity(str(m.on))
		# someone else may be holding it with the same condition
		if c == "" or e.is_empty() or not Actions.has_cond(e, c) or of(st, str(m.on)).any(func(x): return str(x.get("cond", "")) == c):
			continue
		if c == "Privo di sensi" and int(e.get("hp", 0)) <= 0:
			continue
		st.toggle_condition(str(m.on), c)
		lines.append("   %s non è più %s (%s)" % [e.name, c.to_lower(), m.name])
	return lines


## Marks whose maker lost concentration, or whose creature is gone. Called at
## every change of the state.
static func sweep(st) -> void:
	var list := all(st)
	if list.is_empty():
		return
	var gone := list.filter(func(m: Dictionary) -> bool:
		var by: Dictionary = st.find_entity(str(m.by))
		if st.find_entity(str(m.on)).is_empty() or by.is_empty():
			return true
		if bool(m.get("alert", false)):
			var on: Dictionary = st.find_entity(str(m.on))
			if int(on.get("hp", 0)) <= 0 or GameState.INCAPACITATING.any(func(c): return Actions.has_cond(on, c)):
				return true
			if bool(m.get("still", false)) and (Actions.has_cond(on, "Afferrato") or Actions.has_cond(on, "Trattenuto")):
				return true
		if m.has("conc") and str(by.get("concentration", "")) != str(m.conc):
			return true
		return m.has("until") and bool(st.ini().active) and not st.in_combat(str(m.until[0])))
	drop(st, gone)


## What stays when a fight starts or ends: only what somebody concentrates on.
static func lasting(st) -> Array:
	var rest := all(st).filter(func(m): return not m.has("conc") or m.has("rep") or m.has("until"))
	drop(st, rest)
	return all(st)


# ------------------------------------------------------------------- rolls
## Marks that change an attack of `a` on `t`: [advantage reasons, disadvantage
## reasons, the marks used up by it].
static func on_attack(st, a: String, t: String) -> Array:
	var adv: Array = []
	var dis: Array = []
	var used: Array = []
	for m in all(st):
		var v := 0
		if bool(m.get("allies", false)) and (a == str(m.by) or st.is_pc(a) != st.is_pc(str(m.by))):
			continue
		if str(m.on) == t and m.has("vs") and str(m.get("only", a)) == a:
			v = int(m.vs)
		elif str(m.on) == a and m.has("own") and str(m.get("only", t)) == t and not (m.has("except") and str(m.by) == t):
			v = int(m.own)
		if v == 0:
			continue
		(adv if v > 0 else dis).append(str(m.name).to_lower())
		if bool(m.get("once", false)):
			used.append(m)
	return [adv, dis, used]


## Dice that marks add to a roll ("atk" or "save"): [total, " +1d4 Benedizione (3)"].
static func bonus(st, ref: String, key: String) -> Array:
	var tot := 0
	var txt := ""
	for m in of(st, ref):
		if not m.has(key):
			continue
		var f := str(m[key])
		var minus := f.begins_with("-")
		var v := int(Actions.roll(st.rng, f.trim_prefix("-")).total)
		tot += -v if minus else v
		txt += " %s%d %s" % ["-" if minus else "+", v, m.name]
	return [tot, txt]


## 1, -1 or 0 for a saving throw on `ab`.
static func save_state(st, ref: String, ab: String) -> int:
	var up := false
	var down := false
	for m in of(st, ref):
		up = up or str(m.get("save_adv", "")).contains(ab)
		down = down or str(m.get("save_dis", "")).contains(ab)
	return int(up) - int(down)


static func save_malus(st, ref: String, ab: String) -> int:
	return -2 if of(st, ref).any(func(m): return str(m.get("save_malus", "")) == ab) else 0


static func ac(st, ref: String, base: int) -> int:
	var low := base
	var plus := 0
	for m in of(st, ref):
		low = maxi(low, int(m.get("ac_min", 0)))
		plus += int(m.get("ac", 0))
	return low + plus


## Speed in squares after the marks on it.
static func speed(st, ref: String, squares: int) -> int:
	var s := float(squares)
	var minus := 0.0
	for m in of(st, ref):
		var v := float(m.get("speed", 0)) / 1.5
		if v < 0:
			minus = minf(minus, v)  # two weapons that slow count once
		else:
			s += v
		if bool(m.get("fast", false)):
			s *= 2.0
		if bool(m.get("half", false)):
			s /= 2.0
	return maxi(0, int(s + minus)) if squares > 0 else 0


static func can_react(st, ref: String) -> bool:
	return not of(st, ref).any(func(m): return bool(m.get("noreact", false)))


## Extra damage of a hit (own_rider only for weapons): [[formula, type, name]].
static func riders(st, a: String, t: String, weapon: bool, strong := false) -> Array:
	var out: Array = []
	for m in all(st):
		var r := ""
		if str(m.on) == t and str(m.by) == a:
			r = str(m.get("rider", ""))
		if weapon and str(m.on) == a and m.has("own_rider") and (strong or not bool(m.get("strong", false))):
			r = str(m.own_rider)
		if r != "":
			out.append([r.get_slice(" ", 0), r.get_slice(" ", 1) if r.contains(" ") else "", str(m.name)])
	return out


static func resists(st, ref: String, dtype: String) -> bool:
	return dtype != "" and of(st, ref).any(func(m): return str(m.get("resist", "")).contains(dtype))


static func raging(st, ref: String) -> bool:
	return of(st, ref).any(func(m): return str(m.name) == "Ira" and bool(m.get("strong", false)))


## Attacking an enemy keeps the Rage going until the end of the next turn.
static func rage_on(st, ref: String) -> void:
	for m in of(st, ref):
		if str(m.name) == "Ira" and bool(m.get("strong", false)):
			m["until"] = until(st, ref, ref, "mine")


## Takes the mark that softens the next blow on `ref`, {} when there is none.
static func take_soft(st, ref: String) -> Dictionary:
	for m in of(st, ref):
		if m.has("soft"):
			drop(st, [m])
			return m.duplicate()
	return {}


# ------------------------------------------------------------------- turns
static func turn_start(st, ref: String) -> Array:
	return _tick(st, ref, "start")


## End of a creature's turn: new saving throws, then what runs out.
static func turn_end(st, ref: String) -> Array:
	var lines: Array = []
	var e: Dictionary = st.find_entity(ref)
	var done := {}  # one roll for each spell, whatever it imposed
	for m in of(st, ref):
		if m.has("rep") and m.has("cond") and not Actions.has_cond(e, str(m.cond)):
			drop(st, [m])  # the master took the condition away
			continue
		if not m.has("rep") or e.is_empty() or int(e.get("hp", 0)) <= 0 or done.has(str(m.by) + str(m.name)):
			continue
		done[str(m.by) + str(m.name)] = true
		var rep: Dictionary = m.rep
		var same := of(st, ref).filter(func(x): return str(x.by) == str(m.by) and str(x.name) == str(m.name))
		lines.append("%s, nuovo tiro salvezza:" % m.name)
		if Actions._save(st, ref, str(rep.save), int(rep.dc), "", false, "", str(m.name), lines, 0):
			drop(st, same)
			lines.append("   %s si libera: %s" % [e.name, m.name])
		elif str(rep.get("then", "")) != "":
			var worse: Dictionary = m.duplicate()
			worse.erase("rep")
			worse.cond = str(rep.then)
			drop(st, same)
			if not Actions.has_cond(e, worse.cond):
				st.toggle_condition(ref, worse.cond)
				lines.append("   %s ora è %s" % [e.name, str(worse.cond).to_lower()])
				add(st, worse)
	return lines + _tick(st, ref, "end")


static func _tick(st, ref: String, when: String) -> Array:
	var gone: Array = []
	for m in all(st):
		if m.has("until") and str(m.until[0]) == ref and str(m.until[1]) == when:
			m.until[2] = int(m.until[2]) - 1
			if int(m.until[2]) <= 0:
				gone.append(m)
	return drop(st, gone)


## The creature stops concentrating: what it was holding ends.
static func let_go(st, by: String) -> Array:
	return drop(st, all(st).filter(func(m): return str(m.by) == by and m.has("conc")))


## Damage wakes the sleeping and frees the charmed.
static func hurt(st, ref: String) -> Array:
	return drop(st, of(st, ref).filter(func(m): return bool(m.get("wake", false))))


# ------------------------------------------------------------ spells again
## The spell `e` is holding that can be used again without a slot, {} if none.
static func again(st, ref: String, spell: String) -> Dictionary:
	for m in of(st, ref):
		if m.has("again") and str(m.name) == spell:
			return m.again
	return {}


## Short words for the phone and the master: "Benedizione, Rallentare".
static func text(st, ref: String) -> String:
	var out: Array = []
	for m in of(st, ref):
		if not m.has("again") and not m.has("cond") and not out.has(str(m.name)):
			out.append(str(m.name))
	return ", ".join(out)
