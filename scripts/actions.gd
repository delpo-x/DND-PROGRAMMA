class_name Actions
extends RefCounted
## Combat actions: what a combatant can do on its turn (weapon attacks, spells,
## special abilities) and their resolution with real dice and every effect:
## hit against AC, critical hits, saving throws, half damage, damage defenses,
## conditions, spell slots, concentration (and the check when hurt), healing.
##
## An action is a Dictionary:
##   name, group ("Attacchi", "Incantesimi", "Speciali", "Personalizzata")
##   mode: "attack" (d20 + bonus vs AC), "save" (targets roll vs dc),
##         "auto" (always hits, e.g. Magic Missile, Divine Smite),
##         "heal", "effect" (only a condition or a note)
##   bonus, dc, save (ability id: FOR DES COS INT SAG CAR)
##   dmg ("2d6+3"), type (damage type), dmg2, type2 (second damage)
##   half (half damage on a successful save), cond ("Prono, Incapacitato")
##   times (attack rolls, darts or rays), targets (how many; 0 = area)
##   lvl (-1 not a spell, 0 cantrip, 1-9), upcast (dice per higher slot level)
##   up_times / up_targets (a higher slot adds a ray / a target)
##   conc (concentration), ranged, drain (heals half the damage dealt)
##   hit_save {save, dc, cond} (a hit also forces a save), note
##   mastery (weapon mastery the actor may use), cast (A, B, R, L: see Spells),
##   area ("circle6"), flags (those of the Spells table), spell (its name when
##   the action is a spell already cast, used again)

const ABILITY_NAMES := {"FOR": "Forza", "DES": "Destrezza", "COS": "Costituzione",
	"INT": "Intelligenza", "SAG": "Saggezza", "CAR": "Carisma"}

## Words of the damage types as they appear in stat blocks (plural too).
const TYPE_WORDS := [["acid", "Acido"], ["contundent", "Contundente"], ["forza", "Forza"], ["fredd", "Freddo"],
	["fulmin", "Fulmine"], ["fuoc", "Fuoco"], ["necrotic", "Necrotico"], ["perforant", "Perforante"],
	["psichic", "Psichico"], ["radios", "Radioso"], ["taglient", "Tagliente"], ["tuon", "Tuono"], ["velen", "Veleno"]]

## Damage type of a weapon from its name.
const WEAPON_TYPES := [
	["Tagliente", ["spad", "scimitarr", "ascia", "falc", "alabard", "squarci", "artigl", "lama", "frust", "sciabol"]],
	["Perforante", ["mors", "lancia", "pugnal", "arco", "balestr", "frecc", "dard", "giavellott", "stocc", "tridente", "picc", "corno", "pungigl", "zanne", "pistol", "moschett"]],
	["Contundente", ["presa", "pseudopod", "mazz", "randell", "martell", "schiant", "bastone", "pugno", "fionda", "clava", "maglio", "coda", "senz'armi", "calci"]]]

const RANGED_WORDS := ["arco", "balestr", "fionda", "pistol", "moschett", "giavellott", "dard", "lancio", "rete"]

## Conditions that a hit or a failed save can impose, by the word used in stat blocks.
const COND_WORDS := [["paralizzat", "Paralizzato"], ["trattenut", "Trattenuto"], ["pron", "Prono"], ["afferrat", "Afferrato"],
	["avvelenat", "Avvelenato"], ["spaventat", "Spaventato"], ["accecat", "Accecato"], ["stordit", "Stordito"],
	["affascinat", "Affascinato"], ["incapacitat", "Incapacitato"], ["assordat", "Assordato"], ["pietrificat", "Pietrificato"]]

static var _re_attack := RegEx.create_from_string("(?i)([a-zà-ù' ]+?)\\s*\\+(\\d+)\\s*(?:\\([^)]*\\))?\\s*,\\s*(\\d+d\\d+(?:\\s*[+-]\\s*\\d+)?)(?:\\s+(acid\\w*|contundent\\w*|forza|fredd\\w*|fulmin\\w*|fuoco|necrotic\\w*|perforant\\w*|psichic\\w*|radios\\w*|taglient\\w*|tuono|velen\\w*))?(?:\\s*\\+\\s*(\\d+d\\d+)\\s+([a-zà-ù]+))?")
static var _re_save := RegEx.create_from_string("TS (For|Des|Cos|Int|Sag|Car) CD (\\d+)(?!\\s*\\+)")
static var _re_dice := RegEx.create_from_string("(\\d+)d(\\d+)(?:\\s*([+-])\\s*(\\d+))?")
static var _re_reach := RegEx.create_from_string("(?i)(?:portata|reach) (\\d+(?:[.,]\\d+)?) ?(m|ft)")
static var _re_multi := RegEx.create_from_string("(?i)\\b(due|tre|quattro) attacchi")
static var _re_spell_dc := RegEx.create_from_string("(?i)incantesimi[^.]*?CD (\\d+)")
static var _re_terms := RegEx.create_from_string("([+-]?)(\\d+)(?:d(\\d+))?")
static var _re_cap := RegEx.create_from_string("([A-ZÀ-Ù][a-zà-ù' ]*)\\s*$")
static var _re_recharge := RegEx.create_from_string("\\(([^)]*ricarica[^)]*)\\)")


# ----------------------------------------------------------------- helpers
static func norm(s: String) -> String:
	var t := s.to_lower().strip_edges()
	for p in [["à", "a"], ["è", "e"], ["é", "e"], ["ì", "i"], ["ò", "o"], ["ù", "u"], ["’", "'"]]:
		t = t.replace(p[0], p[1])
	return t


static func type_of_word(w: String) -> String:
	var t := norm(w)
	if t == "":
		return ""
	for p in TYPE_WORDS:
		if t.begins_with(p[0]):
			return p[1]
	return ""


static func weapon_type(name: String) -> String:
	var known := Weapons.find(name)
	if not known.is_empty():
		return str(known[1])
	var t := norm(name)
	for g in WEAPON_TYPES:
		for w in g[1]:
			if t.contains(w):
				return g[0]
	return ""


static func is_ranged(name: String) -> bool:
	var t := norm(name)
	for w in RANGED_WORDS:
		if t.contains(w):
			return true
	return false


static func cond_of_word(text: String) -> String:
	var t := norm(text)
	for p in COND_WORDS:
		if t.contains(p[0]):
			return p[1]
	return ""


static func has_cond(e: Dictionary, cond: String) -> bool:
	for p in str(e.get("conditions", "")).split(","):
		if p.strip_edges().to_lower() == cond.to_lower():
			return true
	return false


## "2d6+3" -> {dice: [[2, 6]], mod: 3}. Several terms are allowed ("1d8+1d6+2").
static func parse_dice(s: String) -> Dictionary:
	var out := {"dice": [], "mod": 0}
	var txt := s.replace(" ", "").to_lower()
	for m in _re_terms.search_all(txt):
		var sign := -1 if m.get_string(1) == "-" else 1
		if m.get_string(3) != "":
			out.dice.append([mini(int(m.get_string(2)), 100), maxi(1, int(m.get_string(3)))])
		else:
			out.mod += sign * int(m.get_string(2))
	return out


## Adds `extra` dice (e.g. "1d6") `times` times to `base` ("8d6" + 2x"1d6" = "10d6").
static func add_dice(base: String, extra: String, times: int) -> String:
	if extra == "" or times <= 0:
		return base
	var b := parse_dice(base)
	var e := parse_dice(extra)
	for d in e.dice:
		var merged := false
		for bd in b.dice:
			if int(bd[1]) == int(d[1]):
				bd[0] = int(bd[0]) + int(d[0]) * times
				merged = true
		if not merged:
			b.dice.append([int(d[0]) * times, int(d[1])])
	b.mod += int(e.mod) * times
	return dice_text(b)


static func dice_text(p: Dictionary) -> String:
	var parts: Array = []
	for d in p.dice:
		parts.append("%dd%d" % [int(d[0]), int(d[1])])
	var s := "+".join(parts)
	if int(p.mod) != 0 or s == "":
		s += ("%+d" % int(p.mod)) if s != "" else str(int(p.mod))
	return s


## Rolls a formula; `crit` doubles the dice. Returns {total, dice: [{s, v}], mod}.
static func roll(rng: RandomNumberGenerator, formula: String, crit := false) -> Dictionary:
	var p := parse_dice(formula)
	var dice: Array = []
	var total := int(p.mod)
	for d in p.dice:
		var n := int(d[0]) * (2 if crit else 1)
		for i in n:
			var v := rng.randi_range(1, int(d[1]))
			dice.append({"s": int(d[1]), "v": v})
			total += v
	return {"total": maxi(0, total), "dice": dice, "mod": int(p.mod)}


# ----------------------------------------------------------- action lists
static func blank_action() -> Dictionary:
	return {"name": "Azione personalizzata", "group": "Personalizzata", "mode": "attack", "bonus": 4, "dc": 13,
		"save": "DES", "dmg": "1d6+2", "type": "", "dmg2": "", "type2": "", "half": true, "cond": "",
		"times": 1, "targets": 1, "lvl": -1, "upcast": "", "up_times": false, "up_targets": false,
		"conc": false, "ranged": false, "drain": false, "hit_save": {}, "note": "", "spell_idx": -1,
		"reach": 0.0, "range": [], "thrown": false, "props": "", "contest": false,
		"mastery": "", "cast": "", "area": "", "flags": "", "pick": ""}


static func find_spell(name: String) -> Array:
	return Spells.find(name)


## Action of a spell, for a caster of `level` with spell attack bonus `atk`,
## save DC `dc` and spellcasting ability modifier `ab_mod`.
static func spell_action(sp: Array, shown_name: String, level: int, atk: int, dc: int, ab_mod: int) -> Dictionary:
	var a := blank_action()
	var flags := str(sp[11]).split(" ", false)
	a.flags = str(sp[11])
	a.name = shown_name
	a.group = "Incantesimi"
	a.lvl = int(sp[1])
	a.mode = str(sp[2])
	a.save = str(sp[3]) if str(sp[3]) != "" else "DES"
	a.dmg = str(sp[4])
	a.type = str(sp[5])
	a.half = bool(sp[6])
	a.cond = str(sp[7])
	a.targets = int(sp[8])
	a.conc = bool(sp[9])
	a.upcast = str(sp[10])
	a.note = str(sp[12])
	a.bonus = atk
	a.dc = dc
	a.cast = str(sp[13])
	a.area = str(sp[15])
	a.ranged = not flags.has("touch")
	var far := float(sp[14])
	if far > 0.0:
		a.range = [far, far]
	a.drain = flags.has("drain")
	a.up_times = flags.has("upt")
	a.up_targets = flags.has("upn")
	if flags.has("times3"):
		a.times = 3
	var tier := 1 + int(level >= 5) + int(level >= 11) + int(level >= 17)
	if flags.has("scale") and str(a.dmg) != "":
		var p := parse_dice(a.dmg)
		for d in p.dice:
			d[0] = int(d[0]) * tier
		a.dmg = dice_text(p)
	if flags.has("beams"):
		a.times = tier
		a.targets = 0
	if flags.has("mod") and ab_mod != 0:
		a.dmg = str(a.dmg) + ("%+d" % ab_mod)
	var d2 := Spells.flag(a.flags, "d2")
	a.dmg2 = d2.get_slice(" ", 0)
	a.type2 = d2.get_slice(" ", 1) if d2 != "" else ""
	var hs := Spells.flag(a.flags, "hs")
	if hs != "":
		a.hit_save = {"save": hs.get_slice(":", 0), "dc": dc, "cond": hs.get_slice(":", 1)}
	return a


## Everything a combatant can do: weapon attacks and spells of a character,
## attacks and special abilities read from a monster's notes. A blank custom
## action is always last.
static func list_for(st, id: String) -> Array:
	var e: Dictionary = st.find_entity(id)
	var out: Array = []
	if e.is_empty():
		return [blank_action()]
	var beast := ClassActs.beast_attacks(st, id)
	if not beast.is_empty():
		out = beast
	elif st.is_pc(id):
		for at in e.get("attacks", []):
			var a := blank_action()
			a.name = str(at.name)
			a.group = "Attacchi"
			a.bonus = int(at.bonus)
			a.dmg = str(at.damage)
			a.type = weapon_type(a.name)
			a.ranged = is_ranged(a.name)
			Weapons.fill(a)
			if not Weapons.trained(e, a.name):
				a.mastery = ""
			out.append(a)
		var nums: Array = Rules.spell_numbers(e)
		var atk := int(nums[1]) if nums.size() > 0 else int(e.get("prof", 2))
		var dc := int(nums[0]) if nums.size() > 0 else 8 + int(e.get("prof", 2))
		var ab_mod := atk - int(e.get("prof", 2))
		for m in Marks.of(st, id):
			dc += int(m.get("dc", 0)) if m.has("spell_only") else 0
		var spells: Array = e.get("spells", [])
		for i in spells.size():
			var s: Dictionary = spells[i]
			var sp := find_spell(str(s.name))
			var a: Dictionary
			if sp.is_empty():
				a = blank_action()
				a.name = str(s.name)
				a.group = "Incantesimi"
				a.mode = "effect"
				a.lvl = int(s.lvl)
				a.ranged = true
				a.note = "Incantesimo non in archivio: gli effetti vanno applicati a mano (lo slot viene speso)"
			else:
				a = spell_action(sp, str(s.name), int(e.get("level", 1)), atk, dc, ab_mod)
				a.lvl = maxi(int(s.lvl), int(sp[1])) if int(sp[1]) > 0 else 0
				a.pick = Spells.flag(a.flags, "pick")
				var held := Marks.again(st, id, a.name)
				if str(held.get("cast", "")) == "0" and Zones.has(st, id, a.name):
					continue  # the area on the map strikes by itself
				_go_on(a, held)
			a.spell_idx = i
			if str(a.flags).split(" ").has("weapon"):
				out.append_array(_true_strike(e, a, out, atk, ab_mod))
				continue
			out.append(a)
		_clubs(st, id, out, atk, ab_mod)
		out.append_array(bare_hands(e))
	else:
		out.append_array(parse_monster(str(e.get("notes", ""))))
	out.append_array(ClassActs.list(st, id, out))
	out.append_array(basic_actions(st, id))
	out.append(blank_action())
	return out


