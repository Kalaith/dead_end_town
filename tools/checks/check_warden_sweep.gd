extends "res://addons/hatchery/testing/check_module.gd"
## The Warden alternates its charge and second-phase sweep, with dodge, cover, recovery and save checks.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_warden_sweep
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Spacing = preload("res://scripts/sim/combat_spacing.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_warden_sweep():
	var data: Dictionary = Catalog.read("office")
	var world := World.new(data)
	var warden: Dictionary = Boss.find(world)
	var config: Dictionary = data.zombies.types.warden
	var post: Vector2 = Routes.point(data.boss.post)
	for zombie: Dictionary in world.zombies:
		if zombie.id != warden.id:
			zombie.hp = 0.0
	warden.pos = post
	warden.hp = float(config.health) * 0.51
	world.player.pos = post + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	world.step(0.05)
	_check("the Warden still charges above its second-phase threshold", warden.runner.phase == "tell")

	warden.hp = float(config.health) * 0.49
	warden.runner.phase = "dash"
	warden.runner.distance = 0.0
	warden.runner.left = 0.0
	warden.runner.retry = 0.0
	warden.runner.dx = 1.0
	warden.runner.dy = 0.0
	world.step(0.05)
	_check("finishing a second-phase charge queues its alternating sweep", warden.runner.phase == "recover" and warden.runner.next_attack == "sweep")
	warden.runner.phase = "idle"
	warden.runner.left = 0.0
	warden.runner.retry = 0.0
	warden.cooldown = 0.0
	world.step(0.05)
	_check("a close, exposed target triggers a frontal sweep tell", warden.runner.phase == "sweep_tell" and warden.runner.dx > 0.9)

	var saves := SaveState.new(data, "user://check_warden_sweep.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var restored: RefCounted = saves.restore(raw)
	var loaded_warden: Dictionary = Boss.find(restored)
	_check("saving during the sweep tell preserves its live phase and timer", restored != null and loaded_warden.runner.phase == "sweep_tell" and is_equal_approx(float(loaded_warden.runner.left), float(warden.runner.left)))
	world = restored
	warden = Boss.find(world)
	warden.runner.phase = "sweep"
	warden.runner.left = float(config.sweep_active)
	warden.runner.sweep_hits = []
	world.player.pos = warden.pos + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	world.step(0.05)
	world.step(0.05)
	world.step(0.05)
	_check("the active sweep hits a frontal target only once", is_equal_approx(float(world.player.hp), 100.0 - float(config.sweep_damage)) and warden.runner.sweep_hits.has("you"))

	_check_avoids(world, warden, post, Vector2.LEFT * 80.0, "moving behind the Warden avoids the sweep")
	_check_avoids(world, warden, post, Vector2.RIGHT * (float(config.sweep_range) + 20.0), "leaving the sweep reach avoids damage")
	_check_companion_sweep(data, config)
	_check_sweep_escape_routing(data, config)
	_check_blocked_sweep_retry(data, config)
	var cover: Rect2 = Rect2(post + Vector2(38, -30), Vector2(8, 60))
	world.routes.walls.append(cover)
	_check_avoids(world, warden, post, Vector2.RIGHT * 80.0, "solid cover blocks the sweep")
	world.routes.walls.erase(cover)

	warden.runner.phase = "sweep"
	warden.runner.left = 0.05
	warden.runner.sweep_hits = []
	world.player.pos = post + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	world.step(0.1)
	_check("the sweep leaves a visible recovery and queues the next charge", warden.runner.phase == "sweep_recover" and warden.runner.next_attack == "charge" and is_equal_approx(float(world.player.hp), 100.0 - float(config.sweep_damage)))
	var active_raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var active_loaded: RefCounted = saves.restore(active_raw)
	var active_boss: Dictionary = Boss.find(active_loaded)
	active_loaded.player.pos = active_boss.pos + Vector2.RIGHT * 80.0
	var hp: float = float(active_loaded.player.hp)
	active_loaded.step(0.05)
	_check("reloading an active sweep cannot hit the same actor twice", is_equal_approx(float(active_loaded.player.hp), hp) and active_boss.runner.phase == "sweep_recover")
	var far: Vector2 = post + Vector2(float(data.boss.leash) + 120.0, 0.0)
	_check("the second phase keeps the boss target leash", Boss.leashed(active_loaded, {"pos": far}) == {})
	Boss.find(active_loaded).hp = 0.0
	_check("the Warden still opens its exit only after death", Boss.defeated(active_loaded))
	return verdict()


func _sweep_world(data: Dictionary, config: Dictionary) -> Dictionary:
	var world := World.new(data)
	var warden: Dictionary = Boss.find(world)
	for zombie: Dictionary in world.zombies:
		if zombie.id != warden.id:
			zombie.hp = 0.0
	world.routes.walls.clear()
	world.routes.road_walls.clear()
	warden.pos = Vector2(500, 500)
	warden.hp = float(config.health) * 0.49
	warden.runner.phase = "sweep_tell"
	warden.runner.left = float(config.sweep_tell)
	warden.runner.dx = 1.0
	warden.runner.dy = 0.0
	warden.runner.sweep_hits = []
	var companion: Dictionary = world.survivors[0]
	companion.hp = float(data.balance.survivor_health)
	companion.order = "Roadguard"
	companion.anchor = warden.pos + Vector2(float(config.sweep_range) + 160.0, 0)
	companion.pos = warden.pos + Vector2(80, 0)
	world.player.pos = warden.pos + Vector2(-220, 0)
	return {"world": world, "warden": warden, "companion": companion}


func _check_companion_sweep(data: Dictionary, config: Dictionary) -> void:
	var setup: Dictionary = _sweep_world(data, config)
	var world: RefCounted = setup.world
	var warden: Dictionary = setup.warden
	var companion: Dictionary = setup.companion
	var start: Vector2 = companion.pos
	Combat.step(world, 0.05)
	var moved: bool = companion.pos.distance_to(start) > 0.1
	var order_kept: bool = companion.order == "Roadguard"
	for i: int in range(18):
		Combat.step(world, 0.05)
	var hp_before: float = float(companion.hp)
	Boss.attack_step(world, warden, {}, 0.05)
	_check("a companion moves out of the committed arc before the Warden hits", moved and order_kept and _outside_sweep(companion.pos, warden.pos, config) and is_equal_approx(float(companion.hp), hp_before) and warden.runner.phase in ["sweep", "sweep_recover"])
	warden.hp = 0.0
	Combat.step(world, 0.05)
	_check("the companion resumes the same roadguard duty after escaping", companion.order == "Roadguard" and companion.activity == "Roadguard")


func _check_sweep_escape_routing(data: Dictionary, config: Dictionary) -> void:
	var setup: Dictionary = _sweep_world(data, config)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.warden
	var companion: Dictionary = setup.companion
	companion.pos = boss.pos + Vector2(50, 0)
	world.routes.walls.append(Rect2(companion.pos + Vector2(35, -70), Vector2(8, 140)))
	world.spits.append({"t": "pool", "x": companion.pos.x + 40.0, "y": companion.pos.y, "age": 0.0, "tick": 1.0})
	var attacker: Dictionary = world.actor("sweep_escape_attacker", "Nearby attacker", companion.pos + Vector2(40, 50), 60.0)
	attacker.home = "street"
	attacker.cooldown = 10.0
	world.zombies.append(attacker)
	var outside: Dictionary = world.actor("sweep_outside", "Outside sweep", boss.pos + Vector2(-190, 0), float(data.balance.survivor_health))
	outside.order = "Roadguard"
	outside.anchor = outside.pos
	outside.duty = companion.duty.duplicate(true)
	world.survivors.append(outside)
	var threat: Dictionary = Boss.sweep_threat(world, companion.pos)
	var endpoint: Vector2 = Spacing.sweep_escape(world, companion.pos, threat, float(data.balance.survivor_speed))
	var pool: Vector2 = Vector2(float(world.spits[0].x), float(world.spits[0].y))
	var pool_radius: float = float(data.zombies.types.spitter.pool_radius) + 14.0
	var attacker_gap: float = Geometry2D.get_closest_point_to_segment(attacker.pos, companion.pos, endpoint).distance_to(attacker.pos)
	_check("the sweep escape routes around a closed gate, spit and nearby attacker", bool(threat.active) and endpoint != companion.pos and _outside_sweep(endpoint, boss.pos, config) and world.routes.travel_clear(companion.pos, endpoint) and endpoint.distance_to(pool) >= pool_radius and attacker_gap >= 29.0)
	Combat.step(world, 0.05)
	_check("the companion follows the safe route without losing its assignment", companion.activity == "Dodging Warden sweep" and companion.order == "Roadguard" and world.routes.travel_clear(companion.pos, endpoint))
	_check("a survivor outside the arc keeps working", outside.pos == outside.anchor and outside.activity == "Roadguard")


func _check_blocked_sweep_retry(data: Dictionary, config: Dictionary) -> void:
	var setup: Dictionary = _sweep_world(data, config)
	var world: RefCounted = setup.world
	var boss: Dictionary = setup.warden
	var companion: Dictionary = setup.companion
	companion.pos = boss.pos + Vector2(80, 0)
	world.routes.walls.append(Rect2(companion.pos + Vector2(-120, -40), Vector2(240, 8)))
	world.routes.walls.append(Rect2(companion.pos + Vector2(-120, 32), Vector2(240, 8)))
	world.routes.walls.append(Rect2(companion.pos + Vector2(40, -40), Vector2(8, 80)))
	var start: Vector2 = companion.pos
	for i: int in range(2):
		Combat.step(world, 0.05)
	_check("a blocked sweep escape retries in place without teleporting or changing duty", companion.pos == start and companion.activity == "Warden sweep escape blocked" and companion.order == "Roadguard")


func _outside_sweep(pos: Vector2, origin: Vector2, config: Dictionary) -> bool:
	var offset: Vector2 = pos - origin
	var distance: float = offset.length()
	return distance > float(config.sweep_range) or distance > 0.001 and Vector2.RIGHT.dot(offset / distance) < cos(deg_to_rad(float(config.sweep_half_angle_degrees)))


func _check_avoids(world: RefCounted, warden: Dictionary, post: Vector2, offset: Vector2, label: String) -> void:
	warden.runner.phase = "sweep"
	warden.runner.left = 0.2
	warden.runner.sweep_hits = []
	world.player.pos = post + offset
	world.player.hp = 100.0
	world.step(0.05)
	_check(label, is_equal_approx(float(world.player.hp), 100.0))
