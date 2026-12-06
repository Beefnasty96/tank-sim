## Game entry: tank picker, battlefield, player controls, camera and HUD.
extends Node3D

const TankScript := preload("res://scripts/tank.gd")
const AIDriver := preload("res://scripts/ai_driver.gd")

enum State { MENU, BATTLE, OVER }

var state := State.MENU
var autoplay := false
var tank_ids: Array = []
var pick_player := 0
var pick_enemy := 2
var menu_row := 0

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
var log_lines: Array[String] = []

func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	tank_ids = TankDB.tank_ids()
	_setup_inputs()
	_build_environment()
	_build_ui()
	if autoplay:
		pick_player = randi() % tank_ids.size()
		pick_enemy = randi() % tank_ids.size()
		_start_battle()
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
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.1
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

func _start_battle() -> void:
	_build_battlefield()
	ais.clear()
	log_lines.clear()
	battle_time = 0.0
	player = TankScript.new()
	player.setup(tank_ids[pick_player], 0)
	world_root.add_child(player)
	player.global_position = Vector3(randf_range(-200, 200), 0.2, 600)
	enemy = TankScript.new()
	enemy.setup(tank_ids[pick_enemy], 1)
	world_root.add_child(enemy)
	enemy.global_position = Vector3(randf_range(-300, 300), 0.2, -600)
	enemy.rotation.y = PI
	player.knocked_out.connect(_on_knocked_out)
	enemy.knocked_out.connect(_on_knocked_out)
	ais.append(AIDriver.new(enemy, player))
	if autoplay:
		ais.append(AIDriver.new(player, enemy))
	state = State.BATTLE
	menu_label.visible = false
	hud_root.visible = true
	center_label.text = ""
	_log("%s vs %s. Range about %d m." % [player.display_name, enemy.display_name,
		int(player.global_position.distance_to(enemy.global_position))])

func _on_knocked_out(t) -> void:
	if state != State.BATTLE:
		return
	state = State.OVER
	var won: bool = t == enemy
	center_label.text = ("VICTORY\n%s knocked out" if won else "DEFEAT\nYour %s was knocked out") % t.display_name
	center_label.text += "\n\nPress Start for the menu"
	if autoplay:
		print("RESULT: %s after %.0f s" % ["player won" if won else "enemy won", battle_time])
		get_tree().create_timer(1.0).timeout.connect(get_tree().quit)

func report_hit(info: Dictionary) -> void:
	var who: String = "You" if info["shooter"] == player else "Enemy"
	var r := Ballistics.result_name(info["result"]).to_upper()
	var line := "%s hit %s %s at %d m: %s (%.0f mm pen vs %.0f mm effective, %.0f° angle)" % [
		who, info["target"].display_name, info["zone"].replace("_", " "), int(info["range_m"]), r,
		info["penetration_mm"], info["effective_mm"], info["obliquity_deg"]]
	if info["damage"] != "":
		line += " - " + info["damage"]
	_log(line)

func _log(line: String) -> void:
	if autoplay:
		print("[%.1fs] %s" % [battle_time, line])
	log_lines.append(line)
	while log_lines.size() > 5:
		log_lines.pop_front()
	log_label.text = "\n".join(log_lines)

# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	if state == State.MENU:
		return
	battle_time += delta
	for ai in ais:
		ai.update(delta)
	if autoplay:
		if battle_time > 300.0 and state == State.BATTLE:
			print("RESULT: timeout, no knock-out")
			get_tree().quit()
		return
	if state == State.BATTLE and player.alive:
		player.throttle = Input.get_axis("drive_back", "drive_fwd")
		player.steer = Input.get_axis("turn_left", "turn_right")
		player.turret_input = Input.get_axis("turret_left", "turret_right")
		player.gun_input = Input.get_axis("gun_down", "gun_up")
		player.want_fire = Input.is_action_pressed("fire")
		aim_mode = Input.is_action_pressed("zoom")
		player.aim_slow = aim_mode

func _process(delta: float) -> void:
	if state == State.MENU:
		camera.position = Vector3(cos(Time.get_ticks_msec() * 0.0001) * 60, 25, sin(Time.get_ticks_msec() * 0.0001) * 60)
		camera.look_at(Vector3.ZERO)
		return
	if autoplay:
		return
	_update_camera()
	_update_hud(delta)

