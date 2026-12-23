## Every part has to change how the tank works. Puts each part on known tanks and compares the
## numbers a battle uses (weight, armor, angles, speed, loading, spotting and so on, never the
## name or the looks) with every other choice in the same slot. Also checks the steel rules.
## Run: godot --headless --path . -s tests/test_effects.gd
extends SceneTree

const TB := preload("res://scripts/tank_builder.gd")
const BASES := ["p_m4a3", "p_tiger1", "p_t54", "p_e100", "p_stuart", "p_churchill", "p_is3"]
const WORKING := ["mass_t", "engine_hp", "top_speed_kmh", "turret_traverse_deg_s", "hull_traverse_deg_s", "armor", "gun", "sight", "vision",
	"spread_mrad", "move_spread_mrad", "fire_speed_ms", "accel", "elevation_speed", "reverse", "report_error_m", "fire_fighting", "fire_factor",
	"detonation_factor", "spall_factor", "crew_protection", "field_repair", "signature"]
var fails := 0
var passes := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("  FAIL  ", name, "  ", detail)

## What the part does in a battle, as text.
func _works(d: Dictionary) -> String:
	var a := TB.assemble(d)
	var out := {}
	for k in WORKING:
		out[k] = a[k]
	out["layout"] = a["model"]["layout"]
	out["nose"] = [a["model"].get("pike_deg", 0.0), a["model"].get("front_step", 0.0)]  # shape the shells meet
	out["gun"] = a["gun"].duplicate()
	out["gun"].erase("name")
	out["exact_t"] = snappedf(_sum(a["stats"]["weights"]), 0.001)
	return JSON.stringify(out)

func _sum(w: Dictionary) -> float:
	var t := 0.0
	for k in w:
		t += w[k]
	return t

func _initialize() -> void:
	var total := 0
	for s in TB.slots():
		if s["kind"] != "part":
			continue
		var slot: String = s["id"]
		var alone := {}  # parts that no other part in the slot matches, on at least one tank
		for b in BASES:
			var seen := {}
			for id in TB.ids(slot):
				var d := TB.preset(b)
				d[slot] = id
				TB.repair(d, slot)
				var w: String = _works(d) if d[slot] == id else "does not fit " + id
				seen[w] = seen.get(w, []) + [id]
			for w in seen:
				if seen[w].size() == 1 and not w.begins_with("does not fit"):
					alone[seen[w][0]] = true
		for id in TB.ids(slot):
			total += 1
			check("%s %s does something no other choice does" % [slot, id], alone.has(id), TB.describe(slot, id))
			check("%s %s is explained" % [slot, id], TB.describe(slot, id) != "" and TB.part(slot, id)["name"] != "")
	print("%d choices in %d slots, %d parts" % [total, TB.slots().size(), TB.part_count()])

	# Steels: face-hardened plate is worth more against plain shot than against capped shells.
	var plate := {"thickness_mm": 80.0, "plate_mm": 80.0, "angle_deg": 0.0, "vs": TB.part("steel", "krupp")["vs"]}
	var ap := {"type": "AP", "caliber_mm": 75.0}
	var capped := {"type": "APCBC", "caliber_mm": 75.0}
	check("face-hardened plate beats plain shot", Ballistics.plate_mm(ap, plate) > 80.0 and Ballistics.plate_mm(capped, plate) < 80.0)
	var hard := {"thickness_mm": 45.0, "plate_mm": 45.0, "angle_deg": 60.0, "under": 1.1, "over": 0.88}
	check("hard plate stops small shells better", Ballistics.plate_mm({"type": "AP", "caliber_mm": 20.0}, hard) > 49.0)
	check("hard plate cracks under big shells", Ballistics.plate_mm({"type": "AP", "caliber_mm": 88.0}, hard) < 40.0)
	check("same steel, plain rules", is_equal_approx(Ballistics.plate_mm(ap, {"thickness_mm": 50.0}), 50.0))
	# Angles: what the garage says is what the plates in the battle do.
	for b in BASES:
		for id in ["a0", "a30", "a50", "a70"]:
			var d := TB.preset(b)
			d["glacis"] = id
			d["tfront"] = "f30"
			d["sides"] = "s20"
			TB.repair(d, "glacis")
			_check_plates(b + " " + id, d)
	# Shell speed and nose.
	var std := TankDB.ammo("m72_ap")
	var hot := TankDB.ammo(TankDB.tuned("m72_ap", 1.05, 1.0))
	check("faster shell goes through more", Ballistics.penetration_at(hot, 500) > Ballistics.penetration_at(std, 500) * 1.05 and hot["muzzle_velocity_ms"] > std["muzzle_velocity_ms"])
	check("unchanged shell keeps its id", TankDB.tuned("m72_ap", 1.0, 1.0) == "m72_ap")
	print("%d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)

func _check_plates(what: String, d: Dictionary) -> void:
	var t = preload("res://scripts/tank.gd").new()
	t.setup(TB.register(d), 0)
	for p in t.plates:
		var zone: String = p.get_meta("zone")
		if zone in ["hull_front_upper", "turret_front", "hull_side_upper"] and not t.model.has("pike_deg"):
			var n: Vector3 = p.transform.basis.z
			var real := rad_to_deg(asin(clampf(n.y, -1.0, 1.0)))
			check("%s %s angle" % [what, zone], absf(real - float(t.data["armor"][zone]["angle_deg"])) < 3.0 or real < 0.5 and t.data["armor"][zone]["angle_deg"] < 1.0,
				"plate %.0f, sheet %.0f" % [real, t.data["armor"][zone]["angle_deg"]])
	t.free()
