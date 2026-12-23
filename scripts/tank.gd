## A tank built from data/tanks.json (or put together in the garage, see tank_builder.gd): faceted hull and turret made of armor plates,
## each plate a collider tagged with its armor zone so shells can work out what they hit.
class_name Tank
extends CharacterBody3D

signal knocked_out(tank: Tank)
signal fired(tank: Tank)

const ARMOR_LAYER := 2      # plates that shells test against
const TANK_BODY_LAYER := 4  # the movement collider (world is layer 1)
const PLATE_VIS := 0.06     # visual plate thickness in metres
const GUN_ELEV_SPEED := 5.0 # deg/s
const ShellScript := preload("res://scripts/shell.gd")

var tank_id := ""
var data: Dictionary
var model: Dictionary
var team := 0
var display_name := ""

# Controls, set every frame by the player or the AI (-1..1).
var throttle := 0.0
var steer := 0.0
var turret_input := 0.0
var gun_input := 0.0
var want_fire := false
var aim_slow := false

var health := 100.0
var alive := true
var immobilized := false
var track_broken := false  # stopped by a thrown track; the crew can always mend that
var sight_damaged := false  # cracked optics: the gun shoots wide
const DamageModelScript := preload("res://scripts/damage_model.gd")
var dm  # DamageModel: internal parts: crew, ammo, fuel, engine, transmission, breech
var gun_broken := false
var on_fire := false
var fire_left := 0.0
signal burning(tank: Tank, on: bool)

# ---- crew
const ROLES := ["commander", "gunner", "loader", "driver", "radio"]
const ROLE_NAMES := {"commander": "Commander", "gunner": "Gunner", "loader": "Loader",
	"driver": "Driver", "radio": "Radio operator"}
const NAMES := {
	"USA": ["Sgt. Miller", "Cpl. Kowalski", "Pvt. Brooks", "Pvt. Russo", "Pvt. Hayes", "Sgt. Dunn", "Cpl. Ortiz"],
	"USSR": ["Lt. Ivanov", "Sgt. Petrov", "Pvt. Smirnov", "Sgt. Volkov", "Pvt. Kozlov", "Sgt. Popov", "Pvt. Orlov"],
	"Germany": ["Lt. Becker", "Uffz. Hartmann", "Gefr. Weber", "Obgfr. Krause", "Pz.Sch. Vogel", "Fw. Lang", "Gefr. Roth"],
	"UK": ["Lt. Ashworth", "Sgt. Barker", "Cpl. Evans", "Tpr. Murphy", "Tpr. Lowe", "Sgt. Fraser", "Tpr. Hughes"],
	"France": ["Lt. Moreau", "Sgt. Lefèvre", "Cpl. Garnier", "Cav. Petit", "Cav. Roux", "Sgt. Blanc", "Cav. Faure"],
	"Italy": ["Ten. Conti", "Serg. Ferrari", "Cap. Bruno", "Carr. Greco", "Carr. Riva", "Serg. Marino", "Carr. Fontana"],
	"Japan": ["Lt. Sato", "Sgt. Tanaka", "Cpl. Mori", "Pvt. Ito", "Pvt. Kato", "Sgt. Ueda", "Pvt. Ono"],
	"Sweden": ["Lt. Lindberg", "Sgt. Nyström", "Cpl. Holm", "Pvt. Berg", "Pvt. Ek", "Sgt. Sandin", "Pvt. Dahl"],
}
signal crew_hit(tank: Tank, role: String, crewman: String)
var crew := {}  # role -> {"name": String, "ok": bool}
var manual_loading := false  # true when the player is the loader
var reload_left := 0.0
var ammo_ids: Array = []
var ammo_index := 0
var speed := 0.0
var turret: Node3D
var gun_pivot: Node3D
var muzzle: Node3D
var plates: Array[StaticBody3D] = []
var _materials: Array[StandardMaterial3D] = []

func setup(id: String, team_: int) -> void:
	tank_id = id
	team = team_
	data = TankDB.tank(id)
	model = data["model"]
	display_name = data["name"]
	ammo_ids = data["gun"]["ammo"]
	var names: Array = NAMES.get(data.get("nation", "USA"), NAMES["USA"]).duplicate()
	names.shuffle()
	for i in ROLES.size():
		crew[ROLES[i]] = {"name": names[i], "ok": true}
	collision_layer = TANK_BODY_LAYER
	add_to_group("tanks")
	collision_mask = 1 | TANK_BODY_LAYER
	floor_snap_length = 0.5
	_build()
	dm = DamageModelScript.new(self)

func current_ammo() -> Dictionary:
	return TankDB.ammo(ammo_ids[ammo_index])

func cycle_ammo() -> void:
	ammo_index = (ammo_index + 1) % ammo_ids.size()
	reload_left = float(data["gun"]["reload_s"])  # unloading and reloading takes a full cycle

