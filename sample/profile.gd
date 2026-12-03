extends RefCounted
const Names = preload("res://scripts/expedition/guild_name.gd")
const SAVE := "user://sample_profile.cfg"
var last_error := ""
var guild_name := ""

func _init() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE) == OK:
		guild_name = Names.normalize(file.get_value("player", "name", ""))

func register_guild_name(value: String) -> bool:
	var candidate := Names.normalize(value)
	if candidate.is_empty(): return false
	var file := ConfigFile.new()
	file.set_value("player", "name", candidate)
	var result := file.save(SAVE)
	if result != OK:
		last_error = error_string(result)
		return false
	guild_name = candidate
	return true
