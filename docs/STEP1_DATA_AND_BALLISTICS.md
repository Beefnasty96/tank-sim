# Step 1: Tank data and ballistics

This step gives the game its "realism core": accurate-enough numbers for three 1944 tanks and the rules that decide whether a shell goes through, stops, or bounces.

## What's in the project

| File | What it does |
|---|---|
| `project.godot` | Godot 4 project, mobile renderer (suits the AYN Thor) |
| `data/tanks.json` | Armor, mobility, guns and ammo for the M4A3 (75)W Sherman, T-34-85 and Panther Ausf. G |
| `scripts/tank_db.gd` | Loads the JSON (`TankDB.tank("panther_g")`, `TankDB.ammo("m61_apcbc")`) |
| `scripts/ballistics.gd` | Impact angle, effective armor, ricochet and penetration rules |
| `tests/test_ballistics.gd` | 25 checks, including 16 historical "did this shot work in 1944?" cases |

Run the tests: `godot --headless --path . -s tests/test_ballistics.gd` (all 25 pass on Godot 4.3).

## How a hit is decided

1. **Impact angle**: the angle between the shell's path and the armor face. In the 3D game this comes from the actual surface hit, so angling your hull matters automatically.
2. **Normalization**: capped shells "bite" and turn a few degrees into the plate (4° for APCBC, 2° for Soviet APHE, 0° for APCR).
3. **Effective thickness** = thickness / cos(angle)^k. `k` is above 1 because real sloped armor works better than simple geometry suggests, and worse against some shell types: 1.15 for APCBC, 1.3 for blunt-nosed APHE, 1.5 for APCR.
4. **Ricochet**: chance rises from 0 to 100% between about 62–68° and 72–78° depending on shell type.
5. **Overmatch**: if the shell is 3× wider than the plate (for example a 75 mm shell on 20 mm roof armor), it can't bounce and slope barely helps.
6. **Penetration**: interpolated from the range table, with ±5% random spread. Penetrates if it beats the effective thickness.

## Max penetration range (metres), level shot from straight ahead

```
Max penetration range (m), front plates, 0 deg yaw
  m4a3_75w   hull_front_upper  m61=   0 m72= 475 br365k=1175 br365p=1100 pzgr39=2525 pzgr40=2175
  m4a3_75w   turret_front      m61= 200 m72= 650 br365k=1500 br365p=1400 pzgr39=2750 pzgr40=2525
  m4a3_75w   hull_side_upper   m61=3000 m72=2575 br365k=3000 br365p=2525 pzgr39=3000 pzgr40=3000
  t34_85     hull_front_upper  m61= 100 m72= 550 br365k=1100 br365p= 900 pzgr39=2675 pzgr40=1875
  t34_85     turret_front      m61=   0 m72= 550 br365k=1500 br365p=1500 pzgr39=2575 pzgr40=2625
  t34_85     hull_side_upper   m61=2125 m72=1675 br365k=2600 br365p=1950 pzgr39=3000 pzgr40=3000
  panther_g  hull_front_upper  m61=   0 m72=   0 br365k=   0 br365p= 200 pzgr39= 725 pzgr40= 775
  panther_g  turret_front      m61=   0 m72=   0 br365k= 850 br365p=1100 pzgr39=1625 pzgr40=2175
  panther_g  hull_side_upper   m61=2200 m72=1725 br365k=2700 br365p=2050 pzgr39=3000 pzgr40=3000

```

0 means it can't get through even point blank; 3000 means at any normal range. This matches the history: Shermans had to flank Panthers, the Panther's long 75 outranged everything, and the T-34-85 could hurt a Panther's turret but not its glacis.

## Sources, and which numbers are estimates

- **Panther KwK 42 penetration**: 1947 French test data at 30° ([Wikipedia: 7.5 cm KwK 42](https://en.wikipedia.org/wiki/7.5_cm_KwK_42)), converted to 0° by dividing by cos 30°.
- **Sherman M3 gun M61/M72**: US 0° estimates ([Wikipedia: 75 mm gun M2–M6](https://en.wikipedia.org/wiki/75_mm_Gun_(US))).
- **T-34-85 BR-365K**: game-wiki values ([War Thunder wiki: T-34-85](https://old-wiki.warthunder.com/T-34-85)). Reasonable but not from a primary source.
- **Armor**: Sherman from [Wikipedia: M4 Sherman](https://en.wikipedia.org/wiki/M4A3E2); Panther from [History of War](https://www.historyofwar.org/articles/weapons_panther_ausf_G.html) and [War Thunder wiki](https://old-wiki.warthunder.com/Panther_G); T-34-85 from the War Thunder wiki.
- **Estimates I filled in** (good enough to play, worth refining later): BR-365P APCR penetration table, Sherman lower front plate (really a rounded casting), turret traverse and reload times, Panther and T-34 turret side angles, the `k` exponents, ricochet angles and drag.

All of these live in `data/tanks.json`, so tuning is a matter of editing numbers, not code.

## Not in Step 1 (comes in Step 2)

What happens after a penetration (crew, ammo, engine hits, knock-outs), 3D models with per-plate hit zones, and shell flight with gravity.
