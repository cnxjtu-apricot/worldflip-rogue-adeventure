extends RefCounted
const STAGES = ["T00","T01","T02","T03","T04","T05","T06","T07","T08"]
const COURSES = {"T02":"orientation","T03":"direct","T04":"dash","T05":"pf","T06":"skill","T07":"fever"}
const RESULTS = ["manual","demonstrated","skipped"]

static func fresh() -> Dictionary:
	return {"status":"new","stage":"T00","outcomes":{},"menus":[],"intro_seen":false,"unlocked":false,"practice_card":"","restart_requested":false}

static func normalize(value: Variant) -> Dictionary:
	var result = fresh()
	if not value is Dictionary: return result
	if value.get("status","") in ["new","in_progress","completed","skipped"]: result.status = value.status
	if STAGES.has(value.get("stage","")): result.stage = value.stage
	result.intro_seen = bool(value.get("intro_seen",false))
	result.restart_requested = bool(value.get("restart_requested",false)) and result.status == "new"
	result.unlocked = bool(value.get("unlocked",false)) or result.status in ["completed","skipped"]
	if value.get("practice_card","") in ["direct","pf","skill"]: result.practice_card = value.practice_card
	if value.get("outcomes") is Dictionary:
		for key in value.outcomes:
			if COURSES.has(key) and RESULTS.has(value.outcomes[key]): result.outcomes[key] = value.outcomes[key]
	if value.get("menus") is Array:
		for key in value.menus:
			if key in ["party","details","mana","recruit","facilities","settings"] and not result.menus.has(key): result.menus.append(key)
	return result
