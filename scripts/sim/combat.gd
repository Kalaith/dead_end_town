extends RefCounted
const Spacing = preload("res://scripts/sim/combat_spacing.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")
const Screecher = preload("res://scripts/sim/screecher.gd")
const Spitter = preload("res://scripts/sim/spitter.gd")
const Vehicle = preload("res://scripts/sim/vehicle.gd")
const Facility = preload("res://scripts/sim/facility.gd")
const Acoustics = preload("res://scripts/sim/noise.gd")
const Runner = preload("res://scripts/sim/runner.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Firearms = preload("res://scripts/sim/firearms.gd")
const ZombieTypes = preload("res://scripts/sim/zombie_types.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Neighbourhood = preload("res://scripts/sim/neighbourhood.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const Wandering = preload("res://scripts/sim/wandering.gd")
const Raiding = preload("res://scripts/sim/raiding.gd")
const Roadworks = preload("res://scripts/sim/roadworks.gd")
## Spatial combat and bounded AI. Every actor stays active off camera.
## Both are measured from the area's own home markers, so every area's gate guard works the same way.
const GUARD_LINE_INSET: float = 15.0

static func danger(world: RefCounted, pos: Vector2, radius: float) -> bool:
	for z: Dictionary in world.zombies:
		if float(z.hp) > 0 and pos.distance_to(z.pos) < radius:
			return true
	return false


static func strike(world: RefCounted, attacker: Dictionary, direction: Vector2) -> void:
	if Firearms.civilian(attacker) or (attacker.id == "you" and not str(world.carry.patient).is_empty()) or (world.rescue_jobs.has(attacker.id) and world.rescue_jobs[attacker.id].phase == "carry"):
		return
	if float(attacker.cooldown) > 0 or float(attacker.hp) <= 0:
		return
	if direction.is_zero_approx():
		direction = attacker.facing
	direction = direction.normalized()
	var weapon: Dictionary = Equipment.stats(world, attacker)
	attacker.cooldown = float(weapon.cooldown)
	attacker.swing = 0.18
	attacker.facing = direction
	var candidates: Array[Dictionary] = []
	for z: Dictionary in world.zombies:
		var offset: Vector2 = z.pos - attacker.pos
		if float(z.hp) <= 0 or offset.length() > float(weapon.reach):
			continue
		if direction.dot(offset.normalized()) < float(weapon.cone) or not world.routes.line_clear(attacker.pos, z.pos, true):
			continue
		candidates.append(z)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return attacker.pos.distance_squared_to(a.pos) < attacker.pos.distance_squared_to(b.pos))
	for i: int in range(mini(candidates.size(), int(weapon.targets))):
		var target: Dictionary = candidates[i]
		var damage: float = float(weapon.damage) * Runner.recovery_damage_multiplier(target)
		target.hp = maxf(0, float(target.hp) - damage)
		target.flash = 0.18
		Runner.hit(world, target, damage)
		Screecher.interrupt(world, target)
		Spitter.interrupt(world, target)
		target.cooldown = maxf(float(target.cooldown), 0.45)
		target.pos = world.routes.move(target.pos, target.pos + direction * float(weapon.knockback), float(weapon.knockback))
	if not candidates.is_empty():
		Acoustics.emit(world, attacker.id, "impact", attacker.pos)



static func step(world: RefCounted, dt: float) -> void:
	for a: Dictionary in world.survivors:
		if float(a.hp) <= 0:
			if a.activity != "Down - carry to shelter":
				world.note(a.name + " is down. Carry them to a clear shelter.")
			a.activity = "Down - carry to shelter"
			continue
		if a.order not in ["Rescue", "Field"] and not Vehicle.occupant(world, a):
			_survivor(world, a, dt)
	for z: Dictionary in world.zombies:
		if float(z.hp) > 0:
			_zombie(world, z, dt)
			if float(world.player.hp) <= 0:
				return
	Spitter.advance(world, dt)
	Raiding.sweep(world)


static func _survivor(world: RefCounted, a: Dictionary, dt: float) -> void:
	var previous: String = a.activity
	var sweep: Dictionary = Boss.sweep_threat(world, a.pos)
	if bool(sweep.get("active", false)):
		var sweep_spot: Vector2 = Spacing.sweep_escape(world, a.pos, sweep, _survivor_speed(world, a))
		if sweep_spot.is_finite() and not sweep_spot.is_equal_approx(a.pos):
			a.activity = "Dodging Warden sweep"
			_walk(world, a, sweep_spot, dt, _survivor_speed(world, a))
		else:
			a.activity = "Warden sweep escape blocked"
		return
	var slam_dodge: Dictionary = Boss.slam_dodge(world, a.pos)
	if bool(slam_dodge.active):
		var slam_spot: Vector2 = slam_dodge.spot
		if slam_spot.is_finite() and not slam_spot.is_equal_approx(a.pos):
			a.activity = "Dodging ground slam"
			_walk(world, a, slam_spot, dt, _survivor_speed(world, a))
		else:
			a.activity = "Ground slam escape blocked"
		return
	# Visible Runner and boss lanes join spit hazards in the same local, duty-preserving footwork.
	var dodge: Dictionary = Spacing.dodge(world, a.pos)
	if bool(dodge.active):
		var clear_spot: Vector2 = dodge.spot
		if clear_spot.is_finite() and not clear_spot.is_equal_approx(a.pos):
			a.activity = "Dodging charge" if bool(dodge.charge) else "Dodging spit"
			_walk(world, a, clear_spot, dt, _survivor_speed(world, a))
		else:
			a.activity = "Charge escape blocked" if bool(dodge.charge) else "Spit escape blocked"
		return
	if a.duty.get("recovering", false):
		_retreat(world, a, dt)
		return
	var free: bool = a.order == "Idle" and a.duty.role == "general"
	var guarding: bool = a.order == "Guard"
	var anchor: Vector2 = a.anchor
	if free:
		if float(a.hp) < float(world.balance.survivor_health) and HomeRest.present(world, a) and HomeRest.safe(world) and not danger(world, a.pos, 150):
			a.duty.recovering = true
			_retreat(world, a, dt)
			return
		if a.duty.retry >= float(world.balance.work_retry_seconds) or a.duty.retry <= 0:
			a.anchor = _patrol(world, a)
		anchor = a.anchor
		guarding = not Firearms.civilian(a) and HomeRest.present(world, a)
	elif guarding or a.order == "Home":
		anchor = Routes.point(world.balance.mara_start)
	match a.order:
		"Follow", "Engage":
			anchor = world.player.pos + Vector2(-38, 24)
		"Build", "Garden", "Workshop", "Ammo":
			anchor = world.routes.point(world.definition(a.job).site)
	var target: Dictionary = {}
	var threats: Array[Dictionary] = []
	var best: float = 220 if a.order == "Engage" or (free and guarding) else 150
	var search_radius: float = best
	var line_target: Dictionary = {}
	var line_best: float = INF
	var windup_target: Dictionary = {}
	var windup_best: float = INF
	var posted_defender: bool = guarding or a.order in ["Guard", "Home", "Roadguard"]
	if not Firearms.civilian(a):
		var reach: float = Equipment.stats(world, a).reach
		for z: Dictionary in world.zombies:
			var distance: float = a.pos.distance_to(z.pos)
			if z.hp <= 0 or distance > maxf(search_radius, world.balance.crowd_radius):
				continue
			if not world.routes.line_clear(a.pos, z.pos, true):
				continue
			# Barricades allow a strike over the top but keep the pack from closing in.
			if distance <= world.balance.crowd_radius and world.routes.barriers_clear(a.pos, z.pos):
				threats.append(z)
			if distance < best and (free or z.pos.distance_to(anchor) < 180 or distance < 90):
				target = z
				best = distance
			if not posted_defender or distance >= reach or not (free or z.pos.distance_to(anchor) < 180 or distance < 90):
				continue
			if _guard_line_attacker(world, a, z) and distance < line_best:
				line_target = z
				line_best = distance
			elif _dangerous_windup(z) and distance < windup_best:
				windup_target = z
				windup_best = distance
	if not line_target.is_empty():
		target = line_target
		best = line_best
	elif not windup_target.is_empty():
		target = windup_target
		best = windup_best
	var crowded: bool = threats.size() >= int(world.balance.crowd_size)
	# A patrol can see the group before its usual engagement distance. Approach
	# the nearest edge slowly instead of sprinting at a more distant patrol mark.
	if free and crowded and target.is_empty():
		best = INF
		for z: Dictionary in threats:
			var distance: float = a.pos.distance_to(z.pos)
			if distance < best:
				best = distance
				target = z
	if not target.is_empty():
		a.activity = "Defending"
		var reach: float = Equipment.stats(world, a).reach
		var flanked: bool = Spacing.flanked(world, a.pos, threats)
		var speed: float = _survivor_speed(world, a)
		if best < reach:
			strike(world, a, a.pos.direction_to(target.pos))
		if flanked or (crowded and best < reach + 20.0 and a.cooldown > 0):
			var gap: Vector2 = Spacing.opening(world, a.pos, threats)
			if gap != a.pos:
				a.activity = "Breaking out" if flanked else "Giving ground"
				_walk(world, a, gap, dt, speed * float(world.balance.crowd_backstep_speed))
				# Keep a shield facing the pack between swings.
				if a.swing <= 0:
					a.facing = a.pos.direction_to(target.pos)
			return
		if best < reach:
			return
		if a.order not in ["Guard", "Roadguard"] or (a.order == "Guard" and target.pos.y < Routes.point(world.balance.home_alert_center).y - GUARD_LINE_INSET):
			if crowded:
				a.activity = "Keeping distance"
				if a.cooldown > 0:
					return
				speed *= float(world.balance.crowd_approach_speed)
			_walk(world, a, target.pos, dt, speed)
		elif a.order == "Roadguard" and a.pos.distance_to(anchor) > 4:
			_walk(world, a, anchor, dt, speed)
		return
	if (a.order in ["Build", "Garden", "Workshop", "Roadwork", "Passage", "Repair", "Ammo", "Clinic", "Greenhouse", "Van"] and (danger(world, anchor, 170) or a.duty.clear_left > 0)) or (Firearms.civilian(a) and danger(world, a.pos, 170)):
		anchor = Routes.point(world.balance.home_respawn)
		a.activity = "Sheltering - work preserved"
	else:
		a.activity = a.order
		if free:
			a.activity = a.duty.get("patrol", "Watching for trouble")
		match a.order:
			"Build":
				a.activity = "Working " + a.job
			"Garden":
				a.activity = "Tending garden" if world.garden_done else "Building garden"
			"Workshop":
				a.activity = "Workshop work" if (world.workshop.started and not world.workshop.done) or (world.workshop.armour_started and not world.workshop.armour_done) else "Workshop ready - approve next job"
				if world.workshop.armour_done:
					a.activity = "Workshop work complete"
			"Greenhouse":
				a.activity = "Tending greenhouse" if world.greenhouse.done else "Restoring greenhouse"
			"Clinic":
				a.activity = "Treating at clinic" if world.clinic.done else "Restoring clinic"
			"Ammo":
				a.activity = "Crafting bullets" if Firearms.reserved(world) else "Bullet bench"
				if not world.production.reason.is_empty():
					a.activity = world.production.reason
				if not Facility.state(world, "munitions").claimed or not world.safe_connected("munitions"):
					a.activity = "Bullet crafting paused - reclaim the workshop route"
					anchor = Routes.point(world.balance.home_respawn)
			"Passage":
				a.activity = "Passage build/repair"
			"Roadwork":
				a.activity = "Road defence work"
	if a.order in ["Build", "Garden", "Workshop", "Roadwork", "Passage", "Repair", "Ammo", "Clinic", "Greenhouse", "Van"] and a.duty.retry > 0 and not a.activity.begins_with("Sheltering"):
		a.activity = previous
		return
	var productive: bool = (a.order == "Greenhouse" and world.greenhouse.done) or (a.order == "Garden" and world.garden_done) or (a.order == "Workshop" and world.workshop.done) or a.order == "Ammo" or (a.order == "Clinic" and world.clinic.done)
	if productive and not a.activity.begins_with("Sheltering"):
		if not world.safe_connected(a.job):
			a.activity = "Work paused - secure the physical home route"
			return
		if a.pos.distance_to(anchor) > 24:
			var areas: Array[Rect2] = Neighbourhood.work_areas(world)
			var next: Vector2 = anchor if world.routes.safe_travel_clear(a.pos, anchor, areas) else world.routes.safe_waypoint(a.pos, anchor, areas)
			if next.is_equal_approx(a.pos):
				a.activity = "No safe work route - bring this person inside"
				a.duty.retry = float(world.balance.work_retry_seconds)
				return
			_walk(world, a, next, dt, _survivor_speed(world, a))
		return
	if a.pos.distance_to(anchor) > (4.0 if a.order == "Roadguard" else 24.0):
		var old: Vector2 = a.pos
		_walk(world, a, anchor, dt, _survivor_speed(world, a))
		if old.is_equal_approx(a.pos) and not a.activity.begins_with("Sheltering"):
			a.activity = "Route blocked - check gate"
			if not free:
				a.duty.retry = float(world.balance.work_retry_seconds)
	elif a.order == "Home":
		a.order = "Guard"
		a.activity = "Guard"


## Pick a reachable threat around held ground, even when a fence blocks direct sight.
## Reconsider on the work clock. Nearby combat still reacts every simulation tick.
static func _patrol(world: RefCounted, a: Dictionary) -> Vector2:
	var home: Vector2 = Routes.point(world.balance.home_respawn)
	var post: Vector2 = Routes.point(world.balance.mara_start)
	var civilian: bool = Firearms.civilian(a)
	var inside: bool = HomeRest.present(world, a)
	var sealed: bool = inside and not world.properties.home.open and world.properties.home.gate_hp > 0
	if sealed:
		for link: Dictionary in world.catalog.passages:
			if "home" in link.requires and world.passages[link.id].open:
				sealed = false
				break
	if not civilian and not sealed:
		var target: Vector2 = _hunt(world, a)
		if target.is_finite():
			a.duty.patrol = "Clearing zombies"
			return target
	if civilian:
		a.duty.patrol = "Waiting for safe work"
		return home if inside or world.routes.within_walk(a.pos, home, world.balance.patrol_path_limit) else a.pos
	if sealed:
		a.duty.patrol = "Watching the closed gate"
		return post
	a.duty.patrol = "Patrolling the neighbourhood"
	var stops: Array[Vector2] = [post]
	for p: Dictionary in world.catalog.properties:
		if p.id != "home" and world.properties[p.id].claimed:
			stops.append(Routes.point(p.site))
	var gate: Vector2 = Routes.point(world.definition("home").gate)
	stops.append(gate + home.direction_to(gate) * 70.0)
	var index: int = int(a.duty.get("stop", world.survivors.find(a))) % stops.size()
	for offset: int in range(stops.size()):
		var next: int = (index + offset) % stops.size()
		var spot: Vector2 = stops[next]
		if a.pos.distance_to(spot) > 28 and world.routes.within_walk(a.pos, spot, world.balance.patrol_path_limit):
			a.duty.stop = next
			return spot
	a.duty.patrol = "Watching for trouble"
	return a.pos


static func _hunt(world: RefCounted, a: Dictionary) -> Vector2:
	var radius: float = world.balance.patrol_range
	var posts: Array[Vector2] = []
	for p: Dictionary in world.catalog.properties:
		if world.properties[p.id].claimed:
			posts.append(Routes.point(p.site))
	var candidates: Array[Dictionary] = []
	for z: Dictionary in world.zombies:
		if float(z.hp) <= 0 or z.home == Boss.HOME or a.pos.distance_to(z.pos) > radius:
			continue
		for post: Vector2 in posts:
			if post.distance_to(z.pos) <= radius:
				candidates.append(z)
				break
	candidates.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return a.pos.distance_squared_to(left.pos) < a.pos.distance_squared_to(right.pos))
	for z: Dictionary in candidates:
		if world.routes.within_walk(a.pos, z.pos, world.balance.patrol_path_limit):
			return z.pos
	return Vector2.INF


