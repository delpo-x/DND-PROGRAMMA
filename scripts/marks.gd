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
##   check, skill, check_adv, floor   dice added to ability checks, {skill: n},
##                  abilities with advantage, {ability: lowest die}
##   less, less_out dice taken from the damage it suffers of type "types" (once
##                  a turn) / from the damage of its weapons
##   dot            {dmg, type, when, n, save, dc}: damage turn after turn
##   heal, temp     hit points / temporary ones at the start of its turns
##   thorns         "5 Freddo": damage to whoever hits it from close by
##   hold           "temp": gone with the temporary hit points
##   images, sanct  copies left / DC of the save to be able to strike it
##   undying        the first time it falls it stays at 1 hit point
##   near           own_rider counts only within so many squares
##   noact          no actions; ctrl: it fights for the maker
##   quick, blink, away, confuse, club, quiver, lv   see where they are read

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
	"guide": {"check": "1d4"}, "less": {"less": "1d4"}, "club": {"club": true}, "nocure": {"nocure": true, "for": "mine"},
	"agathys": {"thorns": "5 Freddo", "hold": "temp"}, "hero": {"temp": 0}, "quick": {"quick": true}, "jump": {},
	"sanct": {"sanct": 13, "fragile": true}, "images": {"images": 3}, "grow": {}, "pwt": {"skill": {"furtivita": 10}},
	"enhance": {"check_adv": ""}, "antitoxin": {"resist": "Veleno"}, "weak": {"less_out": "1d8", "save_dis": "FOR"},
	"seeinv": {"seeinv": true}, "night": {"night": 45}, "float": {"speed": -30}, "elemweapon": {"atk": "1"}, "order": {"for": "its"},
	"gas": {"resist": "Contundente, Perforante, Tagliente", "save_adv": "FOR DES COS"}, "blink": {"blink": true},
	"energy": {}, "curse": {}, "scared": {}, "fly": {"fly": 18}, "terror": {"own": -1}, "confuse": {"confuse": true, "noreact": true},
	"purity": {"resist": "Veleno", "save_adv": "FOR DES COS INT SAG CAR"}, "life": {"resist": "Necrotico", "life": true},
	"minor": {"own_rider": "2d8 Fuoco", "near": 3}, "deathward": {"undying": true}, "freedom": {"free": true}, "form": {},
	"fireshield": {"thorns": "2d8 Fuoco"}, "moon": {"resist": "Radioso", "own_rider": "2d6 Radioso"},
	"power": {"save_adv": "FOR DES COS INT SAG CAR"}, "quiver": {"quiver": true}, "glib": {"floor": {"CAR": 15}},
	"mindblank": {"resist": "Psichico"}, "regen": {"heal": 1}, "swift": {"own": 1}, "stunned_half": {"half": true, "vs": 1, "once": true, "for": "start"},
	"steady": {"own": 1, "once": true, "for": "mine"}, "reckless": {"own": 1, "strong_only": true, "for": "start"}, "exposed": {"vs": 1, "for": "start"},
	"innate": {"own": 1, "spell_only": true, "dc": 1}, "inspired": {"insp": "1d6"}, "turned": {"noact": false, "for": "mine"},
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
## `more`: the choice made while casting (pick), the slot (lv), dc and mod.
static func put(st, kind: String, by: String, on: String, spell: String, conc := false, more := {}) -> void:
	if not KINDS.has(kind):
		return
	var m: Dictionary = KINDS[kind].duplicate(true)
	m.merge({"on": on, "by": by, "name": spell})
	_suit(st, m, kind, str(more.get("pick", "")), int(more.get("lv", 0)), more)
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


