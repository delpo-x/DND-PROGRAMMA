extends SceneTree
# Guided level up: class data, choices and numbers, all classes and subclasses
# from 1 to 20. godot --headless --path . -s tests/levelup_test.gd

const Net := preload("res://scripts/net.gd")

var fails := 0
var st: GameState
var rng := RandomNumberGenerator.new()


func check(name: String, ok: bool, info = "") -> void:
	if not ok or not name.begins_with("."):  # "." = said only when it fails
		print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func hero(cls: String, level := 1, ab := {}) -> Dictionary:
	var ch := Rules.blank_character("Prova")
	ch.merge({"cls": cls, "level": level, "prof": Rules.prof_for(level), "hp": 20, "hp_max": 20}, true)
	ch.ab = {"FOR": 14, "DES": 14, "COS": 14, "INT": 14, "SAG": 14, "CAR": 14}
	ch.ab.merge(ab, true)
	Rules.sync_slots(ch)
	return ch


func ask(p: Dictionary, key: String) -> Dictionary:
	for a in p.asks:
		if a.key == key or a.title == key:
			return a
	return {}


## Answers every question at random (always as many as asked), as many times
## as new ones appear. Goes through JSON like the answers of a phone.
func fill(ch: Dictionary, cls: String, fixed := {}) -> Dictionary:
	var picks: Dictionary = fixed.duplicate(true)
	for i in 14:
		var p: Dictionary = JSON.parse_string(JSON.stringify(LevelUp.plan(ch, cls, picks)))
		var again := false
		for a in p.asks:
			if a.sel.size() < int(a.n) and not (int(a.min) == 0 and picks.has(a.key)):
				var free: Array = a.opts.filter(func(o): return o[3] == "" and not a.sel.has(o[0]))
				var sel: Array = a.sel.duplicate()
				while sel.size() < int(a.n):
					var k := rng.randi_range(0, free.size() - 1)
					sel.append(free[k][0])
					free.remove_at(k)
				picks[a.key] = sel
				again = true
				if bool(a.re):
					break
		if not again:
			break
	return picks


func climb(ch: Dictionary, cls: String, picks := {}) -> Dictionary:
	var r := LevelUp.finish(ch, cls, fill(ch, cls, picks), rng)
	check(".%s %d sale" % [cls, int(ch.level)], r.ok, r.error)
	return r.get("sheet", ch)


func has_line(r: Dictionary, txt: String) -> bool:
	return r.lines.any(func(l): return str(l).contains(txt))


func _init() -> void:
	rng.seed = 7
	_data()
	_sweep()
	_cases()
	_table()
	print("levelup_test: %s" % ("OK" if fails == 0 else "%d FAILS" % fails))
	quit(1 if fails else 0)


func _data() -> void:
	var n := 0
	for id in ClassData.ORDER:
		var c: Dictionary = ClassData.CLASSES[id]
		check(".quattro sottoclassi " + id, c.subs.size() == 4)
		check(".dado " + id, Rules.hit_die(c.name) == int(c.die), Rules.hit_die(c.name))
		check(".parola " + id, LevelUp.class_id(c.name) == id)
		var lists: Array = [c.feats]
		for k in c.subs:
			lists.append(c.subs[k].feats)
			check(".sottoclasse dal testo " + k, LevelUp.sub_of({"cls": "%s (%s)" % [c.name, k], "level": 5}, id) == k)
			for lv in c.subs[k].get("sp", {}):
				for s in c.subs[k].sp[lv]:
					check(".incantesimo " + s, SpellLists.OF.has(s), k)
		for l in lists:
			for f in l:
				n += 1
				check(".privilegio %s" % f[1], int(f[0]) >= 1 and int(f[0]) <= 20 and str(f[2]).length() <= 400)
	check("privilegi", n > 380, n)
	check("ogni incantesimo ha le sue classi", Spells.LIST.all(func(s): return LevelUp.top_spell("mago", 20) >= int(s[1]) and SpellLists._of(s)[0] != ""))
	check("talenti", ClassData.FEATS.size() + ClassData.ORIGIN.size() + ClassData.BOONS.size(), ClassData.FEATS.size())


