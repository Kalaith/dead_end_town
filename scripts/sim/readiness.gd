extends RefCounted
## Advisory only: describes how prepared the community is for leaving. It never blocks anything.
const Roadworks = preload("res://scripts/sim/roadworks.gd")


static func summary(world: RefCounted) -> String:
	var lines: PackedStringArray = []
	lines.append("Food %d (a shared meal costs %d)" % [world.food, 1 + world.survivors.size()])
	lines.append("Medicine %d" % world.medicine)
	lines.append("Bullets %d" % int(world.firearms.bullets) if world.firearms.owned else "No firearm yet")
	lines.append(_perimeter(world))
	lines.append(_defenders(world))
	lines.append(_community(world))
	var alert: String = _perimeter_alert(world)
	if not alert.is_empty():
		lines.append(alert)
	return "\n".join(lines)


static func _perimeter(world: RefCounted) -> String:
	var standing: int = 0
	var weak: int = 0
	for d: Dictionary in world.catalog.barricades:
		var state: Dictionary = world.roadworks[d.id]
		if Roadworks.active(state):
			standing += 1
			if float(state.hp) < float(world.balance.barricade_health) * 0.5:
				weak += 1
	return "Barricades %d of %d standing%s" % [standing, world.catalog.barricades.size(), ", %d damaged" % weak if weak > 0 else ""]


static func _defenders(world: RefCounted) -> String:
	var ready: int = 0
	var down: int = 0
	for a: Dictionary in world.survivors:
		if a.id == "ellis":
			continue
		if float(a.hp) > 0:
			ready += 1
		else:
			down += 1
	return "Defenders %d ready · %d down · player %s" % [ready, down, "down" if float(world.player.hp) <= 0 else "fit"]


static func _community(world: RefCounted) -> String:
	var has_ellis: bool = false
	for a: Dictionary in world.survivors:
		if a.id == "ellis":
			has_ellis = true
			break
	var suffix: String = "s" if world.survivors.size() != 1 else ""
	var ellis_note: String = " · Ellis included" if has_ellis else ""
	return "Community %d survivor%s%s" % [world.survivors.size(), suffix, ellis_note]


static func _perimeter_alert(world: RefCounted) -> String:
	var urgent: PackedStringArray = []
	var damaged: PackedStringArray = []
	var home: Dictionary = world.properties.home
	if float(home.gate_hp) <= 0:
		urgent.append("Home gate broken")
	elif _badly_damaged(float(home.gate_hp), float(world.balance.gate_health)):
		damaged.append("Home gate (%d%%)" % _health_percent(float(home.gate_hp), float(world.balance.gate_health)))
	for p: Dictionary in world.catalog.properties:
		if p.id == "home":
			continue
		var state: Dictionary = world.properties[p.id]
		if not state.claimed or state.open:
			continue
		if _badly_damaged(float(state.gate_hp), float(world.balance.gate_health)):
			damaged.append("%s gate (%d%%)" % [p.name, _health_percent(float(state.gate_hp), float(world.balance.gate_health))])
	for d: Dictionary in world.catalog.passages:
		var state: Dictionary = world.passages[d.id]
		if not state.done or state.open or not _held(world, d.requires):
			continue
		if _badly_damaged(float(state.hp), float(world.balance.gate_health)):
			damaged.append("%s (%d%%)" % [d.name, _health_percent(float(state.hp), float(world.balance.gate_health))])
	for d: Dictionary in world.catalog.barricades:
		var state: Dictionary = world.roadworks[d.id]
		if not Roadworks.active(state) or not Roadworks.unlocked(world, d):
			continue
		if _badly_damaged(float(state.hp), float(world.balance.barricade_health)):
			damaged.append("%s (%d%%)" % [d.name, _health_percent(float(state.hp), float(world.balance.barricade_health))])
	if not damaged.is_empty():
		var shown: PackedStringArray = []
		for index: int in range(mini(3, damaged.size())):
			shown.append(damaged[index])
		var extra: String = " · +%d more" % (damaged.size() - shown.size()) if damaged.size() > shown.size() else ""
		urgent.append("Badly damaged: %s%s" % [", ".join(shown), extra])
	return "Perimeter alert: %s" % " · ".join(urgent) if not urgent.is_empty() else ""


static func _held(world: RefCounted, ids: Array) -> bool:
	for id: String in ids:
		if not world.properties.has(id) or not world.properties[id].claimed or not world.connected(id):
			return false
	return true


static func _badly_damaged(hp: float, maximum: float) -> bool:
	return hp > 0.0 and hp <= maximum * 0.5


static func _health_percent(hp: float, maximum: float) -> int:
	return int(roundi(hp / maximum * 100.0))
