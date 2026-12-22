## Renders custom tank designs to /tmp/renders for a look (needs a display, e.g. xvfb-run, and
## the Vulkan mobile renderer): xvfb-run godot --path . --rendering-driver vulkan
## --rendering-method mobile -s tests/custom_shots.gd -- [--sheet=presets|hulls|turrets] [--only=p_tiger1] [--inside]
extends SceneTree

const TankScript := preload("res://scripts/tank.gd")
var cam: Camera3D
var sun: DirectionalLight3D
var tank
var list: Array = []
var i := 0
var wait := 0
var inside := false
var armor := false
var front := false

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/renders")
	var sheet := "presets"
	var only := ""
	var slot := ""  # --slot=glacis: every part of that slot, on the tank given with --only
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="): sheet = a.substr(8)
		if a.begins_with("--only="): only = a.substr(7)
		if a.begins_with("--slot="): slot = a.substr(7)
		if a == "--inside": inside = true
		if a == "--armor": armor = true
		if a == "--front": front = true
	if slot != "":
		for id in TankBuilder.ids(slot):
			var d := TankBuilder.preset(only)
			d[slot] = id
			d["name"] = id
			TankBuilder.repair(d, slot)
			list.append(["%s_%s" % [slot, id], d])
	elif sheet == "random":
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for k in 24:
			var d := EnemyDesigner.design(rng, rng.randf_range(120, 520))
			list.append([d["name"].to_lower().replace(" ", "_").replace("/", "-") + "_%d" % k, d])
	else:
		for p in TankBuilder.presets():
			if only == "" or p["id"] in only.split(","):
				list.append([p["id"], TankBuilder.preset(p["id"])])
	# --part=1/4 draws every fourth tank, so several copies can share the work.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			var p := a.substr(7).split("/")
			var mine := []
			for k in list.size():
				if k % int(p[1]) == int(p[0]) - 1:
					mine.append(list[k])
			list = mine
	var root3d := Node3D.new()
	root.add_child(root3d)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.7, 0.78, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.62, 0.66)
	e.ambient_light_energy = 0.7
	env.environment = e
	root3d.add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -150 if not front else 160, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.0
	if not inside:
		sun.light_cull_mask = 0xFFFFF & ~TankScript.INTERIOR_LAYER
	root3d.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.25)
	ground.material_override = gm
	root3d.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 32
	root3d.add_child(cam)
	current_scene = root3d

func _process(_d: float) -> bool:
	if i >= list.size():
		print("SHOTS DONE")
		quit(0)
		return true
	wait += 1
	if wait == 1:
		if tank:
			tank.free()
		var t0 := Time.get_ticks_msec()
		tank = TankScript.new()
		tank.setup(TankBuilder.register(list[i][1]), 0)
		current_scene.add_child(tank)
		tank.set_physics_process(false)
		if inside:
			tank.build_interior()
			tank.build_crew(true)
			tank.set_cutaway(true)
		if armor:
			tank.set_armor_view(true)
		print("%s built in %d ms" % [list[i][0], Time.get_ticks_msec() - t0])
		var dist := 3.5 + float(tank.model["hull_length"]) * 1.1
		var dir := Vector3(-0.8, 0.42, -0.95) if not front else Vector3(0.9, 0.45, 0.9)
		if inside:
			dir = Vector3(0.8, 1.0, -0.6)
		cam.global_position = Vector3(0, 1.2, -0.4) + dir.normalized() * dist
		cam.look_at(Vector3(0, 1.1, -0.5))
	elif wait == 5:
		var suffix := "_in" if inside else ("_armor" if armor else ("_rear" if front else ""))
		var img := root.get_viewport().get_texture().get_image()
		img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		img.save_jpg("/tmp/renders/c_%s%s.jpg" % [list[i][0], suffix], 0.9)
		i += 1
		wait = 0
	return false
