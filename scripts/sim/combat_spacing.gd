extends RefCounted
## Local footwork only. No changes to orders, work reservations or injury recovery.
const Spitter = preload("res://scripts/sim/spitter.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const CHARGE_CLEARANCE: float = 34.0


static func flanked(world: RefCounted, pos: Vector2, threats: Array[Dictionary]) -> bool:
	var limit: float = cos(deg_to_rad(world.balance.flank_angle))
	var close: Array[Vector2] = []
	for z: Dictionary in threats:
		if pos.distance_to(z.pos) > float(world.balance.flank_radius):
			continue
		var direction: Vector2 = pos.direction_to(z.pos)
		for other: Vector2 in close:
			if direction.dot(other) <= limit:
				return true
		close.append(direction)
	return false


## Look for a gap between attackers. A clear destination alone is not enough:
## a lane through a zombie or a pool is worse than a shorter step along a fence.
static func opening(world: RefCounted, pos: Vector2, threats: Array[Dictionary]) -> Vector2:
	var hazards: Array[Vector2] = Spitter.threats(world)
	var radius: float = float(world.catalog.zombies.types.spitter.pool_radius) + 14.0
	var length: float = world.balance.sidestep_distance
	for span: float in [length, length * 0.5]:
		var best: float = -INF
		var chosen: Vector2 = pos
		for i: int in range(16):
			var direction: Vector2 = Vector2.from_angle(TAU * i / 16.0)
			var end: Vector2 = pos + direction * span
			var score: float = _clearance(pos, end, threats, hazards, radius)
			if score == -INF or not world.routes.travel_clear(pos, end):
				continue
			# Prefer a lane with room for another step over backing into a corner.
			if world.routes.travel_clear(end, end + direction * span):
				score += span * 0.25
			if score > best:
				best = score
				chosen = end
		if chosen != pos:
			return chosen
	return pos


## Escape a visible charge lane or spit hazard without crossing another immediate threat.
## A blocked escape remains active so the survivor can retry instead of walking into danger.
static func dodge(world: RefCounted, pos: Vector2) -> Dictionary:
	var hazards: Array[Vector2] = Spitter.threats(world)
	var hazard_radius: float = float(world.catalog.zombies.types.spitter.pool_radius) + 14.0
	var active_spit: bool = false
	var nearest_spit: Vector2 = Vector2.INF
	for centre: Vector2 in hazards:
		if pos.distance_to(centre) < hazard_radius:
			active_spit = true
			if not nearest_spit.is_finite() or pos.distance_to(centre) < pos.distance_to(nearest_spit):
				nearest_spit = centre
	var lanes: Array[Dictionary] = _charge_lanes(world)
	var active_lane: Dictionary = {}
	var lane_gap: float = INF
	for lane: Dictionary in lanes:
		var gap: float = _lane_distance(lane, pos)
		if gap <= CHARGE_CLEARANCE and gap < lane_gap:
			active_lane = lane
			lane_gap = gap
	if not active_spit and active_lane.is_empty():
		return {"active": false, "charge": false, "spot": Vector2.INF}
	var path_hazards: Array[Vector2] = []
	for centre: Vector2 in hazards:
		# Someone already in a pool must cross its edge to escape; other hazards remain blocked.
		if pos.distance_to(centre) >= hazard_radius:
			path_hazards.append(centre)
	var nearby: Array[Dictionary] = _nearby_threats(world, pos)
	var length: float = float(world.balance.sidestep_distance)
	var preferred: Vector2 = Vector2.ZERO
	if not active_lane.is_empty():
		preferred = Vector2(float(active_lane.dx), float(active_lane.dy)).orthogonal().normalized()
	elif nearest_spit.is_finite():
		preferred = nearest_spit.direction_to(pos)
		if preferred.is_zero_approx():
			preferred = Vector2.RIGHT
	for span: float in [length, length * 0.5]:
		var best: float = -INF
		var chosen: Vector2 = pos
		for i: int in range(16):
			var direction: Vector2 = Vector2.from_angle(TAU * i / 16.0)
			var end: Vector2 = pos + direction * span
			if not _dodge_destination_safe(end, hazards, hazard_radius, lanes):
				continue
			if not world.routes.travel_clear(pos, end):
				continue
			var clearance: float = _clearance(pos, end, nearby, path_hazards, hazard_radius)
			if clearance == -INF:
				continue
			if not is_finite(clearance):
				clearance = 0.0
			var score: float = clearance
			if not preferred.is_zero_approx():
				score += absf(direction.dot(preferred)) * length
			if world.routes.travel_clear(end, end + direction * span):
				score += span * 0.25
			if score > best:
				best = score
				chosen = end
		if chosen != pos:
			return {"active": true, "charge": not active_lane.is_empty(), "spot": chosen}
	return {"active": true, "charge": not active_lane.is_empty(), "spot": pos}


## Find the nearest reachable point outside a committed sweep before its tell expires.
## The whole step stays clear of walls, active spit and close attackers.
static func sweep_escape(world: RefCounted, pos: Vector2, threat: Dictionary, speed: float) -> Vector2:
	var origin: Vector2 = threat.origin
	var facing: Vector2 = threat.direction
	var reach: float = float(threat.range)
	var cone_dot: float = float(threat.cone_dot)
	var max_distance: float = maxf(0.0, speed * float(threat.left))
	if max_distance <= 0.0:
		return pos
	var hazards: Array[Vector2] = Spitter.threats(world)
	var hazard_radius: float = float(world.catalog.zombies.types.spitter.pool_radius) + 14.0
	var path_hazards: Array[Vector2] = []
	for centre: Vector2 in hazards:
		if pos.distance_to(centre) >= hazard_radius:
			path_hazards.append(centre)
	var nearby: Array[Dictionary] = _nearby_threats(world, pos)
	var lanes: Array[Dictionary] = _charge_lanes(world)
	var best: Vector2 = pos
	var best_score: float = -INF
	for index: int in range(32):
		var direction: Vector2 = Vector2.from_angle(TAU * float(index) / 32.0)
		var distance: float = 12.0
		while distance <= max_distance + 0.001:
			var end: Vector2 = pos + direction * distance
			if not _inside_sweep(end, origin, facing, reach, cone_dot):
				if world.routes.travel_clear(pos, end) and _dodge_destination_safe(end, hazards, hazard_radius, lanes):
					var clearance: float = _clearance(pos, end, nearby, path_hazards, hazard_radius)
					if clearance != -INF:
						if not is_finite(clearance):
							clearance = 0.0
						var score: float = -distance + minf(clearance, 120.0) * 0.2
						if score > best_score:
							best_score = score
							best = end
						break
			distance += 12.0
	return best


static func _inside_sweep(pos: Vector2, origin: Vector2, facing: Vector2, reach: float, cone_dot: float) -> bool:
	var offset: Vector2 = pos - origin
	var distance: float = offset.length()
	return distance > 0.001 and distance <= reach and facing.dot(offset / distance) >= cone_dot


static func _charge_lanes(world: RefCounted) -> Array[Dictionary]:
	var lanes: Array[Dictionary] = []
	for z: Dictionary in world.zombies:
		if float(z.hp) <= 0 or not ZombieTypes.charges(world.catalog, z):
			continue
		if not z.has("runner"):
			continue
		if z.runner.phase not in ["tell", "dash"]:
			continue
		var direction := Vector2(float(z.runner.dx), float(z.runner.dy)).normalized()
		if direction.is_zero_approx():
			continue
		var length: float = float(ZombieTypes.kind(world.catalog, z).lunge_distance) if z.runner.phase == "tell" else float(z.runner.distance)
		if length <= 0.0:
			continue
		lanes.append({"from": z.pos, "to": z.pos + direction * length, "dx": direction.x, "dy": direction.y})
	return lanes


static func _lane_distance(lane: Dictionary, pos: Vector2) -> float:
	var start: Vector2 = lane.from
	var finish: Vector2 = lane.to
	return Geometry2D.get_closest_point_to_segment(pos, start, finish).distance_to(pos)


static func _dodge_destination_safe(end: Vector2, hazards: Array[Vector2], hazard_radius: float, lanes: Array[Dictionary]) -> bool:
	for centre: Vector2 in hazards:
		if end.distance_to(centre) < hazard_radius:
			return false
	for lane: Dictionary in lanes:
		if _lane_distance(lane, end) <= CHARGE_CLEARANCE:
			return false
	return true


static func _nearby_threats(world: RefCounted, pos: Vector2) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var radius: float = float(world.balance.sidestep_distance) + 48.0
	for z: Dictionary in world.zombies:
		if float(z.hp) <= 0 or pos.distance_to(z.pos) > radius:
			continue
		if world.routes.line_clear(pos, z.pos, true):
			found.append(z)
	return found


static func _clearance(pos: Vector2, end: Vector2, threats: Array[Dictionary], hazards: Array[Vector2], radius: float) -> float:
	for spot: Vector2 in hazards:
		if Geometry2D.get_closest_point_to_segment(spot, pos, end).distance_to(spot) < radius:
			return -INF
	var nearest: float = INF
	var pressure: float = 0.0
	for z: Dictionary in threats:
		if z.hp <= 0:
			continue
		var gap: float = Geometry2D.get_closest_point_to_segment(z.pos, pos, end).distance_to(z.pos)
		if gap < minf(29.0, pos.distance_to(z.pos)) - 0.01:
			return -INF
		var distance: float = end.distance_to(z.pos)
		nearest = minf(nearest, distance)
		pressure += 1.0 / maxf(1.0, distance)
	return nearest + 1.0 / maxf(0.001, pressure)
