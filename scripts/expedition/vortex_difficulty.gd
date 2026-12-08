extends RefCounted

const MAX_DIFFICULTY := 5
const UNLOCK_FLOOR := 100
const TITLE_FLOOR := 40
const STONE_LIMIT := 3_000_000
const LEVEL_XP := 1_000_000
const TITLES := ["", "弹斗兵", "弹斗士", "弹豆将", "弹斗王", "弹斗星"]
const PF_TYPES := ["sword", "beam", "fist"]
const SUMMON_LIMIT := 8
const GOLD_DIVISOR := 5
const SHOP_MARKUP := 6
const SUPPLY_GOLD_PER_BAND := 56
const DEPTH_STONES_PER_FLOOR := 480
const CHEST_ITEM_CHANCE := 0.66

static func roll_chest_items(seed_value: int, key: String, candidates: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed=hash([seed_value,key,"vortex-chest-items"])
	return candidates.filter(func(_id): return rng.randf()<CHEST_ITEM_CHANCE)

static func gold_payout(state: Dictionary, income: int, commit: bool = false) -> int:
	if mode(state)==0: return income
	var carried := income+int(state.get("gold_remainder",0))
	if commit: state.gold_remainder=carried%GOLD_DIVISOR
	@warning_ignore("integer_division")
	return carried/GOLD_DIVISOR

static func shop_price(state: Dictionary, price: int) -> int:
	return price*SHOP_MARKUP if mode(state)>0 else price

static func progress() -> Dictionary:
	return {"best":[0, 0, 0, 0, 0, 0], "tier_zero_stones":0}

static func mode(state: Dictionary) -> int:
	return int(state.get("difficulty", 0))

static func valid_mode(value: Variant) -> bool:
	return (value is int or value is float) and value>=0 and value<=MAX_DIFFICULTY and float(value)==floorf(float(value))

static func unlocked(best: Array, difficulty: int) -> bool:
	return difficulty >= 0 and difficulty <= MAX_DIFFICULTY and (difficulty == 0 or best[difficulty-1] >= UNLOCK_FLOOR)

static func multiplier(difficulty: int) -> float:
	return pow(1.5, difficulty)

static func stone_payout(stones: int, earned: int) -> int:
	var full := mini(stones, maxi(0, STONE_LIMIT - earned))
	@warning_ignore("integer_division")
	return full + (stones - full) / 1000

static func enemy_count(seed_value: int, floor_number: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, floor_number, "vortex-wave-size"])
	return 4 + mini(10, floori(11.0 * pow(rng.randf(), 1.0 / _density(floor_number))))

static func _density(floor_number: int) -> float:
	return 1.0 + float(floor_number) / 50.0

static func xp_per_kill(floor_number: int) -> int:
	var expected_enemies := 4.0
	for extra in range(1, 11):
		expected_enemies += 1.0 - pow(float(extra) / 11.0, _density(floor_number))
	# Normalize by the number of normal floors in each interval. After 100,
	# five of every seven floors continue giving XP.
	var levels_per_normal := 10.0/8.0 if floor_number<=10 else 20.0/28.0 if floor_number<=50 else 12.5/36.0 if floor_number<=100 else 7.0/40.0
	return roundi(LEVEL_XP * levels_per_normal / expected_enemies)