static func _retreat(world: RefCounted, a: Dictionary, dt: float) -> void:
	var shelter: Vector2 = Routes.point(world.balance.home_respawn)
	var closest: float = 110.0
	var threat: Dictionary = {}
	for z: Dictionary in world.zombies:
		var distance: float = a.pos.distance_to(z.pos)
		if float(z.hp) > 0 and distance < closest and world.routes.line_clear(a.pos, z.pos):
			closest = distance
			threat = z
	if not threat.is_empty():
		a.activity = "Falling back"
		# Keep the route home when pursued. Blindly backing away from the nearest
		# zombie can drive a survivor into a fence or deeper into the next pack.
		if not Firearms.civilian(a) and closest < float(Equipment.stats(world, a).reach):
			strike(world, a, a.pos.direction_to(threat.pos))
		var next: Vector2 = shelter if world.routes.travel_clear(a.pos, shelter) else world.routes.waypoint(a.pos, shelter)
		var away: Vector2 = threat.pos.direction_to(a.pos)
		if not next.is_equal_approx(a.pos) and (away.dot(a.pos.direction_to(next)) >= -0.2 or threat.hp <= 0):
			_walk(world, a, next, dt, _survivor_speed(world, a))
			return
		for angle: float in [0.0, PI / 4, -PI / 4, PI / 2, -PI / 2]:
			var escape: Vector2 = a.pos + away.rotated(angle) * 48.0
			if world.routes.travel_clear(a.pos, escape):
				_walk(world, a, escape, dt, _survivor_speed(world, a))
				return
	if world.clinic.patients.has(a.id) and a.pos.distance_to(Routes.point(world.definition("clinic").site)) < 70:
		a.activity = "Waiting for clinic care"
		return
	if HomeRest.present(world, a) and HomeRest.safe(world):
		# Step back from the gate and spread out around the porch while recovering.
		var index: int = world.survivors.find(a)
		var bed: Vector2 = shelter + Vector2((-1 if index % 2 == 0 else 1) * (65 + 64 * (index / 2)), 24)
		if a.pos.distance_to(bed) > 4 and Routes.rectangle(world.definition("home").rect).has_point(bed) and world.routes.travel_clear(a.pos, bed):
			_walk(world, a, bed, dt, _survivor_speed(world, a))
		a.activity = HomeRest.request_rest(world, a, dt)
		return
	a.activity = "Retreating home"
	var old: Vector2 = a.pos
	_walk(world, a, shelter, dt, _survivor_speed(world, a))
	if old.is_equal_approx(a.pos):
		a.activity = "Waiting for home to be safe" if HomeRest.present(world, a) else "Retreat blocked · check gates"


