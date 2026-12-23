## Checks the choice of rounds: every gun has some, and high explosive, squash head and smoke
## do in battle what they are for.
## godot --headless --path . -s tests/test_ammo.gd [-- --list]   (--list prints every gun's rounds)
## With --shots (under xvfb, Vulkan mobile renderer) it also saves pictures of the smoke.
extends SceneTree

var passed := 0
var failed := 0
var main

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_guns()
	_plates()
	await _battle()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _guns() -> void:
	var by_type := {}
	for id in TankDB.data()["ammo"]:
		var a := TankDB.ammo(id)
		by_type[a["type"]] = int(by_type.get(a["type"], 0)) + 1
		check(TankDB.AMMO_USE.has(a["type"]), "%s: type %s is explained" % [id, a["type"]])
		check(a.has("smoke_radius_m") == (a["type"] == "SMOKE"), id + ": smoke rounds have a cloud size")
		if a["type"] in ["HE", "HESH"]:
			check(float(a.get("filler_tnt_g", 0)) > 0.0, id + ": has explosive in it")
	print("Rounds by type: ", by_type)
	for id in TankBuilder.ids("gun"):
		var g := TankBuilder.part("gun", id)
		var kinds: Array = g["ammo"].map(func(x: String) -> String: return TankDB.ammo(x)["type"])
		check(g["ammo"].size() >= 2, id + ": at least two rounds")
		check("HE" in kinds or "HESH" in kinds, id + ": has a high-explosive or squash-head round")
		check(kinds[0] != "HE" and kinds[0] != "SMOKE", id + ": starts with a round that goes through armor")
		for x in g["ammo"]:
			check(absf(float(TankDB.ammo(x)["caliber_mm"]) - float(g["caliber_mm"])) <= 2.0, "%s: %s fits the barrel" % [id, x])
		if "--list" in OS.get_cmdline_user_args():
			print("%s: %s" % [g["name"], ", ".join(g["ammo"].map(func(x: String) -> String: return TankDB.ammo(x)["name"]))])

func _plates() -> void:
	var hesh := TankDB.ammo("l35_105")
	var ap := TankDB.ammo("m72_ap")
	check(is_equal_approx(Ballistics.effective_thickness(hesh, 100.0, 60.0), 100.0), "slope doesn't help against squash head")
	check(Ballistics.effective_thickness(ap, 100.0, 60.0) > 180.0, "slope helps against solid shot")
	check(Ballistics.plate_mm(hesh, {"thickness_mm": 80.0, "heat_mm": 60.0}) > 130.0, "skirts help against squash head")
	var hot := TankDB.ammo(TankDB.tuned("m48_75", 1.1, 1.0))
	check(is_equal_approx(Ballistics.penetration_at(hot, 500), Ballistics.penetration_at(TankDB.ammo("m48_75"), 500)), "a faster HE shell does not go through more")

func _battle() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main.player_id = "m4a3_75w"
	main.enemy_id = "panther_g"
	main.autoplay = not ("--shots" in OS.get_cmdline_user_args())
	main._fight()
	for ai in main.ais:
		ai.do_drive = false
		ai.do_gun = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var e = main.enemy
	var he: Dictionary = TankDB.ammo("m48_75")
	var tracks := 0
	var high := 0
	for i in 400:
		e.immobilized = false
		e.track_broken = false
		e.blast(e.to_global(Vector3(float(e.model["hull_width"]) * 0.5, 0.6, 0.0)), 0.666, "hull_side_lower", rng)
		tracks += int(e.track_broken)
		e.immobilized = false
		e.track_broken = false
		e.blast(e.to_global(Vector3(0, 2.4, -1.5)), 0.666, "turret_front", rng)
		high += int(e.track_broken)
	check(tracks > 160, "HE at the tracks often breaks one (%d of 400)" % tracks)
	check(high < 40, "HE on the turret rarely does (%d of 400)" % high)
	check(e.sight_damaged, "HE on the turret front cracks the sight sooner or later")
	check(e.status_text().contains("sight"), "the crew reports the sight")
	# A broken track is mended and the tank drives at full speed again.
	e.immobilized = true
	e.track_broken = true
	for i in 200:
		e._field_repair(1.0)
	check(not e.immobilized and not e.track_broken and not e.limping, "the crew mends a broken track")
	# HE that breaks through a thin plate bursts inside, squash head only throws splinters.
	var r: Dictionary = e.dm.penetrate(e.to_global(Vector3(1.4, 1.5, 0.3)), -e.global_transform.basis.x, e.global_transform.basis.x, he, 3.0, 8.0, 0.0, rng)
	check(r["burst"] != null and r["rays"].size() > 30, "HE through a thin plate bursts inside")
	r = e.dm.penetrate(e.to_global(Vector3(1.4, 1.5, 0.3)), -e.global_transform.basis.x, e.global_transform.basis.x, TankDB.ammo("l35_105"), 40.0, 60.0, 40.0, rng)
	check(r["burst"] == null and r["rays"].size() >= 20, "squash head throws splinters without coming through")
	# Smoke hides the enemy, then clears.
	var ai = main.ais[1]
	var a: Vector3 = main.player.global_position + Vector3.UP * 3.0
	var b: Vector3 = e.global_position + Vector3.UP * 3.0
	var clear_before: bool = ai._line_of_sight(a, a + (b - a) * 0.05)
	var cloud := SmokeCloud.new()
	main.player.get_parent().add_child(cloud)
	cloud.start(a + (b - a) * 0.03 - Vector3.UP * 3.0, 9.0)
	for i in 5:
		await physics_frame
	check(clear_before and not ai._line_of_sight(a, a + (b - a) * 0.05), "nobody sees through smoke")
	check(not ai._line_of_sight(cloud.global_position + Vector3.UP * 2.0, a), "nor out of it")
	if "--shots" in OS.get_cmdline_user_args():
		main._assign_role("commander", true)
		main.player.hatch_open = true
		main.free_look_yaw = atan2(-(b - a).x, -(b - a).z)
		for i in 5:
			await process_frame
		cloud.queue_free()
		for k in [[0.0, "clear"], [1.0, "young"], [8.0, "full"], [31.5, "thin"]]:
			var c := SmokeCloud.new()
			if k[0] > 0.0:
				main.player.get_parent().add_child(c)
				c.start(a + (b - a).normalized() * 60.0 - Vector3.UP * 3.0, 9.0)
				c.age = k[0]
			await create_timer(1.0).timeout
			root.get_viewport().get_texture().get_image().save_jpg("/tmp/renders/smoke_%s.jpg" % k[1], 0.9)
			c.free()
		return
	cloud.age = SmokeCloud.GROW + SmokeCloud.HOLD + SmokeCloud.FADE * 0.6
	for i in 3:
		await physics_frame
	check(ai._line_of_sight(a, a + (b - a) * 0.05), "the smoke clears")
