## Run: godot --headless --path . -s tests/test_ballistics.gd
extends SceneTree

const DB := preload("res://scripts/tank_db.gd")
const B := preload("res://scripts/ballistics.gd")

var failures := 0
var passes := 0

func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passes += 1
		print("  PASS  ", name, "  ", detail)
	else:
		failures += 1
		print("  FAIL  ", name, "  ", detail)

func shot(ammo_id: String, tank_id: String, zone: String, range_m: float, yaw: float = 0.0) -> Dictionary:
	var ammo := DB.ammo(ammo_id)
	var plate := DB.armor(tank_id, zone)
	var obl := B.compound_obliquity(float(plate["angle_deg"]), yaw)
	# Fixed rolls: no random ricochet unless certain, average penetration.
	return B.resolve_hit(ammo, range_m, float(plate["thickness_mm"]), obl, 0.999, 0.5)

func expect(name: String, ammo_id: String, tank_id: String, zone: String, range_m: float,
		want: int, yaw: float = 0.0) -> void:
	var r := shot(ammo_id, tank_id, zone, range_m, yaw)
	check(name, r["result"] == want, "%s: pen %.0f vs eff %.0f mm at %.0f deg -> %s" % [
		ammo_id, r["penetration_mm"], r["effective_mm"], r["obliquity_deg"], B.result_name(r["result"])])

func _init() -> void:
	var P := B.Result.PENETRATION
	var N := B.Result.NO_PENETRATION
	var R := B.Result.RICOCHET

	print("Math basics")
	var ap := DB.ammo("m61_apcbc")
	check("interpolation midpoint", is_equal_approx(B.penetration_at(ap, 750.0), 77.0))
	check("clamp below first range", is_equal_approx(B.penetration_at(ap, 0.0), 88.0))
	check("extrapolates past table", B.penetration_at(ap, 2500.0) < 59.0)
	check("square hit obliquity 0", is_zero_approx(B.obliquity(Vector3.FORWARD, Vector3.BACK)))
	check("45 deg obliquity", is_equal_approx(B.obliquity(Vector3(1, 0, -1), Vector3.BACK), 45.0))
	check("compound angle grows with yaw", B.compound_obliquity(55, 30) > 55.0)
	check("flat plate effective = thickness", is_equal_approx(B.effective_thickness(ap, 50, 0), 50.0))
	check("overmatch: 75 mm vs 20 mm roof", B.is_overmatch(ap, 20) and B.ricochet_chance(ap, 20, 80) == 0.0)
	check("ricochet certain at 85 deg", B.ricochet_chance(ap, 80, 85) == 1.0)
	check("speed drops with range", B.velocity_at(ap, 1000) < 618.0)

	print("\nHistorical sanity checks")
	# Sherman 75 mm could not get through the Panther's glacis even point blank.
	expect("Sherman vs Panther glacis, 100 m", "m61_apcbc", "panther_g", "hull_front_upper", 100, N)
	# ...or its mantlet/turret front.
	expect("Sherman vs Panther turret front, 100 m", "m61_apcbc", "panther_g", "turret_front", 100, N)
	# But it could kill a Panther from the side at normal combat ranges.
	expect("Sherman vs Panther side, 1000 m", "m61_apcbc", "panther_g", "hull_side_upper", 1000, P)
	# Panther's long 75 went through a Sherman's front at long range.
	expect("Panther vs Sherman glacis, 1500 m", "pzgr39_42_apcbc", "m4a3_75w", "hull_front_upper", 1500, P)
	expect("Panther vs T-34-85 turret, 2000 m", "pzgr39_42_apcbc", "t34_85", "turret_front", 2000, P)
	# Soviet trials: 85 mm APHE did not pen the Panther glacis.
	expect("T-34-85 APHE vs Panther glacis, 100 m", "br365k_aphe", "panther_g", "hull_front_upper", 100, N)
	# 85 mm could pen the Panther turret front at shorter range.
	expect("T-34-85 vs Panther turret front, 500 m", "br365k_aphe", "panther_g", "turret_front", 500, P)
	expect("T-34-85 vs Panther side, 1500 m", "br365k_aphe", "panther_g", "hull_side_upper", 1500, P)
	expect("T-34-85 vs Sherman glacis, 1000 m", "br365k_aphe", "m4a3_75w", "hull_front_upper", 1000, P)
	# The T-34's 60 deg glacis shrugged off the 75 mm M3 at range.
	expect("Sherman vs T-34-85 glacis, 1000 m", "m61_apcbc", "t34_85", "hull_front_upper", 1000, N)
	expect("Sherman vs T-34-85 turret, 500 m", "m61_apcbc", "t34_85", "turret_front", 500, N)
	expect("Sherman vs T-34-85 side (lower), 1000 m", "m61_apcbc", "t34_85", "hull_side_lower", 1000, P)
	# Angling the hull makes armor much harder to beat, and steep enough angles bounce shells.
	expect("Sherman glacis angled 30 deg vs Panther, 2000 m", "pzgr39_42_apcbc", "m4a3_75w", "hull_front_upper", 2000, N, 30)
	expect("Sherman glacis square-on vs Panther, 2000 m", "pzgr39_42_apcbc", "m4a3_75w", "hull_front_upper", 2000, P, 0)
	expect("Panther glacis angled 70 deg vs Sherman", "m61_apcbc", "panther_g", "hull_front_upper", 500, R, 70)

	print("\nMax penetration range (m), front plates, 0 deg yaw")
	var ammo_ids := ["m61_apcbc", "m72_ap", "br365k_aphe", "br365p_apcr", "pzgr39_42_apcbc", "pzgr40_42_apcr"]
	for tid in DB.tank_ids():
		for zone in ["hull_front_upper", "turret_front", "hull_side_upper"]:
			var plate := DB.armor(tid, zone)
			var line := "  %-10s %-17s" % [tid, zone]
			for aid in ammo_ids:
				var a := DB.ammo(aid)
				line += " %s=%4d" % [aid.get_slice("_", 0), int(B.max_penetration_range(a, plate["thickness_mm"], plate["angle_deg"]))]
			print(line)

	print("\n%d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)