## A recently struck line attacker is identifiable at an actually damaged post.
static func _guard_line_attacker(world: RefCounted, defender: Dictionary, z: Dictionary) -> bool:
	if float(z.cooldown) <= 0:
		return false
	var margin: float = float(world.balance.barricade_attack_reach) + Routes.RADIUS
	if defender.order == "Roadguard":
		for d: Dictionary in world.catalog.barricades:
			if defender.anchor.distance_to(Roadworks.guard_post(world, d)) > 10.0:
				continue
			var state: Dictionary = world.roadworks[d.id]
			if not Roadworks.active(state) or float(state.hp) >= float(world.balance.barricade_health):
				return false
			return _on_attacker_side(Routes.rectangle(d.rect), defender.pos, z.pos, margin)
		return false
	if defender.order not in ["Guard", "Home"]:
		return false
	var state: Dictionary = world.properties.home
	if bool(state.open) or float(state.gate_hp) <= 0 or float(state.gate_hp) >= float(world.balance.gate_health):
		return false
	var home: Dictionary = world.definition("home")
	var gate: Vector2 = Routes.point(home.gate)
	var fence_y: float = gate.y if gate.y == float(home.rect[1]) else gate.y - 8.0
	var rect := Rect2(gate.x - 44.0, fence_y, 88.0, 8.0)
	return _on_attacker_side(rect, defender.pos, z.pos, margin)


