extends "res://addons/hatchery/testing/check_module.gd"
## Campaign objective check across all areas, including known required lots and the boss exit transition.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_slice_objective
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const SliceObjective = preload("res://scripts/sim/slice_objective.gd")


func check_slice_objective():
	for area_id: String in ["suburb", "office", "industrial"]:
		_check_area(area_id)
	return verdict()


func _check_area(area_id: String) -> void:
	var data: Dictionary = Catalog.read(area_id)
	var world := World.new(data)
	var lots: Array[Dictionary] = SliceObjective.core(world)
	var first_required: Dictionary = _first_non_home(lots)
	var optional: Dictionary = _first_optional(data)
	var first_name: String = _objective_name(first_required)
	var optional_name: String = _objective_name(optional)
	var before_boss: String = SliceObjective.next(world)
	_expect("%s objective starts on required property progression" % area_id, not before_boss.contains("neighbourhood watch") and not before_boss.contains("watch"))
	_expect("%s readiness remains advisory before the boss" % area_id, not SliceObjective.readiness(world).is_empty())

	world.seen = ["home", first_required.id, optional.id]
	world.properties[optional.id].looted = true
	var optional_priority: String = SliceObjective.next(world)
	_expect("%s optional searched lot cannot replace a known core objective" % area_id, optional_priority.contains(first_name) and not optional_priority.contains(optional_name))

	world = World.new(data)
	world.seen = ["home", first_required.id]
	for zombie: Dictionary in world.zombies:
		if zombie.id != str(data.boss.id):
			zombie.hp = 0.0
	var occupant: Dictionary = world.actor("objective_occupant", "Shambler", Routes.rectangle(first_required.rect).get_center(), 40.0)
	occupant.home = first_required.id
	occupant.raid = false
	world.zombies.append(occupant)
	var occupied: String = SliceObjective.next(world)
	var occupied_readiness: String = SliceObjective.readiness(world)
	_expect("%s objective names occupied %s: %s" % [area_id, first_name, occupied], occupied.contains(first_name) and occupied.contains("Clear"))
	_expect("%s occupation readiness drops the retired watch wording" % area_id, occupied_readiness.contains(first_name) and not occupied_readiness.contains("watch"))

	world = World.new(data)
	world.seen = ["home", first_required.id]
	for zombie: Dictionary in world.zombies:
		if zombie.id != str(data.boss.id):
			zombie.hp = 0.0
	world.properties[first_required.id].looted = true
	var unsecured: String = SliceObjective.next(world)
	_expect("%s objective names unsecured %s: %s" % [area_id, first_name, unsecured], unsecured.contains(first_name) and unsecured.contains("Secure"))

	var disconnected_world := World.new(data)
	disconnected_world.seen = ["home", first_required.id]
	for p: Dictionary in lots:
		disconnected_world.properties[p.id].claimed = true
		disconnected_world.properties[p.id].looted = true
	for zombie: Dictionary in disconnected_world.zombies:
		if zombie.id != str(data.boss.id):
			zombie.hp = 0.0
	var disconnected: String = SliceObjective.next(disconnected_world)
	_expect("%s objective names a required yard without a safe home route" % area_id, disconnected.contains(first_name) and disconnected.contains("Connect"))

	var ready_world := World.new(data)
	_make_ready_for_casualty_check(ready_world)
	if not ready_world.survivors.is_empty():
		ready_world.survivors[0].hp = 0.0
	var casualty: String = SliceObjective.readiness(ready_world)
	_expect("%s casualty readiness tells the player to recover the team before the boss" % area_id, casualty.contains("Recover the downed team") and casualty.contains("before facing") and not casualty.contains("watch"))

	var boss: Dictionary = Boss.find(world)
	if not boss.is_empty():
		boss.hp = 0.0
	var after_boss: String = SliceObjective.next(world)
	_expect("%s objective advances to its exit after boss defeat" % area_id, after_boss.contains(str(data.exit.name).to_lower()) and after_boss.contains("is down"))
	_expect("%s readiness remains available after boss defeat" % area_id, not SliceObjective.readiness(world).is_empty())


func _make_ready_for_casualty_check(world: RefCounted) -> void:
	for p: Dictionary in world.catalog.properties:
		world.properties[p.id].claimed = true
		world.properties[p.id].claimed_once = true
		world.properties[p.id].looted = true
		world.properties[p.id].open = true
	for id: String in world.passages:
		world.passages[id] = {"started": true, "progress": 1.0, "done": true, "open": true, "hp": float(world.balance.gate_health), "repair_reserved": false}
	for id: String in world.roadworks:
		world.roadworks[id] = {"phase": "ready", "progress": 1.0, "hp": float(world.balance.barricade_health), "repair_reserved": false}
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0
	world.seen = world.catalog.properties.map(func(p: Dictionary) -> String: return str(p.id))
	world.garden_done = true
	world.provisions.harvested = int(world.catalog.slice.harvest_food)
	world.workshop.armour_done = true
	world.equipment.iron = {"id": "test_iron"}
	world.equipment.shield = {"id": "test_shield"}
	world.equipment.sword = {"id": "test_sword"}
	world.player.hp = 100.0
	world.food = 100
	world.provisions.hungry = false
	world.rebuild_routes()


func _first_non_home(lots: Array[Dictionary]) -> Dictionary:
	for p: Dictionary in lots:
		if p.id != "home":
			return p
	return lots[0]


func _first_optional(data: Dictionary) -> Dictionary:
	for p: Dictionary in data.properties:
		if p.id not in data.objective.reclaim:
			return p
	return data.properties[0]


func _objective_name(p: Dictionary) -> String:
	var name: String = str(p.name).strip_edges()
	var divider: int = name.find(" / ")
	if divider >= 0:
		name = name.substr(divider + 3).strip_edges()
	return name.capitalize()


func _expect(label: String, ok: bool) -> void:
	_check(label, ok)
