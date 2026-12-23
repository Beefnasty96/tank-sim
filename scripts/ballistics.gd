## Armor penetration, impact angle and ricochet rules.
## All angles are in degrees measured from the plate's normal (0 = square-on hit).
## Armor "angle_deg" in tanks.json is from vertical, which equals obliquity for a level shot
## from straight ahead. In the 3D game the real obliquity comes from the hit surface normal.
class_name Ballistics
extends RefCounted

const MAX_OBLIQUITY := 85.0
## How many times thicker than the plate the shell's caliber must be to "overmatch" it:
## the shell can no longer ricochet and slope helps the plate much less.
const OVERMATCH_RATIO := 3.0
## Random spread on penetration, +/- this fraction (real shells and plates vary).
const PENETRATION_SPREAD := 0.05

enum Result { PENETRATION, NO_PENETRATION, RICOCHET }

## Penetration in mm at 0 deg for the given range, linearly interpolated from the table.
static func penetration_at(ammo: Dictionary, range_m: float) -> float:
	var table: Dictionary = ammo["penetration_0deg"]
	var ranges: Array = []
	for k in table.keys():
		ranges.append(float(k))
	ranges.sort()
	if range_m <= ranges[0]:
		return float(table[_key(table, ranges[0])])
	for i in range(1, ranges.size()):
		if range_m <= ranges[i]:
			var r0: float = ranges[i - 1]
			var r1: float = ranges[i]
			var p0 := float(table[_key(table, r0)])
			var p1 := float(table[_key(table, r1)])
			return lerpf(p0, p1, (range_m - r0) / (r1 - r0))
	# Past the last entry: keep the last slope going, never below 10% of the last value.
	var n := ranges.size()
	var ra: float = ranges[n - 2]
	var rb: float = ranges[n - 1]
	var pa := float(table[_key(table, ra)])
	var pb := float(table[_key(table, rb)])
	return maxf(pb + (pb - pa) * (range_m - rb) / (rb - ra), pb * 0.1)

static func _key(table: Dictionary, r: float) -> String:
	for k in table.keys():
		if is_equal_approx(float(k), r):
			return k
	return ""

## Shell speed (m/s) after travelling range_m, using a simple exponential drag model.
static func velocity_at(ammo: Dictionary, range_m: float) -> float:
	return float(ammo["muzzle_velocity_ms"]) * exp(-float(ammo["drag_per_km"]) * range_m / 1000.0)

## Angle in degrees between the shell's flight and the plate normal.
## shell_dir: direction the shell is travelling. surface_normal: outward normal of the hit face.
static func obliquity(shell_dir: Vector3, surface_normal: Vector3) -> float:
	var c := absf(shell_dir.normalized().dot(surface_normal.normalized()))
	return rad_to_deg(acos(clampf(c, 0.0, 1.0)))

## Obliquity used for a level shot from straight ahead at a plate sloped angle_from_vertical,
## with the shooter turned yaw_deg off the plate's facing direction (hull angling).
static func compound_obliquity(angle_from_vertical: float, yaw_deg: float) -> float:
	var s := deg_to_rad(angle_from_vertical)
	var y := deg_to_rad(yaw_deg)
	return rad_to_deg(acos(clampf(cos(s) * cos(y), 0.0, 1.0)))

static func is_overmatch(ammo: Dictionary, thickness_mm: float) -> bool:
	return float(ammo["caliber_mm"]) >= OVERMATCH_RATIO * thickness_mm

## Obliquity after the shell turns into the plate on impact.
static func normalized_obliquity(ammo: Dictionary, obliquity_deg: float, thickness_mm: float) -> float:
	var norm := float(ammo["normalization_deg"])
	if is_overmatch(ammo, thickness_mm):
		norm *= 2.0
	return clampf(obliquity_deg - norm, 0.0, MAX_OBLIQUITY)

## What a plate is worth against this shell before its angle counts, in mm. Steels differ:
## face-hardened plate breaks up plain shot but not capped shells, very hard plate stops
## shells smaller than its own thickness and cracks under bigger ones. Skirts, mesh and
## sandbags only set HEAT off early.
static func plate_mm(ammo: Dictionary, armor: Dictionary) -> float:
	var mm := float(armor["thickness_mm"])
	if armor.has("vs"):
		mm *= float(armor["vs"].get(ammo["type"], 1.0))
	if armor.has("under") or armor.has("over"):
		var ratio := float(ammo["caliber_mm"]) / maxf(float(armor.get("plate_mm", mm)), 1.0)
		if not ammo["type"] in ["HEAT", "HE", "HESH", "SMOKE"]:
			mm *= lerpf(float(armor.get("under", 1.0)), 1.0, clampf((ratio - 0.6) / 0.35, 0.0, 1.0))
			mm *= lerpf(1.0, float(armor.get("over", 1.0)), clampf((ratio - 1.05) / 0.6, 0.0, 1.0))
	if ammo["type"] in ["HEAT", "HESH"]:  # both need to go off against the plate itself
		mm += float(armor.get("heat_mm", 0.0))
	return mm

## Line-of-sight thickness the shell has to get through, in mm.
static func effective_thickness(ammo: Dictionary, thickness_mm: float, obliquity_deg: float) -> float:
	var a := deg_to_rad(normalized_obliquity(ammo, obliquity_deg, thickness_mm))
	var k := float(ammo["slope_exponent"])
	if is_overmatch(ammo, thickness_mm):
		k = 1.0
	return thickness_mm / pow(cos(a), k)

## Chance (0..1) that the shell glances off instead of biting in.
static func ricochet_chance(ammo: Dictionary, thickness_mm: float, obliquity_deg: float) -> float:
	if is_overmatch(ammo, thickness_mm):
		return 0.0
	var start := float(ammo["ricochet_start_deg"])
	var full := float(ammo["ricochet_full_deg"])
	return clampf((obliquity_deg - start) / (full - start), 0.0, 1.0)

## Works out what happens when a shell hits a plate.
## ricochet_roll and spread_roll are random numbers in 0..1 (pass fixed values in tests).
static func resolve_hit(ammo: Dictionary, range_m: float, thickness_mm: float,
		obliquity_deg: float, ricochet_roll: float = 0.5, spread_roll: float = 0.5) -> Dictionary:
	var pen := penetration_at(ammo, range_m) * (1.0 + PENETRATION_SPREAD * (spread_roll * 2.0 - 1.0))
	var eff := effective_thickness(ammo, thickness_mm, obliquity_deg)
	var rico := ricochet_chance(ammo, thickness_mm, obliquity_deg)
	var result: Result
	if ricochet_roll < rico:
		result = Result.RICOCHET
	elif pen >= eff:
		result = Result.PENETRATION
	else:
		result = Result.NO_PENETRATION
	return {
		"result": result,
		"penetration_mm": pen,
		"effective_mm": eff,
		"obliquity_deg": obliquity_deg,
		"ricochet_chance": rico,
		"excess_mm": pen - eff,
	}

static func result_name(r: Result) -> String:
	return ["penetration", "no penetration", "ricochet"][r]

## Furthest range (m) at which the shell still penetrates, or 0 if never. Handy for tuning.
static func max_penetration_range(ammo: Dictionary, thickness_mm: float, obliquity_deg: float) -> float:
	if ricochet_chance(ammo, thickness_mm, obliquity_deg) >= 1.0:
		return 0.0
	var eff := effective_thickness(ammo, thickness_mm, obliquity_deg)
	var r := 0.0
	while r <= 3000.0 and penetration_at(ammo, r) >= eff:
		r += 25.0
	return maxf(r - 25.0, 0.0)
