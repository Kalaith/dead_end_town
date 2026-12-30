extends RefCounted
## Moves the community between areas. Each area's whole state is frozen in the save while the player is elsewhere,
## so the same exit works both ways. People, equipment and a capped amount of stock travel; the rest stays behind.
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const AreaStock = preload("res://scripts/core/area_stock.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const Jobs = preload("res://scripts/sim/jobs.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Roster = preload("res://scripts/sim/roster.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")
const VanRepair = preload("res://scripts/sim/van_repair.gd")
const AwayWork = preload("res://scripts/sim/away_work.gd")
const AwayPressure = preload("res://scripts/sim/away_pressure.gd")
const ARRIVAL_SPACING: float = 40.0
## The van follows the team through an exit when it is parked this close to the player as they leave.
const VAN_FOLLOW_RANGE: float = 320.0


## Returns the world for `to_data`'s area, or null when its frozen record is unusable (nothing is changed then).
static func travel(world: RefCounted, saves: RefCounted, to_data: Dictionary) -> RefCounted:
	var transfer: Dictionary = stock_transfer(world)
	var carried: Dictionary = transfer["carried"]
	var left: Dictionary = transfer["left"]
	var frozen: Dictionary = world.frozen.duplicate(true)
	var total: float = played(world)
	var destination: RefCounted
	var returning: bool = frozen.has(to_data.area.id)
	var away: float = 0.0
	if returning:
		destination = SaveState.new(to_data, saves.store.path).restore(frozen[to_data.area.id])
		if destination == null:
			return null
		away = total - float(frozen[to_data.area.id].get("left_total", total))
		frozen.erase(to_data.area.id)
	else:
		destination = World.new(to_data)
	var record: Dictionary = saves.snapshot(world)
	record.frozen = {}
	record.left_total = total
	record.materials = int(left.materials)
	record.food = int(left.food)
	record.medicine = int(left.medicine)
	record.firearms.bullets = int(left.firearms.bullets)
	record.player.hp = minf(float(record.player.hp), float(world.balance.player_health))
	frozen[world.area] = record
	destination.frozen = frozen
	destination.materials += int(carried.materials)
	destination.food += int(carried.food)
	destination.medicine += int(carried.medicine)
	destination.firearms.owned = world.firearms.owned
	destination.firearms.bullets += int(carried.bullets)
	destination.equipment = world.equipment.duplicate(true)
	destination.workshop.equipped = world.workshop.equipped
	# What the community has learned to expect travels with it, so later areas can use those kinds.
	for kind: Variant in world.pressure.taught:
		if kind not in destination.pressure.taught:
			destination.pressure.taught.append(kind)
	if world.firearms.owned and "firearm" not in destination.unlocks:
		destination.unlocks.append("firearm")
	for item: String in Equipment.GATED:
		if Equipment.unlocked(world, item) and item not in destination.unlocks:
			destination.unlocks.append(item)
	destination.player.hp = world.player.hp
	_arrive(world, destination)
	if _bring_van(world, destination):
		record.vehicle = Vehicle.initial({})
	# The team was just replaced by the travellers, so look again for anyone a lot here still owes.
	Roster.catch_up(destination)
	destination.note("%s / Arrived. Your team came with you." % str(to_data.area.name))
	_regrow(destination, away)
	var left_stock: String = Boss.stored(record)
	if not left_stock.is_empty():
		destination.note("Left behind in %s: %s. Go back for it when you need it." % [str(world.catalog.area.name), left_stock])
	return destination


## The amounts AreaTravel carries and leaves frozen, shared with the confirmation shown before travel.
static func stock_transfer(world: RefCounted) -> Dictionary:
	return AreaStock.transfer(world)


## Seconds played across every area, so time spent elsewhere counts as time away from this one.
static func played(world: RefCounted) -> float:
	var total: float = float(world.elapsed)
	for record: Variant in world.frozen.values():
		total += float(record.get("elapsed", 0.0))
	return total


## Times the team has gone down across every area, for the closing line.
static func downs(world: RefCounted) -> int:
	var total: int = int(world.downs)
	for record: Variant in world.frozen.values():
		total += int(record.get("downs", 0))
	return total


## A finished garden keeps growing food and a restored clinic keeps making medicine while you are away: one unit per
## `away_food_seconds` / `away_medicine_seconds`, never above the carry cap.
static func _regrow(destination: RefCounted, away: float) -> void:
	if away <= 0.0:
		return
	var cap: int = int(destination.balance.area_carry_cap)
	if destination.garden_done:
		var grown: int = mini(int(away / float(destination.balance.away_food_seconds)), maxi(0, cap - destination.food))
		if grown > 0:
			destination.food += grown
			destination.note("While you were away the garden grew %d food." % grown)
	# Leave a settlement alone long enough and raiders find the gate.
	if away >= float(destination.balance.away_siege_seconds):
		var gate: float = float(destination.properties.home.gate_hp)
		var battered: float = floorf(gate * float(destination.balance.away_siege_factor))
		if battered < gate:
			destination.properties.home.gate_hp = battered
			destination.note("While you were away raiders battered the home gate. Repair it before you rest.")
	if destination.clinic.done:
		var made: int = mini(int(away / float(destination.balance.away_medicine_seconds)), maxi(0, cap - destination.medicine))
		if made > 0:
			destination.medicine += made
			destination.note("While you were away the clinic made %d medicine." % made)
	AwayWork.run(destination, away)
	AwayPressure.run(destination, away)


## Going forward arrives at the destination's entrance; going back arrives at the exit that was used.
static func _door(world: RefCounted, destination: RefCounted) -> Vector2:
	var ids: Array = world.catalog.areas.map(func(entry: Dictionary) -> String: return str(entry.id))
	var forward: bool = ids.find(destination.area) > ids.find(world.area)
	if forward and destination.catalog.has("entrance"):
		return Routes.rectangle(destination.catalog.entrance.rect).get_center()
	if not forward and Boss.configured(destination.catalog):
		return Boss.exit_rect(destination.catalog).get_center()
	return Routes.point(destination.balance.player_start)


static func _arrive(world: RefCounted, destination: RefCounted) -> void:
	var door: Vector2 = _door(world, destination)
	destination.player.pos = door
	destination.player.anchor = door
	destination.survivors.clear()
	for i: int in range(world.survivors.size()):
		var a: Dictionary = world.survivors[i].duplicate(true)
		var spot: Vector2 = _arrival_spot(destination, door, i)
		a.pos = spot
		a.anchor = spot
		var was_free: bool = a.duty.role == "general" and (a.order == "Idle" or a.duty.get("automatic", false))
		a.order = "Idle" if was_free else "Follow"
		a.activity = "Ready"
		a.job = ""
		Jobs.initialise(a, str(world.survivors[i].duty.role))
		destination.survivors.append(a)


## Where the `index`th traveller stands on arrival: in a row beside the door, a step behind it, on ground a
## person can walk to. Doors on a map's edge (the office bridge, the works' service road) would otherwise put the
## row past the edge, where a traveller who arrived down could never be reached.
static func _arrival_spot(destination: RefCounted, door: Vector2, index: int) -> Vector2:
	var along: float = ARRIVAL_SPACING * float(index + 1)
	for back: float in [ARRIVAL_SPACING, 0.0, -ARRIVAL_SPACING, -ARRIVAL_SPACING * 2.0]:
		var spot: Vector2 = door + Vector2(along, back)
		if destination.routes == null or destination.routes.walkable(spot):
			return spot
	return door


## A van parked near the door the team leaves by, with no repair under way, comes along and is parked beside the
## arrival door with its hull as it was. Returns whether it came (the area left behind then has no van).
static func _bring_van(world: RefCounted, destination: RefCounted) -> bool:
	var van: Dictionary = world.vehicle
	if not bool(van.present) or bool(van.driving) or VanRepair.pending(world) or bool(destination.vehicle.present):
		return false
	if Vehicle.pos(world).distance_to(world.player.pos) > VAN_FOLLOW_RANGE:
		return false
	var door: Vector2 = destination.player.pos
	var heading: float = float(van.heading)
	for offset: Vector2 in [Vector2(0, -90), Vector2(0, 90), Vector2(-120, 0), Vector2(120, 0), Vector2(-120, -90), Vector2(120, -90), Vector2(-120, 90), Vector2(120, 90), Vector2(0, -180), Vector2(0, 180)]:
		var at: Vector2 = door + offset
		for angle: float in [heading, 0.0, PI / 2.0]:
			if Vehicle.fits(destination, at, angle):
				destination.vehicle = Vehicle.initial({})
				destination.vehicle.present = true
				destination.vehicle.x = at.x
				destination.vehicle.y = at.y
				destination.vehicle.heading = angle
				destination.vehicle.hull = float(van.hull)
				destination.note("The van came with you; it is parked by the way in.")
				return true
	world.note("There was no room to park the van on the other side; it stays here.")
	return false
