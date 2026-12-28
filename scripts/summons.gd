class_name Summons
## Creatures a spell calls: each comes with its numbers for the slot spent,
## stands next to the caster, acts right after them, is moved and played from
## the caster's phone, and goes away with the spell or at 0 hit points.
## Numbers only; no text of the book.

## kind: [Armour Class, hit points, hit points per level above `from`, from,
##  adds the level to the Armour Class and the damage, type, variants]
## variant: [key, label, speed in metres, attacks "name|melee/range in metres|dice|type|extra dice|extra type",
##  other note, resist, immune, change to the hit points]
const KINDS := {
	"beast": [11, 30, 5, 2, true, "Bestia", [
		["land", "Terra", 9, "Artigli e zanne|1.5|1d8+4|Perforante", "", "", "", 0],
		["air", "Aria", 18, "Artigli e becco|1.5|1d8+4|Perforante", "Vola, niente attacchi di opportunità", "", "", -10],
		["water", "Acqua", 9, "Morso|1.5|1d8+4|Perforante", "Nuota e respira sott'acqua", "", "", 0]]],
	"fey": [12, 30, 10, 3, true, "Folletto", [
		["fuming", "Furioso", 12, "Lama fatata|1.5|2d6+3|Forza", "Prima di attaccare si teletrasporta di 9 m: vantaggio al primo colpo", "", "", 0],
		["mirthful", "Gioioso", 12, "Lama fatata|1.5|2d6+3|Forza", "Si teletrasporta di 9 m e può affascinare chi ha vicino", "", "", 0],
		["tricksy", "Dispettoso", 12, "Lama fatata|1.5|2d6+3|Forza", "Si teletrasporta di 9 m e riempie di buio 1,5 m", "", "", 0]]],
	"undead": [11, 30, 10, 3, true, "Non morto", [
		["skeletal", "Scheletrico", 9, "Dardo funebre|45|2d4+3|Necrotico", "", "", "Necrotico, Veleno", -10],
		["putrid", "Putrido", 9, "Artigli marci|1.5|1d6+3|Tagliente", "Chi inizia il turno a 1,5 m fa un TS Cos o è avvelenato", "", "Necrotico, Veleno", 0],
		["ghostly", "Spettrale", 12, "Tocco mortale|1.5|1d8+3|Necrotico", "Attraversa i muri; chi è colpito fa un TS Sag o è spaventato", "", "Necrotico, Veleno", 0]]],
	"aberration": [11, 40, 10, 4, true, "Aberrazione", [
		["beholder", "Occhio fluttuante", 9, "Raggio oculare|45|1d8+3|Psichico", "Fluttua", "", "Psichico", 0],
		["slaad", "Artigliatore", 9, "Artigli|1.5|1d10+3|Tagliente", "Chi è colpito non recupera PF; lei ne recupera 5 a turno", "", "Psichico", 0],
		["mind", "Divoratore di menti", 9, "Schianto psichico|1.5|1d8+3|Psichico", "Aura: chi inizia il turno a 1,5 m fa un TS Sag o subisce 2d6 psichici", "", "Psichico", 0]]],
	"construct": [13, 40, 15, 4, true, "Costrutto", [
		["clay", "Argilla", 9, "Schianto|1.5|1d8+4|Contundente", "Se lo feriscono può reagire con uno schianto", "", "Veleno", 0],
		["metal", "Metallo", 9, "Schianto|1.5|1d8+4|Contundente", "Chi lo colpisce da vicino subisce 1d10 da fuoco", "", "Veleno", 0],
		["stone", "Pietra", 9, "Schianto|1.5|1d8+4|Contundente", "Chi inizia il turno a 3 m fa un TS Sag o è rallentato", "", "Veleno", 0]]],
	"elemental": [11, 50, 10, 4, true, "Elementale", [
		["air", "Aria", 12, "Schianto|1.5|1d10+4|Fulmine", "Vola", "Fulmine, Tuono", "Veleno", 0],
		["earth", "Terra", 12, "Schianto|1.5|1d10+4|Contundente", "Attraversa la terra", "Perforante, Tagliente", "Veleno", 0],
		["fire", "Fuoco", 12, "Schianto|1.5|1d10+4|Fuoco", "", "", "Fuoco, Veleno", 0],
		["water", "Acqua", 12, "Schianto|1.5|1d10+4|Freddo", "Nuota", "Acido", "Veleno", 0]]],
	"celestial": [11, 40, 10, 5, true, "Celestiale", [
		["avenger", "Vendicatore", 9, "Arco radioso|45|2d6+2|Radioso", "Vola a 12 m. Una volta al giorno cura 2d8", "Radioso", "", 0],
		["defender", "Difensore", 9, "Mazza radiosa|1.5|1d10+3|Radioso", "Dà 1d10 PF temporanei a chi vuole. Una volta al giorno cura 2d8", "Radioso", "", 0]]],
	"dragon": [14, 50, 10, 5, true, "Drago", [
		["Fuoco", "Fuoco", 9, "Squarcio|3|1d6+4|Perforante", "", "Fuoco", "", 0], ["Freddo", "Freddo", 9, "Squarcio|3|1d6+4|Perforante", "", "Freddo", "", 0],
		["Fulmine", "Fulmine", 9, "Squarcio|3|1d6+4|Perforante", "", "Fulmine", "", 0], ["Acido", "Acido", 9, "Squarcio|3|1d6+4|Perforante", "", "Acido", "", 0],
		["Veleno", "Veleno", 9, "Squarcio|3|1d6+4|Perforante", "", "Veleno", "", 0]]],
	"fiend": [12, 50, 15, 6, true, "Immondo", [
		["demon", "Demone", 12, "Morso|1.5|1d12+3|Necrotico", "Quando muore esplode: 2d10 + livello da fuoco entro 3 m", "Fuoco", "Veleno", 0],
		["devil", "Diavolo", 12, "Fiamma scagliata|45|2d6+3|Fuoco", "Vola e vede nel buio magico", "Fuoco", "Veleno", -10],
		["yugoloth", "Yugoloth", 12, "Artigli|1.5|1d8+3|Tagliente", "Dopo un colpo si teletrasporta di 9 m", "Fuoco", "Veleno", 10]]],
	"insect": [11, 30, 10, 4, true, "Bestia", [
		["centipede", "Millepiedi", 12, "Pungiglione|3|1d6+3|Perforante|1d4|Veleno", "Chi è colpito è avvelenato fino al suo prossimo turno", "", "", 0],
		["spider", "Ragno", 12, "Morso|3|1d6+3|Perforante|1d4|Veleno", "Ragnatela a 18 m: TS Des o velocità 0", "", "", 0],
		["wasp", "Vespa", 12, "Pungiglione|3|1d6+3|Perforante|1d4|Veleno", "Vola", "", "", 0]]],
	"steed": [10, 25, 10, 2, true, "Destriero", [
		["celestial", "Celestiale", 18, "Colpo ultraterreno|1.5|1d8|Radioso", "Una volta al giorno cura 2d8 più il livello", "", "", 0],
		["fey", "Fatato", 18, "Colpo ultraterreno|1.5|1d8|Psichico", "Una volta al giorno teletrasporta sé e il cavaliere di 18 m", "", "", 0],
		["fiend", "Immondo", 18, "Colpo ultraterreno|1.5|1d8|Necrotico", "Una volta al giorno spaventa chi ha entro 18 m (TS Sag)", "", "", 0]]],
	"dead": [13, 13, 0, 3, false, "Non morto", [
		["skeleton", "Scheletro", 9, "Spada corta|1.5|1d6+3|Perforante;Arco corto|24/96|1d6+3|Perforante", "", "", "Veleno", 0],
		["zombie", "Zombi", 6, "Schianto|1.5|1d8+1|Contundente", "A 0 PF: TS Cos CD 5 + danni per restare a 1", "", "Veleno", 2]]],
	"ghoul": [12, 22, 0, 6, false, "Non morto", [
		["ghoul", "Ghoul", 9, "Artigli|1.5|2d4+2|Tagliente", "Gli artigli paralizzano: TS Cos CD 10", "", "Veleno", 0]]],
	"object": [15, 10, 0, 5, false, "Costrutto", [
		["object", "Oggetto animato", 9, "Schianto|1.5|1d4+3|Forza", "", "", "Veleno, Psichico", 0]]],
	"familiar": [11, 1, 0, 1, false, "Famiglio", [
		["owl", "Gufo", 18, "", "Vola; niente attacchi di opportunità. Usa Aiuto", "", "", 0], ["cat", "Gatto", 12, "", "Furtivo. Usa Aiuto", "", "", 0],
		["raven", "Corvo", 15, "", "Vola. Usa Aiuto", "", "", 0], ["hawk", "Falco", 18, "", "Vola. Usa Aiuto", "", "", 0],
		["rat", "Topo", 6, "", "Piccolo e nascosto. Usa Aiuto", "", "", 0], ["spider", "Ragno", 6, "", "Si arrampica. Usa Aiuto", "", "", 0]]],
}
const DEFAULT_ATTACKS := {"skeleton": 4, "zombie": 3, "ghoul": 4, "object": 0}