func elevation_speed() -> float:
	return float(data.get("elevation_speed", GUN_ELEV_SPEED))

func reload_time() -> float:
	return float(data["gun"]["reload_s"])

# ---------------------------------------------------------------- building

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	_materials.append(m)
	return m

## Thin armor plate spanning from edge midpoint a to edge midpoint b, `width` wide along w_axis.
## `outward` is a rough direction away from the tank's inside, used to orient the face normal.
func _plate(parent: Node3D, zone: String, a: Vector3, b: Vector3, width: float, w_axis: Vector3,
		outward: Vector3, mat: Material) -> void:
	var y_axis := (b - a)
	var length := y_axis.length()
	y_axis = y_axis / length
	var x_axis := w_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	if z_axis.dot(outward) < 0.0:
		x_axis = -x_axis
		z_axis = -z_axis
	var basis := Basis(x_axis, y_axis, z_axis)
	var center := (a + b) * 0.5 - z_axis * PLATE_VIS * 0.5
	var body := StaticBody3D.new()
	body.collision_layer = ARMOR_LAYER
	body.collision_mask = 0
	body.transform = Transform3D(basis, center)
	body.set_meta("tank", self)
	body.set_meta("zone", zone)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, length, PLATE_VIS)
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	mesh.material_override = mat
	body.add_child(mesh)
	parent.add_child(body)
	plates.append(body)

func _armor_angle(zone: String) -> float:
	return deg_to_rad(float(data["armor"][zone]["angle_deg"]))

var visuals: Array[Node3D] = []

