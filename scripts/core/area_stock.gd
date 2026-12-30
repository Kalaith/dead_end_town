extends RefCounted
## Calculates the stock that travels and the stock that stays in the current area.


static func transfer(world: RefCounted) -> Dictionary:
	var cap: int = int(world.balance.area_carry_cap)
	var carried: Dictionary = {"materials": mini(int(world.materials), cap), "food": mini(int(world.food), cap), "medicine": mini(int(world.medicine), cap), "bullets": mini(int(world.firearms.bullets), cap)}
	var left: Dictionary = {
		"materials": int(world.materials) - int(carried.materials),
		"food": int(world.food) - int(carried.food),
		"medicine": int(world.medicine) - int(carried.medicine),
		"firearms": {"bullets": int(world.firearms.bullets) - int(carried.bullets)}
	}
	return {"carried": carried, "left": left}
