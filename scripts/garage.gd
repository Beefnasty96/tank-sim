## The garage: build your own tank from parts. The tank stands in the middle on a turntable,
## the parts are on the left and what they do to the tank is on the right.
## D-pad up/down: row, left/right: change it, A: open the full list, L1/R1: tab,
## X: start over from a known tank or let the engineers draw one, Y: outside / armor / inside,
## right stick: turn, L2/R2: zoom, Start: name, copy, delete, B: save and leave.
extends Node3D

const TankScript := preload("res://scripts/tank.gd")
const TABS := ["Armor", "Angles", "Hull", "Turret", "Gun", "Engine", "Drive", "Crew", "Outside"]
const VIEWS := ["outside", "armor", "inside"]
const LIST_ROWS := 13
const GOOD := "#8fe08a"
const BAD := "#ff8a75"
const DIM := "#8b9084"
const HEAD := "#c8d6a0"

var camera: Camera3D
var designs: Array = []
var current := -1       # which saved design is on the stand, -1 = none yet
var design := {}
var before := {}        # the design as it was when it was put on the stand
var tab := 0
var row := 0
var view := 0
var rng := RandomNumberGenerator.new()

# An open list: {"title", "items": [{"text", "info", "why", "value"}], "at", "pick": Callable, "try": Callable}
var menu := {}
var typing := false

var tank: Node3D
var _shown := ""        # design currently standing there, as text
var _want := {}         # design that should be standing there
var _want_time := 0.0
var _hold := {}         # held D-pad direction -> time until it repeats
var yaw := 0.7
var pitch := 0.3
var dist := 15.0
var notice := ""
var notice_time := 0.0

var ui_root: Control
var title: Label
var left: RichTextLabel
var right: RichTextLabel
var hint: Label
var note_label: Label
var name_edit: LineEdit
var stand: MeshInstance3D

func setup(cam: Camera3D, ui_parent: Node) -> void:
	camera = cam
	rng.randomize()
	designs = DesignStore.load_all()
	_build_ui(ui_parent)
	stand = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.5
	cm.bottom_radius = 6.7
	cm.height = 0.2
	stand.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.25, 0.27)
	stand.material_override = m
	stand.position = Vector3(0, -0.1, 0)
	add_child(stand)
	if designs.is_empty():
		_open_new()
	else:
		_open_saved()

func _build_ui(parent: Node) -> void:
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(ui_root)
	title = _label(26, Vector2(20, 8))
	left = _panel(0.0, 0.0, 16, 446)
	right = _panel(1.0, 1.0, -356, -16)
	hint = _label(15, Vector2(20, 0))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_left = 20
	hint.offset_top = -30
	note_label = _label(19, Vector2.ZERO)
	note_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	note_label.offset_left = 460
	note_label.offset_right = -370
	note_label.offset_top = -120
	note_label.offset_bottom = -40
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_edit = LineEdit.new()
	name_edit.max_length = 28
	name_edit.add_theme_font_size_override("font_size", 26)
	name_edit.anchor_left = 0.5
	name_edit.anchor_right = 0.5
	name_edit.offset_left = -200
	name_edit.offset_right = 200
	name_edit.offset_top = 90
	name_edit.offset_bottom = 140
	name_edit.visible = false
	name_edit.text_submitted.connect(_name_typed)
	ui_root.add_child(name_edit)

func _label(size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(l)
	return l

func _panel(a0: float, a1: float, x0: float, x1: float) -> RichTextLabel:
	var p := RichTextLabel.new()
	p.bbcode_enabled = true
	p.scroll_active = false
	p.anchor_left = a0
	p.anchor_right = a1
	p.anchor_bottom = 1.0
	p.offset_left = x0
	p.offset_right = x1
	p.offset_top = 50
	p.offset_bottom = -38
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_constant_override("table_v_separation", 0)
	p.add_theme_font_size_override("normal_font_size", 17)
	p.add_theme_font_size_override("bold_font_size", 17)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.05, 0.8)
	bg.set_content_margin_all(12)
	bg.set_corner_radius_all(8)
	p.add_theme_stylebox_override("normal", bg)
	ui_root.add_child(p)
	return p

