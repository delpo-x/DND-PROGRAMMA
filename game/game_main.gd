extends Control
## Dnd The Game: the app is the master. Same rules engine and phone pages as
## D&D Tavolo Master, plus:
##   - monsters play their own turns (MonsterAI, rule-based, offline);
##   - a local model tells the story (Narrator, Ollama on this PC);
##   - the master's voice comes from the system's text-to-speech (Voice);
##   - players talk from the phone or type on this screen;
##   - every chapter ends in a recap file (GameStory).

const SETTINGS := "user://the_game/impostazioni.json"
const FEED_KEEP := 80
## Short lines the master says right away while the narrator is still
## writing, so the table never waits in silence. They must fit any scene:
## no actions of the characters, nothing about what will happen.
const FILLERS := {
	"base": ["Mmh, vediamo...", "Interessante.", "D'accordo.", "Bene, bene...", "Lasciatemi pensare un attimo...",
		"Uhm...", "Va bene.", "Vediamo un po'.", "Ah, sentite qua.", "Bene."],
	"start": ["Mettetevi comodi.", "Bene, cominciamo.", "Prendete i dadi e ascoltate."],
	"check": ["Vediamo com'è andata...", "I dadi hanno parlato.", "Bene, vediamo."],
	"after": ["Riprendete fiato.", "Il silenzio torna, piano piano."],
	"combat": ["Attenti...", "Vediamo..."],
}

var state := GameState.new()
var net := NetServer.new()
var narrator := Narrator.new()
var voice := Voice.new()
var ambience := Ambience.new()
var story := GameStory.new()
var rng := RandomNumberGenerator.new()
var settings := {"model": Narrator.DEFAULT_MODEL, "voice": "", "voice_on": true, "ambience_on": true, "refine": true,
	"gemini_on": false, "gemini_key": "", "gemini_model": Narrator.GEMINI_MODEL, "gemini_cap": Narrator.GEMINI_CAP,
	"claude_on": true, "claude_model": Narrator.CLAUDE_MODEL, "claude_path": "",
	"player_keys": [],  # [{provider, key}] "Giocatore 1".."Giocatore 5": the Nth character's secret messages
	"providers": []}  # OpenAI-compatible narrators: [{name, url, key, model, roles, cap, on}]

var test_mode := false  # no files, no network outside this PC, no window tweaks
var llm_in_tests := false  # tests: ask the real local model too
var screenshot_path := ""
var frame := 0

# UI
var feed_box: VBoxContainer
var feed_scroll: ScrollContainer
var party_box: VBoxContainer
var combat_box: VBoxContainer
var input: LineEdit
var lbl_campaign: Label
var lbl_status: Label
var lbl_clients: Label
var chk_voice: CheckBox
var chk_ambience: CheckBox
var chk_refine: CheckBox
var _draft := ""  # the last draft: Gemini failed, gemma revises it
var _rev_hold := false  # the revised reply: the first words wait until any preamble is cut
var btn_read: Button
var btn_start: Button
var _start_event := ""  # the opening waits for Inizia (PC or phone)
var _ready_chars := {}  # char id -> true: phones that pressed Pronto
var _auto_more := 0  # replies in a row the narrator went on by itself
## Group turn: when one phone acts, the others may add their action or pass;
## the narrator then answers all of them at once. char id -> text ("" = passes).
var _gather := {}
var _gather_by := ""
var _gather_clock := 0.0
var _intro_next := ""  # the opening event, told after the introduction
var _skip_route := false  # several actions at once: the router reads only one line
const GATHER_SECONDS := 45.0  # nobody answers: the turn goes ahead anyway
const NARRATION_TOKENS := 280  # a short paragraph (the prompt asks 2-4 sentences)
const MORE_MAX := 0  # replies that go on by themselves: none, every reply ends with the players' turn
const HOW_TO_PLAY := "Come si gioca: quando il master chiede Cosa fate?, scrivete sul telefono cosa fa il vostro personaggio (oppure toccate Parla). Quando uno agisce, gli altri possono aggiungere la loro azione o premere Passo: il master risponde a tutti insieme. Le prove si tirano dal telefono quando arriva la richiesta; in combattimento ognuno agisce nel suo turno."
const INTRO_TEXT := "Prima di cominciare: presentati come master e, in 4-6 frasi semplici e chiare, spiega ai giocatori chi sono i loro personaggi e perché sono insieme, dove si trovano, cosa sta succedendo e qual è il primo problema da affrontare. Non svelare i segreti della traccia e non chiedere Cosa fate?: subito dopo comincia la storia."
const MORE_TEXT := "Continua il racconto da dove ti sei fermato, senza ripetere."
var btn_undo: Button
var _reading := false   # reading the "Da leggere" text of the chapter aloud
var _read_clock := 0.0  # time since the paragraph started
var _read_quiet := 0.0  # time the voice has been silent
var _read_min := 0.0    # time to leave a paragraph on screen without voice
var _secret_queue: Array = []  # char ids waiting for a private answer
var _secret_cid := ""
## Gemini key of a player -> its own narrator for that player's secret
## messages: they run at once, beside the story, on that player's quota.
var _side := {}
var _want_fight := ""  # monsters the router saw attacked (see _ensure_fight)
var _want_check := {}  # check the last player's action needs (see GameStory.pending_check)
var _adapting := false  # the narrator is checking the next paragraph
var _adapt_raw := ""
## The adaptation of the next paragraph, prepared while the reading is paused:
## {key: [read_pos, transcript size], full, ok}. Valid only for that key.
var _prep := {}
var _prep_key: Array = []
var modal_layer: Control
var toast_box: VBoxContainer
## Screen-reader live region (Godot 4.5): toasts and story lines are read aloud
var sr: Label

var feed: Array = []  # {who, text, kind, node}
var _live: Dictionary = {}  # entry of the reply being written
var _want_narration := false
var _feed_dirty := false
var _sync_clock := 0.0
var _last_filler := ""
var _save_clock := 0.0
var _ui_dirty := true

var _turn_key := ""
var _wait := 0.0
var _wait_call: Callable = Callable()
var _wait_max := 0.0
## Initiative asked to the phones before the first turn: seconds left
## (0 = not waiting). Who has not rolled by then rolls automatically.
var _init_wait := 0.0
var _offline_wait := 0.0  # seconds the current character has had no phone
const OFFLINE_SECONDS := 20.0
const DEATH_SECONDS := 30.0  # then the table rolls the death save by itself
const INIT_SECONDS := 40.0
var checks: Dictionary = {}  # request id -> {label, dc, chars, results: {cid: [total, outcome]}}
var _closing := false
var _chapter_prose := ""
var _camp_summary := ""  # campaign summary kept while the factions move


func _init() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--screenshot" and i + 1 < args.size():
			screenshot_path = args[i + 1]
	if screenshot_path != "":
		test_mode = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make_theme()
	sr = UI.enable_a11y(self)
	rng.randomize()
	_background()
	if test_mode:
		state.persist = false
	else:
		DisplayServer.window_set_title("Dnd The Game")
		DisplayServer.screen_set_keep_on(true)
		_load_settings()
	if test_mode or not state.load_last():
		_example_campaign()
	state.ai_master = true
	net.setup(state)
	add_child(net)
	net.start("127.0.0.1" if test_mode else "*")
	narrator.model = str(settings.model)
	narrator.persist_usage = not test_mode
	_apply_gemini()
	narrator.load_usage()
	narrator.load_prov_usage()
	add_child(narrator)
	narrator.chunk.connect(_on_chunk)
	narrator.finished.connect(_on_finished)
	narrator.status_changed.connect(func(t): lbl_status.text = t)
	voice.attach(self)
	voice.on_clip = net.broadcast_voice
	voice.setup(str(settings.voice))
	voice.enabled = bool(settings.voice_on)
	ambience.voice = voice
	ambience.enabled = bool(settings.ambience_on) and not test_mode
	add_child(ambience)
	_build_ui()
	state.changed.connect(func(): _ui_dirty = true)
	state.notice.connect(toast)
	state.map_event.connect(func(title, lines):
		add_feed(title, "\n".join(lines), "combat")
		voice.say(spoken(lines)))
	state.react_changed.connect(_on_react)
	state.turn_clock.connect(_on_turn_clock)
	state.roll_added.connect(_on_roll)
	net.clients_changed.connect(func():
		_ui_dirty = true
		if _start_event != "":
			_check_ready.call_deferred()
		if not _gather.is_empty():
			_gather_update.call_deferred())
	net.player_message.connect(toast)
	net.player_said.connect(_on_player_said)
	net.player_secret.connect(_on_player_secret)
	net.player_end_turn.connect(func(cid): _end_pc_turn(cid))
	net.player_read.connect(_on_player_read)
	net.player_pass.connect(_on_player_pass)
	net.player_joined.connect(_on_player_joined)
	net.player_death_save.connect(_on_player_death_save)
	net.player_action.connect(_on_player_action)
	_open_story()
	if screenshot_path != "":
		_demo_feed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		state.save_now()
		story.save()
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		voice.shutdown()


# ---------------------------------------------------------------- settings
func _load_settings() -> void:
	DirAccess.make_dir_recursive_absolute("user://the_game")
	if FileAccess.file_exists(SETTINGS):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
		if j is Dictionary:
			for k in j:
				settings[k] = j[k]


## Gemini for the revision: the key from the settings, or GEMINI_API_KEY.
func _apply_gemini() -> void:
	var key := str(settings.gemini_key).strip_edges()
	if key == "" and not test_mode:
		key = OS.get_environment("GEMINI_API_KEY").strip_edges()
	narrator.gemini_key = key if bool(settings.gemini_on) else ""
	narrator.gemini_model = str(settings.gemini_model).strip_edges() if str(settings.gemini_model).strip_edges() != "" else Narrator.GEMINI_MODEL
	narrator.gemini_cap = maxi(1, int(settings.gemini_cap))
	narrator.claude_on = bool(settings.claude_on) and not test_mode
	narrator.claude_model = str(settings.claude_model).strip_edges() if str(settings.claude_model).strip_edges() != "" else Narrator.CLAUDE_MODEL
	narrator.claude_path = str(settings.claude_path).strip_edges()
	narrator.claude_blocked = ""
	var provs: Array = []
	for p in provider_rows(settings.get("providers", [])):
		var pkey := str(p.key).strip_edges()
		if pkey == "" and not test_mode:
			pkey = OS.get_environment(provider_env(str(p.name))).strip_edges()
		if bool(p.on) and pkey != "":
			var q: Dictionary = p.duplicate(true)
			q.key = pkey
			provs.append(q)
	narrator.providers = provs


## The providers of the settings: the ready-made ones (Groq, NVIDIA NIM...)
## and one of your choice, with what was saved for each.
static func provider_rows(saved: Array) -> Array:
	var out: Array = []
	var presets: Array = Narrator.PROVIDER_PRESETS.duplicate(true)
	presets.append({"name": "Altro", "url": "", "model": "", "roles": ["draft", "secret"], "cap": 500})
	for pre in presets:
		var row: Dictionary = pre.duplicate(true)
		row["key"] = ""
		row["on"] = false
		for s in saved:
			if s is Dictionary and str(s.get("name", "")) == str(pre.name):
				for k in ["url", "key", "model", "roles", "cap", "on"]:
					if s.has(k):
						row[k] = s[k]
				if Narrator.RETIRED_MODELS.has(str(row.model)):
					row.model = pre.model
		out.append(row)
	return out


## Environment variable with the key of a provider: GROQ_API_KEY,
## NVIDIA_NIM_API_KEY...
static func provider_env(name: String) -> String:
	return name.to_upper().replace(" ", "_") + "_API_KEY"


func _save_settings() -> void:
	if test_mode:
		return
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings, "\t"))


func _example_campaign() -> void:
	state.new_campaign("Dnd The Game - prima avventura")
	var a := state.add_character("Aria", "Giocatore 1")
	state.update_character(a.id, {"cls": "Ladra", "race": "Elfa", "level": 3, "hp_max": 21, "hp": 21, "ac": 15,
		"ab": {"FOR": 10, "DES": 17, "COS": 13, "INT": 12, "SAG": 14, "CAR": 11},
		"saves": ["DES", "INT"], "skills": {"furtivita": 2, "percezione": 1, "acrobazia": 1, "indagare": 1},
		"attacks": [{"name": "Spada corta", "bonus": 5, "damage": "1d6+3"}, {"name": "Arco corto", "bonus": 5, "damage": "1d6+3"}]})
	var b := state.add_character("Bruno", "Giocatore 2")
	state.update_character(b.id, {"cls": "Guerriero", "race": "Nano", "level": 3, "hp_max": 31, "hp": 31, "ac": 18,
		"ab": {"FOR": 16, "DES": 12, "COS": 16, "INT": 9, "SAG": 11, "CAR": 10},
		"saves": ["FOR", "COS"], "skills": {"atletica": 1, "intimidire": 1},
		"attacks": [{"name": "Ascia da battaglia", "bonus": 5, "damage": "1d8+3"}]})
	state.add_monster({"name": "Goblin", "ac": 15, "hp": 7, "init_mod": 2, "notes": "Scimitarra +4, 1d6+2; arco corto +4, 1d6+2", "xp": 50})
	state.add_monster({"name": "Capo goblin", "ac": 17, "hp": 21, "init_mod": 1, "notes": "Multiattacco: due attacchi. Scimitarra +4, 1d6+2", "xp": 200})
	state.save_now()


