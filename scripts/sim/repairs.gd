extends RefCounted
## Bounded prepaid repair capacity. No credit survives a completed batch.
const WorkOrders = preload("res://scripts/sim/work_orders.gd")
const WorkRecipes = preload("res://scripts/sim/work_recipes.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const IDS: Array[String] = ["repair_line", "gate_rebuild", "legacy_repair"]


static func describe(catalog: Dictionary, target: String) -> Dictionary:
	var parts: PackedStringArray = target.split(":")
	if parts.size() != 2:
		return {}
	var group: String = parts[0]
	var id: String = parts[1]
	var entries: Array = catalog.properties if group == "gate" else (catalog.passages if group == "passage" else catalog.barricades if group == "road" else [])
	for d: Dictionary in entries:
		if d.id != id:
			continue
		var points: Array = [d.gate] if group == "gate" else (d.sites if group == "passage" else [d.site])
		var player_point: Vector2 = Routes.point(d.center) if group == "road" else Routes.point(points[0])
		return {"group": group, "id": id, "name": d.name, "points": points, "player_point": player_point, "range": 76.0 if group == "gate" else float(catalog.balance.passage_range if group == "passage" else catalog.balance.barricade_work_range), "requires": [id] if group == "gate" else d.requires, "max": float(catalog.balance.barricade_health if group == "road" else catalog.balance.gate_health)}
	return {}


static func state(world: RefCounted, d: Dictionary) -> Dictionary:
	return world.properties[d.id] if d.group == "gate" else (world.passages[d.id] if d.group == "passage" else world.roadworks[d.id])


static func health(s: Dictionary, d: Dictionary) -> float:
	return float(s.gate_hp if d.group == "gate" else s.hp)


static func _set_health(s: Dictionary, d: Dictionary, value: float) -> void:
	s["gate_hp" if d.group == "gate" else "hp"] = value


## First breakable gate or barricade crossed by a straight charge lane, including collision radius.
static func obstruction_on_route(world: RefCounted, from: Vector2, to: Vector2) -> Dictionary:
	var chosen: Dictionary = {}
	var nearest: float = INF
	for p: Dictionary in world.catalog.properties:
		var s: Dictionary = world.properties[p.id]
		if bool(s.open) or float(s.gate_hp) <= 0:
			continue
		var gate: Vector2 = Routes.point(p.gate)
		var fence_y: float = gate.y if gate.y == float(p.rect[1]) else gate.y - 8.0
		var rect := Rect2(gate.x - 44.0, fence_y, 88.0, 8.0)
		chosen = _consider_obstruction(chosen, from, to, "gate:" + str(p.id), p.name, rect, nearest)
		if not chosen.is_empty():
			nearest = float(chosen.distance)
	for p: Dictionary in world.catalog.passages:
		var s: Dictionary = world.passages[p.id]
		if not s.done or bool(s.open) or float(s.hp) <= 0:
			continue
		chosen = _consider_obstruction(chosen, from, to, "passage:" + str(p.id), p.name, Routes.rectangle(p.gate), nearest)
		if not chosen.is_empty():
			nearest = float(chosen.distance)
	for d: Dictionary in world.catalog.barricades:
		var s: Dictionary = world.roadworks[d.id]
		if not (s.phase in ["ready", "dismantling"]) or float(s.hp) <= 0:
			continue
		chosen = _consider_obstruction(chosen, from, to, "road:" + str(d.id), d.name, Routes.rectangle(d.rect), nearest)
		if not chosen.is_empty():
			nearest = float(chosen.distance)
	return chosen


static func _consider_obstruction(current: Dictionary, from: Vector2, to: Vector2, target: String, label: String, rect: Rect2, nearest: float) -> Dictionary:
	var hit: Vector2 = _segment_rect_hit(from, to, rect.grow(Routes.RADIUS))
	if hit == Vector2.INF:
		return current
	var distance: float = from.distance_to(hit)
	if distance >= nearest:
		return current
	return {"target": target, "name": label, "point": hit, "distance": distance}


static func _segment_rect_hit(from: Vector2, to: Vector2, rect: Rect2) -> Vector2:
	if rect.has_point(from):
		return from
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var hit: Vector2 = Vector2.INF
	var nearest: float = INF
	for i: int in range(corners.size()):
		var point: Variant = Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % corners.size()])
		if point is Vector2 and from.distance_squared_to(point) < nearest:
			hit = point
			nearest = from.distance_squared_to(point)
	return hit


## Applies the fixed Breaker charge hit to property or passage gates and rebuilds their collision.
static func charge_hit(world: RefCounted, target: String, damage: float) -> bool:
	var d: Dictionary = describe(world.catalog, target)
	if d.is_empty() or d.group == "road":
		return false
	var s: Dictionary = state(world, d)
	var hp: float = health(s, d)
	if hp <= 0:
		return false
	_set_health(s, d, maxf(0.0, hp - damage))
	if health(s, d) <= 0:
		destroy(world, target)
		world.rebuild_routes()
		world.note(d.name + " / Gate breached. Defend and rebuild.")
	else:
		world.note("BREAKER / %s took 60 damage." % d.name)
	return true


