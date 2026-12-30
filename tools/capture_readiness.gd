extends "res://addons/hatchery/testing/capture_runner.gd"
## One paused Street-page capture showing fighting strength and an urgent perimeter alert.
const Roster = preload("res://scripts/sim/roster.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	town.command("resume")
	var world: RefCounted = town.world
	world.properties.residence.looted = true
	Roster.recruit(world, "ellis")
	world.survivors[0].hp = 0.0
	world.properties.home.gate_hp = 0.0
	var held: Dictionary = world.properties.residence
	held.claimed = true
	held.open = false
	held.gate_hp = float(world.balance.gate_health) * 0.4
	town.command("menu")
	town.hud.show_section("Street")
	await frames(8)
	await shot("readiness_paused_street")
