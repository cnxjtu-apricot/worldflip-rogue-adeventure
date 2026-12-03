extends RefCounted
## Resolve logical art slots only from locally supplied project resources.

const BINDINGS := "res://art/bindings.json"
const LOCAL := "res://art/local/"
static var bindings: Dictionary
static var loaded := false
static var fallback_textures: Dictionary = {}

static func resolve(group: String, key: String) -> Resource:
	if not loaded:
		loaded = true
		if FileAccess.file_exists(BINDINGS):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BINDINGS))
			if parsed is Dictionary: bindings = parsed
	var section: Variant = bindings.get(group, {})
	if not section is Dictionary: return null
	var filepath: Variant = section.get(key)
	if not filepath is String: return null
	if not filepath.begins_with(LOCAL) or filepath != filepath.simplify_path(): return null
	return ResourceLoader.load(filepath) if ResourceLoader.exists(filepath) else null

static func texture(key: String) -> Texture2D:
	var exact := resolve("textures", key) as Texture2D
	if exact != null: return exact
	if fallback_textures.has(key): return fallback_textures[key]
	# Neutral swatches keep layout, material sampling and aspect-ratio math usable
	# during content authoring. Decorative overlays disappear when left unbound.
	var color := Color.TRANSPARENT
	var extent := Vector2i(48, 48)
	if key.ends_with("/hall.png") or key.ends_with("/spring.png"):
		color = Color("e0ebee")
	elif key.contains("/faces/") or key.begins_with("hero/") or key.begins_with("equipment/"):
		color = Color.from_hsv(fposmod(float(key.hash()) / 255.0, 1.0), 0.32, 0.78)
		if key.begins_with("hero/"): extent = Vector2i(12,12)
	elif key.ends_with("/paddle.png"):
		color = Color("36667b")
		extent = Vector2i(8, 48)
	elif key == "hud/chain_hex":
		color = Color.WHITE
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([color.lightened(0.08),color])
	var swatch := GradientTexture2D.new()
	swatch.gradient = gradient
	swatch.width = extent.x
	swatch.height = extent.y
	fallback_textures[key] = swatch
	return swatch

static func animation(id: String) -> SpriteFrames:
	var supplied := resolve("animations", id) as SpriteFrames
	if supplied != null: return supplied
	var result := SpriteFrames.new()
	for action in ["neutral","walk_front","walk_back","skill_ready","revive","dead","win","battle_win","hover","dash","fly","idle"]:
		result.add_animation(action)
		result.add_frame(action, texture("hero/" + id))
	return result

static func sound(key: String) -> AudioStream:
	return resolve("audio", key) as AudioStream

static func ui_font() -> Font:
	return resolve("fonts", "ui") as Font
