extends "res://addons/hatchery/testing/check_module.gd"
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")
const Roster = preload("res://scripts/sim/roster.gd")


func check_auto_rescue():
	var data: Dictionary = Catalog.read()
	_round_trip(data)
	_boundaries(data)
	_interrupt(data)
	_delayed_care(data)
	_worker(data)
	return verdict()


func _street(data: Dictionary) -> RefCounted:
	var world := World.new(data)
	for z: Dictionary in world.zombies:
		z.hp = 0.0
	world.properties.library.looted = true
	world.properties.library.claimed_once = true
	world.properties.library.claimed = true
	Roster.recruit(world, "paige")
	var patient: Dictionary = world.survivors[1]
	patient.hp = 0.0
	patient.pos = Vector2(2450, 590)
	world.properties.home.open = true
	world.rebuild_routes()
	world.food = 8
	return world


func _round_trip(data: Dictionary) -> void:
	var world: RefCounted = _street(data)
	var saves := SaveState.new(data, "user://check_auto_rescue.json")
	world.step(0.05)
	_check("a free survivor volunteers without orders", world.rescue_jobs.has("mara") and world.rescue_jobs.mara.patient == "paige")
	for i: int in range(180):
		world.step(0.05)
		if world.rescue_jobs.get("mara", {}).get("phase") == "carry":
			break
	_check("Mara walks over and lifts Paige", world.rescue_jobs.get("mara", {}).get("phase") == "carry" and world.survivors[0].pos == world.survivors[1].pos)
	var loaded: RefCounted = saves.restore(JSON.parse_string(JSON.stringify(saves.snapshot(world))))
	_check("a street rescue saves mid-carry", loaded != null)
	if loaded == null:
		return
	var patient: Dictionary = loaded.survivors[1]
	for i: int in range(180):
		loaded.step(0.05)
		if loaded.home_rest.patients.has(patient.id):
			break
	_check("delivered to home with care paid once", HomeRest.present(loaded, patient) and loaded.food == 6 and loaded.home_rest.patients.has("paige"))
	_check("Mara returns to free choice", loaded.rescue_jobs.is_empty() and loaded.survivors[0].order == "Idle")
	HomeRest.step(loaded, float(loaded.balance.home_rest_seconds))
	loaded.step(0.05)
	_check("even a daredevil finishes recovery", patient.hp == 50 and loaded.home_rest.patients.has("paige") and loaded.food == 4)
	HomeRest.step(loaded, float(loaded.balance.home_rest_seconds))
	loaded.step(0.05)
	_check("the patient returns to normal activity", patient.hp == 100 and not patient.duty.recovering and loaded.food == 4)


func _boundaries(data: Dictionary) -> void:
	var world: RefCounted = _street(data)
	world.properties.home.open = false
	world.rebuild_routes()
	world.step(0.05)
	_check("a shut gate blocks a rescue", world.rescue_jobs.is_empty())
	world.properties.home.open = true
	world.rebuild_routes()
	world.assign_survivor("mara", "hold")
	world.rescue_retry = 0
	world.step(0.05)
	_check("a direct order takes precedence", world.rescue_jobs.is_empty() and world.survivors[0].order == "Hold")
	world.assign_survivor("mara", "general")
	var patient: Dictionary = world.survivors[1]
	world.player.pos = patient.pos
	world.carry.target = patient.id
	world.interacting = true
	world.rescue_retry = 0
	world.step(0.05)
	_check("no competition with the player lifting", world.rescue_jobs.is_empty() and world.carry.progress > 0)
	world.interacting = false
	world.properties.greenhouse.looted = true
	Roster.recruit(world, "oliver")
	Roster.dismiss(world, "general")
	world.survivors[2].pos = patient.pos + Vector2(30, 0)
	world.rescue_retry = 0
	world.step(0.05)
	_check("only the nearer volunteer goes", world.rescue_jobs.size() == 1 and world.rescue_jobs.has("oliver"))


func _interrupt(data: Dictionary) -> void:
	var world: RefCounted = _street(data)
	var patient: Dictionary = world.survivors[1]
	patient.pos = Vector2(2130, 590)
	var threat: Dictionary = world.zombies[0]
	threat.hp = 60
	threat.pos = Vector2(2450, 590)
	world.step(0.05)
	_check("a zombie between two clear endpoints prevents departure", world.rescue_jobs.is_empty())
	threat.hp = 0
	for i: int in range(200):
		world.step(0.05)
		if world.rescue_jobs.get("mara", {}).get("phase") == "carry":
			break
	_check("a cleared street is reconsidered", world.rescue_jobs.get("mara", {}).get("phase") == "carry")
	var drop: Vector2 = patient.pos
	threat.pos = drop + Vector2(100, 0)
	threat.hp = 60
	world.step(0.05)
	_check("ambushed carrier puts patient down to defend", world.rescue_jobs.is_empty() and patient.pos == drop and world.food == 8)


func _delayed_care(data: Dictionary) -> void:
	var world: RefCounted = _street(data)
	var patient: Dictionary = world.survivors[1]
	world.food = 0
	for i: int in range(360):
		world.step(0.05)
		if patient.duty.get("awaiting_care", false):
			break
	_check("empty stores never prevent bringing a casualty home", HomeRest.present(world, patient) and world.food == 0 and patient.hp == 0)
	world.survivors[0].pos = Vector2(2450, 590)
	world.food = 2
	world.player.hp = 80
	world.home_rest = {"mode": "heal", "patients": {"you": 0.0}}
	world.step(0.05)
	_check("a paid rest is never overwritten", world.home_rest.patients.has("you") and world.food == 2)
	HomeRest.step(world, float(world.balance.home_rest_seconds))
	world.step(0.05)
	_check("queued care starts even after the rescuer leaves", world.food == 0 and world.home_rest.patients.has("paige"))
	HomeRest.step(world, float(world.balance.home_rest_seconds))
	world.step(0.05)
	_check("last food revives, then free rest takes over", patient.hp > 50 and patient.activity.begins_with("Resting slowly"))


func _worker(data: Dictionary) -> void:
	var world: RefCounted = _street(data)
	world.properties.garden.claimed = true
	world.properties.garden.looted = true
	world.garden_started = true
	world.garden_done = true
	world.passages.garden_home.merge({"started": true, "done": true, "open": true, "hp": 100.0}, true)
	world.rebuild_routes()
	world.spits.append({"t": "pool", "x": 2450.0, "y": 590.0, "age": 0.0, "tick": 1.0})
	world.step(0.05)
	var mara: Dictionary = world.survivors[0]
	_check("spit at the casualty keeps the worker on the garden", mara.order == "Garden" and world.rescue_jobs.is_empty())
	world.spits.clear()
	for i: int in range(25):
		world.step(0.05)
	_check("a safe rescue interrupts self-chosen farming", mara.order == "Rescue")
	for i: int in range(400):
		world.step(0.05)
		if mara.order == "Garden":
			break
	_check("the volunteer resumes farming after delivery", mara.order == "Garden" and world.home_rest.patients.has("paige"))
