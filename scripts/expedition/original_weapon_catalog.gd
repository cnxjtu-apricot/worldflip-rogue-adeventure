extends RefCounted
const Catalog = preload("res://scripts/expedition/collectible_buff_data.gd")
static var items: Dictionary = Catalog.ITEMS

static func max_rank(id: String) -> int:
	return 4 if items.has(id) else 0
