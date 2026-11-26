extends SceneTree
## Scripted run to the ending: a headless bot plays every area in campaign order. In each it first reclaims the
## area's `objective.reclaim` lots (clear the yard, search the porch, claim it), then fights its way to the boss,
## kills it, takes the exit and travels on, until the last exit ends the campaign (--rush skips the reclaim). It fails
## on a stall (no progress toward the current objective), an unreachable boss or exit, or running out of time.
## Once every listed lot is safely connected it also prepares: it approves and works the garden beds and tends them
## for the area's harvest, then restores the workshop and its armour and deploys the recovered weapon, iron armour and
## shield on the player at the bench. Before each boss it prints a readiness line (the first unmet condition, the lot
## or passage blocking it, and the time spent preparing), and at the end one row per area with the time spent
## preparing, fighting and travelling, and the heals and recoveries there.
## It finds blockers before a human playtest; it does not judge balance. By default it tops the player's health
## up and recovers from defeat (counted in the report); pass --fair to stop at the first defeat instead.
## Run: Godot --headless --path . --script res://tools/bot_ending.gd [-- --seeds=1,2,3] [--fair] [--trace] [--rush]
## --trace prints where the player is once a simulated minute.
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const AreaTravel = preload("res://scripts/core/area_travel.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Defeat = preload("res://scripts/sim/defeat.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const SliceObjective = preload("res://scripts/sim/slice_objective.gd")
const Neighbourhood = preload("res://scripts/sim/neighbourhood.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const FoodGrowing = preload("res://scripts/sim/food_growing.gd")
const WorkOrders = preload("res://scripts/sim/work_orders.gd")
const WorkRecipes = preload("res://scripts/sim/work_recipes.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")
const Carrying = preload("res://scripts/sim/carrying.gd")
## Simulated seconds an area may spend connecting its yards before the bot goes for the boss anyway.
const CONNECT_SECONDS: float = 600.0
## Simulated seconds an area may spend preparing (garden, workshop, equipment) before the bot goes for the boss anyway.
const PREPARE_SECONDS: float = 900.0
## A connecting step that makes no progress this long is reported and skipped.
const GIVE_UP_SECONDS: float = 60.0
const STEP: float = 0.1
const AREA_MINUTES: float = 30.0
const STALL_SECONDS: float = 120.0
const PROGRESS: float = 60.0
const SAVE_PATH: String = "user://bot_ending.json"
var failures: int = 0
var fair: bool = false
var trace: bool = false
var rush: bool = false


func _init() -> void:
	var seeds: Array[int] = [1, 2, 3]
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seeds="):
			seeds.clear()
			for part: String in argument.trim_prefix("--seeds=").split(","):
				seeds.append(int(part))
		elif argument == "--fair":
			fair = true
		elif argument == "--trace":
			trace = true
		elif argument == "--rush":
			rush = true
	for value: int in seeds:
		_run(value)
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)


## One run from a new street to the ending screen.
func _run(value: int) -> void:
	var data: Dictionary = Catalog.read()
	var world: RefCounted = World.new(data)
	world.roam_rng.seed = value
	var saves: RefCounted = _saves(data)
	var report: Dictionary = {"heals": 0, "recoveries": 0, "lowest": float(world.balance.player_health), "areas": []}
	while true:
		var outcome: String = _play_area(world, report)
		if outcome == "ended":
			print("pass  seed %d reaches the ending (%s)" % [value, _summary(report)])
			_print_areas(value, report)
			return
		if outcome != "travel":
			_fail("seed %d in %s: %s (%s)" % [value, world.area, outcome, _summary(report)])
			_print_areas(value, report)
			return
		var next: Dictionary = Catalog.read(world.travel_requested)
		var arrived: RefCounted = AreaTravel.travel(world, saves, next)
		if arrived == null:
			_fail("seed %d: travel from %s to %s failed" % [value, world.area, world.travel_requested])
			return
		print("      seed %d: %s done at %ds, on to %s" % [value, world.area, int(world.elapsed), next.area.id])
		world = arrived
		saves = _saves(next)


func _saves(data: Dictionary) -> RefCounted:
	var saves := SaveState.new(data, SAVE_PATH)
	saves.store.enabled = false
	return saves


## Plays one area until it asks to travel ("travel"), ends the campaign ("ended") or fails (the reason).
func _play_area(world: RefCounted, report: Dictionary) -> String:
	var limit: float = world.elapsed + AREA_MINUTES * 60.0
	var row: Dictionary = {"area": world.area, "start": world.elapsed, "ready": -1.0, "boss_down": -1.0, "heals": report.heals, "recoveries": report.recoveries, "unmet": "", "blocker": ""}
	report.areas.append(row)
	var best: float = INF
	var since_progress: float = 0.0
	var objective: String = ""
	var last_work: float = _work_done(world) + float(world.provisions.harvested) + float(world.harvest)
	while world.elapsed < limit:
		if world.campaign_ended:
			_close_row(world, row, report)
			return "ended"
		if world.travel_requested != "":
			_close_row(world, row, report)
			return "travel"
		if world.defeat_pending or float(world.player.hp) <= 0:
			if fair:
				return "defeated"
			Defeat.recover(world)
			report.recoveries += 1
		report.lowest = minf(report.lowest, float(world.player.hp))
		if not fair and float(world.player.hp) < float(world.balance.player_health) * 0.5:
			world.player.hp = float(world.balance.player_health)
			report.heals += 1
		var boss: Dictionary = Boss.find(world)
		var alive: bool = not boss.is_empty() and float(boss.hp) > 0
		if not alive and float(row.boss_down) < 0.0 and float(row.ready) >= 0.0:
			row.boss_down = world.elapsed
		var target: Vector2 = boss.pos if alive else Boss.exit_rect(world.catalog).get_center()
		var label: String = "boss" if alive else "exit"
		var step: Dictionary = {} if rush else _reclaim_step(world)
		# A casualty on the player's back goes home first: carrying, the player cannot clear a yard.
		if Carrying.occupied(world):
			step = _recovery_steps(world)[0]
		# A team that arrived down is fetched as soon as home is held and clear, before the other lots are
		# reclaimed and the barricades built round them cut off the way back to the arrival point.
		elif not rush and _home_safe(world) and _away_casualties(world):
			step = _recovery_steps(world)[0]
		if step.is_empty() and not rush:
			if not report.has("connect_" + world.area):
				report["connect_" + world.area] = world.elapsed
			if world.elapsed - float(report["connect_" + world.area]) < CONNECT_SECONDS:
				step = _connect_step(world, report.get("skipped", []))
				if not step.is_empty() and since_progress > GIVE_UP_SECONDS:
					# Report a step the game will not take from here, and go on without it.
					if not report.has("skipped"):
						report.skipped = []
					report.skipped.append(str(step.label))
					print("      %s: gave up on %s at %s (last note: %s)" % [world.area, step.label, str(world.player.pos.round()), str(world.messages.back()) if not world.messages.is_empty() else ""])
					since_progress = 0.0
					step = _connect_step(world, report.skipped)
			if step.is_empty() and _all_connected(world):
				if not report.has("prepare_" + world.area):
					report["prepare_" + world.area] = world.elapsed
				if world.elapsed - float(report["prepare_" + world.area]) < PREPARE_SECONDS:
					step = _prepare_step(world, report.get("skipped", []))
					if not step.is_empty() and since_progress > GIVE_UP_SECONDS:
						if not report.has("skipped"):
							report.skipped = []
						report.skipped.append(str(step.label))
						print("      %s: gave up on %s at %s (last note: %s)" % [world.area, step.label, str(world.player.pos.round()), str(world.messages.back()) if not world.messages.is_empty() else ""])
						since_progress = 0.0
						step = _prepare_step(world, report.skipped)
		world.working = false
		if not step.is_empty():
			target = step.pos
			label = step.label
		elif not rush and not report.has("ready_" + world.area):
			report["ready_" + world.area] = true
			row.ready = world.elapsed
			row.unmet = SliceObjective.readiness(world)
			row.blocker = _blocker(world, row.unmet, report.get("skipped", []))
			print("      %s readiness before the boss at %ds (%ds preparing): %s%s" % [world.area, int(world.elapsed), int(world.elapsed - float(row.start)), row.unmet if not str(row.unmet).is_empty() else "met", (" [blocked at " + str(row.blocker) + "]") if not str(row.blocker).is_empty() else ""])
		if label != objective:
			objective = label
			best = INF
			since_progress = 0.0
		# Carrying, the player cannot swing: keep walking the casualty home instead of standing to fight.
		var foe: Dictionary = {} if Carrying.occupied(world) else _fight(world)
		var fighting: bool = not foe.is_empty()
		var foe_hp: float = float(foe.get("hp", 0.0))
		var holding: bool = false
		if not step.is_empty() and bool(step.get("hold", false)) and bool(step.act) and not fighting:
			world.move_input = Vector2.ZERO
			if str(world.carry.target).is_empty():
				world.interact()
			world.interacting = true
			holding = true
		elif not step.is_empty() and bool(step.get("rest", false)) and bool(step.act) and not fighting:
			world.move_input = Vector2.ZERO
			HomeRest.start(world)
		elif not step.is_empty() and bool(step.get("equip", false)) and bool(step.act) and not fighting:
			world.move_input = Vector2.ZERO
			_equip_player(world)
		elif not step.is_empty() and str(step.get("work", "")) == "work" and bool(step.act) and not fighting:
			world.move_input = Vector2.ZERO
			world.working = true
		elif not step.is_empty() and bool(step.act) and not fighting:
			world.move_input = Vector2.ZERO
			world.interact()
		elif not alive and Boss.at_exit(world):
			world.move_input = Vector2.ZERO
			world.interact()
		elif not fighting:
			_walk(world, target)
		var distance: float = world.player.pos.distance_to(target)
		if distance < best - PROGRESS:
			best = distance
			since_progress = 0.0
		else:
			since_progress += STEP
		if since_progress > STALL_SECONDS:
			return "stalled at %s, %s %d px away at %s" % [str(world.player.pos.round()), objective, int(distance), str(target.round())]
		if trace and fmod(world.elapsed, 60.0) < STEP:
			print("      %ds %s at %s, %s %d px, last note: %s" % [int(world.elapsed), world.area, str(world.player.pos.round()), objective, int(distance), str(world.messages.back()) if not world.messages.is_empty() else ""])
		world.step(STEP)
		if not holding:
			world.interacting = false
			world.release_interact()
		# A fight that lands blows is progress, and so is work that advances; one that cannot is a stall.
		if fighting and float(foe.hp) < foe_hp:
			since_progress = 0.0
		var work: float = _work_done(world) + float(world.provisions.harvested) + float(world.harvest)
		if work > last_work + 0.001:
			since_progress = 0.0
		last_work = work
	_close_row(world, row, report)
	return "out of time going for the %s" % objective


## The next preparing move once every listed lot is safely joined to home, in readiness order: approve, build and tend
## the garden beds; approve and restore the workshop, then its armour; then deploy the recovered gear on the player.
## {} when nothing more is wanted or can be done here.
func _prepare_step(world: RefCounted, skipped: Array = []) -> Dictionary:
	for step: Dictionary in _prepare_steps(world):
		if str(step.label) not in skipped:
			return step
	return {}


func _prepare_steps(world: RefCounted) -> Array[Dictionary]:
	var steps: Array[Dictionary] = _prepare_wants(world)
	# A wanted approval the stores cannot pay for: search an unlisted porch for materials first, as a player would.
	for step: Dictionary in steps:
		var label: String = str(step.label)
		if label.begins_with("approve ") and int(world.materials) < _cost(world, label.trim_prefix("approve ")):
			var scavenge: Dictionary = _scavenge_step(world)
			if not scavenge.is_empty():
				steps.insert(0, scavenge)
			break
	return steps


func _cost(world: RefCounted, recipe: String) -> int:
	return int(WorkRecipes.recipe(world.catalog, recipe).inputs.get("materials", 0))


## The nearest unsearched porch outside the listed lots that holds materials: clear its yard, then search it (E).
func _scavenge_step(world: RefCounted) -> Dictionary:
	var best: Dictionary = {}
	var best_distance: float = INF
	for p: Dictionary in world.catalog.properties:
		if p.id in world.catalog.objective.reclaim or not p.get("available", true) or world.properties[p.id].looted or int(p.get("search", {}).get("materials", 0)) <= 0:
			continue
		var site: Vector2 = Routes.point(p.site)
		var distance: float = world.player.pos.distance_to(site)
		if distance < best_distance:
			best_distance = distance
			best = p
	if best.is_empty():
		return {}
	if world.remaining(best.id) > 0:
		return {"label": "clear " + str(best.id) + " for materials", "pos": _nearest_in(world, Routes.rectangle(best.rect)), "act": false}
	var porch: Vector2 = Routes.point(best.site)
	return {"label": "search " + str(best.id) + " for materials", "pos": porch, "act": world.player.pos.distance_to(porch) < 60.0}


func _prepare_wants(world: RefCounted) -> Array[Dictionary]:
	var steps: Array[Dictionary] = _recovery_steps(world)
	if SliceObjective._wants(world, "garden"):
		var garden: Vector2 = Routes.point(world.definition("garden").site)
		var at_garden: bool = world.player.pos.distance_to(garden) < 40.0
		if not world.garden_started:
			steps.append({"label": "approve garden", "pos": garden, "act": at_garden})
		elif not world.garden_done:
			steps.append({"label": "build garden", "pos": garden, "act": at_garden, "work": "work"})
		elif int(world.provisions.harvested) < int(world.catalog.slice.harvest_food):
			steps.append({"label": "tend garden", "pos": garden, "act": at_garden, "work": "work"})
	if SliceObjective._wants(world, "garage"):
		var bench: Vector2 = Routes.point(world.definition("garage").site)
		var at_bench: bool = world.player.pos.distance_to(bench) < 40.0
		var state: Dictionary = world.workshop
		if not state.started:
			steps.append({"label": "approve workshop", "pos": bench, "act": at_bench})
		elif not state.done:
			steps.append({"label": "restore workshop", "pos": bench, "act": at_bench, "work": "work"})
		elif not state.armour_started:
			steps.append({"label": "approve armour", "pos": bench, "act": at_bench})
		elif not state.armour_done:
			steps.append({"label": "restore armour", "pos": bench, "act": at_bench, "work": "work"})
		elif _gear_missing(world):
			steps.append({"label": "deploy equipment", "pos": bench, "act": at_bench, "equip": true})
	return steps


## Downed survivors, as a player recovers them: lift each one (E, then hold E),
## carry them to the home porch and put them down (E), then start home rest at
## the porch and wait while it heals them.
func _recovery_steps(world: RefCounted) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var porch: Vector2 = Routes.point(world.definition("home").site)
	var at_porch: bool = world.player.pos.distance_to(porch) < 40.0
	if Carrying.occupied(world):
		steps.append({"label": "carry %s home" % world.carry.patient, "pos": porch, "act": at_porch})
		return steps
	# Recovery is part of readiness for the boss; once the boss is down the way out is open.
	var boss: Dictionary = Boss.find(world)
	if boss.is_empty() or float(boss.hp) <= 0:
		return steps
	var away: Array = world.survivors.filter(func(a: Dictionary) -> bool: return float(a.hp) <= 0 and not HomeRest.present(world, a))
	if not away.is_empty():
		away.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return world.player.pos.distance_to(a.pos) < world.player.pos.distance_to(b.pos))
		var patient: Dictionary = away[0]
		steps.append({"label": "lift " + str(patient.id), "pos": patient.pos, "act": world.player.pos.distance_to(patient.pos) < float(world.balance.carry_range) - 15.0, "hold": true})
		return steps
	var home_down: bool = world.survivors.any(func(a: Dictionary) -> bool: return float(a.hp) <= 0)
	if home_down and world.home_rest.patients.is_empty():
		steps.append({"label": "rest at home", "pos": porch, "act": at_porch, "rest": true})
	elif not world.home_rest.patients.is_empty():
		steps.append({"label": "wait for home rest", "pos": porch, "act": false})
	return steps


