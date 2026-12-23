## The player's own tank designs, kept on the device between sessions.
class_name DesignStore
extends RefCounted

const PATH := "user://designs.json"
const LIMIT := 24

static func load_all() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var v = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var out: Array = []
	if v is Dictionary and v.get("designs") is Array:
		for d in v["designs"]:
			if d is Dictionary:
				TankBuilder.repair(d)  # the parts list may have changed since it was saved
				d["name"] = String(d.get("name", "Custom tank"))
				out.append(d)
	return out

static func save_all(designs: Array) -> bool:
	# Write a second file first, so a crash or a flat battery can't eat the old one.
	var f := FileAccess.open(PATH + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": 1, "designs": designs}))
	f.close()
	return DirAccess.rename_absolute(PATH + ".new", PATH) == OK

## Adds a design and returns its place in the list, or -1 when the garage is full.
static func add(design: Dictionary) -> int:
	var all := load_all()
	if all.size() >= LIMIT:
		return -1
	var d := design.duplicate()
	d["name"] = free_name(String(d.get("name", "Custom tank")), all)
	all.append(d)
	return all.size() - 1 if save_all(all) else -1

static func free_name(name: String, all: Array, skip := -1) -> String:
	var taken := {}
	for i in all.size():
		if i != skip:
			taken[all[i]["name"]] = true
	if not taken.has(name):
		return name
	var n := 2
	while taken.has("%s (%d)" % [name, n]):
		n += 1
	return "%s (%d)" % [name, n]
