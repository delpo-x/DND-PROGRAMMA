# Formati dei dati

Chiavi e codici dei dizionari usati nel codice. Le tabelle sono in inglese, come i commenti dei file.

## Azioni (scripts/actions.gd)

```text
Combat actions: what a combatant can do on its turn (weapon attacks, spells,
special abilities) and their resolution with real dice and every effect:
hit against AC, critical hits, saving throws, half damage, damage defenses,
conditions, spell slots, concentration (and the check when hurt), healing.

An action is a Dictionary:
  name, group ("Attacchi", "Incantesimi", "Speciali", "Personalizzata")
  mode: "attack" (d20 + bonus vs AC), "save" (targets roll vs dc),
        "auto" (always hits, e.g. Magic Missile, Divine Smite),
        "heal", "effect" (only a condition or a note)
  bonus, dc, save (ability id: FOR DES COS INT SAG CAR)
  dmg ("2d6+3"), type (damage type), dmg2, type2 (second damage)
  half (half damage on a successful save), cond ("Prono, Incapacitato")
  times (attack rolls, darts or rays), targets (how many; 0 = area)
  lvl (-1 not a spell, 0 cantrip, 1-9), upcast (dice per higher slot level)
  up_times / up_targets (a higher slot adds a ray / a target)
  conc (concentration), ranged, drain (heals half the damage dealt)
  hit_save {save, dc, cond} (a hit also forces a save), note
  mastery (weapon mastery the actor may use), cast (A, B, R, L: see Spells),
  area ("circle6"), flags (those of the Spells table), spell (its name when
  the action is a spell already cast, used again)
```

## Classi (scripts/class_data.gd)

```text
The twelve classes of the Player's Handbook 2024 from level 1 to 20, for the
guided level up. Tables, class features and the first subclass written for
each class were checked against the System Reference Document 5.2
(CC-BY-4.0, Wizards of the Coast). The other subclasses, their spells and
most feats are not in it: names and short reminders only. Every note is
written for this app, it is not the text of the book.

A feature is [level, name, note, extras]. Extras:
  ask     a choice the player makes: see LevelUp._ask
  sp      spells always prepared from then on (last alias in Spells.LIST)
  res     [uses, reset]: uses a number, "SAG" (modifier, at least 1),
          "PB" (proficiency bonus) or [[level, uses], ...]
  speed, dark, ac, prof (saves), init (ability), resist, up (abilities +4)
  hp      hit points at once; hplv hit points at every level
```

## Passaggio di livello (scripts/level_up.gd)

```text
Guided level up. One pass over ClassData builds the sheet at the next level
together with the questions still to answer, so the computer and the phone
show the same steps: the page sends back the answers and asks again.

  var p := LevelUp.plan(ch, "guerriero", picks)   # what to show
  var r := LevelUp.finish(ch, "guerriero", picks, rng)  # {ok, error, sheet, lines}

picks: {question key: [chosen values]}. A question is {key, title, note, n,
min, opts, sel, re}; an option is [value, label, note, why it cannot be
taken or "", group]. "re": other questions depend on this one.

What the sheet gains: "subs" {class id: subclass} and "feats", the list of
features [{n name, t note, l where from}].
```

## Porte (scripts/map_door.gd)

```text
Doors on the battle map: mp.doors = {"x,y": kind}, one square each. A door
that is not open also sits in `walls` and `blocked`, so steps, sight, cover,
light and spells stop there like at any wall (MapSight) with no other rule.
  open    everybody goes through
  shut    whoever stands next to it opens it, players from the phone too
  lock    the same on the phones, but only the master opens it
  secret  for the players it is a wall like the others until it is open
Neighbouring squares of the same kind are one wide door: they move together.
```

## Disegni (scripts/map_ink.gd)

```text
Free drawing and pointing on the battle map. Strokes are kept in the
campaign as ink = {map id: [{by, c, p, hide}]}:
  by    character id, "" = the master
  c     colour, index in TINTS
  p     points one after the other: x0, y0, x1, y1... in squares
  hide  only the master sees it
The phones get them in a message of their own (Net), only when they change.
A pointed place (a "mark") is shown for a few seconds and never kept.
```

## Vista e luce (scripts/map_light.gd)

```text
What each character sees on the battle map: lines of sight stopped by walls,
light and darkness, darkvision, and the squares already explored.
A map keeps:
  vision   "" everything shown, "own" each player sees what their character
           sees, "party" everybody sees what the group sees
  ambient  "" full light, "dim" dim light, "dark" darkness
  lights   fixed lights: [{x, y, b, d}], squares of bright and of dim light
  seen     character id -> explored squares, one bit each, in base64
  met      monsters at least one character has seen on this map
Sight follows the same corner-to-corner lines as MapSight.cover: whoever can
be shot at can be seen, and the other way round.
```