func _build() -> void:
	var detailed := TankModels.has_model(self)
	var c: Array = model["color"]
	var base_col := Color(c[0], c[1], c[2])
	var hull_mat := _mat(base_col)
	var turret_mat := _mat(base_col.lightened(0.06))
	var dark_mat := _mat(Color(0.12, 0.12, 0.11))

	var L: float = model["hull_length"]
	var W: float = model["hull_width"]
	var WU: float = model.get("upper_width", W)  # some hulls are narrower than their tracks up top
	var WL: float = model["lower_width"]
	var H: float = model["hull_height"]
	var cl: float = model["clearance"]
	var top := cl + H

	# Movement collider: a simple box.
	var col := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(W, H, L)
	col.shape = cb
	col.position = Vector3(0, cl + H * 0.5, 0)
	add_child(col)

	var hull := Node3D.new()
	hull.name = "Hull"
	add_child(hull)
	var X := Vector3.RIGHT
	var Z := Vector3.BACK  # +Z is the rear; the tank faces -Z

	# Side profile of the front: upper glacis leans back, lower plate leans under.
	var hl := H * float(model.get("nose_frac", 0.42))
	var hu := H - hl
	var du := minf(hu * tan(_armor_angle("hull_front_upper")), L * 0.3)
	var dl := minf(hl * tan(_armor_angle("hull_front_lower")), L * 0.15)
	var dr := minf(H * tan(_armor_angle("hull_rear")), L * 0.15)
	var front := -L * 0.5
	var rear := L * 0.5
	var nose := Vector3(0, cl + hl, front)
	if model.has("pike_deg"):
		# Pike nose (IS-3): two plates swept back from a centre ridge.
		var pk := deg_to_rad(float(model["pike_deg"]))
		for s in [-1.0, 1.0]:
			var face := Vector3(s * sin(pk), 0, -cos(pk))
			var low := Vector3(s * WU * 0.25, cl + hl, front + WU * 0.25 * tan(pk))
			_plate(hull, "hull_front_upper", low, low + Vector3(0, hu, 0) - face * (hu * tan(_armor_angle("hull_front_upper"))),
				WU * 0.5 / cos(pk) + 0.1, Vector3(cos(pk), 0, s * sin(pk)), face, hull_mat)
	else:
		# Older hulls have a shelf between the nose and an upright driver's plate.
		var step: float = model.get("front_step", 0.0)
		var foot := nose
		if step > 0.0:
			foot = nose + Vector3(0, 0.08, step)
			_plate(hull, "hull_front_lower", nose, foot, WU, X, Vector3.UP, hull_mat)
			du += step
		_plate(hull, "hull_front_upper", foot, Vector3(0, top, front + du), WU, X, -Z, hull_mat)
	_plate(hull, "hull_front_lower", Vector3(0, cl, front + dl), nose, WL, X, -Z, hull_mat)
	_plate(hull, "hull_rear", Vector3(0, cl, rear), Vector3(0, top, rear - dr), WU, X, Z, hull_mat)

	# Sides: lower hull sits between the tracks, upper hull (sponsons) spans the full width.
	var side_len := L - du * 0.15 - dr * 0.15
	var side_z := (du - dr) * 0.075
	var hs := H * float(model.get("sponson_frac", 0.45))
	var su := H - hs
	var inset := minf(su * tan(_armor_angle("hull_side_upper")), WU * 0.15)
	var inl := minf(hs * tan(_armor_angle("hull_side_lower")), WL * 0.1)
	for s in [-1.0, 1.0]:
		var o := Vector3(s, 0, 0)
		_plate(hull, "hull_side_lower", Vector3(s * (WL * 0.5 - inl), cl, side_z),
			Vector3(s * WL * 0.5, cl + hs, side_z), side_len, Z, o, hull_mat)
		_plate(hull, "hull_side_upper", Vector3(s * WU * 0.5, cl + hs, side_z),
			Vector3(s * (WU * 0.5 - inset), top, side_z), side_len, Z, o, hull_mat)
		if detailed:
			continue
		# Track run (visual only).
		var trk := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3((W - WL) * 0.5 - 0.04, cl + hs, L * 0.94)
		trk.mesh = tm
		trk.material_override = dark_mat
		trk.position = Vector3(s * (WL * 0.5 + (W - WL) * 0.25), (cl + hs) * 0.5, 0)
		hull.add_child(trk)
	# Roof.
	var roof_w := WU - inset * 2.0
	_plate(hull, "hull_roof", Vector3(0, top, front + du), Vector3(0, top, rear - dr), roof_w, X, Vector3.UP, hull_mat)

	# Turret.
	turret = Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, top, float(model["turret_z"]))
	add_child(turret)
	var tw: float = model["turret_width"]
	var tl: float = model["turret_length"]
	var th: float = model["turret_height"]
	var lean: Array = model.get("turret_lean", [tl * 0.3, tw * 0.2])  # how far the plates may lean in
	var tf := minf(tan(_armor_angle("turret_front")) * th, float(lean[0]))
	var ts := minf(tan(_armor_angle("turret_side")) * th, float(lean[1]))
	var tr := minf(tan(_armor_angle("turret_rear")) * th, tl * 0.3)
	var shift: float = model.get("turret_shift", 0.0)  # turrets with a bustle reach further back
	var tfront := -tl * 0.5 + shift
	var trear := tl * 0.5 + shift
	_plate(turret, "turret_front", Vector3(0, 0, tfront), Vector3(0, th, tfront + tf), float(model.get("turret_front_width", tw)), X, -Z, turret_mat)
	_plate(turret, "turret_rear", Vector3(0, 0, trear), Vector3(0, th, trear - tr), tw, X, Z, turret_mat)
	for s in [-1.0, 1.0]:
		_plate(turret, "turret_side", Vector3(s * tw * 0.5, 0, shift), Vector3(s * (tw * 0.5 - ts), th, shift),
			tl - (tf + tr) * 0.15, Z, Vector3(s, 0, 0), turret_mat)
	_plate(turret, "turret_roof", Vector3(0, th, tfront + tf), Vector3(0, th, trear - tr), tw - ts * 2.0, X, Vector3.UP, turret_mat)

	# Gun pivot, mantlet and barrel elevate together.
	gun_pivot = Node3D.new()
	gun_pivot.name = "Gun"
	gun_pivot.position = Vector3(0, th * 0.5, tfront + tf * 0.5)
	if model.has("gun_pivot"):
		gun_pivot.position = Vector3(0, float(model["gun_pivot"][0]), float(model["gun_pivot"][1]))
	turret.add_child(gun_pivot)
	var mw := tw * 0.42
	var mh := th * 0.72
	_plate(gun_pivot, "mantlet", Vector3(0, -mh * 0.5, -0.12), Vector3(0, mh * 0.5, -0.12), mw, X, -Z, turret_mat)
	var bl: float = model["barrel_length"]
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, 0, -bl - (0.0 if detailed else 0.2))
	gun_pivot.add_child(muzzle)
	if detailed:
		for p in plates:
			p.get_child(1).visible = false
		TankModels.build(self)
		return
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	var cal := float(data["gun"]["caliber_mm"]) / 1000.0
	cyl.top_radius = cal * 0.9
	cyl.bottom_radius = cal * 1.3
	cyl.height = bl
	barrel.mesh = cyl
	barrel.material_override = turret_mat
	barrel.rotation_degrees = Vector3(-90, 0, 0)
	barrel.position = Vector3(0, 0, -bl * 0.5 - 0.15)
	gun_pivot.add_child(barrel)

## Viewer helper: show the armor plates (hit zones) instead of the detailed model.
func set_armor_view(on: bool) -> void:
	for p in plates:
		p.get_child(1).visible = on or visuals.is_empty()
	for v in visuals:
		v.visible = not on

# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if not alive:
		throttle = 0.0
		steer = 0.0
		turret_input = 0.0
		gun_input = 0.0
		want_fire = false
	var top_speed := float(data["top_speed_kmh"]) / 3.6
	var accel := 0.07 * float(data["engine_hp"]) / float(data["mass_t"]) * float(data.get("accel", 1.0))
	if limping:
		top_speed *= 0.45
		accel *= 0.5
	var target := throttle * (top_speed if throttle >= 0.0 else top_speed * float(data.get("reverse", 0.3)))
	if immobilized or not has_driver():
		target = 0.0
		steer = 0.0
	elif not crew_ok("driver"):
		target *= 0.75  # radio operator driving
	speed = move_toward(speed, target, (accel if absf(target) > absf(speed) else accel * 2.5) * delta)
	var turn := deg_to_rad(float(data["hull_traverse_deg_s"])) * steer * (1.0 - 0.4 * absf(speed) / top_speed)
	if speed < -0.1:
		turn = -turn
	rotate_y(-turn * delta)
	var fwd := -global_transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 9.81 * delta
	move_and_slide()

	var slow := 0.4 if aim_slow else 1.0
	turret.rotate_y(-deg_to_rad(float(data["turret_traverse_deg_s"])) * turret_input * slow * delta)
	var elev: Array = data["gun"]["elevation_deg"]
	var pitch := gun_pivot.rotation_degrees.x + elevation_speed() * gun_input * slow * delta
	gun_pivot.rotation_degrees.x = clampf(pitch, float(elev[0]), float(elev[1]))

	if not manual_loading:
		reload_left = maxf(reload_left - delta / loader_factor(), 0.0)
	if on_fire and alive:
		_burn(delta)
	elif alive and (immobilized or gun_broken):
		_field_repair(delta)
	if want_fire and reload_left <= 0.0 and alive and not gun_broken and (crew_ok("gunner") or crew_ok("commander")):
		_fire()

## Rotates turret/gun toward world-space yaw/pitch targets at the tank's real traverse speed.
## Returns the remaining error in degrees. Used by the AI.
func aim_toward(world_dir: Vector3, delta: float) -> float:
	var local := global_transform.basis.inverse() * world_dir
	var want_yaw := atan2(-local.x, -local.z)
	var cur_yaw := turret.rotation.y
	var dy := wrapf(want_yaw - cur_yaw, -PI, PI)
	var max_y := deg_to_rad(float(data["turret_traverse_deg_s"])) * delta * (1.0 if crew_ok("gunner") else 0.6)
	turret.rotation.y = cur_yaw + clampf(dy, -max_y, max_y)
	var want_pitch := rad_to_deg(atan2(local.y, Vector2(local.x, local.z).length()))
	var elev: Array = data["gun"]["elevation_deg"]
	want_pitch = clampf(want_pitch, float(elev[0]), float(elev[1]))
	var dp := want_pitch - gun_pivot.rotation_degrees.x
	gun_pivot.rotation_degrees.x += clampf(dp, -elevation_speed() * delta, elevation_speed() * delta)
	return maxf(absf(rad_to_deg(dy)), absf(dp))

func barrel_dir() -> Vector3:
	return -muzzle.global_transform.basis.z

## Where each crew member's eyes are (world space), from the model's station data:
## commander head out of the hatch, gunner at the sight, loader at his periscope,
## driver and radio operator at their vision ports.
func station_eye(role: String) -> Vector3:
	var e: Array
	match role:
		"commander":
			e = model.get("commander_eye", [0.0, 1.4, 0.4])
			if not hatch_open:  # hatch shut: eyes at the cupola vision blocks instead of head out
				e = model.get("commander_eye_closed", [e[0], float(e[1]) - 0.45, e[2]])
			return turret.to_global(Vector3(e[0], e[1], e[2]))
		"loader":
			e = model.get("loader_eye", [0.4, 1.0, -0.3])
			return turret.to_global(Vector3(e[0], e[1], e[2]))
		"gunner":
			e = model.get("gunner_eye", [-0.25, 0.1, -0.4])
			return gun_pivot.to_global(Vector3(e[0], e[1], e[2]))
		"radio":
			e = model.get("driver_eye", [-0.5, 1.8, -1.8])
			return to_global(Vector3(-float(e[0]), e[1], e[2]))
		_:
			e = model.get("driver_eye", [-0.5, 1.8, -1.8])
			return to_global(Vector3(e[0], e[1], e[2]))

# ---------------------------------------------------------------- interior and crew figures

const TankInterior := preload("res://scripts/tank_interior.gd")
const CrewModels := preload("res://scripts/crew_models.gd")
const INTERIOR_LAYER := TankInterior.LAYER
var interior := {}      # from TankInterior.build: recoil node, cutaway nodes, all nodes
var crew_figs := {}     # role -> Node3D (commander: "commander" closed, "commander_open" head out)
var hidden_role := ""   # the player's own crewman is not drawn (the camera is his eyes)
var _bailed := false

