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
# How this crew fights, from what their tank was designed for (see EnemyDesigner.DOCTRINES).
var style := "push"  # push, hold (keep the range), flank, scoot (back off to reload)
var pick_ammo := false  # let the gunner call for the best round against this target
var sight_error := 1.0
var sight_spotting := 1.0
var vision := {"open": 1.0, "closed": 0.55}
var fire_speed := 1.0  # m/s: how fast the tank may be going when the gunner fires
var flank_time := 0.0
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

## A tank with nothing special about how easy it is to see or hear.
const PLAIN := {"seen": 1.0, "still": 1.0, "noise": 1.0, "flash": 1.0, "duck": 0.0}

func _init(t, e) -> void:
	tank = t
	enemy = e
	rng.randomize()
	angle_side = 1.0 if rng.randf() < 0.5 else -1.0
	preferred_range = rng.randf_range(500.0, 900.0)
	scan_phase = rng.randf() * TAU
	var doctrine := String(t.data.get("design", {}).get("doctrine", ""))
	if EnemyDesigner.DOCTRINES.has(doctrine):
		var info: Dictionary = EnemyDesigner.DOCTRINES[doctrine]
		preferred_range = rng.randf_range(info["range"][0], info["range"][1])
		style = info["style"]
	if t.data.has("sight"):
		sight_error = float(t.data["sight"]["error"])
		sight_spotting = float(t.data["sight"]["spotting"])
	vision = t.data.get("vision", vision)
	fire_speed = float(t.data.get("fire_speed_ms", 1.0))
	# Rough intelligence: "enemy armour reported over there", a few hundred metres out. A
	# better radio gives a better report.
	var off := float(t.data.get("report_error_m", 250.0))
	known_pos = e.global_position + Vector3(rng.randf_range(-off, off), 0, rng.randf_range(-off, off))
	_reroll()

func _reroll() -> void:
	var skill := sight_error * (1.0 if tank.crew_ok("gunner") else 2.0)  # commander on the gun is less practised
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
			if style == "flank":
				_halt_to_shoot()
			return
	flank_time -= delta
	var now := Time.get_ticks_msec() * 0.001
	if style == "flank" and flank_time <= 0.0 and dist < 1300.0 and dist > 200.0 and (not spotted or now - enemy.last_fire_time < 2.0):
		# Work round to the enemy's side, where the armor is thin: a dash while he reloads.
		flank_time = 20.0
		var fwd: Vector3 = -enemy.global_transform.basis.z if spotted else -flat.normalized()
		var beam := fwd.cross(Vector3.UP).normalized()
		if beam.dot(-flat) < 0.0:
			beam = -beam  # the nearer side
		flank_point = known_pos + beam * preferred_range
		return
	_drive(flat, delta)
	if style == "scoot" and has_los and tank.reload_left > 1.5 and unstick_time <= 0.0 and dist < preferred_range + 400.0:
		tank.throttle = -1.0  # shot is away: back off while the loader works
	_halt_to_shoot()

## Short halt to shoot: tanks of the era could not hit much on the move. A stabilized gun
## only has to slow down.
func _halt_to_shoot() -> void:
	if has_los and tank.reload_left <= 0.5 and dist < 1600.0 and unstick_time <= 0.0:
		tank.throttle = 0.0 if fire_speed < 3.0 else signf(tank.throttle) * minf(absf(tank.throttle), fire_speed * 3.6 / float(tank.data["top_speed_kmh"]) * 0.9)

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
	tank.want_fire = gun_on_target and tank.reload_left <= 0.0 and absf(tank.speed) < fire_speed
	_smoke_wait -= delta
	if tank.want_fire:
		_reroll()
		_next_round = _choose_round() if pick_ammo else -1
	if pick_ammo and _next_round >= 0 and tank.reload_left > tank.reload_time() - 0.5:
		tank.ammo_index = _next_round  # the next round is only just being picked up
		_next_round = -1

var _next_round := -1
var _smoke_wait := 15.0

