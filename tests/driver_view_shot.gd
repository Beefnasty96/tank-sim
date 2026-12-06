## Starts a battle as the driver, switches to the vision port, drives 3 s and saves a
## screenshot per tank to /tmp/renders/driver_view_<id>.png (needs xvfb).
extends SceneTree

var main
var frames := 0
var ti := 0
var ids := ["m4a3_75w", "t34_85", "panther_g"]

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.pick_player = main.tank_ids.find(ids[ti])
		main.pick_role = main.ROLE_CHOICES.find("driver")
		main._start_battle()
		main.driver_view = true
		Input.action_press("drive_fwd")
	elif frames == 200:
		root.get_viewport().get_texture().get_image().save_png("/tmp/renders/driver_view_%s.png" % ids[ti])
		Input.action_release("drive_fwd")
		ti += 1
		frames = 2
		if ti >= ids.size():
			print("DRIVER SHOTS DONE")
			quit(0)
	return false
