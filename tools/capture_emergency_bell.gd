extends "res://addons/hatchery/testing/capture_runner.gd"
## One close suburb plaza frame showing the marked bell and its active cooldown.
## Run through tools/Capture.ps1 -Tour res://tools/capture_emergency_bell.gd.


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	town.command("resume")
	for z: Dictionary in town.world.zombies:
		z.hp = 0.0
	var bell: Dictionary = town.world.catalog.town.emergency_bell
	var at := Vector2(float(bell.pos[0]), float(bell.pos[1]))
	town.world.player.pos = at + Vector2(-24, 0)
	await seconds(0.5)
	town.world.interact()
	await seconds(0.4)
	await shot("emergency_bell")
