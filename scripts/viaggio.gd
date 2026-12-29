class_name Viaggio
extends RefCounted
## "Viaggio" campaigns: a world map of squares, one event per square, counters
## (Ombra, tappe, level, Corruzione). The book data and the pictures come from
## one zip and stay in user://viaggi/<campaign id>/, never in the campaign
## save; the campaign keeps only the progress in data.viaggio.

const ROOT := "user://viaggi"

static var _cache_id := ""
static var _cache := {}


static func dir_of(camp_id: String) -> String:
	return "%s/%s" % [ROOT, camp_id]


static func active(st) -> bool:
	return st.data.get("viaggio", null) is Dictionary and not book(st).is_empty()


## The book (campagna.json) of the open campaign, read once and kept.
static func book(st) -> Dictionary:
	var id := str(st.data.get("id", ""))
	if id == _cache_id:
		return _cache
	_cache_id = id
	_cache = {}
	var p := dir_of(id) + "/campagna.json"
	if FileAccess.file_exists(p):
		var j = JSON.parse_string(FileAccess.get_file_as_string(p))
		if j is Dictionary:
			_cache = j
	return _cache


static func state(st) -> Dictionary:
	return st.data.viaggio


# ------------------------------------------------------------------ import
## Imports a "Campagna per app" zip: the campaign JSON becomes a new campaign,
## the book and the pictures are copied next to it. Returns the campaign name
## or an error starting with "!". A zip with dati/mappe.json instead of the
## campaign only renews the battle maps of the open one (progress untouched).
static func import_zip(st, bytes: PackedByteArray) -> String:
	var tmp := "user://_import_viaggio.zip"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "!Impossibile scrivere il file temporaneo"
	f.store_buffer(bytes)
	f.close()
	var z := ZIPReader.new()
	if z.open(tmp) != OK:
		DirAccess.remove_absolute(tmp)
		return "!Lo zip non si apre"
	var files := z.get_files()
	var camp_file := ""
	var book_file := ""
	var start_file := ""
	var world_file := ""
	var maps_file := ""
	for p in files:
		if p.ends_with(".dndtavolo.json"):
			camp_file = p
		elif p.ends_with("dati/campagna.json"):
			book_file = p
		elif p.ends_with("dati/stato-iniziale.json"):
			start_file = p
		elif p.ends_with("mappe/mappa-master.jpg"):
			world_file = p
		elif p.ends_with("dati/mappe.json"):
			maps_file = p
	if camp_file == "" and maps_file != "":
		var res := _import_maps(st, z, maps_file)
		z.close()
		DirAccess.remove_absolute(tmp)
		return res
	if camp_file == "" or book_file == "":
		z.close()
		DirAccess.remove_absolute(tmp)
		return "!Nello zip mancano la campagna o dati/campagna.json"
	var name: String = st.import_json(z.read_file(camp_file).get_string_from_utf8())
	if name == "":
		z.close()
		DirAccess.remove_absolute(tmp)
		return "!La campagna nello zip non è valida"
	var d := dir_of(str(st.data.id))
	DirAccess.make_dir_recursive_absolute(d + "/mappe")
	_save(d + "/campagna.json", z.read_file(book_file))
	if world_file != "":
		_save(d + "/mondo.jpg", z.read_file(world_file))
	var maps := _copy_maps(z, d)
	var start := {}
	if start_file != "":
		var j = JSON.parse_string(z.read_file(start_file).get_string_from_utf8())
		if j is Dictionary:
			start = j
	z.close()
	DirAccess.remove_absolute(tmp)
	_cache_id = ""
	var b := book(st)
	var v := {"casella": str(start.get("casella", b.get("casella_iniziale", ""))), "percorso": start.get("percorso", []),
		"tappe": float(start.get("tappe", 0)), "livello": int(start.get("livello", 1)), "ombra": int(start.get("ombra", 0)),
		"corruzione": 0, "giocati": {}, "aperto": ""}
	if v.percorso.is_empty() and v.casella != "":
		v.percorso = [v.casella]
	st.data.viaggio = v
	st.touch()
	st.save_now()
	return "%s (%d mappe)" % [name, maps]