func _home_safe(world: RefCounted) -> bool:
	return world.properties.home.claimed and world.remaining("home") == 0


## Someone down outside home rest (only counted while the area's boss is alive, as recovery is).
func _away_casualties(world: RefCounted) -> bool:
	var boss: Dictionary = Boss.find(world)
	if boss.is_empty() or float(boss.hp) <= 0:
		return false
	return world.survivors.any(func(a: Dictionary) -> bool: return float(a.hp) <= 0 and not HomeRest.present(world, a))


func _all_connected(world: RefCounted) -> bool:
	return world.catalog.objective.reclaim.all(func(id: String) -> bool: return world.safe_connected(id))


## The readiness check wants a weapon, iron armour and a shield deployed.
func _gear_missing(world: RefCounted) -> bool:
	return world.equipment.iron.is_empty() or world.equipment.shield.is_empty() or (world.equipment.sword.is_empty() and world.equipment.crowbar.is_empty())


## At the bench, as F's loadouts would: the best recovered weapon, iron armour and a shield on the player.
func _equip_player(world: RefCounted) -> void:
	if world.equipment.sword.is_empty() and world.equipment.crowbar.is_empty():
		for weapon: String in ["sword", "crowbar"]:
			if Equipment.unlocked(world, weapon) and Equipment.equip(world, "you", "weapon", weapon):
				break
	if world.equipment.iron.is_empty():
		Equipment.equip(world, "you", "protection", "iron")
	if world.equipment.shield.is_empty():
		Equipment.equip(world, "you", "shield", "shield")