static func _worker(world: RefCounted, d: Dictionary, executor: String) -> bool:
	if executor == "you":
		if float(world.player.hp) <= 0 or not world.working:
			return false
		if d.group != "passage":
			return world.player.pos.distance_to(d.player_point) < float(d.range)
		for raw: Array in d.points:
			if world.player.pos.distance_to(Routes.point(raw)) < float(d.range):
				return true
		return false
	for a: Dictionary in world.survivors:
		if a.id != executor or float(a.hp) <= 0 or a.activity.begins_with("Sheltering") or a.duty.clear_left > 0:
			continue
		var task: String = "Roadwork" if d.group == "road" else "Passage" if d.group == "passage" else "Repair"
		if a.order != task or a.job != d.id:
			return false
		for raw: Array in d.points:
			if a.pos.distance_to(Routes.point(raw)) < 40:
				return true
	return false


static func _reason(world: RefCounted, d: Dictionary) -> String:
	for id: String in d.requires:
		if not world.properties[id].claimed:
			return "Reclaim site"
		if world.remaining(id) > 0:
			return "Clear nearby threats"
	for z: Dictionary in world.zombies:
		if float(z.hp) <= 0:
			continue
		for raw: Array in d.points:
			if z.pos.distance_to(Routes.point(raw)) < 90:
				return "Clear nearby threats"
	return ""


static func _critical(world: RefCounted, d: Dictionary, hp: float) -> bool:
	if hp >= float(d.max) * 0.4:
		return false
	for a: Dictionary in world.survivors:
		if a.id != "ellis" and float(a.hp) > 0 and a.order in ["Guard", "Roadguard", "Home"] and a.pos.distance_to(d.player_point) < 180:
			return true
	return false


static func step(world: RefCounted, target: String, executor: String, dt: float) -> bool:
	var d: Dictionary = describe(world.catalog, target)
	if d.is_empty():
		return false
	var socket: String = "repair:" + target
	var s: Dictionary = state(world, d)
	var hp: float = health(s, d)
	var order: Dictionary = WorkOrders.current(world, socket)
	if hp <= 0 and WorkOrders.pending(order) and order.recipe == "repair_line":
		destroy(world, target)
		order = WorkOrders.current(world, socket)
	var reason: String = _reason(world, d)
	if reason.is_empty() and not _worker(world, d, executor):
		reason = "Need worker at site"
	if not reason.is_empty():
		WorkOrders.block(world, socket, reason)
		return false
	if d.group == "road" and s.phase != "ready":
		return false
	if d.group == "passage" and not s.done:
		return false
	if not WorkOrders.pending(order):
		if hp >= float(d.max) or (hp <= 0 and d.group == "road"):
			return false
		# A broken gate is rebuilt explicitly by the present player.
		if executor != "you":
			if hp <= 0:
				return false
			for id: String in d.requires:
				if not world.safe_connected(id):
					return false
			if world.materials - int(world.balance.gate_repair_cost) < int(world.production.material_reserve) and not _critical(world, d, hp):
				return false
		var recipe: String = "gate_rebuild" if hp <= 0 else "repair_line"
		if not WorkOrders.approve(world, socket, target, WorkRecipes.recipe(world.catalog, recipe), Routes.point(d.points[0])):
			return false
		order = WorkOrders.current(world, socket)
	var before: float = float(order.work_done)
	var completed: bool = WorkOrders.advance(world, socket, executor, dt)
	if order.recipe == "gate_rebuild":
		if completed:
			_set_health(s, d, float(d.max))
			s.open = true
			world.rebuild_routes()
	else:
		var healed: float = (float(order.work_done) - before) * float(world.balance.gate_repair_rate)
		_set_health(s, d, minf(float(d.max), hp + healed))
		if hp <= 0 and health(s, d) > 0:
			s.open = true
			world.rebuild_routes()
		if health(s, d) >= float(d.max) and WorkOrders.pending(order):
			# Discard unused capacity now, so later damage requires another batch.
			completed = WorkOrders.advance(world, socket, executor, float(order.work_required) - float(order.work_done))
	sync(world)
	return completed


static func block(world: RefCounted, target: String, reason: String) -> void:
	WorkOrders.block(world, "repair:" + target, reason)


static func destroy(world: RefCounted, target: String) -> void:
	WorkOrders.cancel(world, "repair:" + target, true)
	sync(world)


static func cancel(world: RefCounted, socket: String) -> bool:
	if not socket.begins_with("repair:") or not WorkOrders.cancel(world, socket):
		return false
	var target: String = socket.trim_prefix("repair:")
	var d: Dictionary = describe(world.catalog, target)
	if not d.is_empty():
		for a: Dictionary in world.survivors:
			if a.job == d.id and a.order in ["Roadwork", "Passage", "Repair"]:
				world.finish_job(a, true)
	sync(world)
	return true


static func sync(world: RefCounted) -> void:
	world.repair_reserved = false
	for id: String in world.properties:
		if WorkOrders.pending(WorkOrders.current(world, "repair:gate:" + id)):
			world.repair_reserved = true
			world.gate_repair_target = id
	for id: String in world.passages:
		world.passages[id].repair_reserved = WorkOrders.pending(WorkOrders.current(world, "repair:passage:" + id))
	for id: String in world.roadworks:
		world.roadworks[id].repair_reserved = WorkOrders.pending(WorkOrders.current(world, "repair:road:" + id))
