class_name Actions
extends RefCounted
## Combat actions: what a combatant can do on its turn (weapon attacks, spells,
## special abilities) and their resolution with real dice and every effect:
## hit against AC, critical hits, saving throws, half damage, damage defenses,
## conditions, spell slots, concentration (and the check when hurt), healing.
##
## An action is a Dictionary:
##   name, group ("Attacchi", "Incantesimi", "Speciali", "Personalizzata")
##   mode: "attack" (d20 + bonus vs AC), "save" (targets roll vs dc),
##         "auto" (always hits, e.g. Magic Missile, Divine Smite),
##         "heal", "effect" (only a condition or a note)
##   bonus, dc, save (ability id: FOR DES COS INT SAG CAR)
##   dmg ("2d6+3"), type (damage type), dmg2, type2 (second damage)
##   half (half damage on a successful save), cond ("Prono, Incapacitato")
##   times (attack rolls, darts or rays), targets (how many; 0 = area)
##   lvl (-1 not a spell, 0 cantrip, 1-9), upcast (dice per higher slot level)
##   up_times / up_targets (a higher slot adds a ray / a target)
##   conc (concentration), ranged, drain (heals half the damage dealt)
##   hit_save {save, dc, cond} (a hit also forces a save), note

const ABILITY_NAMES := {"FOR": "Forza", "DES": "Destrezza", "COS": "Costituzione",
	"INT": "Intelligenza", "SAG": "Saggezza", "CAR": "Carisma"}

## Spells of the Player's Handbook 2024 that matter in a fight (SRD 5.2).
## [names (Italian first, then aliases), level, mode, save, damage, type,
##  half, condition, targets (0 = area), concentration, upcast, flags, note]
## flags: scale (cantrip dice grow at 5/11/17), beams (cantrip rays grow),
##        times3 (three darts/rays), upt (+1 dart/ray per level), upn (+1
##        target per level), mod (adds the spell ability modifier), drain,
##        touch (melee spell attack), d2=<dice> <type> (second damage)
const SPELLS: Array = [
	["Dardo di fuoco|fire bolt", 0, "attack", "", "1d10", "Fuoco", false, "", 1, false, "", "scale", "Accende gli oggetti infiammabili non indossati"],
	["Raggio di gelo|ray of frost", 0, "attack", "", "1d8", "Freddo", false, "", 1, false, "", "scale", "Se colpisce, velocità -3 m fino al tuo prossimo turno"],
	["Stretta folgorante|shocking grasp", 0, "attack", "", "1d8", "Fulmine", false, "", 1, false, "", "scale touch", "Se colpisce, niente attacchi di opportunità fino al suo prossimo turno"],
	["Tocco gelido|chill touch", 0, "attack", "", "1d10", "Necrotico", false, "", 1, false, "", "scale touch", "Se colpisce, non recupera PF fino alla fine del tuo prossimo turno"],
	["Spruzzo velenoso|poison spray", 0, "attack", "", "1d12", "Veleno", false, "", 1, false, "", "scale", ""],
	["Produrre fiamma|produce flame", 0, "attack", "", "1d8", "Fuoco", false, "", 1, false, "", "scale", ""],
	["Frusta di spine|thorn whip", 0, "attack", "", "1d6", "Perforante", false, "", 1, false, "", "scale touch", "Se colpisce, lo tiri di 3 m verso di te"],
	["Deflagrazione occulta|scarica occulta|eldritch blast", 0, "attack", "", "1d10", "Forza", false, "", 1, false, "", "beams", "Un raggio in più al 5°, 11° e 17° livello"],
	["Fiamma sacra|sacred flame", 0, "save", "DES", "1d8", "Radioso", false, "", 1, false, "", "scale", "La copertura non aiuta"],
	["Fiotto acido|spruzzo acido|acid splash", 0, "save", "DES", "1d6", "Acido", false, "", 2, false, "", "scale", ""],
	["Beffa crudele|scherno crudele|vicious mockery", 0, "save", "SAG", "1d6", "Psichico", false, "", 1, false, "", "scale", "Se fallisce, svantaggio al suo prossimo tiro per colpire"],
	["Rintocco dei morti|toll the dead", 0, "save", "SAG", "1d8", "Necrotico", false, "", 1, false, "", "scale", "d12 invece di d8 se il bersaglio è già ferito"],
	["Parola del radioso|word of radiance", 0, "save", "COS", "1d6", "Radioso", false, "", 0, false, "", "scale", ""],
	["Dardo incantato|missile magico|magic missile", 1, "auto", "", "1d4+1", "Forza", false, "", 0, false, "", "times3 upt", "Colpisce sempre: i dardi vanno ai bersagli scelti, a turno"],
	["Mani brucianti|burning hands", 1, "save", "DES", "3d6", "Fuoco", true, "", 0, false, "1d6", "", "Cono di 4,5 m"],
	["Onda tonante|thunderwave", 1, "save", "COS", "2d8", "Tuono", true, "", 0, false, "1d8", "", "Cubo di 4,5 m; chi fallisce è spinto di 3 m"],
	["Cura ferite|cure wounds", 1, "heal", "", "2d8", "", false, "", 1, false, "2d8", "mod", "Contatto"],
	["Parola guaritrice|healing word", 1, "heal", "", "2d4", "", false, "", 1, false, "2d4", "mod", "Azione bonus, gittata 18 m"],
	["Dardo tracciante|guiding bolt", 1, "attack", "", "4d6", "Radioso", false, "", 1, false, "1d6", "", "Il prossimo attacco contro il bersaglio ha vantaggio"],
	["Intimorire infernale|rimprovero infernale|hellish rebuke", 1, "save", "DES", "2d10", "Fuoco", true, "", 1, false, "1d10", "", "Reazione quando subisci danni"],
	["Dardo stregato|witch bolt", 1, "attack", "", "2d12", "Fulmine", false, "", 1, true, "1d12", "", "Nei turni seguenti, con un'azione bonus: 1d12 fulmine automatico"],
	["Infliggi ferite|infliggere ferite|inflict wounds", 1, "save", "COS", "2d10", "Necrotico", true, "", 1, false, "1d10", "touch", ""],
	["Raggio di malattia|ray of sickness", 1, "attack", "", "2d8", "Veleno", false, "Avvelenato", 1, false, "1d8", "", "Avvelenato fino alla fine del tuo prossimo turno"],
	["Sonno|sleep", 1, "save", "SAG", "", "", false, "Incapacitato", 0, true, "", "", "Se fallisce di nuovo alla fine del suo turno cade Privo di sensi"],
	["Charme su persone|ammaliare persone|charm person", 1, "save", "SAG", "", "", false, "Affascinato", 1, false, "", "upn", "Vantaggio al TS se lo state combattendo"],
	["Comando|command", 1, "save", "SAG", "", "", false, "", 1, false, "", "upn", "Ordine: Avvicinati, Lascia cadere, Fuggi, A terra (Prono) o Fermo"],
	["Intralciare|entangle", 1, "save", "FOR", "", "", false, "Trattenuto", 0, true, "", "", "Quadrato di 6 m"],
	["Fuoco fatato|faerie fire", 1, "save", "DES", "", "", false, "", 0, true, "", "", "Chi fallisce brilla: gli attacchi contro di lui hanno vantaggio"],
	["Risata incontrollabile|risata orribile di tasha|tasha's hideous laughter", 1, "save", "SAG", "", "", false, "Prono, Incapacitato", 1, true, "", "", "Ripete il TS alla fine di ogni suo turno e quando subisce danni"],
	["Benedizione|bless", 1, "effect", "", "", "", false, "", 3, true, "", "upn", "+1d4 ai tiri per colpire e ai tiri salvezza"],
	["Anatema|bane", 1, "save", "CAR", "", "", false, "", 3, true, "", "upn", "Chi fallisce: -1d4 ai tiri per colpire e ai tiri salvezza"],
	["Scudo|shield", 1, "effect", "", "", "", false, "", 1, false, "", "", "Reazione: +5 CA fino al tuo prossimo turno"],
	["Armatura magica|mage armor", 1, "effect", "", "", "", false, "", 1, false, "", "", "CA 13 + Destrezza per 8 ore"],
	["Marchio del cacciatore|hunter's mark", 1, "effect", "", "", "", false, "", 1, true, "", "", "+1d6 forza ai tuoi colpi contro il bersaglio"],
	["Punizione divina|divine smite", 1, "auto", "", "2d8", "Radioso", false, "", 1, false, "1d8", "", "Dopo un colpo in mischia; +1d8 contro immondi e non morti"],
	["Punizione tonante|thunderous smite", 1, "auto", "", "2d6", "Tuono", false, "", 1, false, "1d6", "", "Dopo un colpo in mischia; TS For o spinto di 3 m e Prono"],
	["Raggio rovente|scorching ray", 2, "attack", "", "2d6", "Fuoco", false, "", 0, false, "", "times3 upt", "Tre raggi, anche su bersagli diversi"],
	["Frantumare|shatter", 2, "save", "COS", "3d8", "Tuono", true, "", 0, false, "1d8", "", "Sfera di 3 m"],
	["Blocca persone|immobilizzare persone|hold person", 2, "save", "SAG", "", "", false, "Paralizzato", 1, true, "", "upn", "Solo umanoidi; ripete il TS alla fine di ogni suo turno"],
	["Arma spirituale|spiritual weapon", 2, "attack", "", "1d8", "Forza", false, "", 1, true, "1d8", "mod touch", "Azione bonus per muoverla e attaccare di nuovo"],
	["Invisibilità|invisibility", 2, "effect", "", "", "", false, "Invisibile", 1, true, "", "upn", "Finisce se attacca, infligge danni o lancia un incantesimo"],
	["Raggio di luna|raggio lunare|moonbeam", 2, "save", "COS", "2d10", "Radioso", true, "", 0, true, "1d10", "", "Cilindro di 1,5 m"],
	["Sfera infuocata|flaming sphere", 2, "save", "DES", "2d6", "Fuoco", true, "", 1, true, "1d6", "", ""],
	["Ragnatela|web", 2, "save", "DES", "", "", false, "Trattenuto", 0, true, "", "", "Cubo di 6 m"],
	["Freccia acida|freccia acida di melf|acid arrow", 2, "attack", "", "4d4", "Acido", false, "", 1, false, "1d4", "", "Se colpisce, altri 2d4 acido alla fine del suo prossimo turno"],
	["Preghiera di guarigione|prayer of healing", 2, "heal", "", "2d8", "", false, "", 5, false, "1d8", "mod", "Richiede 10 minuti: fuori dal combattimento"],
	["Palla di fuoco|fireball", 3, "save", "DES", "8d6", "Fuoco", true, "", 0, false, "1d6", "", "Sfera di 6 m"],
	["Fulmine|lightning bolt", 3, "save", "DES", "8d6", "Fulmine", true, "", 0, false, "1d6", "", "Linea di 30 m"],
	["Guardiani spirituali|spiriti guardiani|spirit guardians", 3, "save", "SAG", "3d8", "Radioso", true, "", 0, true, "1d8", "", "Emanazione di 4,5 m; velocità dimezzata nell'area"],
	["Parola guaritrice di massa|mass healing word", 3, "heal", "", "2d4", "", false, "", 6, false, "1d4", "mod", "Azione bonus"],
	["Paura|fear", 3, "save", "SAG", "", "", false, "Spaventato", 0, true, "", "", "Cono di 9 m; chi fallisce lascia cadere ciò che tiene e fugge"],
	["Trama ipnotica|schema ipnotico|hypnotic pattern", 3, "save", "SAG", "", "", false, "Affascinato, Incapacitato", 0, true, "", "", "Cubo di 9 m"],
	["Lentezza|slow", 3, "save", "SAG", "", "", false, "", 6, true, "", "", "-2 CA e TS Des, velocità dimezzata, niente reazioni"],
	["Tocco del vampiro|tocco vampirico|vampiric touch", 3, "attack", "", "3d6", "Necrotico", false, "", 1, true, "1d6", "drain touch", "Recuperi PF pari a metà dei danni"],
	["Velocità|haste", 3, "effect", "", "", "", false, "", 1, true, "", "", "+2 CA, velocità doppia, vantaggio TS Des, un'azione in più"],
	["Controincantesimo|counterspell", 3, "effect", "", "", "", false, "", 1, false, "", "", "Reazione: il nemico fa un TS Cos o l'incantesimo fallisce"],
	["Tempesta di ghiaccio|ice storm", 4, "save", "DES", "2d10", "Contundente", true, "", 0, false, "1d10", "d2=4d6 Freddo", "Cilindro di 6 m; terreno difficile"],
	["Muro di fuoco|wall of fire", 4, "save", "DES", "5d8", "Fuoco", true, "", 0, true, "1d8", "", ""],
	["Esilio|banishment", 4, "save", "CAR", "", "", false, "Incapacitato", 1, true, "", "upn", "Bandito in un semipiano"],
	["Cono di freddo|cone of cold", 5, "save", "COS", "8d8", "Freddo", true, "", 0, false, "1d8", "", "Cono di 18 m"],
	["Colpo infuocato|colpo di fiamma|flame strike", 5, "save", "DES", "5d6", "Fuoco", true, "", 0, false, "1d6", "d2=5d6 Radioso", "Cilindro di 3 m"],
	["Cura ferite di massa|mass cure wounds", 5, "heal", "", "5d8", "", false, "", 6, false, "1d8", "mod", ""],
	["Blocca mostri|hold monster", 5, "save", "SAG", "", "", false, "Paralizzato", 1, true, "", "upn", "Ripete il TS alla fine di ogni suo turno"],
]

