extends RefCounted
## One shared decision for whether the utility van can follow a departure.
const Catalog = preload("res://scripts/core/catalog.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")
const VanRepair = preload("res://scripts/sim/van_repair.gd")
const FOLLOW_RANGE: float = 320.0


static func condition(world: RefCounted, destination_has_van: bool) -> String:
	if not bool(world.vehicle.present):
		return "absent"
	if bool(world.vehicle.driving):
		return "driving"
	if VanRepair.pending(world):
		return "repairing"
	if Vehicle.pos(world).distance_to(world.player.pos) > FOLLOW_RANGE:
		return "distant"
	if destination_has_van:
		return "destination_occupied"
	return "ready"


static func preview(world: RefCounted, destination_id: String) -> String:
	if not bool(world.vehicle.present):
		return ""
	var source_condition: String = condition(world, false)
	if source_condition != "ready":
		return _message(source_condition)
	return _message("destination_occupied" if _destination_has_van(world, destination_id) else "ready")


static func _message(status: String) -> String:
	match status:
		"absent":
			return ""
		"driving":
			return "The van is still in use. Stop and get out, then leave it within 320 px of you to bring it."
		"repairing":
			return "The van is being repaired and will stay here. Finish or cancel the repair, then bring it within 320 px of you before leaving."
		"distant":
			return "The van is too far away to follow. Drive it within 320 px of you before leaving."
		"destination_occupied":
			return "The other area already has a van, so this one will stay here."
		_:
			return "The van is parked nearby and can come with you if there is room at the other end."


static func _destination_has_van(world: RefCounted, destination_id: String) -> bool:
	if world.frozen.has(destination_id):
		var record: Variant = world.frozen[destination_id]
		return record is Dictionary and record.get("vehicle") is Dictionary and bool(record.vehicle.get("present", false))
	var destination: Dictionary = Catalog.read(destination_id)
	return destination.has("vehicle_bay")