## Where a crewman's head is: [parent node, position in that node's space]. Driver and radio
## operator sit in the hull; commander, gunner and loader ride the turret.
func crew_head_local(role: String, open := hatch_open) -> Array:
	var e: Array
	match role:
		"commander":
			if open:
				e = model.get("commander_eye", [0.0, 1.4, 0.4])
				return [turret, Vector3(e[0], float(e[1]) - 0.02, float(e[2]) + 0.09)]
			e = model.get("commander_eye_closed", model.get("commander_eye", [0.0, 1.0, 0.4]))
			return [turret, Vector3(e[0], minf(float(e[1]) - 0.02, TankInterior.commander_head_max(self)), float(e[2]) + 0.09)]
		"loader":
			e = model.get("loader_eye", [0.4, 1.0, -0.3])
			var stand := TankInterior.turret_floor_local(self) + 1.6
			return [turret, Vector3(e[0], minf(stand, TankInterior.loader_head_max(self)), float(e[2]) + 0.1)]
		"gunner":
			e = model.get("gunner_eye", [-0.25, 0.1, -0.4])
			var gp := gun_pivot.position
			return [turret, Vector3(signf(float(e[0])) * 0.42, gp.y + float(e[1]) - 0.05, gp.z + 0.55)]
		_:
			# Driver and radio operator: head just under the hull roof, behind the vision port.
			e = model.get("driver_eye", [-0.5, 1.8, -1.8])
			var hy := minf(float(e[1]) - 0.1, TankInterior.roof_y(self) - 0.2)
			var x := -float(e[0]) if role == "radio" else float(e[0])
			# Keep his face behind the inside of the glacis (the vision port is in the plate).
			var hz := maxf(float(e[2]) + 0.2, TankInterior.glacis_inner_z(self, hy + 0.1) + 0.22)
			if data.has("design"):
				# Any hull can be under him: slide the seat back until his boots clear the nose.
				var ankle: Vector3 = CrewModels.legs(true, hy - TankInterior.floor_y(self))["ankle"][0]
				hz = maxf(hz, float(TankInterior.cfg(tank_id)["floor_front"]) - ankle.z + 0.12)
			return [self, Vector3(x, hy, hz)]

## Where the eyes are when this crewman looks round inside the tank (world space). The
## commander ducks down out of the cupola to see into the turret.
func inside_eye(role: String) -> Vector3:
	var h: Array = crew_head_local(role, false if role == "commander" else hatch_open)
	var p: Vector3 = h[1]
	if role == "commander":
		p.y = minf(p.y, TankInterior.turret_roof_local(self) - 0.14)
	var n: Node3D = h[0]
	return n.to_global(p + Vector3(0, 0.02, -0.08))

## Interior for the player's tank (and the viewer). Lit by its own dome lights.
func build_interior() -> void:
	if not interior.is_empty() or not TankModels.has_model(self):
		return
	interior = TankInterior.build(self)

const CREW_POSE := {"driver": [true, "levers"], "radio": [true, "rest"], "gunner": [true, "wheels"],
	"commander": [true, "periscope"], "commander_open": [false, "rim"], "loader": [false, "shell"]}

## Crew figures. all_roles = false builds only the commander (all an enemy shows from outside).
func build_crew(all_roles := true) -> void:
	for f in crew_figs.values():
		f.queue_free()
	crew_figs.clear()
	var keys := ["commander", "commander_open"] if not all_roles else CREW_POSE.keys()
	for k in keys:
		var role: String = "commander" if k == "commander_open" else k
		var fig := make_crew_figure(k)
		var parent: Node3D = crew_head_local(role, k == "commander_open")[0]
		if role == "loader":
			fig.set_meta("base_yaw", fig.rotation.y)
			var shell := CrewModels.round_mesh(fig.get_node("Body").get_child(0), float(data["gun"]["caliber_mm"]) / 1000.0,
				float(TankInterior.cfg(tank_id)["round_len"]), Vector3(0, -0.43, -0.05))
			shell.name = "Shell"
			shell.visible = false
		parent.add_child(fig)
		_layers(fig, 1 | INTERIOR_LAYER)
		crew_figs[k] = fig
	_update_crew()

## One crewman posed for his seat (k = role, or "commander_open" for head out), positioned in
## his parent's space (hull or turret) but not yet added. solid = one flat material (x-ray).
func make_crew_figure(k: String, solid: Material = null) -> Node3D:
	var role: String = "commander" if k == "commander_open" else k
	var h: Array = crew_head_local(role, k == "commander_open")
	var parent: Node3D = h[0]
	var pos: Vector3 = h[1]
	var fl: float = TankInterior.floor_y(self) if parent == self else TankInterior.turret_floor_local(self)
	var pose: Array = CREW_POSE[k]
	var look: Dictionary = data.get("crew_look", {})
	var fig := CrewModels.build(look.get("look", data.get("nation", "USA")), pose[0], pose[1], pos.y - fl, solid,
		-0.42 if parent == self else -0.3, look.get("tint", ""))
	fig.name = "Crew_" + k
	fig.position = pos
	if role == "loader":
		fig.rotation.y = signf(pos.x) * 0.9  # turned toward the breech
	return fig

