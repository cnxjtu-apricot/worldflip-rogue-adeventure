extends RefCounted
const Art = preload("res://art/provider.gd")

static func texture(key: String) -> Texture2D:
	return Art.texture("hud/" + key)
