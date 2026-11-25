extends "res://addons/hatchery/testing/check_runner.gd"
## Every headless rules check in one run (the toolkit's check runner): each
## tools/checks/check_*.gd is a module whose check_* methods return "" or what
## failed.
##
## Run: Godot --headless --path . --script res://tools/sim_checks.gd [-- --module=<name>] [--only=<check>]


func modules() -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_files_at("res://tools/checks"):
		if name.begins_with("check_") and name.ends_with(".gd"):
			found.append("res://tools/checks/" + name)
	found.sort()
	return found
