class_name LevelUp
extends RefCounted
## Guided level up. One pass over ClassData builds the sheet at the next level
## together with the questions still to answer, so the computer and the phone
## show the same steps: the page sends back the answers and asks again.
##
##   var p := LevelUp.plan(ch, "guerriero", picks)   # what to show
##   var r := LevelUp.finish(ch, "guerriero", picks, rng)  # {ok, error, sheet, lines}
##
## picks: {question key: [chosen values]}. A question is {key, title, note, n,
## min, opts, sel, re}; an option is [value, label, note, why it cannot be
## taken or "", group]. "re": other questions depend on this one.
##
## What the sheet gains: "subs" {class id: subclass} and "feats", the list of
## features [{n name, t note, l where from}].

const XP := [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000, 120000, 140000, 165000, 195000, 225000, 265000, 305000, 355000]

var w: Dictionary  # the sheet being built
var old: Dictionary
var picks: Dictionary
var asks: Array = []
var gained: Array = []
var lines: Array = []
var missing: Array = []
var left: Array = []  # new spells not chosen yet: allowed, but the summary says so
var cid := ""
var clv := 0
var where := ""
var hp_gain := 0
var hp_text := ""
var rng: RandomNumberGenerator = null  # only when finishing


# ------------------------------------------------------- reading a sheet
## [[class id, level], ...] from the class text of a sheet; classes that are
## not in ClassData are left out.
static func classes_of(ch: Dictionary) -> Array:
	var out: Array = []
	for p in Rules.class_parts(str(ch.get("cls", "")), int(ch.get("level", 1))):
		var id := class_id(str(p[0]))
		if id != "" and not out.any(func(x): return x[0] == id):
			out.append([id, int(p[1])])
	return out


static func class_id(text: String) -> String:
	var n := Actions.norm(text).strip_edges()
	for id in ClassData.ORDER:
		for word in ClassData.CLASSES[id].words:
			if n.begins_with(word):
				return id
	return ""


## Subclass of one class: the one chosen here, or the one written in the class
## text ("Ranger (Cacciatore)"); "" when not known.
static func sub_of(ch: Dictionary, id: String) -> String:
	var s := str(ch.get("subs", {}).get(id, ""))
	var all: Dictionary = ClassData.CLASSES[id].subs
	if all.has(s):
		return s
	for p in str(ch.get("cls", "")).split("/", false):
		if class_id(p) != id:
			continue
		var n := Actions.norm(p)
		var best := ""  # the longest name found: "Cacciatore delle tenebre" is not a "Cacciatore"
		var best_len := 0
		for k in all:
			for word in [Actions.norm(k)] + Array(str(all[k].words).split("|")):
				if str(word).length() > best_len and n.contains(word):
					best = k
					best_len = str(word).length()
		return best
	return ""


static func has_feat(ch: Dictionary, feat: String) -> bool:
	return ch.get("feats", []).any(func(f): return str(f.get("n", "")) == feat)


## Level the experience points of a sheet allow, never below the current one.
static func level_for_xp(ch: Dictionary) -> int:
	var lv := 1
	for i in XP.size():
		if int(ch.get("xp", 0)) >= int(XP[i]):
			lv = i + 1
	return maxi(lv, int(ch.get("level", 1)))


## Experience points of a character. A sheet that starts at a higher level, or
## that climbed by tappe, has at least the points of its level.
static func xp_of(ch: Dictionary) -> int:
	return maxi(int(ch.get("xp", 0)), int(XP[clampi(int(ch.get("level", 1)), 1, XP.size()) - 1]))


## Points of the next level, -1 at the top.
static func xp_next(ch: Dictionary) -> int:
	var lv := level_for_xp(ch)
	return int(XP[lv]) if lv < XP.size() else -1


## Limited uses that come from features of class and subclass, in the format of
## Rules.class_resources.
static func resources(ch: Dictionary) -> Array:
	var out: Array = []
	for c in classes_of(ch):
		var data: Dictionary = ClassData.CLASSES[c[0]]
		var feats: Array = data.feats.duplicate()
		var sub := sub_of(ch, c[0])
		if sub != "":
			feats.append_array(data.subs[sub].feats)
		for f in feats:
			if int(f[0]) > int(c[1]) or f.size() < 4 or not f[3].has("res"):
				continue
			var n := _uses(f[3].res[0], int(c[1]), ch)
			if n > 0:
				out.append({"key": "f_" + Actions.norm(str(f[1])).replace(" ", "_").replace("'", ""), "name": str(f[1]), "max": n,
					"reset": str(f[3].res[1]), "note": str(f[2])})
	return out


static func _uses(spec, class_lv: int, ch: Dictionary) -> int:
	if spec is Array:
		return Rules._by_level(class_lv, spec)
	if spec is String:
		if spec == "LV+1":
			return class_lv + 1
		return maxi(1, Rules.mod(ch.get("ab", {}).get(spec, 10)))
	return int(spec)


