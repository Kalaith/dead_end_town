extends "res://addons/hatchery/testing/check_module.gd"
## Foreman slam radius, cover, saved wind-up, companion escape and recovery lock checks.
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Runner = preload("res://scripts/sim/runner.gd")


func check_foreman_slam():
	var data: Dictionary = Catalog.read("industrial")
	var config: Dictionary = data.zombies.types.foreman
	_check("the Foreman has a heavy, bounded and recoverable slam", float(config.slam_tell) == 1.7 and float(config.slam_radius) == 190.0 and float(config.slam_damage) == 58.0 and float(config.slam_recovery) == 2.4 and float(config.slam_cooldown) == 8.5)
	_check_hit_radius_and_cover(data, config)
	_check_saved_windup(data, config)
	_check_companion_escape(data)
	_check_contact_lock(data)
	return verdict()


func _setup(data: Dictionary) -> Dictionary:
	var world := World.new(data)
	var boss: Dictionary = Boss.find(world)
	for zombie: Dictionary in world.zombies:
		if zombie.id != boss.id:
			zombie.hp = 0.0
	world.routes.walls.clear()
	world.routes.road_walls.clear()
	boss.pos = Vector2(500, 500)
	boss.cooldown = 0.0
	boss.runner = Runner.initial()
	boss.runner.slam_retry = 0.0
	boss.runner.slam_hits = []
	boss.runner.slam_hit = false
	world.player.pos = boss.pos + Vector2(100, 0)
	world.player.hp = float(data.balance.player_health)
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	return {"world": world, "boss": boss}


func _begin(world: RefCounted, boss: Dictionary) -> void:
	Boss.attack_step(world, boss, world.player, 0.1)


func _advance(world: RefCounted, boss: Dictionary, count: int) -> void:
	for i: int in range(count):
		Boss.attack_step(world, boss, world.player, 0.1)


func _check_hit_radius_and_cover(data: Dictionary, config: Dictionary) -> void:
	var setup: Dictionary = _setup(data)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.boss
	var outside: Dictionary = world.survivors[0]
	var covered: Dictionary = world.actor("slam_cover_test", "Slam cover test", boss.pos, float(data.balance.survivor_health))
	world.survivors.append(covered)
	outside.pos = boss.pos + Vector2(float(config.slam_radius) + 5.0, 0)
	outside.hp = float(data.balance.survivor_health)
	covered.pos = boss.pos + Vector2(120, 100)
	covered.hp = float(data.balance.survivor_health)
	world.routes.walls.append(Rect2(boss.pos + Vector2(45, 35), Vector2(25, 30)))
	_begin(world, boss)
	_advance(world, boss, 18)
	_check("the slam hits inside its radius, misses outside, and solid cover blocks it", is_equal_approx(float(world.player.hp), float(data.balance.player_health) - float(config.slam_damage)) and is_equal_approx(float(outside.hp), float(data.balance.survivor_health)) and is_equal_approx(float(covered.hp), float(data.balance.survivor_health)))
	world.survivors.pop_back()


func _check_saved_windup(data: Dictionary, config: Dictionary) -> void:
	var setup: Dictionary = _setup(data)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.boss
	var post: Vector2 = boss.pos
	_begin(world, boss)
	_advance(world, boss, 4)
	var remaining: float = float(boss.runner.left)
	var saves := SaveState.new(data, "user://check_foreman_slam.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var loaded: RefCounted = saves.restore(raw)
	if loaded == null:
		_check("the mid-wind-up save is valid", saves.valid(raw))
		return
	var restored: Dictionary = Boss.find(loaded)
	_check("a mid-wind-up save restores the stationary warning timer", loaded != null and restored.runner.phase == "slam_tell" and is_equal_approx(float(restored.runner.left), remaining) and restored.pos == post)
	for i: int in range(30):
		Boss.attack_step(loaded, restored, loaded.player, 0.1)
	var after_hit: float = float(loaded.player.hp)
	_check("the restored slam lands exactly one configured hit", restored.runner.phase == "slam_recover" and bool(restored.runner.slam_hit) and is_equal_approx(after_hit, float(data.balance.player_health) - float(config.slam_damage)))
	var hit_save: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(loaded)))
	var hit_restore: RefCounted = saves.restore(hit_save)
	if hit_restore == null:
		_check("the post-impact save is valid", saves.valid(hit_save))
		return
	var saved_boss: Dictionary = Boss.find(hit_restore)
	for i: int in range(5):
		Boss.attack_step(hit_restore, saved_boss, hit_restore.player, 0.1)
	_check("loading after impact cannot repeat slam damage", is_equal_approx(float(hit_restore.player.hp), after_hit) and saved_boss.runner.phase == "slam_recover")
	for i: int in range(46):
		Boss.attack_step(hit_restore, saved_boss, hit_restore.player, 0.1)
	_check("the Foreman can wind up a later slam after its cooldown", saved_boss.runner.phase == "slam_tell" and not bool(saved_boss.runner.slam_hit))


func _check_companion_escape(data: Dictionary) -> void:
	var setup: Dictionary = _setup(data)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.boss
	var companion: Dictionary = world.survivors[0]
	companion.hp = float(data.balance.survivor_health)
	companion.pos = boss.pos + Vector2(100, 0)
	_begin(world, boss)
	var escape: Dictionary = Boss.slam_dodge(world, companion.pos)
	Combat.step(world, 0.1)
	_check("a companion responds to the tell and moves beyond the warning radius", bool(escape.active) and escape.spot.distance_to(boss.pos) > float(data.zombies.types.foreman.slam_radius) and companion.activity == "Dodging ground slam" and companion.pos.distance_to(boss.pos) > 100.0)


func _check_contact_lock(data: Dictionary) -> void:
	var setup: Dictionary = _setup(data)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.boss
	world.player.pos = boss.pos + Vector2(20, 0)
	_begin(world, boss)
	for i: int in range(5):
		Combat.step(world, 0.1)
	var before_impact: float = float(world.player.hp)
	for i: int in range(15):
		Combat.step(world, 0.1)
	var after_impact: float = float(world.player.hp)
	for i: int in range(5):
		Combat.step(world, 0.1)
	_check("the Foreman cannot bite during the warning or recovery", is_equal_approx(before_impact, float(data.balance.player_health)) and is_equal_approx(after_impact, float(data.balance.player_health) - float(data.zombies.types.foreman.slam_damage)) and is_equal_approx(float(world.player.hp), after_impact) and boss.runner.phase == "slam_recover")