## What stands in the way of the first unmet condition: the first listed lot not yet held or safely joined (with the
## passage or crossing and the reason it is not a safe link), or the preparing steps given up on.
func _blocker(world: RefCounted, unmet: String, skipped: Array) -> String:
	if unmet.is_empty():
		return ""
	var lots: Array = world.catalog.objective.reclaim
	for id: String in lots:
		if not world.properties[id].claimed or world.remaining(id) > 0:
			return "lot " + id
	for id: String in lots:
		if world.safe_connected(id):
			continue
		for d: Dictionary in world.catalog.passages + world.catalog.crossings:
			if id in d.requires:
				var reason: String = Neighbourhood.link_reason(world, d)
				if not reason.is_empty():
					return "lot %s via %s (%s)" % [id, d.id, reason]
		return "lot " + id
	if unmet.begins_with("Recover the downed team"):
		var down: Array = []
		for a: Dictionary in world.survivors:
			if float(a.hp) <= 0:
				down.append("%s at %s (%s, %s)" % [a.id, str(a.pos.round()), "home" if HomeRest.present(world, a) else "away", str(a.get("activity", ""))])
		return "down: " + ", ".join(down)
	var labels: Array = _prepare_steps(world).map(func(step: Dictionary) -> String: return str(step.label))
	var gave_up: Array = skipped.filter(func(label: String) -> bool: return label in labels)
	if not gave_up.is_empty():
		var why: String = ""
		if "tend garden" in gave_up:
			# Growing pauses once the larder reaches its target, whoever stands at the beds.
			why = " (larder %d of the %d target, %d delivered)" % [int(world.food), FoodGrowing.target(world), int(world.provisions.harvested)]
		if gave_up.any(func(label: String) -> bool: return label.begins_with("approve ")):
			var pending: int = world.orders.sites.values().filter(func(order: Dictionary) -> bool: return order.kind != "production" and WorkOrders.pending(order)).size()
			why += " (materials %d; work board %d of %d)" % [int(world.materials), pending, int(world.catalog.work.pending_limit)]
		return "gave up on " + ", ".join(gave_up) + why
	if not labels.is_empty():
		return "next: " + str(labels[0])
	return ""