## True Strike: one entry for each weapon on the sheet, with the spellcasting
## ability instead of the weapon's own.
static func _true_strike(e: Dictionary, a: Dictionary, known: Array, atk: int, ab_mod: int) -> Array:
	var out: Array = []
	var lv := int(e.get("level", 1))
	for w in known:
		if str(w.group) != "Attacchi" or out.size() >= 3:
			continue
		var b: Dictionary = w.duplicate(true)
		b.merge({"name": "%s: %s" % [a.name, w.name], "group": "Incantesimi", "lvl": 0, "cast": "A", "spell_idx": a.spell_idx, "spell_weapon": true,
			"bonus": atk, "dmg": _with_mod(without_mod(e, w, str(w.dmg)), ab_mod), "flags": "", "note": "", "pick": ""}, true)
		if lv >= 5:
			b.dmg2 = "%dd6" % (1 + int(lv >= 11) + int(lv >= 17))
			b.type2 = "Radioso"
		out.append(b)
	return out if not out.is_empty() else [a]


static func _with_mod(dmg: String, m: int) -> String:
	var p := parse_dice(dmg)
	p.mod = int(p.mod) + m
	return dice_text(p)


## Shillelagh: club and staff strike with the spellcasting ability.
static func _clubs(st, id: String, list: Array, atk: int, ab_mod: int) -> void:
	if not Marks.has(st, id, "club"):
		return
	var lv := int(st.find_entity(id).get("level", 1))
	var die := "2d6" if lv >= 17 else ("1d12" if lv >= 11 else ("1d10" if lv >= 5 else "1d8"))
	for a in list:
		var n := norm(str(a.name))
		if str(a.group) == "Attacchi" and (n.contains("baston") or n.contains("randell") or n.contains("clava")):
			a.bonus = maxi(int(a.bonus), atk)
			a.dmg = _with_mod(die, ab_mod)
			a.note = "Shillelagh"


## What anybody can do instead of attacking (PHB 2024): Dodge, Help, first aid
## to a dying friend; and the barbarian's Rage.
static func basic_actions(st, id: String) -> Array:
	var e: Dictionary = st.find_entity(id)
	var out: Array = []
	var add := func(name: String, group: String, flags: String, note: String, more := {}):
		var a := blank_action()
		a.merge({"name": name, "group": group, "mode": "effect", "dmg": "", "half": false, "flags": flags, "note": note}, true)
		a.merge(more, true)
		out.append(a)
	if st.is_pc(id):
		if Marks.raging(st, id):
			add.call("Ira: prolunga", "Speciali", "m=rage me", "Azione bonus. Se attacchi un nemico l'Ira si prolunga da sola", {"cast": "B"})
		elif Rules.resources(e).any(func(r): return str(r.key) == "rage" and int(r.used) < int(r.max)):
			add.call("Ira", "Speciali", "m=rage me", "La Furia del barbaro, azione bonus: metà danni contundenti, perforanti e taglienti, +%d ai danni con la Forza, vantaggio ai TS su Forza. Niente incantesimi. Non con un'armatura pesante. Dura fino alla fine del tuo prossimo turno, e si prolunga se attacchi un nemico" % rage_damage(e), {"cast": "B", "res": "rage"})
	add.call("Schivata", "Azioni", "m=dodge me", "Fino al tuo prossimo turno chi ti attacca ha svantaggio e tu hai vantaggio ai TS su Destrezza"
		+ (". Se hai già usato l'azione: azione bonus e 1 punto focus" if class_level(e, ["monac", "monk"]) >= 2 else ""))
	add.call("Aiuto", "Azioni", "m=help foe", "Distrai un nemico entro 1,5 m: il prossimo attacco di un tuo compagno contro di lui ha vantaggio", {"near": true})
	if st.is_pc(id) and st.characters().any(func(c): return str(c.id) != id and int(c.hp) <= 0 and not st.is_dead(c) and int(c.get("death_ok", 0)) < 3):
		add.call("Soccorri", "Azioni", "medic", "Stabilizzi un compagno a terra entro 1,5 m: prova di Medicina CD 10", {"near": true})
	return out


static func rage_damage(e: Dictionary) -> int:
	var lv := class_level(e, ["barbar"])
	return 2 + int(lv >= 9) + int(lv >= 16)


## Levels in a class, also in "Guerriero 3 / Ladro 2"; 0 without that class.
static func class_level(e: Dictionary, words: Array) -> int:
	var cls := norm(str(e.get("cls", "")))
	for w in words:
		if cls.contains(w):
			var m := RegEx.create_from_string(w + "[a-z]*\\s*(\\d+)").search(cls)
			return int(m.get_string(1)) if m else int(e.get("level", 1))
	return 0


## A weapon or unarmed attack made with Strength: Rage adds its damage. Left
## alone when the sheet already has an entry for it ("Ascia (Ira)").
static func uses_strength(e: Dictionary, a: Dictionary) -> bool:
	if str(a.get("group", "")) != "Attacchi":
		return false
	for w in norm(str(a.name)).replace("(", " ").replace(")", " ").split(" ", false):
		if w in ["ira", "furia", "rage"]:
			return false
	var ab: Dictionary = e.get("ab", {})
	if str(a.get("props", "")).contains("finesse"):
		return int(ab.get("FOR", 10)) >= int(ab.get("DES", 10))
	return float(a.get("reach", 0.0)) > 0.0 or not bool(a.get("ranged", false))


## A spell the caster is holding becomes "use it again": no slot, its own
## cost in the turn, the dice of the slot it was cast with.
static func _go_on(a: Dictionary, held: Dictionary) -> void:
	if held.is_empty():
		return
	a["spell"] = a.name
	a.name = "%s (continua)" % a.name
	a.lvl = -1
	a.conc = false
	a.cast = str(held.cast)
	a.dmg = str(held.dmg)
	if Spells.flag(a.flags, "next") != "":
		a.mode = "auto"
		a.dmg = Spells.flag(a.flags, "next")


## What anybody can do without a weapon (PHB 2024, unarmed strike): hit, grab
## or knock down. Each takes the place of one attack.
static func bare_hands(e: Dictionary) -> Array:
	var str_mod := Rules.mod(e.get("ab", {}).get("FOR", 10))
	var prof := int(e.get("prof", 2))
	var out: Array = []
	var has := false
	for at in e.get("attacks", []):
		var n := norm(str(at.name))
		has = has or n.contains("senz'arm") or n.contains("pugn") and not n.contains("pugnal") or n.contains("unarmed")
	if not has:
		var a := blank_action()
		a.name = "Colpo senz'armi"
		a.group = "Attacchi"
		a.bonus = str_mod + prof
		a.dmg = str(maxi(1, 1 + str_mod))
		a.type = "Contundente"
		out.append(a)
	for m in [["Afferrare", "Afferrato", "Fino a una taglia più grande di te, con una mano libera"], ["Spingere a terra", "Prono", "Fino a una taglia più grande di te"]]:
		var a := blank_action()
		a.name = m[0]
		a.group = "Attacchi"
		a.mode = "save"
		a.save = "FOR"
		a.contest = true  # the target uses the better of Strength and Dexterity
		a.dc = 8 + str_mod + prof
		a.dmg = ""
		a.half = false
		a.cond = m[1]
		a.note = m[2]
		out.append(a)
	return out


## Attacks and abilities written in a monster's notes, in the style of the
## ready-made stat blocks: "Scimitarra +4, 1d6+2; arco corto +4, 1d6+2",
## "Soffio di fuoco (ricarica 5-6): cono 4,5 m, 7d6, TS Des CD 13",
## "Artigli +4, 1d4+2: TS Cos CD 10 o paralizzato".
static func parse_monster(notes: String) -> Array:
	var out: Array = []
	var multi := 1
	var mm := _re_multi.search(notes)
	if mm:
		multi = int({"due": 2, "tre": 3, "quattro": 4}[mm.get_string(1).to_lower()])
	# "spadone +5, 2d6+3 o balestra +3, 2d10+1" are two attacks to choose from
	var either := RegEx.create_from_string("(?<=\\d) (?:o|e) (?=[^,;.:+\\d]{3,30} \\+\\d+, \\d+d)")
	for seg in either.sub(notes.replace("\n", ". "), "; ", true).split(";"):
		for sent in seg.split(". "):
			var am := _re_attack.search(sent)
			if am:
				var a := blank_action()
				var nm := am.get_string(1).strip_edges()
				var times := multi
				# "Due morsi +4, ..." = two attacks of that kind
				var cnt := RegEx.create_from_string("(?i)^(due|tre|quattro) ").search(nm)
				if cnt:
					times = int({"due": 2, "tre": 3, "quattro": 4}[cnt.get_string(1).to_lower()])
				a.name = (nm.left(1).to_upper() + nm.substr(1)) if nm != "" else "Attacco"
				a.group = "Attacchi"
				a.bonus = int(am.get_string(2))
				a.dmg = am.get_string(3).replace(" ", "")
				a.type = type_of_word(am.get_string(4))
				if a.type == "":
					a.type = weapon_type(nm)
				if am.get_string(5) != "":
					a.dmg2 = am.get_string(5)
					a.type2 = type_of_word(am.get_string(6))
				Weapons.fill(a)
				a.mastery = ""
				a.thrown = false  # the master picks throw or thrust by the name
				a.ranged = is_ranged(nm) and not norm(nm).contains(" o ")
				if not a.ranged:
					a.range = []
				var rm := _re_reach.search(sent)
				if rm:
					a.reach = float(rm.get_string(1).replace(",", ".")) * (0.3 if rm.get_string(2).begins_with("f") else 1.0)
				a.times = times
				var tail := sent.substr(am.get_end())
				var sm := _re_save.search(tail)
				if sm:
					var c := cond_of_word(tail.substr(sm.get_end()))
					a.hit_save = {"save": sm.get_string(1).to_upper(), "dc": int(sm.get_string(2)), "cond": c}
				else:
					var c2 := cond_of_word(tail)
					if c2 in ["Prono", "Afferrato", "Trattenuto", "Avvelenato"]:
						a.cond = c2
						a.note = tail.strip_edges().trim_prefix(",").strip_edges().left(120)
				out.append(a)
				continue
			var sm2 := _re_save.search(sent)
			if sm2 and not sent.contains("0 PF"):
				var a := blank_action()
				var cut := sent.find("(")
				if cut < 0:
					cut = sent.find(":")
				var head := sent.left(cut) if cut >= 0 else sent
				var words := _re_cap.search(head.strip_edges())
				a.name = words.get_string(1).strip_edges() if words else head.strip_edges().left(30)
				if a.name == "":
					a.name = "Capacità speciale"
				a.group = "Speciali"
				a.mode = "save"
				a.save = sm2.get_string(1).to_upper()
				a.dc = int(sm2.get_string(2))
				var dm := _re_dice.search(sent)
				a.dmg = dm.get_string(0).replace(" ", "") if dm else ""
				a.type = ""
				for w in sent.replace(",", " ").replace(")", " ").replace(":", " ").split(" "):
					var t := type_of_word(w)
					if t != "" and t != "Forza":
						a.type = t
						break
				a.half = a.dmg != ""
				a.cond = cond_of_word(sent.substr(sm2.get_end()))
				var low := norm(sent)
				a.targets = 0 if (low.contains("cono") or low.contains("linea") or low.contains("sfera") or low.contains("cubo")) else 1
				var rec := _re_recharge.search(sent)
				a.note = (rec.get_string(1).left(1).to_upper() + rec.get_string(1).substr(1)) if rec else ""
				out.append(a)
	# monsters that cast spells: "Incantesimi CD 14: palla di fuoco e invisibilità"
	var sdc := _re_spell_dc.search(notes)
	if sdc:
		var dc := int(sdc.get_string(1))
		for sp in Spells.in_text(notes):
			var a := spell_action(sp, str(sp[0]).get_slice("|", 0), 5, dc - 8, dc, 0)
			a.lvl = -1  # no slots: uses per day are tracked by the master
			out.append(a)
	return out


# -------------------------------------------------------------- resolution
## Advantage from conditions (PHB 2024). Returns [state, reasons]:
## A melee attack with reach (portata 3 m, "reach 10 ft."): it may hit from
## farther than 1.5 m, so it is not an automatic critical on a paralysed or
## unconscious target.
static func is_reach(a: Dictionary) -> bool:
	if float(a.get("reach", 0.0)) > 0.0:
		return float(a.reach) > 1.5
	var t := (str(a.get("name", "")) + " " + str(a.get("note", ""))).to_lower()
	return t.contains("portata 3") or t.contains("portata 4") or t.contains("reach 10") or t.contains("reach 15") \
		or t.contains("lancia lunga") or t.contains("alabarda") or t.contains("falcione") or t.contains("frusta") or t.contains("picca")


## Reach in metres of a melee attack.
static func reach_m(a: Dictionary) -> float:
	var r := float(a.get("reach", 0.0))
	return r if r > 0.0 else (3.0 if is_reach(a) else 1.5)


