## Tank interiors, built in code for the player's own tank (and the viewer's cutaway).
## Painted inner walls follow each hull's real shape (sponsons over the tracks, sloped glacis
## and side plates), with the turret ring cut into the roof. Inside: the gun breech and recoil
## guard (the breech slides back when the gun fires), gunner's sight and handwheels, seats,
## driver's steering levers and instruments, bow machine gun, radios, the transmission and
## drive shaft, fuel tanks and the ammunition racks exactly where the damage model has them.
## All interior meshes sit on their own render layer so the crew optics never draw them.
class_name TankInterior
extends RefCounted

const K := preload("res://scripts/mesh_kit.gd")
const CM := preload("res://scripts/crew_models.gd")
const LAYER := 1 << 18

## Hull and turret shapes from tank_models.gd, and what sits where in each tank.
##  fy: height of the sponson floor (top of the tracks); hwb: hull half width there;
##  side_slope: upper side plates lean in by this many degrees; glacis: (z, y) bottom and top
##  of the outer glacis line; firewall: z of the engine bulkhead; ring_r: turret ring radius;
##  floor_front: front end of the floor; turret_rings: outer turret shape (y, outline args).
const CFG := {
	"m4a3_75w": {"paint": [0.9, 0.89, 0.82], "fy": 1.03, "hwb": 1.31, "side_slope": 0.0,
		"glacis": [Vector2(-2.74, 1.12), Vector2(-1.86, 1.92)], "firewall": 1.0, "ring_r": 0.875,
		"floor_front": -2.3, "turret_floor": "basket", "shaft": true, "round_len": 0.68,
		"cupola": Vector3(0.35, 0.99, 0.3), "cupola_r": 0.3, "radio": "turret_rear", "coax_x": -0.2,
		"breech": [0.3, 0.3, 0.26, 0.75], "recoil_m": 0.3, "levers": true,
		"turret_rings": [[0.0, [0.94, 1.0, 0.95, 1.15, 2.2]], [0.18, [1.0, 1.05, 1.02, 1.22, 2.2]],
			[0.48, [1.02, 1.06, 1.03, 1.24, 2.25]], [0.68, [0.95, 1.0, 0.95, 1.17, 2.25]],
			[0.82, [0.82, 0.88, 0.8, 1.03, 2.2]], [0.9, [0.66, 0.72, 0.62, 0.86, 2.1]]]},
	"t34_85": {"paint": [0.88, 0.88, 0.83], "fy": 0.95, "hwb": 1.47, "side_slope": 40.0,
		"glacis": [Vector2(-3.07, 0.97), Vector2(-1.89, 1.62)], "firewall": 0.6, "ring_r": 0.8,
		"floor_front": -2.35, "turret_floor": "boxes", "blocks": 5, "shaft": false, "round_len": 0.86,
		"cupola": Vector3(-0.45, 1.02, 0.55), "cupola_r": 0.24, "radio": "turret_left", "coax_x": 0.18,
		"breech": [0.34, 0.32, 0.3, 0.9], "recoil_m": 0.32, "air_bottles": true,
		"turret_rings": [[0.0, [0.95, 0.78, 1.0, 1.28, 2.4]], [0.12, [1.03, 0.86, 1.08, 1.5, 2.4]],
			[0.45, [1.0, 0.85, 1.07, 1.5, 2.5]], [0.68, [0.9, 0.78, 0.98, 1.42, 2.6]],
			[0.76, [0.8, 0.72, 0.88, 1.34, 2.6]]]},
	"panther_g": {"paint": [0.9, 0.87, 0.76], "fy": 1.08, "hwb": 1.6, "side_slope": 30.0,
		"glacis": [Vector2(-3.45, 1.1), Vector2(-2.07, 1.95)], "firewall": 1.4, "ring_r": 0.825,
		"floor_front": -2.8, "turret_floor": "turntable", "blocks": 7, "shaft": true, "round_len": 0.89,
		"cupola": Vector3(-0.36, 1.055, 0.6), "cupola_r": 0.3, "radio": "hull_right", "coax_x": 0.22,
		"breech": [0.42, 0.4, 0.34, 1.25], "recoil_m": 0.43,
		"turret_rings": [[0.0, [0.84, 1.1, 1.05, 1.4, 6.0, 2.6]], [0.7, [0.54, 0.76, 0.96, 1.33, 6.0, 2.6]],
			[0.78, [0.48, 0.7, 0.9, 1.28, 6.0, 2.6]]]},
}

const WALL := 0.1  # inner wall inset from the outer armour

static func cfg(id: String) -> Dictionary:
	if CFG.has(id):
		return CFG[id]
	return TankDB.tank(id).get("interior", CFG["m4a3_75w"])  # custom tanks bring their own

static func roof_y(t) -> float:
	return float(t.model["clearance"]) + float(t.model["hull_height"])

static func floor_y(t) -> float:
	return float(t.model["clearance"]) + 0.12

## Height the turret crew stand on, in turret space (turret origin = hull roof). Sherman and
## Panther crews ride a basket/turntable floor laid over the floor ammo bins; in the T-34-85
## the loader stands on the ammunition boxes that make up the hull floor.
static func turret_floor_local(t) -> float:
	return floor_y(t) + 0.36 - roof_y(t)

