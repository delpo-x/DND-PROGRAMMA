class_name GameState
extends RefCounted
## All session data lives here, on the master device. Browsers only receive
## the filtered views built by player_view() / screen_view().

signal changed
signal roll_added(entry: Dictionary)
signal request_added(req: Dictionary)
signal notice(text: String)  # short message for the master (shown as a toast)
signal map_event(title: String, lines: Array)  # attacks of opportunity, effects that end with a turn
signal turn_clock(ref: String, what: String)  # the turn timer: "warn" (few seconds left) or "end"
signal react_told(ref: String, title: String, lines: Array)  # the outcome, for the player who reacted
signal react_changed  # a reaction is asked or decided (Reactions, react_ask)
signal whispered(char_id: String, master: bool)  # a private message (Papers), written by the master or by the player
signal fx(ev: Dictionary)  # an action to animate on the maps (Actions._fx_event)

const SAVE_DIR := "user://campagne"
const SETTINGS := "user://impostazioni.json"
const LOG_LIMIT := 100000  # rolls kept per campaign (nothing is lost in practice)
const BACKUP_DIR := "user://campagne/backup"
const BACKUP_KEEP := 40
const BACKUP_EVERY := 600.0  # seconds between automatic snapshots
const VIEW_LOG := 40
const MAP_DIR := "user://mappe"
const PORTRAIT_DIR := "user://ritratti"
## Heroes kept across campaigns: every imported or saved character sheet is
## copied here, so a group's sheets are imported only once.
const HEROES := "user://eroi.json"
## Fields that belong to one table, not to the hero.
const HERO_SKIP := ["id", "portrait", "player", "space", "lvl_ready"]
const PORTRAIT_SIDE := 384
const MAP_MAX_SIDE := 3072  # bigger pictures are scaled down (phones)

var data: Dictionary = {}
var persist := true
const CLOCK_WARN := 10.0  # seconds left when the turn timer warns
var clock_left := 0.0  # turn timer, see turn_tick
var clock_paused := false
var clock_hold := false  # the table is busy (the narrator is speaking...)
var _clock_key := "?"  # "round:combatant" being timed; "?" = campaign just opened
const REACT_SECONDS := 20.0  # time to answer when the computer is the master
var react_queue: Array = []  # see Reactions
var react_ask: Dictionary = {}
var react_busy := false
var react_serial := 0
var online_chars: Dictionary = {}  # char_id -> true (filled by the network server)
var rng := RandomNumberGenerator.new()
var save_pending := false
## Undo: copies of `data` before each change. Changes less than UNDO_GAP ms
## apart are one step (an action with all its rolls, a drag on the map).
const UNDO_MAX := 30
const UNDO_GAP := 700
var _undo: Array = []
var _shadow := {}          # data as it was after the last finished change
var _shadow_stale := false
var _last_touch := -100000
var _restoring := false
var _last_backup := 0.0
# Dnd The Game (AI master): the phones show the master's last lines and a
# box to talk to it. Not saved with the campaign.
var ai_master := false
var ai_feed: Array = []  # [{who, text}]
var ai_secrets: Dictionary = {}  # char id -> [{q, a}]: each player sees only their own
var ai_busy := false
var sheet_locked := false  # Dnd The Game, game under way: the phones change only the notes
var ai_death := ""  # Dnd The Game: character whose death save the table is waiting for
var fresh_pcs := {}  # Dnd The Game: characters made during the game, sheet open until they act
var ai_gather := {}  # Dnd The Game, group turn: {by, done: [names], wait: [{id, name}]}
var ai_lobby: Array = []  # Dnd The Game: before the start, [{id, name, ready}] of the players on a phone
var ai_reading := ""  # Dnd The Game: "on" while the chapter text is read aloud, "paused" when there is more to read


func _init() -> void:
	rng.randomize()


# ------------------------------------------------------------------ helpers
func now_str() -> String:
	return Time.get_datetime_string_from_system(false, true)


func time_str() -> String:
	var t := Time.get_time_dict_from_system()
	return "%02d:%02d:%02d" % [t.hour, t.minute, t.second]


func new_id(prefix: String) -> String:
	var n := int(data.get("next_id", 1))
	data["next_id"] = n + 1
	return "%s%d" % [prefix, n]


## The side a creature fights on: "pc" for the characters, their summoned
## creatures and the allies the master marks; whoever is dominated fights for
## the one who holds the spell.
func side(ref: String) -> String:
	for m in ini().get("marks", []):
		if m.has("ctrl") and str(m.on) == ref and str(m.by) != ref:
			return "pc" if is_pc(str(m.by)) or bool(find_entity(str(m.by)).get("ally", false)) else "foe"
	return "pc" if is_pc(ref) or bool(find_entity(ref).get("ally", false)) else "foe"


func friends(a: String, b: String) -> bool:
	return side(a) == side(b)


## Whose piece a player is playing now: a creature they summoned, during its
## turn, otherwise their own character.
func hand(char_id: String) -> String:
	var cur := str(current_combatant().get("ref", ""))
	return cur if cur != char_id and char_id != "" and bool(ini().active) and holder(cur) == char_id else char_id


## Who plays a creature that is not a character: who summoned or dominates it.
func holder(ref: String) -> String:
	for m in ini().get("marks", []):
		if m.has("ctrl") and str(m.on) == ref and is_pc(str(m.by)):
			return str(m.by)
	return str(find_entity(ref).get("owner", ""))


var look := {}  # what the characters see on the map in play (MapLight)
var busy := 0  # a rule is being resolved: areas and summons are swept later


func touch() -> void:
	Marks.sweep(self)
	Zones.sweep(self)
	Summons.sweep(self)
	MapLight.look(self)
	_undo_track()
	save_pending = true
	changed.emit()


## A change that "Annulla" does not take back (sheets and private messages).
func touch_quiet() -> void:
	save_pending = true
	changed.emit()


func _undo_track() -> void:
	if _restoring:
		return
	var now := Time.get_ticks_msec()
	if now - _last_touch >= UNDO_GAP and not _shadow_stale and not _shadow.is_empty() \
			and str(_shadow.get("id", "")) == str(data.get("id", "")):
		_undo.append(_shadow)
		if _undo.size() > UNDO_MAX:
			_undo.pop_front()
		_shadow = {}
	_last_touch = now
	_shadow_stale = true


## Called every frame by the apps: once the changes stop, a copy of the data
## is kept as the point to go back to. force: at once (tests).
func undo_tick(force := false) -> void:
	if _shadow_stale and (force or Time.get_ticks_msec() - _last_touch >= UNDO_GAP):
		_shadow = data.duplicate(true)
		_shadow_stale = false


## A new campaign was opened: nothing to undo.
func undo_reset() -> void:
	_undo.clear()
	_shadow = data.duplicate(true)
	_shadow_stale = false
	_last_touch = Time.get_ticks_msec()


func can_undo() -> bool:
	return not _undo.is_empty()


## Goes back to before the last change (damage, healing, an action with its
## rolls, a condition, a rest...). The phones keep their characters; sheets and
## private messages have already been read, so they stay too, and drawings
## have their own way back.
func undo() -> bool:
	if _undo.is_empty():
		return false
	Reactions.clear(self)
	var now := data
	data = _undo.pop_back()
	for k in ["claims", "handouts", "whispers", "ink"]:
		data[k] = now.get(k, data.get(k))
	data["next_id"] = maxi(int(data.next_id), int(now.next_id))
	_shadow = data.duplicate(true)
	_shadow_stale = false
	_restoring = true
	touch()
	_restoring = false
	_last_touch = -100000
	notice.emit("Ultima modifica annullata")
	return true


# ---------------------------------------------------------------- campaigns
func empty_campaign(cname: String) -> Dictionary:
	var now := now_str()
	return {
		"version": 1,
		"id": "camp_%d_%d" % [int(Time.get_unix_time_from_system()), rng.randi() % 100000],
		"name": cname, "created": now, "updated": now, "next_id": 1,
		"characters": [], "monsters": [], "quests": [], "log": [], "requests": [],
		"claims": {}, "csv_token": "%08x%08x" % [rng.randi(), rng.randi()],
		"initiative": {"active": false, "round": 1, "current": "", "combatants": []},
		"session": 1, "sessions": [{"n": 1, "date": now, "notes": ""}], "notes": "",
		"story": {},
		# campaign chronicle: everything that happened, in order. Never trimmed.
		# {id, t (date-time), s (session), cat, text, auto, public}
		"chronicle": [],
		"xp_total": 0,
		# battle maps: {id, name, file, w, h, cell, ox, oy, grid, tokens: [{ref, x, y}]}
		# the picture is user://mappe/<file>.jpg; cell/ox/oy in picture pixels,
		# token x/y in squares. map_active = the map the players see ("" = none).
		"maps": [], "map_active": "",
		"handouts": [], "whispers": {},  # see Papers
		"ink": {},  # free drawing on the maps, see MapInk
	}


func new_campaign(cname: String) -> void:
	if not data.is_empty():
		save_now()
	data = empty_campaign(cname)
	save_now()
	touch()


func campaign_path(id: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, id]


func save_now() -> void:
	save_pending = false
	if not persist or data.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	data["updated"] = now_str()
	var path := campaign_path(str(data.id))
	# write to a temporary file first, then swap: a crash mid-write never
	# leaves a half-written campaign behind
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
		# the previous file stays as .bak until the new one is in place,
		# so there is always a complete copy on disk (see _read_campaign)
		var bak := path + ".bak"
		if FileAccess.file_exists(path):
			if FileAccess.file_exists(bak):
				DirAccess.remove_absolute(bak)
			DirAccess.rename_absolute(path, bak)
		if DirAccess.rename_absolute(tmp, path) == OK:
			DirAccess.remove_absolute(bak)
	var now := Time.get_unix_time_from_system()
	if now - _last_backup >= BACKUP_EVERY:
		backup_now("auto")
	var s := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if s:
		s.store_string(JSON.stringify({"last": data.id}))
		s.close()


# ------------------------------------------------------------------ backups
func backup_dir(id: String) -> String:
	return "%s/%s" % [BACKUP_DIR, id]


## Snapshot of the current campaign in user://campagne/backup/<id>/.
## The oldest automatic snapshots are removed beyond BACKUP_KEEP; snapshots
## taken for a reason (new session, restore, import) are kept.
func backup_now(reason := "manuale") -> void:
	if not persist or data.is_empty():
		return
	_last_backup = Time.get_unix_time_from_system()
	var dir := backup_dir(str(data.id))
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var f := FileAccess.open("%s/%s_%s.json" % [dir, stamp, reason.validate_filename()], FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
	var autos: Array = []
	for b in list_backups():
		if b.reason == "auto":
			autos.append(b)
	for i in range(BACKUP_KEEP, autos.size()):
		DirAccess.remove_absolute(autos[i].path)


## Backups of the current campaign, newest first: [{path, date, reason, size}].
func list_backups() -> Array:
	var out: Array = []
	if data.is_empty():
		return out
	var dir := backup_dir(str(data.id))
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for fn in d.get_files():
		if not fn.ends_with(".json"):
			continue
		var parts := fn.get_basename().split("_")
		var date := ("%s %s" % [parts[0], parts[1].replace("-", ":")]) if parts.size() >= 2 else fn
		var reason := "_".join(parts.slice(2)) if parts.size() > 2 else ""
		out.append({"path": "%s/%s" % [dir, fn], "date": date, "reason": reason,
			"size": FileAccess.get_file_as_bytes("%s/%s" % [dir, fn]).size()})
	out.sort_custom(func(a, b): return str(a.path) > str(b.path))
	return out


## Brings back a snapshot; the current state is saved as a backup first.
func restore_backup(path: String) -> bool:
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (j is Dictionary) or str(j.get("id", "")) != str(data.id):
		return false
	backup_now("prima-del-ripristino")
	data = _normalize(j)
	chronicle_add("salvataggio", "Campagna ripristinata dal salvataggio del %s" % path.get_file().left(19).replace("_", " "), false)
	save_now()
	touch()
	return true


## Whole campaign as JSON text (for export to a file).
func export_json() -> String:
	return JSON.stringify(data, "\t")


## Imports a campaign file as a NEW campaign (never overwrites an existing one).
func import_json(txt: String) -> String:
	var j = JSON.parse_string(txt)
	if not (j is Dictionary) or not j.has("characters"):
		return ""
	if not data.is_empty():
		save_now()
	j["id"] = "camp_%d_%d" % [int(Time.get_unix_time_from_system()), rng.randi() % 100000]
	j["claims"] = {}
	data = _normalize(j)
	chronicle_add("salvataggio", "Campagna importata da file", false)
	save_now()
	backup_now("importata")
	touch()
	return str(data.name)


# --------------------------------------------------------------- chronicle
const CHRONICLE_CATS := {
	"sessione": "Sessione", "combattimento": "Combattimento", "sconfitta": "Sconfitte e cadute",
	"personaggio": "Personaggi", "mostro": "Mostri e PNG", "missione": "Missioni", "tiro": "Tiri memorabili",
	"riposo": "Riposi", "xp": "Esperienza", "storia": "Storia", "salvataggio": "Salvataggi",
	"evento": "Evento", "png": "PNG incontrato", "luogo": "Luogo", "bottino": "Bottino", "nota": "Nota del master",
}
## Categories the master writes by hand.
const CHRONICLE_MANUAL := ["evento", "png", "luogo", "bottino", "nota"]


## Adds a line to the campaign chronicle. public = visible on the phones.
func chronicle_add(cat: String, text: String, public := true, auto := true) -> Dictionary:
	if data.is_empty():
		return {}
	var e := {"id": new_id("c"), "t": now_str(), "s": int(data.get("session", 1)), "cat": cat,
		"text": text.strip_edges().left(4000), "auto": auto, "public": public}
	data.chronicle.append(e)
	touch()
	return e


func chronicle_update(id: String, fields: Dictionary) -> void:
	for e in data.chronicle:
		if e.id == id:
			if fields.has("text"):
				e.text = str(fields.text).strip_edges().left(4000)
			if fields.has("public"):
				e.public = bool(fields.public)
			if fields.has("cat") and CHRONICLE_CATS.has(str(fields.cat)):
				e.cat = str(fields.cat)
			e["edited"] = now_str()
			touch()
			return


## Chronicle as Markdown, grouped by session (for export / printing).
func chronicle_markdown(only_public := false) -> String:
	var out := PackedStringArray()
	out.append("# Cronaca della campagna: %s" % data.name)
	out.append("")
	var dates := {}
	for ss in data.sessions:
		dates[int(ss.n)] = str(ss.date).left(10)
	var cur := -1
	for e in data.chronicle:
		if only_public and not bool(e.get("public", true)):
			continue
		if int(e.s) != cur:
			cur = int(e.s)
			out.append("")
			out.append("## Sessione %d%s" % [cur, ("  (%s)" % dates[cur]) if dates.has(cur) else ""])
			out.append("")
		var tag := str(CHRONICLE_CATS.get(e.cat, e.cat))
		out.append("- %s **%s**: %s%s" % [str(e.t).substr(11, 5), tag, str(e.text).replace("\n", "  \n  "), "" if bool(e.get("public", true)) else "  _(solo master)_"])
	return "\n".join(out) + "\n"


func _public_chronicle() -> Array:
	var out: Array = []
	for e in data.chronicle:
		if bool(e.get("public", true)):
			out.append({"t": e.t, "s": e.s, "cat": e.cat, "label": CHRONICLE_CATS.get(e.cat, e.cat), "text": e.text})
	return out.slice(maxi(0, out.size() - 300))


func list_campaigns() -> Array:
	var out: Array = []
	var d := DirAccess.open(SAVE_DIR)
	if d == null:
		return out
	for fn in d.get_files():
		if not fn.ends_with(".json"):
			continue
		var txt := FileAccess.get_file_as_string("%s/%s" % [SAVE_DIR, fn])
		var j = JSON.parse_string(txt)
		if j is Dictionary and j.has("id"):
			out.append({"id": j.id, "name": j.get("name", "?"), "updated": j.get("updated", ""),
				"session": int(j.get("session", 1)), "chars": j.get("characters", []).size()})
	out.sort_custom(func(a, b): return str(a.updated) > str(b.updated))
	return out


## Reads a campaign file; if the app stopped in the middle of a save, the
## complete new copy (.tmp) or the previous one (.bak) is used instead.
func _read_campaign(id: String):
	for p in [campaign_path(id), campaign_path(id) + ".tmp", campaign_path(id) + ".bak"]:
		if FileAccess.file_exists(p):
			var j = JSON.parse_string(FileAccess.get_file_as_string(p))
			if j is Dictionary:
				return j
	return null


func load_campaign(id: String) -> bool:
	var j = _read_campaign(id)
	if not (j is Dictionary):
		return false
	if not data.is_empty():
		save_now()
	Reactions.clear(self)
	_clock_key = "?"
	data = _normalize(j)
	save_now()
	undo_reset()
	touch()
	return true


func load_last() -> bool:
	var j = null
	if FileAccess.file_exists(SETTINGS):
		j = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	if j is Dictionary and j.has("last") and load_campaign(str(j.last)):
		return true
	var all := list_campaigns()
	if all.size() > 0:
		return load_campaign(str(all[0].id))
	return false


func delete_campaign(id: String) -> void:
	for ext in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(campaign_path(id) + ext)


func duplicate_campaign(id: String) -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(campaign_path(id)))
	if not (j is Dictionary):
		return
	var copy: Dictionary = j
	copy["id"] = "camp_%d_%d" % [int(Time.get_unix_time_from_system()), rng.randi() % 100000]
	copy["name"] = "%s (copia)" % copy.get("name", "")
	copy["claims"] = {}
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(campaign_path(copy.id), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(copy))


