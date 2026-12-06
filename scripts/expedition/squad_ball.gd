extends CharacterBody2D
## Swept wall/enemy motion plus substepped circles against original rotating paddles.
const Art = preload("res://scripts/expedition/native_art.gd")
const MotionVisual = preload("res://scripts/expedition/squad_motion_visual.gd")
const GATE_LAUNCH_VELOCITY := Vector2(100, -650)
const DASH_SPEED := 620.0
const DASH_WINDUP := 8.0/60.0
const DASH_PULL_DISTANCE_IN_RADII := 16.0/30.0
const DASH_INHERITANCE := 0.2
const DASH_TRAVEL_WINDOW := 0.12
const FLOAT_CRUISE_SPEED := DASH_SPEED*0.7
const FLOAT_DASH_FADE := 0.28
const WALL_RELEASE_SECONDS := 0.24
const WALL_RELEASE_SPEED := 190.0
const WALL_BLOCKER_LIMIT := 0.65
const WALL_RELEASE_PADDLE_GAP := 39.0
const ESCAPE_ANGLES := [0.0,15.0,-15.0,30.0,-30.0,45.0,-45.0,60.0,-60.0,75.0,-75.0,
		90.0,-90.0,105.0,-105.0,120.0,-120.0,135.0,-135.0,150.0,-150.0,165.0,-165.0,180.0]
var arena: Node2D
var radius = 12.0
var contact_step := 0
var step_contacts := {} # Enemy instance IDs and their first physical impact inside this step.
var size_multiplier := 1.0
var gravity = 640.0
var launch_cd = 0.0
var launch_speed := 0.0
var last_launch_side := -1
var opposite_paddle_grace := 0.0
var trail: Array[Vector2] = []
const MEMBER_SPACING = 38.0
var actors: Array[AnimatedSprite2D] = []
var actor_layer := Node2D.new()
var motion_visual := MotionVisual.new()
var actor_ids: Array = []
var native_pose_actors: Dictionary = {}
var skill_animations: Dictionary = {}
var skill_hidden: Dictionary = {}
var skill_holds: Dictionary = {}
var min_observed_x = INF
var max_observed_x = -INF
var direct_contact_clock := 0.0
var stalled_wall_time := 0.0
var wall_stall_origin := Vector2.ZERO
var wall_stall_enemy: PhysicsBody2D
var wall_release_enemy: PhysicsBody2D
var wall_release_time := 0.0
var dash_cd = 0.0
var dash_time = 0.0
var dash_windup := 0.0
var dash_release_velocity := Vector2.ZERO
var dash_fade_remaining := 0.0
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
	radius *= size_multiplier
	circle.radius = radius
	collider.shape = circle
	add_child(collider)
	add_child(motion_visual)
	add_child(actor_layer)
	z_index = 6

func set_party(party: Array, leader: String, preserve_order: bool = false) -> void:
	# Removing a caster cancels only that caster's hold; a simultaneous witch or
	# fist PF keeps its own timer and the original incoming velocity snapshot.
	for owner in skill_holds.keys():
		if owner != "contract" and not party.has(owner.trim_prefix("fist:")): skill_holds.erase(owner)
	if freeze_time > 0.0:
		freeze_time = 0.0
		for remaining in skill_holds.values(): freeze_time = maxf(freeze_time, float(remaining))
		if freeze_time <= 0.0: velocity = frozen_velocity
	var previous: Dictionary = {}
	for i in actor_ids.size(): previous[actor_ids[i]]=actors[i]
	actors.clear()
	if preserve_order:
		actor_ids = party.duplicate()
	else:
		actor_ids = [leader] if party.has(leader) else []
		for id in party:
			if id != leader: actor_ids.append(id)
	for id in actor_ids:
		var sprite: AnimatedSprite2D = previous.get(id)
		if sprite == null:
			sprite = Art.actor(id,2.7 if id == leader else 2.2)
			actor_layer.add_child(sprite)
		else: previous.erase(id)
		sprite.scale = Vector2.ONE*(2.7 if id == leader else 2.2)*size_multiplier
		actors.append(sprite)
		sprite.visible=not skill_hidden.has(id) and not native_pose_actors.has(id)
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

