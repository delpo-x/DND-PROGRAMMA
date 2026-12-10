class_name Narrator
extends Node
## Local storyteller of Dnd The Game: streams replies from a model that runs
## on this PC through Ollama (http://127.0.0.1:11434). If Ollama is not
## running, it is started once ("ollama serve").
## A request with opts.cloud goes to Google Gemini instead (only when a key is
## set and today's calls are under the cap): used for the revision pass. The
## caller falls back to the local model when it fails.
## A request with opts.role (route, draft, secret) can also go to the
## OpenAI-compatible providers set for that role (Groq, NVIDIA NIM...). Each
## request walks a chain of backends: when one fails before writing a word,
## the next one is asked (see _chain_for).

signal chunk(text: String)
signal finished(full: String, ok: bool, tag: String)
signal status_changed(text: String)

const HOST := "127.0.0.1"
const PORT := 11434
const LOAD_TIMEOUT := 400.0  # seconds: the first reply also loads the model

## Chosen with tests/llm_bench.gd (see tests/llm_results/storico.csv).
const DEFAULT_MODEL := "gemma4:e4b-it-q4_K_M"

var model := DEFAULT_MODEL
var busy := false

# --- Gemini (optional, see ask with opts.cloud)
const GEMINI_HOST := "generativelanguage.googleapis.com"
const GEMINI_MODEL := "gemini-4-hydrogen"  # with thinking LOW: quick and careful
const GEMINI_CAP := 300  # calls per day: well under the free daily limit
const GEMINI_TIMEOUT := 25.0  # seconds without the first words: give up
const USAGE := "user://the_game/gemini_uso.json"
var usage_path := USAGE  # one file per key (the players' keys have their own)
var gemini_key := ""
var gemini_model := GEMINI_MODEL
var gemini_cap := GEMINI_CAP
var gemini_used := 0  # calls today
var gemini_day := ""
var gemini_blocked := ""  # why Gemini is off until tomorrow ("" = usable)
var persist_usage := true
var last_cloud := false  # the last request went to Gemini
var _cloud := false
var _cloud_retry := 0  # 1: asked again with "low", 2: without thinking settings
var _cloud_msgs: Array = []
var _cloud_opts := {}
var status := "Narratore non ancora usato"

# --- Claude (optional, see ask with opts.claude): Claude Code in print mode,
# with the login of the user's Claude subscription (no API key). It reads
# the prompt from a file and writes the answer to a file.
const CLAUDE_MODEL := "sonnet"
const CLAUDE_TIMEOUT := 60.0
var claude_on := false
var claude_path := ""  # claude.exe; "" = looked up (see find_claude)
var claude_model := CLAUDE_MODEL
var claude_blocked := ""  # why Claude is off ("" = usable)
var last_claude := false  # the last request went to Claude
var _claude := false
var _pid := -1
var _cdir := ""

# --- OpenAI-compatible providers (optional, see ask with opts.role)
const PROV_USAGE := "user://the_game/fornitori_uso.json"
const PROV_TIMEOUT := 25.0  # seconds without the first words: next backend
const PROV_COOL := 60000  # ms a provider rests after a failure
const ROLES := ["route", "draft", "secret"]
## Ready-made providers for the settings (the model can be changed there).
const PROVIDER_PRESETS := [
	{"name": "Groq", "url": "https://api.groq.com/openai/v1", "model": "openai/gpt-oss-120b", "roles": ["route", "draft", "secret"], "cap": 900},
	{"name": "NVIDIA NIM", "url": "https://integrate.api.nvidia.com/v1", "model": "nvidia/nemotron-3.5-lightning-30b-a3b", "roles": ["route", "draft", "secret"], "cap": 1000},
	{"name": "OpenRouter", "url": "https://openrouter.ai/api/v1", "model": "nvidia/nemotron-3-ultra-550b-a55b:free", "roles": ["draft", "secret"], "cap": 45},
	{"name": "Cerebras", "url": "https://api.cerebras.ai/v1", "model": "gpt-oss-120b", "roles": ["route", "draft", "secret"], "cap": 900},
	{"name": "Mistral", "url": "https://api.mistral.ai/v1", "model": "mistral-small-latest", "roles": ["draft", "secret"], "cap": 500},
]
## Default models the providers have retired: saved settings that still
## name one get the current default instead.
const RETIRED_MODELS := ["meta/llama-3.3-70b-instruct", "openai/gpt-oss-120b:free"]
## [{name, url, key, model, roles: Array, cap, on}], in the order they are tried.
var providers: Array = []
var prov_usage := {}  # name -> {day, used, blocked}
var local_fallback := true  # false: never this PC's model (the players' narrators)
var last_provider := ""  # name of the provider of the last request ("" = none)
var _prov := {}  # the provider being asked ({} = none)
var _prov_plain := false  # asked again without the optional fields
var _prov_cool := {}  # name -> ticks of its last failure
var _chain: Array = []  # backends still to try: "gemini", "local" or a provider
var _msgs: Array = []
var _opts := {}