func _layers(n: Node, mask: int) -> void:
	if n is VisualInstance3D:
		n.layers = mask
	for ch in n.get_children():
		_layers(ch, mask)

## Viewer cutaway: hide the outside and the roofs so the interior and crew show.
func set_cutaway(on: bool) -> void:
	for v in visuals:
		v.visible = not on
	for p in plates:
		p.get_child(1).visible = false
	for n in interior.get("nodes", []):
		n.visible = true
	for n in interior.get("cut", []):
		n.visible = not on

## Outside model: "normal", "shadow" (still casts its shadow but is not drawn: used while
## looking round inside, so outside parts that reach into the turret don't show) or "hidden".
func set_exterior_mode(mode: String) -> void:
	for v in visuals:
		v.visible = mode != "hidden"
		for mi in v.get_children():
			if mi is GeometryInstance3D:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if mode == "shadow" \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func set_interior_visible(on: bool) -> void:
	for n in interior.get("nodes", []):
		n.visible = on

func _process(_delta: float) -> void:
	if not crew_figs.is_empty() or not interior.is_empty():
		_update_crew()

## Crew poses each frame: hatch open or shut, slumped if killed, gone if they bailed out or
## moved seats, loader fetching and ramming rounds, breech recoil after each shot.
func _update_crew() -> void:
	var now := Time.get_ticks_msec() * 0.001
	var rec: Node3D = interior.get("recoil")
	if rec:
		var dt := now - last_fire_time
		var back := 0.0
		if dt < 0.05:
			back = dt / 0.05
		elif dt < 0.8:
			back = 1.0 - (dt - 0.05) / 0.75
		rec.position.z = float(TankInterior.cfg(tank_id)["recoil_m"]) * clampf(back, 0.0, 1.0)
	if not alive:
		_bailed = true
	for k in crew_figs:
		var fig: Node3D = crew_figs[k]
		var role: String = "commander" if k == "commander_open" else k
		var c: Dictionary = crew.get(role, {"ok": true})
		var show := true
		if role == "commander":
			show = hatch_open == (k == "commander_open")
		if c.get("moved", false) or role == hidden_role:
			show = false
		if _bailed and c["ok"]:
			show = false  # the crew got out
		fig.visible = show
		var body: Node3D = fig.get_node("Body")
		body.rotation.x = 0.0 if c["ok"] else -0.55
		if not c["ok"] and k == "commander_open":
			fig.position.y = crew_head_local("commander", true)[1].y - 0.3
		if role == "loader" and fig.has_meta("base_yaw"):
			_animate_loader(fig, c["ok"])

func _animate_loader(fig: Node3D, ok: bool) -> void:
	var base: float = fig.get_meta("base_yaw")
	var shell: Node3D = fig.get_node("Body").get_child(0).get_node_or_null("Shell")
	var p := 1.0
	if ok and reload_left > 0.0 and not manual_loading:
		p = 1.0 - clampf(reload_left / reload_time(), 0.0, 1.0)
	elif ok and manual_loading and reload_left > 0.0:
		p = 0.5
	var yaw := 0.0
	var lean := 0.0
	if p < 0.35:  # turn to the rack and bend for a round
		var k := p / 0.35
		yaw = -signf(base) * 1.6 * sin(k * PI * 0.5)
		lean = -0.5 * sin(k * PI)
	elif p < 0.75:  # turn back with the round
		var k := (p - 0.35) / 0.4
		yaw = -signf(base) * 1.6 * (1.0 - k)
	elif p < 0.95:  # ram it home
		var k := (p - 0.75) / 0.2
		lean = -0.3 * sin(k * PI)
	fig.rotation.y = base + yaw
	if ok:
		fig.get_node("Body").rotation.x = lean
	if shell:
		shell.visible = ok and p > 0.3 and p < 0.9

var last_fire_time := -100.0
var hatch_open := true  # commander head out (AI commanders ride unbuttoned)

func _fire() -> void:
	last_fire_time = Time.get_ticks_msec() * 0.001
	reload_left = reload_time()
	var shell := ShellScript.new()
	get_tree().current_scene.add_child(shell)
	shell.launch(self, current_ammo(), muzzle.global_position, _shaken(barrel_dir()))
	fired.emit(self)
	_muzzle_flash()

