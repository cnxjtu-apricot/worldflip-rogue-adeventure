extends RefCounted

const Catalog = preload("res://scripts/expedition/original_weapon_catalog.gd")

static func valid_ranks(value: Variant) -> bool:
	if not value is Dictionary: return false
	for id in value:
		if not id is String or not Catalog.items.has(id) or not _valid_count(value[id], 0, Catalog.max_rank(id)): return false
	return true

static func copy_ranks(value: Dictionary) -> Dictionary:
	var result := {}
	for id: String in value:
		if int(value[id])>0: result[id]=int(value[id])
	return result

static func valid_record(record: Dictionary) -> bool:
	if not record.has("weapon_rank_snapshot"): return not record.has("weapon_draws")
	if not record.has("equipment") or not valid_ranks(record.weapon_rank_snapshot): return false
	var draws: Variant = record.get("weapon_draws")
	var owned: Variant = record.get("buff_ids")
	if not draws is Dictionary or not owned is Array: return false
	for id in draws:
		if not id is String or not Catalog.items.has(id) or not owned.has(id): return false
		if not _valid_count(draws[id], 1, Catalog.max_rank(id)-int(record.weapon_rank_snapshot.get(id,0))): return false
	return true

static func earned_ranks(record: Dictionary) -> Dictionary:
	var result := copy_ranks(record.weapon_rank_snapshot)
	for id: String in record.weapon_draws:
		result[id] = int(result.get(id,0))+int(record.weapon_draws[id])
	return result

static func can_advance(previous: Dictionary, record: Dictionary) -> bool:
	if not valid_record(record): return false
	if previous.has("weapon_rank_snapshot")!=record.has("weapon_rank_snapshot"): return false
	if not record.has("weapon_rank_snapshot"): return true
	if copy_ranks(previous.weapon_rank_snapshot)!=copy_ranks(record.weapon_rank_snapshot): return false
	for id: String in previous.weapon_draws:
		if int(record.weapon_draws.get(id,0))<int(previous.weapon_draws[id]): return false
	return true

static func _valid_count(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and value>=minimum and value<=maximum