## Highest the commander's head can be with the hatch shut (inside the cupola), and the
## loader's (under the turret roof).
static func commander_head_max(t) -> float:
	var c: Dictionary = cfg(t.tank_id)
	return float(c["cupola"].y) - 0.12

## Top of the turret's inner roof.
static func turret_roof_local(t) -> float:
	var rings: Array = cfg(t.tank_id)["turret_rings"]
	return float(rings[rings.size() - 1][0]) - WALL * 1.5

static func loader_head_max(t) -> float:
	var c: Dictionary = cfg(t.tank_id)
	var rings: Array = c["turret_rings"]
	return float(rings[rings.size() - 1][0]) - WALL - 0.14

# ---------------------------------------------------------------- materials

static var _cache := {}

static func _mats(t) -> Dictionary:
	var c: Dictionary = cfg(t.tank_id)
	var key: String = t.tank_id
	if _cache.has(key):
		return _cache[key]
	var pc: Array = c["paint"]
	var paint := K.mat(Color(pc[0], pc[1], pc[2]), 0.7)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var floor_m := K.mat(Color(0.34, 0.34, 0.32), 0.9)
	floor_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mc: Array = t.model["color"]
	var m := {
		"paint": paint,
		"floor": floor_m,
		"steel": K.mat(Color(0.3, 0.31, 0.3), 0.5, 0.4),
		"dark": K.mat(Color(0.12, 0.12, 0.12), 0.6, 0.2),
		"equip": K.mat(Color(mc[0], mc[1], mc[2]).darkened(0.1), 0.8),
		"brass": K.mat(Color(0.78, 0.6, 0.27), 0.35, 0.6),
		"proj": K.mat(Color(0.22, 0.22, 0.2), 0.5, 0.3),
		"red": K.mat(Color(0.7, 0.1, 0.08), 0.5),
		"rubber": K.mat(Color(0.1, 0.1, 0.1), 0.95),
		"seat": K.mat(Color(0.28, 0.2, 0.13), 0.8),
		"dial": K.mat(Color(0.92, 0.9, 0.8), 0.4),
		"glass": K.mat(Color(0.25, 0.35, 0.35), 0.15),
		"lamp": K.mat(Color(1.0, 0.92, 0.7), 0.3),
		"radio": K.mat(Color(0.32, 0.33, 0.3) if t.tank_id != "m4a3_75w" else Color(0.36, 0.35, 0.25), 0.6),
	}
	m["lamp"].emission_enabled = true
	m["lamp"].emission = Color(1.0, 0.85, 0.55)
	m["lamp"].emission_energy_multiplier = 1.5
	_cache[key] = m
	return m

# ---------------------------------------------------------------- build

## Builds the interior into the tank. Returns {"recoil": Node3D (slides back on firing),
## "cut": [nodes hidden in the viewer's cutaway], "nodes": [every interior node]}.
static func build(t) -> Dictionary:
	var c: Dictionary = cfg(t.tank_id)
	var m := _mats(t)
	var out := {"recoil": null, "cut": [], "nodes": []}
	var hull := _node(t, "InteriorHull", out)
	var hull_roof := _node(t, "InteriorHullRoof", out)
	out["cut"].append(hull_roof)
	var tur := _node(t.turret, "InteriorTurret", out)
	var tur_roof := _node(t.turret, "InteriorTurretRoof", out)
	out["cut"].append(tur_roof)
	var gun := _node(t.gun_pivot, "InteriorGun", out)
	var recoil := _node(t.gun_pivot, "InteriorRecoil", out)
	out["recoil"] = recoil

	_hull_shell(t, c, m, hull, hull_roof)
	_turret_shell(t, c, m, tur, tur_roof)
	_turret_floor(t, c, m, tur, hull, out)
	_gun(t, c, m, gun, recoil)
	_driver_station(t, c, m, hull, "driver")
	_driver_station(t, c, m, hull, "radio")
	_turret_stations(t, c, m, tur)
	_modules(t, c, m, hull, tur)
	_lights(t, c, m, hull, tur)

	for n in out["nodes"]:
		K.merge(n)
		_set_layers(n, LAYER)
	return out

static func _node(parent: Node3D, name: String, out: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = name
	parent.add_child(n)
	out["nodes"].append(n)
	return n

static func _set_layers(n: Node, mask: int) -> void:
	if n is VisualInstance3D:
		n.layers = mask
	for ch in n.get_children():
		_set_layers(ch, mask)

# ---------------------------------------------------------------- hull

## Inner glacis line: the outer line moved in by the wall thickness. Returns z at height y.
static func _glacis_z(c: Dictionary, y: float) -> float:
	var a: Vector2 = c["glacis"][0]
	var b: Vector2 = c["glacis"][1]
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)  # outward: forward and up
	var a2 := a - n * WALL
	return a2.x + (y - a2.y) * d.x / d.y

static func glacis_inner_z(t, y: float) -> float:
	return _glacis_z(cfg(t.tank_id), y)