var _http: HTTPClient
var _phase := 0  # 0 idle, 1 connecting, 2 waiting for the reply, 3 reading, 4 waiting before a retry
var _body := ""
var _buf := PackedByteArray()
var _full := ""
var _tag := ""
var _clock := 0.0
var _tried_start := false
var _err_body := ""
## Numbers Ollama gives at the end of the last reply: prompt_eval_count,
## eval_count, eval_duration (ns), load_duration (ns)...
var last_stats := {}


## Sends a chat. messages: [{role, content}]. opts: {max: tokens, tag, temp}.
## Returns false when a reply is still being written.
func ask(messages: Array, opts := {}) -> bool:
	if busy:
		return false
	busy = true
	_full = ""
	_tag = str(opts.get("tag", ""))
	_buf = PackedByteArray()
	_err_body = ""
	last_stats = {}
	_claude = bool(opts.get("claude", false)) and claude_ready()
	last_claude = _claude
	last_cloud = false
	last_provider = ""
	_cloud = false
	_prov = {}
	if _claude:
		if _claude_start(messages):
			return true
		_claude = false
		last_claude = false
		busy = false
		return false
	_msgs = messages
	_opts = opts
	_chain = _chain_for(opts)
	if _chain.is_empty():
		busy = false
		return false
	_next("")
	return true


## The backends of a request, in order. route: the providers, Gemini, this
## PC. draft and revision (opts.cloud): Gemini, the providers, this PC.
## secret: the providers, this PC. The rest: this PC only.
func _chain_for(opts: Dictionary) -> Array:
	var role := str(opts.get("role", ""))
	var provs: Array = providers.filter(func(p): return prov_ready(p, role)) if role != "" else []
	var out: Array = []
	if role == "route":
		out = provs + ["gemini"]
	elif bool(opts.get("cloud", false)):
		out = ["gemini"] + provs
	else:
		out = provs
	if local_fallback:
		out.append("local")
	return out


## Starts the next backend of the chain that can answer now; none left: the
## request fails with why.
func _next(why: String) -> void:
	if _http:
		_http.close()
	_buf = PackedByteArray()
	_err_body = ""
	_full = ""
	while not _chain.is_empty():
		var step = _chain.pop_front()
		if step is Dictionary:
			if not prov_ready(step, ""):
				continue
			_cloud = false
			_prov = step
			_prov_plain = false
			last_cloud = true  # a draft of a provider is good as Gemini's
			last_provider = str(step.name)
			_body = JSON.stringify(openai_body(_msgs, _opts, str(step.model), false))
			_prov_count(step)
			_connect()
			return
		if step == "gemini":
			if not cloud_ready():
				continue
			_prov = {}
			_cloud = true
			last_cloud = true
			last_provider = ""
			_cloud_msgs = with_schema(_msgs, _opts)
			_cloud_opts = _opts
			_cloud_retry = 0
			_body = JSON.stringify(gemini_body(_cloud_msgs, _opts, gemini_model, 0))
			_count_call()
			_connect()
			return
		_prov = {}
		_cloud = false
		last_cloud = false
		last_provider = ""
		_ask_local(_msgs, _opts)
		return
	_done(false, why if why != "" else "Nessun narratore disponibile")


## A backend failed: before any word, the next one of the chain is asked;
## after some words (already read to the table) the request fails.
func _fail(why: String) -> void:
	if not _prov.is_empty():
		_prov_cool[str(_prov.name)] = Time.get_ticks_msec()
	if _full == "" and not _chain.is_empty():
		if _tag != "secret" and _tag != "prep":
			_set_status(why + ": provo il prossimo narratore...")
		_next(why)
		return
	_done(false, why)


