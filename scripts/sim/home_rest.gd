extends RefCounted
const Provisions = preload("res://scripts/sim/provisions.gd")
const Carrying = preload("res://scripts/sim/carrying.gd")
const Equipment = preload("res://scripts/sim/equipment.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Combat = preload("res://scripts/sim/combat.gd")


static func initial() -> Dictionary:
	return {"mode": "", "patients": {}}


static func present(world: RefCounted, a: Dictionary) -> bool:
	return not Carrying.carried(world, a.id) and Routes.rectangle(world.definition("home").rect).has_point(a.pos) and world.routes.walkable(a.pos)


static func safe(world: RefCounted) -> bool:
	return world.properties.home.claimed and world.remaining("home") == 0 and world.alert == "SAFE" and not Combat.danger(world, Routes.point(world.balance.home_alert_center), float(world.balance.home_alert_radius))


static func at_porch(world: RefCounted) -> bool:
	return world.player.pos.distance_to(Routes.point(world.definition("home").site)) < 85


static func ceiling(world: RefCounted, mode: String) -> float:
	return float(world.balance.home_recover_health) if mode == "recover" else float(world.balance.survivor_health)


static func next_mode(world: RefCounted) -> String:
	var injured: bool = false
	for a: Dictionary in [world.player] + world.survivors:
		if not present(world, a):
			continue
		if float(a.hp) < float(world.balance.home_recover_health):
			return "recover"
		injured = injured or float(a.hp) < float(world.balance.survivor_health)
	return "heal" if injured else ""


static func start(world: RefCounted) -> bool:
	if float(world.player.hp) <= 0 or not at_porch(world) or not safe(world) or not str(world.carry.patient).is_empty():
		world.note("Bring patients to the clear home shelter first.")
		return false
	if not world.home_rest.patients.is_empty():
		return false
	var mode: String = next_mode(world)
	if mode.is_empty():
		return false
	if world.food < int(world.balance.recovery_food):
		world.note("Need food for home rest.")
		return false
	_pay(world, mode)
	return true


## A standing survivor can initiate the same shared rest without the player at the porch.
static func request_rest(world: RefCounted, a: Dictionary, dt: float) -> String:
	if not world.home_rest.patients.is_empty():
		return "Resting at home" if world.home_rest.patients.has(a.id) else "Waiting for the next rest"
	if world.food < int(world.balance.recovery_food) + Provisions.meal_cost(world):
		# Standing survivors can recuperate slowly without spending the next meal.
		var maximum: float = float(world.balance.survivor_health)
		a.hp = minf(maximum, float(a.hp) + dt * maximum / float(world.balance.quiet_rest_seconds))
		return "Resting slowly · saving food for the next meal"
	_pay(world, next_mode(world))
	return "Resting at home" if world.home_rest.patients.has(a.id) else "Waiting for the next rest"


static func _pay(world: RefCounted, mode: String) -> void:
	var patients: Dictionary = {}
	for a: Dictionary in eligible(world, mode):
		patients[a.id] = 0.0
	world.food -= int(world.balance.recovery_food)
	world.home_rest = {"mode": mode, "patients": patients}


## Emergency care can use the last two food. Ordinary follow-up healing
## still protects the next meal and falls back to gradual rest.
static func _aid_downed(world: RefCounted) -> void:
	if world.food < int(world.balance.recovery_food):
		return
	for patient: Dictionary in world.survivors:
		if patient.hp > 0 or not present(world, patient) or world.carry.target == patient.id:
			continue
		if not safe(world):
			return
		if patient.duty.get("awaiting_care", false):
			_pay(world, "recover")
			world.note("%s is home and receiving care." % patient.name)
			return
		for helper: Dictionary in world.survivors:
			if helper.hp > 0 and present(world, helper) and not Carrying.burdened(world, helper.id):
				_pay(world, "recover")
				world.note("%s starts home care for %s." % [helper.name, patient.name])
				return


static func step(world: RefCounted, dt: float) -> void:
	if world.home_rest.patients.is_empty():
		_aid_downed(world)
	var s: Dictionary = world.home_rest
	if s.patients.is_empty():
		return
	var limit: float = ceiling(world, s.mode)
	for id: String in s.patients.keys():
		var a: Dictionary = Equipment.person(world, id)
		if float(a.hp) >= limit:
			s.patients.erase(id)
			continue
		if not safe(world) or not present(world, a):
			continue
		s.patients[id] = minf(float(world.balance.home_rest_seconds), float(s.patients[id]) + dt)
		if float(s.patients[id]) >= float(world.balance.home_rest_seconds):
			if a.hp <= 0 and a.id != "you":
				a.duty.recovering = true
				a.duty.convalescing = true
			a.hp = maxf(float(a.hp), limit)
			s.patients.erase(id)
	if s.patients.is_empty():
		world.home_rest = initial()


static func eligible(world: RefCounted, mode: String) -> Array[Dictionary]:
	var people: Array[Dictionary] = []
	for a: Dictionary in [world.player] + world.survivors:
		if present(world, a) and float(a.hp) < ceiling(world, mode):
			people.append(a)
	return people


## One useful next step when the team cannot start healing yet.
static func guidance(world: RefCounted) -> String:
	if not world.home_rest.patients.is_empty():
		if not safe(world):
			return "Healing paused. Make home safe again."
		for id: String in world.home_rest.patients:
			var patient: Dictionary = Equipment.person(world, id)
			if not present(world, patient):
				return "Bring %s back home to finish healing." % patient.name
		return context(world)
	if Carrying.occupied(world):
		return "Put the injured survivor down at the home porch."
	if not next_mode(world).is_empty():
		if not safe(world):
			return "Secure home before healing."
		if not at_porch(world):
			var site: Vector2 = Routes.point(world.definition("home").site)
			return "Go to the home porch to heal (%d m %s)." % [int(world.player.pos.distance_to(site) / 10.0), Carrying.compass(world.player.pos, site)]
		if world.food < int(world.balance.recovery_food):
			return "Healing needs %d food. You have %d." % [int(world.balance.recovery_food), world.food]
		return ""
	for a: Dictionary in Carrying.casualties(world):
		if Carrying.carried(world, a.id):
			return "%s is being carried to safety." % a.name
		if float(a.hp) <= 0:
			return "Carry %s home or choose Rescue under another survivor’s orders." % a.name
		if a.order == "Home":
			return "%s is heading home. Meet them at the porch to heal." % a.name
		return "Bring %s home to heal at the porch." % a.name
	return "Return to the home porch to heal yourself." if float(world.player.hp) < float(world.balance.player_health) else ""


static func action(world: RefCounted) -> String:
	var mode: String = next_mode(world)
	if mode.is_empty() or not world.home_rest.patients.is_empty():
		return ""
	var people: Array[Dictionary] = eligible(world, mode)
	var who: String = "%d people" % people.size()
	if people.size() == 1:
		who = "yourself" if people[0].id == "you" else str(people[0].name)
	return "Heal %s to %d HP · %d food · %ds" % [who, int(ceiling(world, mode)), int(world.balance.recovery_food), int(world.balance.home_rest_seconds)]


static func context(world: RefCounted) -> String:
	if not world.home_rest.patients.is_empty():
		var progress: float = float(world.balance.home_rest_seconds)
		var found: bool = false
		for id: String in world.home_rest.patients:
			if present(world, Equipment.person(world, id)):
				found = true
				progress = minf(progress, float(world.home_rest.patients[id]))
		return "Healing · %d%%" % int(100 * progress / float(world.balance.home_rest_seconds)) if found and safe(world) else "Healing paused"
	var label: String = action(world)
	if label.is_empty():
		return ""
	if not safe(world):
		return "Secure home before healing."
	if world.food < int(world.balance.recovery_food):
		return "Healing needs %d food." % int(world.balance.recovery_food)
	return "E " + label