## Ends an area's row: the time it spent and the heals and recoveries it needed.
func _close_row(world: RefCounted, row: Dictionary, report: Dictionary) -> void:
	if row.has("end"):
		return
	row.end = world.elapsed
	row.heals = int(report.heals) - int(row.heals)
	row.recoveries = int(report.recoveries) - int(row.recoveries)


func _print_areas(value: int, report: Dictionary) -> void:
	print("      seed %d by area (seconds preparing / fighting the boss / to the exit; heals, recoveries; first unmet before the boss):" % value)
	for row: Dictionary in report.areas:
		var end: float = float(row.get("end", -1.0))
		var ready: float = float(row.ready)
		var down: float = float(row.boss_down)
		var prepare: String = str(int(ready - float(row.start))) if ready >= 0.0 else "-"
		var fight: String = str(int(down - ready)) if down >= 0.0 and ready >= 0.0 else "-"
		var leave: String = str(int(end - down)) if end >= 0.0 and down >= 0.0 else "-"
		print("        %-10s %4s / %4s / %4s   heals %3d, recoveries %d   %s%s" % [row.area, prepare, fight, leave, int(row.heals), int(row.recoveries), str(row.unmet) if not str(row.unmet).is_empty() else "readiness met", (" [" + str(row.blocker) + "]") if not str(row.blocker).is_empty() else ""])