## Normal and long range in metres written in an attack ("gittata 24/96 m",
## "range 80/320 ft."), or [] when none is written.
static func range_of(a: Dictionary) -> Array:
	var t := (str(a.get("name", "")) + " " + str(a.get("note", ""))).to_lower()
	var re := RegEx.create_from_string("(\\d+(?:[.,]\\d+)?)\\s*/\\s*(\\d+(?:[.,]\\d+)?)\\s*(m\\b|metri|ft|feet|piedi)")
	var m := re.search(t)
	if m == null:
		return a.get("range", [])
	var f := 0.3 if m.get_string(3) in ["ft", "feet", "piedi"] else 1.0
	return [float(m.get_string(1).replace(",", ".")) * f, float(m.get_string(2).replace(",", ".")) * f]


## Checks reach, range and walls on the map in play (only when both pieces are
## on it). Returns [error, extra disadvantage reasons, cover bonus, shot].
## Players get an error when the target can't be reached; monsters don't (the
## master moves them). shot: a thrown weapon used beyond its reach is ranged.
static func map_check(st, actor_id: String, a: Dictionary, tid: String) -> Array:
	var ranged := bool(a.get("ranged", false))
	var d: float = st.map_dist_m(actor_id, tid)
	if d < 0:
		return ["", [], 0, ranged]
	var t: Dictionary = st.find_entity(tid)
	var pc: bool = st.is_pc(actor_id)
	var dm := GameState._m(d)
	var me: Rect2i = st.map_rect(actor_id)
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var cov: int = st.map_cover(actor_id, tid)
	if cov == MapSight.TOTAL:
		if pc:
			return ["%s è dietro un muro: copertura totale. Spostati per vederlo." % t.name, [], 0, ranged]
		cov = 5
	var r := range_of(a)
	if not ranged:
		var reach := reach_m(a)
		if bool(a.get("thrown", false)) and d > reach + 0.01:
			ranged = true
		else:
			if r.size() == 2 and not bool(a.get("thrown", false)):
				reach = float(r[1])  # a melee spell attack made from afar
			if d > reach + 0.01:
				return ["%s è a %s m: fuori portata (%s m). Avvicinati prima." % [t.name, dm, GameState._m(reach)] if pc else "", [], cov, false]
			return ["", [], cov, false]
	var dis: Array = []
	if r.size() == 2:
		if d > float(r[1]) + 0.01:
			return ["%s è a %s m: oltre la gittata massima (%s m)." % [t.name, dm, GameState._m(r[1])] if pc else "", [], cov, true]
		if d > float(r[0]) + 0.01:
			dis.append("oltre la gittata normale (%s m)" % GameState._m(r[0]))
	# PHB: a ranged attack with an enemy within 1.5 m that can act
	for tok in mp.get("tokens", []):
		var o: Dictionary = st.find_entity(str(tok.ref))
		if o.is_empty() or str(tok.ref) == actor_id or st.friends(str(tok.ref), actor_id) or int(o.get("hp", 0)) <= 0:
			continue
		if MapPiece.gap(MapPiece.rect(st, tok), me) <= 1:
			var free := true
			for c in GameState.INCAPACITATING:
				if has_cond(o, c):
					free = false
			if free:
				dis.append("nemico a 1,5 m (%s)" % o.name)
				break
	return ["", dis, cov, true]


## Areas that start from whoever makes them; the others start where the shape
## was drawn on the map.
static func from_self(a: Dictionary) -> bool:
	if str(a.get("cast", "")) != "":
		return str(a.flags).split(" ").has("self") or a.range.is_empty()
	var t := norm(str(a.get("name", "")) + " " + str(a.get("note", "")))
	for w in ["cono", "linea di", "emanazione", "onda tonante", "parola del radioso", "soffio"]:
		if t.contains(w):
			return true
	return false


## Walls against an area. `shape` is the area its author drew on the map, if
## any. Returns {tid: cover bonus, or MapSight.TOTAL when a wall stops it}.
static func area_cover(st, actor_id: String, a: Dictionary, targets: Array, shape := {}) -> Dictionary:
	var out := {}
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var me: Rect2i = st.map_rect(actor_id)
	if mp.is_empty():
		return out
	var from := Vector2(-1, -1)
	if from_self(a):
		if me.position.x >= 0:
			from = MapPiece.center(me)
	elif not shape.is_empty() and str(shape.k) != "line":
		# an old drawing somewhere else says nothing about this spell
		var cells: Array = MapMeasure.area(str(shape.k), MapMeasure.from(shape), MapMeasure.to(shape)).cells
		if targets.all(func(t): return st.map_pos(t).x < 0 or MapPiece.caught(st.map_rect(t), cells)):
			from = MapMeasure.from(shape)
	if from.x < 0:
		return out
	for tid in targets:
		var r: Rect2i = st.map_rect(tid)
		if r.position.x < 0:
			continue
		if not MapPiece.cells(r).any(func(q): return MapSight.lit(mp, from, q)):
			out[tid] = MapSight.TOTAL
		else:
			var c := MapPiece.cover(mp, Rect2i(Vector2i(from.floor()), Vector2i.ONE), r)
			out[tid] = 0 if c == MapSight.TOTAL else c
	return out


## state 1 = advantage, -1 = disadvantage, 0 = normal.
static func auto_adv(attacker: Dictionary, target: Dictionary, ranged: bool, extra_dis := [], extra_adv := []) -> Array:
	var adv := not extra_adv.is_empty()
	var dis := not extra_dis.is_empty()
	var why: Array = extra_dis + extra_adv
	for c in ["Accecato", "Avvelenato", "Prono", "Spaventato", "Trattenuto"]:
		if has_cond(attacker, c):
			dis = true
			why.append("attaccante %s" % c.to_lower())
	if has_cond(attacker, "Afferrato"):
		dis = true  # PHB 2024: against anyone but the grappler
		why.append("attaccante afferrato (vale contro chi non lo afferra)")
	if has_cond(attacker, "Invisibile"):
		adv = true
		why.append("attaccante invisibile")
	for c in ["Accecato", "Paralizzato", "Pietrificato", "Privo di sensi", "Stordito", "Trattenuto"]:
		if has_cond(target, c):
			adv = true
			why.append("bersaglio %s" % c.to_lower())
	if has_cond(target, "Prono"):
		if ranged:
			dis = true
			why.append("bersaglio prono, a distanza")
		else:
			adv = true
			why.append("bersaglio prono")
	if has_cond(target, "Invisibile"):
		dis = true
		why.append("bersaglio invisibile")
	var s := 0
	if adv and not dis:
		s = 1
	elif dis and not adv:
		s = -1
	return [s, why]


## Advantage for an attack in this fight, with the effects under way.
static func attack_adv(st, actor_id: String, a: Dictionary, tid: String, chk: Array) -> Array:
	var actor: Dictionary = st.find_entity(actor_id)
	var why_dis: Array = chk[1].duplicate()
	if too_heavy(actor, a, bool(chk[3])):
		why_dis.append("arma pesante")
	var sides := Marks.on_attack(st, actor_id, tid, a)
	# darkness: striking at what one cannot see, or unseen
	var why_adv: Array = sides[0].duplicate()
	if MapLight.blind_to(st, actor_id, tid):
		why_dis.append("bersaglio nel buio")
	if MapLight.blind_to(st, tid, actor_id):
		why_adv.append("attaccante nel buio")
	if Zones.veiled(st, actor_id) or Zones.veiled(st, tid):
		why_dis.append("non vede il bersaglio nella nube")
		why_adv.append("il bersaglio non vede arrivare il colpo")
	var target: Dictionary = st.find_entity(tid)
	if has_cond(target, "Invisibile") and Marks.has(st, actor_id, "seeinv"):
		target = target.duplicate()
		target.conditions = str(target.conditions).replace("Invisibile", "")
	return auto_adv(actor, target, bool(chk[3]), why_dis + sides[1], why_adv) + [sides[2]]


## PHB 2024: a heavy weapon asks for Strength 13, or Dexterity 13 to shoot.
static func too_heavy(e: Dictionary, a: Dictionary, ranged: bool) -> bool:
	var ab: Dictionary = e.get("ab", {})
	return str(a.get("props", "")).contains("heavy") and not ab.is_empty() and int(ab.get("DES" if ranged else "FOR", 13)) < 13


## "gittata 24/96 m", "portata 3 m", "portata 1,5 m, lancio 6/18 m" for the phone.
static func range_text(a: Dictionary) -> String:
	var r := range_of(a)
	var far := ""
	if r.size() == 2:
		if float(r[1]) <= 1.5:
			return "contatto"
		far = GameState._m(r[0]) + ("" if r[0] == r[1] else "/" + GameState._m(r[1])) + " m"
	if bool(a.get("thrown", false)):
		return "portata %s m, lancio %s" % [GameState._m(reach_m(a)), far]
	if far != "":
		return "gittata " + far
	return "portata %s m" % GameState._m(reach_m(a)) if str(a.group) == "Attacchi" and not bool(a.ranged) else ""


## Saving throw bonus. Monsters have no ability scores in this app: Dexterity
## uses the initiative modifier, the rest +0.
static func save_bonus(st, id: String, ab: String) -> int:
	var e: Dictionary = st.find_entity(id)
	if st.is_pc(id):
		return Rules.save_mod(e, ab)
	if e.has("saves"):
		return int(e.saves.get(ab, 0)) - 2 * Rules.exhaustion(e)
	return (int(e.get("init_mod", 0)) if ab == "DES" else 0) - 2 * Rules.exhaustion(e)


static func _auto_fail(e: Dictionary, ab: String) -> bool:
	if ab != "FOR" and ab != "DES":
		return false
	for c in ["Paralizzato", "Pietrificato", "Privo di sensi", "Stordito"]:
		if has_cond(e, c):
			return true
	return false


## Returns [kept d20, dice for the log].
static func _d20(rng: RandomNumberGenerator, adv: int) -> Array:
	var a := rng.randi_range(1, 20)
	if adv == 0:
		return [a, [{"s": 20, "v": a}]]
	var b := rng.randi_range(1, 20)
	var keep := maxi(a, b) if adv > 0 else mini(a, b)
	var drop_a := a != keep
	return [keep, [{"s": 20, "v": a, "drop": drop_a}, {"s": 20, "v": b, "drop": not drop_a}]]


static func _adv_name(adv: int) -> String:
	return "adv" if adv > 0 else ("dis" if adv < 0 else "none")


static func _who_type(st, id: String) -> String:
	return "pc" if st.is_pc(id) else "monster"


