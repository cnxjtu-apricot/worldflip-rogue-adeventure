extends CharacterBody2D
## Swept wall/enemy motion plus substepped circles against original rotating paddles.
const Art = preload("res://scripts/expedition/native_art.gd")
const GATE_LAUNCH_VELOCITY := Vector2(100, -650)
const DASH_SPEED := 620.0
var arena: Node2D
var radius = 12.0
var gravity = 640.0
var launch_cd = 0.0
var launch_speed := 0.0
var trail: Array[Vector2] = []
const MEMBER_SPACING = 38.0
var actors: Array[AnimatedSprite2D] = []
var actor_ids: Array = []
var skill_animations: Dictionary = {}
var skill_hidden: Dictionary = {}
var skill_holds: Dictionary = {}
var min_observed_x = INF
var max_observed_x = -INF
var dash_cd = 0.0
var dash_time = 0.0
var freeze_time = 0.0
var frozen_velocity = Vector2.ZERO
var hurt_time = 0.0
var dash_owns_velocity = false
var revive_animations: Dictionary = {}
var recovery_time = 0.0
const FALL_LINE = 565.0
const RECOVERY_SECONDS = 1.6
const CATCH_HEIGHT = 535.0
const CATCH_VELOCITY = Vector2(70,-430)

func _ready() -> void:
	collision_layer = 4
	collision_mask = 3
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var collider = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = radius
	collider.shape = circle
	add_child(collider)
	z_index = 6

func set_party(party: Array, leader: String) -> void:
	# Removing a caster cancels only that caster's hold; a simultaneous witch or
	# fist PF keeps its own timer and the original incoming velocity snapshot.
	for owner in skill_holds.keys():
		if not party.has(owner.trim_prefix("fist:")): skill_holds.erase(owner)
	if freeze_time > 0.0:
		freeze_time = 0.0
		for remaining in skill_holds.values(): freeze_time = maxf(freeze_time, float(remaining))
		if freeze_time <= 0.0: velocity = frozen_velocity
	var previous: Dictionary = {}
	for i in actor_ids.size(): previous[actor_ids[i]]=actors[i]
	actors.clear()
	actor_ids = [leader] if party.has(leader) else []
	for id in party:
		if id != leader:
			actor_ids.append(id)
	for id in actor_ids:
		var sprite: AnimatedSprite2D = previous.get(id)
		if sprite == null:
			sprite = Art.actor(id,2.7 if id == leader else 2.2)
			add_child(sprite)
		else: previous.erase(id)
		sprite.scale = Vector2.ONE*(2.7 if id == leader else 2.2)
		actors.append(sprite)
		if freeze_time > 0.0 and not skill_holds.has(id) and not skill_holds.has("fist:"+id): sprite.pause()
	for sprite in previous.values(): sprite.queue_free()
	for id in skill_hidden.keys():
		if not party.has(id): skill_hidden.erase(id)

func cancel_hold(hero: String) -> void:
	skill_holds.erase(hero); skill_hidden.erase(hero); skill_animations.erase(hero)
	var had_hold = freeze_time > 0.0
	freeze_time = 0.0
	for value in skill_holds.values(): freeze_time=maxf(freeze_time,value)
	if had_hold and freeze_time <= 0.0:
		velocity=frozen_velocity
		for actor in actors: actor.play()

func play_revival(hero: String) -> void:
	revive_animations[hero]=0.6
	var index=actor_ids.find(hero)
	if index >= 0: actors[index].visible=true; actors[index].play("revive")

func member_position(hero: String) -> Vector2:
	var index=actor_ids.find(hero)
	return position+actors[index].position+actors[index].offset*actors[index].scale if index >= 0 else position

func clamp_member(point: Vector2) -> Vector2:
	# Native side walls are vertical above 444, then funnel toward the paddles.
	var y=clampf(point.y,64,540)
	var left=maxf(132.0+maxf(0,y-432)*1.15,230.0-maxf(0,y-56)*2.0)
	return Vector2(clampf(point.x,left,560-left),y)

func play_skill(id: String) -> void:
	skill_animations[id] = 0.65
	var index = actor_ids.find(id)
	if index >= 0 and actors[index].sprite_frames.has_animation("skill_ready"):
		actors[index].play("skill_ready")

