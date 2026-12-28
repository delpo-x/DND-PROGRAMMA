extends SceneTree
# Weapon masteries, Sneak Attack, the spell table, lasting effects and the
# animation events. godot --headless --path . -s tests/spells_test.gd

var fails := 0
var fx: Array = []


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func act(st: GameState, id: String, name: String) -> Dictionary:
	for a in Actions.phone_actions(st, id):
		if str(a.name) == name:
			return a
	return {}


## Resolves until the first attack roll comes out as asked ("hit" or "miss").
func until_res(st: GameState, id: String, a: Dictionary, on: Array, want: String, opts := {}) -> Array:
	for i in 80:
		var snap: Dictionary = st.data.duplicate(true)
		st.ini()["sneak"] = {}
		st.ini()["cleave"] = {}
		var r: Dictionary = Actions.resolve(st, id, a, on, opts)
		if not r.ok:
			return ["ERR " + str(r.error)]
		var first := str(r.lines.filter(func(l): return str(l).contains("vs CA"))[0])
		if first.contains("mancato") == (want == "miss"):
			return r.lines
		st.data = snap
	return ["never"]


func to_turn(st: GameState, id: String) -> void:
	for i in 12:
		if str(st.current_combatant().get("ref", "")) == id:
			return
		st.next_turn()


func has(lines: Array, word: String) -> bool:
	return "\n".join(lines).contains(word)


func _init() -> void:
	table()
	masteries()
	sneak()
	effects()
	events()
	print("spells test: %s" % ("OK" if fails == 0 else "%d FAILS" % fails))
	quit(1 if fails else 0)


func table() -> void:
	var bad: Array = []
	var levels := {}
	var modes := ["attack", "save", "auto", "heal", "effect"]
	for sp in Spells.LIST:
		var n: String = str(sp[0]).get_slice("|", 0)
		levels[int(sp[1])] = int(levels.get(int(sp[1]), 0)) + 1
		if sp.size() != 16 or not modes.has(sp[2]):
			bad.append(n + " row")
		if sp[2] == "save" and not Rules.ABILITIES.has(sp[3]):
			bad.append(n + " save")
		if str(sp[5]) != "" and not Rules.DAMAGE_TYPES.has(sp[5]):
			bad.append(n + " type")
		for c in str(sp[7]).split(",", false):
			if not Rules.CONDITIONS.any(func(x): return x[0] == c.strip_edges()):
				bad.append(n + " cond " + c)
		for f in ["rep", "then", "cure", "cure1"]:
			var v := Spells.flag(sp[11], f)
			for w in v.split(",", false):
				if not (Rules.ABILITIES.has(w) or Rules.CONDITIONS.any(func(x): return x[0] == w)):
					bad.append(n + " " + f + " " + w)
		var kind := Spells.flag(sp[11], "m")
		if kind != "" and not Marks.KINDS.has(kind):
			bad.append(n + " mark " + kind)
		for alias in str(sp[0]).split("|"):
			if Actions.find_spell(alias) != sp:
				bad.append("name " + alias)
		var a := Actions.spell_action(sp, n, 11, 7, 15, 4)
		if str(a.dmg) != "" and int(Actions.roll(GameState.new().rng, a.dmg).total) <= 0:
			bad.append(n + " dice " + a.dmg)
	check("every row of the spell table is sound", bad.is_empty(), bad.slice(0, 8))
	check("ten levels, 390 spells", levels.size() == 10 and Spells.LIST.size() == 390, levels)
	check("longest name wins", Actions.find_spell("Cura ferite di massa")[1] == 5 and Actions.find_spell("Cura ferite")[1] == 1)
	check("unknown names stay unknown", Actions.find_spell("Zuppa di cipolle").is_empty() and Actions.find_spell("").is_empty())
	var named: Array = Spells.in_text("Colpo di luce +5. Incantesimi CD 15: luce, dardo incantato, cura ferite di massa, blocca persone").map(func(s): return str(s[0]).get_slice("|", 0))
	check("spells in a monster's notes", named == ["Dardo incantato", "Cura ferite di massa", "Blocca persone"], named)
	check("none without the word incantesimi", Spells.in_text("Palla di fuoco disegnata sullo scudo").is_empty())
	var cross: Array = Weapons.LIST.filter(func(w): return not Weapons.MASTERY.has(w[5]))
	check("every weapon has a mastery", cross.is_empty(), cross)