static func _hull_shell(t, c: Dictionary, m: Dictionary, hull: Node3D, roof_n: Node3D) -> void:
	var fl := floor_y(t)
	var roof := roof_y(t) - 0.07
	var fy := float(c["fy"])
	var tub := float(t.model["lower_width"]) * 0.5 - WALL
	var sw := float(c["hwb"]) - WALL  # sponson wall at the fender line
	var rw := sw - (roof - fy) * tan(deg_to_rad(float(c["side_slope"])))  # side wall at the roof
	var fw := float(c["firewall"])
	var ff := float(c["floor_front"])
	var gz_fy := _glacis_z(c, fy)
	var gz_roof := _glacis_z(c, roof)
	# Floor and lower front plate.
	_poly(hull, [Vector3(-tub, fl, ff), Vector3(tub, fl, ff), Vector3(tub, fl, fw), Vector3(-tub, fl, fw)], m["floor"])
	_poly(hull, [Vector3(-tub, fl, ff), Vector3(tub, fl, ff), Vector3(tub, fy, gz_fy), Vector3(-tub, fy, gz_fy)], m["paint"])
	for s in [-1.0, 1.0]:
		# Tub side (inside the tracks), sponson floor over the track, upper side plate.
		_poly(hull, [Vector3(s * tub, fl, ff), Vector3(s * tub, fl, fw), Vector3(s * tub, fy, fw), Vector3(s * tub, fy, gz_fy)], m["paint"])
		_poly(hull, [Vector3(s * tub, fy, gz_fy), Vector3(s * sw, fy, gz_fy), Vector3(s * sw, fy, fw), Vector3(s * tub, fy, fw)], m["paint"])
		_poly(hull, [Vector3(s * sw, fy, gz_fy), Vector3(s * sw, fy, fw), Vector3(s * rw, roof, fw), Vector3(s * rw, roof, gz_roof)], m["paint"])
	# Glacis from inside.
	_poly(hull, [Vector3(-sw, fy, gz_fy), Vector3(sw, fy, gz_fy), Vector3(rw, roof, gz_roof), Vector3(-rw, roof, gz_roof)], m["paint"])
	# Engine bulkhead: the whole cross section at the firewall.
	var sec := PackedVector2Array([Vector2(-tub, fl), Vector2(tub, fl), Vector2(tub, fy), Vector2(sw, fy),
		Vector2(rw, roof), Vector2(-rw, roof), Vector2(-sw, fy), Vector2(-tub, fy)])
	_plane_poly(hull, sec, Vector3(0, 0, fw), Vector3.RIGHT, Vector3.UP, m["paint"])
	# Bulkhead details: access door, bolts, a fire extinguisher.
	K.box(hull, Vector3(0.6, 0.45, 0.03), Vector3(0, fl + 0.55, fw - 0.02), m["paint"])
	K.box(hull, Vector3(0.62, 0.03, 0.04), Vector3(0, fl + 0.78, fw - 0.03), m["steel"])
	K.box(hull, Vector3(0.06, 0.1, 0.04), Vector3(0.24, fl + 0.55, fw - 0.04), m["dark"])
	for x in [-0.5, 0.5]:
		K.cyl(hull, 0.06, 0.06, 0.45, Vector3(x * tub * 1.6, fy + 0.3, fw - 0.08), m["red"])
		K.cyl(hull, 0.02, 0.02, 0.08, Vector3(x * tub * 1.6, fy + 0.56, fw - 0.08), m["dark"])
	# Roof with the turret ring cut out.
	var tz := float(t.model.get("turret_z", 0.0))
	var rect := PackedVector2Array([Vector2(-rw, gz_roof), Vector2(rw, gz_roof), Vector2(rw, fw), Vector2(-rw, fw)])
	_ring_fill(roof_n, rect, Vector2(0, tz), float(c["ring_r"]), roof, m["paint"])
	# Turret ring race seen from below.
	_open_cyl(roof_n, float(c["ring_r"]), float(c["ring_r"]), 0.08, Vector3(0, roof - 0.03, tz), m["steel"])
	# Roof stiffener beams and the hull dome lamp.
	K.box(roof_n, Vector3(rw * 2.0 - 0.05, 0.05, 0.06), Vector3(0, roof - 0.03, tz - float(c["ring_r"]) - 0.12), m["paint"])

## Fills the flat area between an outer outline (x, z) and a circular hole, at height y.
static func _ring_fill(parent: Node3D, outer: PackedVector2Array, center: Vector2, r: float, y: float, mat: Material, segs := 48) -> void:
	var angles: Array = []
	for i in segs:
		angles.append(TAU * i / segs)
	for p in outer:
		angles.append(fposmod(atan2(p.y - center.y, p.x - center.x), TAU))
	angles.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts_in: Array = []
	var pts_out: Array = []
	for a in angles:
		var d := Vector2(cos(a), sin(a))
		var tt := _ray_poly(center, d, outer)
		tt = maxf(tt, r + 0.01)
		pts_in.append(center + d * r)
		pts_out.append(center + d * tt)
	for i in angles.size():
		var j := (i + 1) % angles.size()
		var a0: Vector2 = pts_in[i]
		var a1: Vector2 = pts_in[j]
		var b0: Vector2 = pts_out[i]
		var b1: Vector2 = pts_out[j]
		for v in [a0, b0, b1, a0, b1, a1]:
			st.add_vertex(Vector3(v.x, y, v.y))
	st.generate_normals()
	_commit(parent, st, mat)

