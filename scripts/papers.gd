class_name Papers
## What the master puts in the players' hands: sheets (a picture, a text or
## both) shown to everybody or to some characters, and private messages with a
## single player. In the campaign:
##   handouts  [{id, title, text, file, w, h, to, screen, seen, at}]
##             to: character ids, "*" = everybody; screen: also on the shared
##             screen; seen: who has closed it; at: order in which they were shown
##   whispers  {character id: {l: [{m, x, t}], master, player}}
##             m: written by the master; master, player: still to be read
## Undo leaves both alone (GameState.undo).

const DIR := "user://fogli"
const MAX_SIDE := 2048
const MAX_TITLE := 80
const MAX_TEXT := 6000
const MAX_MESSAGE := 600
const KEPT := 200     # messages kept for each player
const SENT := 60      # messages sent to the phone

static var _file_re := RegEx.create_from_string("^[0-9a-f]{24}$")


static func path(file: String) -> String:
	return "%s/%s.jpg" % [DIR, file]


static func find(st, id: String) -> Dictionary:
	for h in st.data.get("handouts", []):
		if str(h.id) == id:
			return h
	return {}


# -------------------------------------------------------------------- sheets
static func add(st, title: String, text: String, img: Image = null) -> Dictionary:
	var h := {"id": st.new_id("f"), "title": "", "text": "", "file": "", "w": 0, "h": 0, "to": [], "screen": false, "seen": [], "at": 0}
	if not _fill(st, h, title, text, img):
		return {}
	st.data.handouts.append(h)
	st.touch_quiet()
	return h


## Without `img` the picture stays as it is; `drop` takes it away.
static func edit(st, id: String, title: String, text: String, img: Image = null, drop := false) -> bool:
	var h := find(st, id)
	if h.is_empty():
		return false
	var old := str(h.file)
	if drop and img == null:
		h.file = ""
	if not _fill(st, h, title, text, img):
		h.file = old
		return false
	if old != str(h.file):
		_drop_file(st, old)
	st.touch_quiet()
	return true


static func _fill(st, h: Dictionary, title: String, text: String, img: Image) -> bool:
	title = title.strip_edges().left(MAX_TITLE)
	text = text.strip_edges().left(MAX_TEXT)
	if img == null and str(h.file) == "" and text == "":
		return false
	if img != null:
		var file := _save(img, h)
		if file == "":
			return false
		h.file = file
	h.text = text
	h.title = title if title != "" else ("Immagine" if text == "" else text.get_slice("\n", 0).left(40))
	return true


## The name of the file cannot be guessed: whoever was not shown the picture
## has no way to ask for it.
static func _save(img: Image, h: Dictionary) -> String:
	if img.is_empty():
		return ""
	var im: Image = img.duplicate()
	if im.is_compressed() and im.decompress() != OK:
		return ""
	var big := maxi(im.get_width(), im.get_height())
	if big > MAX_SIDE:
		var f := float(MAX_SIDE) / big
		im.resize(maxi(1, int(im.get_width() * f)), maxi(1, int(im.get_height() * f)), Image.INTERPOLATE_LANCZOS)
	if im.detect_alpha() != Image.ALPHA_NONE:
		# see-through parts become paper, not black
		im.convert(Image.FORMAT_RGBA8)
		var paper := Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8)
		paper.fill(Color("efe3c8"))
		paper.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i.ZERO)
		im = paper
	im.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := Crypto.new().generate_random_bytes(12).hex_encode()
	if im.save_jpg(path(file), 0.88) != OK:
		return ""
	h.w = im.get_width()
	h.h = im.get_height()
	return file


## Shows a sheet to those characters (["*"] = everybody, and it opens again for
## who has already closed it; [] = nobody any more).
static func show_to(st, id: String, to: Array) -> void:
	var h := find(st, id)
	if h.is_empty():
		return
	h.seen = h.seen.filter(func(c): return to.has(c) and shown_to(h, c))
	h.to = to.duplicate()
	if not to.is_empty():
		h.at = _next(st)
	st.touch_quiet()