## What the loader should pick up after this shot. A crew in trouble, or one whose shells
## bounce off, blinds the enemy with smoke (if it has any) and moves to a better place.
func _choose_round() -> int:
	var smoke: int = -1
	for i in tank.ammo_ids.size():
		if TankDB.ammo(tank.ammo_ids[i])["type"] == "SMOKE":
			smoke = i
	var best := _best_ammo()
	if TankDB.ammo(tank.ammo_ids[tank.ammo_index])["type"] == "SMOKE" and do_drive and not tank.immobilized:
		var to_e: Vector3 = known_pos - tank.global_position
		to_e.y = 0
		flank_point = tank.global_position + to_e.normalized().cross(Vector3.UP) * angle_side * 90.0 + to_e.normalized() * 40.0
		return best
	if smoke >= 0 and do_drive and _smoke_wait <= 0.0 and dist > 300.0:
		var in_trouble: bool = tank.casualties > 0 or tank.immobilized or tank.gun_broken or tank.health < 70.0
		if (in_trouble or best_value < 0.05) and rng.randf() < 0.5:
			_smoke_wait = 60.0
			return smoke
	return best

var best_value := 0.0  # how promising the best round looked last time

## The round with the best odds against the side of the enemy that is facing us.
func _best_ammo() -> int:
	var to_us: Vector3 = tank.global_position - enemy.global_position
	to_us.y = 0
	var fwd: Vector3 = -enemy.global_transform.basis.z
	fwd.y = 0
	var yaw := rad_to_deg(fwd.angle_to(to_us))
	var zones := ["hull_front_upper", "hull_front_lower", "turret_front"]
	if yaw > 130.0:
		zones = ["hull_rear", "turret_rear"]
		yaw = 180.0 - yaw
	elif yaw > 50.0:
		zones = ["hull_side_upper", "turret_side"]
		yaw = absf(90.0 - yaw)
	var best := 0
	var best_v := -1.0
	for i in tank.ammo_ids.size():
		var a := TankDB.ammo(tank.ammo_ids[i])
		if a["type"] == "SMOKE":
			continue
		var v := 0.0
		for z in zones:
			v += EnemyDesigner.shell_chance(a, enemy.data["armor"][z], dist, yaw)
		# Between rounds that would both get through, prefer the one that does more inside.
		v *= 1.0 + 0.4 * minf(float(a.get("filler_tnt_g", 0.0)) / 100.0, 1.0) + 0.15 * float(a["caliber_mm"]) / 100.0
		v += Ballistics.penetration_at(a, dist) * 0.0001
		if v > best_v:
			best = i
			best_v = v
	best_value = best_v
	if best_v < 0.05 and not enemy.immobilized and rng.randf() < 0.35:
		# Nothing gets through from here: stop it with a broken track instead.
		for i in tank.ammo_ids.size():
			if TankDB.ammo(tank.ammo_ids[i])["type"] in ["HE", "HESH"]:
				return i
	return best

func _line_of_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1 | SmokeCloud.SMOKE_LAYER)
	q.hit_from_inside = true  # standing in the smoke is no better than looking at it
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
		# Paint, nets, a quiet engine or a flash hider change how much that helps.
		var sig: Dictionary = enemy.data.get("signature", PLAIN)
		rate *= float(sig["seen"])
		if absf(enemy.speed) > 1.0:
			rate *= 1.0 + 0.5 * float(sig["noise"])
		else:
			rate *= float(sig["still"])
		if Time.get_ticks_msec() * 0.001 - enemy.last_fire_time < 6.0:
			rate *= 1.0 + 2.0 * float(sig["flash"])
		if d < 700.0:
			rate *= 1.0 - float(sig["duck"])  # machine guns, grenades and lamps keep heads down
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
	# Engines and tracks can be heard close by.
	elif not spotted and absf(enemy.speed) > 1.0 and d < 260.0 * float(enemy.data.get("signature", PLAIN)["noise"]) and fmod(unseen_time, 4.0) < delta:
		known_pos = enemy.global_position + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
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
		if role == "commander":  # small vision blocks see less than head out with binoculars
			quality *= float(vision["open"] if tank.hatch_open else vision["closed"])
		elif role == "gunner":
			quality *= sight_spotting
		else:
			quality *= float(vision.get("others", 1.0))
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
