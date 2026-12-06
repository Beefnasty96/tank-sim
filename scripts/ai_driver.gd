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
var has_los := false  # target spotted AND the gun has a clear line to it
var gun_on_target := false
var dist := 0.0

# Spotting: the crew only knows what someone in the tank can actually see from their
# station. Until then they work from a rough report, then from where they last saw it.
var spotted := false
var spot_level := 0.0  # builds up while a crewman can see the target, 1 = spotted
var unseen_time := 99.0  # seconds since any crewman last had eyes on it
var known_pos := Vector3.ZERO  # where the crew believes the enemy is
var seen_by := ""  # role of the crewman who saw it most recently
var _spot_tick := 0.0
var _visible_now := false
var scan_phase := 0.0

## Station view cones: half-angle (degrees, 180 = all round), what it is centred on, and how
## good it is at picking out a tank (magnification, field of view, clarity).
const STATIONS := {
	"commander": [180.0, "hull", 1.0],   # head out of the hatch, binoculars
	"gunner": [9.0, "gun", 1.3],         # magnified sight, narrow field
	"loader": [30.0, "turret", 0.4],     # one periscope
	"driver": [32.0, "hull", 0.5],       # vision port
	"radio": [15.0, "hull", 0.35],       # bow MG sight
}

func _init(t, e) -> void:
	tank = t
	enemy = e
	rng.randomize()
	angle_side = 1.0 if rng.randf() < 0.5 else -1.0
	preferred_range = rng.randf_range(500.0, 900.0)
	scan_phase = rng.randf() * TAU
	# Rough intelligence: "enemy armour reported over there", a few hundred metres out.
	known_pos = e.global_position + Vector3(rng.randf_range(-250, 250), 0, rng.randf_range(-250, 250))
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
	_update_spotting(delta)
	var to_enemy: Vector3 = known_pos - tank.global_position
	var flat := Vector3(to_enemy.x, 0, to_enemy.z)
	dist = flat.length()
	has_los = spotted and _line_of_sight(tank.muzzle.global_position, enemy_aim_point())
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
		if off < 12.0 and _line_of_sight(tank.muzzle.global_position, enemy_aim_point()):
			engaged = true  # commander's pointing puts the gunner's sight on it
			spotted = true
			spot_level = 1.0
			unseen_time = 0.0
		return
	if player_commands and no_los_time > 10.0:
		engaged = false
		return
	if not spotted:
		# Nobody can see it: the gunner sweeps his sight across the sector where it was
		# reported or last seen, which also gives his sight a chance to pick it up.
		scan_phase += delta * 0.35
		var sweep := deg_to_rad(28.0) * sin(scan_phase) if unseen_time > 4.0 else 0.0
		tank.aim_toward(flat.normalized().rotated(Vector3.UP, sweep), delta)
		gun_on_target = false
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

# ---------------------------------------------------------------- spotting

func _update_spotting(delta: float) -> void:
	_spot_tick -= delta
	if _spot_tick <= 0.0:
		_spot_tick = 0.2
		_visible_now = _crew_can_see()
	var d: float = tank.global_position.distance_to(enemy.global_position)
	if _visible_now:
		# Easier to pick out when close, moving, or just after it fired (flash and dust).
		var rate := 0.45 * pow(1500.0 / maxf(d, 150.0), 1.4)
		var factor: float = STATIONS[seen_by][2]
		if absf(enemy.speed) > 1.0:
			rate *= 1.5
		if Time.get_ticks_msec() * 0.001 - enemy.last_fire_time < 6.0:
			rate *= 3.0
		spot_level = minf(1.0, spot_level + rate * factor * _vis_frac * delta)
		if spot_level >= 1.0:
			spotted = true
	else:
		spot_level = maxf(0.0, spot_level - 0.15 * delta)
	if spotted and _visible_now:
		unseen_time = 0.0
		known_pos = enemy.global_position
	else:
		unseen_time += delta
		if spotted and unseen_time > 3.0:
			spotted = false  # lost sight of it; it may have moved
			spot_level = 0.5
	# Nothing seen for a long while: a fresh rough report comes over the radio.
	if not spotted and unseen_time > 25.0 and fmod(unseen_time, 25.0) < delta:
		known_pos = enemy.global_position + Vector3(rng.randf_range(-200, 200), 0, rng.randf_range(-200, 200))
	# A shell fired at us gives away roughly where it came from.
	if not spotted and Time.get_ticks_msec() * 0.001 - enemy.last_fire_time < 0.25 and d < 2500.0:
		known_pos = enemy.global_position + Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))

var _vis_frac := 0.0

## True if any crewman still at his post can see part of the enemy from his station.
func _crew_can_see() -> bool:
	var pts := [enemy.global_position + Vector3.UP * (float(enemy.model["clearance"]) + float(enemy.model["hull_height"]) * 0.6),
		enemy.turret.global_position + Vector3.UP * float(enemy.model["turret_height"]) * 0.6]
	var best := 0.0
	var best_role := ""
	for role in STATIONS:
		if not tank.crew_ok(role):
			continue
		var st: Array = STATIONS[role]
		var eye: Vector3 = tank.station_eye(role)
		var axis: Vector3
		match st[1]:
			"gun":
				axis = tank.barrel_dir()
			"turret":
				axis = -tank.turret.global_transform.basis.z
			_:
				axis = -tank.global_transform.basis.z
		var seen := 0
		for p in pts:
			var to_p: Vector3 = p - eye
			if float(st[0]) < 180.0 and rad_to_deg(axis.angle_to(to_p)) > float(st[0]):
				continue
			if _line_of_sight(eye, p):
				seen += 1
		var quality := float(st[2])
		if role == "commander" and not tank.hatch_open:
			quality *= 0.55  # small vision blocks instead of head out with binoculars
		var score := float(seen) / pts.size() * quality
		if score > best:
			best = score
			best_role = role
	if best_role != "":
		seen_by = best_role
		_vis_frac = best / float(STATIONS[best_role][2])
	return best > 0.0

## Clock position of the enemy relative to the hull (12 = dead ahead), as the crew knows it.
func clock_position() -> int:
	var to_e: Vector3 = known_pos - tank.global_position
	var local: Vector3 = tank.global_transform.basis.inverse() * to_e
	var ang := atan2(local.x, -local.z)  # + = right
	var c := int(round(ang / (PI / 6.0)))
	c = posmod(c, 12)
	return 12 if c == 0 else c
