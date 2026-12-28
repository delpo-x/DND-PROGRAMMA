class_name NetServer
extends Node
## Local network server on the master device.
## HTTP (port P) serves the player and shared-screen pages from res://web/.
## WebSocket (port P+1) carries real-time messages.
## The same on HTTPS (P+2) and secure WebSocket (P+3), with a self-signed
## certificate made once on this PC: browsers allow the microphone (the Parla
## button) only on secure pages. Every client only gets
## the view allowed by the visibility rules (GameState.player_view / screen_view).

signal clients_changed
signal player_message(text: String)
signal marked(who: String, at: Vector2, tint: int)  # a phone points at a place on the map
signal measured(id: int, who: String, m: Dictionary)  # a phone draws a ruler or an area ({} = gone)
## A player ran an action from the turn panel of their phone.
signal player_action(char_id: String, title: String, lines: Array)
## Dnd The Game only (state.ai_master): a player talks to the AI master, or
## ends their turn in combat.
signal player_said(char_id: String, text: String)
signal player_secret(char_id: String, text: String)  # Dnd The Game: only the master hears it
signal player_end_turn(char_id: String)
signal player_death_save(char_id: String, v: int)  # Dnd The Game: v = real d20, 0 = the app rolls
signal player_joined(char_id: String)  # a character made or imported from a phone
signal player_pass(char_id: String)  # Dnd The Game: a phone has nothing to add to the group turn
signal player_read(char_id: String, on: bool)  # Dnd The Game: Pausa / Riprendi lettura

const WEB_DIR := "res://web/"
const MAX_UPLOAD := 40 * 1024 * 1024
const ROUTES := {
	"/": ["index.html", "text/html; charset=utf-8"],
	"/index.html": ["index.html", "text/html; charset=utf-8"],
	"/giocatore": ["player.html", "text/html; charset=utf-8"],
	"/schermo": ["screen.html", "text/html; charset=utf-8"],
	"/spettatore": ["screen.html", "text/html; charset=utf-8"],
	"/common.js": ["common.js", "application/javascript; charset=utf-8"],
	"/dice3d.js": ["dice3d.js", "application/javascript; charset=utf-8"],
	"/mapview.js": ["mapview.js", "application/javascript; charset=utf-8"],
	"/levelup.js": ["levelup.js", "application/javascript; charset=utf-8"],
	"/style.css": ["style.css", "text/css; charset=utf-8"],
	"/sfx/tok1.wav": ["sfx/tok1.wav", "audio/wav"],
	"/sfx/tok2.wav": ["sfx/tok2.wav", "audio/wav"],
	"/sfx/tok3.wav": ["sfx/tok3.wav", "audio/wav"],
	"/sfx/crit.wav": ["sfx/crit.wav", "audio/wav"],
	"/sfx/fumble.wav": ["sfx/fumble.wav", "audio/wav"],
	"/sfx/turn.wav": ["sfx/turn.wav", "audio/wav"],
}

var state: GameState
var _img_path := RegEx.create_from_string("^/img/(m/|p/)?[a-z0-9_]+[.](jpg|png)$")
var _portrait_path := RegEx.create_from_string("^/img/r/([a-z0-9_]+)[.]jpg$")
var _voice_path := RegEx.create_from_string("^/voce/(v[0-9]+_[0-9]+[.]wav)$")
var _sheet_path := RegEx.create_from_string("^/foglio/([0-9a-f]{24})[.]jpg$")
var _map_path := RegEx.create_from_string("^/mappa/(map_[0-9_]+)[.]jpg$")
var http := TCPServer.new()
var ws_server := TCPServer.new()
var https := TCPServer.new()
var wss_server := TCPServer.new()
var tls_ok := false
var _tls: TLSOptions = null
const TLS_DIR := "user://tls"
var http_port := 0
var bind_addr := "*"
var running := false
var http_conns: Array = []
var clients: Dictionary = {}  # peer id -> {ws, token, role, char_id, t, open}
var next_peer := 1
var file_cache: Dictionary = {}
var broadcast_pending := false
var measures := {}  # peer (0 = master) -> {who, m}: rulers and areas on the map in play
var _measures_map := ""


func setup(s: GameState) -> void:
	state = s
	state.changed.connect(func(): broadcast_pending = true)
	state.roll_added.connect(_on_roll_added)
	state.fx.connect(_on_fx)
	state.request_added.connect(_on_request_added)
	state.react_told.connect(_on_react_told)
	state.turn_clock.connect(_on_turn_clock)


func start(addr := "*") -> bool:
	stop()
	bind_addr = addr
	for p in [8080, 8090, 8180, 8280, 8380]:
		if http.listen(p, addr) == OK:
			if ws_server.listen(p + 1, addr) == OK:
				http_port = p
				running = true
				_start_tls(p, addr)
				return true
			http.stop()
	return false


func stop() -> void:
	for id in clients.keys():
		clients[id].ws.close()
	clients.clear()
	http.stop()
	ws_server.stop()
	https.stop()
	wss_server.stop()
	tls_ok = false
	running = false