## JSON numbers come back as floats: turn the known integer fields back into ints.
func _normalize(j: Dictionary) -> Dictionary:
	var base := empty_campaign(str(j.get("name", "Campagna")))
	for k in base:
		if not j.has(k):
			j[k] = base[k]
	j.next_id = int(j.next_id)
	j.session = int(j.session)
	for ch in j.characters:
		var blank := Rules.blank_character("")
		for k in blank:
			if not ch.has(k):
				ch[k] = blank[k]
		for k in ["level", "hp", "hp_max", "hp_temp", "ac", "speed", "prof", "init_bonus", "darkvision"]:
			ch[k] = int(ch[k])
		for a in Rules.ABILITIES:
			ch.ab[a] = int(ch.ab.get(a, 10))
		for s in ch.skills.keys():
			ch.skills[s] = int(ch.skills[s])
		for a in ch.attacks:
			a.bonus = int(a.get("bonus", 0))
	for m in j.monsters:
		for k in ["ac", "hp", "hp_max", "init_mod"]:
			m[k] = int(m.get(k, 0))
		if not m.has("space"):
			# monsters of before the big pieces: the ones already on a map stay as they are
			var out: bool = j.maps.any(func(mp): return mp.get("tokens", []).any(func(t): return t.ref == m.id))
			m.space = 1 if out else MapPiece.guess(str(m.get("name", "")), str(m.get("notes", "")))
		m.space = int(m.space)
	for c in j.initiative.combatants:
		c.score = int(c.get("score", Rules.NO_SCORE))
		c.mod = int(c.get("mod", 0))
		c.tie = int(c.get("tie", rng.randi()))
	j.initiative.round = int(j.initiative.get("round", 1))
	for q in j.quests:
		for c in q.checks:
			c.dc = int(c.get("dc", 10))
	for e in j.log:
		e.total = int(e.get("total", 0))
		e.mod = int(e.get("mod", 0))
		e.nat = int(e.get("nat", 0))
		e.dc = int(e.get("dc", -1))
		for d in e.get("dice", []):
			d.s = int(d.s)
			d.v = int(d.v)
	for r in j.requests:
		r.dc = int(r.get("dc", -1))
	for e in j.chronicle:
		e.s = int(e.get("s", 1))
	j.xp_total = int(j.get("xp_total", 0))
	for mp in j.maps:
		for k in ["w", "h"]:
			mp[k] = int(mp.get(k, 0))
		for k in ["cell", "ox", "oy"]:
			mp[k] = float(mp.get(k, 0.0))
		mp.cell = maxf(4.0, mp.cell)
		mp.grid = bool(mp.get("grid", true))
		if not mp.has("tokens"):
			mp.tokens = []
		for t in mp.tokens:
			t.x = int(t.x)
			t.y = int(t.y)
	j.map_active = str(j.get("map_active", ""))
	for ch in j.characters:
		ch.death_ok = int(ch.get("death_ok", 0))
		ch.death_ko = int(ch.get("death_ko", 0))
		ch.xp = int(ch.get("xp", 0))
		ch.inspiration = bool(ch.get("inspiration", false))
		ch.lvl_ready = int(ch.get("lvl_ready", 0))
		if not ch.get("subs") is Dictionary:
			ch.subs = {}
		if not ch.get("feats") is Array:
			ch.feats = []
		if not ch.get("res_used") is Dictionary:
			ch.res_used = {}
		if not ch.get("res_custom") is Array:
			ch.res_custom = []
		Rules.sync_slots(ch)
	for m in j.monsters:
		m.xp = int(m.get("xp", 0))
		m.conditions = str(m.get("conditions", ""))
		m.hp_temp = int(m.get("hp_temp", 0))
		for k in ["resist", "vuln", "immune"]:
			m[k] = str(m.get(k, ""))
	return j


func new_session() -> void:
	data.session = int(data.session) + 1
	data.sessions.append({"n": data.session, "date": now_str(), "notes": ""})
	chronicle_add("sessione", "Inizia la sessione %d" % int(data.session))
	backup_now("sessione-%d" % int(data.session))
	touch()


func current_session() -> Dictionary:
	for s in data.sessions:
		if int(s.n) == int(data.session):
			return s
	return {}


# --------------------------------------------------------------- characters
func characters() -> Array:
	return data.get("characters", [])


func monsters() -> Array:
	return data.get("monsters", [])


## Encounter difficulty (2024 rules) of the given monsters (ids; monsters at
## 0 PF do not count) plus extra_xp, against the given characters, by default
## every character of the campaign. Adds "unknown": monsters without XP (made
## by hand, challenge rating unknown) and "party": number of characters.
func encounter(monster_ids: Array, pc_ids: Array = [], extra_xp := 0) -> Dictionary:
	var levels: Array = []
	for c in characters():
		if pc_ids.is_empty() or pc_ids.has(c.id):
			levels.append(int(c.get("level", 1)))
	var xp := extra_xp
	var unknown := 0
	for m in monsters():
		if not monster_ids.has(m.id) or int(m.hp) <= 0:
			continue
		if int(m.get("xp", 0)) > 0:
			xp += int(m.xp)
		else:
			unknown += 1
	var d := Rules.encounter_difficulty(levels, xp)
	d.unknown = unknown
	d.party = levels.size()
	return d


## Encounter difficulty of the fight in progress: monsters and characters in
## the initiative order (every character when none is in it yet).
func combat_encounter() -> Dictionary:
	var mons: Array = []
	var pcs: Array = []
	for c in ini().combatants:
		if c.type == "monster":
			mons.append(c.ref)
		else:
			pcs.append(c.ref)
	return encounter(mons, pcs)


func find_entity(id: String) -> Dictionary:
	for c in characters():
		if c.id == id:
			return c
	for m in monsters():
		if m.id == id:
			return m
	return {}


func is_pc(id: String) -> bool:
	return id.begins_with("c")


func add_character(cname: String, player := "") -> Dictionary:
	var ch := Rules.blank_character(cname.strip_edges().left(40) if cname.strip_edges() != "" else "Nuovo eroe")
	Rules.sync_slots(ch)
	ch.id = new_id("c")
	ch.player = player.left(40)
	data.characters.append(ch)
	chronicle_add("personaggio", "%s si unisce al gruppo" % ch.name)
	touch()
	return ch


## Creates a character from a sheet dictionary (e.g. read from a PDF).
func import_character(sheet: Dictionary, player := "") -> Dictionary:
	var ch := add_character(str(sheet.get("name", "")), player if player != "" else str(sheet.get("player", "")))
	var fields := sheet.duplicate(true)
	fields.erase("id")
	if player != "":
		fields["player"] = player
	Rules.merge_sheet(ch, fields)
	touch()
	return ch


# ---------------------------------------------------------------- heroes
static func first_name(n: String) -> String:
	return n.strip_edges().split(" ")[0].split(",")[0].to_lower()


## The saved heroes, sorted by name.
static func heroes(path := HEROES) -> Array:
	var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var out: Array = j if j is Array else []
	out = out.filter(func(h): return h is Dictionary and str(h.get("name", "")).strip_edges() != "")
	out.sort_custom(func(a, b): return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	return out


static func hero_find(n: String, path := HEROES) -> Dictionary:
	for h in heroes(path):
		if first_name(str(h.name)) == first_name(n):
			return h
	return {}


## Copies a character into the heroes file (same first name = replaced).
static func hero_save(ch: Dictionary, path := HEROES) -> void:
	if str(ch.get("name", "")).strip_edges() == "" or ch.get("type", "pc") == "monster":
		return
	var h := ch.duplicate(true)
	for k in HERO_SKIP:
		h.erase(k)
	h["saved"] = Time.get_datetime_string_from_system(false, true)
	var list := heroes(path).filter(func(x): return first_name(str(x.name)) != first_name(str(ch.name)))
	list.append(h)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list, "\t"))


## For the phones' join page: saved heroes not in this campaign yet.
func hero_choices(path := HEROES) -> Array:
	var here := {}
	for c in characters():
		here[first_name(str(c.name))] = true
	var out: Array = []
	for h in heroes(path):
		if not here.has(first_name(str(h.name))):
			out.append({"name": str(h.name), "cls": str(h.get("cls", "")), "level": int(h.get("level", 1))})
	return out


static func hero_delete(n: String, path := HEROES) -> void:
	var list := heroes(path).filter(func(x): return first_name(str(x.name)) != first_name(n))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list, "\t"))


## Adds a saved hero to this campaign; empty if one with that name is here.
func add_hero(n: String, player := "") -> Dictionary:
	var h := hero_find(n)
	if h.is_empty():
		return {}
	for c in characters():
		if first_name(str(c.name)) == first_name(n):
			return {}
	var sheet := h.duplicate(true)
	sheet.erase("saved")
	var ch := import_character(sheet, player)
	ch.hp = int(ch.get("hp_max", ch.get("hp", 1)))
	return ch


## Creates the story's ready-made characters that don't exist yet
## (same first name = already there). A hero saved with the same first
## name is used instead of the story's short sheet. Returns the names created.
func import_story_pcs() -> Array:
	var made: Array = []
	for pc in data.get("story", {}).get("pcs", []):
		var first := str(pc.name).split(" ")[0].split(",")[0].to_lower()
		var exists := false
		for c in characters():
			if str(c.name).split(" ")[0].split(",")[0].to_lower() == first:
				exists = true
		if exists:
			continue
		if not add_hero(str(pc.name)).is_empty():
			made.append(pc.name)
		else:
			var sheet: Dictionary = pc.duplicate(true)
			sheet["notes"] = "PG pronto dell'avventura \"%s\". Completa la scheda." % data.story.get("title", "")
			import_character(sheet)
			made.append(pc.name)
	return made


## Tone of the adventure for the narrator of Dnd The Game ("cupo, PNG sospettosi").
func set_tone(t: String) -> void:
	data.tone = t.strip_edges().left(StoryImport.TONE_MAX)
	touch()


const PINNED_MAX := 8      # pinned facts the narrator reads in every reply
const FACTIONS_MAX := 5    # factions that move between chapters
const FACT_CHARS := 140    # longest pinned fact or faction line


## Lines of a text box: trimmed, without list dashes, empty ones dropped.
static func text_lines(t: String, most: int, chars := FACT_CHARS) -> Array:
	var out: Array = []
	for l in t.split("\n"):
		var s := l.strip_edges().trim_prefix("-").trim_prefix("*").strip_edges()
		if s != "" and out.size() < most:
			out.append(s.left(chars))
	return out


## Pinned facts of the campaign, one per line: what must stay true even after
## the chapters are summarised (a promise, a debt, a name decided at the table).
func set_pinned(t: String) -> void:
	data.pinned = text_lines(t, PINNED_MAX)
	touch()


## Factions of the campaign, one per line ("Goblin di Sgnacco: vogliono il sale
## della carovana"). At the end of each chapter the narrator writes what each
## one did meanwhile (faction_moves).
func set_factions(t: String) -> void:
	data.factions = text_lines(t, FACTIONS_MAX)
	if data.factions.is_empty():
		data.faction_moves = []
	touch()


func set_faction_moves(moves: Array) -> void:
	data.faction_moves = moves.slice(0, FACTIONS_MAX)
	touch()


const NPC_MAX := 12   # named NPCs whose attitude the narrator keeps
## How an NPC feels about the party, from worst to best.
const ATTITUDES := ["ostile", "diffidente", "neutrale", "amichevole", "alleato"]


## Attitude word in a text ("amichevole", "Amica", "alleata"), or "".
static func attitude_of(t: String) -> String:
	var low := t.to_lower()
	for a in ATTITUDES:
		if low.contains(a.left(a.length() - 1)):
			return a
	for pair in [["amic", "amichevole"], ["nemic", "ostile"], ["sospett", "diffidente"], ["indifferent", "neutrale"]]:
		if low.contains(pair[0]):
			return pair[1]
	return ""


## NPCs of the campaign from a text box, one per line: "Marta: amichevole,
## ci deve un favore". Lines without an attitude count as neutral.
func set_npcs(t: String) -> void:
	var out: Array = []
	for l in text_lines(t, NPC_MAX):
		var colon := str(l).find(":")
		var npc_name := (str(l).left(colon) if colon > 0 else str(l)).strip_edges()
		var rest := str(l).substr(colon + 1).strip_edges() if colon > 0 else ""
		var att := attitude_of(rest.get_slice(",", 0))
		var note := rest.substr(rest.find(",") + 1).strip_edges() if rest.contains(",") else ("" if att != "" else rest)
		if npc_name != "":
			out.append({"name": npc_name.left(40), "att": att if att != "" else "neutrale", "note": note.left(FACT_CHARS)})
	data.npcs = out
	touch()


## The NPC list as the text box shows it.
func npcs_text() -> String:
	var lines: Array = []
	for n in data.get("npcs", []):
		lines.append("%s: %s%s" % [n.name, n.att, (", " + str(n.note)) if str(n.get("note", "")) != "" else ""])
	return "\n".join(lines)


## Sets one NPC's attitude (added when new). Returns the attitude before, ""
## for a new NPC, or "-" when nothing changed.
func set_npc_attitude(npc_name: String, att: String) -> String:
	npc_name = npc_name.strip_edges().left(40)
	if npc_name == "" or not ATTITUDES.has(att):
		return "-"
	var npcs: Array = data.get("npcs", [])
	for n in npcs:
		if Actions.norm(str(n.name)) == Actions.norm(npc_name):
			if n.att == att:
				return "-"
			var before := str(n.att)
			n.att = att
			touch()
			return before
	if npcs.size() >= NPC_MAX:
		npcs.pop_front()  # the oldest one makes room
	npcs.append({"name": npc_name, "att": att, "note": ""})
	data.npcs = npcs
	touch()
	return ""


