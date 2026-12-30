extends RefCounted
const Rules = preload("res://addons/hatchery/core/data_rules.gd")


static func valid(z: Dictionary, catalog: Dictionary) -> bool:
	if z.get("kind") != "armoured":
		return not z.has("armoured")
	if not z.has("armoured"):
		return true
	if not z.armoured is Dictionary or z.armoured.get("phase") not in ["idle", "windup"]:
		return false
	var state: Dictionary = z.armoured
	if not Rules.finite(state.get("left")) or not state.get("target") is String:
		return false
	if state.phase == "idle":
		return float(state.left) == 0.0 and str(state.target).is_empty()
	return float(state.left) > 0.0 and float(state.left) <= float(catalog.zombies.types.armoured.attack_windup) and not str(state.target).is_empty()
