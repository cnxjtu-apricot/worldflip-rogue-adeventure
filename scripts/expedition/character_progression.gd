extends RefCounted

const Data = preload("res://scripts/expedition/game_data.gd")
const MAX_LEVEL := 80
const FIRST_LEVEL_XP := 100
const XP_PER_LEVEL := 25
const HP_PER_LEVEL := 0.025
const ATTACK_PER_LEVEL := 0.02
const MAX_XP := 84925

static func required_total(level: int) -> int:
	var completed := clampi(level, 1, MAX_LEVEL) - 1
	return completed * FIRST_LEVEL_XP + int(completed * (completed - 1) * XP_PER_LEVEL / 2.0)

static func level_for(total: int) -> int:
	var low := 1
	var high := MAX_LEVEL
	while low < high:
		var level := (low + high + 1) >> 1
		if required_total(level) <= total:
			low = level
		else:
			high = level - 1
	return low

static func hp_scale(level: int) -> float:
	return 1.0 + (level - 1) * HP_PER_LEVEL

static func attack_scale(level: int) -> float:
	return 1.0 + (level - 1) * ATTACK_PER_LEVEL

static func progress(total: int) -> Dictionary:
	var level := level_for(total)
	return {"level":level, "max_level":MAX_LEVEL, "total_xp":total,
		"xp":total-required_total(level), "threshold":0 if level==MAX_LEVEL else FIRST_LEVEL_XP+(level-1)*XP_PER_LEVEL,
		"hp_scale":hp_scale(level), "attack_scale":attack_scale(level)}

static func award(totals: Dictionary, participants: Array, amount: int, weapon_bonuses: Dictionary = {}) -> Array:
	var rows: Array = []
	for hero: String in participants:
		var before := int(totals.get(hero, 0))
		var bonus := float(weapon_bonuses.get(hero,0.0))
		var after := mini(MAX_XP, before + roundi(amount*(1.0+bonus)))
		if after <= before: continue
		totals[hero] = after
		var row := {"hero":hero,"xp":after-before,"total_before":before,"total_after":after,
			"level_before":level_for(before),"level_after":level_for(after)}
		if bonus>0.0: row.weapon_xp_bonus=bonus
		rows.append(row)
	return rows

static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=minimum and value<=maximum and value==floor(float(value))

static func valid_totals(totals: Variant) -> bool:
	if not totals is Dictionary: return false
	for hero in totals:
		if not Data.HEROES.has(hero) or not _whole(totals[hero], 0, MAX_XP): return false
	return true

static func copy_totals(totals: Dictionary) -> Dictionary:
	var result := {}
	for hero in totals:
		if int(totals[hero]) > 0: result[hero] = int(totals[hero])
	return result

static func valid_participants(participants: Variant) -> bool:
	if not participants is Array or participants.size() > Data.PartyRules.MAX_MEMBERS: return false
	var seen := {}
	for hero in participants:
		if not hero is String or not Data.HEROES.has(hero) or seen.has(hero): return false
		seen[hero] = true
	return true

static func valid_awards(rows: Variant, amount: int) -> bool:
	if not rows is Array or rows.size() > Data.PartyRules.MAX_MEMBERS: return false
	var seen := {}
	for row in rows:
		if not row is Dictionary or not row.get("hero") is String or not Data.HEROES.has(row.hero) or seen.has(row.hero): return false
		for key in ["total_before", "total_after", "xp"]:
			if not _whole(row.get(key), 0, MAX_XP): return false
		for key in ["level_before", "level_after"]:
			if not _whole(row.get(key), 1, MAX_LEVEL): return false
		var before := int(row.total_before)
		var after := int(row.total_after)
		var bonus: Variant=row.get("weapon_xp_bonus",0.0)
		if not (bonus is int or bonus is float) or float(bonus) not in [0.0,0.5]: return false
		if after<=before or after!=mini(MAX_XP,before+roundi(amount*(1.0+float(bonus)))) or int(row.xp)!=after-before: return false
		if row.get("level_before")!=level_for(before) or row.get("level_after")!=level_for(after): return false
		seen[row.hero]=true
	return true