func set_native_pose_actors(hidden: Dictionary) -> void:
	if hidden==native_pose_actors: return
	native_pose_actors=hidden
	for i in actor_ids.size():
		var id: String=actor_ids[i]
		actors[i].visible=not skill_hidden.has(id) and not native_pose_actors.has(id)

func reset_at_gate() -> void:
	position = Vector2(280, 450)
	clear_motion_state()
	velocity = GATE_LAUNCH_VELOCITY * arena.board.LAUNCH_SPEED_MULTIPLIER
	motion_visual.begin_launch(position)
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
	motion_visual.reset()
	last_launch_side = -1
	opposite_paddle_grace = 0.0
	recovery_time = 0.0
	stalled_wall_time = 0.0
	wall_stall_enemy = null
	clear_wall_release()
	clear_dash_motion()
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

func hold_for_skill(duration: float, owner: String = "dimension_witch", hold_key: String = "", discard_velocity: bool = false) -> void:
	if freeze_time <= 0.0:
		frozen_velocity = velocity
		skill_holds.clear()
	var key := owner if hold_key.is_empty() else hold_key
	if discard_velocity: frozen_velocity = Vector2.ZERO
	skill_holds[key] = maxf(float(skill_holds.get(key, 0.0)), duration)
	freeze_time = maxf(freeze_time, duration)
	velocity = Vector2.ZERO
	clear_dash_motion()
	for i in actors.size():
		if actor_ids[i] != owner: actors[i].pause()
	skill_animations[owner] = duration

func hold_for_contract(duration: float, discard_velocity: bool = false) -> void:
	if freeze_time <= 0.0: frozen_velocity = velocity
	if discard_velocity: frozen_velocity = Vector2.ZERO
	skill_holds["contract"] = maxf(float(skill_holds.get("contract",0.0)), duration)
	freeze_time = maxf(freeze_time, duration)
	velocity = Vector2.ZERO
	clear_dash_motion()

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
	if arena.terrain!=null and arena.terrain.dash_is_locked(): return false
	if dash_cd > 0.0 or dash_windup > 0.0 or freeze_time > 0.0 or recovery_time > 0.0 or position.distance_to(target) < 1.0:
		return false
	var carried_velocity := velocity*DASH_INHERITANCE
	dash_release_velocity = position.direction_to(target)*DASH_SPEED+carried_velocity
	dash_cd = arena.run.facilities.dash_cooldown
	dash_windup = DASH_WINDUP
	dash_time = 0.0
	dash_owns_velocity = true
	velocity = Vector2.ZERO
	return true

func clear_dash_motion() -> void:
	dash_windup = 0.0
	dash_time = 0.0
	dash_release_velocity = Vector2.ZERO
	dash_fade_remaining = 0.0
	dash_owns_velocity = false
	actor_layer.position = Vector2.ZERO

func advance_dash_windup(delta: float, left: bool, right: bool) -> float:
	if dash_windup <= 0.0: return delta
	if not dash_owns_velocity:
		clear_dash_motion()
		return delta
	var waiting := minf(delta,dash_windup)
	arena.board.advance(waiting,left,right)
	dash_windup = maxf(0.0,dash_windup-waiting)
	if dash_windup > 0.000001:
		# Retract the sprite quadratically while the collision body stays anchored.
		var progress := 1.0-dash_windup/DASH_WINDUP
		actor_layer.position = -dash_release_velocity.normalized()*(radius*DASH_PULL_DISTANCE_IN_RADII*progress*progress)
		return 0.0
	dash_windup = 0.0
	dash_time = DASH_TRAVEL_WINDOW
	dash_fade_remaining = FLOAT_DASH_FADE
	velocity = dash_release_velocity
	actor_layer.position = Vector2.ZERO
	motion_visual.begin_dash(position)
	arena.dash_released()
	return delta-waiting

