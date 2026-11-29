extends SceneTree
# Tries one real revision with Claude Code (the user's Claude login).
# godot --headless --path . -s tests/claude_try.gd

var nr: Narrator
var got := false


func _init() -> void:
	print("claude.exe: ", Narrator.find_claude())
	var p := Narrator.claude_prompt([{"role": "system", "content": "Sei il master."}, {"role": "user", "content": "Apro la porta."},
		{"role": "assistant", "content": "La porta si aprono."}, {"role": "user", "content": "[Correggi la bozza.]"}])
	print("prompt ok: ", p[0] == "Sei il master." and str(p[1]).contains("Il master (tu)") and str(p[1]).contains("[Correggi la bozza.]"))
	nr = Narrator.new()
	root.add_child.call_deferred(nr)
	nr.claude_on = true
	nr.finished.connect(func(full, ok, tag):
		print("ok=", ok, " tag=", tag, " status=", nr.status)
		print("testo: ", full)
		got = true)
	var t0 := Time.get_ticks_msec()
	var started := nr.ask([{"role": "system", "content": "Sei un correttore di bozze italiano."},
		{"role": "user", "content": "[Correggi l'italiano di questa frase e scrivi solo la frase: La nebbia salgono dal fiume e i ponti trema.]"}],
		{"tag": "rev", "claude": true})
	print("partito: ", started)
	while not got and Time.get_ticks_msec() - t0 < 70000:
		await process_frame
	print("secondi: ", (Time.get_ticks_msec() - t0) / 1000.0)
	quit()