func hide_for_skill(id: String, duration: float) -> void:
	if recovery_time > 0.0: return
	# Some original unique effects already contain the caster's pixel actor.
	# Hide only that actor, with an independent timer from the shared ball hold.
	skill_hidden[id] = maxf(float(skill_hidden.get(id, 0.0)), duration)
	var index = actor_ids.find(id)
	if index >= 0: actors[index].visible = false

func reset_at_gate() -> void:
	position = Vector2(280, 450)
	clear_motion_state()
	velocity = GATE_LAUNCH_VELOCITY * arena.board.LAUNCH_SPEED_MULTIPLIER
	launch_speed = velocity.length()
	launch_cd = 0.3
	dash_cd = 0.0

func recover_from_fall() -> void:
	# The same low catch and upward handoff used by the training attendants.
	# Protect the whole arc until the first normal blade contact, not just its rise.
	var catch_x = clampf(position.x,252.0,308.0)
	clear_motion_state()
	position = Vector2(catch_x,CATCH_HEIGHT)
	velocity = Vector2(CATCH_VELOCITY.x if catch_x < 280 else -CATCH_VELOCITY.x,CATCH_VELOCITY.y)
	recovery_time = RECOVERY_SECONDS
	launch_cd = 0.0
	arena.clear_auto_input()

func clear_motion_state() -> void:
	recovery_time = 0.0
	dash_time = 0.0
	dash_owns_velocity = false
	freeze_time = 0.0
	frozen_velocity = Vector2.ZERO
	skill_holds.clear()
	skill_hidden.clear()
	skill_animations.clear()
	revive_animations.clear()
	for actor in actors:
		actor.visible = true
		actor.play()
	trail.clear()
	for actor in actors: actor.position = Vector2.ZERO

func hold_for_skill(duration: float, owner: String = "dimension_witch", hold_key: String = "") -> void:
	if freeze_time <= 0.0:
		frozen_velocity = velocity
		skill_holds.clear()
	var key := owner if hold_key.is_empty() else hold_key
	skill_holds[key] = maxf(float(skill_holds.get(key, 0.0)), duration)
	freeze_time = maxf(freeze_time, duration)
	velocity = Vector2.ZERO
	dash_time = 0.0
	dash_owns_velocity = false
	for i in actors.size():
		if actor_ids[i] != owner: actors[i].pause()
	skill_animations[owner] = duration

func finish_fist(owner: String, recoil: Vector2) -> void:
	if recovery_time > 0.0: return
	skill_holds.erase("fist:"+owner)
	freeze_time = 0.0
	for remaining in skill_holds.values():
		freeze_time = maxf(freeze_time,float(remaining))
	frozen_velocity = recoil
	if freeze_time <= 0.0:
		velocity = recoil
		for actor in actors: actor.play()

func dash(target: Vector2) -> bool:
	if arena.terrain!=null and arena.terrain.dash_locked>0: return false
	if dash_cd > 0.0 or freeze_time > 0.0 or recovery_time > 0.0 or position.distance_to(target) < 1.0:
		return false
	dash_cd = arena.run.facilities.dash_cooldown
	dash_time = 0.12
	dash_owns_velocity = true
	velocity = position.direction_to(target) * DASH_SPEED
	return true

