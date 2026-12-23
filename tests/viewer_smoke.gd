## Opens the tank viewer, visits every tank and page with armor view on and off, then closes it.
extends SceneTree

var main
var frames := 0

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main

func _ev(action: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return e

func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.menu_row = main.MENU_ROWS.find("viewer")
		main._menu_input(_ev("pick_ok"))
		assert(main.state == main.State.VIEWER)
		var v = main.viewer
		var pages := 0
		for t in v.tank_ids.size():
			for p in v.PAGES.size():
				v.handle_input(_ev("pick_down"))
				assert(v.panel.text.length() > 50)
				pages += 1
			v.handle_input(_ev("btn_a"))
			v.handle_input(_ev("pick_right"))
		print("viewer pages rendered: ", pages)
		print(v.panel.get_parsed_text().substr(0, 600))
	if frames == 30:
		main._unhandled_input(_ev("btn_b"))
		print("back to menu: ", main.state == main.State.MENU)
		print("VIEWER SMOKE DONE")
		return true
	return false
