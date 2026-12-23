## Low-poly tank crewmen built in code. Each nation has its own uniform and headgear:
## US M1938 tanker helmet with olive drab jacket, Soviet padded shlemofon with dark overalls,
## German black Panzer wrap uniform with M43 field cap and intercom headphones.
## A figure is built around its head: the head centre is the node origin, it faces -Z and +X
## is its right. Poses: seated (legs fold to reach the floor), standing (knees bend if the
## floor is close; a step appears under the feet if it is far). Turret crew sit with their
## knees further down (knee_z) so their legs clear the driver below the turret front.
class_name CrewModels
extends RefCounted

const K := preload("res://scripts/mesh_kit.gd")

const HIP_Y := -0.71  # hip joints below the head centre, sitting or standing upright
const THIGH := 0.42
const SHIN := 0.42
const FOOT_H := 0.07

static var _mats := {}

static func _m(key: String, c: Color, rough := 0.9) -> StandardMaterial3D:
	if not _mats.has(key):
		_mats[key] = K.mat(c, rough)
	return _mats[key]

## Colours for each nation's crew uniform.
static func palette(nation: String) -> Dictionary:
	var skin := _m("skin", Color(0.86, 0.68, 0.55), 0.7)
	match nation:
		"USSR":
			return {"skin": skin, "top": _m("su_top", Color(0.2, 0.22, 0.27)), "legs": _m("su_legs", Color(0.18, 0.2, 0.25)),
				"boots": _m("su_boots", Color(0.07, 0.07, 0.07), 0.6), "belt": _m("su_belt", Color(0.35, 0.22, 0.12), 0.6),
				"hat": _m("su_hat", Color(0.1, 0.09, 0.08), 0.6), "hat2": _m("su_hat2", Color(0.16, 0.14, 0.12), 0.6),
				"metal": _m("dark_metal", Color(0.15, 0.15, 0.15), 0.5)}
		"Germany":
			return {"skin": skin, "top": _m("de_top", Color(0.08, 0.08, 0.09)), "legs": _m("de_legs", Color(0.07, 0.07, 0.08)),
				"boots": _m("de_boots", Color(0.05, 0.05, 0.05), 0.5), "belt": _m("de_belt", Color(0.04, 0.04, 0.04), 0.5),
				"hat": _m("de_hat", Color(0.06, 0.06, 0.07)), "hat2": _m("de_pink", Color(0.85, 0.55, 0.6)),
				"metal": _m("dark_metal", Color(0.15, 0.15, 0.15), 0.5)}
		_:
			return {"skin": skin, "top": _m("us_top", Color(0.45, 0.42, 0.3)), "legs": _m("us_legs", Color(0.36, 0.34, 0.25)),
				"boots": _m("us_boots", Color(0.3, 0.19, 0.11), 0.6), "belt": _m("us_belt", Color(0.52, 0.48, 0.34)),
				"hat": _m("us_hat", Color(0.3, 0.26, 0.17), 0.6), "hat2": _m("us_hat2", Color(0.2, 0.16, 0.1), 0.6),
				"metal": _m("dark_metal", Color(0.15, 0.15, 0.15), 0.5)}

## Arm poses: [elbow, hand] for the right arm; the left arm mirrors x.
const ARMS := {
	"levers": [Vector3(0.23, -0.47, -0.12), Vector3(0.17, -0.6, -0.4)],      # driver on the steering levers
	"wheels": [Vector3(0.25, -0.47, -0.1), Vector3(0.15, -0.5, -0.37)],      # gunner on traverse / elevation handwheels
	"rim": [Vector3(0.36, -0.36, -0.02), Vector3(0.32, -0.26, -0.3)],        # commander head out, hands on the hatch ring
	"periscope": [Vector3(0.25, -0.28, -0.14), Vector3(0.12, -0.06, -0.23)], # hands up on a periscope
	"shell": [Vector3(0.21, -0.5, -0.12), Vector3(0.1, -0.44, -0.38)],       # loader holding a round
	"rest": [Vector3(0.23, -0.5, 0.0), Vector3(0.18, -0.68, -0.22)],         # hands on the thighs
}

