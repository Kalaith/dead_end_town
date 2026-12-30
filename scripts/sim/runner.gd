extends RefCounted
## A committed, collision-stopped lunge. Numeric intent is directly JSON safe.
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const Repairs = preload("res://scripts/sim/repairs.gd")
const Roadworks = preload("res://scripts/sim/roadworks.gd")
const Raiding = preload("res://scripts/sim/raiding.gd")


static func initial() -> Dictionary:
	return {"phase": "idle", "left": 0.0, "distance": 0.0, "dx": 0.0, "dy": 1.0, "retry": 0.0, "brace_extended": false}


static func recovery_damage_multiplier(z: Dictionary) -> float:
	return 1.5 if z.get("kind") == "breaker" and z.get("runner", {}).get("phase") == "recover" else 1.0


## Apply the ordinary stagger unless this is the Breaker's one qualifying brace extension.
static func hit(world: RefCounted, z: Dictionary, damage: float) -> void:
	if not z.has("runner") or not ZombieTypes.charges(world.catalog, z):
		return
	var state: Dictionary = z.runner
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	if z.get("kind") == "breaker" and state.phase == "tell" and damage >= float(config.lunge_brace_hit_threshold) and not bool(state.get("brace_extended", false)):
		state.left += float(config.lunge_brace_extension)
		state.brace_extended = true
		return
	interrupt(world, z)


static func interrupt(world: RefCounted, z: Dictionary) -> void:
	if not z.has("runner"):
		return
	if ZombieTypes.charges(world.catalog, z) and z.runner.phase in ["tell", "dash"] and not bool(ZombieTypes.kind(world.catalog, z).get("uninterruptible", false)):
		_recover(world, z)


static func _recover(world: RefCounted, z: Dictionary) -> void:
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	z.runner.phase = "recover"
	z.runner.left = float(config.lunge_recovery)
	z.runner.distance = 0.0
	z.runner.retry = float(config.lunge_cooldown)
	z.cooldown = maxf(float(z.cooldown), float(config.cooldown))


## True means this fixed step belongs to the special, including its harmless recovery.
static func step(world: RefCounted, z: Dictionary, target: Dictionary, dt: float) -> bool:
	if not ZombieTypes.charges(world.catalog, z):
		return false
	if not z.has("runner"):
		z.runner = initial()
	var state: Dictionary = z.runner
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	state.retry = maxf(0.0, float(state.retry) - dt)
	if state.phase == "recover":
		state.left = maxf(0.0, float(state.left) - dt)
		if float(state.left) <= 0.000001:
			state.left = 0.0
			state.phase = "idle"
		return true
	if state.phase == "tell":
		if bool(config.get("lunge_lock_at_end", false)) and not target.is_empty() and world.routes.line_clear(z.pos, target.pos):
			var aim: Vector2 = z.pos.direction_to(target.pos)
			if not aim.is_zero_approx():
				state.dx = aim.x
				state.dy = aim.y
				z.facing = aim
		state.left = maxf(0.0, float(state.left) - dt)
		if float(state.left) <= 0:
			state.phase = "dash"
			state.distance = float(config.lunge_distance)
		return true
	if state.phase == "dash":
		_dash(world, z, dt)
		return true
	if float(state.retry) <= 0 and float(z.cooldown) <= 0:
		var obstruction: Dictionary = _charge_obstruction(world, z, target, float(config.lunge_range))
		if not obstruction.is_empty():
			var direction: Vector2 = z.pos.direction_to(obstruction.point)
			if direction.is_zero_approx():
				direction = z.facing
			_begin_tell(z, state, direction, float(config.lunge_tell))
			return true
	if not target.is_empty() and float(state.retry) <= 0 and float(z.cooldown) <= 0 and z.pos.distance_to(target.pos) <= float(config.lunge_range) and world.routes.line_clear(z.pos, target.pos):
		var direction: Vector2 = z.pos.direction_to(target.pos)
		if direction.is_zero_approx():
			direction = z.facing
		_begin_tell(z, state, direction, float(config.lunge_tell))
		return true
	return false


