class_name Voice
extends RefCounted
## Spoken master, free and offline. Two engines:
## - Piper (neural voices, much more natural): a "piper" folder next to the
##   app with piper.exe and one or more *.onnx voices. One Piper process runs
##   in the background; every sentence becomes a WAV file in a temporary
##   folder, played in order.
## - the system's own text-to-speech (Windows and Android voices) otherwise.
## Streamed text is spoken one sentence at a time, so the voice starts before
## the whole reply is written.

var enabled := true
var available := false
var voice_id := ""
var voice_name := ""
var rate := 1.0
var volume := 90

var _buf := ""
var _muted_rest := false  # set by stop(): the rest of the reply stays silent
var _in_tag := false  # inside a [[TAG]], which is never read aloud

const PIPER_PREFIX := "piper:"
var piper_dir := ""  # folder with piper.exe and the voices; "" = look next to the app
var _player: AudioStreamPlayer = null
var _piper_pid := -1
var _piper_pipe: FileAccess = null
var _piper_out := ""  # folder Piper writes one WAV per sentence into
var _piper_model := ""
var _sent := 0  # sentences given to Piper
var _done := 0  # WAV files taken from the folder (played or skipped)
var _skip_to := 0  # files up to this count are dropped unheard (after stop())
var _queue: Array = []  # WAV paths ready to play, in order
## Every Piper sentence is also copied here and passed to on_clip, so phones
## and the shared screen can play the same voice (NetServer serves the folder).
const WEB_DIR := "user://voce_web"
const WEB_KEEP := 40  # clips kept for slow phones
var on_clip := Callable()  # func(file_name: String)
var _clip_n := 0


## The node that plays Piper's audio (call once, before setup()).
func attach(parent: Node) -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "VoicePlayer"
	parent.add_child(_player)


func is_piper() -> bool:
	return available and voice_id.begins_with(PIPER_PREFIX)


## Folder with piper.exe: next to the exported app, or app/piper in the editor.
func piper_home() -> String:
	if piper_dir != "":
		return piper_dir
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://piper")
	return OS.get_executable_path().get_base_dir().path_join("piper")


## Piper voices found: [{id, name, language}], like DisplayServer.tts_get_voices().
func piper_voices() -> Array:
	var out: Array = []
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return out
	var home := piper_home()
	if not FileAccess.file_exists(home.path_join("piper.exe")):
		return out
	for f in DirAccess.get_files_at(home):
		if f.ends_with(".onnx") and FileAccess.file_exists(home.path_join(f + ".json")):
			var nm := f.get_basename()  # it_IT-paola-medium
			var parts := nm.split("-")
			var label := parts[1].capitalize() if parts.size() > 1 else nm
			out.append({"id": PIPER_PREFIX + f, "name": label + " (Piper)", "language": parts[0] if parts.size() > 0 else ""})
	return out


func setup(wanted_id := "") -> void:
	available = false
	if DisplayServer.get_name() == "headless":
		return
	var all: Array = piper_voices()
	if ProjectSettings.get_setting("audio/general/text_to_speech", false):
		all += DisplayServer.tts_get_voices()
	var it: Array = all.filter(func(v): return str(v.get("language", "")).to_lower().begins_with("it"))
	var pool: Array = it if not it.is_empty() else all
	if pool.is_empty():
		_piper_stop()
		return
	var pick: Dictionary = pool[0]  # Piper first: it sounds far better
	for v in pool:
		if str(v.get("id", "")) == wanted_id:
			pick = v
	voice_id = str(pick.get("id", ""))
	voice_name = str(pick.get("name", voice_id))
	available = true
	if voice_id.begins_with(PIPER_PREFIX):
		if not _piper_start(voice_id.substr(PIPER_PREFIX.length())):
			# Piper does not start: fall back to the system voice
			var sys: Array = all.filter(func(v): return not str(v.get("id", "")).begins_with(PIPER_PREFIX))
			available = not sys.is_empty()
			if available:
				voice_id = str(sys[0].get("id", ""))
				voice_name = str(sys[0].get("name", voice_id))
	else:
		_piper_stop()


func voices() -> Array:
	if not available:
		return []
	var all: Array = piper_voices()
	if ProjectSettings.get_setting("audio/general/text_to_speech", false):
		all += DisplayServer.tts_get_voices()
	return all


func _piper_start(model: String) -> bool:
	if _piper_pid > 0 and model == _piper_model and OS.is_process_running(_piper_pid):
		return true
	_piper_stop()
	if _player == null:
		return false
	var home := piper_home()
	_piper_out = OS.get_user_data_dir().path_join("voce_piper")
	DirAccess.make_dir_recursive_absolute(_piper_out)
	_clear_out()
	var args := ["--model", home.path_join(model), "--output_dir", _piper_out,
		"--length_scale", str(snappedf(1.0 / clampf(rate, 0.5, 2.0), 0.01)), "--sentence_silence", "0.15"]
	var info: Dictionary = OS.execute_with_pipe(home.path_join("piper.exe"), args, false)
	if info.is_empty():
		return false
	_piper_pid = int(info.get("pid", -1))
	_piper_pipe = info.get("stdio")
	_piper_model = model
	_sent = 0
	_done = 0
	_skip_to = 0
	_queue.clear()
	return _piper_pid > 0 and _piper_pipe != null