func ws_port() -> int:
	return http_port + 1


## Secure copies of the two servers. The key and certificate are kept, so a
## phone accepts the warning once and not at every start.
func _start_tls(p: int, addr: String) -> void:
	tls_ok = false
	if _tls == null:
		var crypto := Crypto.new()
		var key := CryptoKey.new()
		var cert := X509Certificate.new()
		DirAccess.make_dir_recursive_absolute(TLS_DIR)
		var have := FileAccess.file_exists(TLS_DIR + "/tavolo.key") and FileAccess.file_exists(TLS_DIR + "/tavolo.crt")
		if not have or key.load(TLS_DIR + "/tavolo.key") != OK or cert.load(TLS_DIR + "/tavolo.crt") != OK:
			key = crypto.generate_rsa(2048)
			cert = crypto.generate_self_signed_certificate(key, "CN=Dnd Tavolo,O=Dnd The Game,C=IT", "20250101000000", "20450101000000")
			key.save(TLS_DIR + "/tavolo.key")
			cert.save(TLS_DIR + "/tavolo.crt")
		_tls = TLSOptions.server(key, cert)
	if https.listen(p + 2, addr) != OK:
		return
	if wss_server.listen(p + 3, addr) != OK:
		https.stop()
		return
	tls_ok = true


func secure_url() -> String:
	return base_url().replace("http://", "https://").replace(":%d" % http_port, ":%d" % (http_port + 2)) if tls_ok else ""


static func local_ips() -> Array:
	var good: Array = []
	for ip in IP.get_local_addresses():
		if ip.contains(":"):
			continue
		if ip.begins_with("192.168.") or ip.begins_with("10.") or _is_172(ip):
			good.append(ip)
	good.sort_custom(func(a, b): return int(a.begins_with("192.168.")) > int(b.begins_with("192.168.")))
	return good


static func _is_172(ip: String) -> bool:
	if not ip.begins_with("172."):
		return false
	var parts := ip.split(".")
	return parts.size() > 1 and int(parts[1]) >= 16 and int(parts[1]) <= 31


func base_url() -> String:
	var ips := local_ips()
	var host: String = ips[0] if ips.size() > 0 else "127.0.0.1"
	if bind_addr != "*":
		host = bind_addr
	return "http://%s:%d" % [host, http_port]


## Connected phones and screens shown to the master. Spectators are left out:
## they only watch the public view and the master has nothing to manage.
func client_list() -> Array:
	var out: Array = []
	for id in clients:
		var c: Dictionary = clients[id]
		if not c.open or c.role == "spectator":
			continue
		out.append({"peer": id, "role": c.role, "char_id": c.char_id})
	return out


func _process(delta: float) -> void:
	if not running:
		return
	_poll_http(delta)
	_poll_ws(delta)
	if broadcast_pending:
		broadcast_pending = false
		broadcast_state()


# ------------------------------------------------------------------- HTTP
func _poll_http(delta: float) -> void:
	while http.is_connection_available():
		var tcp := http.take_connection()
		if tcp:
			http_conns.append({"tcp": tcp, "buf": PackedByteArray(), "t": 0.0, "done": false})
	while tls_ok and https.is_connection_available():
		var raw := https.take_connection()
		if raw:
			var tls := StreamPeerTLS.new()
			if tls.accept_stream(raw, _tls) == OK:
				http_conns.append({"tcp": tls, "buf": PackedByteArray(), "t": 0.0, "done": false})
	for c in http_conns.duplicate():
		var tcp: StreamPeer = c.tcp
		var ok := false
		var wait := false
		if tcp is StreamPeerTLS:
			tcp.poll()
			var ts: int = tcp.get_status()
			ok = ts == StreamPeerTLS.STATUS_CONNECTED
			wait = ts == StreamPeerTLS.STATUS_HANDSHAKING
		else:
			tcp.poll()
			ok = tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED
		c.t += delta
		if wait and c.t <= 10.0:
			continue
		if not ok or c.t > (1.5 if c.done else 10.0):
			if tcp is StreamPeerTLS:
				tcp.disconnect_from_stream()
			else:
				tcp.disconnect_from_host()
			http_conns.erase(c)
			continue
		if c.done:
			continue
		var n := tcp.get_available_bytes()
		if n > 0:
			var r := tcp.get_partial_data(n)
			if r[0] == OK:
				c.buf.append_array(r[1])
		if c.has("need"):
			# POST upload: wait for the whole body (keep alive while data arrives)
			if n > 0:
				c.t = 0.0
			if c.buf.size() >= int(c.need):
				c.done = true
				_respond_post(tcp, str(c.head), c.buf.slice(int(c.hlen), int(c.need)))
			continue
		var hend := _header_end(c.buf)
		if hend < 0:
			if c.buf.size() > 16384:
				c.done = true
			continue
		var head: String = c.buf.slice(0, hend).get_string_from_utf8()
		if head.begins_with("POST "):
			var m := RegEx.create_from_string("(?im)^content-length:\\s*(\\d+)").search(head)
			var ln := int(m.get_string(1)) if m else 0
			if ln <= 0 or ln > MAX_UPLOAD:
				c.done = true
				_send(tcp, "413 Payload Too Large", "application/json", JSON.stringify({"ok": false, "error": "File troppo grande o vuoto"}).to_utf8_buffer())
				continue
			c.head = head
			c.hlen = hend + 4
			c.need = hend + 4 + ln
			if c.buf.size() >= int(c.need):
				c.done = true
				_respond_post(tcp, head, c.buf.slice(int(c.hlen), int(c.need)))
			continue
		c.done = true
		_respond(tcp, head + "\r\n\r\n")


