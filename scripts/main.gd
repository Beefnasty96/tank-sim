## Game entry: tank picker, battlefield, player controls, camera and HUD.
extends Node3D

const TankScript := preload("res://scripts/tank.gd")
const AIDriver := preload("res://scripts/ai_driver.gd")
const ViewerScript := preload("res://scripts/viewer.gd")
const GarageScript := preload("res://scripts/garage.gd")
var viewer
var garage

enum State { MENU, BATTLE, OVER, VIEWER, GARAGE, BRIEF }

var state := State.MENU
var autoplay := false
var tank_ids: Array = []
var pick_player := 0
var pick_enemy := -1  # -1: the enemy designs its own tank for every battle
var pick_strength := 1  # index into STRENGTHS, for the enemy's own designs
const STRENGTHS := [["Easy", 0.8], ["Even", 1.0], ["Hard", 1.2], ["Very hard", 1.45]]
var designs: Array = []  # the player's own tanks; they follow the historical ones in the pickers
var enemy_design := {}   # what the enemy built for this battle
var player_id := ""
var enemy_id := ""
var over_time := 0.0
var menu_note := ""
var pick_role := 4  # index into ROLE_CHOICES
var menu_row := 0
const ROLE_CHOICES := ["commander", "gunner", "driver", "loader", "random"]
var role := "gunner"
var player_ai  # AI crew of the player's tank
var free_look_yaw := 0.0
var free_look_pitch := -0.15
const OWN_TANK_LAYER := 1 << 19  # render layer for the player's own tank (hidden in the gun sight)
var loader_look := 0.0  # loader periscope turned off the turret axis (radians)
var driver_look := 0.0  # driver periscope turned off the hull axis (radians)
var inside_look := false  # looking round inside the tank instead of through your optic
var inside_yaw := 0.0
var inside_pitch := -0.2
var sun: DirectionalLight3D
var vision_port: Control
var hit_cam: Control
var callout_timer := 0.0
var last_callout := ""
# Loader minigame
var load_steps: Array = []
var load_step := 0
var load_wait := 0.0
var load_choice := 0
var loading := false
const LOAD_PROMPTS := {"A": "Grab the round  [A]", "X": "Ram it home  [X]", "B": "Close the breech  [B]"}

var player
var enemy
var ais: Array = []
var camera: Camera3D
var world_root: Node3D
var aim_mode := false
var marker_pos := Vector3.ZERO
var marker_timer := 0.0
var battle_time := 0.0

# UI
var ui: CanvasLayer
var menu_label: Label
var hud_root: Control
var info_label: Label
var log_label: Label
var center_label: Label
var crosshair: Label
var marker: Label
var crew_label: Label
var radio_label: Label
var loader_label: Label
var help_label: Label
var log_lines: Array[String] = []

func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	tank_ids = TankDB.tank_ids()
	_load_designs()
	_setup_inputs()
	_build_environment()
	_build_ui()
	if autoplay:
		player_id = tank_ids[randi() % tank_ids.size()]
		enemy_id = tank_ids[randi() % tank_ids.size()]
		if "--custom" in OS.get_cmdline_user_args():
			# Two design bureaus against each other, at even points.
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var d := EnemyDesigner.design(rng, rng.randf_range(150.0, 500.0))
			player_id = TankBuilder.register(d)
			enemy_design = EnemyDesigner.design(rng, EnemyDesigner.tank_points(player_id), "", TankDB.tank(player_id))
			enemy_id = TankBuilder.register(enemy_design)
		_fight()
	else:
		_show_menu()

# ---------------------------------------------------------------- input

func _add_action(name: String, events: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name, 0.2)
	for e in events:
		InputMap.action_add_event(name, e)

func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e

func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e

func _btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e

