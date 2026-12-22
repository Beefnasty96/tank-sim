## Fakes three hits on the enemy (penetration, ricochet, non-penetration) and saves the
## x-ray hit camera to /tmp/renders/hitcam_<n>.png (needs xvfb; add --fixed-fps 60 on a slow machine).
extends SceneTree

var main
var frames := 0
var n := 0

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func _hit(kind: int) -> Dictionary:
	var e = main.enemy
	var zones := ["hull_side_upper", "hull_front_upper", "turret_front"]
	var pts := [Vector3(1.4, 1.5, 0.3), Vector3(0.3, 1.5, -2.6), Vector3(0.2, 2.3, -1.2)]
	var dirs := [Vector3(-1, -0.05, 0.2).normalized(), Vector3(0.1, -0.05, 1).normalized(), Vector3(0.15, -0.03, 1).normalized()]
	var info := {"shooter": main.player, "target": e, "zone": zones[kind], "range_m": 850.0,
		"thickness_mm": 50.0, "ammo": "PzGr. 39/42 APCBC-HE", "penetration_mm": 140.0, "effective_mm": 62.0,
		"obliquity_deg": 34.0, "hit_local": pts[kind], "dir_local": dirs[kind], "normal_local": -dirs[kind],
		"turret_yaw": 0.3, "gun_pitch": 0.0, "crew_before": {"commander": true, "gunner": true, "loader": true, "driver": true, "radio": false},
		"hurt_roles": ["driver", "loader"] if kind == 0 else [], "damage": "ammo detonation, crew hit: driver, loader" if kind == 0 else ""}
	info["result"] = [Ballistics.Result.PENETRATION, Ballistics.Result.RICOCHET, Ballistics.Result.NO_PENETRATION][kind]
	if kind == 1:
		info["bounce_local"] = Vector3(0.1, 0.6, -0.8).normalized()
	if kind == 0:  # a real penetration through the damage model
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var gp: Vector3 = e.to_global(pts[0])
		var gd: Vector3 = e.global_transform.basis * dirs[0]
		var pr: Dictionary = e.penetrate(gp, gd, -gd, TankDB.ammo("br365k_aphe"), 40.0, 50.0, 30.0, rng)
		info["damage"] = pr["note"]
		var rays := []
		for ray in pr["rays"]:
			rays.append([e.to_local(ray[0]), e.to_local(ray[1]), ray[2]])
		info["rays_local"] = rays
		info["burst_local"] = e.to_local(pr["burst"]) if pr["burst"] != null else null
		info["modules"] = pr["modules"]
		info["ammo"] = "BR-365K APHE"
	return info

func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.pick_player = main.tank_ids.find("m4a3_75w")
		main.pick_enemy = main.tank_ids.find("panther_g")
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--target="):  # a known tank built from parts, such as p_tiger2
				main.designs = [TankBuilder.preset(a.substr(9))]
				main.pick_enemy = main.tank_ids.size()
		main.pick_role = main.ROLE_CHOICES.find("gunner")
		main._start_battle()
	if frames == 10 + n * 120:
		main.hit_cam.show_hit(_hit(n), true)
	if frames == 100 + n * 120:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/hitcam_%d.png" % n)
		n += 1
		if n >= 3:
			print("HITCAM SHOTS DONE")
			quit(0)
	return false
