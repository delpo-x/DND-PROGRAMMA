class_name MonsterAI
## Rule-based monster turns for Dnd The Game: no AI model, works offline.
## Picks the action with the best expected damage, the target, recharge
## abilities such as a dragon's breath, and when to run away.
## Monsters share out the characters: each one already facing other monsters
## is less attractive, and a monster in melee stays on whoever is next to it.

const SKIP_CONDS := ["Paralizzato", "Pietrificato", "Privo di sensi", "Stordito", "Incapacitato"]
## Creatures that never flee: no mind, or no fear.
const FEARLESS := ["non morto", "zombi", "scheletr", "costrutto", "golem", "melma", "gelatina", "elementale",
	"demone", "diavolo", "drag", "capo", "boss", "re ", "regina"]

## Recharge state per monster and ability: "m12|Soffio di fuoco" -> true when spent.
static var spent: Dictionary = {}


## Who each monster went for last: "m12" -> character id.
static var focus: Dictionary = {}

const CROWD := 0.9  # each other monster already on a character makes it less attractive
const FAR := 3.0  # a character that can't be reached this turn
const SPLIT := 0.4  # chance that a multiattack is shared between two characters


static func reset() -> void:
	spent.clear()
	focus.clear()


## Average of a dice formula ("2d6+3" -> 10).
static func avg(formula: String) -> float:
	if formula.strip_edges() == "":
		return 0.0
	var p := Actions.parse_dice(formula)
	var tot := float(p.get("mod", 0))
	for d in p.get("dice", []):
		tot += float(d[0]) * (float(d[1]) + 1.0) / 2.0
	return maxf(0.0, tot)


## Chance that +bonus hits armour class ac (natural 1 misses, 20 hits).
static func hit_chance(bonus: int, ac: int) -> float:
	return clampf((21.0 + bonus - ac) / 20.0, 0.05, 0.95)


## "ricarica 5-6" in the ability text -> 5; 0 when the ability has no recharge.
static func recharge_min(a: Dictionary) -> int:
	var txt := Actions.norm(str(a.get("note", "")) + " " + str(a.get("name", "")))
	var m := RegEx.create_from_string("ricarica ([1-6])").search(txt)
	return int(m.get_string(1)) if m else 0


static func fearless(m: Dictionary) -> bool:
	var txt := " " + Actions.norm(str(m.get("name", "")) + " " + str(m.get("kind", "")) + " " + str(m.get("notes", ""))) + " "
	for w in FEARLESS:
		if txt.contains(w):
			return true
	return false


## Characters the monster can fight: in combat and still standing.
static func foes(st) -> Array:
	var out: Array = []
	for c in st.ini().combatants:
		if c.type != "pc":
			continue
		var e: Dictionary = st.find_entity(str(c.ref))
		if not e.is_empty() and int(e.hp) > 0:
			out.append(str(c.ref))
	return out


## Monsters in combat still standing.
static func allies_up(st) -> int:
	var n := 0
	for c in st.ini().combatants:
		if c.type == "monster":
			var e: Dictionary = st.find_entity(str(c.ref))
			if not e.is_empty() and int(e.hp) > 0:
				n += 1
	return n


## Usable actions: attacks and damaging or hindering abilities.
static func usable(st, mid: String) -> Array:
	var out: Array = []
	for a in Actions.list_for(st, mid):
		if a.group == "Personalizzata":
			continue
		if not str(a.mode) in ["attack", "save"]:
			continue
		if recharge_min(a) > 0 and spent.get(mid + "|" + str(a.name), false):
			continue
		out.append(a)
	return out


## Improvised attack for monsters whose notes list no attacks.
static func fallback_attack(m: Dictionary) -> Dictionary:
	var a := Actions.blank_action()
	a.name = "Attacco"
	a.group = "Attacchi"
	var hp := int(m.get("hp_max", 7))
	a.bonus = 3 + int(hp >= 30) + int(hp >= 80)
	a.dmg = "1d6+1" if hp < 30 else ("2d6+3" if hp < 80 else "2d10+4")
	return a


## Expected damage of an action against the chosen targets.
static func value_of(st, a: Dictionary, targets: Array) -> float:
	var v := 0.0
	var base := avg(str(a.get("dmg", ""))) + avg(str(a.get("dmg2", "")))
	if str(a.mode) == "attack":
		for i in maxi(1, int(a.times)):
			var t: Dictionary = st.find_entity(str(targets[i % targets.size()]))
			v += base * hit_chance(int(a.bonus), int(t.get("ac", 12)))
		if not a.get("hit_save", {}).is_empty() or str(a.get("cond", "")) != "":
			v += 2.0
	else:
		var half := 0.75 if bool(a.get("half", true)) else 0.5
		v = base * half * targets.size()
		if str(a.get("cond", "")) != "":
			v += 4.0 * targets.size()
	return v


## How many other standing monsters went for this character last.
static func crowd(st, mid: String, id: String) -> int:
	var n := 0
	for c in st.ini().combatants:
		var ref := str(c.ref)
		if c.type == "monster" and ref != mid and str(focus.get(ref, "")) == id and int(st.find_entity(ref).get("hp", 0)) > 0:
			n += 1
	return n


## Characters already within the monster's melee reach on the map.
static func engaged(st, mid: String, ids: Array) -> Array:
	var r: float = 1.5 * st.reach_squares(mid) + 0.01
	return ids.filter(func(id):
		var d: float = st.map_dist_m(mid, id)
		return d >= 0 and d <= r and st.sees(mid, id))


