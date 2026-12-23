## Tank viewer: spin and zoom each tank, switch on an armor view and read about it.
## Controls: right stick orbit, left stick up/down or L2/R2 zoom, D-pad left/right tank,
## D-pad up/down info page, A armor view, Y inside view (cutaway with crew), X turn turret, B back to menu.
extends Node3D

const TankScript := preload("res://scripts/tank.gd")
const INFO_PATH := "res://data/tank_info.json"
const PAGES := ["Overview", "History & production", "Crew", "Armor", "Gun & ammunition", "Mobility", "Combat record", "Matchups"]

var camera: Camera3D
var panel: RichTextLabel
var title: Label
var hint: Label
var legend: Label
var tank_ids: Array = []
var info: Dictionary = {}
var index := 0
var page := 0
var yaw := 0.7
var pitch := 0.35
var dist := 14.0
var armor_view := false
var cutaway := false
var turret_spin := false
var tank: Node3D
var stand: MeshInstance3D

func setup(cam: Camera3D, ui_parent: Control) -> void:
	camera = cam
	tank_ids = TankDB.tank_ids()
	var f := FileAccess.open(INFO_PATH, FileAccess.READ)
	info = JSON.parse_string(f.get_as_text())
	_build_ui(ui_parent)
	stand = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.0
	cm.bottom_radius = 6.2
	cm.height = 0.2
	stand.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.25, 0.27)
	stand.material_override = m
	stand.position = Vector3(0, -0.1, 0)
	add_child(stand)
	_show_tank()

func _build_ui(parent: Control) -> void:
	panel = RichTextLabel.new()
	panel.bbcode_enabled = true
	panel.scroll_active = true
	panel.anchor_left = 0.52
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 0
	panel.offset_right = -16
	panel.offset_top = 70
	panel.offset_bottom = -56
	panel.add_theme_font_size_override("normal_font_size", 17)
	panel.add_theme_font_size_override("bold_font_size", 19)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.05, 0.78)
	bg.content_margin_left = 14
	bg.content_margin_right = 14
	bg.content_margin_top = 10
	bg.content_margin_bottom = 10
	bg.corner_radius_top_left = 8
	bg.corner_radius_bottom_left = 8
	panel.add_theme_stylebox_override("normal", bg)
	parent.add_child(panel)
	title = Label.new()
	title.position = Vector2(20, 14)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 8)
	parent.add_child(title)
	hint = Label.new()
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -44
	hint.offset_left = 20
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 6)
	hint.text = "Right stick: rotate   Left stick / L2 R2: zoom   D-pad ◀▶ tank   ▲▼ page   A: armor view   Y: inside view   X: turn turret   L1/R1: scroll   B: back"
	parent.add_child(hint)
	legend = Label.new()
	legend.position = Vector2(20, 60)
	legend.add_theme_font_size_override("font_size", 16)
	legend.add_theme_color_override("font_outline_color", Color.BLACK)
	legend.add_theme_constant_override("outline_size", 6)
	parent.add_child(legend)

func close() -> void:
	if get_parent() and get_parent().get("sun"):
		get_parent().sun.light_cull_mask = 0xFFFFF & ~TankScript.INTERIOR_LAYER
	for n in [panel, title, hint, legend]:
		n.queue_free()
	queue_free()

func _show_tank() -> void:
	if tank:
		tank.queue_free()
	tank = TankScript.new()
	tank.setup(tank_ids[index], 0)
	add_child(tank)
	tank.set_physics_process(false)
	tank.position = Vector3.ZERO
	tank.build_interior()
	tank.build_crew(true)
	_apply_armor_view()
	title.text = TankDB.tank(tank_ids[index])["name"]
	_render_page()

# ---------------------------------------------------------------- input

func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed("pick_left") or event.is_action_pressed("pick_right"):
		index = posmod(index + (1 if event.is_action_pressed("pick_right") else -1), tank_ids.size())
		_show_tank()
	elif event.is_action_pressed("pick_up") or event.is_action_pressed("pick_down"):
		page = posmod(page + (1 if event.is_action_pressed("pick_down") else -1), PAGES.size())
		_render_page()
	elif event.is_action_pressed("btn_a"):
		armor_view = not armor_view
		cutaway = false
		_apply_armor_view()
	elif event.is_action_pressed("switch_ammo"):
		cutaway = not cutaway
		armor_view = false
		if cutaway:
			pitch = maxf(pitch, 0.75)
			dist = minf(dist, 11.0)
		_apply_armor_view()
	elif event.is_action_pressed("btn_x"):
		turret_spin = not turret_spin
	elif event.is_action_pressed("btn_b") or event.is_action_pressed("menu"):
		return true  # back to menu
	return false