func arena(attacks: Array, cls := "Guerriero", spells := []) -> Array:
	var st := GameState.new()
	st.persist = false
	st.rng.seed = 7
	st.new_campaign("prova")
	var f := st.add_character("Bruno", "")
	st.update_character(f.id, {"cls": cls, "level": 5, "speed": 9, "hp": 60, "hp_max": 60, "prof": 3, "attacks": attacks, "spells": spells,
		"ab": {"FOR": 16, "DES": 16, "COS": 12, "INT": 16, "SAG": 10, "CAR": 10}, "slots_max": [4, 3, 3, 2, 1, 0, 0, 0, 0]})
	var g := st.add_character("Aria", "")
	st.update_character(g.id, {"cls": "Chierico", "level": 5, "hp": 40, "hp_max": 40})
	var m := st.add_monster({"name": "Ogre", "ac": 13, "hp": 900, "init_mod": -5, "space": 1, "notes": "Clava +6, 2d8+4", "revealed": true})
	var n := st.add_monster({"name": "Orco", "ac": 13, "hp": 900, "init_mod": -5, "space": 1, "notes": "Ascia +5, 1d12+3", "revealed": true})
	var mp := st.add_map("campo", Image.create(1000, 1000, false, Image.FORMAT_RGB8))
	st.update_map(mp.id, {"cell": 50.0, "ox": 0, "oy": 0, "grid": true})
	st.set_map_active(mp.id)
	st.combat_start([f.id, g.id, m.id, n.id])
	for t in [[f.id, 5, 5], [m.id, 6, 5], [n.id, 6, 6], [g.id, 15, 15]]:
		st.place_token(mp.id, t[0], t[1], t[2])
	to_turn(st, f.id)
	return [st, f.id, g.id, m.id, n.id, mp.id]


