extends "res://addons/hatchery/testing/capture_runner.gd"
## Capture tour for carrying: a downed survivor ringed and listed, the carry prompt with drop-off rings, then the drop.
## Run through tools/Capture.ps1 -Tour res://tools/capture_carry.gd.


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	town.command("resume")
	var world: RefCounted = town.world
	for z: Dictionary in world.zombies:
		z.hp = 0.0
	var home: Vector2 = Vector2(float(world.definition("home").site[0]), float(world.definition("home").site[1]))
	var mara: Dictionary = world.survivors[0]
	mara.order = "Hold"
	mara.hp = 0.0
	mara.pos = home + Vector2(330, 200)
	world.player.pos = home + Vector2(270, 200)
	await seconds(0.6)
	await shot("carry_casualty_marked")
	InputFeed.send(InputFeed.action("interact", true))
	await seconds(0.5)
	await shot("carry_lifting")
	await seconds(2.0)
	InputFeed.send(InputFeed.action("interact", false))
	await seconds(0.3)
	world.player.pos = home + Vector2(330, 160)
	await seconds(0.6)
	await shot("carry_dropoff_guide")
	world.player.pos = home + Vector2(20, 30)
	await seconds(0.6)
	await shot("carry_dropoff_ready")
	await press_action("interact", 3, 0)
	await seconds(0.6)
	await shot("carry_dropped")