static func _ray_poly(o: Vector2, d: Vector2, poly: PackedVector2Array) -> float:
	var best := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		var den := d.x * e.y - d.y * e.x
		if absf(den) < 1e-9:
			continue
		var w := a - o
		var tt := (w.x * e.y - w.y * e.x) / den
		var u := (w.x * d.y - w.y * d.x) / den
		if tt > 0.0 and u >= -1e-6 and u <= 1.0 + 1e-6:
			best = maxf(best, tt)
	return best

# ---------------------------------------------------------------- turret

static func _turret_shell(t, c: Dictionary, m: Dictionary, tur: Node3D, roof_n: Node3D) -> void:
	var rings: Array = []
	for r in c["turret_rings"]:
		var a: Array = r[1]
		var pf: float = a[5] if a.size() > 5 else -1.0
		rings.append([float(r[0]), K.outline(a[0] - WALL, a[1] - WALL, a[2] - WALL, a[3] - WALL, a[4], 36, 0.0, pf)])
	rings[rings.size() - 1][0] -= WALL * 0.5
	_open_loft(roof_n, rings, m["paint"])
	# Roof with the cupola opening, and the cupola's inside.
	var top: Array = rings[rings.size() - 1]
	var cp: Vector3 = c["cupola"]
	var cr := float(c["cupola_r"])
	_ring_fill(roof_n, top[1], Vector2(cp.x, cp.z), cr, top[0], m["paint"])
	_open_cyl(roof_n, cr, cr, cp.y - float(top[0]) - 0.03, Vector3(cp.x, (cp.y + float(top[0])) * 0.5 - 0.015, cp.z), m["paint"])
	# Hatch underside with its locking handle, closing the cupola.
	K.cyl(roof_n, cr, cr, 0.03, Vector3(cp.x, cp.y - 0.02, cp.z), m["paint"])
	K.box(roof_n, Vector3(0.2, 0.025, 0.03), Vector3(cp.x, cp.y - 0.05, cp.z), m["steel"])
	# Vision blocks round the cupola.
	var nb: int = c.get("blocks", 6)
	for i in nb:
		var ang := TAU * i / nb
		var d := Vector3(cos(ang), 0, sin(ang))
		K.box(roof_n, Vector3(0.09, 0.06, 0.03), Vector3(cp.x, cp.y - 0.12, cp.z) + d * (cr - 0.02), m["glass"], Vector3(0, -rad_to_deg(ang) + 90.0, 0))
	# Loader's periscope and turret roof vent.
	var le: Array = t.model.get("loader_eye", [0.4, 1.0, -0.3])
	K.box(roof_n, Vector3(0.16, 0.12, 0.12), Vector3(float(le[0]), float(top[0]) - 0.06, float(le[2]) - 0.03), m["dark"])
	K.box(roof_n, Vector3(0.05, 0.03, 0.12), Vector3(float(le[0]), float(top[0]) - 0.13, float(le[2]) + 0.02), m["steel"])
	K.cyl(roof_n, 0.09, 0.09, 0.05, Vector3(0.0, float(top[0]) - 0.03, 0.15 if t.tank_id != "t34_85" else 0.95), m["dark"])
	# Turret ring race.
	var rr := float(c["ring_r"])
	_open_cyl(tur, rr + 0.02, rr + 0.02, 0.1, Vector3(0, 0.05, 0), m["steel"])
	# Pistol port / spare periscope box, headset hooks: small details on the walls.
	K.box(tur, Vector3(0.25, 0.18, 0.1), Vector3(-0.7, 0.35, -0.2), m["equip"], Vector3(0, -20, 0))

## Turret floor: Sherman basket (floor plate with guard rails), Panther turntable; the T-34-85
## has neither, its crew stand on the ammunition boxes in the hull floor.
static func _turret_floor(t, c: Dictionary, m: Dictionary, tur: Node3D, hull: Node3D, out: Dictionary) -> void:
	var y := turret_floor_local(t)
	var rr := float(c["ring_r"]) - 0.06
	match c["turret_floor"]:
		"basket", "turntable":
			K.cyl(tur, rr, rr, 0.03, Vector3(0, y - 0.015, 0), m["floor"], Vector3.ZERO, 32)
			for i in 6:  # tread plate ribs
				K.box(tur, Vector3(rr * 1.6, 0.008, 0.02), Vector3(0, y + 0.004, -rr * 0.6 + i * rr * 0.24), m["steel"])
			if c["turret_floor"] == "basket":
				# Guard rails round the back and sides; open at the front for the hull crew.
				for i in 18:
					var a := TAU * i / 24.0 + PI * 0.25
					var p := Vector3(sin(a) * rr, 0, cos(a) * rr)
					K.box(tur, Vector3(0.025, -y - 0.12, 0.025), p + Vector3(0, y * 0.5 - 0.06, 0), m["steel"])
				for hy in [y + 0.45, -0.15]:
					for i in 17:
						var a0 := TAU * i / 24.0 + PI * 0.25
						var a1 := TAU * (i + 1) / 24.0 + PI * 0.25
						var p0 := Vector3(sin(a0) * rr, hy, cos(a0) * rr)
						var p1 := Vector3(sin(a1) * rr, hy, cos(a1) * rr)
						CM.limb(tur, p0, p1, 0.012, m["steel"])
			else:
				# Panther: hydraulic traverse drive in the middle of the turntable.
				K.cyl(tur, 0.16, 0.2, 0.3, Vector3(0, y + 0.15, 0.25), m["equip"])
		_:
			pass