## The next move on the reclaim objective: the first listed lot not yet held that borders held ground (a claim needs a
## connected neighbour). Clear its yard (walk at the nearest zombie inside), then search and claim it at its porch.
## `act` is true when standing at the porch. {} when every listed lot is held or none can be reached yet.
func _reclaim_step(world: RefCounted) -> Dictionary:
	# Home overrun and lost: clear it and claim it back at the porch before anything else (every other lot is
	# reclaimed from ground joined to home).
	if not world.properties.home.claimed:
		var home: Dictionary = world.definition("home")
		if world.remaining("home") > 0:
			return {"label": "clear home", "pos": _nearest_in(world, Routes.rectangle(home.rect)), "act": false}
		var porch: Vector2 = Routes.point(home.site)
		return {"label": "claim home", "pos": porch, "act": world.player.pos.distance_to(porch) < 60.0}
	for id: String in world.catalog.objective.reclaim:
		if world.properties[id].claimed and world.remaining(id) > 0:
			return {"label": "re-clear " + id, "pos": _nearest_in(world, Routes.rectangle(world.definition(id).rect)), "act": false}
	for id: String in world.catalog.objective.reclaim:
		var state: Dictionary = world.properties[id]
		if id == "home" or state.claimed:
			continue
		if not world.definition(id).neighbors.any(func(next: String) -> bool: return world.connected(next)):
			continue
		var p: Dictionary = world.definition(id)
		var yard: Rect2 = Routes.rectangle(p.rect)
		if world.remaining(id) > 0:
			return {"label": "clear " + id, "pos": _nearest_in(world, yard), "act": false}
		var site: Vector2 = Routes.point(p.site)
		return {"label": ("search " if not state.looted else "claim ") + id, "pos": site, "act": world.player.pos.distance_to(site) < 60.0}
	return {}