## Highest spell level a class can prepare at a class level.
static func top_spell(id: String, lv: int, third := false) -> int:
	if third:
		return 0 if lv < 3 else mini(4, int(ceil(int(ceil(lv / 3.0)) / 2.0)))
	match str(ClassData.CLASSES[id].letter):
		"":
			return 0
		"p", "r":
			return int(ceil(int(ceil(lv / 2.0)) / 2.0))
		"w":
			return mini(5, int(ceil(lv / 2.0)))
	return mini(9, int(ceil(lv / 2.0)))


# ------------------------------------------------------------ entry points
## Classes to choose from: [[id, name, current level, why not or ""], ...],
## the ones the character already has first.
static func class_choices(ch: Dictionary) -> Array:
	var have := classes_of(ch)
	var out: Array = []
	var stuck := ""
	for c in have:
		out.append([c[0], ClassData.CLASSES[c[0]].name, c[1], ""])
		if _short_of(ch, c[0]) != "":
			stuck = "per una seconda classe serve %s" % _short_of(ch, c[0])
	for id in ClassData.ORDER:
		if have.any(func(x): return x[0] == id):
			continue
		var why := stuck
		if why == "" and _short_of(ch, id) != "":
			why = "serve %s" % _short_of(ch, id)
		out.append([id, ClassData.CLASSES[id].name, 0, why])
	return out


## What a sheet lacks for multiclassing in or out of a class: "Forza 13".
static func _short_of(ch: Dictionary, id: String) -> String:
	var need: Array = []
	for any in ClassData.CLASSES[id].main:
		if not any.any(func(a): return int(ch.get("ab", {}).get(a, 10)) >= 13):
			need.append(" o ".join(any.map(func(a): return str(Rules.ABILITY_NAMES[a]))) + " 13")
	return " e ".join(need)


static func plan(ch: Dictionary, id := "", chosen := {}) -> Dictionary:
	var err := _error(ch)
	if err != "":
		return {"ok": false, "error": err}
	var list := class_choices(ch)
	if not list.any(func(c): return c[0] == id and c[3] == ""):
		id = str(list[0][0])
	var u := LevelUp.new()
	u._build(ch, id, chosen)
	return {"ok": true, "error": "", "name": str(ch.name), "from": int(ch.level), "to": int(u.w.level), "cls": id,
		"cls_name": ClassData.CLASSES[id].name, "cls_lv": u.clv, "classes": list, "asks": u.asks, "gained": u.gained,
		"lines": u.lines + u.left, "missing": u.missing}


static func finish(ch: Dictionary, id: String, chosen: Dictionary, dice: RandomNumberGenerator) -> Dictionary:
	var err := _error(ch)
	if err == "" and not class_choices(ch).any(func(c): return c[0] == id and c[3] == ""):
		err = "Scegli in quale classe sale"
	if err != "":
		return {"ok": false, "error": err}
	var u := LevelUp.new()
	u.rng = dice
	u._build(ch, id, chosen)
	if not u.missing.is_empty():
		return {"ok": false, "error": "Manca ancora: %s" % ", ".join(u.missing)}
	return {"ok": true, "error": "", "sheet": u.w, "lines": u.lines + u.left, "gained": u.gained, "cls": id, "cls_lv": u.clv}


static func _error(ch: Dictionary) -> String:
	if int(ch.get("level", 1)) >= 20:
		return "%s è già al 20° livello" % ch.get("name", "")
	if classes_of(ch).is_empty():
		var txt := str(ch.get("cls", "")).strip_edges()
		return ("Nella scheda manca la classe" if txt == "" else "Classe non riconosciuta: \"%s\"" % txt) + ". Scrivi una delle dodici del manuale, per esempio \"Guerriero\""
	return ""


# ------------------------------------------------------------------ build
func _build(ch: Dictionary, id: String, chosen: Dictionary) -> void:
	old = ch
	w = ch.duplicate(true)
	picks = chosen
	cid = id
	for k in [["subs", {}], ["feats", []], ["skills", {}], ["saves", []], ["spells", []], ["attacks", []]]:
		if typeof(w.get(k[0])) != typeof(k[1]):
			w[k[0]] = k[1]
	var c: Dictionary = ClassData.CLASSES[id]
	var have := classes_of(ch)
	clv = 1
	for x in have:
		if x[0] == id:
			clv = int(x[1]) + 1
	var is_new := clv == 1
	where = "%s %d" % [c.name, clv]
	w.level = int(ch.level) + 1
	w.prof = int(ch.get("prof", 2)) + Rules.prof_for(int(w.level)) - Rules.prof_for(int(ch.level))
	if is_new or have.size() > 1:
		if is_new:
			for x in have:  # the class text is about to lose the subclass written in it
				if sub_of(ch, x[0]) != "":
					w.subs[x[0]] = sub_of(ch, x[0])
			have.append([id, 0])
		w.cls = " / ".join(have.map(func(x): return "%s %d" % [ClassData.CLASSES[x[0]].name, clv if x[0] == id else int(x[1])]))
	_hp_ask()
	if is_new:
		if str(c.gain) != "":
			_record("Nuova classe: %s" % c.name, "Competenza in %s" % c.gain)
		if c.has("multi_skill"):
			_choose({"ask": "skill", "n": int(c.multi_skill), "own": true}, "new", "Abilità da %s" % str(c.name).to_lower(), {})
	for i in c.feats.size():
		if int(c.feats[i][0]) == clv:
			_feature(c.feats[i], "c%d" % i)
	_sub_features(c)
	_known(c)
	_spells(c)
	_close()