## Saves and takes the screen down.
func close() -> void:
	_keep()
	_sun_inside(false)
	ui_root.queue_free()
	queue_free()

## The design on the stand, for the main menu to select (-1 = none).
func chosen() -> int:
	return current

func _keep() -> void:
	if current < 0:
		return
	designs[current] = design.duplicate()
	if not DesignStore.save_all(designs):
		_say("Could not save to this device!")

func _say(text: String) -> void:
	notice = text
	notice_time = 4.0

# ---------------------------------------------------------------- input

## Returns true when the player leaves the garage.
func handle_input(event: InputEvent) -> bool:
	if typing:
		if event.is_action_pressed("btn_b") and event is InputEventJoypadButton or event.is_action_pressed("menu") and event is InputEventJoypadButton:
			_stop_typing()
		elif event.is_action_pressed("pick_ok") and event is InputEventJoypadButton:
			_name_typed(name_edit.text)
		return false
	if event.is_echo():
		return false
	for dir in ["pick_up", "pick_down", "pick_left", "pick_right"]:
		if event.is_action_pressed(dir):
			_hold = {dir: 0.4}
			_move(dir)
			return false
	if not menu.is_empty():
		return _menu_buttons(event)
	if event.is_action_pressed("scroll_up"):
		_set_tab(tab - 1)
	elif event.is_action_pressed("scroll_down"):
		_set_tab(tab + 1)
	elif event.is_action_pressed("pick_ok"):
		_open_parts()
	elif event.is_action_pressed("btn_x"):
		_open_new()
	elif event.is_action_pressed("switch_ammo"):
		view = (view + 1) % VIEWS.size()
		_apply_view()
	elif event.is_action_pressed("menu"):
		_open_actions()
	elif event.is_action_pressed("btn_b"):
		return true
	return false

func _menu_buttons(event: InputEvent) -> bool:
	if event.is_action_pressed("scroll_up"):
		_menu_move(-8, false)
	elif event.is_action_pressed("scroll_down"):
		_menu_move(8, false)
	elif event.is_action_pressed("pick_ok"):
		var it: Dictionary = menu["items"][menu["at"]]
		if it.get("why", "") != "":
			_say("Does not fit: " + it["why"])
		else:
			var pick: Callable = menu["pick"]
			menu = {}
			pick.call(it["value"])
			_refresh()
	elif event.is_action_pressed("btn_b") or event.is_action_pressed("menu"):
		menu = {}
		if current < 0:
			return true  # nothing on the stand: back to the main menu
		_refresh()
	return false

func _move(dir: String) -> void:
	if not menu.is_empty():
		match dir:
			"pick_up": _menu_move(-1, true)
			"pick_down": _menu_move(1, true)
		return
	var rows := _tab_slots()
	match dir:
		"pick_up":
			row = posmod(row - 1, rows.size())
			_refresh()
		"pick_down":
			row = posmod(row + 1, rows.size())
			_refresh()
		"pick_left":
			_nudge(-1)
		"pick_right":
			_nudge(1)

func _menu_move(d: int, wrap: bool) -> void:
	var n: int = menu["items"].size()
	menu["at"] = posmod(menu["at"] + d, n) if wrap else clampi(menu["at"] + d, 0, n - 1)
	_refresh()

func _set_tab(t: int) -> void:
	tab = posmod(t, TABS.size())
	row = 0
	_refresh()

func _tab_slots() -> Array:
	return TankBuilder.slots().filter(func(s): return s["tab"] == TABS[tab])

