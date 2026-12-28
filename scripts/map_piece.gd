class_name MapPiece
## Big creatures on the battle map. A piece covers a block of `space` squares a
## side (1 normal, 2 Large, 3 Huge, 4 Gargantuan); the x, y of its token are the
## top-left square of the block. Distances, cover and sight count from whichever
## squares of the two blocks are best. web/mapview.js repeats gap() and the
## anchor rule for the phones.

const SIZES := [[1, "Normale (1 casella)"], [2, "Grande (2 × 2)"], [3, "Enorme (3 × 3)"], [4, "Mastodontica (4 × 4)"]]
const CORNERS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

## Creatures of the manuals by size: the name has to start like this, so that
## "Cacciatore di troll" stays a person. The first match wins.
const BY_NAME := [
	[4, "drago .*antico|antico drago|ancient .*dragon|verme purpureo|purple worm|kraken|tarrasque|tarasque|roc|tartaruga dragona|dragon turtle"],
	[3, "drago .*adulto|adult .*dragon|dracolich|gigante|(?:hill|stone|frost|fire|cloud|storm) giant|fomorian|idra|hydra|tirannosauro|tyrannosaurus|triceratopo|triceratops|anchilosauro|ankylosaurus|treant|albero risvegliato|awakened tree|ciclope|cyclops|mammut|mammoth|elefante|elephant|orca|killer whale|squalo gigante|giant shark|coccodrillo gigante|giant crocodile|scimmia gigante|gorilla gigante|giant ape|alce gigante|giant elk|serpente stritolatore gigante|giant constrictor|yeti abominevole|abominable yeti|behir|remorhaz|goristro|balor|empireo|empyrean"],
	[2, "giovane drago|young .*(?:dragon|remorhaz)|giovane remorhaz|drago(?! (?:fatato|bambino))|shadow dragon|half-ogre|mezz'?ogre|ogre|zombi ogre|troll|ettin|oni|minotaur|scheletro di (?:minotauro|cavallo)|gufoorso|owlbear|lupo (?:crudele|feroce|invernale)|dire wolf|winter wolf|worg|warg|ragno gigante|giant spider|scorpione gigante|giant scorpion|aquila gigante|giant eagle|cinghiale gigante|giant boar|rospo gigante|giant toad|lucertola gigante|giant lizard|iena gigante|giant hyena|avvoltoio gigante|giant vulture|piovra gigante|polpo gigante|giant octopus|orso (?:bruno|polare)|(?:brown|polar) bear|leone|leonessa|lion|tigre|tiger|rinoceronte|rhinoceros|coccodrillo|crocodile|allosaur|plesiosaur|cavallo|(?:draft|riding) horse|warhorse|cammello|camel|incubo equino|nightmare|unicorn|pegas|ippogrifo|hippogriff|grifone|griffon|centaur|manticora|manticore|chimera|viverna|wyvern|cubo gelatinoso|gelatinous cube|protoplasma|melma ocra|ochre jelly|black pudding|ankheg|carrion crawler|merrow|tappeto soffocante|rug of smothering|pentadrone|bestia distorcente|displacer beast|hook horror|orrore uncinato|water weird|yeti|(?:bone|spirit|guardian) naga|naga|chuul|lamia|elementale|(?:air|earth|fire|water) elemental|barlgura|beholder|osservatore|death tyrant|bulette|gorgon|otyugh|(?:red|blue|green) slaad|slaad (?:rosso|blu|verde)|roper|salamander|salamandra|shambling mound|cumulo strisciante|umber hulk|chasme|drider|vrock|shield guardian|guardiano scudo|yuan-ti abomin(?:ation|io)|cloaker|hezrou|bone devil|diavolo d'ossa|golem di (?:pietra|ferro|argilla)|(?:clay|stone|iron) golem|glabrezu|nycaloth|aboleth|dao|djinni|efreeti|marid|gynosphinx|androsphinx|sfinge|horned devil|diavolo cornuto|ice devil|diavolo del ghiaccio|nalfeshnee|marilith|planetar|pit fiend|diavolo della fossa|solar"],
]

static var _names: Array = []
static var _said := RegEx.create_from_string("(?i)\\b(?:taglia|creatura) (grande|enorme|mastodontica|colossale)")
static var _grounds := {}  # what a big creature can walk on, by map and size


static func space(e: Dictionary) -> int:
	return clampi(int(e.get("space", 1)), 1, 4)


static func label(n: int) -> String:
	return SIZES[clampi(n, 1, 4) - 1][1]


