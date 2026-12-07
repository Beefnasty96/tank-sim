## Fires many simulated penetrations into each tank from front, side and rear with each
## gun's best round and prints what the internal damage model makes of them.
## Run: godot --headless --path . -s tests/damage_stats.gd
extends SceneTree

const TankScript := preload("res://scripts/tank.gd")

var done := false

func _process(_d: float) -> bool:
	if done:
		return true
	done = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ok := true
	for id in TankDB.tank_ids():
		for shooter in TankDB.tank_ids():
			var ammo := TankDB.ammo(TankDB.tank(shooter)["gun"]["ammo"][0])
			for side in ["front", "side", "rear"]:
				var n := 120
				var ko := 0
				var det := 0
				var fire := 0
				var nothing := 0
				var dead := 0
				for i in n:
					var t = TankScript.new()
					t.setup(id, 1)
					root.add_child(t)
					var md: Dictionary = t.model
					var y := float(md["clearance"]) + rng.randf_range(0.3, float(md["hull_height"]) - 0.1)
					var hit: Vector3
					var dir: Vector3
					var hl := float(md["hull_length"]) * 0.5
					var hw := float(md["hull_width"]) * 0.5 - 0.3
					match side:
						"front":
							hit = Vector3(rng.randf_range(-0.9, 0.9), y, -hl + 0.3)
							dir = Vector3(rng.randf_range(-0.2, 0.2), -0.05, 1).normalized()
						"side":
							hit = Vector3(hw, y, rng.randf_range(-hl + 0.6, hl - 0.6))
							dir = Vector3(-1, -0.05, rng.randf_range(-0.3, 0.3)).normalized()
						_:
							hit = Vector3(rng.randf_range(-0.9, 0.9), y, hl - 0.3)
							dir = Vector3(rng.randf_range(-0.2, 0.2), -0.05, -1).normalized()
					var r: Dictionary = t.penetrate(hit, dir, -dir, ammo, rng.randf_range(5, 60), 60.0, 30.0, rng)
					if not t.alive:
						ko += 1
					var note: String = r["note"]
					if note.find("AMMO") >= 0:
						det += 1
					if note.find("fire") >= 0:
						fire += 1
					if note.find("without hitting") >= 0:
						nothing += 1
					dead += t.crew_out_count()
					t.free()
				print("%-9s <- %-17s %-5s  knocked out %3d%%  ammo det %3d%%  fire %3d%%  nothing hit %3d%%  crew lost/pen %.2f" % [
					id, ammo["name"], side, ko * 100 / n, det * 100 / n, fire * 100 / n, nothing * 100 / n, float(dead) / n])
	print("DAMAGE STATS DONE")
	quit(0)
	return true
