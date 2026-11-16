extends RefCounted
## Produces ordinary input only. Board/ball remain authoritative for impulses,
## stroke consumption, target selection and dash cooldowns.
var contact_latched = [false, false]
var pressed = [false, false]
var held_seconds = [0.0, 0.0]

func reset() -> void:
	contact_latched.fill(false)
	pressed.fill(false)
	held_seconds.fill(0.0)

func sample(ball: CharacterBody2D, board: Node2D, delta: float) -> Dictionary:
	var result = {"left":false, "right":false, "dash":false}
	if ball.freeze_time > 0.0 or ball.recovery_time > 0.0:
		reset()
		return result
	var near_paddle = false
	for side in 2:
		var contact = not board.contact(ball.position,ball.radius+1.0,side).is_empty()
		# Sample the same short movement segment that the real ball will cover.
		# No chosen landing point, steering or extra launch velocity is involved.
		if ball.velocity.y >= -30.0 and ball.position.y > 410.0:
			var travel: Vector2 = ball.velocity*minf(delta,1.0/30.0)
			var steps = maxi(1,ceili(travel.length()/3.0))
			for step in range(1,steps+1):
				if not board.contact(ball.position+travel*float(step)/float(steps),ball.radius+1.0,side).is_empty():
					contact = true
					break
		near_paddle = near_paddle or contact
		if pressed[side]:
			# Contact and the one-shot launch window can both end before the
			# blade reaches its raised angle. Complete the physical upstroke
			# before releasing, even after the squad has left the paddle.
			held_seconds[side] += delta
			if absf(board.angles[side]) >= board.RAISE_ANGLE-0.0001 and held_seconds[side] >= board.RAISE_SECONDS:
				pressed[side] = false
		elif not contact_latched[side] and contact and ball.velocity.y >= -30.0 and ball.launch_cd <= 0.0:
			contact_latched[side] = true
			pressed[side] = true
			held_seconds[side] = 0.0
		# A full release plus departure is required to rearm another press.
		if not contact and not pressed[side]: contact_latched[side] = false
		result["left" if side == 0 else "right"] = pressed[side]
	# Match the existing touch controls' airborne boundary. Actual eligibility
	# and target range are checked again by Arena.try_dash / Ball.dash.
	result.dash = not near_paddle and ball.position.y < 420.0 and ball.dash_cd <= 0.0
	return result
