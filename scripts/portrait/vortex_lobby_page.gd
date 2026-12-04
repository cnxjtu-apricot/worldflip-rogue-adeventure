extends Control
## Three selectable player placards share one party display, as in the original room.

const P = preload("res://scripts/portrait/portrait_ui.gd")
const Menu = preload("res://scripts/portrait/menu_chrome.gd")
const Native = preload("res://scripts/portrait/native_menu_art.gd")
const Mobile = preload("res://scripts/portrait/mobile_layout.gd")
const Data = preload("res://scripts/expedition/game_data.gd")
const Art = preload("res://scripts/expedition/native_art.gd")
const Items = preload("res://scripts/expedition/collectible_buff_data.gd")
const Equipment = preload("res://scripts/expedition/run_equipment.gd")
const ROOT := "res://assets/portrait/vortex_lobby/"
const PARTY := "res://assets/portrait/party_native/"
const RIFT := "res://assets/journey_v07/rift.png"
static var face_anchors: Dictionary = _load_face_anchors()

var service: Node
var on_leave: Callable
var on_edit: Callable
var loadout_pending := false
var requested_ready: Variant = null
var stage: Control
var footer: Control
var selected_seat := 0
var party_page := 0
var previous_party: Array = []
var gear_hero := ""
var cards: Control
var swipe_start := Vector2.ZERO
var swipe_index := -1

static func _load_face_anchors() -> Dictionary:
	var path := PARTY+"skill_wheel_face_anchors.json"
	if not FileAccess.file_exists(path): return {}
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return source.characters if source is Dictionary and source.get("characters") is Dictionary else {}

func setup(lan: Node, leave: Callable, edit_hero: Callable = Callable()) -> void:
	service = lan
	on_leave = leave
	on_edit = edit_hero
	name = "VortexRoomPage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var hall := P.picture(self, ROOT+"hall.png", Rect2(0,0,720,1280))
	# The original hall extends beyond both screen edges; three arches and
	# the lower rim of the platform remain visible around the party display.
	var fit_hall := func():
		var factor := maxf(size.x*1.40/240.0,(size.y+16.0)/440.0)
		hall.size = Vector2(240,440)*factor
		hall.position = Vector2((size.x-hall.size.x)*0.5,-16)
	resized.connect(fit_hall)
	fit_hall.call()
	Native.patch(self,"header_bg",Rect2(0,-7,720,107))
	Native.picture(self,"bell",Rect2(25,22,34,36),P.MUTED)
	P.label(self,"时空联结",Rect2(76,8,295,64),28,P.INK).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stage = P.control(self,Rect2(0,250,720,745))
	Mobile.vertical(stage,1280,0.46)
	footer = P.control(self,Rect2(0,1010,720,270))
	Mobile.vertical(footer)
	refresh()

func refresh() -> void:
	# Ready changes only repaint the player/status controls. Preserve the party
	# page, including large illustration textures, across network updates.
	if requested_ready != null and service.members.get(service.local_id(),{}).get("ready")==requested_ready:
		requested_ready = null
	if not service.members.has(selected_seat):
		selected_seat = service.local_id() if service.members.has(service.local_id()) else 0
		party_page = 0
		gear_hero = ""
	var row: Dictionary = service.members.get(selected_seat,{})
	var party: Array = row.get("party",[])
	party_page = clampi(party_page,0,maxi(0,ceili(party.size()/3.0)-1))
	if not party.slice(party_page*3,party_page*3+3).has(gear_hero): gear_hero = ""
	for node in stage.get_children():
		if node != cards:
			stage.remove_child(node)
			node.queue_free()
	for node in footer.get_children():
		footer.remove_child(node)
		node.queue_free()
	for i in 3:
		seat_tag(i+1,service.members.get(i+1,{}))
	var identity := [selected_seat,row.get("name",""),party,row.get("leader",""),row.get("equipment",{}),party_page,gear_hero,can_edit_selected()]
	if identity != previous_party:
		if is_instance_valid(cards):
			stage.remove_child(cards)
			cards.queue_free()
		build_party(row)
		previous_party = identity.duplicate(true)
	build_actions()
	build_footer()