static func choices(kind: String) -> Array:
	return KINDS[kind][6].map(func(v): return [v[0], v[1]])


## How many come, by the slot.
static func _count(kind: String, slot: int) -> int:
	match kind:
		"dead":
			return 1 + 2 * maxi(0, slot - 3)
		"ghoul":
			return 3 + maxi(0, slot - 6)
		"object":
			return 4 + 2 * maxi(0, slot - 5)
	return 1


## Brings the creatures of a spell. Those of the same spell leave first.
static func cast(st, by: String, a: Dictionary, pick: String, slot: int, spell: String, lines: Array) -> Array:
	var kind := Spells.flag(str(a.flags), "sum")
	if not KINDS.has(kind):
		return []
	var k: Array = KINDS[kind]
	var v: Array = k[6][0]
	for x in k[6]:
		if str(x[0]) == pick:
			v = x
	var lv := maxi(slot, int(k[3]))
	var caster: Dictionary = st.find_entity(by)
	var conc := bool(a.get("conc", false))
	if not kind in ["dead", "ghoul"]:
		remove(st, st.monsters().filter(func(m): return str(m.get("summon", {}).get("by", "")) == by and str(m.summon.name) == spell))
	var out: Array = []
	for i in _count(kind, slot):
		var plus := lv if bool(k[4]) else 0
		var hp := maxi(1, int(k[1]) + int(v[7]) + int(k[2]) * (lv - int(k[3])))
		var hit := int(DEFAULT_ATTACKS.get(str(v[0]), int(a.bonus)))
		if kind == "object":
			hit = int(a.bonus)
		var times := maxi(1, int(lv / 2.0)) if bool(k[4]) and kind != "steed" else 1
		var notes: Array = []
		for at in str(v[3]).split(";", false):
			var p: PackedStringArray = at.split("|")
			var reach := "gittata %s m" % (p[1] if p[1].contains("/") else p[1] + "/" + p[1]) if p[1].contains("/") or float(p[1]) > 3.0 else ("portata %s m" % p[1].replace(".", ","))
			notes.append("%s +%d, %s %s%s (%s)" % [p[0], hit, Actions._with_mod(p[2], plus), p[3].to_lower(), " + %s %s" % [p[4], p[5].to_lower()] if p.size() > 5 else "", reach])
		var text := ". ".join(notes)
		if times > 1 and not notes.is_empty():
			text = "Multiattacco: %s attacchi. %s" % [["due", "due", "due", "tre", "quattro"][clampi(times, 0, 4)], text]
		if kind == "dragon":
			text += ". Soffio (cono di 9 m): 2d6 %s, TS Des CD %d, metà se riesce" % [str(v[0]).to_lower(), int(a.dc)]
		if str(v[4]) != "":
			text += ". " + str(v[4])
		var label := "%s di %s" % [v[1] if kind in ["dead", "ghoul", "object", "familiar"] else "%s (%s)" % [k[5], str(v[1]).to_lower()], GameState.first_name(str(caster.name))]
		if _count(kind, slot) > 1:
			label += " %d" % (st.monsters().filter(func(m): return str(m.name).begins_with(label)).size() + 1)
		var m: Dictionary = st.add_monster({"name": label, "kind": str(k[5]), "ac": int(k[0]) + plus, "hp_max": hp, "init_mod": 0, "notes": text.trim_prefix(". "),
			"revealed": true, "space": 1 if not kind in ["dragon", "steed", "insect", "construct"] else 2, "xp": 0, "resist": str(v[5]), "immune": str(v[6]),
			"ally": st.side(by) == "pc", "owner": by, "speed": int(v[2]), "summon": {"by": by, "name": spell, "conc": conc}})
		out.append(m)
		_seat(st, by, str(m.id))
		lines.append("   Arriva %s: CA %d, %d PF" % [m.name, int(m.ac), hp])
	if not out.is_empty():
		lines.append("   Agisce subito dopo %s, dal suo telefono" % GameState.first_name(str(caster.name)))
	return out


