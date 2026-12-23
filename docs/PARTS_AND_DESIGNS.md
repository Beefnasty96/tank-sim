# Custom tanks: parts, rules and enemy designs

![Known tanks rebuilt from parts](renders/known_tanks_v0.20.jpg)

A custom tank is a list of choices, one for each of 63 slots: 58 are parts (954 to choose from, all designed before 1960) and 5 are plate thicknesses in millimetres. `data/parts.json` holds every part, one per line. `scripts/tank_builder.gd` turns a design into the same kind of data the three historical tanks have in `data/tanks.json`, so battles, the damage model, the interiors and the x-ray hit camera treat it like any other tank.

## What has to fit

| Rule | Where it comes from |
|---|---|
| The turret needs a ring no bigger than the hull's | `ring_mm` of hull and turret |
| The gun must suit the turret | gun `bulk` against turret `gun_max` |
| Engine and gearbox share the engine bay | `vol_m3` of both against hull `bay_m3` |
| A second loader needs a three-man turret | turret `crew` |
| The suspension carries the tank | over 100% of its rating the tank gets slower, over 120% it can't go to battle |

When you change a big part and something else no longer fits, the closest part that does is swapped in and the garage tells you.

## How the numbers are worked out

- **Weight** is the area of every plate times its thickness times the density of steel, plus gun, engine, suspension, tracks and a share for structure, crew and gear.
- **Top speed** comes from power per tonne, capped by the gearbox and suspension, and drops with overload and with narrow tracks under a heavy tank.
- **Hull turn** comes from the gearbox type, suspension, tracks, power per tonne and weight.
- **Turret turn** comes from the drive and the weight it has to turn.
- **Loading time** is the gun's own time, changed by the size of the turret crew, how cramped the gun is, the loading gear and the stowage. Autoloaders replace the crew part.
- **Add-on armor** adds millimetres to certain plates; mesh and skirts mainly work against HEAT.
- **Sight, stabilizer, cupola, radio, fire extinguishers, fuel tanks and stowage** change AI aim error and your sight's magnification, shot spread on the move, spotting, how exact the first enemy report is, fire fighting, fire risk and ammunition explosions.

## Every part does something

Paint, markings and uniforms count too. `tests/test_effects.gd` puts every part on seven different tanks and fails if a part does nothing that the others in its slot don't also do, or if the garage can't say in words what it does.

### Plate angles

The Angles tab sets the slope of the front, nose, sides, rear, turret front and turret sides, and the shape of the gun shield, roof and belly. The 3D model, the armor plates a shell hits and the x-ray camera all use the same angle.

![Front plate angles on a Tiger I hull, with what 100 mm is worth from straight ahead](renders/plate_angles_v0.21.jpg)

Slope is not free. A sloped plate is longer, so it weighs more. It also takes room from the crew, which slows loading, and sloped sides or a sloped rear shrink the engine bay. If a hull is too short for the angle you ask for, the garage shows the angle that fits ("70° wanted, 68° is all that fits").

### Steel

There are 36 steels, chosen separately for the hull front, the hull sides and rear, and the turret. Each has a strength compared with rolled homogeneous armor, a splinter factor and a price in points. Some also act differently by shell type, or against shells that are small or large for the thickness of the plate: hard steel shatters small shells, but cracks and throws splinters when a big one hits.

### What else parts can change

| Figure | What it does in battle |
|---|---|
| Seen standing still, seen moving, noise, flash | How far away the AI spots the tank, and whether it hears an engine nearby |
| Crew's view | How well your crew spots the enemy |
| Aiming error, shot spread | Where AI gunners aim, and how far shells stray from the aim point |
| Barrel, muzzle, ammunition lot | Shell speed and penetration, loading, flash |
| Fire risk, ammo explosion risk, splinters | What happens after a penetration |
| Crew protection | Chance that a crewman shrugs off a splinter |
| Field repairs | The crew slowly patches up a broken gun or engine. A patched engine is weaker |

**Points** put one number on a tank: firepower (penetration and rate of fire), armor (tonnes of plate), mobility and equipment. The enemy gets the same number, times the strength picked on the menu.

### How close is it to real tanks?

48 real tanks are included as starting points. `tests/test_builder.gd` rebuilds each one from its parts and checks that the weight lands within 15% and the top speed within 25% of the real tank.

## Ammunition

181 shells belong to the parts list and 6 to the three historical tanks: 50 HE, 40 APCBC, 22 APCR, 19 HEAT, 18 APHE, 18 smoke, 9 AP, 8 APDS and 3 HESH. Every gun starts a battle with its main anti-tank round loaded. `tests/test_ammo.gd -- --list` prints the rounds of every gun.