# ---------------------------------------------------------------- gun

static func _gun(t, c: Dictionary, m: Dictionary, gun: Node3D, recoil: Node3D) -> void:
	var b: Array = c["breech"]
	var bw := float(b[0])
	var bh := float(b[1])
	var bl := float(b[2])
	var guard := float(b[3])
	var cal := float(t.data["gun"]["caliber_mm"]) / 1000.0
	# Cradle and recoil cylinders (fixed), breech ring and block (recoils).
	K.box(gun, Vector3(bw * 0.8, bh * 0.75, 0.4), Vector3(0, 0, 0.12), m["equip"])
	for s in [-1.0, 1.0]:
		K.cyl(gun, 0.045, 0.045, 0.55, Vector3(s * bw * 0.22, bh * 0.45, 0.3), m["steel"], Vector3(90, 0, 0), 10)
	K.cyl(recoil, cal * 0.9, cal * 0.9, 0.3, Vector3(0, 0, 0.35), m["steel"], Vector3(90, 0, 0), 12)
	K.box(recoil, Vector3(bw, bh, bl), Vector3(0, 0, 0.32 + 0.15 + bl * 0.5), m["steel"])
	K.box(recoil, Vector3(bw * 0.55, bh * 0.75, 0.03), Vector3(0, -0.02, 0.32 + 0.15 + bl + 0.015), m["dark"])  # breech block face
	K.cyl(recoil, cal * 0.45, cal * 0.45, 0.01, Vector3(0, 0, 0.32 + 0.15 + bl + 0.032), m["brass"], Vector3(90, 0, 0), 10)
	K.box(recoil, Vector3(0.04, 0.2, 0.04), Vector3(bw * 0.5 + 0.03, -0.05, 0.32 + 0.15 + bl * 0.7), m["dark"])  # breech lever
	# Recoil guard: a steel frame behind the breech that keeps the crew clear of the recoil.
	var gz0 := 0.45
	var gz1 := gz0 + guard
	for s in [-1.0, 1.0]:
		CM.limb(gun, Vector3(s * (bw * 0.5 + 0.07), -bh * 0.45, gz0), Vector3(s * (bw * 0.5 + 0.07), -bh * 0.45, gz1), 0.018, m["steel"])
		CM.limb(gun, Vector3(s * (bw * 0.5 + 0.07), bh * 0.3, gz0), Vector3(s * (bw * 0.5 + 0.07), -bh * 0.45, gz1), 0.015, m["steel"])
		K.box(gun, Vector3(0.012, bh * 0.7, guard * 0.85), Vector3(s * (bw * 0.5 + 0.07), -bh * 0.12, (gz0 + gz1) * 0.5), m["equip"])
	CM.limb(gun, Vector3(-(bw * 0.5 + 0.07), -bh * 0.45, gz1), Vector3(bw * 0.5 + 0.07, -bh * 0.45, gz1), 0.018, m["steel"])
	# Spent case bag / deflector under the guard.
	K.box(gun, Vector3(bw * 0.9, 0.25, guard * 0.6), Vector3(0, -bh * 0.45 - 0.14, gz0 + guard * 0.55), m["rubber"] if t.tank_id == "panther_g" else m["equip"])
	# Coaxial machine gun with its ammunition box.
	var cx := float(c["coax_x"])
	K.box(gun, Vector3(0.08, 0.1, 0.55), Vector3(cx, 0.0, 0.25), m["dark"])
	K.box(gun, Vector3(0.03, 0.08, 0.04), Vector3(cx, -0.08, 0.5), m["dark"])
	K.box(gun, Vector3(0.12, 0.16, 0.22), Vector3(cx + signf(cx) * 0.11, -0.04, 0.2), m["equip"])
	# Gunner's telescope from the sight port back to his eye.
	var ge: Array = t.model.get("gunner_eye", [-0.25, 0.1, -0.4])
	var head: Vector3 = t.crew_head_local("gunner")[1] - t.gun_pivot.position
	var objective := Vector3(float(ge[0]), float(ge[1]), float(ge[2]) + 0.05)
	var eyepiece := head + Vector3(0, 0.02, -0.14)
	CM.limb(gun, objective, eyepiece, 0.035, m["dark"])
	K.cyl(gun, 0.03, 0.04, 0.05, eyepiece + Vector3(0, 0, 0.02), m["rubber"], Vector3(90, 0, 0), 10)

# ---------------------------------------------------------------- crew stations

static func _seat(parent: Node3D, head: Vector3, fd: float, seated: bool, m: Dictionary, back := true, hang_to := Vector3.INF) -> void:
	var lg := CM.legs(seated, fd)
	var hip_y: float = lg["hip_y"]
	if not seated:
		return
	var sy := head.y + hip_y - 0.09
	var floor_at := head.y - fd
	K.box(parent, Vector3(0.38, 0.07, 0.36), Vector3(head.x, sy, head.z + 0.04), m["seat"])
	if back:
		K.box(parent, Vector3(0.36, 0.34, 0.06), Vector3(head.x, sy + 0.22, head.z + 0.24), m["seat"], Vector3(-8, 0, 0))
	if hang_to != Vector3.INF:
		CM.limb(parent, Vector3(head.x, sy - 0.03, head.z + 0.04), hang_to, 0.02, m["steel"])
	elif sy - floor_at > 0.08:
		K.cyl(parent, 0.03, 0.03, sy - floor_at, Vector3(head.x, (sy + floor_at) * 0.5, head.z + 0.04), m["steel"], Vector3.ZERO, 8)
		K.cyl(parent, 0.12, 0.12, 0.02, Vector3(head.x, floor_at + 0.01, head.z + 0.04), m["steel"], Vector3.ZERO, 12)

