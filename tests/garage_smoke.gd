## Plays through the garage with button presses: build, change, rename, copy, save, reload,
## fight the enemy's own design and copy it afterwards. With --shots (under xvfb, Vulkan
## mobile renderer) it also saves pictures of each screen to /tmp/renders.
## Uses its own save files and puts the player's back when it is done.
extends SceneTree

var main
var failed := 0
var shots := false
const SAVES := [DesignStore.PATH, EnemyDesigner.MEMORY_PATH]

func _initialize() -> void:
	shots = "--shots" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute("/tmp/renders")
	for p in SAVES:
		if FileAccess.file_exists(p):
			DirAccess.rename_absolute(p, p + ".kept")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	_run()

func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL: ", what)

func press(action: String, times := 1) -> void:
	for i in times:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		main._unhandled_input(e)
		if main.garage:
			main.garage._hold = {}
	await process_frame

func shot(name: String, seconds := 0.0) -> void:
	if not shots:
		return
	await create_timer(0.7 + seconds).timeout
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/renders/g_%s.jpg" % name, 0.9)

func _run() -> void:
	await process_frame
	check(main.pick_enemy == -1, "the enemy's own design is the default")
	await shot("menu")
	main.menu_row = main.MENU_ROWS.find("garage")
	await press("pick_ok")
	var g = main.garage
	check(g != null and main.state == main.State.GARAGE, "garage opens")
	check(not g.menu.is_empty(), "an empty garage asks for a starting point")
	await press("scroll_down", 2)
	await shot("new")
	# Take the first known tank (after the engineers' entries).
	while g.menu["items"][g.menu["at"]]["value"] != "p_tiger1":
		await press("pick_down")
	await press("pick_ok")
	check(g.design["hull"] == "tiger1", "Tiger I on the stand")
	await shot("armor_tab")
	# Thicker front plate.
	var mm: float = g.design["armor_front"]
	await press("pick_right")
	check(g.design["armor_front"] == mm + 5.0, "right adds 5 mm")
	await press("pick_left", 2)
	check(g.design["armor_front"] == mm - 5.0, "left takes 5 mm off")
	# Every tab, every row, both ways, never leaves an invalid design.
	for t in g.TABS.size():
		for r in g._tab_slots().size():
			for a in ["pick_right", "pick_right", "pick_left"]:
				await press(a)
				_valid(g.design, "nudge on %s row %d" % [g.TABS[t], r])
			await press("pick_down")
		await press("scroll_down")
	if shots:
		g.design.merge(TankBuilder.preset("p_tiger1"), true)  # a tidy tank for the pictures
		g._refresh()
		for t in g.TABS.size():
			g._set_tab(t)
			await shot("tab_" + g.TABS[t].to_lower())
	# Every plate angle is offered with the thickness it gives this hull.
	g._set_tab(g.TABS.find("Angles"))
	await press("pick_ok")
	check(g.menu["items"].size() == TankBuilder.ids("glacis").size(), "the front angle list shows every angle")
	await press("pick_down", 8)
	await shot("angles")
	await press("btn_b")
	g._set_tab(g.TABS.find("Armor"))
	g.row = 5
	await press("pick_ok")
	check(g.menu["items"].size() == TankBuilder.ids("steel").size(), "the steel list shows every steel")
	await press("pick_down", 3)
	await shot("steels")
	await press("btn_b")
	# The parts list for the gun, with parts that don't fit.
	g._set_tab(g.TABS.find("Gun"))
	await press("pick_ok")
	check(g.menu["items"].size() == TankBuilder.ids("gun").size(), "the gun list shows every gun")
	await press("pick_down", 3)
	await shot("guns")
	var last: Dictionary = g.menu["items"][-1]
	if last["why"] != "":
		await press("pick_up", 4 + g.menu["at"] - 3)
		g.menu["at"] = g.menu["items"].size() - 1
		var was: String = g.design["gun"]
		await press("pick_ok")
		check(g.design["gun"] == was and not g.menu.is_empty(), "a gun that doesn't fit is refused")
	await press("btn_b")
	check(g.menu.is_empty(), "B closes the list")
	# A hull too small for the turret swaps what doesn't fit.
	g._set_tab(g.TABS.find("Hull"))
	g._put("hull", "m5_stuart")
	_valid(g.design, "small hull")
	g._refresh()
	await press("switch_ammo")
	await shot("armor", 0.5)
	await press("switch_ammo")
	await shot("inside", 0.5)
	await press("switch_ammo")
	check(g.view == 0, "Y goes round the three views")
	# Actions: rename from the suggestions, copy, engineers.
	await press("menu")
	await press("pick_down")
	await press("pick_ok")
	var name: String = g.menu["items"][1]["value"]
	await press("pick_ok")
	check(g.design["name"] == name, "renamed to a suggestion")
	await press("menu")
	await press("pick_down", 2)
	await press("pick_ok")
	check(g.designs.size() == 2 and g.design["name"] != name, "copied under another name")
	await press("btn_x")
	g.menu["at"] = 2
	await press("pick_ok")
	check(g.designs.size() == 3 and g.design["doctrine"] == "cavalry", "engineers drew a flanker")
	_valid(g.design, "engineers' design")
	await shot("engineers")
	# Typed name, with characters the text panels would trip over.
	g._name_typed("My [b]Tank")
	check(not g.design["name"].contains("["), "brackets in names are replaced")
	# Leave and come back: everything is still there.
	await press("btn_b")
	check(main.state == main.State.MENU and main.designs.size() == 3, "three tanks saved")
	check(main.pick_player == main.tank_ids.size() + 2, "the last tank is picked for battle")
	await shot("menu_own")
	# Too heavy: may be saved but not fielded.
	var heavy: Dictionary = TankBuilder.preset("p_tiger2")
	heavy["suspension"] = "vvss_l"
	DesignStore.add(heavy)
	main._load_designs()
	main.pick_player = main.tank_ids.size() + 3
	main._go_to_battle()
	check(main.state == main.State.MENU and main.menu_note.contains("can't go to battle"), "an overloaded tank stays home")
	# Fight an enemy design with our own tank.
	main.pick_player = main.tank_ids.size() + 2
	main._go_to_battle()
	check(main.state == main.State.BRIEF, "report on the enemy before the battle")
	await shot("brief")
	await press("pick_ok")
	check(main.state == main.State.BATTLE and main.enemy.data.has("design"), "battle against the enemy's own design")
	var pts: float = TankBuilder.assemble(main.enemy_design)["stats"]["points"]
	check(absf(pts / EnemyDesigner.tank_points(main.player_id) - 1.0) < 0.12, "even strength means about even points")
	for r in ["gunner", "commander", "driver", "loader"]:
		main._assign_role(r, false)
		for i in 3:
			await physics_frame
			await process_frame
		await shot("battle_" + r)
	main.enemy.alive = false
	main._on_knocked_out(main.enemy)
	await shot("over")
	main.over_time = 5.0
	await press("switch_ammo")
	check(main.designs.size() == 5, "Y copies the enemy's tank")
	check(EnemyDesigner.load_memory().get("streak", 0) == 1, "the enemy remembers losing")
	await press("pick_ok")
	check(main.state == main.State.BRIEF, "A goes on to the next enemy design")
	await press("btn_b")
	check(main.state == main.State.MENU, "B goes back to the menu")
	for p in SAVES:
		DirAccess.remove_absolute(p)
		if FileAccess.file_exists(p + ".kept"):
			DirAccess.rename_absolute(p + ".kept", p)
	print("GARAGE SMOKE DONE, %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _valid(d: Dictionary, what: String) -> void:
	for s in TankBuilder.slots():
		if s["kind"] == "part":
			var why := TankBuilder.why_not(d, s["id"], d[s["id"]])
			check(why == "", "%s: %s %s" % [what, s["id"], why])