## Every class with every subclass, one level at a time.
func _sweep() -> void:
	var done := 0
	for id in ClassData.ORDER:
		var c: Dictionary = ClassData.CLASSES[id]
		for k in c.subs:
			var ch := hero(c.name)
			var chosen := 0
			var cant := 0
			for lv in range(2, 21):
				var picks := fill(ch, id, {"sub": [k], "swap": []})
				var r := LevelUp.finish(ch, id, picks, rng)
				check(".%s %s %d" % [id, k, lv], r.ok, r.error)
				if not r.ok:
					return
				for s in picks.get("spells", []):
					chosen += 1
					check(".livello dell'incantesimo", int(Spells.find(s)[1]) <= LevelUp.top_spell(id, lv, c.subs[k].has("caster")), "%s %s %d" % [k, s, lv])
				cant += picks.get("cant", []).size()
				check(".PF salgono", int(r.sheet.hp_max) > int(ch.hp_max), r.lines[1])
				ch = r.sheet
				check(".livello", int(ch.level) == lv and int(ch.prof) == Rules.prof_for(lv) and str(ch.cls) == str(c.name))
				check(".caratteristiche", Rules.ABILITIES.all(func(a): return int(ch.ab[a]) <= (30 if lv >= 19 else 20)), ch.ab)
				var names: Array = ch.spells.map(func(s): return s.name)
				check(".niente doppioni", names.all(func(s): return names.count(s) == 1), names)
				done += 1
			check(".sottoclasse segnata", LevelUp.sub_of(ch, id) == k)
			var third: bool = c.subs[k].has("caster")
			if third:
				check(".preparati", chosen == 13, [k, chosen])
				check(".slot da un terzo", ch.slots_max == [4, 3, 3, 1, 0, 0, 0, 0, 0], ch.slots_max)
				check(".CD con l'Intelligenza", Rules.spell_numbers(ch)[2] == "INT")
			elif c.has("book"):
				check(".libro", chosen == 38, chosen)
				check(".preparati del mago", ch.spells.filter(func(s): return int(s.lvl) > 0 and s.prep).size() <= 25 + 6, k)
			elif c.has("prep"):
				check(".preparati", chosen == int(c.prep[19]) - int(c.prep[0]), [k, chosen])
			if c.has("cantrips"):
				check(".trucchetti", cant == int(c.cantrips[-1][1]) - int(c.cantrips[0][1]), [k, cant])
			if c.has("invocations"):
				var inv: Array = ch.feats.filter(func(f): return str(f.n).begins_with("Supplica: "))
				check(".suppliche", inv.size() == 9, inv.size())
			for f in c.subs[k].feats:
				check(".privilegio in scheda", ch.feats.any(func(x): return str(x.n).begins_with(str(f[1])) or str(x.n).contains(": ")), f[1])
			var again := hero("")
			Rules.merge_sheet(again, JSON.parse_string(JSON.stringify(ch)))
			check(".la scheda si rilegge uguale", again.feats.size() == ch.feats.size() and again.subs == ch.subs and again.slots_max == ch.slots_max and again.skills.size() == ch.skills.size(), k)
			check(".livello 21", not LevelUp.plan(ch).ok)
	check("livelli saliti", done == 48 * 19, done)


