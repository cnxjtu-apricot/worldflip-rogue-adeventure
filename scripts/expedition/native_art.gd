extends RefCounted
const Provider = preload("res://art/provider.gd")

static func texture(path: String) -> Texture2D:
	return Provider.texture(path)

static func frames(id: String, _animation: String = "") -> SpriteFrames:
	return Provider.animation(id)

static func actor(id: String, factor := 3.0, _walk_only := false) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames(id)
	sprite.scale = Vector2.ONE * factor
	sprite.play("walk_front")
	return sprite
