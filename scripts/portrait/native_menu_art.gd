extends RefCounted
const P = preload("res://scripts/portrait/portrait_ui.gd")
const Art = preload("res://art/provider.gd")

static func stylebox(kind: String, tint := Color.WHITE) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	var colors := {"orange":Color("bc6a2a"),"teal":Color("357a82"),"gray":Color("c6d1d3"),"light":Color("e1e9ea")}
	box.bg_color = Color("f7fafb")
	for key in colors:
		if kind.contains(key): box.bg_color = colors[key]
	if kind == "panel_orange": box.bg_color = Color("fff8ed")
	box.bg_color *= tint
	box.set_corner_radius_all(7)
	box.border_color = Color("c98742") if kind == "panel_orange" else Color("c4d1d5")
	box.set_border_width_all(1)
	return box

static func patch(parent: Node, kind: String, rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", stylebox(kind))
	P.place(parent, panel, rect)
	var supplied := Art.resolve("textures","menu/"+kind) as Texture2D
	if supplied != null:
		var picture_node := P.picture(panel,"menu/"+kind,Rect2(Vector2.ZERO,rect.size))
		picture_node.stretch_mode = TextureRect.STRETCH_SCALE
	return panel

static func picture(parent: Node, key: String, rect: Rect2, tint := Color.WHITE) -> TextureRect:
	var icon := P.picture(parent, "menu/"+key, rect)
	icon.modulate = tint
	if Art.resolve("textures","menu/"+key) == null:
		var marks := {"return_arrow":"←","bell":"◇","party":"●","dropdown":"⌄"}
		if marks.has(key):
			var text := P.label(icon, marks[key], Rect2(Vector2.ZERO,rect.size), mini(26,int(rect.size.y*0.74)),P.INK)
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return icon

static func button(parent: Node, kind: String, rect: Rect2, action: Callable, title: String = "") -> Button:
	var node := Button.new()
	node.text = title
	node.add_theme_color_override("font_color", P.INK)
	for state in ["normal","hover","pressed"]:
		node.add_theme_stylebox_override(state, stylebox(kind))
	node.add_theme_stylebox_override("disabled", stylebox("flat_gray"))
	P.place(parent, node, rect)
	if action.is_valid(): node.pressed.connect(action)
	return node
