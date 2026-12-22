## Detailed visual models, built from real scale dimensions (metres). The tank faces -Z,
## +X is the right-hand side, y = 0 is the ground. Hull parts go under the tank, turret parts
## under tank.turret (origin = turret ring centre on the hull roof) and gun parts under
## tank.gun_pivot (origin = trunnion). Armor hit zones are separate invisible plates.
class_name TankModels
extends RefCounted

const K := preload("res://scripts/mesh_kit.gd")

static func has_model(t) -> bool:
	return t.data.has("design") or t.tank_id in ["m4a3_75w", "t34_85", "panther_g"]

static func build(t) -> void:
	if t.data.has("design"):
		CustomModels.build(t)
		return
	var c: Array = t.model["color"]
	var base := Color(c[0], c[1], c[2])
	var m := {
		"base": t._mat(base),
		"turret": t._mat(base.lightened(0.04)),
		"dark": t._mat(base.darkened(0.35)),
		"track": t._mat(Color(0.16, 0.15, 0.14)),
		"rubber": t._mat(Color(0.1, 0.1, 0.1)),
		"metal": t._mat(Color(0.22, 0.22, 0.21)),
		"glass": t._mat(Color(0.15, 0.2, 0.22)),
	}
	var hull := Node3D.new()
	hull.name = "HullVisual"
	t.add_child(hull)
	var tur := Node3D.new()
	tur.name = "TurretVisual"
	t.turret.add_child(tur)
	var gun := Node3D.new()
	gun.name = "GunVisual"
	t.gun_pivot.add_child(gun)
	t.visuals.append_array([hull, tur, gun])
	match t.tank_id:
		"m4a3_75w":
			sherman_hull(hull, m)
			sherman_gear(hull, m)
			sherman_turret(tur, m)
			sherman_gun(gun, m)
		"t34_85":
			t34_hull(hull, m)
			t34_gear(hull, m)
			t34_turret(tur, m)
			t34_gun(gun, m)
		"panther_g":
			panther_hull(hull, m)
			panther_gear(hull, m)
			panther_turret(tur, m)
			panther_gun(gun, m)
	for n in [hull, tur, gun]:
		K.merge(n)

# ------------------------------------------------------------------ shared parts

static func _tracks(hull: Node3D, x: float, width: float, path: PackedVector2Array, m: Dictionary) -> void:
	for s in [-1.0, 1.0]:
		K.track_loop(hull, path, s * x, width, 0.07, m["track"])

