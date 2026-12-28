class_name MapFx
## Short animations of an action on the battle map of the PC: the blow, the
## shot, the ray, the burst, then the numbers. web/mapview.js draws the same
## events (Actions._fx_event) on the phones and on the shared screen.

const COLORS := {
	"Acido": Color("9be15d"), "Contundente": Color("e8dcc8"), "Forza": Color("c58bff"), "Freddo": Color("8fdcff"),
	"Fulmine": Color("6fa8ff"), "Fuoco": Color("ff8a2a"), "Necrotico": Color("8f5fbf"), "Perforante": Color("e8dcc8"),
	"Psichico": Color("ff7ac8"), "Radioso": Color("ffe27a"), "Tagliente": Color("e8dcc8"), "Tuono": Color("b8c8ff"),
	"Veleno": Color("74c04a")}
const HEAL := Color("6fe08a")
## Milliseconds before the blow lands, for each kind of animation.
const LAND := {"slash": 220, "shot": 380, "ray": 320, "burst": 260, "heal": 120, "aura": 120}
const NUMBERS_MS := 1700
const GAP_MS := 900   # between two actions that come together

var list: Array = []  # {ev, at}


func add(ev: Dictionary) -> void:
	var at := Time.get_ticks_msec()
	if not list.is_empty():
		at = maxi(at, int(list[-1].at) + GAP_MS)
	list.append({"ev": ev, "at": at})
	if list.size() > 8:
		list.pop_front()


func alive() -> bool:
	return not list.is_empty()


static func color(dtype: String) -> Color:
	return COLORS.get(dtype, Color("ffd9a0"))


## What is written over a target: ["12", colour, big].
static func label(h: Dictionary) -> Array:
	match str(h.r):
		"dmg", "crit":
			if int(h.n) <= 0:
				return ["immune", Color("cfc6b8"), false]
			return ["-%d%s" % [int(h.n), "!" if str(h.r) == "crit" else ""], color(str(h.t)), str(h.r) == "crit"]
		"miss":
			return ["mancato", Color("cfc6b8"), false]
		"save":
			return ["resiste", Color("cfc6b8"), false]
		"heal":
			return ["+%d" % int(h.n), HEAL, false]
		"temp":
			return ["+%d temp." % int(h.n), Color("8fdcff"), false]
		"cond":
			return [str(h.c), Color("ffd27a"), false]
	return ["", Color.WHITE, false]


## Draws on `ci`. `at` turns squares from the corner of the grid into pixels,
## `c` is the side of a square in pixels.
func draw(ci: CanvasItem, at: Callable, c: float) -> void:
	var now := Time.get_ticks_msec()
	list = list.filter(func(x): return now < int(x.at) + int(LAND.get(str(x.ev.k), 200)) + NUMBERS_MS)
	for x in list:
		if now >= int(x.at):
			_one(ci, at, c, x.ev, now - int(x.at))


func _one(ci: CanvasItem, at: Callable, c: float, ev: Dictionary, ms: int) -> void:
	var land := int(LAND.get(str(ev.k), 200))
	var go := clampf(float(ms) / land, 0.0, 1.0)
	var after := clampf((ms - land) / 450.0, 0.0, 1.0)  # fades once it has landed
	var col := HEAL if str(ev.k) == "heal" else (Color("ffe9b0") if str(ev.k) == "aura" else color(str(ev.t)))
	var from: Vector2 = at.call(Vector2(float(ev.x) + 0.5, float(ev.y) + 0.5))
	var seen: bool = float(ev.x) >= 0
	if str(ev.k) == "burst" and not ev.area.is_empty() and after < 1.0:
		_zone(ci, at, c, ev.area, Color(col, 0.55 * (1.0 - after)), ease(go, 0.4))
	var stack := {}  # one label under the other on the same creature
	var hit := {}
	for h in ev.hits:
		if float(h.x) < 0:
			continue
		var p: Vector2 = at.call(Vector2(float(h.x) + 0.5, float(h.y) + 0.5))
		var big := (int(h.get("s", 1)) - 1) * 0.5  # half the squares beyond the first
		var ref := str(h.ref)
		if not hit.has(ref):
			hit[ref] = true
			var way := (p - from).normalized() if seen and p != from else Vector2(0.7, -0.7)
			match str(ev.k):
				"slash":
					if after < 1.0:
						var a := way.angle() + PI / 2.0
						ci.draw_arc(p - way * c * 0.35, c * 0.62, a - PI - 0.5 + 0.3, a - PI - 0.5 + 0.3 + go * 2.2, 18, Color(col, 1.0 - after), maxf(3.0, c * 0.11 * (1.0 - after * 0.6)), true)
				"shot":
					if seen and go < 1.0:
						var tip := from.lerp(p, go)
						ci.draw_line(tip - way * c * 0.7, tip, Color(0, 0, 0, 0.6), 6.0, true)
						ci.draw_line(tip - way * c * 0.7, tip, col, 3.0, true)
						ci.draw_circle(tip, maxf(3.0, c * 0.07), Color.WHITE)
				"ray":
					if seen and after < 1.0 and p != from:
						var tip := from.lerp(p, go)
						ci.draw_line(from, tip, Color(col, 0.35 * (1.0 - after)), maxf(8.0, c * 0.26), true)
						ci.draw_line(from, tip, Color(col, 1.0 - after), maxf(3.0, c * 0.1), true)
						ci.draw_line(from, tip, Color(1, 1, 1, 0.9 * (1.0 - after)), maxf(1.5, c * 0.03), true)
			if go >= 1.0 and after < 1.0 and not str(h.r) in ["miss", "save"]:
				ci.draw_arc(p, c * (0.45 + big + 0.5 * after), 0, TAU, 40, Color(col, 1.0 - after), maxf(2.0, c * 0.1 * (1.0 - after)), true)
				if str(h.r) in ["dmg", "crit"]:
					ci.draw_circle(p, c * (0.42 + big), Color(1, 1, 1, 0.55 * (1.0 - after)))
		if ms < land:
			continue
		var l := label(h)
		if str(l[0]) == "":
			continue
		var n := int(stack.get(ref, 0))
		stack[ref] = n + 1
		var t := float(ms - land) / NUMBERS_MS
		var fs := clampi(int(c * (0.62 if l[2] else 0.46)), 20, 44)
		if int(h.n) == 0:
			fs = clampi(int(c * 0.3), 13, 24)
		var font := ThemeDB.fallback_font
		var w := font.get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var q := p + Vector2(-w / 2.0, -c * (0.45 + 0.5 * ease(t, 0.35)) + n * fs * 1.05)
		var alpha := clampf((1.0 - t) * 3.0, 0.0, 1.0)
		ci.draw_string_outline(font, q, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, int(fs / 4.0)), Color(0, 0, 0, alpha))
		ci.draw_string(font, q, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(l[1], alpha))


## The area growing from where it starts.
func _zone(ci: CanvasItem, at: Callable, c: float, m: Dictionary, col: Color, grow: float) -> void:
	var a := MapMeasure.from(m)
	var b := MapMeasure.to(m)
	if grow < 0.05:
		return
	if str(m.k) == "circle":
		var r: float = a.distance_to(b) * c * grow
		ci.draw_circle(at.call(a), r, col)
		ci.draw_arc(at.call(a), r, 0, TAU, 64, Color(col, minf(1.0, col.a * 1.8)), 4.0, true)
		return
	var pts := PackedVector2Array()
	for p in MapMeasure.outline(str(m.k), a, b):
		pts.append(at.call(a + (p - a) * grow))
	ci.draw_colored_polygon(pts, col)