## Joint positions for a pose. floor_dy = distance from the head centre down to whatever the
## feet stand on. Returns hips, knees, ankles (left, right), plus whether a step is needed.
static func legs(seated: bool, floor_dy: float, knee_z := -0.42) -> Dictionary:
	var out := {"hip_y": HIP_Y, "knee": [], "ankle": [], "step_y": NAN}
	var hip_y := HIP_Y
	for sx in [-1.0, 1.0]:
		var knee: Vector3
		var ankle: Vector3
		if seated:
			var reach := absf(HIP_Y) + SHIN + FOOT_H + 0.03  # head to floor with shins vertical
			if floor_dy >= reach:
				knee = Vector3(sx * 0.11, HIP_Y - 0.03 - (0.42 + knee_z) * 0.6, knee_z)
				ankle = Vector3(sx * 0.12, knee.y - SHIN, knee_z - 0.03)
				if floor_dy > reach + 0.06:
					out["step_y"] = ankle.y - FOOT_H
			elif floor_dy > absf(HIP_Y) + 0.1:
				# Low seat: shins slope forward to reach the floor.
				knee = Vector3(sx * 0.11, HIP_Y - 0.03, -0.42)
				var drop := floor_dy - FOOT_H - absf(knee.y)
				ankle = Vector3(sx * 0.12, -(floor_dy - FOOT_H), knee.z - sqrt(maxf(SHIN * SHIN - drop * drop, 0.0)))
			else:
				# Sitting on the floor itself, legs out in front (T-34 driver).
				hip_y = -(floor_dy - 0.1)
				knee = Vector3(sx * 0.11, hip_y + 0.04, -0.42)
				ankle = Vector3(sx * 0.12, hip_y - 0.02, -0.82)
		else:
			var full := absf(HIP_Y) + THIGH + SHIN + FOOT_H
			if floor_dy >= full:
				knee = Vector3(sx * 0.11, HIP_Y - THIGH, -0.03)
				ankle = Vector3(sx * 0.12, HIP_Y - THIGH - SHIN, 0.0)
				if floor_dy > full + 0.04:
					out["step_y"] = ankle.y - FOOT_H
			else:
				# Crouch: the knees come forward so the feet reach the floor.
				var h := maxf(floor_dy - FOOT_H - absf(HIP_Y), 0.3)
				var kz := -sqrt(maxf(THIGH * THIGH - h * h * 0.25, 0.0))
				knee = Vector3(sx * 0.11, HIP_Y - h * 0.5, kz)
				ankle = Vector3(sx * 0.12, HIP_Y - h, 0.0)
		out["knee"].append(knee)
		out["ankle"].append(ankle)
	out["hip_y"] = hip_y
	return out

## Builds one crewman. Returns a Node3D (origin = head centre) with children:
## "Body" (a hip pivot holding the merged figure, so the man can slump) and "Step"
## (a footrest or platform when his feet don't reach the floor; may be empty).
static func build(nation: String, seated: bool, arms: String, floor_dy: float, solid: Material = null, knee_z := -0.42,
		tint := "") -> Node3D:
	var root := Node3D.new()
	root.name = "Crewman"
	var p := palette(nation)
	if tint != "":  # another uniform in the same cut: "r,g,b"
		var c := tint.split_floats(",")
		p["top"] = _m("top_" + tint, Color(c[0], c[1], c[2]))
		p["legs"] = _m("legs_" + tint, Color(c[0], c[1], c[2]).darkened(0.12))
	if solid:
		for k in p.keys():
			p[k] = solid
	var lg := legs(seated, floor_dy, knee_z)
	var hip_y: float = lg["hip_y"]
	var pivot := Node3D.new()
	pivot.name = "Body"
	pivot.position = Vector3(0, hip_y, 0)
	root.add_child(pivot)
	var body := Node3D.new()
	body.position = Vector3(0, -hip_y, 0)  # body parts are placed relative to the head again
	pivot.add_child(body)
	_torso(body, p, nation)
	# Arms.
	var a: Array = ARMS.get(arms, ARMS["rest"])
	for sx in [-1.0, 1.0]:
		var sh := Vector3(sx * 0.19, -0.22, 0.02)
		var el: Vector3 = a[0] * Vector3(sx, 1, 1)
		var hd: Vector3 = a[1] * Vector3(sx, 1, 1)
		K.sphere(body, 0.064, 0.128, sh, p["top"])
		limb(body, sh, el, 0.055, p["top"])
		limb(body, el, hd, 0.046, p["top"])
		K.sphere(body, 0.045, 0.1, hd, p["skin"])
	# Legs.
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var hip := Vector3(sx * 0.1, hip_y, 0.03)
		var kn: Vector3 = lg["knee"][i]
		var an: Vector3 = lg["ankle"][i]
		limb(body, hip, kn, 0.075, p["legs"])
		limb(body, kn, an, 0.06, p["legs"])
		# Boot: toe forward of the ankle.
		K.box(body, Vector3(0.11, 0.09, 0.27), an + Vector3(0, -0.03, -0.06), p["boots"])
	_head(body, p, nation)
	K.merge(body)
	var step := Node3D.new()
	step.name = "Step"
	root.add_child(step)
	if not is_nan(float(lg["step_y"])):
		var sy: float = lg["step_y"]
		var sz: float = -0.45 if seated else 0.0
		K.box(step, Vector3(0.42, 0.04, 0.3), Vector3(0, sy - 0.02, sz), _m("step", Color(0.22, 0.22, 0.21), 0.6))
		K.merge(step)
	return root

