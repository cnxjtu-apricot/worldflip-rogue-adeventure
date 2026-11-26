extends Node2D
## The prototype's art, paddle pivots and wall polygon in one coordinate system.
const Art = preload("res://scripts/expedition/native_art.gd")
const SCALE = 2.0
const LAUNCH_SPEED_MULTIPLIER = 1.3
const RAISE_ANGLE = TAU/7.875
const RAISE_SPEED = PI*6.0
const LOWER_SPEED = PI*5.0
const RAISE_SECONDS = RAISE_ANGLE/RAISE_SPEED
const SHOT_POINTS = [0.14,0.36,0.78]
# Aim (screen angle on the left), aim weight, normal restitution factor, extra lift.
const SHOT_ADJUSTMENTS = [Vector4(-25.0,.80,1.0,125.0),Vector4(-5.0,.50,.85,0.0),Vector4(48.0,.70,.65,0.0)]
const CHARGE_LIGHT = [Color("ffdf52"),Color("a9ff65"),Color("b9fdff")]
const OFFSET = Vector2(56, -20)
const PIVOTS = [Vector2(60, 257), Vector2(167, 257)]
const WALL = [Vector2(0,0),Vector2(0,320),Vector2(88,320),Vector2(91,272),Vector2(32,232),Vector2(32,56),Vector2(80,32),Vector2(144,32),Vector2(192,56),Vector2(192,232),Vector2(137,272),Vector2(136,320),Vector2(224,320),Vector2(224,0)]
const LEFT = [Vector2(4,1),Vector2(9,1),Vector2(50,19),Vector2(50,21),Vector2(48,22),Vector2(13.7392,11.3411),Vector2(3,8),Vector2(2,5)]
const RIGHT = [Vector2(4,1),Vector2(9,1),Vector2(50,19),Vector2(50,21),Vector2(48,22),Vector2(3,8),Vector2(2,5)]
var angles = [0.0, 0.0]
var arena: Node2D
var sprites: Array[Sprite2D] = []
var held_last = [false, false]
var swing_left = [0.0, 0.0]
var auxiliary_swing_left = [0.0, 0.0]
var stroke_delay := 0.0
var stroke_cooldowns := [0.0, 0.0]
var rising = [false, false]
var length_factor = 0.95
var wall_collision: CollisionPolygon2D
var charge_glints: Node2D
var charge_stage := -1
var charge_progress := 0.0

class ChargeGlints extends Node2D:
	func _draw() -> void:
		get_parent().draw_charge_glints(self)

static func map_point(point: Vector2) -> Vector2:
	return OFFSET + point*SCALE

func setup(owner_arena: Node2D) -> void:
	z_index = 2 # Native charge wedges are under both flippers.
	arena = owner_arena
	length_factor = arena.run.facilities.length
	var wall = StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var collision = CollisionPolygon2D.new()
	wall_collision = collision
	var polygon = PackedVector2Array()
	for point in WALL:
		polygon.append(map_point(point))
	if not arena.run.current_field().is_empty():
		polygon = preload("res://scripts/expedition/scene_catalog.gd").wall_polygon(arena.run.current_field())
	# Filled solids, not a zero-thickness one-way outline.
	collision.polygon = polygon
	wall.add_child(collision)
	add_child(wall)
	for side in 2:
		var pivot = Node2D.new()
		pivot.position = map_point(PIVOTS[side])
		pivot.scale = Vector2(length_factor, 1.0)*SCALE
		add_child(pivot)
		var sprite = Sprite2D.new()
		sprite.texture = Art.texture("res://assets/common/scenes/paddle.png")
		sprite.position = Vector2(19.4 if side == 0 else -19.6, 7.3)
		sprite.rotation = 4.70901
		sprite.scale = Vector2(1,1 if side == 0 else -1)
		var material = ShaderMaterial.new()
		material.shader = preload("res://scripts/expedition/paddle_charge.gdshader")
		sprite.material = material
		pivot.add_child(sprite)
		sprites.append(sprite)
	charge_glints=ChargeGlints.new()
	charge_glints.z_index=1
	add_child(charge_glints)

func advance(delta: float, left: bool, right: bool) -> void:
	for side in 2:
		var held = left if side == 0 else right
		stroke_cooldowns[side] = maxf(0.0,stroke_cooldowns[side]-delta)
		# A held button never creates another stroke. Only a new press can fire.
		if held and not held_last[side] and not rising[side] and stroke_cooldowns[side]<=0.0 and absf(angles[side]) < RAISE_ANGLE-.0001:
			rising[side] = true
			stroke_cooldowns[side] = stroke_delay
			swing_left[side] = 1.0
			auxiliary_swing_left[side] = 1.0
			# Both blades can be commanded on the same frame by one touch.
			if side==0 or not left or not rising[0]: arena.play_sound("flipper",-28.0)
		if not rising[side]:
			swing_left[side] = 0.0
			auxiliary_swing_left[side] = 0.0
		held_last[side] = held
		if rising[side]:
			angles[side] = predict_raise_angle(side,delta)
			if absf(angles[side]) >= RAISE_ANGLE-.0001: rising[side]=false
		elif not held:
			angles[side] = move_toward(angles[side],0.0,delta*LOWER_SPEED)
		sprites[side].get_parent().rotation = angles[side]
	update_charge_display()