func _open_story() -> void:
	story.open(state)
	UI.clear(feed_box)
	feed.clear()
	for t in story.transcript.slice(maxi(0, story.transcript.size() - 20)):
		add_feed(str(t.who), str(t.text), "master" if t.role == "assistant" else "player")
	_guess_place()
	_check_chapter()
	_start_event = ""
	if story.is_new():
		_wait_start("Benvenuti. Ognuno prema Pronto sul telefono: quando tutti sono pronti si parte. Oppure premete Inizia l'avventura qui.",
			"Inizia l'avventura. Presenta il luogo e la situazione iniziale ai personaggi.")
	elif story.transcript.is_empty():
		_wait_start("Capitolo %d. Premete Pronto sul telefono, o Inizia qui, quando siete pronti." % story.chapter,
			"Inizia il capitolo %d. Riprendi la storia da dove si era interrotta." % story.chapter)
	else:
		add_feed("Tavolo", "Bentornati al capitolo %d. Scrivete cosa fate, o premete %s." % [story.chapter,
			"Riprendi lettura" if story.reading_left() else "Continua"], "info")
		if not test_mode:
			narrator.warm_up()
	_refresh_read_btn()
	_ui_dirty = true


# ----------------------------------------------------------------------- UI
func _background() -> void:
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.13, 0.1, 0.12))
	grad.set_color(1, Color(0.03, 0.025, 0.035))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.4, 0.35)
	gt.fill_to = Vector2(1.2, 1.1)
	gt.width = 256
	gt.height = 256
	bg.texture = gt
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := UI.vbox([], 12)
	margin.add_child(root)
	# top bar
	var title := UI.lbl("DND THE GAME", 30, UI.GOLD)
	title.add_theme_font_override("font", UI.display_font())
	lbl_campaign = UI.lbl("", 20, UI.DIM)
	lbl_campaign.clip_text = true
	lbl_campaign.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_clients = UI.lbl("", 18, UI.DIM)
	chk_voice = UI.check("Voce", voice.enabled, _toggle_voice)
	chk_voice.disabled = not voice.available
	chk_voice.tooltip_text = ("Voce: " + voice.voice_name) if voice.available else "Nessuna voce di sintesi trovata su questo dispositivo"
	chk_ambience = UI.check("Ambiente", bool(settings.ambience_on), _toggle_ambience)
	chk_ambience.tooltip_text = "Suoni di sottofondo del luogo (grotta, locanda, bosco...)"
	chk_refine = UI.check("Ragiona", bool(settings.refine), _toggle_refine)
	chk_refine.tooltip_text = "Il narratore scrive una bozza e poi la ricontrolla prima di raccontare: più lento, più preciso"
	lbl_campaign.custom_minimum_size = Vector2(160, 0)
	# on a narrow window the buttons go to a second line
	root.add_child(UI.flow([title, UI.expand(lbl_campaign), lbl_clients, chk_voice, chk_ambience, chk_refine,
		UI.btn("Telefoni", _show_qr, 44), UI.btn("Campagna", _show_campaigns, 44),
		_make_undo_btn(), UI.btn("Diario", _open_diary, 44), UI.btn("Impostazioni", _show_settings, 44)], 12))
	lbl_status = UI.lbl(narrator.status, 17, UI.DIM)
	lbl_status.clip_text = true
	root.add_child(lbl_status)
	# story + side panel
	var mid := UI.hbox([], 14)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	feed_box = UI.vbox([], 14)
	feed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_scroll = UI.scroll(feed_box)
	feed_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var feed_card := UI.card(feed_scroll, Color(0.09, 0.07, 0.07, 0.92), 18)
	feed_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(feed_card)
	var side := UI.vbox([], 12)
	side.custom_minimum_size = Vector2(340, 0)
	party_box = UI.vbox([], 6)
	combat_box = UI.vbox([], 6)
	side.add_child(UI.card(UI.vbox([UI.title("Gruppo"), party_box]), UI.PANEL, 12))
	var cb := UI.card(UI.vbox([combat_box]), UI.PANEL, 12)
	side.add_child(cb)
	var side_scroll := UI.scroll(side)
	side_scroll.custom_minimum_size = Vector2(360, 0)
	side_scroll.size_flags_horizontal = Control.SIZE_FILL
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(side_scroll)
	# input
	input = UI.edit("", "Cosa fate? Scrivete qui, oppure parlate al master dal telefono")
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(0, 54)
	input.text_submitted.connect(func(_t): _send_input())
	root.add_child(UI.hbox([input, UI.color_btn("Invia", Color(0.18, 0.42, 0.25), _send_input, 54),
		UI.btn("Continua", func(): _event("Continua la storia."), 54),
		_make_start_btn(), _make_read_btn(),
		UI.color_btn("Fine capitolo", UI.WINE, _ask_close_chapter, 54)], 10))
	# overlays
	toast_box = UI.vbox([], 8)
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.position = Vector2(0, 80)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	modal_layer = Control.new()
	modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(modal_layer)


func _toggle_voice(on: bool) -> void:
	voice.enabled = on
	settings.voice_on = on
	_save_settings()
	if not on:
		voice.stop()


func _toggle_refine(on: bool) -> void:
	settings.refine = on
	_save_settings()


func _toggle_ambience(on: bool) -> void:
	settings.ambience_on = on
	_save_settings()
	ambience.set_enabled(on)


func toast(text: String) -> void:
	UI.announce(sr, text)
	var l := UI.lbl(text, 20, Color.WHITE)
	var c := UI.card(l, Color(0.25, 0.17, 0.08, 0.95), 10)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_child(c)
	toast_box.position.x = (size.x - 600) / 2.0
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(c, "modulate:a", 0.0, 0.6)
	tw.tween_callback(c.queue_free)


func _modal(title_text: String, content: Control, width := 760, on_close := Callable()) -> void:
	_close_modal()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(center)
	# the content scrolls when it is taller than the window (Impostazioni on a
	# laptop screen), so the title and Chiudi stay visible
	var vp := get_viewport_rect().size
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, mini(int(vp.y) - 230, maxi(120, int(content.get_combined_minimum_size().y) + 10)))
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	var box := UI.vbox([UI.title(title_text), sc, UI.btn("Chiudi", on_close if on_close.is_valid() else _close_modal, 48)], 14)
	box.custom_minimum_size = Vector2(mini(width, int(vp.x) - 60), 0)
	center.add_child(UI.card(box, UI.PANEL, 22))


func _close_modal() -> void:
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.clear(modal_layer)


