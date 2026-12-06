## AI crew for one tank. Each station (driving, gunnery) can be handed to the player;
## the AI runs the rest. When the player commands, the AI driver follows their orders
## and the AI gunner engages the target they point out.
extends RefCounted

enum Order { NONE, ADVANCE, HALT, REVERSE, TURN_LEFT, TURN_RIGHT, ANGLE }

var tank
var enemy
var rng := RandomNumberGenerator.new()
var do_drive := true
var do_gun := true
var player_commands := false  # player is commander: follow orders / designations

var order := Order.NONE
var order_heading := 0.0
var designated_dir := Vector3.ZERO
var engaged := false

var aim_err_yaw := 0.0
var aim_err_pitch := 0.0
var range_err := 1.0
var stuck_time := 0.0
var unstick_time := 0.0
var angle_side := 1.0
var preferred_range := 900.0
var no_los_time := 0.0
var flank_point = null
var has_los := false
var gun_on_target := false
var dist := 0.0

func _init(t, e) -> void:
	tank = t
	enemy = e
	rng.randomize()
	angle_side = 1.0 if rng.randf() < 0.5 else -1.0
	preferred_range = rng.randf_range(500.0, 900.0)
	_reroll()

func _reroll() -> void:
	var skill := 1.0 if tank.crew_ok("gunner") else 2.0  # commander on the gun is less practised
	aim_err_yaw = rng.randfn(0.0, 0.07 * skill)
	aim_err_pitch = rng.randfn(0.0, 0.03 * skill)
	range_err = rng.randfn(1.0, 0.02 * skill)

func give_order(o: Order) -> void:
	order = o
	var fwd: Vector3 = -tank.global_transform.basis.z
	var heading := atan2(fwd.x, fwd.z)
	if o == Order.TURN_LEFT:
		order_heading = heading + PI / 4.0
	elif o == Order.TURN_RIGHT:
		order_heading = heading - PI / 4.0

func designate(dir: Vector3) -> void:
	designated_dir = Vector3(dir.x, 0, dir.z).normalized()
	engaged = false

func enemy_aim_point() -> Vector3:
	return enemy.global_position + Vector3.UP * (float(enemy.model["clearance"]) + float(enemy.model["hull_height"]) * 0.7)

func update(delta: float) -> void:
	if not tank.alive:
		return
	if enemy == null or not enemy.alive:
		if do_drive:
			tank.throttle = 0.0
			tank.steer = 0.0
		if do_gun:
			tank.want_fire = false
		return
	var to_enemy: Vector3 = enemy.global_position - tank.global_position
	var flat := Vector3(to_enemy.x, 0, to_enemy.z)
	dist = flat.length()
	has_los = _line_of_sight(tank.muzzle.global_position, enemy_aim_point())
	no_los_time = 0.0 if has_los else no_los_time + delta
	if do_gun:
		_gunner(delta, flat)
	if do_drive:
		if player_commands:
			_follow_orders(flat, delta)
		else:
			_drive_logic(flat, delta)

# ---------------------------------------------------------------- driving

func _drive_logic(flat: Vector3, delta: float) -> void:
	if no_los_time > 6.0 and flank_point == null:
		# Can't see the enemy: move to a new spot off to one side.
		var side: Vector3 = flat.normalized().cross(Vector3.UP) * angle_side
		flank_point = tank.global_position + side * rng.randf_range(80.0, 160.0) + flat.normalized() * 60.0
		angle_side = -angle_side
	if flank_point != null:
		var to_pt: Vector3 = flank_point - tank.global_position
		to_pt.y = 0
		if to_pt.length() < 10.0 or (has_los and to_pt.length() < 60.0):
			flank_point = null
		else:
			_drive_to(to_pt, delta)
			return
	_drive(flat, delta)
	# Short halt to shoot: tanks of the era could not hit much on the move.
	if has_los and tank.reload_left <= 0.5 and dist < 1600.0 and unstick_time <= 0.0:
		tank.throttle = 0.0

func _follow_orders(flat: Vector3, delta: float) -> void:
	var fwd: Vector3 = -tank.global_transform.basis.z
	var heading := atan2(fwd.x, fwd.z)
	match order:
		Order.ADVANCE:
			tank.throttle = 1.0
			tank.steer = 0.0
			_check_stuck(delta)
		Order.REVERSE:
			tank.throttle = -0.7
			tank.steer = 0.0
		Order.TURN_LEFT, Order.TURN_RIGHT:
			var err := wrapf(order_heading - heading, -PI, PI)
			tank.throttle = 0.0
			tank.steer = clampf(-err * 3.0, -1.0, 1.0)
			if absf(err) < 0.03:
				order = Order.HALT
		Order.ANGLE:
			_angle_hull(flat)
		_:
			tank.throttle = 0.0
			tank.steer = 0.0