static func _driver_station(t, c: Dictionary, m: Dictionary, hull: Node3D, role: String) -> void:
	var h: Vector3 = t.crew_head_local(role)[1]
	var fl := floor_y(t)
	var fd := h.y - fl
	_seat(hull, h, fd, true, m)
	var roof := roof_y(t) - 0.07
	# Periscope above the head.
	K.box(hull, Vector3(0.18, 0.1, 0.12), Vector3(h.x, roof - 0.05, h.z - 0.3), m["dark"])
	K.box(hull, Vector3(0.14, 0.05, 0.02), Vector3(h.x, roof - 0.07, h.z - 0.235), m["glass"])
	var inward := -signf(h.x)
	if role == "driver":
		var pedal_z := h.z - 0.75 if fd > 0.9 else h.z - 0.95
		if t.data.has("design"):
			pedal_z = maxf(pedal_z, float(c["floor_front"]) + 0.08)  # some hulls have a short nose
		# Two steering levers rising from the floor to his hands, pedals, gear lever.
		for sx in [-1.0, 1.0]:
			var hand := h + Vector3(sx * 0.17, -0.6, -0.4)
			CM.limb(hull, Vector3(hand.x, fl + 0.05, hand.z - 0.05), hand + Vector3(0, 0.06, 0), 0.016, m["steel"])
			K.cyl(hull, 0.025, 0.025, 0.1, hand + Vector3(0, 0.06, 0), m["rubber"], Vector3.ZERO, 8)
			K.box(hull, Vector3(0.08, 0.02, 0.14), Vector3(h.x + sx * 0.12, fl + 0.08, pedal_z), m["steel"], Vector3(-50, 0, 0))
		var knob := Vector3(h.x + inward * 0.3, maxf(h.y - 0.7, fl + 0.4), h.z - 0.32)
		CM.limb(hull, Vector3(h.x + inward * 0.32, fl + 0.05, h.z - 0.25), knob, 0.014, m["steel"])
		K.sphere(hull, 0.03, 0.06, knob, m["dark"])
		# Instrument panel on the hull side next to him, angled toward his face.
		var pp := Vector3(h.x - inward * 0.33, h.y - 0.32, h.z - 0.3)
		K.box(hull, Vector3(0.05, 0.22, 0.34), pp, m["dark"], Vector3(0, 0, inward * 15.0))
		for i in 4:
			K.cyl(hull, 0.032, 0.032, 0.012, pp + Vector3(inward * 0.03, 0.05 - (i % 2) * 0.1, -0.08 + (i / 2) * 0.16), m["dial"], Vector3(0, 0, 90), 12)
		if c.get("air_bottles", false):
			# T-34: compressed air bottles for cold starting, beside the driver.
			for k in 2:
				K.cyl(hull, 0.06, 0.06, 0.55, Vector3(h.x - inward * (0.32 + k * 0.13), fl + 0.3, h.z - 0.65), m["equip"])
		# Fire extinguisher.
		K.cyl(hull, 0.05, 0.05, 0.35, Vector3(h.x - inward * 0.36, fl + 0.25, h.z + 0.35), m["red"])
	else:
		# Bow machine gun ball mount: gun body, pistol grip, ammunition bag.
		var g := h + Vector3(0.0, -0.28, -0.55)
		K.box(hull, Vector3(0.08, 0.1, 0.5), g, m["dark"])
		K.box(hull, Vector3(0.03, 0.1, 0.04), g + Vector3(0, -0.08, 0.2), m["dark"])
		K.cyl(hull, 0.11, 0.11, 0.06, g + Vector3(0, 0, -0.27), m["steel"], Vector3(90, 0, 0), 14)
		K.box(hull, Vector3(0.14, 0.18, 0.12), g + Vector3(-inward * 0.12, -0.1, 0.0), m["equip"])
		if c["radio"] == "hull_right":
			# Panther: the radio sets on the sponson to his right.
			var rx := h.x + 0.42
			K.box(hull, Vector3(0.32, 0.24, 0.42), Vector3(rx, float(c["fy"]) + 0.14, h.z - 0.1), m["radio"])
			K.box(hull, Vector3(0.3, 0.2, 0.4), Vector3(rx, float(c["fy"]) + 0.38, h.z - 0.1), m["radio"])
			for k in 3:
				K.cyl(hull, 0.02, 0.02, 0.02, Vector3(rx - 0.165, float(c["fy"]) + 0.12 + k * 0.1, h.z - 0.2), m["dial"], Vector3(0, 0, 90), 8)

