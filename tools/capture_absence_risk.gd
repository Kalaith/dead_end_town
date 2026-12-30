extends "res://addons/hatchery/testing/capture_runner.gd"
## One paused-map capture of a held property without a protected route home.
## Run: .\tools\Capture.ps1 -Tour res://tools/capture_absence_risk.gd
func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	town.command("resume")
	await frames(2)
	town.world.seen = ["home", "garden"]
	town.world.properties.garden.claimed = true
	town.world.properties.garden.open = true
	for zombie: Dictionary in town.world.zombies:
		zombie.hp = 0.0
	town.world.rebuild_routes()
	town.command("menu")
	town.hud.show_section("Town")
	town.hud.refresh(town.world, true)
	town.hud.town_map.select_site("garden")
	await seconds(0.4)
	await shot("town_map_absence_risk")
