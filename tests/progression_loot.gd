extends SceneTree
## Runs without a renderer or an installed art pack.

const Characters = preload("res://scripts/expedition/character_progression.gd")
const Party = preload("res://scripts/expedition/party_progression.gd")
const Rewards = preload("res://scripts/expedition/reward_rolls.gd")
const RecruitExchange = preload("res://scripts/expedition/recruit_exchange_counter.gd")
const Vortex = preload("res://scripts/expedition/chaos_vortex.gd")
const Fields = preload("res://scripts/expedition/scene_catalog.gd")
const Roster = preload("res://scripts/expedition/game_data.gd")
const Items = preload("res://scripts/expedition/collectible_buff_data.gd")
const Amount = preload("res://scripts/expedition/combat_amount.gd")
const DamageLedger = preload("res://scripts/expedition/damage_number_ledger.gd")
const Fever = preload("res://scripts/expedition/fever_state.gd")
var failed := false

func expect(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _initialize() -> void:
	var hero: String = Roster.HEROES.keys().front()
	var totals := {}
	var awards := Characters.award(totals, [hero], Characters.FIRST_LEVEL_XP)
	expect(Characters.valid_awards(awards, Characters.FIRST_LEVEL_XP), "Invalid XP receipt")
	expect(Characters.level_for(totals[hero]) == 2, "The first level threshold should grant level 2")

	var party := Party.fresh()
	var win := Party.award(party, "first", "boss", 5, {})
	expect(not win.is_empty() and Party.award(party, "first", "boss", 5, {}) == win, "Replayed encounter changed its receipt")
	expect(party.total_xp == Party.xp_for("boss"), "XP was granted twice")
	expect(not Party.consume_growth(party, "capacity", 2).is_empty() and Party.valid_state(party), "Invalid party growth choice")
	var contracted_party := Party.fresh()
	var contracted_win := Party.award(contracted_party, "with-contract", "battle", 0, {"contract_score":5})
	expect(contracted_win.xp == 150 and contracted_win.contract_xp_bonus == 50, "Contract should boost the encounter XP")
	expect(Party.valid_state(contracted_party, Party.COST_GAIN, false, 5), "Contracted party XP should reload")
	expect(not Party.valid_state(contracted_party), "A mismatched contract must fail to validate the credited XP")

	var rng := RandomNumberGenerator.new()
	rng.seed = 812
	for kind in ["battle", "elite", "boss"]:
		for i in 20:
			var key := "%s-%d" % [kind, i]
			var chest := Rewards.draw_battle_chest(Items.ITEMS.keys(), "sword", kind, key, rng)
			expect(Rewards.valid_battle_chest(chest, key, kind), "Invalid chest " + key)

	expect(not Vortex.unlocked({"cleared": ["meadow", "meadow", "unknown"]}), "Repeated worlds unlocked the vortex")
	expect(Vortex.unlocked({"cleared": Fields.ORDER}), "Three different worlds should unlock the vortex")
	var floors := Vortex.preview(Vortex.start(72))
	expect(floors == Vortex.preview(Vortex.start(72)), "The same seed produced different floors")
	expect(floors.size() == 3 and floors[0].terrains[0] != floors[0].terrains[1], "Expected two different field effects")
	expect(Vortex.rank_for(4) == "elite" and Vortex.rank_for(7) == "boss", "Unexpected encounter order")
	var draws := RecruitExchange.from_legacy(1009,10,500)
	RecruitExchange.credit(draws,4,500)
	expect(RecruitExchange.starter_candidate(4, 4) and RecruitExchange.starter_candidate(5, 1), "The starter pool includes shared characters and year-one five-stars")
	expect(not RecruitExchange.starter_candidate(5, 2), "Later five-stars cannot appear in the starter pool")
	expect(not RecruitExchange.redeem(draws, 1, 5, 1), "A balance below 500 cannot be redeemed")
	expect(not RecruitExchange.redeem(draws, 4, 4, 4), "Low-rarity characters cannot be redeemed")
	expect(not RecruitExchange.redeem(draws, 4, 5, 3), "Other banner years cannot redeem this balance")
	expect(RecruitExchange.redeem(draws, 4, 5, 4), "A matching five-star spends its own banner balance")
	expect(RecruitExchange.progress(draws,1)==499 and RecruitExchange.progress(draws,4)==0, "Banner balances should remain independent")
	expect(Vortex.shop_due(14) and Vortex.shop_price_multiplier(14)==2, "Unexpected Vortex supply stop")
	expect(Vortex.supply_gold(14) == 112 and Vortex.supply_gold(15) == 168, "Supply should scale with the next stop")
	var harder := Vortex.start(72, 3)
	expect(Vortex.preview(harder)[0].difficulty.vortex_tier == 3, "Floor preview should use the selected difficulty")
	expect(Vortex.Modes.unlocked([100,100,99,0,0,0], 2) and not Vortex.Modes.unlocked([100,100,99,0,0,0], 3), "Difficulty should unlock only after the previous tier reaches floor 100")
	expect(Vortex.cleared_floors({"floor": 14})==13 and Vortex.cleared_floors({"floor": 14, "cleared": true})==14, "Vortex records count completed floors")
	expect(is_equal_approx(Vortex.boss_attack(10.0,60.0,35.0),35.0), "The ramp must respect the cap")
	var fever := Fever.new()
	fever.start_phase(15.0)
	fever.advance(3.0)
	var fill: float = fever.ratio()
	fever.extend(8.0)
	expect(is_equal_approx(fever.ratio(), fill) and is_equal_approx(fever.remaining, 20.0), "Fever extension should preserve fill")
	expect(Amount.display(120000000000.0) == "1.20KE", "Large damage should preserve the expected suffix and precision")
	var ledger := DamageLedger.new()
	ledger.add(5, "skill", 13.0, true)
	var hit := ledger.add(5, "skill", 7.0, false)
	expect(hit.amount == 20.0 and hit.hits == 2 and not hit.weak, "Damage ledger should retain totals and flag mixed weak hits correctly")
	print("Progression, chest and vortex checks ", "failed" if failed else "passed")
	quit(1 if failed else 0)