## The next move toward joining every listed lot to home by safe links: for a passage or crossing between held lots
## that is not yet safe, clear its yards or corridor, approve and build the passage (E then hold R), build each
## street barricade (E on an empty one, then hold R), and open closed gates. {} when every listed lot is safely
## connected, or nothing more can be done (a breached passage gate, say).
func _connect_step(world: RefCounted, skipped: Array = []) -> Dictionary:
	for step: Dictionary in _connect_steps(world):
		if str(step.label) not in skipped:
			return step
	return {}


## Every useful connecting step now, in link order (see `_connect_step`).
func _connect_steps(world: RefCounted) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var lots: Array = world.catalog.objective.reclaim
	if lots.all(func(id: String) -> bool: return world.safe_connected(id)):
		return steps
	for d: Dictionary in world.catalog.passages + world.catalog.crossings:
		if not d.requires.any(func(id: String) -> bool: return id in lots) or not Neighbourhood.owned(world, d):
			continue
		var reason: String = Neighbourhood.link_reason(world, d)
		match reason:
			"hostile yard":
				for id: String in d.requires:
					if world.remaining(id) > 0:
						steps.append({"label": "clear " + id, "pos": _nearest_in(world, Routes.rectangle(world.definition(id).rect)), "act": false})
			"hostile in corridor":
				steps.append({"label": "clear " + d.id, "pos": _nearest_in(world, Routes.rectangle(d.area)), "act": false})
			"passage not built":
				# Working the gate needs the corridor and the ground round it clear
				# (passage_danger_range), wider than the corridor the link reason checks.
				if not Neighbourhood.safe_work(world, d):
					var around: Rect2 = Routes.rectangle(d.area).grow(float(world.balance.passage_danger_range))
					steps.append({"label": "clear round " + d.id, "pos": _nearest_in(world, around), "act": false})
					continue
				var site: Vector2 = Routes.point(d.sites[0])
				var here: bool = world.player.pos.distance_to(site) < 30.0
				if world.passages[d.id].started:
					steps.append({"label": "build " + d.id, "pos": site, "act": here, "work": "work"})
				if world.materials < int(world.balance.passage_cost):
					continue
				steps.append({"label": "approve " + d.id, "pos": site, "act": here})
			"passage gate closed":
				var gate: Vector2 = Routes.point(d.sites[0])
				steps.append({"label": "open " + d.id, "pos": gate, "act": world.player.pos.distance_to(gate) < 30.0})
			"street boundary open":
				for id: String in d.barriers:
					var b: Dictionary = world.roadworks[id]
					var barricade: Dictionary = {}
					for candidate: Dictionary in world.catalog.barricades:
						if candidate.id == id:
							barricade = candidate
					# Work from beside the barricade on whichever side the player is (standing in its footprint blocks
					# the build, and the inner site may be shut off from the road).
					var center: Vector2 = Routes.point(barricade.center)
					var inner: Vector2 = Routes.point(barricade.site)
					var outer: Vector2 = center - (inner - center)
					var at: Vector2 = inner if world.player.pos.distance_to(inner) <= world.player.pos.distance_to(outer) else outer
					var close: bool = world.player.pos.distance_to(at) < 30.0
					if b.phase == "building":
						steps.append({"label": "build " + id, "pos": at, "act": close, "work": "work"})
					if b.phase == "empty" and world.materials >= int(world.balance.barricade_cost):
						steps.append({"label": "approve " + id, "pos": at, "act": close})
			"yard gate closed":
				for id: String in d.requires:
					if not world.properties[id].open:
						var gate: Vector2 = Routes.point(world.definition(id).gate)
						steps.append({"label": "open gate " + id, "pos": gate, "act": world.player.pos.distance_to(gate) < 40.0})
	return steps


