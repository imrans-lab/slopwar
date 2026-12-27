extends SceneTree
## Writes the notices for release packages using the engine that builds them.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass the output path for NOTICES.txt after --.")
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s: %s" % [args[0], error_string(FileAccess.get_open_error())])
		quit(1)
		return
	file.store_line("Godot Engine\n============\n")
	file.store_line(Engine.get_license_text())
	file.store_line("\nGodot third-party copyrights\n============================\n")
	for component: Dictionary in Engine.get_copyright_info():
		file.store_line(str(component["name"]))
		for part: Dictionary in component["parts"]:
			var files: Array = part["files"]
			file.store_line("  Files: " + ", ".join(PackedStringArray(files)))
			for holder: String in part["copyright"]:
				file.store_line("  " + holder)
			file.store_line("  License: " + str(part["license"]))
		file.store_line("")
	var licenses := Engine.get_license_info()
	file.store_line("Godot third-party licence texts\n===============================\n")
	for label: String in licenses:
		file.store_line(label + "\n" + str(licenses[label]) + "\n")
	file.store_line("Music\n=====\nThe hi-hat and crash use the FluidR3 GM SoundFont.")
	file.store_line("Copyright (c) 2000-2002, 2008 Frank Wen\nMIT License\n")
	# Godot's Expat text is the standard MIT licence grant and disclaimer.
	file.store_line(str(licenses["Expat"]))
	file.flush()
	var problem := file.get_error()
	if problem != OK:
		push_error("Could not finish writing %s: %s" % [args[0], error_string(problem)])
	quit(0 if problem == OK else 1)
