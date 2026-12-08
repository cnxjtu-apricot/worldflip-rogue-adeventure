extends RefCounted

const CharacterProgression = preload("res://scripts/expedition/character_progression.gd")

# Party growth belongs to a completed encounter, never to an enemy death. This
# keeps summoned enemies and checkpoint retries from becoming sources of XP.
const VERSION = 1
const XP_BY_KIND = {"battle":100,"elite":160,"boss":300}
const COST_GAIN = 3
const MEMBER_GAIN = 1
const MAX_MEMBERS = 9
const STATE_KEYS = ["version","level","xp","total_xp","pending_growth","receipts","receipt_order","unseen_receipts","growth_choices","active_battle"]

static func fresh() -> Dictionary:
	return {"version":VERSION,"level":1,"xp":0,"total_xp":0,"pending_growth":[],"receipts":{},"receipt_order":[],"unseen_receipts":[],"growth_choices":[],"active_battle":{}}

static func threshold(level: int) -> int:
	return 200+100*(maxi(1,level)-1)

static func required_total(level: int) -> int:
	return (level-1)*(level+2)*50

static func xp_for(kind: String, contract_score: int = 0) -> int:
	@warning_ignore("integer_division")
	return int(XP_BY_KIND.get(kind,0)) * (10 + maxi(0,contract_score)) / 10

static func award(state: Dictionary, key: String, kind: String, earned_gold: int, context: Dictionary, gain_party_xp: bool = true) -> Dictionary:
	if key.is_empty() or not XP_BY_KIND.has(kind) or earned_gold<0: return {}
	if state.receipts.has(key): return state.receipts[key].duplicate(true)
	var wallet_before=int(context.get("gold_before",0))
	var wallet_after=int(context.get("gold_after",earned_gold))
	var spent_gold=int(context.get("gold_spent",0))
	if wallet_before<0 or wallet_after<0 or spent_gold<0 or wallet_after-wallet_before!=earned_gold-spent_gold: return {}
	var before_level=int(state.level)
	var before_xp=int(state.xp)
	var amount=xp_for(kind,int(context.get("contract_score",0))) if gain_party_xp else 0
	state.total_xp=int(state.total_xp)+amount
	state.xp=int(state.xp)+amount
	while int(state.xp)>=threshold(int(state.level)):
		state.xp=int(state.xp)-threshold(int(state.level))
		state.level=int(state.level)+1
		state.pending_growth.append({"level":int(state.level),"source_key":key})
	var receipt={
		"key":key,"kind":kind,"gold":earned_gold,"xp":amount,
		"level_before":before_level,"level_after":int(state.level),
		"xp_before":before_xp,"xp_after":int(state.xp),
		"levels_gained":int(state.level)-before_level,
		"threshold_before":threshold(before_level),"threshold_after":threshold(int(state.level)),
		"gold_before":wallet_before,"gold_after":wallet_after,
		"gold_spent":spent_gold,"gold_delta":earned_gold-spent_gold,
		"world":str(context.get("world","")),"node":str(context.get("node","")),
		"elapsed":float(context.get("elapsed",0.0))
	}
	var collectibles: Array=context.get("collectibles",[])
	if not collectibles.is_empty(): receipt.collectibles=collectibles.duplicate(true)
	if amount>xp_for(kind): receipt.contract_xp_bonus=amount-xp_for(kind)
	state.receipts[key]=receipt
	state.receipt_order.append(key)
	state.unseen_receipts.append(key)
	if str(state.active_battle.get("key",""))==key: state.active_battle={}
	return receipt.duplicate(true)

static func record_chest_gold(state: Dictionary, key: String, amount: int) -> void:
	var receipt: Dictionary=state.get("receipts",{}).get(key,{})
	if receipt.is_empty() or amount<=0: return
	receipt.gold=int(receipt.gold)+amount
	receipt.gold_after=int(receipt.gold_after)+amount
	receipt.gold_delta=int(receipt.gold_delta)+amount

static func consume_growth(state: Dictionary, kind: String, expected_level: int=-1, budget_gain: int=COST_GAIN) -> Dictionary:
	if kind not in ["capacity","members"] or state.pending_growth.is_empty(): return {}
	var growth: Dictionary=state.pending_growth[0]
	if expected_level>=0 and expected_level!=int(growth.level): return {}
	var chosen={"level":int(growth.level),"source_key":str(growth.source_key),"kind":kind,"amount":budget_gain if kind=="capacity" else MEMBER_GAIN}
	state.pending_growth.pop_front()
	state.growth_choices.append(chosen)
	return chosen.duplicate(true)

