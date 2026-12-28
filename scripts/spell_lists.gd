class_name SpellLists
## Which classes have each spell of Spells.LIST and its school, for the guided
## level up. From the System Reference Document 5.2 (CC-BY-4.0, Wizards of the
## Coast) for the spells that are in it.
##
## {last alias in Spells.LIST: "classes school"}: b bard, c cleric, d druid,
## p paladin, r ranger, s sorcerer, w warlock, m wizard (mago).

const SCHOOLS := {"abi": "Abiurazione", "amm": "Ammaliamento", "div": "Divinazione", "evo": "Evocazione",
	"ill": "Illusione", "inv": "Invocazione", "nec": "Necromanzia", "tra": "Trasmutazione"}

const OF := {
	"friends": "bmsw amm", "druidcraft": "d tra", "vicious mockery": "b amm", "true strike": "bmsw div", "fire bolt": "ms inv",
	"eldritch blast": "w inv", "elementalism": "dms tra", "sorcerous burst": "s inv", "sacred flame": "c inv", "acid splash": "ms inv",
	"thorn whip": "d tra", "starry wisp": "bd inv", "guidance": "cd div", "minor illusion": "bmsw ill", "blade ward": "bmsw abi",
	"light": "bcms inv", "dancing lights": "bms ill", "mage hand": "bmsw evo", "message": "bdms tra", "word of radiance": "c inv",
	"prestidigitation": "bmsw tra", "produce flame": "d evo", "ray of frost": "ms inv", "resistance": "cd abi", "toll the dead": "cmw nec",
	"mending": "bcdms tra", "spare the dying": "cd nec", "mind sliver": "msw amm", "thunderclap": "bdmsw inv", "shillelagh": "d tra",
	"poison spray": "dmsw nec", "shocking grasp": "ms inv", "thaumaturgy": "c tra", "chill touch": "msw nec", "alarm": "mr abi",
	"animal friendship": "bdr amm", "bane": "bcw amm", "armor of agathys": "w abi", "mage armor": "ms abi", "goodberry": "dr evo",
	"bless": "cp amm", "arms of hadar": "w evo", "feather fall": "bms tra", "disguise self": "bms ill", "charm person": "bdmsw amm",
	"ensnaring strike": "r evo", "ice knife": "dms evo", "command": "bcp amm", "comprehend languages": "bmsw div",
	"create or destroy water": "cd tra", "cure wounds": "bcdpr abi", "magic missile": "ms inv", "witch bolt": "msw inv",
	"guiding bolt": "c inv", "tenser's floating disk": "m evo", "compelled duel": "p amm", "heroism": "bp amm", "divine favor": "p tra",
	"faerie fire": "bd inv", "chromatic orb": "ms inv", "hail of thorns": "r evo", "identify": "bm div", "silent image": "bms ill",
	"detect evil and good": "cp div", "detect magic": "bcdmprsw div", "detect poison and disease": "cdpr div", "inflict wounds": "c nec",
	"hellish rebuke": "w inv", "entangle": "dr evo", "hex": "w amm", "burning hands": "ms inv", "hunter's mark": "r div",
	"fog cloud": "dmrs evo", "thunderwave": "bdms inv", "speak with animals": "bdrw div", "healing word": "bcd abi",
	"longstrider": "bdmr tra", "protection from evil and good": "cdmpw abi", "wrathful smite": "p nec", "divine smite": "p inv",
	"searing smite": "p inv", "thunderous smite": "p inv", "purify food and drink": "cdp tra", "ray of sickness": "ms nec",
	"tasha's hideous laughter": "bmw amm", "expeditious retreat": "msw tra", "jump": "dmrs tra", "sanctuary": "c abi",
	"illusory script": "bmw ill", "shield": "ms abi", "shield of faith": "cp abi", "unseen servant": "bmw evo", "sleep": "bms amm",
	"color spray": "bms ill", "dissonant whispers": "b amm", "find familiar": "m evo", "grease": "ms evo", "false life": "ms nec",
	"aid": "bcdpr abi", "alter self": "ms tra", "enthrall": "bw amm", "magic weapon": "mprs tra", "spiritual weapon": "c inv",
	"nystul's magic aura": "m ill", "hold person": "bcdmsw amm", "magic mouth": "bm ill", "calm emotions": "bc amm", "deafness": "bcms tra",
	"summon beast": "dr evo", "cordon of arrows": "r tra", "crown of madness": "bmsw amm", "spike growth": "dr tra",
	"continual flame": "cdm inv", "gust of wind": "dmrs inv", "moonlight fount": "bd inv", "phantasmal force": "bms ill",
	"shatter": "bms inv", "melf's acid arrow": "m inv", "mirror image": "bmsw ill", "detect thoughts": "bms div", "reduce": "bdms tra",
	"invisibility": "bmsw ill", "flame blade": "ds inv", "mind spike": "msw div", "warding bond": "cp abi", "levitate": "ms tra",
	"locate animals or plants": "bdr div", "locate object": "bcdmpr div", "animal messenger": "bdr amm", "spider climb": "msw tra",
	"cloud of daggers": "bmsw evo", "darkness": "msw inv", "pass without trace": "dr abi", "misty step": "msw evo", "barkskin": "dr tra",
	"beast sense": "dr div", "enhance ability": "bcdmrs tra", "prayer of healing": "cp abi", "augury": "cdm div",
	"protection from poison": "cdpr abi", "shining smite": "p tra", "ray of enfeeblement": "mw nec", "moonbeam": "d inv",
	"scorching ray": "ms inv", "web": "ms evo", "gentle repose": "cmp nec", "heat metal": "bd tra", "lesser restoration": "bcdpr abi",
	"knock": "bms tra", "darkvision": "dmrs tra", "arcane lock": "m abi", "flaming sphere": "dms evo", "blur": "ms ill",
	"silence": "bcr ill", "dragon's breath": "ms tra", "suggestion": "bmsw amm", "find steed": "p evo", "find traps": "cdr div",
	"rope trick": "m tra", "see invisibility": "bms div", "arcane vigor": "ms abi", "zone of truth": "bcp amm", "animate dead": "cm nec",
	"nondetection": "bmr abi", "elemental weapon": "dpr tra", "aura of vitality": "cdp abi", "water walk": "cdrs tra",
	"leomund's tiny hut": "bm inv", "magic circle": "cmpw abi", "clairvoyance": "bcms div", "counterspell": "msw abi",
	"summon fey": "dmrw evo", "summon undead": "mw nec", "create food and water": "cp evo", "plant growth": "bdr tra",
	"phantom steed": "m ill", "dispel magic": "bcdmprsw abi", "conjure animals": "dr evo", "conjure barrage": "r evo",
	"hunger of hadar": "w evo", "beacon of hope": "c abi", "meld into stone": "cdr tra", "gaseous form": "msw tra",
	"lightning arrow": "r tra", "lightning bolt": "ms inv", "glyph of warding": "bcm abi", "spirit guardians": "c evo",
	"major image": "bmsw ill", "blink": "ms tra", "sending": "bcm div", "call lightning": "d evo", "slow": "bms tra",
	"tongues": "bcmsw div", "daylight": "cdprs inv", "crusader's mantle": "p inv", "feign death": "bcdm nec", "wind wall": "dr inv",
	"stinking cloud": "bms evo", "fireball": "ms inv", "speak with dead": "bcm nec", "speak with plants": "bdr tra",
	"mass healing word": "bc abi", "fear": "bmsw ill", "protection from energy": "cdmrs abi", "blinding smite": "p inv",
	"water breathing": "dmrs tra", "remove curse": "cmpw abi", "revivify": "cdpr nec", "bestow curse": "bcm nec", "sleet storm": "dms evo",
	"vampiric touch": "msw nec", "hypnotic pattern": "bmsw ill", "haste": "ms tra", "fly": "msw tra", "phantasmal killer": "bm ill",
	"aura of purity": "cp abi", "aura of life": "cp abi", "charm monster": "bdmsw amm", "compulsion": "b amm", "confusion": "bdms amm",
	"control water": "cdm tra", "summon aberration": "mw evo", "summon construct": "m evo", "summon elemental": "dmr evo",
	"divination": "cdm div", "dominate beast": "drs amm", "banishment": "cmpsw abi", "conjure minor elementals": "dm evo",
	"conjure woodland beings": "dr evo", "fabricate": "m tra", "guardian of faith": "c evo", "blight": "dmsw nec", "giant insect": "d evo",
	"death ward": "cp abi", "greater invisibility": "bms ill", "freedom of movement": "bcdr abi", "locate creature": "bcdmpr div",
	"polymorph": "bdms tra", "wall of fire": "dms inv", "arcane eye": "m div", "stoneskin": "dmrs tra", "dimension door": "bmsw evo",
	"staggering smite": "p amm", "grasping vine": "dr evo", "mordenkainen's private sanctum": "m abi", "stone shape": "cdm tra",
	"leomund's secret chest": "m evo", "fire shield": "dms inv", "mordenkainen's faithful hound": "m evo", "vitriolic sphere": "ms inv",
	"otiluke's resilient sphere": "m abi", "ice storm": "dms inv", "evard's black tentacles": "m evo", "hallucinatory terrain": "bdmw ill",
	"animate objects": "bms tra", "hold monster": "bmsw amm", "circle of power": "cmp abi", "teleportation circle": "bmsw evo",
	"steel wind strike": "mr evo", "flame strike": "c inv", "commune": "c div", "commune with nature": "dr div", "cone of cold": "dms inv",
	"legend lore": "bcm div", "contagion": "cd nec", "contact other plane": "mw div", "summon celestial": "cp evo",
	"summon dragon": "m evo", "geas": "bcdmp amm", "creation": "ms ill", "mass cure wounds": "bcd abi", "dispel evil and good": "cp abi",
	"dominate person": "bms amm", "conjure elemental": "dm evo", "conjure volley": "r evo", "swift quiver": "r tra", "mislead": "bmw ill",
	"antilife shell": "d abi", "planar binding": "bcdmw abi", "rary's telepathic bond": "bm div", "bigby's hand": "ms inv",
	"modify memory": "bm amm", "wall of force": "m inv", "wall of stone": "dms inv", "cloudkill": "ms evo", "destructive wave": "p inv",
	"passwall": "m tra", "insect plague": "cds evo", "yolande's regal presence": "bm amm", "banishing smite": "p evo",
	"reincarnate": "d nec", "raise dead": "bcp nec", "greater restoration": "bcdpr abi", "awaken": "bd tra", "hallow": "c abi",
	"scrying": "bcdmw div", "seeming": "bms ill", "dream": "bmw ill", "synaptic static": "bmsw amm", "telekinesis": "ms tra",
	"jallarzi's storm of radiance": "mw inv", "tree stride": "dr evo", "planar ally": "c evo", "heroes' feast": "bcd evo",
	"blade barrier": "c inv", "tasha's bubbling cauldron": "mw evo", "wind walk": "d tra", "flesh to stone": "dms tra",
	"chain lightning": "ms inv", "circle of death": "msw nec", "contingency": "m abi", "summon fiend": "mw evo",
	"drawmij's instant summons": "m evo", "create undead": "cmw nec", "otto's irresistible dance": "bm amm", "disintegrate": "ms tra",
	"conjure fey": "d evo", "harm": "c nec", "magic jar": "m nec", "globe of invulnerability": "ms abi", "guards and wards": "bm abi",
	"heal": "cd abi", "programmed illusion": "bm ill", "move earth": "dms tra", "wall of ice": "m inv", "wall of thorns": "d evo",
	"word of recall": "c evo", "forbiddance": "c abi", "sunbeam": "cdms inv", "otiluke's freezing sphere": "ms inv", "eyebite": "bmsw nec",
	"mass suggestion": "bms amm", "transport via plants": "d evo", "find the path": "bcd div", "true seeing": "bcmsw div",
	"finger of death": "msw nec", "conjure celestial": "c evo", "etherealness": "bcmsw evo", "forcecage": "bmw inv",
	"reverse gravity": "dms tra", "sequester": "m tra", "mordenkainen's magnificent mansion": "bm evo", "mirage arcane": "bdm ill",
	"delayed blast fireball": "ms inv", "power word fortify": "bc amm", "divine word": "c inv", "project image": "bm ill",
	"resurrection": "bc nec", "regenerate": "bcd tra", "symbol": "bcdm abi", "simulacrum": "m ill", "mordenkainen's sword": "bm inv",
	"plane shift": "cdmsw evo", "prismatic spray": "bms inv", "teleport": "bms evo", "fire storm": "cds inv", "sympathy": "bdm amm",
	"holy aura": "c abi", "antimagic field": "cm abi", "clone": "m nec", "feeblemind": "bdmw amm", "control weather": "cdm tra",
	"dominate monster": "bmsw amm", "sunburst": "cdms inv", "animal shapes": "d tra", "maze": "m evo", "glibness": "bw amm",
	"incendiary cloud": "dms evo", "power word stun": "bmsw amm", "demiplane": "msw evo", "telepathy": "m div", "earthquake": "cds tra",
	"tsunami": "d evo", "mind blank": "bm abi", "wish": "ms evo", "weird": "mw ill", "time stop": "ms tra", "mass heal": "c abi",
	"imprisonment": "mw abi", "true polymorph": "bmw tra", "prismatic wall": "bm abi", "power word heal": "bc amm",
	"power word kill": "bmsw amm", "gate": "cmsw evo", "foresight": "bdmw div", "astral projection": "cmw nec",
	"true resurrection": "cd nec", "meteor swarm": "ms inv", "storm of vengeance": "d evo", "shapechange": "dm tra",
}


## Spells of the given classes ("cdm"), at most of level `top` and at least
## `low`; `schools` narrows them down. Rows of Spells.LIST.
static func pick(classes: String, low: int, top: int, schools: Array = []) -> Array:
	var out: Array = []
	for sp in Spells.LIST:
		if int(sp[1]) < low or int(sp[1]) > top:
			continue
		if (schools.is_empty() or schools.has(_of(sp)[1])) and has_class(sp, classes):
			out.append(sp)
	return out


## "classes school" of a row of Spells.LIST.
static func _of(row: Array) -> PackedStringArray:
	return str(OF.get(str(row[0]).get_slice("|", str(row[0]).get_slice_count("|") - 1), " ")).split(" ")


static func school(row: Array) -> String:
	return str(SCHOOLS.get(_of(row)[1], ""))


static func has_class(row: Array, classes: String) -> bool:
	for c in classes:
		if _of(row)[0].contains(c):
			return true
	return false
