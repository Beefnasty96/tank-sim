## Lets two design bureaus fight each other over and over with AI crews, to see whether equal
## points really means an even fight. Run headless, several copies at once for more battles:
## godot --headless --path . --fixed-fps 30 -s tests/design_duels.gd -- [--seconds=50] [--strength=1.0] [--stock]
## --strength: side B's points compared with side A's. --stock: side A drives historical tanks.
extends SceneTree

const Main := preload("res://scripts/main.gd")
var main
var seconds := 50.0
var strength := 1.0
var stock := false
var started := 0
var rng := RandomNumberGenerator.new()
var doc_a := ""
var doc_b := ""
var points := 0.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="): seconds = float(a.substr(10))
		if a.begins_with("--strength="): strength = float(a.substr(11))
		if a == "--stock": stock = true
	rng.randomize()
	started = Time.get_ticks_msec()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	next.call_deferred()

func next() -> void:
	points = rng.randf_range(140.0, 520.0)
	if stock:
		main.player_id = main.tank_ids[rng.randi() % 3]
		points = EnemyDesigner.tank_points(main.player_id)
		doc_a = main.player_id
	else:
		var a := EnemyDesigner.design(rng, points)
		doc_a = a["doctrine"]
		main.player_id = TankBuilder.register(a)
	var foe := TankDB.tank(main.player_id)
	main.enemy_design = EnemyDesigner.design(rng, points * strength, "", foe, foe if rng.randf() < 0.15 else {})
	doc_b = main.enemy_design["doctrine"]
	main.enemy_id = TankBuilder.register(main.enemy_design)
	main.autoplay = true  # AI on both sides, and no screens or saved memory
	main._fight()
	for t in [main.player, main.enemy]:
		t.knocked_out.disconnect(main._on_knocked_out)  # it would end the program

func _physics_process(_d: float) -> bool:
	if main.player == null:
		return false
	var done: String = ""
	if not main.enemy.alive:
		done = "A"
	elif not main.player.alive:
		done = "B"
	elif main.battle_time > 290.0:
		done = "timeout"
	if done != "":
		print("DUEL %s %s %s %d %d" % [done, doc_a, doc_b, points, main.battle_time])
		if Time.get_ticks_msec() - started > seconds * 1000.0:
			quit()
			return true
		next()
	return false
