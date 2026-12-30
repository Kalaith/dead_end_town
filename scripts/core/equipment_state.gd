extends RefCounted
const Rules = preload("res://addons/hatchery/core/data_rules.gd")
const Facility = preload("res://scripts/sim/facility.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")


static func content(data: Dictionary, errors: Array[String]) -> void:
	var rules := Rules.new(errors, "equipment")
	if data.get("balance") is Dictionary:
		rules.number_between(data.balance, "equipment_range", 30, 200)
	if not rules.object(data, "equipment") or not rules.object(data.equipment, "weapons"):
		return
	var weapons: Dictionary = data.equipment.weapons
	if weapons.keys() != ["bat", "crowbar", "sword", "spear"]:
		errors.append("Equipment needs exactly the implemented bat, crowbar, sword and spear.")
	for raw: Variant in weapons.values():
		if not raw is Dictionary:
			errors.append("Weapon must be an object.")
			continue
		var w: Dictionary = raw
		rules.text(w, "name")
		for key: String in ["damage", "reach", "cooldown", "knockback"]:
			rules.number_between(w, key, 0.01, 200)
		rules.number_between(w, "cone", -1, 0.99)
		if not Rules.integer_in(w.get("targets"), 1, 2):
			errors.append("Weapons support one or two targets.")
	if not rules.object(data.equipment, "protection"):
		return
	var protection: Dictionary = data.equipment.protection
	if protection.size() != 1 or not protection.has("station_riot") or not protection.station_riot is Dictionary:
		errors.append("Protection needs the implemented Security Office riot vest.")
		return
	var vest: Dictionary = protection.station_riot
	rules.text(vest, "name")
	rules.number_between(vest, "damage_multiplier", 0.01, 1.0)
	rules.number_between(vest, "speed_multiplier", 0.01, 1.0)


static func valid(data: Dictionary, catalog: Dictionary) -> bool:
	if not data.get("unlocks") is Array:
		return false
	for item: Variant in data.unlocks:
		if not item is String or item not in Equipment.UNLOCKABLE:
			return false
	if not data.get("equipment") is Dictionary or data.equipment.size() != 7:
		return false
	var wearers: Array[String] = ["", "you"]
	for a: Dictionary in data.survivors:
		wearers.append(a.id)
	for id: String in ["crowbar", "sword", "iron", "station_riot", "shield", "spear", "field_bag"]:
		if not data.equipment.get(id) is String or not wearers.has(data.equipment[id]):
			return false
		if not data.equipment[id].is_empty() and id not in data.unlocks and not (Facility.saved(data, catalog, "clinic").looted if id == "field_bag" else Facility.saved(data, catalog, "hardware").looted if id == "spear" else Facility.saved(data, catalog, "munitions").looted if id == "station_riot" else Facility.saved(data, catalog, "garage").looted if id == "crowbar" else data.workshop.armour_done):
			return false
	var weapons: Array[String] = []
	for id: String in ["crowbar", "sword", "spear"]:
		if not data.equipment[id].is_empty():
			if data.equipment[id] == "ellis" or data.equipment[id] in weapons:
				return false
			weapons.append(data.equipment[id])
	var body_wearers: Array[String] = []
	for id: String in ["iron", "station_riot"]:
		if not data.equipment[id].is_empty():
			if data.equipment[id] in body_wearers:
				return false
			body_wearers.append(data.equipment[id])
	if not data.equipment.spear.is_empty() and data.equipment.spear in [data.equipment.shield, data.equipment.field_bag]:
		return false
	if not data.equipment.field_bag.is_empty() and data.equipment.field_bag == data.equipment.shield:
		return false
	return data.workshop.equipped == (data.equipment.iron == "paige" and data.equipment.shield == "paige")