## Replaces the campaign story (chapters imported from a PDF). Master only.
func set_story(story: Dictionary) -> void:
	data.story = story
	if not story.is_empty():
		data.story["imported"] = now_str()
		chronicle_add("storia", "Importata l'avventura \"%s\" (%d capitoli)" % [story.get("title", ""), story.get("chapters", []).size()], false)
	touch()


func update_character(id: String, fields: Dictionary) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return
	var before := int(ch.get("hp", 0))
	Rules.merge_sheet(ch, fields)
	if int(ch.hp) != before:
		_hp_events(ch, id, before)
	_sync_combatant_mod(id)
	touch()


func delete_character(id: String) -> void:
	var gone := characters().filter(func(c): return c.id == id)
	data.characters = characters().filter(func(c): return c.id != id)
	for t in data.claims.keys():
		if data.claims[t] == id:
			data.claims.erase(t)
	_remove_ref_from_combat(id)
	_remove_ref_from_maps(id)
	if gone.size() == 1:
		_drop_portrait_file(str(gone[0].get("portrait", "")))
	touch()


# ---------------------------------------------------------------- portraits
static func portrait_path(file: String) -> String:
	return "%s/%s.jpg" % [PORTRAIT_DIR, file]


## Saves a character's picture: a square cut from the middle (from the upper
## part of a tall picture, where the face usually is), at most 384 px.
## Each change gets a new file name, so phones never show a cached old one.
func set_portrait(char_id: String, img: Image) -> bool:
	var ch := find_entity(char_id)
	if ch.is_empty() or not is_pc(char_id) or img == null or img.is_empty():
		return false
	var im: Image = img.duplicate()
	im.convert(Image.FORMAT_RGB8)
	var s := mini(im.get_width(), im.get_height())
	im = im.get_region(Rect2i((im.get_width() - s) / 2, (im.get_height() - s) / 4, s, s))
	if s > PORTRAIT_SIDE:
		im.resize(PORTRAIT_SIDE, PORTRAIT_SIDE, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(PORTRAIT_DIR)
	var file := "%s_%d" % [char_id, int(Time.get_unix_time_from_system() * 1000.0)]
	if im.save_jpg(portrait_path(file), 0.88) != OK:
		return false
	var old := str(ch.get("portrait", ""))
	ch.portrait = file
	_drop_portrait_file(old)
	touch()
	return true


func clear_portrait(char_id: String) -> void:
	var ch := find_entity(char_id)
	if ch.is_empty() or str(ch.get("portrait", "")) == "":
		return
	var old := str(ch.portrait)
	ch.portrait = ""
	_drop_portrait_file(old)
	touch()


## Removes the file unless a copy of this campaign still uses it.
func _drop_portrait_file(file: String) -> void:
	if file == "" or not Art.valid_file(file):
		return
	for c in list_campaigns():
		if c.id != data.id and FileAccess.get_file_as_string(campaign_path(c.id)).contains(file):
			return
	DirAccess.remove_absolute(portrait_path(file))


func _remove_ref_from_maps(ref: String) -> void:
	for mp in data.get("maps", []):
		mp.tokens = mp.tokens.filter(func(t): return t.ref != ref)


func char_claimed_by(id: String) -> Array:
	var out: Array = []
	for t in data.claims:
		if data.claims[t] == id:
			out.append(t)
	return out


# ----------------------------------------------------------------- monsters
func add_monster(m: Dictionary) -> Dictionary:
	var hp_max := maxi(1, int(m.get("hp_max", m.get("hp", 7))))
	var mon := {
		"id": new_id("m"), "name": str(m.get("name", "Mostro")).strip_edges().left(40),
		"kind": str(m.get("kind", "Mostro")), "ac": int(m.get("ac", 12)),
		"hp": hp_max, "hp_max": hp_max, "init_mod": int(m.get("init_mod", 0)),
		"notes": str(m.get("notes", "")), "revealed": bool(m.get("revealed", false)),
		"space": clampi(int(m.get("space", MapPiece.guess(str(m.get("name", "")), str(m.get("notes", ""))))), 1, 4),
		"xp": maxi(0, int(m.get("xp", 0))), "conditions": "", "hp_temp": 0,
		"resist": str(m.get("resist", "")), "vuln": str(m.get("vuln", "")), "immune": str(m.get("immune", "")),
	}
	if mon.name == "":
		mon.name = "Mostro"
	for k in ["ally", "owner", "summon", "speed", "saves"]:
		if m.has(k):
			mon[k] = m[k]
	data.monsters.append(mon)
	touch()
	return mon


func update_monster(id: String, fields: Dictionary) -> void:
	var m := find_entity(id)
	if m.is_empty() or is_pc(id):
		return
	for k in ["name", "kind", "notes", "conditions", "resist", "vuln", "immune"]:
		if fields.has(k):
			m[k] = str(fields[k]).left(2000)
	for k in ["ac", "hp", "hp_max", "init_mod", "hp_temp"]:
		if fields.has(k):
			m[k] = int(fields[k])
	if fields.has("revealed"):
		if bool(fields.revealed) and not bool(m.get("revealed", false)):
			chronicle_add("mostro", "Appare %s" % m.name)
		m.revealed = bool(fields.revealed)
	if fields.has("ally"):
		m.ally = bool(fields.ally)
	if fields.has("xp"):
		m.xp = maxi(0, int(fields.xp))
	m.hp_max = maxi(1, int(m.hp_max))
	m.hp = clampi(int(m.hp), 0, int(m.hp_max))
	m.hp_temp = maxi(0, int(m.get("hp_temp", 0)))
	_sync_combatant_mod(id)
	touch()


func _base_name(n: String) -> String:
	var re := RegEx.new()
	re.compile("^(.*?)\\s+(\\d+)$")
	var r := re.search(n)
	return r.get_string(1) if r else n


func _name_number(n: String, base: String) -> int:
	if n == base:
		return 1
	if n.begins_with(base + " ") and n.substr(base.length() + 1).is_valid_int():
		return int(n.substr(base.length() + 1))
	return 0


## Duplicates a monster: "Goblin" becomes "Goblin 1" and the copies "Goblin 2", "Goblin 3"...
func duplicate_monster(id: String, count := 1) -> Array:
	var src := find_entity(id)
	var made: Array = []
	if src.is_empty() or is_pc(id):
		return made
	var base := _base_name(str(src.name))
	var top := 0
	for m in monsters():
		top = maxi(top, _name_number(str(m.name), base))
	if str(src.name) == base:
		src.name = "%s 1" % base
		top = maxi(top, 1)
	for i in count:
		top += 1
		var copy: Dictionary = src.duplicate(true)
		copy.id = new_id("m")
		copy.name = "%s %d" % [base, top]
		copy.hp = int(copy.hp_max)
		copy.hp_temp = 0
		copy.conditions = ""
		data.monsters.append(copy)
		made.append(copy)
	touch()
	return made


func delete_monster(id: String) -> void:
	data.monsters = monsters().filter(func(m): return m.id != id)
	_remove_ref_from_combat(id)
	_remove_ref_from_maps(id)
	touch()


## amount < 0 = damage (temporary HP first), amount > 0 = healing.
## Characters (2024 rules): damage while at 0 PF = one failed death save
## (and no longer stable); damage still left after reaching 0 PF that equals
## or exceeds the PF maximum = instant death. A dead character can't be healed
## until the master resets the death saves (e.g. after a revival spell).
func change_hp(id: String, amount: int, crit := false) -> void:
	var e := find_entity(id)
	if e.is_empty() or amount == 0:
		return
	var pc := is_pc(id)
	if pc and is_dead(e):
		if amount > 0:
			notice.emit("%s è morto: per riportarlo in vita azzera prima i tiri contro la morte" % e.name)
		return
	var before := int(e.hp)
	if amount < 0:
		var dmg := -amount
		if int(e.get("hp_temp", 0)) > 0:
			var absorb := mini(dmg, int(e.hp_temp))
			e.hp_temp = int(e.hp_temp) - absorb
			dmg -= absorb
		e.hp = maxi(0, int(e.hp) - dmg)
		if pc and dmg > 0:
			var left := dmg - maxi(0, before)
			if left >= int(e.hp_max):
				e.death_ok = 0
				e.death_ko = 3
				chronicle_add("sconfitta", "%s muore sul colpo" % e.name)
				notice.emit("%s muore sul colpo: danni oltre i PF massimi" % e.name)
			elif before <= 0:
				if int(e.get("death_ok", 0)) >= 3:
					e.death_ok = 0  # damage ends the stable state
				e.death_ko = mini(3, int(e.get("death_ko", 0)) + (2 if crit else 1))
				notice.emit("%s subisce danni a 0 PF: %s al tiro contro la morte" % [e.name, "due fallimenti (critico)" if crit else "un fallimento"])
				if int(e.death_ko) >= 3:
					chronicle_add("sconfitta", "%s muore" % e.name)
	else:
		e.hp = mini(int(e.hp_max), int(e.hp) + amount)
	_hp_events(e, id, before)
	touch()


## A character at 0 PF with three failed death saves.
func is_dead(e: Dictionary) -> bool:
	return int(e.get("hp", 0)) <= 0 and int(e.get("death_ko", 0)) >= 3


## Why a character cannot act or speak: "" (it can), "svenuto", "stabile"
## (unconscious, no more death saves) or "morto".
func fallen(e: Dictionary) -> String:
	if e.is_empty() or int(e.get("hp", 0)) > 0:
		return ""
	if is_dead(e):
		return "morto"
	return "stabile" if int(e.get("death_ok", 0)) >= 3 else "svenuto"


## Death saves of a character at 0 PF, for phones and shared screen:
## {st, ok, ko}, or {} when it is up.
func death_info(e: Dictionary) -> Dictionary:
	var f := fallen(e)
	if f == "":
		return {}
	return {"st": f, "ok": mini(3, int(e.get("death_ok", 0))), "ko": mini(3, int(e.get("death_ko", 0)))}


func death_text(e: Dictionary) -> String:
	match fallen(e):
		"morto":
			return "morto"
		"stabile":
			return "a terra, stabile"
		"svenuto":
			return "a terra: successi %d/3, fallimenti %d/3" % [int(e.get("death_ok", 0)), int(e.get("death_ko", 0))]
	return ""


## Back on its feet with 1 HP, also from death (the table decided so).
func revive(id: String) -> void:
	var e := find_entity(id)
	if e.is_empty() or int(e.hp) > 0:
		return
	var was_dead := is_dead(e)
	set_condition(id, "Privo di sensi", false)
	e.hp = 1
	e.death_ok = 0
	e.death_ko = 0
	chronicle_add("personaggio", "%s %s" % [e.name, "torna in vita" if was_dead else "riprende i sensi"])
	touch()


## Highest level in the group, for a character that joins during the game.
func party_level() -> int:
	var lvl := 1
	for c in characters():
		lvl = maxi(lvl, int(c.get("level", 1)))
	return lvl


## Damage of a given type: immunity, resistance and vulnerability are applied
## first. Returns [damage actually dealt, reason it changed].
func damage(id: String, amount: int, dtype := "", crit := false) -> Array:
	var e := find_entity(id)
	if e.is_empty():
		return [0, ""]
	var r: Array = Rules.apply_defenses(e, amount, dtype)
	if int(r[0]) > 0:
		change_hp(id, -int(r[0]), crit)
	return r


## Temporary hit points don't stack: the higher value is kept (PHB).
func give_temp_hp(id: String, amount: int) -> void:
	var e := find_entity(id)
	if e.is_empty() or amount <= 0:
		return
	e.hp_temp = maxi(int(e.get("hp_temp", 0)), amount)
	touch()


## Chronicle lines for falls, defeats and getting back up.
func _hp_events(e: Dictionary, id: String, before: int) -> void:
	var pc := is_pc(id)
	if before > 0 and int(e.hp) <= 0:
		if pc:
			# 0 PF: unconscious and prone (PHB), concentration ends
			set_condition(id, "Privo di sensi", true)
			set_condition(id, "Prono", true)
			if not is_dead(e):
				chronicle_add("sconfitta", "%s cade a terra, privo di sensi" % e.name)
		else:
			var r: int = int(ini().get("round", 1))
			chronicle_add("sconfitta", ("%s viene sconfitto" % e.name) + ((" al round %d" % int(r)) if ini().active else ""), shown(e))
			if ini().active and not bool(e.get("ally", false)):
				if not ini().has("defeated"):
					ini()["defeated"] = []
				if not ini().defeated.has(id):
					ini().defeated.append(id)
	elif before <= 0 and int(e.hp) > 0:
		if pc:
			e.death_ok = 0
			e.death_ko = 0
			set_condition(id, "Privo di sensi", false)  # still prone: standing up costs movement
			chronicle_add("personaggio", "%s torna in piedi (%d PF)" % [e.name, int(e.hp)])
		elif ini().has("defeated"):
			# healed back up: no longer counts as defeated (no XP for it)
			ini().defeated.erase(id)


## How the party goes up: "pe" (experience points) or "tappe" (events of a
## Viaggio campaign). One way at a time, so that nobody climbs twice for the
## same deed. Without a choice of the master, tappe where the book has them.
func level_by() -> String:
	if not has_tappe():
		return "pe"
	return "pe" if str(data.get("level_by", "")) == "pe" else "tappe"


func has_tappe() -> bool:
	return Viaggio.active(self) and not Viaggio.book(self).get("regole", {}).get("tappe_per_livello", {}).is_empty()


func set_level_by(how: String) -> void:
	data.level_by = how
	_sync_journey_level()
	touch()


## With experience points the level of the journey (which sets the threats and
## the DCs) follows the characters: the lowest one counts.
func _sync_journey_level() -> void:
	if not has_tappe() or level_by() != "pe" or characters().is_empty():
		return
	var lv := 20
	for ch in characters():
		lv = mini(lv, int(ch.level))
	Viaggio.set_counter(self, "livello", lv)


## Characters whose experience points allow a higher level: [[id, name, level]].
func xp_ready() -> Array:
	var out: Array = []
	if level_by() == "pe":
		for ch in characters():
			var lv := LevelUp.level_for_xp(ch)
			if lv > int(ch.level):
				out.append([str(ch.id), str(ch.name), lv])
	return out


## What a character still needs for the next level: {by, text, part (0-1)}.
func progress_view(ch: Dictionary) -> Dictionary:
	var xp := LevelUp.xp_of(ch)
	if level_by() == "tappe":
		var miss := Viaggio.tappe_to_next(self)
		var v := Viaggio.state(self)
		var per: Dictionary = Viaggio.book(self).regole.tappe_per_livello
		var from := float(per.get(str(int(v.livello)), 0))
		var full := maxf(0.5, float(per.get(str(int(v.livello) + 1), 0)) - from)
		if miss < 0:
			return {"by": "tappe", "text": "Livello massimo del viaggio", "part": 1.0}
		return {"by": "tappe", "text": "Tappe verso il %d° livello: ne mancano %s" % [int(v.livello) + 1, Viaggio.tappe_txt(miss) if miss > 0 else "0"], "part": clampf(1.0 - miss / full, 0.0, 1.0)}
	var next := LevelUp.xp_next(ch)
	if next < 0:
		return {"by": "pe", "text": "%s PE" % Rules.fmt_thousands(xp), "part": 1.0}
	var lv := LevelUp.level_for_xp(ch)
	if lv > int(ch.level):
		return {"by": "pe", "text": "%s PE: bastano per il %d° livello" % [Rules.fmt_thousands(xp), lv], "part": 1.0}
	var base := int(LevelUp.XP[lv - 1])
	return {"by": "pe", "text": "%s / %s PE per il %d° livello" % [Rules.fmt_thousands(xp), Rules.fmt_thousands(next), lv + 1], "part": clampf(float(xp - base) / float(next - base), 0.0, 1.0)}


## Experience shared equally among the characters (rule of the Player's Handbook).
func award_xp(total: int, reason := "") -> void:
	var pcs := characters()
	if total <= 0 or pcs.is_empty():
		return
	var each := int(total / pcs.size())
	var ready: Array = []
	for ch in pcs:
		var before := LevelUp.level_for_xp(ch)
		ch.xp = LevelUp.xp_of(ch) + each
		if LevelUp.level_for_xp(ch) > maxi(before, int(ch.level)):
			ready.append("%s (%d°)" % [ch.name, LevelUp.level_for_xp(ch)])
			if ai_master:
				ch.lvl_ready = LevelUp.level_for_xp(ch)  # no master at the table to give the go
	data.xp_total = int(data.get("xp_total", 0)) + total
	chronicle_add("xp", "%d PE guadagnati%s: %d a testa" % [total, (" (%s)" % reason) if reason != "" else "", each])
	if not ready.is_empty() and level_by() == "pe":
		notice.emit("PE sufficienti per salire di livello: %s" % ", ".join(ready))
	touch()


## Lets characters go up to a level with the guided steps, on the phone or
## here. Returns the names of those who still have to climb.
func grant_level(ids: Array, target: int) -> Array:
	var out: Array = []
	for ch in characters():
		if ids.has(ch.id):
			ch.lvl_ready = clampi(target, 0, 20) if target > int(ch.level) else 0
			if int(ch.lvl_ready) > 0:
				out.append(str(ch.name))
	touch()
	return out


## Takes a character to the next level with the answers of the guided steps.
## Returns {ok, error, lines, sheet}, see LevelUp.finish.
func level_up(id: String, cls: String, picks: Dictionary) -> Dictionary:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return {"ok": false, "error": "Personaggio non trovato"}
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var r := LevelUp.finish(ch, cls, picks, rng)
	if not r.ok:
		return r
	for k in r.sheet:
		ch[k] = r.sheet[k]
	if int(ch.get("lvl_ready", 0)) <= int(ch.level):
		ch.lvl_ready = 0
	_sync_journey_level()
	_sync_combatant_mod(id)
	if persist:
		hero_save(ch)
	chronicle_add("personaggio", "%s sale al %d° livello (%s %d)" % [ch.name, int(ch.level), ClassData.CLASSES[r.cls].name, int(r.cls_lv)])
	touch()
	return r


## Short rest: just noted (hit dice are spent by the players).
## Long rest: characters with at least 1 PF back to full PF and spell slots;
## a character at 0 PF (stable or dead) gets no benefit (2024 rules).
func rest(long: bool) -> void:
	if long:
		var left_out: Array = []
		for ch in characters():
			if int(ch.hp) <= 0:
				left_out.append(str(ch.name))
				continue
			ch.hp = int(ch.hp_max)
			ch.hp_temp = 0
			ch.death_ok = 0
			ch.death_ko = 0
			ch.slots_used = [0, 0, 0, 0, 0, 0, 0, 0, 0]
			ch.res_used = {}  # every class resource back
			ch.hp_max = maxi(1, int(ch.hp_max) - int(ch.get("aid", 0)))
			ch.hp = mini(int(ch.hp), int(ch.hp_max))
			ch.erase("aid")
			ch.erase("berries")
			ch.hd_used = 0  # PHB 2024: all hit dice back
			if Rules.exhaustion(ch) > 0:
				exhaustion_add(str(ch.id), -1)
		var txt := "Il gruppo fa un riposo lungo: punti ferita, dadi vita, slot incantesimo e risorse di classe recuperati, un livello di indebolimento in meno"
		if left_out.size() > 0:
			txt += " (tranne %s: a 0 PF il riposo lungo non ha effetto)" % ", ".join(left_out)
			notice.emit("Riposo lungo senza effetto per %s (0 PF)" % ", ".join(left_out))
		chronicle_add("riposo", txt)
	else:
		# Pact Magic slots come back on a short rest.
		for ch in characters():
			var pact := Rules.pact_slots(ch)
			if pact[1] > 0:
				ch.slots_used[pact[0] - 1] = maxi(0, int(ch.slots_used[pact[0] - 1]) - pact[1])
			# resources: "short" all back, "short1" one use back
			var used: Dictionary = ch.get("res_used", {})
			for r in Rules.resources(ch):
				if r.reset == "short":
					used.erase(r.key)
				elif r.reset == "short1" and int(r.used) > 0:
					used[r.key] = int(r.used) - 1
			ch.res_used = used
			for l in ClassActs.short_rest(self, ch):
				chronicle_add("riposo", l)
				notice.emit(l)
		chronicle_add("riposo", "Il gruppo fa un riposo breve")
	touch()


## Death saving throw for a character at 0 PF (d20: 10+ success, 1 = two
## failures, 20 = back to 1 PF). Returns a short description.
func death_save(id: String, roll: int) -> String:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id) or int(ch.hp) > 0:
		return ""
	if int(ch.get("death_ok", 0)) >= 3 or int(ch.get("death_ko", 0)) >= 3:
		return ""  # already stable or dead
	var out := ""
	if roll == 20:
		set_condition(id, "Privo di sensi", false)
		ch.hp = 1
		ch.death_ok = 0
		ch.death_ko = 0
		out = "20 naturale: %s torna a 1 PF!" % ch.name
		chronicle_add("personaggio", "%s si rialza con un 20 naturale al tiro salvezza contro la morte" % ch.name)
		if _grant_inspiration(ch):
			out += " E guadagna ispirazione."
	elif roll >= 10:
		ch.death_ok = int(ch.get("death_ok", 0)) + 1
		out = "Successo (%d/3)" % ch.death_ok
		if ch.death_ok >= 3:
			out = "%s è stabile" % ch.name
			chronicle_add("personaggio", "%s si stabilizza" % ch.name)
	else:
		ch.death_ko = int(ch.get("death_ko", 0)) + (2 if roll == 1 else 1)
		out = "Fallimento (%d/3)" % mini(3, ch.death_ko)
		if ch.death_ko >= 3:
			out = "%s muore" % ch.name
			chronicle_add("sconfitta", "%s muore" % ch.name)
	touch()
	return out