func _ask_local(messages: Array, opts: Dictionary) -> void:
	var options := {"temperature": float(opts.get("temp", 0.8)), "num_ctx": 4096,
		"num_predict": int(opts.get("max", 170)), "repeat_penalty": 1.1}
	# think false: models that reason before answering (qwen3.5, gemma4...)
	# would spend most of the time on hidden thoughts; the others ignore it
	var body := {"model": model, "messages": messages, "stream": true,
		"think": false, "keep_alive": "60m", "options": options}
	# a JSON schema: Ollama makes the model answer only with JSON of that shape
	if opts.has("format"):
		body["format"] = opts.format
	_body = JSON.stringify(body)
	_connect()


## Tag of the request being written ("" when idle).
func current_tag() -> String:
	return _tag if busy else ""


## Drops the request being written, without the finished signal. Closing the
## connection also stops Ollama, so the model is free at once.
func cancel() -> void:
	if not busy:
		return
	if _claude:
		_claude_kill()
	_phase = 0
	if _http:
		_http.close()
	busy = false


## Loads the model in memory, so the first real reply is not slow.
## Not needed when the story and the router run on remote narrators (the
## load would keep the narrator busy for minutes).
func warm_up() -> void:
	if remote_ready("route") and remote_ready("draft"):
		return
	ask([{"role": "user", "content": "Rispondi solo: pronto"}], {"max": 2, "tag": "warm"})


func _connect() -> void:
	_http = HTTPClient.new()
	_clock = 0.0
	if _cloud:
		if _http.connect_to_host(GEMINI_HOST, 443, TLSOptions.client()) != OK:
			_fail("Gemini non raggiungibile")
			return
		_phase = 1
		return
	if not _prov.is_empty():
		var u := split_url(str(_prov.url))
		if u.host == "" or _http.connect_to_host(u.host, u.port, TLSOptions.client() if u.tls else null) != OK:
			_fail("%s non raggiungibile" % _prov.name)
			return
		_phase = 1
		return
	if _http.connect_to_host(HOST, PORT) != OK:
		_connect_failed()
		return
	_phase = 1


func _set_status(t: String) -> void:
	status = t
	status_changed.emit(t)


func _connect_failed() -> void:
	if _cloud:
		_fail("Gemini non raggiungibile (internet?)")
		return
	if not _prov.is_empty():
		_fail("%s non raggiungibile (internet?)" % _prov.name)
		return
	if not _tried_start:
		_tried_start = true
		var pid := OS.create_process("ollama", ["serve"])
		if pid > 0:
			_set_status("Avvio di Ollama...")
			_phase = 4
			_clock = 0.0
			return
	_done(false, "Narratore spento: Ollama non risponde. Installalo da ollama.com e scarica il modello con: ollama pull " + model)


func _process(delta: float) -> void:
	if _phase == 0:
		return
	_clock += delta
	if _phase == 6:
		_claude_poll()
		return
	if _phase == 4:
		if _clock > 5.0:
			_connect()
		return
	_http.poll()
	var s := _http.get_status()
	var broken := s in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE,
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]
	match _phase:
		1:
			if s == HTTPClient.STATUS_CONNECTED and not _prov.is_empty():
				_http.request(HTTPClient.METHOD_POST, split_url(str(_prov.url)).path + "/chat/completions",
					["Content-Type: application/json", "Authorization: Bearer " + str(_prov.key)], _body)
				_phase = 2
				_clock = 0.0
				if _tag != "secret" and _tag != "prep":
					_set_status("Il narratore pensa (%s)..." % _prov.name)
			elif s == HTTPClient.STATUS_CONNECTED and _cloud:
				_http.request(HTTPClient.METHOD_POST, "/v1beta/models/%s:streamGenerateContent?alt=sse" % gemini_model.uri_encode(),
					["Content-Type: application/json", "x-goog-api-key: " + gemini_key], _body)
				_phase = 2
				_clock = 0.0
				_set_status("Gemini rilegge la bozza (%d di %d oggi)..." % [gemini_used, gemini_cap])
			elif s == HTTPClient.STATUS_CONNECTED:
				_http.request(HTTPClient.METHOD_POST, "/api/chat", ["Content-Type: application/json"], _body)
				_phase = 2
				_clock = 0.0
				if _tag == "secret" or _tag == "prep":
					pass  # silent work: the table must not see it
				elif _tag != "warm":
					_set_status("Il narratore pensa...")
				else:
					_set_status("Carico il modello %s (la prima volta serve un minuto)..." % model)
			elif broken or s == HTTPClient.STATUS_DISCONNECTED or _clock > (10.0 if _remote() else 6.0):
				_connect_failed()
		2:
			if s == HTTPClient.STATUS_BODY:
				_phase = 3
			elif s == HTTPClient.STATUS_CONNECTED and _http.has_response():
				_phase = 3
			elif broken or s == HTTPClient.STATUS_DISCONNECTED:
				_fail("Collegamento con %s interrotto" % _backend_name())
			elif _cloud and _clock > GEMINI_TIMEOUT:
				_fail("Gemini non risponde da troppo tempo")
			elif not _prov.is_empty() and _clock > PROV_TIMEOUT:
				_fail("%s non risponde da troppo tempo" % _prov.name)
			elif _clock > LOAD_TIMEOUT:
				_done(false, "Il modello non risponde da troppo tempo")
		3:
			if s == HTTPClient.STATUS_BODY:
				var part := _http.read_response_body_chunk()
				if part.size() > 0:
					_buf.append_array(part)
					_drain()
			else:
				_drain()
				if _phase == 3:
					if _http.get_response_code() != 200:
						if _cloud:
							_cloud_failed()
						elif not _prov.is_empty():
							_prov_failed()
						else:
							_done(false, _error_text())
					else:
						_done(true, "")
			if _cloud and _phase == 3 and _full == "" and _clock > GEMINI_TIMEOUT:
				_fail("Gemini non risponde da troppo tempo")
			elif not _prov.is_empty() and _phase == 3 and _full == "" and _clock > PROV_TIMEOUT:
				_fail("%s non risponde da troppo tempo" % _prov.name)


