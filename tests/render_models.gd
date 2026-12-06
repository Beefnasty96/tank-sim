## Renders each tank from a few angles to PNGs in /tmp/renders (needs a display, e.g. xvfb-run).
## godot --path . --rendering-driver opengl3 -s tests/render_models.gd
extends SceneTree

const TankScript := preload("res://scripts/tank.gd")
var cam: Camera3D
var tank
var ids: Array = ["m4a3_75w", "t34_85", "panther_g"]
var views := [["side", Vector3(-12, 1.6, 0)], ["rside", Vector3(11, 3.0, 0.5)], ["rrear34", Vector3(7, 4.5, 8)], ["gunclose", Vector3(3.2, 3.0, -4.2)], ["rsidelo", Vector3(10, 2.2, 3.5)], ["front34", Vector3(-8, 4.5, -9)], ["rear34", Vector3(8, 5, 8)], ["front", Vector3(0, 1.6, -13)], ["top", Vector3(0.01, 16, 0)], ["driver", Vector3.ZERO]]
var step := 0
var wait := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			ids = [a.substr(7)]
	DirAccess.make_dir_recursive_absolute("/tmp/renders")
	var root3d := Node3D.new()
	root.add_child(root3d)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.82, 0.85, 0.88)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.55)
	env.environment = e
	root3d.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -40, 0)
	sun.light_energy = 0.9
	root3d.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.5, 0.48)
	ground.material_override = gm
	root3d.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40
	root3d.add_child(cam)
	current_scene = root3d

func _process(_d: float) -> bool:
	wait += 1
	var ti := step / views.size()
	var vi := step % views.size()
	if ti >= ids.size():
		print("RENDERS DONE")
		return true
	if wait == 1:
		if vi == 0:
			if tank:
				tank.free()
			tank = TankScript.new()
			tank.setup(ids[ti], 0)
			current_scene.add_child(tank)
			tank.set_physics_process(false)
			if "--armor" in OS.get_cmdline_user_args():
				tank.set_armor_view(true)
		var v: Array = views[vi]
		cam.position = v[1] * (1.15 if ids[ti] == "panther_g" else 1.0)
		var tgt := Vector3(0, 2.2, -1.4) if v[0] == "gunclose" else Vector3(0, 1.2, 0)
		cam.look_at(tgt, Vector3.UP if v[0] != "top" else Vector3.FORWARD)
		cam.fov = 40
		cam.near = 0.05
		if v[0] == "driver" and tank.model.has("driver_eye"):
			var e: Array = tank.model["driver_eye"]
			cam.position = Vector3(e[0], e[1], e[2])
			cam.fov = 55
			cam.near = 0.03
			cam.look_at(cam.position + Vector3.FORWARD)
	elif wait == 4:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/%s_%s.png" % [ids[ti], views[vi][0]])
		step += 1
		wait = 0
	return false