## Turns one Player's Handbook condition on or off in a character's
## comma-separated "conditions" text, keeping any free text already there.
## Spends (delta > 0) or recovers (delta < 0) spell slots of one level (1-9).
func use_slot(id: String, lvl: int, delta: int) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id) or lvl < 1 or lvl > 9:
		return
	Rules.sync_slots(ch)
	ch.slots_used[lvl - 1] = clampi(int(ch.slots_used[lvl - 1]) + delta, 0, int(ch.slots_max[lvl - 1]))
	touch()


## Casts a spell of the character's list: cantrips are free, otherwise the
## lowest free slot of the spell's level or higher is spent.
## Returns a short description, or "" if no slot is left.
func cast_spell(id: String, idx: int) -> String:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return ""
	var spells: Array = ch.get("spells", [])
	if idx < 0 or idx >= spells.size():
		return ""
	var sp: Dictionary = spells[idx]
	if int(sp.lvl) == 0:
		return "%s lancia %s (trucchetto)" % [ch.name, sp.name]
	Rules.sync_slots(ch)
	for l in range(int(sp.lvl), 10):
		if int(ch.slots_used[l - 1]) < int(ch.slots_max[l - 1]):
			ch.slots_used[l - 1] = int(ch.slots_used[l - 1]) + 1
			touch()
			var up := (" con uno slot di %d° livello" % l) if l > int(sp.lvl) else ""
			return "%s lancia %s%s" % [ch.name, sp.name, up]
	return ""


## Spends (delta > 0) or recovers (delta < 0) uses of a class resource (key
## from Rules.resources). Returns a short description, "" if nothing changed.
func use_resource(id: String, key: String, delta: int) -> String:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return ""
	for r in Rules.resources(ch):
		if r.key != key:
			continue
		var n := clampi(int(r.used) + delta, 0, int(r.max))
		if n == int(r.used):
			return ""
		if not ch.get("res_used") is Dictionary:
			ch.res_used = {}
		ch.res_used[key] = n
		touch()
		var left := int(r.max) - n
		if delta > 0:
			return "%s usa %s%s (%d rimast%s)" % [ch.name, r.name, (" x%d" % (n - int(r.used))) if n - int(r.used) > 1 else "", left, "a" if left == 1 else "e"]
		return "%s recupera %s (%d/%d)" % [ch.name, r.name, left, int(r.max)]
	return ""


## Resources added by the master (magic items, feats, multiclass): array of
## {name, max, reset}. Uses already spent are kept by position.
func set_custom_resources(id: String, list: Array) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return
	var out: Array = []
	for r in list:
		var n := str(r.get("name", "")).strip_edges().left(40)
		if n == "":
			continue
		var reset := str(r.get("reset", "long"))
		out.append({"name": n, "max": clampi(int(r.get("max", 1)), 1, 999),
			"reset": reset if Rules.RESET_NAMES.has(reset) else "long"})
	ch.res_custom = out
	var used: Dictionary = ch.get("res_used", {})
	for k in used.keys():
		if str(k).begins_with("c") and int(str(k).substr(1)) >= out.size():
			used.erase(k)
	ch.res_used = used
	touch()


## Master override of the maximum slots (auto = follow class and level).
func set_slots_max(id: String, mx: Array, auto: bool) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return
	ch.slots_auto = auto
	ch.slots_max = mx.duplicate()
	Rules.sync_slots(ch)
	touch()


const INCAPACITATING := ["Incapacitato", "Paralizzato", "Pietrificato", "Privo di sensi", "Stordito"]


## Adds (delta > 0) or removes exhaustion levels (PHB 2024). Level 6 kills.
func exhaustion_add(id: String, delta: int) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not ch.has("conditions"):
		return
	var lvl := clampi(Rules.exhaustion(ch) + delta, 0, 6)
	var parts: Array = []
	for p in str(ch.conditions).split(","):
		var t := p.strip_edges()
		if t != "" and not t.to_lower().begins_with("indebolimento"):
			parts.append(t)
	if lvl > 0:
		parts.append("Indebolimento %d" % lvl)
	ch.conditions = ", ".join(parts).left(200)
	if lvl >= 6 and delta > 0:
		ch.hp = 0
		ch.death_ko = 3
		notice.emit("%s muore per l'indebolimento (6° livello)" % ch.name)
		chronicle_add("sconfitta", "%s muore sfinito (indebolimento al 6° livello)" % ch.name)
	elif delta > 0:
		notice.emit("%s: indebolimento %d (-%d ai tiri di d20)" % [ch.name, lvl, 2 * lvl])
	touch()


## Short rest: the character spends one hit die (die + Constitution modifier).
## Returns a short description, or "" when none is left or nothing to heal.
func spend_hit_die(id: String) -> String:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id) or int(ch.hp) <= 0:
		return ""
	var used := int(ch.get("hd_used", 0))
	if used >= int(ch.get("level", 1)) or int(ch.hp) >= int(ch.hp_max):
		return ""
	var die := Rules.hit_die(str(ch.get("cls", "")))
	var v := rng.randi_range(1, die)
	var m := Rules.mod(ch.get("ab", {}).get("COS", 10))
	var heal := maxi(0, v + m)
	ch.hd_used = used + 1
	add_roll({"who": ch.name, "who_id": id, "who_type": "pc", "kind": "Dado vita",
		"dice": [{"s": die, "v": v, "drop": false}], "mod": m, "adv": "none", "reason": "Riposo breve",
		"secret": false, "formula": "1d%d%+d" % [die, m]}, false)
	change_hp(id, heal)
	return "%s spende un dado vita: +%d PF (%d/%d dadi vita usati)" % [ch.name, heal, used + 1, int(ch.get("level", 1))]


func toggle_condition(id: String, cond: String) -> void:
	if cond == "Indebolimento":
		exhaustion_add(id, 1)
		return
	var ch := find_entity(id)
	if ch.is_empty() or not ch.has("conditions"):
		return
	var parts: Array = []
	var had := false
	for p in str(ch.conditions).split(","):
		var t := p.strip_edges()
		if t == "":
			continue
		if t.to_lower() == cond.to_lower():
			had = true
		else:
			parts.append(t)
	if not had:
		parts.append(cond)
		# an incapacitating condition ends concentration (PHB)
		if INCAPACITATING.has(cond) and str(ch.get("concentration", "")) != "":
			notice.emit("%s perde la concentrazione su %s (%s)" % [ch.name, ch.concentration, cond.to_lower()])
			ch.concentration = ""
	ch.conditions = ", ".join(parts).left(200)
	touch()


## Turns a condition on or off whatever its state was.
func set_condition(id: String, cond: String, on: bool) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not ch.has("conditions"):
		return
	var has := false
	for p in str(ch.conditions).split(","):
		if p.strip_edges().to_lower() == cond.to_lower():
			has = true
	if has != on:
		toggle_condition(id, cond)


func set_death(id: String, ok: int, ko: int) -> void:
	var ch := find_entity(id)
	if ch.is_empty():
		return
	ch.death_ok = clampi(ok, 0, 3)
	ch.death_ko = clampi(ko, 0, 3)
	touch()


func status_of(e: Dictionary) -> String:
	return Rules.status_text(e.get("hp", 0), e.get("hp_max", 1))


# --------------------------------------------------------------- initiative
func ini() -> Dictionary:
	return data.initiative


func entity_init_mod(e: Dictionary) -> int:
	if is_pc(str(e.id)):
		return Rules.init_mod(e)
	return int(e.get("init_mod", 0))


func _sync_combatant_mod(id: String) -> void:
	var e := find_entity(id)
	for c in ini().combatants:
		if c.ref == id:
			c.mod = entity_init_mod(e)
			c.name = e.name


func in_combat(id: String) -> bool:
	for c in ini().combatants:
		if c.ref == id:
			return true
	return false


func combat_start(refs: Array) -> void:
	data.initiative = {"active": true, "round": 1, "current": "", "combatants": [], "defeated": [], "marks": Marks.lasting(self), "zones": Zones.lasting(self), "zone_n": int(ini().get("zone_n", 0))}
	for r in refs:
		_combat_add(str(r))
	sort_combatants()
	var names: Array = []
	for c in ini().combatants:
		var e := find_entity(c.ref)
		if c.type == "pc" or shown(e):
			names.append(c.name)
	chronicle_add("combattimento", "Inizia un combattimento: %s" % ", ".join(names))
	touch()


func combat_add(ref: String) -> void:
	if not ini().active:
		ini().active = true
	_combat_add(ref)
	sort_combatants()
	touch()


func _combat_add(ref: String) -> void:
	if in_combat(ref):
		return
	var e := find_entity(ref)
	if e.is_empty():
		return
	ini().combatants.append({
		"id": new_id("x"), "ref": ref, "type": "pc" if is_pc(ref) else "monster",
		"name": e.name, "score": Rules.NO_SCORE, "mod": entity_init_mod(e), "tie": rng.randi(),
	})


func sort_combatants() -> void:
	ini().combatants.sort_custom(_cmp_combatants)


## Highest initiative first. Ties are broken at random (table choice): each
## combatant draws a random number when it joins, so the order stays put.
func _cmp_combatants(a, b) -> bool:
	if int(a.score) != int(b.score):
		return int(a.score) > int(b.score)
	if int(a.get("tie", 0)) != int(b.get("tie", 0)):
		return int(a.get("tie", 0)) > int(b.get("tie", 0))
	return str(a.name) < str(b.name)


