extends Node
## LAN-only discovery and host-authoritative Vortex room.
const Amount = preload("res://scripts/expedition/combat_amount.gd")
signal rooms_changed
signal lobby_changed
signal started(seed_value: int)
signal closed(reason: String)
signal enemy_health(floor_number: int, key: String, hp: float, maximum: float)
signal chain_changed(count: int, sender_id: int, hero: String, cast_sequence: int)
signal floor_released(floor_number: int)
signal boss_barrage(floor_number: int, volley: int, impact: bool)
signal summon_spawned(floor_number: int, key: String, enemy_id: String, owner_key: String, pos: Vector2)

const Discovery = preload("res://scripts/expedition/vortex_lan_discovery.gd")
const GuildName = preload("res://scripts/expedition/guild_name.gd")
const Contract = preload("res://scripts/expedition/adventure_contract.gd")
const Data = preload("res://scripts/expedition/game_data.gd")
const Equipment = preload("res://scripts/expedition/run_equipment.gd")
const RoomCode = preload("res://scripts/expedition/vortex_room_code.gd")
const CAPACITY := 3
const MIN_PLAYERS := 2
const CHAIN_MAX := 27
const CHAIN_MSEC := 3000
const TIMEOUT := 12000
const PROTOCOL := Discovery.PROTOCOL
const MAX_PACKET := 16384

var discovery := Discovery.new()
var rooms: Dictionary:
	get: return discovery.rooms
var members: Dictionary = {}
var room_id := ""
var room_code := ""
var state := "idle"
var contract: Dictionary = {}
var difficulty := 0
const Difficulty = preload("res://scripts/expedition/vortex_difficulty.gd")
var seed_value := 0
var chain := 0
var released_floor := 0
var channel: ENetConnection
var server: ENetPacketPeer
var peers: Dictionary = {}
var last_seen: Dictionary = {}
var my_id := 0
var local_member: Dictionary = {}
var joined_at := 0
var next_heartbeat := 0
var last_sequence: Dictionary = {}
var sequence := 0
var arrivals: Dictionary = {}
var enemies: Dictionary = {}
var delayed_hits: Dictionary = {}
var summons: Dictionary = {}
var chain_end := 0
# The run keeps a reference to its scoreboard through settlement or disconnection.
var damage_scores: Dictionary = {}
var draining: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func start_discovery() -> Error:
	return discovery.discover()

func lookup_room(raw: String) -> Error:
	if state!="idle": return ERR_ALREADY_IN_USE
	return discovery.request_code(raw)

func is_host() -> bool: return my_id == 1
func local_id() -> int: return my_id

func player_row(loadout: Dictionary) -> Dictionary:
	var party: Variant = loadout.get("party")
	if not party is Array or party.is_empty() or party.size()>9: return {}
	var checked: Array = []
	for hero in party:
		if not hero is String or not Data.HERO_ORDER.has(hero) or checked.has(hero): return {}
		checked.append(hero)
	var leader: Variant = loadout.get("leader")
	if not leader is String or not party.has(leader): return {}
	var label: Variant = loadout.get("name")
	if not GuildName.is_registered(label): return {}
	var equipment: Variant = loadout.get("equipment")
	if not loadout.has("equipment") or (equipment is Dictionary and equipment.is_empty()):
		equipment = Equipment.draft_for(checked,{})
	if not equipment is Dictionary or equipment.size()!=checked.size(): return {}
	var item_ids := []
	for hero in checked:
		var slots: Variant = equipment.get(hero)
		if not slots is Array or slots.size()!=Equipment.SLOT_COUNT: return {}
		item_ids.append_array(slots)
	if not Equipment.valid(equipment,checked,item_ids): return {}
	return {"name":label,"party":checked,"leader":leader,"equipment":equipment.duplicate(true),"ready":false}

func update_loadout(loadout: Dictionary) -> bool:
	if state!="lobby" or not members.has(my_id) or members[my_id].ready: return false
	var row := player_row(loadout)
	if row.is_empty() or row.name!=members[my_id].name: return false
	command({"op":"loadout","member":row})
	return true