static func _turret_stations(t, c: Dictionary, m: Dictionary, tur: Node3D) -> void:
	var fl := turret_floor_local(t)
	var hang: bool = c["turret_floor"] == "boxes"
	var rr := float(c["ring_r"])
	for r in ["commander", "gunner"]:
		var h: Vector3 = t.crew_head_local(r, false)[1]
		var to := Vector3.INF
		if hang:
			var d := Vector2(h.x, h.z).normalized() * rr
			to = Vector3(d.x, 0.02, d.y)
		_seat(tur, h, h.y - fl, true, m, true, to)
	# Gunner's traverse and elevation handwheels at his hands.
	var g: Vector3 = t.crew_head_local("gunner")[1]
	var tw := g + Vector3(0.15, -0.5, -0.4)
	var ew := g + Vector3(-0.15, -0.5, -0.4)
	K.cyl(tur, 0.09, 0.09, 0.02, tw, m["steel"], Vector3(90, 0, 0), 16)
	K.cyl(tur, 0.08, 0.08, 0.02, ew, m["steel"], Vector3(90, 0, 0), 16)
	K.box(tur, Vector3(0.12, 0.14, 0.16), tw + Vector3(0, -0.02, -0.1), m["equip"])
	K.box(tur, Vector3(0.12, 0.14, 0.16), ew + Vector3(0, 0.02, -0.1), m["equip"])
	# Radio in the turret (Sherman bustle, T-34-85 left side by the commander).
	match c["radio"]:
		"turret_rear":
			var z := float(c["turret_rings"][2][1][3]) - WALL - 0.24
			K.box(tur, Vector3(0.6, 0.3, 0.3), Vector3(0, 0.42, z), m["radio"])
			K.box(tur, Vector3(0.7, 0.03, 0.36), Vector3(0, 0.255, z), m["steel"])
			for k in 4:
				K.cyl(tur, 0.025, 0.025, 0.02, Vector3(-0.2 + k * 0.13, 0.45, z - 0.16), m["dial"], Vector3(90, 0, 0), 8)
		"turret_left":
			K.box(tur, Vector3(0.28, 0.26, 0.4), Vector3(-0.72, 0.38, 0.1), m["radio"], Vector3(0, 0, 0))
			for k in 3:
				K.cyl(tur, 0.022, 0.022, 0.02, Vector3(-0.575, 0.42, k * 0.1), m["dial"], Vector3(0, 0, 90), 8)

# ---------------------------------------------------------------- modules (ammo, fuel, drive)

static func _modules(t, c: Dictionary, m: Dictionary, hull: Node3D, tur: Node3D) -> void:
	var cal := float(t.data["gun"]["caliber_mm"]) / 1000.0
	var rl := float(c["round_len"])
	for mod in t.dm.modules:
		var p: Vector3 = mod["center"]
		var s: Vector3 = mod["size"]
		var id: String = mod["id"]
		var parent: Node3D = tur if mod["node"] == t.turret else hull
		match mod["kind"]:
			"ammo":
				if id.begins_with("ammo_floor"):
					if c["turret_floor"] == "boxes":
						# Floor boxes under rubber mats; one lid open showing the rounds.
						K.box(parent, s * Vector3(0.98, 1, 0.98), p, m["equip"])
						K.box(parent, Vector3(s.x * 0.98, 0.012, s.z * 0.98), p + Vector3(0, s.y * 0.5 + 0.006, 0), m["rubber"])
					else:
						# Ammunition bins (Sherman wet stowage: rounds stand upright in water jackets).
						K.box(parent, s * Vector3(0.98, 0.94, 0.98), p, m["equip"])
						var nx := int(s.x / 0.11)
						var nz := int(s.z / 0.11)
						for ix in nx:
							for iz in nz:
								if (ix + iz) % 5 == 4:
									continue  # a few empty tubes
								var q := p + Vector3(-s.x * 0.5 + 0.055 + ix * 0.11, s.y * 0.47 + 0.004, -s.z * 0.5 + 0.055 + iz * 0.11)
								K.cyl(parent, cal * 0.62, cal * 0.62, 0.012, q, m["brass"], Vector3.ZERO, 8)
				elif id.begins_with("ammo_sponson"):
					# Panther sponson racks: rounds lying fore and aft in a steel frame.
					var sx := signf(p.x)
					for row in 3:
						for col in 2:
							var q := p + Vector3((col - 0.5) * s.x * 0.5, -s.y * 0.33 + row * s.y * 0.33, rl * 0.5)
							CM.round_mesh(parent, cal, rl, q)
					for z in [-0.5, 0.0, 0.5]:
						K.box(parent, Vector3(s.x * 1.05, s.y, 0.03), p + Vector3(0, 0, z * s.z * 0.9), m["steel"])
					K.box(parent, Vector3(0.02, s.y, s.z), p + Vector3(-sx * s.x * 0.5, 0, 0), m["steel"])
				elif id == "ammo_turret":
					# T-34-85 bustle rack: rounds lying across the turret, bases toward the loader.
					var n := 4
					for k in n:
						var q := p + Vector3(-rl * 0.5, -s.y * 0.25 + (k % 2) * s.y * 0.45, -s.z * 0.25 + (k / 2) * s.z * 0.5)
						CM.round_mesh(parent, cal, rl, q, Vector3(0, -90, 0))
					K.box(parent, Vector3(s.x, 0.03, s.z), p + Vector3(0, -s.y * 0.5, 0), m["steel"])
					for x in [-0.4, 0.4]:
						K.box(parent, Vector3(0.03, s.y, s.z), p + Vector3(x * s.x, 0, 0), m["steel"])
			"fuel":
				if t.model.get("layout", {}).get("fuel", "rear") == "side":
					# T-34: fuel tanks along the inside of the sloped side plates.
					var sx := signf(p.x)
					var ang := float(c["side_slope"])
					var fy := float(c["fy"])
					var y := p.y
					var wx := (float(c["hwb"]) - WALL) - (y - fy) * tan(deg_to_rad(ang)) - 0.1
					var q := Vector3(sx * wx, y, p.z)
					K.box(parent, Vector3(0.16, s.y * 1.2, s.z), q, m["paint"], Vector3(0, 0, -sx * ang))
					K.cyl(parent, 0.04, 0.04, 0.04, q + Vector3(-sx * 0.1, 0.1, 0.3), m["dark"], Vector3(0, 0, 90 - sx * ang))
			"transmission":
				if mod["center"].z < 0.0:
					# Front transmission and differential housing between the driver and radio operator.
					K.box(parent, Vector3(s.x * 0.62, s.y * 0.8, s.z), p + Vector3(0, -s.y * 0.1, 0), m["equip"])
					K.cyl(parent, s.y * 0.35, s.y * 0.35, s.x * 0.62, p + Vector3(0, s.y * 0.15, 0.05), m["equip"], Vector3(0, 0, 90), 14)
					K.box(parent, Vector3(0.12, 0.12, 0.08), p + Vector3(0, s.y * 0.35, s.z * 0.5), m["steel"])
					if c["shaft"]:
						# Drive shaft tunnel back to the engine.
						var z0 := p.z + s.z * 0.5
						var z1 := float(c["firewall"])
						K.box(parent, Vector3(0.24, 0.2, z1 - z0), Vector3(0, floor_y(t) + 0.1, (z0 + z1) * 0.5), m["paint"])