## Left/right on a row: 5 mm of armor, or the next part that fits.
func _nudge(d: int) -> void:
	var s: Dictionary = _tab_slots()[row]
	var id: String = s["id"]
	if s["kind"] == "mm":
		var r := TankBuilder.armor_range(design, id)
		var mm := float(design[id])
		mm = (floorf(mm / 5.0 + 0.001) + 1.0) * 5.0 if d > 0 else (ceilf(mm / 5.0 - 0.001) - 1.0) * 5.0
		design[id] = clampf(mm, r[0], r[2])
	else:
		var ids := TankBuilder.ids(id)
		var i := ids.find(design[id])
		for k in ids.size():
			i = posmod(i + d, ids.size())
			if TankBuilder.why_not(design, id, ids[i]) == "":
				break
		_put(id, ids[i])
	_refresh()

func _put(slot: String, id: String) -> void:
	design[slot] = id
	var swapped := TankBuilder.repair(design, slot)
	if not swapped.is_empty():
		_say("Also changed to fit.  " + ".  ".join(swapped))

# ---------------------------------------------------------------- lists

func _open_list(name: String, items: Array, at: int, pick: Callable, try_on := Callable()) -> void:
	menu = {"title": name, "items": items, "at": clampi(at, 0, maxi(items.size() - 1, 0)), "pick": pick, "try": try_on}
	_refresh()

func _open_parts() -> void:
	var s: Dictionary = _tab_slots()[row]
	var slot: String = s["id"]
	if s["kind"] == "mm":
		_say("Left and right change the plate 5 mm at a time.")
		_refresh()
		return
	var fits: Array = []
	var rest: Array = []
	for id in TankBuilder.ids(slot):
		var p := TankBuilder.part(slot, id)
		var why := TankBuilder.why_not(design, slot, id)
		var it := {"text": p["name"], "info": TankBuilder.describe(slot, id, design), "note": p["note"], "why": why, "value": id,
			"from": "" if int(p["year"]) == 0 else "%s %d" % [p["nation"], p["year"]]}
		(fits if why == "" else rest).append(it)
	var at := 0
	for i in fits.size():
		if fits[i]["value"] == design[slot]:
			at = i
	var try_on := func(id: String) -> Dictionary:
		var d := design.duplicate()
		d[slot] = id
		TankBuilder.repair(d, slot)
		return d
	_open_list("%s: %d parts, %d fit" % [s["name"], fits.size() + rest.size(), fits.size()], fits + rest, at,
		func(id: String) -> void: _put(slot, id), try_on)

func _open_saved() -> void:
	var items: Array = []
	for i in designs.size():
		var t := TankBuilder.assemble(designs[i])
		items.append({"text": designs[i]["name"], "info": _one_line(t), "value": i})
	items.append({"text": "+ Build a new tank", "info": "Start from a known tank or let the engineers draw one", "value": -1})
	_open_list("YOUR GARAGE", items, maxi(current, 0), func(i: int) -> void:
		if i < 0:
			_open_new()
		else:
			_keep()
			_stand(i),
		func(i: int) -> Dictionary: return designs[i] if i >= 0 else {})

func _stand(i: int) -> void:
	current = i
	design = designs[i].duplicate()
	before = design.duplicate()
	tab = 0
	row = 0

func _one_line(t: Dictionary) -> String:
	var st: Dictionary = t["stats"]
	return "%s, %.1f t, %d km/h, %d mm gun, %d points%s" % [st["class"], t["mass_t"], t["top_speed_kmh"], t["gun"]["caliber_mm"], st["points"],
		"" if st["problems"].is_empty() else "  TOO HEAVY"]

