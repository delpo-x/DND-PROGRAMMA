extends SceneTree
# Rage, Dodge, Help, first aid and the reactions outside one's own turn.
# godot --headless --path . -s tests/reactions_test.gd

var fails := 0
var said: Array = []
var told: Array = []


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func act(st: GameState, id: String, name: String) -> Dictionary:
	for a in Actions.list_for(st, id):
		if str(a.name) == name:
			return a
	return {}


func to_turn(st: GameState, id: String) -> void:
	for i in 12:
		if str(st.current_combatant().get("ref", "")) == id:
			return
		st.next_turn()


func has(lines: Array, word: String) -> bool:
	return "\n".join(lines).contains(word)


## A fight on a drawn map: [state, barbarian, wizard, rogue, monk, goblin, map].
func world() -> Array:
	var st := GameState.new()
	st.persist = false
	st.rng.seed = 7
	st.new_campaign("Prova")
	st.map_event.connect(func(_t, lines): said.append_array(lines))
	st.react_told.connect(func(ref, _t, lines): told = [ref, lines])
	var ids: Array = []
	for p in [["Brom", "Barbaro", {"FOR": 18, "DES": 12, "COS": 16}, [{"name": "Ascia bipenne", "bonus": 7, "damage": "1d12+4"}, {"name": "Arco lungo", "bonus": 4, "damage": "1d8+1"}], []],
			["Mira", "Mago", {"INT": 18, "DES": 14}, [{"name": "Bastone ferrato", "bonus": 2, "damage": "1d6"}],
				[{"name": "Scudo", "lvl": 1, "prep": true}, {"name": "Controincantesimo", "lvl": 3, "prep": true}, {"name": "Intimorire infernale", "lvl": 1, "prep": true}]],
			["Pip", "Ladro", {"DES": 18}, [{"name": "Stocco", "bonus": 7, "damage": "1d8+4"}], []],
			["Lin", "Monaco", {"DES": 18, "SAG": 16}, [{"name": "Bastone ferrato", "bonus": 7, "damage": "1d8+4"}], []]]:
		var c = st.add_character(p[0], "")
		st.update_character(c.id, {"cls": p[1], "level": 6, "ab": p[2], "attacks": p[3], "spells": p[4], "hp": 60, "hp_max": 60, "ac": 13, "prof": 3})
		ids.append(str(c.id))
	var g = st.add_monster({"name": "Bruto", "hp": 200, "hp_max": 200, "ac": 12, "notes": "Mazza +6, 2d6+4 contundente. Incantesimi CD 14: palla di fuoco, dardo incantato"})
	g.revealed = true
	var img := Image.create(960, 768, false, Image.FORMAT_RGB8)
	var mp: Dictionary = st.add_map("Sala", img)
	st.update_map(str(mp.id), {"cell": 48.0, "ox": 0.0, "oy": 0.0, "grid": true})
	st.set_map_active(str(mp.id))
	st.combat_start(ids + [str(g.id)])
	for i in 4:
		st.place_token(str(mp.id), ids[i], 5, 4 + i)
	st.place_token(str(mp.id), str(g.id), 6, 5)
	return [st, ids[0], ids[1], ids[2], ids[3], str(g.id), str(mp.id)]


func _init() -> void:
	rage()
	dodge_help()
	shield()
	soft()
	spells()
	opportunity()
	print("reactions test: %s" % ("OK" if fails == 0 else "%d FAILS" % fails))
	quit(1 if fails else 0)


