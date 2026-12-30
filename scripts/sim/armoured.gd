extends RefCounted
## A slow, committed contact strike gives the Armoured a readable flank window.
const Equipment = preload("res://scripts/sim/equipment.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")


static func initial() -> Dictionary:
	return {"phase": "idle", "left": 0.0, "target": ""}


## True while this kind owns its approach or committed wind-up.
static func step(world: RefCounted, z: Dictionary, target: Dictionary, dt: float) -> bool:
	if z.get("kind") != "armoured":
		return false
	if not z.has("armoured"):
		z.armoured = initial()
	var state: Dictionary = z.armoured
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	if state.phase == "windup":
		_windup(world, z, state, config, dt)
		return true
	if target.is_empty() or float(z.cooldown) > 0 or Vehicle.occupant(world, target):
		return false
	if z.pos.distance_to(target.pos) >= 29.0 or not world.routes.line_clear(z.pos, target.pos):
		return false
	state.phase = "windup"
	state.left = float(config.attack_windup)
	state.target = str(target.id)
	_windup(world, z, state, config, dt)
	return true


static func _windup(world: RefCounted, z: Dictionary, state: Dictionary, config: Dictionary, dt: float) -> void:
	var active_dt: float = minf(maxf(0.0, dt), float(state.left))
	var target: Dictionary = _person(world, str(state.target))
	if not target.is_empty() and float(target.hp) > 0:
		z.facing = _turn_toward(z.facing, z.pos.direction_to(target.pos), float(config.attack_turn_speed), active_dt)
	state.left = maxf(0.0, float(state.left) - maxf(0.0, dt))
	if float(state.left) > 0.000001:
		return
	state.left = 0.0
	if not target.is_empty() and float(target.hp) > 0 and z.pos.distance_to(target.pos) < 29.0 and world.routes.line_clear(z.pos, target.pos) and not Vehicle.occupant(world, target):
		var damage: float = Equipment.incoming_damage(world, target, z.pos, ZombieTypes.stat(world.catalog, z, "damage"))
		target.hp = maxf(0.0, float(target.hp) - damage)
		target.flash = 0.18
	z.cooldown = float(config.cooldown)
	state.phase = "idle"
	state.target = ""


static func _person(world: RefCounted, id: String) -> Dictionary:
	if str(world.player.id) == id:
		return world.player
	for survivor: Dictionary in world.survivors:
		if str(survivor.id) == id:
			return survivor
	return {}


static func _turn_toward(current: Vector2, direction: Vector2, degrees_per_second: float, dt: float) -> Vector2:
	var target: Vector2 = direction.normalized()
	var facing: Vector2 = current.normalized()
	if target.is_zero_approx() or facing.is_zero_approx():
		return facing if not facing.is_zero_approx() else target
	var limit: float = deg_to_rad(degrees_per_second) * dt
	return facing.rotated(clampf(facing.angle_to(target), -limit, limit)).normalized()