func _cases() -> void:
	# fighter 4 to 5
	var g := hero("Guerriero", 4, {"FOR": 16, "DES": 14, "COS": 14})
	g.attacks = [{"name": "Spada lunga", "bonus": 5, "damage": "1d8+3 taglienti"}, {"name": "Arco lungo", "bonus": 4, "damage": "1d8+2"}]
	var r := LevelUp.finish(g, "guerriero", {"sub": ["Campione"]}, rng)
	check("guerriero 5: media 6 + Costituzione 2", int(r.sheet.hp_max) == 28 and int(r.sheet.hp) == 28, r.lines[1])
	check("guerriero 5: attacchi +1 dalla competenza", int(r.sheet.attacks[0].bonus) == 6 and int(r.sheet.attacks[1].bonus) == 5 and r.sheet.attacks[0].damage == "1d8+3 taglienti")
	check("guerriero 5: due attacchi", Actions.attacks_per_action(g) == 1 and Actions.attacks_per_action(r.sheet) == 2)
	check("senza la sottoclasse non finisce", not LevelUp.finish(g, "guerriero", {}, rng).ok, LevelUp.finish(g, "guerriero", {}, rng).error)
	# +2 Strength at 6, then the magic +1 stays
	var g6 := hero("Guerriero", 5, {"FOR": 16, "COS": 15})
	g6.subs = {"guerriero": "Campione"}
	g6.attacks = [{"name": "Spada lunga +1", "bonus": 7, "damage": "1d8+4"}, {"name": "Balestra leggera", "bonus": 5, "damage": "1d8+2"}, {"name": "Spada corta (mano secondaria)", "bonus": 6, "damage": "1d6"}]
	r = LevelUp.finish(g6, "guerriero", {"c8": ["+2"], "c8a": ["FOR"]}, rng)
	check("aumento: domanda giusta", r.ok, r.error)
	check("Forza 18: spada +8, 1d8+5", int(r.sheet.ab.FOR) == 18 and int(r.sheet.attacks[0].bonus) == 8 and r.sheet.attacks[0].damage == "1d8+5", r.sheet.attacks[0])
	check("la balestra non cambia", int(r.sheet.attacks[1].bonus) == 5 and r.sheet.attacks[1].damage == "1d8+2")
	check("la mano secondaria sale solo nel colpire", int(r.sheet.attacks[2].bonus) == 7 and r.sheet.attacks[2].damage == "1d6", r.sheet.attacks[2])
	# Constitution 15 to 16: one more for every level already taken
	r = LevelUp.finish(g6, "guerriero", {"c8": ["+1"], "c8a": ["COS", "DES"], "hp": ["real"], "hpd": ["9"]}, rng)
	check("Costituzione 16: 9 + 3 + 5 livelli", int(r.sheet.hp_max) == 20 + 9 + 3 + 5, r.lines[1])
	r = LevelUp.finish(g6, "guerriero", {"c8": ["Robusto"]}, rng)
	check("Robusto: 6 + 2 + 12", int(r.sheet.hp_max) == 40, r.lines[1])
	r = LevelUp.finish(g6, "guerriero", {"c8": ["Resiliente"], "c8a": ["SAG"]}, rng)
	check("Resiliente dà il tiro salvezza", r.sheet.saves.has("SAG") and int(r.sheet.ab.SAG) == 15, r.sheet.saves)
	check("talento con requisito", ask(LevelUp.plan(hero("Guerriero", 5, {"DES": 10}), "guerriero"), "c8").opts.any(func(o): return o[0] == "Furtivo" and o[3] == "serve Destrezza 13"))
	r = LevelUp.finish(g6, "guerriero", {"c8": ["+2"], "c8a": ["FOR"], "hp": ["roll"]}, rng)
	check("tira il programma", r.ok and int(r.sheet.hp_max) >= 23 and int(r.sheet.hp_max) <= 32, r.lines[1])
	# someone on the ground stays there
	g6.hp = 0
	check("a 0 PF resta a terra", int(LevelUp.finish(g6, "guerriero", {"c8": ["+2"], "c8a": ["FOR"]}, rng).sheet.hp) == 0)
	# monk: armour class without armour, speed
	var m := hero("Monaco", 5, {"DES": 16, "SAG": 14})
	m.subs = {"monaco": "Combattente dell'Ombra"}
	m.ac = 15
	m.speed = 12
	r = LevelUp.finish(m, "monaco", {}, rng)
	check("monaco 6: velocità", int(r.sheet.speed) == 14, r.sheet.speed)
	var m8 := hero("Monaco", 7, {"DES": 17, "SAG": 15})
	m8.ac = 15
	m8.subs = m.subs
	r = LevelUp.finish(m8, "monaco", {"c13": ["+1"], "c13a": ["DES", "SAG"]}, rng)
	check("monaco: CA 15, ora 17", r.ok and int(r.sheet.ac) == 17, r.get("lines", r.error))
	# spells
	var z := hero("Mago", 4, {"INT": 16})
	z.spells = [{"name": "Dardo di fuoco", "lvl": 0, "prep": true}, {"name": "Dardo incantato", "lvl": 1, "prep": true}]
	z.subs = {"mago": "Invocatore"}
	var p := LevelUp.plan(z, "mago")
	var sp := ask(p, "spells")
	check("mago 5: due nel libro, fino al 3°", int(sp.n) == 2 and sp.opts.any(func(o): return o[0] == "fireball") and not sp.opts.any(func(o): return o[0] == "blight" or o[0] == "magic missile" or o[0] == "cure wounds"))
	r = LevelUp.finish(z, "mago", {"spells": ["fireball", "blight"]}, rng)
	check("un incantesimo fuori lista non entra", r.ok and r.sheet.spells.size() == 3 and has_line(r, "2 di 3°"), r.get("lines"))
	check("meno incantesimi del dovuto: si può", LevelUp.finish(z, "mago", {}, rng).ok)
	var w := hero("Warlock", 4, {"CAR": 16})
	w.spells = [{"name": "Maledizione", "lvl": 1, "prep": true}]
	w.subs = {"warlock": "Patrono Immondo"}
	w.feats = [{"n": "Supplica: Patto della Lama", "t": "", "l": ""}]
	p = LevelUp.plan(w, "warlock", {"inv": ["Lama assetata"], "swap": ["Maledizione"]})
	check("warlock 5: suppliche", int(ask(p, "inv").n) == 2 and ask(p, "inv").sel == ["Lama assetata"], ask(p, "inv").sel)
	check("warlock 5: cambiare un incantesimo ne fa scegliere due", int(ask(p, "spells").n) == 2, ask(p, "spells").n)
	r = LevelUp.finish(w, "warlock", {"inv": ["Lama assetata", "Vista del diavolo"], "swap": ["Maledizione"], "spells": ["hypnotic pattern", "fly"]}, rng)
	check("warlock 5: due slot di 3°, due attacchi", r.sheet.slots_max == [0, 0, 2, 0, 0, 0, 0, 0, 0] and Actions.attacks_per_action(r.sheet) == 2)
	check("warlock 5: via Maledizione, dentro Palla di fuoco del patrono", not r.sheet.spells.any(func(s): return s.name == "Maledizione") and r.sheet.spells.any(func(s): return Spells.find(s.name) == Spells.find("fireball")), r.sheet.spells)
	p = LevelUp.plan(hero("Warlock", 4), "warlock", {})
	check("supplica senza il patto: spiegata", ask(p, "inv").opts.any(func(o): return o[0] == "Lama assetata" and o[3] == "serve Patto della Lama"))
	# subclass never written: asked late
	p = LevelUp.plan(hero("Ranger", 10), "ranger")
	check("sottoclasse mancante al 10°", ask(p, "sub").opts.size() == 4 and str(ask(p, "sub").note).contains("nella scheda non c'è"))
	check("sottoclasse già nel testo", ask(LevelUp.plan(hero("Ranger (Cacciatore)", 10), "ranger"), "sub").is_empty())
	# multiclass
	var b := hero("Guerriero (Campione)", 5, {"FOR": 16, "INT": 8})
	var cc := LevelUp.class_choices(b)
	check("multiclasse: requisiti", cc[0][0] == "guerriero" and cc.any(func(c): return c[0] == "mago" and c[3] == "serve Intelligenza 13") and cc.any(func(c): return c[0] == "chierico" and c[3] == ""))
	check("multiclasse: chi non ha 13 nella sua", LevelUp.class_choices(hero("Mago", 5, {"INT": 12})).any(func(c): return c[0] == "chierico" and str(c[3]).begins_with("per una seconda")))
	var b2 := climb(b, "chierico")
	check("multiclasse: testo e sottoclasse", b2.cls == "Guerriero 5 / Chierico 1" and LevelUp.sub_of(b2, "guerriero") == "Campione" and int(b2.level) == 6, [b2.cls, b2.subs])
	check("multiclasse: PF del chierico", int(b2.hp_max) == 20 + 5 + 2, b2.hp_max)
	check("multiclasse: slot, CD con Saggezza, due attacchi", b2.slots_max[0] == 2 and Rules.spell_numbers(b2)[2] == "SAG" and Actions.attacks_per_action(b2) == 2)
	check("multiclasse: 4 incantesimi e 3 trucchetti", b2.spells.size() == 7, b2.spells.size())
	check("guerriero 1 / barbaro 5 non ha tre attacchi", Actions.attacks_per_action(hero("Guerriero 1 / Barbaro 10", 11)) == 2)
	check("paladino 3 / stregone 4: slot da 6", Rules.slots_for(hero("Paladino 3 / Stregone 4", 7)) == [4, 3, 3, 0, 0, 0, 0, 0, 0])
	var pw := hero("Warlock 3 / Mago 2", 5)
	check("warlock 3 / mago 2: slot sommati", pw.slots_max == [3, 2, 0, 0, 0, 0, 0, 0, 0], pw.slots_max)
	# errors
	check("classe ignota", not LevelUp.plan(hero("Artefice", 3)).ok, LevelUp.plan(hero("Artefice", 3)).error)
	check("classe vuota", not LevelUp.plan(hero("", 1)).ok)
	check("risposte sbagliate non rompono", LevelUp.plan(g, "guerriero", {"hp": "avg", "sub": 5, "c1": {"a": 1}}).ok)


