class_name Weapons
## Every weapon of the Player's Handbook 2024: damage type, reach and range in
## metres, properties that change the rolls. Damage and attack bonus stay the
## ones written on the character sheet.

## [names (Italian first, then aliases), damage type, reach (0 = only ranged),
##  [normal, long] range or [], flags]
## flags: light, heavy, loading
const LIST: Array = [
	# simple melee
	["randello pesante|clava pesante|greatclub", "Contundente", 1.5, [], ""],
	["randello|clava|club", "Contundente", 1.5, [], "light"],
	["pugnale|dagger", "Perforante", 1.5, [6, 18], "light"],
	["ascia da lancio|accetta|ascia|handaxe", "Tagliente", 1.5, [6, 18], "light"],
	["giavellotto|javelin", "Perforante", 1.5, [9, 36], ""],
	["martello leggero|light hammer", "Contundente", 1.5, [6, 18], "light"],
	["mazza|mace", "Contundente", 1.5, [], ""],
	["bastone ferrato|bastone da combattimento|bastone|quarterstaff", "Contundente", 1.5, [], ""],
	["falcetto|sickle", "Tagliente", 1.5, [], "light"],
	["lancia|spear", "Perforante", 1.5, [6, 18], ""],
	# simple ranged
	["dardo|dardi|dart", "Perforante", 0.0, [6, 18], ""],
	["balestra leggera|balestra|light crossbow|crossbow", "Perforante", 0.0, [24, 96], "loading"],
	["arco corto|arco|shortbow", "Perforante", 0.0, [24, 96], ""],
	["fionda|sling", "Contundente", 0.0, [9, 36], ""],
	# martial melee
	["ascia da battaglia|battleaxe", "Tagliente", 1.5, [], ""],
	["mazzafrusto|flail", "Contundente", 1.5, [], ""],
	["falcione|glaive", "Tagliente", 3.0, [], "heavy"],
	["ascia bipenne|greataxe", "Tagliente", 1.5, [], "heavy"],
	["spadone|spada a due mani|greatsword", "Tagliente", 1.5, [], "heavy"],
	["alabarda|halberd", "Tagliente", 3.0, [], "heavy"],
	["lancia da cavaliere|lancia da giostra|lance", "Perforante", 3.0, [], "heavy"],
	["spada lunga|longsword", "Tagliente", 1.5, [], ""],
	["maglio|maul", "Contundente", 1.5, [], "heavy"],
	["stella del mattino|morgenstern|morningstar", "Perforante", 1.5, [], ""],
	["picca|lancia lunga|pike", "Perforante", 3.0, [], "heavy"],
	["stocco|rapier", "Perforante", 1.5, [], ""],
	["scimitarra|scimitar", "Tagliente", 1.5, [], "light"],
	["spada corta|shortsword", "Perforante", 1.5, [], "light"],
	["tridente|trident", "Perforante", 1.5, [6, 18], ""],
	["martello da guerra|warhammer", "Contundente", 1.5, [], ""],
	["piccone da guerra|piccone|war pick", "Perforante", 1.5, [], ""],
	["frusta|whip", "Tagliente", 3.0, [], ""],
	# martial ranged
	["cerbottana|blowgun", "Perforante", 0.0, [7.5, 30], "loading"],
	["balestra a mano|hand crossbow", "Perforante", 0.0, [9, 36], "light loading"],
	["balestra pesante|heavy crossbow", "Perforante", 0.0, [30, 120], "heavy loading"],
	["arco lungo|longbow", "Perforante", 0.0, [45, 180], "heavy"],
	["moschetto|musket", "Perforante", 0.0, [12, 36], "loading"],
	["pistola|pistol", "Perforante", 0.0, [9, 27], "loading"],
]

static var _found := {}


## The weapon a name speaks of ("Arco lungo +1", "Longsword"), [] when none.
## The longest matching name wins: "lancia da cavaliere" is not a "lancia".
static func find(weapon_name: String) -> Array:
	var n := Actions.norm(weapon_name)
	if _found.has(n):
		return _found[n]
	var best: Array = []
	var best_len := 0
	for w in LIST:
		for alias in str(w[0]).split("|"):
			var at := n.find(alias)
			if at < 0 or alias.length() <= best_len:
				continue
			var end := at + alias.length()
			if (at > 0 and _letter(n[at - 1])) or (end < n.length() and _letter(n[end])):
				continue
			best = w
			best_len = alias.length()
	if _found.size() > 500:
		_found.clear()
	_found[n] = best
	return best


static func _letter(c: String) -> bool:
	return c >= "a" and c <= "z"


## Writes into an action what the weapon in its name can do.
static func fill(a: Dictionary) -> void:
	var w := find(str(a.name))
	if w.is_empty():
		return
	a.type = str(w[1])
	a.reach = float(w[2])
	a.range = w[3].duplicate()
	a.thrown = a.reach > 0.0 and not a.range.is_empty()
	var n := Actions.norm(str(a.name))
	a.ranged = a.reach == 0.0 or (a.thrown and (n.contains("lancio") and not n.contains("ascia da lancio") or n.contains("lanciat")))
	a.props = str(w[4])
