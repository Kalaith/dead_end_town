extends VBoxContainer
## Keep movement in reach and collect specialist jobs in one picker.
const Roster = preload("res://scripts/sim/roster.gd")
const HomeRest = preload("res://scripts/sim/home_rest.gd")
const QUICK = {"follow": "Follow me", "hold": "Stay here", "home": "Go home"}
const HINTS = {"follow": "Follow you as you move.", "hold": "Stay at their current position.", "home": "Return home and guard the gate."}
const Equipment = preload("res://scripts/sim/equipment.gd")
const Tasks = preload("res://scripts/sim/tasks.gd")
signal assigned(survivor_id: String, task: String)
signal heal
var kit: RefCounted
var care: Label
var heal_button: Button
var rows: Dictionary = {}


func build(ui: RefCounted) -> void:
	kit = ui
	add_theme_constant_override("separation", 12)
	care = kit.label("", 18, Color("dfb36e"))
	care.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(care)
	heal_button = kit.button("", func() -> void: heal.emit(), true)
	add_child(heal_button)


func refresh(world: RefCounted) -> void:
	care.text = HomeRest.guidance(world)
	care.visible = not care.text.is_empty()
	heal_button.text = HomeRest.action(world) if not care.visible else ""
	heal_button.visible = not heal_button.text.is_empty()
	for a: Dictionary in world.survivors:
		var choices: Array[Dictionary] = Tasks.options(world, a)
		var fresh: bool = not rows.has(a.id)
		if fresh:
			_create_row(a.id)
		var row: Dictionary = rows[a.id]
		var signature: String = JSON.stringify(choices)
		var changed: bool = row.get("signature", "") != signature
		row.signature = signature
		var equipment: String = Equipment.description(world, a)
		row.status.text = "%s / %d health / %s" % [a.name, int(a.hp), equipment]
		var profile: Dictionary = Roster.definition(world.catalog, a.id)
		var temperament: String = "Daredevil" if profile.retreat_health == 0 else "Retreats at %d HP" % int(profile.retreat_health)
		row.status.text += "\nPrefers %s · %s" % [profile.preference, temperament]
		if a.activity not in ["Ready", "Follow", "Hold", "Guard", "Home"] and not str(a.activity).begins_with("Heading to "):
			row.status.text += "\n" + str(a.activity)
		var picker: OptionButton = row.picker
		picker.disabled = float(a.hp) <= 0
		if fresh or changed:
			picker.clear()
			picker.add_item("More orders")
			picker.set_item_disabled(0, true)
			for entry: Dictionary in choices:
				if QUICK.has(entry.id):
					var button: Button = row.quick[entry.id]
					button.disabled = not entry.reason.is_empty()
					button.tooltip_text = entry.reason if button.disabled else HINTS[entry.id]
					continue
				var index: int = picker.item_count
				picker.add_item(entry.label)
				picker.set_item_metadata(index, entry.id)
				picker.set_item_disabled(index, not entry.reason.is_empty())
				picker.get_popup().set_item_tooltip(index, entry.reason)
		var current: String = Tasks.selected(world, a)
		for task: String in row.quick:
			var button: Button = row.quick[task]
			button.visible = not picker.disabled
			button.set_pressed_no_signal(current == task)
		picker.visible = not picker.disabled
		if picker.disabled:
			row.status.text = "%s · Down" % a.name
		picker.select(0)
		if a.duty.temporary:
			var after: String = "Previous duty"
			for entry: Dictionary in Tasks.options(world):
				if entry.id == a.duty.return_task:
					after = entry.label
			row.status.text += "\nThen: " + after
		for index: int in range(1, picker.item_count):
			if picker.get_item_metadata(index) == current:
				picker.select(index)
		picker.tooltip_text = "Choose an assignment for " + a.name
	# New streets and loads can remove Paige without reopening the HUD.
	for id: String in rows.keys():
		if Tasks.person(world, id).is_empty():
			remove_child(rows[id].container)
			rows[id].container.queue_free()
			rows.erase(id)


func _create_row(id: String) -> void:
	var container := HBoxContainer.new()
	container.add_theme_constant_override("separation", 12)
	add_child(container)
	var status := Label.new()
	status.custom_minimum_size = Vector2(260, 48)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_theme_font_size_override("font_size", 18)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	container.add_child(status)
	var quick: Dictionary = {}
	for task: String in QUICK:
		var button: Button = kit.button(QUICK[task], func() -> void: assigned.emit(id, task))
		button.toggle_mode = true
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		container.add_child(button)
		quick[task] = button
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(310, 48)
	picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picker.fit_to_longest_item = false
	container.add_child(picker)
	picker.item_selected.connect(func(index: int) -> void: assigned.emit(id, str(picker.get_item_metadata(index))))
	rows[id] = {"container": container, "status": status, "picker": picker, "quick": quick}


func focus_orders() -> void:
	if heal_button.visible:
		heal_button.grab_focus()
		return
	for row: Dictionary in rows.values():
		if not row.picker.disabled:
			row.quick.follow.grab_focus()
			return
