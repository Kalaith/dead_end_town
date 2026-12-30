extends "res://addons/hatchery/testing/check_module.gd"
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Spacing = preload("res://scripts/sim/combat_spacing.gd")
const Boss = preload("res://scripts/sim/boss.gd")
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
	_check_runner_charge(data)
	_check_bridge_boss_charge(data)
	_check_blocked_charge(data)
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


func _check_runner_charge(data: Dictionary) -> void:
	var world: RefCounted = _street(data, [Vector2(-50, 0), Vector2(0, 48)])
	var survivor: Dictionary = world.survivors[0]
	survivor.order = "Garden"
	survivor.job = "garden"
	var runner: Dictionary = world.zombies[0]
	runner.kind = "runner"
	runner.runner = {"phase": "tell", "left": 0.7, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 4.0}
	# The upper opening is fenced; the lower direct step meets another attacker and a spit pool.
	world.routes.walls.append(Rect2(START + Vector2(-120, -50), Vector2(240, 8)))
	world.spits.append({"t": "pool", "x": START.x, "y": START.y + 95.0, "age": 0.0, "tick": 1.0})
	var dodge: Dictionary = Spacing.dodge(world, START)
	var endpoint: Vector2 = dodge.spot
	var attacker: Vector2 = world.zombies[1].pos
	var pool: Vector2 = Vector2(float(world.spits[0].x), float(world.spits[0].y))
	var pool_radius: float = float(data.zombies.types.spitter.pool_radius) + 14.0
	_check("a Runner tell finds a reachable side around the fence, attacker and spit", bool(dodge.active) and bool(dodge.charge) and endpoint.y > START.y and world.routes.travel_clear(START, endpoint) and endpoint.distance_to(attacker) >= 29.0 and endpoint.distance_to(pool) >= pool_radius)
	Combat.step(world, 0.05)
	_check("Mara sidesteps the Runner's committed lane", survivor.activity == "Dodging charge" and survivor.pos.y > START.y and absf(survivor.pos.x - START.x) < 6.0)
	_check("the dodge keeps her garden duty assigned", survivor.order == "Garden" and survivor.job == "garden")
	runner.hp = 0.0
	world.zombies[1].hp = 0.0
	world.spits.clear()
	Combat.step(world, 0.05)
	_check("garden work resumes when the charge danger passes", survivor.order == "Garden" and survivor.activity == "Building garden")


func _check_bridge_boss_charge(data: Dictionary) -> void:
	var world := World.new(data)
	var boss: Dictionary = Boss.find(world)
	for z: Dictionary in world.zombies:
		if z.id != boss.id:
			z.hp = 0.0
	var post: Vector2 = boss.pos
	var survivor: Dictionary = world.survivors[0]
	survivor.pos = post + Vector2(80, 0)
	boss.runner = {"phase": "tell", "left": 1.1, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 5.0}
	Combat.step(world, 0.05)
	_check("the bridge boss's visible charge also draws its companion sideways", survivor.activity == "Dodging charge" and survivor.pos.distance_to(post + Vector2(80, 0)) > 1.0 and absf(survivor.pos.x - (post.x + 80.0)) < 6.0)
	_check("the boss keeps charging through its tell", boss.runner.phase == "tell" and survivor.hp == float(data.balance.survivor_health))


func _check_blocked_charge(data: Dictionary) -> void:
	var world: RefCounted = _street(data, [Vector2(-50, 0)])
	var survivor: Dictionary = world.survivors[0]
	survivor.order = "Garden"
	var runner: Dictionary = world.zombies[0]
	runner.kind = "runner"
	runner.runner = {"phase": "tell", "left": 0.7, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 4.0}
	world.routes.walls.append(Rect2(START + Vector2(-120, -48), Vector2(240, 8)))
	world.routes.walls.append(Rect2(START + Vector2(-120, 40), Vector2(240, 8)))
	Combat.step(world, 0.05)
	_check("a sealed charge escape never walks through its fences", survivor.pos == START and survivor.activity == "Charge escape blocked" and survivor.order == "Garden")