## Range in metres of the spells aimed at someone (1.5 = touch). Areas that
## start from the caster and spells on oneself are not here.
const SPELL_RANGE := {"Dardo di fuoco": 36, "Raggio di gelo": 18, "Spruzzo velenoso": 9, "Produrre fiamma": 18,
	"Frusta di spine": 9, "Deflagrazione occulta": 36, "Fiamma sacra": 18, "Fiotto acido": 18, "Beffa crudele": 18,
	"Rintocco dei morti": 18, "Dardo incantato": 36, "Cura ferite": 1.5, "Parola guaritrice": 18, "Dardo tracciante": 36,
	"Intimorire infernale": 18, "Dardo stregato": 18, "Raggio di malattia": 18, "Charme su persone": 9, "Comando": 18,
	"Risata incontrollabile": 9, "Benedizione": 9, "Anatema": 9, "Armatura magica": 1.5, "Marchio del cacciatore": 27,
	"Raggio rovente": 36, "Blocca persone": 18, "Arma spirituale": 18, "Invisibilità": 1.5, "Sfera infuocata": 18,
	"Freccia acida": 27, "Preghiera di guarigione": 9, "Parola guaritrice di massa": 18, "Lentezza": 36, "Velocità": 9,
	"Controincantesimo": 18, "Esilio": 9, "Cura ferite di massa": 18, "Blocca mostri": 27}

## Words of the damage types as they appear in stat blocks (plural too).
const TYPE_WORDS := [["acid", "Acido"], ["contundent", "Contundente"], ["forza", "Forza"], ["fredd", "Freddo"],
	["fulmin", "Fulmine"], ["fuoc", "Fuoco"], ["necrotic", "Necrotico"], ["perforant", "Perforante"],
	["psichic", "Psichico"], ["radios", "Radioso"], ["taglient", "Tagliente"], ["tuon", "Tuono"], ["velen", "Veleno"]]

## Damage type of a weapon from its name.
const WEAPON_TYPES := [
	["Tagliente", ["spad", "scimitarr", "ascia", "falc", "alabard", "squarci", "artigl", "lama", "frust", "sciabol"]],
	["Perforante", ["mors", "lancia", "pugnal", "arco", "balestr", "frecc", "dard", "giavellott", "stocc", "tridente", "picc", "corno", "pungigl", "zanne", "pistol", "moschett"]],
	["Contundente", ["presa", "pseudopod", "mazz", "randell", "martell", "schiant", "bastone", "pugno", "fionda", "clava", "maglio", "coda", "senz'armi", "calci"]]]

const RANGED_WORDS := ["arco", "balestr", "fionda", "pistol", "moschett", "giavellott", "dard", "lancio", "rete"]

## Conditions that a hit or a failed save can impose, by the word used in stat blocks.
const COND_WORDS := [["paralizzat", "Paralizzato"], ["trattenut", "Trattenuto"], ["pron", "Prono"], ["afferrat", "Afferrato"],
	["avvelenat", "Avvelenato"], ["spaventat", "Spaventato"], ["accecat", "Accecato"], ["stordit", "Stordito"],
	["affascinat", "Affascinato"], ["incapacitat", "Incapacitato"], ["assordat", "Assordato"], ["pietrificat", "Pietrificato"]]

