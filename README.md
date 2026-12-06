# Tank Sim (pre-1960)

A 3D tank battle simulator for the AYN Thor (Android), built with Godot 4.3. Tanks designed before 1960, with realistic armor penetration, slope, ricochet and shell drop.

## Download

Get the newest APK from [Releases](https://github.com/Beefnasty96/tank-sim/releases). Open the page on the Thor, download the `.apk` under the latest release and install it. New versions install over old ones.

Every push to `main` builds the APK in GitHub Actions. Bumping `version/name` in `export_presets.cfg` (for example to `0.4`) publishes it as release `v0.4`. `android/debug.keystore` is a debug-only signing key (password `android`) kept in the repo so every build has the same signature.

## Playing

Pick your tank, your crew role and the enemy on the menu (D-pad, A to confirm), then fight one AI tank about 1.2 km away. Each tank has a crew of five (commander, gunner, loader, driver, radio operator). You crew one station and the AI crews the rest. If you are wounded, a crewmate takes your seat and you carry on as them.

| Role | What you do |
|---|---|
| Gunner | Right stick aims, R2 fires, L2 gun sight, Y asks the loader for other ammo. The AI drives and loads. |
| Driver | Left stick drives. L2 switches between the outside view and the driver's vision port (armoured glass slit with speedometer, throttle and compass); right stick turns the periscope. Halt when the commander calls "short halt" so the gunner can shoot. |
| Loader | Press the buttons shown (A, X, B) to load each round. D-pad left/right picks the next round. |
| Commander | Right stick looks around, L2 binoculars, R2 points out the target to the gunner. D-pad up/down/left/right orders advance, reverse, turn 45°. A halts, B angles the hull. |

### Tank viewer

Choose TANK VIEWER on the menu to look over each tank in 3D and read about it: overview, history and production, crew positions, armor plate by plate, gun and ammunition, mobility, combat record and matchups against the other tanks. Right stick rotates, left stick or L2/R2 zooms, D-pad left/right changes tank, up/down changes page, A colours the model by armor thickness, X turns the turret, L1/R1 scroll, B goes back. Tank history lives in `data/tank_info.json`.

Penetrating hits can wound crew near the hit. A missing loader slows reloads, a missing driver leaves the radio operator driving, and the crew bails out after three casualties.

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
- `scripts/ballistics.gd`: penetration and ricochet rules
- `scripts/tank.gd`: tank built from armor plates, each a hit zone
- `scripts/shell.gd`: shell flight with gravity and drag, hit resolution
- `scripts/ai_driver.gd`: AI that closes in, angles its hull, halts and fires
- `scripts/main.gd`: menu, battlefield, controls, camera, HUD
- `scripts/viewer.gd`: tank viewer
- `docs/STEP1_DATA_AND_BALLISTICS.md`: how hits are decided, plus sources

Tests: `godot --headless --path . -s tests/test_ballistics.gd`
AI vs AI smoke test: `godot --headless --path . --fixed-fps 60 -- --autoplay`
Android build: `godot --headless --path . --export-debug Android build/tank-sim.apk` (needs Godot 4.3 Android templates and an Android SDK with apksigner).