func _record(title: String, note: String, from := "") -> Dictionary:
	var r := {"n": title, "t": note, "l": from if from != "" else where}
	w.feats.append(r)
	gained.append(r)
	return r


## Puts a question on the list and returns the valid answers. Fewer options
## than needed lower the number asked.
func _ask(key: String, title: String, note: String, n: int, opts: Array, extra := {}) -> Array:
	var free := opts.filter(func(o): return str(o[3]) == "")
	n = mini(n, free.size())
	if n <= 0:
		return []
	var sel: Array = []
	var given = picks.get(key, extra.get("def", []))
	for v in (given if given is Array else [given]):
		if sel.size() < n and not sel.has(str(v)) and free.any(func(o): return str(o[0]) == str(v)):
			sel.append(str(v))
	var least := mini(int(extra.get("min", n)), n)
	if sel.size() < least:
		missing.append(title)
	if least == 0 and sel.size() < n and not note.begins_with("Facoltativo"):
		left.append("%s: scelti %d di %d, il resto si aggiunge poi dalla scheda" % [title, sel.size(), n])
	asks.append({"key": key, "title": title, "note": note, "n": n, "min": least, "opts": opts, "sel": sel, "re": bool(extra.get("re", false))})
	return sel


static func _opt(v, label: String, note := "", off := "", group := "") -> Array:
	return [str(v), label, note, off, group]


func _feature(f: Array, key: String) -> void:
	var ex: Dictionary = f[3] if f.size() > 3 else {}
	match str(ex.get("ask", "")):
		"sub":
			return  # see _sub_features
		"asi":
			if str(f[2]) != "":
				_record("Progressi di classe", str(f[2]))
			_feat_ask(key, false)
			return
		"boon":
			_feat_ask(key, true)
			return
	var r := _record(str(f[1]), str(f[2]))
	_extras(ex)
	if ex.has("ask"):
		_choose(ex, key, str(f[1]), r)


## Effects on the sheet that need no choice.
func _extras(ex: Dictionary) -> void:
	w.speed = mini(60, int(w.get("speed", 9)) + int(ex.get("speed", 0)))
	w.darkvision = mini(90, int(w.get("darkvision", 0)) + int(ex.get("dark", 0)))
	for a in ex.get("prof", []):
		if not w.saves.has(a):
			w.saves.append(a)
	for s in ex.get("skills", []):
		w.skills[s] = maxi(1, int(w.skills.get(s, 0)))
	for a in ex.get("up", []):
		w.ab[a] = mini(25, int(w.ab[a]) + 4) if int(w.ab[a]) < 25 else int(w.ab[a])
	if ex.has("resist"):
		if ex.resist is String:
			_resist(ex.resist)
	for s in ex.get("sp", []):
		_add_spell(s, true)
	_bonus_hp += int(ex.get("hp", 0))


var _bonus_hp := 0


func _resist(types: String) -> void:
	var have: Array = Array(str(w.get("resist", "")).split(",", false)).map(func(x): return str(x).strip_edges())
	for t in types.split(","):
		if not have.any(func(x): return str(x).to_lower() == t.strip_edges().to_lower()):
			have.append(t.strip_edges())
	w.resist = ", ".join(have)