func masteries() -> void:
	var names := ["Spadone", "Mazza", "Stocco", "Ascia bipenne", "Martello da guerra", "Bastone ferrato", "Randello", "Scimitarra", "Pugnale"]
	var list: Array = names.map(func(x): return {"name": x, "bonus": 6, "damage": "1d8+3"})
	var w := arena(list)
	var st: GameState = w[0]
	var id: String = w[1]
	var ogre: String = w[3]
	var kinds: Array = names.map(func(x): return str(act(st, id, x).mastery))
	check("masteries of the attacks", kinds == ["graze", "sap", "vex", "cleave", "push", "topple", "slow", "nick", "nick"], kinds)
	var hp := int(st.find_entity(ogre).hp)
	var l := until_res(st, id, act(st, id, "Spadone"), [ogre], "miss")
	check("graze: ability modifier on a miss", hp - int(st.find_entity(ogre).hp) == 3 and has(l, "Colpo di striscio"), l)
	l = until_res(st, id, act(st, id, "Mazza"), [ogre], "hit")
	check("sap: the target attacks with disadvantage once", Marks.on_attack(st, ogre, id)[1].size() == 1, l)
	l = until_res(st, id, act(st, id, "Stocco"), [ogre], "hit")
	check("vex: advantage only for who hit", Marks.on_attack(st, id, ogre)[0].size() == 1 and Marks.on_attack(st, w[2], ogre)[0].is_empty(), l)
	st.next_turn()
	check("vex lasts past the end of this turn", Marks.on_attack(st, id, ogre)[0].size() == 1)
	to_turn(st, id)
	check("sap ends when the attacker's turn starts", Marks.on_attack(st, ogre, id)[1].is_empty())
	st.next_turn()
	check("vex ends with the next turn of who hit", Marks.on_attack(st, id, ogre)[0].is_empty())
	to_turn(st, id)
	l = until_res(st, id, act(st, id, "Ascia bipenne"), [ogre], "hit")
	check("cleave: the foe next to it is attacked too", has(l, "Falciare contro Orco"), l)
	var before := st.speed_squares(st.find_entity(ogre))
	l = until_res(st, id, act(st, id, "Randello"), [ogre], "hit")
	check("slow: 3 m less", before - st.speed_squares(st.find_entity(ogre)) == 2, l)
	l = until_res(st, id, act(st, id, "Martello da guerra"), [ogre], "hit")
	check("push only when asked", st.map_pos(ogre) == Vector2i(6, 5))
	l = until_res(st, id, act(st, id, "Martello da guerra"), [ogre], "hit", {"push": true})
	check("push: two squares away", st.map_pos(ogre) == Vector2i(8, 5), l)
	st.place_token(w[5], ogre, 6, 5)
	st.set_terrain(w[5], 8, 5, "wall")
	l = until_res(st, id, act(st, id, "Martello da guerra"), [ogre], "hit", {"push": true})
	check("push stops at a wall", st.map_pos(ogre) == Vector2i(7, 5), l)
	st.place_token(w[5], ogre, 6, 5)
	l = until_res(st, id, act(st, id, "Bastone ferrato"), [ogre], "hit")
	check("topple asks for a Constitution save", has(l, "CD 14"), l)
	# nick: the light weapon in the other hand is part of the attack
	st.ini()["econ"] = {}
	var r1 := Actions.action_cost(st, id, act(st, id, "Stocco"))
	Actions.spend(st, id, r1, act(st, id, "Stocco"))
	Actions.spend(st, id, Actions.action_cost(st, id, act(st, id, "Stocco")), act(st, id, "Stocco"))
	check("nick keeps the bonus action", r1 == "attack" and Actions.action_cost(st, id, act(st, id, "Pugnale")) == "nick")
	Actions.spend(st, id, "nick", act(st, id, "Pugnale"))
	check("only one extra light attack", Actions.action_cost(st, id, act(st, id, "Pugnale")) == "")
	check("off hand without the modifier", Actions.off_hand(st.find_entity(id), act(st, id, "Pugnale")).dmg == "1d8")
	st.update_character(id, {"cls": "Mago"})
	check("no mastery for a wizard", str(act(st, id, "Stocco").mastery) == "")
	check("monsters have none", str(Actions.list_for(st, w[4])[0].get("mastery", "")) == "")


func sneak() -> void:
	var w := arena([{"name": "Stocco", "bonus": 7, "damage": "1d8+3"}, {"name": "Mazza", "bonus": 5, "damage": "1d6+3"}], "Guerriero 2 / Ladro 3")
	var st: GameState = w[0]
	var id: String = w[1]
	var rapier := act(st, id, "Stocco")
	check("no sneak attack alone and without advantage", Actions.sneak_dice(st, id, rapier, w[3], false, 0) == "")
	check("sneak attack with advantage, rogue levels only", Actions.sneak_dice(st, id, rapier, w[3], false, 1) == "2d6")
	st.place_token(w[5], w[2], 7, 5)
	check("a friend beside the target is enough", Actions.sneak_dice(st, id, rapier, w[3], false, 0) == "2d6")
	check("never with disadvantage", Actions.sneak_dice(st, id, rapier, w[3], false, -1) == "")
	check("never with a mace", Actions.sneak_dice(st, id, act(st, id, "Mazza"), w[3], false, 1) == "")
	var l := until_res(st, id, rapier, [w[3]], "hit")
	check("sneak attack is rolled", has(l, "Attacco furtivo"), l)
	check("once a turn", Actions.sneak_dice(st, id, rapier, w[3], false, 1) == "")
	st.next_turn()
	check("again in another turn", Actions.sneak_dice(st, id, rapier, w[3], false, 1) == "2d6")