## At the table: experience, permission of the master, phones.
func _table() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Test livelli")
	var net = Net.new()
	net.state = st
	var a: Dictionary = st.add_character("Aria", "")
	st.update_character(a.id, {"cls": "Barbaro", "level": 3, "hp_max": 30, "hp": 30, "ab": {"FOR": 16, "COS": 14, "DES": 12}})
	a = st.find_entity(a.id)
	a.xp = 2600
	var notes: Array = []
	st.notice.connect(func(t): notes.append(t))
	st.award_xp(50)
	check("PE: non ancora", notes.is_empty())
	st.award_xp(60)
	check("PE: avviso al 4°", notes.size() == 1 and str(notes[0]).contains("Aria (4°)"), notes)
	st.award_xp(10)
	check("PE: avviso una volta sola", notes.size() == 1)
	# foes got past without killing them are worth the same
	var gob: Dictionary = st.add_monster({"name": "Predone", "hp": 7, "xp": 50})
	var gob2: Dictionary = st.add_monster({"name": "Capo", "hp": 9, "xp": 70})
	st.ini().active = true
	st.ini().combatants = [{"id": "x1", "ref": a.id, "type": "pc", "score": 9}, {"id": "x2", "ref": gob.id, "type": "monster", "score": 8}, {"id": "x3", "ref": gob2.id, "type": "monster", "score": 7}]
	var had := int(a.xp)
	st.change_hp(gob.id, -20)
	check("fine: resta in piedi solo il capo", st.foes_left().size() == 1 and st.foes_left()[0].id == gob2.id, st.foes_left())
	st.foe_overcome(gob2.id)
	st.foe_overcome(gob2.id)
	st.foe_overcome(gob.id)
	st.combat_end()
	check("PE: sconfitto e superato", int(a.xp) == had + 120, int(a.xp) - had)
	check("cronaca: superati", st.data.chronicle.any(func(e): return str(e.text).contains("Superati senza ucciderli: Capo")))
	check("pronti a salire", st.xp_ready() == [[a.id, "Aria", 4]], st.xp_ready())
	check("scheda: progresso", str(st.player_view(a.id).me.progress.text).contains("bastano per il 4°"), st.progress_view(a))
	check("eroe creato a livello alto", LevelUp.xp_of({"level": 10, "xp": 0}) == 64000 and LevelUp.xp_next({"level": 10, "xp": 0}) == 85000)
	check("al massimo", LevelUp.xp_next({"level": 20, "xp": 0}) == -1)
	var phone := func(msg: Dictionary):
		net.clients[7] = {"ws": WebSocketPeer.new(), "role": "player", "char_id": a.id, "token": "testtoken7", "open": false}
		net._on_message(7, msg)
	var picks := {"c6": ["+2"], "c6a": ["FOR"], "sub": ["Cammino del Berserker"]}
	phone.call({"t": "lvl_do", "cls": "barbaro", "picks": picks})
	check("telefono: senza permesso resta al 3°", int(a.level) == 3)
	check("permesso", st.grant_level([a.id], 4) == ["Aria"] and int(a.lvl_ready) == 4)
	phone.call({"t": "lvl_do", "cls": "barbaro", "picks": {}})
	check("telefono: risposte mancanti, resta al 3°", int(a.level) == 3)
	phone.call({"t": "lvl_do", "cls": "barbaro", "picks": picks})
	check("telefono: sale al 4°", int(a.level) == 4 and int(a.ab.FOR) == 18 and int(a.lvl_ready) == 0, a.level)
	check("PF 30 + 7 + 2", int(a.hp_max) == 39, a.hp_max)
	check("cronaca", st.data.chronicle.any(func(c): return str(c.text).contains("Aria sale al 4° livello")))
	phone.call({"t": "lvl_do", "cls": "barbaro", "picks": picks})
	check("telefono: una volta sola", int(a.level) == 4)
	st.undo_tick(true)
	st._last_touch = -100000  # a change of its own, not the tail of the one before
	st.level_up(a.id, "barbaro", {})
	check("dal computer sempre", int(a.level) == 5 and Actions.attacks_per_action(a) == 2)
	st.undo_tick(true)
	st.undo()
	a = st.find_entity(a.id)
	check("Annulla: torna al 4°", int(a.level) == 4, a.level)
	st.level_up(a.id, "barbaro", {})
	check("pagina dei telefoni", FileAccess.file_exists("res://web/levelup.js") and net.ROUTES.has("/levelup.js"))
	st.level_up(a.id, "barbaro", {})
	check("Ira al 6°: 4 usi", Rules.resources(a)[0].max == 4)
	# short rest of a warlock with other slots
	var k: Dictionary = st.add_character("Kira", "")
	st.update_character(k.id, {"cls": "Warlock 3 / Mago 2", "level": 5})
	k = st.find_entity(k.id)
	k.slots_used = [2, 2, 0, 0, 0, 0, 0, 0, 0]
	k.res_used = {"arcane": 1}  # already spent today
	st.rest(false)
	check("riposo breve: tornano solo gli slot del patto", k.slots_used[0] == 2 and k.slots_used[1] == 0, k.slots_used)
	net.free()