func advance(delta: float, left: bool, right: bool, piercing: bool, auxiliary_paddles: bool = false) -> float:
	var recovering = recovery_time > 0.0
	recovery_time = maxf(0.0,recovery_time-delta)
	if recovering and not auxiliary_paddles:
		left = false; right = false
	for id in skill_hidden.keys():
		skill_hidden[id] = maxf(0.0, float(skill_hidden[id])-delta)
		if skill_hidden[id] <= 0.000001:
			skill_hidden.erase(id)
			var index = actor_ids.find(id)
			if index >= 0: actors[index].visible = true
	launch_cd = maxf(0.0, launch_cd-delta)
	dash_cd = maxf(0.0, dash_cd-delta)
	var was_dashing = dash_time > 0.0
	dash_time = maxf(0.0, dash_time-delta)
	if was_dashing and dash_time <= 0.0:
		if dash_owns_velocity: velocity = velocity.limit_length(DASH_SPEED)
		dash_owns_velocity = false
		if arena.run.level("dash_float") > 0: arena.grant_movement("float", 0.45, arena.run.combat_leader)
	hurt_time = maxf(0.0, hurt_time-delta)
	for i in actors.size():
		var member: Dictionary = arena.run.members[actor_ids[i]]
		actors[i].modulate = Color(1.0,0.45,0.45) if member.hurt_flash > 0.0 else Color(0.7,1,1) if arena.run.invulnerability_remaining(actor_ids[i]) > 0.5 else Color.WHITE
	collision_mask = 1 if piercing or recovering else 3
	if freeze_time > 0.0:
		arena.board.advance(delta,left,right)
		freeze_time = maxf(0.0,freeze_time-delta)
		for owner in skill_holds.keys():
			skill_holds[owner] = maxf(0.0, float(skill_holds[owner])-delta)
			if skill_holds[owner] <= 0.000001: skill_holds.erase(owner)
		if freeze_time <= 0.000001: freeze_time = 0.0
		for id in skill_animations:
			skill_animations[id] = maxf(0.0,float(skill_animations[id])-delta)
		if freeze_time <= 0.0:
			skill_holds.clear()
			velocity = frozen_velocity
			for actor in actors: actor.play()
		queue_redraw()
		return 0.0
	apply_gravity(delta,recovering)
	if not recovering and arena.terrain!=null: arena.terrain.modify_velocity(delta)
	velocity = velocity.limit_length(1000.0)
	# Scale travelled time, not stored velocity: the timed wall boost must not
	# multiply itself every physics frame or leave permanent extra speed.
	var speed_factor=arena.run.buff_runtime.speed_multiplier() if arena.collectible_combat.enabled() and not recovering else 1.0
	if not recovering: speed_factor *= 1.0 + arena.run.node_passives.total("Speedup")
	var travelled = 0.0
	# Bound both ball travel and the fastest rotating paddle tip to < radius/3.
	var steps = maxi(1, ceili(maxf(velocity.length()*speed_factor, 1500.0)*delta/3.0))
	for step in steps:
		var old = position
		var previous_centers: Dictionary = {}
		for i in actor_ids.size(): previous_centers[actor_ids[i]] = position+actors[i].position
		remember_path(position)
		arena.board.advance(delta/float(steps),left,right)
		resolve_paddles(left,right)
		var remaining = velocity * speed_factor * delta / float(steps)
		for bounce in 4:
			var collision = move_and_collide(remaining)
			if collision == null:
				break
			remember_path(position)
			var collider = collision.get_collider()
			if collider==arena.board.wall_collision.get_parent() and absf(collision.get_normal().x)>0.4 and arena.collectible_combat.enabled() and not recovering:
				arena.run.buff_runtime.wall_contact("left" if collision.get_normal().x>0 else "right")
			if arena.terrain!=null and not recovering: arena.terrain.body_collision(collider)
			if collider.has_method("hit") and not collider.dead:
				arena.natural_contact(collider,"",collision.get_normal(),arena.to_local(collision.get_position()))
				if freeze_time > 0.0:
					frozen_velocity = frozen_velocity.bounce(collision.get_normal())
					velocity = Vector2.ZERO
					queue_redraw()
					return travelled+old.distance_to(position)
			velocity = velocity.bounce(collision.get_normal()) * (1.0 if arena.floating_active() else 0.98)
			dash_owns_velocity = false
			if absf(velocity.x) < 45.0:
				velocity.x += 65.0 if position.x < 280 else -65.0
			remaining = collision.get_remainder().bounce(collision.get_normal())
			if remaining.length() < 0.05:
				break
		resolve_paddles(left,right)
		remember_path(position)
		place_followers()
		if not recovering:
			for i in actor_ids.size():
				var hero: String = actor_ids[i]
				arena.member_contacts(hero,previous_centers.get(hero,position),position+actors[i].position)
		if freeze_time > 0.0:
			queue_redraw()
			return travelled+old.distance_to(position)
		travelled += old.distance_to(position)
		min_observed_x = minf(min_observed_x, position.x)
		max_observed_x = maxf(max_observed_x, position.x)
		if position.y >= FALL_LINE and velocity.y > 0.0 and not recovering:
			if is_instance_valid(arena.final_hit) and arena.final_hit.captured: return 0.0
			arena.fall_rescue()
			if not arena.run.living().is_empty(): recover_from_fall()
			return 0.0
	for i in actors.size():
		actors[i].z_index = -i
		var id: String = actor_ids[i]
		var animation = "walk_back" if velocity.y < -30 else "walk_front"
		if float(revive_animations.get(id,0)) > 0:
			revive_animations[id]=maxf(0,revive_animations[id]-delta)
			animation="revive"
		if float(skill_animations.get(id, 0.0)) > 0.0 and actors[i].sprite_frames.has_animation("skill_ready"):
			animation = "skill_ready"
			skill_animations[id] = maxf(0.0, float(skill_animations[id])-delta)
		if actors[i].animation != animation:
			actors[i].play(animation)
	queue_redraw()
	return 0.0 if recovering else travelled