static func _torso(b: Node3D, p: Dictionary, nation: String) -> void:
	# Chest, belly and seat, flattened front to back.
	var chest := K.cyl(b, 0.2, 0.17, 0.3, Vector3(0, -0.34, 0.02), p["top"])
	chest.scale = Vector3(1, 1, 0.62)
	var belly := K.cyl(b, 0.17, 0.165, 0.24, Vector3(0, -0.56, 0.03), p["top"])
	belly.scale = Vector3(1, 1, 0.64)
	K.box(b, Vector3(0.34, 0.14, 0.22), Vector3(0, -0.7, 0.04), p["legs"])
	var belt := K.cyl(b, 0.172, 0.172, 0.05, Vector3(0, -0.64, 0.03), p["belt"])
	belt.scale = Vector3(1, 1, 0.66)
	K.cyl(b, 0.05, 0.055, 0.1, Vector3(0, -0.15, 0.01), p["skin"])  # neck
	# Collar.
	var col := K.cyl(b, 0.075, 0.09, 0.05, Vector3(0, -0.19, 0.01), p["top"])
	col.scale = Vector3(1, 1, 0.9)
	match nation:
		"Germany":
			# Double-breasted wrap jacket: wide lapels and pink-piped collar patches.
			K.box(b, Vector3(0.05, 0.03, 0.01), Vector3(-0.06, -0.22, -0.11), p["hat2"], Vector3(0, 0, 25))
			K.box(b, Vector3(0.05, 0.03, 0.01), Vector3(0.06, -0.22, -0.11), p["hat2"], Vector3(0, 0, -25))
			K.box(b, Vector3(0.012, 0.2, 0.01), Vector3(0.07, -0.38, -0.125), p["belt"], Vector3(0, 0, 8))
		"USSR":
			K.box(b, Vector3(0.012, 0.3, 0.01), Vector3(0, -0.42, -0.125), p["belt"])  # overall zip / buttons
		_:
			# Knit collar and cuffs of the tanker's jacket are lighter brown-green.
			K.box(b, Vector3(0.012, 0.3, 0.01), Vector3(0, -0.42, -0.125), p["hat2"])

