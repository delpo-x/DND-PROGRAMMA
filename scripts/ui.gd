class_name UI
extends RefCounted
## Small helpers to build big, touch-friendly controls in code.

# Cool graphite, flat surfaces. Colour is information: ember is the main
# action and whoever is acting, red the enemies and what removes, blue the
# allies, green healing and "on", violet magic, yellow a warning.
const ACCENT := Color("ff7a45")
const ON_ACCENT := Color("1d0d05")  # text on a filled ember button
const RED := Color("ff5470")
const INFO := Color("58b4ff")
const GREEN := Color("3ddc97")
const MAGIC := Color("a994ff")
const WARN := Color("ffc24b")
const HEAD := Color("ffffff")
const TEXT := Color("eaf0f5")
# secondary text: at least 4.5:1 on every panel (WCAG AA)
const DIM := Color("9fb0bf")
# keyboard focus ring and field borders: at least 3:1 on the background
const FOCUS := Color("ffd0b8")
const FIELD_LINE := Color("647689")
const LINE := Color("33404d")
const BG := Color("0e1217")
const FIELD := Color("0a0d11")
const PANEL := Color("171d24")
const PANEL2 := Color("222a33")

static var _display: Font
static var _body: Font


## Narrow DIN-like face for titles, tabs, numbers and big buttons. Only fonts
## already on the device (Windows: Bahnschrift; Android: Roboto Condensed).
static func display_font() -> Font:
	if _display == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "sans-serif-condensed", "sans-serif"])
		f.font_weight = 600
		_display = f
	return _display


static func body_font() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Roboto", "Noto Sans", "sans-serif"])
		_body = f
	return _body


## Gives a control the display font.
static func engrave(c: Control, size := 0) -> Control:
	c.add_theme_font_override("font", display_font())
	if size > 0:
		c.add_theme_font_size_override("font_size", size)
	return c


static func btn(text: String, cb: Callable = Callable(), min_h := 52, min_w := 0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_ALL  # reachable with Tab, Enter / Space press it
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## A button with a meaning. ACCENT is filled (the main action of a view);
## any other colour only tints the surface, its edge and its text.
static func color_btn(text: String, col: Color, cb: Callable = Callable(), min_h := 52) -> Button:
	var b := btn(text, cb, min_h)
	paint(b, col)
	return b


static func paint(b: Button, col: Color) -> void:
	var main := col == ACCENT
	var plain := col == PANEL2 or col == PANEL
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c := col if main or plain else PANEL2.lerp(col, 0.2)
		match st:
			"hover":
				c = c.lightened(0.12)
			"pressed":
				c = c.darkened(0.18)
			"disabled":
				c = PANEL
		var sb := flat(c, 8)
		sb.border_color = LINE if plain or st == "disabled" else (c if main else PANEL2.lerp(col, 0.55))
		sb.set_border_width_all(1)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	var ink := ON_ACCENT if main else (TEXT if plain else col.lerp(Color.WHITE, 0.62))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, ink)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.6))
	if main:
		b.add_theme_font_override("font", display_font())


