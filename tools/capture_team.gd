extends "res://addons/hatchery/testing/capture_runner.gd"
## Exercise live Team controls in a disposable street.
const Roster = preload("res://scripts/sim/roster.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	await tap_control(town.hud.new_game_button, 1, 5)
	var world: RefCounted = town.world
	var mara: Dictionary = world.survivors[0]
	var team: VBoxContainer = town.hud.team_orders
	await tap_control(town.hud.team_button, 1, 5)
	if not town.paused or town.hud.section != "Team" or team.heal_button.visible or team.care.visible:
		push_error("Team should open without care prompts for healthy survivors.")
		failed = true
		return
	var quick: Dictionary = team.rows[mara.id].quick
	for task: String in ["follow", "hold", "home"]:
		await tap_control(quick[task], 1, 4)
		if mara.order != task.capitalize():
			push_error("Failed movement order: " + task)
			failed = true
	mara.hp = 35.0
	var porch: Vector2 = Routes.point(world.definition("home").site)
	world.player.pos = porch
	mara.pos = porch + Vector2(30, 0)
	var food: int = world.food
	world.food = 0
	await frames(4)
	if team.heal_button.visible or not team.care.text.contains("food"):
		push_error("Insufficient food should explain why healing is unavailable.")
		failed = true
	world.food = food
	await frames(8)
	await shot("screen_pause_team")
	if not team.heal_button.is_visible_in_tree():
		push_error("Expected a heal action for Mara at home. " + team.care.text)
		failed = true
		return
	await tap_control(team.heal_button, 1, 8)
	if town.paused or not world.home_rest.patients.has(mara.id) or world.food != food - int(world.balance.recovery_food):
		push_error("Healing should resume play and pay once.")
		failed = true
	await seconds(0.6)
	await shot("team_healing")
	HomeRest.step(world, float(world.balance.home_rest_seconds))
	if mara.hp != float(world.balance.home_recover_health):
		push_error("Mara did not recover.")
		failed = true
	await frames(5)
	if not world.home_rest.patients.has(mara.id):
		push_error("Mara should start her second rest herself.")
		failed = true
	HomeRest.step(world, float(world.balance.home_rest_seconds))
	if mara.hp != float(world.balance.survivor_health) or world.food != food - 2 * int(world.balance.recovery_food):
		push_error("The second rest should finish healing Mara.")
		failed = true
	world.properties.greenhouse.looted = true
	Roster.recruit(world, "oliver")
	await frames(8)
	await shot("team_recruit")
	await tap_control(town.hud.rescue_menu.auto_button, 1, 5)
	if not world.rescue_intro.is_empty() or Roster.person(world, "oliver").duty.role != "general":
		push_error("The recruit should be free to choose work.")
		failed = true