# ---------------------------------------------------------------- lights

static func _lights(t, c: Dictionary, m: Dictionary, hull: Node3D, tur: Node3D) -> void:
	var roof := roof_y(t) - 0.07
	var dz: float = t.crew_head_local("driver")[1].z
	var tz := float(t.model.get("turret_z", 0.0))
	var top: float = float(c["turret_rings"][c["turret_rings"].size() - 1][0]) - WALL
	var spots := [[hull, Vector3(0, roof - 0.1, (dz + tz - float(c["ring_r"])) * 0.5), 1.8, 0.7],
		[hull, Vector3(0, float(c["fy"]) - 0.1, tz + 0.2), 2.2, 0.5],
		[tur, Vector3(0.1, top - 0.12, 0.3), 1.9, 0.55]]
	for sp in spots:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.72)
		l.light_energy = sp[3]
		l.omni_range = sp[2]
		l.omni_attenuation = 1.2
		l.light_cull_mask = LAYER
		l.shadow_enabled = false
		l.position = sp[1]
		(sp[0] as Node3D).add_child(l)
		var lamp_pos: Vector3 = sp[1] + Vector3(0, 0.07, 0)
		K.sphere(sp[0], 0.04, 0.05, lamp_pos, m["lamp"], true)

# ---------------------------------------------------------------- mesh helpers

## Flat convex polygon through 3D points.
static func _poly(parent: Node3D, pts: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, pts.size() - 1):
		st.add_vertex(pts[0])
		st.add_vertex(pts[i])
		st.add_vertex(pts[i + 1])
	st.generate_normals()
	_commit(parent, st, mat)

## Any simple polygon given in 2D, laid out on the plane origin + x*u + y*v.
static func _plane_poly(parent: Node3D, pts: PackedVector2Array, origin: Vector3, u: Vector3, v: Vector3, mat: Material) -> void:
	var tris := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tris:
		st.add_vertex(origin + u * pts[i].x + v * pts[i].y)
	st.generate_normals()
	_commit(parent, st, mat)

static func _commit(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)

## Cylinder wall with no ends (seen from inside or out).
static func _open_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs := 32) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var dm: Material = mat.duplicate()
	if dm is BaseMaterial3D:
		dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = dm
	mi.position = pos
	parent.add_child(mi)

## Loft between rings (like MeshKit.loft) but open at both ends: the turret's inner wall.
static func _open_loft(parent: Node3D, rings: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var n: int = rings[0][1].size()
	for r in range(rings.size() - 1):
		var ya: float = rings[r][0]
		var yb: float = rings[r + 1][0]
		var pa: PackedVector2Array = rings[r][1]
		var pb: PackedVector2Array = rings[r + 1][1]
		for i in n:
			var j := (i + 1) % n
			var a0 := Vector3(pa[i].x, ya, pa[i].y)
			var a1 := Vector3(pa[j].x, ya, pa[j].y)
			var b0 := Vector3(pb[i].x, yb, pb[i].y)
			var b1 := Vector3(pb[j].x, yb, pb[j].y)
			st.add_vertex(a0); st.add_vertex(b0); st.add_vertex(a1)
			st.add_vertex(a1); st.add_vertex(b0); st.add_vertex(b1)
	st.generate_normals()
	_commit(parent, st, mat)
