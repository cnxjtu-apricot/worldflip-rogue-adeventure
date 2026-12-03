extends Control

const Names = preload("res://scripts/expedition/guild_name.gd")
const P = preload("res://scripts/portrait/portrait_ui.gd")
const Native = preload("res://scripts/portrait/native_menu_art.gd")

var profile: RefCounted
var registered: Callable
var entry: LineEdit
var counter: Label
var feedback: Label
var confirm: Button

func setup(store: RefCounted, on_registered: Callable) -> void:
	profile = store
	registered = on_registered
	name = "GuildRegistration"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scene := P.picture(self,"res://assets/portrait/town/spring.png",Rect2(Vector2.ZERO,size))
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene.modulate = Color("86979f")

	var card := Control.new()
	add_child(card)
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.38
	card.anchor_bottom = 0.38
	card.offset_left = -300
	card.offset_right = 300
	card.offset_top = -287
	card.offset_bottom = 287
	P.picture(card,"res://assets/common/story/guild_front_girl.png",Rect2(218,-10,370,380),false)
	Native.patch(card,"panel_white",Rect2(0,252,600,322))
	P.picture(card,"res://assets/portrait/party_native/facility_guild_icon.png",Rect2(25,270,56,50)).modulate = P.TEAL
	P.label(card,"冒险家协会登记",Rect2(94,263,470,55),34,P.INK)
	P.label(card,"车队成员将看到你的登记名。",Rect2(31,321,550,39),22,P.MUTED)

	entry = LineEdit.new()
	entry.name = "GuildNameInput"
	entry.placeholder_text = "填写登记名"
	entry.position = Vector2(30,371)
	entry.size = Vector2(540,66)
	entry.virtual_keyboard_enabled = true
	entry.select_all_on_focus = false
	entry.add_theme_font_size_override("font_size",28)
	entry.add_theme_color_override("font_color",P.INK)
	entry.add_theme_color_override("font_placeholder_color",P.MUTED)
	var input_style := Native.stylebox("panel_light")
	input_style.set_content_margin(SIDE_LEFT,15)
	input_style.set_content_margin(SIDE_RIGHT,15)
	entry.add_theme_stylebox_override("normal",input_style)
	var focus := Native.stylebox("panel_teal")
	focus.draw_center = false
	entry.add_theme_stylebox_override("focus",focus)
	card.add_child(entry)
	counter = P.label(card,"",Rect2(431,438,137,38),21,P.MUTED)
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feedback = P.label(card,"",Rect2(30,438,396,44),19,P.INK)
	feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	confirm = Native.button(card,"flat_teal",Rect2(30,490,540,63),_submit,"登记")
	confirm.name = "RegisterGuildName"
	confirm.add_theme_font_size_override("font_size",26)
	entry.text_changed.connect(_refresh)
	entry.text_submitted.connect(func(_text: String): _submit())
	_refresh(entry.text)

func _refresh(text: String) -> void:
	var count := Names.length(Names.trimmed(text))
	counter.text = "%d / %d" % [count,Names.LIMIT]
	confirm.disabled = Names.normalize(text).is_empty()
	feedback.text = ""
	if count > Names.LIMIT: feedback.text = "登记名最多 20 字"
	elif confirm.disabled and not text.is_empty(): feedback.text = "请输入可显示的单行名字"

func _submit() -> void:
	if confirm.disabled or not registered.is_valid(): return
	if not profile.register_guild_name(entry.text):
		feedback.text = "保存失败，请重试"
		feedback.tooltip_text = profile.last_error
		return
	confirm.disabled = true
	entry.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
	var complete := registered
	registered = Callable()
	complete.call_deferred()
