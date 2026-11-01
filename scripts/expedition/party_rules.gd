extends RefCounted
## Independent expedition budgets. Witnesses are real unlocked combinations.
const START_COST = 10
const START_MEMBERS = 4
const COST_STEP = 3
const MEMBER_STEP = 1
const MAX_MEMBERS = 6

static func growth_witness(heroes: Dictionary, unlocked: Array, cost_limit: int, member_limit: int, kind: String) -> Array:
	var next_cost = cost_limit + (COST_STEP if kind == "capacity" else 0)
	var next_count = mini(MAX_MEMBERS,member_limit + (MEMBER_STEP if kind == "members" else 0))
	var states: Dictionary = {Vector2i.ZERO:[]}
	for hero in unlocked:
		if not heroes.has(hero): continue
		for key in states.keys():
			var dest: Vector2i = key + Vector2i(1,int(heroes[hero].cost))
			if dest.x > next_count or dest.y > next_cost or states.has(dest): continue
			var team: Array = states[key].duplicate()
			team.append(hero)
			states[dest] = team
	for key in states:
		if key.x <= member_limit and key.y <= cost_limit: continue
		var team: Array = states[key]
		if team.any(func(id): return heroes[id].pf != ""): return team
	return []
