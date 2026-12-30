extends "res://addons/hatchery/testing/check_module.gd"
## Frontal shield protection uses one 60-degree half-angle for direct attacks.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Runner = preload("res://scripts/sim/runner.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Spitter = preload("res://scripts/sim/spitter.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_shield_arc():
	_check_ordinary_bite_arc()
	_check_charge_arc()
	_check_slam_arc()
	_check_sweep_arc()
	_check_direct_spit_arc()
	_check_ground_pool_ignores_shield()
	return verdict()


func _check_ordinary_bite_arc() -> void:
	var data: Dictionary = Catalog.read("industrial")
	for degrees: float in [59.0, 60.0, 61.0, 180.0]:
		var world := World.new(data)
		_configure_protection(world)
		var attacker: Dictionary = world.zombies[0]
		var base: float = ZombieTypes.stat(world.catalog, attacker, "damage")
		var source: Vector2 = world.player.pos + Vector2.RIGHT.rotated(deg_to_rad(degrees)) * 80.0
		var actual: float = Combat.incoming_damage(world, world.player, source, attacker)
		_check_damage("ordinary bite at %.0f degrees" % degrees, actual, _expected(world, base, degrees))


func _check_charge_arc() -> void:
	var data: Dictionary = Catalog.read("industrial")
	for degrees: float in [59.0, 60.0, 61.0, 180.0]:
		var world := World.new(data)
		var breaker: Dictionary = _breaker(world)
		for zombie: Dictionary in world.zombies:
			if zombie.id != breaker.id:
				zombie.hp = 0.0
		for survivor: Dictionary in world.survivors:
			survivor.hp = 0.0
		world.routes.walls.clear()
		world.routes.road_walls.clear()
		_configure_protection(world)
		var bearing: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(degrees))
		breaker.pos = Vector2(1500, 700)
		world.player.pos = breaker.pos - bearing * 40.0
		var charge_direction: Vector2 = -bearing
		breaker.runner = {"phase": "dash", "left": 0.0, "distance": 40.0, "dx": charge_direction.x, "dy": charge_direction.y, "retry": 0.0}
		Runner._dash(world, breaker, 0.05)
		var base: float = float(data.zombies.types.breaker.lunge_damage)
		_check_damage("Breaker charge at %.0f degrees" % degrees, 100.0 - float(world.player.hp), _expected(world, base, degrees))


func _check_slam_arc() -> void:
	var data: Dictionary = Catalog.read("industrial")
	var config: Dictionary = data.zombies.types.foreman
	for degrees: float in [59.0, 60.0, 61.0, 180.0]:
		var world := World.new(data)
		var foreman: Dictionary = Boss.find(world)
		for zombie: Dictionary in world.zombies:
			if zombie.id != foreman.id:
				zombie.hp = 0.0
		for survivor: Dictionary in world.survivors:
			survivor.hp = 0.0
		_configure_protection(world)
		var bearing: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(degrees))
		foreman.pos = world.player.pos + bearing * 80.0
		foreman.runner.slam_hits = []
		Boss._slam_contacts(world, foreman, config, foreman.runner)
		_check_damage("Foreman slam at %.0f degrees" % degrees, 100.0 - float(world.player.hp), _expected(world, float(config.slam_damage), degrees))


func _check_sweep_arc() -> void:
	var data: Dictionary = Catalog.read("office")
	var config: Dictionary = data.zombies.types.warden
	for degrees: float in [59.0, 60.0, 61.0, 180.0]:
		var world := World.new(data)
		var warden: Dictionary = Boss.find(world)
		for zombie: Dictionary in world.zombies:
			if zombie.id != warden.id:
				zombie.hp = 0.0
		for survivor: Dictionary in world.survivors:
			survivor.hp = 0.0
		_configure_protection(world)
		var post: Vector2 = Routes.point(data.boss.post)
		var bearing: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(degrees))
		world.player.pos = post
		warden.pos = post + bearing * 80.0
		warden.runner.dx = -bearing.x
		warden.runner.dy = -bearing.y
		warden.runner.sweep_hits = []
		Boss._sweep_contacts(world, warden, config)
		_check_damage("Warden sweep at %.0f degrees" % degrees, 100.0 - float(world.player.hp), _expected(world, float(config.sweep_damage), degrees))


func _check_direct_spit_arc() -> void:
	var data: Dictionary = Catalog.read("office")
	var config: Dictionary = data.zombies.types.spitter
	for degrees: float in [59.0, 60.0, 61.0, 180.0]:
		var world := World.new(data)
		_configure_protection(world)
		var bearing: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(degrees))
		var impact: Vector2 = world.player.pos + bearing * 30.0
		Spitter._splash(world, impact, config, world.player)
		_check_damage("direct spit impact at %.0f degrees" % degrees, 100.0 - float(world.player.hp), _expected(world, float(config.spit_damage), degrees))


func _check_ground_pool_ignores_shield() -> void:
	var data: Dictionary = Catalog.read("office")
	var world := World.new(data)
	_configure_protection(world)
	var config: Dictionary = data.zombies.types.spitter
	var pool := {"x": world.player.pos.x, "y": world.player.pos.y}
	Spitter._pool_tick(world, pool, config)
	var expected: float = float(config.pool_damage) * float(world.balance.armour_damage_multiplier)
	_check_damage("persistent ground pool uses body protection only", 100.0 - float(world.player.hp), expected)


func _configure_protection(world: RefCounted) -> void:
	world.player.pos = Vector2(800, 700)
	world.player.facing = Vector2.RIGHT
	world.player.hp = 100.0
	world.equipment.iron = "you"
	world.equipment.shield = "you"
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0


func _breaker(world: RefCounted) -> Dictionary:
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "breaker":
			return zombie
	return {}


func _expected(world: RefCounted, base: float, degrees: float) -> float:
	var result: float = base * float(world.balance.armour_damage_multiplier)
	if degrees <= 60.0:
		result *= float(world.balance.shield_damage_multiplier)
	return result


func _check_damage(label: String, actual: float, expected: float) -> void:
	_check("%s deals %.2f expected damage (got %.2f)" % [label, expected, actual], is_equal_approx(actual, expected))
