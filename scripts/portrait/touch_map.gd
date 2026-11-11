extends RefCounted
## Saved region bindings, shared by routing, settings and the tutorial overlay.
const REGIONS = ["upper","lower_left","lower_right"]
const ACTIONS = ["dash","lpaddle","rpaddle"]
const TITLES = {"upper":"上方区域","lower_left":"下方左区","lower_right":"下方右区"}
static func mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.get_cmdline_user_args().has("--touch-controls")
static func defaults() -> Dictionary:
	return {"mode":"original","upper":"dash","lower_left":"lpaddle","lower_right":"rpaddle","split":0.70}
static func normalize(raw: Variant) -> Dictionary:
	var out=defaults()
	if not raw is Dictionary: return out
	if raw.get("mode") in ["original","split"]: out.mode=raw.mode
	var choices=[]
	for region in REGIONS:
		var action=raw.get(region,"")
		if action not in ACTIONS or action in choices: return out
		choices.append(action)
	for region in REGIONS: out[region]=raw[region]
	var split=raw.get("split",0.70)
	if (split is int or split is float) and is_finite(float(split)): out.split=clampf(float(split),0.50,0.82)
	return out
static func swap(value: Dictionary, region: String, action: String) -> Dictionary:
	var out=normalize(value)
	if region not in REGIONS or action not in ACTIONS: return out
	for other in REGIONS:
		if out[other]==action: out[other]=out[region]; break
	out[region]=action
	return out
static func region_at(at: Vector2, extent: Vector2, value: Dictionary) -> String:
	if at.y<extent.y*float(value.split): return "upper"
	return "lower_left" if at.x<extent.x*0.5 else "lower_right"
static func rect(region: String, extent: Vector2, value: Dictionary) -> Rect2:
	var edge=extent.y*float(value.split)
	if region=="upper": return Rect2(0,128,extent.x,maxf(0,edge-128))
	return Rect2(0 if region=="lower_left" else extent.x*0.5,edge,extent.x*0.5,extent.y-edge)
static func instruction(action: String, value: Dictionary) -> String:
	var mapping=normalize(value)
	if mapping.mode=="original": return "轻点屏幕" if action=="dash" else "按住屏幕"
	for region in REGIONS:
		if mapping[region]==action: return ("空中短点" if action=="dash" else "按住")+TITLES[region]
	return action