func _piper_stop() -> void:
	if _piper_pid > 0 and OS.is_process_running(_piper_pid):
		OS.kill(_piper_pid)
	_piper_pid = -1
	_piper_pipe = null
	_piper_model = ""
	_queue.clear()
	if _player:
		_player.stop()


func _clear_out() -> void:
	if _piper_out == "":
		return
	for f in DirAccess.get_files_at(_piper_out):
		DirAccess.remove_absolute(_piper_out.path_join(f))


## Call when the app closes: the Piper process must not outlive it.
func shutdown() -> void:
	_piper_stop()
	_clear_out()
	for f in DirAccess.get_files_at(WEB_DIR):
		DirAccess.remove_absolute(WEB_DIR.path_join(f))


## A WAV is complete when its RIFF size matches the file size.
static func wav_complete(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 44:
		return false
	if f.get_buffer(4).get_string_from_ascii() != "RIFF":
		return false
	return f.get_32() + 8 == f.get_length()


## Call every frame: picks up the sentences Piper has finished and plays them.
func poll() -> void:
	if not is_piper() or _piper_out == "":
		return
	if _done < _sent:
		var files: Array = Array(DirAccess.get_files_at(_piper_out)).filter(func(f): return f.ends_with(".wav"))
		files.sort()  # Piper names them by time: sorted = spoken order
		for f in files:
			var path := _piper_out.path_join(f)
			if _queue.has(path) or not wav_complete(path):
				continue
			_done += 1
			if _done <= _skip_to:
				DirAccess.remove_absolute(path)
			else:
				_queue.append(path)
	if _player and not _player.playing and not _queue.is_empty():
		var path: String = _queue.pop_front()
		var st := AudioStreamWAV.load_from_file(path)
		_share(path)
		DirAccess.remove_absolute(path)
		if st:
			_player.stream = st
			_player.volume_db = linear_to_db(maxf(volume, 1) / 100.0)
			_player.play()


## Copies a sentence's WAV for the phones and drops the oldest copies.
func _share(path: String) -> void:
	if not on_clip.is_valid():
		return
	DirAccess.make_dir_recursive_absolute(WEB_DIR)
	_clip_n += 1
	var fname := "v%d_%d.wav" % [Time.get_ticks_msec(), _clip_n]
	if DirAccess.copy_absolute(path, WEB_DIR.path_join(fname)) != OK:
		return
	var old: Array = Array(DirAccess.get_files_at(WEB_DIR)).filter(func(f): return f.ends_with(".wav"))
	old.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	while old.size() > WEB_KEEP:
		DirAccess.remove_absolute(WEB_DIR.path_join(old.pop_front()))
	on_clip.call(fname)


## Text as it should be read aloud: no tags, markdown or stage symbols.
static func clean(t: String) -> String:
	var s := RegEx.create_from_string("\\[\\[[^\\]]*\\]\\]").sub(t, " ", true)
	var cut := s.find("[[")
	if cut >= 0:
		s = s.left(cut)
	for ch in ["*", "#", "_", "`", "→", "»", "«"]:
		s = s.replace(ch, " ")
	s = RegEx.create_from_string("\\([^)]*\\)").sub(s, "", true)
	s = RegEx.create_from_string("\\s+").sub(s, " ", true)
	return s.strip_edges()


func say(text: String) -> void:
	if not enabled or not available:
		return
	var t := clean(text)
	if t == "":
		return
	if is_piper():
		if _piper_pipe == null or not OS.is_process_running(_piper_pid):
			if not _piper_start(voice_id.substr(PIPER_PREFIX.length())):
				return
		_piper_pipe.store_line(t)  # one line = one sentence = one WAV
		_piper_pipe.flush()
		_sent += 1
		return
	DisplayServer.tts_speak(t, voice_id, volume, 1.0, rate, 0, false)


func stop() -> void:
	_buf = ""
	_muted_rest = true
	if is_piper():
		_skip_to = _sent  # what Piper is still writing is dropped unheard
		for path in _queue:
			DirAccess.remove_absolute(path)
		_queue.clear()
		if _player:
			_player.stop()
	elif available:
		DisplayServer.tts_stop()


func speaking() -> bool:
	if is_piper():
		return (_player != null and _player.playing) or not _queue.is_empty() or _done < _sent
	return available and DisplayServer.tts_is_speaking()


## Start of a streamed reply.
func begin() -> void:
	_buf = ""
	_muted_rest = false
	_in_tag = false


## A new piece of the reply: every finished sentence is spoken right away.
func feed(piece: String) -> void:
	if _muted_rest:
		return
	_buf += piece
	# markers are skipped, the text after them (often "Cosa fate?") is read
	while true:
		if _in_tag:
			var close := _buf.find("]]")
			if close < 0:
				return
			_buf = _buf.substr(close + 2)
			_in_tag = false
		var tag := _buf.find("[[")
		if tag < 0:
			break
		say(_buf.left(tag))
		_buf = _buf.substr(tag + 2)
		_in_tag = true
	while true:
		var best := -1
		for mark in [". ", "! ", "? ", "… ", ".\n", "!\n", "?\n", "\n\n"]:
			var i := _buf.find(mark)
			if i >= 0 and (best < 0 or i < best):
				best = i
		if best < 0:
			return
		say(_buf.left(best + 1))
		_buf = _buf.substr(best + 1)


## End of the reply: what is left is spoken.
func end() -> void:
	if not _muted_rest and not _in_tag:
		say(_buf)
	_buf = ""
