extends RefCounted
## An authored emergency bell that gives the player a short, deliberate distraction.
const Acoustics = preload("res://scripts/sim/noise.gd")
const Routes = preload("res://scripts/sim/routes.gd")


static func initial() -> Dictionary:
	return {"ready_at": 0.0}


static func point(world: RefCounted) -> Vector2:
	return Routes.point(world.catalog.town.emergency_bell.pos)


static func available(world: RefCounted) -> bool:
	return world.catalog.town.has("emergency_bell")


static func nearby(world: RefCounted) -> bool:
	if not available(world) or float(world.player.hp) <= 0:
		return false
	return world.player.pos.distance_to(point(world)) <= float(world.catalog.town.emergency_bell.interaction_radius)


static func cooldown_left(world: RefCounted) -> float:
	return maxf(0.0, float(world.emergency_bell.get("ready_at", 0.0)) - world.elapsed)


static func context(world: RefCounted) -> String:
	if not nearby(world):
		return ""
	var left: float = cooldown_left(world)
	if left > 0:
		return "Emergency bell cooling down · %ds" % ceili(left)
	return "E Ring emergency bell"


static func press(world: RefCounted) -> bool:
	if not nearby(world):
		return false
	var left: float = cooldown_left(world)
	if left > 0:
		world.note("Emergency bell cooling down · %ds." % ceili(left))
		return true
	var config: Dictionary = world.catalog.town.emergency_bell
	Acoustics.emit(world, "roundabout_bell", "bell", point(world))
	world.emergency_bell.ready_at = world.elapsed + float(config.cooldown_seconds)
	world.note("The roundabout bell rings. Nearby zombies converge on the plaza.")
	return true