## One choice of a feature; `rec` is the entry of the feature, to complete.
func _choose(ex: Dictionary, key: String, title: String, rec: Dictionary) -> void:
	var n := int(ex.get("n", 1))
	match str(ex.ask):
		"skill", "learn", "exp":
			var kind := str(ex.ask)
			var list: Array = ex.get("list", [])
			if bool(ex.get("own", false)):
				list = ClassData.CLASSES[cid].skills
			var opts: Array = []
			for s in Rules.SKILLS:
				var lv := int(w.skills.get(s[0], 0))
				if (list.is_empty() or list.has(s[0])) and ((kind == "skill" and lv == 0) or (kind == "exp" and lv == 1) or (kind == "learn" and lv < 2)):
					opts.append(_opt(s[0], s[1], "Oggi %s%s" % [Rules.fmt_mod(Rules.mod(w.ab[s[2]]) + int(w.prof) * lv), ", competente" if lv == 1 else ""]))
			var what := {"skill": "Nuova competenza", "exp": "Maestria: la competenza vale doppio", "learn": "Competenza, o maestria se la hai già"}
			var got := _ask(key, title, what[kind], n, opts, {"re": true})
			for s in got:
				w.skills[s] = int(w.skills.get(s, 0)) + 1
			_tell(rec, got.map(func(s): return Rules.skill_name(s)))
		"style":
			var opts: Array = []
			for s in ClassData.STYLES:
				opts.append(_opt(s[0], s[0], s[1], "già tuo" if has_feat(w, "Stile: " + s[0]) else ""))
			if ex.has("more"):
				opts.append(_opt(ex.more[0], ex.more[0], ex.more[1]))
			for v in _ask(key, title, "Uno stile, per sempre", 1, opts, {"re": true}):
				var st: Array = ex.get("more", [])
				for s in ClassData.STYLES:
					if s[0] == v:
						st = s
				rec.n = "Stile: " + v
				rec.t = st[1]
				var eff: Dictionary = st[2] if st.size() > 2 else {}
				w.ac = mini(40, int(w.get("ac", 10)) + int(eff.get("ac", 0)))
				_ranged += int(eff.get("ranged", 0))
				if eff.has("ask"):
					_choose(eff, key + "a", v, {})
		"opt":
			var opts: Array = ex.opts.map(func(o): return _opt(o[0], o[0], o[1]))
			for v in _ask(key, title, str(rec.get("t", "")), 1, opts):
				rec.n = "%s: %s" % [rec.n, v]
				for o in ex.opts:
					if o[0] == v and str(o[1]) != "":
						rec.t = o[1]
				if bool(ex.get("resist", false)):
					_resist(v)
		"land":
			var opts: Array = []
			for t in ClassData.LANDS:
				opts.append(_opt(t, t, ", ".join(ClassData.LANDS[t][3].map(func(s): return spell_name(s)))))
			for v in _ask(key, title, "Da cui ti arrivano gli incantesimi del circolo", 1, opts):
				rec.n = "Territorio: " + v
				_land(v)
		"cantrips", "spells":
			var low := 0 if ex.ask == "cantrips" else int(ex.get("low", 1))
			var top := 0 if ex.ask == "cantrips" else int(ex.get("top", top_spell(cid, clv)))
			var got := _ask(key, title, str(rec.get("t", "Trucchetti nuovi" if ex.ask == "cantrips" else "")), n,
				_spell_opts(str(ex.from), low, top, ex.get("schools", [])), {"min": 0})
			for v in got:
				_add_spell(v, true)
			_tell(rec, got.map(func(s): return spell_name(s)))
		"meta":
			_list_ask(key, "Metamagia", ClassData.METAMAGIC, "Metamagia: ", n)
		"maneuver":
			_list_ask(key, "Manovre", ClassData.MANEUVERS, "Manovra: ", n)


static func _tell(rec: Dictionary, names: Array) -> void:
	if not rec.is_empty() and not names.is_empty():
		rec.t = "%s%s%s" % [rec.t, ". " if str(rec.t) != "" else "", ", ".join(names)]


## Options known from a list (metamagic, manoeuvres, invocations): one known
## may be changed at each level, then the new ones are chosen.
func _list_ask(key: String, title: String, list: Array, prefix: String, n: int) -> void:
	var known: Array = []
	for r in w.feats:
		if str(r.n).begins_with(prefix):
			known.append(str(r.n).trim_prefix(prefix))
	if not known.is_empty():
		var opts: Array = []
		for x in list:
			if known.has(x[0]):
				var by := list.filter(func(y): return y.size() > 3 and y[3] == x[0] and known.has(y[0]))
				opts.append(_opt(x[0], x[0], "", "serve a %s" % by[0][0] if not by.is_empty() else ""))
		for v in _ask(key + "x", title + ": cambiarne una?", "Facoltativo: lasci quella scelta e ne prendi un'altra", 1, opts, {"min": 0, "re": true}):
			w.feats = w.feats.filter(func(r): return str(r.n) != prefix + v)
			known.erase(v)
			n += 1
			lines.append("%s lasciata: %s" % [title, v])
	if n <= 0:
		return
	var chosen: Array = picks.get(key, []) if picks.get(key) is Array else []
	var opts: Array = []
	for x in list:
		if known.has(x[0]):
			continue
		var why := ""
		if x[1] is int and int(x[1]) > clv:
			continue
		if x.size() > 3 and not known.has(x[3]) and not chosen.has(x[3]):
			why = "serve %s" % x[3]
		opts.append(_opt(x[0], x[0], x[2] if x[1] is int else x[1], why))
	for v in _ask(key, title, "", n, opts, {"re": true}):
		for x in list:
			if x[0] == v:
				_record(prefix + v, x[2] if x[1] is int else x[1])


