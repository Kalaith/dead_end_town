extends "res://addons/hatchery/testing/check_module.gd"
## Roundabout bell: marked use point, configured noise, cooldown, save, pursuit priority and boss immunity.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_emergency_bell
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const EmergencyBell = preload("res://scripts/sim/emergency_bell.gd")
const Acoustics = preload("res://scripts/sim/noise.gd")
const Combat = preload("res://scripts/sim/combat.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_emergency_bell():
	var data: Dictionary = Catalog.read()
	var world := World.new(data)
	_clear(world)
	var bell_pos: Vector2 = Routes.point(data.town.emergency_bell.pos)
	world.player.pos = bell_pos
	_expect("the plaza marks a usable bell", world.context() == "E Ring emergency bell")
	var zombie_count: int = world.zombies.size()
	world.interact()
	_expect("ringing creates a configured bell event", world.noise.events.size() == 1 and world.noise.events[0].category == "bell" and world.noise.events[0].emitter == "roundabout_bell")
	_expect("ringing does not spawn zombies", world.zombies.size() == zombie_count)
	_expect("the cooldown is visible at the interaction point", world.context().contains("cooling down") and world.context().contains("24s"))
	world.interact()
	_expect("the cooldown blocks another ring", world.noise.events.size() == 1 and float(world.emergency_bell.ready_at) == 24.0)
	_saved_cooldown(data, world)
	_attracts_nearby(data, bell_pos)
	_preserves_pursuit(data, bell_pos)
	_boss_ignores_noise(data, bell_pos)
	return verdict()


func _saved_cooldown(data: Dictionary, world: RefCounted) -> void:
	var saves := SaveState.new(data, "user://check_emergency_bell.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var restored: RefCounted = saves.restore(raw)
	_expect("the active bell cooldown survives saving", restored != null and float(restored.emergency_bell.ready_at) == 24.0 and restored.context().contains("cooling down"))
	var old: Dictionary = raw.duplicate(true)
	old.schema_version = 45
	old.erase("emergency_bell")
	var migrated: RefCounted = saves.restore(old)
	_expect("a schema 45 save gains a ready bell", migrated != null and float(migrated.emergency_bell.ready_at) == 0.0)


func _attracts_nearby(data: Dictionary, bell_pos: Vector2) -> void:
	var world := World.new(data)
	_clear(world)
	world.player.pos = Vector2(100, 100)
	var listener: Dictionary = _listener(bell_pos + Vector2(80, 0))
	world.zombies.append(listener)
	world.player.pos = bell_pos
	world.interact()
	world.player.pos = Vector2(100, 100)
	var start: Vector2 = listener.pos
	_expect("the bell reaches an eligible nearby zombie", not Acoustics.destination(world, listener).is_empty())
	Combat._zombie(world, listener, 1.0)
	_expect("an unoccupied zombie moves toward the roundabout", listener.pos.distance_to(bell_pos) < start.distance_to(bell_pos))


func _preserves_pursuit(data: Dictionary, bell_pos: Vector2) -> void:
	var world := World.new(data)
	_clear(world)
	var mara: Dictionary = world.survivors[0]
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	mara.hp = 100.0
	var listener: Dictionary = _listener(bell_pos + Vector2(-100, 0))
	world.zombies.append(listener)
	world.player.pos = bell_pos
	world.interact()
	world.player.pos = Vector2(100, 100)
	mara.pos = bell_pos + Vector2(-250, 0)
	var start_x: float = listener.pos.x
	Combat._zombie(world, listener, 0.1)
	_expect("an exposed survivor keeps direct pursuit over the bell", listener.pos.x < start_x and str(Acoustics.destination(world, listener).source) == "memory")


func _boss_ignores_noise(data: Dictionary, bell_pos: Vector2) -> void:
	var boss_data: Dictionary = data.duplicate(true)
	boss_data.attention.events.bell.radius = 10000.0
	var world := World.new(boss_data)
	var boss: Dictionary = Boss.find(world)
	for z: Dictionary in world.zombies:
		if z.id != boss.id:
			z.hp = 0.0
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	world.player.pos = bell_pos
	world.interact()
	world.player.pos = Vector2(100, 100)
	var post: Vector2 = Routes.point(boss_data.boss.post)
	_expect("the bell event reaches the bridge boss", not Acoustics.strongest(world, post).is_empty())
	for i: int in range(20):
		world.step(0.1)
	_expect("the bridge boss stays at its post through bell noise", boss.pos.distance_to(post) < 2.0)


func _listener(at: Vector2) -> Dictionary:
	var z: Dictionary = World.actor("bell_listener", "Bell listener", at, 60.0)
	z.home = "home"
	z.raid = false
	z.cooldown = 0.0
	return z


func _clear(world: RefCounted) -> void:
	for z: Dictionary in world.zombies:
		z.hp = 0.0
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	world.player.hp = 100.0


func _expect(label: String, ok: bool) -> void:
	_check(label, ok)
