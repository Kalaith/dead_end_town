extends RefCounted
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const Boss = preload("res://scripts/sim/boss.gd")


## The lots this area asks the player to hold, from the area's own `objective.reclaim` list.
static func core(world: RefCounted) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for p: Dictionary in world.catalog.properties:
		if p.id in world.catalog.objective.reclaim:
			found.append(p)
	return found


static func _wants(world: RefCounted, kind: String) -> bool:
	return core(world).any(func(p: Dictionary) -> bool: return p.facility == kind)


static func _known(world: RefCounted, p: Dictionary) -> bool:
	return world.seen.has(p.id) or bool(world.properties[p.id].looted)


static func _property_name(p: Dictionary) -> String:
	var name: String = str(p.name).strip_edges()
	var divider: int = name.find(" / ")
	if divider >= 0:
		name = name.substr(divider + 3).strip_edges()
	return name.capitalize()


static func _boss_name(world: RefCounted) -> String:
	if not Boss.configured(world.catalog):
		return "the next threat"
	return "the " + ZombieTypes.type_name(world.catalog, str(world.catalog.boss.kind)).to_lower()


static func _unsecured_prompt(world: RefCounted, p: Dictionary) -> String:
	var name: String = _property_name(p)
	if p.has("search"):
		if world.properties[p.id].looted:
			return "Secure %s at its cleared porch with E." % name
		return "Search %s at its cleared porch with E, then secure it." % name
	return "Secure %s at its cleared porch with E." % name


static func _occupied_prompt(world: RefCounted, p: Dictionary) -> String:
	var name: String = _property_name(p)
	if world.properties[p.id].claimed:
		return "Clear the occupied yard at %s." % name
	if p.has("search") and not world.properties[p.id].looted:
		return "Clear %s, then search its porch with E and secure it." % name
	return "Clear %s, then secure it at its porch with E." % name


static func _connection_prompt(p: Dictionary) -> String:
	return "Connect %s to home with a fenced passage and defended crossing." % _property_name(p)


static func readiness(world: RefCounted) -> String:
	var lots: Array[Dictionary] = core(world)
	for p: Dictionary in lots:
		if world.remaining(p.id) > 0 and _known(world, p):
			return _occupied_prompt(world, p)
	for p: Dictionary in lots:
		if world.remaining(p.id) > 0:
			return "Clear occupied required yards before facing %s." % _boss_name(world)
	for p: Dictionary in lots:
		if not world.properties[p.id].claimed and _known(world, p):
			return _unsecured_prompt(world, p)
	for p: Dictionary in lots:
		if not world.properties[p.id].claimed:
			return "Reclaim all %d required properties. Search cleared porches with E." % lots.size()
	for p: Dictionary in lots:
		if not world.safe_connected(p.id) and _known(world, p):
			return _connection_prompt(p)
	for p: Dictionary in lots:
		if not world.safe_connected(p.id):
			return "Connect every required yard to home through fenced passages and defended crossings."
	if _wants(world, "garden") and not world.garden_done:
		return "Finish the garden beds with R or an assigned worker."
	if _wants(world, "garden") and int(world.provisions.harvested) < int(world.catalog.slice.harvest_food):
		return "Tend the connected garden and deliver %d food (%d delivered)." % [int(world.catalog.slice.harvest_food), int(world.provisions.harvested)]
	if _wants(world, "garage") and not world.workshop.armour_done:
		return "Restore the workshop and its recovered equipment cache."
	if _wants(world, "garage") and (world.equipment.iron.is_empty() or world.equipment.shield.is_empty() or (world.equipment.sword.is_empty() and world.equipment.crowbar.is_empty())):
		return "Use F at the workshop to deploy a recovered weapon, iron armour and a shield."
	if float(world.player.hp) <= 0:
		return "Recover the player."
	for a: Dictionary in world.survivors:
		if float(a.hp) <= 0:
			return "Recover the downed team at home before facing %s." % _boss_name(world)
	if world.provisions.hungry or world.food < 1 + world.survivors.size():
		return "Keep enough food for one shared meal and resolve any shortage."
	return ""


static func next(world: RefCounted) -> String:
	if Boss.configured(world.catalog) and Boss.defeated(world):
		return "The %s is down. Take the %s when ready." % [ZombieTypes.type_name(world.catalog, str(world.catalog.boss.kind)).to_lower(), str(world.catalog.exit.name).to_lower()]
	var lots: Array[Dictionary] = core(world)
	for p: Dictionary in lots:
		if world.remaining(p.id) > 0 and _known(world, p):
			return _occupied_prompt(world, p)
	for p: Dictionary in lots:
		if world.remaining(p.id) > 0:
			return "Clear occupied required yards before facing %s." % _boss_name(world)
	for p: Dictionary in lots:
		if not world.properties[p.id].claimed and _known(world, p):
			return _unsecured_prompt(world, p)
	for p: Dictionary in lots:
		if not world.properties[p.id].claimed:
			return "Reclaim all %d required properties. Search cleared porches with E." % lots.size()
	for p: Dictionary in lots:
		if not world.safe_connected(p.id) and _known(world, p):
			return _connection_prompt(p)
	for p: Dictionary in lots:
		if not world.safe_connected(p.id):
			return "Connect every required yard to home through fenced passages and defended crossings."
	if not Boss.configured(world.catalog):
		return "Prepared. See READINESS in pause."
	return "Prepared. When you choose, face %s. See READINESS in pause." % _boss_name(world)