func effects() -> void:
	var sp: Array = ["Benedizione", "Blocca persone", "Armatura magica", "Scudo", "Sonno", "Raggio di gelo", "Arma spirituale", "Velocità", "Marchio del cacciatore", "Rinascita", "Onda tonante", "Invisibilità", "Passo velato", "Vita falsata", "Ristorare inferiore", "Raggio di luna", "Pelle di pietra"].map(
		func(n): return {"name": n, "lvl": 0, "prep": true})
	var w := arena([{"name": "Spada lunga", "bonus": 6, "damage": "1d8+3"}], "Mago", sp)
	var st: GameState = w[0]
	var id: String = w[1]
	var ally: String = w[2]
	var ogre: String = w[3]
	st.place_token(w[5], ally, 5, 6)
	var full := func(): st.find_entity(id).slots_used = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var r: Dictionary = Actions.resolve(st, id, act(st, id, "Benedizione"), [id, ally], {})
	check("bless helps rolls and saves", r.ok and int(Marks.bonus(st, ally, "atk")[0]) > 0 and int(Marks.bonus(st, id, "save")[0]) > 0, r.lines)
	check("shown next to the name", Marks.text(st, ally) == "Benedizione")
	# a new concentration ends the old one
	var held: Dictionary = act(st, id, "Blocca persone")
	held.dc = 40
	r = Actions.resolve(st, id, held, [ogre], {})
	check("hold person paralyses", Actions.has_cond(st.find_entity(ogre), "Paralizzato") and Marks.of(st, ally).is_empty(), r.lines)
	var said: Array = []
	st.map_event.connect(func(_t, lines): said.append_array(lines))
	to_turn(st, ogre)
	st.next_turn()
	check("tries again at the end of its turn", has(said, "Blocca persone"), said)
	check("still held after failing", Actions.has_cond(st.find_entity(ogre), "Paralizzato"))
	st.find_entity(id)["concentration"] = ""
	st.touch()
	check("freed when concentration ends", not Actions.has_cond(st.find_entity(ogre), "Paralizzato"))
	to_turn(st, id)
	Actions.resolve(st, id, act(st, id, "Armatura magica"), [id], {})
	check("mage armour", Marks.ac(st, id, 10) == 16)
	Actions.resolve(st, id, act(st, id, "Scudo"), [id], {})
	check("shield adds five", Marks.ac(st, id, 10) == 21)
	st.next_turn()
	to_turn(st, id)
	check("shield ends at the next turn", Marks.ac(st, id, 10) == 16)
	full.call()
	var zz: Dictionary = act(st, id, "Sonno")
	zz.dc = 40
	r = Actions.resolve(st, id, zz, [ogre], {})
	to_turn(st, ogre)
	st.next_turn()
	check("sleep: asleep at the second failure", Actions.has_cond(st.find_entity(ogre), "Privo di sensi"), r.lines)
	Actions._apply_damage(st, ogre, 5, "Fuoco", [])
	check("damage wakes", not Actions.has_cond(st.find_entity(ogre), "Privo di sensi"))
	to_turn(st, id)
	full.call()
	r = Actions.resolve(st, id, act(st, id, "Raggio di luna"), [ogre], {})
	var again: Dictionary = act(st, id, "Raggio di luna (continua)")
	check("a held spell goes on without a slot", r.ok and not again.is_empty() and int(again.lvl) == -1 and str(again.cast) == "A")
	var used: Array = st.find_entity(id).slots_used.duplicate()
	r = Actions.resolve(st, id, again, [ogre], {})
	check("and spends none", r.ok and st.find_entity(id).slots_used == used and str(st.find_entity(id).concentration) == "Raggio di luna", r)
	full.call()
	Actions.resolve(st, id, act(st, id, "Velocità"), [ally], {})
	check("haste doubles the speed", st.speed_squares(st.find_entity(ally)) == 12)
	full.call()
	Actions.resolve(st, id, act(st, id, "Marchio del cacciatore"), [ogre], {})
	var l := until_res(st, id, act(st, id, "Spada lunga"), [ogre], "hit")
	check("hunter's mark adds its die", has(l, "Marchio del cacciatore"), l)
	full.call()
	r = Actions.resolve(st, id, act(st, id, "Invisibilità"), [id], {})
	check("invisible", Actions.has_cond(st.find_entity(id), "Invisibile"), r)
	Actions.resolve(st, id, act(st, id, "Spada lunga"), [ogre], {})
	check("attacking ends it", not Actions.has_cond(st.find_entity(id), "Invisibile"))
	full.call()
	Actions.resolve(st, id, act(st, id, "Vita falsata"), [id], {})
	check("temporary hit points", int(st.find_entity(id).hp_temp) >= 6)
	st.toggle_condition(ally, "Avvelenato")
	Actions.resolve(st, id, act(st, id, "Ristorare inferiore"), [ally], {})
	full.call()
	st.place_token(w[5], ally, 5, 6)
	r = Actions.resolve(st, id, act(st, id, "Ristorare inferiore"), [ally], {})
	check("lesser restoration takes the poison away", r.ok and not Actions.has_cond(st.find_entity(ally), "Avvelenato"), r)
	full.call()
	var boom: Dictionary = act(st, id, "Onda tonante")
	boom.dc = 40
	st.place_token(w[5], ogre, 6, 5)
	r = Actions.resolve(st, id, boom, [ogre], {})
	check("thunderwave throws back", st.map_pos(ogre) == Vector2i(8, 5), r.lines)
	st.update_character(id, {"level": 9})
	full.call()
	r = Actions.resolve(st, id, act(st, id, "Pelle di pietra"), [ally], {})
	var a := st.find_entity(ally)
	a.hp = 40
	Actions._apply_damage(st, ally, 10, "Tagliente", [])
	check("stoneskin halves", int(a.hp) == 35, [a.hp, r, Marks.of(st, ally)])
	a.hp = 0
	a.death_ko = 3
	full.call()
	r = Actions.resolve(st, id, act(st, id, "Rinascita"), [ally], {})
	check("revivify brings back", r.ok and int(a.hp) == 1 and not st.is_dead(a), r)
	check("reactions and bonus spells cost their own", Actions.action_cost(st, id, act(st, id, "Scudo")) == "react" and Actions.action_cost(st, id, act(st, id, "Arma spirituale")) == "bonus"
		and Actions.action_cost(st, id, act(st, id, "Passo velato")) == "bonus")
	st.combat_end()
	check("nothing timed survives the fight", Marks.all(st).all(func(m): return m.has("conc") and not m.has("until")))


