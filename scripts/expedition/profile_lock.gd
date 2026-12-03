extends RefCounted
## Atomic nonempty-directory lease: works offline on Windows and Android.
## Prepare the owner file BEFORE publishing the directory, so a crash cannot
## leave an ownerless published lock. Recover only the dead owner's exact file;
## never rename/delete a directory that may now belong to a different writer.
var directory = ""
var owner_file = ""
var error = ""

static func canonical(path: String) -> String:
	var result=ProjectSettings.globalize_path(path).simplify_path().replace("\\","/")
	return result.to_lower() if OS.has_feature("windows") else result

static func process_alive(pid: int) -> bool:
	if pid==OS.get_process_id(): return true
	# Godot 4.6 OS.is_process_running only knows children it launched on Windows.
	# An unrelated game process must never be mistaken for a dead lock owner.
	if OS.has_feature("windows"):
		var output=[]
		var code=OS.execute("tasklist.exe",["/FI","PID eq %d" % pid,"/FO","CSV","/NH"],output,true)
		if code!=0: return true # Fail closed if process inspection is unavailable.
		for line in str(output[0] if not output.is_empty() else "").split("\n"):
			var fields=line.strip_edges().split("\",\"")
			if fields.size()>1 and fields[1]==str(pid): return true
		return false
	if OS.has_feature("android") or OS.has_feature("linux"):
		return DirAccess.dir_exists_absolute("/proc/%d" % pid)
	return true # Unsupported platforms cannot safely reclaim a lease.

static func acquire(path: String):
	var lease=load("res://scripts/expedition/profile_lock.gd").new()
	var target=canonical(path)+".writer-lock"
	var nonce=Crypto.new().generate_random_bytes(16).hex_encode()
	var candidate=target+".prepare-"+nonce
	var filename="owner_%d_%s" % [OS.get_process_id(),nonce]
	var parent=candidate.get_base_dir()
	while not parent.is_empty() and not DirAccess.dir_exists_absolute(parent):
		if FileAccess.file_exists(parent):
			lease.error="存档目录被同名文件占用，请检查路径后重试。"; return lease
		var next=parent.get_base_dir()
		if next==parent: break
		parent=next
	if DirAccess.make_dir_recursive_absolute(candidate)!=OK:
		lease.error="无法创建存档写入锁，请检查目录权限。"; return lease
	var owner=FileAccess.open(candidate.path_join(filename),FileAccess.WRITE)
	if owner==null:
		DirAccess.remove_absolute(candidate)
		lease.error="无法登记存档写入锁。"; return lease
	owner.store_string(str(OS.get_process_id())); owner.flush(); owner.close()
	# At most one retry after cleaning a provably dead process's exact token.
	for attempt in 2:
		if DirAccess.rename_absolute(candidate,target)==OK:
			lease.directory=target; lease.owner_file=target.path_join(filename)
			return lease
		var dir=DirAccess.open(target)
		if dir!=null:
			for file in dir.get_files():
				var parts=file.split("_")
				if parts.size()==3 and parts[0]=="owner" and parts[1].is_valid_int():
					var pid=int(parts[1])
					if pid>0 and not process_alive(pid):
						DirAccess.remove_absolute(target.path_join(file))
			# Removal is nonrecursive and only succeeds for an empty directory.
			DirAccess.remove_absolute(target)
	DirAccess.remove_absolute(candidate.path_join(filename)); DirAccess.remove_absolute(candidate)
	lease.error="另一个游戏正在保存此存档。请关闭另一窗口，再重试。"
	return lease

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and not owner_file.is_empty():
		DirAccess.remove_absolute(owner_file)
		DirAccess.remove_absolute(directory)
