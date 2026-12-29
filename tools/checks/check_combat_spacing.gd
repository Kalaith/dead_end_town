extends "res://addons/hatchery/testing/check_module.gd"
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Spacing = preload("res://scripts/sim/combat_spacing.gd")
const START := Vector2(2450, 590)


func check_combat_spacing():
	var data: Dictionary = Catalog.read()
	var small: RefCounted = _street(data, [Vector2(60, 0), Vector2(90, -20), Vector2(90, 20)])
	var mara: Dictionary = small.survivors[0]
	small.step(0.05)
	_check("three in front allow a standing swing", mara.pos == START and small.zombies[0].hp < 60)
	var pack: RefCounted = _street(data, [Vector2(60, 0), Vector2(90, -20), Vector2(90, 20), Vector2(105, 0)])
	mara = pack.survivors[0]
	pack.step(0.05)
	_check("four in front provoke a hit and backstep at full health", mara.hp == 100 and pack.zombies[0].hp < 60 and mara.pos.x < START.x)
	_check("the backstep preserves the order", mara.order == "Idle" and not mara.duty.recovering)
	var farthest: float = 0
	for i: int in range(240):
		pack.step(0.05)
		farthest = maxf(farthest, START.distance_to(mara.pos))
		if pack.zombies.all(func(z: Dictionary) -> bool: return z.hp <= 0):
			break
	_check("the survivor re-engages and finishes the pack locally", farthest < 260 and pack.zombies.all(func(z: Dictionary) -> bool: return z.hp <= 0))
	var pinch: RefCounted = _street(data, [Vector2(-55, 0), Vector2(60, 0)])
	mara = pinch.survivors[0]
	mara.cooldown = 0.4
	pinch.step(0.05)
	_check("the fighter keeps facing the nearest attacker while sidestepping", mara.facing.x < -0.9)
	_check("opposite attackers trigger a sideways escape even below four", absf(mara.pos.y - START.y) > 3 and absf(mara.pos.x - START.x) < 2)
	var approach: RefCounted = _street(data, [Vector2(165, 0), Vector2(175, -25), Vector2(185, 20), Vector2(200, 0)])
	approach.step(0.05)
	var advance: float = approach.survivors[0].pos.x - START.x
	_check("a patrol slows before reaching the pack", advance > 0 and advance < float(data.balance.survivor_speed) * 0.05)
	var surrounded: RefCounted = _street(data, [
		Vector2(-60, 0), Vector2(-50, -45), Vector2(0, -60),
		Vector2(50, -45), Vector2(60, 0), Vector2(80, -20)
	])
	mara = surrounded.survivors[0]
	mara.cooldown = 0.4
	surrounded.step(0.05)
	_check("six attackers on three sides leave a gap below", mara.pos.y > START.y + 4 and mara.activity == "Breaking out")
	_check_lane(data)
	return verdict()


func _street(data: Dictionary, offsets: Array) -> RefCounted:
	var world := World.new(data)
	world.survivors[0].pos = START
	world.zombies.resize(offsets.size())
	for i: int in range(offsets.size()):
		var z: Dictionary = world.zombies[i]
		z.pos = START + offsets[i]
		z.hp = 60.0
	return world


func _check_lane(data: Dictionary) -> void:
	var world: RefCounted = _street(data, [Vector2(50, 0), Vector2(75, 20), Vector2(80, -30), Vector2(100, 10)])
	world.routes.walls.append(Rect2(START + Vector2(-34, -90), Vector2(8, 180)))
	world.spits.append({"t": "pool", "x": START.x, "y": START.y - 68.0, "age": 0.0, "tick": 1.0})
	var end: Vector2 = Spacing.opening(world, START, world.zombies)
	_check("a fence behind and spit above leave the lower lane", world.routes.travel_clear(START, end) and end.y > START.y)
	world.spits.clear()
	world.routes.walls.append(Rect2(START + Vector2(64, -90), Vector2(8, 180)))
	Combat.step(world, 0.05)
	_check("zombies behind a fence do not count toward the crowd", world.survivors[0].pos == START and world.zombies[0].hp < 60)