static var _re_attack := RegEx.create_from_string("(?i)([a-zà-ù' ]+?)\\s*\\+(\\d+)\\s*(?:\\([^)]*\\))?\\s*,\\s*(\\d+d\\d+(?:\\s*[+-]\\s*\\d+)?)(?:\\s+(acid\\w*|contundent\\w*|forza|fredd\\w*|fulmin\\w*|fuoco|necrotic\\w*|perforant\\w*|psichic\\w*|radios\\w*|taglient\\w*|tuono|velen\\w*))?(?:\\s*\\+\\s*(\\d+d\\d+)\\s+([a-zà-ù]+))?")
static var _re_save := RegEx.create_from_string("TS (For|Des|Cos|Int|Sag|Car) CD (\\d+)(?!\\s*\\+)")
static var _re_dice := RegEx.create_from_string("(\\d+)d(\\d+)(?:\\s*([+-])\\s*(\\d+))?")
static var _re_reach := RegEx.create_from_string("(?i)(?:portata|reach) (\\d+(?:[.,]\\d+)?) ?(m|ft)")
static var _re_multi := RegEx.create_from_string("(?i)\\b(due|tre|quattro) attacchi")
static var _re_spell_dc := RegEx.create_from_string("(?i)incantesimi[^.]*?CD (\\d+)")
static var _re_terms := RegEx.create_from_string("([+-]?)(\\d+)(?:d(\\d+))?")
static var _re_cap := RegEx.create_from_string("([A-ZÀ-Ù][a-zà-ù' ]*)\\s*$")
static var _re_recharge := RegEx.create_from_string("\\(([^)]*ricarica[^)]*)\\)")


# ----------------------------------------------------------------- helpers
static func norm(s: String) -> String:
	var t := s.to_lower().strip_edges()
	for p in [["à", "a"], ["è", "e"], ["é", "e"], ["ì", "i"], ["ò", "o"], ["ù", "u"], ["’", "'"]]:
		t = t.replace(p[0], p[1])
	return t


static func type_of_word(w: String) -> String:
	var t := norm(w)
	if t == "":
		return ""
	for p in TYPE_WORDS:
		if t.begins_with(p[0]):
			return p[1]
	return ""


static func weapon_type(name: String) -> String:
	var known := Weapons.find(name)
	if not known.is_empty():
		return str(known[1])
	var t := norm(name)
	for g in WEAPON_TYPES:
		for w in g[1]:
			if t.contains(w):
				return g[0]
	return ""


static func is_ranged(name: String) -> bool:
	var t := norm(name)
	for w in RANGED_WORDS:
		if t.contains(w):
			return true
	return false


static func cond_of_word(text: String) -> String:
	var t := norm(text)
	for p in COND_WORDS:
		if t.contains(p[0]):
			return p[1]
	return ""


static func has_cond(e: Dictionary, cond: String) -> bool:
	for p in str(e.get("conditions", "")).split(","):
		if p.strip_edges().to_lower() == cond.to_lower():
			return true
	return false


## "2d6+3" -> {dice: [[2, 6]], mod: 3}. Several terms are allowed ("1d8+1d6+2").
static func parse_dice(s: String) -> Dictionary:
	var out := {"dice": [], "mod": 0}
	var txt := s.replace(" ", "").to_lower()
	for m in _re_terms.search_all(txt):
		var sign := -1 if m.get_string(1) == "-" else 1
		if m.get_string(3) != "":
			out.dice.append([mini(int(m.get_string(2)), 100), maxi(1, int(m.get_string(3)))])
		else:
			out.mod += sign * int(m.get_string(2))
	return out


## Adds `extra` dice (e.g. "1d6") `times` times to `base` ("8d6" + 2x"1d6" = "10d6").
static func add_dice(base: String, extra: String, times: int) -> String:
	if extra == "" or times <= 0:
		return base
	var b := parse_dice(base)
	var e := parse_dice(extra)
	for d in e.dice:
		var merged := false
		for bd in b.dice:
			if int(bd[1]) == int(d[1]):
				bd[0] = int(bd[0]) + int(d[0]) * times
				merged = true
		if not merged:
			b.dice.append([int(d[0]) * times, int(d[1])])
	b.mod += int(e.mod) * times
	return dice_text(b)


static func dice_text(p: Dictionary) -> String:
	var parts: Array = []
	for d in p.dice:
		parts.append("%dd%d" % [int(d[0]), int(d[1])])
	var s := "+".join(parts)
	if int(p.mod) != 0 or s == "":
		s += ("%+d" % int(p.mod)) if s != "" else str(int(p.mod))
	return s


## Rolls a formula; `crit` doubles the dice. Returns {total, dice: [{s, v}], mod}.
static func roll(rng: RandomNumberGenerator, formula: String, crit := false) -> Dictionary:
	var p := parse_dice(formula)
	var dice: Array = []
	var total := int(p.mod)
	for d in p.dice:
		var n := int(d[0]) * (2 if crit else 1)
		for i in n:
			var v := rng.randi_range(1, int(d[1]))
			dice.append({"s": int(d[1]), "v": v})
			total += v
	return {"total": maxi(0, total), "dice": dice, "mod": int(p.mod)}


# ----------------------------------------------------------- action lists
static func blank_action() -> Dictionary:
	return {"name": "Azione personalizzata", "group": "Personalizzata", "mode": "attack", "bonus": 4, "dc": 13,
		"save": "DES", "dmg": "1d6+2", "type": "", "dmg2": "", "type2": "", "half": true, "cond": "",
		"times": 1, "targets": 1, "lvl": -1, "upcast": "", "up_times": false, "up_targets": false,
		"conc": false, "ranged": false, "drain": false, "hit_save": {}, "note": "", "spell_idx": -1,
		"reach": 0.0, "range": [], "thrown": false, "props": "", "contest": false}


static func find_spell(name: String) -> Array:
	var n := norm(name)
	if n == "":
		return []
	for sp in SPELLS:
		for alias in str(sp[0]).split("|"):
			if norm(alias) == n:
				return sp
	if n.length() < 8:
		return []
	for sp in SPELLS:
		for alias in str(sp[0]).split("|"):
			var a := norm(alias)
			if a.length() >= 8 and (n.contains(a) or a.contains(n)):
				return sp
	return []


## Action of a spell, for a caster of `level` with spell attack bonus `atk`,
## save DC `dc` and spellcasting ability modifier `ab_mod`.
static func spell_action(sp: Array, shown_name: String, level: int, atk: int, dc: int, ab_mod: int) -> Dictionary:
	var a := blank_action()
	var flags := str(sp[11])
	a.name = shown_name
	a.group = "Incantesimi"
	a.lvl = int(sp[1])
	a.mode = str(sp[2])
	a.save = str(sp[3]) if str(sp[3]) != "" else "DES"
	a.dmg = str(sp[4])
	a.type = str(sp[5])
	a.half = bool(sp[6])
	a.cond = str(sp[7])
	a.targets = int(sp[8])
	a.conc = bool(sp[9])
	a.upcast = str(sp[10])
	a.note = str(sp[12])
	a.bonus = atk
	a.dc = dc
	a.ranged = not flags.contains("touch")
	var far := float(SPELL_RANGE.get(str(sp[0]).get_slice("|", 0), 0.0))
	if far > 0.0:
		a.range = [far, far]
	a.drain = flags.contains("drain")
	a.up_times = flags.contains("upt")
	a.up_targets = flags.contains("upn")
	if flags.contains("times3"):
		a.times = 3
	var tier := 1 + int(level >= 5) + int(level >= 11) + int(level >= 17)
	if flags.contains("scale") and str(a.dmg) != "":
		var p := parse_dice(a.dmg)
		for d in p.dice:
			d[0] = int(d[0]) * tier
		a.dmg = dice_text(p)
	if flags.contains("beams"):
		a.times = tier
		a.targets = 0
	if flags.contains("mod") and ab_mod != 0:
		a.dmg = str(a.dmg) + ("%+d" % ab_mod)
	var d2 := flags.find("d2=")
	if d2 >= 0:
		var rest := flags.substr(d2 + 3).split(" ")
		a.dmg2 = rest[0]
		a.type2 = rest[1] if rest.size() > 1 else ""
	return a


## Everything a combatant can do: weapon attacks and spells of a character,
## attacks and special abilities read from a monster's notes. A blank custom
## action is always last.
static func list_for(st, id: String) -> Array:
	var e: Dictionary = st.find_entity(id)
	var out: Array = []
	if e.is_empty():
		return [blank_action()]
	if st.is_pc(id):
		for at in e.get("attacks", []):
			var a := blank_action()
			a.name = str(at.name)
			a.group = "Attacchi"
			a.bonus = int(at.bonus)
			a.dmg = str(at.damage)
			a.type = weapon_type(a.name)
			a.ranged = is_ranged(a.name)
			Weapons.fill(a)
			out.append(a)
		var nums: Array = Rules.spell_numbers(e)
		var atk := int(nums[1]) if nums.size() > 0 else int(e.get("prof", 2))
		var dc := int(nums[0]) if nums.size() > 0 else 8 + int(e.get("prof", 2))
		var ab_mod := atk - int(e.get("prof", 2))
		var spells: Array = e.get("spells", [])
		for i in spells.size():
			var s: Dictionary = spells[i]
			var sp := find_spell(str(s.name))
			var a: Dictionary
			if sp.is_empty():
				a = blank_action()
				a.name = str(s.name)
				a.group = "Incantesimi"
				a.mode = "effect"
				a.lvl = int(s.lvl)
				a.ranged = true
				a.note = "Incantesimo non in archivio: gli effetti vanno applicati a mano (lo slot viene speso)"
			else:
				a = spell_action(sp, str(s.name), int(e.get("level", 1)), atk, dc, ab_mod)
				a.lvl = maxi(int(s.lvl), int(sp[1])) if int(sp[1]) > 0 else 0
			a.spell_idx = i
			out.append(a)
		out.append_array(bare_hands(e))
	else:
		out.append_array(parse_monster(str(e.get("notes", ""))))
	out.append(blank_action())
	return out


