extends RefCounted

const Fields = preload("res://scripts/expedition/scene_catalog.gd")

static func normalize_progress(progress: Variant) -> Dictionary:
	var cleared: Array = []
	if progress is Dictionary and progress.get("cleared") is Array:
		for world in progress.cleared:
			if Fields.ORDER.has(world) and not cleared.has(world):
				cleared.append(world)
	return {"version": 1, "cleared": cleared}
