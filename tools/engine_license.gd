extends SceneTree
## Writes the Godot Engine's licence text to the file named after `--`. Every build has to carry it.

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var file: FileAccess = FileAccess.open(args[0], FileAccess.WRITE) if args.size() == 1 else null
	if file == null:
		push_error("Usage: godot --headless --path . --script res://tools/engine_license.gd -- <file>")
		quit(1)
		return
	file.store_string("This game is built with the Godot Engine.\n\n" + Engine.get_license_text())
	file.store_string("\n\nThird-party components of the engine\n\n")
	for component: Dictionary in Engine.get_copyright_info():
		file.store_string("%s\n" % component["name"])
		for part: Dictionary in component["parts"]:
			file.store_string("  %s\n  License: %s\n" % [", ".join(PackedStringArray(part["copyright"])), part["license"]])
	var licenses: Dictionary = Engine.get_license_info()
	for title: String in licenses:
		file.store_string("\n== %s ==\n%s\n" % [title, licenses[title]])
	file.close()
	quit()