## What anybody can do without a weapon (PHB 2024, unarmed strike): hit, grab
## or knock down. Each takes the place of one attack.
static func bare_hands(e: Dictionary) -> Array:
	var str_mod := Rules.mod(e.get("ab", {}).get("FOR", 10))
	var prof := int(e.get("prof", 2))
	var out: Array = []
	var has := false
	for at in e.get("attacks", []):
		var n := norm(str(at.name))
		has = has or n.contains("senz'arm") or n.contains("pugn") and not n.contains("pugnal") or n.contains("unarmed")
	if not has:
		var a := blank_action()
		a.name = "Colpo senz'armi"
		a.group = "Attacchi"
		a.bonus = str_mod + prof
		a.dmg = str(maxi(1, 1 + str_mod))
		a.type = "Contundente"
		out.append(a)
	for m in [["Afferrare", "Afferrato", "Fino a una taglia più grande di te, con una mano libera"], ["Spingere a terra", "Prono", "Fino a una taglia più grande di te"]]:
		var a := blank_action()
		a.name = m[0]
		a.group = "Attacchi"
		a.mode = "save"
		a.save = "FOR"
		a.contest = true  # the target uses the better of Strength and Dexterity
		a.dc = 8 + str_mod + prof
		a.dmg = ""
		a.half = false
		a.cond = m[1]
		a.note = m[2]
		out.append(a)
	return out


## Attacks and abilities written in a monster's notes, in the style of the
## ready-made stat blocks: "Scimitarra +4, 1d6+2; arco corto +4, 1d6+2",
## "Soffio di fuoco (ricarica 5-6): cono 4,5 m, 7d6, TS Des CD 13",
## "Artigli +4, 1d4+2: TS Cos CD 10 o paralizzato".
static func parse_monster(notes: String) -> Array:
	var out: Array = []
	var multi := 1
	var mm := _re_multi.search(notes)
	if mm:
		multi = int({"due": 2, "tre": 3, "quattro": 4}[mm.get_string(1).to_lower()])
	for seg in notes.replace("\n", ". ").split(";"):
		for sent in seg.split(". "):
			var am := _re_attack.search(sent)
			if am:
				var a := blank_action()
				var nm := am.get_string(1).strip_edges()
				var times := multi
				# "Due morsi +4, ..." = two attacks of that kind
				var cnt := RegEx.create_from_string("(?i)^(due|tre|quattro) ").search(nm)
				if cnt:
					times = int({"due": 2, "tre": 3, "quattro": 4}[cnt.get_string(1).to_lower()])
				a.name = (nm.left(1).to_upper() + nm.substr(1)) if nm != "" else "Attacco"
				a.group = "Attacchi"
				a.bonus = int(am.get_string(2))
				a.dmg = am.get_string(3).replace(" ", "")
				a.type = type_of_word(am.get_string(4))
				if a.type == "":
					a.type = weapon_type(nm)
				if am.get_string(5) != "":
					a.dmg2 = am.get_string(5)
					a.type2 = type_of_word(am.get_string(6))
				Weapons.fill(a)
				a.thrown = false  # the master picks throw or thrust by the name
				a.ranged = is_ranged(nm) and not norm(nm).contains(" o ")
				if not a.ranged:
					a.range = []
				var rm := _re_reach.search(sent)
				if rm:
					a.reach = float(rm.get_string(1).replace(",", ".")) * (0.3 if rm.get_string(2).begins_with("f") else 1.0)
				a.times = times
				var tail := sent.substr(am.get_end())
				var sm := _re_save.search(tail)
				if sm:
					var c := cond_of_word(tail.substr(sm.get_end()))
					a.hit_save = {"save": sm.get_string(1).to_upper(), "dc": int(sm.get_string(2)), "cond": c}
				else:
					var c2 := cond_of_word(tail)
					if c2 in ["Prono", "Afferrato", "Trattenuto", "Avvelenato"]:
						a.cond = c2
						a.note = tail.strip_edges().trim_prefix(",").strip_edges().left(120)
				out.append(a)
				continue
			var sm2 := _re_save.search(sent)
			if sm2 and not sent.contains("0 PF"):
				var a := blank_action()
				var cut := sent.find("(")
				if cut < 0:
					cut = sent.find(":")
				var head := sent.left(cut) if cut >= 0 else sent
				var words := _re_cap.search(head.strip_edges())
				a.name = words.get_string(1).strip_edges() if words else head.strip_edges().left(30)
				if a.name == "":
					a.name = "Capacità speciale"
				a.group = "Speciali"
				a.mode = "save"
				a.save = sm2.get_string(1).to_upper()
				a.dc = int(sm2.get_string(2))
				var dm := _re_dice.search(sent)
				a.dmg = dm.get_string(0).replace(" ", "") if dm else ""
				a.type = ""
				for w in sent.replace(",", " ").replace(")", " ").replace(":", " ").split(" "):
					var t := type_of_word(w)
					if t != "" and t != "Forza":
						a.type = t
						break
				a.half = a.dmg != ""
				a.cond = cond_of_word(sent.substr(sm2.get_end()))
				var low := norm(sent)
				a.targets = 0 if (low.contains("cono") or low.contains("linea") or low.contains("sfera") or low.contains("cubo")) else 1
				var rec := _re_recharge.search(sent)
				a.note = (rec.get_string(1).left(1).to_upper() + rec.get_string(1).substr(1)) if rec else ""
				out.append(a)
	# monsters that cast spells: "Incantesimi CD 14: palla di fuoco e invisibilità"
	var sdc := _re_spell_dc.search(notes)
	if sdc:
		var dc := int(sdc.get_string(1))
		var low := norm(notes)
		for sp in SPELLS:
			for alias in str(sp[0]).split("|"):
				var al := norm(alias)
				if al.length() >= 5 and low.contains(al):
					var a := spell_action(sp, str(sp[0]).get_slice("|", 0), 5, dc - 8, dc, 0)
					a.lvl = -1  # no slots: uses per day are tracked by the master
					out.append(a)
					break
	return out


# -------------------------------------------------------------- resolution
## Advantage from conditions (PHB 2024). Returns [state, reasons]:
## A melee attack with reach (portata 3 m, "reach 10 ft."): it may hit from
## farther than 1.5 m, so it is not an automatic critical on a paralysed or
## unconscious target.
static func is_reach(a: Dictionary) -> bool:
	if float(a.get("reach", 0.0)) > 0.0:
		return float(a.reach) > 1.5
	var t := (str(a.get("name", "")) + " " + str(a.get("note", ""))).to_lower()
	return t.contains("portata 3") or t.contains("portata 4") or t.contains("reach 10") or t.contains("reach 15") \
		or t.contains("lancia lunga") or t.contains("alabarda") or t.contains("falcione") or t.contains("frusta") or t.contains("picca")


## Reach in metres of a melee attack.
static func reach_m(a: Dictionary) -> float:
	var r := float(a.get("reach", 0.0))
	return r if r > 0.0 else (3.0 if is_reach(a) else 1.5)


## Normal and long range in metres written in an attack ("gittata 24/96 m",
## "range 80/320 ft."), or [] when none is written.
static func range_of(a: Dictionary) -> Array:
	var t := (str(a.get("name", "")) + " " + str(a.get("note", ""))).to_lower()
	var re := RegEx.create_from_string("(\\d+(?:[.,]\\d+)?)\\s*/\\s*(\\d+(?:[.,]\\d+)?)\\s*(m\\b|metri|ft|feet|piedi)")
	var m := re.search(t)
	if m == null:
		return a.get("range", [])
	var f := 0.3 if m.get_string(3) in ["ft", "feet", "piedi"] else 1.0
	return [float(m.get_string(1).replace(",", ".")) * f, float(m.get_string(2).replace(",", ".")) * f]


