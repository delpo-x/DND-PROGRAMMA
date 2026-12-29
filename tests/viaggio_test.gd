extends SceneTree
# "Viaggio" campaigns, with a made-up package: the real ones stay off the public repository.
# godot --headless --path . -s tests/viaggio_test.gd

var fails := 0


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func _book() -> Dictionary:
	return {
		"casella_iniziale": "2·1",
		"griglia": {"larghezza": 400, "altezza": 300, "margine": 50, "lato_casella": 100, "righe": [2, 3], "colonne": [1, 3]},
		"regole": {"scaglioni": [{"nome": "I", "livelli": [1, 2], "bonus_cd": 0}, {"nome": "II", "livelli": [3, 4], "bonus_cd": 1}],
			"tappe_per_livello": {"2": 1, "3": 2, "4": 4},
			"ombra": {"min": 0, "max": 12, "soglie": [{"da": 6, "effetto": "CD +1"}]},
			"contatori": [{"chiave": "favore", "nome": "Favore"}, {"chiave": "giocati", "nome": "No"}],
			"favore": {"soglie": [{"da": 2, "effetto": "Vi credono"}]}},
		"minacce": {"goblin": {"nome": "Goblin", "per_scaglione": {"I": "3 Goblin", "II": "1 Capitano, 4 Goblin, 2 Draghi"}}},
		"caselle": {"2·1": {"codice": "AA1", "vicine": ["2·2", "3·1"]}, "2·2": {"codice": "AA2", "vicine": ["2·1"]}, "3·1": {"codice": "AA3", "vicine": ["2·1"]}},
		"eventi": {
			"AA1": {"codice": "AA1", "titolo": "Partenza", "casella": "2·1", "tappe": 1, "prove": [{"kind": "ability", "param": "FOR", "nome": "Forza", "cd": 12}], "minacce": [], "corpo": [{"tipo": "leggere", "paragrafi": ["Piove."]}, {"tipo": "testo", "testo": "Vedi [AA2]."}]},
			"AA2": {"codice": "AA2", "titolo": "Il ponte", "luogo": "Riva", "casella": "2·2", "tappe": 1, "prove": [], "minacce": ["goblin"], "corpo": []},
			"AA3": {"codice": "AA3", "titolo": "Il bosco", "casella": "3·1", "tappe": 0, "prove": [], "minacce": [], "corpo": []}},
		"combattimenti": [{"id": "AA2-1", "codice": "AA2", "colonne": 4, "righe": 5, "nemici": [{"n": 1, "x": 1, "y": 0}, {"n": 2, "x": 2, "y": 0}],
			"partenza": [{"x": 0, "y": 3, "larghezza": 4, "altezza": 2}],
			"terreno": {"muri": ["0,2", "9,9"], "ripari": ["1,2"], "alti": ["2,2"], "vuoti": ["3,2"], "difficili": ["0,1"]},
			"segni": [{"x": 1, "y": 1, "testo": "leva"}]},
			{"id": "AA2-2", "codice": "AA2", "colonne": 4, "righe": 5, "minacce": [], "nemici": [], "partenza": [{"x": 0, "y": 4, "larghezza": 1, "altezza": 1}, {"x": 3, "y": 0, "larghezza": 1, "altezza": 1}]}],
		"piste": [{"pista": "Il ferro", "caselle": ["2·1", "2·2"]}],
	}


func _zip() -> PackedByteArray:
	var camp := {"version": 1, "name": "Prova viaggio", "characters": [Rules.blank_character("Ana"), Rules.blank_character("Bo")],
		"monsters": [{"id": "m1", "name": "Goblin", "ac": 15, "hp": 7, "hp_max": 7, "revealed": false}, {"id": "m2", "name": "Capitano hobgoblin", "ac": 17, "hp": 39, "hp_max": 39, "revealed": false}]}
	for i in camp.characters.size():
		camp.characters[i].id = "c%d" % i
	var img := Image.create(256, 320, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.5, 0.3))
	var world := Image.create(400, 300, false, Image.FORMAT_RGB8)
	world.fill(Color(0.8, 0.7, 0.5))
	var p := "user://_viaggio_test.zip"
	var z := ZIPPacker.new()
	z.open(p)
	for f in [["Pack/Prova.dndtavolo.json", JSON.stringify(camp).to_utf8_buffer()],
			["Pack/dati/campagna.json", JSON.stringify(_book()).to_utf8_buffer()],
			["Pack/dati/stato-iniziale.json", JSON.stringify({"casella": "2·1", "percorso": ["2·1"], "tappe": 0, "livello": 1, "ombra": 0}).to_utf8_buffer()],
			["Pack/mappe/mappa-master.jpg", world.save_jpg_to_buffer()],
			["Pack/mappe/giocatori/AA2-1.png", img.save_png_to_buffer()]]:
		z.start_file(f[0])
		z.write_file(f[1])
		z.close_file()
	z.close()
	var b := FileAccess.get_file_as_bytes(p)
	DirAccess.remove_absolute(p)
	return b


