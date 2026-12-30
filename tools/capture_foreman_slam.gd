extends "res://addons/hatchery/testing/capture_runner.gd"
## Focused 1920x1080 capture of the Foreman's expanding ground-slam warning.
## Run through tools/Capture.ps1 -Tour res://tools/capture_foreman_slam.gd.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Runner = preload("res://scripts/sim/runner.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	var data: Dictionary = Catalog.read("industrial")
	town._enter(World.new(data), data)
	town.command("resume")
	var world: RefCounted = town.world
	var foreman: Dictionary = Boss.find(world)
	for zombie: Dictionary in world.zombies:
		if zombie.id != foreman.id:
			zombie.hp = 0.0
	foreman.pos = Vector2(1200, 620)
	foreman.facing = Vector2.RIGHT
	foreman.cooldown = 0.0
	foreman.runner = Runner.initial()
	foreman.runner.phase = "slam_tell"
	foreman.runner.left = 0.9
	foreman.runner.slam_retry = 8.5
	foreman.runner.slam_hits = []
	foreman.runner.slam_hit = false
	world.player.pos = foreman.pos + Vector2(145, 0)
	world.player.hp = float(data.balance.player_health)
	for i: int in range(world.survivors.size()):
		var survivor: Dictionary = world.survivors[i]
		survivor.hp = float(data.balance.survivor_health)
		survivor.order = "Hold"
		survivor.pos = foreman.pos + Vector2(245.0 + 44.0 * float(i), 36.0)
	await seconds(0.2)
	await shot("foreman_ground_slam")