# --------------------------------------------------- ability score or feat
func _feat_ask(key: String, boon: bool) -> void:
	var opts: Array = []
	if boon:
		for f in ClassData.BOONS:
			opts.append(_opt(f[0], f[0], f[1], _feat_off(f), "Doni epici, +1 a una caratteristica fino a 30"))
	opts.append(_opt("+2", "+2 a una caratteristica", "Massimo 20", "", "Aumento di caratteristica"))
	opts.append(_opt("+1", "+1 a due caratteristiche", "Massimo 20", "", "Aumento di caratteristica"))
	for f in ClassData.FEATS:
		opts.append(_opt(f[0], f[0], f[1], _feat_off(f), "Talenti, +1 a una caratteristica"))
	for f in ClassData.ORIGIN:
		opts.append(_opt(f[0], f[0], f[1], _feat_off(f), "Talenti di origine"))
	for v in _ask(key, "Dono epico" if boon else "Aumento o talento", "", 1, opts, {"re": true}):
		if v == "+2" or v == "+1":
			var two: bool = v == "+1"
			for a in _ability(key + "a", ClassData.ALL, 2 if two else 1, 20):
				w.ab[a] = mini(20, int(w.ab[a]) + (1 if two else 2))
			return
		var top := 20
		var found: Array = []
		for l in [ClassData.FEATS, ClassData.ORIGIN, ClassData.BOONS]:
			for f in l:
				if f[0] == v:
					found = f
					top = 30 if l == ClassData.BOONS else 20
		_take_feat(found, key, top)


func _feat_off(f: Array) -> String:
	if has_feat(w, str(f[0])):
		return "già tuo"
	var ex: Dictionary = f[f.size() - 1] if f[f.size() - 1] is Dictionary else {}
	var need: Array = ex.get("need", [])
	if not need.is_empty() and not need.any(func(a): return int(w.ab[a]) >= 13):
		return "serve %s 13" % " o ".join(need.map(func(a): return str(Rules.ABILITY_NAMES[a])))
	if bool(ex.get("caster", false)) and Rules.spell_numbers(w).is_empty():
		return "serve saper lanciare incantesimi"
	return ""


func _ability(key: String, from: Array, n: int, top: int, note := "") -> Array:
	var opts: Array = []
	for a in from:
		var v := int(w.ab[a])
		opts.append(_opt(a, Rules.ABILITY_NAMES[a], "Oggi %d (%s)" % [v, Rules.fmt_mod(Rules.mod(v))], "già al massimo" if v >= top else ""))
	return _ask(key, "Quale caratteristica" if n == 1 else "Quali caratteristiche", note, n, opts, {"re": true})


func _take_feat(f: Array, key: String, top: int) -> void:
	var r := _record(str(f[0]), str(f[1]), "%s, talento" % where)
	var ex: Dictionary = f[f.size() - 1] if f[f.size() - 1] is Dictionary else {}
	if f[2] is Array if f.size() > 2 else false:
		var from: Array = f[2]
		if bool(ex.get("save", false)):
			from = from.filter(func(a): return not w.saves.has(a))
		for a in _ability(key + "a", from, 1, top, "+1, e ne diventi competente nei tiri salvezza" if ex.has("save") else "+1"):
			w.ab[a] = mini(top, int(w.ab[a]) + 1)
			if bool(ex.get("save", false)):
				w.saves.append(a)
	if bool(ex.get("allskills", false)):
		for s in Rules.SKILLS:
			w.skills[s[0]] = maxi(1, int(w.skills.get(s[0], 0)))
	_extras(ex)
	var i := 0
	for a in ex.get("asks", []):
		_choose(a, "%sb%d" % [key, i], str(f[0]), r)
		i += 1


# --------------------------------------------------------------- subclass
func _sub_features(c: Dictionary) -> void:
	if clv < 3:
		return
	var sub := sub_of(w, cid)
	var known := sub != ""
	if not known:
		var opts: Array = []
		for k in c.subs:
			opts.append(_opt(k, k, c.subs[k].note))
		var got := _ask("sub", "Sottoclasse", "" if clv == 3 else "Si sceglie al 3° livello, ma nella scheda non c'è: quale hai?", 1, opts, {"re": true})
		if got.is_empty():
			return
		sub = got[0]
		if clv == 3:
			gained.append({"n": sub, "t": c.subs[sub].note, "l": where})
	w.subs[cid] = sub
	var s: Dictionary = c.subs[sub]
	for lv in s.get("sp", {}):
		if int(lv) == clv or (not known and int(lv) < clv):
			for sp in s.sp[lv]:
				_add_spell(sp, true)
	for r in w.feats:
		if str(r.n).begins_with("Territorio: "):
			_land(str(r.n).trim_prefix("Territorio: "))
	for i in s.feats.size():
		if int(s.feats[i][0]) == clv:
			_feature(s.feats[i], "s%d" % i)


func _land(land: String) -> void:
	for lv in ClassData.LANDS.get(land, {}):
		if int(lv) == clv or (int(lv) < clv and clv == 3):
			for sp in ClassData.LANDS[land][lv]:
				_add_spell(sp, true)


## Invocations follow a table of their own; metamagic and manoeuvres can be
## changed only when new ones are learnt or at any level, as here.
func _known(c: Dictionary) -> void:
	if c.has("invocations"):
		_list_ask("inv", "Suppliche occulte", ClassData.INVOCATIONS, "Supplica: ",
			Rules._by_level(clv, c.invocations) - Rules._by_level(clv - 1, c.invocations))


