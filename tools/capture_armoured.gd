extends "res://addons/hatchery/testing/capture_runner.gd"
## Focused Security Office encounter capture with the Armoured's front plate in view.
## Run through tools/Capture.ps1 at 1920x1080.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("office")
	town._enter(World.new(data), data)
	town.command("resume")
	var world: RefCounted = town.world
	var armoured: Dictionary = {}
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "armoured":
			armoured = zombie
		else:
			zombie.hp = 0.0
	armoured.pos = Vector2(1395.0, 826.0)
	armoured.facing = Vector2.RIGHT
	armoured.cooldown = 1.0
	world.player.pos = Vector2(1480.0, 826.0)
	world.player.facing = Vector2.LEFT
	world.player.cooldown = 0.0
	await seconds(0.25)
	await shot("office_armoured")