func rage() -> void:
	var w := world()
	var st: GameState = w[0]
	var b: String = w[1]
	var foe: String = w[5]
	to_turn(st, b)
	var used := func(): return int(Rules.resources(st.find_entity(b))[0].used)
	var a := act(st, b, "Ira")
	check("rage offered as a bonus action", Actions.action_cost(st, b, a) == "bonus")
	st.find_entity(b).concentration = "Benedizione"
	var r: Dictionary = Actions.resolve(st, b, a, [foe])  # whoever is ticked, it is for oneself
	check("rage starts on oneself", r.ok and Marks.raging(st, b) and not Marks.raging(st, foe) and used.call() == 1, r)
	check("rage ends concentration", str(st.find_entity(b).concentration) == "")
	check("rage changes to 'prolunga'", act(st, b, "Ira").is_empty() and not act(st, b, "Ira: prolunga").is_empty())
	var hit := []
	for i in 40:
		r = Actions.resolve(st, b, act(st, b, "Ascia bipenne"), [foe], {"adv": "adv"})
		if has(r.lines, "colpito"):
			hit = r.lines
			break
	check("rage damage on a strength weapon", has(hit, "(2 = 2)"), hit)
	hit = []
	st.place_token(w[6], foe, 12, 5)
	for i in 40:
		r = Actions.resolve(st, b, act(st, b, "Arco lungo"), [foe], {"adv": "adv"})
		if has(r.lines, "colpito"):
			hit = r.lines
			break
	check("not on a bow", not hit.is_empty() and not has(hit, "(2 = 2)"), hit)
	st.place_token(w[6], foe, 6, 5)
	var before := int(st.find_entity(b).hp)
	var lines: Array = []
	Actions._apply_damage(st, b, 11, "Contundente", lines)
	Actions._apply_damage(st, b, 10, "Fuoco", lines)
	check("half of the blows, all of the fire", before - int(st.find_entity(b).hp) == 15, lines)
	check("advantage on Strength saves", Marks.save_state(st, b, "FOR") == 1)
	check("no spells while raging", not Actions.resolve(st, b, Actions.spell_action(Spells.find("Benedizione"), "Benedizione", 5, 5, 13, 3), [b], {"slot": 1}).ok)
	st.next_turn()
	to_turn(st, b)
	check("still on at the next turn", Marks.raging(st, b))
	st.next_turn()
	check("over without attacking", not Marks.raging(st, b))
	to_turn(st, b)
	Actions.resolve(st, b, act(st, b, "Ira"), [b])
	st.next_turn()
	to_turn(st, b)
	Actions.resolve(st, b, act(st, b, "Ascia bipenne"), [foe])
	st.next_turn()
	check("an attack keeps it going", Marks.raging(st, b))
	st.set_condition(b, "Stordito", true)
	st.touch()
	check("over when unable to act", not Marks.raging(st, b))
	st.set_condition(b, "Stordito", false)
	st.find_entity(b)["res_used"] = {"rage": 4}
	check("no uses left, no rage", act(st, b, "Ira").is_empty() and not Actions.resolve(st, b, a, [b]).ok)
	check("multiclass level", Actions.class_level({"cls": "Guerriero 3 / Barbaro 9", "level": 12}, ["barbar"]) == 9
		and Actions.rage_damage({"cls": "Guerriero 3 / Barbaro 9", "level": 12}) == 3)
	var both := Rules.class_resources("Guerriero 3 / Barbaro 9", 12, {})
	check("multiclass resources", both.any(func(x): return x.key == "rage" and int(x.max) == 4) and both.any(func(x): return x.key == "surge"), both)