## Performs the action. opts: {adv: "auto"|"adv"|"none"|"dis", slot: int}.
## Returns {ok, error, lines: [String]}. Everything is applied to the state
## and written to the roll log, so phones and the shared screen see it.
static func resolve(st, actor_id: String, a: Dictionary, targets: Array, opts := {}) -> Dictionary:
	a = a.duplicate(true)
	a.merge(blank_action())  # an action written by hand may miss some keys
	var actor: Dictionary = st.find_entity(actor_id)
	if actor.is_empty():
		return {"ok": false, "error": "Chi agisce non esiste più", "lines": []}
	_shown = []
	var tg: Array = []
	for t in targets:
		if not st.find_entity(str(t)).is_empty():
			tg.append(str(t))
	var lines: Array = []
	a = _picked(a, str(opts.get("pick", "")))
	var fl := str(a.get("flags", "")).split(" ", false)
	var zone: bool = Zones.wanted(a)
	var on_map: bool = st.map_pos(actor_id).x >= 0
	if tg.is_empty() and (fl.has("me") or Spells.flag(str(a.flags), "sum") != ""):
		tg = [actor_id]  # nobody to choose
	tg = _suited(st, actor_id, a, fl, tg, lines)
	if fl.has("sum") or Spells.flag(str(a.get("flags", "")), "sum") != "" or fl.has("me"):
		tg = [actor_id]
	if Marks.stuck(st, actor_id) != "" and bool(st.ini().active):
		return {"ok": false, "error": "%s non può agire: %s" % [actor.name, Marks.stuck(st, actor_id)], "lines": []}
	if int(a.get("lvl", -1)) >= 0 and st.is_pc(actor_id) and Zones.silent(st, actor_id):
		return {"ok": false, "error": "Sei nel Silenzio: niente incantesimi con parole. Esci dall'area", "lines": []}
	if zone and on_map and tg.is_empty() and opts.get("shape", {}).is_empty() and not fl.has("follow"):
		return {"ok": false, "error": "Indica sulla mappa dove va l'area", "lines": []}
	if tg.is_empty() and not zone:
		return {"ok": false, "error": lines[0] if not lines.is_empty() else "Scegli almeno un bersaglio", "lines": []}
	if Spells.flag(str(a.flags), "z") == "none":
		tg = []
	var mode := str(a.get("mode", "attack"))
	var aname := str(actor.name)
	if (int(a.get("lvl", -1)) >= 0 or a.has("spell")) and Marks.raging(st, actor_id):
		return {"ok": false, "error": "Durante l'Ira non si lanciano incantesimi", "lines": []}
	if str(a.get("flags", "")).split(" ").has("me"):
		tg = [actor_id]
	var title := str(a.name)
	var spell := str(a.get("spell", title))
	var flags := str(a.get("flags", ""))
	var held := a.has("spell")
	var dmg := str(a.get("dmg", ""))
	var dmg2 := str(a.get("dmg2", ""))
	var times := maxi(1, int(a.get("times", 1)))
	var lvl := int(a.get("lvl", -1))
	# reach, range and walls first: a refused action costs no slot
	var checks := {}
	var area := mode == "save" and int(a.get("targets", 1)) == 0
	if area:
		var stopped: Array = []
		var cv := area_cover(st, actor_id, a, tg, opts.get("shape", {}))
		for tid in cv:
			if int(cv[tid]) == MapSight.TOTAL:
				stopped.append(tid)
			else:
				checks[tid] = ["", [], cv[tid], true]
		if not stopped.is_empty():
			var names := ", ".join(stopped.map(func(x): return str(st.find_entity(x).name)))
			if st.is_pc(actor_id) or stopped.size() == tg.size():
				return {"ok": false, "error": "%s: dietro un muro, l'area non arriva" % names, "lines": []}
			tg = tg.filter(func(x): return not stopped.has(x))
			lines.append("Il muro ripara %s" % names)
	elif held and not a.range.is_empty() and float(a.range[0]) > 1.5:
		for tid in tg:  # it strikes from where the spell is
			checks[tid] = ["", [], 0, bool(a.ranged)]
	elif mode == "attack" or lvl >= 0 or held or bool(a.get("contest", false)) or bool(a.get("near", false)):
		for tid in tg:
			var mc := map_check(st, actor_id, a, tid)
			if bool(opts.get("free", false)):  # it was in reach a moment ago
				mc = ["", [], 0, false]
			if str(mc[0]) != "":
				return {"ok": false, "error": str(mc[0]), "lines": []}
			checks[tid] = mc
	if a.has("spell_weapon") and lvl == 0:
		title = str(a.name)
	if norm(str(a.get("note", ""))).contains("copertura non aiuta"):
		for tid in checks:
			checks[tid][2] = 0
	var by_map: Dictionary = _area_shape(st, actor_id, a, tg, opts.get("shape", {}))
	if str(a.get("res", "")) != "":
		var paid: String = st.use_resource(actor_id, str(a.res), 1)
		if paid == "":
			return {"ok": false, "error": "%s: usi finiti, tornano con un riposo" % title, "lines": []}
	# spell slot
	var slot_used := lvl
	if lvl >= 1 and st.is_pc(actor_id):
		var slot := clampi(int(opts.get("slot", lvl)), lvl, 9)
		Rules.sync_slots(actor)
		if int(actor.slots_used[slot - 1]) >= int(actor.slots_max[slot - 1]):
			return {"ok": false, "error": "%s non ha slot di %d° livello liberi" % [aname, slot], "lines": []}
		st.use_slot(actor_id, slot, 1)
		var extra := slot - lvl
		slot_used = slot
		dmg = add_dice(dmg, str(a.get("upcast", "")), extra)
		if bool(a.get("up_times", false)):
			times += extra
		lines.append("%s lancia %s con uno slot di %d° livello" % [aname, title, slot])
	elif lvl == 0:
		lines.append("%s lancia %s (trucchetto)" % [aname, title])
	else:
		lines.append("%s usa %s" % [aname, title])
	if bool(a.get("conc", false)):
		var old := str(actor.get("concentration", ""))
		if old != "":
			lines.append("%s smette di concentrarsi su %s" % [aname, old])
			lines.append_array(Marks.let_go(st, actor_id))
		actor["concentration"] = spell
		var again := Spells.flag(flags, "again")
		if again != "" and lvl >= 1 and st.is_pc(actor_id):
			Marks.add(st, {"on": actor_id, "by": actor_id, "name": spell, "conc": spell, "again": {"cast": again, "dmg": dmg}})
	a["dmg"] = dmg
	a["slot"] = slot_used
	if mode == "auto" and zone:
		times = tg.size()
	tg = _guarded(st, actor_id, a, tg, lines)
	if fl.has("bigger=d12") and not tg.is_empty() and int(st.find_entity(tg[0]).get("hp", 0)) < int(st.find_entity(tg[0]).get("hp_max", 0)):
		dmg = dmg.replace("d8", "d12")
	var bane := Spells.flag(flags, "bane").split(":")
	if bane.size() == 2 and not tg.is_empty() and is_kind(st, tg[0], bane[0], false):
		dmg = add_dice(dmg, bane[1], 1)
	var hits: Array = []
	var jumps := 0
	var failed: Array = []  # who failed the saving throw
	var forced: int = int({"adv": 1, "dis": -1, "none": 0}.get(str(opts.get("adv", "auto")), 99))
	match mode:
		"attack":
			var weapon := str(a.get("group", "")) == "Attacchi"
			var mastery := str(a.get("mastery", ""))
			if flags.split(" ").has("multi"):
				times = tg.size()
			var rolls: Array = []  # [target, damage, name shown]
			for i in times:
				rolls.append([tg[i % tg.size()], dmg, title + ((" #%d" % (i + 1)) if times > 1 else "")])
			while not rolls.is_empty():
				var now: Array = rolls.pop_front()
				var tid: String = now[0]
				var hit_dmg: String = now[1]
				var chk: Array = checks[tid]
				var ranged := bool(chk[3])
				var t: Dictionary = st.find_entity(tid)
				var aa := attack_adv(st, actor_id, a, tid, chk)
				var adv: int = int(aa[0]) if forced == 99 else forced
				var r := _d20(st.rng, adv)
				var nat: int = r[0]
				var extra := Marks.bonus(st, actor_id, "atk")
				var ward := Marks.bonus(st, tid, "ward")
				Marks.drop(st, aa[2])
				var bonus: int = int(a.bonus) - 2 * Rules.exhaustion(actor) + int(extra[0]) + int(ward[0])
				var total: int = nat + bonus
				var cov := int(chk[2])
				var ac := Marks.ac(st, tid, int(t.get("ac", 10))) + cov
				var hit := nat == 20 or (nat != 1 and total >= ac)
				var crit := nat == 20
				if not hit and nat != 1:
					var help := _inspired(st, actor_id, ac - total, lines)
					total += help
					hit = total >= ac
				if hit and _hits_image(st, tid, lines):
					hit = false
					crit = false
				if hit and not ranged and not is_reach(a) and (has_cond(t, "Paralizzato") or has_cond(t, "Privo di sensi")):
					crit = true  # hit from within 1.5 m
				var res_txt := "CRITICO" if crit else ("colpito" if hit else "mancato")
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id),
					"kind": "Attacco", "dice": r[1], "mod": bonus, "adv": _adv_name(adv),
					"reason": "%s contro %s: %s" % [title, t.name, res_txt], "formula": "1d20%+d" % bonus,
					"res": "crit" if crit else ("hit" if hit else "miss"), "target": str(t.name)}, false)
				var line := "%s contro %s: %d (%d%+d) vs CA %d, %s" % [now[2], t.name, total, nat, bonus, ac, res_txt]
				if extra[1] != "" or ward[1] != "":
					line += " (compreso%s%s)" % [extra[1], ward[1]]
				if cov > 0:
					line += " (%s +%d)" % [MapSight.NAMES[cov], cov]
				if nat == 1:
					line += " (1 naturale)"
				if adv != 0:
					line += " - %s" % ("vantaggio" if adv > 0 else "svantaggio")
					if forced == 99 and not aa[1].is_empty():
						line += " (%s)" % ", ".join(aa[1])
				lines.append(line)
				if not hit:
					_show(st, tid, "miss")
					if mastery == "graze" and weapon_mod(actor, a) > 0:
						lines.append("   Colpo di striscio")
						_apply_damage(st, tid, weapon_mod(actor, a), str(a.get("type", "")), lines)
					if fl.has("misshalf"):
						_apply_damage(st, tid, int(roll(st.rng, hit_dmg).total / 2), str(a.get("type", "")), lines)
					_blast(st, actor_id, tid, a, slot_used, lines)
					continue
				hits.append(tid)
				var spikes := Marks.of(st, tid).filter(func(m): return m.has("thorns"))
				_soft = Marks.take_soft(st, tid)
				if weapon and _soft.is_empty():
					for m in Marks.of(st, actor_id):
						if m.has("less_out"):
							_soft = {"soft": str(roll(st.rng, str(m.less_out)).total), "name": m.name}
				_explode = maxi(0, int(a.dc) - 8 - int(actor.get("prof", 2))) if fl.has("explode") else 0
				var dealt := _deal(st, actor_id, tid, hit_dmg, str(a.get("type", "")), crit, lines, title)
				_explode = 0
				if fl.has("bounce") and jumps < maxi(1, slot_used) and _doubles(_last_dice):
					var other := _next_foe(st, actor_id, tid, hits, 9.0)
					if other != "":
						jumps += 1
						checks[other] = ["", [], 0, true]
						rolls.push_front([other, dmg, "%s rimbalza" % title])
				if dmg2 != "":
					dealt += _deal(st, actor_id, tid, dmg2, str(a.get("type2", "")), crit, lines, title)
				for r2 in Marks.riders(st, actor_id, tid, weapon, uses_strength(actor, a)):
					lines.append("   " + str(r2[2]))
					dealt += _deal(st, actor_id, tid, str(r2[0]), str(r2[1]) if str(r2[1]) != "" else str(a.get("type", "")), crit, lines, str(r2[2]))
				var sneak := sneak_dice(st, actor_id, a, tid, bool(chk[3]), adv)
				if sneak != "":
					lines.append("   Attacco furtivo")
					dealt += _deal(st, actor_id, tid, sneak, str(a.get("type", "")), crit, lines, "Attacco furtivo")
					if bool(st.ini().active):
						st.set_turn_flag("sneak", actor_id)
				_soft = {}
				dealt += ClassActs.on_hit(st, actor_id, tid, a, crit, opts, lines)
				_blast(st, actor_id, tid, a, slot_used, lines)
				if not ranged and st.map_dist_m(actor_id, tid) <= 1.51:
					_thorns(st, spikes, actor_id, lines)
				if mastery != "" and int(t.get("hp", 0)) > 0:
					_mastery(st, actor_id, tid, a, mastery, dealt, bool(opts.get("push", false)), lines)
				if mastery == "cleave" and not st.turn_flag("cleave", actor_id):
					var second := _cleave_target(st, actor_id, a, tid)
					if second != "":
						if bool(st.ini().active):
							st.set_turn_flag("cleave", actor_id)
						checks[second] = map_check(st, actor_id, a, second)
						rolls.push_front([second, without_mod(actor, a, dmg), "Falciare"])
				if bool(a.get("drain", false)) and dealt > 0:
					st.change_hp(actor_id, int(dealt / 2))
					lines.append("   %s recupera %d PF" % [aname, int(dealt / 2)])
				_impose(st, actor_id, tid, a, str(a.get("cond", "")), spell, lines)
				_hit_save(st, actor_id, tid, a, spell, lines)
		"save":
			var shared: Dictionary = roll(st.rng, dmg) if dmg != "" else {}
			var shared2: Dictionary = roll(st.rng, dmg2) if dmg2 != "" else {}
			if dmg != "":
				var all_dice: Array = shared.dice.duplicate()
				if dmg2 != "":
					all_dice.append_array(shared2.dice)
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Danni",
					"dice": all_dice, "mod": int(shared.mod) + int(shared2.get("mod", 0)), "reason": title,
					"formula": dmg + ((" + " + dmg2) if dmg2 != "" else "")}, false)
				var dl := "Danni tirati: %d (%s%s)" % [int(shared.total), dmg, (" " + str(a.type).to_lower()) if str(a.get("type", "")) != "" else ""]
				if dmg2 != "":
					dl += " + %d (%s %s)" % [int(shared2.total), dmg2, str(a.get("type2", "")).to_lower()]
				if bool(a.get("half", false)):
					dl += ", metà a chi supera il TS"
				lines.append(dl)
			var frail := Spells.flag(flags, "dis")
			for tid in tg:
				var ab := str(a.save)
				# made of metal or stone, or already fighting the caster
				_lean = -1 if frail != "" and is_kind(st, tid, frail, false) else (1 if fl.has("fight") and bool(st.ini().active) and not st.friends(tid, actor_id) else 0)
				if bool(a.get("contest", false)) and save_bonus(st, tid, "DES") > save_bonus(st, tid, "FOR"):
					ab = "DES"
				if not _save(st, tid, ab, int(a.dc), str(a.get("type", "")), bool(a.get("half", false)), "",
						title, lines, int(shared.get("total", 0)), str(a.get("type2", "")), int(shared2.get("total", 0)),
						int(checks[tid][2]) if ab == "DES" and checks.has(tid) else 0):
					failed.append(tid)
					_harsh(st, tid, flags, lines)
					if fl.has("flee") and int(st.find_entity(tid).get("hp", 0)) > 0 and not st.turn_flag("reacted", tid):
						st.set_turn_flag("reacted", tid)
						_push(st, actor_id, tid, 9.0, lines)
					_impose(st, actor_id, tid, a, str(a.get("cond", "")), spell, lines)
			_lean = 0
		"auto":
			var darts := Spells.find(spell) == Spells.find("Dardo incantato")
			for i in times:
				var tid: String = tg[i % tg.size()]
				if darts and Marks.of(st, tid).any(func(m): return bool(m.get("darts", false))):
					lines.append("   Lo Scudo di %s ferma il dardo" % st.find_entity(tid).name)
					_show(st, tid, "miss")
					continue
				var smite: bool = fl.has("foe") and str(a.cast) == "B" and bool(ClassActs.last_hit(st, actor_id).get("crit", false))
				var life := int(st.find_entity(tid).get("hp", 0))
				if fl.has("kill=100") and life <= 100:
					lines.append("   Ha 100 PF o meno: muore")
					_apply_damage(st, tid, life + int(st.find_entity(tid).get("hp_temp", 0)), "", lines)
					continue
				_deal(st, actor_id, tid, dmg, str(a.get("type", "")), smite, lines, title + ((" #%d" % (i + 1)) if times > 1 else ""))
				if dmg2 != "":
					_deal(st, actor_id, tid, dmg2, str(a.get("type2", "")), false, lines, title)
				if i < tg.size():
					_impose(st, actor_id, tid, a, str(a.get("cond", "")), spell, lines)
					_hit_save(st, actor_id, tid, a, spell, lines)
		"heal":
			for tid in tg:
				var t: Dictionary = st.find_entity(tid)
				var r := roll(st.rng, dmg)
				var before := int(t.hp)
				if flags.split(" ").has("temp"):
					if fl.has("pool"):
						r.total = int(ceili(float(r.total) / tg.size()))
					st.give_temp_hp(tid, int(r.total))
					_impose(st, actor_id, tid, a, "", spell, lines)
					_show(st, tid, "temp", int(r.total))
					lines.append("%s ha %d PF temporanei (%s)" % [t.name, int(t.get("hp_temp", 0)), dmg])
					_cure(st, tid, flags, lines)
					continue
				if flags.split(" ").has("revive") and st.is_pc(tid) and st.is_dead(t):
					t.death_ok = 0
					t.death_ko = 0
				if fl.has("pool"):
					r.total = int(ceili(float(r.total) / tg.size()))
				if fl.has("maxhp"):
					t.hp_max = int(t.hp_max) + int(r.total)
					t["aid"] = int(t.get("aid", 0)) + int(r.total)
				if Marks.has(st, tid, "nocure"):
					lines.append("   %s non può recuperare PF adesso" % t.name)
					continue
				st.change_hp(tid, int(r.total))
				_show(st, tid, "heal", int(t.hp) - before)
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Libero",
					"dice": r.dice, "mod": int(r.mod), "reason": "%s su %s" % [title, t.name], "formula": dmg}, false)
				lines.append("%s recupera %d PF (%s): %d → %d" % [t.name, int(r.total), dmg, before, int(t.hp)])
				_cure(st, tid, flags, lines)
				_impose(st, actor_id, tid, a, "", spell, lines)
		_:
			for tid in tg:
				if Spells.flag(flags, "cl") != "" or Spells.flag(flags, "tele") != "" or Spells.flag(flags, "sum") != "":
					continue
				var e: Dictionary = st.find_entity(tid)
				if str(a.get("cond", "")) == "":
					lines.append("   Bersaglio: %s" % e.name)
				_show(st, tid, "aura")
				_impose(st, actor_id, tid, a, str(a.get("cond", "")), spell, lines)
				_cure(st, tid, flags, lines)
				if flags.split(" ").has("medic"):
					_first_aid(st, actor_id, tid, lines)
				if flags.split(" ").has("stable") and st.is_pc(tid) and int(e.hp) <= 0 and not st.is_dead(e):
					e.death_ok = 3
					lines.append("   %s è stabile" % e.name)
				if fl.has("dispel"):
					_dispel(st, actor_id, tid, slot_used, int(a.dc) - 8 - int(actor.get("prof", 2)), lines)
				if fl.has("uncurse"):
					lines.append_array(Marks.drop(st, Marks.of(st, tid).filter(func(m): return norm(str(m.name)).contains("maledi") or norm(str(m.name)).contains("sventura"))))
				if fl.has("berries"):
					e["berries"] = 10
					lines.append("   %s ha 10 bacche: ognuna è un'azione bonus e ridà 1 PF" % e.name)
				if Spells.flag(flags, "light") != "":
					st.set_light(tid, Spells.flag(flags, "light"))
	var far := float(Spells.flag(flags, "tele"))
	if far > 0.0 and on_map:
		var tele: Dictionary = st.ini().get("tele", {})
		tele[actor_id] = far
		st.ini()["tele"] = tele
		lines.append("   Tocca sulla mappa la casella di arrivo (entro %s m)" % GameState._m(far))
	if Spells.flag(flags, "sum") != "":
		Summons.cast(st, actor_id, a, str(a.get("picked", "")), slot_used, spell, lines)
	if Spells.flag(flags, "cl") != "":
		ClassActs.use(st, actor_id, a, tg, lines)
	if zone:
		lines.append_array(Zones.start(st, actor_id, a, by_map, spell, tg))
	# whoever is invisible by a spell shows up by attacking or casting
	lines.append_array(Marks.drop(st, Marks.of(st, actor_id).filter(func(m): return bool(m.get("fragile", false)) and str(m.name) != spell)))
	if mode in ["attack", "save"] and tg.any(func(x): return not st.friends(x, actor_id)):
		Marks.rage_on(st, actor_id)
	if str(a.get("note", "")) != "" and not str(a.get("group", "")) in ["Azioni", "Speciali"] or str(a.get("note", "")) != "" and not st.is_pc(actor_id):
		lines.append("Nota: " + str(a.note))
	st.touch()
	st.fx.emit(_fx_event(st, actor_id, a, by_map))
	return {"ok": true, "error": "", "lines": lines, "failed": failed, "hits": hits}