func select_seat(id: int) -> void:
	if id == selected_seat or not service.members.has(id): return
	selected_seat = id
	party_page = 0
	gear_hero = ""
	refresh()

func turn_page(direction: int) -> void:
	var party: Array = service.members.get(selected_seat,{}).get("party",[])
	var target := clampi(party_page+direction,0,maxi(0,ceili(party.size()/3.0)-1))
	if target == party_page: return
	party_page = target
	gear_hero = ""
	refresh()

func seat_tag(id: int, row: Dictionary) -> void:
	var x := 20.0+(id-1)*230.0
	var chosen := id == selected_seat
	var seat_y := (20 if chosen else 30) - (62 if not gear_hero.is_empty() else 0)
	var button := Native.button(stage,"panel_orange" if chosen else "panel_white",Rect2(x,seat_y,220,113),select_seat.bind(id))
	button.name = "VortexSeat%d" % id
	button.disabled = row.is_empty()
	if row.is_empty():
		button.add_theme_stylebox_override("disabled",Native.stylebox("flat_white",Color(0.93,0.96,0.96,0.86)))
		var waiting := "连接中…" if service.state == "connecting" else "等待加入"
		center(button,waiting,Rect2(6,32,208,45),22,P.INK)
		return
	button.tooltip_text = str(row.name)
	var ready := bool(row.ready)
	Native.patch(button,"flat_orange" if ready else "flat_gray",Rect2(6,6,208,32))
	center(button,"准备完毕" if ready else "准备中",Rect2(10,4,149,34),19,Color.WHITE if ready else P.INK)
	var tag := "召集者" if id == 1 else "%dP" % id
	if id == service.local_id(): tag += " · 我"
	P.label(button,tag,Rect2(12,40,146,24),15,P.MUTED)
	P.fit_name(P.label(button,str(row.name),Rect2(12,62,162,42),22,P.INK),19)
	var actor := AnimatedSprite2D.new()
	actor.sprite_frames = Art.frames(row.leader,"neutral")
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	actor.position = Vector2(180,62)
	actor.scale = Vector2.ONE*3.15
	actor.play("neutral")
	button.add_child(actor)

func build_party(row: Dictionary) -> void:
	var expanded := not gear_hero.is_empty()
	var height := 453 if expanded else 351
	cards = P.control(stage,Rect2(20,93 if expanded else 155,680,height))
	cards.name = "VortexPartyPanel"
	cards.gui_input.connect(party_input)
	Native.patch(cards,"flat_white",Rect2(0,0,680,height))
	var party: Array = row.get("party",[])
	var pages := ceili(party.size()/3.0)
	if not row.is_empty():
		P.fit_name(P.label(cards,str(row.name),Rect2(22,4,480,38),21,P.INK),19).name = "VortexSelectedName"
	if pages > 1:
		for signum in [-1,1]:
			var arrow := Menu.bare(cards,Rect2(501 if signum < 0 else 611,0,64,47),turn_page.bind(signum))
			arrow.name = "VortexPreviousParty" if signum < 0 else "VortexNextParty"
			var icon := P.picture(arrow,PARTY+"party_header_arrow.png",Rect2(4,1,45,45),false)
			icon.flip_h = signum < 0
			arrow.disabled = party_page == 0 if signum < 0 else party_page == pages-1
			if arrow.disabled: arrow.modulate.a = 0.25
		center(cards,"%d/%d" % [party_page+1,pages],Rect2(551,4,58,37),20,P.MUTED)
	for i in 3:
		var index := party_page*3+i
		var id: String = party[index] if index < party.size() else ""
		party_card(cards,id,row.get("leader",""),18+i*222)
		if id.is_empty(): continue
		var slots: Array = row.get("equipment",{}).get(id,[])
		var gear := Native.button(cards,"panel_teal" if gear_hero==id else "panel_light",Rect2(18+i*222,286,200,52),toggle_gear.bind(id))
		gear.name = "VortexEquipment_"+id
		P.picture(gear,"res://assets/common/items/sword.png",Rect2(10,10,31,31))
		center(gear,"装备  %d/%d" % [slots.size()-slots.count(""),Equipment.SLOT_COUNT],Rect2(43,2,112,48),20,P.INK)
		var arrow := Native.picture(gear,"return_arrow",Rect2(161,13,25,26),P.MUTED)
		arrow.pivot_offset = arrow.size*0.5
		arrow.rotation = PI/2 if gear_hero==id else -PI/2
	if expanded: build_equipment(row.get("equipment",{}).get(gear_hero,[]))