func _setup_inputs() -> void:
	# Thor: left stick drives, right stick aims, R2 fires, L2 zooms, Y switches ammo, Start = menu.
	_add_action("drive_fwd", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action("drive_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action("turn_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action("turn_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action("turret_left", [_key(KEY_LEFT), _axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action("turret_right", [_key(KEY_RIGHT), _axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add_action("gun_up", [_key(KEY_UP), _axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add_action("gun_down", [_key(KEY_DOWN), _axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add_action("fire", [_key(KEY_SPACE), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action("zoom", [_key(KEY_SHIFT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action("switch_ammo", [_key(KEY_Q), _btn(JOY_BUTTON_Y)])
	_add_action("menu", [_key(KEY_ESCAPE), _key(KEY_ENTER), _btn(JOY_BUTTON_START)])
	_add_action("pick_up", [_key(KEY_UP), _btn(JOY_BUTTON_DPAD_UP)])
	_add_action("pick_down", [_key(KEY_DOWN), _btn(JOY_BUTTON_DPAD_DOWN)])
	_add_action("pick_left", [_key(KEY_LEFT), _btn(JOY_BUTTON_DPAD_LEFT)])
	_add_action("pick_right", [_key(KEY_RIGHT), _btn(JOY_BUTTON_DPAD_RIGHT)])
	_add_action("pick_ok", [_key(KEY_ENTER), _key(KEY_SPACE), _btn(JOY_BUTTON_A)])
	# Crew actions: face buttons (loader prompts, commander orders) and D-pad orders.
	_add_action("btn_a", [_key(KEY_1), _btn(JOY_BUTTON_A)])
	_add_action("btn_b", [_key(KEY_2), _btn(JOY_BUTTON_B)])
	_add_action("btn_x", [_key(KEY_3), _btn(JOY_BUTTON_X)])
	_add_action("order_advance", [_key(KEY_I), _btn(JOY_BUTTON_DPAD_UP)])
	_add_action("order_reverse", [_key(KEY_K), _btn(JOY_BUTTON_DPAD_DOWN)])
	_add_action("order_left", [_key(KEY_J), _btn(JOY_BUTTON_DPAD_LEFT)])
	_add_action("order_right", [_key(KEY_L), _btn(JOY_BUTTON_DPAD_RIGHT)])
	_add_action("view_zoom_in", [_key(KEY_EQUAL), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add_action("view_zoom_out", [_key(KEY_MINUS), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add_action("scroll_up", [_key(KEY_PAGEUP), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action("scroll_down", [_key(KEY_PAGEDOWN), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action("look_inside", [_key(KEY_TAB), _btn(JOY_BUTTON_BACK), _btn(JOY_BUTTON_LEFT_STICK)])

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.45, 0.6, 0.8)
	sm.sky_horizon_color = Color(0.75, 0.78, 0.8)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.55)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.fog_enabled = true
	e.fog_light_color = Color(0.72, 0.75, 0.78)
	e.fog_density = 0.00035
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ambient_light_energy = 0.6
	e.tonemap_exposure = 0.85
	env.environment = e
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.light_cull_mask = 0xFFFFF & ~TankScript.INTERIOR_LAYER  # the interior has its own dome lights
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)
	camera = Camera3D.new()
	camera.far = 5000.0
	camera.fov = 65.0
	add_child(camera)
	camera.position = Vector3(0, 30, 60)
	camera.look_at(Vector3.ZERO)

func _build_battlefield() -> void:
	if world_root:
		world_root.queue_free()
	world_root = Node3D.new()
	add_child(world_root)
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var gs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	gs.shape = box
	gs.position = Vector3(0, -1, 0)
	ground.add_child(gs)
	var gm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	plane.subdivide_width = 0
	gm.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.36, 0.42, 0.25)
	gmat.roughness = 1.0
	gm.material_override = gmat
	ground.add_child(gm)
	world_root.add_child(ground)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1944
	var house_mat := StandardMaterial3D.new()
	house_mat.albedo_color = Color(0.62, 0.58, 0.52)
	var hedge_mat := StandardMaterial3D.new()
	hedge_mat.albedo_color = Color(0.2, 0.3, 0.15)
	for i in 40:
		var pos := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-600, 600))
		var is_house := rng.randf() < 0.55
		var size := Vector3(rng.randf_range(8, 14), rng.randf_range(5, 8), rng.randf_range(8, 12)) if is_house \
			else Vector3(rng.randf_range(25, 60), 2.2, 2.0)
		_block(pos, size, rng.randf_range(0, TAU), house_mat if is_house else hedge_mat)

func _block(pos: Vector3, size: Vector3, yaw: float, mat: Material) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.position = pos + Vector3(0, size.y * 0.5, 0)
	b.rotation.y = yaw
	var s := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	s.shape = bs
	b.add_child(s)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	b.add_child(m)
	world_root.add_child(b)

# ---------------------------------------------------------------- battle

## Fights with whatever the menu pickers say, without the briefing.
func _start_battle() -> void:
	player_id = _picked_id(pick_player)
	enemy_design = {}
	if pick_enemy >= 0:
		enemy_id = _picked_id(pick_enemy)
	else:
		_draw_up_enemy()
	_fight()

## The enemy's design bureau answers your tank.
func _draw_up_enemy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	enemy_design = EnemyDesigner.for_battle(player_id, STRENGTHS[pick_strength][1], rng)
	enemy_id = TankBuilder.register(enemy_design)

func _fight() -> void:
	_build_battlefield()
	ais.clear()
	log_lines.clear()
	battle_time = 0.0
	loading = false
	driver_look = 0.0
	loader_look = 0.0
	free_look_yaw = 0.0
	free_look_pitch = 0.0
	player = TankScript.new()
	player.setup(player_id, 0)
	world_root.add_child(player)
	player.global_position = Vector3(randf_range(-200, 200), 0.2, 600)
	enemy = TankScript.new()
	enemy.setup(enemy_id, 1)
	world_root.add_child(enemy)
	enemy.global_position = Vector3(randf_range(-300, 300), 0.2, -600)
	enemy.rotation.y = PI
	_mark_own_tank(player)
	if not autoplay:
		player.build_interior()
		player.build_crew(true)
		enemy.build_crew(false)  # only the commander shows, head out of his hatch
	inside_look = false
	player.knocked_out.connect(_on_knocked_out)
	enemy.knocked_out.connect(_on_knocked_out)
	player.crew_hit.connect(_on_player_crew_hit)
	player.repaired.connect(func(_t: Tank, what: String) -> void:
		_radio({"gun": "Crew: the gun is patched up. It fires again.", "track": "Crew: the track is back on. We can move again."}.get(what,
			"Crew: patched up. We can move again, but slowly.")))
	ais.append(AIDriver.new(enemy, player))
	player_ai = AIDriver.new(player, enemy)
	ais.append(player_ai)
	for ai in ais:
		ai.pick_ammo = true
	role = ROLE_CHOICES[pick_role]
	if role == "random":
		role = ["commander", "gunner", "driver", "loader"][randi() % 4]
	if autoplay:
		role = "ai"
	_assign_role(role, true)
	state = State.BATTLE
	menu_label.visible = false
	hud_root.visible = true
	center_label.text = ""
	_log("%s vs %s. Range about %d m." % [player.display_name, enemy.display_name,
		int(player.global_position.distance_to(enemy.global_position))])

## Puts the player at a crew station and hands every other station to the AI crew.
func _assign_role(r: String, first: bool) -> void:
	role = r
	player_ai.do_drive = r != "driver"
	player_ai.do_gun = r != "gunner"
	player_ai.player_commands = r == "commander"
	player_ai.pick_ammo = r in ["driver", "ai"]  # otherwise you call the round
	player.manual_loading = r == "loader"
	player.hatch_open = r != "commander"  # you start buttoned up; X opens the hatch
	player_ai.order = AIDriver.Order.NONE
	if r == "commander":
		player_ai.order = AIDriver.Order.HALT
		free_look_yaw = player.rotation.y
	if r != "ai":
		var who: String = player.crew[r]["name"]
		var msg := "You are %s, the %s." % [who, player.ROLE_NAMES[r].to_lower()]
		_radio(msg if first else "You take over as %s, the %s." % [who, player.ROLE_NAMES[r].to_lower()])
		help_label.text = _role_help(r) + "\nSelect (or L3): look round inside the tank, again to go back."

func _role_help(r: String) -> String:
	match r:
		"gunner":
			return "GUNNER: you see only through the gun sight. Right stick aim, R2 fire, L2 high power, Y ammo.\nPut the range mark (in 100 m) on the target. The AI drives and loads."
		"driver":
			return "DRIVER: you see through your vision port. Left stick drive, right stick turns your periscope.\nHalt when the commander calls it so the gunner can fire."
		"loader":
			return "LOADER: press the buttons shown to load. D-pad left/right picks the round.\nRight stick turns your periscope. The AI drives and shoots."
		"commander":
			return "COMMANDER: X opens/closes your hatch. Right stick look, L2 binoculars (hatch open), R2 point out target.\nD-pad: up advance, down reverse, left/right turn 45°.  A halt, B angle hull, Y ammo."
	return ""

func _on_player_crew_hit(_t, r: String, who: String) -> void:
	_radio("%s, our %s, is hit!" % [who, player.ROLE_NAMES[r].to_lower()])
	if r != role or not player.alive:
		return
	# You were wounded. A crewmate moves into your seat and you carry on as them.
	for nr in ["radio", "loader", "commander", "gunner", "driver"]:
		if nr != r and player.crew_ok(nr):
			var mover: String = player.crew[nr]["name"]
			player.crew[r] = {"name": mover, "ok": true}
			player.crew[nr] = {"name": "(moved to %s)" % player.ROLE_NAMES[r].to_lower(), "ok": false, "moved": true}
			_radio("You're hit! %s takes your place. You now play as %s, the %s." % [mover, mover, player.ROLE_NAMES[r].to_lower()])
			return

func _on_knocked_out(t) -> void:
	if state != State.BATTLE:
		return
	state = State.OVER
	loading = false
	over_time = 0.0
	loader_label.text = ""
	radio_label.text = ""
	var won: bool = t == enemy
	center_label.text = ("VICTORY\n%s knocked out" if won else "DEFEAT\nYour %s was knocked out") % t.display_name
	if not enemy_design.is_empty():
		center_label.text += "\n" + _enemy_card()
		center_label.text += "\nA: next battle, they bring a new design     Y: copy this one to your garage     Start: menu"
	else:
		center_label.text += "\n\nA: fight again     Start: menu"
	if not autoplay:
		EnemyDesigner.remember(player_id, won)
	if autoplay:
		print("RESULT: %s after %.0f s, crew lost: player %d, enemy %d" % ["player won" if won else "enemy won",
			battle_time, player.crew_out_count(), enemy.crew_out_count()])
		get_tree().create_timer(1.0).timeout.connect(get_tree().quit)

func report_hit(info: Dictionary) -> void:
	var who: String = "We" if info["shooter"] == player else "Enemy"
	var r := Ballistics.result_name(info["result"]).to_upper()
	var line := "%s hit %s %s at %d m: %s (%.0f mm pen vs %.0f mm effective, %.0f° angle)" % [
		who, info["target"].display_name, info["zone"].replace("_", " "), int(info["range_m"]), r,
		info["penetration_mm"], info["effective_mm"], info["obliquity_deg"]]
	if info["damage"] != "":
		line += " - " + info["damage"]
	_log(line)
	if hit_cam and not autoplay and (info["shooter"] == player or info["target"] == player):
		hit_cam.show_hit(info, info["shooter"] == player)

func _log(line: String) -> void:
	if autoplay:
		print("[%.1fs] %s" % [battle_time, line])
	log_lines.append(line)
	while log_lines.size() > 4:
		log_lines.pop_front()
	log_label.text = "\n".join(log_lines)

func _radio(line: String) -> void:
	if line == last_callout:
		return
	last_callout = line
	if autoplay:
		print("[%.1fs] RADIO %s" % [battle_time, line])
	radio_label.text = line

# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	if state not in [State.BATTLE, State.OVER]:
		return
	battle_time += delta
	over_time += delta
	for ai in ais:
		ai.update(delta)
	if autoplay:
		if battle_time > 300.0 and state == State.BATTLE:
			print("RESULT: timeout, no knock-out")
			get_tree().quit()
		return
	if state != State.BATTLE or not player.alive:
		return
	aim_mode = Input.is_action_pressed("zoom") and not inside_look
	if inside_look:
		# Looking round inside: the right stick turns your head, not your optic or the gun.
		var lk := Vector2(Input.get_axis("turret_left", "turret_right"), Input.get_axis("gun_down", "gun_up"))
		inside_yaw = clampf(inside_yaw - lk.x * 1.8 * delta, -2.8, 2.8)
		inside_pitch = clampf(inside_pitch + lk.y * 1.2 * delta, -1.1, 0.9)
		if role == "gunner":
			player.turret_input = 0.0
			player.gun_input = 0.0
			player.want_fire = false
		elif role == "driver":
			player.throttle = Input.get_axis("drive_back", "drive_fwd")
			player.steer = Input.get_axis("turn_left", "turn_right")
			driver_look = 0.0
		_crew_callouts(delta)
		_loader_game(delta)
		return
	match role:
		"driver":
			player.throttle = Input.get_axis("drive_back", "drive_fwd")
			player.steer = Input.get_axis("turn_left", "turn_right")
			# Right stick turns the driver's periscope a little; it springs back to the front.
			var lx := Input.get_axis("turret_left", "turret_right")
			driver_look = lerpf(driver_look, lx * 0.6, 0.12)
		"gunner":
			player.turret_input = Input.get_axis("turret_left", "turret_right")
			player.gun_input = Input.get_axis("gun_down", "gun_up")
			player.want_fire = Input.is_action_pressed("fire")
			player.aim_slow = aim_mode
		"commander":
			var look := Vector2(Input.get_axis("turret_left", "turret_right"), Input.get_axis("gun_down", "gun_up"))
			var rate := 0.5 if aim_mode else 1.6
			free_look_yaw -= look.x * rate * delta
			free_look_pitch = clampf(free_look_pitch + look.y * rate * 0.5 * delta, -0.5, 0.35)
		"loader":
			# The loader's periscope turns all the way round on its mount.
			loader_look += Input.get_axis("turret_left", "turret_right") * 1.2 * delta
			loader_look = wrapf(loader_look, -PI, PI)
	_crew_callouts(delta)
	_loader_game(delta)

## The AI commander talks to whoever the player is.
func _crew_callouts(delta: float) -> void:
	callout_timer -= delta
	if callout_timer > 0.0 or role == "commander":
		return
	callout_timer = 1.0
	if not enemy.alive:
		return
	var ai = player_ai
	var cmd: String = "Commander" if player.crew_ok("commander") else "Gunner"
	if ai.spotted:
		var spot := "%s: Enemy tank, %d o'clock, %d metres!" % [cmd, ai.clock_position(), int(round(ai.dist / 50.0) * 50)]
		if role == "driver" and absf(player.speed) > 1.0 and player.reload_left <= 0.5:
			_radio(spot + "  Driver, short halt!")
		elif role == "driver" and player.reload_left > 2.0 and absf(player.speed) < 0.5:
			_radio("%s: Shot's away. Driver, move!" % cmd)
		elif role == "loader" and player.reload_left > 0.0:
			_radio("%s: Load %s! Hurry!" % [cmd, player.current_ammo()["name"]])
		else:
			_radio(spot)
	elif ai.unseen_time < 60.0 and ai.unseen_time > 3.0:
		_radio("%s: Lost sight of him. Enemy last seen %d o'clock." % [cmd, ai.clock_position()])
	elif ai.unseen_time >= 60.0 and fmod(battle_time, 8.0) < 1.0:
		_radio("%s: No contact. Enemy armour reported around %d o'clock. Eyes open." % [cmd, ai.clock_position()])

## Loader station: each round takes three button presses with real handling time between them.
func _loader_game(delta: float) -> void:
	if role != "loader":
		loader_label.text = ""
		return
	var ammo_ids: Array = player.ammo_ids
	if player.reload_left <= 0.0:
		loading = false
		loader_label.text = "Loaded: %s\nD-pad left/right, next round: %s\n(%s)" % [
			player.current_ammo()["name"], TankDB.ammo(ammo_ids[load_choice])["name"], TankDB.AMMO_USE[TankDB.ammo(ammo_ids[load_choice])["type"]]]
		return
	if not loading:
		loading = true
		load_steps = ["A", "X", "B"]
		load_step = 0
		load_wait = player.reload_time() * 0.22 * player.loader_factor()
	if load_wait > 0.0:
		load_wait -= delta
		loader_label.text = "Loading %s...\n%s" % [TankDB.ammo(ammo_ids[load_choice])["name"], "▮".repeat(load_step) + "▯".repeat(3 - load_step)]
		return
	var want: String = load_steps[load_step]
	loader_label.text = "LOADER\n" + LOAD_PROMPTS[want]
	var pressed := ""
	for b in ["A", "B", "X"]:
		if Input.is_action_just_pressed("btn_" + b.to_lower()):
			pressed = b
	if pressed == "":
		return
	if pressed != want:
		load_wait = 0.7  # fumbled it
		_radio("Fumbled the round!")
		return
	load_step += 1
	if load_step >= load_steps.size():
		player.ammo_index = load_choice
		player.reload_left = 0.0
		loading = false
		_radio("Loader: %s up!" % player.current_ammo()["name"])
	else:
		load_wait = player.reload_time() * 0.22 * player.loader_factor()

func _process(delta: float) -> void:
	if state in [State.VIEWER, State.GARAGE]:
		return
	if state in [State.MENU, State.BRIEF]:
		camera.position = Vector3(cos(Time.get_ticks_msec() * 0.0001) * 60, 25, sin(Time.get_ticks_msec() * 0.0001) * 60)
		camera.look_at(Vector3.ZERO)
		return
	if autoplay:
		return
	_update_camera()
	_update_hud(delta)

func _unhandled_input(event: InputEvent) -> void:
	if state == State.MENU:
		_menu_input(event)
		return
	if state == State.VIEWER:
		if viewer.handle_input(event):
			_close_viewer()
		return
	if state == State.GARAGE:
		if garage.handle_input(event):
			_close_garage()
		return
	if state == State.BRIEF:
		if event.is_action_pressed("pick_ok"):
			_fight()
		elif event.is_action_pressed("btn_b") or event.is_action_pressed("menu"):
			_show_menu()
		return
	if event.is_action_pressed("menu"):
		_show_menu()
		return
	if state == State.OVER and over_time > 1.2:  # not by accident on the last button press
		if event.is_action_pressed("pick_ok"):
			hud_root.visible = false
			_go_to_battle()
		elif event.is_action_pressed("switch_ammo") and not enemy_design.is_empty():
			_copy_enemy_design()
		return
	if state != State.BATTLE or not player.alive:
		return
	if role == "loader":
		if event.is_action_pressed("pick_left") or event.is_action_pressed("pick_right"):
			var d := 1 if event.is_action_pressed("pick_right") else -1
			load_choice = posmod(load_choice + d, player.ammo_ids.size())
		return
	if event.is_action_pressed("switch_ammo") and role in ["gunner", "commander"]:
		player.cycle_ammo()
		load_choice = player.ammo_index
		_log("Loader, load %s! (%s)" % [player.current_ammo()["name"], TankDB.AMMO_USE[player.current_ammo()["type"]]])
	if event.is_action_pressed("look_inside") and role != "ai":
		inside_look = not inside_look
		# Start facing the way the crewman sits: the loader faces the breech.
		inside_yaw = signf(player.crew_head_local("loader")[1].x) * 0.9 if role == "loader" else 0.0
		inside_pitch = -0.2
		return
	if role == "commander" and event.is_action_pressed("btn_x"):
		player.hatch_open = not player.hatch_open
		_radio("You open the hatch and look out." if player.hatch_open else "You close the hatch and use the vision blocks.")
	if role == "commander":
		var orders := {"order_advance": AIDriver.Order.ADVANCE, "order_reverse": AIDriver.Order.REVERSE,
			"order_left": AIDriver.Order.TURN_LEFT, "order_right": AIDriver.Order.TURN_RIGHT,
			"btn_a": AIDriver.Order.HALT, "btn_b": AIDriver.Order.ANGLE}
		var words := {AIDriver.Order.ADVANCE: "Driver, advance!", AIDriver.Order.REVERSE: "Driver, reverse!",
			AIDriver.Order.TURN_LEFT: "Driver, left 45!", AIDriver.Order.TURN_RIGHT: "Driver, right 45!",
			AIDriver.Order.HALT: "Driver, halt!", AIDriver.Order.ANGLE: "Driver, angle the hull to the enemy!"}
		for a in orders:
			if event.is_action_pressed(a):
				player_ai.give_order(orders[a])
				_radio("You: " + words[orders[a]])
		if event.is_action_pressed("fire") and not inside_look:
			var dir := -camera.global_transform.basis.z
			player_ai.designate(dir)
			var off := rad_to_deg(Vector3(dir.x, 0, dir.z).normalized().angle_to(
				(enemy.global_position - player.global_position) * Vector3(1, 0, 1)))
			_radio("You: Gunner, tank, %s!" % ("there" if off < 12.0 else "that direction"))

func _open_viewer() -> void:
	state = State.VIEWER
	menu_label.visible = false
	hud_root.visible = false
	if world_root:
		world_root.queue_free()
		world_root = null
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(layer)
	viewer = ViewerScript.new()
	add_child(viewer)
	viewer.setup(camera, layer)
	viewer.set_meta("layer", layer)

func _close_viewer() -> void:
	if viewer:
		var layer = viewer.get_meta("layer")
		viewer.close()
		layer.queue_free()
		viewer = null
	_show_menu()

func _open_garage() -> void:
	state = State.GARAGE
	menu_label.visible = false
	hud_root.visible = false
	if world_root:
		world_root.queue_free()
		world_root = null
	garage = GarageScript.new()
	add_child(garage)
	garage.leave.connect(_close_garage)
	garage.setup(camera, ui)

func _close_garage() -> void:
	var at := -1
	if garage:
		at = garage.chosen()
		garage.close()
		garage = null
	_load_designs()
	if at >= 0:
		pick_player = tank_ids.size() + at  # you probably want to drive the one you worked on
		menu_row = MENU_ROWS.find("start")
	_show_menu()

func _load_designs() -> void:
	designs = DesignStore.load_all()
	pick_player = clampi(pick_player, 0, tank_ids.size() + designs.size() - 1)
	pick_enemy = clampi(pick_enemy, -1, tank_ids.size() + designs.size() - 1)

## Tank id for a place in the pickers: historical tanks first, then your own designs.
func _picked_id(i: int) -> String:
	return tank_ids[i] if i < tank_ids.size() else TankBuilder.register(designs[i - tank_ids.size()])

const MENU_ROWS := ["player", "role", "enemy", "strength", "start", "garage", "viewer"]

func _menu_input(event: InputEvent) -> void:
	var rows := MENU_ROWS.size()
	if event.is_action_pressed("pick_up"):
		menu_row = (menu_row + rows - 1) % rows
	elif event.is_action_pressed("pick_down"):
		menu_row = (menu_row + 1) % rows
	elif event.is_action_pressed("pick_left") or event.is_action_pressed("pick_right"):
		var d := 1 if event.is_action_pressed("pick_right") else -1
		var tanks := tank_ids.size() + designs.size()
		menu_note = ""
		match MENU_ROWS[menu_row]:
			"player": pick_player = posmod(pick_player + d, tanks)
			"role": pick_role = posmod(pick_role + d, ROLE_CHOICES.size())
			"enemy": pick_enemy = posmod(pick_enemy + 1 + d, tanks + 1) - 1
			"strength": pick_strength = posmod(pick_strength + d, STRENGTHS.size())
	elif event.is_action_pressed("pick_ok"):
		match MENU_ROWS[menu_row]:
			"start":
				_go_to_battle()
				return
			"garage":
				_open_garage()
				return
			"viewer":
				_open_viewer()
				return
			_:
				menu_row = MENU_ROWS.find("start")
	else:
		return
	_show_menu()

## Checks both tanks, has the enemy draw up its design and shows what your scouts know of it.
func _go_to_battle() -> void:
	player_id = _picked_id(pick_player)
	for id in [player_id] + ([_picked_id(pick_enemy)] if pick_enemy >= 0 else []):
		var t := TankDB.tank(id)
		if t.has("stats") and not t["stats"]["problems"].is_empty():
			menu_note = "%s can't go to battle. %s. Lighten it in the garage." % [t["name"], t["stats"]["problems"][0]]
			_show_menu()
			return
	menu_note = ""
	if pick_enemy >= 0:
		enemy_design = {}
		enemy_id = _picked_id(pick_enemy)
		_fight()
		return
	_draw_up_enemy()
	state = State.BRIEF
	hud_root.visible = false
	menu_label.visible = true
	var t := TankDB.tank(enemy_id)
	var info: Dictionary = EnemyDesigner.DOCTRINES[enemy_design["doctrine"]]
	var mass := float(t["mass_t"]) * randf_range(0.88, 1.12)
	menu_label.text = "ENEMY REPORT\n\nThey have fielded a new design: %s\n%s. %s\n\nScouts say: %s tank, about %d tonnes, with a %s gun.\nHull like the %s, turret like the %s.\n\nYour tank: %s\n\nA: roll out     B: back to the menu" % [
		t["name"], info["name"], info["about"], t["stats"]["class"].to_lower(), int(round(mass / 5.0) * 5),
		"small" if t["gun"]["caliber_mm"] < 60 else ("medium" if t["gun"]["caliber_mm"] < 86 else ("big" if t["gun"]["caliber_mm"] < 110 else "huge")),
		_short(TankBuilder.picked(enemy_design, "hull")["name"], " hull"), _short(TankBuilder.picked(enemy_design, "turret")["name"], " turret"),
		TankDB.tank(player_id)["name"]]

static func _lower_first(name: String) -> String:
	return name.left(1).to_lower() + name.substr(1)

static func _short(name: String, end: String) -> String:
	return name.trim_suffix(end)

## What the enemy's own design turned out to be, shown after the battle.
func _enemy_card() -> String:
	var t := TankDB.tank(enemy_id)
	var st: Dictionary = t["stats"]
	var part := func(slot: String) -> String: return TankBuilder.picked(enemy_design, slot)["name"]
	return "%s: %s, %.1f t, %d km/h, %d points\n%s, %s, %s\n%s, front plate %s\nFront %d mm effective, gun %d mm at 500 m\n" % [
		t["name"], EnemyDesigner.DOCTRINES[enemy_design["doctrine"]]["name"].to_lower(), t["mass_t"], t["top_speed_kmh"], st["points"],
		part.call("hull"), part.call("turret"), part.call("gun"), part.call("steel"), _lower_first(part.call("glacis")), st["front_mm"], st["pen_500"]]

func _copy_enemy_design() -> void:
	var at := DesignStore.add(enemy_design)
	if at < 0:
		center_label.text += "\nYour garage is full. Delete a tank there first."
		return
	_load_designs()
	var line := "\n%s is now in your garage." % designs[at]["name"]
	center_label.text = center_label.text.replace("     Y: copy this one to your garage", "") + line

## First person only: you see what your crewman sees from his real seat in the tank.
func _update_camera() -> void:
	if not is_instance_valid(player):
		return
	var hb: Basis = player.global_transform.basis
	var hull_fwd: Vector3 = -hb.z
	var up_v: Vector3 = hb.y.normalized()
	camera.near = 0.03
	player.hidden_role = role
	if inside_look:
		# Inside the tank from your seat: walls, gun breech, ammunition and the rest of the crew.
		var frame: Basis = hb if role in ["driver", "radio"] else player.turret.global_transform.basis
		var ieye: Vector3 = player.inside_eye(role)
		var il := Vector3(-sin(inside_yaw), 0, -cos(inside_yaw))
		il = il.rotated(il.cross(Vector3.UP).normalized(), inside_pitch)
		camera.cull_mask = 0xFFFFF
		player.set_exterior_mode("shadow")
		camera.fov = lerpf(camera.fov, 75.0, 0.3)
		camera.global_position = ieye
		camera.look_at(ieye + frame * il, frame.y)
		return
	camera.cull_mask = 0xFFFFF & ~TankScript.INTERIOR_LAYER
	var eye: Vector3 = player.station_eye(role)
	var look := hull_fwd
	var target_fov := 60.0
	match role:
		"commander":
			# Head out of the hatch: free look all round, L2 raises the binoculars.
			var local := Vector3(-sin(free_look_yaw), 0, -cos(free_look_yaw))
			local = local.rotated(local.cross(Vector3.UP).normalized(), free_look_pitch)
			look = (hb * local).normalized()
			if player.hatch_open:
				target_fov = 8.0 if aim_mode else 70.0
			else:
				# Through the vision block in the cupola ring that faces the way he looks.
				var flat_look := Vector3(look.x, 0, look.z).normalized()
				eye += flat_look * float(player.model.get("cupola_radius", 0.35))
				target_fov = 50.0
		"gunner":
			# Through the gun sight: low power normally, L2 for high power. Own gun is not in view.
			look = player.barrel_dir()
			var sight: Dictionary = player.data.get("sight", {"low_fov": 22.0, "high_fov": 9.0})
			target_fov = float(sight["high_fov"] if aim_mode else sight["low_fov"])
			camera.cull_mask = 0xFFFFF & ~OWN_TANK_LAYER & ~TankScript.INTERIOR_LAYER
		"loader":
			# Loader's periscope, turned with the right stick.
			var tf: Vector3 = -player.turret.global_transform.basis.z
			look = tf.rotated(up_v, -loader_look)
			look = look.rotated(look.cross(up_v).normalized(), -0.03)
			target_fov = 45.0
		_:
			# Driver's vision port; right stick turns his periscope a little.
			var sp := absf(float(player.speed))
			var t := Time.get_ticks_msec() * 0.001
			eye += up_v * (sin(t * 23.0) * 0.004 + sin(t * 7.3) * 0.006) * minf(sp, 12.0)
			look = hull_fwd.rotated(up_v, -driver_look)
			look = look.rotated(look.cross(up_v).normalized(), -0.05)
			target_fov = 55.0
	# Inside the turret the gunner can't see his own gun; everyone else sees their tank.
	player.set_exterior_mode("hidden" if role == "gunner" else "normal")
	camera.fov = lerpf(camera.fov, target_fov, 0.3)
	camera.global_position = eye
	camera.look_at(eye + look, up_v if role != "gunner" else Vector3.UP)

func _update_hud(delta: float) -> void:
	var a: Dictionary = player.current_ammo()
	var rl: float = player.reload_left
	var status := "LOADED" if rl <= 0.0 else ("Loading" if player.manual_loading else "Loading %.1f s" % (rl * player.loader_factor()))
	info_label.text = "%s   Tank: %s   You: %s\nAmmo %d/%d: %s   %s\nSpeed %d km/h   Gun %+.1f°" % [
		player.display_name, player.status_text(), player.ROLE_NAMES.get(role, role), player.ammo_index + 1, player.ammo_ids.size(),
		a["name"] + ("" if a["type"] == "SMOKE" else " (%d mm at 500 m)" % int(Ballistics.penetration_at(a, 500.0))), status, int(absf(player.speed) * 3.6), player.gun_pivot.rotation_degrees.x]
	var cl := ""
	for r in player.ROLES:
		var c: Dictionary = player.crew[r]
		var mark := "●" if c["ok"] else "✕"
		var you := " ◀ YOU" if r == role else ""
		cl += "%s %s: %s%s\n" % [mark, player.ROLE_NAMES[r], c["name"], you]
	crew_label.text = cl
	crosshair.visible = role == "commander" and not inside_look
	vision_port.visible = state == State.BATTLE
	vision_port.mode = role if role in ["driver", "gunner", "loader"] else (
		("binoculars" if aim_mode else "commander") if player.hatch_open else "cupola")
	if inside_look:
		vision_port.mode = "inside"
	vision_port.speed_kmh = float(player.speed) * 3.6
	vision_port.throttle = float(player.throttle)
	var f: Vector3 = -player.global_transform.basis.z
	vision_port.heading_deg = fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)
	vision_port.look_deg = rad_to_deg(driver_look if role == "driver" else (loader_look if role == "loader" else -free_look_yaw))
	if role == "gunner":
		vision_port.fov_deg = camera.fov
		vision_port.ladder = _range_ladder()
		vision_port.high_power = aim_mode
	marker.visible = false

## Gun sight range scale: how far the gun must be raised above the line of sight to hit at
## each range with the loaded round. The gunner puts the mark for the range on the target.
func _range_ladder() -> Array:
	var a: Dictionary = player.current_ammo()
	var out := []
	for r in [400, 800, 1200, 1600, 2000]:
		var v0 := float(a["muzzle_velocity_ms"])
		var vavg: float = v0 * exp(-float(a["drag_per_km"]) * r / 2000.0)
		var t: float = r / vavg
		out.append([r, atan(0.5 * 9.81 * t * t / r)])
	return out

## Puts the player's own tank on its own render layer so the gun sight can leave it out.
func _mark_own_tank(t: Node) -> void:
	for c in t.get_children():
		if c is VisualInstance3D:
			c.layers = 1 | OWN_TANK_LAYER
		_mark_own_tank(c)

## Steps the current shell's flight to show where it would land (gun sight helper).
func _predict_impact() -> Vector3:
	var a: Dictionary = player.current_ammo()
	var pos: Vector3 = player.muzzle.global_position
	var vel: Vector3 = player.barrel_dir() * float(a["muzzle_velocity_ms"])
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = []
	for p in player.plates:
		ex.append(p.get_rid())
	var dt := 0.05
	for i in 100:
		vel *= exp(-float(a["drag_per_km"]) / 1000.0 * vel.length() * dt)
		vel.y -= 9.81 * dt
		var nxt := pos + vel * dt
		var q := PhysicsRayQueryParameters3D.create(pos, nxt, 1 | 2, ex)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit.position
		pos = nxt
	return pos

# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	menu_label = Label.new()
	menu_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	menu_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_label.add_theme_font_size_override("font_size", 22)
	menu_label.add_theme_color_override("font_outline_color", Color.BLACK)
	menu_label.add_theme_constant_override("outline_size", 8)
	var shade := StyleBoxFlat.new()  # keeps the text readable against the sky
	shade.bg_color = Color(0.05, 0.06, 0.05, 0.6)
	menu_label.add_theme_stylebox_override("normal", shade)
	ui.add_child(menu_label)

	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud_root)
	info_label = _hud_label(20)
	info_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	info_label.position = Vector2(20, -110)
	info_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_label = _hud_label(15)
	log_label.position = Vector2(20, 14)
	crew_label = _hud_label(17)
	crew_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	crew_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	crew_label.position = Vector2(-20, 14)
	crew_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	radio_label = _hud_label(22)
	radio_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	radio_label.offset_top = 110
	radio_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	loader_label = _hud_label(34)
	loader_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loader_label.offset_top = 200
	loader_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loader_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	help_label = _hud_label(15)
	help_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	help_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help_label.position = Vector2(-20, -60)
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	center_label = _hud_label(26)
	center_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair = _hud_label(28)
	crosshair.text = "+"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	marker = _hud_label(22)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vision_port = preload("res://scripts/vision_port.gd").new()
	vision_port.visible = false
	hud_root.add_child(vision_port)
	hud_root.move_child(vision_port, 0)  # under the text labels
	hit_cam = preload("res://scripts/hit_cam.gd").new()
	hud_root.add_child(hit_cam)
	hud_root.visible = false

func _hud_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(l)
	return l

func _show_menu() -> void:
	state = State.MENU
	loading = false
	hud_root.visible = false
	menu_label.visible = true
	var role_name: String = "Random (assigned)" if ROLE_CHOICES[pick_role] == "random" else TankScript.ROLE_NAMES[ROLE_CHOICES[pick_role]]
	var enemy_name := "their own design, new every battle"
	if pick_enemy >= 0:
		enemy_name = _picker_name(pick_enemy)
	var rows := {
		"player": "Your tank:   ◀  %s  ▶" % _picker_name(pick_player),
		"role": "Your crew role:   ◀  %s  ▶" % role_name,
		"enemy": "Enemy:   ◀  %s  ▶" % enemy_name,
		"strength": "Enemy strength:   ◀  %s  ▶" % STRENGTHS[pick_strength][0] if pick_enemy < 0 else "Enemy strength:   as built",
		"start": "START BATTLE",
		"garage": "GARAGE: build your own tank",
		"viewer": "TANK VIEWER",
	}
	var txt := "TANK SIM 1944\n\n"
	for i in MENU_ROWS.size():
		txt += ("▶ " if i == menu_row else "   ") + rows[MENU_ROWS[i]] + "\n\n"
	txt += "D-pad: choose   A: confirm\n" + (menu_note if menu_note != "" else "You crew one station. The AI crews the rest.")
	menu_label.text = txt

func _picker_name(i: int) -> String:
	var id := _picked_id(i)
	var t := TankDB.tank(id)
	return "%s  (%s%d points)" % [t["name"], "yours, " if i >= tank_ids.size() else "", EnemyDesigner.tank_points(id)]