func advance(delta: float, left: bool, right: bool, piercing: bool, auxiliary_paddles: bool = false) -> float:
	contact_step += 1
	step_contacts.clear()
	motion_visual.advance(delta)
	var recovering = recovery_time > 0.0
	recovery_time = maxf(0.0,recovery_time-delta)
	if recovering and not auxiliary_paddles:
		left = false; right = false
	for id in skill_hidden.keys():
		skill_hidden[id] = maxf(0.0, float(skill_hidden[id])-delta)
		if skill_hidden[id] <= 0.000001:
			skill_hidden.erase(id)
			var index = actor_ids.find(id)
			if index >= 0: actors[index].visible = not native_pose_actors.has(id)
	launch_cd = maxf(0.0, launch_cd-delta)
	opposite_paddle_grace = maxf(0.0,opposite_paddle_grace-delta)
	dash_cd = maxf(0.0, dash_cd-delta)
	hurt_time = maxf(0.0, hurt_time-delta)
	for i in actors.size():
		var member: Dictionary = arena.run.members[actor_ids[i]]
		actors[i].modulate = Color(1.0,0.45,0.45) if member.hurt_flash > 0.0 else Color(0.7,1,1) if arena.run.invulnerability_remaining(actor_ids[i]) > 0.5 else Color.WHITE
	collision_mask = 1 if piercing or recovering else 3
	delta = advance_dash_windup(delta,left,right)
	if delta <= 0.0:
		stalled_wall_time = 0.0
		queue_redraw()
		return 0.0
	var was_dashing = dash_time > 0.0
	var dash_end_step := maxf(0.0,delta-dash_time)
	dash_time = maxf(0.0, dash_time-delta)
	if was_dashing and dash_time <= 0.0:
		if dash_owns_velocity: velocity = velocity.limit_length(maxf(DASH_SPEED,dash_release_velocity.length()))
		dash_owns_velocity = false
		if arena.run.level("dash_float") > 0: arena.grant_movement("float", 0.45, arena.run.combat_leader)
	if freeze_time > 0.0:
		stalled_wall_time = 0.0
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
	var floating: bool = not recovering and arena.floating_active()
	if not recovering: direct_contact_clock += delta
	apply_gravity(delta,recovering)
	if not recovering and arena.terrain!=null: arena.terrain.modify_velocity(delta)
	velocity = velocity.limit_length(1000.0)
	if dash_time <= 0.0:
		var blend := minf(1.0,dash_end_step/dash_fade_remaining) if dash_fade_remaining > 0.0 else 1.0
		if floating: velocity = float_cruise(velocity,blend)
		dash_fade_remaining = maxf(0.0,dash_fade_remaining-dash_end_step)
	var speed_factor := travel_speed_factor(recovering or floating)
	var travelled = 0.0
	var touched_wall := false
	var touched_enemy: PhysicsBody2D
	var steps := motion_steps(velocity,speed_factor,delta)
	for step in steps:
		var old = position
		var previous_centers: Dictionary = {}
		for i in actor_ids.size(): previous_centers[actor_ids[i]] = position+actors[i].position
		remember_path(position)
		arena.board.advance(delta/float(steps),left,right)
		resolve_paddles(left,right)
		var remaining = velocity * speed_factor * delta / float(steps)
		for bounce in 4:
			var start := position
			var collision = move_and_collide(remaining)
			if collision == null:
				break
			remember_path(position)
			var collider = collision.get_collider()
			var normal: Vector2=collision.get_normal()
			var on_wall: bool=collider==arena.board.wall_collision.get_parent()
			if on_wall: touched_wall = true
			if on_wall and absf(normal.x)>0.4 and arena.collectible_combat.enabled() and not recovering:
				arena.run.buff_runtime.wall_contact("left" if collision.get_normal().x>0 else "right")
			if arena.terrain!=null and not recovering and arena.terrain.body_collision(collider):
				rebound_from_thorn(normal)
				break
			if collider.has_method("hit") and not collider.dead:
				touched_enemy = collider
				var enemy_id: int = collider.get_instance_id()
				if not step_contacts.has(enemy_id):
					var step_distance: float = velocity.length()*speed_factor*delta/steps
					var fraction := 1.0-clampf(collision.get_remainder().length()/maxf(.001,step_distance),0.0,1.0)
					step_contacts[enemy_id] = (step+fraction)/steps
				var leading_hero: String = actor_ids[0] if not actor_ids.is_empty() else arena.run.combat_leader
				arena.release_direct_contact_if_clear(collider,leading_hero,start)
				arena.natural_contact(collider,leading_hero,normal,arena.to_local(collision.get_position()),remaining.normalized())
				if freeze_time > 0.0:
					frozen_velocity = frozen_velocity.bounce(collision.get_normal())
					velocity = Vector2.ZERO
					queue_redraw()
					return travelled+old.distance_to(position)
			if not recovering and arena.floating_active():
				velocity = velocity.bounce(normal)
				remaining = collision.get_remainder().bounce(normal)
			elif on_wall:
				var speed_before := velocity.length()
				velocity = surface_velocity(velocity,normal,.30,.22361)
				remaining = velocity*(collision.get_remainder().length()/maxf(.001,speed_before))
			else:
				velocity = velocity.bounce(normal) * 0.98
				remaining = collision.get_remainder().bounce(normal) * 0.98
			dash_owns_velocity = false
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
	update_wall_release(delta)
	if recovering or was_dashing or is_instance_valid(wall_release_enemy):
		stalled_wall_time = 0.0
	else:
		release_stalled_wall(delta,touched_wall,touched_enemy)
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
	if recovering or not arena.floating_active():
		velocity.y += gravity*delta