func toggle_gear(hero: String) -> void:
	gear_hero = "" if gear_hero==hero else hero
	refresh()

func build_equipment(slots: Array) -> void:
	var detail := P.control(cards,Rect2(10,344,660,99))
	detail.name = "VortexEquipmentList"
	for i in Equipment.SLOT_COUNT:
		var item_id: String = slots[i] if i < slots.size() else ""
		var slot := Native.patch(detail,"panel_light",Rect2(2+110*i,1,105,94))
		slot.name = "VortexEquipmentSlot%d" % (i+1)
		slot.set_meta("item_id",item_id)
		if item_id.is_empty():
			center(slot,"空",Rect2(0,2,105,89),19,P.MUTED)
			continue
		var item := Items.equipment_item(item_id)
		P.picture(slot,str(item.get("icon","")),Rect2(26,3,53,53))
		P.fit_name(center(slot,str(item.get("name",item_id)),Rect2(3,54,99,34),18,P.INK),14)

func can_edit_selected() -> bool:
	return on_edit.is_valid() and requested_ready==null and not loadout_pending and service.state=="lobby" and selected_seat==service.local_id() and not service.members.get(selected_seat,{}).get("ready",true)

func party_input(event: InputEvent) -> void:
	var pointer := -2
	if event is InputEventScreenTouch: pointer = event.index
	elif not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT): return
	if event.pressed and swipe_index == -1:
		swipe_index = pointer
		swipe_start = event.position
		cards.accept_event()
	elif not event.pressed and swipe_index == pointer:
		swipe_index = -1
		cards.accept_event()
		var offset: Vector2 = event.position-swipe_start
		if absf(offset.x)>45 and absf(offset.x)>absf(offset.y)*1.25:
			turn_page(-1 if offset.x > 0 else 1)
		elif offset.length()<16 and can_edit_selected():
			for card in cards.get_children():
				if card.has_meta("hero") and card.get_rect().has_point(swipe_start) and card.get_rect().has_point(event.position):
					edit_pressed.call_deferred(card.get_meta("hero"))
					break

func edit_pressed(hero: String) -> void:
	if is_inside_tree() and can_edit_selected():
		on_edit.call(hero)

func party_card(parent: Control, id: String, leader: String, x: int) -> void:
	var card := P.control(parent,Rect2(x,48,200,234))
	card.name = "VortexCard_"+id if not id.is_empty() else "VortexEmptyCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Native.patch(card,"panel_light",Rect2(0,0,200,234))
	var crop := P.control(card,Rect2(7,7,186,220))
	crop.clip_contents = true
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tile := P.picture(crop,PARTY+"party_thumbnail_tile_bg.png",Rect2(Vector2.ZERO,crop.size))
	tile.stretch_mode = TextureRect.STRETCH_SCALE
	if id.is_empty():
		tile.modulate = Color("b7c3c5")
		var silhouette := P.picture(crop,ROOT+"empty.png",Rect2(27,9,132,199))
		silhouette.modulate = Color(1,1,1,0.6)
		return
	card.set_meta("hero",id)
	if can_edit_selected():
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = "重新整备"
	if face_anchors.has(id) and ResourceLoader.exists(Data.hero_path(id,"portrait.png")):
		var image := P.picture(crop,Data.hero_path(id,"portrait.png"),Rect2(),false)
		var anchors: Array = face_anchors[id]
		var source := image.texture.get_size()
		image.size = source * (crop.size.y/(source.y*0.42))
		image.position = Vector2(crop.size.x*0.5,crop.size.y*0.34)-Vector2(anchors[0],anchors[1])*image.size
	else:
		var face := P.picture(crop,"res://assets/portrait/faces/%s.png" % id,Rect2(0,0,186,206),false)
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	P.picture(crop,PARTY+"party_thumbnail_bottom_tone.png",Rect2(0,156,186,64)).stretch_mode = TextureRect.STRETCH_SCALE
	P.fit_name(center(crop,Data.HEROES[id].name,Rect2(0,182,186,36),20,P.INK),17)
	P.element_badge(card,id,Rect2(158,4,36,36))
	if id == leader:
		P.picture(card,ROOT+"ribbon.png",Rect2(-3,16,83,27),false).stretch_mode = TextureRect.STRETCH_SCALE
		P.picture(card,PARTY+"character_face_ribbon_leader.png",Rect2(4,18,62,20),false)

