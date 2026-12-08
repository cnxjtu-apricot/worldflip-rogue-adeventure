extends SceneTree
## Three actual ENet endpoints. Guests start with no discovered invitations.
const Lan = preload("res://scripts/expedition/vortex_lan.gd")
const Equipment = preload("res://scripts/expedition/run_equipment.gd")
const Page = preload("res://scripts/portrait/vortex_lobby_page.gd")
const SampleField = preload("res://sample/field.gd")
const Data = preload("res://scripts/expedition/game_data.gd")
var peers: Array[Node] = []

func _initialize() -> void: run.call_deferred()

func wait_for(test: Callable) -> bool:
	var until := Time.get_ticks_msec() + 8000
	while not test.call() and Time.get_ticks_msec() < until: await process_frame
	return test.call()

func stop_test(message: String = "") -> void:
	for p in peers: p.leave()
	if not message.is_empty(): push_error(message)
	else: print("Public source: three ready, shared damage and registered casts passed")
	quit(0 if message.is_empty() else 1)

func loadout(id: int, difficulty: int = 0) -> Dictionary:
	var party: Array = Data.HERO_ORDER.duplicate()
	var gear := Equipment.draft_for(party,{})
	gear["ember"][0] = "band"
	return {"name":"Player %d" % id,"party":party,"leader":"ember","contract":{},"equipment":gear,"difficulty":difficulty}

func run() -> void:
	for i in 3:
		var peer := Lan.new()
		root.add_child(peer)
		peers.append(peer)
	var host := peers[0]
	if host.publish(loadout(1,3)) != OK: stop_test("Could not bind host"); return
	for i in range(1,3):
		var client := peers[i]
		if not client.rooms.is_empty(): stop_test("Fixture already has invitations"); return
		if client.lookup_room(host.room_code) != OK: stop_test("Room code lookup failed"); return
		if not await wait_for(func(): return client.discovery.requested_listing.get("id") == host.room_id):
			stop_test("No response to room code"); return
		if client.discovery.requested_listing.get("difficulty") != 3: stop_test("Lookup omitted the host difficulty"); return
		if client.join_room(host.room_id,loadout(i+1)) != ERR_INVALID_PARAMETER: stop_test("Join allowed a mismatched difficulty"); return
		if client.join_room(host.room_id,loadout(i+1,3)) != OK: stop_test("Join rejected"); return
		if not await wait_for(func(): return client.state == "lobby"): stop_test("Membership timed out"); return
		if client.difficulty != 3: stop_test("Joined guest lost the room difficulty"); return
	var view := Page.new()
	root.add_child(view)
	view.setup(host,func(): pass,func(_hero): pass)
	view.toggle_gear("ember")
	if view.find_child("VortexEquipmentList",true,false) == null: stop_test("No equipment drawer"); return
	var update := loadout(2)
	update.equipment["ember"][0] = "coil"
	if not peers[1].update_loadout(update): stop_test("Edit rejected"); return
	if not await wait_for(func(): return host.members.get(2,{}).get("equipment",{}).get("ember",[]) == update.equipment.ember):
		stop_test("Host did not receive equipment"); return
	for peer in peers: peer.set_ready(true)
	if not await wait_for(host.can_start): stop_test("Readiness timed out"); return
	if not host.start_run(): stop_test("Host could not launch"); return
	if not await wait_for(func(): return peers.all(func(peer): return peer.state == "battle")):
		stop_test("Start was not shared"); return
	for peer in peers: peer.arrive_floor(1)
	if not await wait_for(func(): return peers.all(func(peer): return peer.released_floor == 1)):
		stop_test("Floor barrier failed"); return
	host.register_enemy(1,"target",100.0)
	peers[1].submit_damage(1,"target",13.0)
	peers[2].submit_cast(1,"reed")
	if not await wait_for(func(): return peers.all(func(peer): return peer.health_for(1,"target").get("hp")==87 and peer.chain==1)):
		stop_test("Damage or cast was not shared"); return
	var field := SampleField.new()
	root.add_child(field)
	await physics_frame
	await physics_frame
	if field.board.sprites.size() != 2 or field.ball == field.START: stop_test("Training flippers or ball did not initialize"); return
	for peer in peers: peer.leave()
	if not exercise_gear_editor(): stop_test("Six-slot editor did not preserve or save the assignment"); return
	stop_test()

func exercise_gear_editor() -> bool:
	var app := preload("res://sample/main.gd").new()
	app.account.guild_name = "Editor"
	root.add_child(app)
	app._publish()
	if app.lan.state != "lobby": return false
	for should_save: bool in [false, true]:
		app._edit("ember")
		var first := app.page.find_child("GearSlot1",true,false) as OptionButton
		var sixth := app.page.find_child("GearSlot6",true,false) as OptionButton
		if first == null or sixth == null: return false
		for index in sixth.item_count:
			if sixth.get_item_metadata(index) == "band":
				sixth.select(index)
				sixth.item_selected.emit(index)
				break
		if first.get_selected_metadata() != "" or sixth.get_selected_metadata() != "band": return false
		var button := app.page.find_child("SaveEquipment" if should_save else "CancelEquipment",true,false) as Button
		button.pressed.emit()
		var saved: Array = app.lan.members[1].equipment.ember
		if saved.find("band") != (5 if should_save else 0) or saved.count("band") != 1: return false
	app._leave()
	app.queue_free()
	return true