## Squares a side for a creature of the manuals, from its name or from a note
## such as "Taglia Grande"; 1 when nothing says otherwise.
static func guess(cname: String, notes := "") -> int:
	if _names.is_empty():
		for b in BY_NAME:
			_names.append([b[0], RegEx.create_from_string("^(?:(?:capo|re|regina|vecchi[oa]|grande) )?(?:%s)(?:o|us|i)?(?![a-zà-ù])" % b[1])])
	var said := _said.search(notes)
	if said:
		return {"grande": 2, "enorme": 3}.get(said.get_string(1).to_lower(), 4)
	var low := cname.strip_edges().to_lower()
	for b in _names:
		if b[1].search(low):
			return b[0]
	return 1


# ------------------------------------------------------------------ geometry
static func rect(st, t: Dictionary) -> Rect2i:
	var s := space(st.find_entity(str(t.ref)))
	return Rect2i(int(t.x), int(t.y), s, s)


## Squares between two blocks as creatures count them: 0 overlapping, 1 side by
## side, like the distance between two squares.
static func gap(a: Rect2i, b: Rect2i) -> int:
	return maxi(0, 1 + maxi(maxi(b.position.x - a.end.x, a.position.x - b.end.x), maxi(b.position.y - a.end.y, a.position.y - b.end.y)))


static func cells(r: Rect2i) -> Array:
	var out: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


static func center(r: Rect2i) -> Vector2:
	return Vector2(r.position) + Vector2(r.size) / 2.0


## An area takes a creature when it covers at least one of its squares.
static func caught(r: Rect2i, squares: Array) -> bool:
	return cells(r).any(func(q): return squares.has(q))


## Top-left square of a piece whose middle is at `p` (in squares).
static func anchor(p: Vector2, s: int) -> Vector2i:
	return Vector2i((p - Vector2.ONE * (s - 1) / 2.0).floor())


## Cover between two blocks: the best pair of squares decides.
static func cover(mp: Dictionary, a: Rect2i, b: Rect2i) -> int:
	if a.size.x == 1 and b.size.x == 1:
		return MapSight.cover(mp, a.position, b.position)
	if gap(a, b) == 0:
		return 0
	var best := MapSight.TOTAL
	for p in cells(a):
		for q in cells(b):
			best = mini(best, MapSight.cover(mp, p, q))
			if best == 0:
				return 0
	return best


# ------------------------------------------------------------------- walking
## The ground as a creature of that size finds it, by top-left square:
##   shut   it does not fit there
##   hard   difficult terrain under it
##   tight  it does not fit, but one size smaller does: it squeezes through at
##          extra cost and cannot stop (PHB); top-left -> the free blocks
static func ground(mp: Dictionary, s: int) -> Dictionary:
	var shut := MapSight.squares(mp, "blocked")
	var hard := MapSight.squares(mp, "difficult")
	if s == 1:
		return {"shut": shut, "hard": hard, "tight": {}}
	var n := GameState.map_size(mp)
	var key := [mp.get("blocked", []).hash(), mp.get("difficult", []).hash(), n, s]
	if _grounds.has(key):
		return _grounds[key]
	if _grounds.size() > 40:
		_grounds.clear()
	var g := {"shut": {}, "hard": {}, "tight": {}}
	var inner := cells(Rect2i(0, 0, s - 1, s - 1))
	for o in cells(Rect2i(0, 0, s, s)):
		for q in shut:
			g.shut[q - o] = true
		for q in hard:
			g.hard[q - o] = true
	for p in g.shut:
		if p.x < 0 or p.y < 0 or p.x + s > n.x or p.y + s > n.y:
			continue
		var free: Array = []
		for c in CORNERS:
			if inner.all(func(o): return not shut.has(p + c + o)):
				free.append(p + c)
		# two blocks that only touch at a corner are not a passage
		if free.is_empty() or (free.size() == 2 and free[0].x != free[1].x and free[0].y != free[1].y):
			continue
		g.tight[p] = free
	_grounds[key] = g
	return g


## Cost in squares of one step between neighbouring top-left squares; 0 = no way.
static func step(g: Dictionary, p: Vector2i, q: Vector2i, s: int) -> int:
	var cost := 2 if g.hard.has(q) else 1
	if g.shut.has(q):
		if not g.tight.has(q):
			return 0
		var from: Array = g.tight.get(p, CORNERS.map(func(c): return p + c))
		return cost + 1 if g.tight[q].any(func(c): return from.has(c)) else 0
	# between two obstacles that meet at a corner
	if p.x != q.x and p.y != q.y and g.shut.has(Vector2i(p.x, q.y)) and g.shut.has(Vector2i(q.x, p.y)):
		return 0 if s == 1 else cost + 1
	return cost
