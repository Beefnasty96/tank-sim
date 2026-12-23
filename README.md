# Tank Sim (pre-1960)

A 3D tank battle simulator for the AYN Thor (Android), built with Godot 4.3. Tanks designed before 1960, with realistic armor penetration, slope, ricochet and shell drop.

## Download

Get the newest APK from [Releases](https://github.com/Beefnasty96/tank-sim/releases). Open the page on the Thor, download the `.apk` under the latest release and install it. New versions install over old ones.

Every push to `main` builds the APK in GitHub Actions. Bumping `version/name` in `export_presets.cfg` (for example to `0.4`) publishes it as release `v0.4`. `android/debug.keystore` is a debug-only signing key (password `android`) kept in the repo so every build has the same signature.

## Playing

Pick your tank (historical or your own from the garage), your crew role and the enemy on the menu (D-pad, A to confirm), then fight one AI tank about 1.2 km away. By default the enemy designs a new tank for every battle; "Enemy strength" sets how many points it may spend compared with yours. Each tank has a crew of five (commander, gunner, loader, driver, radio operator). You crew one station and the AI crews the rest. If you are wounded, a crewmate takes your seat and you carry on as them.

The battle is first person only: you see what your crewman would see from his real seat, and nothing else. The enemy crew is limited the same way. Each of its crewmen can only spot you from his own station (commander head out, gunner through his narrow sight, driver and radio operator through their ports, loader through his periscope). Moving, firing and closing the range make you easier to spot. Once they lose sight of you they work from where they last saw you.

### Inside the tank

Each tank has a modelled interior and crew. Press Select (or click the left stick, Tab on a keyboard) in battle to look round inside from your own seat with the right stick; press it again to go back to your sight, port or periscope. The battle carries on: the driver can still drive and the loader can still load while looking round.

- Walls follow each hull's real shape (sponsons over the tracks, sloped glacis and side plates) with the turret ring cut into the roof, painted ivory and lit by dome lamps.
- The gun breech and recoil guard, which slides back every time the gun fires, the gunner's telescope and handwheels, the coaxial machine gun.
- Ammunition where the damage model has it: Sherman wet stowage bins under the turret basket, T-34-85 floor boxes and turret bustle rack, Panther sponson racks.
- Seats, the driver's steering levers, gear lever and instruments (and the T-34's compressed air bottles), the bow machine gun, radios (Sherman turret bustle, T-34-85 turret, Panther hull), the front transmission and drive shaft in the Sherman and Panther, the T-34's side fuel tanks.
- Five crewmen in their nation's kit: US M1938 tanker helmets and olive drab jackets, Soviet padded helmets and dark overalls, German black Panzer uniforms with M43 caps and headsets. The commander stands in his hatch when it is open and sits under the cupola when it is shut, the loader turns to the rack and rams each round, killed crewmen slump in their seats and the crew is gone when they bail out. Enemy commanders can be seen head out through binoculars.

In the tank viewer, Y shows the inside view: the outer armour and roofs come off so you can see the interior and crew from outside. The x-ray hit camera draws the crew as figures too.

After every hit, yours or the enemy's, an x-ray hit camera plays in the top right for a few seconds. It shows a see-through copy of the tank that was hit, with its crew, ammunition, engine, fuel and gun breech, the plate that was struck, and the shell's path: stopped, glancing off, or punching through with a spray of spall. Wounded crew and damaged parts turn red.

| Role | What you do |
|---|---|
| Gunner | You see only through the gun sight. Right stick aims, R2 fires, L2 switches to high power, Y asks the loader for other ammo. Put the range mark (numbers are hundreds of metres) on the target. The AI drives and loads. |
| Driver | You see through the driver's vision port (armoured glass slit with speedometer, throttle and compass). Left stick drives, right stick turns your periscope. Halt when the commander calls "short halt" so the gunner can shoot. |
| Loader | Press the buttons shown (A, X, B) to load each round. D-pad left/right picks the next round. You look out through your periscope; the right stick turns it. |
| Commander | You start buttoned up, looking through the cupola vision blocks (spotting is harder). X opens the hatch so you can put your head out at its real spot on the turret; X again closes it. Right stick looks around, L2 binoculars (hatch open), R2 points out the target to the gunner. D-pad up/down/left/right orders advance, reverse, turn 45°. A halts, B angles the hull. |

### Garage: build your own tank

Choose GARAGE on the menu. Start from one of 48 known tanks, or let the engineers draw one for you, then change anything: 954 parts for 58 slots, plus the thickness of five armor plates. Every part changes how the tank works, paint and uniforms included. The panel on the right shows what each change does before you pick it.

![Garage](docs/renders/garage_v0.21.jpg)

You choose the angle of the front, nose, sides, rear and turret plates, and the steel for the hull front, the hull sides and the turret separately (36 steels). A 100 mm plate on a Tiger I hull is worth this much from straight ahead:

![Front plate angles](docs/renders/plate_angles_v0.21.jpg)

| Button | What it does |
|---|---|
| D-pad up/down, left/right | Choose a row, change it (armor goes in steps of 5 mm) |
| A | Open the list of all parts for that row, with the reason why a part doesn't fit |
| L1 / R1 | Next tab (Armor, Angles, Hull, Turret, Gun, Engine, Drive, Crew, Outside) |
| X | New tank: a known one or an engineers' design |
| Y | View: outside, armor colours, inside |
| Right stick, L2 / R2 | Turn the tank, zoom |
| Start | Rename, copy, undo, delete, open another |
| B | Save and leave |

