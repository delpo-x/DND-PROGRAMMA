class_name Spells
## Every spell of the Player's Handbook 2024, levels 0 to 9, with what it does
## to the rolls. Numbers checked against the System Reference Document 5.2
## (CC-BY-4.0, Wizards of the Coast) for the spells that are in it; the notes
## are reminders written for this app, not the text of the book.
##
## [names (Italian first, then other translations and English), level, mode,
##  save, damage, type, half, condition, targets (0 = area or many),
##  concentration, upcast, flags, note, casting time, range in metres, area]
## mode: attack, save, auto (always hits), heal, effect
## casting time: A action, B bonus action, R reaction, L a minute or more
## range: 0 = oneself, 1.5 = touch, -1 = no limit
## area: shape and size in metres, "circle6" "cone9" "square6" "beam30"
## flags:
##   scale / beams   cantrip: dice / rays grow at 5th, 11th and 17th level
##   times3          three darts or rays; upt / upn = one more dart / target per slot
##   mod             adds the spellcasting ability; drain; touch = melee attack
##   multi           one attack against each target
##   d2=2d6_Fuoco    second damage; hs=FOR:Prono a hit also asks for a save
##   blast=DES:2d6:Freddo:1d6   burst around the target (save, dice, type, upcast)
##   m=bless         effect of Marks.KINDS left on the target
##   rep, rep=COS    the target tries again at the end of its turns
##   then=X          condition at the second failure; wake = damage ends it
##   t=mine|start|its   the condition ends with the caster's next turn, when it
##                   starts, or with the target's next turn
##   again=A|B|0     while it lasts it can be used again without a slot, as an
##                   action, a bonus action or for free; next=1d12 its damage then
##   push=3          metres pushed away (negative = pulled)
##   temp            temporary hit points; revive, stable, cure=all, cure1=first
##   self            the area starts from the caster; foe = meant for enemies
##   z=enter,end     the area stays on the map (Zones) and strikes whoever
##                   enters it, starts or ends a turn there ("none": it only
##                   changes the ground); zs=2d6:Freddo damage at the start of
##                   a turn, steps=2d4:Perforante for every square crossed
##   rough fog dark silence solid lamp   what the area does to the squares
##   follow          it moves with the caster; halve = foes inside are slower;
##                   drift = it moves 3 m away every turn; foes = spares friends
##   friends         every friend inside the area, no need to pick them
##   dot=1d6:Fuoco:start:0:COS:1d6   damage later on: dice ("=" the spell's
##                   own), type, when (start or end of its turns, mine), how many
##                   times (0 = as long as it lasts), save that stops it, upcast
##   fail=4d10:Psichico   damage at every failed new save
##   tele=9          the caster may then move that many metres on the map
##   sum=beast       creatures of Summons; pick=beast a choice of PICKS
##   gone, ctrl      the target leaves the map / fights for the caster
##   only=umanoid, dis=costrutt   kinds of creature it works on / that save worse
##   fight           whoever is already fighting saves with advantage
##   cl=...          see ClassActs

