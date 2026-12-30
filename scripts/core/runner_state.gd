extends RefCounted
const Rules = preload("res://addons/hatchery/core/data_rules.gd")
const Runner = preload("res://scripts/sim/runner.gd")


static func content(data: Dictionary, errors: Array[String]) -> void:
	if not data.get("zombies", {}).get("types", {}).get("runner") is Dictionary:
		errors.append("Runner kind is required.")
		return
	var rules := Rules.new(errors, "Runner")
	for type_id: String in data.zombies.types:
		if data.zombies.types[type_id] is Dictionary and data.zombies.types[type_id].has("lunge_range"):
			for key: String in ["lunge_range", "lunge_tell", "lunge_distance", "lunge_speed", "lunge_recovery", "lunge_cooldown"]:
				rules.number_between(data.zombies.types[type_id], key, 0.01, 1000.0)
		if type_id == "warden" and data.zombies.types[type_id] is Dictionary:
			var sweep: Dictionary = data.zombies.types[type_id]
			rules.number_between(sweep, "second_phase_health_ratio", 0.01, 0.99)
			rules.number_between(sweep, "sweep_range", 30.0, 500.0)
			rules.number_between(sweep, "sweep_half_angle_degrees", 10.0, 85.0)
			for key: String in ["sweep_tell", "sweep_active", "sweep_recovery", "sweep_cooldown", "sweep_damage"]:
				rules.number_between(sweep, key, 0.01, 1000.0)
		if type_id == "breaker" and data.zombies.types[type_id] is Dictionary:
			rules.number_between(data.zombies.types[type_id], "lunge_brace_hit_threshold", 0.01, 1000.0)
			rules.number_between(data.zombies.types[type_id], "lunge_brace_extension", 0.01, 1.0)
		if type_id == "foreman" and data.zombies.types[type_id] is Dictionary:
			var slam: Dictionary = data.zombies.types[type_id]
			rules.number_between(slam, "slam_tell", 0.01, 1000.0)
			rules.number_between(slam, "slam_radius", 30.0, 1000.0)
			rules.number_between(slam, "slam_damage", 0.01, 1000.0)
			rules.number_between(slam, "slam_recovery", 0.01, 1000.0)
			rules.number_between(slam, "slam_cooldown", 0.01, 1000.0)
	for property: Dictionary in data.properties:
		if not property.has("resident_kinds"):
			continue
		if not property.resident_kinds is Array or property.resident_kinds.size() != property.reinforcements.size():
			errors.append("Resident kinds must match reinforcement positions.")
			continue
		for kind: Variant in property.resident_kinds:
			if not kind is String or not data.zombies.types.has(kind):
				errors.append("Unknown resident kind.")