## Work done on every open project, so a bot standing at a build counts as making progress; lifting a
## casualty and resting at home count too.
func _work_done(world: RefCounted) -> float:
	var total: float = float(world.carry.progress)
	for value: Variant in world.home_rest.patients.values():
		total += float(value)
	for order: Dictionary in world.orders.sites.values():
		total += float(order.work_done)
	for state: Dictionary in world.roadworks.values():
		total += float(state.progress)
	return total


## The living zombie inside `rect` nearest the player, or the rect's centre.
func _nearest_in(world: RefCounted, rect: Rect2) -> Vector2:
	var nearest: Vector2 = rect.get_center()
	var best: float = INF
	for z: Dictionary in world.zombies:
		if float(z.hp) > 0 and rect.has_point(z.pos) and world.player.pos.distance_to(z.pos) < best:
			best = world.player.pos.distance_to(z.pos)
			nearest = z.pos
	return nearest


## Swings at the nearest living zombie in reach and in the open (not behind a fence). Returns it, or {}.
func _fight(world: RefCounted) -> Dictionary:
	var reach: float = float(world.balance.attack_reach) + 12.0
	var nearest: Dictionary = {}
	var nearest_distance: float = INF
	for z: Dictionary in world.zombies:
		var distance: float = world.player.pos.distance_to(z.pos)
		if float(z.hp) > 0 and distance < nearest_distance and world.routes.line_clear(world.player.pos, z.pos, true):
			nearest = z
			nearest_distance = distance
	if nearest.is_empty() or nearest_distance > reach:
		return {}
	world.move_input = Vector2.ZERO
	world.aim = world.player.pos.direction_to(nearest.pos)
	world.attack()
	return nearest


## Steps toward `target` along the route grid, opening the gate of a closed yard the player stands in.
func _walk(world: RefCounted, target: Vector2) -> void:
	var next: Vector2 = world.routes.waypoint(world.player.pos, target)
	if next.is_equal_approx(world.player.pos) and not world.routes.line_clear(world.player.pos, target):
		var yard: Dictionary = _closed_yard(world)
		# Heading into a closed yard (home's gate starts shut): go to the outside of its gate and open it.
		var entering: Dictionary = {} if not yard.is_empty() else _closed_yard_at(world, target)
		if not entering.is_empty():
			var at_gate: Vector2 = Routes.point(entering.gate)
			if world.player.pos.distance_to(at_gate) < 60.0:
				world.move_input = Vector2.ZERO
				world.interact()
				return
			var outside: Vector2 = at_gate - (Routes.rectangle(entering.rect).get_center() - at_gate).normalized() * 40.0
			next = world.routes.waypoint(world.player.pos, outside)
			if next.is_equal_approx(world.player.pos):
				next = outside
		elif not yard.is_empty():
			var gate: Vector2 = Routes.point(yard.gate)
			if world.player.pos.distance_to(gate) < 60.0:
				world.move_input = Vector2.ZERO
				world.interact()
				return
			next = gate + (Routes.rectangle(yard.rect).get_center() - gate).normalized() * 30.0
		else:
			next = target
	world.move_input = world.player.pos.direction_to(next)
	world.aim = world.move_input


func _closed_yard(world: RefCounted) -> Dictionary:
	return _closed_yard_at(world, world.player.pos)


func _closed_yard_at(world: RefCounted, point: Vector2) -> Dictionary:
	for p: Dictionary in world.catalog.properties:
		if Routes.rectangle(p.rect).has_point(point) and not world.properties[p.id].open:
			return p
	return {}


func _summary(report: Dictionary) -> String:
	return "%d heals, %d recoveries, lowest health %d" % [report.heals, report.recoveries, int(report.lowest)]


func _fail(label: String) -> void:
	print("FAIL  " + label)
	failures += 1