func dodge_help() -> void:
	var w := world()
	var st: GameState = w[0]
	var pip: String = w[3]
	var foe: String = w[5]
	to_turn(st, pip)
	var turn := Actions.phone_turn(st, pip)
	var i: int = turn.actions.map(func(a): return a.name).find("Schivata")
	var r := Actions.phone_act(st, pip, {"i": i, "name": "Schivata", "targets": [pip]})
	check("dodge from the phone takes the action", r.ok and Actions.economy(st, pip).action, r)
	var mace := act(st, foe, "Mazza")
	check("attacks against a dodger have disadvantage", int(Actions.attack_adv(st, foe, mace, pip, ["", [], 0, false])[0]) == -1)
	check("dexterity saves with advantage", Marks.save_state(st, pip, "DES") == 1)
	st.set_condition(pip, "Afferrato", true)
	st.touch()
	check("no dodging when held", Marks.of(st, pip).is_empty())
	st.set_condition(pip, "Afferrato", false)
	Actions.resolve(st, pip, act(st, pip, "Schivata"), [pip])
	st.next_turn()
	check("dodge lasts the round", not Marks.of(st, pip).is_empty())
	to_turn(st, pip)
	check("and ends at the next turn", Marks.of(st, pip).is_empty())
	# monk: attack, then dodge with a focus point
	var lin: String = w[4]
	to_turn(st, lin)
	Actions.spend(st, lin, "action")
	var d := act(st, lin, "Schivata")
	check("monk dodges with the bonus action", Actions.action_cost(st, lin, d) == "bonus")
	Actions.spend(st, lin, "bonus", d)
	check("for a focus point", int(st.find_entity(lin).res_used.get("focus", 0)) == 1)
	# help
	st.place_token(w[6], foe, 6, 6)
	check("help needs the enemy close", not Actions.resolve(st, w[1], act(st, w[1], "Aiuto"), [foe]).ok)
	check("help", Actions.resolve(st, pip, act(st, pip, "Aiuto"), [foe]).ok)
	var sw := act(st, w[1], "Ascia bipenne")
	check("a friend has advantage", int(Actions.attack_adv(st, w[1], sw, foe, ["", [], 0, false])[0]) == 1)
	check("the helper has not", int(Actions.attack_adv(st, pip, act(st, pip, "Stocco"), foe, ["", [], 0, false])[0]) == 0)
	st.place_token(w[6], foe, 6, 5)
	Actions.resolve(st, w[1], sw, [foe])
	check("used by the first attack", int(Actions.attack_adv(st, w[1], sw, foe, ["", [], 0, false])[0]) == 0)
	# first aid
	check("nobody to rescue", act(st, pip, "Soccorri").is_empty())
	st.damage(w[2], 60, "Fuoco")
	var ok := false
	for k in 30:
		r = Actions.resolve(st, pip, act(st, pip, "Soccorri"), [w[2]])
		if has(r.lines, "stabile"):
			ok = true
			break
	check("first aid makes stable", ok and int(st.find_entity(w[2]).death_ok) == 3 and act(st, pip, "Soccorri").is_empty(), r)


## Runs the monster's mace on `on` until the game asks something.
func provoke(w: Array, on: String, a: Dictionary, out: Array, key := "") -> bool:
	var st: GameState = w[0]
	for i in 60:
		Reactions.flush(st)
		out.clear()
		for id in [w[1], w[2], w[3], w[4]]:
			st.find_entity(id).hp = 60
			st.find_entity(id).conditions = ""
			st.find_entity(id).death_ko = 0
		Reactions.act(st, w[5], a, [on], {"adv": "auto"}, func(res): out.append(res))
		if not st.react_ask.is_empty() and (key == "" or str(st.react_ask.options[0].key) == key):
			return true
	return false