## Checks reach, range and walls on the map in play (only when both pieces are
## on it). Returns [error, extra disadvantage reasons, cover bonus, shot].
## Players get an error when the target can't be reached; monsters don't (the
## master moves them). shot: a thrown weapon used beyond its reach is ranged.
static func map_check(st, actor_id: String, a: Dictionary, tid: String) -> Array:
	var ranged := bool(a.get("ranged", false))
	var d: float = st.map_dist_m(actor_id, tid)
	if d < 0:
		return ["", [], 0, ranged]
	var t: Dictionary = st.find_entity(tid)
	var pc: bool = st.is_pc(actor_id)
	var dm := GameState._m(d)
	var me: Vector2i = st.map_pos(actor_id)
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var cov := MapSight.cover(mp, me, st.map_pos(tid))
	if cov == MapSight.TOTAL:
		if pc:
			return ["%s è dietro un muro: copertura totale. Spostati per vederlo." % t.name, [], 0, ranged]
		cov = 5
	var r := range_of(a)
	if not ranged:
		var reach := reach_m(a)
		if bool(a.get("thrown", false)) and d > reach + 0.01:
			ranged = true
		else:
			if r.size() == 2 and not bool(a.get("thrown", false)):
				reach = float(r[1])  # a melee spell attack made from afar
			if d > reach + 0.01:
				return ["%s è a %s m: fuori portata (%s m). Avvicinati prima." % [t.name, dm, GameState._m(reach)] if pc else "", [], cov, false]
			return ["", [], cov, false]
	var dis: Array = []
	if r.size() == 2:
		if d > float(r[1]) + 0.01:
			return ["%s è a %s m: oltre la gittata massima (%s m)." % [t.name, dm, GameState._m(r[1])] if pc else "", [], cov, true]
		if d > float(r[0]) + 0.01:
			dis.append("oltre la gittata normale (%s m)" % GameState._m(r[0]))
	# PHB: a ranged attack with an enemy within 1.5 m that can act
	for tok in mp.get("tokens", []):
		var o: Dictionary = st.find_entity(str(tok.ref))
		if o.is_empty() or str(tok.ref) == actor_id or st.is_pc(str(tok.ref)) == pc or int(o.get("hp", 0)) <= 0:
			continue
		if maxi(absi(int(tok.x) - me.x), absi(int(tok.y) - me.y)) <= 1:
			var free := true
			for c in GameState.INCAPACITATING:
				if has_cond(o, c):
					free = false
			if free:
				dis.append("nemico a 1,5 m (%s)" % o.name)
				break
	return ["", dis, cov, true]


## Areas that start from whoever makes them; the others start where the shape
## was drawn on the map.
static func from_self(a: Dictionary) -> bool:
	var t := norm(str(a.get("name", "")) + " " + str(a.get("note", "")))
	for w in ["cono", "linea di", "emanazione", "onda tonante", "parola del radioso", "soffio"]:
		if t.contains(w):
			return true
	return false


## Walls against an area. `shape` is the area its author drew on the map, if
## any. Returns {tid: cover bonus, or MapSight.TOTAL when a wall stops it}.
static func area_cover(st, actor_id: String, a: Dictionary, targets: Array, shape := {}) -> Dictionary:
	var out := {}
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	var me: Vector2i = st.map_pos(actor_id)
	if mp.is_empty():
		return out
	var from := Vector2(-1, -1)
	if from_self(a):
		if me.x >= 0:
			from = Vector2(me) + Vector2(0.5, 0.5)
	elif not shape.is_empty() and str(shape.k) != "line":
		# an old drawing somewhere else says nothing about this spell
		var cells: Array = MapMeasure.area(str(shape.k), MapMeasure.from(shape), MapMeasure.to(shape)).cells
		if targets.all(func(t): return st.map_pos(t).x < 0 or cells.has(st.map_pos(t))):
			from = MapMeasure.from(shape)
	if from.x < 0:
		return out
	for tid in targets:
		var p: Vector2i = st.map_pos(tid)
		if p.x < 0:
			continue
		if not MapSight.lit(mp, from, p):
			out[tid] = MapSight.TOTAL
		else:
			var c := MapSight.cover(mp, Vector2i(from.floor()), p)
			out[tid] = 0 if c == MapSight.TOTAL else c
	return out


## state 1 = advantage, -1 = disadvantage, 0 = normal.
static func auto_adv(attacker: Dictionary, target: Dictionary, ranged: bool, extra_dis := []) -> Array:
	var adv := false
	var dis := not extra_dis.is_empty()
	var why: Array = extra_dis.duplicate()
	for c in ["Accecato", "Avvelenato", "Prono", "Spaventato", "Trattenuto"]:
		if has_cond(attacker, c):
			dis = true
			why.append("attaccante %s" % c.to_lower())
	if has_cond(attacker, "Afferrato"):
		dis = true  # PHB 2024: against anyone but the grappler
		why.append("attaccante afferrato (vale contro chi non lo afferra)")
	if has_cond(attacker, "Invisibile"):
		adv = true
		why.append("attaccante invisibile")
	for c in ["Accecato", "Paralizzato", "Pietrificato", "Privo di sensi", "Stordito", "Trattenuto"]:
		if has_cond(target, c):
			adv = true
			why.append("bersaglio %s" % c.to_lower())
	if has_cond(target, "Prono"):
		if ranged:
			dis = true
			why.append("bersaglio prono, a distanza")
		else:
			adv = true
			why.append("bersaglio prono")
	if has_cond(target, "Invisibile"):
		dis = true
		why.append("bersaglio invisibile")
	var s := 0
	if adv and not dis:
		s = 1
	elif dis and not adv:
		s = -1
	return [s, why]


## PHB 2024: a heavy weapon asks for Strength 13, or Dexterity 13 to shoot.
static func too_heavy(e: Dictionary, a: Dictionary, ranged: bool) -> bool:
	var ab: Dictionary = e.get("ab", {})
	return str(a.get("props", "")).contains("heavy") and not ab.is_empty() and int(ab.get("DES" if ranged else "FOR", 13)) < 13


## "gittata 24/96 m", "portata 3 m", "portata 1,5 m, lancio 6/18 m" for the phone.
static func range_text(a: Dictionary) -> String:
	var r := range_of(a)
	var far := ""
	if r.size() == 2:
		if float(r[1]) <= 1.5:
			return "contatto"
		far = GameState._m(r[0]) + ("" if r[0] == r[1] else "/" + GameState._m(r[1])) + " m"
	if bool(a.get("thrown", false)):
		return "portata %s m, lancio %s" % [GameState._m(reach_m(a)), far]
	if far != "":
		return "gittata " + far
	return "portata %s m" % GameState._m(reach_m(a)) if str(a.group) == "Attacchi" and not bool(a.ranged) else ""


## Saving throw bonus. Monsters have no ability scores in this app: Dexterity
## uses the initiative modifier, the rest +0.
static func save_bonus(st, id: String, ab: String) -> int:
	var e: Dictionary = st.find_entity(id)
	if st.is_pc(id):
		return Rules.save_mod(e, ab)
	return (int(e.get("init_mod", 0)) if ab == "DES" else 0) - 2 * Rules.exhaustion(e)


static func _auto_fail(e: Dictionary, ab: String) -> bool:
	if ab != "FOR" and ab != "DES":
		return false
	for c in ["Paralizzato", "Pietrificato", "Privo di sensi", "Stordito"]:
		if has_cond(e, c):
			return true
	return false


## Returns [kept d20, dice for the log].
static func _d20(rng: RandomNumberGenerator, adv: int) -> Array:
	var a := rng.randi_range(1, 20)
	if adv == 0:
		return [a, [{"s": 20, "v": a}]]
	var b := rng.randi_range(1, 20)
	var keep := maxi(a, b) if adv > 0 else mini(a, b)
	var drop_a := a != keep
	return [keep, [{"s": 20, "v": a, "drop": drop_a}, {"s": 20, "v": b, "drop": not drop_a}]]


static func _adv_name(adv: int) -> String:
	return "adv" if adv > 0 else ("dis" if adv < 0 else "none")


static func _who_type(st, id: String) -> String:
	return "pc" if st.is_pc(id) else "monster"


