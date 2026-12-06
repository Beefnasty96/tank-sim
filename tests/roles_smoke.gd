## Plays 20 s as each crew role with scripted button presses, and wounds the player's
## crewman to check someone takes over. Run: godot --headless --path . --fixed-fps 60 -s tests/roles_smoke.gd
extends SceneTree

var main
var roles := ["gunner", "driver", "loader", "commander"]
var idx := -1
var t := 0.0
var frames := 0
var shots := 0
var loads := 0
var report := []

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func _next() -> void:
	if idx >= 0:
		report.append("%s: shots=%d loads=%d hull=%d crew_lost=%d you=%s (%s)" % [roles[idx], shots, loads,
			int(main.player.health), main.player.crew_out_count(), main.player.crew[main.role]["name"], main.role])
	idx += 1
	if idx >= roles.size():
		for r in report:
			print(r)
		print("ROLES SMOKE DONE")
		quit(0)
		return
	main.pick_role = main.ROLE_CHOICES.find(roles[idx])
	main._start_battle()
	main.player.fired.connect(func(_x): shots += 1)
	t = 0.0
	shots = 0
	loads = 0

func _tap(action: String) -> void:
	Input.action_press(action)
	create_timer(0.05).timeout.connect(func(): Input.action_release(action))

func _process(delta: float) -> bool:
	frames += 1
	if frames < 3:
		return false
	if idx < 0 or t > 20.0 or main.state != main.State.BATTLE and t > 1.0:
		_next()
		return false
	t += delta
	var r: String = roles[idx]
	if r == "gunner":
		Input.action_press("fire")
	elif r == "driver":
		Input.action_press("drive_fwd") if t < 5.0 else Input.action_release("drive_fwd")
	elif r == "loader":
		var before: float = main.player.reload_left
		if main.loading and main.load_wait <= 0.0 and frames % 20 == 0:
			_tap("btn_" + String(main.load_steps[main.load_step]).to_lower())
		if before > 0.0 and main.player.reload_left <= 0.0:
			loads += 1
	elif r == "commander":
		if is_equal_approx(snappedf(t, 0.5), 1.0):
			var dir: Vector3 = main.enemy.global_position - main.player.global_position
			main.player_ai.designate(dir)
			main.player_ai.give_order(main.AIDriver.Order.ANGLE)
	if t > 10.0 and t - delta <= 10.0:
		# Wound the player's crewman.
		main.player.crew[main.role]["ok"] = false
		main.player.crew_hit.emit(main.player, main.role, main.player.crew[main.role]["name"])
	return false
