extends SceneTree
## What used to be done by hand and now happens by itself: areas that stay on
## the map, creatures called by a spell, class features, sides, hidden sums.

var bad := 0


func check(name: String, ok: bool, info: Variant = "") -> void:
	print("%s %s %s" % ["ok  " if ok else "FAIL", name, info if not ok else ""])
	bad += 0 if ok else 1


func grid_image() -> Image:
	var img := Image.create(1500, 1100, false, Image.FORMAT_RGB8)
	img.fill(Color(0.7, 0.7, 0.7))
	return img


var st: GameState
var mp: Dictionary


func hero(name: String, cls: String, lv: int, more := {}) -> Dictionary:
	var h: Dictionary = st.add_character(name, "")
	var d := {"cls": cls, "level": lv, "hp_max": 40, "hp": 40, "ac": 14, "prof": 2 + int((lv - 1) / 4.0), "ab": {"FOR": 16, "DES": 14, "COS": 14, "INT": 16, "SAG": 16, "CAR": 16},
		"slots_max": [4, 3, 3, 3, 2, 1, 1, 1, 1], "slots_used": [0, 0, 0, 0, 0, 0, 0, 0, 0]}
	d.merge(more, true)
	st.update_character(h.id, d)
	return st.find_entity(h.id)


func foe(name: String, x: int, y: int, more := {}) -> Dictionary:
	var d := {"name": name, "hp_max": 200, "ac": 5, "init_mod": 0, "revealed": true, "notes": "Artigli +4, 1d6+2 taglienti"}
	d.merge(more, true)
	var m: Dictionary = st.add_monster(d)
	st.place_token(mp.id, m.id, x, y)
	return m


func act(id: String, name: String) -> Dictionary:
	for a in Actions.list_for(st, id):
		if str(a.name) == name:
			return a
	return {}


## Casts a spell at will: the slot of its own level, plenty of them.
func cast(who: Dictionary, name: String, targets: Array, opts := {}) -> Dictionary:
	var a := act(who.id, name)
	if a.is_empty():
		return {"ok": false, "error": "non in elenco: " + name, "lines": []}
	st.ini().econ = {}
	who.slots_used = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	opts["slot"] = opts.get("slot", int(a.lvl))
	return Actions.resolve(st, who.id, a, targets, opts)


## As the phone does: the position in the list, the name, the targets.
func by_phone(id: String, name: String, targets: Array, more := {}) -> Dictionary:
	var acts := Actions.phone_actions(st, id)
	for i in acts.size():
		if str(acts[i].name) == name:
			more.merge({"i": i, "name": name, "targets": targets})
			return Actions.phone_act(st, id, more)
	return {"ok": false, "error": "non in elenco: " + name, "lines": []}


func turn_of(id: String) -> void:
	for i in 20:
		if str(st.current_combatant().get("ref", "")) == id:
			return
		st.next_turn()


