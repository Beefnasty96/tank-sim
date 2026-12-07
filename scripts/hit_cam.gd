## X-ray hit camera: after a hit, an inset shows a see-through copy of the tank that was
## struck, with its crew, ammunition, engine, fuel and gun breech inside, the plate that was
## hit, and the shell's path: stopped at the plate, glancing off, or punching through with a
## spray of spall. Damaged parts and wounded crew turn red. It plays for a few seconds.
extends Control

const TankScript := preload("res://scripts/tank.gd")
const K := preload("res://scripts/mesh_kit.gd")
const SHOW_TIME := 5.0

var vp: SubViewport
var cam: Camera3D
var world_root: Node3D
var title: Label
var detail: Label
var ghost: Node3D
var focus := Vector3.ZERO
var approach := Vector3.FORWARD
var t := 0.0
var showing := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.56
	anchor_right = 0.995
	anchor_top = 0.11
	anchor_bottom = 0.6
	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.1, 0.92)
	sb.border_color = Color(0.5, 0.7, 0.85)
	sb.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 4
	box.offset_top = 4
	box.offset_right = -4
	box.offset_bottom = -4
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_2X
	box.add_child(vp)
	world_root = Node3D.new()
	vp.add_child(world_root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.04, 0.08, 0.13)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment = e
	world_root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 40.0
	world_root.add_child(cam)
	title = _label(22, Vector2(12, 8))
	detail = _label(15, Vector2(12, 40))
	var legend := RichTextLabel.new()
	legend.bbcode_enabled = true
	legend.fit_content = true
	legend.scroll_active = false
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_theme_font_size_override("normal_font_size", 13)
	legend.anchor_top = 1.0
	legend.anchor_bottom = 1.0
	legend.anchor_right = 1.0
	legend.offset_top = -24
	legend.offset_left = 12
	legend.text = "[color=#5be673]crew[/color] · [color=#ffd933]ammo[/color] · [color=#d98040]fuel[/color] · [color=#999aa6]engine[/color] · [color=#ff8c1a]damaged[/color] · [color=#ff2a1a]destroyed[/color] · [color=#ff4d1a]shell[/color] · [color=#ffa640]spall[/color] · [color=#fff280]fragments[/color]"
	add_child(legend)
	visible = false

