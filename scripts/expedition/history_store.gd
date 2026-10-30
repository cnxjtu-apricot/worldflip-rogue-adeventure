extends RefCounted
## Completed details are immutable and separate from the frequently saved wallet.
const LIMIT = 100

static func directory(profile_path: String) -> String:
	return profile_path + ".history"

static func filename(profile_path: String, run_id: String) -> String:
	return directory(profile_path).path_join(run_id.sha256_text()+".json")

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
	var path = filename(profile_path,run_id)
	for candidate in [path,path+".bak"]:
		if not FileAccess.file_exists(candidate): continue
		var raw = FileAccess.get_file_as_string(candidate)
		if expected_hash != "" and raw.sha256_text() != expected_hash: continue
		var parser = JSON.new()
		if parser.parse(raw) != OK: continue
		var parsed = parser.data
		if parsed is Dictionary and parsed.get("run_id","") == run_id and parsed.get("result","") in ["success","failure","withdraw"]:
			return parsed
	return {}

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
	for item in index: keep[str(item.run_id).sha256_text()+".json"] = true
	if FileAccess.file_exists(profile_path+".bak"):
		var parser = JSON.new()
		var backup = parser.data if parser.parse(FileAccess.get_file_as_string(profile_path+".bak")) == OK else null
		if backup is Dictionary and backup.get("history",[]) is Array:
			for item in backup.get("history",[]):
				if item is Dictionary and item.has("run_id"): keep[str(item.run_id).sha256_text()+".json"] = true
	var dir = DirAccess.open(directory(profile_path))
	if dir == null: return
	var pattern = RegEx.new()
	pattern.compile("^[0-9a-f]{64}\\.json(\\.bak|\\.tmp)?$")
	for file in dir.get_files():
		if pattern.search(file) == null: continue
		var base = file.trim_suffix(".bak").trim_suffix(".tmp")
		if not keep.has(base): dir.remove(file)