## Muri e coperture (scripts/map_sight.gd)

```text
Walls and cover on the battle map. A map keeps lists of "x,y" squares:
  blocked  nobody walks through (walls, furniture, deep water)
  walls    also stop sight, shots and spells (total cover)
  low      furniture, rocks, crates: shots pass, with half cover
  tall     trees, pillars: shots pass, with three-quarters cover
A square only in `blocked` (a chasm, deep water) stops steps and nothing else.
Cover follows the grid rule of the Dungeon Master's Guide: from the best
corner of the attacker's square, lines to the four corners of the target's.
web/mapview.js repeats lit() for the phones: tests/measure_cases.json keeps
the two together.
```

## Effetti a tempo (scripts/marks.gd)

```text
Effects that last for a while on a creature in the fight: a blessing, a
slowed foe, advantage on the next attack, a condition tied to somebody's
concentration. Kept in ini().marks and applied by Actions and GameState.

A mark is a Dictionary. "on" (who has it), "by" (who made it), "name", and
any of:
  atk / save     dice added to its attack rolls / saving throws ("1d4", "-1d4")
  ac, ac_min     bonus to Armour Class, lowest Armour Class
  speed, half, fast   metres of speed, speed halved, speed doubled
  vs             1 / -1: attacks against it have advantage / disadvantage
  own            1 / -1: its own attacks have it
  only           the vs or own part counts only for this other creature
  except         the own part counts against everybody but its maker
  ward           dice taken from the attack rolls against it
  once           gone after the first attack it changed
  save_adv, save_dis   abilities ("DES") with (dis)advantage on the saves
  rider          extra damage of the maker's weapon hits on it ("1d6 Forza")
  own_rider      extra damage of its own weapon hits
  resist         damage types halved
  noreact        no reactions
  cond           a condition that goes away with the mark
  allies         the vs part counts only for the maker's own side, not the maker
  strong         own_rider counts only for attacks made with Strength
  alert          gone when its creature falls or can't act ("still": or can't move)
  soft           "half" or a number: the next blow that hits hurts less
  darts          Magic Missile does nothing
  rep            {save, dc, then}: tries again at the end of its turns;
                 "then" replaces the condition at the second failure
  wake           damage ends it
  conc           spell the maker must keep concentrating on
  until          [creature, "start" or "end", n]: ends at the nth such moment
  again          {slot, cast}: the spell can be used again without a slot
  check, skill, check_adv, floor   dice added to ability checks, {skill: n},
                 abilities with advantage, {ability: lowest die}
  less, less_out dice taken from the damage it suffers of type "types" (once
                 a turn) / from the damage of its weapons
  dot            {dmg, type, when, n, save, dc}: damage turn after turn
  heal, temp     hit points / temporary ones at the start of its turns
  thorns         "5 Freddo": damage to whoever hits it from close by
  hold           "temp": gone with the temporary hit points
  images, sanct  copies left / DC of the save to be able to strike it
  undying        the first time it falls it stays at 1 hit point
  near           own_rider counts only within so many squares
  noact          no actions; ctrl: it fights for the maker
  quick, blink, away, confuse, club, quiver, lv   see where they are read
```

## Fogli e messaggi (scripts/papers.gd)

```text
What the master puts in the players' hands: sheets (a picture, a text or
both) shown to everybody or to some characters, and private messages with a
single player. In the campaign:
  handouts  [{id, title, text, file, w, h, to, screen, seen, at}]
            to: character ids, "*" = everybody; screen: also on the shared
            screen; seen: who has closed it; at: order in which they were shown
  whispers  {character id: {l: [{m, x, t}], master, player}}
            m: written by the master; master, player: still to be read
Undo leaves both alone (GameState.undo).
```

## Testo dei PDF (scripts/pdf_text.gd)

```text
Minimal PDF text extractor written in plain GDScript (no external tools),
so it works the same in the Windows build and on Android.

Supports: classic xref tables and xref streams, object streams, FlateDecode
(with PNG predictors), page trees with inherited resources, Form XObjects,
simple / Type3 / Type0 (CID) fonts with ToUnicode maps.
Output: per page, a list of "chunks" = pieces of text on one baseline
separated by large gaps (table cells), with position and font size, plus
the values of a fillable form (AcroForm), which are not in the page text:
  {pages: [{w, h, chunks: [{t, x0, x1, y, s}]}], fields: {name: value}, error: ""}
y grows downward from the top of the page, units are PDF points.
```

## Reazioni (scripts/reactions.gd)