func _remote() -> bool:
	return _cloud or not _prov.is_empty()


func _backend_name() -> String:
	if _cloud:
		return "Gemini"
	if not _prov.is_empty():
		return str(_prov.name)
	return "Ollama"


func _error_text() -> String:
	var txt := _err_body + _buf.get_string_from_utf8()
	if txt.contains("not found"):
		return "Modello %s non trovato: aprilo con  ollama pull %s" % [model, model]
	return "Errore del narratore (%d): %s" % [_http.get_response_code(), txt.strip_edges().left(160)]


## Reads the complete lines of the reply (one JSON object per line).
func _drain() -> void:
	if _cloud:
		_drain_cloud()
		return
	if not _prov.is_empty():
		_drain_prov()
		return
	while _phase == 3:
		var nl := _buf.find(10)
		if nl < 0:
			return
		var line := _buf.slice(0, nl).get_string_from_utf8()
		_buf = _buf.slice(nl + 1)
		if line.strip_edges() == "":
			continue
		var j = JSON.parse_string(line)
		if not (j is Dictionary):
			continue
		if j.has("error"):
			_err_body = str(j.error)
			continue
		var piece := str(j.get("message", {}).get("content", ""))
		if piece != "":
			_full += piece
			if _tag != "warm":
				chunk.emit(piece)
		if bool(j.get("done", false)):
			last_stats = j
			_done(true, "")


func _done(ok: bool, why: String) -> void:
	_phase = 0
	if _http:
		_http.close()
	busy = false
	if ok:
		if _claude:
			_set_status("Narratore pronto (bozza Gemini, revisione Claude)")
		elif _cloud:
			_set_status("Narratore pronto (%s; revisione Gemini %d di %d oggi)" % [model, gemini_used, gemini_cap])
		elif not _prov.is_empty():
			if _tag != "secret":
				_set_status("Narratore pronto (%s, %s)" % [_prov.name, _prov.model])
		elif _tag != "secret":
			_set_status("Narratore pronto (%s, su questo PC)" % model)
	else:
		_set_status(why)
	# copies: GDScript passes members by reference, and the first listener may
	# start the next request (new _full and _tag) before the others hear this one
	var full := _full
	var tag := _tag
	finished.emit(full, ok, tag)


# -------------------------------------------------------------------- Gemini
## Gemini can be used now: a key, under today's cap, not blocked by Google.
func cloud_ready() -> bool:
	_roll_day()
	return gemini_key.strip_edges() != "" and gemini_blocked == "" and gemini_used < gemini_cap


## Short text for the settings: how many calls are left today.
func cloud_text() -> String:
	_roll_day()
	if gemini_key.strip_edges() == "":
		return "Gemini: manca la chiave"
	if gemini_blocked != "":
		return "Gemini fermo fino a domani: " + gemini_blocked
	return "Gemini: %d chiamate su %d oggi" % [gemini_used, gemini_cap]