func update_charge_display() -> void:
	var charge: Dictionary=arena.pf_charge()
	var changed: bool=charge.stage!=charge_stage or not is_equal_approx(float(charge.progress),charge_progress)
	if changed:
		charge_stage=charge.stage
		charge_progress=charge.progress
		for sprite in sprites:
			sprite.material.set_shader_parameter("stage",charge_stage)
			sprite.material.set_shader_parameter("progress",charge_progress)
	if changed or (charge_progress>0.0 and charge_progress<1.0): charge_glints.queue_redraw()

func draw_charge_glints(canvas: Node2D) -> void:
	if charge_progress<=0.0 or charge_progress>=1.0: return
	var tint: Color=CHARGE_LIGHT[charge_stage]
	for sprite in sprites:
		# The glint sits at the same texture coordinate as the shader's charge edge.
		var extent := sprite.texture.get_size()
		var sample := Vector2(lerpf(20.0,3.0,charge_progress),extent.y*charge_progress)-extent*0.5
		var point := canvas.to_local(sprite.to_global(sample))
		for layer in range(3):
			var half_height := 7.0+float(layer)*5.0
			canvas.draw_line(point-Vector2(0,half_height),point+Vector2(0,half_height),Color(tint,0.28-float(layer)*0.075),3.0+layer*2.0,true)
		canvas.draw_line(point-Vector2(0,8),point+Vector2(0,8),Color("fffef3"),1.8,true)

func cancel_strokes(rest: bool = false) -> void:
	held_last.fill(false)
	rising.fill(false)
	swing_left.fill(0.0)
	auxiliary_swing_left.fill(0.0)
	if rest:
		angles.fill(0.0)
		for sprite in sprites: (sprite.get_parent() as Node2D).rotation=0.0

func predict_raise_angle(side: int, delta: float) -> float:
	return move_toward(angles[side],-RAISE_ANGLE if side==0 else RAISE_ANGLE,delta*RAISE_SPEED)

func paddle_polygon(side: int, angle_override: float = INF) -> PackedVector2Array:
	var polygon = PackedVector2Array()
	var angle: float = angle_override if is_finite(angle_override) else angles[side]
	for original in LEFT if side == 0 else RIGHT:
		var p: Vector2=original
		# The two-pixel horizontal hinge cap is a stable shelf under a perfectly
		# vertical fall. Continue the blade's inward slope across that tiny cap.
		# Rendering/pivot/length stay native; the contact proxy changes by 4 px.
		if p==Vector2(4,1): p.y=-1
		var point = p+Vector2(-6.6,-4.7) if side == 0 else Vector2(6.4-p.x,p.y-4.7)
		point.x *= length_factor
		polygon.append(map_point(PIVOTS[side]+point.rotated(angle)))
	return polygon

func contact(center: Vector2, radius: float, side: int, angle_override: float = INF) -> Dictionary:
	var polygon = paddle_polygon(side,angle_override)
	var closest = Vector2.ZERO
	var distance = INF
	for i in polygon.size():
		var point = Geometry2D.get_closest_point_to_segment(center, polygon[i], polygon[(i+1)%polygon.size()])
		var d = point.distance_to(center)
		if d < distance:
			distance = d
			closest = point
	var inside = Geometry2D.is_point_in_polygon(center, polygon)
	if not inside and distance > radius:
		return {}
	var normal = (closest-center if inside else center-closest).normalized()
	if normal.is_zero_approx(): normal = Vector2.UP
	return {"normal":normal,"point":closest+normal*(radius+0.15),"surface":closest}

func can_launch(side: int) -> bool:
	return swing_left[side] > 0.0

func can_launch_auxiliary(side: int) -> bool:
	return auxiliary_swing_left[side] > 0.0

func consume_stroke(side: int) -> void:
	swing_left[side] = 0.0

func launch_velocity(side: int, point: Vector2, incoming: Vector2, normal: Vector2 = Vector2.ZERO, angle_override: float = INF) -> Vector2:
	var angle: float=angles[side] if is_inf(angle_override) else angle_override
	var hinge=map_point(PIVOTS[side])
	var arm=(point-hinge).rotated(-angle)
	var sign_x=1.0 if side==0 else -1.0
	var fraction=clampf((point-hinge).length()/(86.0*length_factor),0.0,1.0)
	var radial=Vector2(sign_x*maxf(18,arm.x*sign_x),arm.y)
	var blade=radial.rotated(angle).normalized()
	var outward=Vector2(blade.y,-blade.x)*sign_x
	if normal.is_zero_approx(): normal=outward
	var tangent=incoming.dot(blade)*blade*0.16
	var result=outward*lerpf(690.0,1110.0,fraction)+tangent.limit_length(90.0)
	var knot:=0 if fraction<SHOT_POINTS[1] else 1
	var amount:=clampf(inverse_lerp(SHOT_POINTS[knot],SHOT_POINTS[knot+1],fraction),0.0,1.0)
	var adjustment: Vector4=SHOT_ADJUSTMENTS[knot].lerp(SHOT_ADJUSTMENTS[knot+1],amount)
	result+=normal*(result.dot(normal)*(adjustment.z-1.0)+adjustment.w)
	var direction:=lerp_angle(Vector2.UP.angle_to(result),deg_to_rad(adjustment.x)*sign_x,adjustment.y)
	var speed:=minf(900.0,result.length())*float(arena.run.facilities.force)*LAUNCH_SPEED_MULTIPLIER
	return Vector2.UP.rotated(direction)*speed