static func _charge_obstruction(world: RefCounted, z: Dictionary, target: Dictionary, range: float) -> Dictionary:
	var obstruction: Dictionary = {}
	if not target.is_empty() and target.has("pos"):
		obstruction = Repairs.obstruction_on_route(world, z.pos, target.pos)
	if (obstruction.is_empty() or float(obstruction.distance) > range) and bool(z.get("raid", false)):
		obstruction = Raiding.charge_obstruction(world, z)
	if not obstruction.is_empty() and float(obstruction.distance) <= range:
		return obstruction
	return {}


static func _begin_tell(z: Dictionary, state: Dictionary, direction: Vector2, duration: float) -> void:
	state.dx = direction.x
	state.dy = direction.y
	z.facing = direction
	state.phase = "tell"
	state.left = duration
	state.brace_extended = false


static func _dash(world: RefCounted, z: Dictionary, dt: float) -> void:
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	var state: Dictionary = z.runner
	var direction := Vector2(float(state.dx), float(state.dy))
	var travel: float = minf(float(state.distance), float(config.lunge_speed) * dt)
	# Small straight samples cannot tunnel or slide along a fence like ordinary walking.
	while travel > 0.0001:
		var stride: float = minf(4.0, travel)
		var next: Vector2 = z.pos + direction * stride
		if not world.routes.walkable(next) or not world.routes.line_clear(z.pos, next):
			var obstruction: Dictionary = Repairs.obstruction_on_route(world, z.pos, next)
			if not obstruction.is_empty():
				var target: String = str(obstruction.target)
				var damage: float = float(config.get("lunge_structure_damage", 60.0))
				if target.begins_with("road:"):
					Roadworks.charge_hit(world, target.trim_prefix("road:"), damage)
				else:
					Repairs.charge_hit(world, target, damage)
			_recover(world, z)
			return
		for other: Dictionary in world.zombies:
			if other.id != z.id and float(other.hp) > 0 and next.distance_to(other.pos) < 22:
				_recover(world, z)
				return
		for person: Dictionary in [world.player] + world.survivors:
			if float(person.hp) > 0 and next.distance_to(person.pos) < 29 and world.routes.line_clear(z.pos, person.pos):
				var damage: float = float(config.get("lunge_damage", config.damage))
				if Equipment.protected(world, person):
					damage *= float(world.balance.armour_damage_multiplier)
				if Equipment.shielded(world, person) and person.facing.dot(person.pos.direction_to(z.pos)) > 0.2:
					damage *= float(world.balance.shield_damage_multiplier)
				person.hp = maxf(0.0, float(person.hp) - damage)
				person.flash = 0.18
				_displace_person(world, z, person, direction, float(config.get("lunge_knockback", 0.0)))
				_recover(world, z)
				return
		z.pos = next
		state.distance = maxf(0.0, float(state.distance) - stride)
		travel -= stride
	if float(state.distance) <= 0.0001:
		_recover(world, z)


static func _displace_person(world: RefCounted, source: Dictionary, person: Dictionary, direction: Vector2, distance: float) -> void:
	var remaining: float = maxf(0.0, distance)
	while remaining > 0.0001:
		var stride: float = minf(4.0, remaining)
		var next: Vector2 = person.pos + direction * stride
		if not world.routes.walkable(next) or not world.routes.line_clear(person.pos, next):
			return
		for other: Dictionary in [world.player] + world.survivors:
			if other.id != person.id and float(other.hp) > 0 and next.distance_to(other.pos) < 29:
				return
		for other: Dictionary in world.zombies:
			if other.id != source.id and float(other.hp) > 0 and next.distance_to(other.pos) < 22:
				return
		person.pos = next
		remaining -= stride
