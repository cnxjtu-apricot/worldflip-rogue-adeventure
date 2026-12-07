extends RefCounted

const Fields = preload("res://scripts/expedition/scene_catalog.gd")
const WorldRoute = preload("res://scripts/expedition/world_route.gd")

const ID = "chaos_vortex"
const UNLOCK_COUNT = 3
const FLOOR_ORDER = ["normal", "normal", "normal", "elite", "normal", "normal", "boss"]
const SHOP_INTERVAL := 14
const SHOP_STOCK_SIZE := 9
const SHOP_PURCHASE_LIMIT := 3
const BOSS_RAMP_INTERVAL := 30.0
const BOSS_ATTACK_CAP := 0.8
const GROWTH_FACTOR = 1.2
const FLOOR_BONUS = 10.0
const STAT_LIMIT = 1.0e290
# Multipliers relative to floor 10. Interpolate in log space so each tier
# has a steady per-floor growth rate and joins the next tier without a jump.
const HEALTH_TIERS := [
	Vector2(10, 1.0),
	Vector2(50, 64.0),
	Vector2(100, 2300.0),
	Vector2(200, 60000.0),
]
const LATE_HEALTH_GROWTH := 1.015


static func unlocked(progress: Dictionary) -> bool:
	return WorldRoute.normalize_progress(progress).cleared.size() >= UNLOCK_COUNT


static func start(seed_value: int) -> Dictionary:
	return {"seed": seed_value, "floor": 1}


static func advance(state: Dictionary) -> Dictionary:
	return {"seed": int(state.seed), "floor": int(state.floor) + 1}


static func cleared_floors(state: Dictionary) -> int:
	return maxi(0, int(state.get("floor", 1)) - (0 if state.get("cleared", false) else 1))


static func rank_for(floor_number: int) -> String:
	return FLOOR_ORDER[posmod(maxi(1, floor_number) - 1, FLOOR_ORDER.size())]


static func shop_due(floor_number: int) -> bool:
	return floor_number>0 and floor_number%SHOP_INTERVAL==0


static func shop_price_multiplier(floor_number: int) -> int:
	@warning_ignore("integer_division")
	return (floor_number+9)/10


static func boss_attack(base: float, battle_seconds: float, limit: float) -> float:
	return minf(limit,base*pow(2.0,minf(960.0,floorf((battle_seconds+0.000001)/BOSS_RAMP_INTERVAL))))


static func rank_multiplier(rank: String) -> float:
	match rank:
		"boss": return 10.0
		"elite": return 3.0
	return 1.0


static func difficulty_for(floor_number: int) -> Dictionary:
	var number := maxi(1, floor_number)
	var completed := mini(number, int(HEALTH_TIERS[0].x)) - 1
	var growth := pow(GROWTH_FACTOR, completed)
	var increment := GROWTH_FACTOR - 1.0
	# Sum 10 * k * 1.2^(completed-k) for each cleared floor k.
	var bonus := FLOOR_BONUS * (GROWTH_FACTOR * (growth - 1.0) / increment - completed) / increment
	var late_scale := health_tier_multiplier(number)
	return {
		"vortex_floor": number,
		"growth_scale": growth * late_scale,
		"growth_bonus": bonus * late_scale,
		"rank_multiplier": rank_multiplier(rank_for(number)),
	}


static func health_tier_multiplier(floor_number: int) -> float:
	var previous: Vector2 = HEALTH_TIERS[0]
	if floor_number <= previous.x: return previous.y
	for index in range(1, HEALTH_TIERS.size()):
		var next: Vector2 = HEALTH_TIERS[index]
		if floor_number <= next.x:
			var progress := inverse_lerp(previous.x, next.x, float(floor_number))
			return exp(lerpf(log(previous.y), log(next.y), progress))
		previous = next
	var exponent := log(previous.y) + (float(floor_number) - previous.x) * log(LATE_HEALTH_GROWTH)
	return exp(minf(exponent, log(STAT_LIMIT)))


static func scale_stat(base: float, difficulty: Dictionary, enemy_rank: String = "") -> float:
	if not difficulty.has("vortex_floor"):
		return base * float(difficulty.get("multiplier", 1.0))
	if base <= 0.0:
		return base
	var multiplier := float(difficulty.rank_multiplier) if enemy_rank.is_empty() else rank_multiplier(enemy_rank)
	return minf((base * float(difficulty.growth_scale) + float(difficulty.growth_bonus)) * multiplier, STAT_LIMIT)


static func scale_attack(base: float, difficulty: Dictionary, enemy_rank: String) -> float:
	if not difficulty.has("vortex_floor"):
		return base * float(difficulty.get("multiplier", 1.0))
	if base <= 0.0:
		return base
	var floor_number := maxi(1, int(difficulty.vortex_floor))
	var rank_attack := 1.2 if enemy_rank == "boss" else 1.1 if enemy_rank == "elite" else 1.0
	return minf((base + float(floor_number) / 3.0) * rank_attack, STAT_LIMIT)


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