func shield() -> void:
	var w := world()
	var st: GameState = w[0]
	var mira: String = w[2]
	to_turn(st, w[5])
	var out: Array = []
	var mace := act(st, w[5], "Mazza")
	check("asked when the shield would help", provoke(w, mira, mace, out, "shield") and out.is_empty(), st.react_ask.get("text", ""))
	var q := Reactions.view(st, mira)
	check("the phone sees the question", str(q.options[0].key) == "shield" and str(q.text).contains("colpito") and not str(q.text).contains("CA"), q)
	check("the others do not", Reactions.view(st, w[1]).is_empty())
	check("nothing has happened yet", int(st.find_entity(mira).hp) == 60)
	Reactions.answer(st, "shield")
	check("same dice, now a miss", out.size() == 1 and has(out[0].lines, "mancato") and int(st.find_entity(mira).hp) == 60, out)
	check("the player is told", told.size() == 2 and told[0] == mira and has(told[1], "mancato") and not has(told[1], "CA "), told)
	check("slot and reaction spent", int(st.find_entity(mira).slots_used[0]) == 1 and st.turn_flag("reacted", mira))
	out.clear()
	for i in 20:
		Reactions.act(st, w[5], mace, [mira], {}, func(res): out.append(res))
	check("one reaction a round", st.react_ask.is_empty() and out.size() == 20)
	st.next_turn()
	to_turn(st, w[5])
	check("refused: the blow lands", provoke(w, mira, mace, out, "shield"))
	Reactions.answer(st, "")
	# hurt by an enemy in sight: Hellish Rebuke is offered next
	check("rebuke offered after the damage", int(st.find_entity(mira).hp) < 60 and str(st.react_ask.get("title", "")) == "Intimorire infernale", st.react_ask.get("title", ""))
	var hp := int(st.find_entity(w[5]).hp)
	said.clear()
	Reactions.answer(st, "a0")
	check("rebuke burns the enemy", int(st.find_entity(w[5]).hp) < hp and has(said, "usa la reazione"), said)
	# the game does not go on before the answer, and a new turn means no
	st.next_turn()
	to_turn(st, w[5])
	provoke(w, mira, mace, out, "shield")
	var went := [false]
	Reactions.after(st, func(): went[0] = true)
	check("the turn waits", not went[0])
	st.next_turn()
	check("next turn counts as no", st.react_ask.is_empty() and went[0] and out.size() == 1)
	# magic missile
	st.next_turn()
	to_turn(st, w[5])
	var dart := act(st, w[5], "Dardo incantato")
	st.find_entity(mira).spells = [{"name": "Scudo", "lvl": 1, "prep": true}]
	check("shield against magic missile", provoke(w, mira, dart, out, "shield"))
	Reactions.answer(st, "shield")
	check("no darts through", int(st.find_entity(mira).hp) == 60 and has(out[0].lines, "ferma il dardo"), out)
	# with the computer as master nobody waits for a missing phone
	st.next_turn()
	to_turn(st, w[5])
	st.ai_master = true
	check("absent players are not asked", not provoke(w, mira, mace, out))
	st.online_chars[mira] = true
	check("present ones are", provoke(w, mira, mace, out) and int(Reactions.view(st, mira).left) > 0)
	st.combat_end()
	check("end of the fight forgets it", st.react_ask.is_empty() and st.react_queue.is_empty())


func soft() -> void:
	var w := world()
	var st: GameState = w[0]
	to_turn(st, w[5])
	var mace := act(st, w[5], "Mazza")
	var out: Array = []
	check("uncanny dodge offered", provoke(w, w[3], mace, out) and str(st.react_ask.options[0].key) == "dodge")
	Reactions.answer(st, "dodge")
	var full := int(RegEx.create_from_string("= (\\d+)\\)").search("\n".join(out[0].lines)).get_string(1))
	check("half damage", has(out[0].lines, "Schivata prodigiosa") and 60 - int(st.find_entity(w[3]).hp) <= 8, [full, out[0].lines])
	check("deflect offered", provoke(w, w[4], mace, out) and str(st.react_ask.options[0].key) == "deflect")
	Reactions.answer(st, "deflect")
	check("damage taken down", has(out[0].lines, "Deviare attacchi") and 60 - int(st.find_entity(w[4]).hp) <= 5, out[0].lines)
	check("barbarian has nothing to use", not provoke(w, w[1], mace, out))
	st.find_entity(w[3]).level = 4
	st.next_turn()
	to_turn(st, w[5])
	check("rogue below 5th level neither", not provoke(w, w[3], mace, out))


func spells() -> void:
	var stopped := 0
	var burned := 0
	for i in 12:
		var w := world()
		var st: GameState = w[0]
		st.rng.seed = 100 + i
		to_turn(st, w[5])
		var out: Array = []
		Reactions.act(st, w[5], act(st, w[5], "Palla di fuoco"), [w[1], w[2], w[3]], {}, func(res): out.append(res))
		if str(st.react_ask.options[0].key) != "counter":
			check("counterspell offered", false, st.react_ask)
			return
		Reactions.answer(st, "counter")
		if bool(out[0].get("cancelled", false)):
			stopped += 1
			check("a countered spell does nothing", int(st.find_entity(w[1]).hp) == 60 and int(st.find_entity(w[2]).slots_used[2]) == 1)
		else:
			burned += 1
	check("counterspell sometimes works, sometimes not", stopped > 0 and burned > 0, [stopped, burned])