func set_score(cid: String, score: int) -> void:
	for c in ini().combatants:
		if c.id == cid:
			c.score = score
	sort_combatants()
	touch()


func set_score_for_ref(ref: String, score: int) -> void:
	for c in ini().combatants:
		if c.ref == ref:
			c.score = score
	sort_combatants()
	touch()


func roll_d20() -> int:
	return rng.randi_range(1, 20)


## Automatic initiative for every monster in combat (secret rolls).
## `players`: also the characters whose player has not answered.
func roll_monster_initiative(only_missing := true, players := false) -> void:
	for c in ini().combatants:
		if c.type != "monster" and not players:
			continue
		if only_missing and int(c.score) != Rules.NO_SCORE:
			continue
		var d := roll_d20()
		var e := find_entity(c.ref)
		var entry := add_roll({
			"who": e.get("name", c.name), "who_id": c.ref, "who_type": str(c.type), "kind": "Iniziativa",
			"dice": [{"s": 20, "v": d, "drop": false}], "mod": int(c.mod), "adv": "none",
			"reason": "Iniziativa", "secret": false, "formula": "1d20%s" % _mod_suffix(int(c.mod)),
		}, false)
		c.score = int(entry.total)
	sort_combatants()
	touch()


func request_player_initiative() -> void:
	var ids: Array = []
	for c in ini().combatants:
		if c.type == "pc" and int(c.score) == Rules.NO_SCORE:
			ids.append(c.ref)
	if ids.size() > 0:
		make_request(ids, "init", "", -1, "Inizia il combattimento!")


func current_combatant() -> Dictionary:
	for c in ini().combatants:
		if c.id == ini().current:
			return c
	return {}


func next_turn() -> void:
	Reactions.flush(self)
	var list: Array = ini().combatants
	if list.is_empty():
		return
	var idx := -1
	var ended: Array = []  # new saves and effects that run out with the turns
	for i in list.size():
		if list[i].id == ini().current:
			idx = i
	if idx < 0:
		ini().current = list[0].id
	else:
		var was := str(list[idx].ref)
		ended = Zones.turn(self, was, "end") + Marks.turn_end(self, was)
		ended.append_array(ClassActs.turn_end(self, was))
		for hop in list.size():
			idx += 1
			if idx >= list.size():
				idx = 0
				ini().round = int(ini().round) + 1
			var next := str(list[idx].ref)
			if is_pc(next) or int(find_entity(next).get("hp", 0)) > 0:
				break  # defeated monsters have no turn
		ini().current = list[idx].id
	# a new turn: movement, Scatto and Disimpegno start again; the creature
	# whose turn it is gets its reaction back
	ini()["moved"] = {}
	ini()["econ"] = {}  # action, attacks and bonus action start again
	ini()["dash"] = {}
	ini()["disengage"] = {}
	ini()["sneak"] = {}  # Attacco furtivo and Falciare: once in every turn
	ini()["cleave"] = {}
	for once in ["less", "tele", "steady", "stun", "quickened", "smite"]:
		ini()[once] = {}
	var reacted: Dictionary = ini().get("reacted", {})
	reacted.erase(str(current_combatant().get("ref", "")))
	ini()["reacted"] = reacted
	var now := str(current_combatant().get("ref", ""))
	ended.append_array(Marks.turn_start(self, now) + Zones.turn(self, now, "start"))
	ended.append_array(ClassActs.turn_start(self, now))
	touch()
	if not ended.is_empty():
		map_event.emit("Fine del turno", Actions.public_lines(self, ended))


# --------------------------------------------------------------- turn timer
## Seconds a character has for its turn (0 = no timer) and what happens when
## they are over: the turn passes, or the table is only told.
func set_turn_timer(secs: int, auto: bool) -> void:
	data["turn_secs"] = clampi(secs, 0, 3600)
	data["turn_auto"] = auto
	clock_left = float(data.turn_secs)
	clock_paused = false
	_clock_key = "" if _clock_key == "?" else _clock_key
	touch()


func turn_secs() -> int:
	return int(data.get("turn_secs", 0))


func turn_auto() -> bool:
	return bool(data.get("turn_auto", true))


## The character being timed, "" when nobody is: monsters and the fallen
## have no timer.
func _clock_ref() -> String:
	if turn_secs() <= 0 or not bool(ini().active):
		return ""
	var c := current_combatant()
	if c.is_empty() or c.type != "pc" or int(find_entity(str(c.ref)).get("hp", 0)) <= 0:
		return ""
	return str(c.ref)


## A new turn starts from the full time. A fight found already open when the
## campaign is loaded waits for the master.
func _clock_sync() -> String:
	var ref := _clock_ref()
	var key := "%d:%s" % [int(ini().round), str(ini().current)] if bool(ini().active) and str(ini().current) != "" else ""
	if key != _clock_key:
		clock_paused = _clock_key == "?" and key != ""
		_clock_key = key
		clock_left = float(turn_secs())
	return ref


## Called at every frame. `hold`: the table is busy with something else.
func turn_tick(delta: float, hold := false) -> void:
	var ref := _clock_sync()
	if hold != clock_hold:
		clock_hold = hold
		if ref != "":
			changed.emit()
	if ref == "" or clock_paused or hold or clock_left <= 0.0 or not react_ask.is_empty():
		return
	var before := clock_left
	clock_left = maxf(0.0, clock_left - delta)
	if clock_left <= 0.0:
		turn_clock.emit(ref, "end")
		if turn_auto():
			next_turn()
		else:
			changed.emit()
	elif before > CLOCK_WARN and clock_left <= CLOCK_WARN:
		turn_clock.emit(ref, "warn")


func clock_pause(on: bool) -> void:
	_clock_sync()
	clock_paused = on
	changed.emit()


func clock_add(secs: float) -> void:
	_clock_sync()
	clock_left += secs
	changed.emit()


## For phones and shared screen: {} when nobody is being timed.
func clock_view(char_id := "") -> Dictionary:
	var ref := _clock_sync()
	if ref == "":
		return {}
	return {"left": snappedf(clock_left, 0.1), "total": turn_secs(), "auto": turn_auto(), "me": ref == char_id,
		"name": find_entity(ref).name, "stop": clock_paused or clock_hold or not react_ask.is_empty()}


static func clock_text(secs: float) -> String:
	var s := ceili(secs)
	return "%d:%02d" % [s / 60, s % 60]


func prev_turn() -> void:
	var list: Array = ini().combatants
	if list.is_empty():
		return
	var idx := 0
	for i in list.size():
		if list[i].id == ini().current:
			idx = i
	idx -= 1
	if idx < 0:
		if int(ini().round) > 1:
			ini().round = int(ini().round) - 1
			idx = list.size() - 1
		else:
			idx = 0
	ini().current = list[idx].id
	touch()


func combat_remove(cid: String) -> void:
	var list: Array = ini().combatants
	if ini().current == cid and list.size() > 1:
		for i in list.size():
			if list[i].id == cid:
				ini().current = list[(i + 1) % list.size()].id
				break
	ini().combatants = list.filter(func(c): return c.id != cid)
	if ini().combatants.is_empty():
		ini().current = ""
	touch()


func _remove_ref_from_combat(ref: String) -> void:
	for c in ini().combatants.duplicate():
		if c.ref == ref:
			combat_remove(c.id)


## Foes still up in the fight: {id, name, xp}. The master may say that the
## party overcame them another way (fled, surrendered, tricked, spared).
func foes_left() -> Array:
	var out: Array = []
	for c in ini().get("combatants", []):
		var m := find_entity(str(c.ref))
		if not m.is_empty() and not is_pc(str(c.ref)) and side(str(c.ref)) == "foe" and int(m.hp) > 0 and not out.any(func(o): return o.id == m.id):
			out.append({"id": str(m.id), "name": str(m.name), "xp": int(m.get("xp", 0))})
	return out


## A foe leaves the fight alive but beaten: its XP count like a defeat.
func foe_overcome(id: String) -> void:
	if ini().active and not is_pc(id):
		var l: Array = ini().get("overcome", [])
		if not l.has(id) and not ini().get("defeated", []).has(id):
			l.append(id)
		ini()["overcome"] = l


func combat_end() -> void:
	Reactions.clear(self)
	if ini().active:
		var defeated: Array = ini().get("defeated", [])
		var names: Array = []
		var xp := 0
		for id in defeated:
			var m := find_entity(str(id))
			if not m.is_empty():
				names.append(str(m.name))
				xp += int(m.get("xp", 0))
		var txt := "Il combattimento finisce dopo %d round" % int(ini().round)
		if names.size() > 0:
			txt += ". Sconfitti: %s" % ", ".join(names)
		var others: Array = []
		for id in ini().get("overcome", []):
			var m := find_entity(str(id))
			if not m.is_empty() and not defeated.has(id):
				others.append(str(m.name))
				xp += int(m.get("xp", 0))
		if others.size() > 0:
			txt += ". Superati senza ucciderli: %s" % ", ".join(others)
		chronicle_add("combattimento", txt)
		if xp > 0:
			award_xp(xp, "combattimento")
	data.initiative = {"active": false, "round": 1, "current": "", "combatants": [], "defeated": [], "marks": Marks.lasting(self), "zones": Zones.lasting(self), "zone_n": int(ini().get("zone_n", 0))}
	for r in data.requests.duplicate():
		if r.type == "init":
			data.requests.erase(r)
	touch()


# ------------------------------------------------------------------- quests
func add_quest(title: String, desc: String, hidden: bool) -> Dictionary:
	var q := {"id": new_id("q"), "title": title.strip_edges().left(80) if title.strip_edges() != "" else "Nuova missione",
		"desc": desc.left(2000), "hidden": hidden, "status": "attiva", "checks": []}
	data.quests.append(q)
	chronicle_add("missione", "Nuova missione: %s" % q.title, not hidden)
	touch()
	return q


func find_quest(qid: String) -> Dictionary:
	for q in data.quests:
		if q.id == qid:
			return q
	return {}


func find_check(qid: String, cid: String) -> Dictionary:
	var q := find_quest(qid)
	for c in q.get("checks", []):
		if c.id == cid:
			return c
	return {}


func delete_quest(qid: String) -> void:
	data.quests = data.quests.filter(func(q): return q.id != qid)
	touch()


func add_check(qid: String, kind: String, param: String, dc: int, hidden: bool, target: String) -> void:
	var q := find_quest(qid)
	if q.is_empty():
		return
	q.checks.append({"id": new_id("k"), "kind": kind, "param": param, "dc": dc, "hidden": hidden,
		"target": target, "result": "", "attempts": []})
	touch()


func delete_check(qid: String, cid: String) -> void:
	var q := find_quest(qid)
	if q.is_empty():
		return
	q.checks = q.checks.filter(func(c): return c.id != cid)
	touch()


func request_check(qid: String, cid: String) -> void:
	var c := find_check(qid, cid)
	if c.is_empty():
		return
	var ids: Array = []
	if str(c.target) != "":
		ids.append(c.target)
	else:
		for ch in characters():
			ids.append(ch.id)
	if ids.is_empty():
		return
	var q := find_quest(qid)
	make_request(ids, c.kind, c.param, int(c.dc), "" if bool(q.hidden) or bool(c.hidden) else str(q.title), {"quest": qid, "check": cid})


# ----------------------------------------------------------------- requests
func make_request(char_ids: Array, type: String, param: String, dc: int, reason: String, link := {}) -> Dictionary:
	var r := {"id": new_id("r"), "chars": char_ids.duplicate(), "type": type, "param": param, "dc": dc,
		"reason": reason.left(120), "quest": link.get("quest", ""), "check": link.get("check", ""),
		"done": [], "time": time_str()}
	data.requests.append(r)
	request_added.emit(r)
	touch()
	return r


func find_request(rid: String) -> Dictionary:
	for r in data.requests:
		if r.id == rid:
			return r
	return {}


func cancel_request(rid: String) -> void:
	data.requests = data.requests.filter(func(r): return r.id != rid)
	touch()


func pending_for(char_id: String) -> Array:
	var out: Array = []
	for r in data.requests:
		if r.chars.has(char_id) and not r.done.has(char_id):
			out.append(r)
	return out


func request_label(r: Dictionary) -> String:
	return Rules.check_label(str(r.type), str(r.param))


# -------------------------------------------------------------------- rolls
func _mod_suffix(m: int) -> String:
	if m == 0:
		return ""
	return " + %d" % m if m > 0 else " - %d" % -m


## Adds a roll to the log. info: who, who_id, who_type, kind, dice [{s,v,drop}],
## mod, adv, reason, secret, formula, optional dc, check_hidden, manual
## (true = values typed in from real dice instead of the app's dice).
func add_roll(info: Dictionary, emit := true) -> Dictionary:
	var dice: Array = []
	var total := int(info.get("mod", 0))
	var kept20: Array = []
	for d in info.get("dice", []):
		var s := int(d.get("s", 20))
		var v := clampi(int(d.get("v", 1)), 1, s)
		var drop := bool(d.get("drop", false))
		dice.append({"s": s, "v": v, "drop": drop})
		if not drop:
			total += v
			if s == 20:
				kept20.append(v)
	var nat := 0
	if kept20.size() == 1 and (kept20[0] == 20 or kept20[0] == 1):
		nat = kept20[0]
	var dc := int(info.get("dc", -1))
	var outcome := ""
	if dc >= 0:
		outcome = "success" if total >= dc else "fail"
	var entry := {
		"id": new_id("l"), "time": time_str(), "date": Time.get_date_string_from_system(),
		"session": int(data.get("session", 1)),
		"who": str(info.get("who", "Master")), "who_id": str(info.get("who_id", "")),
		"who_type": str(info.get("who_type", "master")), "kind": str(info.get("kind", "Libero")),
		"formula": str(info.get("formula", "")), "dice": dice, "mod": int(info.get("mod", 0)),
		"total": total, "reason": str(info.get("reason", "")).left(120), "secret": bool(info.get("secret", false)),
		"adv": str(info.get("adv", "none")), "nat": nat, "dc": dc, "outcome": outcome,
		"check_hidden": bool(info.get("check_hidden", false)),
		"manual": bool(info.get("manual", false)),
		# for the phones' dice screen: rolled on a phone, attack result, target
		"phone": bool(info.get("phone", false)), "res": str(info.get("res", "")), "target": str(info.get("target", "")),
	}
	data.log.append(entry)
	if nat == 20 and entry.who_type == "pc" and not entry.secret and str(entry.kind) in INSPIRING_KINDS:
		entry.inspired = _grant_inspiration(find_entity(entry.who_id))
	if nat != 0 and not entry.secret and str(entry.kind) != "Danni":
		chronicle_add("tiro", "%s di %s%s" % ["20 naturale" if nat == 20 else "1 naturale", entry.who, (" (%s)" % entry.reason) if entry.reason != "" else ""])
	if data.log.size() > LOG_LIMIT:
		data.log = data.log.slice(data.log.size() - LOG_LIMIT)
	roll_added.emit(entry)
	if emit:
		touch()
	return entry


## d20 tests whose natural 20 gives inspiration (house rule of this table:
## attacks, ability checks and saving throws; not initiative).
const INSPIRING_KINDS := ["Attacco", "Prova", "Tiro salvezza"]


## Gives inspiration to a character who has none (one at a time, as in the
## Player's Handbook). True when it was given.
func _grant_inspiration(ch: Dictionary) -> bool:
	if ch.is_empty() or not is_pc(str(ch.get("id", ""))) or bool(ch.get("inspiration", false)):
		return false
	ch.inspiration = true
	chronicle_add("personaggio", "%s guadagna ispirazione con un 20 naturale" % ch.name)
	return true


