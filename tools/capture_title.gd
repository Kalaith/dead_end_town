extends "res://addons/hatchery/testing/capture_runner.gd"
## Capture and verify the title artwork without touching player saves or OS input.


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	if not town.hud.title_backdrop.is_visible_in_tree():
		push_error("The title artwork is hidden on first launch.")
		failed = true
		return
	await shot("screen_title")
	await tap_control(town.hud.first_button, 1, 4)
	if town.paused or town.hud.title_backdrop.is_visible_in_tree():
		push_error("Begin did not close the opening menu and artwork.")
		failed = true
		return
	await press_key(KEY_ESCAPE, 1, 4)
	if not town.paused or not town.hud.menu.is_visible_in_tree() or town.hud.title_backdrop.is_visible_in_tree():
		push_error("The regular pause menu should not show the opening artwork.")
		failed = true
