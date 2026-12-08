extends RefCounted
const Amount = preload("res://scripts/expedition/combat_amount.gd")
## Shared by one attack and its cloned projectile/poison sources. Dictionary
## deep copies retain this object reference; its lifetime follows that attack.
var targets: Dictionary={}

func add(target: int, category: String, amount: float, weak: bool = false) -> Dictionary:
	var key=str(target)+":"+category
	var previous: Dictionary=targets.get(key,{"amount":0.0,"hits":0,"weak":false})
	var total_amount := Amount.add(previous.amount,amount)
	var all_weak: bool = (previous.amount <= 0.0 or previous.weak) and (amount <= 0.0 or weak)
	var total={"amount":total_amount,"hits":int(previous.hits)+1,"weak":total_amount > 0.0 and all_weak}
	targets[key]=total
	return total
