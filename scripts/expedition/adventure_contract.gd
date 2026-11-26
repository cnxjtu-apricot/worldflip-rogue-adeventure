extends RefCounted

const PATH := "res://data/adventure_contract.json"
const UNLOCK_AT := [0, 0, 5, 10, 15]
const IMMUNITY_GROUPS := ["pf-resist", "skill-resist", "direct-resist"]
const SHARE_VERSION := "WFC1"
const SHARE_MAX_LENGTH := 8192
const SHARE_CHECKSUM_LENGTH := 8
const SHARE_ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

static var _catalog: Dictionary = {}
static var _entries: Dictionary = {}

static func _load_catalog() -> void:
	if not _catalog.is_empty(): return
	_catalog = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	for group: Dictionary in _catalog.groups:
		for entry: Dictionary in group.options:
			var indexed := entry.duplicate(true)
			indexed.merge({"group_id":group.id, "group_name":group.name, "category_id":group.categoryId,
				"exclusive_group":group.exclusiveGroup, "note":group.get("note",""),
				"proposed":group.get("proposed",false), "plan_note":group.get("plan_note","")})
			_entries[entry.id] = indexed

static func groups() -> Array:
	_load_catalog()
	return _catalog.groups

static func categories() -> Array:
	_load_catalog()
	return _catalog.categories

static func option(id: String) -> Dictionary:
	_load_catalog()
	return _entries.get(id,{})

static func threshold(points: int) -> int:
	return UNLOCK_AT[clampi(points,1,4)]

static func reward_multiplier(score: int) -> float:
	return 1.0 + 0.1 * maxi(0,score)

static func allows_stars(stars: int, band: Variant) -> bool:
	return not band is Dictionary or stars >= int(band.get("min",1)) and stars <= int(band.get("max",5))

static func _full_immunity(entry: Dictionary) -> bool:
	var value: Variant = entry.get("value")
	return entry.get("group_id","") in IMMUNITY_GROUPS and value is String and value == "immune"

static func sanitize_ids(raw: Variant, best: int) -> Array:
	if not raw is Array: return []
	var ids: Array = []
	var used_groups: Dictionary = {}
	var immunities := 0
	for id in raw:
		if not id is String: continue
		var entry := option(id)
		if entry.is_empty() or entry.proposed or best < threshold(int(entry.score)): continue
		if used_groups.has(entry.exclusive_group): continue
		var immune := _full_immunity(entry)
		if immune and immunities >= 2: continue
		ids.append(id)
		used_groups[entry.exclusive_group] = true
		if immune: immunities += 1
	return ids

static func blocked_reason(ids: Array, id: String, best: int) -> String:
	var entry := option(id)
	if entry.is_empty(): return "合约不存在"
	if entry.proposed: return "待实装"
	var required := threshold(int(entry.score))
	if best < required: return "完成 %d 分挑战后解锁" % required
	if not ids.has(id) and _full_immunity(entry):
		var count := 0
		for previous in ids:
			var other := option(str(previous))
			if _full_immunity(other) and other.exclusive_group != entry.exclusive_group: count += 1
		if count >= 2: return "最多同时选择两种完全免疫"
	return ""

static func select(raw: Array, id: String, best: int) -> Array:
	var ids := sanitize_ids(raw,best)
	if ids.has(id):
		ids.erase(id)
		return ids
	if not blocked_reason(ids,id,best).is_empty(): return ids
	var exclusive: String = option(id).exclusive_group
	ids = ids.filter(func(previous): return option(str(previous)).exclusive_group != exclusive)
	ids.append(id)
	return ids

static func _share_payload(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").replace("=", "")

static func encode_selection(raw: Array, best: int) -> String:
	if sanitize_ids(raw, best) != raw: return ""
	var payload := _share_payload(JSON.stringify(raw).to_utf8_buffer())
	return "%s.%s.%s" % [SHARE_VERSION, payload, payload.sha256_text().left(SHARE_CHECKSUM_LENGTH)]

static func _share_error(message: String) -> Dictionary:
	return {"ok": false, "ids": [], "error": message}

static func decode_selection(code: String, best: int) -> Dictionary:
	code = code.strip_edges()
	if code.is_empty(): return _share_error("请先复制合约编码")
	if code.length() > SHARE_MAX_LENGTH: return _share_error("合约编码过长")
	var parts := code.split(".")
	if parts.size() != 3 or not parts[0].begins_with("WFC"):
		return _share_error("合约编码格式无效")
	if parts[0] != SHARE_VERSION: return _share_error("此版本无法读取该合约编码")
	var payload := parts[1]
	if payload.is_empty() or payload.length() % 4 == 1:
		return _share_error("合约编码格式无效")
	if parts[2] != payload.sha256_text().left(SHARE_CHECKSUM_LENGTH):
		return _share_error("合约编码校验失败，请重新复制")
	for character in payload:
		if not SHARE_ALPHABET.contains(character):
			return _share_error("合约编码格式无效")
	var padding := (4 - payload.length() % 4) % 4
	var bytes := Marshalls.base64_to_raw(payload.replace("-", "+").replace("_", "/") + "=".repeat(padding))
	if _share_payload(bytes) != payload: return _share_error("合约编码格式无效")
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK:
		return _share_error("合约编码格式无效")
	var ids: Variant = parser.data
	if not ids is Array or sanitize_ids(ids, UNLOCK_AT[-1]) != ids:
		return _share_error("编码包含未知或互斥的合约")
	var required := 0
	for id: String in ids:
		required = maxi(required, threshold(int(option(id).score)))
	if best < required:
		return _share_error("完成 %d 分挑战后可导入这组合约" % required)
	return {"ok": true, "ids": ids, "error": ""}

static func snapshot(raw: Variant, best: int) -> Dictionary:
	var ids := sanitize_ids(raw,best)
	var values: Dictionary = {}
	var score := 0
	for id: String in ids:
		var entry := option(id)
		values[entry.group_id] = entry.value
		score += int(entry.score)
	return {"ids":ids, "score":score, "values":values.duplicate(true)}

static func valid_snapshot(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	var ids: Variant = value.get("ids")
	var score: Variant = value.get("score")
	if not ids is Array or not (score is int or score is float): return false
	var canonical := snapshot(ids,15)
	return canonical.ids == ids and canonical.score == score and canonical.values == value.get("values")
