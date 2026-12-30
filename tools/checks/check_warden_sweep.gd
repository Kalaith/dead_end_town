extends "res://addons/hatchery/testing/check_module.gd"
## The Warden alternates its charge and second-phase sweep, with dodge, cover, recovery and save checks.
## Run: Godot --headless --path . --script res://tools/sim_checks.gd -- --module=check_warden_sweep
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveState = preload("res://scripts/core/save_state.gd")
const World = preload("res://scripts/sim/world.gd")
const Boss = preload("res://scripts/sim/boss.gd")
const Routes = preload("res://scripts/sim/routes.gd")


func check_warden_sweep():
	var data: Dictionary = Catalog.read("office")
	var world := World.new(data)
	var warden: Dictionary = Boss.find(world)
	var config: Dictionary = data.zombies.types.warden
	var post: Vector2 = Routes.point(data.boss.post)
	for zombie: Dictionary in world.zombies:
		if zombie.id != warden.id:
			zombie.hp = 0.0
	warden.pos = post
	warden.hp = float(config.health) * 0.51
	world.player.pos = post + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	for survivor: Dictionary in world.survivors:
		survivor.hp = 0.0
	world.step(0.05)
	_check("the Warden still charges above its second-phase threshold", warden.runner.phase == "tell")

	warden.hp = float(config.health) * 0.49
	warden.runner.phase = "dash"
	warden.runner.distance = 0.0
	warden.runner.left = 0.0
	warden.runner.retry = 0.0
	warden.runner.dx = 1.0
	warden.runner.dy = 0.0
	world.step(0.05)
	_check("finishing a second-phase charge queues its alternating sweep", warden.runner.phase == "recover" and warden.runner.next_attack == "sweep")
	warden.runner.phase = "idle"
	warden.runner.left = 0.0
	warden.runner.retry = 0.0
	warden.cooldown = 0.0
	world.step(0.05)
	_check("a close, exposed target triggers a frontal sweep tell", warden.runner.phase == "sweep_tell" and warden.runner.dx > 0.9)

	var saves := SaveState.new(data, "user://check_warden_sweep.json")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var restored: RefCounted = saves.restore(raw)
	var loaded_warden: Dictionary = Boss.find(restored)
	_check("saving during the sweep tell preserves its live phase and timer", restored != null and loaded_warden.runner.phase == "sweep_tell" and is_equal_approx(float(loaded_warden.runner.left), float(warden.runner.left)))
	world = restored
	warden = Boss.find(world)
	warden.runner.phase = "sweep"
	warden.runner.left = float(config.sweep_active)
	warden.runner.sweep_hits = []
	world.player.pos = warden.pos + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	world.step(0.05)
	world.step(0.05)
	world.step(0.05)
	_check("the active sweep hits a frontal target only once", is_equal_approx(float(world.player.hp), 100.0 - float(config.sweep_damage)) and warden.runner.sweep_hits.has("you"))

	_check_avoids(world, warden, post, Vector2.LEFT * 80.0, "moving behind the Warden avoids the sweep")
	_check_avoids(world, warden, post, Vector2.RIGHT * (float(config.sweep_range) + 20.0), "leaving the sweep reach avoids damage")
	var cover: Rect2 = Rect2(post + Vector2(38, -30), Vector2(8, 60))
	world.routes.walls.append(cover)
	_check_avoids(world, warden, post, Vector2.RIGHT * 80.0, "solid cover blocks the sweep")
	world.routes.walls.erase(cover)

	warden.runner.phase = "sweep"
	warden.runner.left = 0.05
	warden.runner.sweep_hits = []
	world.player.pos = post + Vector2.RIGHT * 80.0
	world.player.hp = 100.0
	world.step(0.1)
	_check("the sweep leaves a visible recovery and queues the next charge", warden.runner.phase == "sweep_recover" and warden.runner.next_attack == "charge" and is_equal_approx(float(world.player.hp), 100.0 - float(config.sweep_damage)))
	var active_raw: Dictionary = JSON.parse_string(JSON.stringify(saves.snapshot(world)))
	var active_loaded: RefCounted = saves.restore(active_raw)
	var active_boss: Dictionary = Boss.find(active_loaded)
	active_loaded.player.pos = active_boss.pos + Vector2.RIGHT * 80.0
	var hp: float = float(active_loaded.player.hp)
	active_loaded.step(0.05)
	_check("reloading an active sweep cannot hit the same actor twice", is_equal_approx(float(active_loaded.player.hp), hp) and active_boss.runner.phase == "sweep_recover")
	var far: Vector2 = post + Vector2(float(data.boss.leash) + 120.0, 0.0)
	_check("the second phase keeps the boss target leash", Boss.leashed(active_loaded, {"pos": far}) == {})
	Boss.find(active_loaded).hp = 0.0
	_check("the Warden still opens its exit only after death", Boss.defeated(active_loaded))
	return verdict()


func _check_avoids(world: RefCounted, warden: Dictionary, post: Vector2, offset: Vector2, label: String) -> void:
	warden.runner.phase = "sweep"
	warden.runner.left = 0.2
	warden.runner.sweep_hits = []
	world.player.pos = post + offset
	world.player.hp = 100.0
	world.step(0.05)
	_check(label, is_equal_approx(float(world.player.hp), 100.0))