## Characters a melee attack can get to this turn (everyone without a map).
static func reachable(st, mid: String, ids: Array) -> Array:
	var left: int = st.speed_squares(st.find_entity(mid))
	var want: int = st.reach_squares(mid)
	var costs: Dictionary = st.walk_map(mid)
	return ids.filter(func(id):
		if st.map_dist_m(mid, id) < 0:
			return true
		var c: int = st.walk_cost(mid, id, want, costs)
		return c >= 0 and c <= left)


## Order of preference among the characters: the ones fewer monsters are on,
## then concentrating casters, the wounded, lower armour, the one attacked
## before; a pinch of chance. `near` = the characters a melee attack reaches.
static func rank_targets(st, rng: RandomNumberGenerator, ids: Array, mid := "", near: Array = []) -> Array:
	var scored: Array = []
	for id in ids:
		var e: Dictionary = st.find_entity(id)
		var s := 0.6 * (1.0 - float(e.hp) / maxf(1.0, float(e.hp_max)))
		if mid != "":
			s -= CROWD * crowd(st, mid, id)
			if str(focus.get(mid, "")) == id:
				s += 0.4
			var dm: float = st.map_dist_m(mid, id)
			if dm >= 0:
				s -= 0.05 * dm / 1.5
			if not near.is_empty() and not near.has(id):
				s -= FAR
		if str(e.get("concentration", "")) != "":
			s += 0.5
		s -= float(e.get("ac", 12)) / 25.0
		s += rng.randf() * 0.9
		scored.append([s, id])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	return scored.map(func(x): return x[1])


## Decides the monster's turn. Returns one of:
##   {kind: "skip", why}
##   {kind: "flee", why}
##   {kind: "act", action, targets, why}
static func choose(st, mid: String, rng: RandomNumberGenerator) -> Dictionary:
	var m: Dictionary = st.find_entity(mid)
	if m.is_empty() or int(m.get("hp", 0)) <= 0:
		return {"kind": "skip", "why": "a terra"}
	for c in SKIP_CONDS:
		if Actions.has_cond(m, c):
			return {"kind": "skip", "why": c.to_lower()}
	var ids := foes(st)
	if ids.is_empty():
		return {"kind": "skip", "why": "nessun nemico in piedi"}
	# recharge rolls at the start of the turn (d6)
	for a in Actions.list_for(st, mid):
		var key := mid + "|" + str(a.name)
		var rmin := recharge_min(a)
		if rmin > 0 and spent.get(key, false) and rng.randi_range(1, 6) >= rmin:
			spent[key] = false
	var ratio := float(m.hp) / maxf(1.0, float(m.hp_max))
	if ratio <= 0.25 and not fearless(m):
		var chance := 0.35 + (0.35 if allies_up(st) <= 1 else 0.0)
		if rng.randf() < chance:
			return {"kind": "flee", "why": "ferito gravemente"}
	var acts := usable(st, mid)
	if acts.is_empty():
		acts = [fallback_attack(m)]
	# in melee the monster stays on the characters next to it: walking away
	# would leave them free to strike its back
	var close := engaged(st, mid, ids)
	var near := close if not close.is_empty() else reachable(st, mid, ids)
	var order := rank_targets(st, rng, ids, mid)
	var melee := rank_targets(st, rng, close if not close.is_empty() else ids, mid, near)
	# whoever a wall hides comes last for shots, and areas do not get there
	var seen := order.filter(func(x): return st.sees(mid, x))
	order = seen + order.filter(func(x): return not seen.has(x))
	var best: Dictionary = {}
	var best_t: Array = []
	var best_v := -1.0
	for a in acts:
		var t: Array
		if str(a.mode) == "save" and int(a.targets) == 0:
			# area: the characters are assumed close together, up to three caught
			var cov := Actions.area_cover(st, mid, a, order)
			var open := order.filter(func(x): return int(cov.get(x, 0)) != MapSight.TOTAL)
			if open.is_empty():
				open = order
			t = open.slice(0, mini(3, open.size()))
		else:
			var n := maxi(1, int(a.targets)) if str(a.mode) == "save" else 1
			var pick := melee if _is_melee(a) else order
			t = pick.slice(0, mini(n, pick.size()))
		var v := value_of(st, a, t) * (0.9 + rng.randf() * 0.2)
		if _is_melee(a) and not near.has(t[0]):
			v *= 0.15  # nobody in reach this turn: it would only run
		elif not _is_melee(a) and not seen.has(t[0]):
			v *= 0.3  # it would have to look for a line first
		elif bool(a.get("ranged", false)) and str(a.mode) == "attack" and not close.is_empty():
			v *= 0.6  # shooting with an enemy adjacent has disadvantage
		if v > best_v:
			best_v = v
			best = a
			best_t = t
	if recharge_min(best) > 0:
		spent[mid + "|" + str(best.name)] = true
	focus[mid] = str(best_t[0])
	# several attacks and two characters in reach: sometimes one each
	if str(best.mode) == "attack" and int(best.times) > 1:
		var others := (close if _is_melee(best) and st.map_dist_m(mid, best_t[0]) >= 0 else ids).filter(func(x): return x != best_t[0])
		if not others.is_empty() and (close.has(best_t[0]) or not _is_melee(best) or st.map_dist_m(mid, best_t[0]) < 0) and rng.randf() < SPLIT:
			best_t = [best_t[0], rank_targets(st, rng, others, mid)[0]]
	var why := "sceglie un avversario" if best_t.size() == 1 else "prende più bersagli possibile"
	return {"kind": "act", "action": best, "targets": best_t, "why": why}


static func _is_melee(a: Dictionary) -> bool:
	return str(a.get("mode", "")) == "attack" and not bool(a.get("ranged", false))