## Firing on the move throws the shot off: more with speed, less with a stabilizer and a soft
## suspension. Standing still only the gun's own small spread is left.
func _shaken(dir: Vector3) -> Vector3:
	var spread := float(data.get("move_spread_mrad", 10.0)) / 1000.0 * clampf(absf(speed) / 5.5, 0.0, 1.0)
	spread = Vector2(spread, (float(data.get("spread_mrad", 0.2)) + (0.7 if sight_damaged else 0.0)) / 1000.0).length()
	var side := dir.cross(Vector3.UP).normalized()
	return dir.rotated(Vector3.UP, randfn(0.0, spread)).rotated(side, randfn(0.0, spread * 0.6))

func _muzzle_flash() -> void:
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.4)
	flash.light_energy = 6.0
	flash.omni_range = 8.0
	muzzle.add_child(flash)
	get_tree().create_timer(0.08).timeout.connect(flash.queue_free)

## Called by a shell that penetrated. Returns a short description of the damage.
## A shell got through: trace its path, spall and burst through the real internal parts
## (see DamageModel) and apply whatever they hit. Returns a summary and the x-ray data.
func penetrate(hit_pos: Vector3, dir: Vector3, normal: Vector3, ammo: Dictionary, excess_mm: float,
		thickness_mm: float, obliquity_deg: float, rng: RandomNumberGenerator, spall := 1.0) -> Dictionary:
	if not alive:
		return {"note": "already knocked out", "rays": [], "modules": dm.snapshot([]), "burst": null}
	var r: Dictionary = dm.penetrate(hit_pos, dir, normal, ammo, excess_mm, thickness_mm, obliquity_deg, rng, spall)
	var notes: Array = []
	var killed: Array = []
	var wounded: Array = []
	var detonated := false
	for ev in r["events"]:
		var e := String(ev)
		if e == "ammo_detonation":
			detonated = true
		elif e == "fire" and not on_fire:
			on_fire = true
			fire_left = rng.randf_range(8.0, 15.0)
			notes.append("fire!")
			burning.emit(self, true)
		elif e == "engine_destroyed":
			immobilized = true
			notes.append("engine destroyed")
		elif e == "transmission_destroyed":
			immobilized = true
			notes.append("transmission destroyed")
		elif e == "breech_destroyed":
			gun_broken = true
			notes.append("gun breech destroyed")
		elif e.begins_with("crew_killed:"):
			killed.append(e.substr(12))
		elif e.begins_with("crew_wounded:"):
			wounded.append(e.substr(13))
	wounded = wounded.filter(func(x): return not (x in killed))
	for role in killed:
		_kill_crew(role)
	if killed.size() > 0:
		notes.append("killed: " + ", ".join(killed.map(func(x): return ROLE_NAMES[x].to_lower())))
	if wounded.size() > 0:
		notes.append("wounded: " + ", ".join(wounded.map(func(x): return ROLE_NAMES[x].to_lower())))
	health = _integrity()
	if detonated:
		for role in ROLES:
			if crew[role]["ok"]:
				_kill_crew(role)
		notes.insert(0, "AMMO DETONATION")
		health = 0.0
		_knock_out()
	elif crew_out_count() >= 3:
		notes.append("crew bails out")
		health = 0.0
		_knock_out()
	elif r["hits"].is_empty():
		notes.append("went through without hitting anything vital")
	return {"note": ", ".join(notes), "rays": r["rays"], "burst": r["burst"], "modules": dm.snapshot(r["hits"]),
		"killed": killed, "wounded": wounded}

## An explosion outside the armor, `kg` of TNT equivalent at `pos`. It can't get in, but it
## breaks tracks and cracks sights. `zone` is the plate it burst on, or "" for a near miss.
func blast(pos: Vector3, kg: float, zone: String, rng: RandomNumberGenerator) -> String:
	if not alive or kg <= 0.0:
		return ""
	var notes: Array = []
	var p := to_local(pos)
	var half_w := float(model["hull_width"]) * 0.5
	var half_l := float(model["hull_length"]) * 0.5
	var reach := 0.6 + 0.9 * pow(kg, 1.0 / 3.0)
	# Distance to the nearer track run, a belt along each side up to about 0.9 m high.
	var gap := INF
	for s in [-1.0, 1.0]:
		gap = minf(gap, p.distance_to(Vector3(s * (half_w - 0.25), clampf(p.y, 0.0, 0.9), clampf(p.z, -half_l, half_l))))
	if not immobilized and rng.randf() < 0.8 * clampf(1.0 - gap / reach, 0.0, 1.0) * clampf(pow(kg, 0.3), 0.3, 1.3):
		immobilized = true
		track_broken = true
		notes.append("track broken")
	if not sight_damaged and (zone in ["turret_front", "mantlet"]) and rng.randf() < clampf(0.3 * pow(kg, 0.4), 0.05, 0.6):
		sight_damaged = true
		notes.append("gun sight cracked")
	return ", ".join(notes)