const LIST: Array = [
	# cantrips
	["Amicizia|friends", 0, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "wake", "", "A", 3.0, ""],
	["Artificio druidico|druidcraft", 0, "effect", "", "", "", false, "", 1, false, "", "", "Piccoli segni della natura", "A", 9.0, ""],
	["Beffa crudele|scherno crudele|vicious mockery", 0, "save", "SAG", "1d6", "Psichico", false, "", 1, false, "", "scale m=mock", "Se fallisce, svantaggio al suo prossimo tiro per colpire", "A", 18.0, ""],
	["Colpo accurato|colpo infallibile|true strike", 0, "effect", "", "", "", false, "", 1, false, "", "weapon", "Un attacco con l'arma che usa la tua caratteristica da incantatore; dal 5° livello +1d6 radioso", "A", 0.0, ""],
	["Dardo di fuoco|fire bolt", 0, "attack", "", "1d10", "Fuoco", false, "", 1, false, "", "scale", "Accende gli oggetti infiammabili non indossati", "A", 36.0, ""],
	["Deflagrazione occulta|scarica occulta|eldritch blast", 0, "attack", "", "1d10", "Forza", false, "", 0, false, "", "beams", "Un raggio in più al 5°, 11° e 17° livello", "A", 36.0, ""],
	["Elementalismo|elementalism", 0, "effect", "", "", "", false, "", 1, false, "", "", "Piccoli effetti degli elementi", "A", 9.0, ""],
	["Esplosione stregonesca|raffica stregonesca|sorcerous burst", 0, "attack", "", "1d8", "", false, "", 1, false, "", "scale pick=burst explode", "Scegli il tipo; ogni 8 sul dado aggiunge un d8", "A", 36.0, ""],
	["Fiamma sacra|sacred flame", 0, "save", "DES", "1d8", "Radioso", false, "", 1, false, "", "scale", "La copertura non aiuta", "A", 18.0, ""],
	["Fiotto acido|spruzzo acido|schizzo acido|acid splash", 0, "save", "DES", "1d6", "Acido", false, "", 0, false, "", "scale", "Sfera di 1,5 m", "A", 18.0, "circle1.5"],
	["Frusta di spine|thorn whip", 0, "attack", "", "1d6", "Perforante", false, "", 1, false, "", "scale touch push=-3", "Se colpisce, lo tiri di 3 m verso di te", "A", 9.0, ""],
	["Fuoco stellare|scintilla stellare|starry wisp", 0, "attack", "", "1d8", "Radioso", false, "", 1, false, "", "scale reveal", "Chi è colpito brilla e non può essere invisibile", "A", 18.0, ""],
	["Guida|guidance", 0, "effect", "", "", "", false, "", 1, true, "", "m=guide", "+1d4 alle prove con un'abilità scelta", "A", 1.5, ""],
	["Illusione minore|minor illusion", 0, "effect", "", "", "", false, "", 1, false, "", "", "Un suono o un'immagine", "A", 9.0, ""],
	["Interdizione alle lame|protezione dalle lame|blade ward", 0, "effect", "", "", "", false, "", 1, false, "", "m=ward", "-1d4 agli attacchi contro di te", "A", 0.0, ""],
	["Luce|light", 0, "effect", "", "", "", false, "", 1, false, "", "light=torcia", "Luce per 6 m", "A", 1.5, ""],
	["Luci danzanti|dancing lights", 0, "effect", "", "", "", false, "", 1, true, "", "light=torcia", "Quattro luci fluttuanti", "A", 36.0, ""],
	["Mano magica|mage hand", 0, "effect", "", "", "", false, "", 1, false, "", "", "Una mano spettrale sposta piccoli oggetti", "A", 9.0, ""],
	["Messaggio|message", 0, "effect", "", "", "", false, "", 1, false, "", "", "Un sussurro a distanza", "A", 36.0, ""],
	["Parola del radioso|parola radiosa|word of radiance", 0, "save", "COS", "1d6", "Radioso", false, "", 0, false, "", "scale self foes", "I nemici che scegli a 1,5 m da te", "A", 0.0, "circle1.5"],
	["Prestidigitazione|prestidigitation", 0, "effect", "", "", "", false, "", 1, false, "", "", "Piccoli trucchi", "A", 3.0, ""],
	["Produrre fiamma|produce flame", 0, "attack", "", "1d8", "Fuoco", false, "", 1, false, "", "scale", "La fiamma si accende con un'azione bonus, si lancia con un'azione", "A", 18.0, ""],
	["Raggio di gelo|ray of frost", 0, "attack", "", "1d8", "Freddo", false, "", 1, false, "", "scale m=frost", "Se colpisce, velocità -3 m fino al tuo prossimo turno", "A", 18.0, ""],
	["Resistenza|resistance", 0, "effect", "", "", "", false, "", 1, true, "", "m=less pick=types", "-1d4 a un danno del tipo scelto, una volta per turno", "A", 1.5, ""],
	["Rintocco dei morti|toll the dead", 0, "save", "SAG", "1d8", "Necrotico", false, "", 1, false, "", "scale bigger=d12", "d12 invece di d8 se il bersaglio è già ferito", "A", 18.0, ""],
	["Riparare|mending", 0, "effect", "", "", "", false, "", 1, false, "", "", "Ripara un oggetto rotto", "L", 1.5, ""],
	["Salvare i morenti|risparmiare i morenti|spare the dying", 0, "effect", "", "", "", false, "", 1, false, "", "stable", "Chi è a 0 PF è stabile", "A", 4.5, ""],
	["Scheggia mentale|mind sliver", 0, "save", "INT", "1d6", "Psichico", false, "", 1, false, "", "scale m=sliver", "-1d4 al suo prossimo tiro salvezza", "A", 18.0, ""],
	["Schiocco tonante|rombo di tuono|thunderclap", 0, "save", "COS", "1d6", "Tuono", false, "", 0, false, "", "scale self", "Tutti quelli a 1,5 m da te", "A", 0.0, "circle1.5"],
	["Shillelagh|randello incantato|shillelagh", 0, "effect", "", "", "", false, "", 1, false, "", "m=club", "Il bastone usa la tua caratteristica da incantatore e infligge 1d8 (1d10 al 5°, 1d12 all'11°, 2d6 al 17°)", "B", 0.0, ""],
	["Spruzzo velenoso|poison spray", 0, "attack", "", "1d12", "Veleno", false, "", 1, false, "", "scale", "", "A", 9.0, ""],
	["Stretta folgorante|shocking grasp", 0, "attack", "", "1d8", "Fulmine", false, "", 1, false, "", "scale touch m=noreact", "Se colpisce, niente attacchi di opportunità fino al suo prossimo turno", "A", 1.5, ""],
	["Taumaturgia|thaumaturgy", 0, "effect", "", "", "", false, "", 1, false, "", "", "Piccoli prodigi", "A", 9.0, ""],
	["Tocco gelido|chill touch", 0, "attack", "", "1d10", "Necrotico", false, "", 1, false, "", "scale touch m=nocure", "Se colpisce, non recupera PF fino alla fine del tuo prossimo turno", "A", 1.5, ""],
	# level 1
	["Allarme|alarm", 1, "effect", "", "", "", false, "", 1, false, "", "", "Avvisa quando qualcuno entra nell'area", "L", 9.0, ""],
	["Amicizia con gli animali|animal friendship", 1, "save", "SAG", "", "", false, "Affascinato", 1, false, "", "upn wake only=besti", "Solo bestie", "A", 9.0, ""],
	["Anatema|maledizione minore|bane", 1, "save", "CAR", "", "", false, "", 3, true, "", "upn m=bane", "Chi fallisce: -1d4 ai tiri per colpire e ai tiri salvezza", "A", 9.0, ""],
	["Armatura di Agathys|armor of agathys", 1, "heal", "", "5", "", false, "", 1, false, "5", "temp m=agathys", "Chi ti colpisce in mischia subisce 5 freddo (5 in più per slot) finché li hai", "B", 0.0, ""],
	["Armatura magica|mage armor", 1, "effect", "", "", "", false, "", 1, false, "", "m=mage", "CA 13 + Destrezza per 8 ore", "A", 1.5, ""],
	["Bacche benefiche|bacche buone|goodberry", 1, "effect", "", "", "", false, "", 1, false, "", "berries", "Dieci bacche da 1 PF l'una: azione bonus per mangiarne una", "A", 0.0, ""],
	["Benedizione|bless", 1, "effect", "", "", "", false, "", 3, true, "", "upn m=bless", "+1d4 ai tiri per colpire e ai tiri salvezza", "A", 9.0, ""],
	["Braccia di Hadar|arms of hadar", 1, "save", "FOR", "2d6", "Necrotico", true, "", 0, false, "1d6", "m=noreact self", "Entro 3 m da te; chi fallisce non ha reazioni fino al suo turno", "A", 0.0, "circle3"],
	["Caduta morbida|caduta piuma|feather fall", 1, "effect", "", "", "", false, "", 5, false, "", "", "Reazione: chi cade scende piano", "R", 18.0, ""],
	["Camuffare sé stesso|camuffare se stesso|disguise self", 1, "effect", "", "", "", false, "", 1, false, "", "", "Cambi aspetto", "A", 0.0, ""],
	["Charme su persone|ammaliare persone|charm person", 1, "save", "SAG", "", "", false, "Affascinato", 1, false, "", "upn wake fight only=umanoid", "Vantaggio al TS se lo state combattendo", "A", 9.0, ""],
	["Colpo intrappolante|ensnaring strike", 1, "save", "FOR", "", "Perforante", false, "Trattenuto", 1, true, "1d6", "foe dot=1d6:Perforante:start:0::1d6", "Dopo un colpo con l'arma", "B", 0.0, ""],
	["Coltello di ghiaccio|ice knife", 1, "attack", "", "1d10", "Perforante", false, "", 1, false, "", "blast=DES:2d6:Freddo:1d6", "Colpito o mancato, esplode: chi è entro 1,5 m fa un TS Destrezza", "A", 18.0, ""],
	["Comando|command", 1, "save", "SAG", "", "", false, "", 1, false, "", "upn pick=order m=order", "Ordine: Avvicinati, Lascia cadere, Fuggi, A terra (Prono) o Fermo", "A", 18.0, ""],
	["Comprensione dei linguaggi|comprehend languages", 1, "effect", "", "", "", false, "", 1, false, "", "", "Capisci ogni lingua", "A", 0.0, ""],
	["Creare o distruggere acqua|create or destroy water", 1, "effect", "", "", "", false, "", 1, false, "", "", "37 litri d'acqua, o spazza via la nebbia", "A", 9.0, ""],
	["Cura ferite|curare ferite|cure wounds", 1, "heal", "", "2d8", "", false, "", 1, false, "2d8", "mod", "Contatto", "A", 1.5, ""],
	["Dardo incantato|missile magico|magic missile", 1, "auto", "", "1d4+1", "Forza", false, "", 0, false, "", "times3 upt foe", "Colpisce sempre: i dardi vanno ai bersagli scelti, a turno", "A", 36.0, ""],
	["Dardo stregato|witch bolt", 1, "attack", "", "2d12", "Fulmine", false, "", 1, true, "1d12", "again=B next=1d12", "Nei turni seguenti, con un'azione bonus: 1d12 fulmine automatico", "A", 18.0, ""],
	["Dardo tracciante|guiding bolt", 1, "attack", "", "4d6", "Radioso", false, "", 1, false, "1d6", "m=glow", "Il prossimo attacco contro il bersaglio ha vantaggio", "A", 36.0, ""],
	["Disco fluttuante|disco fluttuante di tenser|floating disk|tenser's floating disk", 1, "effect", "", "", "", false, "", 1, false, "", "", "Porta 250 kg", "A", 9.0, ""],
	["Duello obbligato|compelled duel", 1, "save", "SAG", "", "", false, "", 1, true, "", "m=duel", "Svantaggio agli attacchi contro altri che te", "B", 9.0, ""],
	["Eroismo|heroism", 1, "heal", "", "0", "", false, "", 1, true, "", "temp mod upn cure=Spaventato m=hero", "Gli stessi PF temporanei all'inizio di ogni suo turno; immune alla paura", "A", 1.5, ""],
	["Favore divino|divine favor", 1, "effect", "", "", "", false, "", 1, false, "", "m=favor", "I tuoi colpi con l'arma infliggono +1d4 radioso", "B", 0.0, ""],
	["Fuoco fatato|luminescenza|faerie fire", 1, "save", "DES", "", "", false, "", 0, true, "", "m=fairy", "Cubo di 6 m: gli attacchi contro chi brilla hanno vantaggio", "A", 18.0, "square6"],
	["Globo cromatico|sfera cromatica|chromatic orb", 1, "attack", "", "3d8", "", false, "", 1, false, "1d8", "pick=elem6 bounce", "Scegli il tipo: acido, freddo, fuoco, fulmine, veleno o tuono. Con due dadi uguali rimbalza su un altro", "A", 27.0, ""],
	["Grandine di spine|hail of thorns", 1, "save", "DES", "1d10", "Perforante", true, "", 0, false, "1d10", "round1", "Dopo un colpo a distanza: il bersaglio e chi è a 1,5 m", "B", 0.0, "circle1.5"],
	["Identificare|identify", 1, "effect", "", "", "", false, "", 1, false, "", "", "Conosci le proprietà di un oggetto", "L", 1.5, ""],
	["Immagine silenziosa|silent image", 1, "effect", "", "", "", false, "", 1, true, "", "", "Un'illusione che si vede soltanto", "A", 18.0, ""],
	["Individuazione del bene e del male|detect evil and good", 1, "effect", "", "", "", false, "", 1, true, "", "", "Senti creature di altri piani entro 9 m", "A", 0.0, ""],
	["Individuazione del magico|individuare il magico|detect magic", 1, "effect", "", "", "", false, "", 1, true, "", "", "Senti la magia entro 9 m", "A", 0.0, ""],
	["Individuazione del veleno e delle malattie|detect poison and disease", 1, "effect", "", "", "", false, "", 1, true, "", "", "Entro 9 m", "A", 0.0, ""],
	["Infliggi ferite|infliggere ferite|inflict wounds", 1, "save", "COS", "2d10", "Necrotico", true, "", 1, false, "1d10", "touch", "", "A", 1.5, ""],
	["Intimorire infernale|rimprovero infernale|hellish rebuke", 1, "save", "DES", "2d10", "Fuoco", true, "", 1, false, "1d10", "", "Reazione quando subisci danni", "R", 18.0, ""],
	["Intralciare|entangle", 1, "save", "FOR", "", "", false, "Trattenuto", 0, true, "", "rough", "Quadrato di 6 m, terreno difficile; per liberarsi azione e prova di Forza (Atletica)", "A", 27.0, "square6"],
	["Maledizione|sortilegio|fattura|hex", 1, "effect", "", "", "", false, "", 1, true, "", "foe m=hex pick=ab", "+1d6 necrotico ai tuoi colpi; svantaggio alle prove di una caratteristica", "B", 27.0, ""],
	["Mani brucianti|burning hands", 1, "save", "DES", "3d6", "Fuoco", true, "", 0, false, "1d6", "", "Cono di 4,5 m", "A", 0.0, "cone4.5"],
	["Marchio del cacciatore|hunter's mark", 1, "effect", "", "", "", false, "", 1, true, "", "foe m=mark", "+1d6 forza ai tuoi colpi contro il bersaglio; vantaggio per seguirlo", "B", 27.0, ""],
	["Nube di nebbia|fog cloud", 1, "effect", "", "", "", false, "", 0, true, "", "z=none fog", "Sfera di 6 m: non si vede niente", "A", 36.0, "circle6"],
	["Onda tonante|thunderwave", 1, "save", "COS", "2d8", "Tuono", true, "", 0, false, "1d8", "push=3 self", "Cubo di 4,5 m; chi fallisce è spinto di 3 m", "A", 0.0, "square4.5"],
	["Parlare con gli animali|speak with animals", 1, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 0.0, ""],
	["Parola guaritrice|parola di guarigione|healing word", 1, "heal", "", "2d4", "", false, "", 1, false, "2d4", "mod", "", "B", 18.0, ""],
	["Passo veloce|passo lungo|longstrider", 1, "effect", "", "", "", false, "", 1, false, "", "upn m=fast3", "Velocità +3 m", "A", 1.5, ""],
	["Protezione dal bene e dal male|protection from evil and good", 1, "effect", "", "", "", false, "", 1, true, "", "m=faith", "Vale contro aberrazioni, celestiali, elementali, fatati, immondi e non morti", "A", 1.5, ""],
	["Punizione collerica|wrathful smite", 1, "auto", "", "1d6", "Necrotico", false, "", 1, false, "1d6", "foe hs=SAG:Spaventato rep=SAG", "Dopo un colpo in mischia", "B", 0.0, ""],
	["Punizione divina|divine smite", 1, "auto", "", "2d8", "Radioso", false, "", 1, false, "1d8", "foe bane=immond,mort:1d8", "Dopo un colpo in mischia; +1d8 contro immondi e non morti", "B", 0.0, ""],
	["Punizione incandescente|punizione rovente|searing smite", 1, "auto", "", "1d6", "Fuoco", false, "", 1, false, "1d6", "foe dot==:Fuoco:start:0:COS", "Brucia: 1d6 all'inizio di ogni suo turno, poi TS Cos per spegnersi", "B", 0.0, ""],
	["Punizione tonante|thunderous smite", 1, "auto", "", "2d6", "Tuono", false, "", 1, false, "1d6", "foe hs=FOR:Prono push=3", "Dopo un colpo in mischia; TS Forza o spinto di 3 m e prono", "B", 0.0, ""],
	["Purificare cibo e bevande|purify food and drink", 1, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 3.0, ""],
	["Raggio di malattia|ray of sickness", 1, "attack", "", "2d8", "Veleno", false, "Avvelenato", 1, false, "1d8", "t=mine", "", "A", 18.0, ""],
	["Risata incontrollabile|risata orribile di tasha|hideous laughter|tasha's hideous laughter", 1, "save", "SAG", "", "", false, "Prono, Incapacitato", 1, true, "", "upn rep", "Ripete il TS anche quando subisce danni, con vantaggio", "A", 9.0, ""],
	["Ritirata rapida|expeditious retreat", 1, "effect", "", "", "", false, "", 1, true, "", "m=quick", "Scatto come azione bonus a ogni turno", "B", 0.0, ""],
	["Saltare|salto|jump", 1, "effect", "", "", "", false, "", 1, false, "", "upn m=jump", "Una volta a turno salta 9 m spendendo 3 m", "B", 1.5, ""],
	["Santuario|sanctuary", 1, "effect", "", "", "", false, "", 1, false, "", "m=sanct", "Chi lo attacca fa prima un TS Saggezza o cambia bersaglio; finisce se attacca", "B", 9.0, ""],
	["Scritto illusorio|illusory script", 1, "effect", "", "", "", false, "", 1, false, "", "", "Solo chi vuoi legge il vero testo", "L", 1.5, ""],
	["Scudo|shield", 1, "effect", "", "", "", false, "", 1, false, "", "m=shield", "Reazione: +5 CA fino al tuo prossimo turno, niente danni da Dardo incantato", "R", 0.0, ""],
	["Scudo della fede|shield of faith", 1, "effect", "", "", "", false, "", 1, true, "", "m=ac2", "+2 CA", "B", 18.0, ""],
	["Servitore inosservato|unseen servant", 1, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 18.0, ""],
	["Sonno|sleep", 1, "save", "SAG", "", "", false, "Incapacitato", 0, true, "", "rep then=Privo_di_sensi wake", "Sfera di 1,5 m; se fallisce ancora alla fine del suo turno si addormenta", "A", 18.0, "circle1.5"],
	["Spruzzo colorato|color spray", 1, "save", "COS", "", "", false, "Accecato", 0, false, "", "t=mine", "Cono di 4,5 m", "A", 0.0, "cone4.5"],
	["Sussurri dissonanti|dissonant whispers", 1, "save", "SAG", "3d6", "Psichico", true, "", 1, false, "1d6", "flee", "Chi fallisce usa la reazione per allontanarsi da te", "A", 18.0, ""],
	["Trova famiglio|find familiar", 1, "effect", "", "", "", false, "", 1, false, "", "sum=familiar pick=familiar", "Un famiglio che esplora e aiuta", "L", 3.0, ""],
	["Unto|grease", 1, "save", "DES", "", "", false, "Prono", 0, false, "", "z=enter,end rough", "Quadrato di 3 m, terreno difficile", "A", 18.0, "square3"],
	["Vita falsata|false life", 1, "heal", "", "2d4+4", "", false, "", 1, false, "5", "temp", "PF temporanei", "A", 0.0, ""],
	# level 2
	["Aiuto|soccorso|aid", 2, "heal", "", "5", "", false, "", 3, false, "5", "maxhp", "Alza anche i PF massimi di 5 fino al prossimo riposo lungo", "A", 9.0, ""],
	["Alterare sé stesso|alterare se stesso|alter self", 2, "effect", "", "", "", false, "", 1, true, "", "", "Forma acquatica, aspetto diverso o armi naturali da 1d6", "A", 0.0, ""],
	["Ammaliare|enthrall", 2, "save", "SAG", "", "", false, "", 0, true, "", "", "Chi fallisce ha -10 a Percezione", "A", 18.0, ""],
	["Arma magica|magic weapon", 2, "effect", "", "", "", false, "", 1, false, "", "m=weapon1", "+1 al colpire e ai danni; con slot di 3°-5° +2, dal 6° +3", "B", 1.5, ""],
	["Arma spirituale|spiritual weapon", 2, "attack", "", "1d8", "Forza", false, "", 1, true, "1d8", "mod touch again=B", "Con un'azione bonus la muovi di 6 m e attacchi di nuovo", "B", 18.0, ""],
	["Aura magica dell'arcanista|aura magica di nystul|arcanist's magic aura|nystul's magic aura", 2, "effect", "", "", "", false, "", 1, false, "", "", "Falsa l'aura magica di un oggetto o di una creatura", "A", 1.5, ""],
	["Blocca persone|immobilizzare persone|hold person", 2, "save", "SAG", "", "", false, "Paralizzato", 1, true, "", "upn rep only=umanoid", "Solo umanoidi", "A", 18.0, ""],
	["Bocca magica|magic mouth", 2, "effect", "", "", "", false, "", 1, false, "", "", "Un oggetto ripete un messaggio", "L", 9.0, ""],
	["Calmare emozioni|calm emotions", 2, "save", "CAR", "", "", false, "", 0, true, "", "cure=Affascinato,Spaventato", "Toglie affascinato e spaventato, o rende indifferenti", "A", 18.0, "circle6"],
	["Cecità/sordità|cecità|sordità|blindness/deafness|blindness|deafness", 2, "save", "COS", "", "", false, "Accecato", 1, false, "", "upn rep pick=sense", "Al posto di accecare può assordare", "A", 36.0, ""],
	["Convocare bestia|evoca bestia|evocare bestia|summon beast", 2, "effect", "", "", "", false, "", 1, true, "", "sum=beast pick=beast", "Aggiungi lo spirito bestiale come alleato", "A", 27.0, ""],
	["Cordone di frecce|cordon of arrows", 2, "save", "DES", "2d4", "Perforante", false, "", 1, false, "", "", "Quattro frecce a guardia: una per chi passa entro 9 m", "A", 1.5, ""],
	["Corona di follia|crown of madness", 2, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "rep ctrl", "Attacca chi indichi tu", "A", 36.0, ""],
	["Crescita di spine|spike growth", 2, "effect", "", "", "", false, "", 0, true, "", "z=none rough steps=2d4:Perforante", "Sfera di 6 m: 2d4 perforanti ogni 1,5 m percorsi, terreno difficile", "A", 45.0, "circle6"],
	["Fiamma perenne|continual flame", 2, "effect", "", "", "", false, "", 1, false, "", "light=torcia", "Luce che non si spegne", "A", 1.5, ""],
	["Folata di vento|gust of wind", 2, "save", "FOR", "", "", false, "", 0, true, "", "push=4.5 self again=B", "Linea di 18 m, larga 3 m", "A", 0.0, "beam18"],
	["Fonte di chiaro di luna|fount of moonlight|moonlight fount", 4, "effect", "", "", "", false, "", 1, true, "", "m=moon me", "Resistenza ai danni radiosi, +2d6 radioso ai colpi in mischia", "B", 0.0, ""],
	["Forza fantasmatica|allucinazione di forza|phantasmal force", 2, "save", "INT", "", "", false, "", 1, true, "", "dot=2d8:Psichico:mine", "L'illusione infligge 2d8 psichici a ogni tuo turno", "A", 18.0, ""],
	["Frantumare|shatter", 2, "save", "COS", "3d8", "Tuono", true, "", 0, false, "1d8", "dis=costrutt", "Sfera di 3 m; i costrutti hanno svantaggio", "A", 18.0, "circle3"],
	["Freccia acida|freccia acida di melf|acid arrow|melf's acid arrow", 2, "attack", "", "4d4", "Acido", false, "", 1, false, "1d4", "dot=2d4:Acido:end:1::1d4 misshalf", "Se colpisce, altri 2d4 acido alla fine del suo prossimo turno; se manca, metà dei danni iniziali", "A", 27.0, ""],
	["Immagine speculare|mirror image", 2, "effect", "", "", "", false, "", 1, false, "", "m=images", "Tre copie: quando ti colpiscono 1d6 per ogni copia, con 3 o più colpiscono la copia", "A", 0.0, ""],
	["Individuazione dei pensieri|detect thoughts", 2, "effect", "", "", "", false, "", 1, true, "", "", "Leggi i pensieri; per scavare TS Saggezza", "A", 0.0, ""],
	["Ingrandire/ridurre|ingrandire|ridurre|enlarge/reduce|enlarge|reduce", 2, "effect", "", "", "", false, "", 1, true, "", "m=grow pick=size", "Ingrandito +1d4 ai danni, ridotto -1d4; chi non vuole fa un TS Costituzione", "A", 9.0, ""],
	["Invisibilità|invisibility", 2, "effect", "", "", "", false, "Invisibile", 1, true, "", "upn", "Finisce se attacca, infligge danni o lancia un incantesimo", "A", 1.5, ""],
	["Lama di fuoco|lama infuocata|flame blade", 2, "attack", "", "3d6", "Fuoco", false, "", 1, true, "1d6", "mod touch again=A", "La lama resta: ogni turno un'azione per colpire", "B", 0.0, ""],
	["Lancia mentale|chiodo mentale|mind spike", 2, "save", "SAG", "3d8", "Psichico", true, "", 1, true, "1d8", "", "Se fallisce sai sempre dov'è", "A", 36.0, ""],
	["Legame di interdizione|vincolo di interdizione|warding bond", 2, "effect", "", "", "", false, "", 1, false, "", "m=bond", "+1 CA e TS, resistenza a tutto; tu subisci gli stessi danni", "A", 1.5, ""],
	["Levitazione|levitate", 2, "save", "COS", "", "", false, "", 1, true, "", "m=float", "Chi non vuole fa il TS; sale fino a 6 m", "A", 18.0, ""],
	["Localizza animali o piante|locate animals or plants", 2, "effect", "", "", "", false, "", 1, false, "", "", "Entro 7,5 km", "A", 0.0, ""],
	["Localizza oggetto|locate object", 2, "effect", "", "", "", false, "", 1, true, "", "", "Entro 300 m", "A", 0.0, ""],
	["Messaggero animale|animal messenger", 2, "effect", "", "", "", false, "", 1, false, "", "", "Una bestia minuscola porta un messaggio", "A", 9.0, ""],
	["Movimenti del ragno|spider climb", 2, "effect", "", "", "", false, "", 1, true, "", "upn", "Cammina su pareti e soffitti", "A", 1.5, ""],
	["Nube di pugnali|cloud of daggers", 2, "auto", "", "4d4", "Tagliente", false, "", 0, true, "2d4", "foe again=0 z=enter,end", "Cubo di 1,5 m: chi entra o vi finisce il turno", "A", 18.0, "square1.5"],
	["Oscurità|darkness", 2, "effect", "", "", "", false, "", 0, true, "", "z=none dark", "Sfera di 4,5 m: chi è dentro è accecato, chi attacca senza vedere ha svantaggio", "A", 18.0, "circle4.5"],
	["Passare senza tracce|pass without trace", 2, "effect", "", "", "", false, "", 0, true, "", "friends m=pwt", "+10 alle prove di Furtività entro 9 m", "A", 0.0, "circle9"],
	["Passo velato|misty step", 2, "effect", "", "", "", false, "", 1, false, "", "tele=9 me", "Teletrasporto di 9 m: tocca la casella di arrivo", "B", 0.0, ""],
	["Pelle coriacea|pelle di corteccia|barkskin", 2, "effect", "", "", "", false, "", 1, false, "", "m=bark", "La CA non scende sotto 17", "B", 1.5, ""],
	["Percezione della bestia|beast sense", 2, "effect", "", "", "", false, "", 1, true, "", "", "Usi i sensi di una bestia", "A", 9.0, ""],
	["Potenziare caratteristica|enhance ability", 2, "effect", "", "", "", false, "", 1, true, "", "upn m=enhance pick=ab", "Vantaggio alle prove di una caratteristica", "A", 1.5, ""],
	["Preghiera di guarigione|prayer of healing", 2, "heal", "", "2d8", "", false, "", 5, false, "1d8", "", "Richiede 10 minuti; vale anche come riposo breve", "L", 9.0, ""],
	["Presagio|augury", 2, "effect", "", "", "", false, "", 1, false, "", "", "Fausto o infausto: risponde il master", "L", 0.0, ""],
	["Protezione dal veleno|protection from poison", 2, "effect", "", "", "", false, "", 1, false, "", "cure=Avvelenato m=antitoxin", "Resistenza al veleno, vantaggio ai TS contro il veleno", "A", 1.5, ""],
	["Punizione splendente|punizione lucente|shining smite", 2, "auto", "", "2d6", "Radioso", false, "", 1, true, "1d6", "foe m=fairy", "Il bersaglio brilla: gli attacchi contro di lui hanno vantaggio", "B", 0.0, ""],
	["Raggio di indebolimento|raggio di affaticamento|ray of enfeeblement", 2, "save", "COS", "", "", false, "", 1, true, "", "rep m=weak", "Se fallisce: svantaggio con la Forza e -1d8 ai danni", "A", 18.0, ""],
	["Raggio di luna|raggio lunare|moonbeam", 2, "save", "COS", "2d10", "Radioso", true, "", 0, true, "1d10", "again=A z=enter,end", "Cilindro di 1,5 m; con un'azione lo sposti di 18 m", "A", 36.0, "circle1.5"],
	["Raggio rovente|raggi roventi|scorching ray", 2, "attack", "", "2d6", "Fuoco", false, "", 0, false, "", "times3 upt", "Tre raggi, anche su bersagli diversi", "A", 36.0, ""],
	["Ragnatela|web", 2, "save", "DES", "", "", false, "Trattenuto", 0, true, "", "z=start,enter rough", "Cubo di 6 m, terreno difficile; per liberarsi azione e prova di Forza (Atletica)", "A", 18.0, "square6"],
	["Riposo inviolato|gentle repose", 2, "effect", "", "", "", false, "", 1, false, "", "", "Conserva un corpo", "A", 1.5, ""],
	["Riscaldare metallo|scaldare il metallo|heat metal", 2, "auto", "", "2d8", "Fuoco", false, "", 1, true, "1d8", "foe again=B", "Chi lo impugna fa un TS Cos o lo lascia; se lo tiene ha svantaggio", "A", 18.0, ""],
	["Ristorare inferiore|ristorazione inferiore|lesser restoration", 2, "effect", "", "", "", false, "", 1, false, "", "cure1=Paralizzato,Accecato,Avvelenato,Assordato", "Toglie una condizione", "B", 1.5, ""],
	["Scassinare|knock", 2, "effect", "", "", "", false, "", 1, false, "", "", "Apre una serratura con un gran botto", "A", 18.0, ""],
	["Scurovisione|darkvision", 2, "effect", "", "", "", false, "", 1, false, "", "m=night", "Vede al buio fino a 45 m", "A", 1.5, ""],
	["Serratura arcana|arcane lock", 2, "effect", "", "", "", false, "", 1, false, "", "", "Chiude con la magia porta o contenitore", "A", 1.5, ""],
	["Sfera infuocata|flaming sphere", 2, "save", "DES", "2d6", "Fuoco", true, "", 1, true, "1d6", "again=B z=end round1", "Con un'azione bonus la sfera si muove di 9 m", "A", 18.0, "circle1.5"],
	["Sfocatura|sfocare|blur", 2, "effect", "", "", "", false, "", 1, true, "", "m=blur", "Gli attacchi contro di te hanno svantaggio", "A", 0.0, ""],
	["Silenzio|silence", 2, "effect", "", "", "", false, "", 0, true, "", "z=none silence", "Sfera di 6 m: niente suoni, chi è dentro è assordato e non usa componenti verbali", "A", 36.0, "circle6"],
	["Soffio del drago|dragon's breath", 2, "save", "DES", "3d6", "", true, "", 0, true, "1d6", "again=A pick=elem5", "Cono di 4,5 m; scegli il tipo: acido, freddo, fuoco, fulmine o veleno", "B", 1.5, "cone4.5"],
	["Suggestione|suggestion", 2, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "wake", "Segue un'indicazione ragionevole", "A", 9.0, ""],
	["Trova destriero|trovare cavalcatura|find steed", 2, "effect", "", "", "", false, "", 1, false, "", "sum=steed pick=steed", "Una cavalcatura fedele", "A", 9.0, ""],
	["Trova trappole|scoprire trappole|find traps", 2, "effect", "", "", "", false, "", 1, false, "", "", "Senti se ci sono trappole in vista", "A", 36.0, ""],
	["Trucco della corda|rope trick", 2, "effect", "", "", "", false, "", 1, false, "", "", "Un rifugio in cima alla corda", "A", 1.5, ""],
	["Vedere invisibilità|vedere l'invisibile|see invisibility", 2, "effect", "", "", "", false, "", 1, false, "", "m=seeinv", "Vedi creature invisibili: contro di loro togli lo svantaggio", "A", 0.0, ""],
	["Vigore arcano|arcane vigor", 2, "effect", "", "", "", false, "", 1, false, "", "cl=vigor me", "Spendi uno o due dadi vita per recuperare PF", "B", 0.0, ""],
	["Zona di verità|zone of truth", 2, "save", "CAR", "", "", false, "", 0, false, "", "", "Chi fallisce non può mentire", "A", 18.0, "circle4.5"],
	# level 3
	["Animare morti|animate dead", 3, "effect", "", "", "", false, "", 1, false, "", "sum=dead pick=dead", "Crea uno scheletro o uno zombi ai tuoi ordini", "L", 3.0, ""],
	["Anti-individuazione|nondetection", 3, "effect", "", "", "", false, "", 1, false, "", "", "Nascosto alle divinazioni", "A", 1.5, ""],
	["Arma elementale|elemental weapon", 3, "effect", "", "", "", false, "", 1, true, "", "m=elemweapon pick=elem5", "+1 al colpire e +1d4 del tipo scelto", "A", 1.5, ""],
	["Aura di vitalità|aura of vitality", 3, "heal", "", "2d6", "", false, "", 1, true, "", "again=B", "Azione bonus a ogni turno: 2d6 PF a qualcuno entro 9 m", "A", 9.0, ""],
	["Camminare sull'acqua|water walk", 3, "effect", "", "", "", false, "", 10, false, "", "", "", "A", 9.0, ""],
	["Capanna|capanna di leomund|piccola capanna|tiny hut|leomund's tiny hut", 3, "effect", "", "", "", false, "", 1, false, "", "", "Un riparo sicuro per riposare", "L", 0.0, ""],
	["Cerchio magico|magic circle", 3, "effect", "", "", "", false, "", 1, false, "", "", "Tiene fuori, o dentro, un tipo di creature", "L", 3.0, ""],
	["Chiaroveggenza|clairvoyance", 3, "effect", "", "", "", false, "", 1, true, "", "", "Vedi o senti in un luogo lontano", "L", 1500.0, ""],
	["Controincantesimo|counterspell", 3, "save", "COS", "", "", false, "", 1, false, "", "foe", "Reazione: se fallisce, l'incantesimo del bersaglio non ha effetto e lo slot non si perde", "R", 18.0, ""],
	["Convocare fatato|evoca fatato|summon fey", 3, "effect", "", "", "", false, "", 1, true, "", "sum=fey pick=fey", "Aggiungi lo spirito fatato come alleato", "A", 27.0, ""],
	["Convocare non morto|evoca non morto|evocare non morto|summon undead", 3, "effect", "", "", "", false, "", 1, true, "", "sum=undead pick=undead", "Aggiungi lo spirito non morto come alleato", "A", 27.0, ""],
	["Creare cibo e acqua|create food and water", 3, "effect", "", "", "", false, "", 1, false, "", "", "Per 15 persone", "A", 9.0, ""],
	["Crescita vegetale|plant growth", 3, "effect", "", "", "", false, "", 0, false, "", "z=none rough", "Sfera di 30 m: 1 m di movimento ne costa 4", "A", 45.0, "circle30"],
	["Destriero fantomatico|destriero fantasma|phantom steed", 3, "effect", "", "", "", false, "", 1, false, "", "", "Un cavallo da 30 m di velocità", "L", 9.0, ""],
	["Dissolvi magie|dissolvere magie|dispel magic", 3, "effect", "", "", "", false, "", 1, false, "", "dispel", "Fino al livello dello slot finiscono da soli; oltre, prova contro CD 10 + livello", "A", 36.0, ""],
	["Evocare animali|conjure animals", 3, "save", "DES", "3d10", "Tagliente", false, "", 0, true, "1d10", "again=0 z=enter,end foes follow", "Il branco spettrale colpisce chi gli è entro 3 m; vantaggio ai tuoi TS Forza accanto a lui", "A", 0.0, "circle3"],
	["Evocare raffica|conjure barrage", 3, "save", "DES", "5d8", "Forza", true, "", 0, false, "1d8", "foes", "Cono di 18 m; solo i nemici che scegli", "A", 0.0, "cone18"],
	["Fame di Hadar|hunger of hadar", 3, "save", "DES", "2d6", "Acido", false, "", 0, true, "1d6", "again=0 z=end zs=2d6:Freddo dark rough", "Oscurità di 6 m; 2d6 freddo a chi vi inizia il turno, acido a chi lo finisce", "A", 45.0, "circle6"],
	["Faro di speranza|beacon of hope", 3, "effect", "", "", "", false, "", 6, true, "", "m=beacon", "Vantaggio ai TS Saggezza e contro la morte; le cure ridanno il massimo", "A", 9.0, ""],
	["Fondersi nella pietra|meld into stone", 3, "effect", "", "", "", false, "", 1, false, "", "", "Entri nella roccia", "A", 1.5, ""],
	["Forma gassosa|gaseous form", 3, "effect", "", "", "", false, "", 1, true, "", "upn m=gas", "Vola a 3 m, resiste ai danni delle armi, non attacca", "A", 1.5, ""],
	["Freccia folgorante|lightning arrow", 3, "auto", "", "4d8", "Fulmine", false, "", 1, false, "1d8", "foe blast=DES:2d8:Fulmine:1d8:half", "Al posto dei danni dell'arma; chi è entro 3 m fa un TS Des o 2d8", "B", 0.0, ""],
	["Fulmine|saetta|lightning bolt", 3, "save", "DES", "8d6", "Fulmine", true, "", 0, false, "1d6", "", "Linea di 30 m", "A", 0.0, "beam30"],
	["Glifo di interdizione|glyph of warding", 3, "save", "DES", "5d8", "", true, "", 0, false, "1d8", "pick=elem5t", "Quando scatta; tipo di danno a tua scelta", "L", 1.5, "circle6"],
	["Guardiani spirituali|spiriti guardiani|spirit guardians", 3, "save", "SAG", "3d8", "Radioso", true, "", 0, true, "1d8", "again=0 z=enter,end follow foes halve pick=guard", "Emanazione di 4,5 m, velocità dimezzata; si ripete su chi entra o vi finisce il turno", "A", 0.0, "circle4.5"],
	["Immagine maggiore|major image", 3, "effect", "", "", "", false, "", 1, true, "", "", "Illusione completa di suoni e odori", "A", 36.0, ""],
	["Intermittenza|lampeggiare|blink", 3, "effect", "", "", "", false, "", 1, false, "", "m=blink me", "Alla fine di ogni tuo turno 1d6: con 4-6 sparisci fino al prossimo", "A", 0.0, ""],
	["Inviare|sending", 3, "effect", "", "", "", false, "", 1, false, "", "", "25 parole a chi conosci, ovunque", "A", -1.0, ""],
	["Invocare il fulmine|chiamare il fulmine|call lightning", 3, "save", "DES", "3d10", "Fulmine", true, "", 0, true, "1d10", "again=A", "Ogni turno un'azione per un altro fulmine; 1d10 in più se c'è già tempesta", "A", 36.0, "circle1.5"],
	["Lentezza|slow", 3, "save", "SAG", "", "", false, "", 6, true, "", "rep m=slow", "-2 CA e TS Des, velocità dimezzata, niente reazioni, un solo attacco", "A", 36.0, ""],
	["Linguaggi|tongues", 3, "effect", "", "", "", false, "", 1, false, "", "", "Parla e capisce ogni lingua", "A", 1.5, ""],
	["Luce diurna|daylight", 3, "effect", "", "", "", false, "", 0, false, "", "z=none lamp", "Sfera di 18 m di luce viva", "A", 18.0, "circle18"],
	["Mantello del crociato|crusader's mantle", 3, "effect", "", "", "", false, "", 0, true, "", "m=crusade friends", "+1d4 radioso ai colpi degli alleati entro 9 m", "A", 0.0, "circle9"],
	["Morte apparente|feign death", 3, "effect", "", "", "", false, "", 1, false, "", "", "Sembra morto per un'ora", "A", 1.5, ""],
	["Muro di vento|wind wall", 3, "save", "FOR", "4d8", "Contundente", true, "", 0, true, "", "", "Ferma frecce e gas", "A", 36.0, "beam15"],
	["Nube maleodorante|stinking cloud", 3, "save", "COS", "", "", false, "Avvelenato", 0, true, "", "t=its z=start fog", "Sfera di 6 m; avvelenato non può usare azioni", "A", 27.0, "circle6"],
	["Palla di fuoco|fireball", 3, "save", "DES", "8d6", "Fuoco", true, "", 0, false, "1d6", "", "Sfera di 6 m", "A", 45.0, "circle6"],
	["Parlare con i morti|speak with dead", 3, "effect", "", "", "", false, "", 1, false, "", "", "Cinque domande a un cadavere", "A", 3.0, ""],
	["Parlare con i vegetali|parlare con le piante|speak with plants", 3, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 0.0, ""],
	["Parola guaritrice di massa|mass healing word", 3, "heal", "", "2d4", "", false, "", 6, false, "1d4", "mod", "", "B", 18.0, ""],
	["Paura|fear", 3, "save", "SAG", "", "", false, "Spaventato", 0, true, "", "m=scared", "Cono di 9 m; chi fallisce lascia cadere ciò che tiene e fugge", "A", 0.0, "cone9"],
	["Protezione dall'energia|protection from energy", 3, "effect", "", "", "", false, "", 1, true, "", "m=energy pick=energy", "Resistenza a un tipo: scrivila fra le resistenze della scheda", "A", 1.5, ""],
	["Punizione accecante|blinding smite", 3, "auto", "", "3d8", "Radioso", false, "Accecato", 1, false, "1d8", "foe rep=COS", "Dopo un colpo in mischia", "B", 0.0, ""],
	["Respirare sott'acqua|water breathing", 3, "effect", "", "", "", false, "", 10, false, "", "", "", "A", 9.0, ""],
	["Rimuovi maledizione|remove curse", 3, "effect", "", "", "", false, "", 1, false, "", "uncurse", "", "A", 1.5, ""],
	["Rinascita|rivivificare|revivify", 3, "heal", "", "1", "", false, "", 1, false, "", "revive", "Morto da non più di un minuto", "A", 1.5, ""],
	["Scagliare maledizione|lanciare maledizione|bestow curse", 3, "save", "SAG", "", "", false, "", 1, true, "", "m=curse pick=curse", "Scegli la maledizione: svantaggio con una caratteristica, turno perso, o 1d8 necrotico in più", "A", 1.5, ""],
	["Tempesta di nevischio|sleet storm", 3, "save", "DES", "", "", false, "Prono", 0, true, "", "z=enter,start rough fog", "Cilindro di 6 m, terreno difficile; chi fallisce perde la concentrazione", "A", 45.0, "circle6"],
	["Tocco del vampiro|tocco vampirico|vampiric touch", 3, "attack", "", "3d6", "Necrotico", false, "", 1, true, "1d6", "drain touch again=A", "Recuperi PF pari a metà dei danni", "A", 0.0, ""],
	["Trama ipnotica|schema ipnotico|hypnotic pattern", 3, "save", "SAG", "", "", false, "Affascinato, Incapacitato", 0, true, "", "wake", "Cubo di 9 m; un'azione di un compagno lo risveglia", "A", 36.0, "square9"],
	["Velocità|haste", 3, "effect", "", "", "", false, "", 1, true, "", "m=haste", "+2 CA, velocità doppia, vantaggio TS Des, un'azione in più (un attacco); alla fine perde un turno", "A", 9.0, ""],
	["Volare|volo|fly", 3, "effect", "", "", "", false, "", 1, true, "", "upn m=fly", "Velocità di volo 18 m", "A", 1.5, ""],
	# level 4
	["Allucinazione mortale|assassino fantasmatico|phantasmal killer", 4, "save", "SAG", "4d10", "Psichico", true, "", 1, true, "1d10", "rep fail=4d10:Psichico::1d10 m=terror", "Svantaggio a prove e attacchi; 4d10 a ogni TS fallito alla fine del suo turno", "A", 36.0, ""],
	["Aura di purezza|aura of purity", 4, "effect", "", "", "", false, "", 0, true, "", "friends m=purity", "Entro 9 m: resistenza al veleno e vantaggio ai TS contro le condizioni", "A", 0.0, "circle9"],
	["Aura di vita|aura of life", 4, "effect", "", "", "", false, "", 0, true, "", "friends m=life", "Entro 9 m: resistenza ai danni necrotici, chi inizia il turno a 0 PF recupera 1 PF", "A", 0.0, "circle9"],
	["Charme su mostri|charm monster", 4, "save", "SAG", "", "", false, "Affascinato", 1, false, "", "upn wake fight", "Vantaggio al TS se lo state combattendo", "A", 9.0, ""],
	["Compulsione|compulsion", 4, "save", "SAG", "", "", false, "Affascinato", 0, true, "", "rep", "Chi fallisce si muove dove indichi tu", "A", 9.0, ""],
	["Confusione|confusion", 4, "save", "SAG", "", "", false, "", 0, true, "", "rep m=confuse", "Chi fallisce tira 1d10 a ogni turno per sapere cosa fa", "A", 27.0, "circle3"],
	["Controllare acqua|control water", 4, "save", "FOR", "2d8", "Contundente", true, "", 0, true, "", "", "Danni del vortice; può anche dividere o alzare le acque", "A", 90.0, ""],
	["Convocare aberrazione|evoca aberrazione|evocare aberrazione|summon aberration", 4, "effect", "", "", "", false, "", 1, true, "", "sum=aberration pick=aberration", "Aggiungi lo spirito aberrante come alleato", "A", 27.0, ""],
	["Convocare costrutto|evoca costrutto|evocare costrutto|summon construct", 4, "effect", "", "", "", false, "", 1, true, "", "sum=construct pick=construct", "Aggiungi lo spirito costrutto come alleato", "A", 27.0, ""],
	["Convocare elementale|evoca elementale|summon elemental", 4, "effect", "", "", "", false, "", 1, true, "", "sum=elemental pick=elemental", "Aggiungi lo spirito elementale come alleato", "A", 27.0, ""],
	["Divinazione|divination", 4, "effect", "", "", "", false, "", 1, false, "", "", "Una domanda sui prossimi sette giorni", "A", 0.0, ""],
	["Dominare bestie|dominate beast", 4, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "ctrl only=besti fight", "Obbedisce ai tuoi ordini; ripete il TS quando subisce danni", "A", 18.0, ""],
	["Esilio|bando|banishment", 4, "save", "CAR", "", "", false, "Incapacitato", 1, true, "", "upn gone", "Bandito in un semipiano: la pedina torna quando finisce", "A", 9.0, ""],
	["Evocare elementali minori|conjure minor elementals", 4, "effect", "", "", "", false, "", 1, true, "", "m=minor me", "I tuoi colpi entro 4,5 m infliggono 2d8 in più (1d8 per slot superiore)", "A", 0.0, ""],
	["Evocare esseri boschivi|conjure woodland beings", 4, "save", "SAG", "5d8", "Forza", true, "", 0, true, "1d8", "again=0 z=enter,end follow foes", "Emanazione di 3 m; Disimpegno come azione bonus", "A", 0.0, "circle3"],
	["Fabbricare|fabricate", 4, "effect", "", "", "", false, "", 1, false, "", "", "Materie prime diventano oggetti", "L", 36.0, ""],
	["Guardiano della fede|guardian of faith", 4, "save", "DES", "20", "Radioso", true, "", 0, false, "", "z=enter,start foes round1", "Chi si muove entro 3 m; svanisce dopo 60 danni", "A", 9.0, "circle3"],
	["Inaridire|avvizzimento|blight", 4, "save", "COS", "8d8", "Necrotico", true, "", 1, false, "1d8", "", "Le piante falliscono in automatico", "A", 9.0, ""],
	["Insetto gigante|giant insect", 4, "effect", "", "", "", false, "", 1, true, "", "sum=insect pick=insect", "Aggiungi l'insetto come alleato", "A", 18.0, ""],
	["Interdizione alla morte|death ward", 4, "effect", "", "", "", false, "", 1, false, "", "m=deathward", "La prima volta che scende a 0 PF resta a 1 PF", "A", 1.5, ""],
	["Invisibilità superiore|greater invisibility", 4, "effect", "", "", "", false, "Invisibile", 1, true, "", "keep", "Resta invisibile anche se attacca", "A", 1.5, ""],
	["Libertà di movimento|freedom of movement", 4, "effect", "", "", "", false, "", 1, false, "", "upn cure=Afferrato,Trattenuto m=freedom", "Ignora terreno difficile, paralisi e prese magiche", "A", 1.5, ""],
	["Localizza creatura|locate creature", 4, "effect", "", "", "", false, "", 1, true, "", "", "Entro 300 m", "A", 0.0, ""],
	["Metamorfosi|polymorph", 4, "save", "SAG", "", "", false, "", 1, true, "", "m=form pick=form", "Diventa una bestia con PF temporanei pari ai PF di quella forma", "A", 18.0, ""],
	["Muro di fuoco|wall of fire", 4, "save", "DES", "5d8", "Fuoco", true, "", 0, true, "1d8", "again=0 z=enter,end", "Muro di 18 m: un lato brucia entro 3 m", "A", 36.0, "beam18"],
	["Occhio arcano|arcane eye", 4, "effect", "", "", "", false, "", 1, true, "", "", "Un occhio invisibile esplora per te", "A", 9.0, ""],
	["Pelle di pietra|stoneskin", 4, "effect", "", "", "", false, "", 1, true, "", "m=stone", "Resistenza ai danni contundenti, perforanti e taglienti", "A", 1.5, ""],
	["Porta dimensionale|dimension door", 4, "effect", "", "", "", false, "", 1, false, "", "tele=150 me", "Teletrasporto fino a 150 m: tocca la casella di arrivo", "A", 150.0, ""],
	["Punizione barcollante|punizione sconcertante|staggering smite", 4, "auto", "", "4d6", "Psichico", false, "", 1, false, "1d6", "foe hs=SAG:Stordito t=mine", "Dopo un colpo in mischia", "B", 0.0, ""],
	["Rampicante afferrante|grasping vine", 4, "attack", "", "4d8", "Contundente", false, "Afferrato", 1, true, "", "touch again=B", "Lo tira di 9 m verso la pianta", "B", 18.0, ""],
	["Rifugio privato|rifugio privato di mordenkainen|private sanctum|mordenkainen's private sanctum", 4, "effect", "", "", "", false, "", 1, false, "", "", "Un luogo al riparo da spie e magie", "L", 36.0, ""],
	["Scolpire pietra|stone shape", 4, "effect", "", "", "", false, "", 1, false, "", "", "Dà forma alla pietra", "A", 1.5, ""],
	["Scrigno segreto|scrigno segreto di leomund|secret chest|leomund's secret chest", 4, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 1.5, ""],
	["Scudo di fuoco|fire shield", 4, "effect", "", "", "", false, "", 1, false, "", "m=fireshield pick=shield", "Chi ti colpisce entro 1,5 m subisce 2d8 fuoco o freddo; resistenza all'altro", "A", 0.0, ""],
	["Segugio fedele|segugio fedele di mordenkainen|faithful hound|mordenkainen's faithful hound", 4, "save", "DES", "4d8", "Forza", false, "", 0, false, "", "z=start foes round1", "Il cane invisibile morde un nemico entro 1,5 m a ogni tuo turno", "A", 9.0, "circle1.5"],
	["Sfera al vetriolo|sfera di vetriolo|vitriolic sphere", 4, "save", "DES", "10d4", "Acido", true, "", 0, false, "2d4", "dot=5d4:Acido:end:1", "Sfera di 6 m; chi fallisce subisce altri 5d4 alla fine del suo prossimo turno", "A", 45.0, "circle6"],
	["Sfera elastica|sfera elastica di otiluke|resilient sphere|otiluke's resilient sphere", 4, "save", "DES", "", "", false, "", 1, true, "", "gone", "Chiuso in una sfera: niente entra e niente esce", "A", 9.0, ""],
	["Tempesta di ghiaccio|ice storm", 4, "save", "DES", "2d10", "Contundente", true, "", 0, false, "1d10", "d2=4d6_Freddo z=none rough brief", "Cilindro di 6 m; terreno difficile", "A", 90.0, "circle6"],
	["Tentacoli neri|tentacoli neri di evard|black tentacles|evard's black tentacles", 4, "save", "FOR", "3d6", "Contundente", false, "Trattenuto", 0, true, "", "again=0 z=enter,end rough", "Terreno difficile; si ripete su chi entra o finisce il turno nell'area", "A", 27.0, "square6"],
	["Terreno illusorio|hallucinatory terrain", 4, "effect", "", "", "", false, "", 1, false, "", "", "Il terreno sembra un altro", "L", 90.0, ""],
	# level 5
	["Animare oggetti|animate objects", 5, "effect", "", "", "", false, "", 1, true, "", "sum=object", "Gli oggetti combattono per te: aggiungili come alleati", "A", 36.0, ""],
	["Blocca mostri|hold monster", 5, "save", "SAG", "", "", false, "Paralizzato", 1, true, "", "upn rep", "", "A", 27.0, ""],
	["Cerchio di potere|circle of power", 5, "effect", "", "", "", false, "", 0, true, "", "friends m=power", "Entro 9 m: vantaggio ai TS contro la magia, niente danni se il TS riesce", "A", 0.0, "circle9"],
	["Cerchio di teletrasporto|teleportation circle", 5, "effect", "", "", "", false, "", 1, false, "", "", "", "L", 3.0, ""],
	["Colpo del vento d'acciaio|steel wind strike", 5, "attack", "", "6d10", "Forza", false, "", 5, false, "", "touch multi tele=9", "Un attacco contro ognuno; poi ti teletrasporti accanto a uno", "A", 9.0, ""],
	["Colpo infuocato|colpo di fiamma|flame strike", 5, "save", "DES", "5d6", "Fuoco", true, "", 0, false, "1d6", "d2=5d6_Radioso", "Cilindro di 3 m; con slot superiori cresce anche il radioso", "A", 18.0, "circle3"],
	["Comunione|commune", 5, "effect", "", "", "", false, "", 1, false, "", "", "Tre domande da sì o no alla divinità", "L", 0.0, ""],
	["Comunione con la natura|commune with nature", 5, "effect", "", "", "", false, "", 1, false, "", "", "Conosci il territorio intorno", "L", 0.0, ""],
	["Cono di freddo|cone of cold", 5, "save", "COS", "8d8", "Freddo", true, "", 0, false, "1d8", "", "Cono di 18 m", "A", 0.0, "cone18"],
	["Conoscenza delle leggende|legend lore", 5, "effect", "", "", "", false, "", 1, false, "", "", "Che cosa si racconta di qualcosa", "L", 0.0, ""],
	["Contagio|contagion", 5, "save", "COS", "11d8", "Necrotico", false, "Avvelenato", 1, false, "", "touch", "Ripete il TS a ogni turno: tre successi o tre fallimenti decidono", "A", 1.5, ""],
	["Contattare altri piani|contact other plane", 5, "effect", "", "", "", false, "", 1, false, "", "", "TS Intelligenza CD 15 o 6d6 psichici; cinque domande", "L", 0.0, ""],
	["Convocare celestiale|evoca celestiale|summon celestial", 5, "effect", "", "", "", false, "", 1, true, "", "sum=celestial pick=celestial", "Aggiungi lo spirito celestiale come alleato", "A", 27.0, ""],
	["Convocare drago|evoca drago|evocare drago|summon dragon", 5, "effect", "", "", "", false, "", 1, true, "", "sum=dragon pick=dragon", "Aggiungi lo spirito di drago come alleato", "A", 18.0, ""],
	["Costrizione|geas", 5, "save", "SAG", "", "", false, "Affascinato", 1, false, "", "", "Se disobbedisce 5d10 psichici", "L", 18.0, ""],
	["Creazione|creation", 5, "effect", "", "", "", false, "", 1, false, "", "", "Crea un oggetto non vivente", "L", 9.0, ""],
	["Cura ferite di massa|mass cure wounds", 5, "heal", "", "5d8", "", false, "", 6, false, "1d8", "mod", "Fino a sei creature in una sfera di 9 m", "A", 18.0, ""],
	["Dissolvi il bene e il male|dispel evil and good", 5, "effect", "", "", "", false, "", 1, true, "", "m=faith", "Vale contro celestiali, elementali, fatati, immondi e non morti", "A", 0.0, ""],
	["Dominare persone|dominate person", 5, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "ctrl only=umanoid fight", "Obbedisce ai tuoi ordini; ripete il TS quando subisce danni", "A", 18.0, ""],
	["Evocare elementale|conjure elemental", 5, "save", "DES", "8d8", "", false, "Trattenuto", 1, true, "1d8", "pick=spirit", "Tipo di danno secondo lo spirito: fulmine, tuono, fuoco o freddo", "A", 18.0, ""],
	["Evocare salva|conjure volley", 5, "save", "DES", "8d8", "Forza", true, "", 0, false, "", "foes", "Cilindro di 12 m; solo i nemici che scegli", "A", 45.0, "circle12"],
	["Faretra rapida|swift quiver", 5, "effect", "", "", "", false, "", 1, true, "", "m=quiver me", "Due attacchi a distanza come azione bonus a ogni turno", "B", 0.0, ""],
	["Fuorviare|mislead", 5, "effect", "", "", "", false, "Invisibile", 1, true, "", "", "Un doppio illusorio al tuo posto", "A", 0.0, ""],
	["Guscio anti-vita|guscio antivita|antilife shell", 5, "effect", "", "", "", false, "", 1, true, "", "", "Le creature viventi non attraversano 3 m intorno a te", "A", 0.0, ""],
	["Legame planare|planar binding", 5, "save", "CAR", "", "", false, "", 1, false, "", "", "Lega al tuo servizio una creatura di un altro piano", "L", 18.0, ""],
	["Legame telepatico|legame telepatico di rary|telepathic bond|rary's telepathic bond", 5, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 9.0, ""],
	["Mano arcana|mano di bigby|arcane hand|bigby's hand", 5, "attack", "", "5d8", "Forza", false, "", 1, true, "2d8", "touch again=B", "Pugno serrato; la mano può anche spingere, afferrare (TS For o Des) o dare copertura", "A", 36.0, ""],
	["Modificare memoria|modify memory", 5, "save", "SAG", "", "", false, "Affascinato, Incapacitato", 1, true, "", "wake", "Cambi i ricordi di chi fallisce", "A", 9.0, ""],
	["Muro di forza|wall of force", 5, "effect", "", "", "", false, "", 0, true, "", "z=none solid clear", "Niente lo attraversa: disegnalo sulla mappa", "A", 36.0, "beam30"],
	["Muro di pietra|wall of stone", 5, "effect", "", "", "", false, "", 0, true, "", "z=none solid", "Disegnalo sulla mappa", "A", 36.0, "beam30"],
	["Nube mortale|nube letale|cloudkill", 5, "save", "COS", "5d8", "Veleno", true, "", 0, true, "1d8", "again=0 z=enter,end drift fog", "Sfera di 6 m che si allontana di 3 m a ogni turno; chi vi finisce il turno ripete", "A", 36.0, "circle6"],
	["Onda distruttiva|destructive wave", 5, "save", "COS", "5d6", "Tuono", true, "Prono", 0, false, "", "d2=5d6_Radioso self foes pick=wave", "Entro 9 m; radioso o necrotico", "A", 0.0, "circle9"],
	["Passapareti|passwall", 5, "effect", "", "", "", false, "", 1, false, "", "", "Un passaggio nel muro", "A", 9.0, ""],
	["Piaga degli insetti|insect plague", 5, "save", "COS", "4d10", "Perforante", true, "", 0, true, "1d10", "again=0 z=enter,end rough", "Sfera di 6 m, terreno difficile", "A", 90.0, "circle6"],
	["Presenza regale di Yolande|yolande's regal presence", 5, "save", "SAG", "4d6", "Psichico", true, "Prono", 0, true, "", "push=3 again=0 z=enter,end follow foes", "Entro 3 m da te", "A", 0.0, "circle3"],
	["Punizione esiliante|banishing smite", 5, "auto", "", "5d10", "Forza", false, "", 1, true, "", "foe hs=CAR:Incapacitato hsmax=50 gone", "Se resta con 50 PF o meno TS Carisma o è esiliato", "B", 0.0, ""],
	["Reincarnazione|reincarnate", 5, "heal", "", "999", "", false, "", 1, false, "", "revive", "Torna in un corpo nuovo: la specie la decide 1d10", "L", 1.5, ""],
	["Rianimare morti|resurrezione minore|raise dead", 5, "heal", "", "1", "", false, "", 1, false, "", "revive", "Morto da non più di 10 giorni; -4 ai tiri di d20, uno in meno a ogni riposo lungo", "L", 1.5, ""],
	["Ristorare superiore|ristorazione superiore|greater restoration", 5, "effect", "", "", "", false, "", 1, false, "", "cure1=Pietrificato,Affascinato", "Toglie anche un livello di indebolimento, una maledizione o una riduzione", "A", 1.5, ""],
	["Risveglio|awaken", 5, "effect", "", "", "", false, "", 1, false, "", "", "Una bestia o una pianta diventa intelligente", "L", 1.5, ""],
	["Santificare|hallow", 5, "effect", "", "", "", false, "", 1, false, "", "", "Consacra un luogo", "L", 1.5, ""],
	["Scrutare|scrying", 5, "save", "SAG", "", "", false, "", 1, true, "", "", "Spii chi fallisce il TS", "L", 0.0, ""],
	["Sembrare|seeming", 5, "effect", "", "", "", false, "", 1, false, "", "", "Cambia l'aspetto di quanti vuoi", "A", 9.0, ""],
	["Sogno|dream", 5, "effect", "", "", "", false, "", 1, false, "", "", "Parli in sogno con qualcuno, o gli mandi un incubo da 3d6 psichici", "L", -1.0, ""],
	["Statica sinaptica|synaptic static", 5, "save", "INT", "8d6", "Psichico", true, "", 0, false, "", "rep m=static", "Sfera di 6 m; chi fallisce -1d6 ad attacchi e prove", "A", 36.0, "circle6"],
	["Telecinesi|telekinesis", 5, "save", "FOR", "", "", false, "Trattenuto", 1, true, "", "again=A", "Sposta creature od oggetti fino a 9 m", "A", 18.0, ""],
	["Tempesta di radiosità di Jallarzi|jallarzi's storm of radiance", 5, "save", "COS", "2d10", "Radioso", true, "Accecato", 0, true, "1d10", "d2=2d10_Tuono again=0 z=enter,end silence", "Cilindro di 3 m: accecati, assordati e senza componenti verbali", "A", 36.0, "circle3"],
	["Traslazione arborea|tree stride", 5, "effect", "", "", "", false, "", 1, true, "", "", "Da un albero all'altro", "A", 0.0, ""],
	# level 6
	["Alleato planare|planar ally", 6, "effect", "", "", "", false, "", 1, false, "", "", "Un'entità manda un servitore", "L", 18.0, ""],
	["Banchetto degli eroi|heroes' feast", 6, "heal", "", "2d10", "", false, "", 12, false, "", "maxhp", "PF massimi +2d10, niente paura né veleno: scrivili sulla scheda", "L", 0.0, ""],
	["Barriera di lame|blade barrier", 6, "save", "DES", "6d10", "Forza", true, "", 0, true, "", "again=0 z=enter,start rough", "Muro di 30 m; dà copertura di tre quarti", "A", 27.0, "beam30"],
	["Calderone ribollente di Tasha|tasha's bubbling cauldron", 6, "effect", "", "", "", false, "", 1, false, "", "", "Pozioni per il gruppo", "A", 1.5, ""],
	["Camminare nel vento|wind walk", 6, "effect", "", "", "", false, "", 10, false, "", "", "Nuvole che volano a 90 m", "L", 9.0, ""],
	["Carne in pietra|flesh to stone", 6, "save", "COS", "", "", false, "Trattenuto", 1, true, "", "", "Tre fallimenti in tutto e diventa Pietrificato", "A", 18.0, ""],
	["Catena di fulmini|chain lightning", 6, "save", "DES", "10d8", "Fulmine", true, "", 4, false, "", "upn", "Il fulmine salta su altri tre bersagli entro 9 m dal primo", "A", 45.0, ""],
	["Cerchio di morte|circle of death", 6, "save", "COS", "8d8", "Necrotico", true, "", 0, false, "2d8", "", "Sfera di 18 m", "A", 45.0, "circle18"],
	["Contingenza|contingency", 6, "effect", "", "", "", false, "", 1, false, "", "", "Un incantesimo pronto a scattare da solo", "L", 0.0, ""],
	["Convocare immondo|evoca immondo|evocare immondo|summon fiend", 6, "effect", "", "", "", false, "", 1, true, "", "sum=fiend pick=fiend", "Aggiungi lo spirito immondo come alleato", "A", 27.0, ""],
	["Convocazione istantanea|convocazione istantanea di drawmij|instant summons|drawmij's instant summons", 6, "effect", "", "", "", false, "", 1, false, "", "", "Un oggetto torna nella tua mano", "L", 1.5, ""],
	["Creare non morti|create undead", 6, "effect", "", "", "", false, "", 1, false, "", "sum=ghoul", "Fino a tre ghoul ai tuoi ordini", "L", 3.0, ""],
	["Danza irresistibile|danza irresistibile di otto|irresistible dance|otto's irresistible dance", 6, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "m=dance", "Balla: attacchi contro di lui con vantaggio, i suoi con svantaggio; un'azione per ripetere il TS", "A", 9.0, ""],
	["Disintegrazione|disintegrare|disintegrate", 6, "save", "DES", "10d6+40", "Forza", false, "", 1, false, "3d6", "", "A 0 PF diventa polvere", "A", 18.0, ""],
	["Evocare fatato|evocare folletto|conjure fey", 6, "attack", "", "3d12", "Psichico", false, "", 1, true, "1d12", "mod touch again=B", "Chi è colpito è spaventato fino al tuo prossimo turno", "A", 18.0, ""],
	["Ferire|harm", 6, "save", "COS", "14d6", "Necrotico", true, "", 1, false, "", "", "Chi fallisce ha i PF massimi ridotti dei danni subiti", "A", 18.0, ""],
	["Giara magica|magic jar", 6, "save", "CAR", "", "", false, "", 1, false, "", "", "Possiede il corpo di chi fallisce", "L", 0.0, ""],
	["Globo di invulnerabilità|globe of invulnerability", 6, "effect", "", "", "", false, "", 1, true, "", "", "Fuori dai 3 m: niente incantesimi fino al 5° livello", "A", 0.0, ""],
	["Guardie e interdizioni|guards and wards", 6, "effect", "", "", "", false, "", 1, false, "", "", "Protegge un edificio", "L", 1.5, ""],
	["Guarigione|heal", 6, "heal", "", "70", "", false, "", 1, false, "10", "cure=Accecato,Assordato,Avvelenato", "", "A", 18.0, ""],
	["Illusione programmata|programmed illusion", 6, "effect", "", "", "", false, "", 1, false, "", "", "Un'illusione che scatta a comando", "A", 36.0, ""],
	["Muovere il terreno|move earth", 6, "effect", "", "", "", false, "", 1, true, "", "", "Rimodella terra, sabbia o argilla", "A", 36.0, ""],
	["Muro di ghiaccio|wall of ice", 6, "save", "DES", "10d6", "Freddo", true, "", 0, true, "2d6", "z=none solid", "Disegnalo sulla mappa", "A", 36.0, "beam30"],
	["Muro di spine|wall of thorns", 6, "save", "DES", "7d8", "Perforante", true, "", 0, true, "1d8", "z=enter rough", "Chi lo attraversa fa un altro TS", "A", 36.0, "beam18"],
	["Parola del ritiro|parola del ritorno|word of recall", 6, "effect", "", "", "", false, "", 1, false, "", "", "Torna al santuario con cinque alleati", "A", 1.5, ""],
	["Proibizione|divieto|forbiddance", 6, "effect", "", "", "", false, "", 1, false, "", "", "Niente teletrasporti; 5d10 a chi scegli", "L", 1.5, ""],
	["Raggio di sole|sunbeam", 6, "save", "COS", "6d8", "Radioso", true, "Accecato", 0, true, "", "again=A t=start", "Linea di 18 m, larga 1,5 m", "A", 0.0, "beam18"],
	["Sfera congelante|sfera congelante di otiluke|freezing sphere|otiluke's freezing sphere", 6, "save", "COS", "10d6", "Freddo", true, "", 0, false, "1d6", "", "Sfera di 18 m; ghiaccia l'acqua", "A", 90.0, "circle18"],
	["Sguardo penetrante|sguardo malefico|eyebite", 6, "save", "SAG", "", "", false, "Spaventato", 1, true, "", "again=A pick=eye", "Può invece addormentare (Privo di sensi) o ammorbare (Avvelenato)", "A", 0.0, ""],
	["Suggestione di massa|mass suggestion", 6, "save", "SAG", "", "", false, "Affascinato", 12, false, "", "wake", "Seguono un'indicazione ragionevole", "A", 18.0, ""],
	["Trasporto vegetale|transport via plants", 6, "effect", "", "", "", false, "", 1, false, "", "", "", "A", 3.0, ""],
	["Trova il percorso|find the path", 6, "effect", "", "", "", false, "", 1, true, "", "", "La via più breve per un luogo", "L", 0.0, ""],
	["Visione del vero|true seeing", 6, "effect", "", "", "", false, "", 1, false, "", "m=seeinv", "Vede tutto com'è fino a 36 m", "A", 1.5, ""],
	# level 7
	["Dito della morte|finger of death", 7, "save", "COS", "7d8+30", "Necrotico", true, "", 1, false, "", "", "Un umanoide ucciso si rialza come zombi", "A", 18.0, ""],
	["Evocare celestiale|conjure celestial", 7, "save", "DES", "6d12", "Radioso", true, "", 0, true, "1d12", "again=0 z=enter,end", "Pilastro di luce: può invece curare 4d12 + modificatore", "A", 27.0, "circle3"],
	["Forma eterea|etherealness", 7, "effect", "", "", "", false, "", 1, false, "", "", "Entri nel Piano Etereo", "A", 0.0, ""],
	["Gabbia di forza|forcecage", 7, "effect", "", "", "", false, "", 1, true, "", "foe gone", "Per uscire col teletrasporto TS Carisma", "A", 30.0, ""],
	["Invertire gravità|inversione della gravità|reverse gravity", 7, "save", "DES", "", "", false, "", 0, true, "", "", "Cilindro di 15 m: chi fallisce cade verso l'alto", "A", 30.0, "circle15"],
	["Isolare|segregare|sequester", 7, "effect", "", "", "", false, "", 1, false, "", "", "Nasconde e addormenta", "A", 1.5, ""],
	["Magnifica magione|sontuosa dimora di mordenkainen|magnificent mansion|mordenkainen's magnificent mansion", 7, "effect", "", "", "", false, "", 1, false, "", "", "Una dimora in un'altra dimensione", "L", 90.0, ""],
	["Miraggio arcano|mirage arcane", 7, "effect", "", "", "", false, "", 1, false, "", "", "Un paesaggio illusorio da toccare", "L", -1.0, ""],
	["Palla di fuoco ritardata|delayed blast fireball", 7, "save", "DES", "12d6", "Fuoco", true, "", 0, true, "1d6", "", "+1d6 per ogni tuo turno di attesa", "A", 45.0, "circle6"],
	["Parola del potere fortificare|power word fortify", 7, "heal", "", "120", "", false, "", 6, false, "", "temp pool", "120 PF temporanei in tutto, da dividere: attento al totale", "A", 18.0, ""],
	["Parola divina|divine word", 7, "save", "CAR", "", "", false, "", 0, false, "", "word", "Effetto secondo i PF: fino a 50 assordato, 40 accecato, 30 stordito, 20 muore", "B", 9.0, ""],
	["Proiettare immagine|project image", 7, "effect", "", "", "", false, "", 1, true, "", "", "Una tua copia illusoria lontana", "A", 750000.0, ""],
	["Resurrezione|resurrection", 7, "heal", "", "999", "", false, "", 1, false, "", "revive", "-4 ai tiri di d20, uno in meno a ogni riposo lungo", "L", 1.5, ""],
	["Rigenerazione|regenerate", 7, "heal", "", "4d8+15", "", false, "", 1, false, "", "m=regen", "Poi 1 PF all'inizio di ogni turno per un'ora", "L", 1.5, ""],
	["Simbolo|symbol", 7, "save", "COS", "10d10", "Necrotico", true, "", 0, false, "", "", "Quando scatta; altri simboli accecano, stordiscono, spaventano", "L", 1.5, "circle18"],
	["Simulacro|simulacrum", 7, "effect", "", "", "", false, "", 1, false, "", "", "Una copia con metà dei PF", "L", 1.5, ""],
	["Spada arcana|spada di mordenkainen|arcane sword|mordenkainen's sword", 7, "attack", "", "4d12", "Forza", false, "", 1, true, "", "mod touch again=B", "Con un'azione bonus la muovi e attacchi di nuovo", "A", 27.0, ""],
	["Spostamento planare|plane shift", 7, "effect", "", "", "", false, "", 1, false, "", "", "Porta il gruppo su un altro piano", "A", 1.5, ""],
	["Spruzzo prismatico|prismatic spray", 7, "save", "DES", "12d6", "", true, "", 0, false, "", "pick=prism", "Cono di 18 m; 1d8 per ognuno decide il colore e il tipo di danno", "A", 0.0, "cone18"],
	["Teletrasporto|teleport", 7, "effect", "", "", "", false, "", 1, false, "", "", "Porta il gruppo lontano: l'arrivo lo decide 1d100", "A", 3.0, ""],
	["Tempesta di fuoco|fire storm", 7, "save", "DES", "7d10", "Fuoco", true, "", 0, false, "", "", "Dieci cubi di 3 m", "A", 45.0, "square9"],
	# level 8
	["Antipatia/simpatia|antipatia|simpatia|antipathy/sympathy|antipathy|sympathy", 8, "save", "SAG", "", "", false, "Spaventato", 1, false, "", "", "Con Simpatia il bersaglio è invece affascinato", "L", 18.0, ""],
	["Aura sacra|holy aura", 8, "effect", "", "", "", false, "", 0, true, "", "m=holy friends", "Un immondo o non morto che colpisce in mischia fa un TS Cos o è accecato", "A", 0.0, "circle9"],
	["Campo anti-magia|campo antimagia|antimagic field", 8, "effect", "", "", "", false, "", 1, true, "", "", "Nessuna magia entro 3 m da te", "A", 0.0, ""],
	["Clone|clone", 8, "effect", "", "", "", false, "", 1, false, "", "", "Un corpo di riserva", "L", 1.5, ""],
	["Confondere la mente|regressione mentale|befuddlement|feeblemind", 8, "save", "INT", "10d12", "Psichico", true, "", 1, false, "", "", "Se fallisce non può lanciare incantesimi né usare oggetti magici", "A", 45.0, ""],
	["Controllare tempo atmosferico|control weather", 8, "effect", "", "", "", false, "", 1, true, "", "", "Cambia il tempo intorno a te", "L", 0.0, ""],
	["Dominare mostri|dominate monster", 8, "save", "SAG", "", "", false, "Affascinato", 1, true, "", "ctrl fight", "Obbedisce ai tuoi ordini; ripete il TS quando subisce danni", "A", 18.0, ""],
	["Esplosione solare|sunburst", 8, "save", "COS", "12d6", "Radioso", true, "Accecato", 0, false, "", "rep", "Sfera di 18 m", "A", 45.0, "circle18"],
	["Forme animali|animal shapes", 8, "effect", "", "", "", false, "", 1, false, "", "m=form pick=form", "Trasforma gli alleati in bestie", "A", 9.0, ""],
	["Labirinto|maze", 8, "effect", "", "", "", false, "Incapacitato", 1, true, "", "foe gone", "Per uscire: azione e prova di Intelligenza (Indagare) CD 20", "A", 18.0, ""],
	["Loquacità|glibness", 8, "effect", "", "", "", false, "", 1, false, "", "m=glib", "Le prove di Carisma valgono almeno 15", "A", 0.0, ""],
	["Nube incendiaria|incendiary cloud", 8, "save", "DES", "10d8", "Fuoco", true, "", 0, true, "", "again=0 z=enter,end drift fog", "Sfera di 6 m che si allontana di 3 m a ogni turno", "A", 45.0, "circle6"],
	["Parola del potere stordire|power word stun", 8, "effect", "", "", "", false, "Stordito", 1, false, "", "foe rep=COS stunmax=150", "Solo fino a 150 PF; sopra, velocità 0 fino al tuo prossimo turno", "A", 18.0, ""],
	["Semipiano|demiplane", 8, "effect", "", "", "", false, "", 1, false, "", "", "Una porta su una stanza vuota", "A", 18.0, ""],
	["Telepatia|telepathy", 8, "effect", "", "", "", false, "", 1, false, "", "", "Parli con la mente a qualunque distanza", "A", -1.0, ""],
	["Terremoto|earthquake", 8, "save", "DES", "", "", false, "Prono", 0, true, "", "rough", "Cerchio di 30 m; terreno difficile, crolli da 12d6", "A", 150.0, "circle30"],
	["Tsunami|tsunami", 8, "save", "FOR", "6d10", "Contundente", true, "", 0, true, "", "", "Un'onda alta 90 m", "L", 1500.0, ""],
	["Vuoto mentale|mind blank", 8, "effect", "", "", "", false, "", 1, false, "", "cure=Affascinato m=mindblank", "Immune ai danni psichici e all'essere affascinato", "A", 1.5, ""],
	# level 9
	["Desiderio|wish", 9, "effect", "", "", "", false, "", 1, false, "", "", "Copia ogni incantesimo fino all'8° livello, o chiede l'impossibile", "A", 0.0, ""],
	["Fatale|incubo fatale|weird", 9, "save", "SAG", "10d10", "Psichico", true, "Spaventato", 0, true, "", "rep fail=5d10:Psichico", "Sfera di 9 m; 5d10 a ogni TS fallito alla fine del suo turno", "A", 36.0, "circle9"],
	["Fermare il tempo|time stop", 9, "effect", "", "", "", false, "", 1, false, "", "cl=timestop me", "1d4+1 turni tutti per te", "A", 0.0, ""],
	["Guarigione di massa|mass heal", 9, "heal", "", "700", "", false, "", 12, false, "", "cure=Accecato,Assordato,Avvelenato pool", "700 PF in tutto, da dividere: attento al totale", "A", 18.0, ""],
	["Imprigionare|imprisonment", 9, "save", "SAG", "", "", false, "", 1, false, "", "", "Se fallisce è prigioniero finché non si dissolve", "L", 9.0, ""],
	["Metamorfosi pura|true polymorph", 9, "save", "SAG", "", "", false, "", 1, true, "", "", "Diventa un'altra creatura o un oggetto", "A", 9.0, ""],
	["Muro prismatico|prismatic wall", 9, "save", "DES", "12d6", "", true, "", 0, false, "", "pick=prism", "Sette strati; entro 6 m TS Cos o accecati", "A", 18.0, "beam27"],
	["Parola del potere guarire|power word heal", 9, "heal", "", "999", "", false, "", 1, false, "", "cure=Affascinato,Spaventato,Paralizzato,Avvelenato,Stordito", "Tutti i PF; può rialzarsi con la reazione", "A", 18.0, ""],
	["Parola del potere uccidere|power word kill", 9, "auto", "", "12d12", "Psichico", false, "", 1, false, "", "foe kill=100", "Se ha 100 PF o meno muore subito", "A", 18.0, ""],
	["Portale|gate", 9, "effect", "", "", "", false, "", 1, true, "", "", "Un varco verso un altro piano", "A", 18.0, ""],
	["Previsione|foresight", 9, "effect", "", "", "", false, "", 1, false, "", "m=foresight", "Vantaggio a tutto, svantaggio a chi lo attacca", "L", 1.5, ""],
	["Proiezione astrale|astral projection", 9, "effect", "", "", "", false, "", 1, false, "", "", "Porta il gruppo nel Piano Astrale", "L", 3.0, ""],
	["Resurrezione pura|true resurrection", 9, "heal", "", "999", "", false, "", 1, false, "", "revive", "", "L", 1.5, ""],
	["Sciame di meteore|meteor swarm", 9, "save", "DES", "20d6", "Fuoco", true, "", 0, false, "", "d2=20d6_Contundente", "Quattro sfere di 12 m", "A", 1500.0, "circle12"],
	["Tempesta di vendetta|storm of vengeance", 9, "save", "COS", "2d6", "Tuono", false, "Assordato", 0, true, "", "", "Poi acido, fulmini, grandine e gelo un turno dopo l'altro", "A", 1500.0, "circle90"],
	["Trasformazione|mutaforma|shapechange", 9, "effect", "", "", "", false, "", 1, true, "", "", "Prendi la forma di una creatura", "A", 0.0, ""],
]