## What depends on the choice, the slot or the caster.
static func _suit(st, m: Dictionary, kind: String, pick: String, lv: int, more: Dictionary) -> void:
	if lv > 0:
		m["lv"] = lv
	match kind:
		"less", "energy":
			m["types" if kind == "less" else "resist"] = pick
			m.name = "%s (%s)" % [m.name, pick.to_lower()]
		"agathys":
			m.thorns = "%d Freddo" % (5 * maxi(1, lv))
		"hero":
			m.temp = maxi(1, int(more.get("mod", 1)))
		"sanct":
			m.sanct = int(more.get("dc", 13))
		"enhance":
			m.check_adv = pick
			m.name = "%s (%s)" % [m.name, Actions.ABILITY_NAMES.get(pick, pick)]
		"hex":
			m["check_dis"] = pick
		"grow":
			if pick == "small":
				m.merge({"less_out": "1d4", "save_dis": "FOR"})
			else:
				m.merge({"own_rider": "1d4", "save_adv": "FOR"})
		"elemweapon":
			var n := 1 + int(lv >= 5) + int(lv >= 7)
			m.atk = str(n)
			m["own_rider"] = "%dd4 %s" % [n, pick]
		"minor":
			m.own_rider = "%dd8 Fuoco" % (2 + maxi(0, lv - 4))
		"fireshield":
			m.thorns = "2d8 " + pick
			m["resist"] = "Freddo" if pick == "Fuoco" else "Fuoco"
		"order":
			m.name = "Comando: %s" % {"flee": "fuggi", "halt": "fermo", "prone": "a terra", "come": "avvicinati", "drop": "lascia cadere"}.get(pick, pick)
			if pick in ["halt", "prone", "drop"]:
				m["noact"] = pick != "drop"
				m["speed"] = -90 if pick == "halt" else 0
			elif pick == "flee":
				m["noact"] = true
		"curse":
			match pick:
				"foe":
					m.merge({"own": -1, "only": str(m.by)})
				"necro":
					m["rider"] = "1d8 Necrotico"
				"skip":
					m["daze"] = {"dc": int(more.get("dc", 13))}
				_:
					m["save_dis"] = pick
		"inspired":
			m.insp = str(more.get("die", "1d6"))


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
		if str(m.get("hold", "")) == "temp" and int(st.find_entity(str(m.on)).get("hp_temp", 0)) <= 0 and st.busy == 0:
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
static func on_attack(st, a: String, t: String, act := {}) -> Array:
	var adv: Array = []
	var dis: Array = []
	var used: Array = []
	for m in all(st):
		var v := 0
		if bool(m.get("spell_only", false)) and str(act.get("group", "")) != "Incantesimi":
			continue
		if bool(m.get("strong_only", false)) and not Actions.uses_strength(st.find_entity(a), act):
			continue
		if bool(m.get("allies", false)) and (a == str(m.by) or not st.friends(a, str(m.by))):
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


## What the effects add to a roll made on a phone: {n, text}. It may add a die
## to `dice` (advantage) or raise a low one.
static func on_roll(st, ref: String, kind: String, msg: Dictionary, dice: Array) -> Dictionary:
	var out := {"n": 0, "text": ""}
	if of(st, ref).is_empty() or not kind in ["Prova", "Tiro salvezza"]:
		return out
	if kind == "Tiro salvezza":
		var b := bonus(st, ref, "save")
		return {"n": int(b[0]), "text": str(b[1])}
	var what := str(msg.get("reason", ""))
	var skill := []
	for s in Rules.SKILLS:
		if what.containsn(str(s[1])):
			skill = s
	var ab := str(skill[2]) if not skill.is_empty() else ""
	for k in Actions.ABILITY_NAMES:
		if ab == "" and what.contains(Actions.ABILITY_NAMES[k]):
			ab = k
	var c := bonus(st, ref, "check")
	out.n = int(c[0])
	out.text = str(c[1])
	for m in of(st, ref):
		if not skill.is_empty() and m.get("skill", {}).has(skill[0]):
			out.n += int(m.skill[skill[0]])
			out.text += " +%d %s" % [int(m.skill[skill[0]]), m.name]
		var d20 := dice.filter(func(d): return int(d.s) == 20)
		if ab != "" and str(m.get("check_adv", "")) == ab and d20.size() == 1:
			var v: int = st.rng.randi_range(1, 20)
			dice.append({"s": 20, "v": v, "drop": v <= int(d20[0].v)})
			d20[0].drop = v > int(d20[0].v)
			out.text += ", vantaggio (%s)" % m.name
		if ab != "" and m.get("floor", {}).has(ab):
			for d in d20:
				d.v = maxi(int(d.v), int(m.floor[ab]))
	return out


## Speed in squares after the marks on it.
static func speed(st, ref: String, squares: int) -> int:
	var s := float(squares)
	var minus := 0.0
	for m in of(st, ref):
		if squares > 0 and int(m.get("fly", 0)) > 0:
			s = maxf(s, float(m.fly) / 1.5)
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
	return not of(st, ref).any(func(m): return bool(m.get("noreact", false)) or bool(m.get("noact", false)) or bool(m.get("away", false)))


## The effect that keeps a creature from acting in its turn, "" when none.
static func stuck(st, ref: String) -> String:
	for m in of(st, ref):
		if bool(m.get("noact", false)):
			return str(m.name)
	return ""


## Away from the board: banished, in a maze, blinked out.
static func absent(st, ref: String) -> bool:
	return of(st, ref).any(func(m): return bool(m.get("gone", false)) or bool(m.get("away", false)))


static func has(st, ref: String, key: String) -> bool:
	return of(st, ref).any(func(m): return m.has(key) and str(m[key]) != "false")


