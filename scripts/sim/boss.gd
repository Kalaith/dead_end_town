extends RefCounted
## The area boss holds a post on the only road out and is leashed to it. Its death is permanent and opens the exit.
const Pressure = preload("res://scripts/sim/pressure.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Wandering = preload("res://scripts/sim/wandering.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const AreaStock = preload("res://scripts/core/area_stock.gd")
const VehicleTransfer = preload("res://scripts/sim/vehicle_transfer.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const Runner = preload("res://scripts/sim/runner.gd")
const HOME: String = "boss"
const POST_TOLERANCE: float = 12.0
const EXIT_REACH: float = 60.0
const CONFIRM_SECONDS: float = 6.0


static func configured(catalog: Dictionary) -> bool:
	return catalog.has("boss")


## The boss and its escorts, in a stable order. These are the area's non-property residents.
static func resident_ids(catalog: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	if configured(catalog):
		ids.append(str(catalog.boss.id))
		for i: int in range(catalog.boss.escorts.size()):
			ids.append(escort_id(catalog, i))
	return ids


static func escort_id(catalog: Dictionary, index: int) -> String:
	return "%s_escort_%d" % [catalog.boss.id, index]


static func add(world: RefCounted) -> void:
	if not configured(world.catalog):
		return
	var config: Dictionary = world.catalog.boss
	world.zombies.append(_actor(world, config.id, config.kind, config.post))
	for i: int in range(config.escorts.size()):
		world.zombies.append(_actor(world, escort_id(world.catalog, i), "shambler", config.escorts[i]))


static func _actor(world: RefCounted, id: String, kind: String, pos: Array) -> Dictionary:
	var z: Dictionary = world.actor(id, ZombieTypes.type_name(world.catalog, kind), Routes.point(pos), ZombieTypes.health(world.catalog, kind))
	z.home = HOME
	z.raid = false
	Pressure.give_kind(world.catalog, z, kind)
	if kind == "warden":
		z.runner.next_attack = "charge"
		z.runner.sweep_hits = []
	return z


static func find(world: RefCounted) -> Dictionary:
	if configured(world.catalog):
		for z: Dictionary in world.zombies:
			if z.id == world.catalog.boss.id:
				return z
	return {}


static func guards(world: RefCounted, z: Dictionary) -> bool:
	return configured(world.catalog) and z.id == world.catalog.boss.id


## An area without a boss is open. Otherwise the exit opens when the boss is dead.
static func defeated(world: RefCounted) -> bool:
	var boss: Dictionary = find(world)
	return boss.is_empty() or float(boss.hp) <= 0


static func exit_rect(catalog: Dictionary) -> Rect2:
	return Routes.rectangle(catalog.exit.rect)


static func at_exit(world: RefCounted) -> bool:
	return configured(world.catalog) and exit_rect(world.catalog).grow(EXIT_REACH).has_point(world.player.pos)


## A target beyond the leash is ignored, so the boss can only be drawn a limited way from its post.
static func leashed(world: RefCounted, target: Dictionary) -> Dictionary:
	if target.is_empty():
		return target
	var config: Dictionary = world.catalog.boss
	return target if Routes.point(config.post).distance_to(target.pos) <= float(config.leash) else {}


static func return_to_post(world: RefCounted, z: Dictionary, dt: float) -> void:
	var post: Vector2 = Routes.point(world.catalog.boss.post)
	if z.pos.distance_to(post) <= POST_TOLERANCE:
		return
	var next: Vector2 = post if world.routes.travel_clear(z.pos, post) else world.routes.waypoint(z.pos, post)
	Wandering.advance(world, z, post if next.is_equal_approx(z.pos) else next, dt)


## Warden-only second phase. Its sweep uses the saved runner record so tells and recovery resume exactly.
static func attack_step(world: RefCounted, z: Dictionary, target: Dictionary, dt: float) -> bool:
	if not guards(world, z):
		return false
	if z.get("kind") == "foreman":
		return _foreman_step(world, z, target, dt)
	if z.get("kind") != "warden":
		return false
	if not z.has("runner"):
		z.runner = Runner.initial()
	var state: Dictionary = z.runner
	if not state.has("next_attack"):
		state.next_attack = "charge"
	if not state.has("sweep_hits"):
		state.sweep_hits = []
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	if state.phase in ["sweep_tell", "sweep", "sweep_recover"]:
		_sweep_step(world, z, dt)
		return true
	if not second_phase(world, z):
		return false
	if state.phase == "idle" and state.next_attack == "sweep" and not target.is_empty() and z.pos.distance_to(target.pos) <= float(config.sweep_range) and float(state.retry) <= 0 and float(z.cooldown) <= 0 and world.routes.line_clear(z.pos, target.pos):
		_begin_sweep(z, state, config, z.pos.direction_to(target.pos))
		return true
	var previous_phase: String = str(state.phase)
	var handled: bool = Runner.step(world, z, target, dt)
	if previous_phase == "dash" and state.phase == "recover":
		state.next_attack = "sweep"
	return handled


## The Foreman alternates its normal committed charge with a stationary, saved ground slam.
static func _foreman_step(world: RefCounted, z: Dictionary, target: Dictionary, dt: float) -> bool:
	if not z.has("runner"):
		z.runner = Runner.initial()
	var state: Dictionary = z.runner
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	if not state.has("slam_retry"):
		state.slam_retry = float(config.slam_cooldown)
	if not state.has("slam_hits"):
		state.slam_hits = []
	if not state.has("slam_hit"):
		state.slam_hit = false
	state.slam_retry = maxf(0.0, float(state.slam_retry) - dt)
	if float(state.slam_retry) <= 0.000001:
		state.slam_retry = 0.0
	if state.phase in ["slam_tell", "slam_recover"]:
		_slam_step(world, z, config, dt)
		return true
	if state.phase in ["tell", "dash", "recover"]:
		return Runner.step(world, z, target, dt)
	if float(state.slam_retry) <= 0 and not target.is_empty() and z.pos.distance_to(target.pos) <= float(config.slam_radius) + 70.0:
		_begin_slam(z, state, config)
		return true
	return Runner.step(world, z, target, dt)


static func _begin_slam(z: Dictionary, state: Dictionary, config: Dictionary) -> void:
	state.phase = "slam_tell"
	state.left = float(config.slam_tell)
	state.slam_retry = float(config.slam_cooldown)
	state.slam_hits = []
	state.slam_hit = false
	z.cooldown = maxf(float(z.cooldown), float(config.slam_tell) + float(config.slam_recovery))


static func _slam_step(world: RefCounted, z: Dictionary, config: Dictionary, dt: float) -> void:
	var state: Dictionary = z.runner
	state.left = maxf(0.0, float(state.left) - dt)
	if state.phase == "slam_tell":
		if float(state.left) <= 0.000001:
			state.phase = "slam_recover"
			state.left = float(config.slam_recovery)
			if not bool(state.slam_hit):
				state.slam_hit = true
				_slam_contacts(world, z, config, state)
		return
	if float(state.left) <= 0.000001:
		state.phase = "idle"
		state.left = 0.0
		state.slam_hits = []
		state.slam_hit = false


static func _slam_contacts(world: RefCounted, z: Dictionary, config: Dictionary, state: Dictionary) -> void:
	var hit_ids: Array = state.get("slam_hits", [])
	var radius: float = float(config.slam_radius)
	for person: Dictionary in [world.player] + world.survivors:
		if float(person.hp) <= 0 or Vehicle.occupant(world, person) or hit_ids.has(person.id):
			continue
		if z.pos.distance_to(person.pos) > radius or not world.routes.line_clear(z.pos, person.pos):
			continue
		hit_ids.append(str(person.id))
		var damage: float = float(config.slam_damage)
		if Equipment.protected(world, person):
			damage *= float(world.balance.armour_damage_multiplier)
		if Equipment.shielded(world, person) and person.facing.dot(person.pos.direction_to(z.pos)) > 0.2:
			damage *= float(world.balance.shield_damage_multiplier)
		person.hp = maxf(0.0, float(person.hp) - damage)
		person.flash = 0.18
	state.slam_hits = hit_ids


## Companions leave a Foreman's visible slam radius when the tell is active.
static func slam_dodge(world: RefCounted, pos: Vector2) -> Dictionary:
	var z: Dictionary = find(world)
	if z.is_empty() or z.get("kind") != "foreman" or not z.has("runner") or z.runner.phase != "slam_tell":
		return {"active": false, "spot": Vector2.INF}
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	var radius: float = float(config.slam_radius)
	if z.pos.distance_to(pos) > radius or not world.routes.line_clear(z.pos, pos):
		return {"active": false, "spot": Vector2.INF}
	var outward: Vector2 = z.pos.direction_to(pos)
	if outward.is_zero_approx():
		outward = Vector2.UP
	var chosen: Vector2 = pos
	var best: float = -INF
	for index: int in range(16):
		var direction: Vector2 = outward.rotated(TAU * float(index) / 16.0)
		var end: Vector2 = z.pos + direction * (radius + 24.0)
		if not world.routes.travel_clear(pos, end):
			continue
		var score: float = direction.dot(outward)
		if score > best:
			best = score
			chosen = end
	return {"active": true, "spot": chosen}


## A survivor in the Warden's visible, committed sweep arc must clear it before impact.
static func sweep_threat(world: RefCounted, pos: Vector2) -> Dictionary:
	var z: Dictionary = find(world)
	if z.is_empty() or z.get("kind") != "warden" or not z.has("runner") or z.runner.phase != "sweep_tell":
		return {"active": false}
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	var direction := Vector2(float(z.runner.dx), float(z.runner.dy)).normalized()
	var offset: Vector2 = pos - z.pos
	var distance: float = offset.length()
	var cone_dot: float = cos(deg_to_rad(float(config.sweep_half_angle_degrees)))
	if direction.is_zero_approx() or distance <= 0.001 or distance > float(config.sweep_range) or direction.dot(offset / distance) < cone_dot or not world.routes.line_clear(z.pos, pos):
		return {"active": false}
	return {
		"active": true,
		"origin": z.pos,
		"direction": direction,
		"range": float(config.sweep_range),
		"cone_dot": cone_dot,
		"left": float(z.runner.left),
	}


static func second_phase(world: RefCounted, z: Dictionary) -> bool:
	if z.get("kind") != "warden":
		return false
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	return float(z.hp) <= ZombieTypes.full_health(world.catalog, z) * float(config.get("second_phase_health_ratio", 0.5))


static func _begin_sweep(z: Dictionary, state: Dictionary, config: Dictionary, direction: Vector2) -> void:
	if direction.is_zero_approx():
		direction = z.facing
	direction = direction.normalized()
	state.phase = "sweep_tell"
	state.left = float(config.sweep_tell)
	state.distance = 0.0
	state.dx = direction.x
	state.dy = direction.y
	state.sweep_hits = []
	z.facing = direction


static func _sweep_step(world: RefCounted, z: Dictionary, dt: float) -> void:
	var state: Dictionary = z.runner
	var config: Dictionary = ZombieTypes.kind(world.catalog, z)
	state.retry = maxf(0.0, float(state.retry) - dt)
	if state.phase == "sweep_tell":
		state.left = maxf(0.0, float(state.left) - dt)
		if float(state.left) <= 0:
			state.phase = "sweep"
			state.left = float(config.sweep_active)
		return
	if state.phase == "sweep":
		_sweep_contacts(world, z, config)
		state.left = maxf(0.0, float(state.left) - dt)
		if float(state.left) <= 0:
			state.phase = "sweep_recover"
			state.left = float(config.sweep_recovery)
			state.retry = maxf(float(state.retry), float(config.sweep_cooldown))
			z.cooldown = maxf(float(z.cooldown), float(config.cooldown))
			state.next_attack = "charge"
		return
	state.left = maxf(0.0, float(state.left) - dt)
	if float(state.left) <= 0:
		state.phase = "idle"
		state.sweep_hits = []


static func _sweep_contacts(world: RefCounted, z: Dictionary, config: Dictionary) -> void:
	var state: Dictionary = z.runner
	var direction := Vector2(float(state.dx), float(state.dy)).normalized()
	var reach: float = float(config.sweep_range)
	var cone_dot: float = cos(deg_to_rad(float(config.sweep_half_angle_degrees)))
	var hit_ids: Array = state.get("sweep_hits", [])
	for person: Dictionary in [world.player] + world.survivors:
		if float(person.hp) <= 0 or Vehicle.occupant(world, person) or hit_ids.has(person.id):
			continue
		if Routes.point(world.catalog.boss.post).distance_to(person.pos) > float(world.catalog.boss.leash):
			continue
		var offset: Vector2 = person.pos - z.pos
		var distance: float = offset.length()
		if distance <= 0.001 or distance > reach or direction.dot(offset / distance) < cone_dot or not world.routes.line_clear(z.pos, person.pos):
			continue
		hit_ids.append(str(person.id))
		var damage: float = float(config.sweep_damage)
		if Equipment.protected(world, person):
			damage *= float(world.balance.armour_damage_multiplier)
		if Equipment.shielded(world, person) and person.facing.dot(person.pos.direction_to(z.pos)) > 0.2:
			damage *= float(world.balance.shield_damage_multiplier)
		person.hp = maxf(0.0, float(person.hp) - damage)
		person.flash = 0.18
	state.sweep_hits = hit_ids


## The area after this one in campaign order, or "" at the end of the campaign.
static func destination(catalog: Dictionary) -> String:
	var ids: Array = catalog.areas.map(func(entry: Dictionary) -> String: return str(entry.id))
	var next: int = ids.find(catalog.area.id) + 1
	return str(ids[next]) if next < ids.size() else ""


## The area before this one in campaign order, or "" in the first area.
static func origin(catalog: Dictionary) -> String:
	var ids: Array = catalog.areas.map(func(entry: Dictionary) -> String: return str(entry.id))
	var previous: int = ids.find(catalog.area.id) - 1
	return str(ids[previous]) if previous >= 0 else ""


## What an area keeps while you are away, as text ("25 materials, 12 food"); the stock above the carry cap stays put.
static func stored(record: Dictionary) -> String:
	var parts: Array[String] = []
	for entry: Array in [["materials", record.get("materials", 0)], ["food", record.get("food", 0)], ["medicine", record.get("medicine", 0)], ["bullets", record.get("firearms", {}).get("bullets", 0)]]:
		if int(entry[1]) > 0:
			parts.append("%d %s" % [int(entry[1]), entry[0]])
	return ", ".join(parts)


## The previous area's stock waiting for you, or "" when it has none or was never visited.
static func waiting(world: RefCounted) -> String:
	var record: Variant = world.frozen.get(origin(world.catalog))
	return stored(record) if record is Dictionary else ""


static func at_entrance(world: RefCounted) -> bool:
	return world.catalog.has("entrance") and Routes.rectangle(world.catalog.entrance.rect).grow(EXIT_REACH).has_point(world.player.pos)


## The way back is never blocked by a boss, but it asks like the exit does.
static func enter_interact(world: RefCounted) -> void:
	if origin(world.catalog).is_empty():
		world.note("This is the way you came in. There is nowhere behind it yet.")
	elif float(world.exit_pending) > 0:
		world.exit_pending = 0.0
		world.travel_requested = origin(world.catalog)
	else:
		world.exit_pending = CONFIRM_SECONDS
		world.note("Go back through the %s? Your team and gear come too; carry up to %d of each. %s%s Press E again to confirm." % [str(world.catalog.entrance.name).to_lower(), int(world.balance.area_carry_cap), _stock_preview(world), _van_preview(world, origin(world.catalog))])


static func entrance_context(world: RefCounted) -> String:
	if origin(world.catalog).is_empty():
		return "Entrance / nothing behind it yet"
	var stock: String = waiting(world)
	return "E to confirm going back" if float(world.exit_pending) > 0 else "E Go back" + ((" · stores waiting: " + stock) if not stock.is_empty() else "")


## The last area's exit ends the campaign with its own closing line.
static func _final(catalog: Dictionary) -> bool:
	return bool(catalog.exit.get("final", false))


static func context(world: RefCounted) -> String:
	if not at_exit(world):
		return ""
	if not defeated(world):
		return "Blocked / the %s holds the road" % _name(world.catalog)
	if destination(world.catalog).is_empty():
		return "E Leave town" if _final(world.catalog) else "Exit / nothing lies beyond yet"
	return "E to confirm leaving" if float(world.exit_pending) > 0 else "E Leave the area"


## Leaving needs a second press so it is never an accident; a rule-bound shortage of stock is stated up front.
static func interact(world: RefCounted) -> void:
	if not defeated(world):
		world.note("The %s still holds the way out." % _name(world.catalog))
	elif destination(world.catalog).is_empty():
		if _final(world.catalog):
			world.campaign_ended = true
		else:
			world.note("Nothing lies beyond the bridge yet.")
	elif float(world.exit_pending) > 0:
		world.exit_pending = 0.0
		world.travel_requested = destination(world.catalog)
	else:
		world.exit_pending = CONFIRM_SECONDS
		world.note("Leave %s? Your team and gear come too; carry up to %d of each. %s%s Press E again to confirm." % [str(world.catalog.area.name), int(world.balance.area_carry_cap), _stock_preview(world), _van_preview(world, destination(world.catalog))])


## Shows only the stock that the same transfer calculation will leave in this area.
static func _stock_preview(world: RefCounted) -> String:
	var transfer: Dictionary = AreaStock.transfer(world)
	var left: String = stored(transfer["left"])
	return "Left behind: %s." % left if not left.is_empty() else "No stock left behind."


static func _van_preview(world: RefCounted, destination_id: String) -> String:
	var preview: String = VehicleTransfer.preview(world, destination_id)
	return " " + preview if not preview.is_empty() else ""


## Announce the fall once, when it was seen alive in this session.
static func step(world: RefCounted, dt: float) -> void:
	world.exit_pending = maxf(0.0, float(world.exit_pending) - dt)
	if not at_exit(world) and not at_entrance(world):
		world.exit_pending = 0.0
	var boss: Dictionary = find(world)
	if boss.is_empty():
		return
	if float(boss.hp) > 0:
		world.boss_seen_alive = true
	elif world.boss_seen_alive:
		world.boss_seen_alive = false
		world.note("The %s is down. The way out (%s) is open." % [_name(world.catalog), str(world.catalog.exit.name).to_lower()])


## The boss's own name for messages, lower-cased: each area has a different one.
static func _name(catalog: Dictionary) -> String:
	return ZombieTypes.type_name(catalog, str(catalog.boss.kind)).to_lower()