## Restrict breach priority to the side facing away from this defender's post.
static func _on_attacker_side(rect: Rect2, defender: Vector2, attacker: Vector2, margin: float) -> bool:
	var center: Vector2 = rect.get_center()
	if rect.size.x < rect.size.y:
		var guard_side: float = signf(defender.x - center.x)
		var attacker_side: float = signf(attacker.x - center.x)
		return guard_side != 0 and attacker_side == -guard_side and absf(attacker.x - center.x) <= rect.size.x * 0.5 + margin and attacker.y >= rect.position.y - margin and attacker.y <= rect.end.y + margin
	var guard_side: float = signf(defender.y - center.y)
	var attacker_side: float = signf(attacker.y - center.y)
	return guard_side != 0 and attacker_side == -guard_side and absf(attacker.y - center.y) <= rect.size.y * 0.5 + margin and attacker.x >= rect.position.x - margin and attacker.x <= rect.end.x + margin


static func _dangerous_windup(z: Dictionary) -> bool:
	if z.get("kind") == "screecher":
		var screecher: Dictionary = z.get("screecher", {})
		return screecher.get("phase", "") == "inhale"
	if z.get("kind") == "spitter":
		var spitter: Dictionary = z.get("spitter", {})
		return spitter.get("phase", "") == "aim"
	return false