func _maps_zip(code: String) -> PackedByteArray:
	var p := "user://_viaggio_maps.zip"
	var z := ZIPPacker.new()
	z.open(p)
	z.start_file("dati/mappe.json")
	z.write_file(JSON.stringify({"combattimenti": [{"id": code + "-1", "codice": code, "sottotitolo": "Nuova"}]}).to_utf8_buffer())
	z.close_file()
	z.start_file("mappe/giocatori/%s-1.jpg" % code)
	z.write_file(Image.create(8, 8, false, Image.FORMAT_RGB8).save_jpg_to_buffer())
	z.close_file()
	z.close()
	var b := FileAccess.get_file_as_bytes(p)
	DirAccess.remove_absolute(p)
	return b


func _init() -> void:
	var st = load("res://scripts/state.gd").new()
	st.persist = false
	var r := Viaggio.import_zip(st, _zip())
	check("import", not r.begins_with("!"), r)
	check("active", Viaggio.active(st))
	check("start square", Viaggio.state(st).casella == "2·1")
	check("pictures copied", FileAccess.file_exists(Viaggio.dir_of(st.data.id) + "/mondo.jpg") and FileAccess.file_exists(Viaggio.dir_of(st.data.id) + "/mappe/AA2-1.png"))
	check("cell_at", Viaggio.cell_at(st, Vector2(170, 60)) == "2·2", Viaggio.cell_at(st, Vector2(170, 60)))
	check("cell_at outside", Viaggio.cell_at(st, Vector2(10, 10)) == "")
	check("cell_rect", Viaggio.cell_rect(st, "3·1") == Rect2(50, 150, 100, 100), Viaggio.cell_rect(st, "3·1"))
	var uneven: Dictionary = Viaggio.book(st).griglia
	uneven["linee_x"] = [10, 40, 100, 120]
	uneven["linee_y"] = [5, 25, 90]
	check("uneven squares", Viaggio.cell_rect(st, "3·2") == Rect2(40, 25, 60, 65), Viaggio.cell_rect(st, "3·2"))
	check("uneven cell_at", Viaggio.cell_at(st, Vector2(39, 24)) == "2·1" and Viaggio.cell_at(st, Vector2(121, 24)) == "")
	uneven.erase("linee_x")
	uneven.erase("linee_y")
	check("neighbours", Viaggio.neighbours(st, "2·1") == ["2·2", "3·1"])
	check("event_at", str(Viaggio.event_at(st, "2·2").titolo) == "Il ponte")

	# checks: DC raised by the tier, ability kind goes to every character
	var msg := Viaggio.send_check(st, {"kind": "ability", "param": "FOR", "cd": 12})
	var req: Dictionary = st.data.requests[st.data.requests.size() - 1]
	check("check sent", req.type == "ability" and req.param == "FOR" and req.dc == 12 and req.chars.size() == 2, msg)
	check("ability label", Rules.check_label("ability", "FOR") == "Prova di Forza", Rules.check_label("ability", "FOR"))

	# closing events adds tappe once and tells the reachable level
	check("close 1", Viaggio.close_event(st, "2·1") == 2)
	check("close twice no extra", Viaggio.close_event(st, "2·1") == 2 and Viaggio.state(st).tappe == 1)
	check("close 2", Viaggio.close_event(st, "2·2") == 3)
	Viaggio.set_counter(st, "livello", 3)
	check("tier II", Viaggio.tier(st).nome == "II")
	Viaggio.send_check(st, {"kind": "skill", "param": "percezione", "cd": 12})
	check("dc +1 in tier II", st.data.requests[st.data.requests.size() - 1].dc == 13)
	check("to next level", Viaggio.tappe_to_next(st) == 2, Viaggio.tappe_to_next(st))

	# counters and thresholds
	Viaggio.set_counter(st, "ombra", 20)
	check("ombra clamped", Viaggio.state(st).ombra == 12)
	check("ombra effect", Viaggio.effects(st, "ombra") == ["CD +1"])
	check("own counters, none over a journey field", Viaggio.extra_counters(st).map(func(c): return c.chiave) == ["favore"])
	Viaggio.set_counter(st, "favore", 2)
	check("own counter effect", int(Viaggio.state(st).favore) == 2 and Viaggio.effects(st, "favore") == ["Vi credono"])
	Viaggio.set_counter(st, "favore", -1)
	check("own counter not below 0", int(Viaggio.state(st).favore) == 0)
	Viaggio.move_to(st, "2·2")
	check("move", Viaggio.state(st).casella == "2·2" and Viaggio.state(st).percorso == ["2·1", "2·2"])

	# threats and fight
	check("parse threat", Viaggio.parse_threat("1 Capitano hobgoblin, 14 Goblin") == [[1, "Capitano hobgoblin"], [14, "Goblin"]])
	check("template prefix", str(Viaggio.template_for(st, "Capitano").name) == "Capitano hobgoblin")
	check("template none", Viaggio.template_for(st, "Draghi").is_empty())
	var rep := Viaggio.prepare_fight(st, Viaggio.event_at(st, "2·2"))
	var copies: Array = st.monsters().filter(func(m): return m.get("viaggio_copia", false))
	check("fight monsters", copies.size() == 5, rep)
	check("fight missing reported", rep.contains("2 Draghi"), rep)
	var mp: Dictionary = st.find_map(st.data.map_active)
	check("fight map", not mp.is_empty() and is_equal_approx(float(mp.cell), 64.0), mp.get("cell", 0))
	check("enemies placed", mp.tokens.filter(func(t): return not t.ref.begins_with("c")).size() == 2 and rep.contains("3 in riserva"), rep)
	var pc_tokens: Array = mp.tokens.filter(func(t): return t.ref == "c0" or t.ref == "c1")
	check("pcs in start area", pc_tokens.size() == 2 and pc_tokens.all(func(t): return int(t.y) >= 3), pc_tokens)
	check("template untouched", st.monsters().filter(func(m): return m.name == "Goblin").size() == 1)

	# terrain that comes with the map
	check("terrain", mp.walls == ["0,2"] and mp.low == ["1,2"] and mp.tall == ["2,2"] and mp.difficult == ["0,1"] and MapSight.gaps(mp) == ["3,2"], [mp.walls, mp.blocked])
	check("signs stay with the master", mp.signs[0].t == "leva" and not JSON.stringify(st._public_map("")).contains("leva"))
	check("phones read the place, not the title", st._public_map("").name == "Riva", mp.name)
	check("two maps", Viaggio.fights(st, Viaggio.event_at(st, "2·2")).size() == 2)
	var before: int = st.monsters().size()
	var rep2 := Viaggio.prepare_fight(st, Viaggio.event_at(st, "2·2"), Viaggio.fights(st, Viaggio.event_at(st, "2·2"))[1])
	check("second moment has its own threats", st.monsters().size() == before, rep2)

	# half tappe, one event on two squares
	Viaggio.set_counter(st, "tappe", 1.5)
	check("half tappe", Viaggio.tappe_txt(1.5) == "1½" and Viaggio.tappe_txt(0.5) == "½" and Viaggio.tappe_txt(2.0) == "2" and Viaggio.level_for(st, 1.5) == 2)

	# one way to climb at a time: tappe or XP
	var ana: Dictionary = st.characters()[0]
	var said: Array = []
	st.notice.connect(func(t): said.append(t))
	check("tappe by default", st.level_by() == "tappe" and str(st.progress_view(ana).text).contains("Tappe"), st.progress_view(ana))
	st.award_xp(700)
	check("XP kept but silent", said.is_empty() and int(ana.xp) == 350 and st.xp_ready().is_empty(), said)
	st.set_level_by("pe")
	check("XP decide", st.xp_ready().size() == 2 and Viaggio.state(st).livello == 1 and str(st.progress_view(ana).text).contains("PE"), st.progress_view(ana))
	st.set_level_by("tappe")

	# a maps-only zip renews the maps and keeps the progress
	var where := str(Viaggio.state(st).casella)
	var up := Viaggio.import_zip(st, _maps_zip("AA2"))
	check("maps update", up.contains("1 mappe aggiornate") and Viaggio.book(st).combattimenti[0].sottotitolo == "Nuova" and Viaggio.state(st).casella == where, up)
	var at := Viaggio.dir_of(str(st.data.id)) + "/mappe/AA2-1"
	check("the new picture takes the place of the old", FileAccess.file_exists(at + ".jpg") and not FileAccess.file_exists(at + ".png"))
	check("maps of another campaign", Viaggio.import_zip(st, _maps_zip("ZZ9")).begins_with("!"))

	Viaggio.read_to_screen(st, "Partenza", "Piove.")
	check("screen reading", st.screen_view().reading.text == "Piove.")
	Viaggio.read_to_screen(st, "", "")
	check("screen cleared", st.screen_view().reading.is_empty())

	# clean up the files written by the test
	if not mp.is_empty():
		DirAccess.remove_absolute(st.map_path(mp.file))
	var d := Viaggio.dir_of(st.data.id)
	for f in DirAccess.get_files_at(d + "/mappe"):
		DirAccess.remove_absolute(d + "/mappe/" + f)
	DirAccess.remove_absolute(d + "/mappe")
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d + "/" + f)
	DirAccess.remove_absolute(d)
	print("viaggio: %s" % ("OK" if fails == 0 else "%d FAIL" % fails))
	quit(1 if fails else 0)
