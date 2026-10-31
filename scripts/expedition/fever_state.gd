extends RefCounted
## Native rules retained: 15s phase, no attack refill, subsequent threshold x1.25.
var points = 0.0
var threshold = 100.0
var remaining = 0.0
var activations = 0
var down_points = 0.0
var down_awarded = false
var phase_duration=15.0

func reset() -> void:
	points = 0.0
	threshold = 100.0
	remaining = 0.0
	phase_duration=15.0
	activations = 0
	down_points = 0.0
	down_awarded = false

func gain(amount: float) -> bool:
	if remaining > 0.0 or amount <= 0.0: return false
	points = minf(threshold, points+amount)
	if points < threshold: return false
	remaining = 15.0
	activations += 1
	down_points = 0.0
	down_awarded = false
	return true

func advance(delta: float) -> void:
	if remaining <= 0.0: return
	remaining = maxf(0.0, remaining-delta)
	if remaining <= 0.0:
		points = 0.0
		threshold *= 1.25

func ratio() -> float:
	return remaining/phase_duration if remaining > 0.0 else points/threshold

func hit_boss(amount: float) -> bool:
	if remaining <= 0.0 or down_awarded: return false
	down_points += amount
	if down_points < 16.0: return false
	down_awarded = true
	return true