func _unhandled_input(event: InputEvent) -> void:
	if state == State.MENU:
		if event.is_action_pressed("pick_up"):
			menu_row = (menu_row + 2) % 3
		elif event.is_action_pressed("pick_down"):
			menu_row = (menu_row + 1) % 3
		elif event.is_action_pressed("pick_left") or event.is_action_pressed("pick_right"):
			var d := 1 if event.is_action_pressed("pick_right") else -1
			if menu_row == 0:
				pick_player = posmod(pick_player + d, tank_ids.size())
			elif menu_row == 1:
				pick_enemy = posmod(pick_enemy + d, tank_ids.size())
		elif event.is_action_pressed("pick_ok") and menu_row == 2:
			_start_battle()
			return
		elif event.is_action_pressed("pick_ok"):
			menu_row = 2
		_show_menu()
		return
	if event.is_action_pressed("menu"):
		_show_menu()
	elif event.is_action_pressed("switch_ammo") and state == State.BATTLE:
		player.cycle_ammo()
		_log("Loading " + player.current_ammo()["name"])

func _update_camera() -> void:
	if not is_instance_valid(player):
		return
	var dir: Vector3 = player.barrel_dir()
	if aim_mode:
		camera.fov = lerpf(camera.fov, 12.0, 0.25)
		camera.global_position = player.gun_pivot.global_position + Vector3.UP * 0.6 - dir * 0.5
		camera.look_at(camera.global_position + dir)
	else:
		camera.fov = lerpf(camera.fov, 65.0, 0.25)
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		var target: Vector3 = player.turret.global_position + flat * 40.0 + Vector3.UP * 1.0
		camera.global_position = player.turret.global_position - flat * 11.0 + Vector3.UP * 4.0
		camera.look_at(target)

func _update_hud(delta: float) -> void:
	var a: Dictionary = player.current_ammo()
	var rl: float = player.reload_left
	var status := "READY" if rl <= 0.0 else "Reloading %.1f s" % rl
	info_label.text = "%s   Health %d%%\nAmmo: %s (%d mm at 500 m)   %s\nSpeed %d km/h   Gun %+.1f°" % [
		player.display_name, int(player.health), a["name"], int(Ballistics.penetration_at(a, 500.0)), status,
		int(absf(player.speed) * 3.6), player.gun_pivot.rotation_degrees.x]
	marker_timer -= delta
	if marker_timer <= 0.0:
		marker_timer = 0.1
		marker_pos = _predict_impact()
	if marker_pos != Vector3.ZERO and not camera.is_position_behind(marker_pos):
		marker.visible = true
		var sp := camera.unproject_position(marker_pos)
		marker.position = sp - marker.size * 0.5
		var rng_m := int(player.muzzle.global_position.distance_to(marker_pos))
		marker.text = "◎\n%d m" % rng_m
	else:
		marker.visible = false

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
	menu_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	menu_label.add_theme_font_size_override("font_size", 30)
	menu_label.add_theme_color_override("font_outline_color", Color.BLACK)
	menu_label.add_theme_constant_override("outline_size", 8)
	ui.add_child(menu_label)

	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud_root)
	info_label = _hud_label(20)
	info_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info_label.position = Vector2(20, -110)
	info_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_label = _hud_label(16)
	log_label.position = Vector2(20, 14)
	center_label = _hud_label(40)
	center_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair = _hud_label(28)
	crosshair.text = "+"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	marker = _hud_label(22)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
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
	hud_root.visible = false
	menu_label.visible = true
	var rows := [
		"Your tank:   ◀  %s  ▶" % TankDB.tank(tank_ids[pick_player])["name"],
		"Enemy:   ◀  %s  ▶" % TankDB.tank(tank_ids[pick_enemy])["name"],
		"START BATTLE",
	]
	var txt := "TANK SIM 1944\n\n"
	for i in rows.size():
		txt += ("▶ " if i == menu_row else "   ") + rows[i] + "\n\n"
	txt += "\nD-pad: choose   A: confirm\nIn battle: left stick drive, right stick aim, R2 fire, L2 gun sight, Y switch ammo, Start menu"
	menu_label.text = txt