func apply_gravity(delta: float, recovering: bool) -> void:
	var downward: Vector2 = Vector2.DOWN*gravity*delta
	if recovering or not arena.floating_active():
		velocity += downward
		return
	if dash_time > 0.0: return
	for side in 2:
		# Include the small separation left by the paddle collision solver.
		var support: Dictionary = arena.board.contact(position,radius+0.25,side)
		if support.is_empty(): continue
		var normal: Vector2 = support.normal
		if normal.y >= -0.1 or velocity.dot(normal) > 0.001: continue
		# While floating, only gravity along the supporting blade acts on the ball.
		velocity += downward.slide(normal)
		return

func resolve_paddles(_left: bool, _right: bool) -> void:
	# A catcher toss starts below the blades: cross their underside once.
	if recovery_time > 0.0 and velocity.y < 0.0: return
	for side in 2:
		var hit: Dictionary = arena.board.contact(position,radius,side)
		if hit.is_empty(): continue
		if recovery_time > 0.0 and hit.normal.y < -0.1:
			recovery_time = 0.0
			launch_cd = 0.0
			position = hit.point
			velocity = Vector2.ZERO
			return # Give normal manual/auto input the next complete paddle stroke.
		position = hit.point
		var incoming = velocity.dot(hit.normal) < 0.0
		if launch_cd <= 0.0 and arena.board.can_launch(side) and (incoming or velocity.y > -30):
			arena.board.consume_stroke(side)
			launch(side,hit.surface)
		elif incoming:
			# A resting or held blade catches the ball and lets it slide along
			# the slope. Only a fresh stroke gives it an outward impulse.
			velocity = velocity.slide(hit.normal)
			dash_owns_velocity = false

func launch(side: int, contact_point: Vector2=Vector2.INF) -> void:
	launch_cd = 0.28
	dash_owns_velocity = false
	var point=contact_point
	if not point.is_finite():
		point=arena.board.map_point(arena.board.PIVOTS[side])+Vector2(48 if side==0 else -48,12).rotated(arena.board.angles[side])
	velocity = arena.board.launch_velocity(side,point,velocity)
	launch_speed = velocity.length()
	arena.paddle_launched(velocity.normalized())

func _draw() -> void:
	if arena == null:
		return
	var color = Color("8eeed1") if not arena.piercing_active() else Color("c5a2ff")
	draw_arc(Vector2.ZERO, radius+3, 0, TAU, 24, Color(color, 0.7), 2)
	if arena.invulnerable > 0.0:
		draw_arc(Vector2.ZERO, radius+7, 0, TAU, 24, Color(0.7, 0.9, 1, 0.4), 2)
	if dash_time > 0.0:
		for i in 4:
			draw_line(-velocity.normalized()*(18+i*9),-velocity.normalized()*(28+i*9),Color(0.7,0.95,1,0.75-i*0.15),3)
	if arena.floating_active():
		draw_arc(Vector2.ZERO,radius+9,0,TAU,20,Color(0.45,1.0,0.65,0.7),2)
	for i in actor_ids.size():
		if arena.run.shield_total(actor_ids[i]) > 0.0:
			draw_arc(member_position(actor_ids[i])-position,radius+9,0,TAU,32,Color(0.5,0.85,1.0,0.65),2)

func remember_path(point: Vector2) -> void:
	if not trail.is_empty() and trail[0].distance_to(point) > 120.0: trail.clear()
	if trail.is_empty() or trail[0].distance_to(point) >= 0.5: trail.push_front(point)
	var length = 0.0
	for i in range(1,trail.size()):
		length += trail[i-1].distance_to(trail[i])
		if length > maxf(100,(actors.size()+1)*MEMBER_SPACING):
			trail.resize(i+1)
			break

func trail_point(distance: float) -> Vector2:
	if trail.is_empty(): return position
	for i in range(1,trail.size()):
		var length = trail[i-1].distance_to(trail[i])
		if length >= distance: return trail[i-1].lerp(trail[i],distance/maxf(length,0.001))
		distance -= length
	return trail.back()

func place_followers() -> void:
	for i in actors.size():
		actors[i].position = trail_point(i*MEMBER_SPACING)-position if i > 0 else Vector2.ZERO
