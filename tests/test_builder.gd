## Checks the parts list and the rules in tank_builder.gd: every historical preset must come
## out close to the real tank's weight and speed, every part must work on some tank, and any
## random mix must repair itself into something that fits.
## Run: godot --headless --path . -s tests/test_builder.gd
extends SceneTree

const TB := preload("res://scripts/tank_builder.gd")
var fails := 0
var passes := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		print("  FAIL  ", name, "  ", detail)

func _initialize() -> void:
	print("%d parts" % TB.part_count())
	print("%-26s %6s %6s %5s  %5s %5s  %4s %5s %5s %5s %5s %5s %4s" % ["preset", "real t", "t", "off", "real", "km/h", "hp/t", "turn", "trav", "rel", "pen", "front", "pts"])
	for p in TB.presets():
		var d: Dictionary = p["design"].duplicate()
		d["name"] = p["name"]
		for s in TB.slots():
			if s["kind"] == "part":
				check("%s %s fits" % [p["id"], s["id"]], TB.why_not(d, s["id"], d[s["id"]]) == "", TB.why_not(d, s["id"], d[s["id"]]))
		var a := TB.assemble(d)
		var st: Dictionary = a["stats"]
		var off := (float(a["mass_t"]) / float(p["real_mass_t"]) - 1.0) * 100.0
		print("%-26s %6.1f %6.1f %+4.0f%%  %5.0f %5.0f  %4.1f %5.1f %5.1f %5.1f %5.0f %5.0f %4d  %s" % [p["name"], p["real_mass_t"], a["mass_t"], off,
			p["real_kmh"], a["top_speed_kmh"], st["hp_per_t"], a["hull_traverse_deg_s"], a["turret_traverse_deg_s"], a["gun"]["reload_s"], st["pen_500"], st["front_mm"], st["points"], ", ".join(st["warnings"] + st["problems"])])
		check(p["id"] + " weight within 15%", absf(off) <= 15.0, "%+.0f%%" % off)
		check(p["id"] + " speed within 25%", absf(float(a["top_speed_kmh"]) / float(p["real_kmh"]) - 1.0) <= 0.25, "%.0f vs %.0f km/h" % [a["top_speed_kmh"], p["real_kmh"]])
		check(p["id"] + " can be fielded", st["problems"].is_empty(), str(st["problems"]))
	# Every part fits somewhere, and every gun has shells.
	for s in TB.slots():
		if s["kind"] != "part":
			continue
		for id in TB.ids(s["id"]):
			var ok := false
			for p in TB.presets():
				var d: Dictionary = p["design"].duplicate()
				d["name"] = "x"
				if TB.why_not(d, s["id"], id) == "":
					ok = true
					break
			check("%s %s fits some preset" % [s["id"], id], ok)
			check("%s %s is pre-1960" % [s["id"], id], int(TB.part(s["id"], id)["year"]) < 1960)
	# Random mixes always repair into a tank where every part fits.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 2000:
		var d := {"name": "mix"}
		for s in TB.slots():
			if s["kind"] == "part":
				var l := TB.ids(s["id"])
				d[s["id"]] = l[rng.randi() % l.size()]
			else:
				d[s["id"]] = rng.randf_range(5, 300)
		TB.repair(d)
		for s in TB.slots():
			if s["kind"] == "part":
				check("mix %d %s" % [i, s["id"]], TB.why_not(d, s["id"], d[s["id"]]) == "", TB.why_not(d, s["id"], d[s["id"]]))
		var a := TB.assemble(d)
		check("mix %d sane" % i, a["mass_t"] > 5.0 and a["mass_t"] < 260.0 and a["top_speed_kmh"] >= 4.0 and a["stats"]["points"] > 0)
	print("%d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
