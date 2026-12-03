extends RefCounted
## Account currency paid for an expedition or commission.

const MANA_REWARD_MULTIPLIER := 5.0
const STONE_REWARD_MULTIPLIER := 0.5
const MANA_PER_GOLD := 0.2 * MANA_REWARD_MULTIPLIER

static func mana_multiplier(leader_bonus: float, passive_bonus: float) -> float:
	return 1.0 + clampf(leader_bonus, 0.0, 0.05) + clampf(passive_bonus, 0.0, 0.05)

static func expedition_rewards(gold: int, earns_mana: bool, mana_bonus: float, reward_multiplier: float = 1.0) -> Dictionary:
	var weighted_gold := float(gold) * reward_multiplier
	return {
		"stones": floori(weighted_gold * STONE_REWARD_MULTIPLIER),
		"mana": floori(weighted_gold * MANA_PER_GOLD * mana_bonus) if earns_mana else 0,
	}

static func commission_rewards(offer: Dictionary, mana_bonus: float = 1.0) -> Dictionary:
	return {
		"stones": floori(float(offer.stones) * STONE_REWARD_MULTIPLIER),
		"mana": floori(float(offer.mana) * MANA_REWARD_MULTIPLIER * mana_bonus),
	}