static func _header_end(b: PackedByteArray) -> int:
	var i := b.find(13)
	while i >= 0 and i + 3 < b.size():
		if b[i + 1] == 10 and b[i + 2] == 13 and b[i + 3] == 10:
			return i
		i = b.find(13, i + 1)
	return -1


func _send(tcp: StreamPeer, code: String, ctype: String, body: PackedByteArray) -> void:
	var header := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [code, ctype, body.size()]
	var out := header.to_utf8_buffer()
	out.append_array(body)
	tcp.put_data(out)


static func _query(path: String) -> Dictionary:
	var out := {}
	var q := path.find("?")
	if q < 0:
		return out
	for kv in path.substr(q + 1).split("&", false):
		var p := kv.split("=")
		out[p[0].uri_decode()] = (p[1].replace("+", " ").uri_decode() if p.size() > 1 else "")
	return out


## POST /importa-scheda?token=..&player=..  body = PDF bytes.
func _respond_post(tcp: StreamPeer, head: String, body: PackedByteArray) -> void:
	var first := head.split("\r\n")[0].split(" ")
	var path := first[1] if first.size() > 1 else "/"
	var q := _query(path)
	var res := {"ok": false, "error": "Richiesta non valida"}
	if path.begins_with("/importa-scheda"):
		res = import_sheet_for(str(q.get("token", "")), body, str(q.get("player", "")).left(40))
	elif path.begins_with("/ritratto"):
		res = portrait_for(str(q.get("token", "")), body)
	_send(tcp, "200 OK" if res.ok else "400 Bad Request", "application/json; charset=utf-8", JSON.stringify(res).to_utf8_buffer())