## Performs the action. opts: {adv: "auto"|"adv"|"none"|"dis", slot: int}.
## Returns {ok, error, lines: [String]}. Everything is applied to the state
## and written to the roll log, so phones and the shared screen see it.
static func resolve(st, actor_id: String, a: Dictionary, targets: Array, opts := {}) -> Dictionary:
	var actor: Dictionary = st.find_entity(actor_id)
	if actor.is_empty():
		return {"ok": false, "error": "Chi agisce non esiste più", "lines": []}
	var tg: Array = []
	for t in targets:
		if not st.find_entity(str(t)).is_empty():
			tg.append(str(t))
	if tg.is_empty():
		return {"ok": false, "error": "Scegli almeno un bersaglio", "lines": []}
	var mode := str(a.get("mode", "attack"))
	var lines: Array = []
	var aname := str(actor.name)
	var title := str(a.name)
	var dmg := str(a.get("dmg", ""))
	var dmg2 := str(a.get("dmg2", ""))
	var times := maxi(1, int(a.get("times", 1)))
	var lvl := int(a.get("lvl", -1))
	# reach, range and walls first: a refused action costs no slot
	var checks := {}
	var area := mode == "save" and int(a.get("targets", 1)) == 0
	if area:
		var stopped: Array = []
		var cv := area_cover(st, actor_id, a, tg, opts.get("shape", {}))
		for tid in cv:
			if int(cv[tid]) == MapSight.TOTAL:
				stopped.append(tid)
			else:
				checks[tid] = ["", [], cv[tid], true]
		if not stopped.is_empty():
			var names := ", ".join(stopped.map(func(x): return str(st.find_entity(x).name)))
			if st.is_pc(actor_id) or stopped.size() == tg.size():
				return {"ok": false, "error": "%s: dietro un muro, l'area non arriva" % names, "lines": []}
			tg = tg.filter(func(x): return not stopped.has(x))
			lines.append("Il muro ripara %s" % names)
	elif mode == "attack" or lvl >= 0 or bool(a.get("contest", false)):
		for tid in tg:
			var mc := map_check(st, actor_id, a, tid)
			if str(mc[0]) != "":
				return {"ok": false, "error": str(mc[0]), "lines": []}
			checks[tid] = mc
	if norm(str(a.get("note", ""))).contains("copertura non aiuta"):
		for tid in checks:
			checks[tid][2] = 0
	# spell slot
	if lvl >= 1 and st.is_pc(actor_id):
		var slot := clampi(int(opts.get("slot", lvl)), lvl, 9)
		Rules.sync_slots(actor)
		if int(actor.slots_used[slot - 1]) >= int(actor.slots_max[slot - 1]):
			return {"ok": false, "error": "%s non ha slot di %d° livello liberi" % [aname, slot], "lines": []}
		st.use_slot(actor_id, slot, 1)
		var extra := slot - lvl
		dmg = add_dice(dmg, str(a.get("upcast", "")), extra)
		if bool(a.get("up_times", false)):
			times += extra
		lines.append("%s lancia %s con uno slot di %d° livello" % [aname, title, slot])
	elif lvl == 0:
		lines.append("%s lancia %s (trucchetto)" % [aname, title])
	else:
		lines.append("%s usa %s" % [aname, title])
	if bool(a.get("conc", false)):
		var old := str(actor.get("concentration", ""))
		if old != "":
			lines.append("%s smette di concentrarsi su %s" % [aname, old])
		actor["concentration"] = title
	var forced: int = int({"adv": 1, "dis": -1, "none": 0}.get(str(opts.get("adv", "auto")), 99))
	match mode:
		"attack":
			for i in times:
				var tid: String = tg[i % tg.size()]
				var chk: Array = checks[tid]
				var ranged := bool(chk[3])
				var why_dis: Array = chk[1].duplicate()
				if too_heavy(actor, a, ranged):
					why_dis.append("arma pesante")
				var t: Dictionary = st.find_entity(tid)
				var aa := auto_adv(actor, t, ranged, why_dis)
				var adv: int = int(aa[0]) if forced == 99 else forced
				var r := _d20(st.rng, adv)
				var nat: int = r[0]
				var bonus: int = int(a.bonus) - 2 * Rules.exhaustion(actor)
				var total: int = nat + bonus
				var cov := int(chk[2])
				var ac := int(t.get("ac", 10)) + cov
				var hit := nat == 20 or (nat != 1 and total >= ac)
				var crit := nat == 20
				if hit and not ranged and not is_reach(a) and (has_cond(t, "Paralizzato") or has_cond(t, "Privo di sensi")):
					crit = true  # hit from within 1.5 m
				var res_txt := "CRITICO" if crit else ("colpito" if hit else "mancato")
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id),
					"kind": "Attacco", "dice": r[1], "mod": bonus, "adv": _adv_name(adv),
					"reason": "%s contro %s: %s" % [title, t.name, res_txt], "formula": "1d20%+d" % bonus,
					"res": "crit" if crit else ("hit" if hit else "miss"), "target": str(t.name)}, false)
				var line := "%s%s contro %s: %d (%d%+d) vs CA %d, %s" % [title, (" #%d" % (i + 1)) if times > 1 else "", t.name, total, nat, bonus, ac, res_txt]
				if cov > 0:
					line += " (%s +%d)" % [MapSight.NAMES[cov], cov]
				if nat == 1:
					line += " (1 naturale)"
				if adv != 0:
					line += " - %s" % ("vantaggio" if adv > 0 else "svantaggio")
					if forced == 99 and not aa[1].is_empty():
						line += " (%s)" % ", ".join(aa[1])
				lines.append(line)
				if not hit:
					continue
				var dealt := _deal(st, actor_id, tid, dmg, str(a.get("type", "")), crit, lines, title)
				if dmg2 != "":
					dealt += _deal(st, actor_id, tid, dmg2, str(a.get("type2", "")), crit, lines, title)
				if bool(a.get("drain", false)) and dealt > 0:
					st.change_hp(actor_id, int(dealt / 2))
					lines.append("   %s recupera %d PF" % [aname, int(dealt / 2)])
				if str(a.get("cond", "")) != "":
					_apply_conds(st, tid, str(a.cond), lines)
				var hs: Dictionary = a.get("hit_save", {})
				if not hs.is_empty():
					_save(st, tid, str(hs.save), int(hs.dc), "", false, str(hs.get("cond", "")), title, lines, 0)
		"save":
			var shared: Dictionary = roll(st.rng, dmg) if dmg != "" else {}
			var shared2: Dictionary = roll(st.rng, dmg2) if dmg2 != "" else {}
			if dmg != "":
				var all_dice: Array = shared.dice.duplicate()
				if dmg2 != "":
					all_dice.append_array(shared2.dice)
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Danni",
					"dice": all_dice, "mod": int(shared.mod) + int(shared2.get("mod", 0)), "reason": title,
					"formula": dmg + ((" + " + dmg2) if dmg2 != "" else "")}, false)
				var dl := "Danni tirati: %d (%s%s)" % [int(shared.total), dmg, (" " + str(a.type).to_lower()) if str(a.get("type", "")) != "" else ""]
				if dmg2 != "":
					dl += " + %d (%s %s)" % [int(shared2.total), dmg2, str(a.get("type2", "")).to_lower()]
				if bool(a.get("half", false)):
					dl += ", metà a chi supera il TS"
				lines.append(dl)
			for tid in tg:
				var ab := str(a.save)
				if bool(a.get("contest", false)) and save_bonus(st, tid, "DES") > save_bonus(st, tid, "FOR"):
					ab = "DES"
				_save(st, tid, ab, int(a.dc), str(a.get("type", "")), bool(a.get("half", false)), str(a.get("cond", "")),
					title, lines, int(shared.get("total", 0)), str(a.get("type2", "")), int(shared2.get("total", 0)),
					int(checks[tid][2]) if ab == "DES" and checks.has(tid) else 0)
		"auto":
			for i in times:
				var tid: String = tg[i % tg.size()]
				_deal(st, actor_id, tid, dmg, str(a.get("type", "")), false, lines, title + ((" #%d" % (i + 1)) if times > 1 else ""))
				if dmg2 != "":
					_deal(st, actor_id, tid, dmg2, str(a.get("type2", "")), false, lines, title)
				if str(a.get("cond", "")) != "":
					_apply_conds(st, tid, str(a.cond), lines)
		"heal":
			for tid in tg:
				var t: Dictionary = st.find_entity(tid)
				var r := roll(st.rng, dmg)
				var before := int(t.hp)
				st.change_hp(tid, int(r.total))
				st.add_roll({"who": aname, "who_id": actor_id, "who_type": _who_type(st, actor_id), "kind": "Libero",
					"dice": r.dice, "mod": int(r.mod), "reason": "%s su %s" % [title, t.name], "formula": dmg}, false)
				lines.append("%s recupera %d PF (%s): %d → %d" % [t.name, int(r.total), dmg, before, int(t.hp)])
		_:
			for tid in tg:
				if str(a.get("cond", "")) != "":
					_apply_conds(st, tid, str(a.cond), lines)
				else:
					lines.append("   Bersaglio: %s" % st.find_entity(tid).name)
	if str(a.get("note", "")) != "":
		lines.append("Nota: " + str(a.note))
	st.touch()
	return {"ok": true, "error": "", "lines": lines}


