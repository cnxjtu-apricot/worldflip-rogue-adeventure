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

func ball_contact(position: Vector2, velocity: Vector2, radius: float, board: Node2D, side: int, delta: float) -> bool:
	if not board.contact(position,radius+1.0,side).is_empty(): return true
	# Sample the same short movement segment the ball will cover.
	if velocity.y < -30.0 or position.y <= 410.0: return false
	var travel := velocity*minf(delta,1.0/30.0)
	var steps := maxi(1,ceili(travel.length()/3.0))
	for step in range(1,steps+1):
		if not board.contact(position+travel*float(step)/float(steps),radius+1.0,side).is_empty(): return true
	return false

func sample(ball: CharacterBody2D, board: Node2D, delta: float, auxiliary_balls: Array = []) -> Dictionary:
	var result = {"left":false, "right":false, "dash":false}
	var squad_ready: bool = ball.freeze_time <= 0.0 and ball.recovery_time <= 0.0
	if not squad_ready and auxiliary_balls.is_empty():
		reset()
		return result
	var squad_near_paddle := false
	for side in 2:
		var squad_contact := squad_ready and ball_contact(ball.position,ball.velocity,ball.radius,board,side,delta)
		squad_near_paddle = squad_near_paddle or squad_contact
		var trigger: bool = squad_contact and ball.velocity.y >= -30.0 and ball.launch_cd <= 0.0
		var contact := squad_contact
		for auxiliary in auxiliary_balls:
			if auxiliary.recovery_time > 0.0 or not ball_contact(auxiliary.pos,auxiliary.velocity,auxiliary.radius,board,side,delta): continue
			contact = true
			trigger = trigger or (auxiliary.velocity.y >= -30.0 and auxiliary.launch_cd <= 0.0)
		if pressed[side]:
			held_seconds[side] += delta
			var raised: bool = absf(board.angles[side]) >= board.RAISE_ANGLE - 0.0001
			if not raised and not board.rising[side]:
				# A press that was declined must release before another edge can fire.
				pressed[side] = false
				contact_latched[side] = false
			elif raised and held_seconds[side] >= board.RAISE_SECONDS:
				pressed[side] = false
		elif not contact_latched[side] and trigger and board.can_start_stroke(side):
			contact_latched[side] = true
			pressed[side] = true
			held_seconds[side] = 0.0
		if not contact and not pressed[side]: contact_latched[side] = false
		result["left" if side == 0 else "right"] = pressed[side]
	# Only the squad uses dash, even when an auxiliary ball needs a flipper.
	result.dash = squad_ready and not squad_near_paddle and ball.position.y < 420.0 and ball.dash_cd <= 0.0 and ball.velocity.length_squared() < ball.DASH_SPEED*ball.DASH_SPEED
	return result