func release_stalled_wall(delta: float, touched_wall: bool, touched_enemy: PhysicsBody2D) -> void:
	var paddle_y: float = arena.board.map_point(arena.board.PIVOTS[0]).y
	# The paddle junction relies on its collision shape, even if an enemy is nearby.
	if position.y >= paddle_y-WALL_RELEASE_PADDLE_GAP:
		stalled_wall_time = 0.0
		return
	# Tiny repeated bounces may have substantial speed without leaving a pocket.
	if position.distance_squared_to(wall_stall_origin) > 8.0*8.0:
		stalled_wall_time = 0.0
	if stalled_wall_time == 0.0:
		if not is_instance_valid(touched_enemy) or touched_enemy.dead: return
		wall_stall_origin = position
		wall_stall_enemy = touched_enemy
	if is_instance_valid(touched_enemy): wall_stall_enemy = touched_enemy
	stalled_wall_time += delta
	if stalled_wall_time < WALL_RELEASE_SECONDS: return
	stalled_wall_time = 0.0
	if not is_instance_valid(wall_stall_enemy) or wall_stall_enemy.dead: return
	if not touched_wall and not has_wall_nearby(): return
	var direction := wall_escape_heading()
	if direction.is_zero_approx():
		# The wall and a single enemy can close off every solid exit. Ignore only
		# that body until clear, while the regular member sweep keeps contact damage.
		add_collision_exception_with(wall_stall_enemy)
		direction = wall_escape_heading(wall_stall_enemy)
		if direction.is_zero_approx():
			remove_collision_exception_with(wall_stall_enemy)
		else:
			wall_release_enemy = wall_stall_enemy
			wall_release_time = WALL_BLOCKER_LIMIT
	if not direction.is_zero_approx():
		var speed := velocity.length() if arena.floating_active() else WALL_RELEASE_SPEED
		velocity = direction*speed

func has_wall_nearby() -> bool:
	var hit := KinematicCollision2D.new()
	var wall: Node = arena.board.wall_collision.get_parent()
	var basis: Transform2D = get_parent().global_transform
	# An enemy already grazing the squad could hide the wall in this short probe.
	var previous_mask := collision_mask
	collision_mask = 1
	var nearby := false
	for i in 8:
		var direction := Vector2.RIGHT.rotated(i*PI/4.0)
		if test_move(global_transform,basis.basis_xform(direction*2.0),hit) and hit.get_collider() == wall:
			nearby = true
			break
	collision_mask = previous_mask
	return nearby

func member_near_wall(point: Vector2, padding: float = 2.0) -> bool:
	var wall: CollisionPolygon2D = arena.board.wall_collision
	var center := wall.to_local(arena.to_global(point))
	var edges := wall.polygon
	var reach_squared := pow(radius+padding,2)
	for i in edges.size():
		var edge := Geometry2D.get_closest_point_to_segment(center,edges[i],edges[(i+1)%edges.size()])
		if center.distance_squared_to(edge) <= reach_squared: return true
	return false

func wall_escape_heading(blocker: PhysicsBody2D = null) -> Vector2:
	var inward := position.direction_to(Vector2(280,300))
	var basis: Transform2D = get_parent().global_transform
	var best := Vector2.ZERO
	var shortest := INF
	for angle: float in ESCAPE_ANGLES:
		var direction := inward.rotated(deg_to_rad(angle))
		var distance: float = radius*2.0
		if blocker != null:
			var offset: Vector2 = blocker.position-position
			var along := offset.dot(direction)
			var clearance: float = blocker.radius+radius+2.0
			var exit := along+sqrt(maxf(0.0,clearance*clearance-offset.length_squared()+along*along))
			distance = maxf(distance,exit+4.0)
		if distance >= shortest or test_move(global_transform,basis.basis_xform(direction*distance)): continue
		best = direction
		shortest = distance
	return best

