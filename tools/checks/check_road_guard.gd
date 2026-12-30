extends "res://addons/hatchery/testing/check_module.gd"
## Barricade guard selection preserves rescue, care, passenger and paid work assignments.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Jobs = preload("res://scripts/sim/jobs.gd")
const Roadworks = preload("res://scripts/sim/roadworks.gd")
const WorkOrders = preload("res://scripts/sim/work_orders.gd")


func check_road_guard():
	var data: Dictionary = Catalog.read()
	_successful_post(data)
	_refused_post(data)
	return verdict()


func _world_at_barricade(data: Dictionary) -> RefCounted:
	var world := World.new(data)
	var d: Dictionary = world.catalog.barricades[0]
	world.player.pos = Roadworks.guard_post(world, d)
	world.roadworks[d.id].phase = "ready"
	world.roadworks[d.id].hp = float(world.balance.barricade_health)
	world.materials = 20
	return world


func _person(world: RefCounted, id: String, name: String, at: Vector2, order: String, job: String = "", hp: float = 100.0) -> Dictionary:
	var a: Dictionary = world.actor(id, name, at, hp)
	Jobs.initialise(a, "general")
	a.order = order
	a.job = job
	world.survivors.append(a)
	return a


func _paid_project(world: RefCounted, worker_id: String, at: Vector2) -> Dictionary:
	var recipe: Dictionary = {"id": "guard_check_project", "kind": "construction", "inputs": {"materials": 1}, "outputs": {}, "seconds": 10.0}
	if not WorkOrders.approve(world, "guard_check_project", "guard_check_project", recipe, at):
		return {}
	var paid: Dictionary = WorkOrders.current(world, "guard_check_project")
	paid.phase = "working"
	paid.executor = worker_id
	paid.work_done = 2.0
	return paid


func _successful_post(data: Dictionary) -> void:
	var world: RefCounted = _world_at_barricade(data)
	var d: Dictionary = world.catalog.barricades[0]
	var post: Vector2 = Roadworks.guard_post(world, d)
	var mara: Dictionary = world.survivors[0]
	mara.pos = post + Vector2(2, 0)
	mara.order = "Rescue"
	mara.job = "paige"
	world.rescue_jobs[mara.id] = {"patient": "paige", "shelter": "home", "automatic": false, "phase": "carry", "progress": 0.0}
	var paige: Dictionary = _person(world, "paige", "Paige", post + Vector2(3, 0), "Hold", "", 0.0)
	var oliver: Dictionary = _person(world, "oliver", "Oliver", post + Vector2(4, 0), "Field", "you")
	world.equipment.field_bag = oliver.id
	world.player.hp = 80.0
	world.field_care[world.player.id] = 1.25
	var june: Dictionary = _person(world, "june", "June", post + Vector2(5, 0), "Hold")
	world.vehicle.riders = [june.id]
	var ellis: Dictionary = _person(world, "ellis", "Ellis", post + Vector2(1, 0), "Idle")
	var theo: Dictionary = _person(world, "theo", "Theo", post + Vector2(6, 0), "Roadwork", "guard_check_project")
	var paid: Dictionary = _paid_project(world, theo.id, post)
	_check("paid construction remains assigned to Theo", not paid.is_empty() and paid.executor == theo.id)
	var nia: Dictionary = _person(world, "nia", "Nia", post + Vector2(80, 0), "Hold")
	Roadworks.post_guard(world)
	_check("the nearest available fighter receives the barricade post", nia.order == "Roadguard" and nia.anchor.distance_to(post) < 0.01)
	_check("rescue, field treatment, passenger, downed survivor and Ellis keep their assignments", mara.order == "Rescue" and world.rescue_jobs.has(mara.id) and oliver.order == "Field" and oliver.job == "you" and world.field_care.has(world.player.id) and world.vehicle.riders == [june.id] and paige.hp == 0.0 and ellis.order == "Idle")
	_check("posting a guard leaves paid project progress and its executor intact", paid.phase == "working" and paid.executor == theo.id and is_equal_approx(float(paid.work_done), 2.0) and theo.order == "Roadwork" and theo.job == "guard_check_project")


func _refused_post(data: Dictionary) -> void:
	var world: RefCounted = _world_at_barricade(data)
	var d: Dictionary = world.catalog.barricades[0]
	var post: Vector2 = Roadworks.guard_post(world, d)
	var mara: Dictionary = world.survivors[0]
	mara.order = "Rescue"
	mara.job = "paige"
	world.rescue_jobs[mara.id] = {"patient": "paige", "shelter": "home", "automatic": false, "phase": "carry", "progress": 0.5}
	_person(world, "paige", "Paige", post + Vector2(2, 0), "Hold", "", 0.0)
	var oliver: Dictionary = _person(world, "oliver", "Oliver", post + Vector2(3, 0), "Field", "you")
	world.equipment.field_bag = oliver.id
	world.field_care[world.player.id] = 0.75
	var june: Dictionary = _person(world, "june", "June", post + Vector2(4, 0), "Hold")
	world.vehicle.riders = [june.id]
	_person(world, "ellis", "Ellis", post + Vector2(1, 0), "Idle")
	var theo: Dictionary = _person(world, "theo", "Theo", post + Vector2(5, 0), "Roadwork", "guard_check_project")
	var paid: Dictionary = _paid_project(world, theo.id, post)
	var people_before: Array[String] = _people_state(world)
	var rescue_before: Dictionary = world.rescue_jobs.duplicate(true)
	var care_before: Dictionary = world.field_care.duplicate(true)
	var riders_before: Array = world.vehicle.riders.duplicate()
	var orders_before: Dictionary = world.orders.duplicate(true)
	Roadworks.post_guard(world)
	_check("no available fighter produces a clear refusal", not world.messages.is_empty() and world.messages.back().contains("No available fighter"))
	_check("refusal leaves rescue, treatment, passengers, downed survivor and paid work intact", _people_state(world) == people_before and world.rescue_jobs == rescue_before and world.field_care == care_before and world.vehicle.riders == riders_before and world.orders == orders_before and paid.executor == theo.id)


func _people_state(world: RefCounted) -> Array[String]:
	var state: Array[String] = []
	for a: Dictionary in world.survivors:
		state.append("%s|%s|%s|%s|%s|%s" % [a.id, a.order, a.job, str(a.anchor), str(a.pos), str(a.hp)])
	return state