func _process(delta: float) -> void:
	var look := Vector2(Input.get_axis("turret_left", "turret_right"), Input.get_axis("gun_down", "gun_up"))
	yaw -= look.x * 1.8 * delta
	pitch = clampf(pitch + look.y * 1.2 * delta, -0.1, 1.3)
	var zoom := Input.get_axis("drive_fwd", "drive_back")
	zoom += Input.get_action_strength("view_zoom_out") - Input.get_action_strength("view_zoom_in")
	dist = clampf(dist + zoom * 10.0 * delta, 6.0, 30.0)
	if look == Vector2.ZERO and zoom == 0.0:
		yaw += 0.15 * delta  # slow turntable
	if Input.is_action_pressed("scroll_down"):
		panel.get_v_scroll_bar().value += 400.0 * delta
	if Input.is_action_pressed("scroll_up"):
		panel.get_v_scroll_bar().value -= 400.0 * delta
	if turret_spin and tank:
		tank.turret.rotate_y(deg_to_rad(float(tank.data["turret_traverse_deg_s"])) * delta)
	var target := Vector3(0, 1.4, 0)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	# Shift the view so the tank sits in the left half (info panel is on the right).
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	camera.fov = 50.0
	camera.global_position = target + off + right * dist * 0.28
	camera.look_at(target + right * dist * 0.28)

# ---------------------------------------------------------------- armor view

func _eff(zone: String) -> float:
	var a: Dictionary = tank.data["armor"][zone]
	var ang := minf(float(a["angle_deg"]), 80.0)
	return float(a["thickness_mm"]) / cos(deg_to_rad(ang))

static func armor_color(eff_mm: float) -> Color:
	# Red = thin, yellow = medium, green = thick, blue = very thick.
	var t := clampf(eff_mm / 160.0, 0.0, 1.0)
	if t < 0.5:
		return Color(0.85, 0.15, 0.1).lerp(Color(0.95, 0.85, 0.15), t * 2.0)
	if t < 0.85:
		return Color(0.95, 0.85, 0.15).lerp(Color(0.2, 0.75, 0.25), (t - 0.5) / 0.35)
	return Color(0.2, 0.75, 0.25).lerp(Color(0.2, 0.45, 0.95), (t - 0.85) / 0.15)

func _apply_armor_view() -> void:
	tank.set_armor_view(armor_view)
	tank.set_interior_visible(cutaway)
	if cutaway:
		tank.set_cutaway(true)
	# The sun normally leaves the interior to its dome lights; with the roof off let it in.
	if get_parent() and get_parent().get("sun"):
		get_parent().sun.light_cull_mask = 0xFFFFF if cutaway else 0xFFFFF & ~TankScript.INTERIOR_LAYER
	for p in tank.plates:
		var mesh: MeshInstance3D = p.get_child(1)
		if not p.has_meta("orig_mat"):
			p.set_meta("orig_mat", mesh.material_override)
		if armor_view:
			var zone: String = p.get_meta("zone")
			var m := StandardMaterial3D.new()
			m.albedo_color = armor_color(_eff(zone)) if not zone.ends_with("roof") else armor_color(float(tank.data["armor"][zone]["thickness_mm"]))
			mesh.material_override = m
		else:
			mesh.material_override = p.get_meta("orig_mat")
	legend.text = "ARMOR VIEW (line-of-sight thickness, level shot)\nred < 40 mm   yellow 80 mm   green 135 mm   blue 160+ mm" if armor_view else ""
	if cutaway:
		legend.text = "INSIDE VIEW: roof and outer armour taken off\nWalls, gun breech and recoil guard, ammunition, seats, driver controls, radio and crew"

# ---------------------------------------------------------------- info pages

func _table(rows: Array) -> String:
	var s := "[table=2]"
	for r in rows:
		s += "[cell][color=#c8d6a0]%s[/color]   [/cell][cell]%s[/cell]" % [r[0], r[1]]
	return s + "[/table]\n"

func _bullets(items: Array) -> String:
	var s := ""
	for i in items:
		s += "• %s\n" % i
	return s