func _init() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Prova")
	st.rng.seed = 42
	mp = st.add_map("Prato", grid_image())
	mp.cell = 50.0
	st.set_map_active(mp.id)
	var spells := "Ragnatela, Palla di fuoco, Evoca bestia, Animare i morti, Nube maleodorante, Oscurità, Silenzio, Immagine speculare, Santuario, Muro di fuoco, Aiuto, Bacche benefiche, Spiriti guardiani, Dissolvi magie, Passo velato, Animale messaggero"
	var w := hero("Ana", "Mago", 9, {"spells": Array(spells.split(", ")).map(func(n): return {"name": n, "lvl": 1, "prep": true})})
	var f := hero("Bo", "Guerriero", 5, {"attacks": [{"name": "Spada lunga", "bonus": 9, "damage": "1d8+4", "type": "Tagliente"}]})
	st.place_token(mp.id, w.id, 3, 5)
	st.place_token(mp.id, f.id, 4, 8)
	var g1 := foe("Goblin 1", 10, 5)
	var g2 := foe("Goblin 2", 11, 5)
	var g3 := foe("Goblin 3", 11, 6)
	print("known: ", Actions.list_for(st, w.id).map(func(a): return a.name))

	# the order of play: monsters rolled by the app, starts by itself
	st.combat_start([w.id, f.id, g1.id, g2.id, g3.id])
	for c in st.ini().combatants.duplicate():
		if c.score == null:
			st.set_initiative(c.id, 15)
	await process_frame
	turn_of(w.id)
	check("turno della maga", str(st.current_combatant().ref) == w.id)

	# aiming: the app finds the best place and leaves friends out
	var fb := act(w.id, "Palla di fuoco")
	check("palla di fuoco in elenco", not fb.is_empty())
	var put := AreaAim.best(st, w.id, fb, w.id)
	check("mira: prende i tre goblin e nessun amico", put.targets.size() == 3 and not put.targets.has(f.id) and not put.targets.has(w.id), put)
	var there := AreaAim.best(st, w.id, fb, w.id, Vector2(20.5, 15.5))
	check("mira spostata con un tocco", there.targets.is_empty() and float(there.shape.x0) > 15.0, there)

	# phone: one message is enough, no targets and no place given
	var pt := Actions.phone_turn(st, w.id)
	var i := -1
	for k in pt.actions.size():
		if str(pt.actions[k].name) == "Palla di fuoco":
			i = k
	check("telefono: azione con mira", i >= 0 and bool(pt.actions[i].aim))
	var hp := int(g1.hp) + int(g2.hp) + int(g3.hp)
	var r := Actions.phone_act(st, w.id, {"i": i, "name": "Palla di fuoco", "targets": [], "slot": 3})
	check("telefono: lancia senza scegliere niente", r.ok and int(g1.hp) + int(g2.hp) + int(g3.hp) < hp, r)

	# web: stays, holds who starts there, ends with concentration
	r = cast(w, "Ragnatela", [], {"shape": AreaAim.best(st, w.id, act(w.id, "Ragnatela"), w.id).shape})
	check("ragnatela sulla mappa", r.ok and Zones.all(st).size() == 1, r)
	check("ragnatela: terreno difficile", mp.get("difficult", []).size() > 0)
	var pv: Dictionary = st.player_view(w.id).map
	check("ragnatela vista dai telefoni", pv.zones.size() == 1 and pv.zones[0].cells.size() > 0, pv.zones)
	w.concentration = ""
	st.touch()
	check("fine concentrazione: sparisce e il terreno torna normale", Zones.all(st).is_empty() and mp.get("difficult", []).is_empty(), mp.get("difficult", []))

	# summoned beast
	r = cast(w, "Evoca bestia", [], {"pick": "land", "slot": 3})
	var pets: Array = st.monsters().filter(func(m): return m.has("summon"))
	check("bestia evocata", r.ok and pets.size() == 1, r)
	if pets.size() == 1:
		var pet: Dictionary = pets[0]
		check("CA e PF per slot", int(pet.ac) == 14 and int(pet.hp_max) == 35, pet)
		check("sta vicino a chi la chiama", st.map_dist_m(w.id, pet.id) <= 3.0, st.map_dist_m(w.id, pet.id))
		check("è un'alleata", st.friends(w.id, pet.id) and not st.friends(g1.id, pet.id))
		st.next_turn()
		check("agisce subito dopo", str(st.current_combatant().ref) == pet.id, st.current_combatant())
		check("la gioca la maga dal telefono", st.hand(w.id) == pet.id and str(Actions.phone_turn(st, w.id).get("as", "")) == str(pet.name))
		check("nemici: i goblin", Actions.phone_turn(st, w.id).targets.filter(func(t): return not t.ally and not t.me).size() == 3)
		st.change_hp(pet.id, -99)
		st.touch()
		check("a 0 PF sparisce", st.find_entity(pet.id).is_empty() and st.token_of(mp, pet.id).is_empty() if st.has_method("token_of") else st.find_entity(pet.id).is_empty())
	r = cast(w, "Evoca bestia", [], {"pick": "air", "slot": 2})
	w.concentration = ""
	st.touch()
	check("fine concentrazione: la bestia se ne va", st.monsters().filter(func(m): return m.has("summon")).is_empty())

	# class features
	turn_of(f.id)
	st.change_hp(f.id, -25)
	r = Actions.resolve(st, f.id, act(f.id, "Recuperare energie"), [f.id])
	check("recuperare energie", r.ok and int(f.hp) > 15 and int(f.res_used.get("secondwind", 0)) == 1, r)
	st.place_token(mp.id, f.id, 10, 6)
	check("due attacchi", by_phone(f.id, "Spada lunga", [g1.id]).ok and by_phone(f.id, "Spada lunga", [g1.id]).ok)
	check("azione spesa", Actions.action_cost(st, f.id, act(f.id, "Spada lunga")) == "")
	r = by_phone(f.id, "Azione impetuosa", [])
	check("azione impetuosa: si attacca ancora", r.ok and Actions.action_cost(st, f.id, act(f.id, "Spada lunga")) != "", r)

	# monk
	var m := hero("Mia", "Monaco", 5, {"attacks": [{"name": "Colpo senz'armi", "bonus": 9, "damage": "1d8+4", "type": "Contundente"}]})
	st.place_token(mp.id, m.id, 12, 5)
	st._combat_add(m.id)
	turn_of(m.id)
	by_phone(m.id, "Colpo senz'armi", [g2.id])
	var n0 := int(m.get("res_used", {}).get("focus", 0))
	r = by_phone(m.id, "Raffica di colpi", [g2.id])
	check("raffica: due colpi e un punto", r.ok and int(m.res_used.get("focus", 0)) == n0 + 1, r)
	check("colpo stordente proposto dopo un colpo", ClassActs.follow_ups(st, m.id, Actions.list_for(st, m.id)).any(func(x): return x.name == "Colpo stordente"), st.ini().get("last_hit"))

	# paladin and bard
	var p := hero("Pio", "Paladino", 5, {})
	st.place_token(mp.id, p.id, 9, 6)
	st._combat_add(p.id)
	turn_of(p.id)
	st.change_hp(f.id, -int(f.hp) + 10)
	r = Actions.resolve(st, p.id, act(p.id, "Imposizione delle mani"), [f.id])
	check("imposizione: cura quanto manca, conta la riserva", r.ok and int(f.hp) == 35 and int(p.res_used.get("layhands", 0)) == 25, [f.hp, p.get("res_used"), r])
	var b := hero("Bea", "Bardo", 5, {})
	st.place_token(mp.id, b.id, 9, 8)
	st._combat_add(b.id)
	turn_of(b.id)
	r = Actions.resolve(st, b.id, act(b.id, "Ispirazione bardica"), [f.id])
	check("ispirazione segnata", r.ok and Marks.of(st, f.id).any(func(k): return str(k.name).contains("Ispirazione")), r)

	# wild shape
	var d := hero("Dea", "Druido", 5, {})
	st.place_token(mp.id, d.id, 9, 9)
	st._combat_add(d.id)
	turn_of(d.id)
	r = Actions.resolve(st, d.id, act(d.id, "Forma selvatica"), [d.id], {"pick": "wolf"})
	check("forma selvatica: PF temporanei e morso", r.ok and int(d.hp_temp) == 5 and not act(d.id, "Morso (lupo)").is_empty(), [r, d.hp_temp])
	st.ini().econ = {}
	r = Actions.resolve(st, d.id, act(d.id, "Torna te stesso"), [d.id])
	check("torna se stessa", r.ok and act(d.id, "Morso (lupo)").is_empty(), r)

	# several spells that used to be only a reminder
	turn_of(w.id)
	r = cast(w, "Immagine speculare", [w.id])
	check("immagine speculare", r.ok, r)
	st.place_token(mp.id, w.id, 8, 7)
	r = cast(w, "Aiuto", [w.id, f.id])
	check("aiuto alza i PF massimi", r.ok and int(f.hp_max) == 45, [r, f.hp_max])
	r = cast(w, "Bacche benefiche", [w.id])
	check("bacche in tasca", r.ok and int(w.get("berries", 0)) == 10, r)
	st.rest(true)
	check("riposo lungo: tutto torna normale", int(f.hp_max) == 40 and not f.has("aid") and not w.has("berries"), f.hp_max)

	# every creature a spell can call has its numbers
	for kind in Summons.KINDS:
		for c in Summons.choices(kind):
			var made := Summons.cast(st, w.id, {"flags": "sum=" + kind, "conc": false, "bonus": 7, "dc": 15}, str(c[0]), 6, "Prova " + kind, [])
			var acts := Actions.list_for(st, made[0].id).filter(func(a): return str(a.mode) == "attack" and str(a.group) != "Generiche")
			if made.is_empty() or (kind != "familiar" and acts.is_empty()):
				check("evocazione %s %s" % [kind, c[0]], false, made)
			Summons.remove(st, made)
	check("evocazioni tolte senza lasciare pedine", mp.tokens.all(func(t): return not st.find_entity(str(t.ref)).is_empty()))

	# every choice a spell asks for exists
	for sp in Spells.LIST:
		var fl := str(sp[sp.size() - 1])
		var pk := Spells.flag(" ".join(sp.map(func(x): return str(x))), "pick")
		if pk != "" and Actions.picks(pk).is_empty():
			check("scelta di %s" % sp[1], false, pk)
	print("auto test: %s" % ("OK" if bad == 0 else "%d FAIL" % bad))
	quit(0 if bad == 0 else 1)