## Inspiration on or off, from the master's sheet.
func set_inspiration(id: String, on: bool) -> void:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id):
		return
	ch.inspiration = on
	touch()


## Spends a character's inspiration (advantage on one d20 roll). False when
## the character has none.
func use_inspiration(id: String) -> bool:
	var ch := find_entity(id)
	if ch.is_empty() or not is_pc(id) or not bool(ch.get("inspiration", false)):
		return false
	ch.inspiration = false
	touch()
	return true


## Master roll from the 3D tray.
func master_roll(who_id: String, kind: String, dice: Array, mod: int, adv: String, reason: String, secret: bool, formula: String, manual := false) -> Dictionary:
	var e := find_entity(who_id)
	var who_type := "master"
	var who := "Master"
	if not e.is_empty():
		who = str(e.name)
		who_type = "pc" if is_pc(who_id) else "monster"
	var entry := add_roll({"who": who, "who_id": who_id, "who_type": who_type, "kind": kind, "dice": dice,
		"mod": mod, "adv": adv, "reason": reason, "secret": secret, "formula": formula, "manual": manual}, false)
	if kind == "Iniziativa" and who_id != "" and in_combat(who_id):
		set_score_for_ref(who_id, int(entry.total))
	touch()
	return entry


## A roll arriving from a player's phone.
func player_roll(char_id: String, msg: Dictionary) -> Dictionary:
	var ch := find_entity(char_id)
	if ch.is_empty():
		return {}
	var dice: Array = []
	var raw = msg.get("dice", [])
	if not (raw is Array):
		return {}
	for d in raw:
		if not (d is Dictionary) or dice.size() >= 60:
			continue
		var s := int(d.get("s", 0))
		if not Rules.DIE_SIDES.has(s):
			continue
		dice.append({"s": s, "v": clampi(int(d.get("v", 1)), 1, s), "drop": bool(d.get("drop", false))})
	if dice.is_empty():
		return {}
	var kind := str(msg.get("kind", "Libero"))
	if not Rules.KINDS.has(kind):
		kind = "Libero"
	var plus := Marks.on_roll(self, char_id, kind, msg, dice)
	var info := {"who": ch.name, "who_id": char_id, "who_type": "pc", "kind": kind, "dice": dice,
		"mod": clampi(int(msg.get("mod", 0)), -50, 50) + int(plus.n), "adv": str(msg.get("adv", "none")).left(8),
		"reason": str(msg.get("reason", "")).left(120), "secret": false,
		"formula": str(msg.get("formula", "")).left(80) + plus.text, "manual": bool(msg.get("manual", false)), "phone": true}
	# advantage paid with inspiration (the phone rolled 2d20)
	if bool(msg.get("insp", false)) and info.adv == "adv" and use_inspiration(char_id):
		info.reason = (str(info.reason) + " (ispirazione)").strip_edges()
	var req := find_request(str(msg.get("request_id", "")))
	var check := {}
	if not req.is_empty() and req.chars.has(char_id) and not req.done.has(char_id):
		info.dc = int(req.dc)
		if str(req.check) != "":
			check = find_check(str(req.quest), str(req.check))
			var q := find_quest(str(req.quest))
			info.check_hidden = bool(check.get("hidden", false)) or bool(q.get("hidden", false))
		if info.reason == "":
			info.reason = request_label(req)
	else:
		req = {}
	var entry := add_roll(info, false)
	if not req.is_empty():
		req.done.append(char_id)
		if req.type == "init":
			set_score_for_ref(char_id, int(entry.total))
			if not ai_master and str(ini().current) == "" and ini().combatants.all(func(c): return int(c.score) != Rules.NO_SCORE):
				next_turn.call_deferred()  # everybody has rolled: the first turn begins
		if not check.is_empty():
			check.attempts.append({"who": ch.name, "total": entry.total, "ok": entry.outcome == "success"})
			if entry.outcome == "success":
				if check.result != "success":
					chronicle_add("missione", "%s supera la prova di %s (CD %d)" % [ch.name, Rules.skill_name(str(check.param)) if str(check.param) != "" else str(check.kind), int(check.dc)], not bool(check.get("hidden", false)))
				check.result = "success"
			elif check.result == "":
				var all_done := true
				for cid in req.chars:
					if not req.done.has(cid):
						all_done = false
				if all_done:
					check.result = "fail"
		var all := true
		for cid in req.chars:
			if not req.done.has(cid):
				all = false
		if all:
			data.requests.erase(req)
	touch()
	return entry


# --------------------------------------------------------------- visibility
## What everyone may see about a roll. Secret rolls become a placeholder.
func public_entry(e: Dictionary) -> Dictionary:
	if bool(e.secret):
		return {"id": e.id, "time": e.time, "secret": true, "who": "Master", "text": "Il master ha tirato in segreto"}
	var who := str(e.who)
	var mod_hidden := false
	if e.who_type == "monster":
		mod_hidden = true
		var m := find_entity(str(e.who_id))
		if m.is_empty() or not shown(m):
			who = "Master"
	var p := {"id": e.id, "time": e.time, "who": who, "who_id": e.who_id if e.who_type == "pc" else "",
		"kind": e.kind, "dice": e.dice, "total": e.total, "reason": e.reason, "adv": e.adv, "nat": e.nat,
		"secret": false, "manual": bool(e.get("manual", false)), "phone": bool(e.get("phone", false)),
		"res": str(e.get("res", "")), "target": str(e.get("target", ""))}
	if mod_hidden:
		p.formula = _dice_formula(e.dice)
		p.mod_hidden = true
	else:
		p.formula = e.formula
		p.mod = e.mod
	if str(e.outcome) != "" and not bool(e.get("check_hidden", false)):
		p.outcome = e.outcome
	return p


func _dice_formula(dice: Array) -> String:
	var counts := {}
	for d in dice:
		if bool(d.drop):
			continue
		counts[int(d.s)] = int(counts.get(int(d.s), 0)) + 1
	var parts: Array = []
	for s in Rules.DIE_SIDES:
		if counts.has(s):
			parts.append("%dd%d" % [counts[s], s])
	return " + ".join(parts)


func _public_log() -> Array:
	var out: Array = []
	var lg: Array = data.get("log", [])
	var start := maxi(0, lg.size() - VIEW_LOG)
	for i in range(lg.size() - 1, start - 1, -1):
		out.append(public_entry(lg[i]))
	return out


func _public_init(char_id: String) -> Dictionary:
	var order: Array = []
	var hidden_turn := false
	var cur := str(ini().current)
	for c in ini().combatants:
		var e := find_entity(c.ref)
		if e.is_empty():
			continue
		if c.type == "monster" and not shown(e):
			if c.id == cur:
				hidden_turn = true
			continue
		var item := {"name": e.name, "kind": c.type, "current": c.id == cur, "me": c.ref == char_id,
			"status": status_of(e), "img": Art.key_for(e, c.type), "cond": str(e.get("conditions", ""))}
		if c.type == "pc":
			item.death = death_info(e)
		if c.ref == char_id and int(c.score) != Rules.NO_SCORE:
			item.score = c.score
		order.append(item)
	return {"active": bool(ini().active), "round": int(ini().round), "order": order, "hidden_turn": hidden_turn,
		"clock": clock_view(char_id)}


func _public_quests() -> Array:
	var out: Array = []
	for q in data.get("quests", []):
		if bool(q.hidden):
			continue
		var checks: Array = []
		for c in q.checks:
			if bool(c.hidden):
				continue
			var target := ""
			if str(c.target) != "":
				target = str(find_entity(str(c.target)).get("name", ""))
			checks.append({"label": Rules.check_label(str(c.kind), str(c.param)), "result": c.result, "target": target})
		out.append({"id": q.id, "title": q.title, "desc": q.desc, "status": q.status, "checks": checks})
	return out


func _party() -> Array:
	var out: Array = []
	for c in characters():
		out.append({"id": c.id, "name": c.name, "cls": c.cls, "race": c.race, "level": c.level,
			"status": status_of(c), "death": death_info(c), "online": online_chars.has(c.id), "img": Art.key_for(c, "pc")})
	return out


## A monster the players know about: revealed by the master and, on a map with
## limited sight, already seen by somebody.
func shown(m: Dictionary) -> bool:
	return bool(m.get("revealed", false)) and MapLight.known(self, str(m.id))


func _public_monsters() -> Array:
	var out: Array = []
	for m in monsters():
		if shown(m):
			out.append({"id": m.id, "name": m.name, "kind": m.kind, "status": status_of(m), "conditions": str(m.get("conditions", ""))})
	return out


func player_view(char_id: String) -> Dictionary:
	var me := find_entity(char_id) if is_pc(char_id) else {}
	var reqs: Array = []
	if not me.is_empty():
		for r in pending_for(char_id):
			reqs.append({"id": r.id, "type": r.type, "param": r.param, "label": request_label(r), "reason": r.reason})
	return {
		"campaign": data.get("name", ""), "session": int(data.get("session", 1)),
		"me": _me_view(me) if not me.is_empty() else null,
		"party": _party(), "monsters": _public_monsters(), "init": _public_init(char_id),
		"quests": _public_quests(), "log": _public_log(), "requests": reqs,
		"chronicle": _public_chronicle(), "xp_total": int(data.get("xp_total", 0)),
		"map": _public_map(char_id), "sheet_locked": sheet_locked and not fresh_pcs.has(char_id),
		"me_img": Art.key_for(me, "pc") if not me.is_empty() else "",
		"turn": Actions.phone_turn(self, char_id) if not me.is_empty() else {},
		"react": Reactions.view(self, char_id) if not me.is_empty() else {},
		"sheets": Papers.for_player(self, char_id) if not me.is_empty() else [],
		"chat": Papers.for_phone(self, char_id) if not me.is_empty() and not ai_master else null,
		"ai": {"feed": ai_feed.slice(maxi(0, ai_feed.size() - 8)), "busy": ai_busy, "reading": ai_reading, "lobby": ai_lobby, "gather": ai_gather,
			"secrets": ai_secrets.get(char_id, []), "fallen": fallen(me), "death_turn": ai_death != "" and ai_death == char_id} if ai_master else null,
	}


func _me_view(me: Dictionary) -> Dictionary:
	var v := me.duplicate(true)
	v.resources = Rules.resources(me)
	v.progress = progress_view(me)
	return v


func screen_view() -> Dictionary:
	return {
		"map": _public_map(""),
		"campaign": data.get("name", ""), "session": int(data.get("session", 1)),
		"party": _party(), "monsters": _public_monsters(), "init": _public_init(""),
		"quests": _public_quests(), "log": _public_log(),
		"chronicle": _public_chronicle().slice(-6),
		"reading": data.get("viaggio_lettura", {}), "sheet": Papers.for_screen(self),
	}


func char_choices(token: String) -> Array:
	var out: Array = []
	for c in characters():
		var taken := false
		for t in char_claimed_by(c.id):
			if t != token and online_chars.has(c.id):
				taken = true
		out.append({"id": c.id, "name": c.name, "cls": c.cls, "level": c.level, "player": c.player, "taken": taken, "dead": is_dead(c),
			"img": Art.key_for(c, "pc")})
	return out


# ---------------------------------------------------------------- battle maps
func find_map(id: String) -> Dictionary:
	for mp in data.get("maps", []):
		if mp.id == id:
			return mp
	return {}


static func map_path(file: String) -> String:
	return "%s/%s.jpg" % [MAP_DIR, file]


## Number of whole squares across and down.
static func map_size(mp: Dictionary) -> Vector2i:
	var c := maxf(4.0, float(mp.cell))
	return Vector2i(maxi(1, int((float(mp.w) - fposmod(float(mp.ox), c)) / c)),
		maxi(1, int((float(mp.h) - fposmod(float(mp.oy), c)) / c)))


