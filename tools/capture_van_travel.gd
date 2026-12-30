extends "res://addons/hatchery/testing/capture_runner.gd"
## One focused capture of the departure confirmation with an eligible nearby van.
## Run through tools/Capture.ps1 -Tour res://tools/capture_van_travel.gd.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("office")
	town._enter(World.new(data), data)
	town.command("resume")
	var world: RefCounted = town.world
	Boss.find(world).hp = 0.0
	var exit: Vector2 = Boss.exit_rect(data).get_center()
	world.player.pos = exit
	world.vehicle.x = exit.x + 180.0
	world.vehicle.y = exit.y
	world.interact()
	await seconds(0.6)
	await shot("van_travel_confirmation")