static func _head(b: Node3D, p: Dictionary, nation: String) -> void:
	var head := K.sphere(b, 0.095, 0.23, Vector3.ZERO, p["skin"])
	head.scale = Vector3(0.95, 1, 1.05)
	K.box(b, Vector3(0.03, 0.05, 0.04), Vector3(0, -0.015, -0.108), p["skin"])  # nose
	for sx in [-1.0, 1.0]:
		K.sphere(b, 0.012, 0.024, Vector3(sx * 0.034, 0.012, -0.09), p["metal"])  # eyes
	match nation:
		"USSR":
			# Padded tanker's helmet: three long ridges over the top, padded ear pieces,
			# a roll across the forehead.
			K.sphere(b, 0.112, 0.112, Vector3(0, 0.02, 0.005), p["hat"], true).scale = Vector3(1, 1.05, 1.08)
			for x in [-0.045, 0.0, 0.045]:
				K.cyl(b, 0.02, 0.02, 0.15, Vector3(x, 0.02 + sqrt(0.112 * 0.112 - x * x) * 1.05 - 0.004, 0.0), p["hat2"], Vector3(90, 0, 0), 6)
			for sx in [-1.0, 1.0]:
				K.box(b, Vector3(0.045, 0.14, 0.12), Vector3(sx * 0.1, -0.025, 0.01), p["hat"])
				K.cyl(b, 0.035, 0.035, 0.03, Vector3(sx * 0.125, -0.02, 0.01), p["hat2"], Vector3(0, 0, 90), 10)
			K.cyl(b, 0.025, 0.025, 0.2, Vector3(0, 0.065, -0.095), p["hat2"], Vector3(0, 0, 90), 8)
		"Germany":
			# M43 field cap with a short visor, and the intercom headset over it.
			K.cyl(b, 0.1, 0.102, 0.07, Vector3(0, 0.08, 0.005), p["hat"], Vector3.ZERO, 14).scale = Vector3(1, 1, 1.1)
			K.box(b, Vector3(0.15, 0.012, 0.06), Vector3(0, 0.05, -0.12), p["hat"], Vector3(-12, 0, 0))
			K.box(b, Vector3(0.025, 0.02, 0.005), Vector3(0, 0.09, -0.112), p["hat2"])  # cap badge
			K.box(b, Vector3(0.24, 0.014, 0.025), Vector3(0, 0.12, 0.0), p["metal"])  # headband
			for sx in [-1.0, 1.0]:
				K.box(b, Vector3(0.014, 0.12, 0.025), Vector3(sx * 0.115, 0.06, 0.0), p["metal"])
				K.cyl(b, 0.04, 0.04, 0.035, Vector3(sx * 0.11, -0.01, 0.0), p["metal"], Vector3(0, 0, 90), 10)
		_:
			# M1938 tanker helmet: fibre dome with raised padding ribs, leather ear flaps,
			# goggles pushed up on the front.
			K.sphere(b, 0.115, 0.115, Vector3(0, 0.015, 0.005), p["hat"], true).scale = Vector3(1, 1.0, 1.08)
			for x in [-0.05, 0.0, 0.05]:
				K.cyl(b, 0.014, 0.014, 0.15, Vector3(x, 0.015 + sqrt(0.115 * 0.115 - x * x) - 0.002, 0.0), p["hat2"], Vector3(90, 0, 0), 6)
			K.cyl(b, 0.118, 0.118, 0.025, Vector3(0, 0.03, 0.005), p["hat2"], Vector3.ZERO, 14).scale = Vector3(1, 1, 1.08)
			for sx in [-1.0, 1.0]:
				K.box(b, Vector3(0.04, 0.13, 0.11), Vector3(sx * 0.1, -0.035, 0.01), p["hat2"])
				K.cyl(b, 0.028, 0.028, 0.03, Vector3(sx * 0.045, 0.075, -0.105), _m("lens", Color(0.25, 0.3, 0.3), 0.2), Vector3(90, 0, 0), 10)
			K.box(b, Vector3(0.2, 0.02, 0.02), Vector3(0, 0.075, -0.1), p["metal"])

## Capsule from a to b.
static func limb(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var d := b - a
	var len := d.length()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = len + r * 2.0
	cm.radial_segments = 8
	cm.rings = 2
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	var y := d / maxf(len, 0.0001)
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

## A complete round of ammunition (brass case and projectile), lying along -Z from origin.
static func round_mesh(parent: Node3D, cal_m: float, length: float, pos: Vector3, rot_deg := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	var case_len := length * 0.58
	var r := cal_m * 0.5
	var brass := _m("brass", Color(0.78, 0.6, 0.27), 0.35)
	var proj := _m("proj", Color(0.2, 0.2, 0.19), 0.5)
	K.cyl(n, r * 1.15, r * 1.25, case_len, Vector3(0, 0, -case_len * 0.5), brass, Vector3(-90, 0, 0), 10)
	K.cyl(n, r * 1.3, r * 1.3, 0.012, Vector3(0, 0, -0.006), brass, Vector3(-90, 0, 0), 10)  # rim
	var pl := length - case_len
	K.cyl(n, r, r, pl * 0.55, Vector3(0, 0, -case_len - pl * 0.275), proj, Vector3(-90, 0, 0), 10)
	K.cyl(n, r * 0.2, r, pl * 0.45, Vector3(0, 0, -case_len - pl * 0.55 - pl * 0.225), proj, Vector3(-90, 0, 0), 10)
	return n
