extends RefCounted
## Freeze the v0.8.4 rarity distribution independently of the growing catalog.
## Each offer starts with the original unowned 43-item pool filtered by PF.
## Drawing a rarity consumes one token from this virtual bag, preserving the
## elite offer's old three-slot rarity distribution while expanding item choice.
const Buffs=preload("res://scripts/expedition/collectible_buff_data.gd")
const RARITIES=["普通","稀有","史诗","传说"]
const BASE_COUNTS={"sword":[10,8,9,8],"fist":[10,8,9,9],"beam":[10,8,9,9],"other":[9,7,8,8]}

static func base_counts(pf_type: String) -> Array:
	return BASE_COUNTS.get(pf_type,BASE_COUNTS.other).duplicate()

static func rarity_weights(kind: String, bag: Array, available: Array) -> Array:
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
	return weights

static func draw(candidates: Array, pf_type: String, kind: String, rng: RandomNumberGenerator) -> Array:
	var pool: Array=[]
	var seen: Dictionary={}
	for id in candidates:
		if Buffs.reward_eligible(str(id),pf_type) and not seen.has(id):
			pool.append(id); seen[id]=true
	var result: Array=[]
	if kind not in ["battle","elite","boss"]:
		# Event offers retain the existing uniform item draw. Shop stock uses its
		# own seeded stream in RunState and never calls this reward sampler.
		while result.size()<3 and not pool.is_empty(): result.append(pool.pop_at(rng.randi_range(0,pool.size()-1)))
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
			var weights=rarity_weights(kind,bag,available)
			var total=0.0
			for weight in weights: total+=float(weight)
			var point=rng.randf()*total
			for index in 4:
				if not available[index]: continue
				rarity=index; point-=float(weights[index])
				if point<0.0: break
		result.append(buckets[rarity].pop_at(rng.randi_range(0,buckets[rarity].size()-1)))
		bag[rarity]=maxi(0,int(bag[rarity])-1)
	return result
