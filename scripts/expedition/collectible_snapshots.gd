extends RefCounted

const Buffs = preload("res://scripts/expedition/collectible_buff_data.gd")
const SLOT_COUNT := 3

static func empty_slots() -> Array:
	return [{},{},{}]

static func limits(record: Dictionary, fallback: Dictionary) -> Dictionary:
	return {"capacity":int(record.get("capacity",fallback.capacity)),
		"member_limit":int(record.get("member_limit",fallback.member_limit))}

static func valid_items(items: Variant) -> bool:
	if not items is Array or items.size() > Buffs.ITEMS.size(): return false
	var seen := {}
	for id in items:
		if not id is String or seen.has(id) or not Buffs.ITEMS.has(id): return false
		seen[id] = true
	return true

static func valid_slots(slots: Variant) -> bool:
	if not slots is Array or slots.size() != SLOT_COUNT: return false
	var runs := {}
	for snapshot in slots:
		if not snapshot is Dictionary: return false
		if snapshot.is_empty(): continue
		var run_id: Variant = snapshot.get("run_id")
		var saved_at: Variant = snapshot.get("saved_at")
		if not run_id is String or run_id.is_empty() or runs.has(run_id): return false
		if not snapshot.get("name") is String or not valid_items(snapshot.get("item_ids")): return false
		if snapshot.has("capacity") or snapshot.has("member_limit"):
			for key in ["capacity","member_limit"]:
				var value: Variant = snapshot.get(key)
				if not (value is int or value is float) or not is_finite(float(value)) or value != floor(value): return false
			if snapshot.capacity < 10 or snapshot.capacity > 0x7fffffff or snapshot.member_limit < 3 or snapshot.member_limit > 9: return false
		if not (saved_at is int or saved_at is float) or not is_finite(float(saved_at)) or float(saved_at) < 0.0: return false
		runs[run_id] = true
	return true
