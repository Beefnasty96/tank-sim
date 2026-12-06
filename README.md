# Tank Sim (pre-1960)

A 3D tank battle simulator for the AYN Thor (Android), built with Godot 4.3. Tanks designed before 1960, with realistic armor penetration, slope and ricochet.

- `data/tanks.json`: tank, gun and ammo data
- `scripts/ballistics.gd`: penetration and ricochet rules
- `docs/STEP1_DATA_AND_BALLISTICS.md`: how hits are decided, plus sources

Run tests: `godot --headless --path . -s tests/test_ballistics.gd`