func _label(size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func show_hit(info: Dictionary, ours: bool) -> void:
	if not info.has("hit_local"):
		return
	if ghost:
		ghost.queue_free()
	ghost = Node3D.new()
	world_root.add_child(ghost)
	var target = info["target"]
	_build_ghost(target, info)
	_draw_shell(info)
	var res: int = info["result"]
	var colors := {Ballistics.Result.PENETRATION: Color(1.0, 0.35, 0.2), Ballistics.Result.RICOCHET: Color(0.95, 0.95, 0.6)}
	title.text = "%s  %s" % ["OUR HIT" if ours else "WE WERE HIT", Ballistics.result_name(res).to_upper()]
	title.add_theme_color_override("font_color", colors.get(res, Color(0.75, 0.85, 1.0)))
	var lines := ["%s, %s at %d m" % [target.display_name, String(info["zone"]).replace("_", " "), int(info["range_m"])],
		"%s: %.0f mm pen vs %.0f mm effective (%.0f mm at %.0f°)" % [info["ammo"], info["penetration_mm"],
			info["effective_mm"], info["thickness_mm"], info["obliquity_deg"]]]
	if String(info.get("damage", "")) != "":
		lines.append(info["damage"])
	detail.text = "\n".join(lines)
	focus = info["hit_local"]
	approach = -Vector3(info["dir_local"])
	t = 0.0
	showing = true
	visible = true

func _process(delta: float) -> void:
	if not showing:
		return
	t += delta
	if t > SHOW_TIME:
		showing = false
		visible = false
		if ghost:
			ghost.queue_free()
			ghost = null
		return
	# Start looking along the shell's path, then swing round to the side.
	var flat := Vector3(approach.x, 0, approach.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.BACK
	var swing := lerpf(0.35, 1.2, smoothstep(0.0, SHOW_TIME, t))
	var dir := flat.rotated(Vector3.UP, swing) * 6.3 + Vector3.UP * 2.8
	cam.position = focus + dir
	cam.look_at(focus * Vector3(0.5, 1, 0.5) + Vector3.UP * 0.4)

# ---------------------------------------------------------------- the see-through tank

func _xray_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.75, 0.95, 0.09)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m

func _solid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.render_priority = 2
	return m

func _build_ghost(target, info: Dictionary) -> void:
	var g = TankScript.new()
	g.setup(target.tank_id, target.team)
	ghost.add_child(g)
	g.set_physics_process(false)
	g.hatch_open = target.hatch_open
	g.turret.rotation.y = info["turret_yaw"]
	g.gun_pivot.rotation.x = info["gun_pitch"]
	var xm := _xray_mat()
	_apply_xray(g, xm)
	# The plate that was struck, solid.
	var pc := Color(1.0, 0.45, 0.15, 0.85) if info["result"] == Ballistics.Result.PENETRATION else Color(0.75, 0.85, 1.0, 0.6)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = pc
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.render_priority = 1
	var best = null
	var best_d := INF
	for p in g.plates:  # the plate of that zone nearest the impact (left or right side)
		if p.get_meta("zone") == info["zone"]:
			var dd: float = g.to_local(p.global_position).distance_to(info["hit_local"])
			if dd < best_d:
				best_d = dd
				best = p
	if best:
		var mi: MeshInstance3D = best.get_child(1)
		mi.visible = true
		mi.material_override = pm
	if info.has("modules"):
		_modules_from_snapshot(info)
	else:
		_modules(g, target, info)

## Draws the real internal parts exactly as the damage model had them at the hit.
func _modules_from_snapshot(info: Dictionary) -> void:
	var cols := {"crew": Color(0.35, 0.9, 0.45), "ammo": Color(1.0, 0.85, 0.2), "fuel": Color(0.85, 0.5, 0.25),
		"engine": Color(0.6, 0.6, 0.65), "transmission": Color(0.5, 0.55, 0.7), "breech": Color(0.7, 0.7, 0.75)}
	for m in info["modules"]:
		var c: Color = cols.get(m["kind"], Color.WHITE)
		if m["state"] == "destroyed":
			c = Color(1.0, 0.12, 0.08) if m["hit"] else Color(0.3, 0.3, 0.3)
		elif m["state"] == "damaged" and m["hit"]:
			c = Color(1.0, 0.55, 0.1)
		var xf: Transform3D = m["xf"]
		if m["kind"] == "crew":
			var sz: Vector3 = m["size"]
			K.box(ghost, Vector3(sz.x * 0.85, sz.y * 0.75, sz.z * 0.8), xf.origin + Vector3(0, -sz.y * 0.1, 0), _solid(c), xf.basis.get_euler() * 180.0 / PI)
			K.sphere(ghost, 0.11, 0.22, xf.origin + Vector3(0, sz.y * 0.4, 0), _solid(c))
		else:
			K.box(ghost, m["size"], xf.origin, _solid(c), xf.basis.get_euler() * 180.0 / PI)

func _apply_xray(n: Node, xm: Material) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.material_override = xm
		_apply_xray(c, xm)

## Crew seats and the parts that matter, placed from each tank's own station data.
func _modules(g, target, info: Dictionary) -> void:
	var md: Dictionary = target.model
	var before: Dictionary = info.get("crew_before", {})
	var hurt: Array = info.get("hurt_roles", [])
	var ok_c := Color(0.35, 0.9, 0.45)
	var hit_c := Color(1.0, 0.15, 0.1)
	var gone_c := Color(0.35, 0.35, 0.35)
	for r in ["commander", "gunner", "loader", "driver", "radio"]:
		var eye: Vector3 = g.to_local(g.station_eye(r))
		var col := ok_c
		if r in hurt:
			col = hit_c
		elif not before.get(r, true):
			col = gone_c
		# Seated crewman: head at the eye point, body below.
		var body_pos := eye + Vector3(0, -0.55, 0.12)
		if r == "commander":
			body_pos = eye + Vector3(0, -0.75 if g.hatch_open else -0.4, 0.1)
		K.box(ghost, Vector3(0.36, 0.7, 0.32), body_pos, _solid(col))
		K.sphere(ghost, 0.11, 0.22, body_pos + Vector3(0, 0.47, 0), _solid(col))
	var dmg := String(info.get("damage", ""))
	var floor_y := float(md["clearance"]) + 0.22
	var hl := float(md["hull_length"])
	var hw := float(md["hull_width"])
	var tz := float(md.get("turret_z", 0.0))
	# Ammunition: floor racks under the turret and racks in the sponsons.
	var ammo_c := Color(1.0, 0.85, 0.2) if dmg.find("ammo") < 0 else hit_c
	K.box(ghost, Vector3(0.9, 0.35, 0.9), Vector3(0, floor_y, tz + 0.2), _solid(ammo_c))
	for s in [-1.0, 1.0]:
		K.box(ghost, Vector3(0.3, 0.35, 1.0), Vector3(s * hw * 0.36, floor_y + 0.55, tz + 0.1), _solid(ammo_c))
	# Engine at the rear, fuel tanks either side of it, gun breech behind the trunnions.
	var eng_c := Color(0.6, 0.6, 0.65) if dmg.find("engine") < 0 else hit_c
	K.box(ghost, Vector3(1.0, 0.8, 1.3), Vector3(0, floor_y + 0.45, hl * 0.5 - 1.1), _solid(eng_c))
	for s in [-1.0, 1.0]:
		K.box(ghost, Vector3(0.3, 0.6, 1.1), Vector3(s * hw * 0.3, floor_y + 0.4, hl * 0.5 - 1.2), _solid(Color(0.85, 0.5, 0.25)))
	var breech: Vector3 = g.gun_pivot.global_transform * Vector3(0, 0, 0.55)
	K.box(ghost, Vector3(0.28, 0.28, 0.7), g.to_local(breech), _solid(Color(0.55, 0.55, 0.6)))

# ---------------------------------------------------------------- shell path

func _seg(a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var len := a.distance_to(b)
	if len < 0.01:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = len
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = _solid(c)
	ghost.add_child(mi)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)

func _draw_shell(info: Dictionary) -> void:
	var p: Vector3 = info["hit_local"]
	var d: Vector3 = info["dir_local"]
	_seg(p - d * 4.0, p, 0.035, Color(1.0, 0.9, 0.4))
	K.sphere(ghost, 0.09, 0.18, p, _solid(Color(1, 1, 1)))
	if info.has("rays_local"):
		var rc := {"shell": Color(1.0, 0.3, 0.1), "spall": Color(1.0, 0.65, 0.25), "fragment": Color(1.0, 0.95, 0.5)}
		var rw := {"shell": 0.04, "spall": 0.016, "fragment": 0.012}
		for ray in info["rays_local"]:
			_seg(ray[0], ray[1], rw[ray[2]], rc[ray[2]])
		if info.get("burst_local") != null:
			K.sphere(ghost, 0.16, 0.32, info["burst_local"], _solid(Color(1.0, 0.9, 0.3)))
		return
	match int(info["result"]):
		Ballistics.Result.PENETRATION:
			var end := p + d * 1.6
			_seg(p, end, 0.04, Color(1.0, 0.3, 0.1))
			# Spall cone: fragments of shell and armour spraying into the fighting compartment.
			var rng := RandomNumberGenerator.new()
			rng.seed = int(info["range_m"] * 13.0)
			var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
			for i in 14:
				var spread := deg_to_rad(rng.randf_range(4.0, 28.0))
				var v := d.rotated(side, spread).rotated(d, rng.randf() * TAU)
				_seg(p + d * 0.05, p + v * rng.randf_range(1.0, 2.0), 0.02, Color(1.0, 0.6, 0.2))
		Ballistics.Result.RICOCHET:
			var b: Vector3 = info.get("bounce_local", d.bounce(info["normal_local"]))
			_seg(p, p + b * 3.0, 0.03, Color(0.9, 0.9, 1.0))
		_:
			for i in 6:  # shell shatters on the plate
				var a := TAU * i / 6.0
				var n: Vector3 = info["normal_local"]
				var tdir := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized().rotated(n, a)
				_seg(p, p + (tdir * 0.5 + n * 0.25), 0.012, Color(0.85, 0.9, 1.0))