## One sheet at a time on the shared screen.
static func on_screen(st, id: String, on: bool) -> void:
	for h in st.data.get("handouts", []):
		h.screen = on and str(h.id) == id
	st.touch_quiet()


static func _next(st) -> int:
	return 1 + int(st.data.get("handouts", []).reduce(func(a, h): return maxi(a, int(h.at)), 0))


static func remove(st, id: String) -> void:
	var h := find(st, id)
	if h.is_empty():
		return
	st.data.handouts = st.data.handouts.filter(func(x): return x != h)
	_drop_file(st, str(h.file))
	st.touch_quiet()


## Deletes the picture unless a copy of this campaign still uses it.
static func _drop_file(st, file: String) -> void:
	if _file_re.search(file) == null:
		return
	for c in st.list_campaigns():
		if c.id != st.data.id and FileAccess.get_file_as_string(st.campaign_path(c.id)).contains(file):
			return
	DirAccess.remove_absolute(path(file))


static func shown_to(h: Dictionary, char_id: String) -> bool:
	return h.to.has("*") or h.to.has(char_id)


## A picture leaves the PC only while somebody is being shown it.
static func served(st, file: String) -> bool:
	return _file_re.search(file) != null and st.data.get("handouts", []).any(func(h): return str(h.file) == file and (not h.to.is_empty() or bool(h.screen)))


static func _view(h: Dictionary) -> Dictionary:
	var pic: bool = str(h.file) != "" and FileAccess.file_exists(path(str(h.file)))
	return {"id": h.id, "title": h.title, "text": h.text, "url": "/foglio/%s.jpg" % h.file if pic else "", "w": int(h.w), "h": int(h.h)}


## Sheets of a character, the last one shown first.
static func for_player(st, char_id: String) -> Array:
	var mine: Array = st.data.get("handouts", []).filter(func(h): return shown_to(h, char_id))
	mine.sort_custom(func(a, b): return int(a.at) > int(b.at))
	return mine.map(func(h):
		var v := _view(h)
		v["new"] = not h.seen.has(char_id)
		return v)


static func for_screen(st) -> Dictionary:
	for h in st.data.get("handouts", []):
		if bool(h.screen):
			return _view(h)
	return {}


static func seen(st, char_id: String, id: String) -> void:
	var h := find(st, id)
	if not h.is_empty() and shown_to(h, char_id) and not h.seen.has(char_id):
		h.seen.append(char_id)
		st.touch_quiet()


# ------------------------------------------------------------------ messages
static func thread(st, char_id: String) -> Dictionary:
	return st.data.get("whispers", {}).get(char_id, {"l": [], "master": 0, "player": 0})


static func write(st, char_id: String, text: String, master: bool) -> bool:
	text = text.strip_edges().left(MAX_MESSAGE)
	if text == "" or not st.is_pc(char_id):
		return false
	if not st.data.whispers.has(char_id):
		st.data.whispers[char_id] = thread(st, char_id)
	var w: Dictionary = st.data.whispers[char_id]
	w.l.append({"m": master, "x": text, "t": st.time_str().left(5)})
	if w.l.size() > KEPT:
		w.l = w.l.slice(-KEPT)
	# whoever answers has read what came before
	var other := "player" if master else "master"
	w[other] = int(w[other]) + 1
	w["master" if master else "player"] = 0
	st.touch_quiet()
	st.whispered.emit(char_id, master)
	return true


static func read(st, char_id: String, master: bool) -> void:
	var k := "master" if master else "player"
	if int(thread(st, char_id)[k]) > 0:
		st.data.whispers[char_id][k] = 0
		st.touch_quiet()


static func for_phone(st, char_id: String) -> Dictionary:
	var w := thread(st, char_id)
	return {"new": int(w.player), "list": w.l.slice(-SENT).map(func(e): return {"me": not bool(e.m), "x": e.x, "t": e.t})}


## Messages the master has not read yet, of the characters still in the campaign.
static func unread(st) -> int:
	return st.characters().reduce(func(a, c): return a + int(thread(st, str(c.id)).master), 0)