## Loads today's count (the cap holds across restarts of the app).
func load_usage() -> void:
	if not persist_usage or not FileAccess.file_exists(usage_path):
		return
	var j = JSON.parse_string(FileAccess.get_file_as_string(usage_path))
	if j is Dictionary:
		gemini_day = str(j.get("day", ""))
		gemini_used = int(j.get("used", 0))
		gemini_blocked = str(j.get("blocked", ""))
	_roll_day()


func _roll_day() -> void:
	var today := Time.get_date_string_from_system()
	if gemini_day != today:
		gemini_day = today
		gemini_used = 0
		gemini_blocked = ""


func _count_call() -> void:
	_roll_day()
	gemini_used += 1
	_save_usage()


func _save_usage() -> void:
	if not persist_usage:
		return
	DirAccess.make_dir_recursive_absolute("user://the_game")
	var f := FileAccess.open(usage_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"day": gemini_day, "used": gemini_used, "blocked": gemini_blocked}))


## The request for Gemini: the system lines become the system instruction,
## "assistant" becomes "model", and turns of the same role are joined.
## step: 0 the shortest thinking the model knows (the first word must come
## quickly), 1 "low" (when the model refused the first), 2 no thinking settings.
static func gemini_body(messages: Array, opts: Dictionary, model_name: String, step := 0) -> Dictionary:
	var sys := PackedStringArray()
	var contents: Array = []
	for m in messages:
		var role := str(m.get("role", "user"))
		var text := str(m.get("content", ""))
		if role == "system":
			sys.append(text)
			continue
		role = "model" if role == "assistant" else "user"
		if not contents.is_empty() and contents.back().role == role:
			contents.back().parts[0].text += "\n\n" + text
		else:
			contents.append({"role": role, "parts": [{"text": text}]})
	var config := {"temperature": float(opts.get("temp", 0.8)),
		"maxOutputTokens": int(opts.get("max", 170)) + 600}  # thinking counts as output
	if step == 1:
		config["thinkingConfig"] = {"thinkingLevel": "low"}
	elif step == 0:
		if model_name.contains("2.5"):
			config["thinkingConfig"] = {"thinkingBudget": 128 if model_name.contains("pro") else 0}
		elif model_name.begins_with("gemini-4") or model_name.contains("hydrogen"):
			# Gemini 4: LOW is the lowest level (MINIMAL and budgets are refused)
			config["thinkingConfig"] = {"thinkingLevel": "LOW"}
		else:
			config["thinkingConfig"] = {"thinkingLevel": "minimal"}
	if opts.has("format"):
		config["responseMimeType"] = "application/json"
	var body := {"contents": contents, "generationConfig": config}
	if not sys.is_empty():
		body["systemInstruction"] = {"parts": [{"text": "\n\n".join(sys)}]}
	return body


## Text of one line of the Gemini stream ("data: {...}"); the hidden
## thoughts are skipped.
static func gemini_piece(line: String) -> String:
	var l := line.strip_edges()
	if not l.begins_with("data:"):
		return ""
	var parser := JSON.new()  # quiet: a broken line is only skipped
	if parser.parse(l.substr(5).strip_edges()) != OK or not parser.data is Dictionary:
		return ""
	var j: Dictionary = parser.data
	var out := ""
	for c in j.get("candidates", []):
		for p in c.get("content", {}).get("parts", []):
			if not bool(p.get("thought", false)):
				out += str(p.get("text", ""))
		break
	return out


func _drain_cloud() -> void:
	while _phase == 3:
		var nl := _buf.find(10)
		if nl < 0:
			return
		var line := _buf.slice(0, nl).get_string_from_utf8()
		_buf = _buf.slice(nl + 1)
		if _http.get_response_code() != 200:
			_err_body += line + "\n"
			continue
		var piece := gemini_piece(line)
		if piece != "":
			_full += piece
			chunk.emit(piece)