func publish(loadout: Dictionary) -> Error:
	if state != "idle": return ERR_ALREADY_IN_USE
	var row := player_row(loadout)
	var plan: Variant = loadout.get("contract",{})
	var mode: Variant = loadout.get("difficulty",0)
	if row.is_empty() or not Contract.valid_snapshot(plan) or not Difficulty.valid_mode(mode): return ERR_INVALID_PARAMETER
	var link := ENetConnection.new()
	var error := link.create_host_bound("0.0.0.0",0,6,1)
	if error != OK: return error
	error = discovery.advertise()
	if error != OK:
		link.destroy()
		return error
	channel = link
	room_id = Crypto.new().generate_random_bytes(12).hex_encode()
	room_code = RoomCode.create(RoomCode.own_address(),discovery.advertiser.get_local_port()-Discovery.PORT,room_id.left(2).hex_to_int())
	contract = plan.duplicate(true)
	difficulty = int(mode)
	my_id = 1
	row.id = my_id
	members = {1:row}
	state = "lobby"
	lobby_changed.emit()
	return OK

func join_room(id: String, loadout: Dictionary) -> Error:
	if state != "idle": return ERR_ALREADY_IN_USE
	var listing: Dictionary = rooms.get(id,{})
	if listing.is_empty() and discovery.requested_listing.get("id")==id:
		listing = discovery.requested_listing
	if listing.is_empty(): return ERR_DOES_NOT_EXIST
	var row := player_row(loadout)
	var plan: Variant = loadout.get("contract",{})
	if row.is_empty() or not Contract.valid_snapshot(plan) or plan!=listing.contract: return ERR_INVALID_PARAMETER
	if loadout.get("difficulty",0)!=listing.get("difficulty",0): return ERR_INVALID_PARAMETER
	var link := ENetConnection.new()
	var error := link.create_host(1,1)
	if error != OK: return error
	var remote := link.connect_to_host(listing.host,listing.port,1)
	if remote == null:
		link.destroy()
		return ERR_CANT_CONNECT
	channel = link
	server = remote
	room_id = id
	room_code = listing.code
	contract = listing.contract.duplicate(true)
	difficulty = int(listing.get("difficulty",0))
	local_member = row
	joined_at = Time.get_ticks_msec()
	state = "connecting"
	discovery.query = ""
	discovery.requested_listing = {}
	discovery.rooms.erase(id)
	discovery.last_seen.erase(id)
	rooms_changed.emit()
	lobby_changed.emit()
	return OK

func set_ready(value: bool) -> void:
	if state=="lobby": command({"op":"ready","value":value})

func can_start() -> bool:
	if not is_host() or state!="lobby" or members.size()<MIN_PLAYERS: return false
	for row in members.values():
		if not row.ready: return false
	return true

func start_run() -> bool:
	if not can_start(): return false
	seed_value = int(randi() & 0x7fffffff)
	state = "battle"
	begin_scoring()
	broadcast({"op":"start","seed":seed_value})
	started.emit(seed_value)
	return true

func leave() -> void:
	if state=="idle": return
	if is_host(): broadcast({"op":"end","reason":"召集者已离开房间"})
	elif server!=null and state!="connecting": send(server,{"op":"leave"})
	reset_connection()

func begin_scoring() -> void:
	damage_scores = {}
	for id: int in members:
		var member: Dictionary = members[id]
		damage_scores[id] = {"slot":id,"name":member.name,"hero":member.leader,"damage":0.0,"self":id==my_id}

func request_settlement() -> void:
	if state!="battle": return
	if is_host(): finish("时空联结已结束")
	else: send(server,{"op":"settle"})

func score_totals() -> Array:
	var totals := []
	for row in damage_scores.values(): totals.append([row.slot,row.damage])
	return totals

func finish(reason: String) -> void:
	if state=="idle": return
	if is_host(): broadcast({"op":"end","reason":reason,"totals":score_totals()})
	reset_connection()
	closed.emit(reason)

