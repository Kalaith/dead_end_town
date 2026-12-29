extends RefCounted
## Local footwork only. No changes to orders, work reservations or injury recovery.
const Spitter = preload("res://scripts/sim/spitter.gd")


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