static func _copy_maps(z: ZIPReader, d: String) -> int:
	var maps := 0
	for p in z.get_files():
		var ext := p.get_extension().to_lower()
		if p.contains("mappe/giocatori/") and ext in ["png", "jpg"]:
			# one picture per map: a renewed one may come in the other format
			var other: String = d + "/mappe/%s.%s" % [p.get_file().get_basename(), "jpg" if ext == "png" else "png"]
			if FileAccess.file_exists(other):
				DirAccess.remove_absolute(other)
			_save(d + "/mappe/%s.%s" % [p.get_file().get_basename(), ext], z.read_file(p))
			maps += 1
	return maps


## Battle maps only: pictures, places and terrain replace the ones of the open
## campaign when the codes belong to it.
static func _import_maps(st, z: ZIPReader, maps_file: String) -> String:
	if not active(st):
		return "!Questo zip aggiorna solo le mappe: apri prima la campagna a caselle"
	var j = JSON.parse_string(z.read_file(maps_file).get_string_from_utf8())
	var fights = j.get("combattimenti", []) if j is Dictionary else []
	var b := book(st)
	if not (fights is Array) or fights.is_empty() or not fights.any(func(c): return b.get("eventi", {}).has(str(c.get("codice", "")))):
		return "!Le mappe nello zip sono di un'altra campagna"
	var d := dir_of(str(st.data.id))
	DirAccess.make_dir_recursive_absolute(d + "/mappe")
	b["combattimenti"] = fights
	_save(d + "/campagna.json", JSON.stringify(b).to_utf8_buffer())
	var n := _copy_maps(z, d)
	st.touch()
	return "%s: %d mappe aggiornate" % [str(st.data.name), n]


static func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(bytes)
		f.close()


# ------------------------------------------------------------------ rules
static func tier(st) -> Dictionary:
	var lv := int(state(st).livello)
	var sc: Array = book(st).get("regole", {}).get("scaglioni", [])
	for t in sc:
		if lv >= int(t.livelli[0]) and lv <= int(t.livelli[t.livelli.size() - 1]):
			return t
	return sc[sc.size() - 1] if sc.size() > 0 else {"nome": "I", "bonus_cd": 0}


## Level the tappe reach (tappe_per_livello: {"2": 1, "3": 2, ...}).
static func level_for(st, tappe: float) -> int:
	var lv := 1
	var t: Dictionary = book(st).get("regole", {}).get("tappe_per_livello", {})
	for k in t:
		if tappe >= float(t[k]):
			lv = maxi(lv, int(k))
	return lv


## Tappe still missing for the next level, -1 at the top.
static func tappe_to_next(st) -> float:
	var t: Dictionary = book(st).get("regole", {}).get("tappe_per_livello", {})
	var nxt := str(int(state(st).livello) + 1)
	return maxf(0.0, float(t[nxt]) - float(state(st).tappe)) if t.has(nxt) else -1.0


## Tappe as read aloud: "3", "2½" (a short event is worth half).
static func tappe_txt(n: float) -> String:
	var whole := int(n)
	if n - whole < 0.25:
		return str(whole)
	return "½" if whole == 0 else "%d½" % whole


static func dc(st, base: int) -> int:
	return base + int(tier(st).get("bonus_cd", 0))


static func neighbours(st, cell: String) -> Array:
	var c = book(st).get("caselle", {}).get(cell, {})
	return c.get("vicine", []) if c is Dictionary else []


static func event_at(st, cell: String) -> Dictionary:
	var c = book(st).get("caselle", {}).get(cell, {})
	if not (c is Dictionary):
		return {}
	return book(st).get("eventi", {}).get(str(c.get("evento", c.get("codice", ""))), {})


## Square of a map point in the world picture, "" outside the grid.
static func cell_at(st, px: Vector2) -> String:
	var g: Dictionary = book(st).get("griglia", {})
	var side := float(g.get("lato_casella", 150))
	var col := int(floor((px.x - float(g.get("margine", 50))) / side)) + 1
	var row := int(floor((px.y - float(g.get("margine", 50))) / side)) + int(g.get("righe", [2])[0])
	var key := "%d·%d" % [row, col]
	return key if book(st).get("caselle", {}).has(key) else ""