static func flat(col: Color, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	return sb


static func lbl(text: String, size := 0, color := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	if color.a > 0:
		l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func wrap_lbl(text: String, size := 0, color := Color(0, 0, 0, 0)) -> Label:
	var l := lbl(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func hbox(children: Array = [], sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h


static func vbox(children: Array = [], sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	for c in children:
		v.add_child(c)
	return v


static func flow(children: Array = [], sep := 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	for c in children:
		f.add_child(c)
	return f


static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func spin(minv: int, maxv: int, val: int, cb: Callable = Callable(), w := 120) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minv
	s.max_value = maxv
	s.value = val
	s.step = 1
	s.rounded = true
	s.custom_minimum_size = Vector2(w, 48)
	s.select_all_on_focus = true
	if cb.is_valid():
		s.value_changed.connect(func(v): cb.call(int(v)))
	return s


## Value of a SpinBox including a number typed but not yet confirmed.
static func spin_value(s: SpinBox) -> int:
	s.apply()
	return int(s.value)


static func edit(text: String, placeholder := "", cb: Callable = Callable(), w := 0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(w, 48)
	if w == 0:
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cb.is_valid():
		e.text_changed.connect(cb)
	return e


static func option(items: Array, selected := 0, cb: Callable = Callable(), w := 0) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.custom_minimum_size = Vector2(w, 48)
	o.focus_mode = Control.FOCUS_ALL
	if items.size() > 0:
		o.select(clampi(selected, 0, items.size() - 1))
	if cb.is_valid():
		o.item_selected.connect(cb)
	return o


static func check(text: String, pressed := false, cb: Callable = Callable()) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = pressed
	c.focus_mode = Control.FOCUS_ALL
	c.custom_minimum_size = Vector2(0, 44)
	if cb.is_valid():
		c.toggled.connect(cb)
	return c


static func card(content: Control, col := PANEL, pad := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := flat(col, 10)
	sb.set_content_margin_all(pad)
	sb.border_color = LINE if col == PANEL else col.lightened(0.12)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(content)
	return p


## Colours the edge of a card: it says what the card is about.
static func edge(p: PanelContainer, col: Color, width := 2) -> PanelContainer:
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	sb.border_color = col
	sb.set_border_width_all(width)
	p.add_theme_stylebox_override("panel", sb)
	return p


static func scroll(content: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Section heading.
static func title(text: String) -> Label:
	var l := lbl(text, 25, HEAD)
	engrave(l)
	return l


## Keyboard focus: a bright outline drawn over the control (WCAG 2.4.7).
static func focus_ring() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = FOCUS
	f.set_border_width_all(2)
	f.set_corner_radius_all(6)
	f.expand_margin_left = 2
	f.expand_margin_right = 2
	f.expand_margin_top = 2
	f.expand_margin_bottom = 2
	return f


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 19
	var sb_n := flat(PANEL2, 8)
	sb_n.border_color = LINE
	sb_n.set_border_width_all(1)
	sb_n.content_margin_left = 16
	sb_n.content_margin_right = 16
	sb_n.content_margin_top = 8
	sb_n.content_margin_bottom = 8
	var sb_h: StyleBoxFlat = sb_n.duplicate()
	sb_h.bg_color = PANEL2.lightened(0.08)
	sb_h.border_color = LINE.lightened(0.2)
	var sb_p: StyleBoxFlat = sb_n.duplicate()
	sb_p.bg_color = PANEL2.lerp(ACCENT, 0.22)
	sb_p.border_color = ACCENT
	var sb_d: StyleBoxFlat = sb_n.duplicate()
	sb_d.bg_color = PANEL
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, sb_n)
		t.set_stylebox("hover", cls, sb_h)
		t.set_stylebox("pressed", cls, sb_p)
		t.set_stylebox("hover_pressed", cls, sb_p)
		t.set_stylebox("disabled", cls, sb_d)
		t.set_stylebox("focus", cls, focus_ring())
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(DIM, 0.6))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", Color.WHITE)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.WHITE)
	t.set_icon("checked", "CheckBox", _tick(true))
	t.set_icon("unchecked", "CheckBox", _tick(false))
	var le := flat(FIELD, 8)
	le.border_color = FIELD_LINE
	le.set_border_width_all(1)
	le.content_margin_left = 12
	le.content_margin_right = 12
	le.content_margin_top = 6
	le.content_margin_bottom = 6
	var le_f: StyleBoxFlat = le.duplicate()
	le_f.border_color = ACCENT
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, le)
		t.set_stylebox("focus", cls, le_f)
		t.set_color("caret_color", cls, ACCENT)
		t.set_color("selection_color", cls, Color(ACCENT, 0.35))
		t.set_color("font_placeholder_color", cls, Color("8494a3"))
		t.set_color("font_color", cls, TEXT)
	for cls in ["CheckBox", "TabContainer", "SpinBox", "ItemList", "Tree"]:
		t.set_stylebox("focus", cls, focus_ring())
	var tab_un := flat(Color(0, 0, 0, 0), 8)
	tab_un.content_margin_left = 14
	tab_un.content_margin_right = 14
	tab_un.content_margin_top = 11
	tab_un.content_margin_bottom = 11
	var tab_sel: StyleBoxFlat = tab_un.duplicate()
	tab_sel.bg_color = PANEL2
	var tab_hov: StyleBoxFlat = tab_un.duplicate()
	tab_hov.bg_color = PANEL
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hov)
	var bar := flat(BG, 0)
	bar.set_content_margin_all(6)
	t.set_stylebox("tabbar_background", "TabContainer", bar)
	var tpanel := flat(Color(0, 0, 0, 0), 0)
	tpanel.set_content_margin_all(12)
	t.set_stylebox("panel", "TabContainer", tpanel)
	t.set_font_size("font_size", "TabContainer", 20)
	t.set_font("font", "TabContainer", display_font())
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	var sc := flat(LINE.lightened(0.12), 4)
	var sc_bg := flat(Color(0, 0, 0, 0), 4)
	sc_bg.set_content_margin_all(4)
	for sb_cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("grabber", sb_cls, sc)
		t.set_stylebox("grabber_highlight", sb_cls, flat(DIM, 4))
		t.set_stylebox("grabber_pressed", sb_cls, flat(DIM, 4))
		t.set_stylebox("scroll", sb_cls, sc_bg)
	var pop := flat(PANEL, 10)
	pop.border_color = LINE
	pop.set_border_width_all(1)
	pop.set_content_margin_all(8)
	for cls in ["PopupMenu", "PopupPanel", "AcceptDialog"]:
		t.set_stylebox("panel", cls, pop)
	t.set_stylebox("hover", "PopupMenu", flat(PANEL2, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)
	var tip := flat(PANEL2, 6)
	tip.set_content_margin_all(8)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("separation", "VBoxContainer", 8)
	return t


## Check box of the theme: a square that fills with ember when it is on.
static func _tick(on: bool) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26"><rect x="2" y="2" width="22" height="22" rx="6" fill="%s" stroke="%s" stroke-width="2"/>%s</svg>' % [
		"#ff7a45" if on else "#0a0d11", "#ff7a45" if on else "#647689",
		'<path d="M7.5 13.5l4 4 7.5-8.5" fill="none" stroke="#1d0d05" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>' if on else ""]
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------ screen readers
# Godot 4.5 exposes controls to screen readers (AccessKit: NVDA, JAWS and
# Narrator on Windows). Buttons, labels and check boxes read their own text;
# fields, spin boxes, menus and symbol buttons need a name, and messages that
# appear on their own (toasts, narration) need a live region.

## Gives every control under root (now and later) a screen-reader name and
## returns a hidden live-region label: pass it to announce() to have short
## messages read aloud without moving the focus.
static func enable_a11y(root: Control) -> Label:
	var sr := Label.new()
	sr.name = "ScreenReaderAnnouncer"
	sr.accessibility_live = DisplayServer.LIVE_POLITE
	sr.self_modulate = Color(1, 1, 1, 0)
	sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sr.clip_text = true
	sr.custom_minimum_size = Vector2(1, 1)
	sr.size = Vector2(1, 1)
	root.add_child(sr)
	_name_tree(root)
	var tree := root.get_tree()
	var on_added := func(n: Node):
		if n is Control and is_instance_valid(root) and root.is_ancestor_of(n):
			_name_control.call_deferred(n)
	tree.node_added.connect(on_added)
	root.tree_exiting.connect(func(): tree.node_added.disconnect(on_added), CONNECT_ONE_SHOT)
	return sr


## Sets the screen-reader name of a control and returns it (for builders).
static func named(c: Control, a11y_name: String) -> Control:
	c.accessibility_name = a11y_name
	return c


## Reads text aloud through the announcer made by enable_a11y().
static func announce(sr: Label, text: String) -> void:
	if sr == null or not is_instance_valid(sr) or text.strip_edges() == "":
		return
	# the same message twice in a row is not a change: alternate a space
	sr.text = text if sr.text != text else text + " "


static func _name_tree(n: Node) -> void:
	if n is Control:
		_name_control(n)
	for c in n.get_children():
		_name_tree(c)


## Symbol-only buttons used in the app, spelled out.
const SYMBOL_NAMES := {"X": "Elimina", "+": "Aumenta", "-": "Diminuisci", "−": "Diminuisci"}


static func _name_control(c: Control) -> void:
	if not is_instance_valid(c) or c.accessibility_name != "":
		return
	var nm := ""
	if c is Button and not (c is OptionButton):
		var t: String = (c as Button).text.strip_edges()
		if t != "" and not SYMBOL_NAMES.has(t):
			return
		nm = c.tooltip_text if c.tooltip_text != "" else str(SYMBOL_NAMES.get(t, ""))
		var near := _label_before(c, 1)
		if near != "" and t != "":
			nm += " " + near.to_lower()
	elif c is LineEdit or c is TextEdit or c is SpinBox or c is OptionButton:
		nm = _label_before(c, 1)
		if nm == "" and (c is LineEdit or c is TextEdit):
			nm = c.placeholder_text
		if nm == "":
			nm = c.tooltip_text
		if nm == "":
			nm = _label_before(c, 2)
	if nm.strip_edges() != "":
		c.accessibility_name = nm.strip_edges().left(80)
		if c is SpinBox:
			(c as SpinBox).get_line_edit().accessibility_name = c.accessibility_name


## Text of the closest Label before the control in the same row (levels = 2:
## also before the box that holds the control).
static func _label_before(c: Control, levels := 1) -> String:
	var node: Node = c
	for depth in levels:
		var p := node.get_parent()
		if p == null:
			return ""
		var i := node.get_index(true) - 1
		while i >= 0:
			var s := p.get_child(i, true)
			if s is Label and (s as Label).text.strip_edges() != "":
				return (s as Label).text.strip_edges().trim_suffix(":")
			i -= 1
		node = p
	return ""

# ------------------------------------------------------ encounter difficulty
const DIFFICULTY_COLORS: Array = [GREEN, WARN, ACCENT, RED]


## One line for the master: difficulty and monster XP against the party
## budget (GameState.encounter() result in d).
static func difficulty_line(l: Label, d: Dictionary, extra := "") -> void:
	var b: Array = d.budget
	if int(d.party) == 0:
		l.text = "Difficoltà dell'incontro: aggiungi i personaggi del gruppo per calcolarla."
		l.add_theme_color_override("font_color", DIM)
		return
	var txt := ""
	if int(d.level) < 0:
		txt = "Difficoltà dell'incontro: nessun mostro con PE"
		l.add_theme_color_override("font_color", DIM)
	else:
		txt = "Difficoltà: %s  -  %s PE di mostri" % [str(d.name).to_upper(), Rules.fmt_thousands(int(d.xp))]
		l.add_theme_color_override("font_color", DIFFICULTY_COLORS[int(d.level)])
	txt += "  (gruppo di %d: bassa fino a %s, moderata %s, alta %s)" % [int(d.party),
		Rules.fmt_thousands(int(b[0])), Rules.fmt_thousands(int(b[1])), Rules.fmt_thousands(int(b[2]))]
	if int(d.unknown) > 0:
		txt += "  -  %d senza PE non contati" % int(d.unknown)
	l.text = txt + extra
