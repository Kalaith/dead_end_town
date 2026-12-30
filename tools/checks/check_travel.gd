extends "res://addons/hatchery/testing/check_module.gd"
## Travel check: leaving needs the boss dead and a confirmation, people, gear and capped stock travel, the area left is
## frozen whole, and the same exit brings the player back. The second area is the real office district.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_travel
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const AreaTravel = preload("res://scripts/core/area_travel.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Roster = preload("res://scripts/sim/roster.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")
const VanRepair = preload("res://scripts/sim/van_repair.gd")
const WorkOrders = preload("res://scripts/sim/work_orders.gd")
const WorkRecipes = preload("res://scripts/sim/work_recipes.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_travel():
	var data: Dictionary = Catalog.read()
	var annex: Dictionary = Catalog.read("office")
	var saves := SaveState.new(data, "user://check_travel.json")
	var world := World.new(data)
	_expect("the destination is the next area in order", Boss.destination(data) == "office" and Boss.destination(annex) == "industrial")
	world.player.pos = Boss.exit_rect(data).get_center()
	world.interact()
	_expect("the baboon blocks the exit while it lives", world.travel_requested == "" and world.exit_pending == 0.0)
	Boss.find(world).hp = 0.0
	world.step(0.1)
	world.materials = 100
	world.food = 5
	world.medicine = 45
	world.firearms.bullets = 70
	world.interact()
	_expect("the first press only asks", world.travel_requested == "" and world.exit_pending > 0.0 and world.context().contains("confirm"))
	var preview: String = world.messages.back()
	_expect("the exit lists only the supplies over the cap", preview.contains("60 materials") and preview.contains("5 medicine") and preview.contains("30 bullets") and not preview.contains("5 food"))
	_expect("asking to travel leaves every stock untouched", world.materials == 100 and world.food == 5 and world.medicine == 45 and world.firearms.bullets == 70)
	world.player.pos = Vector2.ZERO
	world.step(0.1)
	_expect("walking away cancels without changing stock", world.exit_pending == 0.0 and world.materials == 100 and world.food == 5 and world.medicine == 45 and world.firearms.bullets == 70)
	world.player.pos = Boss.exit_rect(data).get_center()
	world.interact()
	world.step(Boss.CONFIRM_SECONDS + 1.0)
	_expect("the question lapses without changing stock", world.exit_pending == 0.0 and world.materials == 100 and world.food == 5 and world.medicine == 45 and world.firearms.bullets == 70)
	world.interact()
	world.interact()
	_expect("a second press confirms without spending stock yet", world.travel_requested == "office" and world.materials == 100 and world.food == 5 and world.medicine == 45 and world.firearms.bullets == 70)
	world.properties.residence.looted = true
	world.firearms.owned = true
	world.properties.garage.looted = true
	world.equipment.crowbar = "you"
	var team: int = world.survivors.size()
	world.properties.library.looted = true
	Roster.recruit(world, "paige")
	world.rescue_intro = ""
	team = world.survivors.size()
	var arrived: RefCounted = AreaTravel.travel(world, saves, annex)
	_expect("travel produces the new area", arrived != null and arrived.area == "office")
	_expect("every traveller arrives on walkable ground", arrived.survivors.all(func(a: Dictionary) -> bool: return arrived.routes.walkable(a.pos)))
	_expect("the team and gear come along", arrived.survivors.size() == team and arrived.equipment.crowbar == "you" and "crowbar" in arrived.unlocks and arrived.firearms.owned)
	var cap: int = int(data.balance.area_carry_cap)
	var new_office: RefCounted = World.new(annex)
	_expect("only capped stock arrives in the new area", arrived.materials == new_office.materials + cap and arrived.food == new_office.food + 5 and arrived.medicine == new_office.medicine + cap and arrived.firearms.bullets == new_office.firearms.bullets + cap)
	_expect("the area keeps exactly each stock's over-cap remainder", arrived.frozen.has("suburb") and arrived.frozen.suburb.materials == 60 and arrived.frozen.suburb.food == 0 and arrived.frozen.suburb.medicine == 5 and arrived.frozen.suburb.firearms.bullets == 30)
	var transfer: Dictionary = AreaTravel.stock_transfer(world)
	_expect("the preview uses the same amounts that travel stores", Boss.stored(arrived.frozen.suburb) == Boss.stored(transfer.left))
	_expect("the way back names the stores waiting", Boss.waiting(arrived).contains("60 materials"))
	_expect("arrival says what was left behind", arrived.messages.any(func(m: String) -> bool: return m.begins_with("Left behind in")))
	arrived.interact()
	var return_preview: String = arrived.messages.back()
	_expect("the entrance previews stock left on the return trip", return_preview.contains("18 materials") and not return_preview.contains("food") and not return_preview.contains("medicine") and not return_preview.contains("bullets"))
	var return_stock: Array[int] = [arrived.materials, arrived.food, arrived.medicine, arrived.firearms.bullets]
	arrived.player.pos = Vector2(1200, 1100)
	arrived.step(0.1)
	_expect("canceling the return confirmation changes no stock", arrived.exit_pending == 0.0 and arrived.materials == return_stock[0] and arrived.food == return_stock[1] and arrived.medicine == return_stock[2] and arrived.firearms.bullets == return_stock[3])
	var annex_saves := SaveState.new(annex, "user://check_travel.json")
	_expect("the new area saves and loads", annex_saves.restore(JSON.parse_string(JSON.stringify(annex_saves.snapshot(arrived)))) != null)
	_round_trip(data, annex)
	var office: Dictionary = Catalog.read("office")
	var industrial: Dictionary = Catalog.read("industrial")
	_van_travel_cases(office, industrial)
	_van_travel_cases(industrial, office)
	_van_no_parking(office, industrial)
	return verdict()


## The same confirmation and transfer rules apply at a boss exit and the return entrance.
func _van_travel_cases(source_data: Dictionary, destination_data: Dictionary) -> void:
	for state: String in ["nearby", "distant", "repairing"]:
		var source := World.new(source_data)
		if not bool(source.vehicle.present):
			source.vehicle = Vehicle.initial(Catalog.read("office"))
		if Boss.configured(source_data):
			Boss.find(source).hp = 0.0
		var returning: bool = Boss.origin(source_data) == str(destination_data.area.id)
		var threshold: Vector2 = Routes.rectangle(source_data.entrance.rect).get_center() if returning else Boss.exit_rect(source_data).get_center()
		source.player.pos = threshold
		var gap: float = 180.0 if state != "distant" else 600.0
		source.vehicle.x = threshold.x + gap
		source.vehicle.y = threshold.y
		if state == "repairing":
			source.vehicle.hull = float(source.catalog.vehicle.hull) - 1.0
			source.materials = maxi(source.materials, int(source.catalog.vehicle.repair_materials))
			var recipe: Dictionary = WorkRecipes.recipe(source.catalog, "van_repair")
			var approved: bool = WorkOrders.approve(source, VanRepair.SOCKET, VanRepair.SOCKET, recipe, VanRepair.stand(source))
			source.vehicle.repair_paid = approved
			_expect("%s repair case has an active repair order" % source.area, approved and VanRepair.pending(source))
		if destination_data.area.id == "office":
			var empty_office := World.new(destination_data)
			empty_office.vehicle.present = false
			var office_saves := SaveState.new(destination_data, "user://check_travel.json")
			source.frozen.office = office_saves.snapshot(empty_office)
		source.interact()
		var confirmation: String = source.messages.back()
		var expected: String = "parked nearby" if state == "nearby" else ("too far away" if state == "distant" else "being repaired")
		_expect("%s departure explains the %s van" % [source.area, state], confirmation.contains(expected))
		if state == "distant":
			_expect("%s distance warning says how to bring it" % source.area, confirmation.contains("within 320 px"))
		elif state == "repairing":
			_expect("%s repair warning says how to bring it" % source.area, confirmation.contains("Finish or cancel") and confirmation.contains("within 320 px"))
		source.interact()
		_expect("%s confirmation commits the expected direction" % source.area, source.travel_requested == str(destination_data.area.id))
		var source_saves := SaveState.new(source_data, "user://check_travel.json")
		var arrived: RefCounted = AreaTravel.travel(source, source_saves, destination_data)
		var should_follow: bool = state == "nearby"
		var stayed_in_source: bool = bool(arrived.frozen[source_data.area.id].vehicle.present)
		_expect("%s %s van follow result" % [source.area, state], arrived.vehicle.present == should_follow and stayed_in_source != should_follow)


func _van_no_parking(source_data: Dictionary, destination_data: Dictionary) -> void:
	var source := World.new(source_data)
	Boss.find(source).hp = 0.0
	var exit: Vector2 = Boss.exit_rect(source_data).get_center()
	source.player.pos = exit
	source.vehicle.x = exit.x + 180.0
	source.vehicle.y = exit.y
	var blocked_data: Dictionary = destination_data.duplicate(true)
	blocked_data.vehicle.half_length = 10000
	source.interact()
	source.interact()
	var saves := SaveState.new(source_data, "user://check_travel.json")
	var arrived: RefCounted = AreaTravel.travel(source, saves, blocked_data)
	var arrival_index: int = arrived.messages.find("%s / Arrived. Your team came with you." % str(blocked_data.area.name))
	var parking_index: int = arrived.messages.find("There was no room to park the van on arrival. It remains in %s." % str(source_data.area.name))
	_expect("failed arrival parking leaves the van in its original area", not arrived.vehicle.present and bool(arrived.frozen[source_data.area.id].vehicle.present))
	_expect("failed arrival parking is reported after arrival", arrival_index >= 0 and parking_index > arrival_index)


## A clean world goes out and comes back by the same exit; nothing about the first area is lost.
func _round_trip(data: Dictionary, annex: Dictionary) -> void:
	var saves := SaveState.new(data, "user://check_travel.json")
	var annex_saves := SaveState.new(annex, "user://check_travel.json")
	var world := World.new(data)
	Boss.find(world).hp = 0.0
	world.materials = 55
	var out: RefCounted = AreaTravel.travel(world, saves, annex)
	var back: RefCounted = AreaTravel.travel(out, annex_saves, data)
	_expect("the exit leads back to the frozen area", back != null and back.area == "suburb" and back.frozen.has("office") and not back.frozen.has("suburb"))
	_expect("the first area is as it was left", back != null and Boss.defeated(back) and back.materials == 55 and back.survivors.size() == world.survivors.size())
	_expect("the player arrives at the exit they used", back != null and Boss.at_exit(back))
	# Time spent in the second area counts as time away from the first: a finished garden grows food meanwhile.
	var w2 := World.new(data)
	Boss.find(w2).hp = 0.0
	w2.garden_started = true
	w2.garden_done = true
	w2.garden_progress = float(data.balance.work_seconds)
	w2.properties.garden.looted = true
	w2.properties.garden.claimed_once = true
	w2.properties.garden.claimed = true
	w2.food = 0
	var away: RefCounted = AreaTravel.travel(w2, saves, annex)
	away.elapsed = 900.0
	var carried_food: int = away.food
	var home: RefCounted = AreaTravel.travel(away, annex_saves, data)
	_expect("a garden grows food while you are away (%d)" % (home.food if home != null else -1), home != null and home.food == carried_food + 10)
	var w3 := World.new(data)
	Boss.find(w3).hp = 0.0
	w3.clinic.started = true
	w3.clinic.done = true
	w3.clinic.progress = float(data.balance.clinic_seconds)
	w3.properties.clinic.looted = true
	w3.properties.clinic.claimed_once = true
	w3.properties.clinic.claimed = true
	Roster.recruit(w3, "june")
	w3.rescue_intro = ""
	w3.medicine = 0
	var gone: RefCounted = AreaTravel.travel(w3, saves, annex)
	gone.elapsed = 960.0
	var carried_medicine: int = gone.medicine
	var back3: RefCounted = AreaTravel.travel(gone, annex_saves, data)
	_expect("a clinic makes medicine while you are away (%d)" % (back3.medicine if back3 != null else -1), back3 != null and back3.medicine == carried_medicine + 4)
	var w4 := World.new(data)
	Boss.find(w4).hp = 0.0
	w4.properties.home.gate_hp = float(data.balance.gate_health)
	w4.properties.home.open = false
	var gone4: RefCounted = AreaTravel.travel(w4, saves, annex)
	gone4.elapsed = 700.0
	var back4: RefCounted = AreaTravel.travel(gone4, annex_saves, data)
	_expect("a long absence batters the shut home gate (%d)" % (int(back4.properties.home.gate_hp) if back4 != null else -1), back4 != null and float(back4.properties.home.gate_hp) == floorf(float(data.balance.gate_health) * 0.6))
	var gone5: RefCounted = AreaTravel.travel(World.new(data), saves, annex)
	gone5.elapsed = 100.0
	var back5: RefCounted = AreaTravel.travel(gone5, annex_saves, data)
	_expect("a short absence leaves the gate alone", back5 != null and float(back5.properties.home.gate_hp) == float(World.new(data).properties.home.gate_hp))
	_expect("the ending counts time and falls from every area", AreaTravel.played(home) >= 900.0 and AreaTravel.downs(home) == 0)



func _expect(label: String, ok: bool) -> void:
	_check(label, ok)