func events() -> void:
	var w := arena([{"name": "Spada lunga", "bonus": 6, "damage": "1d8+3"}, {"name": "Arco lungo", "bonus": 6, "damage": "1d8+3"}], "Mago",
		[{"name": "Palla di fuoco", "lvl": 3, "prep": true}])
	var st: GameState = w[0]
	st.fx.connect(func(ev): fx.append(ev))
	Actions.resolve(st, w[1], act(st, w[1], "Spada lunga"), [w[3]], {})
	Actions.resolve(st, w[1], act(st, w[1], "Arco lungo"), [w[3]], {})
	st.place_token(w[5], w[3], 14, 5)
	st.place_token(w[5], w[4], 15, 6)
	Actions.resolve(st, w[1], act(st, w[1], "Palla di fuoco"), [w[3], w[4]], {})
	check("one event for each action", fx.map(func(e): return e.k) == ["slash", "shot", "burst"], fx.map(func(e): return e.k))
	check("where and how much", fx[2].hits.size() == 2 and int(fx[2].hits[0].x) == 14 and int(fx[2].hits[0].n) > 0 and str(fx[2].t) == "Fuoco", fx[2].hits)
	check("the fireball is 6 m wide", is_equal_approx(float(fx[2].area.x1) - float(fx[2].area.x0), 4.0), fx[2].area)
	st.find_entity(w[4])["revealed"] = false
	check("phones do not see hidden creatures", Actions.public_fx(st, fx[2]).hits.size() == 1)
	var hid: Dictionary = fx[2].duplicate(true)
	hid.by = w[4]
	check("nor who is hidden", int(Actions.public_fx(st, hid).x) == -1 and str(Actions.public_fx(st, hid).name) == "")
