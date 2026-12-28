extends SceneTree
# Dnd The Game: monster turns, combat from the narrator's tags, checks,
# chapters, phone view. The local model is not called (test_mode).
# godot --headless --path . -s tests/game_test.gd

var fails := 0


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func _init() -> void:
	var g = load("res://game/game_main.gd").new()
	g.test_mode = true
	root.add_child(g)
	for i in 5:
		await process_frame
	var st: GameState = g.state
	check("example campaign", st.characters().size() == 2, st.characters().size())
	check("phones see the AI master box", st.player_view(str(st.characters()[0].id)).get("ai") is Dictionary)

	# tags written by the narrator
	var t := GameStory.tags("Escono dal bosco.\n[[COMBATTIMENTO: Goblin x2, Lupo]]\n[[PROVA: Percezione CD 15: Aria]]")
	check("tags read", t.size() == 2 and t[0][0] == "combattimento" and t[0][1] == "Goblin x2, Lupo" and t[1][0] == "prova", t)
	check("tags hidden from the text", GameStory.strip_tags("Ciao.\n[[FINE CAPITOLO]]") == "Ciao.")
	check("half tag hidden", GameStory.strip_tags("Ciao. [[COMBATT") == "Ciao.")
	check("voice skips tags", Voice.clean("Attenti! (1d6) [[PROVA: x]]") == "Attenti!", Voice.clean("Attenti! (1d6) [[PROVA: x]]"))
	check("voice reads the question after a tag", Voice.clean("Un rumore. [[PROVA: Percezione CD 15: Aria]] Cosa fate?") == "Un rumore. Cosa fate?")
	# Piper: a sentence's WAV is played only once fully written; voices found next to piper.exe
	var wp := OS.get_user_data_dir().path_join("wav_test.wav")
	var body := PackedByteArray(); body.resize(36)
	var wf := FileAccess.open(wp, FileAccess.WRITE)
	wf.store_buffer("RIFF".to_ascii_buffer()); wf.store_32(36); wf.store_buffer(body); wf.close()
	check("piper wav complete", Voice.wav_complete(wp))
	wf = FileAccess.open(wp, FileAccess.WRITE)
	wf.store_buffer("RIFF".to_ascii_buffer()); wf.store_32(5000); wf.store_buffer(body); wf.close()
	check("piper wav still being written", not Voice.wav_complete(wp))
	DirAccess.remove_absolute(wp)

	# combat from a tag: the campaign's goblin plus copies and a wolf from the bestiary
	check("combat starts", g.start_combat("Goblin x2, Lupo"))
	var names: Array = []
	for c in st.ini().combatants:
		if c.type == "monster":
			names.append(str(c.name))
	names.sort()
	check("monsters spawned and numbered", names == ["Goblin 1", "Goblin 2", "Lupo"], names)
	var gob := ""
	for m in st.monsters():
		if m.name == "Goblin 1":
			gob = str(m.id)
	check("everyone has initiative", st.ini().combatants.all(func(c): return int(c.score) != Rules.NO_SCORE))
	var d := MonsterAI.choose(st, gob, g.rng)
	check("goblin attacks a character", d.kind == "act" and st.is_pc(str(d.targets[0])), d)

	# play the whole fight: monsters alone, characters attack and end their turn
	var guard := 0
	while st.ini().active and guard < 3000:
		guard += 1
		var cur: Dictionary = st.current_combatant()
		if not cur.is_empty() and cur.type == "pc" and g._turn_key == "%d:%s" % [int(st.ini().round), str(cur.id)] and not g._wait_call.is_valid():
			var me: Dictionary = st.find_entity(str(cur.ref))
			if int(me.hp) > 0:
				var target := ""
				for c in st.ini().combatants:
					if c.type == "monster" and int(st.find_entity(c.ref).hp) > 0:
						target = str(c.ref)
				if target != "":
					var a: Dictionary = Actions.list_for(st, str(cur.ref))[0]
					var res := Actions.resolve(st, str(cur.ref), a, [target])
					g._on_player_action(str(cur.ref), "attacco", res.lines)
			if st.ini().active:
				g._end_pc_turn(str(cur.ref))
		g._process(0.5)
		await process_frame
	check("fight ends by itself", not st.ini().active, "round %d" % int(st.ini().round))
	var combat_lines: Array = g.feed.filter(func(e): return e.kind == "combat")
	check("monster turns in the story", combat_lines.size() >= 3, combat_lines.size())
	for e in combat_lines.slice(0, 4):
		print("     | ", str(e.who), ": ", str(e.text).replace("\n", " / "))
	var ended: Array = g.story.transcript.filter(func(x): return str(x.text).begins_with("Il combattimento è finito"))
	check("narrator told the fight is over", ended.size() == 1, ended)

	# recharge ability: breath first, then not again until it recharges
	var dr := st.add_monster({"name": "Draghetto", "ac": 16, "hp": 40, "init_mod": 1,
		"notes": "Morso +5, 1d10+3. Soffio di fuoco (ricarica 5-6): cono 4,5 m, 7d6, TS Des CD 13"})
	for e in st.characters():
		e.hp = e.hp_max
		e.death_ok = 0
		e.death_ko = 0
	st.combat_start([st.characters()[0].id, st.characters()[1].id, dr.id])
	MonsterAI.reset()
	var first := MonsterAI.choose(st, str(dr.id), g.rng)
	check("breath on two characters", first.kind == "act" and str(first.action.name).begins_with("Soffio") and first.targets.size() == 2, [first.get("action", {}).get("name"), first.get("targets")])
	check("breath spent", MonsterAI.spent.get(str(dr.id) + "|" + str(first.get("action", {}).get("name", "")), false))
	check("spent breath not offered", MonsterAI.usable(st, str(dr.id)).all(func(a): return not str(a.name).begins_with("Soffio")))
	# fleeing when badly hurt, never for the fearless
	var ban := st.add_monster({"name": "Bandito", "ac": 12, "hp": 20, "notes": "Scimitarra +3, 1d6+1"})
	ban.hp = 3
	st.combat_add(ban.id)
	var fled := 0
	for i in 60:
		if MonsterAI.choose(st, str(ban.id), g.rng).kind == "flee":
			fled += 1
	check("wounded bandit sometimes flees", fled > 5 and fled < 55, fled)
	dr.hp = 3
	var dfled := 0
	for i in 40:
		if MonsterAI.choose(st, str(dr.id), g.rng).kind == "flee":
			dfled += 1
	check("dragon never flees", dfled == 0, dfled)
	var orc := st.add_monster({"name": "Orco", "ac": 11, "hp": 30, "notes": "Ascia +6, 1d12+4"})
	orc.conditions = "Paralizzato"
	check("paralysed monster skips", MonsterAI.choose(st, str(orc.id), g.rng).kind == "skip")
	st.combat_end()

	# monsters share out the characters, even when one is badly wounded
	var pa: String = str(st.characters()[0].id)
	var pb: String = str(st.characters()[1].id)
	for e in st.characters():
		e.hp = e.hp_max
	st.find_entity(pa).hp = 2
	check("pack fight starts", g.start_combat("Goblin x4"))
	g._wait_call = Callable()
	var pack: Array = st.ini().combatants.filter(func(c): return c.type == "monster").map(func(c): return str(c.ref))
	var bmap := str(st.data.map_active)
	for i in pack.size():
		# the campaign's own goblin may still be hurt from the first fight, and flee
		st.find_entity(pack[i]).hp = st.find_entity(pack[i]).hp_max
		st.find_entity(pack[i]).notes = "Scimitarra +4, 1d6+2"
		st.place_token(bmap, pack[i], 12, 5 + i)
	st.place_token(bmap, pa, 9, 5)
	st.place_token(bmap, pb, 9, 8)
	var uneven := 0
	for i in 30:
		MonsterAI.reset()
		var on_a := 0
		for mid in pack:
			if str(MonsterAI.choose(st, mid, g.rng).targets[0]) == pa:
				on_a += 1
		if on_a == 0 or on_a == 4:
			uneven += 1
	check("four goblins rarely gang up on the wounded one", uneven <= 3, uneven)
	# a monster in melee does not leave for a weaker character
	var mp2: Dictionary = st.find_map(bmap)
	mp2["blocked"] = []
	mp2["difficult"] = []
	for i in pack.size():
		st.place_token(bmap, pack[i], 20, 1 + i)
	st.place_token(bmap, pack[0], 10, 8)
	var left_melee := 0
	for i in 40:
		if str(MonsterAI.choose(st, pack[0], g.rng).targets[0]) != pb:
			left_melee += 1
	check("engaged monster stays on its opponent", left_melee == 0, left_melee)
	# a wall with one gap: the monster finds the way round
	for y in GameState.map_size(mp2).y:
		if y != 2:
			mp2.blocked.append("11,%d" % y)
	st.place_token(bmap, pack[1], 12, 5)
	check("way round a wall is counted", st.walk_cost(pack[1], pa, 1) == 5, st.walk_cost(pack[1], pa, 1))
	mp2.blocked.append("11,2")
	check("no way through a closed wall", st.walk_cost(pack[1], pa, 1) == -1)
	# a monster's blow waits for the reaction of a character with a phone
	mp2["blocked"] = []
	st.update_character(pa, {"cls": "Mago", "level": 5, "hp": 40, "hp_max": 40, "ac": 14, "spells": [{"name": "Scudo", "lvl": 1, "prep": true}]})
	st.online_chars[pa] = true
	st.find_entity(pa).conditions = ""  # it may have fallen in the first fight
	for i in pack.size():
		st.place_token(bmap, pack[i], 20, 1 + i)
	st.place_token(bmap, pack[0], 10, 5)
	st.place_token(bmap, pa, 9, 5)
	var asked := false
	for i in 60:
		st.find_entity(pa).hp = 40
		st.find_entity(pack[0]).hp = 10
		st.ini()["reacted"] = {}
		for c in st.ini().combatants:
			if str(c.ref) == pack[0]:
				st.ini().current = c.id
		g._wait_call = Callable()
		MonsterAI.reset()
		g.monster_turn(pack[0])
		if not st.react_ask.is_empty():
			asked = true
			break
	check("monster turn waits for the reaction", asked and not g._wait_call.is_valid() and str(st.current_combatant().ref) == pack[0])
	check("phone view has the question", not st.player_view(pa).react.is_empty() and st.player_view(pb).react.is_empty())
	Reactions.answer(st, "shield")
	check("then the turn goes on", int(st.find_entity(pa).hp) == 40 and g._wait_call.is_valid(), g.feed.back())
	g._wait_call = Callable()
	st.online_chars.erase(pa)
	st.combat_end()
	st.data.maps.erase(mp2)
	for e in st.characters():
		e.hp = e.hp_max

	# a check asked by the narrator: nobody has a phone, so the app rolls
	var before: int = g.story.transcript.size()
	var r = g.ask_check("Percezione CD 12: tutti")
	check("check request made", r is Dictionary and str(r.get("type", "")) == "skill" and r.param == "percezione", r)
	check("check rolled for players without phone", g.checks.is_empty())
	var res_line: Array = g.story.transcript.slice(before).filter(func(x): return str(x.text).begins_with("Risultato della prova"))
	check("result sent to the narrator", res_line.size() == 1, res_line)
	var sv = g.ask_check("TS Destrezza CD 13: Bruno")
	check("saving throw for one character", sv is Dictionary and sv.type == "save" and sv.param == "DES" and sv.chars.size() == 1, sv)

	# a player talks from the phone
	g._start_event = ""  # the game is under way
	g._refresh_read_btn()
	g.net.player_said.emit(str(st.characters()[0].id), "Apro la porta piano")
	check("phone words in the story", g.story.transcript.back().text == "Apro la porta piano" and g.story.transcript.back().who == "Aria")
	g._sync_phones()
	var feed: Array = st.player_view(str(st.characters()[0].id)).ai.feed
	check("phones get the last lines", feed.size() > 0 and feed.size() <= 8, feed.size())

	# waiting lines: never the same twice in a row, and calmer ones in combat
	var f1: String = g.filler_line()
	var f2: String = g.filler_line()
	check("filler line said", f1 != "" and f2 != "" and f1 != f2, [f1, f2])
	check("filler lines from the base pool", g.FILLERS.base.has(f1), f1)

	# a reply being written reaches the phones while it grows
	g._live = g.add_feed("Master", "", "master")
	g._sync_phones(true)
	var lf: Array = st.player_view(str(st.characters()[0].id)).ai.feed
	check("phones see the empty live reply", lf.size() > 0 and lf.back().live == true and lf.back().text == "", lf.back() if lf.size() > 0 else null)
	g._on_chunk("La porta cigola. ")
	g._sync_phones(true)
	lf = st.player_view(str(st.characters()[0].id)).ai.feed
	check("phones see the live words", str(lf.back().text).begins_with("La porta cigola"), lf.back())
	g._live = {}
	g.feed.pop_back()

	# background sound follows the place words of the narrator
	check("place: cave", Ambience.detect("Entrate nella grotta umida. Cosa fate?") == "grotta")
	check("place: the last word wins", Ambience.detect("Lasciate la locanda e prendete il sentiero nel bosco.") == "bosco")
	check("place: whole words only", Ambience.detect("Vi siete amati molto") == "", Ambience.detect("Vi siete amati molto"))
	check("place: none", Ambience.detect("Il mercante vi guarda.") == "")
	check("place: tavern", g.ambience.follow("Il bancone della taverna è affollato.") == "locanda" and g.ambience.current == "locanda")
	check("ambience silent in tests", not g.ambience.playing())
	var amb: AudioStreamWAV = g.ambience._stream("grotta")
	check("ambience loop loads and repeats", amb != null and amb.loop_mode == AudioStreamWAV.LOOP_FORWARD and amb.get_length() > 20.0, amb.get_length() if amb else 0)
	check("ambience loops exist", FileAccess.file_exists("res://web/amb/grotta.wav") and FileAccess.file_exists("res://web/amb/locanda.wav"))

	# chapter: closed, numbered, transcript emptied
	g._ask_close_chapter()
	check("chapter closed", g.story.chapter == 2, g.story.chapter)
	check("next chapter starts", str(g.story.transcript.back().text).begins_with("Inizia il capitolo 2") and g.story.transcript.size() <= 5, g.story.transcript)
	check("the last lines of the chapter carry over", g.story.carried and g.story.transcript.any(func(t): return str(t.text) == "Apro la porta piano"))
	var md: String = g.story.chapter_markdown("Il gruppo ha sconfitto i goblin.")
	check("chapter markdown", md.contains("# Capitolo 2") and md.contains("## Riassunto") and md.contains("sconfitto i goblin"))
	var sys: String = g.story.system_prompt()
	check("prompt lists the party and the bestiary", sys.contains("Aria") and sys.contains("Goblin") and sys.contains("[[COMBATTIMENTO"))
	check("prompt stays short", sys.length() < 4500, sys.length())

	# tone of the adventure: read by the narrator, kept short
	st.set_tone("Cupo, poca luce, PNG sospettosi. " + "x".repeat(400))
	sys = g.story.system_prompt()
	check("tone in the prompt", sys.contains("Tono dell'avventura") and sys.contains("PNG sospettosi"))
	check("tone kept short", str(st.data.tone).length() == StoryImport.TONE_MAX, str(st.data.tone).length())
	st.set_tone("")
	check("no tone, no line", not g.story.system_prompt().contains("Tono dell'avventura"))

	# pinned facts: always in the prompt, kept few and short
	st.set_pinned("- Marta ha promesso 50 monete d'oro\n\n" + "y".repeat(300) + "\n" + "riga\n".repeat(20))
	check("pinned facts kept few and short", st.data.pinned.size() == GameState.PINNED_MAX and st.data.pinned[0] == "Marta ha promesso 50 monete d'oro" and str(st.data.pinned[1]).length() == GameState.FACT_CHARS, st.data.pinned)
	check("pinned facts in the prompt", g.story.system_prompt().contains("Fatti fissati") and g.story.system_prompt().contains("50 monete"))
	st.set_pinned("")
	check("no pinned facts, no line", not g.story.system_prompt().contains("Fatti fissati"))

	# factions: listed in the prompt, they move at the end of a chapter
	st.set_factions("Goblin di Sgnacco: vogliono il sale della carovana\nGilda dei vetrai: rivuole i carri")
	check("factions in the prompt", g.story.system_prompt().contains("Gilda dei vetrai"))
	check("factions prompt", str(g.story.factions_prompt("Il gruppo ha trovato la grotta.")[0].content).contains("Goblin di Sgnacco") and str(g.story.factions_prompt("x")[0].content).contains("Nome: cosa ha fatto"))
	var fm := GameStory.parse_faction_moves("Ecco le mosse:\n- **Goblin di Sgnacco**: hanno venduto il sale ai mercanti del nord.\nGilda dei vetrai: ha mandato un esattore alla locanda.\nDraghi: niente di nuovo da segnalare.", st.data.factions)
	check("faction moves read", fm.size() == 2 and str(fm[0]).begins_with("Goblin di Sgnacco: hanno venduto"), fm)
	var ch_before: int = g.story.chapter
	g.story.add("user", "Bruno", "Entriamo nella grotta.")
	g._closing = true
	g._on_finished("Il gruppo è entrato nella grotta.", true, "camp")
	check("factions move before the next chapter", g.story.chapter == ch_before)
	g._on_finished("Goblin di Sgnacco: hanno spostato i prigionieri nelle gabbie basse.\nGilda dei vetrai: ha messo una taglia sui goblin.", true, "factions")
	check("chapter closed after the factions", g.story.chapter == ch_before + 1 and st.data.faction_moves.size() == 2)
	check("moves in the prompt, off stage", g.story.system_prompt().contains("Intanto, fuori scena") and g.story.system_prompt().contains("taglia sui goblin"))
	check("moves in the chapter diary", g.story.chapter_markdown("x").contains("## Intanto, fuori scena"))
	st.set_factions("")
	check("no factions, no moves", st.data.faction_moves.is_empty() and not g.story.system_prompt().contains("Fazioni"))

	# inspiration: a natural 20 on a d20 test gives it, the phone spends it
	var pid := str(st.characters()[0].id)
	var pch: Dictionary = st.find_entity(pid)
	pch.inspiration = false
	var e20 := st.player_roll(pid, {"dice": [{"s": 20, "v": 20}], "kind": "Prova", "mod": 2, "reason": "Prova di Atletica"})
	check("natural 20 gives inspiration", bool(e20.get("inspired", false)) and bool(pch.inspiration), e20)
	check("only one inspiration at a time", not bool(st.player_roll(pid, {"dice": [{"s": 20, "v": 20}], "kind": "Tiro salvezza"}).get("inspired", false)))
	pch.inspiration = false
	check("initiative 20 gives none", not bool(st.player_roll(pid, {"dice": [{"s": 20, "v": 20}], "kind": "Iniziativa"}).get("inspired", false)) and not bool(pch.inspiration))
	check("damage dice give none", not bool(st.player_roll(pid, {"dice": [{"s": 20, "v": 20}], "kind": "Danni"}).get("inspired", false)))
	pch.inspiration = true
	var used := st.player_roll(pid, {"dice": [{"s": 20, "v": 4, "drop": true}, {"s": 20, "v": 15}], "kind": "Prova", "adv": "adv", "insp": true, "reason": "Prova di Furtività"})
	check("inspiration spent for advantage", not bool(pch.inspiration) and str(used.reason).contains("ispirazione"), used)
	check("no inspiration, nothing to spend", not str(st.player_roll(pid, {"dice": [{"s": 20, "v": 9}, {"s": 20, "v": 3, "drop": true}], "kind": "Prova", "adv": "adv", "insp": true}).reason).contains("ispirazione"))
	check("phones see inspiration", st.player_view(pid).me.has("inspiration"))
	check("phones cannot set it", (func():
		st.update_character(pid, {"inspiration": true})
		return not bool(pch.inspiration)).call())
	var hp0 := int(pch.hp)
	pch.hp = 0
	pch.death_ok = 0
	pch.death_ko = 0
	check("death save 20 gives inspiration", st.death_save(pid, 20).contains("ispirazione") and bool(pch.inspiration))
	pch.hp = hp0
	st.set_inspiration(pid, false)

	# NPC attitudes: kept in the campaign, sent to the narrator, changed by a marker
	st.set_npcs("Marta: amichevole, ci deve un favore
Sgnacco: nemico giurato
Ilario")
	var npcs: Array = st.data.npcs
	check("NPCs read", npcs.size() == 3 and npcs[0].att == "amichevole" and npcs[0].note == "ci deve un favore" and npcs[1].att == "ostile" and npcs[2].att == "neutrale", npcs)
	check("NPCs in the prompt", g.story.system_prompt().contains("Marta: amichevole (ci deve un favore)") and g.story.system_prompt().contains("[[PNG:"))
	check("NPC text box round trip", st.npcs_text().split("
").slice(0, 2) == PackedStringArray(["Marta: amichevole, ci deve un favore", "Sgnacco: ostile"]), st.npcs_text().split("
"))
	var tg := GameStory.tags("Marta vi guarda storto.
[[PNG: Marta diffidente]]")
	check("NPC marker read", tg.size() == 1 and tg[0][0] == "png", tg)
	g._on_tag("png", "Marta diffidente")
	check("NPC attitude changed by the narrator", st.data.npcs[0].att == "diffidente")
	g._on_tag("png", "Bruno il fabbro ora è alleato")
	check("new NPC from the narrator", st.data.npcs.size() == 4 and st.data.npcs[3].name == "Bruno il fabbro" and st.data.npcs[3].att == "alleato", st.data.npcs)
	g._on_tag("png", "Qualcuno")
	check("marker without attitude ignored", st.data.npcs.size() == 4)
	check("NPC change in the private chronicle", st.data.chronicle.any(func(c): return c.cat == "png" and str(c.text).contains("Marta: diffidente") and not bool(c.get("public", true))))
	st.set_npcs("")
	check("no NPCs, no line", not g.story.system_prompt().contains("PNG già incontrati"))

	# chapter outlines checked for what the narrator needs
	var known := StoryImport.known_monsters(st)
	var good := {"title": "La grotta", "text": "Obiettivo: liberare i mercanti.
Mostri: Goblin x3 nella sala, Capo goblin, Lupo
Il capitolo finisce quando i mercanti escono." + "

Testo lungo.".repeat(200)}
	var bad := {"title": "Il ponte", "text": "Il troll chiede un pedaggio di 5 monete. Ha 84 PF e attacca con 2d6+4.
Mostri: Guardiano di vetro, Goblin x2 Prove: Atletica CD 14, Furtività CD 12
" + "

Altro.".repeat(300)}
	var res := StoryImport.check({"chapters": [good, bad]}, known)
	check("good outline passes", res.size() == 1 and res[0].chapter == 2, res)
	var iss: Array = res[0].issues if res.size() > 0 else []
	var all := "
".join(iss)
	check("outline: no objective in the part read", all.contains("obiettivo"), iss)
	check("outline: no end condition", all.contains("finisce quando"), iss)
	check("outline: dice and abbreviations", all.contains("1d6"), iss)
	check("outline: unknown monster only", all.contains("Guardiano di vetro") and not all.contains("\"Goblin") and not all.contains("Furtivit"), iss)
	check("outline: short list form accepted", StoryImport.check({"chapters": [{"title": "x", "text": "Obiettivo: mercanti liberi.\nFine: gruppo fuori con mercanti."}]}, known).is_empty())

	# passages of the full chapter text sent with one request
	var filler := "\n\nLa pioggia cade sui tetti di Roccalta e i contadini parlano del raccolto.".repeat(30)
	st.set_story({"title": "Prova", "chapters": [{"title": "La grotta", "text": "Obiettivo: liberare mercanti.\nFine: mercanti fuori." + filler
		+ "\n\nTobia il mercante tiene nascosta una chiave d'osso sotto la lingua: la mostra solo a chi gli promette di salvare sua figlia Lisetta."
		+ "\n\nLa sala del fuoco ha il soffitto basso annerito dal fumo e tre giacigli di paglia." + filler}]})
	g.story.chapter = 1
	g.story.transcript = [{"role": "assistant", "who": "Master", "text": "Nelle gabbie c'è un vecchio mercante. Cosa fate?"},
		{"role": "user", "who": "Aria", "text": "Chiedo a Tobia se sa dove sia la chiave."}]
	var pas: String = g.story.passages()
	check("passage found by name and word", pas.contains("chiave d'osso") and not pas.contains("giacigli"), pas)
	check("passage in the request", str(g.story.messages().back().content).contains("chiave d'osso"))
	check("passage kept short", pas.length() <= GameStory.PASSAGE_CHARS, pas.length())
	g.story.transcript = [{"role": "user", "who": "Aria", "text": "Aspetto e osservo il gruppo."}]
	check("no passage when nothing matches", g.story.passages() == "", g.story.passages())
	g.story.transcript = [{"role": "user", "who": "Bruno", "text": "Entro nella sala del fuoco e guardo i giacigli."}]
	check("passage for a room", g.story.passages().contains("giacigli"), g.story.passages())
	check("long paragraphs cut", GameStory._pieces("Frase uno. ".repeat(100)).all(func(p): return p.length() <= GameStory.PARA_CHARS))
	# read-aloud text: only the marked paragraphs, read without the model
	var ra := StoryImport.read_aloud("Obiettivo: segreto del master.\n\nDa leggere: La pioggia batte sulla strada.\n\nTobia mente.\n\n## Da leggere\n\nUna grotta si apre nella collina.\n\nUn fumo sottile esce dall'imbocco.\n\n## Note\n\nIl capo ha la chiave.")
	check("read aloud: marked paragraphs only", ra == ["La pioggia batte sulla strada.", "Una grotta si apre nella collina.", "Un fumo sottile esce dall'imbocco."], ra)
	var mt := StoryImport.master_text("Da leggere: " + "Lunga descrizione della valle. ".repeat(80) + "\n\nObiettivo: segreto del master.\n\n## Da leggere\n\nUna grotta.\n\n## Note\n\nIl capo ha la chiave.")
	check("master text: sheet without the long read-aloud text", mt == "Obiettivo: segreto del master.\n\n## Note\n\nIl capo ha la chiave.", mt)
	check("adapt room grows with the paragraph", GameStory.adapt_tokens("breve") == 260 and GameStory.adapt_tokens("x".repeat(2000)) > 600)
	st.set_story({"title": "Prova", "chapters": [{"title": "La strada", "text": "Obiettivo: segreto.\n\nDa leggere: La pioggia batte sulla strada.\n\nDa leggere: Due lupi sbucano dagli alberi. [[COMBATTIMENTO: Lupo x2]]\n\nDa leggere: Dopo la lotta, il silenzio."}]})
	var ch_was: int = g.story.chapter
	g.story.chapter = 2
	check("past the last chapter: adventure over, nothing repeated", g.story.adventure_over() and g.story.chapter_info().is_empty() and not g.story.reading_left())
	# found in the third playtest: the epilogue ended empty chapters again and again
	check("no chapter end asked after the adventure", not g.story.system_prompt().contains("[[FINE CAPITOLO]]"))
	g._on_tag("fine capitolo", "")
	check("narrator's chapter end ignored after the adventure", not g._closing and g.story.chapter == 2)
	g.story.chapter = 1
	check("first chapter not over", not g.story.adventure_over())
	g.story.chapter = ch_was
	g.story.transcript = []
	g.story.read_pos = 0
	check("chapter has text to read", g.story.reading_left())
	g.start_reading()
	check("reading starts with the first paragraph", g._reading and g.story.transcript.back().text == "La pioggia batte sulla strada." and g.story.read_pos == 1, g.story.transcript.back())
	check("read text not sent to the model", not g.narrator.busy)
	check("pause button shown", g.btn_read.visible and g.btn_read.text == "Pausa")
	check("phones see the reading", g.state.ai_reading == "on" and g.state.player_view(str(st.characters()[0].id)).ai.reading == "on")
	g.net.player_read.emit(str(st.characters()[0].id), false)
	check("a phone pauses the reading", not g._reading and g.state.ai_reading == "paused" and g.story.read_pos == 1)
	g.net.player_read.emit(str(st.characters()[0].id), true)
	check("a fight in the text stops the reading", not g._reading and g.state.ini().active and g.story.read_pos == 2)
	check("read text without markers", not str(g.story.transcript[1].text).contains("[["), g.story.transcript[1].text)
	check("resume button shown", g.btn_read.visible and g.btn_read.text == "Riprendi lettura")
	g.story.add("user", "Tavolo", "Il combattimento è finito: i lupi fuggono.")
	check("what happens at the table counts as a choice", g.story.reading_diverged())
	g.start_reading()
	check("after choices the model checks the next text", g._adapting and g.story.read_pos == 2)
	check("next text shown to the narrator", str(g.story.adapt_messages("Dopo la lotta.").back().content).contains("LEGGI"))
	g._on_finished("Sconfitti i lupi, sulla strada torna il silenzio.", true, "adapt")
	check("adapted text read", g.story.transcript.back().text == "Sconfitti i lupi, sulla strada torna il silenzio." and g.story.read_pos == 3 and not g.story.reading_diverged(), g.story.transcript.back())
	g._player_says("Aria", "Mi guardo intorno.")
	check("a player acting pauses the reading", not g._reading and g.story.read_pos == 3)
	g.start_reading()
	check("end of the text to read", not g._reading and not g.story.reading_left() and not g.btn_read.visible)
	check("adapt answer: read", GameStory.parse_adapt(" Leggi.").mode == "read")
	check("adapt answer: skip", GameStory.parse_adapt("SALTA").mode == "skip")
	check("adapt answer: label dropped", GameStory.parse_adapt("Leggete: Entrate nella locanda piena di fumo.").text == "Entrate nella locanda piena di fumo.")
	check("adapt answer: new text", GameStory.parse_adapt("«La porta è già aperta, il vento la sbatte.»").text == "La porta è già aperta, il vento la sbatte.")
	# a paragraph made pointless by the players is skipped, the next one checked
	g.story.read_pos = 1
	g.story.read_mark = 0
	g.start_reading()
	g._on_finished("SALTA", true, "adapt")
	check("skipped text, next one checked", g.story.read_pos == 2 and g._adapting, g.story.read_pos)
	g._on_finished("LEGGI", true, "adapt")
	check("text read as written", g.story.transcript.back().text == "Dopo la lotta, il silenzio." and g.story.read_pos == 3)
	# prepared during a pause: Riprendi lettura reads it at once
	g.pause_reading()
	g.state.combat_end()
	g.story.read_pos = 1
	g.story.read_mark = 0
	g._prep = {}
	g._prep_key = []
	g._prepare_next()
	check("pause prepares the next text", g._prep_key == g._reading_key(), [g._reading, g._adapting, g._closing, g.narrator.busy, g._want_narration, g.story.reading_diverged(), g.state.ini().active, g.checks.size()])
	g._on_finished("La strada è vuota, i lupi sono fuggiti.", true, "prep")
	check("prepared text kept", not g._prep.is_empty())
	g.start_reading()
	check("prepared text read without waiting", g.story.transcript.back().text == "La strada è vuota, i lupi sono fuggiti." and g.story.read_pos == 2, g.story.transcript.back())
	g.pause_reading()
	g.story.read_pos = 1
	g.story.read_mark = 0
	g._prep = {}
	g._prepare_next()
	g._player_says("Bruno", "Corro avanti.")
	check("a player acting drops the preparation", g._prep_key.is_empty() and g._prep.is_empty())
	g.story.read_pos = 1
	check("a player acting hands the text to the narrator", g.story.handed and not g.story.reading_left() and str(g.story.messages().back().content).contains("Come va avanti l'avventura"))
	g.story.handed = false
	check("narrator told the next text", str(g.story.messages().back().content).contains("Prossimo testo"))
	# a check when the action needs one, even if the narrator forgets it
	check("hint: traps", GameStory.check_hint("Prima di toccarla cerco con attenzione trappole.") == "Percezione")
	check("hint: climbing", GameStory.check_hint("Provo ad arrampicarmi sulla parete.") == "Atletica")
	check("hint: talking", GameStory.check_hint("Saluto l'oste e ordino da bere.") == "")
	check("hint: negated word", GameStory.check_hint("Alzo le mani per sembrare non minacciosa.") == "")
	# found in tests/playtest.gd: the private answer copied the request's notes
	var cs := GameStory.clean_secret("[[MESSAGGIO SEGRETO per Dario]]: Noti un residuo sulla paglia, come di veleno.\n\nIl goblin strilla e scappa. Cosa fate?\n[Messaggio SEGRETO di Dario: altro]")
	check("secret answer cleaned", cs == "Noti un residuo sulla paglia, come di veleno.", cs)
	check("not a monster", g.spawn("Nessuno").is_empty())
	# public requests do not carry the secrets (the model told them aloud)
	g.story.add_secret(str(st.characters()[0].id), "Aria", "Prendo di nascosto il sacchetto d'argento.")
	var pub := str(g.story.messages().back().content)
	check("secret not in public request", not pub.contains("sacchetto") and pub.contains("mosse segrete"), pub.left(300))
	check("secret in the private request", str(g.story.secret_messages("Aria", "altro").back().content).contains("sacchetto"))
	g.story.secrets.clear()
	# everybody down: the party wakes up at 1 PF instead of standing still
	g.state.combat_end()
	check("fight for the defeat", g.start_combat("Goblin"))
	for e in st.characters():
		e.hp = 0
	g._check_end()
	check("defeat: party wakes at 1 PF", st.characters().all(func(e): return int(e.hp) == 1) and not g.state.ini().active)
	for e in st.characters():
		e.hp = int(e.hp_max)
	g.state.combat_end()
	g.checks.clear()
	g.story.add("user", "Bruno", "Provo ad arrampicarmi sulla parete fino in cima.")
	check("hint in the request", str(g.story.messages().back().content).contains("PROVA: Atletica"))
	g._want_check = g.story.pending_check()
	g._on_finished("Bruno afferra la roccia bagnata e comincia a salire. Cosa fate?", true, "")
	check("forgotten check asked by the table", g.feed.any(func(e): return str(e.text).contains("Atletica (CD 15)")), g.feed.back().text)
	g.checks.clear()
	g.story.add("user", "Bruno", "Provo ad arrampicarmi sulla parete.")
	g._want_check = g.story.pending_check()
	g._on_finished("Bruno sale. [[PROVA: Atletica CD 12: Bruno]]", true, "")
	check("narrator's own check kept", g.feed.any(func(e): return str(e.text).contains("Atletica (CD 12)")), g.feed.back().text)
	g.checks.clear()
	# secret plots: not on the table, only on that phone, known to the narrator
	var c0 := str(st.characters()[0].id)
	var c1 := str(st.characters()[1].id)
	var feed_n: int = g.feed.size()
	g.net.player_secret.emit(c0, "Di nascosto rubo la mappa dal tavolo del capitano.")
	check("secret not on the table", g.feed.size() == feed_n)
	check("secret queued for the narrator", g._secret_queue.has(c0) or g.narrator.current_tag() == "secret")
	var tr := ""
	for line in g.story.transcript:
		tr += str(line.text)
	check("secret not in the transcript", not tr.contains("mappa dal tavolo"))
	g._secret_cid = c0
	g._on_finished("Le tue dita scivolano sulla pergamena: la mappa ora è nel tuo mantello.", true, "secret")
	var v0: Dictionary = st.player_view(c0).ai
	var v1: Dictionary = st.player_view(c1).ai
	check("secret answered on own phone", v0.secrets.size() == 1 and str(v0.secrets[0].a).contains("mantello"), v0.secrets)
	check("other phone sees nothing", v1.secrets.is_empty())
	var msgs: Array = g.story.messages()
	# public requests only say there are secrets: with the text the model told
	# them aloud (tests/llm_results/2026-11-24_partita*.md)
	check("public request keeps the secret out", not str(msgs.back().content).contains("rubo la mappa") and str(msgs.back().content).contains("mosse segrete"))
	check("private request remembers the secret", str(g.story.secret_messages(str(st.find_entity(c0).name), "e poi?").back().content).contains("rubo la mappa"))
	g._secret_queue.clear()

	# the game waits for Inizia; a phone can press it too
	g._wait_start("Pronti?", "Inizia l'avventura.")
	check("start waits", g._start_event != "" and st.ai_reading == "start" and g.btn_start.visible)
	g._on_player_said(st.characters()[0].id, "Vado avanti.")
	check("a phone message does not start the game", g._start_event != "")
	st.online_chars = {c0: true, c1: true}
	g._on_player_read(c0, true)
	check("one ready: still waiting", g._start_event != "" and st.ai_lobby.size() == 2 and st.player_view(c0).ai.lobby.size() == 2)
	g._on_player_read(c0, false)
	g._on_player_read(c1, true)
	check("ready taken back", g._start_event != "" and not g._ready_chars.has(c0))
	var tn: int = g.story.transcript.size()
	if st.characters().size() > 2:
		g._on_player_read(c0, true)
		check("phones ready, characters still free: waiting", g._start_event != "" and st.ai_lobby.size() == st.characters().size() and st.ai_lobby.any(func(x): return x.free))
		for c in st.characters():
			st.online_chars[str(c.id)] = true
		for c in st.characters():
			if str(c.id) != c0:
				g._on_player_read(str(c.id), true)
		g._on_player_read(c0, false)
	g._on_player_read(c0, true)
	check("all ready: the game starts", g._start_event == "" and st.ai_reading != "start" and st.ai_lobby.is_empty() and (g.story.transcript.size() > tn or g._reading or g._adapting))
	st.online_chars = {}

	# a reply without a question goes on by itself, at most twice
	g._auto_more = 0
	g._want_narration = false
	g._go_on("La porta si apre su un corridoio buio.", [])
	check("a reply never goes on by itself", not g._want_narration and str(g.story.transcript.back().text) != g.MORE_TEXT)
	g._want_narration = false
	g._go_on("Il corridoio scende ancora.", [])
	g._want_narration = false
	g._go_on("E ancora.", [])
	check("goes on twice at most", not g._want_narration and g._auto_more == 0)
	g._go_on("Un goblin vi sbarra la strada. Cosa fate?", [])
	check("a question stops it", not g._want_narration)

	# second pass of the narrator: the preamble is cut
	check("revision preamble cut", GameStory.clean_revision("Ecco la versione finale:\nLa nebbia sale dal fiume.") == "La nebbia sale dal fiume.")
	check("revision text kept", GameStory.clean_revision("La nebbia sale. Cosa fate?") == "La nebbia sale. Cosa fate?")
	var rv: Array = g.story.revise_messages("Bozza di prova.")
	check("revision request has the draft", str(rv[rv.size() - 2].content) == "Bozza di prova." and str(rv.back().content).contains("versione finale"))

	# each reply of the master says which player lines it answers
	var kept_tr: Array = g.story.transcript.duplicate()
	var rs: GameStory = g.story
	rs.transcript = [{"role": "assistant", "who": "Master", "text": "La porta è chiusa."},
		{"role": "user", "who": "German", "text": "Scassino la serratura."},
		{"role": "user", "who": "Tavolo", "text": "[Il tavolo chiede una prova]"},
		{"role": "user", "who": "Aria", "text": "Io resto di guardia."}]
	check("reply names the prompts", rs.reply_label() == "Risponde a German: «Scassino la serratura.»; Aria: «Io resto di guardia.»", rs.reply_label())
	rs.transcript.append({"role": "assistant", "who": "Master", "text": "La serratura scatta."})
	rs.transcript.append({"role": "user", "who": "Tavolo", "text": g.MORE_TEXT})
	check("reply goes on by itself", rs.reply_label(g.MORE_TEXT) == "Prosegue il racconto")
	rs.transcript.append({"role": "user", "who": "Bruno", "text": "parola ".repeat(30)})
	check("long prompt cut", rs.reply_label(g.MORE_TEXT).ends_with("…»") and rs.reply_label(g.MORE_TEXT).length() < 120)
	rs.transcript = kept_tr
	var fe: Dictionary = g.add_feed("Master", "", "master")
	g._set_feed_reply(fe, "Risponde a German: «Scassino la serratura.»")
	check("reply line on the PC", fe.node.get_parent().get_child(1).text.contains("German"))
	fe.text = "La serratura scatta."
	g._sync_phones()
	check("reply line on the phones", st.ai_feed.any(func(x): return str(x.get("re", "")).contains("German")))

	# Gemini for the revision: request shape, stream lines, daily cap, fallback
	var gb := Narrator.gemini_body([{"role": "system", "content": "Regole"}, {"role": "user", "content": "A"},
		{"role": "user", "content": "B"}, {"role": "assistant", "content": "Bozza"}, {"role": "user", "content": "Rileggi"}],
		{"max": 400, "temp": 0.4}, "gemini-4-hydrogen")
	check("gemini system instruction", str(gb.systemInstruction.parts[0].text) == "Regole")
	check("gemini turns joined and renamed", gb.contents.size() == 3 and str(gb.contents[0].parts[0].text) == "A\n\nB" and str(gb.contents[1].role) == "model", gb.contents)
	check("gemini 4 thinking low", str(gb.generationConfig.thinkingConfig.thinkingLevel) == "LOW" and int(gb.generationConfig.maxOutputTokens) == 1000)
	check("gemini 3 thinking minimal", str(Narrator.gemini_body([], {}, "gemini-3.8-flash").generationConfig.thinkingConfig.thinkingLevel) == "minimal")
	check("gemini retry with low", str(Narrator.gemini_body([], {}, "gemini-3.8-flash", 1).generationConfig.thinkingConfig.thinkingLevel) == "low")
	check("gemini 2.5 no thinking", int(Narrator.gemini_body([], {}, "gemini-2.5-flash").generationConfig.thinkingConfig.thinkingBudget) == 0)
	check("gemini without thinking settings", not Narrator.gemini_body([], {}, "gemini-4-hydrogen", 2).generationConfig.has("thinkingConfig"))
	check("gemini stream text", Narrator.gemini_piece('data: {"candidates":[{"content":{"parts":[{"text":"pensa","thought":true},{"text":"La nebbia"}]}}]}') == "La nebbia")
	check("gemini other lines", Narrator.gemini_piece("") == "" and Narrator.gemini_piece("data: [rotto") == "")
	var nr: Narrator = g.narrator
	nr.gemini_key = ""
	check("gemini off without a key", not nr.cloud_ready())
	nr.gemini_key = "chiave-di-prova"
	nr.gemini_cap = 2
	nr.gemini_used = 1
	nr.gemini_day = Time.get_date_string_from_system()
	check("gemini under the cap", nr.cloud_ready())
	nr.gemini_used = 2
	check("gemini over the cap", not nr.cloud_ready() and nr.cloud_text().contains("2 chiamate su 2"))
	nr.gemini_day = "2000-01-01"
	nr.gemini_blocked = "limite di uso raggiunto"
	check("gemini new day starts again", nr.cloud_ready() and nr.gemini_used == 0)
	nr.gemini_blocked = "limite di uso raggiunto"
	check("gemini blocked for the day", not nr.cloud_ready())
	nr.gemini_key = ""
	nr.gemini_blocked = ""
	# Gemini failed before any word: gemma revises the same draft
	g._live = {}
	g._draft = "Bozza di prova."
	nr.last_cloud = true
	g._on_finished("", false, "rev")
	check("gemini failed: the draft is told", g.story.transcript.back().text == "Bozza di prova.", g.story.transcript.back())
	# Gemini stopped after some words: they are thrown away, the draft is told
	g._draft = "La nebbia sale dal fiume e copre i ponti."
	nr.last_cloud = true
	g._on_finished("La nebbia sa", false, "rev")
	check("gemini cut text dropped", g.story.transcript.back().text == "La nebbia sale dal fiume e copre i ponti.", g.story.transcript.back())
	check("unfinished sentence trimmed", GameStory.trim_unfinished("Il ponte trema sotto i vostri piedi. Una voce chiama dal buio, poi si") == "Il ponte trema sotto i vostri piedi.")
	check("finished text kept", GameStory.trim_unfinished("Cosa fate?") == "Cosa fate?")
	# Gemini wrote the draft and Claude is off: the draft is told as it is
	check("claude off in tests", not nr.claude_ready())
	g._live = {}
	nr.last_cloud = true
	g._on_finished("Il vento porta odore di fumo dal villaggio. Cosa fate?", true, "draft")
	check("gemini draft told without a second pass", g.story.transcript.back().text == "Il vento porta odore di fumo dal villaggio. Cosa fate?" and not nr.busy, g.story.transcript.back())
	# Claude failed: the draft is told
	g._draft = "La torre crolla in una nube di polvere."
	nr.last_cloud = false
	nr.last_claude = true
	g._on_finished("", false, "rev")
	check("claude failed: the draft is told", g.story.transcript.back().text == "La torre crolla in una nube di polvere.")
	nr.last_claude = false
	var cp := Narrator.claude_prompt([{"role": "system", "content": "S"}, {"role": "user", "content": "A"}, {"role": "assistant", "content": "B"}])
	check("claude prompt: system apart, chat as text", cp[0] == "S" and str(cp[1]).contains("A") and str(cp[1]).contains("Il master (tu) ha scritto:\nB"))

	# a roll with no aim: the master asks what it is for
	check("bare roll: persuasion", GameStory.bare_check("Fammi fare una prova su persuasione") == "Persuasione", GameStory.bare_check("Fammi fare una prova su persuasione"))
	check("bare roll: perception", GameStory.bare_check("Tiro percezione") == "Percezione")
	check("roll with an aim", GameStory.bare_check("Faccio una prova di persuasione per convincere la guardia ad aprire") == "")
	check("plain action", GameStory.bare_check("Apro la porta") == "")
	g.story.add("user", "Aria", "Fammi fare una prova su persuasione")
	check("master asks why", g.story.pending_check().get("ask_why", false) and str(g.story.messages().back().content).contains("non dice cosa vuole ottenere"))

	# group turn: one phone acts, the others add theirs or pass, one answer
	var pa1: String = st.characters()[0].id
	var pb1: String = st.characters()[1].id
	st.online_chars = {pa1: true, pb1: true}
	g._start_event = ""
	var before_g: int = g.story.transcript.size()
	g._on_player_said(pa1, "Apro la cassa.")
	check("group turn waits for the others", not g._gather.is_empty() and g.story.transcript.size() == before_g and st.player_view(pb1).ai.gather.wait.size() == 1)
	g._on_player_said(pb1, "Io faccio la guardia alla porta.")
	check("group turn: both actions in one go", g._gather.is_empty() and g.story.transcript.size() == before_g + 2 and st.ai_gather.is_empty())
	g._on_player_said(pa1, "Guardo dentro.")
	g._on_player_pass(pb1)
	check("group turn: Passo closes it", g._gather.is_empty() and g.story.transcript.back().text == "Guardo dentro.")
	g._on_player_said(pa1, "Ascolto.")
	g._gather_tick(g.GATHER_SECONDS + 1.0)
	check("group turn: time runs out", g._gather.is_empty() and g.story.transcript.back().text == "Ascolto.")
	st.online_chars = {}

	# the sheet is locked once the game is under way: only the notes change
	g._refresh_read_btn()
	check("sheet locked during the game", st.sheet_locked and st.player_view(pa1).sheet_locked)
	nr.last_cloud = false
	nr.cancel()
	g._want_narration = false
	# the settings window has the Gemini fields and saves them
	g._show_settings()
	var gem_box: Array = g.find_children("*", "CheckBox", true, false).filter(func(c): return c.text.begins_with("Revisione con Gemini"))
	check("settings have Gemini", gem_box.size() == 1)
	var gl: LineEdit = null
	for e in g.find_children("*", "LineEdit", true, false):
		if e.secret and e.placeholder_text.contains("GEMINI_API_KEY"):
			gl = e
	gem_box[0].button_pressed = true
	gl.text = "chiave-finta"
	for b in g.find_children("*", "Button", true, false):
		if b.text == "Salva":
			b.pressed.emit()
			break
	check("Gemini settings saved", bool(g.settings.gemini_on) and g.narrator.gemini_key == "chiave-finta" and g.narrator.cloud_ready())
	g.settings.gemini_on = false
	g._apply_gemini()
	check("Gemini off again", not g.narrator.cloud_ready())

	# secret messages use the master's own providers: no key for the players
	var kch: Dictionary = st.characters()[0]
	var kch2: Dictionary = st.characters()[1]
	g._show_settings()
	check("five generic player key slots", g.find_children("*", "LineEdit", true, false).filter(func(e): return e.secret and e.placeholder_text.contains("facoltativa")).size() == 5)
	g.narrator.providers = []
	g.settings.player_keys = ["chiave-giocatore-1"]
	var own: Narrator = g._side_for(str(kch.id))
	check("old Gemini slot key answers the first character", own != null and own.gemini_key == "chiave-giocatore-1" and own != g.narrator)
	g.settings.player_keys = [{"provider": "NVIDIA NIM", "key": "chiave-nim"}, {"provider": "Groq", "key": "chiave-groq"}]
	var s1: Narrator = g._side_for(str(kch.id))
	var s2: Narrator = g._side_for(str(kch2.id))
	check("each slot its own provider and key", s1 != null and s2 != null and s1 != s2 and s1.providers[0].name == "NVIDIA NIM" and s1.providers[0].key == "chiave-nim" and s2.providers[0].name == "Groq" and s1.remote_ready("secret"))
	g.settings.player_keys = ["chiave-giocatore-1"]
	check("empty slot, no provider: the table answers", g._side_for(str(kch2.id)) == null)
	g.settings.player_keys = {"Vecchio nome": "chiave-vecchia"}
	check("old per-name keys keep their order", g.player_key(0) == "chiave-vecchia")
	g.settings.player_keys = []
	check("no provider, no side narrator", g._side_for(str(kch.id)) == null)
	g.narrator.providers = [{"name": "Groq", "url": "https://api.groq.com/openai/v1", "model": "m", "key": "chiave-master", "cap": 900, "roles": ["route", "secret"]}]
	var sn: Narrator = g._side_for(str(kch.id))
	check("master provider answers the secrets", sn != null and sn != g.narrator and sn.gemini_key == "" and sn.remote_ready("secret"))
	check("same side narrator for every player", g._side_for(str(kch2.id)) == sn)
	check("side shares the daily counts", sn.prov_usage == g.narrator.prov_usage)
	g.story.add_secret(str(kch.id), str(kch.name), "Rubo la chiave al mercante.")
	sn.set_meta("cid", str(kch.id))
	g._on_side_finished("Il mercante non se ne accorge.", true, "secret", sn)
	check("side narrator answers the secret", g._open_secret(str(kch.id)).is_empty())
	g.story.add_secret(str(kch.id), str(kch.name), "Nascondo la chiave nello stivale.")
	g._secret_queue.clear()
	g._on_side_finished("", false, "secret", sn)
	check("failed: back to the table", g._secret_queue.has(str(kch.id)) and g._side_for(str(kch.id)) == null)
	g._secret_queue.clear()
	g.narrator.providers = []

	# OpenAI-compatible providers (Groq, NVIDIA NIM...): request, stream, chain
	var rr: Array = g.provider_rows([{"name": "NVIDIA NIM", "model": "meta/llama-3.3-70b-instruct", "key": "k"}])
	check("retired default model replaced", rr[1].model == "nvidia/nemotron-3.5-lightning-30b-a3b" and rr[1].key == "k")
	check("nemotron is a reasoning model", Narrator.reasoning_model("nvidia/nemotron-3.5-lightning-30b-a3b"))
	var vo := Voice.new()
	var got := []
	vo.on_clip = func(f): got.append(f)
	var src := "user://test_frase.wav"
	var fw := FileAccess.open(src, FileAccess.WRITE)
	fw.store_string("RIFF....WAVE")
	fw.close()
	vo._share(src)
	check("piper sentence shared with phones", got.size() == 1 and FileAccess.file_exists(Voice.WEB_DIR.path_join(got[0])))
	check("shared clip name matches the served pattern", RegEx.create_from_string("^v[0-9]+_[0-9]+[.]wav$").search(got[0]) != null)
	DirAccess.remove_absolute(src)
	DirAccess.remove_absolute(Voice.WEB_DIR.path_join(got[0]))
	var hp := "user://test_eroi.json"
	DirAccess.remove_absolute(hp)
	GameState.hero_save({"id": "c9", "name": "Pip Tumblebottom", "cls": "Ladro", "level": 10, "hp_max": 73, "portrait": "x", "player": "Anna"}, hp)
	GameState.hero_save({"id": "c8", "name": "Pip", "cls": "Ladro", "level": 11, "hp_max": 80}, hp)
	var hs := GameState.heroes(hp)
	check("hero saved once per first name, newest wins", hs.size() == 1 and int(hs[0].level) == 11)
	check("hero drops id, portrait and player", not hs[0].has("id") and not hs[0].has("portrait") and not hs[0].has("player"))
	check("hero found by first name", not GameState.hero_find("pip", hp).is_empty())
	GameState.hero_delete("Pip", hp)
	check("hero forgotten", GameState.heroes(hp).is_empty())
	DirAccess.remove_absolute(hp)
	var su := Narrator.split_url("https://api.groq.com/openai/v1/")
	check("provider address", su.host == "api.groq.com" and su.port == 443 and su.tls and su.path == "/openai/v1", su)
	var su2 := Narrator.split_url("http://127.0.0.1:8080/v1")
	check("provider local address", su2.host == "127.0.0.1" and su2.port == 8080 and not su2.tls and su2.path == "/v1", su2)
	var ob := Narrator.openai_body([{"role": "user", "content": "A"}], {"max": 80, "temp": 0.1, "format": {"type": "object"}}, "openai/gpt-oss-120b", false)
	check("provider JSON mode", str(ob.response_format.type) == "json_object" and str(ob.reasoning_effort) == "low" and int(ob.max_tokens) == 680 and bool(ob.stream))
	check("provider gets the JSON shape", ob.messages.size() == 2 and str(ob.messages[0].content).contains("JSON Schema"))
	var ob2 := Narrator.openai_body([], {"max": 80}, "meta/llama-3.3-70b-instruct", false)
	check("provider plain model", not ob2.has("reasoning_effort") and not ob2.has("response_format") and int(ob2.max_tokens) == 80)
	check("provider retry without extras", not Narrator.openai_body([], {"format": {}}, "openai/gpt-oss-20b", true).has("response_format"))
	check("provider qwen3 without reasoning", str(Narrator.openai_body([], {}, "qwen/qwen3-32b", false).reasoning_effort) == "none")
	check("provider stream text", Narrator.openai_piece('data: {"choices":[{"delta":{"content":"La nebbia"}}]}') == "La nebbia")
	check("provider reasoning skipped", Narrator.openai_piece('data: {"choices":[{"delta":{"reasoning":"penso","content":null}}]}') == "")
	check("provider other lines", Narrator.openai_piece("data: [DONE]") == "" and Narrator.openai_piece(": ping") == "")
	var pn := Narrator.new()
	pn.persist_usage = false
	var groq := {"name": "Groq", "url": "https://api.groq.com/openai/v1", "key": "k", "model": "openai/gpt-oss-120b", "roles": ["route", "secret"], "cap": 2, "on": true}
	var nim := {"name": "NVIDIA NIM", "url": "https://integrate.api.nvidia.com/v1", "key": "k", "model": "m", "roles": ["draft", "secret"], "cap": 5, "on": true}
	pn.providers = [groq, nim]
	check("provider for its roles", pn.prov_ready(groq, "route") and not pn.prov_ready(groq, "draft") and pn.prov_ready(nim, "draft"))
	check("route chain: providers, then this PC", pn._chain_for({"role": "route"}) == [groq, "gemini", "local"])
	check("draft chain: Gemini first", pn._chain_for({"role": "draft", "cloud": true}) == ["gemini", nim, "local"])
	check("secret chain", pn._chain_for({"role": "secret"}) == [groq, nim, "local"])
	check("other requests stay on this PC", pn._chain_for({}) == ["local"])
	pn._prov_count(groq)
	pn._prov_count(groq)
	check("provider over its cap", not pn.prov_ready(groq, "route") and pn.prov_text("Groq") == "2 chiamate oggi")
	pn.prov_usage["NVIDIA NIM"] = {"day": Time.get_date_string_from_system(), "used": 0, "blocked": "chiave non valida"}
	check("provider blocked for the day", not pn.prov_ready(nim, "draft") and pn.prov_text("NVIDIA NIM").contains("chiave non valida"))
	pn.prov_usage["NVIDIA NIM"] = {"day": "2000-01-01", "used": 9, "blocked": "chiave non valida"}
	check("provider new day", pn.prov_ready(nim, "draft"))
	pn._prov_cool["NVIDIA NIM"] = Time.get_ticks_msec()
	check("provider rests after a failure", not pn.prov_ready(nim, "draft"))
	pn.local_fallback = false
	check("players' narrators never use this PC", pn._chain_for({"role": "secret"}).is_empty() and not pn.ask([], {"role": "secret"}) and not pn.busy)
	pn.free()
	# the settings list the providers and save them
	g._show_settings()
	var gq: Array = g.find_children("*", "CheckBox", true, false).filter(func(c): return c.text.begins_with("Groq"))
	check("settings have the providers", gq.size() == 1 and g.find_children("*", "LineEdit", true, false).filter(func(e): return e.secret and e.placeholder_text.contains("NVIDIA_NIM_API_KEY")).size() == 1)
	gq[0].button_pressed = true
	for e in g.find_children("*", "LineEdit", true, false):
		if e.secret and e.placeholder_text.contains("GROQ_API_KEY"):
			e.text = "chiave-groq"
	for b in g.find_children("*", "Button", true, false):
		if b.text == "Salva":
			b.pressed.emit()
			break
	check("provider settings saved", g.narrator.providers.size() == 1 and str(g.narrator.providers[0].name) == "Groq" and str(g.narrator.providers[0].key) == "chiave-groq", g.narrator.providers)
	check("router and draft on the internet", g.narrator.remote_ready("route") and g.narrator.remote_ready("draft") and not g.narrator.remote_ready("rev"))
	g.settings.providers = []
	g._apply_gemini()
	check("providers off again", g.narrator.providers.is_empty())

	# battle map: a picture of the place, aligned to the 48 px squares
	check("place of the fight", SceneArt.detect("La locanda è piena. Scendete in cantina tra le botti.") == "cantina")
	check("default place", SceneArt.detect("Nulla di speciale.") == "strada")
	var pic := SceneArt.make("cantina", 24, 16)
	check("scene picture size", pic.get_width() == 24 * 48 and pic.get_height() == 16 * 48)
	g.story.transcript.append({"role": "assistant", "who": "Master", "text": "Nella cantina, tra le botti, qualcosa si muove."})
	check("fight in the cellar", g.start_combat("Goblin"))
	var am := st.find_map(str(st.data.map_active))
	check("cellar map active", str(am.get("name", "")) == "Scena: Cantina" and float(am.cell) == 48.0 and am.tokens.size() >= 2, am.get("name", ""))
	st.combat_end()

	# initiative: a character with a phone rolls it there, the first turn waits
	var ip: String = st.characters()[0].id
	st.online_chars = {ip: true}
	check("fight asks initiative to the phone", g.start_combat("Goblin"))
	var ireq: Array = st.data.requests.filter(func(r): return r.type == "init" and r.chars == [ip])
	check("initiative request sent, no turn yet", ireq.size() == 1 and str(st.ini().current) == "" and g._init_wait > 0.0)
	var goblin_roll: Array = st.data.log.filter(func(l): return l.kind == "Iniziativa" and l.who_type == "monster")
	check("monster initiative is visible", not goblin_roll.is_empty() and not bool(goblin_roll.back().secret))
	st.player_roll(ip, {"dice": [{"s": 20, "v": 12}], "kind": "Iniziativa", "mod": 2, "request_id": ireq[0].id})
	check("phone roll marked", bool(st.data.log.back().phone))
	g._init_tick(0.1)
	check("phone roll starts the rounds", str(st.ini().current) != "" and g._init_wait == 0.0)
	st.combat_end()
	g.start_combat("Goblin")
	g._init_tick(g.INIT_SECONDS + 1.0)
	check("initiative time out: rolled automatically", str(st.ini().current) != "" and st.ini().combatants.all(func(c): return int(c.score) != Rules.NO_SCORE) and not st.data.requests.any(func(r): return r.type == "init"))
	st.combat_end()
	# only the characters with a player fight; a phone gone: the turn passes
	g.start_combat("Goblin")
	var pcs_in: Array = st.ini().combatants.filter(func(c): return c.type == "pc")
	check("only guided characters fight", pcs_in.size() == 1 and str(pcs_in[0].ref) == ip, pcs_in.size())
	g._init_tick(g.INIT_SECONDS + 1.0)
	while str(st.current_combatant().get("ref", "")) != ip:
		st.next_turn()
	g._combat_tick(0.1)
	var ip2: String = st.characters()[1].id
	st.online_chars = {ip2: true}  # the player of ip left, another is here
	var turn_before := str(st.ini().current)
	g._combat_tick(g.OFFLINE_SECONDS + 1.0)
	check("character without phone: turn passes", str(st.ini().current) != turn_before)
	st.combat_end()
	st.online_chars = {}
	# rest told by the narrator: PF really come back
	var rc: Dictionary = st.characters()[0]
	rc.hp = maxi(1, int(rc.hp_max) - 30)
	rc.hd_used = 0
	check("rest tag parsed", GameStory.tags("Dormite. [[RIPOSO: lungo]]") == [["riposo", "lungo"]])
	g._on_tag("riposo", "breve")
	check("short rest spends hit dice", int(rc.hp) > int(rc.hp_max) - 30 and int(rc.hd_used) > 0, [rc.hp, rc.hd_used])
	rc.hp = 1
	g._on_tag("riposo", "lungo")
	check("long rest: full PF", int(rc.hp) == int(rc.hp_max) and int(rc.hd_used) == 0)
	var atk_log := st.add_roll({"who": "x", "kind": "Attacco", "dice": [{"s": 20, "v": 15}], "res": "hit", "target": "Goblin"})
	check("attack result reaches the phones", st.public_entry(atk_log).res == "hit" and st.public_entry(atk_log).target == "Goblin")

	# router: the JSON answer is checked, a check gets its difficulty, an
	# attack on a monster of the campaign starts the fight
	check("route parsed", GameStory.parse_route('{"tipo":"prova","abilita":"rapidità di mano","cd":15,"mostri":""}') == {"tipo": "prova", "abilita": "Rapidità di Mano", "cd": 15, "mostri": ""})
	check("route garbage", GameStory.parse_route("non è JSON").is_empty() and GameStory.parse_route('{"tipo":"vola"}').is_empty())
	check("route schema lists skills", (GameStory.route_schema().properties.abilita.enum as Array).has("Percezione"))
	g.story.transcript.append({"role": "user", "who": "Aria", "text": "Scassino il forziere."})
	g.story.route = {"tipo": "prova", "abilita": "Rapidità di Mano", "cd": 17, "mostri": "", "line": "Scassino il forziere."}
	var pck: Dictionary = g.story.pending_check()
	check("router check with its difficulty", pck.get("skill") == "Rapidità di Mano" and int(pck.get("dc", 0)) == 17, pck)
	check("narrator told the exact check", str(g.story.messages().back().content).contains("[[PROVA: Rapidità di Mano CD 17: Aria]]"))
	g.story.transcript.append({"role": "user", "who": "Aria", "text": "Mi arrampico sul muro."})
	g.story.route = {"tipo": "parla", "abilita": "", "cd": 0, "mostri": "", "line": "Mi arrampico sul muro."}
	check("router says no check: no hint", g.story.pending_check().is_empty())
	g.story.route = {}
	check("no router: word list", g.story.pending_check().get("skill", "") == "Atletica")
	check("campaign monster", g.campaign_monsters("Goblin x2") and not g.campaign_monsters("Drago rosso") and not g.campaign_monsters(""))
	g._want_fight = "Goblin"
	g._ensure_fight([])
	check("router attack starts the fight", st.ini().active)
	st.combat_end()
	g._want_fight = "Goblin"
	g._ensure_fight([["combattimento", "Goblin"]])
	check("narrator's own fight tag wins", not st.ini().active and g._want_fight == "")
	# a downed or dead character has no voice at the table
	var d0: Dictionary = st.characters()[0]
	var d1: Dictionary = st.characters()[1]
	var lock0: bool = st.sheet_locked
	var online0: Dictionary = st.online_chars.duplicate()
	st.online_chars = {d0.id: true, d1.id: true}
	g._start_event = ""
	g._gather = {}
	d1.hp = int(d1.hp_max)
	d0.hp = 0
	d0.death_ok = 0
	d0.death_ko = 0
	check("fallen states", st.fallen(d0) == "svenuto" and st.fallen(d1) == "")
	check("phone told it is down", st.player_view(d0.id).ai.fallen == "svenuto" and st.player_view(d1.id).ai.fallen == "")
	check("group does not wait for it", g._phone_pcs() == [str(d1.id)], g._phone_pcs())
	var fn: int = g.feed.size()
	var told: int = g.story.transcript.size()
	g._on_player_said(d0.id, "Apro la porta di nascosto.")
	check("its words stay private", g.feed.size() == fn and g.story.transcript.size() == told and str(g.story.secrets.back().text).contains("Apro la porta"))
	g._secret_queue.clear()
	check("narrator knows who is out", str(g.story.messages().back().content).contains("Privi di sensi: " + str(d0.name)))
	check("private answer is a dream", str(g.story.secret_messages(str(d0.name), "Dove sono?").back().content).contains("un sogno"))
	check("no movement on the ground", st.player_move(d0.id, 1, 1) != "")
	g._on_player_said(d1.id, "Cerco aiuto.")
	check("the other is answered at once", g._gather.is_empty() and str(g.story.transcript.back().text) == "Cerco aiuto.", g._gather)
	# its turn in a fight: the phone rolls the death save, the fight waits
	d0.hp = int(d0.hp_max)
	check("fight for the death save", g.start_combat("Goblin"))
	g._wait_call = Callable()
	d0.hp = 0
	st.set_death(d0.id, 1, 1)
	for c in st.ini().combatants:
		if str(c.ref) == str(d0.id):
			st.ini().current = c.id
	g._turn_start(st.current_combatant())
	check("table waits for the phone", st.ai_death == str(d0.id) and st.player_view(d0.id).ai.death_turn and not st.player_view(d1.id).ai.death_turn)
	g._on_player_death_save(d1.id, 15)
	check("nobody else can roll it", st.ai_death == str(d0.id) and int(d0.death_ok) == 1)
	g._on_player_death_save(d0.id, 15)
	check("save rolled from the phone", st.ai_death == "" and int(d0.death_ok) == 2 and int(d0.death_ko) == 1, [d0.death_ok, d0.death_ko])
	var dl: Dictionary = st.public_entry(st.data.log.back())
	check("everyone sees the die", dl.kind == "Morte" and dl.outcome == "success" and str(dl.target).contains("Successi 2 su 3"), dl)
	g._on_player_death_save(d0.id, 15)
	check("one save per turn", int(d0.death_ok) == 2)
	check("companions see the marks", st.player_view(d1.id).party.any(func(p): return p.id == d0.id and int(p.death.ok) == 2 and int(p.death.ko) == 1))
	g._turn_start(st.current_combatant())
	g._end_pc_turn(d0.id)
	check("ending the turn rolls the save", st.ai_death == "" and int(d0.death_ok) + int(d0.death_ko) != 3 or int(d0.hp) == 1)
	st.combat_end()
	d0.hp = 0
	st.set_death(d0.id, 0, 0)
	g._wait_call = Callable()
	# won fight: stable, then awake after a rest
	check("fight for the stable test", g.start_combat("Goblin"))
	g._wait_call = Callable()
	for c in st.ini().combatants:
		if c.type == "monster":
			st.find_entity(str(c.ref)).hp = 0
	g._check_end()
	check("stable after a won fight", st.fallen(d0) == "stabile" and str(g.feed.back().text).contains("stabili"), g.feed.back().text)
	g.rest_tag("lungo")
	check("awake after a rest", st.fallen(d0) == "" and int(d0.hp) == 1, d0.hp)
	# dead: a spirit for the master only; a rest does not bring it back
	d0.hp = 0
	st.set_death(d0.id, 0, 3)
	g.rest_tag("lungo")
	check("rest does not raise the dead", st.fallen(d0) == "morto")
	check("narrator told of the dead", str(g.story.messages().back().content).contains("Morti: " + str(d0.name)))
	check("private answer to a spirit", str(g.story.secret_messages(str(d0.name), "Cosa vedo?").back().content).contains("spirito"))
	check("dead marked on the join page", st.char_choices("x").any(func(c): return c.id == d0.id and c.dead))
	g._revive(d0.id)
	check("raised from the PC", st.fallen(d0) == "" and int(d0.hp) == 1)
	# a new character during the game: level of the group, sheet open until it acts
	st.sheet_locked = true
	d1.level = 7
	var pcs_n: int = st.characters().size()
	g.net.clients[9901] = {"ws": WebSocketPeer.new(), "role": "player", "char_id": "", "token": "testtoken9901", "open": false}
	g.net._on_message(9901, {"t": "create_char", "name": "Zzprova", "player": "Test"})
	var nc: Dictionary = st.characters().back()
	check("new character at the group's level", st.characters().size() == pcs_n + 1 and int(nc.level) == 7 and int(nc.prof) == 3, nc.level)
	check("its sheet is open", not st.player_view(nc.id).sheet_locked and st.player_view(d1.id).sheet_locked)
	g.net._on_message(9901, {"t": "update_char", "char": {"cls": "Mago"}})
	check("its sheet can be filled in", str(nc.cls) == "Mago", nc.cls)
	check("narrator told to bring it in", str(g.story.transcript.back().text).contains("Zzprova"))
	g._on_player_said(nc.id, "Eccomi.")
	check("sheet closed once in play", st.player_view(nc.id).sheet_locked)
	g._gather = {}
	st.ai_gather = {}
	g.net.clients.erase(9901)
	st.data.claims.erase("testtoken9901")
	st.delete_character(nc.id)
	st.sheet_locked = lock0
	st.online_chars = online0
	st.set_story({})
	print("game test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit()