## Creates the character from a PDF sheet and gives it to the phone that sent it.
func import_sheet_for(token: String, bytes: PackedByteArray, player: String) -> Dictionary:
	var peer := -1
	for id in clients:
		if token.length() >= 8 and clients[id].token == token and clients[id].role == "player":
			peer = id
	if peer < 0:
		return {"ok": false, "error": "Telefono non collegato al tavolo: ricarica la pagina"}
	var doc := PdfText.extract(bytes)
	var count := 0
	for pg in doc.pages:
		count += pg.chunks.size()
	if count == 0:
		return {"ok": false, "error": str(doc.error) if str(doc.error) != "" else "Nel PDF non c'è testo leggibile (forse è una scansione)"}
	var res := SheetImport.parse(doc)
	var ch := state.import_character(res.char, player)
	GameState.hero_save(ch)
	var c: Dictionary = clients[peer]
	for tk in state.char_claimed_by(ch.id):
		state.data.claims.erase(tk)
	state.data.claims[c.token] = ch.id
	c.char_id = ch.id
	player_message.emit("Scheda PDF importata: %s" % ch.name)
	if state.sheet_locked:
		state.fresh_pcs[str(ch.id)] = true
	player_joined.emit(str(ch.id))
	send(peer, {"t": "welcome", "token": c.token, "char_id": ch.id, "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
	_update_online()
	state.touch()
	return {"ok": true, "name": ch.name, "found": res.found}


## Picture sent by a phone (already made small by the page) for its own character.
func portrait_for(token: String, bytes: PackedByteArray) -> Dictionary:
	var cid := ""
	for id in clients:
		if token.length() >= 8 and clients[id].token == token and clients[id].role == "player":
			cid = str(clients[id].char_id)
	if cid == "":
		return {"ok": false, "error": "Telefono non collegato a un personaggio: ricarica la pagina"}
	if bytes.size() > 8 * 1024 * 1024:
		return {"ok": false, "error": "Immagine troppo grande"}
	var img := Image.new()
	if img.load_jpg_from_buffer(bytes) != OK and img.load_png_from_buffer(bytes) != OK and img.load_webp_from_buffer(bytes) != OK:
		return {"ok": false, "error": "Immagine non leggibile: usa una foto JPG o PNG"}
	if not state.set_portrait(cid, img):
		return {"ok": false, "error": "Ritratto non salvato"}
	player_message.emit("%s ha cambiato ritratto" % state.find_entity(cid).get("name", "?"))
	return {"ok": true}


func _respond(tcp: StreamPeer, head: String) -> void:
	var first := head.split("\r\n")[0]
	var parts := first.split(" ")
	var path := "/"
	if parts.size() >= 2:
		path = parts[1]
	var q := path.find("?")
	if q >= 0:
		path = path.substr(0, q)
	var body := PackedByteArray()
	var ctype := "text/plain; charset=utf-8"
	var code := "200 OK"
	var extra := ""
	if ROUTES.has(path):
		var r: Array = ROUTES[path]
		body = _file(r[0])
		ctype = r[1]
		if body.is_empty():
			code = "500 Internal Server Error"
			body = "File mancante".to_utf8_buffer()
	elif path.begins_with("/csv/") and path.substr(5) == str(state.data.get("csv_token", "-")) + ".csv":
		body = PackedByteArray([0xEF, 0xBB, 0xBF])
		body.append_array(state.log_csv().to_utf8_buffer())
		ctype = "text/csv; charset=utf-8"
		extra = "Content-Disposition: attachment; filename=\"registro_tiri.csv\"\r\n"
	elif _portrait_path.search(path):
		# portrait saved by the app (user://ritratti): only those of this campaign
		var want := _portrait_path.search(path).get_string(1)
		for ch in state.characters():
			if str(ch.get("portrait", "")) == want:
				body = FileAccess.get_file_as_bytes(GameState.portrait_path(want))
		ctype = "image/jpeg"
		if body.is_empty():
			code = "404 Not Found"
			body = "Immagine mancante".to_utf8_buffer()
	elif _img_path.search(path):
		body = _file(path.substr(1))
		ctype = "image/png" if path.ends_with(".png") else "image/jpeg"
		if body.is_empty():
			code = "404 Not Found"
			body = "Immagine mancante".to_utf8_buffer()
	elif _map_path.search(path):
		# battle map picture (user://mappe), only the one the players are shown
		var mp := state.find_map(str(state.data.get("map_active", "")))
		var want := _map_path.search(path).get_string(1)
		if not mp.is_empty() and str(mp.file) == want:
			body = FileAccess.get_file_as_bytes(GameState.map_path(want))
		ctype = "image/jpeg"
		if body.is_empty():
			code = "404 Not Found"
			body = "Mappa non disponibile".to_utf8_buffer()
	elif _sheet_path.search(path):
		# picture of a sheet (user://fogli), only while it is shown to somebody
		var want := _sheet_path.search(path).get_string(1)
		if Papers.served(state, want):
			body = FileAccess.get_file_as_bytes(Papers.path(want))
		ctype = "image/jpeg"
		if body.is_empty():
			code = "404 Not Found"
			body = "Foglio non disponibile".to_utf8_buffer()
	elif _voice_path.search(path):
		# a sentence of the narrator's Piper voice (Voice.WEB_DIR)
		body = FileAccess.get_file_as_bytes("user://voce_web/" + _voice_path.search(path).get_string(1))
		ctype = "audio/wav"
		if body.is_empty():
			code = "404 Not Found"
			body = "Audio non disponibile".to_utf8_buffer()
	elif path == "/favicon.ico":
		body = _file("img/icona.png")
		ctype = "image/png"
	else:
		code = "404 Not Found"
		body = "Pagina non trovata".to_utf8_buffer()
	var header := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\n%sConnection: close\r\n\r\n" % [code, ctype, body.size(), extra]
	var out := header.to_utf8_buffer()
	out.append_array(body)
	tcp.put_data(out)


func _file(fname: String) -> PackedByteArray:
	if file_cache.has(fname):
		return file_cache[fname]
	var b := FileAccess.get_file_as_bytes(WEB_DIR + fname)
	if not b.is_empty():
		file_cache[fname] = b
	return b


# -------------------------------------------------------------- WebSocket
func _poll_ws(delta: float) -> void:
	while ws_server.is_connection_available():
		var tcp := ws_server.take_connection()
		if tcp == null:
			continue
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1 << 20
		ws.outbound_buffer_size = 1 << 21
		ws.max_queued_packets = 4096
		if ws.accept_stream(tcp) != OK:
			continue
		clients[next_peer] = {"ws": ws, "token": "", "role": "", "char_id": "", "t": 0.0, "open": false}
		next_peer += 1
	while tls_ok and wss_server.is_connection_available():
		var raw := wss_server.take_connection()
		if raw == null:
			continue
		var tls := StreamPeerTLS.new()
		if tls.accept_stream(raw, _tls) != OK:
			continue
		var ws2 := WebSocketPeer.new()
		ws2.inbound_buffer_size = 1 << 20
		ws2.outbound_buffer_size = 1 << 21
		ws2.max_queued_packets = 4096
		if ws2.accept_stream(tls) != OK:
			continue
		clients[next_peer] = {"ws": ws2, "token": "", "role": "", "char_id": "", "t": 0.0, "open": false}
		next_peer += 1
	var changed := false
	for id in clients.keys():
		var c: Dictionary = clients[id]
		var ws: WebSocketPeer = c.ws
		ws.poll()
		c.t += delta
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			c.open = true
			while ws.get_available_packet_count() > 0:
				var pkt := ws.get_packet().get_string_from_utf8()
				var msg = JSON.parse_string(pkt)
				if msg is Dictionary:
					if _on_message(id, msg):
						changed = true
		elif st == WebSocketPeer.STATE_CLOSED or (st == WebSocketPeer.STATE_CONNECTING and c.t > 15.0):
			clients.erase(id)
			share_measure(id, "", {})
			changed = true
	if changed:
		_update_online()


func _update_online() -> void:
	var on := {}
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.char_id != "":
			on[c.char_id] = true
	if on != state.online_chars:
		state.online_chars = on
		broadcast_pending = true
	clients_changed.emit()


func send(id: int, obj: Dictionary) -> void:
	if not clients.has(id):
		return
	var ws: WebSocketPeer = clients[id].ws
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))


