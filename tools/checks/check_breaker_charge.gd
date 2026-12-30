extends "res://addons/hatchery/testing/check_module.gd"
## Breaker brace, collision, protection, displacement and save intent checks.
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Runner = preload("res://scripts/sim/runner.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Firearms = preload("res://scripts/sim/firearms.gd")


func check_breaker_charge():
	var data: Dictionary = Catalog.read("industrial")
	var config: Dictionary = data.zombies.types.breaker
	_check("the Breaker braces two seconds before a 220-pixel charge at 240 pixels per second", float(config.lunge_tell) == 2.0 and float(config.lunge_distance) == 220.0 and float(config.lunge_speed) == 240.0)
	_check("the charge has its own 30 damage and a frontal lane lock", float(config.lunge_damage) == 30.0 and bool(config.lunge_lock_at_end))
	_check("a 40-damage heavy hit can extend one brace by 0.4 seconds", float(config.lunge_brace_hit_threshold) == 40.0 and is_equal_approx(float(config.lunge_brace_extension), 0.4))
	_check_brace_and_save(data)
	_check_first_collision(data)
	_check_charge_damage_and_push(data)
	_check_contact_is_not_duplicated(data)
	_check_recovery_and_cooldown(data)
	_check_damage_windows(data)
	_check_brace_extension_save(data)
	return verdict()


func _world(data: Dictionary) -> Dictionary:
	var world := World.new(data)
	var breaker: Dictionary = {}
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "breaker":
			breaker = zombie
		else:
			zombie.hp = 0.0
	for person: Dictionary in world.survivors:
		person.hp = 0.0
	world.routes.walls.clear()
	world.routes.road_walls.clear()
	breaker.pos = Vector2(1500, 700)
	breaker.hp = 420.0
	breaker.cooldown = 0.0
	breaker.runner = Runner.initial()
	world.player.pos = breaker.pos + Vector2(180, 0)
	world.player.hp = 100.0
	return {"world": world, "breaker": breaker}


func _check_brace_and_save(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	Runner.step(world, breaker, world.player, 0.05)
	_check("the Breaker enters a stationary brace with its committed intent", breaker.runner.phase == "tell" and is_equal_approx(float(breaker.runner.left), 2.0) and breaker.pos == Vector2(1500, 700))
	for i: int in range(10):
		Runner.step(world, breaker, world.player, 0.05)
	var save := SaveState.new(data, "user://check_breaker_charge.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(save.snapshot(world)))
	var loaded: RefCounted = save.restore(raw)
	var restored: Dictionary = _breaker(loaded)
	_check("a saved brace restores its phase, timer and lane", loaded != null and restored.runner.phase == "tell" and is_equal_approx(float(restored.runner.left), float(breaker.runner.left)) and is_equal_approx(float(restored.runner.dx), float(breaker.runner.dx)))
	var old_idle: Dictionary = raw.duplicate(true)
	for zombie: Dictionary in old_idle.zombies:
		if zombie.get("kind") == "breaker":
			zombie.erase("runner")
	var old_loaded: RefCounted = save.restore(old_idle)
	if old_loaded != null:
		old_loaded.routes.walls.clear()
		old_loaded.routes.road_walls.clear()
		_breaker(old_loaded).pos = Vector2(1500, 700)
		old_loaded.player.pos = Vector2(1680, 700)
	_check("older idle Breaker saves load and initialize the new intent", old_loaded != null and Runner.step(old_loaded, _breaker(old_loaded), old_loaded.player, 0.05) and _breaker(old_loaded).runner.phase == "tell")
	world = loaded
	breaker = restored
	world.player.pos = breaker.pos + Vector2(0, 180)
	for i: int in range(30):
		Runner.step(world, breaker, world.player, 0.05)
	_check("the Breaker locks onto its target when the brace ends", breaker.runner.phase == "dash" and absf(float(breaker.runner.dx)) < 0.01 and float(breaker.runner.dy) > 0.99 and is_equal_approx(float(breaker.runner.distance), 220.0))
	world.player.pos = breaker.pos + Vector2(500, 400)
	var before: Vector2 = breaker.pos
	Runner.step(world, breaker, {}, 0.5)
	_check("the charge advances at its configured speed", is_equal_approx(before.distance_to(breaker.pos), 120.0) and is_equal_approx(float(breaker.runner.distance), 100.0))


func _check_first_collision(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.player.pos = breaker.pos + Vector2(30, 0)
	world.survivors[0].pos = breaker.pos + Vector2(60, 0)
	world.survivors[0].hp = 100.0
	breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 1.0, "dy": 0.0, "retry": 0.0}
	Runner.step(world, breaker, world.player, 0.05)
	_check("the first person hit stops the charge before the second person", world.player.hp < 100.0 and world.survivors[0].hp == 100.0 and breaker.pos.x < world.player.pos.x and breaker.runner.phase == "recover")


func _check_charge_damage_and_push(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.player.pos = breaker.pos + Vector2(30, 0)
	world.player.facing = Vector2.LEFT
	world.equipment.iron = "you"
	world.equipment.shield = "you"
	var start: Vector2 = world.player.pos
	breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 1.0, "dy": 0.0, "retry": 0.0}
	Runner.step(world, breaker, world.player, 0.05)
	var expected_damage: float = 30.0 * float(data.balance.armour_damage_multiplier) * float(data.balance.shield_damage_multiplier)
	_check("iron and a shield facing the lane reduce the 30-damage charge", is_equal_approx(100.0 - world.player.hp, expected_damage))
	_check("the hit displaces the person along the lane", world.player.pos.x > start.x and world.player.pos.x - start.x <= float(data.zombies.types.breaker.lunge_knockback) and world.routes.walkable(world.player.pos))
	var blocked: Dictionary = _world(data)
	var blocked_world: RefCounted = blocked.world
	var blocked_breaker: Dictionary = blocked.breaker
	blocked_world.player.pos = blocked_breaker.pos + Vector2(30, 0)
	var wall_x: float = blocked_world.player.pos.x + 22.0
	blocked_world.routes.walls.append(Rect2(wall_x, blocked_world.player.pos.y - 50, 8, 100))
	blocked_breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 1.0, "dy": 0.0, "retry": 0.0}
	Runner.step(blocked_world, blocked_breaker, blocked_world.player, 0.05)
	_check("knockback stops at a solid wall without placing the person inside it", blocked_world.player.pos.x < wall_x - 10.0 and blocked_world.routes.walkable(blocked_world.player.pos))


func _check_contact_is_not_duplicated(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.player.pos = breaker.pos + Vector2(30, 0)
	breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 1.0, "dy": 0.0, "retry": 0.0}
	Combat.step(world, 0.05)
	_check("the charge collision deals exactly one hit during its simulation tick", is_equal_approx(world.player.hp, 70.0) and breaker.runner.phase == "recover")


func _check_recovery_and_cooldown(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.player.pos = breaker.pos + Vector2(30, 0)
	breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 1.0, "dy": 0.0, "retry": 0.0}
	Runner.step(world, breaker, world.player, 0.05)
	world.player.pos = breaker.pos + Vector2(20, 0)
	breaker.cooldown = 0.0
	var charge_hp: float = float(world.player.hp)
	for i: int in range(49):
		Combat.step(world, 0.05)
	_check("the Breaker stays harmless for its 2.5-second recovery", breaker.runner.phase == "recover" and is_equal_approx(float(breaker.runner.left), 0.05) and is_equal_approx(float(world.player.hp), charge_hp))
	Combat.step(world, 0.05)
	_check("recovery ends after 2.5 seconds without another contact hit", breaker.runner.phase == "idle" and is_equal_approx(float(world.player.hp), charge_hp), "phase=%s left=%.3f hp=%.1f expected_hp=%.1f" % [breaker.runner.phase, float(breaker.runner.left), float(world.player.hp), charge_hp])
	for i: int in range(149):
		Runner.step(world, breaker, world.player, 0.05)
	_check("the ten-second charge cooldown remains active after recovery", breaker.runner.phase == "idle" and is_equal_approx(float(breaker.runner.retry), 0.05))
	Runner.step(world, breaker, world.player, 0.05)
	_check("a new brace can begin when the ten-second charge cooldown expires", breaker.runner.phase == "tell")


func _check_damage_windows(data: Dictionary) -> void:
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.player.pos = breaker.pos - Vector2(25, 0)
	breaker.runner = {"phase": "recover", "left": 1.5, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 8.0}
	Combat.strike(world, world.player, Vector2.RIGHT)
	_check("melee deals 1.5 damage during recovery", is_equal_approx(420.0 - float(breaker.hp), 45.0) and breaker.runner.phase == "recover")
	var idle: Dictionary = _world(data)
	var idle_world: RefCounted = idle.world
	var idle_breaker: Dictionary = idle.breaker
	idle_world.player.pos = idle_breaker.pos - Vector2(25, 0)
	Combat.strike(idle_world, idle_world.player, Vector2.RIGHT)
	_check("melee uses normal damage outside recovery", is_equal_approx(420.0 - float(idle_breaker.hp), 30.0))
	var shot: Dictionary = _world(data)
	var shot_world: RefCounted = shot.world
	var shot_breaker: Dictionary = shot.breaker
	shot_world.player.pos = shot_breaker.pos - Vector2(30, 0)
	shot_world.firearms.owned = true
	shot_world.firearms.bullets = 1
	shot_world.aim = Vector2.RIGHT
	shot_breaker.runner = {"phase": "recover", "left": 1.5, "distance": 0.0, "dx": 1.0, "dy": 0.0, "retry": 8.0}
	Firearms.shoot(shot_world)
	_check("firearms deal 1.5 damage during recovery", is_equal_approx(420.0 - float(shot_breaker.hp), 135.0) and shot_breaker.runner.phase == "recover")
	var normal_shot: Dictionary = _world(data)
	var normal_world: RefCounted = normal_shot.world
	var normal_breaker: Dictionary = normal_shot.breaker
	normal_world.player.pos = normal_breaker.pos - Vector2(30, 0)
	normal_world.firearms.owned = true
	normal_world.firearms.bullets = 1
	normal_world.aim = Vector2.RIGHT
	Firearms.shoot(normal_world)
	_check("firearms use normal damage outside recovery", is_equal_approx(420.0 - float(normal_breaker.hp), 90.0))


func _check_brace_extension_save(data: Dictionary) -> void:
	var light: Dictionary = _world(data)
	var light_world: RefCounted = light.world
	var light_breaker: Dictionary = light.breaker
	light_world.player.pos = light_breaker.pos - Vector2(60, 0)
	light_breaker.runner.phase = "tell"
	light_breaker.runner.left = 1.0
	Combat.strike(light_world, light_world.player, Vector2.RIGHT)
	_check("a hit below the configured heavy threshold does not extend the brace", light_breaker.runner.phase == "recover" and not bool(light_breaker.runner.brace_extended))
	var setup: Dictionary = _world(data)
	var world: RefCounted = setup.world
	var breaker: Dictionary = setup.breaker
	world.equipment.crowbar = "you"
	world.unlocks.append("crowbar")
	world.player.pos = breaker.pos - Vector2(60, 0)
	breaker.runner.phase = "tell"
	breaker.runner.left = 1.0
	Combat.strike(world, world.player, Vector2.RIGHT)
	_check("a qualifying crowbar hit adds one 0.4-second brace extension", breaker.runner.phase == "tell" and is_equal_approx(float(breaker.runner.left), 1.4) and bool(breaker.runner.brace_extended))
	var save := SaveState.new(data, "user://check_breaker_charge.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(save.snapshot(world)))
	var loaded: RefCounted = save.restore(raw)
	var restored: Dictionary = _breaker(loaded) if loaded != null else {}
	_check("saving the extended brace preserves its timer and one-use extension", loaded != null and restored.runner.phase == "tell" and is_equal_approx(float(restored.runner.left), 1.4) and bool(restored.runner.brace_extended))
	if loaded == null:
		return
	loaded.player.pos = restored.pos - Vector2(40, 0)
	loaded.player.cooldown = 0.0
	Combat.strike(loaded, loaded.player, Vector2.RIGHT)
	_check("a saved brace cannot be extended a second time", restored.runner.phase == "recover" and bool(restored.runner.brace_extended))
	Combat.step(loaded, 0.7)
	var recovery_left: float = float(restored.runner.left)
	var recovery_retry: float = float(restored.runner.retry)
	var recovery_raw: Dictionary = JSON.parse_string(JSON.stringify(save.snapshot(loaded)))
	var recovery_loaded: RefCounted = save.restore(recovery_raw)
	var recovery_breaker: Dictionary = _breaker(recovery_loaded) if recovery_loaded != null else {}
	_check("saving recovery preserves its remaining window and charge cooldown", recovery_loaded != null and recovery_breaker.runner.phase == "recover" and is_equal_approx(float(recovery_breaker.runner.left), recovery_left) and is_equal_approx(float(recovery_breaker.runner.retry), recovery_retry))


func _breaker(world: RefCounted) -> Dictionary:
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "breaker":
			return zombie
	return {}