func _show_qr() -> void:
	var url := net.base_url() + "/giocatore"
	var q := QR.encode(url)
	var border := 3
	var sc := 8
	var n := q.size + border * 2
	var img := Image.create(n * sc, n * sc, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in q.size:
		for x in q.size:
			if q.get_module(x, y):
				img.fill_rect(Rect2i((x + border) * sc, (y + border) * sc, sc, sc), Color.BLACK)
	var tex := TextureRect.new()
	tex.texture = ImageTexture.create_from_image(img)
	tex.custom_minimum_size = Vector2(300, 300)
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var u := UI.lbl(url, 20)
	u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal("Collega i telefoni", UI.vbox([tex, u,
		UI.wrap_lbl("Stessa rete Wi-Fi di questo PC: inquadrate il codice. Dal telefono scegliete il personaggio, tirate i dadi, giocate il vostro turno e parlate al master (col pulsante Parla o col microfono della tastiera)." + ("
Per il pulsante Parla il telefono passa da solo alla pagina sicura %s/giocatore: la prima volta il browser avvisa, toccate Avanzate e Procedi." % net.secure_url() if net.tls_ok else ""), 19, UI.DIM)], 12), 640)


func _show_campaigns() -> void:
	var box := UI.vbox([], 8)
	for c in state.list_campaigns():
		var cid := str(c.id)
		var label := "%s  (%d personaggi)" % [c.name, int(c.chars)]
		if cid == str(state.data.get("id", "")):
			label += "  - in gioco"
		box.add_child(UI.btn(label, func(): _load_campaign(cid), 48))
	box.add_child(UI.wrap_lbl("Le campagne sono quelle dell'app D&D Tavolo Master: preparate lì personaggi, mostri e avventura, poi giocatele qui.", 18, UI.DIM))
	box.add_child(UI.btn("Nuova avventura di prova", _new_example, 48))
	_modal("Scegli la campagna", UI.scroll(box) if box.get_child_count() > 8 else box)


func _new_example() -> void:
	state.save_now()
	story.save()
	_example_campaign()
	_close_modal()
	_open_story()


func _load_campaign(cid: String) -> void:
	state.save_now()
	story.save()
	if state.load_campaign(cid):
		_close_modal()
		_open_story()


func _open_diary() -> void:
	var p := ProjectSettings.globalize_path(story.dir)
	DirAccess.make_dir_recursive_absolute(story.dir)
	OS.shell_open(p)
	toast("Diario della campagna: " + p)


static func _text_box(text: String, placeholder: String, h := 110) -> TextEdit:
	var te := TextEdit.new()
	te.text = text
	te.placeholder_text = placeholder
	te.custom_minimum_size = Vector2(0, h)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	return te


func _show_settings() -> void:
	var model := UI.edit(str(settings.model), Narrator.DEFAULT_MODEL, Callable(), 300)
	var tone := UI.edit(str(state.data.get("tone", "")), "es. cupo, poca luce, PNG sospettosi")
	tone.max_length = StoryImport.TONE_MAX
	var pinned := _text_box("\n".join(state.data.get("pinned", [])), "es. Marta ha promesso 50 monete d'oro per la carovana", 90)
	var factions := _text_box("\n".join(state.data.get("factions", [])), "es. Goblin di Sgnacco: vogliono il sale della carovana per comprarsi i lupi", 90)
	var npcs := _text_box(state.npcs_text(), "es. Marta: amichevole, ci deve un favore", 90)
	var box := UI.vbox([UI.lbl("Tempo per la mossa", 20, UI.DIM), _clock_row(),
		UI.wrap_lbl("In combattimento ogni personaggio ha questo tempo per il suo turno. Si ferma mentre il narratore parla. Il conto si vede sui telefoni.", 17, UI.DIM),
		UI.lbl("Tono dell'avventura (lo segue in ogni risposta)", 20, UI.DIM), tone,
		UI.wrap_lbl("Una riga breve e concreta: atmosfera, ritmo, come si comportano i PNG. Vale per questa campagna.", 17, UI.DIM),
		UI.lbl("Fatti fissati (uno per riga, al massimo %d)" % GameState.PINNED_MAX, 20, UI.DIM), pinned,
		UI.wrap_lbl("Cose che devono restare vere anche dopo i riassunti: una promessa, un debito, un nome deciso al tavolo. Il narratore le legge in ogni risposta.", 17, UI.DIM),
		UI.lbl("Fazioni (una per riga: nome: cosa vuole, al massimo %d)" % GameState.FACTIONS_MAX, 20, UI.DIM), factions,
		UI.lbl("PNG e atteggiamento (uno per riga, al massimo %d)" % GameState.NPC_MAX, 20, UI.DIM), npcs,
		UI.wrap_lbl("Nome: atteggiamento (%s), nota. Il narratore li fa parlare di conseguenza e aggiorna la lista quando un PNG cambia idea sul gruppo." % ", ".join(GameState.ATTITUDES), 17, UI.DIM),
		UI.wrap_lbl("A fine capitolo il narratore scrive cosa ha fatto ogni fazione nel frattempo, e lo fa emergere nella storia con indizi.%s" % (("\nUltime mosse: " + " ".join(state.data.get("faction_moves", []))) if not state.data.get("faction_moves", []).is_empty() else ""), 17, UI.DIM),
		UI.lbl("Modello del narratore (Ollama, su questo PC)", 20, UI.DIM), model,
		UI.wrap_lbl("Più piccolo = più veloce ma racconta peggio. Provati: gemma4:e4b-it-q4_K_M (consigliato), qwen3.5:4b (più veloce), qwen2.5:7b. Per scaricarne uno: ollama pull nome", 17, UI.DIM)], 8)
	var g_on := CheckBox.new()
	g_on.text = "Revisione con Gemini (serve internet)"
	g_on.button_pressed = bool(settings.gemini_on)
	var g_key := UI.edit(str(settings.gemini_key), "chiave API di Google AI Studio (o variabile GEMINI_API_KEY)", Callable(), 300)
	g_key.secret = true
	var g_model := UI.edit(str(settings.gemini_model), Narrator.GEMINI_MODEL, Callable(), 300)
	var g_cap := UI.edit(str(int(settings.gemini_cap)), str(Narrator.GEMINI_CAP), Callable(), 120)
	box.add_child(UI.lbl("Gemini per la revisione", 20, UI.DIM))
	box.add_child(g_on)
	box.add_child(UI.hbox([UI.lbl("Chiave", 17, UI.DIM), UI.expand(g_key)], 8))
	box.add_child(UI.hbox([UI.lbl("Modello", 17, UI.DIM), UI.expand(g_model), UI.lbl("Chiamate al giorno", 17, UI.DIM), g_cap], 8))
	box.add_child(UI.wrap_lbl("Con Ragiona acceso gemma scrive la bozza e Gemini la rilegge: italiano e regole migliori. Oltre il tetto giornaliero, senza internet o se Google rifiuta, rilegge gemma come prima. La chiave resta solo su questo PC. " + narrator.cloud_text(), 17, UI.DIM))
	var c_on := CheckBox.new()
	c_on.text = "Revisione con Claude (abbonamento Claude, serve internet)"
	c_on.button_pressed = bool(settings.claude_on)
	var c_model := UI.edit(str(settings.claude_model), Narrator.CLAUDE_MODEL, Callable(), 200)
	box.add_child(UI.lbl("Claude per la revisione", 20, UI.DIM))
	box.add_child(c_on)
	box.add_child(UI.hbox([UI.lbl("Modello", 17, UI.DIM), UI.expand(c_model)], 8))
	box.add_child(UI.wrap_lbl("Gemini scrive la bozza e Claude la rilegge, con Claude Code e l'accesso del tuo abbonamento (nessuna chiave). Se Claude non risponde il master racconta la bozza. " + narrator.claude_text(), 17, UI.DIM))
	# up to five extra Gemini keys of the master, one per player slot: the
	# secret messages of the Nth character are answered with the Nth key
	var pkeys: Array = []
	box.add_child(UI.lbl("Chiavi extra per i messaggi segreti", 20, UI.DIM))
	var chars := state.characters()
	var pnames := slot_providers()
	for i in PLAYER_SLOTS:
		var slot := player_slot(i)
		var pk := UI.edit(str(slot.key), "chiave API (facoltativa)", Callable(), 260)
		pk.secret = true
		var po := UI.option(pnames, maxi(0, pnames.find(str(slot.provider))), Callable(), 170)
		var who := "Giocatore %d" % (i + 1)
		if i < chars.size():
			who += " · " + str(chars[i].get("name", ""))
		box.add_child(UI.hbox([UI.lbl(who, 17, UI.DIM), po, UI.expand(pk)], 8))
		pkeys.append([po, pk])
	box.add_child(UI.wrap_lbl("Facoltative, sono chiavi tue: per ogni giocatore scegli il provider (Groq, NVIDIA NIM, Gemini...) e metti la chiave, anche di account diversi, così ognuno ha la sua quota. Il Giocatore 1 è il primo personaggio del gruppo, il 2 il secondo e così via. Senza chiave rispondono i provider con il ruolo Segreti, poi il narratore del tavolo. I giocatori non inseriscono nulla.", 17, UI.DIM))
	# other narrators on the internet (OpenAI-compatible): router, draft and
	# secret messages, tried in this order when Gemini is not there
	var prows: Array = []
	box.add_child(UI.lbl("Altri narratori su internet (Groq, NVIDIA NIM...)", 20, UI.DIM))
	for p in provider_rows(settings.get("providers", [])):
		var on := CheckBox.new()
		on.text = "%s (%s)" % [p.name, narrator.prov_text(str(p.name))]
		on.button_pressed = bool(p.on)
		var pk := UI.edit(str(p.key), "chiave API (o variabile %s)" % provider_env(str(p.name)), Callable(), 300)
		pk.secret = true
		var pm := UI.edit(str(p.model), "modello", Callable(), 220)
		var pu := UI.edit(str(p.url), "indirizzo, es. https://api.esempio.com/v1", Callable(), 300)
		var pc := UI.edit(str(int(p.cap)), "500", Callable(), 90)
		var roles := {}
		for r in [["route", "Arbitro"], ["draft", "Bozza"], ["secret", "Segreti"]]:
			var cb := CheckBox.new()
			cb.text = r[1]
			cb.button_pressed = r[0] in p.roles
			roles[r[0]] = cb
		box.add_child(on)
		box.add_child(UI.hbox([UI.lbl("Chiave", 17, UI.DIM), UI.expand(pk)], 8))
		box.add_child(UI.hbox([UI.lbl("Modello", 17, UI.DIM), UI.expand(pm), UI.lbl("Al giorno", 17, UI.DIM), pc], 8))
		box.add_child(UI.hbox([UI.lbl("Indirizzo", 17, UI.DIM), UI.expand(pu)], 8))
		box.add_child(UI.hbox([UI.lbl("Usalo per", 17, UI.DIM), roles.route, roles.draft, roles.secret], 8))
		prows.append({"name": str(p.name), "on": on, "key": pk, "model": pm, "url": pu, "cap": pc, "roles": roles})
	box.add_child(UI.wrap_lbl("Facoltativi, gratuiti con limiti. Arbitro: legge l'azione e decide prova e combattimento (Groq è il più rapido). Bozza: scrive la risposta quando Gemini manca o ha finito la quota; poi Claude la rilegge. Segreti: risponde ai messaggi segreti di chi non ha una chiave Gemini. Se uno non risponde si passa al successivo, poi al modello di questo PC. Groq: chiave su console.groq.com (circa 1000 chiamate al giorno). NVIDIA NIM: chiave su build.nvidia.com (circa 40 al minuto, solo per prova). Le chiavi restano solo su questo PC.", 17, UI.DIM))
	var gem := [g_on, g_key, g_model, g_cap, c_on, c_model, pkeys, prows]
	var opt: OptionButton = null
	var vlist := voice.voices()
	if not vlist.is_empty():
		var names: Array = []
		var sel := 0
		for i in vlist.size():
			names.append("%s (%s)" % [vlist[i].get("name", "?"), vlist[i].get("language", "")])
			if str(vlist[i].get("id", "")) == voice.voice_id:
				sel = i
		opt = UI.option(names, sel)
		var o := opt
		var listen := UI.btn("Ascolta", func():
			voice.stop()
			voice.setup(str(vlist[o.selected].get("id", "")))
			voice.begin()
			voice.say("Benvenuti, avventurieri. La nebbia sale dal mare e il faro è spento: cosa fate?"), 44)
		box.add_child(UI.lbl("Voce del master", 20, UI.DIM))
		box.add_child(UI.hbox([UI.expand(opt), listen], 8))
	var save := func(): _apply_settings(model, opt, vlist, tone, pinned, factions, npcs, gem)
	box.add_child(UI.color_btn("Salva", Color(0.18, 0.42, 0.25), save, 50))
	_modal("Impostazioni", box, 640, save)  # Chiudi saves too: keys are never lost


func _apply_settings(model: LineEdit, opt: OptionButton, vlist: Array, tone: LineEdit, pinned: TextEdit, factions: TextEdit, npcs: TextEdit, gem := []) -> void:
	if gem.size() >= 4:
		if gem.size() >= 6:
			settings.claude_on = gem[4].button_pressed
			settings.claude_model = gem[5].text.strip_edges()
		if gem.size() >= 7:
			var keys: Array = []
			var pnames := slot_providers()
			for pair in gem[6]:
				keys.append({"provider": pnames[pair[0].selected], "key": pair[1].text.strip_edges()})
			settings.player_keys = keys
			# the secret narrator picks up the new keys (a busy one finishes first)
			for k in _side.keys():
				if not _side[k].busy:
					_side[k].queue_free()
					_side.erase(k)
		if gem.size() >= 8:
			var list: Array = []
			for w in gem[7]:
				var roles: Array = []
				for r in Narrator.ROLES:
					if w.roles[r].button_pressed:
						roles.append(r)
				list.append({"name": w.name, "on": w.on.button_pressed, "key": w.key.text.strip_edges(),
					"model": w.model.text.strip_edges(), "url": w.url.text.strip_edges(), "roles": roles,
					"cap": int(w.cap.text) if w.cap.text.is_valid_int() and int(w.cap.text) > 0 else 500})
			settings.providers = list
		settings.gemini_on = gem[0].button_pressed
		settings.gemini_key = gem[1].text.strip_edges()
		settings.gemini_model = gem[2].text.strip_edges()
		settings.gemini_cap = int(gem[3].text) if gem[3].text.is_valid_int() and int(gem[3].text) > 0 else Narrator.GEMINI_CAP
		_apply_gemini()
	if tone.text.strip_edges() != str(state.data.get("tone", "")):
		state.set_tone(tone.text)
	if GameState.text_lines(pinned.text, GameState.PINNED_MAX) != state.data.get("pinned", []):
		state.set_pinned(pinned.text)
	if GameState.text_lines(factions.text, GameState.FACTIONS_MAX) != state.data.get("factions", []):
		state.set_factions(factions.text)
	if npcs.text.strip_edges() != state.npcs_text():
		state.set_npcs(npcs.text)
	settings.model = model.text.strip_edges() if model.text.strip_edges() != "" else Narrator.DEFAULT_MODEL
	narrator.model = str(settings.model)
	if opt:
		settings.voice = str(vlist[opt.selected].get("id", ""))
		voice.setup(str(settings.voice))
	_save_settings()
	_close_modal()
	toast("Impostazioni salvate")


# ---------------------------------------------------------------------- feed
func add_feed(who: String, text: String, kind := "player") -> Dictionary:
	var col: Color = {"master": UI.GOLD, "player": Color(0.55, 0.75, 0.95), "combat": Color(0.9, 0.55, 0.45), "info": UI.DIM}.get(kind, UI.TEXT)
	var head := UI.lbl(who.to_upper() if kind == "master" else who, 16, col)
	var body := UI.wrap_lbl(text, 25 if kind == "master" else 21, UI.TEXT if kind != "info" else UI.DIM)
	var box := UI.vbox([head, body], 2)
	feed_box.add_child(box)
	var e := {"who": who, "text": text, "kind": kind, "node": body}
	feed.append(e)
	while feed.size() > FEED_KEEP:
		var old: Dictionary = feed.pop_front()
		if is_instance_valid(old.node):
			old.node.get_parent().queue_free()
	_feed_dirty = true
	_scroll_down.call_deferred()
	# the narration is announced once it is complete, not while it streams
	if text != "":
		UI.announce(sr, "%s: %s" % [who, text])
	return e


func _scroll_down() -> void:
	await get_tree().process_frame
	feed_scroll.scroll_vertical = int(feed_scroll.get_v_scroll_bar().max_value)


## A small line above a reply of the master: which player lines it answers.
func _set_feed_reply(e: Dictionary, re: String) -> void:
	e["re"] = re
	if re == "" or not is_instance_valid(e.get("node")):
		return
	var l := UI.wrap_lbl("↳ " + re, 16, UI.DIM)
	var box: Node = e.node.get_parent()
	box.add_child(l)
	box.move_child(l, 1)
	_feed_dirty = true


func _set_feed_text(e: Dictionary, text: String) -> void:
	e.text = text
	if is_instance_valid(e.node):
		e.node.text = text
	_feed_dirty = true


## Sends the last lines to the phones. While a reply is being written it is
## sent as it grows (light = only the phones, not the side panel).
func _sync_phones(light := false) -> void:
	var out: Array = []
	for e in feed.slice(maxi(0, feed.size() - 8)):
		var live := is_same(e, _live)
		if str(e.text) != "" or live:
			out.append({"who": e.who, "text": e.text, "live": live, "re": str(e.get("re", ""))})
	state.ai_feed = out
	state.ai_secrets = story.secrets_by_char()
	state.ai_busy = narrator.busy and not narrator.current_tag() in ["prep", "secret"]
	if light:
		net.broadcast_pending = true
	else:
		state.changed.emit()


func _demo_feed() -> void:
	add_feed("Master", "La pioggia batte sulle tegole della locanda del Cinghiale Zoppo. Un mercante entra fradicio e cerca qualcuno con lo sguardo: la sua carovana non è mai arrivata a valle. Cosa fate?", "master")
	add_feed("Aria", "Mi avvicino e gli chiedo dove l'ha vista l'ultima volta.", "player")
	add_feed("Goblin 1", "Goblin 1 usa Scimitarra. Bruno: colpito, 6 danni.", "combat")


# ----------------------------------------------------------------- narration
func _send_input() -> void:
	var t := input.text.strip_edges()
	if t == "":
		return
	input.text = ""
	if not _gather.is_empty():  # the PC closes the group turn
		_gather["pc"] = t
		_gather_flush()
		return
	_player_says("Il gruppo", t)


## Characters played on a phone right now that can act: nobody waits for an
## unconscious or dead one.
func _phone_pcs() -> Array:
	var out: Array = []
	for cid in state.online_chars:
		var e := state.find_entity(str(cid))
		if state.is_pc(str(cid)) and not e.is_empty() and state.fallen(e) == "":
			out.append(str(cid))
	return out


func _who(cid: String) -> String:
	return "Il gruppo" if cid == "pc" else str(state.find_entity(cid).get("name", "Giocatore"))


## A phone acts. Out of a fight, with other phones at the table, the action
## waits for theirs (or their Passo): one answer for the whole group.
func _gather_add(cid: String, text: String) -> void:
	if state.ini().active or (_gather.is_empty() and _phone_pcs().filter(func(x): return x != cid).is_empty()):
		_player_says(_who(cid), text)
		return
	if _gather.is_empty():
		_gather_by = _who(cid)
		_gather_clock = 0.0
		add_feed("Tavolo", "%s ha agito. Gli altri: scrivete cosa fate, oppure premete Passo sul telefono." % _gather_by, "info")
	var before := str(_gather.get(cid, ""))
	_gather[cid] = (before + " " + text).strip_edges() if before != "" else text
	_gather_update()


func _on_player_pass(cid: String) -> void:
	if _gather.is_empty() or _gather.has(cid):
		return
	_gather[cid] = ""
	_gather_update()


func _gather_update() -> void:
	if _gather.is_empty():
		return
	var wait: Array = []
	var done: Array = []
	for cid in _phone_pcs():
		if _gather.has(cid):
			done.append(_who(cid))
		else:
			wait.append({"id": cid, "name": _who(cid)})
	if wait.is_empty():
		_gather_flush()
		return
	state.ai_gather = {"by": _gather_by, "done": done, "wait": wait, "left": int(GATHER_SECONDS - _gather_clock)}
	state.changed.emit()


## Everyone answered (or time ran out): all the actions go to the narrator
## together, in one request.
func _gather_flush() -> void:
	var acts: Array = []
	for cid in _gather:
		if str(_gather[cid]) != "":
			acts.append([_who(str(cid)), str(_gather[cid])])
	_gather = {}
	_gather_by = ""
	state.ai_gather = {}
	state.changed.emit()
	if acts.is_empty():
		return
	if _start_event != "":
		_start_event = ""
		_refresh_read_btn()
	_auto_more = 0
	for a in acts:
		add_feed(a[0], a[1], "player")
		story.add("user", a[0], a[1])
	story.hand_over()
	_refresh_read_btn()
	_skip_route = acts.size() > 1
	narrate()


func _gather_tick(delta: float) -> void:
	if _gather.is_empty():
		return
	var before := int(GATHER_SECONDS - _gather_clock)
	_gather_clock += delta
	if _gather_clock >= GATHER_SECONDS:
		add_feed("Tavolo", "Tempo scaduto: il master risponde a chi ha agito.", "info")
		_gather_flush()
	elif int(GATHER_SECONDS - _gather_clock) != before and int(GATHER_SECONDS - _gather_clock) % 5 == 0:
		_gather_update()


func _on_player_said(cid: String, text: String) -> void:
	if _start_event != "":  # a phone cannot start the game by writing
		add_feed("Tavolo", "La partita non è ancora iniziata: premete Sono pronto.", "info")
		return
	if state.fallen(state.find_entity(cid)) != "":
		_on_player_secret(cid, text)  # nobody at the table hears it
		return
	state.fresh_pcs.erase(cid)  # in play: the sheet is closed like the others
	_gather_add(cid, text)


## A character made during the game (a new one, a saved hero or a PDF): the
## narrator brings it in with its next reply.
func _on_player_joined(cid: String) -> void:
	if not state.sheet_locked:
		return
	var n := str(state.find_entity(cid).get("name", ""))
	add_feed("Tavolo", "%s si unisce al gruppo: entra nella prossima scena." % n, "info")
	story.add("user", "Tavolo", "Un nuovo personaggio di un giocatore si unisce al gruppo: %s. Nella prossima risposta fallo arrivare con un motivo semplice, senza farlo parlare né decidere per lui." % n)


## A player plots in secret: the table shows nothing, the narrator answers on
## that phone only, and keeps the plot in mind for the story.
func _on_player_secret(cid: String, text: String) -> void:
	if _start_event != "":
		add_feed("Tavolo", "La partita non è ancora iniziata: premete Sono pronto.", "info")
		return
	story.add_secret(cid, str(state.find_entity(cid).get("name", "Giocatore")), text)
	_secret_queue.append(cid)
	if narrator.current_tag() == "prep":
		narrator.cancel()
	_run_secret()
	_sync_phones()


const PLAYER_SLOTS := 5


## Providers a player slot can use: Gemini and the ready-made ones.
static func slot_providers() -> Array:
	var out: Array = []
	for p in Narrator.PROVIDER_PRESETS:
		out.append(str(p.name))
	out.append("Gemini")
	return out


## Player slot i: {provider, key} (key "" when none). Older settings kept a
## Gemini key per character name or per slot: they are read as Gemini.
func player_slot(i: int) -> Dictionary:
	var pk = settings.get("player_keys", [])
	var list: Array = pk.values() if pk is Dictionary else pk
	if i < 0 or i >= list.size():
		return {"provider": "Groq", "key": ""}
	var it = list[i]
	if it is Dictionary:
		return {"provider": str(it.get("provider", "Groq")), "key": str(it.get("key", "")).strip_edges()}
	return {"provider": "Gemini", "key": str(it).strip_edges()}


func player_key(i: int) -> String:
	return str(player_slot(i).key)


## The narrator for the secret messages of this character, beside the story:
## the Gemini key of its player slot when set, otherwise the master's
## providers with the "secret" role. Players never enter a key.
## null when there is none, or it is busy or failed in the last minute:
## then the narrator of the table answers.
func _side_for(cid: String) -> Narrator:
	var idx := -1
	var chars := state.characters()
	for i in chars.size():
		if str(chars[i].get("id", "")) == cid:
			idx = i
	var slot := player_slot(idx)
	var key := str(slot.key)
	var n: Narrator = null
	if key != "" and str(slot.provider) != "Gemini":
		var id := str(slot.provider) + ":" + key
		if not _side.has(id):
			var pre: Dictionary = {}
			for p in Narrator.PROVIDER_PRESETS:
				if str(p.name) == str(slot.provider):
					pre = p.duplicate(true)
			if not pre.is_empty():
				pre.key = key
				pre.on = true
				pre.roles = ["secret"]
				n = Narrator.new()
				n.gemini_key = ""
				n.persist_usage = false  # its own quota, counted while the app runs
				n.local_fallback = false
				n.providers = [pre]
				add_child(n)
				n.finished.connect(_on_side_finished.bind(n))
				_side[id] = n
		if _side.has(id):
			n = _side[id]
			if not n.busy and n.remote_ready("secret") and Time.get_ticks_msec() - int(n.get_meta("failed_at", -100000)) >= 60000:
				return n
	elif key != "":
		if not _side.has(key):
			n = Narrator.new()
			n.gemini_key = key
			n.gemini_model = narrator.gemini_model
			n.gemini_cap = narrator.gemini_cap
			n.persist_usage = not test_mode
			n.usage_path = "user://the_game/gemini_uso_%s.json" % key.md5_text().left(8)
			n.local_fallback = false  # this PC's model is the table's narrator
			n.load_usage()
			add_child(n)
			n.finished.connect(_on_side_finished.bind(n))
			_side[key] = n
		n = _side[key]
		if not n.busy and n.cloud_ready() and Time.get_ticks_msec() - int(n.get_meta("failed_at", -100000)) >= 60000:
			return n
	var provs: Array = narrator.providers.filter(func(p): return Array(p.get("roles", [])).has("secret"))
	if provs.is_empty():
		return null
	if not _side.has("tavolo"):
		n = Narrator.new()
		n.gemini_key = ""
		n.persist_usage = false
		n.local_fallback = false
		n.prov_usage = narrator.prov_usage  # same daily counts as the table
		add_child(n)
		n.finished.connect(_on_side_finished.bind(n))
		_side["tavolo"] = n
	n = _side["tavolo"]
	n.providers = narrator.providers
	if n.busy or not n.remote_ready("secret") or Time.get_ticks_msec() - int(n.get_meta("failed_at", -100000)) < 60000:
		return null
	return n


## Unanswered secret message of this character ({} when none).
func _open_secret(cid: String) -> Dictionary:
	for s in story.secrets:
		if str(s.cid) == cid and str(s.reply) == "":
			return s
	return {}


## A player's own Gemini answered a secret message. When it failed, the
## message goes back in the queue for the narrator of the table.
func _on_side_finished(full: String, ok: bool, _tag: String, n: Narrator) -> void:
	var cid := str(n.get_meta("cid", ""))
	var reply := GameStory.clean_secret(full) if ok else ""
	if reply == "":
		n.set_meta("failed_at", Time.get_ticks_msec())
		if cid != "" and not _secret_queue.has(cid):
			_secret_queue.append(cid)
	else:
		story.set_secret_reply(cid, reply)
	_run_secret()
	_sync_phones()


func _run_secret() -> void:
	if _closing or (test_mode and not llm_in_tests):
		return
	# first the players with their own key: their answers come at once
	for cid in _secret_queue.duplicate():
		var n := _side_for(str(cid))
		if n == null:
			continue
		_secret_queue.erase(cid)
		var s := _open_secret(str(cid))
		if s.is_empty():
			continue
		n.set_meta("cid", str(cid))
		n.ask(story.secret_messages(str(s.who), str(s.text)), {"max": 160, "tag": "secret", "cloud": true})
	if _secret_queue.is_empty() or narrator.busy:
		return
	_secret_cid = str(_secret_queue.pop_front())
	for s in story.secrets:
		if str(s.cid) == _secret_cid and str(s.reply) == "":
			narrator.ask(story.secret_messages(str(s.who), str(s.text)), {"max": 160, "tag": "secret", "role": "secret"})
			return


func _player_says(who: String, text: String) -> void:
	if _start_event != "":  # speaking at the PC also starts the game
		_start_event = ""
		_refresh_read_btn()
	_auto_more = 0
	add_feed(who, text, "player")
	story.add("user", who, text)
	story.hand_over()
	_refresh_read_btn()
	narrate()


## Something happened at the table that the master should react to.
func _event(text: String) -> void:
	story.add("user", "Tavolo", text)
	narrate()


func narrate() -> void:
	pause_reading()
	if narrator.current_tag() == "prep":
		narrator.cancel()
	_prep_key = []
	if narrator.busy or _closing:
		_want_narration = true
		return
	_want_narration = false
	if test_mode and not llm_in_tests:
		return
	_live = add_feed("Master", "", "master")
	_set_feed_reply(_live, story.reply_label(MORE_TEXT))
	voice.begin()
	var filler := filler_line()
	if filler != "":
		voice.say(filler)
	# first the router reads the player's line (JSON, a second or two), then
	# the story; the filler line and the dots cover the wait
	var last: Dictionary = story.transcript.back() if not story.transcript.is_empty() else {}
	var skip := _skip_route
	_skip_route = false
	if not skip and bool(settings.refine) and not state.ini().active and str(last.get("role", "")) == "user" and not str(last.get("who", "")) in ["Tavolo", "Master"]:
		if narrator.ask(story.route_messages(), {"max": 80, "temp": 0.1, "tag": "route", "role": "route", "format": GameStory.route_schema()}):
			_sync_phones()
			return
	_ask_story()
	_sync_phones()


func _ask_story() -> void:
	_want_check = story.pending_check()
	# two passes: a hidden draft, then the draft checked against the rules
	# and the story
	if bool(settings.refine):
		narrator.ask(story.messages(), {"max": NARRATION_TOKENS, "tag": "draft", "role": "draft", "cloud": true})
	else:
		narrator.ask(story.messages(), {"max": NARRATION_TOKENS})


## The router answered: keep its reading for the check and the fight.
func _route_done(full: String, ok: bool) -> void:
	var r := GameStory.parse_route(full) if ok else {}
	if not r.is_empty() and not story.transcript.is_empty():
		r["line"] = str(story.transcript.back().text)
	story.route = r
	_want_fight = str(r.get("mostri", "")) if str(r.get("tipo", "")) == "attacco" else ""
	_ask_story()


## A reply that ends without a question and without a check or a fight
## goes on by itself (twice at most): the players are asked only when they
## have something to decide.
func _go_on(clean: String, tags: Array) -> void:
	if not tags.is_empty() or clean.strip_edges().ends_with("?") or clean.strip_edges() == "" \
			or _auto_more >= MORE_MAX or not checks.is_empty() or state.ini().active or _closing or _want_narration:
		_auto_more = 0
		return
	_auto_more += 1
	story.add("user", "Tavolo", MORE_TEXT)
	_want_narration = true


## A filler line that suits what just happened at the table ("" = none).
func filler_line() -> String:
	if story.transcript.is_empty() or str(story.transcript.back().text) == MORE_TEXT:
		return ""
	var last: Dictionary = story.transcript.back()
	var txt := str(last.text)
	var kind := "base"
	if state.ini().active:
		kind = "combat"
	elif str(last.who) == "Tavolo":
		if txt.begins_with("Risultato"):
			kind = "check"
		elif txt.begins_with("Inizia"):
			kind = "start"
		elif txt.begins_with("Il combattimento è finito"):
			kind = "after"
	var pool: Array = FILLERS[kind].filter(func(x): return x != _last_filler)
	_last_filler = str(pool[rng.randi_range(0, pool.size() - 1)])
	return _last_filler


func _on_chunk(piece: String) -> void:
	if _live.is_empty() or narrator.current_tag() in ["draft", "route"]:
		return
	var raw := str(_live.get("raw", "")) + piece
	_live["raw"] = raw
	if narrator.current_tag() == "rev":
		# the revision is shown and read only when it is complete: a revision
		# cut off halfway (timeout, quota) must never reach the players
		return
	voice.feed(piece)
	_set_feed_text(_live, GameStory.strip_tags(raw))
	_scroll_down.call_deferred()


func _on_finished(full: String, ok: bool, tag: String) -> void:
	match tag:
		"warm":
			pass
		"chap":
			_chapter_prose = full.strip_edges() if ok else ""
			if ok:
				narrator.ask(story.campaign_summary_prompt(_chapter_prose), {"max": 420, "temp": 0.3, "tag": "camp"})
				return
			_finish_chapter("")
		"camp":
			var camp := full.strip_edges() if ok else ""
			if ok and not state.data.get("factions", []).is_empty():
				# the factions move too before the next chapter
				_camp_summary = camp
				if test_mode and not llm_in_tests:
					return  # tests answer with _on_finished(..., "factions")
				narrator.ask(story.factions_prompt(camp), {"max": 260, "temp": 0.6, "tag": "factions"})
				return
			_finish_chapter(camp)
		"factions":
			var moves := GameStory.parse_faction_moves(full, state.data.get("factions", [])) if ok else []
			if not moves.is_empty():
				state.set_faction_moves(moves)
				state.chronicle_add("storia", "Intanto, fuori scena: " + " ".join(moves), false)
			_finish_chapter(_camp_summary)
		"adapt":
			_adapt_done(full, ok)
		"prep":
			_prep_done(full, ok)
		"route":
			_route_done(full, ok)
			return
		"draft":
			# the draft is ready: the narrator checks it and tells the final text
			var draft := GameStory.strip_tags(full).strip_edges() if ok else ""
			_rev_hold = true
			if not _live.is_empty():
				_live["raw"] = ""
			var msgs := story.revise_messages(full.strip_edges()) if draft != "" else story.messages()
			_draft = full.strip_edges() if draft != "" else ""
			# the draft was written by Gemini (or gemma when Gemini is not
			# there); Claude revises it. Without Claude: a gemma draft goes
			# to Gemini as before, a Gemini draft is told as it is.
			var from_cloud := narrator.last_cloud
			if draft != "" and narrator.claude_ready():
				if narrator.ask(msgs, {"max": NARRATION_TOKENS, "tag": "rev", "claude": true}):
					return
			if draft != "" and from_cloud:
				_on_finished(full, true, "rev")
				return
			if narrator.ask(msgs, {"max": NARRATION_TOKENS, "temp": 0.4, "tag": "rev" if draft != "" else "", "cloud": draft != ""}):
				return
			if ok:
				voice.feed(full)
			_on_finished(full, ok, "")
			return
		"rev" when not ok and _rev_fallback(full):
			return
		"secret":
			var reply := GameStory.clean_secret(full) if ok else ""
			story.set_secret_reply(_secret_cid, reply if reply != "" else "(Il master ora non riesce a rispondere: riprova tra poco.)")
		_:
			voice.end()
			var e := _live
			_live = {}
			if e.is_empty():
				e = add_feed("Master", "", "master")
			if not ok:
				if str(e.text) == "":
					_set_feed_text(e, "(Il narratore non risponde: %s)" % narrator.status)
					e.kind = "info"
			else:
				if tag == "rev":
					full = GameStory.trim_unfinished(GameStory.clean_revision(full))
					if GameStory.strip_tags(full).strip_edges().length() < 40 and _draft != "":
						full = GameStory.trim_unfinished(_draft)  # the revision came back empty or cut: the draft is complete
					_rev_hold = false
					voice.feed(full)
				else:
					full = GameStory.trim_unfinished(full)
				var clean := GameStory.strip_tags(full)
				_set_feed_text(e, clean)
				UI.announce(sr, "Master: " + clean)
				story.add("assistant", "Master", clean)
				ambience.follow(clean)
				var tags := GameStory.tags(full)
				for t in tags:
					_on_tag(str(t[0]), str(t[1]))
				_ensure_check(tags)
				_ensure_fight(tags)
				_go_on(clean, tags)
			if _intro_next != "":
				var nx := _intro_next
				_intro_next = ""
				_start_chapter(nx)
	_sync_phones()
	if _want_narration and not narrator.busy:
		narrate()
	elif not _secret_queue.is_empty():
		_run_secret()
	else:
		_prepare_next()


## Gemini did not revise the draft (no internet, quota, timeout): gemma
## revises it as before. When some words were already read, they stand.
## A revision cut off halfway is thrown away: the draft, already complete, is
## told instead (quicker than a second revision on this PC).
func _rev_fallback(_partial: String) -> bool:
	if _draft == "":
		return false
	if narrator.last_claude:
		toast("Claude non risponde (%s): il master racconta la bozza." % narrator.status)
	elif narrator.last_cloud:
		toast("Gemini non risponde (%s): racconta la bozza del narratore su questo PC." % narrator.status)
	_on_finished(_draft, true, "rev")
	return true


## The player's action needed a check and the narrator forgot to ask for it:
## the table asks for it anyway (difficulty 15, "media" in the rules).
func _ensure_check(tags: Array) -> void:
	var pc := _want_check
	_want_check = {}
	if pc.is_empty() or bool(pc.get("ask_why", false)) or state.ini().active or not checks.is_empty():
		return
	for t in tags:
		if str(t[0]) in ["prova", "combattimento", "fine capitolo"]:
			return
	ask_check("%s CD %d: %s" % [pc.skill, int(pc.get("dc", 15)), pc.who])


## The router read an attack on monsters of the campaign and the narrator
## did not start the fight: the table starts it.
func _ensure_fight(tags: Array) -> void:
	var who := _want_fight
	_want_fight = ""
	if who == "" or state.ini().active or not checks.is_empty():
		return
	for t in tags:
		if str(t[0]) in ["prova", "combattimento", "fine capitolo"]:
			return
	if not campaign_monsters(who):
		return
	add_feed("Tavolo", "Si combatte!", "info")
	start_combat(who)


## Every name in "Goblin x2, Lupo" is a monster prepared in the campaign
## (the router may not pull monsters out of the bestiary by itself).
func campaign_monsters(arg: String) -> bool:
	var names: Array = []
	for m in state.monsters():
		names.append(Actions.norm(state._base_name(str(m.name))))
	var any := false
	for part in arg.split(","):
		var p := part.strip_edges()
		var mx := RegEx.create_from_string("(?i)^(.*?)\\s*[x×]\\s*[0-9]+$").search(p)
		if mx:
			p = mx.get_string(1)
		p = Actions.norm(p)
		if p == "":
			continue
		if not names.has(p):
			return false
		any = true
	return any


func _on_tag(name: String, arg: String) -> void:
	match name:
		"combattimento":
			start_combat(arg)
		"prova":
			ask_check(arg)
		"png":
			_npc_tag(arg)
		"riposo":
			rest_tag(arg)
		"fine capitolo":
			# after the last chapter the narrator kept ending empty chapters,
			# one a minute (playtest): there the players close by hand
			if not story.adventure_over():
				_ask_close_chapter()


## [[RIPOSO: lungo]] / [[RIPOSO: breve]]: the rest really happens on the
## sheets (it used to be only told: PF stayed as they were, playtest).
## Long rest: the 2024 rules of GameState.rest. Short rest: every wounded
## character spends hit dice while a die would not be wasted.
func rest_tag(arg: String) -> bool:
	if state.ini().active:
		return false  # no rest in the middle of a fight
	var long := arg.to_lower().contains("lung")
	var before := {}
	for c in state.characters():
		before[str(c.id)] = int(c.hp)
	state.rest(long)
	for c in state.characters():  # PHB: who is stable wakes up with 1 PF
		if state.fallen(c) in ["svenuto", "stabile"]:
			state.revive(str(c.id))
	var lines: Array = []
	for c in state.characters():
		var id := str(c.id)
		if not long:
			var die := Rules.hit_die(str(c.get("cls", "")))
			var avg := die / 2 + 1 + Rules.mod(c.get("ab", {}).get("COS", 10))
			while int(c.hp) > 0 and int(c.hp_max) - int(c.hp) >= maxi(1, avg):
				if state.spend_hit_die(id) == "":
					break
		var gain := int(c.hp) - int(before.get(id, c.hp))
		if gain > 0:
			lines.append("%s +%d PF (%d/%d)" % [c.name, gain, int(c.hp), int(c.hp_max)])
	var txt := ("Riposo lungo: PF, slot e risorse recuperati." if long else "Riposo breve: dadi vita spesi per chi era ferito, risorse del riposo breve recuperate.")
	if not lines.is_empty():
		txt += " " + ", ".join(lines) + "."
	add_feed("Tavolo", txt, "info")
	state.touch()
	_ui_dirty = true
	return true


## [[PNG: Marta amichevole]]: the attitude goes in the campaign (private
## chronicle only: the players see it in how the NPC behaves).
func _npc_tag(arg: String) -> void:
	var att := GameState.attitude_of(arg)
	if att == "":
		return
	# the name is what comes before the attitude ("Bruno il fabbro ora è alleato")
	var words: Array = []
	for w in arg.replace(",", " ").replace(":", " ").split(" ", false):
		if GameState.attitude_of(w) != "":
			break
		words.append(w)
	while not words.is_empty() and str(words[-1]).to_lower() in ["ora", "adesso", "è", "e", "diventa", "si", "fa", "resta"]:
		words.pop_back()
	var npc_name := " ".join(words).strip_edges()
	if npc_name == "" or npc_name.length() > 40:
		return
	var before := state.set_npc_attitude(npc_name, att)
	if before != "-":
		state.chronicle_add("png", "%s: %s%s" % [npc_name, att, (" (prima %s)" % before) if before != "" else ""], false)


# ------------------------------------------------------------------ chapters
func _ask_close_chapter() -> void:
	if _closing:
		return
	if narrator.current_tag() == "prep":
		narrator.cancel()
		_prep_key = []
	if state.ini().active:
		toast("Prima finite il combattimento")
		return
	if story.transcript.is_empty():
		toast("Il capitolo è ancora vuoto")
		return
	_closing = true
	add_feed("Tavolo", "Fine del capitolo %d: il master scrive il riassunto..." % story.chapter, "info")
	_wait_for_narrator(_summarize_chapter)


func _summarize_chapter() -> void:
	if test_mode and not llm_in_tests:
		_finish_chapter("")
	elif not narrator.ask(story.chapter_summary_prompt(), {"max": 300, "temp": 0.3, "tag": "chap"}):
		_finish_chapter("")


func _wait_for_narrator(cb: Callable) -> void:
	if not narrator.busy:
		cb.call()
		return
	_wait = 0.5
	_wait_max = 120.0
	_wait_call = func(): _wait_for_narrator(cb)


## Warns the person at the PC when the current chapter outline lacks what the
## narrator needs (toast only: the phones must not see monster names).
func _check_chapter() -> void:
	var ch := story.chapter_info()
	if ch.is_empty():
		return
	var pr := StoryImport.check({"chapters": [ch]}, StoryImport.known_monsters(state))
	if not pr.is_empty():
		toast("Capitolo %d: %s" % [story.chapter, str(pr[0].issues[0])])


# ------------------------------------------------------------- read aloud
## A chapter with "Da leggere" paragraphs starts by reading them: no wait for
## the model. Without them the narrator opens the chapter as before.
func _start_chapter(event_text: String) -> void:
	if story.reading_left():
		add_feed("Tavolo", "Il master legge l'inizio del capitolo. Premete Pausa per fermarlo, o scrivete cosa fate: il master risponde.", "info")
		start_reading()
	else:
		_event(event_text)


func start_reading() -> void:
	if _adapting:  # paused and resumed while the narrator was checking
		_reading = true
		_refresh_read_btn()
		return
	if not story.reading_left():
		return
	_reading = true
	_read_next()


## Stops the reading (a player acts, a pause, a check or a fight).
func pause_reading() -> void:
	if not _reading:
		return
	_reading = false
	voice.stop()
	_refresh_read_btn()


func _read_next() -> void:
	var paras := story.read_aloud()
	if story.read_pos >= paras.size():
		_reading = false
		_refresh_read_btn()
		add_feed("Tavolo", "Fine del testo da leggere: ora tocca a voi. Dite al master cosa fanno i vostri personaggi.", "info")
		voice.say("Ora tocca a voi.")
		_sync_phones()
		return
	var raw := str(paras[story.read_pos])
	# the players made choices since the last paragraph: the narrator decides
	# whether this one is read as written, skipped or adapted
	if story.reading_diverged():
		_adapt(raw)
		return
	_read_paragraph(raw, raw)


func _adapt(raw: String) -> void:
	var key := _reading_key()
	if not _prep.is_empty() and _prep.key == key:
		# prepared during the pause: no wait
		_adapting = true
		_adapt_raw = raw
		var ready: Dictionary = _prep
		_prep = {}
		_adapt_done(str(ready.full), bool(ready.ok))
		return
	if narrator.current_tag() == "prep" or (test_mode and _prep_key == key):
		if _prep_key == key:
			_adapting = true  # being prepared: _on_finished hands it over
			_adapt_raw = raw
			_refresh_read_btn()
			return
		narrator.cancel()
	if narrator.busy:
		return  # _reading_tick tries again when the narrator is free
	_adapting = true
	_adapt_raw = raw
	_refresh_read_btn()
	if test_mode and not llm_in_tests:
		return  # tests answer with _on_finished(..., "adapt")
	add_feed("Tavolo", "Il master adatta il prossimo testo alle vostre scelte...", "info")
	var plain := GameStory.strip_tags(raw)
	if not narrator.ask(story.adapt_messages(plain), {"max": GameStory.adapt_tokens(plain), "temp": 0.4, "tag": "adapt"}):
		_adapt_done("", false)


func _adapt_done(full: String, ok: bool) -> void:
	_adapting = false
	var raw := _adapt_raw
	_adapt_raw = ""
	if not _reading or raw == "":
		_refresh_read_btn()  # paused meanwhile: the next resume asks again
		return
	var r := GameStory.parse_adapt(full) if ok else {"mode": "read", "text": ""}
	match str(r.mode):
		"skip":
			story.read_pos += 1
			story.save()
			add_feed("Tavolo", "Il master salta un pezzo del testo: le vostre scelte l'hanno cambiato.", "info")
			_read_next()  # still diverged: the next paragraph is checked too
		"text":
			_read_paragraph(raw, str(r.text))
		_:
			_read_paragraph(raw, raw)


func _reading_key() -> Array:
	return [story.read_pos, story.transcript.size()]


## While the reading is paused after the players' choices, the narrator is
## idle: it prepares the next paragraph then, so Riprendi lettura reads it at
## once. A player acting cancels it (the situation changed).
func _prepare_next() -> void:
	if _reading or _adapting or _closing or narrator.busy or _want_narration:
		return
	if not story.reading_left() or not story.reading_diverged() or state.ini().active or not checks.is_empty():
		return
	var key := _reading_key()
	if (not _prep.is_empty() and _prep.key == key) or _prep_key == key:
		return
	_prep = {}
	_prep_key = key
	if test_mode and not llm_in_tests:
		return  # tests answer with _on_finished(..., "prep")
	var raw := str(story.read_aloud()[story.read_pos])
	var plain := GameStory.strip_tags(raw)
	narrator.ask(story.adapt_messages(plain), {"max": GameStory.adapt_tokens(plain), "temp": 0.4, "tag": "prep"})


func _prep_done(full: String, ok: bool) -> void:
	var key := _prep_key
	_prep_key = []
	if _adapting and _adapt_raw != "" and key == _reading_key():
		_adapt_done(full, ok)  # Riprendi lettura was pressed meanwhile
	elif ok and key == _reading_key():
		_prep = {"key": key, "full": full, "ok": ok}


## Reads one paragraph (text: as written or adapted) and moves past raw.
func _read_paragraph(raw: String, text: String) -> void:
	story.read_pos += 1
	var clean := GameStory.strip_tags(text)
	if clean != "":
		add_feed("Master", clean, "master")
		story.add("assistant", "Master", clean)
		ambience.follow(clean)
		voice.begin()
		voice.say(clean)
	story.read_mark = story.transcript.size()
	story.save()
	_read_clock = 0.0
	_read_quiet = 0.0
	_read_min = clampf(clean.split(" ", false).size() * 0.33, 2.0, 40.0)
	# a check or a fight written in the text: the players act, the reading waits
	var tags := GameStory.tags(text)
	if tags.is_empty():
		tags = GameStory.tags(raw)
	if not tags.is_empty():
		_reading = false
		for t in tags:
			_on_tag(str(t[0]), str(t[1]))
	_refresh_read_btn()
	_sync_phones()


func _reading_tick(delta: float) -> void:
	if not _reading or _adapting or narrator.busy:
		return
	_read_clock += delta
	var talking := voice.enabled and voice.available
	if talking:
		_read_quiet = 0.0 if voice.speaking() else _read_quiet + delta
		if _read_clock > 1.5 and _read_quiet > 0.8:
			_read_next()
	elif _read_clock > _read_min:
		_read_next()


func _make_undo_btn() -> Button:
	btn_undo = UI.btn("Annulla", _undo, 44)
	btn_undo.tooltip_text = "Annulla l'ultima modifica a PF, condizioni, slot e combattimento (Ctrl+Z). Il racconto resta com'è."
	return btn_undo


func _undo() -> void:
	if state.undo():
		add_feed("Tavolo", "Ultima modifica annullata.", "info")
	else:
		toast("Niente da annullare")


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and k.keycode == KEY_Z and k.ctrl_pressed:
		_undo()
		get_viewport().set_input_as_handled()


func _make_start_btn() -> Button:
	btn_start = UI.color_btn("Inizia l'avventura", Color(0.55, 0.4, 0.12), begin_game, 54)
	btn_start.visible = false
	return btn_start


func _make_read_btn() -> Button:
	btn_read = UI.btn("Riprendi lettura", _toggle_reading, 54)
	btn_read.visible = false
	return btn_read


## The game does not start by itself: the table presses Inizia first.
func _wait_start(msg: String, event_text: String) -> void:
	_start_event = event_text
	_ready_chars.clear()
	add_feed("Tavolo", msg, "info")
	_check_ready()
	if not test_mode:
		narrator.warm_up()  # the model loads while the players get ready
	_refresh_read_btn()


## The game starts by itself when every adventurer of the campaign has been
## chosen on a phone and every phone has pressed Pronto (a player pressing
## Pronto early used to start it without the others). With fewer players
## than characters, the PC button Inizia starts it anyway.
func _check_ready() -> void:
	var lobby: Array = []
	var all := true
	for e in state.characters():
		var cid := str(e.id)
		if state.is_dead(e):
			continue
		var taken := state.online_chars.has(cid)
		var r := taken and _ready_chars.has(cid)
		all = all and r
		lobby.append({"id": cid, "name": str(e.name), "ready": r, "free": not taken})
	if state.online_chars.is_empty():
		lobby = []  # nobody on a phone yet: nothing to show
	if lobby != state.ai_lobby:
		state.ai_lobby = lobby
		state.changed.emit()
	if _start_event != "" and all and not lobby.is_empty():
		add_feed("Tavolo", "Tutti pronti: si comincia!", "info")
		begin_game()


func begin_game() -> void:
	if _start_event == "":
		return
	var ev := _start_event
	_start_event = ""
	_ready_chars.clear()
	state.ai_lobby = []
	_refresh_read_btn()
	if story.is_new():
		# first a short welcome: how to play, then who and where the
		# characters are; the story starts when it is told
		_intro_next = ev
		add_feed("Tavolo", HOW_TO_PLAY, "info")
		_event(INTRO_TEXT)
		return
	_start_chapter(ev)


## A phone pressed Pausa, Riprendi lettura or Inizia.
func _on_player_read(cid: String, on: bool) -> void:
	var who := str(state.find_entity(cid).get("name", "Un giocatore"))
	if _start_event != "":
		if on and not _ready_chars.has(cid):
			_ready_chars[cid] = true
			add_feed("Tavolo", "%s è pronto." % who, "info")
		elif not on and _ready_chars.has(cid):
			_ready_chars.erase(cid)
			add_feed("Tavolo", "%s non è più pronto." % who, "info")
		_check_ready()
	elif on and not _reading and story.reading_left():
		add_feed("Tavolo", "%s riprende la lettura." % who, "info")
		start_reading()
	elif not on and _reading:
		add_feed("Tavolo", "%s mette in pausa la lettura." % who, "info")
		pause_reading()
		_sync_phones()


func _toggle_reading() -> void:
	if _reading:
		pause_reading()
	else:
		start_reading()


func _refresh_read_btn() -> void:
	var mode := "start" if _start_event != "" else ("on" if _reading else ("paused" if story.reading_left() else ""))
	if mode != state.ai_reading:
		state.ai_reading = mode
		state.changed.emit()  # the phones show Inizia / Pausa / Riprendi
	var lock := _start_event == "" and not story.is_new()
	if lock != state.sheet_locked:
		state.sheet_locked = lock
		state.changed.emit()
	if btn_start != null:
		btn_start.visible = _start_event != ""
	if btn_read == null:
		return
	if _start_event != "":
		btn_read.visible = false
		return
	btn_read.visible = _reading or story.reading_left()
	btn_read.text = "Pausa" if _reading else "Riprendi lettura"


## Picks the background sound at the start: the place of the last master
## reply, or else the place named in the chapter outline.
func _guess_place() -> void:
	for i in range(story.transcript.size() - 1, -1, -1):
		var t: Dictionary = story.transcript[i]
		if t.role == "assistant" and ambience.follow(str(t.text)) != "":
			return
	var ch := story.chapter_info()
	if not ch.is_empty():
		ambience.follow(str(ch.get("title", "")) + " " + str(ch.get("text", "")).left(1400))


func _finish_chapter(new_summary: String) -> void:
	var n := story.chapter
	var path := story.close_chapter(_chapter_prose, new_summary)
	_closing = false
	add_feed("Tavolo", "Capitolo %d salvato nel diario (%s)." % [n, path.get_file()], "info")
	if _chapter_prose != "":
		add_feed("Riassunto", _chapter_prose, "info")
	_chapter_prose = ""
	if story.adventure_over() and n == story.chapter - 1 and n == story.chapters_total():
		# every chapter played: an epilogue, then free play (it used to start
		# the last chapter again)
		add_feed("Tavolo", "L'avventura è finita: il master racconta come si chiude la storia. Potete continuare a giocare liberamente.", "info")
		_event("L'avventura scritta è finita. Racconta in 3-5 frasi come si chiude la storia, partendo da quello che il gruppo ha fatto, poi chiedi ai giocatori cosa vogliono fare.")
		return
	_check_chapter()
	_start_chapter("Inizia il capitolo %d. Riprendi la storia da dove si era interrotta." % story.chapter)


# --------------------------------------------------------------------- checks
## [[PROVA: Percezione CD 15: Aria]] / [[PROVA: TS Destrezza CD 13: tutti]]
func ask_check(arg: String) -> Dictionary:
	var who := ""
	var main := arg
	var parts := arg.split(":")
	if parts.size() >= 2:
		main = parts[0]
		who = ":".join(parts.slice(1)).strip_edges()
	var m := RegEx.create_from_string("(?i)^\\s*(ts|tiro salvezza)?\\s*(?:su |di )?([A-Za-zÀ-ÿ' ]+?)\\s*(?:cd|CD)\\s*([0-9]+)").search(main)
	if not m:
		return {}
	var dc := clampi(int(m.get_string(3)), 5, 30)
	var what := Actions.norm(m.get_string(2))
	var type := "free"
	var param := m.get_string(2).strip_edges()
	if m.get_string(1) != "":
		for k in Actions.ABILITY_NAMES:
			if Actions.norm(Actions.ABILITY_NAMES[k]).begins_with(what.left(4)):
				type = "save"
				param = k
	else:
		for s in Rules.SKILLS:
			if Actions.norm(s[1]) == what or s[0] == what or Actions.norm(s[1]).begins_with(what) and what.length() >= 4:
				type = "skill"
				param = s[0]
				break
	var chars: Array = []
	var nw := Actions.norm(who)
	for e in state.characters():
		if int(e.hp) <= 0:
			continue
		if nw == "" or nw.contains("tutti") or nw.contains("gruppo") or nw.contains(Actions.norm(str(e.name))):
			chars.append(str(e.id))
	if chars.is_empty():
		for e in state.characters():
			if int(e.hp) > 0:
				chars.append(str(e.id))
	if chars.is_empty():
		return {}
	var label := Rules.check_label(type, param) + " (CD %d)" % dc
	# the phone shows what the roll is for: the player's last action
	var why := "Il master chiede: " + Rules.check_label(type, param)
	for i in range(story.transcript.size() - 1, maxi(-1, story.transcript.size() - 4), -1):
		var t: Dictionary = story.transcript[i]
		if t.role == "user" and not str(t.who) in ["Tavolo", "Master"]:
			why = "Per: %s (%s)" % [str(t.text).left(110), str(t.who)]
			break
	var r := state.make_request(chars, type, param, dc, why)
	checks[r.id] = {"label": label, "dc": dc, "chars": chars, "results": {}, "type": type, "param": param, "reason": r.reason}
	add_feed("Tavolo", label + ": " + ", ".join(chars.map(func(c): return str(state.find_entity(c).name))) + ". Tirate dal telefono.", "info")
	# characters without a phone roll at once
	for cid in chars:
		if not state.online_chars.has(cid):
			_auto_roll_check(r.id, cid)
	_check_done()
	return r


func _auto_roll_check(rid: String, cid: String) -> void:
	var ck: Dictionary = checks.get(rid, {})
	var req: Dictionary = state.find_request(rid)
	var e: Dictionary = state.find_entity(cid)
	if ck.is_empty() or e.is_empty() or ck.results.has(cid):
		return
	var mod := 0
	if ck.type == "skill":
		mod = Rules.skill_mod(e, str(ck.param))
	elif ck.type == "save":
		mod = Rules.save_mod(e, str(ck.param))
	var d := rng.randi_range(1, 20)
	state.add_roll({"who": e.name, "who_id": cid, "who_type": "pc", "kind": "Tiro salvezza" if ck.type == "save" else "Prova",
		"dice": [{"s": 20, "v": d, "drop": false}], "mod": mod, "adv": "none", "reason": ck.reason,
		"secret": false, "formula": "1d20%+d" % mod, "dc": int(ck.dc)})
	if not req.is_empty():
		req.done.append(cid)
		if req.done.size() >= req.chars.size():
			state.data.requests.erase(req)
		state.touch()


func _on_roll(entry: Dictionary) -> void:
	var cid := str(entry.get("who_id", ""))
	if bool(entry.get("inspired", false)):
		add_feed("Tavolo", "20 naturale! %s guadagna ispirazione: potrà usarla per avere vantaggio su un tiro." % entry.who, "info")
	for rid in checks:
		var ck: Dictionary = checks[rid]
		if str(entry.get("kind", "")) != "Morte" and ck.chars.has(cid) and not ck.results.has(cid) and int(entry.get("dc", -1)) == int(ck.dc) and str(entry.get("kind", "")) != "Iniziativa":
			ck.results[cid] = [int(entry.total), str(entry.get("outcome", ""))]
			break
	_check_done.call_deferred()


func _check_done() -> void:
	for rid in checks.keys():
		var ck: Dictionary = checks[rid]
		if ck.results.size() < ck.chars.size():
			continue
		checks.erase(rid)
		var bits: Array = []
		for cid in ck.chars:
			var r: Array = ck.results[cid]
			bits.append("%s %d %s" % [state.find_entity(cid).get("name", "?"), int(r[0]), "riuscita" if r[1] == "success" else "fallita"])
		var txt: String = "%s: %s." % [ck.label, ", ".join(bits)]
		add_feed("Tavolo", txt, "info")
		_event("Risultato della prova. " + txt + " Racconta subito l'esito concreto: chi riesce ottiene davvero quello che cercava (un'informazione precisa, un effetto, un PNG convinto); chi fallisce subisce una conseguenza chiara. La storia cambia di conseguenza. Non chiedere di nuovo la stessa prova.")


func _roll_missing() -> void:
	for rid in checks.keys():
		for cid in checks[rid].chars:
			_auto_roll_check(rid, cid)
	_check_done()


# --------------------------------------------------------------------- combat
## [[COMBATTIMENTO: Goblin x2, Lupo]]: the monsters come from the campaign's
## bestiary first, then from the Monster Manual list of the app.
func start_combat(arg: String) -> bool:
	if state.ini().active:
		return false
	var mons := spawn(arg)
	if mons.is_empty():
		add_feed("Tavolo", "Nessun mostro riconosciuto in \"%s\": il combattimento non parte." % arg, "info")
		return false
	# with phones at the table, only the characters a player is guiding
	# fight: nobody could roll for the others and the fight would stall.
	# With no phone at all every character fights (played from the PC).
	var refs: Array = []
	var guided := not state.online_chars.is_empty()
	for e in state.characters():
		if int(e.hp) > 0 and (not guided or state.online_chars.has(str(e.id))):
			refs.append(str(e.id))
	for r in refs:
		state.fresh_pcs.erase(r)
	state.combat_start(refs + mons)
	_battle_map()
	MonsterAI.reset()
	state.roll_monster_initiative()
	# the characters with a phone roll their own initiative; the others
	# roll here. The first turn starts once everyone has a score.
	var asked: Array = []
	for c in state.ini().combatants:
		if c.type != "pc":
			continue
		if state.online_chars.has(str(c.ref)):
			asked.append(str(c.ref))
		else:
			_auto_initiative(c)
	_turn_key = ""
	_ui_dirty = true
	if not asked.is_empty():
		state.make_request(asked, "init", "", -1, "Combattimento! Tira l'iniziativa")
		_init_wait = INIT_SECONDS
		var txt0 := "Combattimento! Tirate l'iniziativa dal telefono."
		add_feed("Tavolo", txt0, "combat")
		voice.say(txt0)
		return true
	_begin_rounds()
	return true


func _auto_initiative(c: Dictionary) -> void:
	var e: Dictionary = state.find_entity(c.ref)
	var d := rng.randi_range(1, 20)
	var entry := state.add_roll({"who": e.name, "who_id": c.ref, "who_type": "pc", "kind": "Iniziativa",
		"dice": [{"s": 20, "v": d, "drop": false}], "mod": int(c.mod), "adv": "none", "reason": "Iniziativa",
		"secret": false, "formula": "1d20%+d" % int(c.mod)})
	c.score = int(entry.total)


## Waiting for the phones' initiative: starts the first turn when everyone
## has rolled or the time is up (the missing ones roll automatically).
func _init_tick(delta: float) -> void:
	if _init_wait <= 0.0:
		return
	if not state.ini().active:
		_init_wait = 0.0
		return
	_init_wait -= delta
	var missing: Array = state.ini().combatants.filter(func(c): return c.type == "pc" and int(c.score) == Rules.NO_SCORE)
	if not missing.is_empty() and _init_wait > 0.0:
		return
	_init_wait = 0.0
	for c in missing:
		_auto_initiative(c)
	for r in state.data.requests.duplicate():
		if r.type == "init":
			state.data.requests.erase(r)
	_begin_rounds()


func _begin_rounds() -> void:
	state.sort_combatants()
	state.next_turn()
	var order: Array = []
	for c in state.ini().combatants:
		order.append(str(c.name))
	var txt := "Combattimento! Ordine di iniziativa: " + ", ".join(order) + "."
	add_feed("Tavolo", txt, "combat")
	voice.say(txt)
	_turn_key = ""
	_ui_dirty = true


const NOT_MONSTERS := ["nessuno", "nessun", "niente", "nulla", "none", "nobody", "mostro", "mostri", "nemico", "nemici", "creatura", "creature", "sconosciuto", "tbd", "da definire"]


func spawn(arg: String) -> Array:
	var out: Array = []
	for part in arg.split(","):
		var p := part.strip_edges()
		if p == "":
			continue
		var count := 1
		var mx := RegEx.create_from_string("(?i)^(.*?)\\s*[x×]\\s*([0-9]+)$").search(p)
		if mx:
			p = mx.get_string(1).strip_edges()
			count = int(mx.get_string(2))
		else:
			var mn := RegEx.create_from_string("^([0-9]+)\\s+(.+)$").search(p)
			if mn:
				count = int(mn.get_string(1))
				p = mn.get_string(2).strip_edges()
		count = clampi(count, 1, 8)
		var want := Actions.norm(p)
		if want == "" or want in NOT_MONSTERS:
			continue
		var template: Dictionary = {}
		var got: Array = []
		for fuzzy in [false, true]:
			if not template.is_empty():
				break
			for m in state.monsters():
				var base := Actions.norm(state._base_name(str(m.name)))
				var hit: bool = base == want or (fuzzy and want.length() >= 4 and (base.contains(want) or want.contains(base)))
				if not hit:
					continue
				if template.is_empty():
					template = m
				if int(m.hp) > 0 and not state.in_combat(str(m.id)) and got.size() < count and not out.has(str(m.id)):
					got.append(str(m.id))
		if template.is_empty():
			for mm in Rules.MONSTERS:
				var it := Actions.norm(str(mm[0]).get_slice(" (", 0))
				var en := Actions.norm(str(mm[0]))
				if it == want or (want.length() >= 4 and (it.contains(want) or en.contains(want))):
					template = {"name": str(mm[0]).get_slice(" (", 0), "kind": "Mostro", "ac": int(mm[2]), "hp_max": int(mm[3]),
						"init_mod": int(mm[4]), "notes": str(mm[6]), "xp": Rules.cr_xp(str(mm[5]))}
					break
		if template.is_empty():
			template = {"name": p.left(1).to_upper() + p.substr(1), "kind": "Mostro", "ac": 12, "hp_max": 11, "init_mod": 1, "notes": "", "xp": 50}
		var base_name: String = state._base_name(str(template.name))
		while got.size() < count:
			var t := template.duplicate()
			t.hp_max = int(template.get("hp_max", 7))
			t.erase("id")
			var m2 := state.add_monster(t)
			got.append(str(m2.id))
		if count > 1:
			for i in got.size():
				state.find_entity(got[i]).name = "%s %d" % [base_name, i + 1]
		for id in got:
			state.find_entity(id).revealed = true
		out.append_array(got)
	state.touch()
	return out


func _combat_tick(delta: float) -> void:
	if state.ai_death != "" and not state.ini().active:
		state.ai_death = ""
	if _wait_call.is_valid():
		_wait -= delta
		_wait_max -= delta
		if _wait <= 0.0:
			var cb := _wait_call
			_wait_call = Callable()
			cb.call()
		return
	if not state.ini().active:
		return
	var cur: Dictionary = state.current_combatant()
	if cur.is_empty():
		return
	var key := "%d:%s" % [int(state.ini().round), str(cur.id)]
	if key == _turn_key:
		# a character whose phone has gone (and other phones still play):
		# after a short wait the turn passes, the fight does not stall
		if cur.type == "pc" and not state.online_chars.is_empty() and not state.online_chars.has(str(cur.ref)):
			_offline_wait += delta
			if _offline_wait >= OFFLINE_SECONDS:
				_offline_wait = 0.0
				var e: Dictionary = state.find_entity(str(cur.ref))
				add_feed("Tavolo", "%s non ha più un telefono collegato: salta il turno." % e.get("name", "?"), "info")
				state.next_turn()
		else:
			_offline_wait = 0.0
		return
	_offline_wait = 0.0
	_turn_key = key
	_turn_start(cur)


func _after(secs: float, cb: Callable) -> void:
	_wait = secs
	_wait_max = 30.0
	_wait_call = cb


func _turn_start(cur: Dictionary) -> void:
	var ref := str(cur.ref)
	var e: Dictionary = state.find_entity(ref)
	_ui_dirty = true
	if e.is_empty():
		state.next_turn()
		return
	if cur.type == "monster":
		if int(e.hp) <= 0:
			state.next_turn()
			return
		_after(0.4 if test_mode else 1.8, func(): _monster_turn_when_free(ref))
		return
	if int(e.hp) <= 0:
		if state.is_dead(e) or int(e.get("death_ok", 0)) >= 3:
			state.next_turn()
			return
		if not state.online_chars.has(ref):
			_death_roll(ref)
			return
		state.ai_death = ref
		var ask := "%s è a terra. Tira per restare in vita!" % e.name
		add_feed("Tavolo", "%s Premi il pulsante sul telefono: con 10 o più è un successo. Finora successi %d su 3, fallimenti %d su 3." % [ask, int(e.get("death_ok", 0)), int(e.get("death_ko", 0))], "combat")
		voice.say(ask)
		_after(DEATH_SECONDS, func(): _death_roll(ref))
		state.changed.emit()
		return
	var t2 := "Tocca a %s." % e.name
	var how := " Scegli l'azione sul telefono, poi Fine turno."
	if state.online_chars.is_empty():
		how = " Nessun telefono collegato: premete Fine turno qui quando avete finito."
	elif not state.online_chars.has(ref):
		how = " Nessun giocatore lo guida: se nessuno lo riprende dal telefono, salta il turno fra %d secondi." % int(OFFLINE_SECONDS)
	add_feed("Tavolo", t2 + how, "info")
	voice.say(t2)


func _on_player_death_save(cid: String, v: int) -> void:
	if state.ai_death == cid:
		_death_roll(cid, v)


## The death save of the character whose turn it is: everyone sees the die.
## v = value of a real d20, 0 = the app rolls.
func _death_roll(ref: String, v := 0) -> void:
	state.ai_death = ""
	_wait_call = Callable()
	var e: Dictionary = state.find_entity(ref)
	var cur: Dictionary = state.current_combatant()
	if cur.is_empty() or str(cur.ref) != ref or state.fallen(e) != "svenuto":
		return
	var real := v >= 1 and v <= 20
	var d := v if real else rng.randi_range(1, 20)
	state.death_save(ref, d)
	var what := "successo" if d >= 10 else ("due fallimenti" if d == 1 else "fallimento")
	var now := ""
	match state.fallen(e):
		"":
			what = "20 naturale"
			now = "%s si rialza con 1 PF!" % e.name
		"stabile":
			now = "Terzo successo: %s è stabile e non rischia più di morire." % e.name
		"morto":
			now = "Terzo fallimento: %s muore." % e.name
		_:
			now = "Successi %d su 3, fallimenti %d su 3." % [int(e.get("death_ok", 0)), int(e.get("death_ko", 0))]
	# kind "Morte": the phones show the outcome in words, no inspiration twice
	state.add_roll({"who": e.name, "who_id": ref, "who_type": "pc", "kind": "Morte", "dice": [{"s": 20, "v": d, "drop": false}],
		"mod": 0, "reason": "Tiro salvezza contro la morte", "formula": "1d20", "dc": 10, "manual": real, "target": now})
	add_feed("Tavolo", "%s tira contro la morte: %d, %s. %s" % [e.name, d, what, now], "combat")
	voice.say("%s: %d, %s. %s" % [e.name, d, what, now])
	_ui_dirty = true
	_after(0.4 if test_mode else 5.0, func(): _next_if(ref))


## Ends the turn of this character, unless it has already ended.
func _next_if(ref: String) -> void:
	if state.ini().active and str(state.current_combatant().get("ref", "")) == ref:
		state.next_turn()


## The monster acts once the narrator has finished speaking (or after 25 s).
func _monster_turn_when_free(ref: String) -> void:
	if narrator.busy and _wait_max > 5.0:
		_wait = 0.5
		_wait_call = func(): _monster_turn_when_free(ref)
		return
	monster_turn(ref)


func monster_turn(ref: String) -> void:
	var cur: Dictionary = state.current_combatant()
	if cur.is_empty() or str(cur.ref) != ref:
		return
	var m: Dictionary = state.find_entity(ref)
	var d := MonsterAI.choose(state, ref, rng)
	match str(d.kind):
		"skip":
			if int(m.get("hp", 0)) > 0:
				add_feed(str(m.name), "%s non può agire (%s)." % [m.name, d.why], "combat")
			state.next_turn()
		"flee":
			var txt := "%s fugge dal combattimento!" % m.name
			add_feed(str(m.name), txt, "combat")
			voice.say(txt)
			state.chronicle_add("combattimento", txt)
			state.combat_remove(str(cur.id))
			_check_end()
		"act":
			var mv := _monster_move(ref, d.action, d.targets)
			if str(mv.line) != "":
				add_feed(str(m.name), str(mv.line), "combat")
				voice.say(str(mv.line))
			if not bool(mv.dash):
				Reactions.act(state, ref, d.action, d.targets, {"adv": "auto", "live": true}, func(res): _monster_acted(str(m.name), res))
			# the turn ends once the characters have decided their reactions
			Reactions.after(state, func():
				if not _check_end():
					_after(0.4 if test_mode else 1.5, func(): _next_if(ref)))


func _monster_acted(who: String, res: Dictionary) -> void:
	var lines: Array = Actions.public_lines(state, res.get("lines", []))
	if not res.ok:
		if bool(res.get("cancelled", false)):
			return  # struck down by a reaction before it could act
		lines = ["%s esita (%s)." % [who, res.error]]
	add_feed(who, "\n".join(lines), "combat")
	voice.say(spoken(lines))


func _on_turn_clock(ref: String, what: String) -> void:
	var who := str(state.find_entity(ref).get("name", "?"))
	if what == "warn":
		if state.turn_secs() > 2 * int(state.CLOCK_WARN):
			voice.say("%s, dieci secondi." % who)
		return
	var txt := "Tempo scaduto: %s." % (("il turno di %s passa" if state.turn_auto() else "%s, chiudi il turno") % who)
	add_feed("Tavolo", txt, "combat")
	voice.say(txt)


## A character may react: the phone asks, and after a while the game goes on.
func _on_react() -> void:
	_ui_dirty = true
	var q: Dictionary = state.react_ask
	if q.is_empty():
		return
	var id := int(q.id)
	add_feed("Tavolo", "%s può reagire: la domanda è sul suo telefono." % state.find_entity(str(q.ref)).get("name", "?"), "info")
	get_tree().create_timer(state.REACT_SECONDS).timeout.connect(func():
		if int(state.react_ask.get("id", -1)) == id:
			Reactions.answer(state, ""))


## On the map in play a monster first walks toward its target until its
## attack reaches. When even running (Scatto) is not enough it only runs.
## Returns {line, dash}.
func _monster_move(ref: String, a: Dictionary, targets: Array) -> Dictionary:
	var none := {"line": "", "dash": false}
	if targets.is_empty() or (str(a.get("mode", "")) != "attack" and int(a.get("targets", 1)) == 0):
		return none  # areas: where they land is up to the story
	var tid := str(targets[0])
	var d0 := state.map_dist_m(ref, tid)
	if d0 < 0:
		return none
	var ranged := bool(a.get("ranged", false)) or str(a.get("mode", "")) != "attack"
	var want := 0
	if ranged:
		var r := Actions.range_of(a)
		want = maxi(1, int(float(r[0]) / 1.5)) if r.size() == 2 else 16
	else:
		want = 2 if Actions.is_reach(a) else 1
	if d0 <= want * 1.5 + 0.01 and state.sees(ref, tid):
		return none
	var m: Dictionary = state.find_entity(ref)
	var tname := str(state.find_entity(tid).get("name", "?"))
	var spent := state.monster_approach(ref, tid, want)
	if not state.sees(ref, tid) or (not ranged and state.map_dist_m(ref, tid) > want * 1.5 + 0.01):
		state.set_turn_flag("dash", ref)
		spent += state.monster_approach(ref, tid, want)
		return {"line": "%s corre verso %s (Scatto, %s m)." % [m.name, tname, GameState._m(1.5 * spent)], "dash": true}
	if spent == 0:
		return none
	return {"line": "%s si avvicina a %s (%s m)." % [m.name, tname, GameState._m(1.5 * spent)], "dash": false}


## Dnd The Game has no map tab: every fight gets a plain battle grid on the
## phones, characters on the left and monsters 9 m away on the right.
func _battle_map() -> void:
	# a picture the master loaded for this scene wins; otherwise one is drawn
	# for the place of the fight, square by square on the grid
	var mp: Dictionary = state.find_map(str(state.data.get("map_active", "")))
	if not mp.is_empty() and (str(mp.name).begins_with("Scena: ") or str(mp.name) == "Campo di battaglia"):
		mp = {}
	if mp.is_empty():
		var place := SceneArt.detect(_scene_text())
		var map_name := "Scena: " + SceneArt.title(place)
		for m2 in state.data.maps:
			if str(m2.get("name", "")) == map_name:
				mp = m2
		var info := SceneArt.make_map(place, 24, 16, _scene_text().to_lower().contains("notte"))
		if mp.is_empty():
			mp = state.add_map(map_name, info.img)
			if mp.is_empty():
				return
			state.update_map(str(mp.id), {"cell": float(SceneArt.CELL), "ox": 0.0, "oy": 0.0, "grid": true})
			mp = state.find_map(str(mp.id))
		# walls and props of the picture can't be walked through (maps drawn
		# before this kept none: same place, same picture, so they are added)
		if not mp.has("blocked"):
			mp["blocked"] = info.blocked
			mp["difficult"] = info.difficult
		if not mp.has("walls"):
			mp["walls"] = info.walls
			mp["low"] = info.low
	mp.tokens = []
	var n := GameState.map_size(mp)
	var pcs: Array = []
	var mons: Array = []
	for c in state.ini().combatants:
		(pcs if c.type == "pc" else mons).append(str(c.ref))
	for side in [[pcs, 6], [mons, 12]]:
		var refs: Array = side[0]
		for i in refs.size():
			var y: int = n.y / 2 - refs.size() + i * 2
			var sq := state.free_square(str(mp.id), int(side[1]), clampi(y, 0, n.y - 1), str(refs[i]))
			if sq.x >= 0:
				state.place_token(str(mp.id), str(refs[i]), sq.x, sq.y)
	state.set_map_active(str(mp.id))


## Where the fight is: the chapter outline, then the last master lines (the
## place word said last wins).
func _scene_text() -> String:
	var parts: Array = []
	var ch := story.chapter_info()
	if not ch.is_empty():
		parts.append(str(ch.get("title", "")) + " " + str(ch.get("text", "")).left(1400))
	var said: Array = []
	for i in range(story.transcript.size() - 1, -1, -1):
		if story.transcript[i].role == "assistant":
			said.push_front(str(story.transcript[i].text))
			if said.size() >= 3:
				break
	return " ".join(parts + said)


## Outcome lines as they are read aloud: the first three, without numbers in brackets.
static func spoken(lines: Array) -> String:
	var out: Array = []
	for l in lines.slice(0, 3):
		var s := str(l).strip_edges().replace("→", ",").replace(":", ",")
		out.append(s)
	return ". ".join(out) + "."


func _on_player_action(cid: String, title: String, lines: Array) -> void:
	var pub: Array = Actions.public_lines(state, lines)
	add_feed(str(state.find_entity(cid).get("name", "?")), "\n".join(pub), "combat")
	voice.say(spoken(pub))
	_check_end()


func _end_pc_turn(cid: String) -> void:
	var cur: Dictionary = state.current_combatant()
	if not state.ini().active or cur.is_empty() or str(cur.ref) != cid:
		return
	if state.ai_death == cid:  # the save cannot be skipped
		_death_roll(cid)
		return
	state.next_turn()


## Ends the fight when one side is down. Returns true when it ended.
func _check_end() -> bool:
	if not state.ini().active:
		return true
	var mons_up := 0
	var pcs_up := 0
	for c in state.ini().combatants:
		var e: Dictionary = state.find_entity(str(c.ref))
		if e.is_empty() or int(e.hp) <= 0:
			continue
		if c.type == "monster":
			mons_up += 1
		else:
			pcs_up += 1
	if mons_up > 0 and pcs_up > 0:
		return false
	var rounds := int(state.ini().round)
	var defeated: Array = []
	for id in state.ini().get("defeated", []):
		defeated.append(str(state.find_entity(str(id)).get("name", "")))
	state.combat_end()
	_turn_key = ""
	_wait_call = Callable()
	if pcs_up > 0:
		var txt := "Vittoria dopo %d round.%s" % [rounds, (" Sconfitti: " + ", ".join(defeated) + ".") if not defeated.is_empty() else " I nemici sono fuggiti."]
		# the companions have time to help: no more death saves
		var out: Array = []
		for e in state.characters():
			if state.fallen(e) == "svenuto":
				state.set_death(str(e.id), 3, 0)
			if state.fallen(e) == "stabile":
				out.append(str(e.name))
		if not out.is_empty():
			txt += " A terra ma stabili: %s. Si riprendono con un riposo." % ", ".join(out)
		add_feed("Tavolo", txt, "combat")
		_event("Il combattimento è finito. " + txt + " Descrivi la scena dopo la battaglia.")
	else:
		# nobody left to act: the game stood still (playtest). The party
		# wakes up later at 1 PF; the master can change it on the sheets.
		for e in state.characters():
			if int(e.hp) <= 0 and int(e.get("death_ko", 0)) < 3:
				state.set_condition(str(e.id), "Privo di sensi", false)
				e.hp = 1
				e.death_ok = 0
				e.death_ko = 0
		state.chronicle_add("sconfitta", "Il gruppo è sconfitto e perde i sensi")
		state.touch()
		add_feed("Tavolo", "Tutti i personaggi sono a terra. Il gruppo si risveglia più tardi con 1 PF (il master può cambiarlo nelle schede).", "combat")
		_event("Il combattimento è finito: tutti i personaggi hanno perso i sensi. Racconta come si risvegliano più tardi, feriti: catturati, salvati da qualcuno o lasciati lì. Non uccidere nessuno e non far agire i personaggi.")
	_ui_dirty = true
	return true


# --------------------------------------------------------------- side panel
func _refresh_side() -> void:
	lbl_campaign.text = "%s  ·  capitolo %d" % [state.data.get("name", ""), story.chapter]
	var n := net.client_list().size()
	lbl_clients.text = "%d telefoni" % n
	UI.clear(party_box)
	for e in state.characters():
		var st_txt := "%s  ·  PF %d/%d  ·  CA %d" % [state.status_of(e) if state.fallen(e) == "" else state.death_text(e).left(1).to_upper() + state.death_text(e).substr(1), int(e.hp), int(e.hp_max), int(e.ac)]
		var row := UI.vbox([UI.lbl(str(e.name) + ("  (telefono)" if state.online_chars.has(str(e.id)) else ""), 21, UI.TEXT),
			UI.lbl(st_txt, 16, UI.RED if int(e.hp) <= 0 else UI.DIM)], 0)
		var fl := state.fallen(e)
		if fl != "":
			var cid := str(e.id)
			row.add_child(UI.btn("Riporta in vita (1 PF)" if fl == "morto" else "Rianima (1 PF)", func(): _revive(cid), 40))
		party_box.add_child(row)
	UI.clear(combat_box)
	if not checks.is_empty():
		combat_box.add_child(UI.title("Prove in corso"))
		for rid in checks:
			var ck: Dictionary = checks[rid]
			var miss: Array = ck.chars.filter(func(c): return not ck.results.has(c)).map(func(c): return str(state.find_entity(c).get("name", "?")))
			combat_box.add_child(UI.wrap_lbl("%s - mancano: %s" % [ck.label, ", ".join(miss)], 17, UI.DIM))
		combat_box.add_child(UI.btn("Tira per chi manca", _roll_missing, 44))
	if not state.ini().active:
		if checks.is_empty():
			combat_box.add_child(UI.title("Nessun combattimento"))
			combat_box.add_child(UI.wrap_lbl("Quando il master fa partire uno scontro, i mostri giocano da soli e qui compare l'ordine dei turni.", 16, UI.DIM))
		return
	combat_box.add_child(UI.title("Round %d" % int(state.ini().round)))
	var cur: Dictionary = state.current_combatant()
	for c in state.ini().combatants:
		var e: Dictionary = state.find_entity(str(c.ref))
		if e.is_empty():
			continue
		var is_cur: bool = not cur.is_empty() and c.id == cur.id
		var down := int(e.hp) <= 0
		var txt := "%s %s  %s" % ["▶" if is_cur else "  ", c.name, (state.status_of(e) if not down else (state.death_text(e) if c.type == "pc" else "a terra"))]
		combat_box.add_child(UI.lbl(txt, 19, UI.GOLD if is_cur else (UI.DIM if down else UI.TEXT)))
	if not cur.is_empty() and cur.type == "pc":
		var cid := str(cur.ref)
		combat_box.add_child(UI.color_btn(("Tira contro la morte per %s" if state.ai_death == cid else "Fine turno di %s") % cur.name, Color(0.18, 0.42, 0.25), func(): _end_pc_turn(cid), 48))
	combat_box.add_child(_clock_row(true))
	combat_box.add_child(UI.btn("Ferma il combattimento", _stop_combat, 40))


## Healing or a spell used outside the app's own actions: the table decides.
func _revive(cid: String) -> void:
	var e := state.find_entity(cid)
	var was := state.fallen(e)
	if was == "":
		return
	state.revive(cid)
	if state.ai_death == cid:  # healed while the table waited for its save: a normal turn
		state.ai_death = ""
		_wait_call = Callable()
		_turn_start.call_deferred(state.current_combatant())
	var txt := "%s %s con 1 PF." % [e.name, "torna in vita" if was == "morto" else "riprende i sensi"]
	add_feed("Tavolo", txt, "info")
	story.add("user", "Tavolo", txt)
	_ui_dirty = true


func _clock_row(small := false) -> Control:
	var row = preload("res://scripts/clock_row.gd").new()
	row.setup(state, small)
	return row


func _stop_combat() -> void:
	state.combat_end()
	_turn_key = ""
	_wait_call = Callable()
	_init_wait = 0.0
	add_feed("Tavolo", "Combattimento interrotto.", "info")


func _process(delta: float) -> void:
	frame += 1
	voice.poll()
	state.undo_tick()
	# the time runs only while the character can really play
	state.turn_tick(delta, _wait_call.is_valid() or narrator.busy or voice.speaking())
	if btn_undo:
		btn_undo.disabled = not state.can_undo()
	_init_tick(delta)
	_combat_tick(delta)
	_reading_tick(delta)
	_gather_tick(delta)
	_sync_clock += delta
	# a reply being written reaches the phones about three times a second
	if _feed_dirty and _sync_clock > (0.35 if not _live.is_empty() else 0.8):
		_sync_clock = 0.0
		_feed_dirty = false
		_sync_phones(not _live.is_empty())
	if _ui_dirty:
		_ui_dirty = false
		_refresh_side()
	_save_clock += delta
	if _save_clock > 5.0:
		_save_clock = 0.0
		if state.save_pending:
			state.save_now()
	if screenshot_path != "" and frame == 90:
		var img := get_viewport().get_texture().get_image()
		img.save_png(screenshot_path)
		get_tree().quit()
