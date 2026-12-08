extends RefCounted

# Enemy health tops out at 1e290. A much larger ceiling leaves room for a
# long expedition's accumulated damage without allowing nonfinite JSON values.
const MAX_HIT := 1.0e290
const MAX_TOTAL := 1.0e300
# [suffix, divisor, promotion threshold]. The threshold avoids displaying a
# rounded lower unit at the point where the next unit should take over.
const DISPLAY_UNITS := [
	["ME", 1.0e14, 1.0e14 - 0.005e11],
	["KE", 1.0e11, 1.0e11 - 0.005e8],
	["E", 1.0e8, 1.0e8 - 0.005e6],
	["M", 1.0e6, 1.0e6 - 0.005e3],
	["K", 1.0e3, 999.5],
]


static func hit(value: float) -> float:
	return 0.0 if is_nan(value) else clampf(value, 0.0, MAX_HIT)


static func add(total: float, amount: float) -> float:
	return minf(total + amount, MAX_TOTAL)


static func valid(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.0 and value <= MAX_TOTAL


static func display(value: float) -> String:
	if not is_finite(value): return "—"
	var magnitude := absf(value)
	if magnitude >= 1.0e17 - 0.005e14:
		var exponent := floori(log(magnitude) / log(10.0))
		var mantissa := value / pow(10.0, exponent)
		if absf(mantissa) >= 9.995:
			exponent += 1
			mantissa /= 10.0
		return "%.2f×10^%d" % [mantissa, exponent]
	for unit: Array in DISPLAY_UNITS:
		if magnitude >= unit[2]: return "%.2f%s" % [value / float(unit[1]),unit[0]]
	return "%.0f" % value