# ------------------------------------------------------- choices and special cases
## The action with the choice made while casting. Without one, the first.
static func _picked(a: Dictionary, pick: String) -> Dictionary:
	a = a.duplicate(true)
	var kind := str(a.get("pick", ""))
	if kind == "":
		return a
	var opts := picks(kind)
	if not opts.any(func(o): return str(o[0]) == pick):
		pick = str(opts[0][0]) if not opts.is_empty() else pick
	a["picked"] = pick
	match kind:
		"burst", "elem6", "elem5", "elem5t", "spirit", "prism", "guard":
			a.type = pick
		"wave":
			a.type2 = pick
		"sense", "eye":
			a.cond = pick
		"order":
			a.cond = "Prono" if pick == "prone" else ""
	return a


## [[key, label], ...] of a choice.
static func picks(kind: String) -> Array:
	if kind == "form":
		return ClassActs.forms()
	if Summons.KINDS.has(kind):
		return Summons.choices(kind)
	return Spells.PICKS[kind][1] if Spells.PICKS.has(kind) else []


static func pick_title(kind: String) -> String:
	return str(Spells.PICKS[kind][0]) if Spells.PICKS.has(kind) else "Quale?"


## Whether a creature is of one of the kinds ("immond,mort"). One whose kind
## the master did not write counts as `unknown`.
static func is_kind(st, ref: String, kinds: String, unknown := true) -> bool:
	if st.is_pc(ref):
		return kinds.contains("umanoid")
	var k := norm(str(st.find_entity(ref).get("kind", "")))
	if k in ["", "mostro", "png", "nemico"]:
		return unknown
	return Array(kinds.split(",")).any(func(w): return k.contains(w))


## The targets an action really has: friends in the area of an aura, foes only
## for what spares friends, nobody the spell does not work on or who is away.
static func _suited(st, actor_id: String, a: Dictionary, fl: PackedStringArray, tg: Array, lines: Array) -> Array:
	if fl.has("friends"):
		var r := float(str(a.area).lstrip("abcdefghijklmnopqrstuvwxyz"))
		var all: Array = st.ini().combatants.map(func(c): return str(c.ref)) if bool(st.ini().active) else st.characters().map(func(c): return str(c.id))
		tg = all.filter(func(x): return st.friends(x, actor_id) and int(st.find_entity(x).get("hp", 0)) > 0 and (st.map_dist_m(actor_id, x) < 0 or st.map_dist_m(actor_id, x) <= r + 0.01))
	elif fl.has("foes"):
		tg = tg.filter(func(x): return not st.friends(x, actor_id))
	var only := Spells.flag(str(a.get("flags", "")), "only")
	return tg.filter(func(x):
		var why := ""
		if Marks.absent(st, x):
			why = "non è qui adesso"
		elif only != "" and not is_kind(st, x, only):
			why = "non è del tipo giusto per %s" % a.name
		if why != "":
			lines.append("%s %s" % [st.find_entity(x).name, why])
		return why == "")


## Sanctuary: whoever strikes at the creature must save first.
static func _guarded(st, actor_id: String, a: Dictionary, tg: Array, lines: Array) -> Array:
	if not str(a.mode) in ["attack", "save", "auto"] or int(a.get("targets", 1)) == 0 and str(a.mode) == "save":
		return tg
	return tg.filter(func(x):
		if st.friends(x, actor_id):
			return true
		for m in Marks.of(st, x):
			if m.has("sanct") and not _save(st, actor_id, "SAG", int(m.sanct), "", false, "", str(m.name), lines, 0):
				lines.append("   %s non riesce ad attaccare %s (%s)" % [st.find_entity(actor_id).name, st.find_entity(x).name, m.name])
				return false
		return true)


## Bardic Inspiration kept for this moment: spent only when it may turn a miss
## or a failure around. Returns what it adds.
static func _inspired(st, ref: String, need: int, lines: Array) -> int:
	for m in Marks.of(st, ref):
		if m.has("insp") and need <= int(str(m.insp).get_slice("d", 1)):
			var v := int(roll(st.rng, str(m.insp)).total)
			Marks.drop(st, [m])
			lines.append("   %s di %s: +%d" % [m.name, st.find_entity(ref).name, v])
			return v
	return 0


## Mirror Image: a copy may take the blow.
static func _hits_image(st, tid: String, lines: Array) -> bool:
	for m in Marks.of(st, tid):
		if int(m.get("images", 0)) > 0:
			for i in int(m.images):
				if st.rng.randi_range(1, 6) >= 3:
					m.images = int(m.images) - 1
					lines.append("   Il colpo distrugge un'immagine di %s: ne restano %d" % [st.find_entity(tid).name, int(m.images)])
					if int(m.images) <= 0:
						Marks.drop(st, [m])
					return true
	return false


static func _thorns(st, spikes: Array, actor_id: String, lines: Array) -> void:
	for m in spikes:
		lines.append("   %s:" % m.name)
		_apply_damage(st, actor_id, int(roll(st.rng, str(m.thorns).get_slice(" ", 0)).total), str(m.thorns).get_slice(" ", 1), lines)


static func _doubles(dice: Array) -> bool:
	var seen := {}
	for d in dice:
		if seen.has(int(d.v)):
			return true
		seen[int(d.v)] = true
	return false


static func _next_foe(st, actor_id: String, tid: String, done: Array, far: float) -> String:
	var best := ""
	for c in st.ini().get("combatants", []):
		var ref := str(c.ref)
		var d: float = st.map_dist_m(tid, ref)
		if not done.has(ref) and ref != tid and not st.friends(ref, actor_id) and int(st.find_entity(ref).get("hp", 0)) > 0 and target_visible(st, ref) and d >= 0 and d <= far + 0.01:
			far = d
			best = ref
	return best


## Spells that kill or cripple outright by the hit points left.
static func _harsh(st, tid: String, flags: String, lines: Array) -> void:
	if not flags.split(" ").has("word"):
		return
	var hp := int(st.find_entity(tid).get("hp", 0))
	if hp <= 20:
		_apply_damage(st, tid, hp, "", lines)
	elif hp <= 50:
		_apply_conds(st, tid, "Stordito" if hp <= 30 else ("Accecato, Assordato" if hp <= 40 else "Assordato"), lines)


## Dispel Magic: spells of the slot's level or lower end, the others ask for a
## check against 10 + their level.
static func _dispel(st, actor_id: String, tid: String, slot: int, ab_mod: int, lines: Array) -> void:
	var seen := {}
	for m in Marks.of(st, tid):
		var key := str(m.by) + str(m.name)
		if seen.has(key) or not (m.has("conc") or int(m.get("lv", 0)) > 0) or m.has("again"):
			continue
		var lv := maxi(1, int(m.get("lv", 1)))
		var ok := lv <= slot
		if not ok:
			var r := _d20(st.rng, 0)
			ok = int(r[0]) + ab_mod >= 10 + lv
			lines.append("   Prova contro %s: %d vs CD %d" % [m.name, int(r[0]) + ab_mod, 10 + lv])
		seen[key] = ok
	for key in seen:
		if seen[key]:
			var gone := Marks.of(st, tid).filter(func(m): return str(m.by) + str(m.name) == key)
			lines.append("   Finisce: %s" % gone[0].name)
			lines.append_array(Marks.drop(st, gone))
	if st.find_entity(tid).has("summon"):
		lines.append("   %s svanisce" % st.find_entity(tid).name)
		st.find_entity(tid).hp = 0
	elif seen.is_empty():
		lines.append("   Nessun incantesimo da dissolvere su %s" % st.find_entity(tid).name)