func _open_new() -> void:
	if designs.size() >= DesignStore.LIMIT:
		_say("The garage is full (%d tanks). Delete one first." % DesignStore.LIMIT)
		if menu.is_empty() and current < 0:
			_open_saved()
		return
	var points := 300.0
	if current >= 0:
		points = TankBuilder.assemble(design)["stats"]["points"]
	var items: Array = []
	for k in EnemyDesigner.DOCTRINES:
		if k != "counter":
			var info: Dictionary = EnemyDesigner.DOCTRINES[k]
			items.append({"text": "Engineers: " + info["name"], "info": "A fresh design worth about %d points" % points, "value": "auto:" + k})
	items.append({"text": "Engineers: surprise me", "info": "Any kind of tank, any size", "value": "auto:"})
	for p in TankBuilder.presets():
		items.append({"text": p["name"], "info": _one_line(TankBuilder.assemble(p["design"])), "value": p["id"]})
	_open_list("NEW TANK: pick a starting point", items, 8, func(v: String) -> void: _start_new(v, points),
		func(v: String) -> Dictionary: return TankBuilder.preset(v))

func _start_new(from: String, points: float) -> void:
	var d: Dictionary
	if from.begins_with("auto:"):
		var kind := from.substr(5)
		d = EnemyDesigner.design(rng, points if kind != "" else rng.randf_range(130.0, 520.0), kind)
	else:
		d = TankBuilder.preset(from)
	_keep()
	d["name"] = DesignStore.free_name(d["name"], designs)
	designs.append(d)
	_stand(designs.size() - 1)
	_say("%s is on the stand. Change anything you like." % d["name"])

func _open_actions() -> void:
	_open_list(design["name"], [
		{"text": "Save and go to battle menu", "info": "", "value": "leave"},
		{"text": "Rename", "info": "Pick a suggestion or type your own", "value": "name"},
		{"text": "Make a copy", "info": "Try something without losing this one", "value": "copy"},
		{"text": "Undo all changes", "info": "Back to how it was when you put it on the stand", "value": "undo"},
		{"text": "Open another of your tanks", "info": "%d in the garage" % designs.size(), "value": "open"},
		{"text": "Build a new tank", "info": "", "value": "new"},
		{"text": "Delete this tank", "info": "Asks first", "value": "delete"},
	], 0, _do_action)

signal leave

func _do_action(what: String) -> void:
	match what:
		"leave":
			leave.emit()
		"name":
			_open_names()
		"copy":
			if designs.size() >= DesignStore.LIMIT:
				_say("The garage is full.")
				return
			_keep()
			var d := design.duplicate()
			d["name"] = DesignStore.free_name(design["name"], designs)
			designs.append(d)
			_stand(designs.size() - 1)
			_say("This is the copy: %s" % d["name"])
		"undo":
			design = before.duplicate()
			_say("Changes undone.")
		"open":
			_keep()
			_open_saved()
		"new":
			_open_new()
		"delete":
			_open_list("Delete %s for good?" % design["name"], [
				{"text": "No, keep it", "info": "", "value": false}, {"text": "Yes, scrap it", "info": "", "value": true}], 0,
				func(yes: bool) -> void:
					if not yes:
						return
					designs.remove_at(current)
					DesignStore.save_all(designs)
					current = -1
					design = {}
					if designs.is_empty():
						_open_new()
					else:
						_open_saved())

func _open_names() -> void:
	var items := [{"text": "Type a name...", "info": "Opens the keyboard", "value": ""}]
	for i in 11:
		var n := EnemyDesigner.invent_name(rng, design)
		items.append({"text": n, "info": "", "value": n})
	_open_list("RENAME %s" % design["name"], items, 1, func(n: String) -> void:
		if n == "":
			typing = true
			name_edit.text = design["name"]
			name_edit.visible = true
			name_edit.grab_focus()
			name_edit.select_all()
		else:
			_rename(n))

func _name_typed(text: String) -> void:
	_stop_typing()
	if text.strip_edges() != "":
		_rename(text.strip_edges())

func _stop_typing() -> void:
	typing = false
	name_edit.release_focus()
	name_edit.visible = false
	_refresh()

