extends RefCounted
## Freeze the v0.8.4 rarity distribution independently of the growing catalog.
## Each offer starts with the original unowned 43-item pool filtered by PF.
## Drawing a rarity consumes one token from this virtual bag, preserving the
## elite offer's old three-slot rarity distribution while expanding item choice.
const Buffs=preload("res://scripts/expedition/collectible_buff_data.gd")
const RARITIES=["普通","稀有","史诗","传说"]
const BASE_COUNTS={"sword":[10,8,9,8],"fist":[10,8,9,9],"beam":[10,8,9,9],"other":[9,7,8,8]}
const BATTLE_CHEST_TIERS={"battle":3,"elite":4,"boss":5}
const CHEST_LIMITS={3:1,4:3,5:5}
# Outcome weights for the ordinary chest in this order: empty, common, rare, upgrade.
const ORDINARY_OUTCOMES=[30,40,20,10]
const GOLD_UPGRADE_PERCENT=10
# Gold and rainbow weights by number of collectibles, starting at zero.
const CHEST_COUNTS={4:[5,45,35,15],5:[5,25,30,20,12,8]}
const CHEST_RARITIES={4:[20,55,20,5],5:[8,30,40,22]}
const CHEST_GOLD_RANGES={3:Vector2i(0,200),4:Vector2i(100,300),5:Vector2i(300,600)}

static func draw_battle_chest(candidates: Array, pf_type: String, kind: String, key: String, rng: RandomNumberGenerator, custom_share: float=0.0, higher_rarity_bonus: float=0.0) -> Dictionary:
	var draw_seed := rng.state
	var start: int=BATTLE_CHEST_TIERS[kind]
	var tier=start
	var ordinary=-1
	if start==3:
		var ordinary_weights: Array=ORDINARY_OUTCOMES.duplicate()
		ordinary_weights[2]=float(ordinary_weights[2])*(1.0+maxf(0.0,higher_rarity_bonus))
		ordinary=rng.rand_weighted(PackedFloat32Array(ordinary_weights))
		if ordinary==3: tier=4
	elif start==4 and rng.randi_range(0,99)<GOLD_UPGRADE_PERCENT:
		tier=5
	var items: Array=[]
	var result={"key":key,"start_tier":start,"tier":tier,"items":items,"gold":_chest_gold(tier,key,draw_seed)}
	if tier==3 and ordinary==0: return result
	var buckets=_buckets(candidates,pf_type)
	if tier==3:
		_draw_at_or_below(buckets,ordinary-1,items,rng,custom_share)
		return result
	var count=rng.rand_weighted(PackedFloat32Array(CHEST_COUNTS[tier]))
	if kind=="boss" and not buckets[3].is_empty():
		_draw_at_or_below(buckets,3,items,rng,custom_share)
		count=maxi(1,count)
	while items.size()<count:
		var available: Array=buckets.map(func(bucket): return not bucket.is_empty())
		if not available.has(true): break
		var weights=rarity_weights("chest",CHEST_RARITIES[tier],available,higher_rarity_bonus)
		var rarity=rng.rand_weighted(PackedFloat32Array(weights))
		if not _draw_at_or_below(buckets,rarity,items,rng,custom_share): break
	return result

static func _chest_gold(tier: int, key: String, draw_seed: int) -> int:
	# A separate stream keeps existing equipment draws deterministic.
	var rng := RandomNumberGenerator.new()
	rng.seed=hash("%s:battle-chest-gold:%s"%[draw_seed,key])
	var limits: Vector2i=CHEST_GOLD_RANGES[tier]
	var percentile := (rng.randf()+rng.randf())*0.5
	return roundi(lerpf(limits.x,limits.y,percentile))

static func valid_battle_chest(value: Variant, key: String, kind: String) -> bool:
	if not value is Dictionary or value.get("key")!=key or not BATTLE_CHEST_TIERS.has(kind): return false
	var start: int=BATTLE_CHEST_TIERS[kind]
	var stored_start: Variant=value.get("start_tier")
	var tier: Variant=value.get("tier")
	if not (stored_start is int or stored_start is float) or float(stored_start)!=float(start): return false
	if not (tier is int or tier is float): return false
	if float(tier)!=float(start) and float(tier)!=float(mini(5,start+1)): return false
	if value.has("gold"):
		var gold: Variant=value.gold
		var limits: Vector2i=CHEST_GOLD_RANGES[int(tier)]
		if not (gold is int or gold is float) or not is_finite(float(gold)) or float(gold)!=floorf(float(gold)) or gold<limits.x or gold>limits.y: return false
	var items: Variant=value.get("items")
	if not items is Array or items.size()>CHEST_LIMITS[int(tier)]: return false
	var seen={}
	for id in items:
		if not id is String or not Buffs.ITEMS.has(id) or seen.has(id): return false
		if tier==3 and Buffs.ITEMS[id].rarity not in ["普通","稀有"]: return false
		seen[id]=true
	return true

