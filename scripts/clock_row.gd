extends HFlowContainer
## Turn timer of the characters: how long, what happens at the end, the
## countdown with pause and more time. Used by the master app and by Dnd The
## Game; the clock itself is in GameState (turn_tick).

const TIMES := [0, 30, 45, 60, 90, 120, 180, 300]

var state: GameState
var opt: OptionButton
var chk: CheckBox
var lbl: Label
var btn_pause: Button
var btn_more: Button


## `small`: only the countdown with its buttons (the side panel).
func setup(st: GameState, small := false) -> void:
	state = st
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 6)
	if not small:
		opt = UI.option(TIMES.map(time_name), 0, func(_i): _set_timer(), 170)
		chk = UI.check("Allo scadere passa il turno", state.turn_auto(), func(_on): _set_timer())
		add_child(UI.named(UI.hbox([UI.lbl("Timer del turno", 20, UI.DIM), opt], 8), "Timer del turno"))
		add_child(chk)
	lbl = UI.lbl("", 26, UI.ACCENT)
	btn_pause = UI.btn("Pausa", func(): state.clock_pause(not state.clock_paused), 44)
	btn_more = UI.btn("+30 secondi", func(): state.clock_add(30), 44)
	for c in [lbl, btn_pause, btn_more]:
		add_child(c)
	_process(0.0)


static func time_name(s: int) -> String:
	if s == 0:
		return "Spento"
	if s < 60:
		return "%d secondi" % s
	if s % 60:
		return "%d min e %d s" % [s / 60, s % 60]
	return "1 minuto" if s == 60 else "%d minuti" % (s / 60)


func _set_timer() -> void:
	state.set_turn_timer(TIMES[opt.selected], chk.button_pressed)


func _process(_delta: float) -> void:
	if opt:
		var i := TIMES.find(state.turn_secs())
		if opt.selected != i:
			opt.select(i)
		if chk.button_pressed != state.turn_auto():
			chk.set_pressed_no_signal(state.turn_auto())
		chk.visible = state.turn_secs() > 0
	var v := state.clock_view()
	var on := not v.is_empty()
	lbl.visible = on
	btn_pause.visible = on
	btn_more.visible = on
	if not on:
		return
	var txt := "%s  %s" % [v.name, GameState.clock_text(v.left)]
	if state.clock_paused:
		txt += "  in pausa"
	if lbl.text != txt:
		lbl.text = txt
		lbl.add_theme_color_override("font_color", UI.RED if float(v.left) <= state.CLOCK_WARN else UI.ACCENT)
	var b := "Riprendi" if state.clock_paused else "Pausa"
	if btn_pause.text != b:
		btn_pause.text = b