static var _found := {}


## Choices asked when the spell is cast: [question, [[key, label], ...]]. The
## first one is taken when nobody chooses. Actions._picked applies them.
const TYPES5 := [["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Veleno", "Veleno"]]
const TYPES6 := [["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Veleno", "Veleno"], ["Tuono", "Tuono"]]
const PICKS := {
	"types": ["Contro quale danno?", [["Tagliente", "Tagliente"], ["Perforante", "Perforante"], ["Contundente", "Contundente"], ["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Veleno", "Veleno"], ["Tuono", "Tuono"], ["Necrotico", "Necrotico"], ["Radioso", "Radioso"]]],
	"energy": ["Contro quale danno?", [["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Tuono", "Tuono"]]],
	"burst": ["Tipo di danno", [["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Veleno", "Veleno"], ["Tuono", "Tuono"], ["Psichico", "Psichico"]]],
	"elem6": ["Tipo di danno", TYPES6], "elem5": ["Tipo di danno", TYPES5],
	"elem5t": ["Tipo di danno", [["Fuoco", "Fuoco"], ["Freddo", "Freddo"], ["Fulmine", "Fulmine"], ["Acido", "Acido"], ["Tuono", "Tuono"]]],
	"spirit": ["Quale elemento?", [["Fulmine", "Aria"], ["Tuono", "Terra"], ["Fuoco", "Fuoco"], ["Freddo", "Acqua"]]],
	"prism": ["Colore", [["Fuoco", "Rosso"], ["Acido", "Arancione"], ["Fulmine", "Giallo"], ["Veleno", "Verde"], ["Freddo", "Blu"]]],
	"guard": ["Tipo di danno", [["Radioso", "Radioso"], ["Necrotico", "Necrotico"]]],
	"wave": ["Secondo danno", [["Radioso", "Radioso"], ["Necrotico", "Necrotico"]]],
	"ab": ["Quale caratteristica?", [["FOR", "Forza"], ["DES", "Destrezza"], ["COS", "Costituzione"], ["INT", "Intelligenza"], ["SAG", "Saggezza"], ["CAR", "Carisma"]]],
	"size": ["Più grande o più piccolo?", [["big", "Ingrandire"], ["small", "Ridurre"]]],
	"sense": ["Quale senso?", [["Accecato", "Vista"], ["Assordato", "Udito"]]],
	"order": ["Quale ordine?", [["flee", "Fuggi"], ["halt", "Fermo"], ["prone", "A terra"], ["come", "Avvicinati"], ["drop", "Lascia cadere"]]],
	"curse": ["Quale maledizione?", [["foe", "Svantaggio contro di te"], ["necro", "+1d8 dai tuoi colpi"], ["FOR", "Svantaggio con Forza"], ["DES", "Svantaggio con Destrezza"], ["SAG", "Svantaggio con Saggezza"], ["skip", "Perde il turno (TS)"]]],
	"shield": ["Quale scudo?", [["Fuoco", "Caldo: 2d8 fuoco, resisti al freddo"], ["Freddo", "Gelido: 2d8 freddo, resisti al fuoco"]]],
	"eye": ["Quale effetto?", [["Privo di sensi", "Sonno"], ["Spaventato", "Panico"], ["Avvelenato", "Malattia"]]],
	"form": ["In che animale?", []],  # filled from the manual, see ClassActs.forms
	"hands": ["Come la impugni?", [["1", "Una mano"], ["2", "Due mani"]]],
}


