## Plays a few seconds in each crew role and saves what the player sees to
## /tmp/renders/view_<role>.png (needs xvfb; add --fixed-fps 60 on a slow machine). Commander also gets a binoculars shot, and
## a few stations are also shot looking round inside the tank.
extends SceneTree

var main
var frames := 0
var i := 0
var shots := [["driver", false, ""], ["gunner", false, ""], ["gunner", true, ""], ["loader", false, ""], ["commander", false, ""], ["commander", false, "open"], ["commander", true, "open"], ["loader", false, "inside"], ["commander", false, "inside"], ["driver", false, "inside"], ["gunner", false, "inside"]]
var tank_id := "panther_g"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tank="):
			tank_id = a.substr(7)
		if a.begins_with("--from="):  # skip the first shots
			i = int(a.substr(7))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func _process(_d: float) -> bool:
	frames += 1
	var role: String = shots[i][0]
	if frames == 3:
		Input.action_release("zoom")
		main.pick_player = main.tank_ids.find(tank_id)
		if main.pick_player < 0:  # one of the known tanks built from parts, such as p_tiger2
			main.designs = [TankBuilder.preset(tank_id)]
			main.pick_player = main.tank_ids.size()
		main.pick_enemy = main.tank_ids.find("m4a3_75w")
		main.pick_role = main.ROLE_CHOICES.find(role)
		main._start_battle()
		# Face the enemy so there is something to look at.
		var to_e: Vector3 = main.enemy.global_position - main.player.global_position
		main.player.rotation.y = atan2(-to_e.x, -to_e.z)
		main.player.turret.rotation.y = 0.0
		if shots[i][2] == "open":
			main.player.hatch_open = true
		if shots[i][2] == "inside":
			main.inside_look = true
			main.inside_yaw = {"loader": 0.6, "commander": 0.5, "driver": 2.5, "gunner": 2.6}[role]
			main.inside_pitch = -0.35
		if shots[i][1]:
			Input.action_press("zoom")
	elif frames == 150:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/view_%s%s%s.png" % [role, "_" + shots[i][2] if shots[i][2] != "" else "", "_zoom" if shots[i][1] else ""])
		i += 1
		frames = 2
		if i >= shots.size():
			Input.action_release("zoom")
			print("CREW VIEW SHOTS DONE")
			quit(0)
	return false
