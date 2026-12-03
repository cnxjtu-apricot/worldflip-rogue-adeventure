extends RefCounted
const Native = preload("res://scripts/portrait/native_menu_art.gd")

static func bare(parent: Node, rect: Rect2, action: Callable) -> Button:
	var button := Native.button(parent, "", rect, action)
	button.flat = true
	for state in ["normal","hover","pressed","disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return button
