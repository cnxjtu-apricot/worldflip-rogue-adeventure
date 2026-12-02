extends RefCounted

const Contract = preload("res://scripts/expedition/adventure_contract.gd")
const GuildName = preload("res://scripts/expedition/guild_name.gd")
const PROTOCOL := 2
const PORT := 42870
const PORT_COUNT := 4
const PROBE := "WorldFlip/Vortex/%d?" % PROTOCOL
const OFFER := "WorldFlip/Vortex/%d!" % PROTOCOL
const INTERVAL := 1100
const EXPIRES := 4200
var rooms: Dictionary = {}
var last_seen: Dictionary = {}
var seeker: PacketPeerUDP
var advertiser: PacketPeerUDP
var next_probe := 0

func discover() -> Error:
	if seeker != null: return OK
	var udp := PacketPeerUDP.new()
	var error := udp.bind(0,"0.0.0.0")
	if error != OK: return error
	udp.set_broadcast_enabled(true)
	seeker = udp
	return OK

func advertise() -> Error:
	stop_advertising()
	for offset in PORT_COUNT:
		var udp := PacketPeerUDP.new()
		if udp.bind(PORT + offset,"0.0.0.0") == OK:
			advertiser = udp
			return OK
	return ERR_CANT_CREATE

func stop_advertising() -> void:
	if advertiser != null: advertiser.close()
	advertiser = null

func stop() -> void:
	stop_advertising()
	if seeker != null: seeker.close()
	seeker = null

static func contract_from(ids: Variant) -> Variant:
	if not ids is Array or ids.size() > 128: return null
	for id in ids:
		if not id is String or id.length()>96: return null
	if ids.is_empty(): return {}
	var plan := Contract.snapshot(ids,15)
	return plan if plan.ids == ids else null

func poll(now: int, seek: bool, offer: Dictionary) -> bool:
	var changed := false
	if seeker != null and seek and now >= next_probe:
		next_probe = now + INTERVAL
		for address in ["255.255.255.255","127.0.0.1"]:
			for offset in PORT_COUNT:
				if seeker.set_dest_address(address,PORT + offset) == OK:
					seeker.put_packet(PROBE.to_ascii_buffer())
	if advertiser != null and not offer.is_empty():
		for n in mini(32,advertiser.get_available_packet_count()):
			if advertiser.get_packet().get_string_from_ascii() != PROBE: continue
			var source := advertiser.get_packet_ip()
			var port := advertiser.get_packet_port()
			if advertiser.set_dest_address(source,port) == OK:
				advertiser.put_packet((OFFER + JSON.stringify(offer)).to_utf8_buffer())
	if seeker != null:
		for n in mini(64,seeker.get_available_packet_count()):
			var packet := seeker.get_packet()
			if not seek or packet.size()>8192: continue
			var message := packet.get_string_from_utf8()
			if not message.begins_with(OFFER): continue
			var item: Variant = JSON.parse_string(message.substr(OFFER.length()))
			if not item is Dictionary or not item.get("id") is String or not item.get("name") is String: continue
			if not GuildName.is_registered(item.name): continue
			var id: String = item.id
			if id.length()!=24 or not id.is_valid_hex_number(false) or not item.get("port") is float or not item.get("count") is float: continue
			if item.port<1 or item.port>65535 or item.count<1 or item.count>3: continue
			if int(item.count) == 3:
				changed = rooms.erase(id) or changed
				last_seen.erase(id)
				continue
			var address := seeker.get_packet_ip()
			# On a shared machine both loopback and the real adapter may answer.
			if rooms.has(id) and address.begins_with("127."): address = rooms[id].host
			var plan: Variant = contract_from(item.get("ids"))
			if plan == null: continue
			var row := {"id":id,"name":item.name,"host":address,"port":int(item.port),"count":int(item.count),"contract":plan}
			if not rooms.has(id) and rooms.size()>=64: continue
			if rooms.get(id) != row:
				rooms[id] = row
				changed = true
			last_seen[id] = now
	for id in last_seen.keys():
		if now - int(last_seen[id]) > EXPIRES:
			last_seen.erase(id)
			changed = rooms.erase(id) or changed
	return changed
