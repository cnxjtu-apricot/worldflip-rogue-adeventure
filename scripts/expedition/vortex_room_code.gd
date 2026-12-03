extends RefCounted
## Eight shareable characters encode a LAN IPv4 address, discovery socket and session suffix.
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

static func normalize(raw: String) -> String:
	var code := raw.strip_edges().to_upper().replace("-","").replace(" ","").replace("O","0").replace("I","1").replace("L","1")
	if code.length() != 8: return ""
	for c in code:
		if not ALPHABET.contains(c): return ""
	return code

static func lan_address(address: String) -> bool:
	if not address.is_valid_ip_address() or address.contains(":"): return false
	var parts := address.split(".")
	var a := int(parts[0])
	var b := int(parts[1])
	return a in [10,127] or (a==172 and b in range(16,32)) or (a==192 and b==168) or (a==169 and b==254) or (a==100 and b in range(64,128))

static func own_address() -> String:
	var best := "127.0.0.1"
	var score := -1
	for adapter in IP.get_local_interfaces():
		var title := (str(adapter.get("name","")) + " " + str(adapter.get("friendly",""))).to_lower()
		var priority := 2
		for virtual in ["virtual","vpn","veth","docker","tailscale","zerotier","hyper-v","tun","wsl","vmware"]:
			if title.contains(virtual):
				priority = 0
				break
		if priority>0 and (title.contains("wi-fi") or title.contains("wlan") or title.contains("无线")): priority = 3
		for address: String in adapter.addresses:
			if not lan_address(address) or address.begins_with("127."): continue
			var rank := priority if not address.begins_with("169.254.") else -1
			if rank>score or best=="127.0.0.1":
				best = address
				score = rank
	return best

static func create(address: String, port_offset: int, suffix: int) -> String:
	var bits := 0
	for octet in address.split("."): bits = (bits << 8) | int(octet)
	bits = (bits << 8) | ((port_offset & 3) << 6) | (suffix & 63)
	var code := ""
	for i in 8:
		code = ALPHABET[bits & 31] + code
		bits >>= 5
	return code

static func endpoint(code: String) -> Dictionary:
	var bits := 0
	for c in code: bits = (bits << 5) | ALPHABET.find(c)
	var address := "%d.%d.%d.%d" % [(bits>>32)&255,(bits>>24)&255,(bits>>16)&255,(bits>>8)&255]
	return {"host":address,"offset":(bits>>6)&3}