func _kill_crew(role: String) -> void:
	if not crew[role]["ok"]:
		return
	crew[role]["ok"] = false
	casualties += 1
	var m: Dictionary = dm.module(role)
	if not m.is_empty():
		m["state"] = "destroyed"
	crew_hit.emit(self, role, crew[role]["name"])

## Rough "how much of the tank still works" figure for the HUD.
func _integrity() -> float:
	var total := 0.0
	var left := 0.0
	for m in dm.modules:
		total += float(m["max_hp"])
		left += maxf(float(m["hp"]), 0.0) if m["state"] != "destroyed" else 0.0
	return 100.0 * left / maxf(total, 1.0)

## Fire: the crew fight it; if it burns too long they bail out.
func _burn(delta: float) -> void:
	var fighters := 0
	for role in ROLES:
		if crew_ok(role):
			fighters += 1
	if fighters >= 2 and randf() < 0.08 * delta * fighters * float(data.get("fire_fighting", 1.0)):
		on_fire = false
		burning.emit(self, false)
		return
	fire_left -= delta
	if fire_left <= 0.0:
		on_fire = false
		health = 0.0
		_knock_out()

const REPAIR_SECONDS := 60.0
signal repaired(tank: Tank, what: String)
var limping := false      # engine or gearbox patched up: half speed for the rest of the battle
var _repair_time := 0.0

## A crew with tools and spares can patch up a wrecked engine, gearbox or breech. It takes a
## minute with 100% field repairs, longer with less, and all but the wounded lend a hand.
func _field_repair(delta: float) -> void:
	var skill := float(data.get("field_repair", 0.0))
	var hands := 0
	for role in ROLES:
		if crew_ok(role):
			hands += 1
	if track_broken:
		skill = maxf(skill, 0.6)  # every crew carries spare links and knows the job
	if skill < 0.05 or hands < 2:
		return
	_repair_time += delta * skill * hands / 5.0
	if _repair_time < REPAIR_SECONDS:
		return
	_repair_time = 0.0
	var what := ""
	if track_broken:
		track_broken = false
		what = "track"
		# The engine or gearbox may have been wrecked as well.
		immobilized = not (dm.is_ok("engine") and dm.is_ok("transmission"))
		repaired.emit(self, what)
		return
	if gun_broken:
		gun_broken = false
		what = "gun"
	else:
		immobilized = false
		limping = true
		what = "engine"
	for m in dm.modules:
		if m["state"] == "destroyed" and m["kind"] in (["breech"] if what == "gun" else ["engine", "transmission"]):
			m["state"] = "damaged"
			m["hp"] = 1
	repaired.emit(self, what)

## Short status for the HUD: what is broken.
func status_text() -> String:
	var bits: Array = []
	if on_fire:
		bits.append("FIRE")
	if track_broken:
		bits.append("track broken")
	elif immobilized:
		bits.append("immobilized")
	elif limping:
		bits.append("limping")
	if gun_broken:
		bits.append("gun out")
	if sight_damaged:
		bits.append("sight cracked")
	return "OK" if bits.is_empty() else ", ".join(bits)

func _knock_out() -> void:
	alive = false
	for m in _materials:
		m.albedo_color = m.albedo_color.darkened(0.6)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.45, 0.1)
	fire.light_energy = 3.0
	fire.omni_range = 10.0
	fire.position = Vector3(0, float(model["hull_height"]) + 1.5, 0)
	add_child(fire)
	knocked_out.emit(self)

# ---------------------------------------------------------------- crew

func crew_ok(role: String) -> bool:
	return crew.has(role) and crew[role]["ok"]

var casualties := 0

func crew_out_count() -> int:
	return casualties

func has_driver() -> bool:
	return crew_ok("driver") or crew_ok("radio")

## Reload takes longer when someone else has to load.
func loader_factor() -> float:
	if crew_ok("loader"):
		return 1.0
	return 2.2 if (crew_ok("commander") or crew_ok("gunner")) else 99.0

## Which crew are near the hit, by zone. Returns names of anyone wounded.
func _wound_crew(zone: String, ammo: Dictionary, rng: RandomNumberGenerator) -> Array:
	var near: Array
	if zone.begins_with("turret") or zone == "mantlet":
		near = ["commander", "gunner", "loader"]
	elif zone.begins_with("hull_front"):
		near = ["driver", "radio"]
	elif zone.begins_with("hull_side"):
		near = ["driver", "radio", "gunner", "loader"]
	else:
		near = []
	var chance := 0.55 if ammo.get("has_explosive", false) else 0.35
	var out: Array = []
	for r in near:
		if crew[r]["ok"] and rng.randf() < chance:
			crew[r]["ok"] = false
			casualties += 1
			out.append("%s (%s)" % [crew[r]["name"], ROLE_NAMES[r].to_lower()])
			crew_hit.emit(self, r, crew[r]["name"])
	return out
