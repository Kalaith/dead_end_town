extends "res://addons/hatchery/testing/capture_runner.gd"
## Focused 1920x1080 view of the recovered Security Office vest in Loadouts.
## Run through tools/Capture.ps1 -Tour res://tools/capture_riot_vest.gd.
const Catalog = preload("res://scripts/core/catalog.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const World = preload("res://scripts/sim/world.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("office")
	var world := World.new(data)
	world.properties.security.looted = true
	world.unlocks.append("station_riot")
	world.equipment.station_riot = "you"
	world.workshop.started = true
	world.workshop.progress = float(world.balance.workshop_seconds)
	world.workshop.done = true
	world.player.pos = Routes.point(world.definition("garage").site)
	world.survivors[0].pos = world.player.pos
	town._enter(world, data)
	town.command("resume")
	town.command("menu")
	town.hud.show_section("Loadouts")
	await seconds(0.35)
	await shot("riot_vest_loadouts")