static func _whole(value: Variant, minimum: int=0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=minimum and float(value)<=9007199254740991.0 and float(value)==floor(float(value))

static func _strings(values: Variant) -> bool:
	if not values is Array: return false
	var seen={}
	for value in values:
		if not value is String or value.is_empty() or seen.has(value): return false
		seen[value]=true
	return true

static func valid_receipt_xp(receipt: Dictionary, endless: bool, contract_score: int) -> bool:
	var kind := str(receipt.get("kind",""))
	if not XP_BY_KIND.has(kind) or not _whole(receipt.get("xp")): return false
	var base := xp_for(kind)
	if not receipt.has("contract_xp_bonus"):
		return int(receipt.xp) == base or (endless and int(receipt.xp) == 0)
	var total := xp_for(kind,contract_score)
	return not endless and total > base and _whole(receipt.contract_xp_bonus,1) \
			and int(receipt.contract_xp_bonus) == total-base and int(receipt.xp) == total

static func valid_state(value: Variant, budget_gain: int=COST_GAIN, endless: bool=false, contract_score: int=0) -> bool:
	if not value is Dictionary: return false
	for key in STATE_KEYS:
		if not value.has(key): return false
	if not _whole(value.version,1) or int(value.version)!=VERSION: return false
	for key in ["level","xp","total_xp"]:
		if not _whole(value[key],1 if key=="level" else 0): return false
	var reached_level=int(value.level)
	if float(reached_level-1)*float(reached_level+2)*50.0>float(value.total_xp): return false
	if int(value.xp)>=threshold(reached_level) or int(value.total_xp)!=required_total(reached_level)+int(value.xp): return false
	if value.has("threshold") and (not _whole(value.threshold,1) or int(value.threshold)!=threshold(reached_level)): return false
	if not value.receipts is Dictionary or not _strings(value.receipt_order) or not _strings(value.unseen_receipts): return false
	if value.receipts.size()!=value.receipt_order.size(): return false
	var running_level=1
	var running_xp=0
	var total_xp=0
	for key in value.receipt_order:
		if not value.receipts.has(key) or not value.receipts[key] is Dictionary: return false
		var receipt: Dictionary=value.receipts[key]
		if receipt.get("key")!=key or not XP_BY_KIND.has(receipt.get("kind")): return false
		for field in ["gold","gold_spent","xp","level_before","level_after","xp_before","xp_after","levels_gained","threshold_before","threshold_after","gold_before","gold_after"]:
			if not _whole(receipt.get(field)): return false
		if not _whole(receipt.get("gold_delta"),-9007199254740991): return false
		if not receipt.get("world") is String or not receipt.get("node") is String: return false
		if not _valid_collectibles(receipt.get("collectibles",[])): return false
		if not valid_receipt_xp(receipt,endless,contract_score): return false
		if receipt.has("character_progress") and not CharacterProgression.valid_awards(receipt.character_progress,int(receipt.xp)): return false
		if not (receipt.get("elapsed") is int or receipt.get("elapsed") is float) or not is_finite(float(receipt.elapsed)) or float(receipt.elapsed)<0: return false
		if int(receipt.gold_delta)!=int(receipt.gold)-int(receipt.gold_spent) or int(receipt.gold_after)-int(receipt.gold_before)!=int(receipt.gold_delta): return false
		if int(receipt.level_before)!=running_level or int(receipt.xp_before)!=running_xp: return false
		if int(receipt.threshold_before)!=threshold(running_level): return false
		total_xp+=int(receipt.xp)
		running_xp+=int(receipt.xp)
		while running_xp>=threshold(running_level):
			running_xp-=threshold(running_level)
			running_level+=1
		if int(receipt.level_after)!=running_level or int(receipt.xp_after)!=running_xp or int(receipt.threshold_after)!=threshold(running_level): return false
		if int(receipt.levels_gained)!=running_level-int(receipt.level_before): return false
	if running_level!=reached_level or running_xp!=int(value.xp) or total_xp!=int(value.total_xp): return false
	var previous_index=-1
	for key in value.unseen_receipts:
		var index=value.receipt_order.find(key)
		if index<=previous_index: return false
		previous_index=index
	if not value.pending_growth is Array or not value.growth_choices is Array: return false
	var chosen_levels={}
	for entries in [value.growth_choices,value.pending_growth]:
		var previous_level=1
		for entry in entries:
			if not entry is Dictionary or not _whole(entry.get("level"),2) or not entry.get("source_key") is String: return false
			var level=int(entry.level)
			if level<=previous_level or level>reached_level or chosen_levels.has(level) or not value.receipts.has(entry.source_key): return false
			var receipt: Dictionary=value.receipts[entry.source_key]
			if level<=int(receipt.level_before) or level>int(receipt.level_after): return false
			chosen_levels[level]=true
			previous_level=level
	for choice in value.growth_choices:
		if choice.get("kind") not in ["capacity","members"] or not _whole(choice.get("amount")): return false
		if int(choice.amount)!=(budget_gain if choice.kind=="capacity" else MEMBER_GAIN): return false
	if chosen_levels.size()!=reached_level-1: return false
	# Choices consume the queue from its front, so pending levels always follow
	# the last applied level; malformed reordering must not grant a second choice.
	if not value.growth_choices.is_empty() and not value.pending_growth.is_empty() and int(value.growth_choices.back().level)>=int(value.pending_growth.front().level): return false
	if not value.active_battle is Dictionary: return false
	if not value.active_battle.is_empty():
		var active: Dictionary=value.active_battle
		if not active.get("key") is String or active.key.is_empty() or value.receipts.has(active.key): return false
		if not XP_BY_KIND.has(active.get("kind")): return false
		for field in ["gold_before","gold_earned","gold_spent"]:
			if not _whole(active.get(field)): return false
		if active.has("opening_hp_paid") and not active.opening_hp_paid is bool: return false
		if active.has("character_participants") and not CharacterProgression.valid_participants(active.character_participants): return false
	return true

static func _valid_collectibles(entries: Variant) -> bool:
	if not entries is Array: return false
	for row in entries:
		if not row is Dictionary or not row.get("id") is String or not row.id.begins_with("WF-") or row.id.length()!=10: return false
		if row.get("effect","") not in ["gold","heal","charge","sealed","escrow_gold"] or not row.get("recipient") is String: return false
		var amount: Variant=row.get("amount")
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount)<=0.0: return false
	return true

static func restore(value: Dictionary, budget_gain: int=COST_GAIN, endless: bool=false, contract_score: int=0) -> Dictionary:
	if value.is_empty(): return fresh()
	if not valid_state(value,budget_gain,endless,contract_score): return {}
	var result={}
	for key in STATE_KEYS: result[key]=value[key]
	return result.duplicate(true)