func reset_connection() -> void:
	discovery.stop_advertising()
	if channel!=null:
		channel.flush()
		# Keep servicing reliable final results until peers acknowledge departure.
		for peer in channel.get_peers():
			if peer.is_active(): peer.peer_disconnect_later()
		draining.append({"link":channel,"until":Time.get_ticks_msec()+2400})
	channel = null
	server = null
	peers.clear()
	members.clear()
	last_seen.clear()
	last_sequence.clear()
	arrivals.clear()
	enemies.clear()
	delayed_hits.clear()
	summons.clear()
	local_member.clear()
	contract = {}
	difficulty = 0
	room_id = ""
	room_code = ""
	state = "idle"
	my_id = 0
	sequence = 0
	seed_value = 0
	released_floor = 0
	chain = 0
	chain_end = 0
	next_heartbeat = 0
	discovery.next_probe = 0
	discovery.query = ""
	discovery.requested_listing = {}
	lobby_changed.emit()

func _exit_tree() -> void:
	leave()
	for row in draining: row.link.destroy()
	draining.clear()
	discovery.stop()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for i in range(draining.size()-1,-1,-1):
		var retired: ENetConnection = draining[i].link
		for event_index in 64:
			var event := retired.service()
			if event[0]==ENetConnection.EVENT_NONE: break
		if retired.get_peers().is_empty() or now>=int(draining[i].until):
			retired.destroy()
			draining.remove_at(i)
	var offer := {}
	if is_host() and state in ["lobby","battle"]:
		offer = {"id":room_id,"code":room_code,"state":state,"name":members[1].name,"count":members.size(),"port":channel.get_local_port(),"ids":contract.get("ids",[]),"difficulty":difficulty}
	if discovery.poll(now,state=="idle",offer): rooms_changed.emit()
	if channel==null: return
	for i in 1024:
		var event := channel.service()
		match int(event[0]):
			ENetConnection.EVENT_NONE: break
			ENetConnection.EVENT_ERROR:
				finish("局域网连接已中断")
			ENetConnection.EVENT_CONNECT:
				if is_host(): last_seen[event[1]] = now
				else:
					last_seen[server] = now
					send(server,{"op":"join","version":PROTOCOL,"member":local_member,"ids":contract.get("ids",[]),"difficulty":difficulty})
			ENetConnection.EVENT_DISCONNECT:
				on_disconnect(event[1])
			ENetConnection.EVENT_RECEIVE:
				var peer: ENetPacketPeer = event[1]
				var data := peer.get_packet()
				if data.size()<=MAX_PACKET:
					var msg: Variant = JSON.parse_string(data.get_string_from_utf8())
					if msg is Dictionary and msg.get("room")==room_id and msg.get("op") is String:
						last_seen[peer] = now
						receive(peer,msg)
		if channel==null: return
	if state=="connecting" and now-joined_at>6500:
		finish("无法加入车队，请重新选择房间")
		return
	if now>=next_heartbeat and state!="connecting":
		next_heartbeat = now + 1000
		if is_host(): broadcast({"op":"ping"})
		else: send(server,{"op":"ping"})
	for peer in last_seen.keys():
		if now-int(last_seen[peer])>TIMEOUT:
			if peer.is_active(): peer.peer_disconnect_now()
			on_disconnect(peer)
			if channel==null: return
	if is_host() and chain>0 and now>=chain_end: set_chain(0)

func send(peer: ENetPacketPeer, message: Dictionary) -> void:
	if peer==null or not peer.is_active(): return
	message.room = room_id
	peer.send(0,JSON.stringify(message,"",false,true).to_utf8_buffer(),ENetPacketPeer.FLAG_RELIABLE)

func broadcast(message: Dictionary) -> void:
	for peer in peers: send(peer,message)

func emit_lobby() -> void:
	broadcast({"op":"roster","rows":members.values()})
	lobby_changed.emit()

func on_disconnect(peer: ENetPacketPeer) -> void:
	last_seen.erase(peer)
	if not is_host():
		finish("与召集者的连接已中断")
		return
	if not peers.has(peer): return
	var id: int = peers[peer]
	peers.erase(peer)
	members.erase(id)
	if state=="battle": finish("队员已离开，时空联结结束")
	else: emit_lobby()