Up to 24 tanks are saved on the device. A tank more than 20% over what its suspension can carry can be saved but not taken into battle.

### Ammunition

There are 187 different rounds, and every gun has at least two. All 81 guns have a high-explosive or squash-head round, and 77 have three or more rounds. As gunner or commander, Y goes through them; as loader, choose with D-pad left/right. The AI crews pick their own.

| Round | Good for |
|---|---|
| AP, APCBC, APHE | The standard rounds. Those with a filler burst inside |
| APCR, APDS | Tungsten: goes through more, but does less damage inside |
| HEAT | The same penetration at any range. Skirts and mesh weaken it |
| HE | Wrecks tanks with thin armor. On thick armor it can break a track or crack the gun sight, also with a near miss |
| HESH | Slope doesn't help against it. It doesn't come through, but knocks splinters off the inside of the plate |
| Smoke | A cloud nobody can see through, for about half a minute |

A crew can mend a broken track in a minute or two.

### Enemy designs

The enemy builds its tank from the same parts, for a purpose: breakthrough, long-range hunting, flanking, brawling and so on, and fights accordingly. Before the battle you get a scouts' report. Afterwards you see what it really was, and Y copies it to your garage. The enemy remembers the last tank you used and may build something to beat it, more often the longer you keep winning. The rules are in [docs/PARTS_AND_DESIGNS.md](docs/PARTS_AND_DESIGNS.md).

### Tank viewer

Choose TANK VIEWER on the menu to look over each tank in 3D and read about it: overview, history and production, crew positions, armor plate by plate, gun and ammunition, mobility, combat record and matchups against the other tanks. Right stick rotates, left stick or L2/R2 zooms, D-pad left/right changes tank, up/down changes page, A colours the model by armor thickness, Y shows the inside view, X turns the turret, L1/R1 scroll, B goes back. Tank history lives in `data/tank_info.json`.

Damage works like War Thunder: there are no hit points. Each tank has its real internal parts where they sit in that tank: five crewmen, ammunition racks (Sherman wet stowage on the floor, T-34-85 floor boxes and turret bustle rack, Panther sponson and floor racks), fuel tanks (T-34-85 along the sides, others at the back), engine, transmission (front in the Sherman and Panther, rear in the T-34) and the gun breech. After a penetration the game traces the shell's path inside (turned toward the plate by normalization), a cone of armour spall off the back of the plate, and for APHE/APCBC-HE rounds a fused burst about 1.2 m later with fragments and blast. Only what those actually hit is damaged: crew are wounded or killed, ammo can detonate (instant knock-out), fuel can catch fire (the crew fight it or bail out), a destroyed engine or transmission immobilises the tank and a destroyed breech silences the gun. Solid AP and APCR have no burst, so they must hit something vital directly. The crew bails out after three losses.

Gunner controls in detail:

| Control | Thor / gamepad | Keyboard |
|---|---|---|
| Drive and turn | Left stick | W A S D |
| Turret and gun | Right stick | Arrow keys |
| Fire | R2 (or R1) | Space |
| Gun sight zoom (slower aim) | L2 (or L1) | Shift |
| Switch ammo | Y | Q |
| Menu | Start | Esc |

The yellow ◎ marker shows where your shell will land at the current gun angle, with the range. Every hit is logged at the top left with the penetration maths (pen vs effective armor and impact angle).

## Code

- `data/tanks.json`: tank, gun, ammo and model data
- `data/parts.json`: parts and shells for custom tanks, and known tanks as starting points
- `scripts/tank_builder.gd`: turns a list of parts into a tank (fit, weight, speed, points)
- `scripts/custom_models.gd`: outside models for custom tanks
- `scripts/enemy_designer.gd`: the enemy's design bureau
- `scripts/garage.gd`, `scripts/design_store.gd`: garage screen and saved tanks
- `scripts/ballistics.gd`: penetration and ricochet rules
- `scripts/tank.gd`: tank built from armor plates, each a hit zone
- `scripts/shell.gd`: shell flight with gravity and drag, hit resolution
- `scripts/smoke_cloud.gd`: clouds from smoke shells
- `scripts/ai_driver.gd`: AI that closes in, angles its hull, halts and fires
- `scripts/main.gd`: menu, battlefield, controls, camera, HUD
- `scripts/viewer.gd`: tank viewer
- `scripts/tank_interior.gd`: tank interiors (walls, gun, ammunition, stations, dome lights)
- `scripts/crew_models.gd`: crew figures, uniforms and poses
- `docs/PARTS_AND_DESIGNS.md`: custom tank rules, enemy designs and sources
- `docs/STEP1_DATA_AND_BALLISTICS.md`: how hits are decided, plus sources

Tests: `godot --headless --path . -s tests/test_ballistics.gd`
Parts and build rules: `godot --headless --path . -s tests/test_builder.gd`
Every part does something: `godot --headless --path . -s tests/test_effects.gd`
Ammunition: `godot --headless --path . -s tests/test_ammo.gd` (add `-- --list` for the rounds of every gun)
Garage and battle flow: `godot --headless --path . -s tests/garage_smoke.gd`
AI vs AI smoke test: `godot --headless --path . --fixed-fps 60 -- --autoplay` (add `--custom` for two custom designs)
Balance of enemy designs: `godot --headless --path . --fixed-fps 30 -s tests/design_duels.gd`
Android build: `godot --headless --path . --export-debug Android build/tank-sim.apk` (needs Godot 4.3 Android templates and an Android SDK with apksigner).