## Help on a dying friend: a Wisdom (Medicine) check, DC 10.
static func _first_aid(st, actor_id: String, tid: String, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	if not st.is_pc(tid) or int(t.hp) > 0 or st.is_dead(t):
		lines.append("   %s non ha bisogno di essere stabilizzato" % t.name)
		return
	var e: Dictionary = st.find_entity(actor_id)
	var r := _d20(st.rng, 0)
	var plus := Rules.skill_mod(e, "medicina")
	var ok := int(r[0]) + plus >= 10
	st.add_roll({"who": e.name, "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Prova", "dice": r[1], "mod": plus,
		"dc": 10, "reason": "Medicina per stabilizzare %s" % t.name, "formula": "1d20%+d" % plus}, false)
	lines.append("   Medicina: %d vs CD 10, %s" % [int(r[0]) + plus, "%s è stabile" % t.name if ok else "non basta"])
	if ok:
		t.death_ok = 3


# --------------------------------------------------- weapons, sneak attack
## Ability modifier a weapon attack uses.
static func weapon_mod(e: Dictionary, a: Dictionary) -> int:
	var ab: Dictionary = e.get("ab", {})
	var s := Rules.mod(ab.get("FOR", 10))
	var d := Rules.mod(ab.get("DES", 10))
	if str(a.get("props", "")).contains("finesse"):
		return maxi(s, d)
	return d if float(a.get("reach", 0.0)) == 0.0 and bool(a.get("ranged", false)) else s


## Damage of a weapon without the ability modifier, unless it is negative.
static func without_mod(e: Dictionary, a: Dictionary, dmg: String) -> String:
	var m := weapon_mod(e, a)
	var p := parse_dice(dmg)
	if m > 0:
		p.mod = maxi(0, int(p.mod) - m) if int(p.mod) > 0 else int(p.mod)
	return dice_text(p)


## Sneak Attack dice for this hit, "" when it does not apply: rogue, finesse or
## ranged weapon, once a turn, with advantage or a friend next to the target
## and no disadvantage. Left alone when the sheet already has its own entry.
static func sneak_dice(st, actor_id: String, a: Dictionary, tid: String, _ranged: bool, adv: int) -> String:
	var e: Dictionary = st.find_entity(actor_id)
	if not st.is_pc(actor_id) or str(a.get("group", "")) != "Attacchi" or adv < 0 or st.friends(tid, actor_id) or st.turn_flag("sneak", actor_id):
		return ""
	var cls := norm(str(e.get("cls", "")))
	if not (cls.contains("ladr") or cls.contains("rogue")):
		return ""
	if not str(a.get("props", "")).contains("finesse") and not (float(a.get("reach", 0.0)) == 0.0 and not a.get("range", []).is_empty()):
		return ""
	for at in e.get("attacks", []):
		var n := norm(str(at.get("name", "")))
		if n.contains("furtiv") or n.contains("sneak"):
			return ""
	if adv == 0:
		var near := false
		for c in st.ini().get("combatants", []):
			var ref := str(c.ref)
			var f: Dictionary = st.find_entity(ref)
			if ref == actor_id or not st.friends(ref, actor_id) or f.is_empty() or int(f.get("hp", 0)) <= 0:
				continue
			if GameState.INCAPACITATING.any(func(k): return has_cond(f, k)):
				continue
			var d: float = st.map_dist_m(ref, tid)
			near = near or d < 0 or d <= 1.51  # without a map the friend is taken as close
		if not near:
			return ""
	return "%dd6" % ceili(class_level(e, ["ladr", "rogue"]) / 2.0)


static func _huge(e: Dictionary) -> bool:
	if MapPiece.space(e) >= 3:
		return true
	var t := norm(str(e.get("kind", "")) + " " + str(e.get("size", "")) + " " + str(e.get("notes", "")))
	return t.contains("enorme") or t.contains("mastodontic") or t.contains("gargantu")


## Weapon mastery after a hit (PHB 2024). Cleave, Graze and Nick are elsewhere.
static func _mastery(st, actor_id: String, tid: String, a: Dictionary, kind: String, dealt: int, push: bool, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	var shown: String = Weapons.MASTERY.get(kind, [""])[0]
	match kind:
		"vex":
			if dealt > 0:
				Marks.add(st, {"on": tid, "by": actor_id, "name": shown, "vs": 1, "only": actor_id, "once": true,
					"until": Marks.until(st, actor_id, tid, "mine")})
				lines.append("   %s: vantaggio al prossimo attacco contro %s" % [shown, t.name])
		"sap":
			Marks.add(st, {"on": tid, "by": actor_id, "name": shown, "own": -1, "once": true, "until": Marks.until(st, actor_id, tid, "start")})
			lines.append("   %s: %s ha svantaggio al prossimo attacco" % [shown, t.name])
		"slow":
			if dealt > 0:
				Marks.add(st, {"on": tid, "by": actor_id, "name": shown, "speed": -3, "until": Marks.until(st, actor_id, tid, "start")})
				lines.append("   %s: %s perde 3 m di velocità" % [shown, t.name])
		"push":
			if push and not _huge(t):
				_push(st, actor_id, tid, 3.0, lines)
		"topple":
			if not has_cond(t, "Prono"):
				var e: Dictionary = st.find_entity(actor_id)
				_save(st, tid, "COS", 8 + weapon_mod(e, a) + int(e.get("prof", 2)), "", false, "Prono", shown, lines, 0)


## Who gets the second blow of Cleave: a foe next to the first one, in reach.
static func _cleave_target(st, actor_id: String, a: Dictionary, tid: String) -> String:
	if st.map_pos(tid).x < 0:
		return ""
	for c in st.ini().get("combatants", []):
		var ref := str(c.ref)
		if ref == tid or st.map_pos(ref).x < 0 or st.friends(ref, actor_id) or not target_visible(st, ref) or int(st.find_entity(ref).get("hp", 0)) <= 0:
			continue
		if st.map_dist_m(tid, ref) <= 1.51 and st.map_dist_m(actor_id, ref) <= reach_m(a) + 0.01 and st.sees(actor_id, ref):
			return ref
	return ""


## Moves a target straight away (or closer, with negative metres) on the map,
## until a wall or another piece stops it.
static func _push(st, actor_id: String, tid: String, metres: float, lines: Array) -> void:
	var me: Vector2i = st.map_pos(actor_id)
	var p: Vector2i = st.map_pos(tid)
	var t: Dictionary = st.find_entity(tid)
	var way := "tirato" if metres < 0 else "spinto"
	if me.x < 0 or p.x < 0:
		lines.append("   %s è %s di %s m" % [t.name, way, GameState._m(absf(metres))])
		return
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var dir := (MapPiece.center(st.map_rect(tid)) - MapPiece.center(st.map_rect(actor_id))).normalized() * signf(metres)
	var done := 0
	for i in range(1, roundi(absf(metres) / 1.5) + 1):
		var q := Vector2i((Vector2(p) + dir * i).round())
		if not st.place_token(str(mp.id), tid, q.x, q.y):
			break
		done = i
	if done > 0:
		lines.append_array(Zones.walked(st, tid, p))
	lines.append("   %s è %s di %s m" % [t.name, way, GameState._m(1.5 * done)] if done > 0 else "   %s non può essere %s: c'è un ostacolo" % [t.name, way])


# ------------------------------------------------- what a spell leaves behind
## Conditions, lasting effects and pushes of an action on one target.
static func _impose(st, actor_id: String, tid: String, a: Dictionary, conds: String, spell: String, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	var flags := str(a.get("flags", ""))
	var fl := flags.split(" ", false)
	if t.is_empty():
		return
	var weak := Spells.flag(flags, "stunmax")
	if weak != "" and int(t.get("hp", 0)) > int(weak):
		lines.append("   %s ha più di %s PF: nessun effetto" % [t.name, weak])
		return
	if fl.has("reveal"):
		_cure(st, tid, "cure=Invisibile", lines)
	var base := {"on": tid, "by": actor_id, "name": spell}
	if bool(a.get("conc", false)):
		base["conc"] = spell
	if fl.has("wake"):
		base["wake"] = true
	var when := Spells.flag(flags, "t")
	if when != "":
		base["until"] = Marks.until(st, actor_id, tid, when)
	var rep := Spells.flag(flags, "rep")
	if fl.has("rep") or rep != "":
		base["rep"] = {"save": rep if rep != "" else str(a.save), "dc": int(a.dc), "then": Spells.flag(flags, "then"), "fail": _fail_dice(flags, a)}
	if int(a.get("lvl", -1)) > 0:
		base["lv"] = int(a.get("slot", a.lvl))
	if fl.has("gone"):
		base.merge({"gone": true, "noact": true})
	if fl.has("ctrl"):
		base["ctrl"] = true
	var dot := Spells.flag(flags, "dot").split(":")
	if dot.size() >= 4:
		var dd := str(a.dmg) if dot[0] == "" or dot[0] == "=" else dot[0]
		if dot.size() >= 6 and int(a.lvl) > 0:
			dd = add_dice(dd, dot[5], maxi(0, int(a.get("slot", a.lvl)) - int(a.lvl)))
		var burn := base.duplicate(true)
		burn.erase("rep")
		burn["dot"] = {"dmg": dd, "type": dot[1], "when": dot[2], "n": int(dot[3]), "save": dot[4] if dot.size() > 4 else "", "dc": int(a.dc),
			"fresh": str(st.current_combatant().get("ref", "")) == tid}
		if fl.has("gone") == false:
			Marks.add(st, burn)
			_show(st, tid, "cond", 0, spell)
	var lasts := base.has("conc") or base.has("wake") or base.has("until") or base.has("rep")
	var tied := false
	for c in conds.split(",", false):
		var cc := c.strip_edges()
		if cc == "" or has_cond(t, cc):
			continue
		_apply_conds(st, tid, cc, lines)
		if lasts and cc != "Prono":  # getting up is up to them
			var m := base.duplicate(true)
			m["cond"] = cc
			if cc == "Invisibile" and not fl.has("keep"):
				m["fragile"] = true
			Marks.add(st, m)
			tied = true
	var kind := Spells.flag(flags, "m")
	if kind == "form":
		var f := ClassActs.form(str(a.get("picked", "wolf")))
		ClassActs._shape(st, tid, f, int(f[4]) if not f.is_empty() else 0, spell, lines)
		for m in Marks.of(st, tid):
			if m.has("form"):
				m.merge(base)
				m["hold"] = "temp"
	elif kind != "":
		if kind == "rage" and str(t.get("concentration", "")) != "":
			lines.append("   %s smette di concentrarsi su %s" % [t.name, t.concentration])
			lines.append_array(Marks.let_go(st, tid))
			t.concentration = ""
		Marks.put(st, kind, actor_id, tid, spell, bool(a.get("conc", false)), {"pick": str(a.get("picked", "")), "lv": int(a.get("slot", 0)) if int(a.get("lvl", -1)) > 0 else 0,
			"dc": int(a.dc), "mod": int(a.dc) - 8 - int(st.find_entity(actor_id).get("prof", 2)), "die": str(a.get("die", "1d6"))})
		if not _shown.any(func(h): return h.ref == tid and h.r in ["dmg", "crit"]):
			_show(st, tid, "cond", 0, spell)  # the damage already says it
	if (base.has("gone") or base.has("ctrl")) and not tied:
		Marks.add(st, base)
	elif base.has("rep") and not tied:
		if kind != "":
			for m in Marks.of(st, tid):
				if str(m.name) == spell and str(m.by) == actor_id:
					m["rep"] = base.rep
		else:
			Marks.add(st, base)
	var push := float(Spells.flag(flags, "push"))
	if push != 0.0 and a.get("hit_save", {}).is_empty():
		_push(st, actor_id, tid, push, lines)


static func _fail_dice(flags: String, a: Dictionary) -> String:
	var f := Spells.flag(flags, "fail").split(":")
	if f.size() < 2:
		return ""
	return "%s:%s" % [add_dice(f[0], f[3], maxi(0, int(a.get("slot", a.lvl)) - int(a.lvl))) if f.size() > 3 else f[0], f[1]]


## The save that comes with a hit (a ghoul's claws, a smite).
static func _hit_save(st, actor_id: String, tid: String, a: Dictionary, spell: String, lines: Array) -> void:
	var hs: Dictionary = a.get("hit_save", {})
	if hs.is_empty() or int(st.find_entity(tid).get("hp", 0)) <= 0 and not st.is_pc(tid):
		return
	var top := Spells.flag(str(a.get("flags", "")), "hsmax")
	if top != "" and int(st.find_entity(tid).get("hp", 0)) > int(top):
		return
	if not _save(st, tid, str(hs.save), int(hs.dc), "", false, "", spell, lines, 0):
		_impose(st, actor_id, tid, a, str(hs.get("cond", "")), spell, lines)
		var push := float(Spells.flag(str(a.get("flags", "")), "push"))
		if push != 0.0:
			_push(st, actor_id, tid, push, lines)


## Burst around the target of an attack ("blast=DES:2d6:Freddo:1d6").
static func _blast(st, actor_id: String, tid: String, a: Dictionary, slot: int, lines: Array) -> void:
	var b := Spells.flag(str(a.get("flags", "")), "blast").split(":")
	if b.size() < 4:
		return
	var dice := add_dice(b[1], b[3], maxi(0, slot - int(a.lvl)) if int(a.lvl) > 0 else 0)
	var hit := [tid]
	for c in st.ini().get("combatants", []):
		var far: float = st.map_dist_m(tid, str(c.ref))
		if far >= 0 and far <= 1.51 and not hit.has(str(c.ref)):
			hit.append(str(c.ref))
	var r := roll(st.rng, dice)
	st.add_roll({"who": st.find_entity(actor_id).get("name", "?"), "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Danni",
		"dice": r.dice, "mod": int(r.mod), "reason": "%s, esplosione" % a.name, "formula": dice}, false)
	lines.append("   Esplosione: %d %s (%s)" % [int(r.total), b[2].to_lower(), dice])
	for ref in hit:
		_save(st, ref, b[0], int(a.dc), b[2], false, "", str(a.name), lines, int(r.total))


## Conditions a spell takes away: every one of "cure", the first of "cure1".
static func _cure(st, tid: String, flags: String, lines: Array) -> void:
	for key in ["cure", "cure1"]:
		for c in Spells.flag(flags, key).split(",", false):
			var t: Dictionary = st.find_entity(tid)
			if not has_cond(t, c):
				continue
			Marks.drop(st, Marks.of(st, tid).filter(func(m): return str(m.get("cond", "")) == c))
			if has_cond(t, c):
				st.toggle_condition(tid, c)
			lines.append("   %s non è più %s" % [t.name, c.to_lower()])
			if key == "cure1":
				return


# ---------------------------------------------------------- effects to watch
## What happened to each target of the action being resolved, for the
## animation on the maps: {ref, x, y, s, r, n, t, c}. r: dmg, crit, miss, save,
## heal, temp, aura, cond. x, y: the square in the middle (half squares for an
## even size); s: squares a side.
static var _shown: Array = []


static func _show(st, tid: String, r: String, n := 0, txt := "", dtype := "") -> void:
	var p := _middle(st, tid)
	_shown.append({"ref": tid, "x": p.x, "y": p.y, "s": st.map_rect(tid).size.x, "r": r, "n": n, "c": txt, "t": dtype})


static func _middle(st, ref: String) -> Vector2:
	return MapPiece.center(st.map_rect(ref)) - Vector2(0.5, 0.5)


## The area an action covers on the map: the one its author drew, or one of
## the right size over the targets. {} without a map or an area.
static func _area_shape(st, actor_id: String, a: Dictionary, tg: Array, drawn: Dictionary) -> Dictionary:
	if (str(a.get("mode", "")) != "save" or int(a.get("targets", 1)) != 0) and not Zones.wanted(a):
		return {}
	var on: Array = tg.map(func(x): return st.map_rect(x)).filter(func(r): return r.position.x >= 0)
	if on.is_empty() and drawn.is_empty():
		return {}
	if not drawn.is_empty() and str(drawn.k) != "line":
		var cells: Array = MapMeasure.area(str(drawn.k), MapMeasure.from(drawn), MapMeasure.to(drawn)).cells
		if on.all(func(r): return MapPiece.caught(r, cells)):
			return {"k": drawn.k, "x0": drawn.x0, "y0": drawn.y0, "x1": drawn.x1, "y1": drawn.y1}
	if on.is_empty():
		return {}
	var mid := Vector2.ZERO
	for r in on:
		mid += MapPiece.center(r)
	mid /= on.size()
	var me: Vector2i = st.map_pos(actor_id)
	var from := MapPiece.center(st.map_rect(actor_id))
	var zone := str(a.get("area", ""))
	var low := norm(str(a.get("name", "")) + " " + str(a.get("note", "")))
	var kind := "cone" if zone.begins_with("cone") or (zone == "" and (low.contains("cono") or low.contains("soffio"))) else ("beam" if zone.begins_with("beam") else "circle")
	var size := float(zone.lstrip("abcdefghijklmnopqrstuvwxyz")) / 1.5
	if zone.begins_with("square"):
		size /= 2.0
	var far := 1.0
	for r in on:
		far = maxf(far, MapPiece.center(r).distance_to(from if kind != "circle" and me.x >= 0 else mid) + 0.5)
	if size <= 0.0:
		size = far
	if kind != "circle" and me.x >= 0:
		var to := from + (mid - from).normalized() * size
		return {"k": kind, "x0": from.x, "y0": from.y, "x1": to.x, "y1": to.y}
	if from_self(a) and me.x >= 0:
		mid = from
	return {"k": "circle", "x0": mid.x, "y0": mid.y, "x1": mid.x + size, "y1": mid.y}


## One animation: {k, t, name, by, x, y, area, hits}. k: slash, shot, ray,
## burst, heal, aura.
static func _fx_event(st, actor_id: String, a: Dictionary, zone: Dictionary) -> Dictionary:
	var p := _middle(st, actor_id)
	var k := "ray"
	match str(a.get("mode", "")):
		"attack":
			var far: bool = bool(a.get("ranged", false)) or _shown.any(func(h): return st.map_dist_m(actor_id, str(h.ref)) > 3.01)
			if not far:
				k = "slash"
			elif str(a.get("group", "")) == "Attacchi":
				k = "shot"
		"save":
			k = "burst" if not zone.is_empty() or int(a.get("targets", 1)) == 0 else ("slash" if bool(a.get("contest", false)) else "ray")
		"heal", "effect":
			k = "heal" if str(a.mode) == "heal" else "aura"
	return {"k": k, "t": str(a.get("type", "")), "name": str(a.get("name", "")), "by": actor_id, "x": p.x, "y": p.y,
		"area": zone, "hits": _shown.duplicate(true)}


## One saving throw of a target. `rolled` = damage already rolled (shared by
## all targets of an area); half of it on a success when `half`. True when saved.
static var _lean := 0  # advantage or disadvantage the spell itself gives to the save


static func _save(st, tid: String, ab: String, dc: int, dtype: String, half: bool, cond: String, title: String,
		lines: Array, rolled: int, dtype2 := "", rolled2 := 0, cov := 0) -> bool:
	var t: Dictionary = st.find_entity(tid)
	if t.is_empty():
		return true
	var ok := false
	var txt := ""
	if _auto_fail(t, ab):
		txt = "fallito in automatico (condizione)"
	else:
		var adv := signi(_lean + Marks.save_state(st, tid, ab) - int(ab == "DES" and has_cond(t, "Trattenuto")))
		var r := _d20(st.rng, adv)
		var more := Marks.bonus(st, tid, "save")
		var bonus := save_bonus(st, tid, ab) + cov + int(more[0]) + Marks.save_malus(st, tid, ab)
		var total: int = int(r[0]) + bonus
		if total < dc:
			var help := _inspired(st, tid, dc - total, lines)
			total += help
			bonus += help
		ok = total >= dc
		st.add_roll({"who": t.name, "who_id": tid, "who_type": _who_type(st, tid), "kind": "Tiro salvezza",
			"dice": r[1], "mod": bonus, "dc": dc, "adv": _adv_name(adv), "reason": "%s contro %s" % [ABILITY_NAMES.get(ab, ab), title],
			"formula": "1d20%+d" % bonus}, false)
		txt = "%d (%d%+d) vs CD %d, %s" % [total, int(r[0]), bonus, dc, "riuscito" if ok else "fallito"]
		if more[1] != "":
			txt += " (compreso%s)" % more[1]
		if cov > 0:
			txt += " (%s +%d)" % [MapSight.NAMES[cov], cov]
	lines.append("%s - TS %s: %s" % [t.name, ABILITY_NAMES.get(ab, ab), txt])
	var amount := rolled
	var amount2 := rolled2
	if ok:
		amount = int(amount / 2) if half else 0
		amount2 = int(amount2 / 2) if half else 0
	if amount > 0:
		_apply_damage(st, tid, amount, dtype, lines)
	if amount2 > 0:
		_apply_damage(st, tid, amount2, dtype2, lines)
	if ok and amount + amount2 <= 0:
		_show(st, tid, "save")
	if not ok and cond != "":
		_apply_conds(st, tid, cond, lines)
	return ok


## The reaction that softens the blow being dealt (Marks.take_soft): half of
## every part of it, or so many points less.
static var _soft: Dictionary = {}


static func _softened(n: int, lines: Array) -> int:
	if _soft.is_empty() or n <= 0:
		return n
	var less := n - int(n / 2)
	if str(_soft.soft) != "half":
		less = mini(n, int(_soft.soft))
		_soft.soft = str(int(_soft.soft) - less)
	if less > 0:
		lines.append("   %s: %d danni in meno" % [_soft.name, less])
	return n - less


static var _explode := 0  # dice Sorcerous Burst may still add
static var _last_dice: Array = []


## Rolls and applies damage to one target. Returns the damage really dealt.
static func _deal(st, actor_id: String, tid: String, formula: String, dtype: String, crit: bool, lines: Array, title: String) -> int:
	if formula == "":
		return 0
	var t: Dictionary = st.find_entity(tid)
	var r := roll(st.rng, formula, crit)
	for d in r.dice:  # grows while it goes on: Sorcerous Burst
		if _explode > 0 and int(d.v) == 8:
			_explode -= 1
			var v: int = st.rng.randi_range(1, 8)
			r.dice.append({"s": 8, "v": v})
			r.total += v
	_last_dice = r.dice
	st.add_roll({"who": st.find_entity(actor_id).get("name", "?"), "who_id": actor_id, "who_type": _who_type(st, actor_id),
		"kind": "Danni", "dice": r.dice, "mod": int(r.mod), "reason": "%s su %s%s" % [title, t.name, " (critico)" if crit else ""],
		"formula": formula, "target": str(t.name)}, false)
	var n := _softened(int(r.total), lines)
	if n != int(r.total):
		formula += " = %d, ridotti" % int(r.total)
	return _apply_damage(st, tid, n, dtype, lines, formula + (", dadi raddoppiati" if crit else ""), crit)


static func _apply_damage(st, tid: String, amount: int, dtype: String, lines: Array, formula := "", crit := false) -> int:
	var t: Dictionary = st.find_entity(tid)
	var before := int(t.hp)
	var spared := Marks.resists(st, tid, dtype) and str(Rules.apply_defenses(t, amount, dtype)[1]) == ""
	for m in Marks.of(st, tid):
		if m.has("less") and str(m.get("types", "")) == dtype and amount > 0 and not st.turn_flag("less", tid):
			st.set_turn_flag("less", tid)
			amount = maxi(0, amount - int(roll(st.rng, str(m.less)).total))
			lines.append("   %s attutisce il colpo" % m.name)
	var hurts := int(amount / 2) if spared else amount
	var last := Marks.of(st, tid).filter(func(m): return bool(m.get("undying", false)))
	if not last.is_empty() and before > 0 and int(Rules.apply_defenses(t, hurts, dtype)[0]) - int(t.get("hp_temp", 0)) >= before:
		lines.append("   %s: %s resta in piedi con 1 PF" % [last[0].name, t.name])
		Marks.drop(st, last)
		hurts = before - 1 + int(t.get("hp_temp", 0))
		dtype = ""
	var r: Array = st.damage(tid, hurts, dtype, crit)
	if spared:
		r[1] = "resistenza"
	var dealt := int(r[0])
	_show(st, tid, "crit" if crit else "dmg", dealt, "giù" if int(t.hp) <= 0 and before > 0 else "", dtype)
	var txt := "   %s subisce %d danni%s" % [t.name, dealt, (" " + dtype.to_lower()) if dtype != "" else ""]
	if formula != "":
		txt += " (%s = %d)" % [formula, amount]
	if str(r[1]) != "":
		txt += ", %s" % r[1]
	txt += ": PF %d → %d" % [before, int(t.hp)]
	if int(t.hp) <= 0 and before > 0:
		txt += "  A TERRA!" if st.is_pc(tid) else "  SCONFITTO!"
	lines.append(txt)
	if st.is_pc(tid) and before <= 0 and dealt > 0:
		lines.append("   %s era già a terra: %s" % [t.name, "muore" if st.is_dead(t)
			else "%s al tiro contro la morte, ora %d su 3" % ["due fallimenti" if crit else "un fallimento", int(t.death_ko)]])
	if dealt > 0:
		_concentration_check(st, tid, dealt, lines)
		lines.append_array(Marks.hurt(st, tid))
	return dealt


## Damage breaks concentration unless a Constitution save succeeds
## (DC 10 or half the damage, max 30); at 0 PF it ends anyway.
static func _concentration_check(st, tid: String, dealt: int, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	var spell := str(t.get("concentration", ""))
	if spell == "":
		return
	if int(t.hp) <= 0:
		t.concentration = ""
		lines.append("   %s perde la concentrazione su %s (0 PF)" % [t.name, spell])
		lines.append_array(Marks.let_go(st, tid))
		return
	var dc := mini(30, maxi(10, int(dealt / 2)))
	var r := _d20(st.rng, Marks.save_state(st, tid, "COS"))
	var bonus := save_bonus(st, tid, "COS") + int(Marks.bonus(st, tid, "save")[0])
	var total: int = int(r[0]) + bonus
	st.add_roll({"who": t.name, "who_id": tid, "who_type": _who_type(st, tid), "kind": "Tiro salvezza",
		"dice": r[1], "mod": bonus, "dc": dc, "reason": "Concentrazione su %s" % spell, "formula": "1d20%+d" % bonus}, false)
	if total >= dc:
		lines.append("   %s mantiene la concentrazione su %s (TS Cos %d vs CD %d)" % [t.name, spell, total, dc])
	else:
		t.concentration = ""
		lines.append("   %s perde la concentrazione su %s (TS Cos %d vs CD %d)" % [t.name, spell, total, dc])
		lines.append_array(Marks.let_go(st, tid))


static func _apply_conds(st, tid: String, conds: String, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	for c in conds.split(","):
		var cc := c.strip_edges()
		if cc == "" or has_cond(t, cc):
			continue
		var conc := str(t.get("concentration", ""))
		st.toggle_condition(tid, cc)
		lines.append("   %s ora è %s" % [t.name, cc.to_lower()])
		_show(st, tid, "cond", 0, cc)
		if conc != "" and str(t.get("concentration", "")) == "":
			lines.append("   %s perde la concentrazione su %s (%s)" % [t.name, conc, cc.to_lower()])


# ------------------------------------------------------------ phone players
## The turn panel of a player's phone: only on their own turn, while
## standing. Actions are the character's attacks and prepared spells (the
## custom action stays with the master); targets are the combatants the
## players can see, without monster AC or HP.
static func phone_turn(st, viewer: String) -> Dictionary:
	var char_id: String = st.hand(viewer)  # a creature they summoned, in its turn
	var ini: Dictionary = st.ini()
	var cur: Dictionary = st.current_combatant()
	if not bool(ini.active) or cur.is_empty() or str(cur.ref) != char_id or not st.is_pc(viewer):
		return {}
	var me: Dictionary = st.find_entity(char_id)
	if me.is_empty() or int(me.hp) <= 0:
		return {}
	var acts: Array = []
	var mine := phone_actions(st, char_id)
	for a in mine:
		var ask := picks(str(a.pick))
		acts.append({"aim": AreaAim.wanted(st, char_id, a), "pick": [pick_title(str(a.pick)), ask] if not ask.is_empty() else [], "on": str(a.get("on", "")),
			"name": a.name, "group": a.group, "mode": a.mode, "bonus": int(a.bonus), "dc": int(a.dc),
			"save": ABILITY_NAMES.get(str(a.save), str(a.save)), "dmg": a.dmg, "type": a.type, "dmg2": a.dmg2, "type2": a.type2,
			"half": bool(a.half), "cond": a.cond, "times": int(a.times), "targets": int(a.targets), "lvl": int(a.lvl),
			"conc": bool(a.conc), "ranged": bool(a.ranged), "note": a.note, "rng": range_text(a), "area": a.mode == "save" and int(a.targets) == 0, "upcast": a.upcast, "up_times": bool(a.up_times),
			"ok": action_cost(st, char_id, a) != "", "cast": a.cast, "mastery": a.mastery, "me": str(a.flags).split(" ").has("me"), "near": bool(a.get("near", false)),
			"mast": ": ".join(Weapons.MASTERY.get(a.mastery, [])),
			"friendly": bool(a.get("friendly", false)) or a.mode == "heal" or (a.mode == "effect" and str(a.cond) in ["", "Invisibile"] and not str(a.flags).split(" ").has("foe"))})
	var targets: Array = []
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	for c in ini.combatants:
		var e: Dictionary = st.find_entity(c.ref)
		if e.is_empty() or not target_visible(st, str(c.ref)) or not MapLight.spots(st, viewer, str(c.ref)) or Marks.absent(st, str(c.ref)):
			continue
		var where := ""
		var behind := false  # a wall in between: never proposed first
		var far: float = st.map_dist_m(char_id, str(c.ref))
		if far >= 0 and str(c.ref) != char_id:
			where = GameState._m(far) + " m"
			var cov: int = st.map_cover(char_id, str(c.ref))
			behind = cov == MapSight.TOTAL
			if cov > 0:
				where += ", " + ("dietro un muro" if cov == MapSight.TOTAL else str(MapSight.NAMES[cov]))
		targets.append({"where": where, "hidden": behind, "ref": c.ref, "name": e.name, "ally": st.friends(str(c.ref), char_id), "me": c.ref == char_id,
			"status": st.status_of(e), "cond": ", ".join([str(e.get("conditions", "")), Marks.text(st, str(c.ref))].filter(func(x): return x != "")), "down": int(e.hp) <= 0,
			"img": Art.key_for(e, "pc" if st.is_pc(c.ref) else "monster")})
	return {"as": "" if char_id == viewer else str(me.name), "next": ClassActs.follow_ups(st, char_id, mine), "jump": GameState._m(float(st.ini().get("tele", {}).get(char_id, 0.0))),
		"actions": acts, "targets": targets, "round": int(ini.round), "econ": economy_text(st, char_id),
		"concentration": str(me.get("concentration", "")),
		"move": {"map": st.map_pos(char_id).x >= 0, "left": GameState._m(1.5 * st.move_left(char_id)),
			"dash": st.turn_flag("dash", char_id), "dis": st.turn_flag("disengage", char_id), "prone": has_cond(me, "Prono")}}


## Character actions offered on the phone: no custom action, no spells that
## aren't prepared.
static func phone_actions(st, char_id: String) -> Array:
	var me: Dictionary = st.find_entity(char_id)
	var spells: Array = me.get("spells", [])
	var out: Array = []
	for a in list_for(st, char_id):
		if a.group == "Personalizzata":
			continue
		var si := int(a.get("spell_idx", -1))
		if si >= 0 and si < spells.size() and int(spells[si].get("lvl", 0)) > 0 and spells[si].get("prep", true) == false:
			continue
		out.append(a)
	return out


# ------------------------------------------------------------ action economy
## PHB 2024, one turn: one action (the Attack action gives one attack, more
## with Extra Attack), one bonus action, movement. Kept in ini().econ:
## {ref: {action: bool, attacks: int, bonus: bool}}, cleared at every turn.
const LIGHT_WEAPONS := ["pugnale", "dagger", "spada corta", "shortsword", "scimitarra", "scimitar", "ascia", "handaxe",
	"martello leggero", "light hammer", "falcetto", "sickle", "randello", "club"]


static func attacks_per_action(e: Dictionary) -> int:
	var n := 1
	for k in ["guerrier", "fighter", "ranger", "paladin", "barbar", "monac", "monk"]:
		if class_level(e, [k]) >= 5:
			n = 2
	if class_level(e, ["bard"]) >= 6 and LevelUp.sub_of(e, "bardo") == "Collegio del Valore":
		n = 2
	if LevelUp.has_feat(e, "Supplica: Lama assetata"):
		n = 2
	if LevelUp.has_feat(e, "Supplica: Lama divoratrice"):
		n = 3
	var lv := class_level(e, ["guerrier", "fighter"])
	return 4 if lv >= 20 else (3 if lv >= 11 else n)


static func _has_cls(e: Dictionary, words: Array, min_lv := 1) -> bool:
	return class_level(e, words) >= min_lv


static func economy(st, ref: String) -> Dictionary:
	var all: Dictionary = st.ini().get("econ", {})
	var ec: Dictionary = all.get(ref, {})
	return {"action": bool(ec.get("action", false)), "attacks": int(ec.get("attacks", 0)), "bonus": bool(ec.get("bonus", false)),
		"loaded": bool(ec.get("loaded", false)), "off": bool(ec.get("off", false))}


static func _is_bonus(a: Dictionary) -> bool:
	if str(a.get("cast", "")) == "B":
		return true
	if str(a.get("group", "")) != "Incantesimi":
		return norm(str(a.get("name", ""))).contains("azione bonus")
	return str(a.get("cast", "")) == "B"


## A blow with the light weapon in the other hand: no ability modifier, unless
## the sheet speaks of Two-Weapon Fighting.
static func off_hand(e: Dictionary, a: Dictionary) -> Dictionary:
	var notes := norm(str(e.get("notes", "")) + " " + str(e.get("cls", "")))
	if notes.contains("due armi") or notes.contains("two-weapon") or LevelUp.has_feat(e, "Stile: Combattere con due armi"):
		return a
	var b := a.duplicate(true)
	b.dmg = without_mod(e, a, str(a.dmg))
	return b


## What doing `a` now costs: "attack", "action", "bonus", "react" (reaction),
## "nick" (light weapon with that mastery: part of the attack), "free" (a
## spell under way), or "" when the turn has nothing left for it.
static func action_cost(st, ref: String, a: Dictionary) -> String:
	var ec := economy(st, ref)
	var e: Dictionary = st.find_entity(ref)
	if str(a.get("group", "")) == "Incantesimi" and Marks.raging(st, ref):
		return ""
	if str(a.get("cast", "")) == "R":
		return "" if st.turn_flag("reacted", ref) else "react"
	if str(a.get("cast", "")) == "0":
		return "free"
	if int(a.get("lvl", -1)) >= 0 and str(a.get("cast", "")) == "A" and st.turn_flag("quickened", ref) and not ec.bonus:
		return "bonus"
	if _is_bonus(a):
		return "" if ec.bonus else "bonus"
	if str(a.get("group", "")) == "Attacchi" and (str(a.get("mode", "")) == "attack" or bool(a.get("contest", false))):
		# PHB: a weapon with loading fires once per action, whatever the attacks
		if ec.loaded and str(a.get("props", "")).contains("loading"):
			return ""
		if ec.attacks > 0 and ec.attacks < attacks_per_action(e):
			return "attack"  # the Attack action already begun
		if not ec.action:
			return "attack"
		# after the Attack action: the monk's unarmed strike, or the light weapon
		# in the other hand, as the bonus action
		var n := norm(str(a.get("name", "")))
		var unarmed := n.contains("senz") or n.contains("pugn") or n.contains("colpo") or n.contains("unarmed")
		var light := false
		for w in LIGHT_WEAPONS:
			light = light or n.contains(w)
		var known := Weapons.find(str(a.name))
		if not known.is_empty():
			light = str(known[4]).contains("light")
		if bool(a.get("contest", false)):
			light = false
		if ec.attacks > 0 and light and not ec.off:
			if str(a.get("mastery", "")) == "nick":
				return "nick"
			return "" if ec.bonus else "bonus"
		if ec.attacks > 0 and not ec.bonus and _has_cls(e, ["monac", "monk"]) and unarmed:
			return "bonus"
		return ""
	if ec.action and _monk_dodge(st, ref, a) and not ec.bonus:
		return "bonus"
	return "" if ec.action else "action"


## Patient Defense: a monk dodges with the bonus action for a focus point.
static func _monk_dodge(st, ref: String, a: Dictionary) -> bool:
	return str(a.get("name", "")) == "Schivata" and Rules.resources(st.find_entity(ref)).any(func(r): return str(r.key) == "focus" and int(r.used) < int(r.max))


static func spend(st, ref: String, cost: String, a := {}) -> void:
	var all: Dictionary = st.ini().get("econ", {})
	var ec: Dictionary = all.get(ref, {})
	match cost:
		"attack":
			ec["attacks"] = int(ec.get("attacks", 0)) + 1
			ec["action"] = true
			if str(a.get("props", "")).contains("loading"):
				ec["loaded"] = true
		"action":
			ec["action"] = true
		"bonus":
			ec["bonus"] = true
			if _monk_dodge(st, ref, a):
				st.use_resource(ref, "focus", 1)
			if str(a.get("group", "")) == "Attacchi" and str(a.get("props", "")).contains("light"):
				ec["off"] = true
		"nick":
			ec["off"] = true
		"react":
			st.set_turn_flag("reacted", ref)
	all[ref] = ec
	st.ini()["econ"] = all


## What the turn still allows, in words for the phone.
static func economy_text(st, ref: String) -> String:
	var ec := economy(st, ref)
	var e: Dictionary = st.find_entity(ref)
	var bits: Array = []
	var per := attacks_per_action(e)
	if not ec.action:
		bits.append("azione libera" + (" (%d attacchi)" % per if per > 1 else ""))
	elif ec.attacks > 0 and ec.attacks < per:
		bits.append("%d attacco%s rimasto" % [per - ec.attacks, "" if per - ec.attacks == 1 else "/i"])
	else:
		bits.append("azione usata")
	bits.append("azione bonus usata" if ec.bonus else "azione bonus libera")
	if st.turn_flag("reacted", ref):
		bits.append("reazione usata")
	return ", ".join(bits)


## A combatant a player may pick: characters, and monsters the master revealed.
static func target_visible(st, ref: String) -> bool:
	if st.is_pc(ref):
		return true
	var e: Dictionary = st.find_entity(ref)
	return not e.is_empty() and bool(e.get("revealed", false)) and st.in_combat(ref)


## An action sent by a phone: {name, i, targets, adv, slot}. Same checks as
## the panel plus: it must be that character's turn, the action must still be
## theirs, targets must be in combat and visible.
static func phone_act(st, viewer: String, msg: Dictionary) -> Dictionary:
	if phone_turn(st, viewer).is_empty():
		return {"ok": false, "error": "Non è il tuo turno", "lines": []}
	var char_id: String = st.hand(viewer)
	var acts := phone_actions(st, char_id)
	var i := int(msg.get("i", -1))
	if i < 0 or i >= acts.size() or str(acts[i].name) != str(msg.get("name", "")):
		return {"ok": false, "error": "Azione non più disponibile: riprova", "lines": []}
	var a: Dictionary = acts[i]
	var cost := action_cost(st, char_id, a)
	if cost == "":
		return {"ok": false, "error": "Hai già usato %s in questo turno: muoviti o premi Fine turno" % ("la reazione" if str(a.cast) == "R" else ("l'azione bonus" if _is_bonus(a) else "la tua azione")), "lines": []}
	var combat: Dictionary = {}
	for c in st.ini().combatants:
		combat[str(c.ref)] = true
	var targets: Array = []
	var sent = msg.get("targets", [])
	if sent is Array:
		for t in sent:
			var ref := str(t)
			if combat.has(ref) and target_visible(st, ref) and MapLight.spots(st, viewer, ref) and not targets.has(ref):
				targets.append(ref)
	var shape: Dictionary = msg.get("shape", {}) if msg.get("shape", {}) is Dictionary else {}
	if AreaAim.wanted(st, char_id, a):
		if msg.get("aim", null) is Dictionary and not msg.aim.is_empty():
			shape = msg.aim
			targets = AreaAim.caught(st, char_id, a, shape, viewer)
		elif targets.is_empty():
			var put := AreaAim.best(st, char_id, a, viewer)
			shape = put.get("shape", {})
			targets = put.get("targets", [])
	var cap := int(a.targets)
	if cap > 0:
		targets = targets.slice(0, maxi(cap, int(a.times)))
	var adv := str(msg.get("adv", "auto"))
	if not adv in ["auto", "adv", "none", "dis"]:
		adv = "auto"
	if bool(msg.get("insp", false)) and a.get("mode", "") == "attack" and st.use_inspiration(char_id):
		adv = "adv"  # advantage paid with inspiration
	if cost in ["bonus", "nick"] and str(a.group) == "Attacchi" and str(a.props).contains("light"):
		a = off_hand(st.find_entity(char_id), a)
	var res: Dictionary = resolve(st, char_id, a, targets, {"adv": adv, "slot": clampi(int(msg.get("slot", a.lvl)), 0, 9),
		"shape": shape, "pick": str(msg.get("pick", "")), "push": bool(msg.get("push", false))})
	if bool(res.get("ok", false)):
		spend(st, char_id, cost, a)
		st.touch()
	return res


## An animation as the phones may see it: without hidden creatures; when the
## one acting is hidden, nobody sees where it comes from or its name.
static func public_fx(st, ev: Dictionary, viewer := "") -> Dictionary:
	var e: Dictionary = ev.duplicate(true)
	var open := func(ref: String) -> bool: return target_visible(st, ref) and MapLight.spots(st, viewer, ref)
	e.hits = e.hits.filter(func(h): return open.call(str(h.ref)))
	if not open.call(str(e.by)):
		e.merge({"by": "", "x": -1, "y": -1, "name": ""}, true)
	else:
		e["who"] = str(st.find_entity(str(e.by)).get("name", ""))
	return {} if e.hits.is_empty() and e.area.is_empty() else e


static var _re_ca := RegEx.create_from_string(" vs CA [0-9]+")
static var _re_pf := RegEx.create_from_string(": PF -?[0-9]+ → -?[0-9]+")
static var _re_bonus := RegEx.create_from_string(" [(][0-9]+[+-][0-9]+[)]")


## Outcome lines as players may read them: no monster AC, HP or bonuses.
static func public_lines(st, lines: Array) -> Array:
	var names: Array = []
	for m in st.monsters():
		names.append(str(m.name))
	var out: Array = []
	for l in lines:
		var s := _re_ca.sub(str(l), "", true)
		var head := s.strip_edges()
		for n in names:
			if head.begins_with(n + " "):
				s = _re_pf.sub(s, "", true)
				s = _re_bonus.sub(s, "", true)
				break
		out.append(s)
	return out
