extends "res://addons/hatchery/testing/capture_runner.gd"
## Focused capture of the industrial Breaker's two-second brace and warning lane.
## Run through tools/Capture.ps1 -Tour res://tools/capture_breaker_charge.gd.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("industrial")
	town._enter(World.new(data), data)
	town.command("resume")
	var world: RefCounted = town.world
	var breaker: Dictionary = {}
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "breaker":
			breaker = zombie
		else:
			zombie.hp = 0.0
	for person: Dictionary in world.survivors:
		person.hp = 0.0
	breaker.pos = Vector2(2400, 580)
	breaker.facing = Vector2.RIGHT
	breaker.cooldown = 0.0
	breaker.runner = {"phase": "tell", "left": 1.5, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 10.0}
	world.player.pos = breaker.pos + Vector2(155, 0)
	world.player.hp = 100.0
	await seconds(0.3)
	await shot("breaker_charge")
