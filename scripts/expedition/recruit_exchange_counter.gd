extends RefCounted
## Each paid draw contributes to the balance of the selected banner.
const COST := 500
const KEYS := ["1","2","3","4"]

static func from_legacy(serial: int = 0, starter_draws: int = 0, spent: int = 0) -> Dictionary:
	return {"1":maxi(0,serial-starter_draws-spent),"2":0,"3":0,"4":0}

static func progress(balances: Dictionary, year: int) -> int:
	return int(balances.get(str(year),0))

static func credit(balances: Dictionary, year: int, paid_draws: int) -> void:
	var key := str(year)
	if key in KEYS and paid_draws > 0: balances[key] = progress(balances,year)+paid_draws

static func starter_candidate(rarity: int, debut_year: int) -> bool:
	return rarity in [3, 4] or (rarity == 5 and debut_year == 1)

static func redeem(balances: Dictionary, banner_year: int, rarity: int, debut_year: int) -> bool:
	var key := str(banner_year)
	if rarity != 5 or banner_year != debut_year or key not in KEYS:
		return false
	var current := progress(balances, banner_year)
	if current < COST:
		return false
	balances[key] = current - COST
	return true
