extends "res://addons/hatchery/testing/check_module.gd"
## The paused map warns about the same held, disconnected lot that absence pressure takes first.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_away_pressure_map
const Catalog = preload("res://scripts/core/catalog.gd")
const World = preload("res://scripts/sim/world.gd")
const AwayPressure = preload("res://scripts/sim/away_pressure.gd")
const TownMap = preload("res://scripts/presentation/town_map.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_away_pressure_map():
	var world := World.new(Catalog.read())
	world.seen = ["home", "garden", "library"]
	world.properties.home.open = true
	world.properties.garden.claimed = true
	world.properties.garden.open = true
	world.properties.library.claimed = true
	world.properties.library.open = true
	_clear_zombies(world)
	world.rebuild_routes()

	var expected: String = _farthest_disconnected_claim(world)
	var selected: Dictionary = AwayPressure.most_vulnerable_property(world)
	_check("away-pressure selector chooses the farthest disconnected held lot", str(selected.get("id", "")) == expected)
	_check("both known test properties start disconnected", not world.safe_connected("garden") and not world.safe_connected("library"))

	var town_map := TownMap.new()
	town_map._ready()
	town_map.refresh(world)
	town_map.select_site(expected)
	_check("map marks the same vulnerable lot as away pressure", str(town_map.drawing.get("threatened")) == expected)
	_check("vulnerable property's detail explains the protected-route fix", town_map.detail.text.contains("Restore a protected home route to remove this risk."), town_map.detail.text)

	var next_id: String = "library" if expected == "garden" else "garden"
	_check("test route connects the selected property", _connect_directly_to_home(world, expected) and world.safe_connected(expected))
	town_map.refresh(world)
	_check("connection moves the warning to the next vulnerable lot", str(town_map.drawing.get("threatened")) == next_id)
	_check("connected property's detail clears its absence warning", not town_map.detail.text.contains("prolonged absence"), town_map.detail.text)
	_check("test route connects the remaining property", _connect_directly_to_home(world, next_id) and world.safe_connected(next_id))
	town_map.refresh(world)
	_check("fully connected known properties show no threatened lot", str(town_map.drawing.get("threatened")).is_empty())

	var hidden_world := World.new(Catalog.read())
	hidden_world.seen = ["home"]
	_clear_zombies(hidden_world)
	var hidden_id: String = "garden"
	hidden_world.properties[hidden_id].claimed = true
	hidden_world.rebuild_routes()
	var hidden_map := TownMap.new()
	hidden_map._ready()
	hidden_map.refresh(hidden_world)
	_check("unseen vulnerable property is not marked on the map", str(hidden_map.drawing.get("threatened")).is_empty())
	_check("unseen vulnerable property's name is not shown in detail", not hidden_map.detail.text.contains("Garden"), hidden_map.detail.text)
	return verdict()


func _clear_zombies(world: RefCounted) -> void:
	for zombie: Dictionary in world.zombies:
		zombie.hp = 0.0


func _farthest_disconnected_claim(world: RefCounted) -> String:
	var home: Vector2 = Routes.point(world.definition("home").site)
	var farthest: float = -1.0
	var result: String = ""
	for p: Dictionary in world.catalog.properties:
		if p.id == "home" or not world.properties[p.id].claimed or world.safe_connected(p.id):
			continue
		var distance: float = home.distance_to(Routes.point(p.site))
		if distance > farthest:
			farthest = distance
			result = str(p.id)
	return result


func _connect_directly_to_home(world: RefCounted, id: String) -> bool:
	for link: Dictionary in world.catalog.passages + world.catalog.crossings:
		if not link.requires.has(id) or not link.requires.has("home"):
			continue
		if link.has("rails"):
			world.passages[link.id].done = true
			world.passages[link.id].open = true
			world.passages[link.id].hp = float(world.balance.gate_health)
		else:
			for barrier_id: String in link.barriers:
				world.roadworks[barrier_id].phase = "ready"
				world.roadworks[barrier_id].hp = 100.0
		world.rebuild_routes()
		return world.safe_connected(id)
	return false