func update_wall_release(delta: float) -> void:
	if not is_instance_valid(wall_release_enemy): return
	wall_release_time -= delta
	var clearance: float = wall_release_enemy.radius+radius+1.5
	if wall_release_enemy.dead or wall_release_time <= 0.0 or position.distance_squared_to(wall_release_enemy.position) > clearance*clearance:
		clear_wall_release()

func clear_wall_release() -> void:
	if is_instance_valid(wall_release_enemy): remove_collision_exception_with(wall_release_enemy)
	wall_release_enemy = null
	wall_release_time = 0.0

static func float_cruise(motion: Vector2, blend: float = 1.0) -> Vector2:
	var heading := Vector2.UP if motion.is_zero_approx() else motion.normalized()
	return heading*lerpf(maxf(motion.length(),FLOAT_CRUISE_SPEED),FLOAT_CRUISE_SPEED,blend)

func travel_speed_factor(fixed_speed: bool) -> float:
	if fixed_speed: return 1.0
	# Timed speed boosts scale travel rather than multiplying stored momentum.
	var scale_factor: float = arena.run.buff_runtime.speed_multiplier() if arena.collectible_combat.enabled() else 1.0
	return scale_factor*(1.0+arena.run.node_passives.total("Speedup")+arena.run.node_passives.total("ConditionSpeedup"))

static func surface_velocity(incoming: Vector2, normal: Vector2, restitution: float, friction: float) -> Vector2:
	var inward := -incoming.dot(normal)
	if inward <= 0.0: return incoming
	var rebound := inward*restitution if inward >= 24.0 else 0.0
	# Cap the tangential impulse by the normal impulse. The squad has no spin state.
	return incoming.slide(normal).move_toward(Vector2.ZERO,(inward+rebound)*friction)+normal*rebound

func rebound_from_thorn(outward: Vector2) -> void:
	var angle: float = arena.run.rng.randf_range(-PI/2.0,PI/2.0)
	velocity = outward.rotated(angle)*CATCH_VELOCITY.length()
	clear_dash_motion()

func resolve_paddles(_left: bool, _right: bool) -> void:
	# A catcher toss starts below the blades: cross their underside once.
	if recovery_time > 0.0 and velocity.y < 0.0: return
	for side in 2:
		if opposite_paddle_grace > 0.0 and side != last_launch_side and velocity.y < 0.0:
			continue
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
			launch(side,hit.surface,hit.normal)
			return
		elif incoming:
			if recovery_time <= 0.0 and arena.floating_active():
				velocity = velocity.bounce(hit.normal)
			else:
				# Shallow landings roll along the blade. Full impact friction
				# would pin a ball with no spin model.
				var rolling: bool=velocity.dot(hit.normal)>-24.0
				velocity = velocity.slide(hit.normal) if rolling else surface_velocity(velocity,hit.normal,.05477,.59161)
			dash_owns_velocity = false

func launch(side: int, contact_point: Vector2=Vector2.INF, contact_normal: Vector2=Vector2.ZERO) -> void:
	last_launch_side = side
	opposite_paddle_grace = 0.055
	launch_cd = 0.28
	dash_cd = 0.0
	clear_dash_motion()
	var point=contact_point
	if not point.is_finite():
		point=arena.board.map_point(arena.board.PIVOTS[side])+Vector2(48 if side==0 else -48,12).rotated(arena.board.angles[side])
	velocity = arena.board.launch_velocity(side,point,velocity,contact_normal)
	if recovery_time <= 0.0 and arena.floating_active(): velocity = float_cruise(velocity)
	motion_visual.begin_launch(position)
	launch_speed = velocity.length()
	arena.paddle_launched(velocity.normalized())

static func motion_steps(motion: Vector2, speed_scale: float, delta: float) -> int:
	# Bound both ball travel and the fastest rotating paddle tip to < radius/3.
	return maxi(1,ceili(maxf(motion.length()*speed_scale,1500.0)*delta/3.0))