## Gemini answered with an error: thinking settings the model does not know
## are dropped once; a used-up quota or a wrong key stops Gemini for today.
func _cloud_failed() -> void:
	var code := _http.get_response_code()
	var txt := _err_body + _buf.get_string_from_utf8()
	if code == 400 and _cloud_retry < 2 and txt.to_lower().contains("think"):
		_cloud_retry += 1
		_buf = PackedByteArray()
		_err_body = ""
		_body = JSON.stringify(gemini_body(_cloud_msgs, _cloud_opts, gemini_model, _cloud_retry))
		_http.close()
		_connect()
		return
	if code == 429:
		gemini_blocked = "limite di uso raggiunto"
	elif code in [401, 403]:
		gemini_blocked = "chiave non valida"
	elif code == 404:
		gemini_blocked = "modello %s non trovato" % gemini_model
	if gemini_blocked != "":
		_save_usage()
	var msg := ""
	var j = JSON.parse_string(txt.strip_edges())
	if j is Dictionary and j.has("error"):
		msg = str(j.error.get("message", ""))
	_fail("Gemini (%d): %s" % [code, (gemini_blocked if gemini_blocked != "" else msg).left(140)])


# ----------------------------------------------------------------- providers
## A provider can answer now: switched on, with key, address and model, under
## today's cap, not blocked today, not resting after a failure, and set for
## this role ("" = any role).
func prov_ready(p: Dictionary, role: String) -> bool:
	if not bool(p.get("on", true)) or str(p.get("key", "")).strip_edges() == "" \
			or str(p.get("url", "")).strip_edges() == "" or str(p.get("model", "")).strip_edges() == "":
		return false
	if role != "" and not role in p.get("roles", []):
		return false
	var u := _prov_day(str(p.name))
	if str(u.blocked) != "" or int(u.used) >= int(p.get("cap", 1000)):
		return false
	return Time.get_ticks_msec() - int(_prov_cool.get(str(p.name), -PROV_COOL - 1)) > PROV_COOL


## Some remote narrator (Gemini or a provider) can take this role now.
func remote_ready(role: String) -> bool:
	if role == "route" or role == "draft":
		if cloud_ready():
			return true
	return providers.any(func(p): return prov_ready(p, role))


## Short text for the settings: today's calls of a provider.
func prov_text(name: String) -> String:
	var u := _prov_day(name)
	if str(u.blocked) != "":
		return "fermo fino a domani: " + str(u.blocked)
	return "%d chiamate oggi" % int(u.used)


## Today's line of a provider in prov_usage (a new day starts from zero).
func _prov_day(name: String) -> Dictionary:
	var today := Time.get_date_string_from_system()
	var u: Dictionary = prov_usage.get(name, {})
	if str(u.get("day", "")) != today:
		u = {"day": today, "used": 0, "blocked": ""}
		prov_usage[name] = u
	return u


func _prov_count(p: Dictionary) -> void:
	var u := _prov_day(str(p.name))
	u.used = int(u.used) + 1
	_save_prov_usage()


func load_prov_usage() -> void:
	if not persist_usage or not FileAccess.file_exists(PROV_USAGE):
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(PROV_USAGE)) == OK and parser.data is Dictionary:
		prov_usage = parser.data


func _save_prov_usage() -> void:
	if not persist_usage:
		return
	DirAccess.make_dir_recursive_absolute("user://the_game")
	var f := FileAccess.open(PROV_USAGE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(prov_usage))


## host, port, tls and path of a base address like https://api.groq.com/openai/v1
static func split_url(url: String) -> Dictionary:
	var u := url.strip_edges()
	var tls := true
	if u.begins_with("https://"):
		u = u.substr(8)
	elif u.begins_with("http://"):
		u = u.substr(7)
		tls = false
	var slash := u.find("/")
	var host := u if slash < 0 else u.left(slash)
	var path := "" if slash < 0 else u.substr(slash).rstrip("/")
	var port := 443 if tls else 80
	if host.contains(":"):
		port = int(host.get_slice(":", 1))
		host = host.get_slice(":", 0)
	return {"host": host, "port": port, "tls": tls, "path": path}


## Models that reason before answering: they get a short reasoning and room
## for it in the output.
static func reasoning_model(model_name: String) -> bool:
	var m := model_name.to_lower()
	return m.contains("gpt-oss") or m.contains("nemotron") or m.contains("qwen3") or m.contains("-r1") or m.contains("reason") or m.contains("think")


## The messages with the JSON shape the answer must have (remote narrators
## only get "a JSON object", not the schema Ollama enforces).
static func with_schema(messages: Array, opts: Dictionary) -> Array:
	if not opts.has("format") or not opts.format is Dictionary:
		return messages
	var out := messages.duplicate(true)
	out.insert(0, {"role": "system", "content": "Rispondi solo con un oggetto JSON con questa forma (JSON Schema): " + JSON.stringify(opts.format)})
	return out