## One saving throw of a target. `rolled` = damage already rolled (shared by
## all targets of an area); half of it on a success when `half`.
static func _save(st, tid: String, ab: String, dc: int, dtype: String, half: bool, cond: String, title: String,
		lines: Array, rolled: int, dtype2 := "", rolled2 := 0, cov := 0) -> void:
	var t: Dictionary = st.find_entity(tid)
	if t.is_empty():
		return
	var ok := false
	var txt := ""
	if _auto_fail(t, ab):
		txt = "fallito in automatico (condizione)"
	else:
		var adv := -1 if (ab == "DES" and has_cond(t, "Trattenuto")) else 0
		var r := _d20(st.rng, adv)
		var bonus := save_bonus(st, tid, ab) + cov
		var total: int = int(r[0]) + bonus
		ok = total >= dc
		st.add_roll({"who": t.name, "who_id": tid, "who_type": _who_type(st, tid), "kind": "Tiro salvezza",
			"dice": r[1], "mod": bonus, "dc": dc, "adv": _adv_name(adv), "reason": "%s contro %s" % [ABILITY_NAMES.get(ab, ab), title],
			"formula": "1d20%+d" % bonus}, false)
		txt = "%d (%d%+d) vs CD %d, %s" % [total, int(r[0]), bonus, dc, "riuscito" if ok else "fallito"]
		if cov > 0:
			txt += " (%s +%d)" % [MapSight.NAMES[cov], cov]
	lines.append("%s - TS %s: %s" % [t.name, ABILITY_NAMES.get(ab, ab), txt])
	var amount := rolled
	var amount2 := rolled2
	if ok:
		amount = int(amount / 2) if half else 0
		amount2 = int(amount2 / 2) if half else 0
	if amount > 0:
		_apply_damage(st, tid, amount, dtype, lines)
	if amount2 > 0:
		_apply_damage(st, tid, amount2, dtype2, lines)
	if not ok and cond != "":
		_apply_conds(st, tid, cond, lines)


## Rolls and applies damage to one target. Returns the damage really dealt.
static func _deal(st, actor_id: String, tid: String, formula: String, dtype: String, crit: bool, lines: Array, title: String) -> int:
	if formula == "":
		return 0
	var t: Dictionary = st.find_entity(tid)
	var r := roll(st.rng, formula, crit)
	st.add_roll({"who": st.find_entity(actor_id).get("name", "?"), "who_id": actor_id, "who_type": _who_type(st, actor_id),
		"kind": "Danni", "dice": r.dice, "mod": int(r.mod), "reason": "%s su %s%s" % [title, t.name, " (critico)" if crit else ""],
		"formula": formula, "target": str(t.name)}, false)
	return _apply_damage(st, tid, int(r.total), dtype, lines, formula + (", dadi raddoppiati" if crit else ""), crit)


static func _apply_damage(st, tid: String, amount: int, dtype: String, lines: Array, formula := "", crit := false) -> int:
	var t: Dictionary = st.find_entity(tid)
	var before := int(t.hp)
	var r: Array = st.damage(tid, amount, dtype, crit)
	var dealt := int(r[0])
	var txt := "   %s subisce %d danni%s" % [t.name, dealt, (" " + dtype.to_lower()) if dtype != "" else ""]
	if formula != "":
		txt += " (%s = %d)" % [formula, amount]
	if str(r[1]) != "":
		txt += ", %s" % r[1]
	txt += ": PF %d → %d" % [before, int(t.hp)]
	if int(t.hp) <= 0 and before > 0:
		txt += "  A TERRA!" if st.is_pc(tid) else "  SCONFITTO!"
	lines.append(txt)
	if st.is_pc(tid) and before <= 0 and dealt > 0:
		lines.append("   %s era già a terra: %s" % [t.name, "muore" if st.is_dead(t)
			else "%s al tiro contro la morte, ora %d su 3" % ["due fallimenti" if crit else "un fallimento", int(t.death_ko)]])
	if dealt > 0:
		_concentration_check(st, tid, dealt, lines)
	return dealt