func receive(peer: ENetPacketPeer, msg: Dictionary) -> void:
	if is_host():
		if msg.op=="join" and not peers.has(peer):
			var person := player_row(msg.member) if msg.get("member") is Dictionary else {}
			if state!="lobby" or members.size()>=CAPACITY or msg.get("version")!=PROTOCOL or person.is_empty() or msg.get("ids")!=contract.get("ids",[]) or msg.get("difficulty",0)!=difficulty:
				send(peer,{"op":"end","reason":"房间已满、已出发或条件已更新"})
				peer.peer_disconnect_later()
				return
			var slot := 2 if not members.has(2) else 3
			person.id = slot
			peers[peer] = slot
			members[slot] = person
			send(peer,{"op":"joined","id":slot})
			emit_lobby()
		elif peers.has(peer):
			if msg.op=="settle" and state=="battle":
				finish("队员已结束挑战")
			elif msg.op=="leave":
				peer.peer_disconnect_later()
				on_disconnect(peer)
			else: handle_command(peers[peer],msg)
		return
	if peer!=server: return
	match str(msg.op):
		"end":
			if state=="battle" and msg.get("totals") is Array:
				for row in msg.totals:
					if row is Array and row.size()==2 and valid_slot(row[0]) and damage_scores.has(int(row[0])) and numeric(row[1]) and row[1]>=0:
						damage_scores[int(row[0])].damage=float(row[1])
			finish(str(msg.get("reason","车队已解散")).left(96))
		"joined":
			if state=="connecting" and valid_slot(msg.get("id")) and int(msg.id)>=2:
				my_id = int(msg.id)
		"roster":
			if not (state in ["connecting","lobby"]) or my_id<2 or not msg.get("rows") is Array: return
			var updated := {}
			for raw in msg.rows:
				if not raw is Dictionary or not valid_slot(raw.get("id")) or not raw.get("ready") is bool: return
				var row := player_row(raw)
				var id := int(raw.id)
				if row.is_empty() or updated.has(id): return
				row.id = id
				row.ready = raw.ready
				updated[id] = row
			if not updated.has(1) or not updated.has(my_id): return
			members = updated
			state = "lobby"
			lobby_changed.emit()
		"start":
			if state=="lobby" and members.size()>=MIN_PLAYERS and msg.get("seed") is float:
				state = "battle"
				seed_value = int(msg.seed)
				begin_scoring()
				started.emit(seed_value)
		_:
			if state=="battle": receive_battle(msg)

func command(msg: Dictionary) -> void:
	if is_host(): handle_command(my_id,msg)
	else: send(server,msg)

func handle_command(sender_id: int, msg: Dictionary) -> void:
	if not members.has(sender_id): return
	if msg.op=="loadout":
		if state!="lobby" or members[sender_id].ready or not msg.get("member") is Dictionary: return
		var row := player_row(msg.member)
		if row.is_empty() or row.name!=members[sender_id].name: return
		row.id = sender_id
		members[sender_id] = row
		emit_lobby()
		return
	if msg.op=="ready":
		if state=="lobby" and msg.get("value") is bool and members[sender_id].ready!=msg.value:
			members[sender_id].ready = msg.value
			emit_lobby()
		return
	if state!="battle" or not numeric(msg.get("floor")): return
	var floor_number := int(msg.floor)
	if msg.op=="arrive":
		if floor_number!=released_floor+1: return
		arrivals[sender_id] = true
		if arrivals.size()==members.size():
			broadcast({"op":"floor","floor":floor_number})
			open_floor(floor_number)
		return
	if floor_number!=released_floor or floor_number<1 or not numeric(msg.get("seq")): return
	var seq := int(msg.seq)
	if seq<=int(last_sequence.get(sender_id,0)): return
	last_sequence[sender_id] = seq
	match str(msg.op):
		"hit":
			if not valid_key(msg.get("key")) or not positive(msg.get("amount")): return
			var id: String = msg.key
			var credited: bool = msg.get("credited",true)==true
			if not enemies.has([floor_number,id]):
				# Another screen can finish spawning a wave a few frames earlier.
				if delayed_hits.size()>=256 and not delayed_hits.has(id): return
				if not delayed_hits.has(id): delayed_hits[id] = []
				if delayed_hits[id].size()<128: delayed_hits[id].append([sender_id,seq,msg.amount,credited])
			else: apply_hit(id,msg.amount,sender_id,seq,credited)
		"cast":
			if not members[sender_id].party.has(msg.get("hero")): return
			var now := Time.get_ticks_msec()
			if chain>0 and now>=chain_end: set_chain(0)
			var length := mini(CHAIN_MAX,chain+1)
			chain_end = now + CHAIN_MSEC
			set_chain(length,sender_id,msg.hero,seq)

