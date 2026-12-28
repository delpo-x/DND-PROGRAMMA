class_name Weapons
## Every weapon of the Player's Handbook 2024: damage type, reach and range in
## metres, properties that change the rolls. Damage and attack bonus stay the
## ones written on the character sheet.

## [names (Italian first, then aliases), damage type, reach (0 = only ranged),
##  [normal, long] range or [], flags, mastery]
## flags: light, heavy, loading, finesse
const LIST: Array = [
	# simple melee
	["randello pesante|clava pesante|greatclub", "Contundente", 1.5, [], "", "push"],
	["randello|clava|club", "Contundente", 1.5, [], "light", "slow"],
	["pugnale|dagger", "Perforante", 1.5, [6, 18], "light finesse", "nick"],
	["ascia da lancio|accetta|ascia|handaxe", "Tagliente", 1.5, [6, 18], "light", "vex"],
	["giavellotto|javelin", "Perforante", 1.5, [9, 36], "", "slow"],
	["martello leggero|light hammer", "Contundente", 1.5, [6, 18], "light", "nick"],
	["mazza|mace", "Contundente", 1.5, [], "", "sap"],
	["bastone ferrato|bastone da combattimento|bastone|quarterstaff", "Contundente", 1.5, [], "", "topple"],
	["falcetto|sickle", "Tagliente", 1.5, [], "light", "nick"],
	["lancia|spear", "Perforante", 1.5, [6, 18], "", "sap"],
	# simple ranged
	["dardo|dardi|dart", "Perforante", 0.0, [6, 18], "finesse", "vex"],
	["balestra leggera|balestra|light crossbow|crossbow", "Perforante", 0.0, [24, 96], "loading", "slow"],
	["arco corto|arco|shortbow", "Perforante", 0.0, [24, 96], "", "vex"],
	["fionda|sling", "Contundente", 0.0, [9, 36], "", "slow"],
	# martial melee
	["ascia da battaglia|battleaxe", "Tagliente", 1.5, [], "", "topple"],
	["mazzafrusto|flail", "Contundente", 1.5, [], "", "sap"],
	["falcione|glaive", "Tagliente", 3.0, [], "heavy", "graze"],
	["ascia bipenne|greataxe", "Tagliente", 1.5, [], "heavy", "cleave"],
	["spadone|spada a due mani|greatsword", "Tagliente", 1.5, [], "heavy", "graze"],
	["alabarda|halberd", "Tagliente", 3.0, [], "heavy", "cleave"],
	["lancia da cavaliere|lancia da giostra|lance", "Perforante", 3.0, [], "heavy", "topple"],
	["spada lunga|longsword", "Tagliente", 1.5, [], "", "sap"],
	["maglio|maul", "Contundente", 1.5, [], "heavy", "topple"],
	["stella del mattino|morgenstern|morningstar", "Perforante", 1.5, [], "", "sap"],
	["picca|lancia lunga|pike", "Perforante", 3.0, [], "heavy", "push"],
	["stocco|rapier", "Perforante", 1.5, [], "finesse", "vex"],
	["scimitarra|scimitar", "Tagliente", 1.5, [], "light finesse", "nick"],
	["spada corta|shortsword", "Perforante", 1.5, [], "light finesse", "vex"],
	["tridente|trident", "Perforante", 1.5, [6, 18], "", "topple"],
	["martello da guerra|warhammer", "Contundente", 1.5, [], "", "push"],
	["piccone da guerra|piccone|war pick", "Perforante", 1.5, [], "", "sap"],
	["frusta|whip", "Tagliente", 3.0, [], "finesse", "slow"],
	# martial ranged
	["cerbottana|blowgun", "Perforante", 0.0, [7.5, 30], "loading", "vex"],
	["balestra a mano|hand crossbow", "Perforante", 0.0, [9, 36], "light loading", "vex"],
	["balestra pesante|heavy crossbow", "Perforante", 0.0, [30, 120], "heavy loading", "push"],
	["arco lungo|longbow", "Perforante", 0.0, [45, 180], "heavy", "slow"],
	["moschetto|musket", "Perforante", 0.0, [12, 36], "loading", "slow"],
	["pistola|pistol", "Perforante", 0.0, [9, 27], "loading", "vex"],
]

## What a mastery does, for the action's note.
const MASTERY := {
	"cleave": ["Falciare", "un secondo attacco a chi è a 1,5 m dal bersaglio, una volta per turno"],
	"graze": ["Colpo di striscio", "se manca, infligge comunque il modificatore di caratteristica"],
	"nick": ["Graffiare", "l'attacco extra con l'arma leggera non usa l'azione bonus"],
	"push": ["Spingere", "chi è colpito arretra di 3 m"],
	"sap": ["Fiaccare", "chi è colpito ha svantaggio al prossimo attacco"],
	"slow": ["Rallentare", "chi è colpito perde 3 m di velocità"],
	"topple": ["Rovesciare", "chi è colpito fa un TS Costituzione o cade prono"],
	"vex": ["Vessare", "vantaggio al tuo prossimo attacco contro chi è colpito"]}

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
	a.mastery = str(w[5])


## Who may use masteries (PHB 2024): barbarian, fighter, paladin, ranger and
## rogue. "senza padronanza" or "padronanza" in the attack's name decides
## for the weapons left out and for feats.
static func trained(e: Dictionary, attack_name: String) -> bool:
	var n := Actions.norm(attack_name)
	if n.contains("senza padronanza"):
		return false
	return n.contains("padronanza") or Actions._has_cls(e, ["barbar", "guerrier", "fighter", "paladin", "ranger", "ladr", "rogue"])
