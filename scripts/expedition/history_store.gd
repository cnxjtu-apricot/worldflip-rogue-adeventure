extends RefCounted
## Completed details are immutable and separate from the frequently saved wallet.
const LIMIT = 100

static func directory(profile_path: String) -> String:
	return profile_path + ".history"

static func filename(profile_path: String, run_id: String) -> String:
	return directory(profile_path).path_join(run_id.sha256_text()+".json")

static func imported_filename(profile_path: String, run_id: String, digest: String) -> String:
	return directory(profile_path).path_join(run_id.sha256_text()+"."+digest+".json")

static func write(profile_path: String, receipt: Dictionary) -> String:
	var path = filename(profile_path,str(receipt.run_id))
	var error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory(profile_path)))
	if error != OK: return "无法创建战报目录：%s" % error
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null: return "无法写入战报：%s" % FileAccess.get_open_error()
	file.store_string(JSON.stringify(receipt))
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK: return "战报未完整写入：%s" % error
	# A failed wallet commit may leave an unindexed file. Retry safely replaces it.
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path+".bak"): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".bak"))
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(path+".bak"))
		if error != OK: return "无法备份战报：%s" % error
	error = DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
	if error != OK:
		if FileAccess.file_exists(path+".bak"): DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".bak"),ProjectSettings.globalize_path(path))
		return "无法提交战报：%s" % error
	return ""

static func read(profile_path: String, run_id: String, expected_hash: String = "") -> Dictionary:
	return parse_body(read_body(profile_path,run_id,expected_hash),run_id)

static func parse_body(raw: String, run_id: String) -> Dictionary:
	if raw.is_empty(): return {}
	var parser = JSON.new()
	if parser.parse(raw) != OK: return {}
	var parsed = parser.data
	if parsed is Dictionary and parsed.get("run_id","") == run_id and parsed.get("result","") in ["success","failure","withdraw"]:
		return parsed
	return {}

static func read_body(profile_path: String, run_id: String, expected_hash: String = "", max_bytes: int = -1) -> String:
	var path = filename(profile_path,run_id)
	var candidates = [path,path+".bak"]
	if expected_hash.is_valid_hex_number() and expected_hash.length() == 64:
		candidates.append(imported_filename(profile_path,run_id,expected_hash))
	for candidate in candidates:
		var file = FileAccess.open(candidate,FileAccess.READ)
		if file == null: continue
		if max_bytes >= 0 and file.get_length() > max_bytes:
			file.close()
			continue
		var raw = file.get_as_text()
		file.close()
		if expected_hash != "" and raw.sha256_text() != expected_hash: continue
		if not parse_body(raw,run_id).is_empty(): return raw
	return ""

static func install_imported_body(profile_path: String, run_id: String, raw: String) -> String:
	# Both local and imported reports may have the same run ID. Keep both
	# bodies addressable by their index hashes, even if an import fails.
	var digest = raw.sha256_text()
	if not read_body(profile_path,run_id,digest).is_empty(): return ""
	var path = imported_filename(profile_path,run_id,digest)
	var error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory(profile_path)))
	if error != OK: return "无法创建战报目录：%s" % error
	var staged = path+".tmp"
	var file = FileAccess.open(staged,FileAccess.WRITE)
	if file == null: return "无法写入导入的战报：%s" % FileAccess.get_open_error()
	file.store_string(raw)
	file.flush()
	error = file.get_error()
	file.close()
	if error == OK and FileAccess.get_sha256(staged) == digest:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(staged),ProjectSettings.globalize_path(path))
		if error == OK: return ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
	return "无法保存导入的战报。"

static func entry(receipt: Dictionary) -> Dictionary:
	var audit: Dictionary = receipt.get("audit",{})
	return {"run_id":receipt.run_id,"sha256":JSON.stringify(receipt).sha256_text(),"ended_at":receipt.get("ended_at",0),"result":receipt.get("result","withdraw"),
		"destination":receipt.get("destination",""),"destination_name":receipt.get("destination_name",""),
		"party":receipt.get("party",[]).duplicate(),"kept":receipt.get("kept",0),
		"session_seconds":audit.get("session_seconds",-1),"elapsed":receipt.get("elapsed",-1),
		"coverage":audit.get("coverage","legacy")}

static func prune(profile_path: String, index: Array) -> void:
	# Retain the rolling profile backup's references too, so recovery remains usable.
	var keep: Dictionary = {}
	for item in index: _keep_report(keep,item)
	if FileAccess.file_exists(profile_path+".bak"):
		var parser = JSON.new()
		var backup = parser.data if parser.parse(FileAccess.get_file_as_string(profile_path+".bak")) == OK else null
		if backup is Dictionary and backup.get("history",[]) is Array:
			for item in backup.get("history",[]):
				if item is Dictionary and item.has("run_id"): _keep_report(keep,item)
	var dir = DirAccess.open(directory(profile_path))
	if dir == null: return
	var pattern = RegEx.new()
	pattern.compile("^[0-9a-f]{64}(\\.[0-9a-f]{64})?\\.json(\\.bak|\\.tmp)?$")
	for file in dir.get_files():
		if pattern.search(file) == null: continue
		var base = file.trim_suffix(".bak").trim_suffix(".tmp")
		if not keep.has(base): dir.remove(file)

static func _keep_report(keep: Dictionary, item: Dictionary) -> void:
	var stem = str(item.run_id).sha256_text()
	keep[stem+".json"] = true
	var digest = str(item.get("sha256",""))
	if digest.length() == 64 and digest.is_valid_hex_number():
		keep[stem+"."+digest+".json"] = true
