extends "res://addons/hatchery/testing/check_module.gd"
## Posted guards choose active breaches and reachable enemy windups before ordinary targets.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Roadworks = preload("res://scripts/sim/roadworks.gd")


func check_guard_target_priorities():
	var data: Dictionary = Catalog.read()
	_check_breach_priority(data)
	_check_windup_priority(data, "screecher")
	_check_windup_priority(data, "spitter")
	_check_idle_fallback(data)
	_check_out_of_reach_windup_falls_back(data)
	_check_blocked_windup_falls_back(data)
	return verdict()


func _check_breach_priority(data: Dictionary) -> void:
	var setup: Dictionary = _road_guard(data)
	var world: RefCounted = setup.world
	var guard: Dictionary = setup.guard
	var line: Dictionary = setup.line
	var post: Vector2 = guard.pos
	var rect: Rect2 = Routes.rectangle(line.rect)
	var normal: Vector2 = post.direction_to(rect.get_center()) * -1.0
	var attacker: Dictionary = _live_zombie(world, 0, "shambler", rect.get_center() - normal * (rect.size.x * 0.5 + 12.0))
	attacker.cooldown = 0.5
	var ordinary: Dictionary = _live_zombie(world, 1, "shambler", post + normal.rotated(PI / 2.0) * 24.0)
	world.roadworks[line.id].hp -= 10.0
	world.rebuild_routes()
	var ordinary_hp: float = float(ordinary.hp)
	Combat.step(world, 0.05)
	_check("a damaged barricade attacker takes priority over a closer idle zombie", float(attacker.hp) < 60.0 and is_equal_approx(float(ordinary.hp), ordinary_hp))
	_check("the road guard keeps its assigned post while stopping the breach", guard.pos == post and guard.order == "Roadguard")


func _check_windup_priority(data: Dictionary, kind: String) -> void:
	var setup: Dictionary = _road_guard(data)
	var world: RefCounted = setup.world
	var guard: Dictionary = setup.guard
	var line: Dictionary = setup.line
	var post: Vector2 = guard.pos
	var normal: Vector2 = (post - Routes.point(line.center)).normalized()
	var ordinary: Dictionary = _live_zombie(world, 0, "shambler", post + normal.rotated(PI / 2.0) * 24.0)
	var special: Dictionary = _live_zombie(world, 1, kind, Routes.point(line.center) - normal * 20.0)
	if kind == "screecher":
		special.screecher = {"phase": "inhale", "left": 1.0, "retry": 0.0, "pulse": 0.0}
	else:
		special.spitter = {"phase": "aim", "left": 1.0, "retry": 0.0, "tx": post.x + 250.0, "ty": post.y + 250.0}
	var ordinary_hp: float = float(ordinary.hp)
	var special_hp: float = float(special.hp)
	Combat.step(world, 0.05)
	var interrupted: bool = special.screecher.phase == "idle" if kind == "screecher" else special.spitter.phase == "idle"
	_check("a reachable winding %s beats a closer idle target" % kind, float(special.hp) < special_hp and is_equal_approx(float(ordinary.hp), ordinary_hp) and interrupted)
	_check("the %s guard keeps its barricade post" % kind, guard.pos == post and guard.order == "Roadguard")


func _check_idle_fallback(data: Dictionary) -> void:
	var setup: Dictionary = _road_guard(data)
	var world: RefCounted = setup.world
	var guard: Dictionary = setup.guard
	var line: Dictionary = setup.line
	var post: Vector2 = guard.pos
	var normal: Vector2 = (post - Routes.point(line.center)).normalized()
	var nearest: Dictionary = _live_zombie(world, 0, "shambler", post + normal.rotated(PI / 2.0) * 22.0)
	var farther: Dictionary = _live_zombie(world, 1, "shambler", post + normal * 62.0)
	var farther_hp: float = float(farther.hp)
	Combat.step(world, 0.05)
	_check("without a breach or windup, a guard attacks the nearest ordinary target", float(nearest.hp) < 60.0 and is_equal_approx(float(farther.hp), farther_hp))
	_check("ordinary-target fallback leaves the guard at its post", guard.pos == post and guard.order == "Roadguard")


func _check_out_of_reach_windup_falls_back(data: Dictionary) -> void:
	var setup: Dictionary = _road_guard(data)
	var world: RefCounted = setup.world
	var guard: Dictionary = setup.guard
	var line: Dictionary = setup.line
	var post: Vector2 = guard.pos
	var normal: Vector2 = (post - Routes.point(line.center)).normalized()
	var ordinary: Dictionary = _live_zombie(world, 0, "shambler", post + normal.rotated(PI / 2.0) * 24.0)
	var screecher: Dictionary = _live_zombie(world, 1, "screecher", post - normal * 100.0)
	screecher.screecher = {"phase": "inhale", "left": 1.0, "retry": 0.0, "pulse": 0.0}
	var ordinary_hp: float = float(ordinary.hp)
	var screecher_hp: float = float(screecher.hp)
	Combat.step(world, 0.05)
	_check("a windup outside weapon reach does not displace a reachable idle target", float(ordinary.hp) < ordinary_hp and is_equal_approx(float(screecher.hp), screecher_hp))
	_check("the out-of-reach choice keeps the guard at its post", guard.pos == post)


func _check_blocked_windup_falls_back(data: Dictionary) -> void:
	var setup: Dictionary = _road_guard(data)
	var world: RefCounted = setup.world
	var guard: Dictionary = setup.guard
	var line: Dictionary = setup.line
	var post: Vector2 = guard.pos
	var normal: Vector2 = (post - Routes.point(line.center)).normalized()
	var ordinary: Dictionary = _live_zombie(world, 0, "shambler", post + normal.rotated(PI / 2.0) * 24.0)
	var screecher: Dictionary = _live_zombie(world, 1, "screecher", Routes.point(line.center) - normal * 20.0)
	screecher.screecher = {"phase": "inhale", "left": 1.0, "retry": 0.0, "pulse": 0.0}
	var midpoint: Vector2 = post.lerp(screecher.pos, 0.5)
	world.routes.walls.append(Rect2(midpoint - Vector2(4.0, 45.0), Vector2(8.0, 90.0)))
	var ordinary_hp: float = float(ordinary.hp)
	var screecher_hp: float = float(screecher.hp)
	_check("the wall blocks sight to the winding Screecher", not world.routes.line_clear(guard.pos, screecher.pos, true))
	Combat.step(world, 0.05)
	_check("a wall-blocked windup falls back to the visible ordinary target", float(ordinary.hp) < ordinary_hp and is_equal_approx(float(screecher.hp), screecher_hp))
	_check("the wall-blocked choice keeps the guard at its post", guard.pos == post)


func _road_guard(data: Dictionary) -> Dictionary:
	var world: RefCounted = World.new(data)
	var line: Dictionary = world.catalog.barricades[0]
	var state: Dictionary = world.roadworks[line.id]
	state.phase = "ready"
	state.hp = float(world.balance.barricade_health)
	world.rebuild_routes()
	var guard: Dictionary = world.survivors[0]
	guard.pos = Roadworks.guard_post(world, line)
	guard.anchor = guard.pos
	guard.order = "Roadguard"
	guard.duty.role = "guard:" + str(line.id)
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0
	return {"world": world, "guard": guard, "line": line}


func _live_zombie(world: RefCounted, index: int, kind: String, pos: Vector2) -> Dictionary:
	var zombie: Dictionary = world.zombies[index]
	zombie.hp = 60.0
	zombie.kind = kind
	zombie.pos = pos
	zombie.cooldown = 10.0
	return zombie