## A place on the map and one in the order, right after the caster.
static func _seat(st, by: String, ref: String) -> void:
	var at: Vector2i = st.map_pos(by)
	if at.x >= 0:
		var mp := str(st.data.map_active)
		var q: Vector2i = st.free_square(mp, at.x + 1, at.y, ref)
		if q.x >= 0:
			st.place_token(mp, ref, q.x, q.y)
	if not bool(st.ini().active) or not st.in_combat(by):
		return
	var list: Array = st.ini().combatants
	st._combat_add(ref)
	var me: Dictionary = list.pop_back()
	for i in list.size():
		if str(list[i].ref) == by:
			me.score = list[i].score
			me.tie = int(list[i].get("tie", 0)) - 1
			var j := i + 1
			while j < list.size() and str(st.find_entity(str(list[j].ref)).get("owner", "")) == by:
				j += 1
				me.tie = int(me.tie) - 1
			list.insert(j, me)
			return
	list.append(me)


## Takes creatures away without the noise of a defeat.
static func remove(st, gone: Array) -> void:
	for m in gone:
		var id := str(m.id)
		var ini: Dictionary = st.ini()
		var list: Array = ini.combatants
		for i in list.size():
			if str(list[i].ref) == id and str(ini.current) == str(list[i].id) and list.size() > 1:
				ini.current = list[(i + 1) % list.size()].id
		ini.combatants = list.filter(func(c): return str(c.ref) != id)
		for mp in st.data.get("maps", []):
			mp.tokens = mp.tokens.filter(func(t): return str(t.ref) != id)
		st.data.monsters.erase(m)


## Creatures whose spell is over, or who fell. Called at every change.
static func sweep(st) -> void:
	if st.busy > 0 or not st.data.has("monsters"):
		return
	var gone: Array = st.data.monsters.filter(func(m):
		if not m.has("summon"):
			return false
		var by: Dictionary = st.find_entity(str(m.summon.by))
		return by.is_empty() or int(m.get("hp", 0)) <= 0 or (bool(m.summon.conc) and str(by.get("concentration", "")) != str(m.summon.name)))
	if not gone.is_empty():
		remove(st, gone)
