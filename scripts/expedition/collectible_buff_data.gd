extends RefCounted
const ITEMS := {
	"band":{"name":"训练指环","icon":"equipment/band","element":"","rarity":"普通"},
	"pin":{"name":"潮纹别针","icon":"equipment/pin","element":"cool","rarity":"稀有"},
	"coil":{"name":"弹簧护腕","icon":"equipment/coil","element":"warm","rarity":"史诗"},
	"crown":{"name":"竞赛花冠","icon":"equipment/crown","element":"","rarity":"传说"},
}

static func equipment_item(id: String, _use_original := true) -> Dictionary:
	return ITEMS.get(id, {})

static func required_wearer_element(id: String) -> String:
	return ITEMS.get(id, {}).get("element", "")

static func is_global_collectible(_id: String) -> bool:
	return false

static func reward_eligible(id: String, _pf: Variant) -> bool:
	return ITEMS.has(id)