func _rename(n: String) -> void:
	design["name"] = DesignStore.free_name(n.replace("[", "(").replace("]", ")"), designs, current)
	_refresh()

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if not _hold.is_empty() and not typing:
		var dir: String = _hold.keys()[0]
		if not Input.is_action_pressed(dir):
			_hold = {}
		else:
			_hold[dir] -= delta
			if _hold[dir] <= 0.0:
				_hold[dir] = 0.08
				_move(dir)
	var look := Vector2.ZERO
	var zoom := 0.0
	if not typing:
		look = Vector2(Input.get_axis("turret_left", "turret_right"), Input.get_axis("gun_down", "gun_up"))
		zoom = Input.get_axis("drive_fwd", "drive_back") + Input.get_action_strength("view_zoom_out") - Input.get_action_strength("view_zoom_in")
	yaw -= look.x * 1.8 * delta
	pitch = clampf(pitch + look.y * 1.2 * delta, -0.05, 1.35)
	dist = clampf(dist + zoom * 10.0 * delta, 5.0, 30.0)
	if look == Vector2.ZERO:
		yaw += 0.12 * delta
	var target := Vector3(0, 1.2, 0)
	camera.fov = 45.0
	# The left panel is wider than the right one: centre the tank in what is left.
	var side := Vector3(cos(yaw), 0, -sin(yaw)) * dist * -0.025
	camera.global_position = target + side + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	camera.look_at(target + side)
	notice_time -= delta
	note_label.text = notice if notice_time > 0.0 else ""
	# Building the model takes a moment: wait until the player stops flicking through parts.
	if not _want.is_empty():
		_want_time -= delta
		if _want_time <= 0.0:
			_show_tank(_want)
			_want = {}

func _show_tank(d: Dictionary) -> void:
	var key := JSON.stringify(d, "", true)
	if key == _shown:
		return
	_shown = key
	var turned := 0.0
	if tank:
		turned = tank.turret.rotation.y
		tank.queue_free()
	tank = TankScript.new()
	tank.setup(TankBuilder.register(d), 0)
	add_child(tank)
	tank.turret.rotation.y = turned
	tank.set_physics_process(false)
	_apply_view()

func _apply_view() -> void:
	if tank == null:
		return
	var inside: bool = VIEWS[view] == "inside"
	if inside:
		tank.build_interior()
		if tank.crew_figs.is_empty():
			tank.build_crew(true)
		pitch = maxf(pitch, 0.75)
	tank.set_interior_visible(inside)
	if inside:
		tank.set_cutaway(true)
	else:
		tank.set_armor_view(VIEWS[view] == "armor")
	_sun_inside(inside)
	for p in tank.plates:
		var mesh: MeshInstance3D = p.get_child(1)
		if VIEWS[view] == "armor":
			var zone: String = p.get_meta("zone")
			var a: Dictionary = tank.data["armor"][zone]
			var m := StandardMaterial3D.new()
			m.albedo_color = preload("res://scripts/viewer.gd").armor_color(float(a["thickness_mm"]) if zone.ends_with("roof") else TankBuilder.los_mm(a))
			mesh.material_override = m
	_refresh()

func _sun_inside(on: bool) -> void:
	if get_parent() and get_parent().get("sun"):
		get_parent().sun.light_cull_mask = 0xFFFFF if on else 0xFFFFF & ~TankScript.INTERIOR_LAYER

# ---------------------------------------------------------------- text

func _refresh() -> void:
	var shown := design
	var trying := false
	if not menu.is_empty() and (menu["try"] as Callable).is_valid():
		var d: Dictionary = menu["try"].call(menu["items"][menu["at"]]["value"])
		if not d.is_empty():
			trying = d.hash() != design.hash()
			shown = d
	title.text = String(design.get("name", "GARAGE"))
	hint.text = "D-pad ▲▼ choose   L1/R1 jump   A pick   B back" if not menu.is_empty() else \
		"D-pad ▲▼ row  ◀▶ change   A part list   L1/R1 tab   X new tank   Y view: %s   Start: name, copy, delete   B save and leave" % VIEWS[view]
	left.text = _list_text() if not menu.is_empty() else (_slots_text() if not design.is_empty() else "")
	right.text = _stats_text(shown, design if trying and not design.is_empty() else {})
	if not shown.is_empty():
		_want = shown.duplicate()
		_want_time = 0.0 if _shown == "" else 0.22