# ----------------------------------------------------------------- spells
static func _row(key: String) -> Array:
	return Spells.find(key)


static func spell_name(key: String) -> String:
	var r := _row(key)
	return str(r[0]).get_slice("|", 0) if not r.is_empty() else key


func _find_spell(row: Array) -> int:
	for i in w.spells.size():
		if Spells.find(str(w.spells[i].name)) == row:
			return i
	return -1


func _add_spell(key: String, prep: bool) -> void:
	var row := _row(key)
	if row.is_empty():
		return
	var i := _find_spell(row)
	if i >= 0:
		w.spells[i].prep = bool(w.spells[i].get("prep", true)) or prep
		return
	w.spells.append({"name": str(row[0]).get_slice("|", 0).left(50), "lvl": int(row[1]), "prep": prep})
	_new_spells.append(str(row[0]).get_slice("|", 0))


var _new_spells: Array = []
var _ranged := 0


func _spell_opts(letters: String, low: int, top: int, schools: Array = []) -> Array:
	var out: Array = []
	for sp in SpellLists.pick(letters, low, top, schools):
		if _find_spell(sp) < 0:
			out.append(_opt(str(sp[0]).get_slice("|", str(sp[0]).get_slice_count("|") - 1), str(sp[0]).get_slice("|", 0), SpellLists.school(sp), "",
				"Trucchetti" if int(sp[1]) == 0 else "%d° livello" % int(sp[1])))
	out.sort_custom(func(a, b): return a[4] < b[4] if a[4] != b[4] and a[4] != "Trucchetti" and b[4] != "Trucchetti" else (a[4] == "Trucchetti" if a[4] != b[4] else a[1] < b[1]))
	return out


func _spells(c: Dictionary) -> void:
	var sub: Dictionary = c.subs.get(sub_of(w, cid), {})
	var third := sub.has("caster")
	var letters := str(sub.caster) if third else str(c.letter)
	if letters == "" or (third and clv < 3):
		return
	var top := top_spell(cid, clv, third)
	var cant: Array = sub.get("cantrips", []) if third else c.get("cantrips", [])
	var prep: Array = ClassData.PREP_THIRD if third else c.prep
	var n0 := Rules._by_level(clv, cant) - Rules._by_level(clv - 1, cant)
	var n := int(prep[clv - 1]) - (int(prep[clv - 2]) if clv > 1 else 0)
	# one spell known can be changed; the other classes change them with a rest
	var fixed: bool = third or bool(c.get("swap", false))
	var opts: Array = []
	var pool := "bcdm" if letters == "b" and clv >= 10 else letters
	if clv > 1:
		for s in w.spells:
			var row := Spells.find(str(s.name))
			if row.is_empty() or (int(row[1]) > 0 and not fixed) or (int(row[1]) == 0 and cant.is_empty()) or int(row[1]) > top:
				continue
			if not SpellLists.has_class(row, pool) or _new_spells.has(str(row[0]).get_slice("|", 0)):
				continue
			opts.append(_opt(str(row[0]).get_slice("|", 0), str(row[0]).get_slice("|", 0), "", "", "Trucchetti" if int(row[1]) == 0 else "%d° livello" % int(row[1])))
	for v in _ask("swap", "Cambiare un incantesimo?" if fixed else "Cambiare un trucchetto?", "Facoltativo: togli quello scelto e ne prendi un altro", 1, opts, {"min": 0, "re": true}):
		var i := _find_spell(Spells.find(v))
		if int(w.spells[i].lvl) == 0:
			n0 += 1
		else:
			n += 1
		w.spells.remove_at(i)
		lines.append("Incantesimo lasciato: %s" % v)
	for v in _ask("cant", "Trucchetti nuovi", "", n0, _spell_opts(letters, 0, 0), {"min": 0}):
		_add_spell(v, true)
	if bool(c.get("book", false)):
		var limit := int(prep[clv - 1])
		for v in _ask("spells", "Nel libro degli incantesimi", "Ne prepari al massimo %d alla volta" % limit, 6 if clv == 1 else 2, _spell_opts(letters, 1, top), {"min": 0}):
			_add_spell(v, w.spells.filter(func(s): return int(s.lvl) > 0 and bool(s.get("prep", true))).size() < limit)
		return
	var note := "Ne hai pronti %d in tutto, oltre a quelli che ti dà la sottoclasse" % int(prep[clv - 1])
	if not fixed:
		note += ". Dopo un riposo lungo puoi cambiarli"
	for v in _ask("spells", "Incantesimi nuovi", note, n, _spell_opts(pool, 1, top), {"min": 0}):
		_add_spell(v, true)


