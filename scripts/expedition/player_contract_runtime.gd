extends RefCounted
## Battle-scoped restrictions. Their clocks advance only during combat.

const PF_ACTION := 1
const SKILL_ACTION := 2
const DASH_ACTION := 4
const HEX_INTERVAL := 30.0
const HEX_DURATION := 5.0
const GLOBAL_COOLDOWN := 2.0
const STATUSES := ["paralysis", "root", "poison", "sleep"]
const STATUS_LABELS := {"paralysis":"麻痹", "root":"禁锢", "poison":"中毒", "sleep":"睡眠"}

var global_cooldown := 0.0
var party_status := ""
var party_status_left := 0.0
var root_left: float:
	get:
		var arena = _arena_ref.get_ref() if _arena_ref != null else null
		return float(arena.ball.skill_holds.get("contract",0.0)) if is_instance_valid(arena) and is_instance_valid(arena.ball) else 0.0
var locked_direction := -1
var locked_hero := ""

var _arena_ref: WeakRef
var _rules: Dictionary = {}
var _hex_in := HEX_INTERVAL
var _poison_in := 1.0
var _hex_targets: Array = []
var _hex_rng := RandomNumberGenerator.new()
var _lock_rng := RandomNumberGenerator.new()

func begin_battle(arena: Node2D) -> void:
	_arena_ref = weakref(arena)
	_rules = arena.run.contracts.get("values",{})
	global_cooldown = 0.0
	party_status = ""
	party_status_left = 0.0
	locked_direction = -1
	locked_hero = ""
	_hex_in = HEX_INTERVAL
	_poison_in = 1.0
	_hex_targets.clear()
	if _rules.get("party-dispel",false) or _rules.get("random-skill-lock",false):
		var seed := int(arena.run.seed_value) ^ str(arena.run.battle_progress_key()).hash()
		_hex_rng.seed = seed ^ 0x179468
		_lock_rng.seed = seed ^ 0x3D186C

func apply_opening_health(arena: Node2D) -> void:
	if _rules.get("opening-hp", "") != "battle": return
	var active: Dictionary = arena.run.party_progress.active_battle
	if active.get("key", "") != arena.run.battle_progress_key() or active.get("opening_hp_paid",false): return
	for hero: String in arena.run.living():
		var member: Dictionary = arena.run.members[hero]
		member.hp = maxf(minf(1.0, float(member.hp)), float(member.hp) * 0.5)
	active.opening_hp_paid = true

func finish_opening(arena: Node2D) -> void:
	if not _rules.get("opening-zero-charge",false): return
	for hero: String in arena.run.party:
		arena.run.members[hero].gauge = 0.0

func advance(arena: Node2D, delta: float) -> void:
	global_cooldown = maxf(0.0, global_cooldown - delta)
	if not _rules.get("party-dispel",false): return
	var remaining := delta
	while remaining >= _hex_in:
		_tick_status(arena,_hex_in)
		remaining -= _hex_in
		_hex_in = HEX_INTERVAL
		_dispel_party(arena)
		_apply_status(arena, STATUSES[_hex_rng.randi_range(0, STATUSES.size()-1)])
	_hex_in -= remaining
	_tick_status(arena,remaining)

func on_action(action: int) -> void:
	if (int(_rules.get("action-gcd",0)) & action) != 0:
		global_cooldown = GLOBAL_COOLDOWN

func on_fall() -> void:
	if _rules.get("fall-gcd",false): global_cooldown = GLOBAL_COOLDOWN

