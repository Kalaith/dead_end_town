extends "res://addons/hatchery/testing/check_module.gd"
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Roster = preload("res://scripts/sim/roster.gd")
const Restoration = preload("res://scripts/sim/restoration.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")


func check_autonomy():
	var data: Dictionary = Catalog.read()
	_no_orders(data)
	_construction(data)
	_farming(data)
	_recovery(data)
	_daredevil(data)
	return verdict()


func _no_orders(data: Dictionary) -> void:
	var world := World.new(data)
	var saves := SaveState.new(data, "user://check_autonomy.json")
	var old: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var guard: Dictionary = old.survivors[0]
	guard.order = "Guard"
	guard.duty.role = "home"
	guard.duty.erase("automatic")
	guard.hp = 55
	old.food = 2
	var street: RefCounted = saves.restore(old)
	_check("old default guard loads", street != null)
	if street == null:
		return
	var mara: Dictionary = street.survivors[0]
	_check("a legacy guard can choose work", mara.order == "Idle" and mara.duty.role == "general")
	for z: Dictionary in street.zombies:
		z.hp = 0
	street.properties.home.open = true
	street.rebuild_routes()
	street.step(0.05)
	_check("rest still heals when the next meal is all we have", mara.hp > 55 and street.food == 2)
	mara.hp = 100
	var target: Dictionary = street.zombies[0]
	target.pos = Vector2(2450, 590)
	target.hp = 60
	var start: Vector2 = mara.pos
	_check("the street target starts beyond local combat range", start.distance_to(target.pos) > 220)
	for i: int in range(160):
		street.step(0.05)
		if target.hp <= 0:
			break
	_check("without orders Mara walks out and kills the zombie", target.hp <= 0 and start.distance_to(mara.pos) > 150)
	world.assign_survivor("mara", "home")
	world.step(0.05)
	var loaded: RefCounted = saves.restore(JSON.parse_string(JSON.stringify(saves.snapshot(world))))
	_check("a deliberate guard order survives a reload", loaded != null and loaded.survivors[0].order == "Guard")


func _construction(data: Dictionary) -> void:
	var world := World.new(data)
	for z: Dictionary in world.zombies:
		z.hp = 0
	world.properties.garden.claimed = true
	world.properties.garden.looted = true
	world.properties.residence.looted = true
	Roster.recruit(world, "ellis")
	var ellis: Dictionary = Roster.person(world, "ellis")
	var site: Vector2 = Routes.point(world.definition("garden").site)
	ellis.pos = site
	world.player.pos = site
	world.materials = 100
	world.step(0.05)
	_check("a free worker never approves construction", not world.garden_started and world.materials == 100)
	_check("the player can approve the garden", Restoration.approve(world, "garden"))
	var paid: int = world.materials
	for i: int in range(25):
		world.step(0.05)
	_check("Ellis builds a paid project without a second charge", ellis.order == "Garden" and world.garden_progress > 0 and world.materials == paid)
	var z: Dictionary = world.zombies[0]
	z.hp = 60
	z.pos = site + Vector2(30, 0)
	z.cooldown = 10
	world.step(0.05)
	_check("Ellis shelters instead of striking", ellis.activity.begins_with("Sheltering") and z.hp == 60)


func _farming(data: Dictionary) -> void:
	var world := World.new(data)
	for z: Dictionary in world.zombies:
		z.hp = 0
	world.properties.garden.claimed = true
	world.properties.garden.looted = true
	world.garden_started = true
	world.garden_done = true
	world.food = 1
	var link: Dictionary = world.passages.garden_home
	link.merge({"started": true, "done": true, "open": true, "hp": 100.0}, true)
	world.rebuild_routes()
	world.properties.greenhouse.looted = true
	Roster.recruit(world, "oliver")
	_check("rescue offers free choice", Roster.dismiss(world, "general"))
	var farmer: Dictionary = Roster.person(world, "oliver")
	var start: Vector2 = farmer.pos
	world.step(0.05)
	_check("an isolated recruit waits and leaves reachable work for others", farmer.pos == start and world.survivors[0].order == "Garden")
	world.assign_survivor("mara", "general")
	var mara: Dictionary = world.survivors[0]
	farmer.pos = mara.pos
	world.step(0.05)
	_check("Oliver gets the beds before Mara", farmer.order == "Garden" and mara.order == "Idle")
	for i: int in range(250):
		world.step(0.05)
		if world.harvest > 0:
			break
	_check("the farmer walks out and works", world.harvest > 0)
	world.assign_survivor("oliver", "hold")
	for i: int in range(25):
		world.step(0.05)
	_check("a direct order wins and a generalist covers", farmer.order == "Hold" and mara.order == "Garden")
	world.assign_survivor("mara", "follow")
	world.assign_survivor("oliver", "general")
	world.step(0.05)
	_check("free choice resumes", farmer.order == "Garden" and mara.order == "Follow")
	farmer.hp = 60.0
	world.food = 10
	for i: int in range(250):
		world.step(0.05)
		if world.home_rest.patients.has("oliver"):
			break
	_check("an injured farmer leaves the beds and gets home", HomeRest.present(world, farmer) and world.home_rest.patients.has("oliver"))


func _recovery(data: Dictionary) -> void:
	var world := World.new(data)
	var mara: Dictionary = world.survivors[0]
	world.assign_survivor("mara", "follow")
	mara.hp = 25.0
	world.food = 3
	world.step(0.05)
	_check("automatic rest protects the next meal", world.home_rest.patients.is_empty() and world.food == 3)
	world.food = 10
	world.step(0.05)
	_check("rest pays once without a porch command", world.food == 8 and world.home_rest.patients.has("mara"))
	var saves := SaveState.new(data, "user://check_autonomy.json")
	var loaded: RefCounted = saves.restore(JSON.parse_string(JSON.stringify(saves.snapshot(world))))
	_check("mid-rest save loads", loaded != null)
	if loaded == null:
		return
	HomeRest.step(loaded, float(world.balance.home_rest_seconds))
	loaded.step(0.05)
	_check("second rest starts automatically", loaded.food == 6 and loaded.home_rest.patients.has("mara"))
	HomeRest.step(loaded, float(world.balance.home_rest_seconds))
	loaded.step(0.05)
	var healed: Dictionary = loaded.survivors[0]
	_check("full recovery resumes the command", healed.hp == 100 and healed.activity == "Follow" and loaded.food == 6)


func _daredevil(data: Dictionary) -> void:
	var world := World.new(data)
	world.properties.library.looted = true
	Roster.recruit(world, "paige")
	var paige: Dictionary = Roster.person(world, "paige")
	paige.pos = world.player.pos
	paige.hp = 10
	var z: Dictionary = world.zombies[0]
	z.pos = paige.pos + Vector2(35, 0)
	z.cooldown = 10
	var before: float = z.hp
	world.step(0.05)
	_check("a daredevil still strikes at low health", paige.activity == "Defending" and z.hp < before)