func view_for(id: int) -> Dictionary:
	var c: Dictionary = clients[id]
	if c.role == "screen" or c.role == "spectator":
		return state.screen_view()
	return state.player_view(c.char_id)


func broadcast_state() -> void:
	# another map: the old rulers mean nothing on it
	if str(state.data.get("map_active", "")) != _measures_map:
		_measures_map = str(state.data.get("map_active", ""))
		for peer in measures.keys():
			share_measure(peer, "", {})
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "":
			if c.role == "player" and c.char_id != "" and state.find_entity(c.char_id).is_empty():
				c.char_id = ""
				send(id, {"t": "welcome", "token": c.token, "char_id": "", "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
			send(id, {"t": "state", "s": view_for(id)})
	_send_ink()


## The free drawing on the map in play, to whoever does not have it yet. Apart
## from the state, which goes out far more often than the drawing changes.
func _send_ink() -> void:
	var l := MapInk.for_players(state)
	var sig := [str(state.data.get("map_active", "")), l.hash()]
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "" and c.get("ink", []) != sig:
			c["ink"] = sig
			send(id, {"t": "ink", "map": sig[0], "l": l})


## Points at a place of the map in play on every phone and screen. peer 0 is
## the master, who also brings the phones to look there.
func share_mark(peer: int, who: String, at: Vector2, tint: int) -> void:
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "":
			send(id, {"t": "mark", "who": who, "x": at.x, "y": at.y, "c": tint, "go": peer == 0})
	if peer != 0:
		marked.emit(who, at, tint)


## Tells phones and screens a narrator sentence is ready at /voce/<file>.
func broadcast_voice(file_name: String) -> void:
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "":
			send(id, {"t": "voice", "f": file_name})


## Shows a ruler or an area to every other phone and screen; {} takes it away.
## peer 0 is the master.
func share_measure(peer: int, who: String, m: Dictionary) -> void:
	if m.is_empty() and not measures.has(peer):
		return
	if m.is_empty():
		measures.erase(peer)
	else:
		measures[peer] = {"who": who, "m": m}
	for id in clients:
		var c: Dictionary = clients[id]
		if id != peer and c.open and c.role != "":
			send(id, {"t": "measure", "id": peer, "who": who, "m": m if _may_see(c, m) else {}})
	if peer != 0:
		measured.emit(peer, who, m)


## A ruler starting from a creature this player does not see would give it away.
func _may_see(c: Dictionary, m: Dictionary) -> bool:
	var mp := state.find_map(str(state.data.get("map_active", "")))
	if m.is_empty() or not MapLight.on(mp):
		return true
	var t := state.token_at(mp, floori(float(m.x0)), floori(float(m.y0)))
	return t.is_empty() or MapLight.spots(state, c.char_id if c.role == "player" else "", str(t.ref))


func _on_roll_added(entry: Dictionary) -> void:
	if bool(entry.secret):
		return
	var pub := state.public_entry(entry)
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "":
			send(id, {"t": "roll", "e": pub})


## An action to animate, without what the players cannot see.
func _on_turn_clock(ref: String, what: String) -> void:
	if what != "end":
		return
	for id in clients:
		if clients[id].open and clients[id].role == "player" and clients[id].char_id == ref:
			send(id, {"t": "toast", "text": "Tempo scaduto: il turno passa" if state.turn_auto() else "Tempo scaduto: chiudi il tuo turno"})


## How a reaction went, on the phone of whoever used it.
func _on_react_told(ref: String, title: String, lines: Array) -> void:
	for id in clients:
		if clients[id].open and clients[id].role == "player" and clients[id].char_id == ref:
			send(id, {"t": "act_result", "title": title, "lines": lines})


func _on_fx(ev: Dictionary) -> void:
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role != "":
			var pub := Actions.public_fx(state, ev, c.char_id if c.role == "player" else "")
			if not pub.is_empty():
				send(id, {"t": "fx", "e": pub})


func _on_request_added(req: Dictionary) -> void:
	for id in clients:
		var c: Dictionary = clients[id]
		if c.open and c.role == "player" and req.chars.has(c.char_id):
			send(id, {"t": "request", "r": {"id": req.id, "type": req.type, "param": req.param,
				"label": state.request_label(req), "reason": req.reason}})


## Returns true when the online list may have changed.
func _on_message(id: int, msg: Dictionary) -> bool:
	var c: Dictionary = clients[id]
	var t := str(msg.get("t", ""))
	match t:
		"hello":
			var token := str(msg.get("token", "")).left(64)
			if token.length() < 8:
				token = "%08x%08x%08x" % [state.rng.randi(), state.rng.randi(), state.rng.randi()]
			c.token = token
			# "spectator" = a phone that only watches: same public view as the
			# shared screen, and every action message is refused (role != player)
			var r := str(msg.get("role", ""))
			c.role = r if r in ["screen", "spectator"] else "player"
			if c.role == "player":
				var cid := str(state.data.claims.get(token, ""))
				if cid != "" and state.find_entity(cid).is_empty():
					cid = ""
					state.data.claims.erase(token)
				c.char_id = cid
				send(id, {"t": "welcome", "token": token, "char_id": cid, "chars": state.char_choices(token), "heroes": state.hero_choices(),
					"campaign": state.data.get("name", "")})
			else:
				send(id, {"t": "welcome", "token": token, "char_id": "", "chars": []})
			send(id, {"t": "state", "s": view_for(id)})
			_send_ink()
			for peer in measures:
				if _may_see(c, measures[peer].m):
					send(id, {"t": "measure", "id": peer, "who": measures[peer].who, "m": measures[peer].m})
			return true
		"claim":
			if c.role != "player":
				return false
			var cid := str(msg.get("char_id", ""))
			var ch := state.find_entity(cid)
			if ch.is_empty() or not state.is_pc(cid):
				send(id, {"t": "error", "text": "Personaggio non trovato"})
				return false
			for other in clients:
				if other != id and clients[other].char_id == cid and clients[other].open:
					send(id, {"t": "error", "text": "%s è già in uso su un altro dispositivo" % ch.name})
					return false
			for tk in state.char_claimed_by(cid):
				state.data.claims.erase(tk)
			state.data.claims[c.token] = cid
			c.char_id = cid
			player_message.emit("%s si è collegato" % ch.name)
			send(id, {"t": "welcome", "token": c.token, "char_id": cid, "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
			state.touch()
			return true
		"create_char":
			if c.role != "player":
				return false
			# a saved hero with this name brings its whole sheet
			var ch := state.add_hero(str(msg.get("name", "")), str(msg.get("player", "")))
			if ch.is_empty():
				ch = state.add_character(str(msg.get("name", "")), str(msg.get("player", "")))
				if state.sheet_locked:  # during the game: same level as the group, sheet open
					ch.level = state.party_level()
					ch.prof = Rules.prof_for(int(ch.level))
					state.fresh_pcs[str(ch.id)] = true
			for tk in state.char_claimed_by(ch.id):
				state.data.claims.erase(tk)
			state.data.claims[c.token] = ch.id
			c.char_id = ch.id
			player_message.emit("Nuovo personaggio: %s" % ch.name)
			player_joined.emit(str(ch.id))
			send(id, {"t": "welcome", "token": c.token, "char_id": ch.id, "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
			state.touch()
			return true
		"release":
			if c.char_id != "":
				state.data.claims.erase(c.token)
				c.char_id = ""
				send(id, {"t": "welcome", "token": c.token, "char_id": "", "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
				state.touch()
				return true
		"update_char":
			if c.role == "player" and c.char_id != "" and msg.get("char") is Dictionary:
				var ch: Dictionary = msg.char
				if state.sheet_locked and not state.fresh_pcs.has(c.char_id):  # game under way: stats stay as they are
					ch = {"notes": ch.notes} if ch.has("notes") else {}
				if not ch.is_empty():
					state.update_character(c.char_id, ch)
		"roll":
			if c.role == "player" and c.char_id != "":
				state.player_roll(c.char_id, msg)
		"hp":
			# -/+ buttons of the phone: same rules as the master's damage and healing
			if c.role == "player" and c.char_id != "" and (not state.sheet_locked or state.fresh_pcs.has(c.char_id)):
				state.change_hp(c.char_id, clampi(int(msg.get("d", 0)), -999, 999))
		"slot":
			if c.role == "player" and c.char_id != "":
				state.use_slot(c.char_id, int(msg.get("lvl", 0)), clampi(int(msg.get("d", 0)), -1, 1))
		"res":
			if c.role == "player" and c.char_id != "":
				var txt := state.use_resource(c.char_id, str(msg.get("k", "")), clampi(int(msg.get("d", 0)), -5, 5))
				if txt != "" and int(msg.get("d", 0)) > 0:
					player_message.emit(txt)
		"cast":
			if c.role == "player" and c.char_id != "":
				if state.ai_master and state.fallen(state.find_entity(c.char_id)) != "":
					send(id, {"t": "toast", "text": "Sei a terra: non puoi lanciare incantesimi"})
					return false
				var res := state.cast_spell(c.char_id, int(msg.get("i", -1)))
				if res == "":
					send(id, {"t": "toast", "text": "Nessuno slot libero per questo incantesimo"})
				else:
					send(id, {"t": "toast", "text": res})
					player_message.emit(res)
		"lvl", "lvl_do":  # guided level up, only while the master allows it
			if c.role != "player" or c.char_id == "":
				return false
			var ch := state.find_entity(c.char_id)
			if ch.is_empty() or int(ch.get("lvl_ready", 0)) <= int(ch.get("level", 1)):
				send(id, {"t": "toast", "text": "Il master non ha ancora dato il via al passaggio di livello"})
				return false
			var picks: Dictionary = msg.picks if msg.get("picks") is Dictionary else {}
			if msg.t == "lvl":
				send(id, {"t": "lvl", "plan": LevelUp.plan(ch, str(msg.get("cls", "")), picks)})
				return false
			var up := state.level_up(c.char_id, str(msg.get("cls", "")), picks)
			send(id, {"t": "lvl_done", "ok": up.ok, "error": str(up.error), "lines": up.get("lines", []), "gained": up.get("gained", [])})
			if up.ok:
				player_message.emit("%s sale al %d° livello" % [ch.name, int(ch.level)])
		"death_save":
			if c.role == "player" and c.char_id != "":
				if state.ai_master:  # the game rolls it, on the character's turn
					player_death_save.emit(c.char_id, int(msg.get("v", 0)))
					return false
				# "v" = value of a real d20 typed in on the phone; otherwise the app rolls
				var typed := int(msg.get("v", 0))
				var real := typed >= 1 and typed <= 20
				var r := typed if real else state.rng.randi_range(1, 20)
				var res := state.death_save(c.char_id, r)
				if res != "":
					var how := " (dado vero)" if real else ""
					send(id, {"t": "toast", "text": "TS contro la morte: %d%s. %s" % [r, how, res]})
					player_message.emit("%s - TS contro la morte: %d%s. %s" % [state.find_entity(c.char_id).get("name", "?"), r, how, res])
		"move":
			# a player moves their own piece on the map in play
			if c.role == "player" and c.char_id != "":
				var err := state.player_move(c.char_id, int(msg.get("x", -1)), int(msg.get("y", -1)))
				if err != "":
					send(id, {"t": "toast", "text": err})
					send(id, {"t": "state", "s": view_for(id)})
		"light":
			# the player lights or puts out what the character carries
			if c.role == "player" and c.char_id != "" and state.set_light(c.char_id, str(msg.get("k", ""))):
				player_message.emit("%s: %s" % [state.find_entity(c.char_id).get("name", "?"), MapLight.carried(state.find_entity(c.char_id))[1]])
		"measure":
			# ruler or spell area drawn on the phone: everybody sees it
			var mp := state.find_map(str(state.data.get("map_active", "")))
			if c.role == "player" and c.char_id != "" and not mp.is_empty():
				share_measure(id, str(state.find_entity(c.char_id).get("name", "?")), MapMeasure.clean(msg.get("m"), GameState.map_size(mp)))
		"mark":
			# a place pointed at on the phone, at most two a second
			var mp := state.find_map(str(state.data.get("map_active", "")))
			var now := Time.get_ticks_msec()
			if c.role == "player" and c.char_id != "" and not mp.is_empty() and now - int(c.get("marked", -9999)) >= 500:
				var p := MapInk.clean([msg.get("x"), msg.get("y")], GameState.map_size(mp))
				if not p.is_empty():
					c["marked"] = now
					share_mark(id, str(state.find_entity(c.char_id).get("name", "?")), Vector2(p[0], p[1]), MapInk.tint(state, c.char_id))
		"ink":
			# free drawing: a stroke, or the own ones taken away
			var map_id := str(state.data.get("map_active", ""))
			if c.role == "player" and c.char_id != "" and map_id != "":
				match str(msg.get("k", "")):
					"undo":
						MapInk.undo(state, map_id, c.char_id)
					"clear":
						MapInk.clear(state, map_id, c.char_id)
					"add":
						if not MapInk.add(state, map_id, c.char_id, int(msg.get("c", 0)), msg.get("p")):
							c.erase("ink")  # the stroke already on that phone has to go
							_send_ink()
							send(id, {"t": "toast", "text": "Troppi disegni sulla mappa: cancellane qualcuno"})
		"door":
			if c.role == "player" and c.char_id != "":
				var q := Vector2i(int(msg.get("x", -1)), int(msg.get("y", -1)))
				var err := MapDoor.player_use(state, c.char_id, q)
				if err != "":
					send(id, {"t": "toast", "text": err})
				else:
					var open := MapDoor.at(state.find_map(str(state.data.map_active)), q) == "open"
					player_message.emit("%s %s una porta" % [state.find_entity(c.char_id).get("name", "?"), "apre" if open else "chiude"])
		"act":
			# turn panel of the phone: action, targets, roll with every effect
			if c.role == "player" and c.char_id != "":
				# the area they drew on the map tells where the spell starts
				msg["shape"] = measures.get(id, {}).get("m", {})
				if msg.get("aim", null) is Dictionary:
					msg["aim"] = MapMeasure.clean(msg.aim, GameState.map_size(state.find_map(str(state.data.get("map_active", "")))))
				var res := Actions.phone_act(state, c.char_id, msg)
				if not res.ok:
					send(id, {"t": "toast", "text": str(res.error)})
					send(id, {"t": "state", "s": view_for(id)})
				else:
					var title := "Round %d - %s: %s" % [int(state.ini().round), state.find_entity(c.char_id).get("name", "?"), str(msg.get("name", ""))]
					send(id, {"t": "act_result", "title": title, "lines": Actions.public_lines(state, res.lines)})
					player_action.emit(c.char_id, title, res.lines)
		"react":
			# the answer to a reaction asked on the phone ("" = no)
			var q := state.react_ask
			if c.role == "player" and c.char_id != "" and not q.is_empty() and str(q.ref) == c.char_id and int(msg.get("id", 0)) == int(q.id):
				Reactions.answer(state, str(msg.get("k", "")))
		"maneuver":
			# Scatto, Disimpegno, Rialzati from the phone's turn panel
			if c.role == "player" and c.char_id != "":
				var r := state.maneuver(c.char_id, str(msg.get("k", "")))
				if not bool(r.ok):
					send(id, {"t": "toast", "text": str(r.error)})
				else:
					send(id, {"t": "toast", "text": str(r.line)})
					player_action.emit(c.char_id, "Round %d - %s" % [int(state.ini().round), state.find_entity(c.char_id).get("name", "?")], [str(r.line)])
				send(id, {"t": "state", "s": view_for(id)})
		"end_conc":
			if c.role == "player" and c.char_id != "":
				var me := state.find_entity(c.char_id)
				if str(me.get("concentration", "")) != "":
					player_message.emit("%s smette di concentrarsi su %s" % [me.name, me.concentration])
					me.concentration = ""
					state.touch()
		"msg":
			# private message to the master
			if c.role == "player" and c.char_id != "" and not state.ai_master:
				Papers.write(state, c.char_id, str(msg.get("text", "")), false)
		"msg_seen":
			if c.role == "player" and c.char_id != "":
				Papers.read(state, c.char_id, false)
		"sheet_seen":
			if c.role == "player" and c.char_id != "":
				Papers.seen(state, c.char_id, str(msg.get("id", "")))
		"say":
			if c.role == "player" and c.char_id != "" and state.ai_master:
				var txt := str(msg.get("text", "")).strip_edges().left(400)
				if txt != "" and bool(msg.get("secret", false)):
					player_secret.emit(c.char_id, txt)
				elif txt != "":
					player_said.emit(c.char_id, txt)
		"pass":
			if c.role == "player" and c.char_id != "" and state.ai_master:
				player_pass.emit(c.char_id)
		"read":
			if c.role == "player" and c.char_id != "" and state.ai_master:
				player_read.emit(c.char_id, bool(msg.get("on", false)))
		"end_turn":
			if c.role == "player" and c.char_id != "" and state.ai_master:
				var cur := state.current_combatant()
				if bool(state.ini().active) and not cur.is_empty() and str(cur.ref) == state.hand(c.char_id):
					player_end_turn.emit(str(cur.ref))
			elif c.role == "player" and c.char_id != "" and bool(state.ini().active) and str(state.current_combatant().get("ref", "")) == state.hand(c.char_id):
				state.next_turn()
		"aim":
			# where the area of a spell goes: the app proposes, a tap moves it
			if c.role == "player" and c.char_id != "":
				var who := state.hand(c.char_id)
				var acts := Actions.phone_actions(state, who)
				var ai := int(msg.get("i", -1))
				if ai >= 0 and ai < acts.size() and not Actions.phone_turn(state, c.char_id).is_empty():
					var at := Vector2(-1, -1)
					if msg.has("x") and msg.has("y"):
						at = Vector2(clampf(float(msg.x), 0, 500), clampf(float(msg.y), 0, 500))
					var put := AreaAim.best(state, who, acts[ai], c.char_id, at)
					send(id, {"t": "aim", "i": ai, "shape": put.get("shape", {}), "targets": put.get("targets", [])})
					share_measure(id, str(state.find_entity(who).get("name", "?")), put.get("shape", {}))
		"ping":
			send(id, {"t": "pong"})
	return false


## Master action: free a character from its device.
func release_char(char_id: String) -> void:
	for tk in state.char_claimed_by(char_id):
		state.data.claims.erase(tk)
	for id in clients:
		var c: Dictionary = clients[id]
		if c.char_id == char_id:
			c.char_id = ""
			send(id, {"t": "welcome", "token": c.token, "char_id": "", "chars": state.char_choices(c.token), "heroes": state.hero_choices()})
	_update_online()
	state.touch()