static func valid(z: Dictionary, catalog: Dictionary) -> bool:
	var config: Variant = catalog.zombies.types.get(z.get("kind", catalog.zombies.default))
	if not config is Dictionary or not config.has("lunge_range"):
		return not z.has("runner")
	if not z.has("runner"):
		return true
	if not z.runner is Dictionary:
		return false
	var state: Dictionary = z.runner
	if state.get("phase") not in ["idle", "tell", "dash", "recover", "sweep_tell", "sweep", "sweep_recover", "slam_tell", "slam_recover"]:
		return false
	var is_warden: bool = z.get("kind") == "warden"
	var is_foreman: bool = z.get("kind") == "foreman"
	if state.phase in ["sweep_tell", "sweep", "sweep_recover"] and (not is_warden or not config.has("sweep_range")):
		return false
	if state.phase in ["slam_tell", "slam_recover"] and (not is_foreman or not config.has("slam_radius")):
		return false
	if not is_warden and (state.has("next_attack") or state.has("sweep_hits")):
		return false
	if state.has("next_attack") and (not is_warden or state.next_attack not in ["charge", "sweep"]):
		return false
	if state.has("sweep_hits"):
		if not state.sweep_hits is Array:
			return false
		var hit_ids: Array = state.sweep_hits
		var unique_ids: Dictionary = {}
		for id: Variant in hit_ids:
			if not is_warden or not id is String or str(id).is_empty() or unique_ids.has(id):
				return false
			unique_ids[id] = true
	var has_slam_state: bool = state.has("slam_retry") or state.has("slam_hits") or state.has("slam_hit")
	if has_slam_state:
		if not is_foreman or not Rules.finite(state.get("slam_retry")) or float(state.slam_retry) < 0 or float(state.slam_retry) > float(config.slam_cooldown):
			return false
		if not state.get("slam_hits") is Array or not state.get("slam_hit") is bool:
			return false
		var slam_ids: Dictionary = {}
		for id: Variant in state.slam_hits:
			if not id is String or str(id).is_empty() or slam_ids.has(id):
				return false
			slam_ids[id] = true
		if state.phase == "slam_tell" and (bool(state.slam_hit) or not state.slam_hits.is_empty()):
			return false
		if state.phase == "slam_recover" and not bool(state.slam_hit):
			return false
	elif state.phase in ["slam_tell", "slam_recover"]:
		return false
	if has_slam_state and not is_foreman:
		return false
	for key: String in ["left", "distance", "retry", "dx", "dy"]:
		if not Rules.finite(state.get(key)):
			return false
	if state.has("brace_extended") and not state.brace_extended is bool:
		return false
	if bool(state.get("brace_extended", false)) and z.get("kind") != "breaker":
		return false
	var direction := Vector2(float(state.dx), float(state.dy))
	if absf(direction.length() - 1.0) > 0.001 or float(state.retry) < 0 or float(state.retry) > float(config.lunge_cooldown):
		return false
	if float(state.distance) < 0 or float(state.distance) > float(config.lunge_distance) or float(state.left) < 0:
		return false
	if state.phase == "tell":
		var tell_limit: float = float(config.lunge_tell)
		if z.get("kind") == "breaker" and bool(state.get("brace_extended", false)):
			tell_limit += float(config.lunge_brace_extension)
		return float(state.left) <= tell_limit and float(state.distance) == 0
	if state.phase == "recover":
		return float(state.left) <= float(config.lunge_recovery) and float(state.distance) == 0
	if state.phase == "sweep_tell":
		return float(state.left) <= float(config.sweep_tell) and float(state.distance) == 0
	if state.phase == "sweep":
		return float(state.left) <= float(config.sweep_active) and float(state.distance) == 0
	if state.phase == "sweep_recover":
		return float(state.left) <= float(config.sweep_recovery) and float(state.distance) == 0
	if state.phase == "slam_tell":
		return float(state.left) <= float(config.slam_tell) and float(state.distance) == 0
	if state.phase == "slam_recover":
		return float(state.left) <= float(config.slam_recovery) and float(state.distance) == 0
	return float(state.left) == 0 and (state.phase == "dash" or float(state.distance) == 0)


## Upgrade living stand-ins in place, retaining IDs, positions and depleted residents.
static func migrate(data: Dictionary, catalog: Dictionary) -> bool:
	if not data.get("zombies") is Array:
		return false
	var kinds: Dictionary = {}
	for property: Dictionary in catalog.properties:
		if property.has("resident_kinds"):
			for i: int in range(property.resident_kinds.size()):
				kinds["resident_%s_%d" % [property.id, i]] = property.resident_kinds[i]
	for z: Variant in data.zombies:
		if not z is Dictionary or not Rules.finite(z.get("hp")):
			return false
		if kinds.get(z.get("id")) == "runner" and not z.has("kind") and float(z.hp) > 0:
			z.kind = "runner"
			z.name = "Runner"
			z.hp = minf(float(z.hp), float(catalog.zombies.types.runner.health))
		var kind_id: String = str(z.get("kind", catalog.zombies.default))
		if catalog.zombies.types.has(kind_id) and catalog.zombies.types[kind_id].has("lunge_range") and not z.has("runner"):
			z.runner = Runner.initial()
	return true
