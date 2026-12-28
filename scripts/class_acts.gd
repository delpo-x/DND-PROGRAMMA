class_name ClassActs
## Class features as buttons: they pay their own uses, roll what has to be
## rolled and leave their mark, so nobody has to remember the sums.
## Every one is an ordinary action of Actions; "cl=key" in the flags means that
## `use` below does the work.

## Animals to turn into: [key, name, highest challenge a druid needs (level),
##  Armour Class, hit points, speed in metres, attacks [name, bonus, dice, type, blows]]
const FORMS := [
	["wolf", "Lupo", 2, 12, 11, 12, ["Morso", 4, "1d6+2", "Perforante", 1]],
	["spider", "Ragno gigante", 8, 14, 26, 9, ["Morso", 5, "1d8+3", "Perforante", 1]],
	["bear", "Orso bruno", 8, 11, 22, 12, ["Artigli e morso", 5, "1d8+3", "Tagliente", 2]],
	["lion", "Leone", 8, 12, 22, 15, ["Squarcio", 5, "1d8+3", "Tagliente", 2]],
	["direwolf", "Lupo crudele", 8, 14, 22, 15, ["Morso", 5, "1d10+3", "Perforante", 1]],
	["polar", "Orso polare", 9, 12, 42, 12, ["Squarcio", 7, "1d8+5", "Tagliente", 2]],
	["elephant", "Elefante", 12, 12, 76, 12, ["Incornata", 8, "2d8+6", "Perforante", 2]],
	["croc", "Coccodrillo gigante", 15, 14, 85, 9, ["Morso", 8, "3d10+5", "Perforante", 1]],
	["ape", "Scimmione gigante", 99, 12, 168, 12, ["Pugno", 9, "3d10+6", "Contundente", 2]],
	["rex", "Tirannosauro", 99, 13, 136, 15, ["Morso", 10, "4d12+7", "Perforante", 1]],
]


static func forms() -> Array:
	return FORMS.map(func(f): return [f[0], f[1]])


static func form(key: String) -> Array:
	for f in FORMS:
		if str(f[0]) == key:
			return f
	return []


static func _left(e: Dictionary, key: String) -> int:
	for r in Rules.resources(e):
		if str(r.key) == key:
			return int(r.max) - int(r.used)
	return 0


static func _dc(e: Dictionary, ab: String) -> int:
	return 8 + int(e.get("prof", 2)) + Rules.mod(e.get("ab", {}).get(ab, 10))


## The last creature `ref` struck this turn: {on, crit, weapon} or {}.
static func last_hit(st, ref: String) -> Dictionary:
	var h: Dictionary = st.ini().get("last_hit", {})
	return h if str(h.get("by", "")) == ref and int(st.find_entity(str(h.get("on", ""))).get("hp", 0)) > 0 else {}


