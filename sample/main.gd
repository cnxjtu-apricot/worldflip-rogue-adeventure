extends Control

const Transport = preload("res://scripts/expedition/vortex_lan.gd")
const Lobby = preload("res://scripts/portrait/vortex_lobby_page.gd")
const Register = preload("res://scripts/portrait/guild_registration.gd")
const Profile = preload("res://sample/profile.gd")
const Field = preload("res://sample/field.gd")
const Data = preload("res://scripts/expedition/game_data.gd")
const Equipment = preload("res://scripts/expedition/run_equipment.gd")
const Items = preload("res://scripts/expedition/collectible_buff_data.gd")
const P = preload("res://scripts/portrait/portrait_ui.gd")
const Native = preload("res://scripts/portrait/native_menu_art.gd")
const Art = preload("res://art/provider.gd")

var lan := Transport.new()
var account := Profile.new()
var page: Control
var room: Control
var status: Label
var invitations: VBoxContainer
var field: Node2D
var score: Label
var gear := Equipment.draft_for(Data.HERO_ORDER,{})
var pending_gear := {}
var training := false

func _ready() -> void:
	var pointer_art := Art.resolve("animations","pointer_tap") as SpriteFrames
	if pointer_art != null:
		var pointer := preload("res://scripts/portrait/pointer_feedback.gd").new()
		pointer.frames = pointer_art
		pointer.ring_quarter = Art.resolve("textures", "feedback/tap_ring_quarter") as Texture2D
		add_child(pointer)
	add_child(lan)
	lan.lobby_changed.connect(_room_changed)
	lan.rooms_changed.connect(_list_rooms)
	lan.discovery.lookup_finished.connect(_found)
	lan.closed.connect(func(reason: String): home(reason))
	lan.started.connect(func(_seed: int): _play(false))
	lan.floor_released.connect(func(number: int): lan.register_enemy(number,"target",100.0))
	lan.enemy_health.connect(func(_n: int,_id: String,hp: float,_max: float):
		if is_instance_valid(field): field.hp = hp; _score())
	lan.chain_changed.connect(func(_n: int,_s: int,_h: String,_seq: int): _score())
	gear["ember"][0] = "band"
	if account.guild_name.is_empty():
		_reset()
		var form := Register.new()
		page.add_child(form)
		form.setup(account,home)
	else: home()

func _reset() -> void:
	room = null
	field = null
	status = null
	score = null
	invitations = null
	if is_instance_valid(page):
		remove_child(page)
		page.queue_free()
	page = Control.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color("e0ebee")
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(title: String, rect: Rect2, action: Callable) -> Button:
	var button := Native.button(page,"panel_white",rect,action,title)
	button.add_theme_font_size_override("font_size",24)
	return button

func home(message: String = "") -> void:
	_reset()
	pending_gear.clear()
	training = false
	P.label(page,"联机弹射练习",Rect2(50,80,620,75),42)
	P.label(page,account.guild_name,Rect2(50,165,620,55),26)
	_button("单人练习",Rect2(50,255,300,84),_play.bind(true))
	_button("创建房间",Rect2(370,255,300,84),_publish)
	var input := LineEdit.new()
	input.placeholder_text = "房间编号"
	P.place(page,input,Rect2(50,395,350,76))
	_button("按编号加入",Rect2(420,395,250,76),func():
		var error := lan.lookup_room(input.text)
		status.text = "正在查找…" if error == OK else "请检查房间编号")
	status = P.label(page,message,Rect2(50,492,620,66),23)
	invitations = VBoxContainer.new()
	P.place(page,invitations,Rect2(50,610,620,400))
	lan.start_discovery()
	_list_rooms()

func _loadout(plan: Dictionary = {}) -> Dictionary:
	return {"name":account.guild_name,"party":Data.HERO_ORDER.duplicate(),"leader":Data.HERO_ORDER[0],"equipment":gear.duplicate(true),"contract":plan}

func _publish() -> void:
	var error := lan.publish(_loadout())
	if error != OK and is_instance_valid(status): status.text = error_string(error)

func _list_rooms() -> void:
	if not is_instance_valid(invitations): return
	for child in invitations.get_children():
		invitations.remove_child(child)
		child.queue_free()
	for id: String in lan.rooms:
		var row: Dictionary = lan.rooms[id]
		var button := Button.new()
		button.text = "%s   %d/3" % [row.name,row.count]
		button.custom_minimum_size.y = 70
		button.pressed.connect(_join.bind(id,row.contract))
		invitations.add_child(button)