# -------------------------------------------------------------- hit points
func _hp_ask() -> void:
	var die := int(ClassData.CLASSES[cid].die)
	var avg := die / 2 + 1
	var got := _ask("hp", "Punti ferita", "Dado vita d%d, più la Costituzione" % die, 1, [
		_opt("avg", "Media: %d" % avg, "Il valore fisso del manuale"),
		_opt("roll", "Tira il programma", "Un d%d quando confermi" % die),
		_opt("real", "Dado vero", "Tiri al tavolo e scrivi il risultato")], {"def": ["avg"], "re": true})
	var how: String = got[0]
	hp_gain = avg
	hp_text = "media %d" % avg
	if how == "real":
		var opts: Array = []
		for i in range(1, die + 1):
			opts.append(_opt(i, str(i)))
		var v := _ask("hpd", "Risultato del d%d" % die, "", 1, opts, {"re": true})
		hp_gain = int(v[0]) if not v.is_empty() else 0
		hp_text = "dado %d" % hp_gain if hp_gain > 0 else "dado da scrivere"
	elif how == "roll":
		hp_gain = rng.randi_range(1, die) if rng else 0
		hp_text = "dado %d" % hp_gain if rng else "dado da tirare"


## Hit points that come with every level, and those of the levels already
## taken when Constitution or a feat change them.
func _hp() -> void:
	var con_old := Rules.mod(old.get("ab", {}).get("COS", 10))
	var con := Rules.mod(w.ab.COS)
	var txt: Array = [hp_text, "Costituzione %s" % Rules.fmt_mod(con)]
	var gain := maxi(1, hp_gain + con)
	if con != con_old:
		gain += (con - con_old) * int(old.level)
		txt.append("%s per i livelli già presi" % Rules.fmt_mod((con - con_old) * int(old.level)))
	var had := _tough(old)
	if _tough(w) and not had:
		gain += 2 * int(w.level)
		txt.append("Robusto +%d" % (2 * int(w.level)))
	elif had:
		gain += 2
		txt.append("Robusto +2")
	if Actions.norm(str(w.get("race", ""))).begins_with("nan"):
		gain += 1
		txt.append("nano +1")
	if cid == "stregone" and str(w.subs.get(cid, "")) == "Stregoneria draconica" and clv > 3:
		gain += 1
		txt.append("Resilienza draconica +1")
	if _bonus_hp > 0:
		gain += _bonus_hp
		txt.append("%+d dai privilegi" % _bonus_hp)
	w.hp_max = clampi(int(old.hp_max) + gain, 1, 999)
	if int(old.hp) > 0:
		w.hp = clampi(int(old.hp) + gain, 1, int(w.hp_max))
	lines.push_front("PF massimi %d, ora %d (%s)" % [int(old.hp_max), int(w.hp_max), ", ".join(txt)])


static func _tough(ch: Dictionary) -> bool:
	if has_feat(ch, "Robusto"):
		return true
	var n := " " + Actions.norm(str(ch.get("notes", ""))).replace(",", " ").replace(".", " ").replace(":", " ").replace(";", " ").replace("\n", " ") + " "
	return n.contains(" robusto ") or n.contains(" tough ")


# ---------------------------------------------- numbers that follow from it
func _close() -> void:
	_hp()
	lines.push_front("Livello %d, ora %d: %s" % [int(old.level), int(w.level), where])
	if int(w.prof) != int(old.get("prof", 2)):
		lines.append("Bonus di competenza +%d, ora +%d" % [int(old.get("prof", 2)), int(w.prof)])
	var changed: Array = []
	for a in Rules.ABILITIES:
		if int(w.ab[a]) != int(old.ab[a]):
			lines.append("%s %d, ora %d" % [Rules.ABILITY_NAMES[a], int(old.ab[a]), int(w.ab[a])])
			if Rules.mod(w.ab[a]) != Rules.mod(old.ab[a]):
				changed.append(a)
	_attacks()
	_armour(changed)
	var init_new := _init_extra(w) - _init_extra(old)
	if init_new != 0:
		w.init_bonus = clampi(int(w.get("init_bonus", 0)) + init_new, -20, 20)
		lines.append("Iniziativa %s" % Rules.fmt_mod(init_new))
	if int(w.speed) != int(old.get("speed", 9)):
		lines.append("Velocità %d m, ora %d m" % [int(old.get("speed", 9)), int(w.speed)])
	if int(w.get("darkvision", 0)) != int(old.get("darkvision", 0)):
		lines.append("Scurovisione %d m" % int(w.darkvision))
	for a in w.saves:
		if not old.get("saves", []).has(a):
			lines.append("Competente nei TS su %s" % Rules.ABILITY_NAMES[a])
	if str(w.get("resist", "")) != str(old.get("resist", "")):
		lines.append("Resistenze: %s" % w.resist)
	w.spells.sort_custom(func(x, y): return int(x.lvl) < int(y.lvl) or (int(x.lvl) == int(y.lvl) and str(x.name) < str(y.name)))
	if not _new_spells.is_empty():
		lines.append("Incantesimi in più: %s" % ", ".join(_new_spells))
	Rules.sync_slots(w)
	var was := old.duplicate(true)
	Rules.sync_slots(was)
	if was.slots_max != w.slots_max:
		lines.append("Slot incantesimo: %s" % ", ".join(range(9).filter(func(i): return int(w.slots_max[i]) > 0).map(func(i): return "%d di %d°" % [int(w.slots_max[i]), i + 1])))
	var a0 := Rules.spell_numbers(old)
	var a1 := Rules.spell_numbers(w)
	if not a1.is_empty() and a0 != a1:
		lines.append("Incantesimi: CD %d, attacco %s" % [int(a1[0]), Rules.fmt_mod(a1[1])])
	var before := {}
	for r in Rules.resources(old):
		before[r.key] = int(r.max)
	for r in Rules.resources(w):
		if int(before.get(r.key, 0)) != int(r.max):
			lines.append("%s: %d %s" % [r.name, int(r.max), "uso" if int(r.max) == 1 else "usi"])