## Features offered now, from the class levels and the uses left. `known`: the
## attacks and spells already in the list.
static func list(st, id: String, known: Array) -> Array:
	var e: Dictionary = st.find_entity(id)
	var out: Array = []
	var add := func(name: String, flags: String, cast: String, note: String, more := {}):
		var a := Actions.blank_action()
		a.merge({"name": name, "group": "Speciali", "mode": "effect", "dmg": "", "half": false, "flags": flags, "note": note, "cast": cast, "dc": 10}, true)
		a.merge(more, true)
		out.append(a)
	if int(e.get("berries", 0)) > 0:
		add.call("Mangia una bacca", "me cl=berry", "B", "1 PF. Ne restano %d" % int(e.berries))
	if Actions.has_cond(e, "Afferrato"):
		add.call("Liberati dalla presa", "me cl=escape", "A", "Atletica o Acrobazia, la migliore, contro la CD di chi ti tiene")
	if not st.is_pc(id):
		return out
	var ab: Dictionary = e.get("ab", {})
	var lv := func(words: Array) -> int: return Actions.class_level(e, words)
	var turn: bool = bool(st.ini().active)
	var hit := last_hit(st, id)
	if Marks.has(st, id, "form"):
		add.call("Torna te stesso", "me cl=unshape", "B", "Lasci la forma animale")
	# fighter
	var n: int = lv.call(["guerrier", "fighter"])
	if n > 0 and _left(e, "secondwind") > 0:
		add.call("Recuperare energie", "me", "B", "", {"mode": "heal", "dmg": "1d10+%d" % n, "res": "secondwind"})
	if turn and n >= 2 and _left(e, "surge") > 0 and bool(Actions.economy(st, id).action):
		add.call("Azione impetuosa", "me cl=surge", "0", "Un'altra azione, adesso", {"res": "surge"})
	# barbarian
	if turn and lv.call(["barbar"]) >= 2 and not Marks.of(st, id).any(func(m): return str(m.name) == "Attacco spericolato"):
		add.call("Attacco spericolato", "me cl=reckless", "0", "Vantaggio ai tuoi attacchi con la Forza; chi ti attacca ha vantaggio fino al tuo prossimo turno")
	# monk
	n = lv.call(["monac", "monk"])
	if n >= 2 and _left(e, "focus") > 0:
		for a in known:
			var nm := Actions.norm(str(a.name))
			if str(a.group) == "Attacchi" and str(a.mode) == "attack" and (nm.contains("senz") or nm.contains("pugn") and not nm.contains("pugnal") or nm.contains("unarmed")):
				var b: Dictionary = a.duplicate(true)
				b.merge({"name": "Raffica di colpi", "group": "Speciali", "cast": "B", "times": 3 if n >= 10 else 2, "targets": 1, "res": "focus", "note": "", "mastery": ""}, true)
				out.append(b)
				break
		add.call("Passo del vento", "me cl=wind", "B", "Scatto e Disimpegno insieme", {"res": "focus"})
		if n >= 5 and not hit.is_empty() and bool(hit.weapon) and not st.turn_flag("stun", id):
			add.call("Colpo stordente", "foe cl=stun t=start", "0", "Su chi hai appena colpito", {"mode": "save", "save": "COS", "dc": _dc(e, "SAG"), "cond": "Stordito", "res": "focus", "on": str(hit.on), "ranged": true})
	# paladin
	if _left(e, "layhands") > 0:
		add.call("Imposizione delle mani", "cl=lay", "B", "Cura quanto manca, fino a %d PF. A chi è avvelenato toglie il veleno per 5" % _left(e, "layhands"), {"near": true, "friendly": true})
	# bard
	n = lv.call(["bard"])
	if n > 0 and _left(e, "bardic") > 0:
		add.call("Ispirazione bardica", "m=inspired", "B", "Si spende da sola quando serve a colpire o a superare un tiro salvezza",
			{"res": "bardic", "range": [18.0, 18.0], "ranged": true, "die": "1d%d" % (12 if n >= 15 else (10 if n >= 10 else (8 if n >= 5 else 6)))})
	# cleric, paladin
	n = lv.call(["chieric", "cleric"])
	if n >= 2 and _left(e, "channel") > 0:
		var dice := "%dd8" % (1 + int(n >= 7) + int(n >= 13) + int(n >= 18)) + ("%+d" % Rules.mod(ab.get("SAG", 10)))
		add.call("Scintilla divina: cura", "", "A", "", {"mode": "heal", "dmg": dice, "res": "channel", "range": [9.0, 9.0], "ranged": true})
		add.call("Scintilla divina: danno", "foe", "A", "", {"mode": "save", "save": "COS", "dc": _dc(e, "SAG"), "dmg": dice, "type": "Radioso", "half": true, "res": "channel", "range": [9.0, 9.0], "ranged": true})
		add.call("Scacciare non morti", "foes only=mort wake self", "A", "I non morti entro 9 m che falliscono scappano e non agiscono", {"mode": "save", "save": "SAG", "dc": _dc(e, "SAG"),
			"cond": "Spaventato, Incapacitato", "targets": 0, "area": "circle9", "res": "channel"})
	# druid
	if _left(e, "wildshape") > 0 and not Marks.has(st, id, "form"):
		add.call("Forma selvatica", "me cl=shape", "B", "PF temporanei pari al livello da druido, attacchi e CA dell'animale", {"res": "wildshape", "pick": "form"})
	# sorcerer
	if _left(e, "innate") > 0 and not Marks.of(st, id).any(func(m): return str(m.name) == "Stregoneria innata"):
		add.call("Stregoneria innata", "m=innate me", "B", "Vantaggio agli attacchi con gli incantesimi e CD +1 per tutto il combattimento", {"res": "innate"})
	if turn and LevelUp.has_feat(e, "Metamagia: Incantesimo rapido") and _left(e, "sorcery") >= 2 and not st.turn_flag("quickened", id):
		add.call("Incantesimo rapido", "me cl=quicken", "0", "2 punti: il prossimo incantesimo costa l'azione bonus")
	# rogue
	if turn and lv.call(["ladr", "rogue"]) >= 3 and int(st.ini().get("moved", {}).get(id, 0)) == 0:
		add.call("Mira ferma", "me cl=aim", "B", "Vantaggio al prossimo attacco, ma non ti muovi in questo turno")
	# ranger
	if _left(e, "favored") > 0:
		for a in known:
			if Spells.flag(str(a.flags), "m") == "mark" and not a.has("spell"):
				var b: Dictionary = a.duplicate(true)
				b.merge({"name": "%s (gratis)" % a.name, "group": "Speciali", "lvl": -1, "res": "favored", "spell": a.name}, true)
				out.append(b)
				break
	if turn and not Actions.has_cond(e, "Invisibile"):
		add.call("Nascondersi", "me cl=hide", "B" if lv.call(["ladr", "rogue"]) >= 2 else "A", "Furtività contro CD 15: se riesce sei nascosto finché non attacchi")
	return out