static func cell_rect(st, cell: String) -> Rect2:
	var g: Dictionary = book(st).get("griglia", {})
	var side := float(g.get("lato_casella", 150))
	var p := cell.split("·")
	if p.size() != 2:
		return Rect2()
	var x := float(g.get("margine", 50)) + (int(p[1]) - 1) * side
	var y := float(g.get("margine", 50)) + (int(p[0]) - int(g.get("righe", [2])[0])) * side
	return Rect2(x, y, side, side)


# ------------------------------------------------------------------ actions
static func open_cell(st, cell: String) -> void:
	state(st).aperto = cell
	st.touch()


## The party moves to the square: it becomes the current one.
static func move_to(st, cell: String) -> void:
	var v := state(st)
	v.casella = cell
	if v.percorso.is_empty() or v.percorso[v.percorso.size() - 1] != cell:
		v.percorso.append(cell)
	st.touch()


## Closes the event of the square: adds its tappe once, and marks every
## square with the same event (it is played once). Returns the level the
## tappe now reach (higher than the current one means the party may level up).
static func close_event(st, cell: String) -> int:
	var v := state(st)
	var ev := event_at(st, cell)
	if not v.giocati.has(cell):
		v.giocati[cell] = true
		var cells: Dictionary = book(st).get("caselle", {})
		for c in cells:
			if not ev.is_empty() and event_at(st, str(c)) == ev:
				v.giocati[c] = true
		v.tappe = float(v.tappe) + float(ev.get("tappe", 0))
		st.chronicle_add("missione", "Evento concluso: %s" % str(ev.get("titolo", cell)))
	st.touch()
	return level_for(st, float(v.tappe))


static func set_counter(st, key: String, val: float) -> void:
	var v := state(st)
	match key:
		"ombra":
			var o: Dictionary = book(st).get("regole", {}).get("ombra", {})
			val = clampi(int(val), int(o.get("min", 0)), int(o.get("max", 12)))
		_:
			val = maxf(0.0, val)
	v[key] = val if key == "tappe" else int(val)
	st.touch()


## Counters a campaign adds to the usual ones: regole.contatori, each with
## "chiave" and "nome"; regole[chiave].soglie works as for ombra. The names of
## the journey's own fields are refused.
static func extra_counters(st) -> Array:
	var out: Array = []
	for c in book(st).get("regole", {}).get("contatori", []):
		if c is Dictionary and str(c.get("nome", "")) != "" and not str(c.get("chiave", "")) in ["", "casella",
				"percorso", "tappe", "livello", "ombra", "corruzione", "giocati", "aperto"]:
			out.append(c)
	return out


## Effects reached on a counter with thresholds (ombra, corruzione, the campaign's own).
static func effects(st, key: String) -> Array:
	var out: Array = []
	for s in book(st).get("regole", {}).get(key, {}).get("soglie", []):
		if int(state(st).get(key, 0)) >= int(s.da):
			out.append(str(s.effetto))
	return out


## Sends a check of the event to every character's phone, DC raised by the tier.
static func send_check(st, p: Dictionary) -> String:
	var ids: Array = []
	for c in st.characters():
		ids.append(c.id)
	if ids.is_empty():
		return "Nessun personaggio nella campagna"
	var kind := str(p.get("kind", "skill"))
	var d := dc(st, int(p.get("cd", 10)))
	st.make_request(ids, kind, str(p.get("param", "")), d, "")
	return "Richiesta inviata: %s CD %d" % [Rules.check_label(kind, str(p.get("param", ""))), d]


## Text for the shared screen ("" hides it).
static func read_to_screen(st, title: String, text: String) -> void:
	st.data.viaggio_lettura = {"title": title, "text": text} if text != "" else {}
	st.touch()


