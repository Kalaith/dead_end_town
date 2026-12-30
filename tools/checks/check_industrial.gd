extends "res://addons/hatchery/testing/check_module.gd"
## Industrial works check: the final area boots and simulates, a Breaker lives in its depot, heavy waves become eligible once
## it is seen, the office exit leads in, and the main gate ends the campaign. Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_industrial
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const AreaTravel = preload("res://scripts/core/area_travel.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Facility = preload("res://scripts/sim/facility.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Runner = preload("res://scripts/sim/runner.gd")
const Roadworks = preload("res://scripts/sim/roadworks.gd")
const Repairs = preload("res://scripts/sim/repairs.gd")
const Raiding = preload("res://scripts/sim/raiding.gd")


func check_industrial():
	var office: Dictionary = Catalog.read("office")
	var works: Dictionary = Catalog.read("industrial")
	var world := World.new(works)
	_expect("the works hold the Foreman and a resident Breaker", not Boss.find(world).is_empty() and _breakers(world) == 1)
	_check_breaker_defences(World.new(works))
	_expect("it is the last area", Boss.destination(works) == "" and Boss.origin(works) == "office" and Facility.has(works, "garage") and not Facility.has(works, "garden"))
	world.player.hp = 100.0
	for lot: Dictionary in works.properties:
		world.player.pos = Routes.point(lot.site)
		_expect("%s offers a prompt without error" % lot.id, world.context() is String)
		for i: int in range(20):
			world.step(0.05)
	var saves := SaveState.new(works, "user://check_industrial.json")
	_expect("the works save and load", saves.restore(JSON.parse_string(JSON.stringify(saves.snapshot(world)))) != null)
	_expect("a Breaker is a template only once taught", _breaker_template_eligible(world, false) == false and _breaker_template_eligible(world, true))
	var office_world := World.new(office)
	Boss.find(office_world).hp = 0.0
	office_world.player.pos = Boss.exit_rect(office).get_center()
	office_world.step(0.1)
	office_world.interact()
	office_world.interact()
	_expect("the office exit asks for the works", office_world.travel_requested == "industrial")
	var arrived: RefCounted = AreaTravel.travel(office_world, SaveState.new(office, "user://check_industrial.json"), works)
	_expect("travel arrives at the works' service road", arrived != null and Boss.at_entrance(arrived))
	Boss.find(arrived).hp = 0.0
	arrived.player.pos = Boss.exit_rect(works).get_center()
	arrived.step(0.1)
	arrived.interact()
	_expect("the main gate ends the campaign with its line", arrived.campaign_ended and arrived.travel_requested == "")
	return verdict()


func _check_breaker_defences(world: RefCounted) -> void:
	var breaker: Dictionary = _breaker(world)
	if breaker.is_empty():
		return
	for zombie: Dictionary in world.zombies:
		if zombie.id != breaker.id:
			zombie.hp = 0.0
	for person: Dictionary in world.survivors:
		person.hp = 0.0
	world.player.hp = 100.0
	_check_solid_building_stops_charge(world, breaker)
	var gate: Dictionary = world.properties.parts_store
	gate.open = false
	gate.gate_hp = float(world.balance.gate_health)
	breaker.pos = Vector2(600, 530)
	breaker.cooldown = 0.0
	breaker.runner = Runner.initial()
	world.player.pos = Vector2(600, 420)
	world.rebuild_routes()
	var gate_hp: float = float(gate.gate_hp)
	_expect("the closed industrial gate blocks the Breaker's sightline", not world.routes.line_clear(breaker.pos, world.player.pos))
	_expect("the closed industrial gate is identified as the first charge obstruction", not Repairs.obstruction_on_route(world, breaker.pos, world.player.pos).is_empty())
	var gate_braced: bool = Runner.step(world, breaker, world.player, 0.05) and breaker.runner.phase == "tell"
	_expect("the Breaker braces at a closed industrial gate without line of sight", gate_braced)
	_charge_to_contact(world, breaker)
	_expect("the first closed gate takes exactly 60 charge damage", is_equal_approx(gate_hp - float(gate.gate_hp), 60.0))

	var first: String = "parts_store_east"
	var second: String = "gatehouse_west"
	var intact: float = float(world.balance.barricade_health)
	_expect("an intact road barricade takes one 60-damage charge and stops before the next defence", _run_barricade_charge(world, breaker, first, second, intact) and is_equal_approx(intact - float(world.roadworks[first].hp), 60.0) and is_equal_approx(float(world.roadworks[second].hp), intact))
	var damaged: float = maxf(70.0, intact * 0.8)
	_expect("a damaged road barricade takes one more 60-damage charge", _run_barricade_charge(world, breaker, first, second, damaged) and is_equal_approx(damaged - float(world.roadworks[first].hp), 60.0) and is_equal_approx(float(world.roadworks[second].hp), intact))
	_expect("a barricade destroyed by the charge cannot pass that charge to a second defence", _run_barricade_charge(world, breaker, first, second, 40.0) and world.roadworks[first].phase == "empty" and is_equal_approx(float(world.roadworks[second].hp), intact))
	_check_raiding_breaker(world, breaker)


func _check_solid_building_stops_charge(world: RefCounted, breaker: Dictionary) -> void:
	for id: String in world.roadworks:
		world.roadworks[id] = Roadworks.empty()
	world.properties.parts_store.open = true
	var gate_hp: float = float(world.properties.parts_store.gate_hp)
	breaker.pos = Vector2(600, 340)
	breaker.cooldown = 0.0
	breaker.runner = {"phase": "dash", "left": 0.0, "distance": 220.0, "dx": 0.0, "dy": -1.0, "retry": 0.0}
	world.player.hp = 0.0
	world.rebuild_routes()
	_charge_to_contact(world, breaker)
	_expect("a solid industrial building stops the dash without damaging a gate", breaker.runner.phase == "recover" and breaker.pos.y > 305.0 and is_equal_approx(float(world.properties.parts_store.gate_hp), gate_hp))


func _run_barricade_charge(world: RefCounted, breaker: Dictionary, first: String, second: String, first_hp: float) -> bool:
	for id: String in world.roadworks:
		world.roadworks[id] = Roadworks.empty()
	world.roadworks[first] = {"phase": "ready", "progress": 0.0, "hp": first_hp, "repair_reserved": false}
	world.roadworks[second] = {"phase": "ready", "progress": 0.0, "hp": float(world.balance.barricade_health), "repair_reserved": false}
	world.properties.parts_store.open = true
	world.rebuild_routes()
	breaker.pos = Vector2(830, 580)
	breaker.cooldown = 0.0
	breaker.runner = Runner.initial()
	world.player.pos = Vector2(1085, 580)
	var out_of_sight: bool = not world.routes.line_clear(breaker.pos, world.player.pos)
	var started: bool = Runner.step(world, breaker, world.player, 0.05) and breaker.runner.phase == "tell"
	_charge_to_contact(world, breaker)
	_expect("the industrial barricade lane can be charged without direct sight", out_of_sight and started)
	_expect("the Breaker stops after its first industrial barricade collision", breaker.runner.phase == "recover")
	return out_of_sight and started and breaker.runner.phase == "recover"


func _check_raiding_breaker(world: RefCounted, breaker: Dictionary) -> void:
	for zombie: Dictionary in world.zombies:
		if zombie.id != breaker.id:
			zombie.hp = 0.0
	for person: Dictionary in world.survivors:
		person.hp = 0.0
	for property: Dictionary in world.catalog.properties:
		property.hidden_zombies = 1 if property.id == "gatehouse" else 0
	world.balance.settle_percent = 100
	for id: String in world.roadworks:
		world.roadworks[id] = Roadworks.empty()
	var first: String = "gatehouse_west"
	var hp: float = float(world.balance.barricade_health)
	world.roadworks[first] = {"phase": "ready", "progress": 0.0, "hp": hp, "repair_reserved": false}
	breaker.raid = true
	breaker.pos = Vector2(950, 580)
	breaker.cooldown = 0.0
	breaker.runner = Runner.initial()
	world.player.hp = 0.0
	world.rebuild_routes()
	var obstruction: Dictionary = Raiding.charge_obstruction(world, breaker)
	_expect("a Breaker raid identifies the barricade on its property route", obstruction.get("target", "") == "road:" + first)
	var braced: bool = Runner.step(world, breaker, {}, 0.05) and breaker.runner.phase == "tell"
	_charge_to_contact(world, breaker)
	_expect("a raiding Breaker charges the blocking barricade without a visible person", braced and breaker.runner.phase == "recover" and is_equal_approx(hp - float(world.roadworks[first].hp), 60.0))


func _charge_to_contact(world: RefCounted, breaker: Dictionary) -> void:
	for i: int in range(60):
		Runner.step(world, breaker, world.player, 0.05)
		if breaker.runner.phase == "recover":
			return


func _breaker(world: RefCounted) -> Dictionary:
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "breaker" and float(zombie.hp) > 0:
			return zombie
	return {}


func _breakers(world: RefCounted) -> int:
	var count: int = 0
	for z: Dictionary in world.zombies:
		count += 1 if z.get("kind") == "breaker" and float(z.hp) > 0 else 0
	return count


func _breaker_template_eligible(world: RefCounted, taught: bool) -> bool:
	var Plan: GDScript = load("res://scripts/sim/migration_plan.gd")
	world.pressure.taught = ["brute", "runner", "breaker"] if taught else ["brute", "runner"]
	world.pressure.band = 3
	for i: int in range(60):
		if Plan.composition(world, 20).template == "furnace_breaker":
			return true
	return false


func _expect(label: String, ok: bool) -> void:
	_check(label, ok)