func arrive_floor(floor_number: int) -> void:
	if state=="battle": command({"op":"arrive","floor":floor_number})

func announce_boss_barrage(floor_number: int, volley: int, impact: bool) -> void:
	if not is_host() or state!="battle" or floor_number!=released_floor: return
	broadcast({"op":"boss_barrage","floor":floor_number,"volley":volley,"impact":impact})
	boss_barrage.emit(floor_number,volley,impact)

func open_floor(floor_number: int) -> void:
	if floor_number!=released_floor+1: return
	released_floor = floor_number
	arrivals.clear()
	delayed_hits.clear()
	# A local battle may have prepared the next floor before its peers leave loot.
	for key in enemies.keys():
		if enemies[key].floor!=floor_number: enemies.erase(key)
	for key in summons.keys():
		if summons[key].floor!=floor_number: summons.erase(key)
	if chain!=0:
		chain = 0
		chain_end = 0
		chain_changed.emit(0,0,"",0)
	floor_released.emit(floor_number)

static func numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func valid_slot(value: Variant) -> bool:
	return numeric(value) and value==floorf(value) and value>=1 and value<=CAPACITY

static func positive(value: Variant) -> bool:
	return numeric(value) and value>0 and value<=1.0e300

static func valid_key(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length()<=128

func submit_damage(floor_number: int, key: String, amount: float, credited := true) -> int:
	if state!="battle" or released_floor!=floor_number or floor_number<1 or not valid_key(key) or not positive(amount): return 0
	sequence += 1
	var hit_sequence := sequence
	command({"op":"hit","floor":floor_number,"key":key,"amount":amount,"credited":credited,"seq":hit_sequence})
	return hit_sequence

func submit_cast(floor_number: int, hero: String) -> void:
	if state!="battle" or released_floor!=floor_number or floor_number<1: return
	sequence += 1
	command({"op":"cast","floor":floor_number,"hero":hero,"seq":sequence})

func set_chain(count: int, sender_id: int = 0, hero: String = "", cast_sequence: int = 0) -> void:
	chain = count
	broadcast({"op":"chain","floor":released_floor,"value":count,"sender":sender_id,"hero":hero,"seq":cast_sequence})
	chain_changed.emit(count,sender_id,hero,cast_sequence)

func valid_stage(floor_number: int) -> bool:
	return state=="battle" and floor_number>0 and (floor_number==released_floor or floor_number==released_floor+1)

func health_for(floor_number: int, key: String) -> Dictionary:
	var row: Dictionary = enemies.get([floor_number,key],{})
	return row.duplicate()

func register_enemy(floor_number: int, key: String, hp: float) -> void:
	if not is_host() or not valid_stage(floor_number) or not valid_key(key) or not positive(hp) or enemies.has([floor_number,key]): return
	write_hp(floor_number,key,hp,hp,0,0)
	if floor_number==released_floor:
		var hits: Array = delayed_hits.get(key,[])
		delayed_hits.erase(key)
		for hit in hits: apply_hit(key,hit[2],hit[0],hit[1],hit[3])

func apply_hit(key: String, amount: float, sender_id: int, seq: int, credited := true) -> void:
	var enemy: Dictionary = enemies.get([released_floor,key],{})
	if enemy.is_empty() or enemy.hp<=0: return
	amount = Amount.hit(amount)
	var remaining := maxf(0.0,enemy.hp-amount)
	if credited and damage_scores.has(sender_id):
		damage_scores[sender_id].damage = Amount.add(damage_scores[sender_id].damage,enemy.hp-remaining)
	write_hp(released_floor,key,remaining,enemy.maximum,sender_id,seq)

func heal_enemy(floor_number: int, key: String, amount: float) -> void:
	if not is_host() or not valid_stage(floor_number) or not positive(amount): return
	var row := health_for(floor_number,key)
	if not row.is_empty() and row.hp>0 and row.hp<row.maximum:
		write_hp(floor_number,key,minf(row.maximum,row.hp+amount),row.maximum,0,0)

func grow_enemy(floor_number: int, key: String, new_max: float) -> void:
	if not is_host() or not valid_stage(floor_number) or not positive(new_max): return
	var row := health_for(floor_number,key)
	if not row.is_empty() and new_max>row.maximum:
		write_hp(floor_number,key,new_max*(row.hp/row.maximum),new_max,0,0)

func write_hp(floor_number: int, key: String, hp: float, maximum: float, sender_id: int, seq: int) -> void:
	if is_host(): broadcast({"op":"hp","floor":floor_number,"key":key,"hp":hp,"maximum":maximum,"sender":sender_id,"seq":seq,"total":damage_scores.get(sender_id,{}).get("damage",0.0)})
	enemies[[floor_number,key]] = {"floor":floor_number,"hp":hp,"maximum":maximum,"sender":sender_id,"sequence":seq}
	enemy_health.emit(floor_number,key,hp,maximum)

func register_summon(floor_number: int, key: String, enemy_id: String, owner_key: String, pos: Vector2) -> void:
	if not is_host() or not valid_stage(floor_number) or not valid_key(key) or not valid_key(enemy_id) or not valid_key(owner_key) or not pos.is_finite(): return
	if summons.has([floor_number,key]): return
	broadcast({"op":"summon","floor":floor_number,"key":key,"enemy":enemy_id,"owner":owner_key,"x":pos.x,"y":pos.y})
	store_summon(floor_number,key,enemy_id,owner_key,pos)

func store_summon(floor_number: int, key: String, enemy_id: String, owner_key: String, pos: Vector2) -> void:
	summons[[floor_number,key]] = {"floor":floor_number,"key":key,"enemy_id":enemy_id,"owner_key":owner_key,"pos":pos}
	summon_spawned.emit(floor_number,key,enemy_id,owner_key,pos)

func summons_for(floor_number: int) -> Array:
	return summons.values().filter(func(row): return row.floor==floor_number).duplicate(true)

func receive_battle(msg: Dictionary) -> void:
	if not numeric(msg.get("floor")) or not valid_stage(int(msg.floor)): return
	var stage := int(msg.floor)
	match str(msg.op):
		"floor": open_floor(stage)
		"boss_barrage":
			if stage==released_floor and numeric(msg.get("volley")) and msg.volley>=1 and msg.volley==floorf(msg.volley) and msg.get("impact") is bool:
				boss_barrage.emit(stage,int(msg.volley),msg.impact)
		"chain":
			if stage!=released_floor or not numeric(msg.get("value")) or msg.value!=floorf(msg.value) or msg.value<0 or msg.value>CHAIN_MAX: return
			if not numeric(msg.get("sender")) or not numeric(msg.get("seq")) or not msg.get("hero") is String: return
			var sender := int(msg.sender)
			if msg.value>0 and (not members.has(sender) or not members[sender].party.has(msg.hero) or msg.seq<1): return
			chain = int(msg.value)
			chain_changed.emit(chain,sender,msg.hero,int(msg.seq))
		"hp":
			if valid_key(msg.get("key")) and positive(msg.get("maximum")) and numeric(msg.get("hp")) and msg.hp>=0 and msg.hp<=msg.maximum and numeric(msg.get("sender")) and numeric(msg.get("seq")):
				if damage_scores.has(int(msg.sender)) and Amount.valid(msg.get("total")):
					damage_scores[int(msg.sender)].damage=float(msg.total)
				write_hp(stage,msg.key,msg.hp,msg.maximum,int(msg.sender),int(msg.seq))
		"summon":
			if valid_key(msg.get("key")) and valid_key(msg.get("enemy")) and valid_key(msg.get("owner")) and numeric(msg.get("x")) and numeric(msg.get("y")):
				store_summon(stage,msg.key,msg.enemy,msg.owner,Vector2(msg.x,msg.y))
