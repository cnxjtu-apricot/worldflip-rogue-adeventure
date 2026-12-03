extends RefCounted

const Data = preload("res://scripts/expedition/game_data.gd")
const BuffData = preload("res://scripts/expedition/collectible_buff_data.gd")
const CombatElements = preload("res://scripts/expedition/combat_elements.gd")
const SLOT_COUNT := 6

static func fits(item_id: String, hero_id: String) -> bool:
	if not BuffData.ITEMS.has(item_id) or BuffData.is_global_collectible(item_id) or not Data.HEROES.has(hero_id): return false
	var required := BuffData.required_wearer_element(item_id)
	return required.is_empty() or required == CombatElements.hero_element(hero_id)

static func draft_for(party: Array, slots: Dictionary) -> Dictionary:
	var draft := {}
	for hero: String in party:
		var row: Array = slots.get(hero, [])
		row = row.duplicate()
		if row.is_empty():
			row.resize(SLOT_COUNT)
			row.fill("")
		draft[hero] = row
	return draft

static func owners(slots: Dictionary) -> Dictionary:
	var result := {}
	for hero: String in slots:
		for item_id: String in slots[hero]:
			if not item_id.is_empty(): result[item_id] = hero
	return result

static func valid(slots: Variant, party: Variant, acquired: Variant) -> bool:
	if not slots is Dictionary or not party is Array or not acquired is Array or slots.size() != party.size(): return false
	var seen := {}
	for hero in party:
		if not hero is String or not Data.HEROES.has(hero) or seen.has(hero): return false
		seen[hero] = true
		var row: Variant = slots.get(hero)
		if not row is Array or row.size() != SLOT_COUNT: return false
		for item_id in row:
			if not item_id is String: return false
			if item_id.is_empty(): continue
			if not acquired.has(item_id) or seen.has(item_id) or not fits(item_id, hero): return false
			seen[item_id] = true
	return true
