extends "res://addons/hatchery/testing/check_module.gd"
## Security Office vest discovery, loadout ownership, saves, travel and legacy catch-up.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_riot_vest
const AreaTravel = preload("res://scripts/core/area_travel.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const Discoveries = preload("res://scripts/sim/discoveries.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const MigrationPlan = preload("res://scripts/sim/migration_plan.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")


func check_riot_vest():
	var office: Dictionary = Catalog.read("office")
	var world := World.new(office)
	var security: Dictionary = world.definition("security")
	_clear_zombies(world)
	world.player.pos = Routes.point(security.site)
	_check("the Security Office vest stays hidden until its search", not Equipment.unlocked(world, "station_riot"))
	_check("searching Security Office recovers the riot vest once", Discoveries.search(world, "security") and Equipment.unlocked(world, "station_riot") and not Discoveries.search(world, "security"))
	_check("the item has the authored damage and movement trade-off", is_equal_approx(float(office.equipment.protection.station_riot.damage_multiplier), 0.65) and is_equal_approx(float(office.equipment.protection.station_riot.speed_multiplier), 0.9))
	world.properties.security.claimed_once = true
	world.properties.security.claimed = true
	world.properties.security.claimed = false
	world.properties.security.claimed = true
	_check("reclaiming the searched office cannot grant a second vest", not Discoveries.search(world, "security") and world.equipment.station_riot.is_empty())
	_check("unrestored or unconnected workshop blocks fitting", not Equipment.reason(world, "you").is_empty())
	_prepare_bench(world)
	var bench: Vector2 = Routes.point(world.definition("garage").site)
	world.player.pos = bench
	for person: Dictionary in world.survivors:
		person.pos = bench
	var mara: Dictionary = world.survivors[0]
	world.player.hp = 64.0
	mara.hp = 52.0
	var fitted: bool = Equipment.equip(world, "you", "protection", "station_riot")
	_check("a safe restored workshop fits the vest without healing", world.safe_connected("garage") and fitted and world.equipment.station_riot == "you" and is_equal_approx(float(world.player.hp), 64.0))
	_check("the vest applies its saved body protection and speed", is_equal_approx(Equipment.incoming_damage(world, world.player, bench + Vector2.RIGHT * 80.0, 100.0), 65.0) and is_equal_approx(Equipment.speed(world, world.player), 0.9))
	var blocked_transfer: bool = Equipment.equip(world, str(mara.id), "protection", "station_riot")
	_check("a second wearer cannot take the vest before it is returned", not blocked_transfer and world.equipment.station_riot == "you" and Equipment.body(world, mara).is_empty())
	var returned: bool = Equipment.equip(world, "you", "protection", "none")
	world.equipment.iron = mara.id
	var refitted: bool = Equipment.equip(world, str(mara.id), "protection", "station_riot")
	_check("returning to storage allows one new wearer in iron's body slot without healing", returned and refitted and world.equipment.station_riot == mara.id and world.equipment.iron.is_empty() and is_equal_approx(float(world.player.hp), 64.0) and is_equal_approx(float(mara.hp), 52.0))
	if not refitted:
		return verdict()
	var office_saves := SaveState.new(office, "user://check_riot_vest.json")
	var saved_office: Dictionary = office_saves.snapshot(world)
	var loaded: RefCounted = office_saves.restore(saved_office)
	_check("save and load preserve the unique vest owner", loaded != null and loaded.equipment.station_riot == mara.id and Equipment.unlocked(loaded, "station_riot"))
	if loaded == null:
		return verdict()
	var industrial: Dictionary = Catalog.read("industrial")
	var industrial_saves := SaveState.new(industrial, "user://check_riot_vest.json")
	var away: RefCounted = AreaTravel.travel(loaded, office_saves, industrial)
	var saved_away: RefCounted = industrial_saves.restore(industrial_saves.snapshot(away)) if away != null else null
	_check("the vest stays available and assigned across travel and save/load", saved_away != null and saved_away.equipment.station_riot == mara.id and Equipment.unlocked(saved_away, "station_riot"))
	var back: RefCounted = AreaTravel.travel(saved_away, industrial_saves, office) if saved_away != null else null
	_check("return travel keeps the same vest owner", back != null and back.equipment.station_riot == mara.id and Equipment.unlocked(back, "station_riot"))
	_check("a pre-vest office save that already searched migrates with the vest", _legacy_office_catch_up(office))
	_check("a searched frozen office unlocks the vest after load and return", _legacy_frozen_catch_up(office, industrial))
	return verdict()


func _clear_zombies(world: RefCounted) -> void:
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0


func _prepare_bench(world: RefCounted) -> void:
	for id: String in ["home", "car_park"]:
		var state: Dictionary = world.properties[id]
		state.looted = true
		state.claimed_once = true
		state.claimed = true
		state.open = true
		state.occupation = 0.0
		state.gate_hp = float(world.balance.gate_health)
	for id: String in ["home_west", "home_east"]:
		var state: Dictionary = world.roadworks[id]
		state.phase = "ready"
		state.progress = 0.0
		state.hp = float(world.balance.barricade_health)
	world.pressure.band = MigrationPlan.band(world.catalog, world.properties)
	world.workshop.started = true
	world.workshop.progress = float(world.balance.workshop_seconds)
	world.workshop.done = true


func _legacy_office_catch_up(office: Dictionary) -> bool:
	var world := World.new(office)
	world.properties.security.looted = true
	var saves := SaveState.new(office, "user://check_riot_vest.json")
	var legacy: Dictionary = saves.snapshot(world)
	legacy.schema_version = 47
	legacy.equipment.erase("station_riot")
	var loaded: RefCounted = saves.restore(legacy)
	return loaded != null and loaded.equipment.has("station_riot") and Equipment.unlocked(loaded, "station_riot")


func _legacy_frozen_catch_up(office: Dictionary, industrial: Dictionary) -> bool:
	var office_world := World.new(office)
	office_world.properties.security.looted = true
	var office_saves := SaveState.new(office, "user://check_riot_vest.json")
	var old_office: Dictionary = office_saves.snapshot(office_world)
	old_office.schema_version = 47
	old_office.equipment.erase("station_riot")
	var works_world := World.new(industrial)
	var works_saves := SaveState.new(industrial, "user://check_riot_vest.json")
	var outer: Dictionary = works_saves.snapshot(works_world)
	outer.schema_version = 46
	outer.equipment.erase("station_riot")
	outer.frozen.office = old_office
	var loaded: RefCounted = works_saves.restore(outer)
	if loaded == null or not Equipment.unlocked(loaded, "station_riot"):
		return false
	var back: RefCounted = AreaTravel.travel(loaded, works_saves, office)
	return back != null and Equipment.unlocked(back, "station_riot") and back.equipment.has("station_riot")
