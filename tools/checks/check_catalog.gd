extends "res://addons/hatchery/testing/check_module.gd"
## Content check: loads every data file and prints validation problems. Not a simulation.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_catalog


func check_catalog():
	var catalog = load("res://scripts/core/catalog.gd")
	for entry: Dictionary in catalog.registry().areas:
		var data: Dictionary = catalog.read(str(entry.id))
		var errors: Array = catalog.problems(data) if not data.is_empty() else ["could not load"]
		print("%s: catalog problems: %d" % [entry.id, errors.size()])
		for message: Variant in errors.slice(0, 20):
			print(" - ", message)
		_check("%s has no catalog problems" % entry.id, errors.is_empty(), "%d" % errors.size())
	return verdict()
