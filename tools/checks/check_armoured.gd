extends "res://addons/hatchery/testing/check_module.gd"
## Armoured encounter, plate arcs, standard attack stats and office-area persistence.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_armoured
const AreaTravel = preload("res://scripts/core/area_travel.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Firearms = preload("res://scripts/sim/firearms.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const Wandering = preload("res://scripts/sim/wandering.gd")
const World = preload("res://scripts/sim/world.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")


func check_armoured():
	var data: Dictionary = Catalog.read("office")
	var config: Dictionary = data.zombies.types.armoured
	var world := World.new(data)
	var armoured: Dictionary = _armoured(world)
	for zombie: Dictionary in world.zombies:
		if zombie != armoured:
			zombie.hp = 0.0
	_check("the Security Office has one named Armoured resident", not armoured.is_empty() and armoured.id == "resident_security_0" and _armoured_count(world) == 1)
	_check("catalogue health, speed, contact damage and recovery are used", float(armoured.hp) == 130.0 and ZombieTypes.stat(data, armoured, "speed") == 40.0 and ZombieTypes.stat(data, armoured, "damage") == 12.0 and ZombieTypes.stat(data, armoured, "cooldown") == 1.4)
	_check("pursuit and committed wind-up turn at their catalogue limits", int(config.turn_speed) == 120 and int(config.attack_turn_speed) == 60 and is_equal_approx(float(config.attack_windup), 0.8) and _windup_turns_gradually(world, armoured))
	_check("the plate's facing turn is gradual", _turns_gradually(world, armoured))
	_check("front melee damage is halved", _melee_damage(world, armoured, Vector2.RIGHT, "bat") == float(data.equipment.weapons.bat.damage) * 0.5)
	var side_damage: float = _melee_damage(world, armoured, Vector2.UP, "bat")
	_check("side melee damage is full (%.1f)" % side_damage, is_equal_approx(side_damage, float(data.equipment.weapons.bat.damage)))
	var rear_damage: float = _melee_damage(world, armoured, Vector2.LEFT, "bat")
	_check("rear melee damage is full (%.1f)" % rear_damage, is_equal_approx(rear_damage, float(data.equipment.weapons.bat.damage)))
	var crowbar_damage: float = _melee_damage(world, armoured, Vector2.RIGHT, "crowbar")
	_check("the crowbar bypasses the frontal plate (%.1f)" % crowbar_damage, is_equal_approx(crowbar_damage, float(data.equipment.weapons.crowbar.damage)))
	_check("frontal pistol damage is halved", is_equal_approx(_pistol_damage(world, armoured, Vector2.RIGHT), float(data.firearm.damage) * 0.5))
	_check("side pistol damage is full", is_equal_approx(_pistol_damage(world, armoured, Vector2.UP), float(data.firearm.damage)))
	_check("rear pistol damage is full", is_equal_approx(_pistol_damage(world, armoured, Vector2.LEFT), float(data.firearm.damage)))
	_check("a visible frontal wind-up deals 12 once and starts its 1.4 second recovery", _contact_attack(world, armoured))
	_check("circling behind during the tell exposes the plate to a full bat hit", _successful_flank(world, armoured))
	_check("a missed committed strike cannot switch to another person", _miss_does_not_retarget(world, armoured))
	var saves := SaveState.new(data, "user://check_armoured.json")
	_check("a saved wind-up restores its facing and remaining time, then hits once", _windup_save_load(world, armoured, saves))
	var migration_world := World.new(data)
	var migration_armoured: Dictionary = _armoured(migration_world)
	var legacy: Dictionary = saves.snapshot(migration_world)
	legacy.schema_version = 46
	legacy.zombies = legacy.zombies.filter(func(z: Dictionary) -> bool: return z.id != migration_armoured.id)
	var migrated_data: Dictionary = saves.migrate(legacy)
	var migrated: RefCounted = saves.restore(migrated_data) if not migrated_data.is_empty() else null
	_check("a previous office save gains the new resident only once (count %d)" % (_armoured_count(migrated) if migrated != null else -1), migrated != null and _armoured_count(migrated) == 1)
	if migrated == null:
		return verdict()
	var saved_zombie: Dictionary = _armoured(migrated)
	saved_zombie.hp = 67.0
	saved_zombie.facing = Vector2.RIGHT
	var loaded: RefCounted = saves.restore(saves.snapshot(migrated))
	_check("saving and loading keep Armoured health and facing", loaded != null and _armoured_count(loaded) == 1 and is_equal_approx(float(_armoured(loaded).hp), 67.0) and _armoured(loaded).facing.is_equal_approx(Vector2.RIGHT))
	if loaded != null:
		var industrial: Dictionary = Catalog.read("industrial")
		_armoured(loaded).hp = 0.0
		var away: RefCounted = AreaTravel.travel(loaded, saves, industrial)
		var industrial_saves := SaveState.new(industrial, "user://check_armoured.json")
		var returned: RefCounted = AreaTravel.travel(away, industrial_saves, data) if away != null else null
		_check("leaving and revisiting keeps the defeated resident dead once", returned != null and _armoured_count(returned) == 1 and is_zero_approx(float(_armoured(returned).hp)))
	return verdict()


func _armoured(world: RefCounted) -> Dictionary:
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "armoured":
			return zombie
	return {}


func _armoured_count(world: RefCounted) -> int:
	var count: int = 0
	for zombie: Dictionary in world.zombies:
		if zombie.get("kind") == "armoured" or zombie.id == "resident_security_0":
			count += 1
	return count


func _turns_gradually(world: RefCounted, zombie: Dictionary) -> bool:
	zombie.facing = Vector2.DOWN
	var start: Vector2 = zombie.pos
	Wandering.advance(world, zombie, start + Vector2.RIGHT * 100.0, 0.1)
	var remaining_turn: float = absf(zombie.facing.angle_to(Vector2.RIGHT))
	return remaining_turn < PI * 0.5 and remaining_turn >= PI * 0.5 - deg_to_rad(12.1) and zombie.pos.distance_to(start) <= 4.1


func _windup_turns_gradually(world: RefCounted, zombie: Dictionary) -> bool:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.facing = Vector2.DOWN
	zombie.cooldown = 0.0
	world.player.pos = zombie.pos + Vector2.RIGHT * 20.0
	world.player.hp = float(world.balance.player_health)
	Combat._zombie(world, zombie, 0.1)
	var change: float = PI * 0.5 - absf(zombie.facing.angle_to(Vector2.RIGHT))
	return zombie.armoured.phase == "windup" and float(zombie.armoured.left) < 0.8 and change > 0.0 and change <= deg_to_rad(6.1)


func _melee_damage(world: RefCounted, zombie: Dictionary, source_direction: Vector2, weapon_id: String) -> float:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.RIGHT
	var reach: float = float(world.catalog.equipment.weapons[weapon_id].reach)
	var distance: float = minf(55.0, reach - 5.0)
	world.player.pos = zombie.pos + source_direction.normalized() * distance
	world.player.cooldown = 0.0
	world.equipment.crowbar = "you" if weapon_id == "crowbar" else ""
	Combat.strike(world, world.player, world.player.pos.direction_to(zombie.pos))
	return ZombieTypes.health(world.catalog, "armoured") - float(zombie.hp)


func _pistol_damage(world: RefCounted, zombie: Dictionary, source_direction: Vector2) -> float:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.RIGHT
	world.player.pos = zombie.pos + source_direction.normalized() * 55.0
	world.player.cooldown = 0.0
	world.aim = -source_direction.normalized()
	world.firearms.owned = true
	world.firearms.bullets = 1
	Firearms.shoot(world)
	return ZombieTypes.health(world.catalog, "armoured") - float(zombie.hp)


func _contact_attack(world: RefCounted, zombie: Dictionary) -> bool:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.RIGHT
	world.player.pos = zombie.pos + Vector2.RIGHT * 20.0
	world.player.hp = float(world.balance.player_health)
	for i: int in range(8):
		Combat._zombie(world, zombie, 0.1)
	return is_equal_approx(float(world.balance.player_health) - float(world.player.hp), 12.0) and is_equal_approx(float(zombie.cooldown), 1.4)


func _successful_flank(world: RefCounted, zombie: Dictionary) -> bool:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.RIGHT
	world.player.pos = zombie.pos + Vector2.RIGHT * 20.0
	world.player.cooldown = 0.0
	world.player.hp = float(world.balance.player_health)
	world.equipment.crowbar = ""
	Combat._zombie(world, zombie, 0.1)
	world.player.pos = zombie.pos + Vector2.LEFT * 20.0
	for i: int in range(7):
		Combat._zombie(world, zombie, 0.1)
	var hp_before: float = float(zombie.hp)
	Combat.strike(world, world.player, Vector2.RIGHT)
	return float(world.player.hp) == float(world.balance.player_health) - 12.0 and is_equal_approx(hp_before - float(zombie.hp), float(world.catalog.equipment.weapons.bat.damage))


func _miss_does_not_retarget(world: RefCounted, zombie: Dictionary) -> bool:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.RIGHT
	world.player.pos = zombie.pos + Vector2.RIGHT * 20.0
	world.player.hp = float(world.balance.player_health)
	var companion: Dictionary = world.survivors[0]
	var companion_hp: float = float(companion.hp)
	Combat._zombie(world, zombie, 0.1)
	world.player.pos = zombie.pos + Vector2.RIGHT * 160.0
	companion.pos = zombie.pos + Vector2.UP * 20.0
	for i: int in range(7):
		Combat._zombie(world, zombie, 0.1)
	return is_equal_approx(float(world.player.hp), float(world.balance.player_health)) and is_equal_approx(float(companion.hp), companion_hp) and is_equal_approx(float(zombie.cooldown), 1.4)


func _windup_save_load(world: RefCounted, zombie: Dictionary, saves: RefCounted) -> bool:
	zombie.pos = Vector2(1400.0, 820.0)
	zombie.hp = ZombieTypes.health(world.catalog, "armoured")
	zombie.cooldown = 0.0
	zombie.facing = Vector2.DOWN
	world.player.pos = zombie.pos + Vector2.RIGHT * 20.0
	world.player.hp = float(world.balance.player_health)
	world.firearms.owned = false
	world.firearms.bullets = 0
	for survivor: Dictionary in world.survivors:
		survivor.pos = zombie.pos + Vector2.RIGHT * 400.0
	Combat._zombie(world, zombie, 0.2)
	var saved_facing: Vector2 = zombie.facing
	var saved_left: float = float(zombie.armoured.left)
	var raw: Dictionary = saves.snapshot(world)
	var loaded: RefCounted = saves.restore(raw)
	if loaded == null:
		return false
	var loaded_zombie: Dictionary = _armoured(loaded)
	var preserved: bool = loaded_zombie.armoured.phase == "windup" and loaded_zombie.facing.is_equal_approx(saved_facing) and is_equal_approx(float(loaded_zombie.armoured.left), saved_left)
	for i: int in range(6):
		Combat._zombie(loaded, loaded_zombie, 0.1)
	var hp_after: float = float(loaded.player.hp)
	Combat._zombie(loaded, loaded_zombie, 0.5)
	return preserved and is_equal_approx(float(world.balance.player_health) - hp_after, 12.0) and is_equal_approx(hp_after, float(loaded.player.hp))