- **HE** gets through 4 to 48 mm depending on its size. If it gets through, it bursts just inside. If not, its blast can still break a track (most likely when it lands low and close) or crack the gun sight (on the turret front). A cracked sight makes the gun shoot wide for the rest of the battle.
- **HESH** ignores slope. Add-on armor and skirts keep it off the plate. It sends a wide cone of splinters off the inside and nothing else.
- **HEAT** no longer counts its explosive as a burst inside the tank.
- **Smoke** blocks the view of both sides for about 30 seconds. Shells fly through it.
- **AI crews** choose the round with the best odds against the side they see. When nothing gets through, they sometimes fire HE at the tracks, and a crew in trouble uses smoke if it has any and moves off.

Four guns have only two rounds, because I found no third real one: the Japanese 47 mm Type 1, the 107 mm ZiS-6, the 122 mm M-62 and the 130 mm S-70. Soviet 100 mm and 122 mm HEAT and the American 105 mm M456 were left out because I believe they came into service after 1959.

## How the enemy designs its tank

`scripts/enemy_designer.gd` works like a small design bureau:

1. It picks a doctrine: breakthrough tank, long-range hunter, fast flanker, close-in brawler, all-rounder, glass cannon, experiment, or a tank built to beat you.
2. Four in ten of the big parts are "not available" for this design, so it can't settle on one best answer.
3. It sketches 14 rough tanks, some from pieces of known tanks and some completely random, and keeps the most promising one.
4. It makes about 150 changes to it, half of them to the big parts and the armor, and keeps each one that improves it, inside the points budget. Besides its doctrine it weighs what decides fights, measured from 1,279 AI battles: penetration and loading time first, then frontal armor.
5. It checks that neither side is hopeless: each tank should be able to get through the other's side at 300 m.

The doctrine also decides how the AI crew fights: the hunter keeps its distance, the flanker dashes for your side while you reload, the glass cannon backs off after each shot.

After each battle the enemy remembers the last tank you used and how many battles in a row you have won. The longer your streak, the more often it builds the answer to that tank. This is stored on the device in `user://rival.json`; your own tanks are in `user://designs.json`.

![Tanks the enemy designed by itself](renders/enemy_designs_v0.21.jpg)

### Is equal points an even fight?

`tests/design_duels.gd` lets AI crews fight each other with their own designs. Results on 23 December 2026:

| Battles | Result |
|---|---|
| Each historical tank against designs of equal points (424) | Sherman 63 won, 54 lost. T-34-85 59 won, 65 lost. Panther 72 won, 82 lost. 29 ran out of time |
| Two designs of equal points (266) | Side A won 121, side B won 114, 31 ran out of time |
| Side B with 30% more points (154) | Side B won 94, lost 48, 12 ran out of time |

These are AI against AI. How it feels against a person still has to be tried on the Thor.

## Sources and estimates

- Shell data was checked against public sources where possible: Wikipedia articles on the guns (for example the 6-pounder, 20-pounder and 12.8 cm) and the ammunition tables of the [old War Thunder wiki](https://old-wiki.warthunder.com). German figures published for 30° plates were converted to 0° by dividing by cos 30°.
- HE, HEAT, HESH and smoke figures for the common guns come from the ammunition pages of the same wiki, such as the [75 mm M3](https://old-wiki.warthunder.com/M3_(75_mm)/Ammunition), [90 mm M3](https://old-wiki.warthunder.com/M3_(90_mm)/Ammunition), [8.8 cm KwK 36](https://old-wiki.warthunder.com/KwK36_(88_mm)), [100 mm D-10T](https://old-wiki.warthunder.com/D-50_(100_mm)/Ammunition) and [105 mm L7](https://old-wiki.warthunder.com/Royal_Ordnance_L7A1_(105_mm)/Ammunition), and the 20-pounder's from [Wikipedia](https://en.wikipedia.org/wiki/Ordnance_QF_20-pounder).
- 114 of the 181 added shells had no published figure at hand. They are interpolated from similar guns and marked `"estimate": true` in `data/parts.json`.
- Steel: the British I.T. 60 to 110 standards are described in Wikipedia's [British Official Armour Specification](https://en.wikipedia.org/wiki/British_Official_Armour_Specification), German hardness, alloys and late-war failures on [Tank Archives](https://www.tankarchives.com/2020/02/), and the Soviet grades 8S, 42S, 49S, 52S and 70L in an [Axis History Forum thread](https://forum.axishistory.com/viewtopic.php?p=2174196). Those sources say which steel was harder, tougher or worse. The strength numbers in the game are my own estimates based on that.
- The size of most small effects (paint, periscopes, seats, exhausts, training and so on) is a game value, not a measurement.
- Sizes, weights, powers and years of the other parts are the commonly published ones, rounded. They were not looked up one by one; the check against 48 real tanks is what keeps them honest.
- Values that no source gives, such as turret `gun_max`, hull `bay_m3`, part `cost`, ride, grip and spotting, are game values set so that the real combinations work.