## Track path: top run from front to rear, wrap round the rear wheel, bottom run, wrap the front.
static func _track_path(front_z: float, front_y: float, front_r: float, rear_z: float, rear_y: float, rear_r: float,
		top_pts: PackedVector2Array, bottom_front_z: float, bottom_rear_z: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	p.append_array(K.arc(front_z, front_y, front_r, -PI * 0.5, 0.0, 3))
	p.append_array(top_pts)
	p.append_array(K.arc(rear_z, rear_y, rear_r, 0.0, PI * 0.75, 4))
	p.append(Vector2(bottom_rear_z, 0.035))
	p.append(Vector2(bottom_front_z, 0.035))
	p.append_array(K.arc(front_z, front_y, front_r, PI * 1.25, PI * 1.5, 2))
	return p

static func _gun_barrel(gun: Node3D, length: float, r_breech: float, r_muzzle: float, m: Material, start := 0.25) -> void:
	K.cyl(gun, r_muzzle, r_breech, length - start, Vector3(0, 0, -start - (length - start) * 0.5), m, Vector3(-90, 0, 0), 12)

static func _periscope(parent: Node3D, pos: Vector3, m: Dictionary, yaw := 0.0) -> void:
	K.box(parent, Vector3(0.14, 0.08, 0.1), pos, m["dark"], Vector3(0, yaw, 0))
	K.box(parent, Vector3(0.12, 0.04, 0.01), pos + Vector3(0, 0.01, -0.051).rotated(Vector3.UP, deg_to_rad(yaw)), m["glass"], Vector3(0, yaw, 0))

static func _mg(parent: Node3D, pos: Vector3, length: float, m: Material) -> void:
	K.cyl(parent, 0.012, 0.016, length, pos + Vector3(0, 0, -length * 0.5), m, Vector3(-90, 0, 0), 6)

# ------------------------------------------------------------------ M4A3 (75)W Sherman
# Hull 5.89 m long, 2.62 m wide, roof about 1.98 m, 47° glacis, bulbous cast transmission
# cover, front drive sprocket, three VVSS bogies per side (tall brackets, volute springs,
# return roller on top), rounded cast turret with M34 mantlet. Proportions checked against
# reference photos: turret ring near mid-hull, muzzle about level with the nose.

static func _vvss_bogie(hull: Node3D, x: float, s: float, bz: float, m: Dictionary) -> void:
	var o := s  # outward direction
	for wz in [-0.32, 0.32]:
		K.wheel(hull, 0.254, 0.24, Vector3(x, 0.32, bz + wz), m["rubber"], m["base"], o)
		for i in 6:  # open spoked road wheel look
			K.box(hull, Vector3(0.02, 0.04, 0.38), Vector3(x + o * 0.125, 0.32, bz + wz), m["dark"], Vector3(i * 30.0, 0, 0))
		# Wheel arm from the bracket down to the axle.
		K.box(hull, Vector3(0.06, 0.09, 0.42), Vector3(x - o * 0.14, 0.4, bz + wz * 0.55), m["base"], Vector3(-signf(wz) * 28.0, 0, 0))
	# Tall cast bracket between the wheels, flush with their outer face, with the volute
	# spring housings either side and the return roller on a skid at the top.
	K.box(hull, Vector3(0.16, 0.5, 0.26), Vector3(x + o * 0.02, 0.62, bz), m["base"])
	K.box(hull, Vector3(0.2, 0.1, 0.36), Vector3(x + o * 0.02, 0.88, bz + 0.02), m["base"])
	K.box(hull, Vector3(0.12, 0.3, 0.18), Vector3(x + o * 0.06, 0.62, bz), m["base"], Vector3(0, 0, 0))
	for sz in [-0.15, 0.15]:
		K.cyl(hull, 0.075, 0.085, 0.24, Vector3(x + o * 0.03, 0.47, bz + sz), m["base"], Vector3.ZERO, 10)
		K.box(hull, Vector3(0.05, 0.22, 0.06), Vector3(x + o * 0.11, 0.55, bz + sz * 1.3), m["base"], Vector3(-signf(sz) * 20.0, 0, 0))
	K.cyl(hull, 0.1, 0.1, 0.16, Vector3(x, 0.92, bz + 0.2), m["rubber"], Vector3(0, 0, 90), 12)
	K.cyl(hull, 0.06, 0.06, 0.2, Vector3(x, 0.92, bz + 0.2), m["base"], Vector3(0, 0, 90), 8)
	K.box(hull, Vector3(0.16, 0.05, 0.32), Vector3(x, 0.95, bz - 0.12), m["base"])

static func _shackle(parent: Node3D, pos: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation_degrees = rot
	parent.add_child(h)
	for dx in [-0.05, 0.05]:
		K.box(h, Vector3(0.025, 0.12, 0.025), Vector3(dx, -0.04, 0), m)
	K.box(h, Vector3(0.13, 0.025, 0.025), Vector3(0, -0.1, 0), m)
	K.box(h, Vector3(0.16, 0.05, 0.06), Vector3(0, 0.03, 0.02), m)

static func sherman_hull(hull: Node3D, m: Dictionary) -> void:
	var roof := 1.92
	var white := K.mat(Color(0.92, 0.92, 0.9))
	# Lower hull between the tracks.
	K.prism(hull, PackedVector2Array([Vector2(-2.5, 0.45), Vector2(2.5, 0.45), Vector2(2.8, 1.03),
		Vector2(-2.6, 1.03)]), -0.86, 0.86, m["base"])
	# Upper hull: 47° glacis from the nose up to the roof, flat roof, vertical rear plate.
	# Rear plate leans in about 20° (bottom further back), so each side panel ends in a
	# slanted edge, as on the real welded M4A3 hull.
	# The top is level over the fighting compartment, then slopes down towards the rear.
	var deck_start := 0.3
	var rear_top := roof - 0.24
	var slope := atan2(roof - rear_top, 2.52 - deck_start)
	K.prism(hull, PackedVector2Array([Vector2(-2.74, 1.12), Vector2(-1.86, roof), Vector2(deck_start, roof),
		Vector2(2.52, rear_top), Vector2(2.84, 1.03), Vector2(-2.66, 1.03)]), -1.31, 1.31, m["base"])
	for s in [-1.0, 1.0]:
		# Heavy lip along the bottom of each sponson and a weld flange along the top edge.
		K.box(hull, Vector3(0.05, 0.06, 5.5), Vector3(s * 1.32, 1.04, 0.09), m["base"])
		K.box(hull, Vector3(0.04, 0.03, 2.16), Vector3(s * 1.315, roof - 0.015, -0.78), m["base"])
		K.box(hull, Vector3(0.04, 0.03, 2.24), Vector3(s * 1.315, (roof + rear_top) * 0.5 - 0.015, (deck_start + 2.52) * 0.5), m["base"], Vector3(rad_to_deg(slope), 0, 0))
	# Bulbous cast transmission cover: a fat half-round nose with flanges and final drive bulges.
	K.cyl(hull, 0.44, 0.44, 2.02, Vector3(0, 0.78, -2.5), m["base"], Vector3(0, 0, 90), 20)
	K.box(hull, Vector3(2.1, 0.06, 0.1), Vector3(0, 1.14, -2.78), m["base"], Vector3(-47, 0, 0))
	for x in [-0.55, 0.0, 0.55]:
		K.box(hull, Vector3(0.04, 0.04, 0.9), Vector3(x, 0.78, -2.5), m["dark"])  # bolted joints
	for s in [-1.0, 1.0]:
		K.sphere(hull, 0.3, 0.6, Vector3(s * 0.88, 0.76, -2.55), m["base"])  # final drive housings
	_shackle(hull, Vector3(-0.55, 0.42, -2.88), m["base"], Vector3(-30, 0, 0))
	_shackle(hull, Vector3(0.55, 0.42, -2.88), m["base"], Vector3(-30, 0, 0))
	_shackle(hull, Vector3(-1.1, 1.22, -2.72), m["base"], Vector3(-47, 0, 0))
	_shackle(hull, Vector3(1.1, 1.22, -2.72), m["base"], Vector3(-47, 0, 0))
	# Glacis: bow MG ball housing (right), headlights with brush guards, lifting rings, hatches.
	K.sphere(hull, 0.2, 0.3, Vector3(0.55, 1.58, -2.3), m["base"])
	K.cyl(hull, 0.07, 0.07, 0.08, Vector3(0.55, 1.6, -2.45), m["dark"], Vector3(-90, 0, 0))
	_mg(hull, Vector3(0.55, 1.6, -2.5), 0.3, m["metal"])
	for x in [-0.95, 0.95]:
		K.cyl(hull, 0.07, 0.07, 0.08, Vector3(x, 1.38, -2.55), m["glass"], Vector3(-90 + 47, 0, 0))
		K.box(hull, Vector3(0.2, 0.025, 0.12), Vector3(x, 1.5, -2.5), m["base"], Vector3(-47, 0, 0))
		for dx in [-0.09, 0.09]:
			K.box(hull, Vector3(0.025, 0.2, 0.025), Vector3(x + dx, 1.4, -2.6), m["base"], Vector3(-20, 0, 0))
	for x in [-0.4, 0.15]:
		_shackle(hull, Vector3(x, 1.85, -1.98), m["base"], Vector3(-47, 0, 0))
	for x in [-0.55, 0.55]:
		K.box(hull, Vector3(0.62, 0.06, 0.5), Vector3(x, roof + 0.02, -1.55), m["base"])
		_periscope(hull, Vector3(x, roof + 0.08, -1.73), m)
		_periscope(hull, Vector3(x + 0.2, roof + 0.08, -1.4), m)
	K.cyl(hull, 0.06, 0.07, 0.08, Vector3(-0.05, roof + 0.03, -1.0), m["dark"])  # ventilator
	# Fenders: front fenders angle down over the tracks, rear fenders flat.
	for s in [-1.0, 1.0]:
		K.box(hull, Vector3(0.46, 0.03, 0.75), Vector3(s * 1.1, 1.04, -2.92), m["base"], Vector3(18, 0, 0))
		K.box(hull, Vector3(0.42, 0.025, 0.25), Vector3(s * 1.08, 1.04, 2.96), m["base"])
		# Pioneer tools on the sponson side: shovel, pick handle, crowbar with brackets.
		var tx0: float = s * 1.345
		K.cyl(hull, 0.02, 0.02, 1.25, Vector3(tx0, 1.55, 0.95), m["dark"], Vector3(90, 0, 0), 6)
		K.box(hull, Vector3(0.02, 0.2, 0.25), Vector3(tx0, 1.5, 1.68), m["base"])
		K.cyl(hull, 0.018, 0.018, 1.4, Vector3(tx0, 1.35, 0.85), m["dark"], Vector3(90, 0, 0), 6)
		for bz in [0.4, 1.3]:
			K.box(hull, Vector3(0.04, 0.3, 0.04), Vector3(tx0 - s * 0.01, 1.45, bz), m["base"])
		# Stars on the hull sides.
		if not m.has("custom"):
			K.star(hull, 0.3, Vector3(s * 1.318, 1.47, -0.55), Vector3(0, s * 90.0, 0), white)
	if not m.has("custom"):
		K.star(hull, 0.26, Vector3(-0.35, 1.53, -2.345), Vector3(-133, 0, 0), white)
	# Engine deck (on the slope): hinged top plates, filler caps, the big rear grille doors.
	var deck := Node3D.new()
	deck.position = Vector3(0, roof, deck_start)
	deck.rotation_degrees = Vector3(rad_to_deg(slope), 0, 0)
	hull.add_child(deck)
	K.box(deck, Vector3(2.0, 0.05, 0.9), Vector3(0, 0.02, 0.8), m["base"])
	K.box(deck, Vector3(0.04, 0.02, 0.9), Vector3(0, 0.05, 0.8), m["dark"])
	K.box(deck, Vector3(2.1, 0.035, 0.85), Vector3(0, 0.015, 1.72), m["dark"])
	for i in 8:
		K.box(deck, Vector3(2.05, 0.02, 0.03), Vector3(0, 0.04, 1.37 + i * 0.1), m["base"])
	for x in [-0.95, 0.95]:
		K.cyl(deck, 0.08, 0.08, 0.04, Vector3(x, 0.03, 0.4), m["dark"])
		K.cyl(deck, 0.06, 0.06, 0.04, Vector3(x * 0.6, 0.03, 1.2), m["dark"])
	# Rear plate: two air cleaners, tail lights with guards, tow pintle; below it the
	# exhaust deflector over the lower hull and the idler brackets.
	var rp := Node3D.new()  # aligned with the sloped rear plate, +Z pointing out of it
	rp.position = Vector3(0, (rear_top + 1.03) * 0.5, 2.68)
	rp.rotation_degrees = Vector3(-rad_to_deg(atan2(2.84 - 2.52, rear_top - 1.03)), 0, 0)
	hull.add_child(rp)
	for x in [-0.72, 0.72]:
		K.cyl(rp, 0.15, 0.15, 0.5, Vector3(x, -0.02, 0.17), m["base"], Vector3.ZERO, 12)
		K.cyl(rp, 0.16, 0.16, 0.04, Vector3(x, 0.24, 0.17), m["base"], Vector3.ZERO, 12)
		K.box(rp, Vector3(0.06, 0.4, 0.12), Vector3(x, -0.02, 0.06), m["base"])
	for x in [-1.12, 1.12]:
		K.box(rp, Vector3(0.12, 0.09, 0.07), Vector3(x, 0.18, 0.05), m["dark"])
		K.box(rp, Vector3(0.18, 0.02, 0.12), Vector3(x, 0.26, 0.07), m["base"])
		for dx in [-0.08, 0.08]:
			K.box(rp, Vector3(0.02, 0.15, 0.02), Vector3(x + dx, 0.19, 0.12), m["base"])
	K.box(rp, Vector3(0.3, 0.12, 0.12), Vector3(0, -0.28, 0.07), m["dark"])  # tow pintle
	K.box(hull, Vector3(2.0, 0.34, 0.05), Vector3(0, 0.84, 2.92), m["base"], Vector3(38, 0, 0))  # exhaust deflector
	for s in [-1.0, 1.0]:
		K.box(hull, Vector3(0.18, 0.5, 0.36), Vector3(s * 0.88, 0.62, 2.4), m["base"])  # idler bracket
		K.cyl(hull, 0.06, 0.06, 0.5, Vector3(s * 0.95, 0.4, 2.42), m["dark"], Vector3(0, 0, 90), 8)

static func sherman_gear(hull: Node3D, m: Dictionary) -> void:
	# Running gear: 420 mm track at x = 1.10, front sprocket, rear idler, three bogies.
	var tx := 1.10
	for s in [-1.0, 1.0]:
		for bz in [-1.92, -0.37, 1.23]:
			_vvss_bogie(hull, s * tx, s, bz, m)
		K.sprocket(hull, 0.33, 0.28, Vector3(s * tx, 0.74, -2.62), m["base"], m["dark"])
		K.wheel(hull, 0.27, 0.24, Vector3(s * tx, 0.4, 2.42), m["rubber"], m["base"], s)
	var top := PackedVector2Array([Vector2(-2.25, 1.0), Vector2(-1.75, 0.99), Vector2(-0.2, 0.99), Vector2(1.4, 0.99), Vector2(2.1, 0.86)])
	_tracks(hull, tx, 0.42, _track_path(-2.62, 0.74, 0.39, 2.42, 0.4, 0.33, top, -2.15, 1.95), m)
	# Track shoe grousers along the visible runs.
	for s in [-1.0, 1.0]:
		for i in 26:
			var z := -2.1 + i * 0.16
			K.box(hull, Vector3(0.42, 0.03, 0.05), Vector3(s * tx, 0.0, z), m["track"])
			if z > -2.2 and z < 1.5:
				K.box(hull, Vector3(0.42, 0.03, 0.05), Vector3(s * tx, 1.04, z), m["track"])

static func sherman_turret(tur: Node3D, m: Dictionary) -> void:
	var white := K.mat(Color(0.92, 0.92, 0.9))
	# Rounded cast turret: tall, slightly narrower at the front, rounded overhang at the back.
	var rings := [
		[0.0, K.outline(0.94, 1.0, 0.95, 1.15, 2.2, 36)],
		[0.18, K.outline(1.0, 1.05, 1.02, 1.22, 2.2, 36)],
		[0.48, K.outline(1.02, 1.06, 1.03, 1.24, 2.25, 36)],
		[0.68, K.outline(0.95, 1.0, 0.95, 1.17, 2.25, 36)],
		[0.82, K.outline(0.82, 0.88, 0.8, 1.03, 2.2, 36)],
		[0.91, K.outline(0.64, 0.7, 0.6, 0.84, 2.1, 36)],
		[0.95, K.outline(0.42, 0.48, 0.38, 0.6, 2.0, 36)],
	]
	K.loft(tur, rings, m["turret"])
	# Commander's split hatch ring (right), loader's hatch (left), periscopes, .50 cal on a pintle.
	if not m.has("custom"):
		K.cyl(tur, 0.34, 0.36, 0.08, Vector3(0.35, 0.95, 0.3), m["turret"])
		K.box(tur, Vector3(0.3, 0.05, 0.58), Vector3(0.2, 1.01, 0.3), m["turret"], Vector3(0, 0, 18))
		K.box(tur, Vector3(0.3, 0.05, 0.58), Vector3(0.52, 1.01, 0.3), m["turret"], Vector3(0, 0, -18))
	K.box(tur, Vector3(0.42, 0.05, 0.52), Vector3(-0.38, 0.94, 0.15), m["turret"])
	_periscope(tur, Vector3(-0.45, 0.95, -0.32), m)
	_periscope(tur, Vector3(0.32, 0.97, -0.3), m)
	K.cyl(tur, 0.07, 0.08, 0.09, Vector3(0.0, 0.97, -0.05), m["turret"])  # roof ventilator
	if not m.has("custom"):
		K.cyl(tur, 0.025, 0.03, 0.42, Vector3(0.55, 1.17, 0.62), m["metal"], Vector3.ZERO, 6)
		K.box(tur, Vector3(0.11, 0.13, 0.5), Vector3(0.55, 1.42, 0.55), m["metal"])
		_mg(tur, Vector3(0.55, 1.43, 0.32), 1.05, m["metal"])
		K.box(tur, Vector3(0.14, 0.14, 0.2), Vector3(0.68, 1.34, 0.62), m["base"])  # ammo box
	K.cyl(tur, 0.05, 0.06, 0.06, Vector3(-0.25, 0.95, 0.95), m["dark"])  # antenna base
	K.cyl(tur, 0.006, 0.006, 2.6, Vector3(-0.25, 2.24, 0.95), m["metal"], Vector3.ZERO, 4)
	K.cyl(tur, 0.06, 0.06, 0.05, Vector3(-1.04, 0.5, -0.3), m["dark"], Vector3(0, 0, 90))  # pistol port
	for s in ([-1.0, 1.0] if not m.has("custom") else []):
		K.star(tur, 0.26, Vector3(s * 1.065, 0.45, 0.2), Vector3(0, s * 90.0, 0), white)

static func sherman_gun(gun: Node3D, m: Dictionary) -> void:
	# Gun: rotor shield set into the turret front, rounded M34 mantlet projecting forward,
	# 75 mm M3, coax MG and telescope ports. Everything overlaps the turret so no gap shows.
	K.box(gun, Vector3(0.98, 0.56, 0.42), Vector3(0, -0.02, 0.12), m["turret"])
	var mrings := []
	for i in 5:
		var d := -0.15 + float(i) * 0.1
		var shrink := 0.0 if i < 3 else (i - 2) * 0.03
		mrings.append([d, K.outline(0.36 - shrink, 0.36 - shrink, 0.25 - shrink, 0.25 - shrink, 4.0, 20)])
	var mant := Node3D.new()
	mant.rotation_degrees = Vector3(-90, 0, 0)  # rings step forward (-Z)
	mant.position = Vector3(0, -0.02, 0.0)
	gun.add_child(mant)
	K.loft(mant, mrings, m["turret"])
	K.cyl(gun, 0.085, 0.1, 0.24, Vector3(0, 0, -0.33), m["turret"], Vector3(-90, 0, 0), 12)
	_gun_barrel(gun, 1.95, 0.063, 0.055, m["turret"], 0.4)
	K.cyl(gun, 0.066, 0.066, 0.06, Vector3(0, 0, -1.92), m["turret"], Vector3(-90, 0, 0), 12)
	K.cyl(gun, 0.03, 0.03, 0.06, Vector3(-0.2, 0.0, -0.27), m["dark"], Vector3(-90, 0, 0), 8)
	K.cyl(gun, 0.03, 0.03, 0.06, Vector3(0.18, 0.1, -0.27), m["glass"], Vector3(-90, 0, 0), 8)

# ------------------------------------------------------------------ T-34-85
# Hull 6.10 m long, 3.00 m wide, 2.72 m high; 60° glacis, 40° upper sides, five 830 mm
# Christie road wheels per side, rear drive sprocket, long cast turret with rear cupola.

static func t34_hull(hull: Node3D, m: Dictionary) -> void:
	var roof := 1.62
	var fy := 0.95  # fender / sponson floor height
	var hwb := 1.47  # upper hull half width at the fender line
	var slope := tan(deg_to_rad(40.0))  # side plates lean 40° inward
	K.prism(hull, PackedVector2Array([Vector2(-3.05, fy), Vector2(-2.32, 0.4), Vector2(2.55, 0.4),
		Vector2(3.05, fy)]), -1.0, 1.0, m["base"])
	# Upper hull lofted front to rear so the 60° glacis, 40° side plates and 47° rear plate
	# meet in real edges: every slice is a trapezoid, wide at the fenders and narrow at the roof.
	var slices := [[-3.07, fy + 0.02], [-1.89, roof], [1.55, roof], [2.4, roof - 0.04], [3.07, fy + 0.02]]
	var urings := []
	for sl in slices:
		var top: float = sl[1]
		var hwt: float = hwb - (top - fy) * slope
		urings.append([-float(sl[0]), PackedVector2Array([Vector2(-hwb, fy), Vector2(hwb, fy),
			Vector2(hwt, top), Vector2(-hwt, top)])])
	var up := Node3D.new()
	up.rotation_degrees = Vector3(-90, 0, 0)  # loft axis becomes -Z, ring points become (x, y)
	hull.add_child(up)
	K.loft(up, urings, m["base"], false)
	for s in [-1.0, 1.0]:
		K.box(hull, Vector3(0.52, 0.03, 6.0), Vector3(s * 1.24, fy - 0.01, 0.0), m["base"])  # sponson floor / fender
		# Front mudguards bent up ahead of the idler, rear mudguards angled down.
		K.box(hull, Vector3(0.52, 0.03, 0.55), Vector3(s * 1.24, fy + 0.06, -3.25), m["base"], Vector3(-14, 0, 0))
		K.box(hull, Vector3(0.52, 0.03, 0.3), Vector3(s * 1.24, fy - 0.04, 3.13), m["base"], Vector3(-20, 0, 0))
		# Hand rails along the side plates.
		K.box(hull, Vector3(0.03, 0.03, 2.2), Vector3(s * (hwb - 0.45 * slope - 0.03), fy + 0.45, -0.6), m["dark"], Vector3(0, 0, -s * 40.0))
	# Glacis: driver's hatch (left), bow MG ball (right), headlight, spare track links.
	var gl := Node3D.new()  # glacis frame: local +Z runs up the plate, +Y is its outward normal
	gl.position = Vector3(0, fy, -3.05)
	gl.rotation_degrees = Vector3(-rad_to_deg(atan2(roof - fy, 3.05 - 1.89)), 0, 0)
	hull.add_child(gl)
	K.box(gl, Vector3(0.62, 0.06, 0.5), Vector3(-0.42, 0.03, 0.85), m["base"])  # driver's hatch
	K.box(gl, Vector3(0.12, 0.08, 0.06), Vector3(-0.58, 0.08, 0.98), m["glass"])
	K.box(gl, Vector3(0.12, 0.08, 0.06), Vector3(-0.26, 0.08, 0.98), m["glass"])
	K.sphere(gl, 0.14, 0.2, Vector3(0.52, 0.04, 0.85), m["dark"], true)
	_mg(hull, Vector3(0.52, 1.42, -2.42), 0.35, m["metal"])
	for i in 6:  # spare track links across the lower glacis
		K.box(gl, Vector3(0.26, 0.05, 0.17), Vector3(-0.68 + i * 0.27, 0.025, 0.28), m["track"])
	K.cyl(hull, 0.09, 0.09, 0.12, Vector3(-0.98, 1.3, -2.55), m["dark"], Vector3(-30, 0, 0))  # headlight
	K.box(hull, Vector3(0.04, 0.04, 0.3), Vector3(-0.95, 1.08, -2.98), m["dark"])  # tow hooks
	K.box(hull, Vector3(0.04, 0.04, 0.3), Vector3(0.95, 1.08, -2.98), m["dark"])
	# Engine deck: central hatch, louvres; rear plate with round hatch and two exhausts.
	K.box(hull, Vector3(0.9, 0.04, 1.0), Vector3(0, roof + 0.02, 0.95), m["dark"])
	for s in [-1.0, 1.0]:
		K.box(hull, Vector3(0.45, 0.03, 1.3), Vector3(s * 0.6, roof + 0.01, 1.05), m["dark"])
	K.box(hull, Vector3(1.5, 0.04, 0.5), Vector3(0, roof - 0.01, 2.05), m["dark"], Vector3(-3, 0, 0))
	var rp_ang := rad_to_deg(atan2(3.05 - 2.4, roof - 0.04 - fy))
	K.cyl(hull, 0.3, 0.3, 0.05, Vector3(0, 1.28, 2.75), m["dark"], Vector3(90 - rp_ang, 0, 0))
	for x in [-0.6, 0.6]:
		K.cyl(hull, 0.075, 0.085, 0.22, Vector3(x, 1.0, 3.05), m["metal"], Vector3(80, 0, 0))
	# External fuel drums lying on the rear side plates: two on the right, one on the left.
	if not m.has("custom"):
		var dy := fy + 0.36
		var dx := hwb - 0.36 * slope + 0.14
		for z in [1.25, 2.25]:
			K.cyl(hull, 0.2, 0.2, 0.8, Vector3(dx, dy + 0.06, z), m["dark"], Vector3(90, 0, 0), 14)
		K.cyl(hull, 0.2, 0.2, 0.8, Vector3(-dx, dy + 0.06, 2.25), m["dark"], Vector3(90, 0, 0), 14)

static func t34_gear(hull: Node3D, m: Dictionary) -> void:
	# Running gear: 500 mm track centred at x = 1.25, five big 830 mm Christie wheels
	# (track runs straight on top of them, no return rollers), front idler, rear sprocket.
	var tx := 1.25
	var wheels := [-1.95, -0.98, 0.04, 0.97, 1.9]
	for s in [-1.0, 1.0]:
		for wz in wheels:
			K.wheel(hull, 0.415, 0.3, Vector3(s * tx, 0.475, wz), m["rubber"], m["base"], s)
			K.cyl(hull, 0.09, 0.09, 0.08, Vector3(s * (tx + 0.17), 0.475, wz), m["dark"], Vector3(0, 0, 90), 10)
			for i in 6:  # spider spokes on the cast wheel
				var a := TAU * i / 6.0
				K.box(hull, Vector3(0.02, 0.06, 0.58), Vector3(s * (tx + 0.155), 0.475, wz), m["dark"], Vector3(rad_to_deg(a), 0, 0))
		K.sprocket(hull, 0.33, 0.28, Vector3(s * tx, 0.6, 2.68), m["dark"], m["metal"])
		K.wheel(hull, 0.36, 0.26, Vector3(s * tx, 0.56, -2.72), m["rubber"], m["base"], s)
		for i in 6:
			var a := TAU * i / 6.0
			K.box(hull, Vector3(0.02, 0.05, 0.5), Vector3(s * (tx + 0.135), 0.56, -2.72), m["dark"], Vector3(rad_to_deg(a), 0, 0))
	var top := PackedVector2Array()
	for wz in wheels:
		top.append(Vector2(wz - 0.25, 0.925))
		top.append(Vector2(wz + 0.25, 0.925))
	_tracks(hull, tx, 0.5, _track_path(-2.72, 0.56, 0.41, 2.68, 0.6, 0.4, top, -2.3, 2.25), m)

static func t34_turret(tur: Node3D, m: Dictionary) -> void:
	# Turret: long cast shape, near-vertical sides, big rear bustle, flat roof.
	# Top view from the blueprint: widest just behind the mantlet, sides taper to a narrower
	# rounded rear; the bustle overhangs, so the bottom slice is shorter at the back.
	var rings := [
		[0.0, K.outline(0.95, 0.78, 1.0, 1.28, 2.4, 32)],
		[0.12, K.outline(1.03, 0.86, 1.08, 1.5, 2.4, 32)],
		[0.45, K.outline(1.0, 0.85, 1.07, 1.5, 2.5, 32)],
		[0.68, K.outline(0.9, 0.78, 0.98, 1.42, 2.6, 32)],
		[0.78, K.outline(0.78, 0.7, 0.86, 1.32, 2.6, 32)],
	]
	K.loft(tur, rings, m["turret"])
	# Commander's cupola (left rear) with vision slits and a hatch, two roof vents, loader periscope.
	if not m.has("custom"):
		K.cyl(tur, 0.3, 0.32, 0.24, Vector3(-0.45, 0.9, 0.55), m["turret"])
		K.cyl(tur, 0.28, 0.28, 0.05, Vector3(-0.45, 1.04, 0.55), m["dark"])
		for i in 5:
			var a := TAU * i / 5.0
			K.box(tur, Vector3(0.08, 0.04, 0.03), Vector3(-0.45 + cos(a) * 0.32, 0.92, 0.55 + sin(a) * 0.32), m["glass"], Vector3(0, -rad_to_deg(a) + 90.0, 0))
	for z in [0.95, 1.2]:
		K.cyl(tur, 0.06, 0.07, 0.1, Vector3(0.0, 0.85, z), m["dark"])
		K.sphere(tur, 0.13, 0.12, Vector3(0.0, 0.9, z), m["turret"], true)
	K.box(tur, Vector3(0.5, 0.04, 0.6), Vector3(0.42, 0.81, 0.3), m["dark"])
	_periscope(tur, Vector3(0.45, 0.85, -0.2), m)
	_periscope(tur, Vector3(-0.45, 0.84, -0.25), m)
	for s in [-1.0, 1.0]:  # grab rails
		K.box(tur, Vector3(0.03, 0.03, 1.2), Vector3(s * 1.0, 0.55, 0.2), m["dark"])

static func t34_gun(gun: Node3D, m: Dictionary) -> void:
	# Gun: curved cast mantlet, 85 mm ZiS-S-53 (no muzzle brake), coaxial DT.
	K.cyl(gun, 0.34, 0.34, 0.8, Vector3(0, -0.02, 0.05), m["turret"], Vector3(0, 0, 90), 16)
	K.box(gun, Vector3(0.7, 0.52, 0.34), Vector3(0, -0.02, -0.15), m["turret"])
	K.cyl(gun, 0.15, 0.18, 0.4, Vector3(0, 0, -0.5), m["turret"], Vector3(-90, 0, 0), 14)
	_gun_barrel(gun, 3.4, 0.075, 0.06, m["turret"], 0.65)
	_mg(gun, Vector3(0.18, 0.02, -0.38), 0.3, m["metal"])
	K.box(gun, Vector3(0.07, 0.07, 0.06), Vector3(-0.2, 0.1, -0.36), m["glass"])

# ------------------------------------------------------------------ Panther Ausf. G
# Hull 6.87 m long, 3.27 m wide, 2.99 m high; 55° glacis, 30° sides, eight 860 mm
# interleaved road wheels per side, front sprocket, no side skirts (as in Chris's references).

static func panther_hull(hull: Node3D, m: Dictionary) -> void:
	var roof := 1.95
	var fy := 1.08  # fender line where the sloped side plates start
	var hwb := 1.6
	var slope := tan(deg_to_rad(30.0))  # upper side plates lean 30° inward
	K.prism(hull, PackedVector2Array([Vector2(-3.43, fy), Vector2(-2.8, 0.56), Vector2(3.0, 0.56),
		Vector2(3.4, fy)]), -1.0, 1.0, m["base"])
	# Upper hull lofted front to rear: long 55° glacis, flat roof and engine deck, rear plate
	# undercut 30°, sides sloped 30°. Each slice is a trapezoid so the plates meet in real edges.
	var slices := [[-3.45, fy + 0.02], [-2.07, roof], [3.05, roof], [3.42, fy + 0.02]]
	var urings := []
	for sl in slices:
		var top: float = sl[1]
		var hwt: float = hwb - (top - fy) * slope
		urings.append([-float(sl[0]), PackedVector2Array([Vector2(-hwb, fy), Vector2(hwb, fy),
			Vector2(hwt, top), Vector2(-hwt, top)])])
	var up := Node3D.new()
	up.rotation_degrees = Vector3(-90, 0, 0)
	hull.add_child(up)
	K.loft(up, urings, m["base"], false)
	for s in [-1.0, 1.0]:
		K.box(hull, Vector3(0.62, 0.03, 6.6), Vector3(s * 1.36, fy - 0.01, 0.0), m["base"])  # fender
		K.box(hull, Vector3(0.62, 0.03, 0.5), Vector3(s * 1.36, fy + 0.05, -3.5), m["base"], Vector3(-12, 0, 0))
		# Lower side plates run past the nose as "ears" carrying the tow shackles.
		K.box(hull, Vector3(0.07, 0.42, 0.45), Vector3(s * 0.97, 0.88, -3.45), m["base"])
		K.cyl(hull, 0.08, 0.08, 0.08, Vector3(s * 0.97, 0.86, -3.53), m["dark"], Vector3(0, 0, 90), 10)
		# Spare track links on the rear side plates.
		for i in 4:
			K.box(hull, Vector3(0.05, 0.3, 0.17), Vector3(s * (hwb - 0.42 * slope + 0.03), fy + 0.42, 1.6 + i * 0.19), m["track"], Vector3(0, 0, -s * 30.0))
	# Glacis details in a frame lying on the plate (+Z up the plate, +Y outward normal).
	var gl := Node3D.new()
	gl.position = Vector3(0, fy, -3.43)
	gl.rotation_degrees = Vector3(-rad_to_deg(atan2(roof - fy, 3.43 - 2.07)), 0, 0)
	hull.add_child(gl)
	K.sphere(gl, 0.16, 0.22, Vector3(0.55, 0.02, 0.95), m["dark"], true)  # bow MG ball (Kugelblende)
	K.box(gl, Vector3(0.3, 0.04, 0.06), Vector3(-0.55, 0.02, 0.62), m["dark"])  # tow cable clamps
	K.box(gl, Vector3(0.3, 0.04, 0.06), Vector3(0.55, 0.02, 0.4), m["dark"])
	_mg(hull, Vector3(0.55, 1.62, -2.75), 0.4, m["metal"])
	K.cyl(hull, 0.09, 0.1, 0.14, Vector3(-0.85, roof - 0.12, -2.25), m["dark"], Vector3(-55, 0, 0))  # Bosch light
	# Driver's and radio operator's periscopes and hatches on the roof ahead of the turret.
	_periscope(hull, Vector3(-0.55, roof + 0.05, -1.85), m)
	_periscope(hull, Vector3(0.55, roof + 0.05, -1.85), m)
	for x in [-0.55, 0.55]:
		K.cyl(hull, 0.3, 0.3, 0.05, Vector3(x, roof + 0.02, -1.45), m["dark"])
	# Engine deck: two round fan housings, armoured radiator grilles; twin exhausts with
	# cooling shrouds and a stowage box between them on the rear plate.
	for x in [-0.75, 0.75]:
		K.cyl(hull, 0.34, 0.36, 0.06, Vector3(x, roof + 0.03, 1.95), m["dark"])
		K.box(hull, Vector3(0.62, 0.04, 0.9), Vector3(x, roof + 0.02, 2.65), m["dark"])
		K.box(hull, Vector3(0.62, 0.04, 0.55), Vector3(x, roof + 0.02, 1.2), m["dark"])
	K.box(hull, Vector3(0.6, 0.04, 1.1), Vector3(0, roof + 0.02, 1.4), m["base"])
	for x in [-0.42, 0.42]:
		K.cyl(hull, 0.075, 0.075, 0.95, Vector3(x, 1.6, 3.4), m["metal"])
		K.cyl(hull, 0.12, 0.12, 0.35, Vector3(x, 1.25, 3.4), m["dark"])
	for x in [-1.0, 1.0]:
		K.box(hull, Vector3(0.55, 0.42, 0.3), Vector3(x, 1.28, 3.38), m["base"], Vector3(-30, 0, 0))  # stowage bins

static func panther_gear(hull: Node3D, m: Dictionary) -> void:
	# Running gear: 660 mm track centred at x = 1.30, 8 interleaved 860 mm wheels per side.
	var tx := 1.30
	for s in [-1.0, 1.0]:
		for i in 8:
			var wz := -2.26 + i * 0.579  # spacing measured from the Ausf. G side drawing
			var outer := i % 2 == 0
			# Outer stations carry a double wheel outside, inner stations sit between.
			var xo := tx + (0.16 if outer else -0.05)
			K.wheel(hull, 0.43, 0.1, Vector3(s * xo, 0.49, wz), m["rubber"], m["base"], s)
			K.wheel(hull, 0.43, 0.1, Vector3(s * (xo - 0.22), 0.49, wz), m["rubber"], m["base"], s)
		K.sprocket(hull, 0.38, 0.3, Vector3(s * tx, 0.82, -3.0), m["dark"], m["metal"])
		K.wheel(hull, 0.35, 0.28, Vector3(s * tx, 0.62, 2.45), m["base"], m["dark"], s)  # rear idler
	var top := PackedVector2Array([Vector2(-2.6, 1.0), Vector2(-1.0, 0.98), Vector2(1.0, 0.97), Vector2(2.2, 0.98)])
	_tracks(hull, tx, 0.66, _track_path(-3.0, 0.82, 0.44, 2.45, 0.62, 0.4, top, -2.45, 1.95), m)

static func panther_turret(tur: Node3D, m: Dictionary) -> void:
	# Turret: narrow curved front plate, sides sloped 25° that widen toward the rear,
	# roof dropping slightly toward the front.
	var rings := [
		[0.0, K.outline(0.84, 1.1, 1.05, 1.4, 6.0, 32, 0.0, 2.6)],
		[0.72, K.outline(0.54, 0.76, 0.96, 1.33, 6.0, 32, 0.0, 2.6)],
		[0.8, K.outline(0.48, 0.7, 0.9, 1.28, 6.0, 32, 0.0, 2.6)],
	]
	K.loft(tur, rings, m["turret"], false)
	# Commander's cast cupola with seven periscopes and AA ring, loader hatch, rear escape hatch.
	if not m.has("custom"):
		K.cyl(tur, 0.36, 0.4, 0.25, Vector3(-0.36, 0.93, 0.6), m["turret"])
		K.cyl(tur, 0.32, 0.32, 0.05, Vector3(-0.36, 1.07, 0.6), m["dark"])
		for i in 7:
			var a := TAU * i / 7.0
			K.box(tur, Vector3(0.09, 0.07, 0.04), Vector3(-0.36 + cos(a) * 0.39, 0.97, 0.6 + sin(a) * 0.39), m["glass"], Vector3(0, -rad_to_deg(a) + 90.0, 0))
		K.cyl(tur, 0.44, 0.44, 0.02, Vector3(-0.36, 1.1, 0.6), m["metal"], Vector3.ZERO, 20)
	K.box(tur, Vector3(0.5, 0.04, 0.55), Vector3(0.38, 0.84, 0.0), m["dark"])
	_periscope(tur, Vector3(0.4, 0.84, -0.32), m)  # loader's periscope
	K.cyl(tur, 0.25, 0.25, 0.05, Vector3(0, 0.42, 1.34), m["dark"], Vector3(79, 0, 0))

static func panther_gun(gun: Node3D, m: Dictionary) -> void:
	# Gun: Ausf. G mantlet, a half-round cast shield with a flat back sitting against the turret
	# front plate, small chin lip below; 7.5 cm KwK 42 L/70 with double-baffle muzzle brake.
	var half := PackedVector2Array()
	var mr := 0.34
	for i in 17:  # semicircle in (z, y): top, round the front, bottom; flat back at z = 0.06
		var a := PI * 0.5 + PI * float(i) / 16.0
		half.append(Vector2(cos(a) * mr, sin(a) * mr - 0.03))
	half.append(Vector2(0.06, -mr - 0.03))
	half.append(Vector2(0.06, mr - 0.03))
	K.prism(gun, half, -0.48, 0.48, m["turret"])
	K.box(gun, Vector3(0.96, 0.1, 0.16), Vector3(0, -0.36, -0.02), m["turret"])  # chin lip
	K.box(gun, Vector3(0.1, 0.1, 0.06), Vector3(-0.3, 0.1, -0.31), m["dark"])  # gunner's sight port
	K.cyl(gun, 0.11, 0.13, 0.42, Vector3(0, 0, -0.5), m["turret"], Vector3(-90, 0, 0), 14)  # gun sleeve
	_gun_barrel(gun, 4.08, 0.07, 0.05, m["turret"], 0.7)
	K.cyl(gun, 0.085, 0.085, 0.32, Vector3(0, 0, -4.23), m["dark"], Vector3(-90, 0, 0), 10)
	K.box(gun, Vector3(0.24, 0.12, 0.06), Vector3(0, 0, -4.15), m["dark"])
	K.box(gun, Vector3(0.24, 0.12, 0.06), Vector3(0, 0, -4.33), m["dark"])
	_mg(gun, Vector3(0.22, 0.04, -0.3), 0.2, m["metal"])
	K.box(gun, Vector3(0.07, 0.07, 0.04), Vector3(-0.3, 0.1, -0.345), m["glass"])