## The row of a spell by its Italian or English name, [] when unknown. Longer
## names that contain a known one are accepted ("Palla di fuoco potenziata").
static func find(spell_name: String) -> Array:
	var n := Actions.norm(spell_name)
	if n == "":
		return []
	if _found.is_empty():
		for sp in LIST:
			for alias in str(sp[0]).split("|"):
				_found[Actions.norm(alias)] = sp
	if _found.has(n):
		return _found[n]
	var best := ""
	for alias in _found:
		if alias.length() >= 8 and alias.length() > best.length() and _whole(n, alias):
			best = alias
	if best == "" and n.length() >= 8:
		for alias in _found:  # a name cut short on the sheet
			if _whole(alias, n) and (best == "" or alias.length() < best.length()):
				best = alias
	return _found[best] if best != "" else []


## `word` appears in `text` as whole words.
static func _whole(text: String, word: String) -> bool:
	var at := text.find(word)
	while at >= 0:
		var end := at + word.length()
		if (at == 0 or not Weapons._letter(text[at - 1])) and (end == text.length() or not Weapons._letter(text[end])):
			return true
		at = text.find(word, at + 1)
	return false


## Spells named in a monster's notes that matter in a fight, longest names
## first so that "cura ferite di massa" is not also a "cura ferite".
static func in_text(notes: String) -> Array:
	var t := Actions.norm(notes)
	var at := t.find("incantesim")
	if at < 0:
		return []
	t = t.substr(at)
	find("scudo")
	var names: Array = _found.keys().filter(func(a): return a.length() >= 5 and _whole(t, a))
	names.sort_custom(func(a, b): return a.length() > b.length())
	var hits: Array = []
	for a in names:
		if not _whole(t, a):
			continue
		hits.append([t.find(a), _found[a]])
		t = t.replace(a, "#".repeat(a.length()))
	hits.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = []
	for h in hits:
		var sp: Array = h[1]
		if not out.has(sp) and (str(sp[2]) != "effect" or str(sp[7]) != "" or str(sp[11]).contains("m=")):
			out.append(sp)
	return out


## Value of a flag written "key=value", "" when missing.
static func flag(flags: String, key: String) -> String:
	for f in flags.split(" ", false):
		if f.begins_with(key + "="):
			return f.substr(key.length() + 1).replace("_", " ")
	return ""
