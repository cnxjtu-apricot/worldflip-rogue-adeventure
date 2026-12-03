extends SceneTree
## Runs without a renderer or an installed art pack.

const Characters = preload("res://scripts/expedition/character_progression.gd")
const Party = preload("res://scripts/expedition/party_progression.gd")
const Rewards = preload("res://scripts/expedition/reward_rolls.gd")
const Vortex = preload("res://scripts/expedition/chaos_vortex.gd")
const Fields = preload("res://scripts/expedition/scene_catalog.gd")
const Roster = preload("res://scripts/expedition/game_data.gd")
const Items = preload("res://scripts/expedition/collectible_buff_data.gd")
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
	print("Progression, chest and vortex checks ", "failed" if failed else "passed")
	quit(1 if failed else 0)