func _angle_hull(flat: Vector3) -> void:
	var fwd: Vector3 = -tank.global_transform.basis.z
	fwd.y = 0
	var angle_to := fwd.signed_angle_to(flat.normalized(), Vector3.UP)
	var err := angle_to - deg_to_rad(30.0) * angle_side
	tank.throttle = 0.0
	tank.steer = clampf(-err * 3.0, -1.0, 1.0) if absf(err) > 0.05 else 0.0

func _drive_to(to_pt: Vector3, delta: float) -> void:
	var fwd: Vector3 = -tank.global_transform.basis.z
	fwd.y = 0
	var ang := fwd.signed_angle_to(to_pt.normalized(), Vector3.UP)
	tank.throttle = 1.0 if absf(ang) < 0.7 else 0.25
	tank.steer = clampf(-ang * 2.0, -1.0, 1.0)
	_check_stuck(delta)

func _check_stuck(delta: float) -> void:
	if unstick_time > 0.0:
		unstick_time -= delta
		tank.throttle = -0.6
		tank.steer = angle_side
		return
	if absf(tank.throttle) > 0.5 and absf(tank.speed) < 0.3:
		stuck_time += delta
		if stuck_time > 2.5:
			unstick_time = 2.5
			stuck_time = 0.0
	else:
		stuck_time = 0.0

func _drive(flat: Vector3, delta: float) -> void:
	var fwd: Vector3 = -tank.global_transform.basis.z
	fwd.y = 0
	var angle_to := fwd.signed_angle_to(flat.normalized(), Vector3.UP)  # + = enemy to the left
	if dist > preferred_range + 250.0:
		tank.throttle = 1.0 if absf(angle_to) < 0.8 else 0.3
		tank.steer = clampf(-angle_to * 2.0, -1.0, 1.0)
	elif dist < preferred_range - 350.0:
		tank.throttle = -0.7
		tank.steer = clampf(-angle_to * 2.0, -1.0, 1.0)
	else:
		_angle_hull(flat)
	_check_stuck(delta)

# ---------------------------------------------------------------- gunnery

func _gunner(delta: float, flat: Vector3) -> void:
	tank.want_fire = false
	if not (tank.crew_ok("gunner") or tank.crew_ok("commander")):
		return
	if player_commands and not engaged:
		# Wait for the commander to point out the target, then traverse onto it.
		if designated_dir == Vector3.ZERO:
			return
		tank.aim_toward(designated_dir, delta)
		var off := rad_to_deg(designated_dir.angle_to(flat.normalized()))
		if off < 12.0 and has_los:
			engaged = true
		return
	if player_commands and no_los_time > 10.0:
		engaged = false
		return
	var target := enemy_aim_point()
	var muzzle: Vector3 = tank.muzzle.global_position
	# Lead a moving target by its speed times the shell's flight time.
	var tof := muzzle.distance_to(target) / float(tank.current_ammo()["muzzle_velocity_ms"]) * 1.08
	target += Vector3(enemy.velocity.x, 0, enemy.velocity.z) * tof
	var d := Vector2(target.x - muzzle.x, target.z - muzzle.z).length() * range_err
	var h := target.y - muzzle.y
	var ammo: Dictionary = tank.current_ammo()
	var v := float(ammo["muzzle_velocity_ms"]) * exp(-float(ammo["drag_per_km"]) * d / 2000.0)
	var g := 9.81
	var disc := v * v * v * v - g * (g * d * d + 2.0 * h * v * v)
	var pitch := atan2(h, d)
	if disc >= 0.0:
		pitch = atan((v * v - sqrt(disc)) / (g * d))
	var flat_dir := Vector3(target.x - muzzle.x, 0, target.z - muzzle.z).normalized()
	flat_dir = flat_dir.rotated(Vector3.UP, deg_to_rad(aim_err_yaw))
	var dir := (flat_dir * cos(pitch) + Vector3.UP * sin(pitch + deg_to_rad(aim_err_pitch))).normalized()
	var err: float = tank.aim_toward(dir, delta)
	gun_on_target = err < 0.15 and has_los
	tank.want_fire = gun_on_target and tank.reload_left <= 0.0 and absf(tank.speed) < 1.0
	if tank.want_fire:
		_reroll()

func _line_of_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return tank.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Clock position of the enemy relative to the hull (12 = dead ahead).
func clock_position() -> int:
	var to_e: Vector3 = enemy.global_position - tank.global_position
	var local: Vector3 = tank.global_transform.basis.inverse() * to_e
	var ang := atan2(local.x, -local.z)  # + = right
	var c := int(round(ang / (PI / 6.0)))
	c = posmod(c, 12)
	return 12 if c == 0 else c