## Damage breaks concentration unless a Constitution save succeeds
## (DC 10 or half the damage, max 30); at 0 PF it ends anyway.
static func _concentration_check(st, tid: String, dealt: int, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	var spell := str(t.get("concentration", ""))
	if spell == "":
		return
	if int(t.hp) <= 0:
		t.concentration = ""
		lines.append("   %s perde la concentrazione su %s (0 PF)" % [t.name, spell])
		return
	var dc := mini(30, maxi(10, int(dealt / 2)))
	var r := _d20(st.rng, 0)
	var bonus := save_bonus(st, tid, "COS")
	var total: int = int(r[0]) + bonus
	st.add_roll({"who": t.name, "who_id": tid, "who_type": _who_type(st, tid), "kind": "Tiro salvezza",
		"dice": r[1], "mod": bonus, "dc": dc, "reason": "Concentrazione su %s" % spell, "formula": "1d20%+d" % bonus}, false)
	if total >= dc:
		lines.append("   %s mantiene la concentrazione su %s (TS Cos %d vs CD %d)" % [t.name, spell, total, dc])
	else:
		t.concentration = ""
		lines.append("   %s perde la concentrazione su %s (TS Cos %d vs CD %d)" % [t.name, spell, total, dc])


static func _apply_conds(st, tid: String, conds: String, lines: Array) -> void:
	var t: Dictionary = st.find_entity(tid)
	for c in conds.split(","):
		var cc := c.strip_edges()
		if cc == "" or has_cond(t, cc):
			continue
		var conc := str(t.get("concentration", ""))
		st.toggle_condition(tid, cc)
		lines.append("   %s ora è %s" % [t.name, cc.to_lower()])
		if conc != "" and str(t.get("concentration", "")) == "":
			lines.append("   %s perde la concentrazione su %s (%s)" % [t.name, conc, cc.to_lower()])


# ------------------------------------------------------------ phone players
## The turn panel of a player's phone: only on their own turn, while
## standing. Actions are the character's attacks and prepared spells (the
## custom action stays with the master); targets are the combatants the
## players can see, without monster AC or HP.
static func phone_turn(st, char_id: String) -> Dictionary:
	var ini: Dictionary = st.ini()
	var cur: Dictionary = st.current_combatant()
	if not bool(ini.active) or cur.is_empty() or str(cur.ref) != char_id or not st.is_pc(char_id):
		return {}
	var me: Dictionary = st.find_entity(char_id)
	if me.is_empty() or int(me.hp) <= 0:
		return {}
	var acts: Array = []
	for a in phone_actions(st, char_id):
		acts.append({"name": a.name, "group": a.group, "mode": a.mode, "bonus": int(a.bonus), "dc": int(a.dc),
			"save": ABILITY_NAMES.get(str(a.save), str(a.save)), "dmg": a.dmg, "type": a.type, "dmg2": a.dmg2, "type2": a.type2,
			"half": bool(a.half), "cond": a.cond, "times": int(a.times), "targets": int(a.targets), "lvl": int(a.lvl),
			"conc": bool(a.conc), "ranged": bool(a.ranged), "note": a.note, "rng": range_text(a), "area": a.mode == "save" and int(a.targets) == 0, "upcast": a.upcast, "up_times": bool(a.up_times),
			"ok": action_cost(st, char_id, a) != "",
			"friendly": a.mode == "heal" or (a.mode == "effect" and str(a.cond) in ["", "Invisibile"] and not norm(a.name).contains("anatema"))})
	var targets: Array = []
	var mp: Dictionary = st.find_map(str(st.data.get("map_active", "")))
	for c in ini.combatants:
		var e: Dictionary = st.find_entity(c.ref)
		if e.is_empty() or not target_visible(st, str(c.ref)):
			continue
		var where := ""
		var behind := false  # a wall in between: never proposed first
		var far: float = st.map_dist_m(char_id, str(c.ref))
		if far >= 0 and str(c.ref) != char_id:
			where = GameState._m(far) + " m"
			var cov := MapSight.cover(mp, st.map_pos(char_id), st.map_pos(str(c.ref)))
			behind = cov == MapSight.TOTAL
			if cov > 0:
				where += ", " + ("dietro un muro" if cov == MapSight.TOTAL else str(MapSight.NAMES[cov]))
		targets.append({"where": where, "hidden": behind, "ref": c.ref, "name": e.name, "ally": st.is_pc(c.ref), "me": c.ref == char_id,
			"status": st.status_of(e), "cond": str(e.get("conditions", "")), "down": int(e.hp) <= 0,
			"img": Art.key_for(e, "pc" if st.is_pc(c.ref) else "monster")})
	return {"actions": acts, "targets": targets, "round": int(ini.round), "econ": economy_text(st, char_id),
		"concentration": str(me.get("concentration", "")),
		"move": {"map": st.map_pos(char_id).x >= 0, "left": GameState._m(1.5 * st.move_left(char_id)),
			"dash": st.turn_flag("dash", char_id), "dis": st.turn_flag("disengage", char_id), "prone": has_cond(me, "Prono")}}


## Character actions offered on the phone: no custom action, no spells that
## aren't prepared.
static func phone_actions(st, char_id: String) -> Array:
	var me: Dictionary = st.find_entity(char_id)
	var spells: Array = me.get("spells", [])
	var out: Array = []
	for a in list_for(st, char_id):
		if a.group == "Personalizzata":
			continue
		var si := int(a.get("spell_idx", -1))
		if si >= 0 and si < spells.size() and int(spells[si].get("lvl", 0)) > 0 and spells[si].get("prep", true) == false:
			continue
		out.append(a)
	return out


# ------------------------------------------------------------ action economy
## PHB 2024, one turn: one action (the Attack action gives one attack, more
## with Extra Attack), one bonus action, movement. Kept in ini().econ:
## {ref: {action: bool, attacks: int, bonus: bool}}, cleared at every turn.
const BONUS_SPELLS := ["parola guaritrice", "healing word", "arma spirituale", "spiritual weapon", "passo velato",
	"misty step", "marchio del cacciatore", "hunter's mark", "maledizione", "hex", "scudo della fede", "shield of faith",
	"punizione", "smite", "colpo intrappolante", "ensnaring strike", "parola di guarigione"]
const LIGHT_WEAPONS := ["pugnale", "dagger", "spada corta", "shortsword", "scimitarra", "scimitar", "ascia", "handaxe",
	"martello leggero", "light hammer", "falcetto", "sickle", "randello", "club"]


static func attacks_per_action(e: Dictionary) -> int:
	var cls := norm(str(e.get("cls", "")))
	var lv := int(e.get("level", 1))
	var n := 1
	for k in ["guerrier", "fighter", "ranger", "paladin", "barbar", "monac", "monk"]:
		if cls.contains(k) and lv >= 5:
			n = 2
	if cls.contains("guerrier") or cls.contains("fighter"):
		n = 4 if lv >= 20 else (3 if lv >= 11 else n)
	return n


static func _has_cls(e: Dictionary, words: Array, min_lv := 1) -> bool:
	var cls := norm(str(e.get("cls", "")))
	for k in words:
		if cls.contains(k) and int(e.get("level", 1)) >= min_lv:
			return true
	return false


static func economy(st, ref: String) -> Dictionary:
	var all: Dictionary = st.ini().get("econ", {})
	var ec: Dictionary = all.get(ref, {})
	return {"action": bool(ec.get("action", false)), "attacks": int(ec.get("attacks", 0)), "bonus": bool(ec.get("bonus", false)),
		"loaded": bool(ec.get("loaded", false))}


static func _is_bonus(a: Dictionary) -> bool:
	if str(a.get("group", "")) != "Incantesimi":
		return norm(str(a.get("name", ""))).contains("azione bonus")
	var n := norm(str(a.get("name", "")))
	for w in BONUS_SPELLS:
		if n.contains(w):
			return true
	return false


## What doing `a` now costs: "attack", "action", "bonus", or "" when the
## turn has nothing left for it.
static func action_cost(st, ref: String, a: Dictionary) -> String:
	var ec := economy(st, ref)
	var e: Dictionary = st.find_entity(ref)
	if _is_bonus(a):
		return "" if ec.bonus else "bonus"
	if str(a.get("group", "")) == "Attacchi" and (str(a.get("mode", "")) == "attack" or bool(a.get("contest", false))):
		# PHB: a weapon with loading fires once per action, whatever the attacks
		if ec.loaded and str(a.get("props", "")).contains("loading"):
			return ""
		if ec.attacks > 0 and ec.attacks < attacks_per_action(e):
			return "attack"  # the Attack action already begun
		if not ec.action:
			return "attack"
		# after the Attack action: the monk's unarmed strike, or the light weapon
		# in the other hand, as the bonus action
		var n := norm(str(a.get("name", "")))
		var unarmed := n.contains("senz") or n.contains("pugn") or n.contains("colpo") or n.contains("unarmed")
		var light := false
		for w in LIGHT_WEAPONS:
			light = light or n.contains(w)
		var known := Weapons.find(str(a.name))
		if not known.is_empty():
			light = str(known[4]).contains("light")
		if bool(a.get("contest", false)):
			light = false
		if ec.attacks > 0 and not ec.bonus and ((_has_cls(e, ["monac", "monk"]) and unarmed) or light):
			return "bonus"
		return ""
	return "" if ec.action else "action"


static func spend(st, ref: String, cost: String, a := {}) -> void:
	var all: Dictionary = st.ini().get("econ", {})
	var ec: Dictionary = all.get(ref, {})
	match cost:
		"attack":
			ec["attacks"] = int(ec.get("attacks", 0)) + 1
			ec["action"] = true
			if str(a.get("props", "")).contains("loading"):
				ec["loaded"] = true
		"action":
			ec["action"] = true
		"bonus":
			ec["bonus"] = true
	all[ref] = ec
	st.ini()["econ"] = all


## What the turn still allows, in words for the phone.
static func economy_text(st, ref: String) -> String:
	var ec := economy(st, ref)
	var e: Dictionary = st.find_entity(ref)
	var bits: Array = []
	var per := attacks_per_action(e)
	if not ec.action:
		bits.append("azione libera" + (" (%d attacchi)" % per if per > 1 else ""))
	elif ec.attacks > 0 and ec.attacks < per:
		bits.append("%d attacco%s rimasto" % [per - ec.attacks, "" if per - ec.attacks == 1 else "/i"])
	else:
		bits.append("azione usata")
	bits.append("azione bonus usata" if ec.bonus else "azione bonus libera")
	return ", ".join(bits)


## A combatant a player may pick: characters, and monsters the master revealed.
static func target_visible(st, ref: String) -> bool:
	if st.is_pc(ref):
		return true
	var e: Dictionary = st.find_entity(ref)
	return not e.is_empty() and bool(e.get("revealed", false)) and st.in_combat(ref)


## An action sent by a phone: {name, i, targets, adv, slot}. Same checks as
## the panel plus: it must be that character's turn, the action must still be
## theirs, targets must be in combat and visible.
static func phone_act(st, char_id: String, msg: Dictionary) -> Dictionary:
	if phone_turn(st, char_id).is_empty():
		return {"ok": false, "error": "Non è il tuo turno", "lines": []}
	var acts := phone_actions(st, char_id)
	var i := int(msg.get("i", -1))
	if i < 0 or i >= acts.size() or str(acts[i].name) != str(msg.get("name", "")):
		return {"ok": false, "error": "Azione non più disponibile: riprova", "lines": []}
	var a: Dictionary = acts[i]
	var cost := action_cost(st, char_id, a)
	if cost == "":
		return {"ok": false, "error": "Hai già usato %s in questo turno: muoviti o premi Fine turno" % ("l'azione bonus" if _is_bonus(a) else "la tua azione"), "lines": []}
	var combat: Dictionary = {}
	for c in st.ini().combatants:
		combat[str(c.ref)] = true
	var targets: Array = []
	var sent = msg.get("targets", [])
	if sent is Array:
		for t in sent:
			var ref := str(t)
			if combat.has(ref) and target_visible(st, ref) and not targets.has(ref):
				targets.append(ref)
	var cap := int(a.targets)
	if cap > 0:
		targets = targets.slice(0, maxi(cap, int(a.times)))
	var adv := str(msg.get("adv", "auto"))
	if not adv in ["auto", "adv", "none", "dis"]:
		adv = "auto"
	if bool(msg.get("insp", false)) and a.get("mode", "") == "attack" and st.use_inspiration(char_id):
		adv = "adv"  # advantage paid with inspiration
	var res: Dictionary = resolve(st, char_id, a, targets, {"adv": adv, "slot": clampi(int(msg.get("slot", a.lvl)), 0, 9),
		"shape": msg.get("shape", {})})
	if bool(res.get("ok", false)):
		spend(st, char_id, cost, a)
		st.touch()
	return res


static var _re_ca := RegEx.create_from_string(" vs CA [0-9]+")
static var _re_pf := RegEx.create_from_string(": PF -?[0-9]+ → -?[0-9]+")
static var _re_bonus := RegEx.create_from_string(" [(][0-9]+[+-][0-9]+[)]")


## Outcome lines as players may read them: no monster AC, HP or bonuses.
static func public_lines(st, lines: Array) -> Array:
	var names: Array = []
	for m in st.monsters():
		names.append(str(m.name))
	var out: Array = []
	for l in lines:
		var s := _re_ca.sub(str(l), "", true)
		var head := s.strip_edges()
		for n in names:
			if head.begins_with(n + " "):
				s = _re_pf.sub(s, "", true)
				s = _re_bonus.sub(s, "", true)
				break
		out.append(s)
	return out