func build_actions() -> void:
	var mine: Dictionary = service.members.get(service.local_id(),{})
	var ready := bool(mine.get("ready",false))
	var expanded := not gear_hero.is_empty()
	var check := Native.button(stage,"flat_white",Rect2(215,558 if expanded else 535,290,73),change_ready.bind(not ready))
	check.name = "VortexReady"
	check.disabled = mine.is_empty() or loadout_pending or requested_ready!=null
	P.picture(check,ROOT+("checked.png" if ready else "unchecked.png"),Rect2(23,14,45,45),false)
	center(check,"取消准备" if ready else "准备",Rect2(73,7,192,58),28,P.INK)
	if service.is_host():
		var start := Native.button(stage,"flat_orange",Rect2(197,645 if expanded else 630,326,92),service.start_run)
		start.name = "VortexHostStart"
		start.disabled = not service.can_start()
		if start.disabled:
			start.add_theme_stylebox_override("disabled",Native.stylebox("flat_gray"))
		center(start,"出发",Rect2(82,9,142,72),34,P.MUTED if start.disabled else Color.WHITE)
		Native.picture(start,"return_arrow",Rect2(238,31,32,29),P.MUTED if start.disabled else Color.WHITE).flip_h = true
	else:
		var y := 649 if expanded else 637
		Native.patch(stage,"flat_gray",Rect2(177,y,366,72))
		center(stage,"等待召集者出发",Rect2(180,y+1,360,68),26,P.MUTED)

func change_ready(value: bool) -> void:
	if loadout_pending or requested_ready!=null: return
	requested_ready = value
	service.set_ready(value)
	refresh()

func build_footer() -> void:
	Native.patch(footer,"flat_white",Rect2(20,0,680,135))
	P.picture(footer,RIFT,Rect2(31,7,123,119))
	P.label(footer,"混沌漩涡",Rect2(172,15,302,57),32,P.INK)
	P.label(footer,"冒险合约  %d" % int(service.contract.get("score",0)),Rect2(174,73,316,42),21,P.MUTED)
	Native.picture(footer,"party",Rect2(540,41,40,45),P.TEAL)
	center(footer,"%d / 3" % service.members.size(),Rect2(584,34,105,60),27,P.INK)
	if service.members.size()<service.MIN_PLAYERS:
		center(footer,"2 人起行",Rect2(534,88,150,31),18,P.MUTED)
	Native.patch(footer,"footer_bg",Rect2(119,151,609,136))
	var leave := Native.button(footer,"footer_bg",Rect2(-5,151,120,136),on_leave)
	leave.name = "VortexLeave"
	Native.picture(leave,"return_arrow",Rect2(38,39,45,39),P.INK)
	center(leave,"退出",Rect2(7,79,103,31),18,P.INK)
	if not service.room_id.is_empty():
		center(footer,"房间编号",Rect2(128,177,572,30),17,P.MUTED)
		center(footer,service.room_code,Rect2(128,206,572,46),31,P.INK)

func center(parent: Node, caption: String, rect: Rect2, font_size: int, tint: Color) -> Label:
	var label := P.label(parent,caption,rect,font_size,tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
