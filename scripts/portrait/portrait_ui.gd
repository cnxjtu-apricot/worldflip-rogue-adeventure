extends RefCounted
const Art = preload("res://art/provider.gd")
const INK := Color("253b4a")
const MUTED := Color("576c77")
const TEAL := Color("147e83")
const PAPER := Color("f7fafb")
const EDGE := Color("bfd1d2")

static func place(parent: Node, node: Control, rect: Rect2) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size

static func control(parent: Node, rect: Rect2) -> Control:
	var node := Control.new()
	place(parent, node, rect)
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	return node

static func label(parent: Node, caption: String, rect: Rect2, pixels: int = 22, color: Color = INK) -> Label:
	var node := Label.new()
	node.text = caption
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_color_override("font_color", color)
	node.add_theme_font_size_override("font_size", pixels)
	var supplied := Art.ui_font()
	if supplied != null: node.add_theme_font_override("font", supplied)
	place(parent, node, rect)
	return node

static func fit_name(node: Label, _minimum: int = 17) -> Label:
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.clip_text = true
	return node

static func picture(parent: Node, key: String, rect: Rect2, _fit := true) -> TextureRect:
	var node := TextureRect.new()
	node.texture = Art.texture(key)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(parent, node, rect)
	return node

static func element_badge(parent: Node, id: String, rect: Rect2) -> TextureRect:
	return picture(parent, "element/" + id, rect)
