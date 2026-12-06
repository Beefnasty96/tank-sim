# Tank Sim (pre-1960)

A 3D tank battle simulator for the AYN Thor (Android), built with Godot 4.3. Tanks designed before 1960, with realistic armor penetration, slope, ricochet and shell drop.

## Playing (v0.2 test build)

Pick your tank and the enemy's on the menu (D-pad, A to confirm), then fight one AI tank about 1.2 km away.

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
- `docs/STEP1_DATA_AND_BALLISTICS.md`: how hits are decided, plus sources

Tests: `godot --headless --path . -s tests/test_ballistics.gd`
AI vs AI smoke test: `godot --headless --path . --fixed-fps 60 -- --autoplay`
Android build: `godot --headless --path . --export-debug Android build/tank-sim.apk` (needs Godot 4.3 Android templates and an Android SDK with apksigner).
