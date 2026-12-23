## Renders the interiors and crew to /tmp/renders/interior_*.png (needs a display, e.g. xvfb-run):
## a cutaway from above, the outside (to check nothing pokes through), and the view from
## each crew seat looking round inside.
## godot --path . --rendering-driver opengl3 -s tests/interior_shots.gd [-- --only=t34_85]
extends SceneTree

const TankScript := preload("res://scripts/tank.gd")
const CM := preload("res://scripts/crew_models.gd")
var cam: Camera3D
var sun: DirectionalLight3D
var tank
var ids: Array = ["m4a3_75w", "t34_85", "panther_g"]
# [name, mode, camera pos or role, look target or yaw/pitch]
var views := [
	["cut34", "cut", Vector3(5.5, 6.5, 5.0), Vector3(0, 1.0, -0.4)],
	["cutside", "cut", Vector3(-7.5, 4.5, 0.0), Vector3(0, 1.0, -0.4)],
	["cutfront", "cut", Vector3(-1.5, 5.5, -6.5), Vector3(0, 1.0, -0.6)],
	["out34", "out", Vector3(-7, 4.5, -8), Vector3(0, 1.3, 0)],
	["outrear", "out", Vector3(6, 4.0, 8), Vector3(0, 1.3, 0)],
	["in_loader_breech", "in", "loader", Vector2(0.0, -0.15)],
	["in_loader_back", "in", "loader", Vector2(2.6, -0.3)],
	["in_gunner", "in", "gunner", Vector2(0.0, -0.1)],
	["in_commander", "in", "commander", Vector2(0.4, -0.45)],
	["in_driver", "in", "driver", Vector2(-0.3, -0.45)],
	["in_driver_back", "in", "driver", Vector2(2.4, -0.05)],
	["in_radio", "in", "radio", Vector2(-0.6, -0.2)],
]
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
	e.background_color = Color(0.7, 0.78, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.5, 0.5)
	e.ambient_light_energy = 0.6
	env.environment = e
	root3d.add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.light_cull_mask = 0xFFFFF & ~TankScript.INTERIOR_LAYER
	root3d.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.25)
	ground.material_override = gm
	root3d.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.03
	root3d.add_child(cam)
	current_scene = root3d

func _process(_d: float) -> bool:
	wait += 1
	var ti := step / views.size()
	var vi := step % views.size()
	if ti >= ids.size():
		_lineup()
		return false
	var v: Array = views[vi]
	if wait == 1:
		if vi == 0:
			if tank:
				tank.free()
			tank = TankScript.new()
			tank.setup(ids[ti], 0)
			current_scene.add_child(tank)
			tank.set_physics_process(false)
			tank.build_interior()
			tank.build_crew(true)
			tank.turret.rotation.y = 0.0
		tank.hatch_open = v[1] != "in"
		tank.hidden_role = ""
		sun.light_cull_mask = 0xFFFFF if v[1] == "cut" else 0xFFFFF & ~TankScript.INTERIOR_LAYER
		tank.set_exterior_mode("shadow" if v[1] == "in" else "normal")
		if v[1] == "cut":
			tank.set_cutaway(true)
			cam.fov = 40
			cam.cull_mask = 0xFFFFF
			cam.global_position = v[2]
			cam.look_at(v[3])
		elif v[1] == "out":
			tank.set_cutaway(false)
			cam.fov = 40
			cam.cull_mask = 0xFFFFF
			cam.global_position = v[2]
			cam.look_at(v[3])
		else:
			tank.set_cutaway(false)
			var role: String = v[2]
			tank.hidden_role = role
			var frame: Node3D = tank if role in ["driver", "radio"] else tank.turret
			var eye: Vector3 = tank.inside_eye(role)
			var yp: Vector2 = v[3]
			var local := Vector3(-sin(yp.x), 0, -cos(yp.x))
			local = local.rotated(local.cross(Vector3.UP).normalized(), yp.y)
			cam.fov = 75
			cam.cull_mask = 0xFFFFF
			cam.global_position = eye
			cam.look_at(eye + frame.global_transform.basis * local)
	elif wait == 6:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/interior_%s_%s.png" % [ids[ti], v[0]])
		step += 1
		wait = 0
	return false

var lineup_done := 0
func _lineup() -> void:
	lineup_done += 1
	if lineup_done == 1:
		if tank:
			tank.free()
			tank = null
		var x := -1.4
		for n in ["USA", "USSR", "Germany"]:
			var f := CM.build(n, false, "rest", 1.61)
			f.position = Vector3(x, 1.61, 0)
			current_scene.add_child(f)
			var f2 := CM.build(n, true, "levers", 1.25)
			f2.position = Vector3(x + 0.55, 1.25, 0)
			current_scene.add_child(f2)
			x += 1.3
		cam.fov = 35
		cam.global_position = Vector3(0.3, 1.5, -4.2)
		cam.look_at(Vector3(0.3, 0.95, 0))
	elif lineup_done == 6:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/interior_crew_lineup.png")
		cam.fov = 22
		cam.global_position = Vector3(0.3, 1.75, -2.6)
		cam.look_at(Vector3(0.3, 1.5, 0))
	elif lineup_done == 12:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/interior_crew_heads.png")
		print("INTERIOR SHOTS DONE")
		quit(0)
