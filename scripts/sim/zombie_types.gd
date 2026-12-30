extends RefCounted
## Zombie kinds are data (`data/zombies.json`). An actor without a `kind` is the default type.


static func kind(catalog: Dictionary, z: Dictionary) -> Dictionary:
	var types: Dictionary = catalog.zombies.types
	return types[z.get("kind", catalog.zombies.default)]


## True for kinds with a telegraphed charge (`lunge_*` in their data): Runner and the boss.
static func charges(catalog: Dictionary, z: Dictionary) -> bool:
	return kind(catalog, z).has("lunge_range")


static func stat(catalog: Dictionary, z: Dictionary, key: String) -> float:
	return float(kind(catalog, z)[key])


static func type_name(catalog: Dictionary, type_id: String = "") -> String:
	return str(catalog.zombies.types[type_id if type_id != "" else catalog.zombies.default].name)


## Full health of this particular zombie, for meters and save checks.
static func full_health(catalog: Dictionary, z: Dictionary) -> float:
	return stat(catalog, z, "health")


## Starting health of a new zombie of the default kind or the named one.
static func health(catalog: Dictionary, type_id: String = "") -> float:
	return float(catalog.zombies.types[type_id if type_id != "" else catalog.zombies.default].health)


static func max_health(catalog: Dictionary) -> float:
	var best: float = 0.0
	for type_data: Dictionary in catalog.zombies.types.values():
		best = maxf(best, float(type_data.health))
	return best


## Apply the Armoured's frontal plate after the attacker's recovery multiplier.
static func received_damage(catalog: Dictionary, z: Dictionary, source: Vector2, damage: float, weapon_id: String = "") -> float:
	if z.get("kind") != "armoured":
		return damage
	var config: Dictionary = kind(catalog, z)
	if weapon_id in config.get("plate_bypass_weapons", []):
		return damage
	var toward_source: Vector2 = z.pos.direction_to(source)
	var facing: Vector2 = z.get("facing", Vector2.DOWN).normalized()
	if toward_source.is_zero_approx() or facing.is_zero_approx():
		return damage
	var half_arc: float = deg_to_rad(float(config.plate_arc_degrees) * 0.5)
	if facing.dot(toward_source) >= cos(half_arc) - 0.000001:
		return damage * float(config.plate_damage_multiplier)
	return damage


## Rotate the Armoured gradually while it pursues, leaving a real window to hit its side.
static func facing_toward(catalog: Dictionary, z: Dictionary, direction: Vector2, dt: float) -> Vector2:
	var target: Vector2 = direction.normalized()
	if target.is_zero_approx() or z.get("kind") != "armoured":
		return target
	var current: Vector2 = z.get("facing", Vector2.DOWN).normalized()
	if current.is_zero_approx():
		return target
	var turn: float = deg_to_rad(float(kind(catalog, z).turn_speed)) * dt
	return current.rotated(clampf(current.angle_to(target), -turn, turn)).normalized()