```text
Reactions outside one's own turn: Shield, Uncanny Dodge, Deflect Attacks,
Counterspell, Hellish Rebuke and the characters' opportunity attacks.

A monster's action goes through act(). It is first tried on a copy of the
session: when a reaction of a character would change the outcome, the game
stops and asks (st.react_ask); the answer comes from the phone, from the
master or from a timeout. The action is then resolved with the same dice.
With nobody to ask everything happens at once, inside act().

Things waiting are kept in st.react_queue, in order:
  {kind "act", actor, action, targets, opts, done, asked, pre}
  {kind "offer", ref, title, text, acts: [action], target, free}
  {kind "call", done}
```

## Incantesimi (scripts/spells.gd)

```text
Every spell of the Player's Handbook 2024, levels 0 to 9, with what it does
to the rolls. Numbers checked against the System Reference Document 5.2
(CC-BY-4.0, Wizards of the Coast) for the spells that are in it; the notes
are reminders written for this app, not the text of the book.

[names (Italian first, then other translations and English), level, mode,
 save, damage, type, half, condition, targets (0 = area or many),
 concentration, upcast, flags, note, casting time, range in metres, area]
mode: attack, save, auto (always hits), heal, effect
casting time: A action, B bonus action, R reaction, L a minute or more
range: 0 = oneself, 1.5 = touch, -1 = no limit
area: shape and size in metres, "circle6" "cone9" "square6" "beam30"
flags:
  scale / beams   cantrip: dice / rays grow at 5th, 11th and 17th level
  times3          three darts or rays; upt / upn = one more dart / target per slot
  mod             adds the spellcasting ability; drain; touch = melee attack
  multi           one attack against each target
  d2=2d6_Fuoco    second damage; hs=FOR:Prono a hit also asks for a save
  blast=DES:2d6:Freddo:1d6   burst around the target (save, dice, type, upcast)
  m=bless         effect of Marks.KINDS left on the target
  rep, rep=COS    the target tries again at the end of its turns
  then=X          condition at the second failure; wake = damage ends it
  t=mine|start|its   the condition ends with the caster's next turn, when it
                  starts, or with the target's next turn
  again=A|B|0     while it lasts it can be used again without a slot, as an
                  action, a bonus action or for free; next=1d12 its damage then
  push=3          metres pushed away (negative = pulled)
  temp            temporary hit points; revive, stable, cure=all, cure1=first
  self            the area starts from the caster; foe = meant for enemies
  z=enter,end     the area stays on the map (Zones) and strikes whoever
                  enters it, starts or ends a turn there ("none": it only
                  changes the ground); zs=2d6:Freddo damage at the start of
                  a turn, steps=2d4:Perforante for every square crossed
  rough fog dark silence solid lamp   what the area does to the squares
  follow          it moves with the caster; halve = foes inside are slower;
                  drift = it moves 3 m away every turn; foes = spares friends
  friends         every friend inside the area, no need to pick them
  dot=1d6:Fuoco:start:0:COS:1d6   damage later on: dice ("=" the spell's
                  own), type, when (start or end of its turns, mine), how many
                  times (0 = as long as it lasts), save that stops it, upcast
  fail=4d10:Psichico   damage at every failed new save
  tele=9          the caster may then move that many metres on the map
  sum=beast       creatures of Summons; pick=beast a choice of PICKS
  gone, ctrl      the target leaves the map / fights for the caster
  only=umanoid, dis=costrutt   kinds of creature it works on / that save worse
  fight           whoever is already fighting saves with advantage
  cl=...          see ClassActs
```

## Creature evocate (scripts/summons.gd)

```text
kind: [Armour Class, hit points, hit points per level above `from`, from,
 adds the level to the Armour Class and the damage, type, variants]
variant: [key, label, speed in metres, attacks "name|melee/range in metres|dice|type|extra dice|extra type",
 other note, resist, immune, change to the hit points]
```

## Griglia del viaggio (scripts/viaggio.gd)

```text
"griglia" in dati/campagna.json says where the squares are on
mappe/mappa-master.jpg, in pixels: larghezza and altezza (the picture),
righe [first, last], colonne [first, last].

Equal squares: margine (left and top edge) and lato_casella (the side).
Squares of different sizes: linee_x and linee_y, every grid line in order,
one more than the columns and the rows. They win over margine and lato_casella.
```

## Aree sulla mappa (scripts/zones.gd)

```text
Areas a spell leaves on the battle map: a cloud, a wall of fire, spirits
around a cleric. Kept in ini().zones. Whoever enters one, or starts or ends
a turn there, is struck without anybody having to remember it; the ground
under it changes, and everything goes back when the spell ends.

A zone: id, map, by (the caster), name, conc, act (the action that strikes),
when ("enter", "start", "end"), cells ["x,y"], k x0 y0 x1 y1 (its shape),
r (squares around the caster, for one that follows), foes, fog, dark,
silence, halve, drift, first (damage at the start of a turn), steps (damage
for each square crossed), round1 (it reaches one square around the point),
left (turns of the caster before it ends), hit {ref: turn}, added {what it
changed on the map}.
```