# ------------------------------------------------------------------ fight
## "1 Capitano hobgoblin, 14 Goblin" -> [[1, "Capitano hobgoblin"], [14, "Goblin"]].
## "Troll e 2 Ogre" are two groups; text after ":" and "(...)" are notes;
## "Nazgûl o Khamûl" takes the first; "Solo presenza..." is no fight at all.
static func parse_threat(s: String) -> Array:
	var out: Array = []
	if s.strip_edges().begins_with("Solo "):
		return out
	s = s.split(":")[0]
	var paren := RegEx.new()
	paren.compile("\\([^)]*\\)")
	s = paren.sub(s, "", true)
	var sep := RegEx.new()
	sep.compile(",| e (?=\\d)")
	var re := RegEx.new()
	re.compile("^\\s*(\\d+)\\s+(.+?)\\s*$")
	for part in sep.sub(s, ",", true).split(","):
		part = part.split(" o ")[0].strip_edges()
		if part == "":
			continue
		var r := re.search(part)
		if r:
			out.append([int(r.get_string(1)), r.get_string(2)])
		else:
			out.append([1, part])
	return out


## Italian word stems, so plurals meet singulars: Lupi/Lupo, Capibanda/Capobanda.
static func _stems(n: String) -> Array:
	var out: Array = []
	for w in n.to_lower().replace("'", " ").split(" ", false):
		if w.begins_with("capi") and not w.begins_with("capit"):
			w = "capo" + w.substr(4)
		if w.length() > 3 and "aeiou".contains(w.right(1)):
			w = w.left(w.length() - 1)
			if w.ends_with("ch") or w.ends_with("gh"):
				w = w.left(w.length() - 1)
		out.append(w)
	return out


## Campaign monster that best matches a name from the book: every word of the
## name must be in the monster's ("Capitani Uruk" -> "Capitano Uruk"); a word
## of the threat table (context, "Goblin") breaks ties ("Capitani" ->
## "Capitano hobgoblin"). {} when none fits.
static func template_for(st, name: String, context := "") -> Dictionary:
	var q := _stems(name)
	var ctx := _stems(context)
	var best := {}
	var best_score := -1
	for m in st.monsters():
		if bool(m.get("viaggio_copia", false)):
			continue
		var ms := _stems(str(m.name))
		var all := not q.is_empty()
		for w in q:
			if not ms.has(w):
				all = false
		if not all:
			continue
		var score := 100 - (ms.size() - q.size())
		for w in ctx:
			for x in ms:
				if x.contains(w) and not q.has(w):
					score += 10
		if score > best_score:
			best_score = score
			best = m
	return best


## Lines of the threat table for the tier: [{label, groups: [[n, name]]}].
static func threats(st, ev: Dictionary, fight := {}) -> Array:
	var out: Array = []
	var tn := str(tier(st).get("nome", "I"))
	for key in fight.get("minacce", ev.get("minacce", [])):
		var t = book(st).get("minacce", {}).get(str(key), {})
		if t is Dictionary:
			var line := str(t.get("per_scaglione", {}).get(tn, ""))
			out.append({"name": str(t.get("nome", key)), "line": line, "groups": parse_threat(line)})
	return out


## Battle maps of the event, one per moment of the scene.
static func fights(st, ev: Dictionary) -> Array:
	return book(st).get("combattimenti", []).filter(func(c): return str(c.get("codice", "")) == str(ev.get("codice", "")))


## Terrain that comes with the picture: {"muri", "ripari", "alti", "vuoti",
## "difficili", "luci"}, lists of "x,y" squares (see MapSight for what each one
## does), "porte", "porte_chiave" and "porte_segrete" (MapDoor), and "luce":
## "penombra" or "buio".
static func apply_terrain(mp: Dictionary, t: Dictionary) -> void:
	var n := GameState.map_size(mp)
	var on := func(l) -> Array:
		return l.filter(func(k):
			var p := str(k).split(",")
			return p.size() == 2 and int(p[0]) >= 0 and int(p[1]) >= 0 and int(p[0]) < n.x and int(p[1]) < n.y) if l is Array else []
	mp["walls"] = on.call(t.get("muri", []))
	mp["doors"] = {}
	for d in [["porte", "shut"], ["porte_chiave", "lock"], ["porte_segrete", "secret"]]:
		for k in on.call(t.get(d[0], [])):
			mp.doors[k] = d[1]
			if not mp.walls.has(k):
				mp.walls.append(k)
	mp["low"] = on.call(t.get("ripari", []))
	mp["tall"] = on.call(t.get("alti", []))
	mp["difficult"] = on.call(t.get("difficili", []))
	mp["blocked"] = mp.walls + mp.low + mp.tall + on.call(t.get("vuoti", []))
	mp["ambient"] = {"penombra": "dim", "buio": "dark"}.get(str(t.get("luce", "")), "")
	mp["lights"] = on.call(t.get("luci", [])).map(func(k): return {"x": int(str(k).split(",")[0]), "y": int(str(k).split(",")[1]), "b": 4, "d": 4})