func skill_block_reason(hero: String) -> String:
	if party_status != "paralysis" and global_cooldown <= 0.000001 and locked_direction < 0 and locked_hero.is_empty(): return ""
	var arena = _arena_ref.get_ref() if _arena_ref != null else null
	if not is_instance_valid(arena): return ""
	var run: RefCounted = arena.run
	if not run.alive(hero): return ""
	if party_status == "paralysis" and hero in _hex_targets: return "麻痹 · 无法释放技能"
	if global_cooldown > 0.000001: return "公共冷却 · %.1f 秒" % global_cooldown
	var living: Array = run.living()
	if _direction_allows_alternative(run, living) and run.skill_slot(hero) == locked_direction:
		return "方向锁定 · 使用其他方向的技能后解除"
	if hero == locked_hero and _other_unlocked_hero(run, living, hero):
		return "技能锁定 · 使用另一技能后解除"
	return ""

func _direction_allows_alternative(run: RefCounted, living: Array) -> bool:
	return locked_direction >= 0 and living.any(func(id): return run.skill_slot(id) != locked_direction)

func _other_unlocked_hero(run: RefCounted, living: Array, hero: String) -> bool:
	var direction_lock := _direction_allows_alternative(run,living)
	return living.any(func(id): return id != hero and (not direction_lock or run.skill_slot(id) != locked_direction))

func on_skill_cast(arena: Node2D, hero: String) -> void:
	on_action(SKILL_ACTION)
	var duration := float(_rules.get("skill-root",0.0))
	if duration > 0.0: arena.ball.hold_for_contract(duration)
	if _rules.get("direction-lock",false): locked_direction = arena.run.skill_slot(hero)
	if not _rules.get("random-skill-lock",false): return
	var living: Array = arena.run.living()
	var candidates := living.filter(func(id): return id != locked_hero and _other_unlocked_hero(arena.run,living,id))
	locked_hero = "" if candidates.is_empty() else str(candidates[_lock_rng.randi_range(0,candidates.size()-1)])

func blocks_damage() -> bool:
	return party_status == "sleep"

func on_health_damage() -> void:
	if party_status != "sleep": return
	party_status = ""
	party_status_left = 0.0

func _apply_status(arena: Node2D, status: String) -> void:
	var run: RefCounted = arena.run
	_hex_targets = run.living().filter(func(hero): return not run.Conditions.immune(run,hero,status))
	if _hex_targets.is_empty():
		party_status = ""
		party_status_left = 0.0
		return
	party_status = status
	party_status_left = HEX_DURATION
	_poison_in = 1.0
	if status == "root": arena.ball.hold_for_contract(HEX_DURATION, true)
	arena.event_message.emit("禁忌咒文 · " + STATUS_LABELS[status])

func _tick_status(arena: Node2D, delta: float) -> void:
	if party_status_left <= 0.0: return
	if party_status == "poison":
		_poison_in -= minf(party_status_left,delta)
		while _poison_in <= 0.000001:
			_poison_in += 1.0
			for hero: String in _hex_targets:
				if not arena.run.alive(hero): continue
				if arena.run.buff_runtime.custom.pact_seconds(hero) > 0.0: continue
				var member: Dictionary = arena.run.members[hero]
				var damage := minf(float(member.hp) * 0.01, maxf(0.0, float(member.hp)-1.0))
				member.hp -= damage
				if damage > 0.0: arena.add_number(arena.ball.member_position(hero),damage,"hurt")
	party_status_left = maxf(0.0, party_status_left-delta)
	if party_status_left <= 0.000001:
		party_status = ""
		_hex_targets.clear()

func _dispel_party(arena: Node2D) -> void:
	var run: RefCounted = arena.run
	arena.pierce_time = 0.0
	arena.float_time = 0.0
	arena.pf_buff = 0.0
	arena.pf_token = 0.0
	arena.weapon_attack_buff = 0.0
	run.weapon_token = 0.0
	for hero: String in run.party:
		var member: Dictionary = run.members[hero]
		member.buff = 0.0
		member.buff_amount = 0.0
		member.invulnerable = 0.0
		member.shields.clear()
	run.talent_runtime.dispel_positive_buffs()
	run.node_passives.dispel_positive_buffs()
	run.buff_runtime.dispel_temporary_bonuses()