func _slots_text() -> String:
	var s := ""
	for i in TABS.size():
		s += ("[b][color=#ffffff][bgcolor=#4d5c35] %s [/bgcolor][/color][/b]" if i == tab else "[color=" + DIM + "] %s [/color]") % TABS[i]
	s = "[font_size=13]%s[/font_size]\n[font_size=8]\n[/font_size]" % s
	var rows := _tab_slots()
	var tight := rows.size() > 8  # long tabs in smaller letters so every row fits
	for i in rows.size():
		var sl: Dictionary = rows[i]
		var on := i == row
		var val: String
		var more := ""
		if sl["kind"] == "mm":
			var r := TankBuilder.armor_range(design, sl["id"])
			val = "%d mm" % design[sl["id"]]
			more = "%d to %d mm" % [r[0], r[2]]
		else:
			val = TankBuilder.picked(design, sl["id"])["name"]
			more = TankBuilder.describe(sl["id"], design[sl["id"]], design)
		if tight:
			s += "[font_size=14][color=%s]%s[/color]\n" % [HEAD, sl["name"]]
			s += ("[b][color=#ffe08a]  ◀ %s ▶[/color][/b][/font_size]\n" if on else "      %s[/font_size]\n") % val
			if on and more != "":
				s += "[color=%s][font_size=13]%s[/font_size][/color]\n" % [DIM, more]
			continue
		s += "[color=%s]%s[/color]\n" % [HEAD, sl["name"]]
		s += ("[b][color=#ffe08a]◀ %s ▶[/color][/b]\n" if on else "    %s\n") % val
		if on and more != "":
			s += "[color=%s][font_size=14]%s[/font_size][/color]\n" % [DIM, more]
	return s

func _list_text() -> String:
	var items: Array = menu["items"]
	var at: int = menu["at"]
	var s := "[b][color=%s]%s[/color][/b]\n\n" % [HEAD, menu["title"]]
	var first := clampi(at - LIST_ROWS / 2, 0, maxi(items.size() - LIST_ROWS, 0))
	for i in range(first, mini(first + LIST_ROWS, items.size())):
		var it: Dictionary = items[i]
		var why: String = it.get("why", "")
		if i == at:
			s += "[b][color=%s]▶ %s[/color][/b]\n" % ["#ffe08a" if why == "" else "#c9b58a", it["text"]]
		else:
			s += "[color=%s]    %s[/color]\n" % ["#e4e6df" if why == "" else "#6f736a", it["text"]]
	s += "\n"
	var cur: Dictionary = items[at]
	if cur.get("from", "") != "":
		s += "[color=%s]%s[/color]\n" % [DIM, cur["from"]]
	if cur.get("info", "") != "":
		s += cur["info"] + "\n"
	if cur.get("note", "") != "":
		s += "[i][color=%s]%s[/color][/i]\n" % [DIM, cur["note"]]
	if cur.get("why", "") != "":
		s += "[color=%s]Does not fit: %s[/color]\n" % [BAD, cur["why"]]
	return s