## Saves the picture and adds the map. The grid is detected when possible,
## otherwise 20 squares across is assumed (the master can fix it).
func add_map(map_name: String, img: Image) -> Dictionary:
	if img == null or img.is_empty():
		return {}
	img = img.duplicate()
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	var big := maxi(img.get_width(), img.get_height())
	if big > MAP_MAX_SIDE:
		var f := float(MAP_MAX_SIDE) / big
		img.resize(int(img.get_width() * f), int(img.get_height() * f), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(MAP_DIR)
	var file := "map_%d_%05d" % [int(Time.get_unix_time_from_system()), rng.randi() % 100000]
	if img.save_jpg(map_path(file), 0.9) != OK:
		return {}
	var g := MapGrid.detect(img)
	var mp := {"id": new_id("map"), "name": map_name.strip_edges().left(60), "file": file,
		"w": img.get_width(), "h": img.get_height(),
		"cell": float(g.get("cell", img.get_width() / 20.0)), "ox": float(g.get("ox", 0.0)), "oy": float(g.get("oy", 0.0)),
		"grid": true, "tokens": [], "auto_grid": not g.is_empty()}
	if str(data.get("vision", "")) != "" and not ai_master:
		mp["vision"] = str(data.vision)  # same choice as on the last map
	if mp.name == "":
		mp.name = "Mappa"
	data.maps.append(mp)
	touch()
	return mp


func update_map(id: String, fields: Dictionary) -> void:
	var mp := find_map(id)
	if mp.is_empty():
		return
	if fields.has("name"):
		mp.name = str(fields.name).strip_edges().left(60)
	for k in ["cell", "ox", "oy"]:
		if fields.has(k):
			mp[k] = float(fields[k])
	mp.cell = clampf(mp.cell, 4.0, float(maxi(int(mp.w), int(mp.h))))
	if fields.has("grid"):
		mp.grid = bool(fields.grid)
	# squares may have changed: keep every piece on the board
	var n := map_size(mp)
	for t in mp.tokens:
		var s := MapPiece.space(find_entity(str(t.ref)))
		t.x = clampi(int(t.x), 0, maxi(0, n.x - s))
		t.y = clampi(int(t.y), 0, maxi(0, n.y - s))
	touch()


func delete_map(id: String) -> void:
	var mp := find_map(id)
	if mp.is_empty():
		return
	data.maps = data.maps.filter(func(m): return m.id != id)
	data.ink.erase(id)
	if data.map_active == id:
		data.map_active = ""
	# the picture may be shared with a copy of this campaign
	var used := false
	for c in list_campaigns():
		if c.id != data.id and FileAccess.get_file_as_string(campaign_path(c.id)).contains(str(mp.file)):
			used = true
	if not used:
		DirAccess.remove_absolute(map_path(mp.file))
	touch()


func set_map_active(id: String) -> void:
	data.map_active = id if not find_map(id).is_empty() else ""
	touch()


## Limited sight and light of a map: {vision, ambient}. The kind of sight is
## remembered for the maps added later.
func set_vision(map_id: String, fields: Dictionary) -> void:
	var mp := find_map(map_id)
	if mp.is_empty():
		return
	for k in ["vision", "ambient"]:
		if fields.has(k):
			mp[k] = str(fields[k])
	if fields.has("vision"):
		data["vision"] = mp.vision
	touch()


## The players' maps go back to black, except what the characters see now.
func forget_map(map_id: String) -> void:
	var mp := find_map(map_id)
	if not mp.is_empty():
		mp["seen"] = {}
		mp["met"] = []
		touch()


## Every monster on the map may be seen from now on; with limited sight each
## one still waits for a character to come across it.
func reveal_on_map(map_id: String) -> int:
	var n := 0
	for t in find_map(map_id).get("tokens", []):
		var m := find_entity(str(t.ref))
		if not m.is_empty() and not is_pc(str(t.ref)) and not bool(m.get("revealed", false)):
			m.revealed = true
			n += 1
	if n > 0:
		touch()
	return n


## The light a creature carries (MapLight.CARRIED); "" puts it out.
func set_light(ref: String, kind: String) -> bool:
	var e := find_entity(ref)
	if e.is_empty() or not MapLight.CARRIED.any(func(c): return c[0] == kind):
		return false
	e["light"] = kind
	touch()
	return true


func token_at(mp: Dictionary, x: int, y: int) -> Dictionary:
	for t in mp.tokens:
		if not find_entity(t.ref).is_empty() and MapPiece.rect(self, t).has_point(Vector2i(x, y)):
			return t
	return {}


## Squares taken by the other pieces of a map.
func _others(mp: Dictionary, ref: String) -> Array:
	return mp.tokens.filter(func(t): return t.ref != ref and not find_entity(t.ref).is_empty()).map(func(t): return MapPiece.rect(self, t))


## Whether a piece can stand on those squares: on the board, off the walls and
## off the other pieces.
static func _fits(mp: Dictionary, r: Rect2i, others: Array) -> bool:
	if not Rect2i(Vector2i.ZERO, map_size(mp)).encloses(r) or others.any(func(o): return o.intersects(r)):
		return false
	var shut := MapSight.squares(mp, "blocked")
	return shut.is_empty() or not MapPiece.cells(r).any(func(q): return shut.has(q))


## Changes how many squares a side a creature takes. On the maps where it no
## longer fits it moves to the nearest free place; false when a map has none.
func set_space(ref: String, s: int) -> bool:
	var e := find_entity(ref)
	s = clampi(s, 1, 4)
	if e.is_empty() or s == MapPiece.space(e):
		return not e.is_empty()
	var was := MapPiece.space(e)
	e["space"] = s
	var moves: Array = []
	for mp in data.get("maps", []):
		for t in mp.tokens:
			if t.ref != ref or _fits(mp, MapPiece.rect(self, t), _others(mp, ref)):
				continue
			var p := free_square(str(mp.id), int(t.x), int(t.y), ref)
			if p.x < 0:
				e["space"] = was
				return false
			moves.append([t, p])
	for m in moves:
		m[0].x = m[1].x
		m[0].y = m[1].y
	touch()
	return true


## Puts (or moves) the piece of a character/monster on square x, y (the
## top-left one of a big piece). Like checkers: one piece per square. Returns
## false if it can't go there.
func place_token(map_id: String, ref: String, x: int, y: int) -> bool:
	var mp := find_map(map_id)
	if mp.is_empty() or find_entity(ref).is_empty():
		return false
	var s := MapPiece.space(find_entity(ref))
	if not _fits(mp, Rect2i(x, y, s, s), _others(mp, ref)):
		return false
	for t in mp.tokens:
		if t.ref == ref:
			t.x = x
			t.y = y
			touch()
			return true
	mp.tokens.append({"ref": ref, "x": x, "y": y})
	touch()
	return true


## First free place nearest to (x, y) for a piece (one square without `ref`), or
## Vector2i(-1, -1) if the board is full.
func free_square(map_id: String, x: int, y: int, ref := "") -> Vector2i:
	var mp := find_map(map_id)
	if mp.is_empty():
		return Vector2i(-1, -1)
	var n := map_size(mp)
	var s := MapPiece.space(find_entity(ref))
	var others := _others(mp, ref)
	x = clampi(x, 0, maxi(0, n.x - s))
	y = clampi(y, 0, maxi(0, n.y - s))
	for r in range(0, maxi(n.x, n.y)):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				if _fits(mp, Rect2i(x + dx, y + dy, s, s), others):
					return Vector2i(x + dx, y + dy)
	return Vector2i(-1, -1)


func remove_token(map_id: String, ref: String) -> void:
	var mp := find_map(map_id)
	if mp.is_empty():
		return
	mp.tokens = mp.tokens.filter(func(t): return t.ref != ref)
	touch()


## Squares of a piece on the map in play; at (-1, -1) when it is not there.
func map_rect(ref: String) -> Rect2i:
	for t in find_map(str(data.get("map_active", ""))).get("tokens", []):
		if t.ref == ref:
			return MapPiece.rect(self, t)
	return Rect2i(-1, -1, 1, 1)


## Its (top-left) square, or (-1, -1).
func map_pos(ref: String) -> Vector2i:
	return map_rect(ref).position


## Distance in metres between two pieces on the map in play (PHB 2024: every
## square, diagonals too, is 1.5 m; big creatures count from their nearest
## square), or -1 when one is not on the map.
func map_dist_m(a: String, b: String) -> float:
	var ra := map_rect(a)
	var rb := map_rect(b)
	if ra.position.x < 0 or rb.position.x < 0:
		return -1.0
	return 1.5 * MapPiece.gap(ra, rb)


## Cover of b against a on the map in play (0 when one is not on it).
func map_cover(a: String, b: String) -> int:
	var ra := map_rect(a)
	var rb := map_rect(b)
	return 0 if ra.position.x < 0 or rb.position.x < 0 else MapPiece.cover(find_map(str(data.get("map_active", ""))), ra, rb)


## No wall between two pieces (true when one is not on the map).
func sees(a: String, b: String) -> bool:
	return map_cover(a, b) != MapSight.TOTAL


## Squares a creature may move in one turn: its speed, 0 when grappled,
## restrained or incapacitated, 1.5 m less per exhaustion level (PHB 2024).
func speed_squares(e: Dictionary) -> int:
	for c in ["Afferrato", "Trattenuto"] + INCAPACITATING:
		if Actions.has_cond(e, c):
			return 0
	if Zones.slowed(self, str(e.get("id", ""))):
		@warning_ignore("integer_division")
		return Marks.speed(self, str(e.id), maxi(0, int(float(e.get("speed", 9)) / 1.5) - Rules.exhaustion(e))) / 2
	return Marks.speed(self, str(e.get("id", "")), maxi(0, int(float(e.get("speed", 9)) / 1.5) - Rules.exhaustion(e)))


static func _sq_key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


## Difficult terrain (PHB): every square of it costs one extra square of
## movement. Kept per map as "x,y" keys.
## Walls and props of a drawn scene: nobody stands or walks there.
static func is_blocked(mp: Dictionary, x: int, y: int) -> bool:
	return mp.get("blocked", []).has(_sq_key(x, y))


static func is_difficult(mp: Dictionary, x: int, y: int) -> bool:
	return mp.get("difficult", []).has(_sq_key(x, y))


## Kinds of ground the master paints: "wall" stops everything, "low" gives
## half cover and stops walking, "tall" (trees, pillars) the same with three
## quarters, "gap" (chasm, deep water) only stops walking, "difficult" costs
## double, "" clears. "torch" and "blaze" put a fixed light on the square and
## leave the ground as it is. "door", "lock" and "secret" are the doors of
## MapDoor, painted shut.
func set_terrain(map_id: String, x: int, y: int, kind: String) -> void:
	var mp := find_map(map_id)
	if mp.is_empty():
		return
	var n := map_size(mp)
	if x < 0 or y < 0 or x >= n.x or y >= n.y:
		return
	var k := _sq_key(x, y)
	if kind in ["torch", "blaze", ""]:
		var had: Array = mp.get("lights", [])
		var ls := had.filter(func(l): return int(l.x) != x or int(l.y) != y)
		if kind != "":
			ls.append({"x": x, "y": y, "b": 4 if kind == "torch" else 8, "d": 4 if kind == "torch" else 8})
		if ls.size() != had.size() or kind != "":
			mp["lights"] = ls
			touch()
		if kind != "":
			return
	var into: Array = {"wall": ["blocked", "walls"], "low": ["blocked", "low"],
		"tall": ["blocked", "tall"], "gap": ["blocked"], "difficult": ["difficult"]}.get(kind, [])
	var changed_any := false
	var doors: Dictionary = mp.get("doors", {})
	var door := str(MapDoor.KINDS.get(kind, ""))
	if door != str(doors.get(k, "")):
		changed_any = true
		if door != "":
			doors[k] = door
		else:
			doors.erase(k)
		mp["doors"] = doors
	if door != "":
		into = ["blocked", "walls"]
	for key in ["blocked", "walls", "low", "tall", "difficult"]:
		var l: Array = mp.get(key, [])
		if l.has(k) == into.has(key):
			continue
		changed_any = true
		if into.has(key):
			l.append(k)
		else:
			l.erase(k)
		mp[key] = l
	if changed_any:
		touch()


## Cheapest way in squares (diagonals cost 1, difficult squares 2), around
## walls and props; a straight line on a map without them. -1: no way there.
## s = squares a side of the creature (MapPiece).
static func path_cost(mp: Dictionary, from: Vector2i, to: Vector2i, s := 1) -> int:
	if mp.get("blocked", []).is_empty():
		var hard: Dictionary = MapPiece.ground(mp, s).hard
		var p := from
		var cost := 0
		while p != to:
			p += Vector2i(signi(to.x - p.x), signi(to.y - p.y))
			cost += 2 if hard.has(p) else 1
		return cost
	return int(_spread(mp, from, 1 << 20, to, s).get(to, -1))


## Every square within `left` squares of movement: {square: cost}. Stops as
## soon as `to` is settled.
static func _spread(mp: Dictionary, from: Vector2i, left: int, to := Vector2i(-1, -1), s := 1) -> Dictionary:
	var n := map_size(mp) - Vector2i.ONE * (s - 1)
	var g := MapPiece.ground(mp, s)
	var best := {from: 0}
	var rings := {0: [from]}  # squares waiting, by cost
	var cost := 0
	var last := 0
	while cost <= last:
		for p in rings.get(cost, []):
			if int(best[p]) != cost:
				continue
			if p == to:
				return best
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var q: Vector2i = p + Vector2i(dx, dy)
					if q == p or q.x < 0 or q.y < 0 or q.x >= n.x or q.y >= n.y:
						continue
					var pay := MapPiece.step(g, p, q, s)
					var c: int = cost + pay
					if pay > 0 and c <= left and c < int(best.get(q, 1 << 30)):
						best[q] = c
						if not rings.has(c):
							rings[c] = []
						rings[c].append(q)
						last = maxi(last, c)
		cost += 1
	return best


## Per-turn flags of the fight: "dash", "disengage", "reacted".
func turn_flag(key: String, ref: String) -> bool:
	return bool(ini().get(key, {}).get(ref, false))


func set_turn_flag(key: String, ref: String) -> void:
	var d: Dictionary = ini().get(key, {})
	d[ref] = true
	ini()[key] = d


## Squares of movement left this turn (Scatto doubles the speed).
func move_left(ref: String) -> int:
	var allow := speed_squares(find_entity(ref)) * (2 if turn_flag("dash", ref) else 1)
	return maxi(0, allow - int(ini().get("moved", {}).get(ref, 0)))


## Squares ("x,y") a character can still walk to this turn, by the same rule
## as player_move; empty outside its own turn. Hidden monsters are not left
## out: a hole in the list would give them away.
func move_reach(ref: String) -> Array:
	var mp := find_map(str(data.get("map_active", "")))
	var p0 := map_pos(ref)
	if mp.is_empty() or p0.x < 0 or not _fighting(ref) or str(current_combatant().get("ref", "")) != ref:
		return []
	var me := find_entity(ref)
	if ai_master and fallen(me) != "":
		return []
	var jump := float(ini().get("tele", {}).get(ref, 0.0))
	if jump > 0.0:
		return _landing(mp, p0, MapPiece.space(me), int(jump / 1.5))
	@warning_ignore("integer_division")
	var left := move_left(ref) / (2 if Actions.has_cond(me, "Prono") else 1)
	var s := MapPiece.space(me)
	var n := map_size(mp) - Vector2i.ONE * (s - 1)
	var out: Array = []
	if mp.get("blocked", []).is_empty():
		for y in range(maxi(0, p0.y - left), mini(n.y, p0.y + left + 1)):
			for x in range(maxi(0, p0.x - left), mini(n.x, p0.x + left + 1)):
				if Vector2i(x, y) != p0 and path_cost(mp, p0, Vector2i(x, y), s) <= left:
					out.append(_sq_key(x, y))
		return out
	var best := _spread(mp, p0, left, Vector2i(-1, -1), s)
	best.erase(p0)
	var shut: Dictionary = MapPiece.ground(mp, s).shut
	for q in best:
		if not shut.has(q):  # a big creature squeezes through, but does not stop there
			out.append(_sq_key(q.x, q.y))
	return out


## Free squares within a jump that ignores what is in between.
func _landing(mp: Dictionary, p0: Vector2i, s: int, far: int) -> Array:
	var n := map_size(mp)
	var out: Array = []
	for y in range(maxi(0, p0.y - far), mini(n.y, p0.y + far + 1)):
		for x in range(maxi(0, p0.x - far), mini(n.x, p0.x + far + 1)):
			if Vector2i(x, y) != p0 and _fits(mp, Rect2i(x, y, s, s), []):
				out.append(_sq_key(x, y))
	return out


func _spend_move(ref: String, sq: int) -> void:
	var moved: Dictionary = ini().get("moved", {})
	moved[ref] = int(moved.get(ref, 0)) + sq
	ini()["moved"] = moved


func _fighting(ref: String) -> bool:
	if not bool(ini().active):
		return false
	for c in ini().combatants:
		if str(c.ref) == ref:
			return true
	return false


## A player moves their own piece on the map they are shown. "" = done.
## In a fight: only on their own turn and as far as their movement allows
## (difficult terrain and crawling while prone cost double), and leaving an
## enemy's reach provokes its attack of opportunity.
func player_move(char_id: String, x: int, y: int) -> String:
	char_id = hand(char_id)
	var mp := find_map(str(data.get("map_active", "")))
	if mp.is_empty():
		return "Nessuna mappa in gioco"
	var from := map_pos(char_id)
	if from.x < 0:
		return "La tua pedina non è sulla mappa"
	var me := find_entity(char_id)
	if ai_master and fallen(me) != "":
		return "Sei a terra: non puoi muoverti"
	var prone := Actions.has_cond(me, "Prono")
	var s := MapPiece.space(me)
	var view := MapLight.codes(self, char_id)
	var there := Rect2i(x, y, s, s)
	if MapPiece.cells(there).any(func(q): return MapLight.code_at(mp, view, q.x, q.y) == MapLight.NEVER):
		return "Non hai ancora visto quella casella: avvicinati un po' alla volta"
	var jump := float(ini().get("tele", {}).get(char_id, 0.0))
	if jump > 0.0 and MapPiece.gap(Rect2i(from, there.size), there) * 1.5 <= jump + 0.01:
		if not _fits(mp, there, []) or not place_token(mp.id, char_id, x, y):
			return "Lì non puoi apparire: scegli una casella libera"
		ini().tele.erase(char_id)
		_crossed(char_id, from, true)
		touch()
		return ""
	if not _fits(mp, there, []):
		return "Lì c'è un ostacolo: scegli una casella libera" if s == 1 else "Lì non ci stai: ti servono %d × %d caselle libere" % [s, s]
	var cost := path_cost(mp, from, Vector2i(x, y), s)
	if cost < 0:
		return "Non c'è un passaggio per arrivare lì"
	cost *= 2 if prone else 1
	var fighting := _fighting(char_id)
	if fighting:
		if str(current_combatant().get("ref", "")) != char_id:
			return "Non è il tuo turno: aspetta per muoverti"
		var left := move_left(char_id)
		if cost > left:
			return "Troppo lontano: ti restano %s m di movimento%s" % [_m(1.5 * left), " (da prono strisci: rialzati prima)" if prone else ""]
	if not place_token(mp.id, char_id, x, y):
		return "Casella occupata"
	if fighting:
		_spend_move(char_id, cost)
		touch()
		_opportunity_attacks(char_id, from)
	_crossed(char_id, from)
	return ""


## Tells what the areas on the map did to a creature that moved.
func _crossed(ref: String, from: Vector2i, jump := false) -> void:
	var lines := Zones.walked(self, ref, from, jump)
	if not lines.is_empty():
		touch()
		map_event.emit("Area sulla mappa", Actions.public_lines(self, lines))


## First melee attack of a creature: a character's weapon ({} when none), a
## monster's attack from its notes or a plain one sized on its hit points.
func melee_action(ref: String) -> Dictionary:
	for a in Actions.list_for(self, ref):
		if str(a.get("mode", "")) == "attack" and not bool(a.get("ranged", false)) and str(a.get("group", "")) != "Personalizzata":
			return a
	return {} if is_pc(ref) else MonsterAI.fallback_attack(find_entity(ref))


## Reach in squares: 2 with a reach weapon, otherwise 1.
func reach_squares(ref: String) -> int:
	var a := melee_action(ref)
	return 2 if not a.is_empty() and Actions.is_reach(a) else 1


## PHB: a character leaving the reach of a monster that can still react takes
## one attack from it, unless they took the Disimpegno action this turn.
func _opportunity_attacks(ref: String, from: Vector2i) -> void:
	if side(ref) != "pc":
		Reactions.leaves(self, ref, from)
		return
	if turn_flag("disengage", ref):
		return
	var mp := find_map(str(data.get("map_active", "")))
	var to := map_rect(ref)
	var was := Rect2i(from, to.size)
	for tok in mp.get("tokens", []).duplicate():
		var oref := str(tok.ref)
		var o := find_entity(oref)
		if o.is_empty() or friends(oref, ref) or int(o.get("hp", 0)) <= 0 or not _fighting(oref) or turn_flag("reacted", oref) or not Marks.can_react(self, oref):
			continue
		var free := true
		for c in INCAPACITATING:
			if Actions.has_cond(o, c):
				free = false
		if not free:
			continue
		var r := reach_squares(oref)
		var p := MapPiece.rect(self, tok)
		if MapPiece.gap(p, was) > r or MapPiece.gap(p, to) <= r:
			continue
		if MapPiece.cover(mp, p, was) == MapSight.TOTAL:
			continue  # a wall between them
		var a := melee_action(oref)
		if a.is_empty():
			continue
		a = a.duplicate()
		a["times"] = 1
		var foe := str(o.name)
		Reactions.act(self, oref, a, [ref], {"adv": "auto", "opportunity": true}, func(res):
			if bool(res.get("ok", false)):
				map_event.emit("Attacco di opportunità",
					["%s si allontana da %s: attacco di opportunità." % [find_entity(ref).get("name", "?"), foe]] + Actions.public_lines(self, res.lines)))


## Movement actions of a turn (PHB): Scatto (Dash) doubles this turn's
## movement, Disimpegno (Disengage) avoids attacks of opportunity, Rialzati
## (stand up from prone) costs half the speed. Returns {ok, error, line}.
func maneuver(ref: String, kind: String) -> Dictionary:
	ref = hand(ref)
	var e := find_entity(ref)
	if e.is_empty():
		return {"ok": false, "error": "Personaggio non trovato"}
	var fighting := _fighting(ref)
	if fighting and str(current_combatant().get("ref", "")) != ref:
		return {"ok": false, "error": "Non è il tuo turno"}
	match kind:
		"dash", "disengage":
			if not fighting:
				return {"ok": false, "error": "Serve solo in combattimento"}
			if turn_flag(kind, ref):
				return {"ok": false, "error": "Già fatto in questo turno"}
			# Scatto and Disimpegno take the action; the rogue (Azione scaltra)
			# and the monk (Passo del vento) may use the bonus action instead
			var ec := Actions.economy(self, ref)
			var cost := "action" if not ec.action else ""
			# whoever may do it with the bonus action keeps the action for the rest
			if not ec.bonus and (Actions._has_cls(e, ["ladr", "rogue", "monac", "monk"], 2) or (kind == "dash" and Marks.of(self, ref).any(func(m): return bool(m.get("quick", false))))):
				cost = "bonus"
			if cost == "":
				return {"ok": false, "error": "Hai già usato la tua azione in questo turno"}
			Actions.spend(self, ref, cost)
			set_turn_flag(kind, ref)
			touch()
			if kind == "dash":
				return {"ok": true, "line": "%s usa l'azione Scatto: ora ha %s m di movimento." % [e.name, _m(1.5 * move_left(ref))]}
			return {"ok": true, "line": "%s usa l'azione Disimpegno: si allontana senza subire attacchi di opportunità." % e.name}
		"stand":
			if not Actions.has_cond(e, "Prono"):
				return {"ok": false, "error": "Non sei a terra"}
			if fighting:
				var cost := ceili(speed_squares(e) / 2.0)
				if speed_squares(e) == 0 or cost > move_left(ref):
					return {"ok": false, "error": "Non ti resta abbastanza movimento per rialzarti"}
				_spend_move(ref, cost)
			toggle_condition(ref, "Prono")
			return {"ok": true, "line": "%s si rialza (costa metà del movimento)." % e.name}
	return {"ok": false, "error": "Azione sconosciuta"}


## Cheapest walk from a creature to every square of the map in play:
## Vector2i -> [cost, previous square]. Walls and enemies stop it; it may
## squeeze past its own side (one extra square) but not stop there. Squares
## where it cannot stop have a third value. For a big creature the squares are
## the top-left ones.
func walk_map(ref: String) -> Dictionary:
	var mp := find_map(str(data.get("map_active", "")))
	var from := map_pos(ref)
	if mp.is_empty() or from.x < 0:
		return {}
	var s := map_rect(ref).size.x
	var n := map_size(mp) - Vector2i.ONE * (s - 1)
	var pals := {}
	var walls := {}
	for t in mp.tokens:
		if t.ref != ref:
			var r := MapPiece.rect(self, t)
			for q in MapPiece.cells(Rect2i(r.position - Vector2i.ONE * (s - 1), r.size + Vector2i.ONE * (s - 1))):
				(pals if friends(str(t.ref), ref) else walls)[q] = true
	var g := MapPiece.ground(mp, s)
	var best := {from: [0, from]}
	var rings := {0: [from]}  # squares waiting, by cost
	var cost := 0
	var last := 0
	while cost <= last:
		for p in rings.get(cost, []):
			if int(best[p][0]) != cost:
				continue
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var q: Vector2i = p + Vector2i(dx, dy)
					if q == p or q.x < 0 or q.y < 0 or q.x >= n.x or q.y >= n.y or walls.has(q):
						continue
					var pay := MapPiece.step(g, p, q, s)
					if pay == 0:
						continue
					var c := cost + (maxi(2, pay) if pals.has(q) else pay)
					if not best.has(q) or c < int(best[q][0]):
						best[q] = [c, p]
						if not rings.has(c):
							rings[c] = []
						rings[c].append(q)
						last = maxi(last, c)
		cost += 1
	for q in best:
		if q != from and (pals.has(q) or g.tight.has(q)):
			best[q].append(true)  # can be crossed, not a place to stop
	return best


## The free square within `want` squares of the target, with no wall between
## (unless `blind`), that costs least to walk to; (-1, -1) when there is none.
## s = squares a side of who is walking.
func _walk_goal(tid: String, want: int, walk: Dictionary, s: int, blind := false) -> Vector2i:
	var mp := find_map(str(data.get("map_active", "")))
	var t := map_rect(tid)
	var goal := Vector2i(-1, -1)
	var goal_s := INF
	for q in walk:
		var r := Rect2i(q, Vector2i.ONE * s)
		if walk[q].size() > 2 or MapPiece.gap(r, t) > want:
			continue
		var score := int(walk[q][0]) * 10.0 + (MapPiece.center(r) - MapPiece.center(t)).length()
		if score < goal_s and (blind or MapPiece.cover(mp, r, t) != MapSight.TOTAL):
			goal_s = score
			goal = q
	return goal


## Squares of movement a creature needs to get within `want` of a target, or
## -1 when every way or every place around it is taken.
func walk_cost(ref: String, tid: String, want: int, walk := {}) -> int:
	if walk.is_empty():
		walk = walk_map(ref)
	var goal := _walk_goal(tid, want, walk, map_rect(ref).size.x)
	return -1 if goal.x < 0 else int(walk[goal][0])


## Moves a monster toward a target by the cheapest way until it is within
## `want` squares or its movement runs out. When every place around the
## target is taken it gets as close as it can.
## Returns the squares of movement spent.
func monster_approach(ref: String, tid: String, want: int) -> int:
	var mp := find_map(str(data.get("map_active", "")))
	var me := map_rect(ref)
	var p := me.position
	var t := map_rect(tid)
	if mp.is_empty() or p.x < 0 or t.position.x < 0:
		return 0
	var now_d := MapPiece.gap(me, t)
	if now_d <= want and MapPiece.cover(mp, me, t) != MapSight.TOTAL:
		return 0
	var left := move_left(ref) if _fighting(ref) else speed_squares(find_entity(ref))
	var walk := walk_map(ref)
	var goal := p
	for w in [want] + range(want, now_d):
		var g := _walk_goal(tid, w, walk, me.size.x, w != want or goal != p)
		if g.x >= 0:
			goal = g
			break
	# back along the way to the farthest square it can pay for and stand on
	while goal != p and (int(walk[goal][0]) > left or walk[goal].size() > 2):
		goal = walk[goal][1]
	if goal == p:
		return 0
	var spent := int(walk[goal][0])
	place_token(mp.id, ref, goal.x, goal.y)
	if _fighting(ref):
		_spend_move(ref, spent)
	touch()
	if _fighting(ref):
		_opportunity_attacks(ref, p)
	_crossed(ref, p)
	return spent


## The master drags a monster on the map: on its own turn it moves as in the
## fight, otherwise it is only being put somewhere else.
func drag_token(map_id: String, ref: String, x: int, y: int) -> bool:
	var from := map_pos(ref)
	if not place_token(map_id, ref, x, y):
		return false
	if not is_pc(ref) and _fighting(ref) and str(current_combatant().get("ref", "")) == ref and map_id == str(data.get("map_active", "")):
		_opportunity_attacks(ref, from)
		_crossed(ref, from)
	elif map_id == str(data.get("map_active", "")):
		_crossed(ref, from, true)
	return true


## Master helper: the monster walks toward the nearest character standing.
func monster_auto_move(ref: String) -> String:
	var e := find_entity(ref)
	if e.is_empty() or is_pc(ref) or map_pos(ref).x < 0:
		return "Il mostro non è sulla mappa in gioco"
	var best := ""
	var bd := INF
	for c in ini().combatants:
		var id := str(c.ref)
		var d := map_dist_m(ref, id)
		if d >= 0 and not friends(ref, id) and int(find_entity(id).get("hp", 0)) > 0 and d < bd:
			bd = d
			best = id
	if best == "":
		return "Nessun avversario sulla mappa"
	var spent := monster_approach(ref, best, reach_squares(ref))
	if spent == 0:
		return "%s non si sposta (già vicino o senza movimento)" % e.name
	return "%s si avvicina a %s (%s m)" % [e.name, find_entity(best).name, _m(1.5 * spent)]


static func _m(v: float) -> String:
	return ("%d" % int(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ",")


func _public_map(char_id: String) -> Variant:
	var mp := find_map(str(data.get("map_active", "")))
	if mp.is_empty():
		return null
	var cur_ref := ""
	if bool(ini().active):
		cur_ref = str(current_combatant().get("ref", ""))
	var mine := map_rect(char_id)
	var view := MapLight.codes(self, char_id)
	var played := hand(char_id) if char_id != "" else ""
	var toks: Array = []
	for t in mp.tokens:
		var e := find_entity(t.ref)
		if e.is_empty():
			continue
		var pc := is_pc(t.ref)
		var r := MapPiece.rect(self, t)
		if not pc and not (bool(e.get("revealed", false)) and MapLight.any_in_sight(mp, view, r)):
			continue
		toks.append({"ref": t.ref, "x": int(t.x), "y": int(t.y), "s": r.size.x, "name": e.name, "kind": "pc" if pc else "monster",
			"img": Art.key_for(e, "pc" if pc else "monster"), "status": status_of(e),
			"me": t.ref == played, "ally": pc or friends(str(t.ref), char_id) if char_id != "" else side(str(t.ref)) == "pc", "away": Marks.absent(self, str(t.ref)), "cur": t.ref == cur_ref,
			"cover": MapPiece.cover(mp, mine, r) if mine.position.x >= 0 else 0})
	var n := map_size(mp)
	var reach: Array = MapLight.explored(mp, view, move_reach(played)) if char_id != "" else []
	if mine.size.x > 1 and view != "":
		# a big piece needs to have seen the whole place it is going to
		reach = reach.filter(func(k):
			var q := str(k).split(",")
			return MapPiece.cells(Rect2i(int(q[0]), int(q[1]), mine.size.x, mine.size.y)).all(func(c): return MapLight.code_at(mp, view, c.x, c.y) != MapLight.NEVER))
	return {"id": mp.id, "name": str(mp.get("public_name", mp.name)), "url": "/mappa/%s.jpg" % mp.file, "w": int(mp.w), "h": int(mp.h),
		"cell": float(mp.cell), "ox": fposmod(float(mp.ox), float(mp.cell)), "oy": fposmod(float(mp.oy), float(mp.cell)),
		"cols": n.x, "rows": n.y, "grid": bool(mp.grid), "tokens": toks, "difficult": MapLight.explored(mp, view, mp.get("difficult", [])),
		"walls": MapLight.explored(mp, view, mp.get("walls", [])), "low": MapLight.explored(mp, view, mp.get("low", [])),
		"tall": MapLight.explored(mp, view, mp.get("tall", [])), "gaps": MapLight.explored(mp, view, MapSight.gaps(mp)),
		"doors": MapDoor.for_players(mp, view), "tint": MapInk.tint(self, char_id),
		"reach": reach, "zones": Zones.public(self, mp, view), "jump": float(ini().get("tele", {}).get(played, 0.0)) > 0.0,
		"fog": view, "dark": str(mp.get("ambient", "")) if view != "" else "",
		"light": str(find_entity(char_id).get("light", "")) if char_id != "" else ""}


# ---------------------------------------------------------------- csv export
func log_csv() -> String:
	var lines: Array = ["Data;Ora;Sessione;Chi;Tipo;Formula;Dadi;Modificatore;Totale;Motivo;Visibilita;CD;Esito;Dadi veri"]
	for e in data.get("log", []):
		var dice: Array = []
		for d in e.dice:
			dice.append(("d%d:%d" % [d.s, d.v]) + (" (scartato)" if d.drop else ""))
		var esito := ""
		if e.outcome == "success":
			esito = "Riuscita"
		elif e.outcome == "fail":
			esito = "Fallita"
		var row: Array = [e.get("date", ""), e.time, e.get("session", 1), e.who, e.kind, e.formula, " ".join(dice),
			e.mod, e.total, e.reason, "Segreto" if e.secret else "Pubblico", "" if int(e.dc) < 0 else str(e.dc), esito,
			"Sì" if bool(e.get("manual", false)) else ""]
		var cells: Array = []
		for c in row:
			var s := str(c).replace("\"", "\"\"")
			cells.append("\"%s\"" % s)
		lines.append(";".join(cells))
	return "\n".join(lines) + "\n"