static func _walk(world: RefCounted, a: Dictionary, target: Vector2, dt: float, speed: float) -> void:
	var next: Vector2 = target if world.routes.travel_clear(a.pos, target) else world.routes.waypoint(a.pos, target)
	if float(a.swing) <= 0:
		a.facing = a.pos.direction_to(next)
	a.pos = world.routes.move(a.pos, next, speed * dt)


static func _zombie(world: RefCounted, z: Dictionary, dt: float) -> void:
	# Nearby living people override wandering, even during an unfinished roam heading.
	var target: Dictionary = {}
	var best: float = float(ZombieTypes.kind(world.catalog, z).get("notice_range", world.balance.zombie_notice_range))
	for a: Dictionary in [world.player] + world.survivors:
		var distance: float = z.pos.distance_to(a.pos)
		if float(a.hp) > 0 and (distance < best or (not target.is_empty() and distance == best and str(a.id) < str(target.id))):
			target = a
			best = distance
	var guard: bool = Boss.guards(world, z)
	if guard:
		target = Boss.leashed(world, target)
	Acoustics.observe(world, z, target)
	if Boss.attack_step(world, z, target, dt):
		return
	if Runner.step(world, z, target, dt):
		return
	if Screecher.step(world, z, target, dt):
		return
	if Spitter.step(world, z, target, dt):
		return
	if not target.is_empty() and best < 29.0 and world.routes.line_clear(z.pos, target.pos) and float(z.cooldown) <= 0 and not Vehicle.occupant(world, target):
		target.hp = maxf(0.0, float(target.hp) - incoming_damage(world, target, z.pos, z))
		target.flash = 0.18
		z.cooldown = ZombieTypes.stat(world.catalog, z, "cooldown")
		return
	if float(z.cooldown) < 0.7:
		if guard and target.is_empty():
			Boss.return_to_post(world, z, dt)
		elif target.is_empty():
			var investigation: Dictionary = Acoustics.destination(world, z)
			if not investigation.is_empty():
				var point: Vector2 = investigation.position
				if z.pos.distance_to(point) > 12:
					var next: Vector2 = point if world.routes.travel_clear(z.pos, point) else world.routes.waypoint(z.pos, point)
					# If no path is open, approach the obstruction physically.
					Wandering.advance(world, z, point if next.is_equal_approx(z.pos) else next, dt)
			elif z.raid:
				Raiding.step(world, z, dt)
			else:
				Wandering.step(world, z, dt)
		elif not Spitter.holds(world, z, target):
			Wandering.advance(world, z, target.pos, dt)


static func _survivor_speed(world: RefCounted, a: Dictionary) -> float:
	return float(world.balance.survivor_speed) * Equipment.speed(world, a)


static func incoming_damage(world: RefCounted, target: Dictionary, source: Vector2, attacker: Dictionary = {}) -> float:
	var damage: float = ZombieTypes.stat(world.catalog, attacker, "damage")
	if Equipment.protected(world, target):
		damage *= float(world.balance.armour_damage_multiplier)
	if Equipment.shielded(world, target) and target.facing.dot(target.pos.direction_to(source)) > 0.2:
		damage *= float(world.balance.shield_damage_multiplier)
	return damage