## What only this module can do. The uses are already paid by Actions.resolve.
static func use(st, id: String, a: Dictionary, tg: Array, lines: Array) -> void:
	var e: Dictionary = st.find_entity(id)
	match Spells.flag(str(a.flags), "cl"):
		"berry":
			e.berries = maxi(0, int(e.berries) - 1)
			st.change_hp(id, 1)
			lines.append("   %s recupera 1 PF: %d bacche rimaste" % [e.name, int(e.berries)])
		"vigor":  # Arcane Vigor: hit dice of the sheet, one more for each slot above
			for i in 2 + maxi(0, int(a.slot) - 2):
				var t: String = st.spend_hit_die(id)
				if t != "":
					lines.append("   " + t)
		"timestop":
			lines.append("   %d turni di fila per %s" % [int(Actions.roll(st.rng, "1d4+1").total), e.name])
		"surge":
			var all: Dictionary = st.ini().get("econ", {})
			var ec: Dictionary = all.get(id, {})
			ec.merge({"action": false, "attacks": 0, "loaded": false}, true)
			all[id] = ec
			st.ini()["econ"] = all
			lines.append("   Un'altra azione!")
		"reckless":
			Marks.put(st, "reckless", id, id, "Attacco spericolato")
			Marks.put(st, "exposed", id, id, "Allo scoperto")
		"wind":
			st.set_turn_flag("dash", id)
			st.set_turn_flag("disengage", id)
			lines.append("   Ora ha %s m di movimento e nessun attacco di opportunità" % GameState._m(1.5 * st.move_left(id)))
		"stun":
			st.set_turn_flag("stun", id)
		"lay":
			for tid in tg:
				var t: Dictionary = st.find_entity(tid)
				var pool := _left(e, "layhands")
				if Actions.has_cond(t, "Avvelenato") and pool >= 5:
					st.use_resource(id, "layhands", 5)
					pool -= 5
					Actions._cure(st, tid, "cure=Avvelenato", lines)
				var n := mini(pool, int(t.hp_max) - int(t.hp))
				if n > 0:
					st.use_resource(id, "layhands", n)
					st.change_hp(tid, n)
					Actions._show(st, tid, "heal", n)
				lines.append("   %s recupera %d PF. Restano %d punti" % [t.name, maxi(0, n), pool - maxi(0, n)])
		"shape":
			_shape(st, id, form(str(a.get("picked", "wolf"))), Actions.class_level(e, ["druid"]) * (3 if LevelUp.sub_of(e, "druido") == "Circolo della Luna" else 1), "Forma selvatica", lines)
		"unshape":
			lines.append_array(Marks.drop(st, Marks.of(st, id).filter(func(m): return m.has("form"))))
		"quicken":
			st.use_resource(id, "sorcery", 2)
			st.set_turn_flag("quickened", id)
			lines.append("   Il prossimo incantesimo costa l'azione bonus")
		"aim":
			Marks.put(st, "steady", id, id, "Mira ferma")
			st._spend_move(id, 99)
		"hide":
			_check(st, id, ["furtivita"], 15, "Nascondersi", lines, func():
				st.set_condition(id, "Invisibile", true)
				Marks.add(st, {"on": id, "by": id, "name": "Nascosto", "cond": "Invisibile", "fragile": true})
				lines.append("   %s è nascosto" % e.name))
		"escape":
			var dc := 12
			for m in Marks.of(st, id):
				if str(m.get("cond", "")) == "Afferrato" and m.has("dc"):
					dc = int(m.dc)
			_check(st, id, ["atletica", "acrobazia"], dc, "Liberarsi dalla presa", lines, func():
				Actions._cure(st, id, "cure=Afferrato", lines))


