extends "res://addons/hatchery/testing/capture_runner.gd"
## Capture and verify the title artwork without touching player saves or OS input.


const SaveSlots = preload("res://scripts/core/save_slots.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const ROOT: String = "user://capture_title/"


func tour() -> void:
	var town: Node = await open_scene("res://scenes/town.tscn", 20)
	if not town.hud.title_backdrop.is_visible_in_tree():
		push_error("The title artwork is hidden on first launch.")
		failed = true
		return
	await shot("screen_title")
	if town.hud.menu.visible or not town.hud.continue_button.disabled:
		push_error("Expected a title without pause controls or a saved game.")
		failed = true
	await tap_control(town.hud.settings_button, 1, 4)
	if not town.hud.settings_host.is_open():
		push_error("Settings did not open.")
		failed = true
	await press_key(KEY_ESCAPE, 1, 4)
	await press_key(KEY_ESCAPE, 1, 4)
	if not town.hud.title_panel.is_visible_in_tree() or town.hud.settings_host.is_open():
		push_error("Escape should return to and stay on the title.")
		failed = true
	await tap_control(town.hud.new_game_button, 1, 4)
	if town.paused or town.hud.title_backdrop.is_visible_in_tree():
		push_error("New Game did not close the opening menu and artwork.")
		failed = true
		return
	await press_key(KEY_ESCAPE, 1, 4)
	if not town.paused or not town.hud.menu.is_visible_in_tree() or town.hud.title_backdrop.is_visible_in_tree():
		push_error("The regular pause menu should not show the opening artwork.")
		failed = true

	# A save in a different slot should be available even when the selected slot is empty.
	SaveSlots.root = ROOT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	var writer := SaveState.new(town.world.catalog, SaveSlots.path(2))
	var snapshot: Dictionary = writer.snapshot(town.world)
	snapshot.materials = 73
	if not writer.store.save_data(snapshot) or not town._find_continue():
		push_error("Could not find the disposable save.")
		failed = true
	else:
		town.hud.show_title(true)
		await frames(4)
		await tap_control(town.hud.continue_button, 1, 4)
		if town.paused or town.slot != 2 or town.world.materials != 73 or town.hud.title_backdrop.visible:
			push_error("Continue did not resume the saved street.")
			failed = true
	SaveSlots.remove(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT))
	SaveSlots.root = "user://"
