extends "res://addons/hatchery/testing/capture_runner.gd"
## Focused 1920x1080 capture of the Warden's frontal sweep warning.
## Run through tools/Capture.ps1 -Tour res://tools/capture_warden_sweep.gd.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("office")
	data.boss.post = [860.0, 500.0]
	var world: RefCounted = World.new(data)
	town._enter(world, data)
	town.command("resume")
	var warden: Dictionary = Boss.find(world)
	for zombie: Dictionary in world.zombies:
		if zombie.id != warden.id:
			zombie.hp = 0.0
	var post: Vector2 = Routes.point(data.boss.post)
	warden.pos = post
	warden.hp = float(data.zombies.types.warden.health) * 0.45
	warden.runner.phase = "sweep_tell"
	warden.runner.left = 0.7
	warden.runner.dx = 1.0
	warden.runner.dy = 0.0
	warden.runner.next_attack = "sweep"
	warden.runner.sweep_hits = []
	world.player.pos = post + Vector2.RIGHT * 84.0
	world.player.hp = 100.0
	await seconds(0.15)
	await shot("warden_sweep_tell")