func _found(id: String, reason: String) -> void:
	if not is_instance_valid(status): return
	if id.is_empty(): status.text = reason; return
	_join(id, lan.discovery.requested_listing.get("contract",{}))

func _join(id: String, plan: Dictionary) -> void:
	var error := lan.join_room(id,_loadout(plan))
	if error != OK and is_instance_valid(status): status.text = error_string(error)

func _room_changed() -> void:
	if lan.state not in ["lobby","connecting"] or page.name == "Editing": return
	var mine: Dictionary = lan.members.get(lan.my_id, {})
	if mine.has("equipment"):
		gear = mine.equipment.duplicate(true)
		if gear == pending_gear:
			pending_gear.clear()
	if is_instance_valid(room):
		room.loadout_pending = not pending_gear.is_empty()
		room.refresh()
		return
	_reset()
	room = Lobby.new()
	page.add_child(room)
	room.loadout_pending = not pending_gear.is_empty()
	room.setup(lan,_leave,_edit)

func _leave() -> void:
	lan.leave()
	home()

func _edit(id: String) -> void:
	if not pending_gear.is_empty() or lan.members.get(lan.my_id,{}).get("ready",true): return
	_reset()
	page.name = "Editing"
	P.label(page,Data.HEROES[id].name,Rect2(50,100,620,84),36)
	var draft := gear.duplicate(true)
	var slots: Array[OptionButton] = []
	for index in Equipment.SLOT_COUNT:
		var y := 208.0 + index * 94
		P.label(page,"装备 %d" % (index + 1),Rect2(50,y,145,72),25)
		var options := OptionButton.new()
		options.name = "GearSlot%d" % (index + 1)
		P.place(page,options,Rect2(205,y,465,72))
		options.add_item("空位")
		options.set_item_metadata(0,"")
		for item_id: String in Items.ITEMS:
			if not Equipment.fits(item_id,id): continue
			options.add_item(Items.ITEMS[item_id].name)
			options.set_item_metadata(options.item_count-1,item_id)
			if draft[id][index] == item_id:
				options.select(options.item_count-1)
		slots.append(options)
		options.item_selected.connect(_select_equipment.bind(options,index,id,draft,slots))
	status = P.label(page,"",Rect2(50,782,620,58),22)
	_button("保存并返回",Rect2(50,858,620,82),func():
		var loadout := _loadout(lan.contract)
		loadout.equipment = draft
		pending_gear = draft.duplicate(true)
		if not lan.update_loadout(loadout):
			pending_gear.clear()
			status.text = "装备未能同步，请重试。"
			return
		page.name = "Returning"
		_room_changed()).name = "SaveEquipment"
	_button("取消",Rect2(50,960,620,70),func(): page.name = "Returning"; _room_changed()).name = "CancelEquipment"

func _select_equipment(choice: int, menu: OptionButton, slot: int, hero: String, draft: Dictionary, slots: Array[OptionButton]) -> void:
	var item_id: String = menu.get_item_metadata(choice)
	if not item_id.is_empty():
		var owner: String = Equipment.owners(draft).get(item_id, "")
		if not owner.is_empty():
			var previous: int = draft[owner].find(item_id)
			draft[owner][previous] = ""
			if owner == hero and previous != slot:
				slots[previous].select(0)
	draft[hero][slot] = item_id

func _play(solo: bool) -> void:
	_reset()
	training = solo
	field = Field.new()
	page.add_child(field)
	field.position = Vector2(-25,135)
	field.scale = Vector2(1.4,1.4)
	score = P.label(page,"",Rect2(48,65,624,72),30)
	field.hit.connect(func():
		if training: field.hp = maxf(0,field.hp-10.0); _score()
		else: lan.submit_damage(1,"target",10.0))
	for side in 2:
		var button := _button("左板" if side == 0 else "右板",Rect2(54+320*side,935,290,85),Callable())
		button.button_down.connect(func(): field.trigger[side] = true)
		button.button_up.connect(func(): field.trigger[side] = false)
	_button("施放技能",Rect2(54,1050,290,75),func():
		if training: field.hp = maxf(0,field.hp-15.0); _score()
		else: lan.submit_cast(1,Data.HERO_ORDER[0]); lan.submit_damage(1,"target",15.0))
	_button("离开",Rect2(374,1050,290,75),_leave)
	_score()
	if not solo: lan.arrive_floor(1)

func _score() -> void:
	if is_instance_valid(score) and is_instance_valid(field):
		score.text = "目标  %d / 100      连锁  %d" % [int(field.hp),lan.chain]
