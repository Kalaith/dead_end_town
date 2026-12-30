extends "res://addons/hatchery/testing/check_module.gd"
## Passage approval explains ownership, corridor and nearby-danger blockers consistently.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_passage_feedback
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const Routes = preload("res://scripts/sim/routes.gd")
const Neighbourhood = preload("res://scripts/sim/neighbourhood.gd")
const TownMap = preload("res://scripts/presentation/town_map.gd")


func check_passage_feedback():
	var data: Dictionary = Catalog.read()
	var world := World.new(data)
	var d: Dictionary = {}
	for entry: Dictionary in data.passages:
		if entry.id == "library_house_d":
			d = entry
	world.seen = ["home", "library", "house_d"]
	world.properties.library.claimed = true
	world.player.hp = 100.0
	world.player.pos = Routes.point(d.sites[0])
	world.materials = 100
	_clear_zombies(world)

	var ownership: String = "Secure Corner House before building the passage."
	_check("prompt names unsecured endpoint", world.context() == ownership, world.context())
	_check("map keeps route state separate from construction blocker", TownMap.link_status(world, d).contains("route: uncontrolled yard · construction: " + ownership))
	world.interact()
	_check("refused ownership approval repeats prompt", world.messages.back() == ownership, world.messages.back())
	_check("ownership refusal spends nothing", not world.passages[d.id].started and world.materials == 100)

	world.properties.house_d.claimed = true
	var zombie: Dictionary = world.zombies[0]
	zombie.hp = 100.0
	zombie.pos = Routes.rectangle(d.area).get_center()
	var corridor: String = "Clear the passage before building."
	_check("occupied corridor has its own prompt", world.context() == corridor, world.context())
	_check("map reports route obstruction and construction reason", TownMap.link_status(world, d).contains("route: hostile in corridor · construction: " + corridor))
	world.interact()
	_check("refused corridor approval repeats prompt", world.messages.back() == corridor, world.messages.back())
	_check("corridor refusal leaves approval available", not world.passages[d.id].started and world.materials == 100)

	zombie.pos = Vector2(float(d.area[0]) - 12.0, float(d.area[1]) + float(d.area[3]) / 2.0)
	var nearby: String = "Clear nearby threats before building the passage."
	_check("danger margin outside passage gets nearby explanation", not Routes.rectangle(d.area).has_point(zombie.pos) and world.context() == nearby, world.context())
	_check("map preserves unbuilt route and nearby danger", TownMap.link_status(world, d).contains("route: passage not built · construction: " + nearby))
	world.interact()
	_check("refused nearby-danger approval repeats prompt", world.messages.back() == nearby, world.messages.back())

	zombie.hp = 0.0
	_check("clearing danger immediately restores approval prompt", Neighbourhood.construction_blocker(world, d).is_empty() and world.context().contains("Passage"))
	_check("route remains unusable until the passage is built", Neighbourhood.link_reason(world, d) == "passage not built")
	world.interact()
	_check("clearing blocker immediately approves passage", world.passages[d.id].started and world.materials < 100)
	return verdict()


func _clear_zombies(world: RefCounted) -> void:
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0