## What the panel compares: [label, value, format, +1 if more is better, -1 if less is].
static func _figures(t: Dictionary) -> Array:
	var st: Dictionary = t["stats"]
	var a: Dictionary = t["armor"]
	var sg: Dictionary = t["signature"]
	return [
		["Weight", t["mass_t"], "%.1f t", -1], ["Suspension carries", st["capacity_t"], "%d t", 1],
		["Top speed", t["top_speed_kmh"], "%d km/h", 1], ["Power", st["hp_per_t"], "%.1f hp/t", 1],
		["Hull turn", t["hull_traverse_deg_s"], "%d°/s", 1], ["Turret turn", t["turret_traverse_deg_s"], "%d°/s", 1],
		["Gun at 500 m", st["pen_500"], "%d mm", 1], ["Best round", st["pen_best"], "%d mm", 1],
		["Loading", t["gun"]["reload_s"], "%.1f s", -1], ["Aiming error", 100.0 * float(t["sight"]["error"]), "%d%%", -1],
		["Shot spread", t["spread_mrad"], "%.2f mrad", -1], ["Spread on the move", t["move_spread_mrad"], "%.1f mrad", -1],
		["Hull front", TankBuilder.los_mm(a["hull_front_upper"]), "%d mm eff.", 1], ["Turret front", TankBuilder.los_mm(a["turret_front"]), "%d mm eff.", 1],
		["Weakest side", st["side_mm"], "%d mm eff.", 1],
		["Crew's view", 100.0 * float(t["vision"]["open"]), "%d%%", 1],
		["Seen standing still", 100.0 * float(sg["seen"]) * float(sg["still"]), "%d%%", -1],
		["Seen moving", 100.0 * float(sg["seen"]) * (1.0 + 0.5 * float(sg["noise"])) / 1.5, "%d%%", -1],
		["Fire risk", 100.0 * float(t["fire_factor"]), "%d%%", -1], ["Ammo explosion risk", 100.0 * float(t["detonation_factor"]), "%d%%", -1],
		["Splinters inside", 100.0 * float(t["spall_factor"]) * float(a["hull_front_upper"]["spall"]), "%d%%", -1],
		["Crew protection", 100.0 * float(t["crew_protection"]), "%d%%", 1], ["Field repairs", 100.0 * float(t["field_repair"]), "%d%%", 1],
	]

func _stats_text(d: Dictionary, was: Dictionary) -> String:
	if d.is_empty():
		return "[color=%s]Pick a tank to put on the stand.[/color]" % DIM
	var t := TankBuilder.assemble(d)
	var st: Dictionary = t["stats"]
	var old: Array = _figures(TankBuilder.assemble(was)) if not was.is_empty() else []
	var s := "[b]%s tank, %d points[/b]\n[font_size=14][table=2]" % [st["class"], st["points"]]
	var split: Dictionary = st["points_split"]
	for k in split:
		var n := clampi(int(round(float(split[k]) / 22.0)), 0, 10)
		s += "[cell][color=%s]%s[/color] [font_size=11]%s[color=#4a4f45]%s[/color][/font_size]   [/cell]" % [HEAD, k, "▮".repeat(n), "▮".repeat(10 - n)]
	s += "[/table]\n[font_size=6]\n[/font_size][table=2]"
	var now := _figures(t)
	for i in now.size():
		var f: Array = now[i]
		var v: String = f[2] % f[1]
		if not old.is_empty():
			var o: String = old[i][2] % old[i][1]
			if o != v:
				var better: bool = (float(f[1]) - float(old[i][1])) * f[3] > 0.0
				v = "[color=%s]%s[/color] [font_size=13][color=%s]was %s[/color][/font_size]" % [GOOD if better else BAD, v, DIM, o.split(" ")[0]]
		s += "[cell][color=%s]%s[/color]  [/cell][cell]%s[/cell]" % [HEAD, f[0], v]
	s += "[/table][font_size=6]\n[/font_size]"
	for p in st["problems"]:
		s += "\n[color=%s][b]%s. It can't go to battle like this.[/b][/color]" % [BAD, p]
	for w in st["warnings"]:
		s += "\n[color=#ffcf6b]%s[/color]" % w
	if VIEWS[view] == "armor":
		s += "\n[color=%s]Armor colours: red under 40 mm, yellow 80, green 135, blue 160 and up[/color]" % DIM
	return s + "[/font_size]"