## The request for an OpenAI-compatible provider. plain: without the
## optional fields (JSON mode, reasoning effort) a provider may refuse.
static func openai_body(messages: Array, opts: Dictionary, model_name: String, plain: bool) -> Dictionary:
	var think := reasoning_model(model_name)
	var body := {"model": model_name, "messages": with_schema(messages, opts), "stream": true,
		"temperature": float(opts.get("temp", 0.8)),
		"max_tokens": int(opts.get("max", 170)) + (600 if think else 0)}
	if not plain:
		if opts.has("format"):
			body["response_format"] = {"type": "json_object"}
		if think:
			body["reasoning_effort"] = "none" if model_name.to_lower().contains("qwen3") else "low"
	return body


## Text of one line of an OpenAI-style stream ("data: {...}"); the
## reasoning is skipped. "[DONE]" gives "".
static func openai_piece(line: String) -> String:
	var l := line.strip_edges()
	if not l.begins_with("data:"):
		return ""
	var parser := JSON.new()
	if parser.parse(l.substr(5).strip_edges()) != OK or not parser.data is Dictionary:
		return ""
	var j: Dictionary = parser.data
	for c in j.get("choices", []):
		var d = c.get("delta", c.get("message", {}))
		if d is Dictionary and d.get("content") != null:
			return str(d.get("content", ""))
		break
	return ""


func _drain_prov() -> void:
	while _phase == 3:
		var nl := _buf.find(10)
		if nl < 0:
			return
		var line := _buf.slice(0, nl).get_string_from_utf8()
		_buf = _buf.slice(nl + 1)
		if _http.get_response_code() != 200:
			_err_body += line + "\n"
			continue
		if line.strip_edges() == "data: [DONE]":
			_done(true, "")
			return
		var piece := openai_piece(line)
		if piece != "":
			_full += piece
			if _tag != "warm":
				chunk.emit(piece)


## A provider answered with an error: optional fields it refused are dropped
## once; a used-up day or a wrong key stops it for today, a busy minute only
## rests it; then the next backend of the chain is asked.
func _prov_failed() -> void:
	var code := _http.get_response_code()
	var txt := _err_body + _buf.get_string_from_utf8()
	var name := str(_prov.name)
	if code == 400 and not _prov_plain:
		_prov_plain = true
		_buf = PackedByteArray()
		_err_body = ""
		_body = JSON.stringify(openai_body(_msgs, _opts, str(_prov.model), true))
		_http.close()
		_connect()
		return
	var u := _prov_day(name)
	var low := txt.to_lower()
	if code == 429 and (low.contains("per day") or low.contains("daily") or low.contains("rpd") or low.contains("tpd")):
		u.blocked = "limite del giorno raggiunto"
	elif code in [401, 403]:
		u.blocked = "chiave non valida"
	elif code == 404:
		u.blocked = "modello %s non trovato" % _prov.model
	if str(u.blocked) != "":
		_save_prov_usage()
	var msg := ""
	var parser := JSON.new()
	if parser.parse(txt.strip_edges()) == OK and parser.data is Dictionary and parser.data.has("error"):
		var e = parser.data.error
		msg = str(e.get("message", "")) if e is Dictionary else str(e)
	_fail("%s (%d): %s" % [name, code, (str(u.blocked) if str(u.blocked) != "" else msg).left(140)])


# -------------------------------------------------------------------- Claude
## Claude can revise now: switched on, claude.exe found, not blocked.
func claude_ready() -> bool:
	if not claude_on or claude_blocked != "":
		return false
	if claude_path == "" or not FileAccess.file_exists(claude_path):
		claude_path = find_claude()
	return claude_path != ""


func claude_text() -> String:
	if not claude_on:
		return "Claude spento."
	if claude_blocked != "":
		return "Claude fermo: " + claude_blocked
	if find_claude() == "":
		return "Claude Code non trovato su questo PC."
	return "Claude pronto (%s)." % claude_model


