extends RefCounted
const Data = preload("res://scripts/expedition/game_data.gd")

static func hero_element(id: String) -> String:
	return Data.HEROES.get(id, {}).get("element", "")
