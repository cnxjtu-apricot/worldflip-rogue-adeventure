extends RefCounted

const Fields = preload("res://scripts/expedition/scene_catalog.gd")
const WorldRoute = preload("res://scripts/expedition/world_route.gd")

const ID = "chaos_vortex"
const UNLOCK_COUNT = 3
const FLOOR_ORDER = ["normal", "normal", "normal", "elite", "normal", "normal", "boss"]
const GROWTH_FACTOR = 1.2
const FLOOR_BONUS = 10.0
const BOSS_ATTACK_FLOOR_BONUS_SCALE = 0.5
const STAT_LIMIT = 1.0e290


static func unlocked(progress: Dictionary) -> bool:
	return WorldRoute.normalize_progress(progress).cleared.size() >= UNLOCK_COUNT


static func start(seed_value: int) -> Dictionary:
	return {"seed": seed_value, "floor": 1}


static func advance(state: Dictionary) -> Dictionary:
	return {"seed": int(state.seed), "floor": int(state.floor) + 1}


static func rank_for(floor_number: int) -> String:
	return FLOOR_ORDER[posmod(maxi(1, floor_number) - 1, FLOOR_ORDER.size())]


static func rank_multiplier(rank: String) -> float:
	match rank:
		"boss": return 10.0
		"elite": return 3.0
	return 1.0


static func difficulty_for(floor_number: int) -> Dictionary:
	var completed := maxi(1, floor_number) - 1
	var growth := minf(pow(GROWTH_FACTOR, completed), STAT_LIMIT)
	var increment := GROWTH_FACTOR - 1.0
	# Sum 10 * k * 1.2^(completed-k) for each cleared floor k.
	var bonus := FLOOR_BONUS * (GROWTH_FACTOR * (growth - 1.0) / increment - completed) / increment
	return {
		"vortex_floor": completed + 1,
		"growth_scale": growth,
		"growth_bonus": bonus,
		"rank_multiplier": rank_multiplier(rank_for(floor_number)),
	}


static func scale_stat(base: float, difficulty: Dictionary, enemy_rank: String = "") -> float:
	if not difficulty.has("vortex_floor"):
		return base * float(difficulty.get("multiplier", 1.0))
	if base <= 0.0:
		return base
	var multiplier := float(difficulty.rank_multiplier) if enemy_rank.is_empty() else rank_multiplier(enemy_rank)
	return minf((base * float(difficulty.growth_scale) + float(difficulty.growth_bonus)) * multiplier, STAT_LIMIT)


static func scale_attack(base: float, difficulty: Dictionary, enemy_rank: String) -> float:
	if enemy_rank != "boss" or not difficulty.has("vortex_floor"):
		return scale_stat(base, difficulty, enemy_rank)
	if base <= 0.0:
		return base
	var scaled_base := base * float(difficulty.growth_scale)
	var floor_bonus := float(difficulty.growth_bonus) * BOSS_ATTACK_FLOOR_BONUS_SCALE
	return minf(scaled_base + floor_bonus, STAT_LIMIT)


static func floor_at(seed_value: int, floor_number: int) -> Dictionary:
	var number := maxi(1, floor_number)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, number, ID])
	var world_index := rng.randi_range(0, Fields.ORDER.size() - 1)
	var world: String = Fields.ORDER[world_index]
	var backgrounds: Array = Fields.chaos.routes[world]
	var other_index := (world_index + rng.randi_range(1, Fields.ORDER.size() - 1)) % Fields.ORDER.size()
	return {
		"floor": number,
		"world": world,
		"field": str(backgrounds[rng.randi_range(0, backgrounds.size() - 1)]),
		"rank": rank_for(number),
		"terrains": [world, Fields.ORDER[other_index]],
		"difficulty": difficulty_for(number),
	}


static func preview(state: Dictionary) -> Array[Dictionary]:
	var floors: Array[Dictionary] = []
	for offset in range(3):
		floors.append(floor_at(int(state.seed), int(state.floor) + offset))
	return floors