func _render_page() -> void:
	var id: String = tank_ids[index]
	var d: Dictionary = TankDB.tank(id)
	var inf: Dictionary = info.get(id, {})
	var s := "[b]%s[/b]   [color=#888](%d/%d  ▲▼ to change page)[/color]\n\n" % [PAGES[page].to_upper(), page + 1, PAGES.size()]
	match PAGES[page]:
		"Overview":
			s += "%s\n\n" % inf.get("overview", "")
			s += _table([["Nation", d["nation"]], ["Year", str(d["year"])], ["Weight", "%.1f t" % d["mass_t"]],
				["Crew", str(d["crew"])], ["Main gun", d["gun"]["name"]], ["Engine", "%d hp" % d["engine_hp"]],
				["Top speed", "%d km/h" % d["top_speed_kmh"]],
				["Upper front armor", "%d mm (%d mm effective)" % [d["armor"]["hull_front_upper"]["thickness_mm"], _eff("hull_front_upper")]]])
			s += "\n[b]Strengths[/b]\n" + _bullets(inf.get("strengths", []))
			s += "\n[b]Weaknesses[/b]\n" + _bullets(inf.get("weaknesses", []))
		"History & production":
			s += _bullets(inf.get("history", [])) + "\n" + _table(inf.get("production", []))
		"Crew":
			s += _table(inf.get("crew", []))
			s += "\nIn battle you can play any of the main crew roles. If your crewman is wounded, a crewmate takes the seat."
		"Armor":
			var rows := [["[b]Plate[/b]", "[b]Thickness · angle → effective[/b]"]]
			for zone in d["armor"]:
				var a: Dictionary = d["armor"][zone]
				var eff := "%d mm" % _eff(zone) if not zone.ends_with("roof") else "-"
				rows.append([zone.replace("_", " ").capitalize(), "%s mm · %d° → %s" % [str(a["thickness_mm"]), a["angle_deg"], eff]])
			s += _table(rows)
			s += "\nAngles are measured from vertical. Effective thickness is the distance a level shot travels through the plate (thickness ÷ cos angle). Real shells also turn or bounce on sloped plates, which the battle simulates. Press A to colour the model by armor."
		"Gun & ammunition":
			var g: Dictionary = d["gun"]
			s += _table([["Gun", g["name"]], ["Caliber", "%d mm" % g["caliber_mm"]], ["Reload (in game)", "%.1f s" % g["reload_s"]],
				["Elevation", "%d° to +%d°" % [g["elevation_deg"][0], g["elevation_deg"][1]]],
				["Turret traverse", "%d°/s (360° in %d s)" % [d["turret_traverse_deg_s"], int(360.0 / float(d["turret_traverse_deg_s"]))]]])
			s += _table(inf.get("armament", []))
			for aid in g["ammo"]:
				var am := TankDB.ammo(aid)
				var pen: Dictionary = am["penetration_0deg"]
				s += "\n[b]%s[/b] (%s)\n" % [am["name"], TankDB.AMMO_USE[am["type"]]]
				s += _table([["Shell mass", "%.2f kg" % am["mass_kg"]], ["Muzzle velocity", "%d m/s" % am["muzzle_velocity_ms"]],
					["Explosive filler", "yes" if am["has_explosive"] else "no"],
					["Smoke cloud", "%d m across" % int(2 * float(am["smoke_radius_m"]))] if am["type"] == "SMOKE" else ["Penetration at 0°", "100 m: %s · 500 m: %s · 1000 m: %s · 2000 m: %s mm" % [pen["100"], pen["500"], pen["1000"], pen["2000"]]]])
		"Mobility":
			s += _table([["Weight", "%.1f t" % d["mass_t"]], ["Top speed", "%d km/h" % d["top_speed_kmh"]],
				["Hull turn rate (in game)", "%d°/s" % d["hull_traverse_deg_s"]]])
			s += _table(inf.get("engine", []))
		"Combat record":
			s += _bullets(inf.get("combat", []))
		"Matchups":
			s += "How far away this tank's best ammunition can get through each enemy plate, for a level shot from straight ahead (0 = never, 3000 = any range):\n\n"
			for other in tank_ids:
				var od: Dictionary = TankDB.tank(other)
				var rows2 := []
				for zone in ["hull_front_upper", "turret_front", "hull_side_upper", "hull_rear"]:
					var a2: Dictionary = od["armor"][zone]
					var best := 0
					for aid in d["gun"]["ammo"]:
						best = maxi(best, int(Ballistics.max_penetration_range(TankDB.ammo(aid), float(a2["thickness_mm"]), float(a2["angle_deg"]))))
					rows2.append([zone.replace("_", " ").capitalize(), "%d m" % best])
				s += "[b]vs %s[/b]\n%s\n" % [od["name"], _table(rows2)]
	panel.text = s
	panel.scroll_to_line(0)
