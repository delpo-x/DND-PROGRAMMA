extends SceneTree
# Checks the master's real-dice entry, typed numbers not yet confirmed and the
# death-save row, with the whole app loaded.

var ok := true


func _check(name: String, cond: bool, detail = "") -> void:
	print("%s %s %s" % ["ok  " if cond else "FAIL", name, str(detail)])
	ok = ok and cond


func _init() -> void:
	var app = load("res://main.tscn").instantiate()
	app.state.persist = false
	root.add_child(app)
	for i in 10:
		await process_frame
	var st: GameState = app.state
	st.new_campaign("Test dadi veri")
	var a: Dictionary = st.add_character("Aria", "")
	var dice = app.tab_dice
	# real dice with advantage: 7 then 15 -> keeps 15
	dice.counts = {}
	dice.mod = 2
	dice._toggle_manual()
	_check("button text in real-dice mode", dice.roll_btn.text == "Inserisci tiro", dice.roll_btn.text)
	dice._set_adv("adv")
	dice.roll_now()
	await process_frame
	_check("picker asks two d20", dice.pick_steps.size() == 2, dice.pick_steps)
	dice._pick(7)
	await process_frame
	dice._pick(15)
	await process_frame
	var e: Dictionary = dice.last_entry
	_check("advantage keeps 15, total 17", int(e.get("total", 0)) == 17 and bool(e.get("manual", false)), e.get("dice", []))
	_check("advantage off after the roll", dice.adv == "none")
	_check("button usable again", not dice.roll_btn.disabled)
	# d100: tens 00 + units 0 = 100, with Indietro in between
	dice.counts = {100: 1}
	dice.mod = 0
	dice.roll_now()
	await process_frame
	dice._pick(30)
	dice._pick_back()
	await process_frame
	dice._pick(0)
	await process_frame
	dice._pick(0)
	await process_frame
	_check("d100 00 + 0 = 100", int(dice.last_entry.get("total", 0)) == 100, dice.last_entry.get("dice", []))
	# cancel leaves the button usable
	dice.roll_now()
	await process_frame
	dice._pick_cancel()
	_check("cancel: no roll, button usable", int(dice.last_entry.total) == 100 and not dice.roll_btn.disabled)
	# a number typed without Enter is used
	var sb := SpinBox.new()
	sb.max_value = 999
	root.add_child(sb)
	sb.get_line_edit().text = "12"
	_check("typed number used without Enter", UI.spin_value(sb) == 12)
	# spectator: public view of the shared screen, read only, not listed for the master
	var ws := WebSocketPeer.new()
	ws.connect_to_url("ws://127.0.0.1:%d" % app.net.ws_port())
	var msgs: Array = []
	var t0 := Time.get_ticks_msec()
	while ws.get_ready_state() != WebSocketPeer.STATE_OPEN and Time.get_ticks_msec() - t0 < 5000:
		ws.poll()
		await process_frame
	ws.send_text(JSON.stringify({"t": "hello", "token": "spectator-test-1", "role": "spectator"}))
	await _collect(ws, msgs, 20)
	var view: Dictionary = {}
	for m in msgs:
		if m.get("t") == "state":
			view = m.s
	_check("spectator gets the shared-screen view", view.has("init") and view.has("log") and not view.has("me") and not view.has("requests"), view.keys())
	# by peer: a browser tab left open on this port may connect too, and is rightly listed
	var watchers: Array = app.net.clients.keys().filter(func(id): return app.net.clients[id].role == "spectator")
	var listed: Array = app.net.client_list().map(func(c): return c.peer)
	_check("spectator connected", not watchers.is_empty())
	_check("spectator not listed for the master", not watchers.any(func(id): return id in listed), listed)
	var log_before: int = st.data.log.size()
	var hp_before := int(a.hp)
	for bad in [{"t": "roll", "dice": [{"s": 20, "v": 20, "drop": false}], "mod": 0, "kind": "Libero"},
			{"t": "hp", "d": 5}, {"t": "claim", "char_id": a.id}, {"t": "create_char", "name": "Intruso"}]:
		ws.send_text(JSON.stringify(bad))
	await _collect(ws, msgs, 20)
	_check("spectator can't act", st.data.log.size() == log_before and int(a.hp) == hp_before and st.characters().size() == 1)
	st.master_roll("", "Libero", [{"s": 20, "v": 11, "drop": false}], 0, "none", "prova pubblica", false, "1d20")
	var got_roll := false
	msgs.clear()
	await _collect(ws, msgs, 20)
	for m in msgs:
		if m.get("t") == "roll" and int(m.e.total) == 11:
			got_roll = true
	_check("spectator sees public rolls", got_roll)
	# rulers and areas: shown to the others, never from a monster still hidden
	var board := Image.create(400, 400, false, Image.FORMAT_RGB8)
	var mp: Dictionary = st.add_map("Prova misure", board)
	st.update_map(mp.id, {"cell": 40.0, "ox": 0.0, "oy": 0.0})
	var ghost: Dictionary = st.add_monster({"name": "Spettro", "revealed": false})
	st.place_token(mp.id, ghost.id, 1, 1)
	st.place_token(mp.id, a.id, 4, 1)
	st.set_map_active(mp.id)
	app.tab_map.cur_id = mp.id
	app.tab_map.refresh()
	await _collect(ws, msgs, 20)
	msgs.clear()
	app.tab_map.view.tool = "cone"
	app.tab_map.view.measure = {"k": "cone", "x0": 1.5, "y0": 1.5, "x1": 5.5, "y1": 1.5}
	app.tab_map._share()
	_check("master reads who is caught", str(app.tab_map.measure_lbl.text).contains("6 m: prende " + str(a.name)), app.tab_map.measure_lbl.text)
	await _collect(ws, msgs, 20)
	_check("area from a hidden monster stays private", msgs.filter(func(m): return m.get("t") == "measure").is_empty())
	app.tab_map.view.measure = {"k": "circle", "x0": 4.5, "y0": 1.5, "x1": 6.5, "y1": 1.5}
	app.tab_map._share()
	await _collect(ws, msgs, 20)
	_check("spectator sees the master's area", msgs.any(func(m): return m.get("t") == "measure" and str(m.m.get("k", "")) == "circle"))
	msgs.clear()
	ws.send_text(JSON.stringify({"t": "measure", "m": {"k": "line", "x0": 0, "y0": 0, "x1": 3, "y1": 3}}))
	await _collect(ws, msgs, 20)
	_check("spectator can't draw", app.net.measures.size() == 1)
	st.delete_map(mp.id)
	ws.close()
	# death-save row: no roll buttons once dead
	st.change_hp(a.id, -10)
	st.set_death(a.id, 0, 3)
	var row: Control = app.tab_players._death_row(a)
	var texts: Array = []
	for c in row.find_children("*", "Button", true, false):
		texts.append(c.text)
	_check("dead: only Azzera", texts == ["Azzera"], texts)
	print("master new test: ", "OK" if ok else "FAIL")
	row.free()
	sb.free()
	app.queue_free()
	for i in 3:
		await process_frame
	quit(0 if ok else 1)


func _collect(ws: WebSocketPeer, into: Array, frames: int) -> void:
	for i in frames:
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if m is Dictionary:
				into.append(m)
		await process_frame