## Extra damage of a hit (own_rider only for weapons): [[formula, type, name]].
static func riders(st, a: String, t: String, weapon: bool, strong := false) -> Array:
	var out: Array = []
	for m in all(st):
		var r := ""
		if str(m.on) == t and str(m.by) == a:
			r = str(m.get("rider", ""))
		if m.has("near") and st.map_dist_m(a, t) > 1.5 * float(m.near) + 0.01:
			continue
		if (weapon or m.has("near")) and str(m.on) == a and m.has("own_rider") and (strong or not bool(m.get("strong", false))):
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
	var lines := _tick(st, ref, "start")
	var e: Dictionary = st.find_entity(ref)
	if e.is_empty():
		return lines
	for m in of(st, ref):
		if bool(m.get("away", false)):
			m.erase("away")
			lines.append("%s riappare (%s)" % [e.name, m.name])
		if bool(m.get("life", false)) and int(e.hp) <= 0 and not st.is_dead(e):
			st.change_hp(ref, 1)
			lines.append("%s torna a 1 PF (%s)" % [e.name, m.name])
		if int(e.hp) <= 0:
			continue
		if int(m.get("heal", 0)) > 0 and int(e.hp) < int(e.hp_max):
			st.change_hp(ref, int(m.heal))
			lines.append("%s recupera %d PF (%s)" % [e.name, int(m.heal), m.name])
		if int(m.get("temp", 0)) > int(e.get("hp_temp", 0)):
			st.give_temp_hp(ref, int(m.temp))
			lines.append("%s ha %d PF temporanei (%s)" % [e.name, int(m.temp), m.name])
		if m.has("daze"):
			lines.append("%s, inizio del turno:" % m.name)
			m["noact"] = not Actions._save(st, ref, "SAG", int(m.daze.dc), "", false, "", str(m.name), lines, 0)
			if bool(m.noact):
				lines.append("   %s spreca l'azione" % e.name)
		if bool(m.get("confuse", false)):
			var d: int = st.rng.randi_range(1, 10)
			m["noact"] = d <= 6
			lines.append("%s è confuso (d10: %d): %s" % [e.name, d, "vaga a caso e non agisce" if d == 1 else (
				"non si muove e non agisce" if d <= 6 else ("attacca una creatura a caso vicino a sé" if d <= 8 else "agisce normalmente"))])
	return lines + _dots(st, ref, "start")


## Burning, poison and the like: damage at the right moment, then the save
## that may stop it.
static func _dots(st, ref: String, when: String) -> Array:
	var lines: Array = []
	for m in all(st).duplicate():
		if not m.has("dot") or not all(st).has(m):
			continue
		var d: Dictionary = m.dot
		if not ((str(m.on) == ref and str(d.when) == when) or (str(d.when) == "mine" and when == "start" and str(m.by) == ref)):
			continue
		var on := str(m.on)
		var e: Dictionary = st.find_entity(on)
		if e.is_empty() or (int(e.hp) <= 0 and not st.is_pc(on)):
			continue
		# one that began during this very turn waits for the next
		if bool(d.get("fresh", false)):
			d.fresh = false
			if when == "end":
				continue
		var r := Actions.roll(st.rng, str(d.dmg))
		lines.append("%s:" % m.name)
		Actions._apply_damage(st, on, int(r.total), str(d.type), lines, str(d.dmg))
		var over := int(d.n) == 1
		d.n = maxi(0, int(d.n) - 1)
		if not over and str(d.save) != "":
			over = Actions._save(st, on, str(d.save), int(d.dc), "", false, "", str(m.name), lines, 0)
		if over:
			drop(st, of(st, on).filter(func(x): return str(x.by) == str(m.by) and str(x.name) == str(m.name)))
			lines.append("   %s: finito" % m.name)
	return lines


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
			continue
		if str(rep.get("fail", "")) != "":
			var hurts := str(rep.fail).split(":")
			Actions._apply_damage(st, ref, int(Actions.roll(st.rng, hurts[0]).total), hurts[1], lines, hurts[0])
		if str(rep.get("then", "")) != "":
			var worse: Dictionary = m.duplicate()
			worse.erase("rep")
			worse.cond = str(rep.then)
			drop(st, same)
			if not Actions.has_cond(e, worse.cond):
				st.toggle_condition(ref, worse.cond)
				lines.append("   %s ora è %s" % [e.name, str(worse.cond).to_lower()])
				add(st, worse)
	for m in of(st, ref):
		if bool(m.get("blink", false)) and st.rng.randi_range(1, 6) >= 4:
			m["away"] = true
			lines.append("%s svanisce fino al suo prossimo turno (%s)" % [e.get("name", "?"), m.name])
	return lines + _dots(st, ref, "end") + _tick(st, ref, "end")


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