static func _check(st, id: String, skills: Array, dc: int, why: String, lines: Array, then: Callable) -> void:
	var e: Dictionary = st.find_entity(id)
	var plus := int(e.get("init_mod", 0))
	if st.is_pc(id):
		plus = -99
		for s in skills:
			plus = maxi(plus, Rules.skill_mod(e, s))
	var dice := [{"s": 20, "v": st.rng.randi_range(1, 20)}]
	var more := Marks.on_roll(st, id, "Prova", {"reason": Rules.skill_name(skills[0])}, dice)
	var best := 0
	for d in dice:
		best = maxi(best, int(d.v))
	var tot := best + plus + int(more.n)
	st.add_roll({"who": e.name, "who_id": id, "who_type": Actions._who_type(st, id), "kind": "Prova", "dice": dice, "mod": plus + int(more.n), "dc": dc,
		"reason": why, "formula": "1d20%+d" % plus}, false)
	lines.append("   %d vs CD %d, %s" % [tot, dc, "riuscito" if tot >= dc else "fallito"])
	if tot >= dc:
		then.call()


## Animal form: temporary hit points, its Armour Class, speed and attacks.
static func _shape(st, id: String, f: Array, temp: int, spell: String, lines: Array) -> void:
	if f.is_empty():
		return
	st.give_temp_hp(id, temp)
	Marks.add(st, {"on": id, "by": id, "name": "%s: %s" % [spell, f[1]], "form": f[0], "ac_min": int(f[3])})
	lines.append("   %s diventa %s: %d PF temporanei, CA almeno %d" % [st.find_entity(id).name, str(f[1]).to_lower(), temp, int(f[3])])


## The attacks of whoever has an animal form, instead of their own.
static func beast_attacks(st, id: String) -> Array:
	for m in Marks.of(st, id):
		if m.has("form"):
			var f := form(str(m.form))
			if f.is_empty():
				continue
			var a := Actions.blank_action()
			a.merge({"name": "%s (%s)" % [f[6][0], str(f[1]).to_lower()], "group": "Attacchi", "bonus": int(f[6][1]), "dmg": f[6][2], "type": f[6][3], "half": false,
				"times": int(f[6][4]), "reach": 1.5}, true)
			return [a]
	return []


## Called at every hit: remembers who was struck, for what comes after a hit.
static func on_hit(st, id: String, tid: String, a: Dictionary, crit: bool, _opts: Dictionary, _lines: Array) -> int:
	st.ini()["last_hit"] = {"by": id, "on": tid, "crit": crit, "weapon": str(a.get("group", "")) in ["Attacchi", "Speciali"] or a.has("spell_weapon")}
	return 0


## What is worth doing right after a hit: [{name, on}] among `acts`.
static func follow_ups(st, id: String, acts: Array) -> Array:
	var hit := last_hit(st, id)
	var out: Array = []
	if hit.is_empty() or not bool(hit.weapon):
		return out
	for a in acts:
		var after := str(a.name) == "Colpo stordente" or (Actions.norm(str(a.note)).contains("dopo un colpo") or _smite(a))
		if after and Actions.action_cost(st, id, a) != "" and (int(a.lvl) < 1 or free_slot(st.find_entity(id), int(a.lvl)) > 0):
			out.append({"name": str(a.name), "on": str(hit.on)})
	return out


static func _smite(a: Dictionary) -> bool:
	var sp := Spells.find(str(a.name))
	return not sp.is_empty() and str(sp[13]) == "B" and str(sp[0]).contains("smite")


## The lowest slot of that level or higher still free, 0 for none.
static func free_slot(e: Dictionary, lvl: int) -> int:
	var mx: Array = e.get("slots_max", [])
	var used: Array = e.get("slots_used", [])
	for i in range(maxi(0, lvl - 1), mini(9, mx.size())):
		if int(mx[i]) > int(used[i] if i < used.size() else 0):
			return i + 1
	return 0


static func turn_start(st, _ref: String) -> Array:
	st.ini().erase("last_hit")
	return []


static func turn_end(_st, _ref: String) -> Array:
	return []


## Short rest: the wizard's Arcane Recovery and the sorcerer's points come back
## by themselves. Returns the lines to tell.
static func short_rest(st, ch: Dictionary) -> Array:
	var out: Array = []
	var n := Actions.class_level(ch, ["mago", "wizard"])
	if n > 0 and _left(ch, "arcane") > 0:
		var left := ceili(n / 2.0)
		var back: Array = []
		for i in range(4, -1, -1):
			while left >= i + 1 and int(ch.get("slots_used", [0, 0, 0, 0, 0])[i]) > 0:
				ch.slots_used[i] = int(ch.slots_used[i]) - 1
				left -= i + 1
				back.append("%d°" % (i + 1))
		if not back.is_empty():
			st.use_resource(str(ch.id), "arcane", 1)
			out.append("%s: Recupero arcano, slot di %s" % [ch.name, ", ".join(back)])
	return out