static func _buckets(candidates: Array, pf_type: String) -> Array:
	var buckets: Array=[[],[],[],[]]
	var seen={}
	for id in candidates:
		if seen.has(id) or not Buffs.reward_eligible(str(id),pf_type): continue
		var rarity=RARITIES.find(str(Buffs.ITEMS[id].rarity))
		if rarity>=0: buckets[rarity].append(id)
		seen[id]=true
	return buckets

static func take_weighted(pool: Array, rng: RandomNumberGenerator, custom_share: float=0.0) -> String:
	if pool.is_empty(): return ""
	if custom_share<=0.0: return str(pool.pop_at(rng.randi_range(0,pool.size()-1)))
	var custom_indices: Array=[]
	var old_indices: Array=[]
	for index in pool.size():
		if str(pool[index]).begins_with("WF-G-"): custom_indices.append(index)
		else: old_indices.append(index)
	var selected: Array=custom_indices if old_indices.is_empty() or (not custom_indices.is_empty() and rng.randf()<custom_share) else old_indices
	return str(pool.pop_at(int(selected[rng.randi_range(0,selected.size()-1)])))

static func _draw_at_or_below(buckets: Array, rarity: int, items: Array, rng: RandomNumberGenerator, custom_share: float=0.0) -> bool:
	for index in range(rarity,-1,-1):
		if not buckets[index].is_empty():
			items.append(take_weighted(buckets[index],rng,custom_share))
			return true
	return false

static func base_counts(pf_type: String) -> Array:
	return BASE_COUNTS.get(pf_type,BASE_COUNTS.other).duplicate()

static func rarity_weights(kind: String, bag: Array, available: Array, higher_rarity_bonus: float=0.0) -> Array:
	var weights: Array=[]
	for count in bag: weights.append(float(maxi(0,int(count))))
	if kind=="battle":
		weights[0]+=(weights[2]+weights[3])*0.5
		weights[2]*=0.5; weights[3]*=0.5
	# Exhausted rarities cannot return a duplicate. Transfer their probability
	# to the lowest still available rarity; never loop or silently re-normalize
	# all high-rarity weights upward. Fully exhausted pools return no offer.
	var first=-1; var missing=0.0
	for index in 4:
		if available[index]:
			if first<0: first=index
		else:
			missing+=float(weights[index]); weights[index]=0.0
	if first>=0: weights[first]+=missing
	if higher_rarity_bonus>0.0:
		for index in range(1,4): weights[index]*=1.0+higher_rarity_bonus
	return weights

static func draw(candidates: Array, pf_type: String, kind: String, rng: RandomNumberGenerator, custom_share: float=0.0, higher_rarity_bonus: float=0.0) -> Array:
	var pool: Array=[]
	var seen: Dictionary={}
	for id in candidates:
		if Buffs.reward_eligible(str(id),pf_type) and not seen.has(id):
			pool.append(id); seen[id]=true
	var result: Array=[]
	if kind not in ["battle","elite","boss"]:
		# Event offers retain the existing uniform item draw. Shop stock uses its
		# own seeded stream in RunState and never calls this reward sampler.
		while result.size()<3 and not pool.is_empty(): result.append(take_weighted(pool,rng,custom_share))
		return result
	var buckets: Array=[[],[],[],[]]
	for id in pool:
		var index=RARITIES.find(str(Buffs.ITEMS[id].rarity))
		if index>=0: buckets[index].append(id)
	var bag=base_counts(pf_type)
	while result.size()<3:
		var available: Array=buckets.map(func(bucket): return not bucket.is_empty())
		if not available.any(func(value): return value): break
		var rarity=3 if kind=="boss" and result.is_empty() and available[3] else -1
		if rarity<0:
			var weights=rarity_weights(kind,bag,available,higher_rarity_bonus)
			var total=0.0
			for weight in weights: total+=float(weight)
			var point=rng.randf()*total
			for index in 4:
				if not available[index]: continue
				rarity=index; point-=float(weights[index])
				if point<0.0: break
		result.append(take_weighted(buckets[rarity],rng,custom_share))
		bag[rarity]=maxi(0,int(bag[rarity])-1)
	return result