func paddle_preview() -> Dictionary:
	const LOOK_AHEAD := 0.085
	if freeze_time>0.0 or recovery_time>0.0 or dash_windup>0.0 or launch_cd>LOOK_AHEAD or velocity.y < -12.0: return {}
	var board: Node2D=arena.board
	var pivot: Vector2=board.map_point(board.PIVOTS[0])
	if position.y<pivot.y-87.0 or position.y>pivot.y+22.0: return {}
	var strokes := [false,false]
	for side in 2:
		strokes[side]=board.can_launch(side) if board.rising[side] else board.can_start_stroke(side)
	if not strokes.has(true): return {}
	var ball_position := position
	var incoming := velocity
	var frame_time := 1.0/Engine.physics_ticks_per_second
	var floating: bool=arena.floating_active()
	var gravity_step: float=0.0 if floating else gravity*frame_time
	var speed_scale := travel_speed_factor(floating)
	var dash_left: float = dash_time
	var fade_left := dash_fade_remaining
	var angle_time := 0.0
	var cooldown: float = launch_cd
	for frame in ceili(LOOK_AHEAD/frame_time):
		cooldown=maxf(0.0,cooldown-frame_time)
		incoming.y+=gravity_step
		incoming=incoming.limit_length(1000.0)
		if floating:
			var coast_step := maxf(0.0,frame_time-dash_left)
			dash_left = maxf(0.0,dash_left-frame_time)
			if dash_left <= 0.0:
				var blend := minf(1.0,coast_step/fade_left) if fade_left > 0.0 else 1.0
				incoming = float_cruise(incoming,blend)
				fade_left = maxf(0.0,fade_left-coast_step)
		var steps := motion_steps(incoming,speed_scale,frame_time)
		var step_time := frame_time/steps
		for step in steps:
			var elapsed := angle_time+step_time
			var next_position := ball_position+incoming*speed_scale*step_time
			for side in 2:
				if not strokes[side]: continue
				if absf(board.predict_raise_angle(side,angle_time))>=board.RAISE_ANGLE-0.0001:
					strokes[side]=false
					continue
				if cooldown>0.0: continue
				var angle: float=board.predict_raise_angle(side,elapsed)
				var hit_position := ball_position
				var hit: Dictionary=board.contact(hit_position,radius,side,angle)
				if hit.is_empty():
					hit_position=next_position
					hit=board.contact(hit_position,radius,side,angle)
				if hit.is_empty() or hit.normal.y>-0.05: continue
				var approach: Vector2=get_parent().global_transform.basis_xform(hit_position-position)
				if test_move(global_transform,approach): return {}
				var shot: Vector2=board.launch_velocity(side,hit.surface,incoming,hit.normal,angle)
				if floating: shot = float_cruise(shot)
				var hinge: Vector2=board.map_point(board.PIVOTS[side])
				var marker: Vector2=hinge+(hit.surface-hinge).rotated(board.angles[side]-angle)
				return {"side":side,"point":hit.surface,"origin":hit.point,"marker":marker,"start_velocity":shot}
			if not strokes.has(true): return {}
			ball_position=next_position
			angle_time=elapsed
	return {}

func _draw() -> void:
	if arena == null:
		return
	draw_set_transform(actor_layer.position)
	var color = Color("8eeed1") if not arena.piercing_active() else Color("c5a2ff")
	draw_arc(Vector2.ZERO, radius+3.0*size_multiplier, 0, TAU, 24, Color(color, 0.7), 2)
	if arena.invulnerable > 0.0:
		draw_arc(Vector2.ZERO, radius+7.0*size_multiplier, 0, TAU, 24, Color(0.7, 0.9, 1, 0.4), 2)
	if arena.floating_active():
		draw_arc(Vector2.ZERO,radius+9.0*size_multiplier,0,TAU,20,Color(0.45,1.0,0.65,0.7),2)
	for i in actor_ids.size():
		if arena.run.shield_total(actor_ids[i]) > 0.0:
			draw_arc(member_position(actor_ids[i])-position,radius+9.0*size_multiplier,0,TAU,32,Color(0.5,0.85,1.0,0.65),2)
	draw_set_transform(Vector2.ZERO)

func remember_path(point: Vector2) -> void:
	motion_visual.sample(point,dash_time>0.0)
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