## The buttons of the master's panel.
func panel(st: GameState, foe: String) -> void:
	st.next_turn()
	to_turn(st, foe)
	var p = load("res://scripts/turn_panel.gd").new()
	p.setup({"state": st})
	p.refresh(true)
	p.p_tab = "Azioni"
	p.refresh(true)
	var btn := func(text: String) -> Button:
		for b in p.find_children("*", "Button", true, false):
			if b.text == text and not b.is_queued_for_deletion():
				return b
		return null
	check("master panel has the moves", btn.call("Scatto") != null and btn.call("Disimpegno") != null and btn.call("Rialzati") == null)
	btn.call("Disimpegno").pressed.emit()
	check("and they work", st.turn_flag("disengage", foe) and btn.call("Disimpegno: fatto").disabled, p.p_result)
	p.free()


func opportunity() -> void:
	var w := world()
	var st: GameState = w[0]
	to_turn(st, w[5])
	said.clear()
	# the monster leaves Brom, Mira and Pip, who are next to it
	check("moved", st.drag_token(w[6], w[5], 12, 5))
	var asked: Array = []
	for i in 5:
		if st.react_ask.is_empty():
			break
		asked.append(str(st.react_ask.ref))
		check("the blow is offered with its weapon", str(st.react_ask.title) == "Attacco di opportunità" and str(st.react_ask.options[0].info).contains("a colpire"))
		Reactions.answer(st, "a0" if i == 0 else "")
	check("everybody in reach is asked", asked.size() == 3 and asked.has(w[1]) and not asked.has(w[4]), asked)
	check("the first one struck", has(said, "usa la reazione") and has(said, "contro Bruto") and not has(said, "CA "), said)
	check("one reaction used", st.turn_flag("reacted", asked[0]) and not st.turn_flag("reacted", asked[1]))
	# put somewhere else on another turn: nobody is asked
	to_turn(st, w[1])
	st.drag_token(w[6], w[5], 6, 5)
	st.drag_token(w[6], w[5], 12, 5)
	check("not when only being placed", st.react_ask.is_empty())
	# goblins slip away
	st.drag_token(w[6], w[5], 6, 5)
	to_turn(st, w[5])
	st.find_entity(w[5]).notes += ". Fuga agile"
	st.drag_token(w[6], w[5], 12, 5)
	check("nimble escape gives no opening", st.react_ask.is_empty())
	st.find_entity(w[5]).notes = "Mazza +6, 2d6+4 contundente"
	st.drag_token(w[6], w[5], 6, 5)
	Reactions.flush(st)
	st.next_turn()
	to_turn(st, w[5])
	check("a monster can disengage", st.maneuver(w[5], "disengage").ok and st.drag_token(w[6], w[5], 12, 5) and st.react_ask.is_empty())
	st.next_turn()
	to_turn(st, w[5])
	st.drag_token(w[6], w[5], 6, 5)
	st.drag_token(w[6], w[5], 12, 5)
	check("only for that turn", not st.react_ask.is_empty())
	Reactions.flush(st)
	panel(st, w[5])
	# a character walking away can still raise the shield
	st.find_entity(w[5]).notes = "Mazza +6, 2d6+4 contundente"
	var seen := false
	for i in 40:
		st.drag_token(w[6], w[5], 6, 5)
		st.place_token(w[6], w[2], 5, 5)
		st.find_entity(w[2]).hp = 60
		to_turn(st, w[2])
		st.ini()["reacted"] = {}
		st.ini()["moved"] = {}
		st.player_move(w[2], 2, 5)
		if not st.react_ask.is_empty() and str(st.react_ask.options[0].key) == "shield":
			seen = true
			Reactions.answer(st, "shield")
			break
		Reactions.flush(st)
		st.next_turn()
	check("shield against an opportunity attack", seen and int(st.find_entity(w[2]).hp) == 60)