## Copies the monsters of the threats, opens the battle map (the first of the
## event, or the given one) with its walls and cover, and places enemies and
## characters. Returns a short report for the master.
static func prepare_fight(st, ev: Dictionary, fight := {}) -> String:
	if fight.is_empty():
		var all := fights(st, ev)
		fight = all[0] if not all.is_empty() else {}
	var made: Array = []
	var missing: Array = []
	var used: Array = []
	for t in threats(st, ev, fight):
		for g in t.groups:
			var tpl := template_for(st, str(g[1]), str(t.name))
			if tpl.is_empty():
				missing.append("%d %s" % [g[0], g[1]])
				continue
			used.append("%d %s" % [g[0], tpl.name])
			for i in int(g[0]):
				var m: Dictionary = st.add_monster(tpl)
				m.name = "%s %d" % [str(tpl.name).left(34), i + 1] if int(g[0]) > 1 else str(tpl.name)
				m.viaggio_copia = true
				made.append(m)
	var map_note := ""
	if not fight.is_empty():
		var p := dir_of(str(st.data.id)) + "/mappe/%s.png" % str(fight.id)
		if not FileAccess.file_exists(p):
			p = p.get_basename() + ".jpg"
		var img := Image.load_from_file(p) if FileAccess.file_exists(p) else null
		if img:
			var mp: Dictionary = st.add_map("%s: %s" % [str(fight.id), str(fight.get("sottotitolo", ev.get("titolo", "")))], img)
			if not mp.is_empty():
				var cols := int(fight.get("colonne", 24))
				st.update_map(mp.id, {"cell": float(mp.w) / cols, "ox": 0.0, "oy": 0.0, "grid": true})
				apply_terrain(mp, fight.get("terreno", {}))
				# the title of a scene can give it away: phones read the place
				mp["public_name"] = str(ev.get("luogo", "Mappa"))
				mp["signs"] = fight.get("segni", []).map(func(s): return {"x": float(s.x), "y": float(s.y), "t": str(s.testo)})
				st.set_map_active(mp.id)
				var spots: Array = fight.get("nemici", [])
				var placed := 0
				for i in mini(made.size(), spots.size()):
					var free: Vector2i = st.free_square(mp.id, int(spots[i].x), int(spots[i].y), made[i].id)
					if free.x >= 0 and st.place_token(mp.id, made[i].id, free.x, free.y):
						placed += 1
				if made.size() > placed:
					map_note += ", %d in riserva per le ondate" % (made.size() - placed)
				var area: Array = fight.get("partenza", [])
				if area.is_empty():
					area = [{"x": cols / 2 - 2, "y": int(fight.get("righe", 30)) - 4, "larghezza": 4, "altezza": 3}]
				var chars: Array = st.characters()
				for i in chars.size():
					# several start areas: the group is split among them
					var a: Dictionary = area[i % area.size()]
					var j := i / area.size()
					var w := maxi(1, int(a.get("larghezza", 1)))
					var at := Vector2i(int(a.x) + j % w, int(a.y) + j / w)
					var free: Vector2i = st.free_square(mp.id, at.x, at.y, chars[i].id)
					if free.x >= 0:
						st.place_token(mp.id, chars[i].id, free.x, free.y)
				map_note = ", mappa %s aperta" % str(fight.id) + map_note
	var rep := "Pronti: %s%s" % [", ".join(used) if not used.is_empty() else "nessun nemico", map_note]
	if not missing.is_empty():
		rep += ". Da aggiungere a mano: " + ", ".join(missing)
	return rep