## What feats and features add to initiative besides Dexterity.
static func _init_extra(ch: Dictionary) -> int:
	var n := int(ch.get("prof", 2)) if has_feat(ch, "Allerta") else 0
	if has_feat(ch, "Agguato terrificante"):
		n += Rules.mod(ch.ab.SAG)
	return n


## Armour class: known for who fights without armour, otherwise a reminder.
func _armour(changed: Array) -> void:
	if int(w.get("ac", 10)) != int(old.get("ac", 10)):
		lines.append("CA %d, ora %d" % [int(old.get("ac", 10)), int(w.ac)])
	for f in [["barbaro", "COS"], ["monaco", "SAG"]]:
		if classes_of(old).any(func(c): return c[0] == f[0]):
			var a0 := 10 + Rules.mod(old.ab.DES) + Rules.mod(old.ab[f[1]])
			var a1 := 10 + Rules.mod(w.ab.DES) + Rules.mod(w.ab[f[1]])
			if a0 != a1 and [0, 2].has(int(old.get("ac", 10)) - a0):
				w.ac = clampi(int(w.ac) + a1 - a0, 0, 40)
				lines.append("CA %d, ora %d (senza armatura)" % [int(old.ac), int(w.ac)])
				return
	if changed.has("DES"):
		lines.append("Da controllare: la CA, perché la Destrezza è salita")


## Attack bonus and damage of the sheet's attacks. The ability is the one that
## explains the bonus written there; when none does only the proficiency moves.
func _attacks() -> void:
	var dp := int(w.prof) - int(old.get("prof", 2))
	for at in w.attacks:
		var weapon := Weapons.find(str(at.name))
		var order: Array = []
		var ranged := false
		if not weapon.is_empty():
			ranged = float(weapon[2]) == 0.0
			order = ["DES"] if ranged else ["FOR"]
			if str(weapon[4]).contains("finesse"):
				order = ["DES", "FOR"] if int(old.ab.DES) >= int(old.ab.FOR) else ["FOR", "DES"]
		elif not Rules.spell_numbers(old).is_empty() and not Spells.find(str(at.name)).is_empty():
			order = [Rules.spell_numbers(old)[2]]
		for a in ["FOR", "DES", "CAR", "SAG", "INT"]:
			if not order.has(a):
				order.append(a)
		var ab := ""
		for a in order:
			var rest := int(at.bonus) - int(old.get("prof", 2)) - Rules.mod(old.ab[a])
			if rest >= 0 and rest <= (3 if order.find(a) < 1 + int(not weapon.is_empty() and str(weapon[4]).contains("finesse")) else 0):
				ab = a
				break
		var da := 0 if ab == "" else Rules.mod(w.ab[ab]) - Rules.mod(old.ab[ab])
		var plus := dp + da + (_ranged if ranged else 0)
		var dmg := _damage(str(at.damage), Rules.mod(old.ab[ab]), da) if da != 0 else str(at.damage)
		if plus == 0 and dmg == str(at.damage):
			continue
		lines.append("%s: %s, ora %s%s" % [at.name, Rules.fmt_mod(at.bonus), Rules.fmt_mod(int(at.bonus) + plus), " (%s)" % dmg if dmg != str(at.damage) else ""])
		at.bonus = clampi(int(at.bonus) + plus, -20, 30)
		at.damage = dmg


## "1d8+3 taglienti" with the ability modifier one point higher. Left alone
## when the damage does not hold the modifier (a spell, the other hand).
static func _damage(txt: String, mod_old: int, delta: int) -> String:
	var m := RegEx.create_from_string("(\\d*d\\d+)\\s*([+-]\\s*\\d+(?!\\d*d))?").search(txt)
	if m == null:
		return txt
	var flat := int(m.get_string(2).replace(" ", "")) if m.get_string(2) != "" else 0
	if flat < mod_old or (flat == 0 and mod_old != 0):
		return txt
	var n := flat + delta
	return (txt.left(m.get_start(1)) + m.get_string(1) + ("%+d" % n if n != 0 else "") + txt.substr(m.get_end())).left(40)
