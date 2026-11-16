extends RefCounted
## Shared by one attack and its cloned projectile/poison sources. Dictionary
## deep copies retain this object reference; its lifetime follows that attack.
var targets: Dictionary={}

func add(target: int, category: String, amount: float) -> Dictionary:
	var key=str(target)+":"+category
	var previous: Dictionary=targets.get(key,{"amount":0.0,"hits":0})
	var total={"amount":float(previous.amount)+amount,"hits":int(previous.hits)+1}
	targets[key]=total
	return total
