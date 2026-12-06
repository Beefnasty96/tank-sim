## Simple AI: closes to fighting range, angles its hull, leads the gun for drop and fires.
extends RefCounted

var tank
var enemy
var rng := RandomNumberGenerator.new()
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

func _init(t, e) -> void:
	tank = t
	enemy = e
	rng.randomize()
	angle_side = 1.0 if rng.randf() < 0.5 else -1.0
	preferred_range = rng.randf_range(500.0, 900.0)
	_reroll()

func _reroll() -> void:
	aim_err_yaw = rng.randfn(0.0, 0.07)
	aim_err_pitch = rng.randfn(0.0, 0.03)
	range_err = rng.randfn(1.0, 0.02)

func update(delta: float) -> void:
	if not tank.alive:
		return
	if enemy == null or not enemy.alive:
		tank.throttle = 0.0
		tank.steer = 0.0
		tank.want_fire = false
		return
	var to_enemy: Vector3 = enemy.global_position - tank.global_position
	var flat := Vector3(to_enemy.x, 0, to_enemy.z)
	var dist := flat.length()
	_aim_and_fire(delta)
	no_los_time = 0.0 if has_los else no_los_time + delta
	if no_los_time > 6.0 and flank_point == null:
		# Can't see the enemy: move to a new spot off to one side.
		var side: Vector3 = flat.normalized().cross(Vector3.UP) * angle_side
		flank_point = tank.global_position + side * rng.randf_range(80.0, 160.0) + flat.normalized() * 60.0
		angle_side = -angle_side
	if flank_point != null:
		var to_pt: Vector3 = flank_point - tank.global_position
		to_pt.y = 0
		if to_pt.length() < 10.0 or has_los and no_los_time == 0.0 and to_pt.length() < 60.0:
			flank_point = null
		else:
			_drive_to(to_pt, delta)
			return
	_drive(flat, dist, delta)
	# Short halt to shoot: tanks of the era could not hit much on the move.
	if has_los and tank.reload_left <= 0.5 and dist < 1600.0 and unstick_time <= 0.0:
		tank.throttle = 0.0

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

func _drive(flat: Vector3, dist: float, delta: float) -> void:
	var fwd: Vector3 = -tank.global_transform.basis.z
	fwd.y = 0
	var angle_to := fwd.signed_angle_to(flat.normalized(), Vector3.UP)  # + = enemy to the left
	if unstick_time > 0.0:
		unstick_time -= delta
		tank.throttle = -0.6
		tank.steer = angle_side
		return
	if dist > preferred_range + 250.0:
		tank.throttle = 1.0 if absf(angle_to) < 0.8 else 0.3
		tank.steer = clampf(-angle_to * 2.0, -1.0, 1.0)
	elif dist < preferred_range - 350.0:
		tank.throttle = -0.7
		tank.steer = clampf(-angle_to * 2.0, -1.0, 1.0)
	else:
		# Hold position and angle the hull about 30 degrees to the threat.
		var want := deg_to_rad(30.0) * angle_side
		var err := angle_to - want
		tank.throttle = 0.0
		tank.steer = clampf(-err * 3.0, -1.0, 1.0) if absf(err) > 0.05 else 0.0
	if absf(tank.throttle) > 0.5 and absf(tank.speed) < 0.3:
		stuck_time += delta
		if stuck_time > 2.5:
			unstick_time = 2.5
			stuck_time = 0.0
	else:
		stuck_time = 0.0

func _aim_and_fire(delta: float) -> void:
	var target: Vector3 = enemy.global_position + Vector3.UP * (float(enemy.model["clearance"]) + float(enemy.model["hull_height"]) * 0.7)
	var muzzle: Vector3 = tank.muzzle.global_position
	has_los = _line_of_sight(muzzle, target)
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
	tank.want_fire = err < 0.15 and tank.reload_left <= 0.0 and has_los and absf(tank.speed) < 1.0
	if tank.want_fire:
		_reroll()

func _line_of_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return tank.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