## claude.exe: the one installed on its own (~/.local/bin), else the newest
## copy that comes with the Claude desktop app.
static func find_claude() -> String:
	var home := OS.get_environment("USERPROFILE")
	for p in [home + "\\.local\\bin\\claude.exe", OS.get_environment("APPDATA") + "\\npm\\claude.cmd"]:
		if FileAccess.file_exists(p):
			return p
	var best := ""
	var best_ver := ""
	var root := OS.get_environment("LOCALAPPDATA") + "\\Claude-Data"
	for inst in DirAccess.get_directories_at(root):
		var cc: String = root + "\\" + inst + "\\claude-code"
		for ver in DirAccess.get_directories_at(cc):
			for h in DirAccess.get_directories_at(cc + "\\" + ver):
				var exe: String = cc + "\\" + ver + "\\" + h + "\\claude.exe"
				if FileAccess.file_exists(exe) and _ver_key(ver) > best_ver:
					best_ver = _ver_key(ver)
					best = exe
	return best


static func _ver_key(v: String) -> String:
	var out := ""
	for part in v.split("."):
		out += part.lpad(6, "0")
	return out


## The chat as one text for Claude: the system messages become its system
## prompt, the rest a transcript ending with the last request.
static func claude_prompt(messages: Array) -> Array:
	var sys: Array = []
	var talk: Array = []
	for m in messages:
		var c := str(m.get("content", ""))
		match str(m.get("role", "")):
			"system":
				sys.append(c)
			"assistant":
				talk.append("### Il master (tu) ha scritto:\n" + c)
			_:
				talk.append("### Messaggio:\n" + c)
	talk.append("Rispondi solo con il testo richiesto nell'ultimo messaggio, in italiano, senza commenti.")
	return ["\n\n".join(sys), "\n\n".join(talk)]


func _claude_start(messages: Array) -> bool:
	_cdir = OS.get_environment("TEMP") + "\\dndtavolo"
	DirAccess.make_dir_recursive_absolute(_cdir)
	var parts := claude_prompt(messages)
	for f in [["sys.txt", parts[0]], ["in.txt", parts[1]]]:
		var fa := FileAccess.open(_cdir + "\\" + f[0], FileAccess.WRITE)
		if fa == null:
			return false
		fa.store_string(f[1])
		fa.close()
	for f in ["out.txt", "err.txt", "code.txt"]:
		DirAccess.remove_absolute(_cdir + "\\" + f)
	# no tools, no MCP servers, no settings or CLAUDE.md of other folders:
	# only the text in, the text out
	var bat := "@echo off\r\ncd /d \"%~dp0\"\r\n\"" + claude_path + "\" -p --model " + claude_model \
		+ " --tools \"\" --strict-mcp-config --setting-sources local --no-session-persistence --disable-slash-commands" \
		+ " --system-prompt-file \"%~dp0sys.txt\" < \"%~dp0in.txt\" > \"%~dp0out.txt\" 2> \"%~dp0err.txt\"\r\n" \
		+ "(echo %ERRORLEVEL%)> \"%~dp0code.txt\"\r\n"  # in brackets: "echo 0> f" would redirect stream 0
	var fb := FileAccess.open(_cdir + "\\run.bat", FileAccess.WRITE)
	if fb == null:
		return false
	fb.store_string(bat)
	fb.close()
	_pid = OS.create_process("cmd.exe", ["/c", _cdir + "\\run.bat"])
	if _pid <= 0:
		return false
	_clock = 0.0
	_phase = 6
	_set_status("Claude rilegge la bozza...")
	return true


func _claude_poll() -> void:
	if not OS.is_process_running(_pid):  # the files are complete only when the batch has ended
		var code := FileAccess.get_file_as_string(_cdir + "\\code.txt").strip_edges()
		var out := FileAccess.get_file_as_string(_cdir + "\\out.txt").strip_edges()
		var err := FileAccess.get_file_as_string(_cdir + "\\err.txt").strip_edges()
		if code == "0" and out != "":
			_full = out
			if _tag != "warm":
				chunk.emit(out)
			_done(true, "")
			return
		var why := (out + " " + err).strip_edges()
		if why.to_lower().contains("auth") or why.to_lower().contains("login"):
			claude_blocked = "accesso scaduto: serve claude auth login"
		elif why.to_lower().contains("limit"):
			claude_blocked = "limite dell'abbonamento raggiunto"
		_done(false, "Claude: " + (claude_blocked if claude_blocked != "" else why.left(140)))
		return
	if _clock > CLAUDE_TIMEOUT:
		_claude_kill()
		_done(false, "Claude non risponde")


func _claude_kill() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.execute("taskkill", ["/F", "/T", "/PID", str(_pid)])
	_pid = -1
