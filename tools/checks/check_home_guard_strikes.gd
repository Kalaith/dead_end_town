extends "res://addons/hatchery/testing/check_module.gd"
## A home guard attacks through the authored lane with its equipped weapon and ordinary strike rules.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Combat = preload("res://scripts/sim/combat.gd")


func check_home_guard_strikes():
	var data: Dictionary = Catalog.read()
	_check_closed_home_gate(data)
	_check_entrance_reach(data, "bat", 100.0, false)
	_check_entrance_reach(data, "bat", 70.0, true)
	_check_entrance_reach(data, "sword", 100.0, false)
	_check_entrance_reach(data, "spear", 100.0, true)
	_check_sword_strike_rules(data)
	return verdict()


func _check_closed_home_gate(data: Dictionary) -> void:
	var world: RefCounted = _home_guard(data, "bat")
	var guard: Dictionary = world.survivors[0]
	var zombie: Dictionary = _live_zombie(world, 0)
	zombie.pos = world.routes.point(world.definition("home").gate) + Vector2(0, 10)
	var hp: float = float(zombie.hp)
	Combat.step(world, 0.05)
	_check("a bat cannot strike through the solid closed home gate", is_equal_approx(float(zombie.hp), hp) and guard.cooldown == 0.0)
	_check("the closed-gate guard keeps the home post", guard.pos == world.routes.point(world.balance.mara_start) and guard.order == "Guard")


func _check_entrance_reach(data: Dictionary, weapon: String, distance: float, should_hit: bool) -> void:
	var world: RefCounted = _home_guard(data, weapon)
	world.properties.home.open = true
	world.rebuild_routes()
	# A low road barricade crosses the home entrance lane; it permits a strike over its top.
	world.routes.road_walls.append(Rect2(2720, 486, 80, 8))
	var guard: Dictionary = world.survivors[0]
	var zombie: Dictionary = _live_zombie(world, 0)
	zombie.pos = guard.pos + Vector2(0, distance)
	var hp: float = float(zombie.hp)
	var other: Dictionary = {}
	var other_hp: float = 0.0
	if weapon == "spear":
		other = _live_zombie(world, 1)
		other.pos = guard.pos + Vector2(30, distance)
		other_hp = float(other.hp)
	Combat.step(world, 0.05)
	_check("%s reach is respected across a low home barricade" % weapon, (float(zombie.hp) < hp) == should_hit)
	_check("%s defence keeps its assigned home post" % weapon, guard.pos == world.routes.point(world.balance.mara_start) and guard.order == "Guard")
	if not other.is_empty():
		_check("one spear swing hits only one target", is_equal_approx(float(other.hp), other_hp))
	if should_hit:
		_check("%s knockback moves the attacker away from the home post" % weapon, zombie.pos.y > guard.pos.y + distance)
		_check("%s attack starts its equipped cooldown" % weapon, is_equal_approx(float(guard.cooldown), float(data.equipment.weapons[weapon].cooldown)))


func _check_sword_strike_rules(data: Dictionary) -> void:
	var world: RefCounted = _home_guard(data, "sword")
	world.properties.home.open = true
	world.rebuild_routes()
	var guard: Dictionary = world.survivors[0]
	var first: Dictionary = _live_zombie(world, 0)
	var second: Dictionary = _live_zombie(world, 1)
	first.pos = guard.pos + Vector2(0, -40)
	second.pos = guard.pos + Vector2(25, -70)
	second.kind = "screecher"
	second.screecher = {"phase": "inhale", "left": 1.0, "retry": 0.0, "pulse": 0.0}
	var first_hp: float = float(first.hp)
	var second_hp: float = float(second.hp)
	Combat.step(world, 0.05)
	_check("a sword defence hits both targets in its swing", float(first.hp) < first_hp and float(second.hp) < second_hp)
	_check("a sword defence interrupts a Screecher inhale", second.screecher.phase == "idle")
	_check("a sword defence applies knockback", first.pos.y < guard.pos.y - 40.0)
	_check("the sword cooldown blocks a second defensive swing", is_equal_approx(float(guard.cooldown), float(data.equipment.weapons.sword.cooldown)))
	var first_after: float = float(first.hp)
	var second_after: float = float(second.hp)
	Combat.step(world, 0.05)
	_check("a cooling guard does not hit either target again", is_equal_approx(float(first.hp), first_after) and is_equal_approx(float(second.hp), second_after))
	_check("the sword guard stays at the home entrance", guard.pos == world.routes.point(world.balance.mara_start) and guard.order == "Guard")


func _home_guard(data: Dictionary, weapon: String) -> RefCounted:
	var world: RefCounted = World.new(data)
	var guard: Dictionary = world.survivors[0]
	guard.pos = world.routes.point(world.balance.mara_start)
	guard.anchor = guard.pos
	guard.order = "Guard"
	guard.duty.role = "home"
	if weapon != "bat":
		world.equipment[weapon] = guard.id
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0
	return world


func _live_zombie(world: RefCounted, index: int) -> Dictionary:
	var zombie: Dictionary = world.zombies[index]
	zombie.hp = 60.0
	zombie.cooldown = 10.0
	zombie.kind = "shambler"
	return zombie
