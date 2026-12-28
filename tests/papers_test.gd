extends SceneTree
# Sheets shown to the players and private messages: who receives what, what the
# server hands out, undo, saving. Everything here is invented.
# godot --headless --path . -s tests/papers_test.gd

const Net := preload("res://scripts/net.gd")

var fails := 0
var st: GameState
var files: Array = []


func check(name: String, ok: bool, info = "") -> void:
	print(("ok   " if ok else "FAIL ") + name + " " + str(info))
	if not ok:
		fails += 1


func pic(w: int, h: int, col: Color) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(col)
	return im


func sheets(who: String) -> Array:
	return st.player_view(who).sheets.map(func(s): return s.title)


func _init() -> void:
	st = GameState.new()
	st.persist = false
	st.new_campaign("Test fogli")
	var a: String = st.add_character("Aria", "").id
	var b: String = st.add_character("Bruno", "").id

	# ---- sheets
	check("empty sheet refused", Papers.add(st, "Solo il titolo", "  ").is_empty() and st.data.handouts.is_empty())
	var l := Papers.add(st, "Lettera", "Vieni al mulino.")
	var p := Papers.add(st, "", "", pic(3000, 1500, Color(0, 0, 0, 0)))
	files.append(str(p.file))
	check("kept until shown", sheets(a).is_empty() and st.screen_view().sheet.is_empty())
	check("title made up", p.title == "Immagine")
	var im := Image.load_from_file(Papers.path(p.file))
	check("large picture scaled, see-through becomes paper", im.get_width() == 2048 and int(p.h) == 1024 and im.get_pixel(5, 5).r > 0.8, im.get_size())
	files.append(Papers._save(pic(4, 4, Color.RED), {}))
	check("name not to be guessed", str(p.file).length() == 24 and files[1] != files[0], files)
	check("picture not handed out before", not Papers.served(st, p.file))
	Papers.show_to(st, l.id, [a])
	check("only to the chosen one", sheets(a) == ["Lettera"] and sheets(b).is_empty())
	check("nobody without a character", st.player_view("").sheets.is_empty())
	Papers.show_to(st, p.id, ["*"])
	check("last shown comes first", sheets(a) == ["Immagine", "Lettera"] and sheets(b) == ["Immagine"])
	check("picture handed out", Papers.served(st, p.file) and st.player_view(b).sheets[0].url == "/foglio/%s.jpg" % p.file)
	check("other names refused", not Papers.served(st, "../../x") and not Papers.served(st, "0".repeat(24)) and not Papers.served(st, ""))
	Papers.seen(st, a, p.id)
	Papers.seen(st, b, l.id)
	check("read by", p.seen == [a] and l.seen.is_empty() and not st.player_view(a).sheets[0].new and st.player_view(b).sheets[0].new)
	Papers.show_to(st, p.id, [a, b])
	check("adding somebody does not reopen it for the others", p.seen == [a])
	Papers.show_to(st, p.id, ["*"])
	check("shown to all again: new for all", p.seen.is_empty())
	Papers.on_screen(st, p.id, true)
	Papers.on_screen(st, l.id, true)
	check("one on the shared screen", st.screen_view().sheet.title == "Lettera" and not p.screen)
	check("the screen knows nothing of the players' sheets", not JSON.stringify(st.screen_view()).contains(str(p.file)))
	Papers.on_screen(st, l.id, false)
	Papers.show_to(st, p.id, [])
	check("taken back", sheets(b).is_empty() and not Papers.served(st, p.file))
	var old := str(p.file)
	check("new picture, old one deleted", Papers.edit(st, p.id, "Mappa", "Nord in alto", pic(50, 50, Color.RED)) and str(p.file) != old and not FileAccess.file_exists(Papers.path(old)))
	files.append(str(p.file))
	check("text only", Papers.edit(st, p.id, "Mappa", "Nord in alto", null, true) and p.file == "" and not FileAccess.file_exists(Papers.path(files[2])))
	check("cannot be emptied", not Papers.edit(st, p.id, "Mappa", "") and p.text == "Nord in alto")

	# ---- messages
	var told: Array = []
	st.whispered.connect(func(c, m): told.append([c, m]))
	check("empty message refused", not Papers.write(st, a, "   ", false) and not Papers.write(st, "nessuno", "ciao", true))
	Papers.write(st, a, "Rubo la chiave", false)
	Papers.write(st, a, "di nascosto", false)
	check("master has two to read", Papers.unread(st) == 2 and told == [[a, false], [a, false]])
	check("only on that phone", st.player_view(a).chat.list.size() == 2 and st.player_view(b).chat.list.is_empty())
	var elsewhere := JSON.stringify([st.screen_view(), st.player_view(b), st.player_view("")])
	check("nowhere else", not elsewhere.contains("chiave"))
	check("not in the chronicle", not JSON.stringify(st.data.chronicle).contains("chiave") and not JSON.stringify(st.data.log).contains("chiave"))
	Papers.write(st, a, "Ci riesci", true)
	check("answering is reading", Papers.unread(st) == 0 and st.player_view(a).chat.new == 1 and st.player_view(a).chat.list[-1].me == false)
	Papers.read(st, a, false)
	check("read by the player", st.player_view(a).chat.new == 0)
	Papers.write(st, b, "x".repeat(5000), false)
	check("length limited", str(Papers.thread(st, b).l[0].x).length() == Papers.MAX_MESSAGE)
	for i in 230:
		Papers.write(st, b, str(i), false)
	check("long threads trimmed", Papers.thread(st, b).l.size() == Papers.KEPT and st.player_view(b).chat.list.size() == Papers.SENT and st.player_view(b).chat.list[-1].x == "229")

	# ---- undo and saving
	st.undo_reset()
	st._last_touch = -100000  # as if some time had passed
	st.change_hp(a, -1)
	st.undo_tick(true)
	var hp := int(st.find_entity(a).hp)
	Papers.write(st, a, "Dopo il colpo", true)
	var made := Papers.add(st, "Biglietto", "Scappa")
	Papers.show_to(st, made.id, ["*"])
	check("undo leaves messages and sheets", st.undo() and int(st.find_entity(a).hp) != hp and Papers.thread(st, a).l[-1].x == "Dopo il colpo" and sheets(b) == ["Biglietto"])
	check("no number used twice", str(Papers.add(st, "Altro", "x").id) != str(made.id))
	var st2 := GameState.new()
	st2.persist = false
	st2.data = st2._normalize(JSON.parse_string(JSON.stringify(st.data)))
	Papers.write(st2, a, "Dopo il salvataggio", false)
	check("saved and read back", st2.player_view(a).chat.list[-1].x == "Dopo il salvataggio" and Papers.unread(st2) == Papers.unread(st) + 1)
	var bare: Dictionary = JSON.parse_string(JSON.stringify(st.data))
	bare.erase("handouts")
	bare.erase("whispers")
	st2.data = st2._normalize(bare)
	check("older campaign opens", Papers.write(st2, a, "ciao", false) and st2.player_view(b).sheets.is_empty())
	st.ai_master = true
	check("Dnd The Game keeps its own secrets", st.player_view(a).chat == null)
	st.ai_master = false

	# ---- what a phone may ask
	var net = Net.new()
	net.state = st
	var n := func(role: String, cid: String, msg: Dictionary) -> void:
		net.clients[7] = {"ws": WebSocketPeer.new(), "role": role, "char_id": cid, "token": "testtoken7", "open": false}
		net._on_message(7, msg)
	var before: int = Papers.thread(st, a).l.size()
	n.call("spectator", a, {"t": "msg", "text": "intruso"})
	n.call("screen", "", {"t": "msg", "text": "intruso"})
	n.call("player", "", {"t": "msg", "text": "intruso"})
	check("only a player with a character writes", Papers.thread(st, a).l.size() == before)
	n.call("player", a, {"t": "msg", "text": "eccomi", "char_id": b})
	check("always as oneself", Papers.thread(st, a).l[-1].x == "eccomi" and Papers.thread(st, b).l[-1].x == "229")
	n.call("player", a, {"t": "msg_seen"})
	n.call("player", a, {"t": "sheet_seen", "id": made.id})
	check("seen from the phone", st.player_view(a).chat.new == 0 and Papers.find(st, made.id).seen == [a])
	net.free()

	for f in files:
		if FileAccess.file_exists(Papers.path(f)):
			DirAccess.remove_absolute(Papers.path(f))
	print("papers test: " + ("OK" if fails == 0 else "%d FAIL" % fails))
	quit(1 if fails else 0)
