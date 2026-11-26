extends Node2D
## The prototype's art, paddle pivots and wall polygon in one coordinate system.
const Art = preload("res://scripts/expedition/native_art.gd")
const SCALE = 2.0
const LAUNCH_SPEED_MULTIPLIER = 1.3
const RAISE_ANGLE = 0.698132
const RAISE_SECONDS = 0.05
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
var length_factor = 0.95
var wall_collision: CollisionPolygon2D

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

func advance(delta: float, left: bool, right: bool) -> void:
	for side in 2:
		var held = left if side == 0 else right
		# A held button never creates another stroke. Only a new press can fire.
		if held and not held_last[side]:
			swing_left[side] = 0.085
			auxiliary_swing_left[side] = swing_left[side]
		elif held:
			swing_left[side] = maxf(0.0,swing_left[side]-delta)
			auxiliary_swing_left[side] = maxf(0.0,auxiliary_swing_left[side]-delta)
		else:
			swing_left[side] = 0.0
			auxiliary_swing_left[side] = 0.0
		held_last[side] = held
		var target = (-RAISE_ANGLE if side == 0 else RAISE_ANGLE) if held else 0.0
		angles[side] = move_toward(angles[side], target, delta*RAISE_ANGLE/RAISE_SECONDS)
		sprites[side].get_parent().rotation = angles[side]
		var charge = arena.pf_charge()
		sprites[side].material.set_shader_parameter("stage",charge.stage)
		sprites[side].material.set_shader_parameter("progress",charge.progress)

func paddle_polygon(side: int) -> PackedVector2Array:
	var polygon = PackedVector2Array()
	for original in LEFT if side == 0 else RIGHT:
		var p: Vector2=original
		# The two-pixel horizontal hinge cap is a stable shelf under a perfectly
		# vertical fall. Continue the blade's inward slope across that tiny cap.
		# Rendering/pivot/length stay native; the contact proxy changes by 4 px.
		if p==Vector2(4,1): p.y=-1
		var point = p+Vector2(-6.6,-4.7) if side == 0 else Vector2(6.4-p.x,p.y-4.7)
		point.x *= length_factor
		polygon.append(map_point(PIVOTS[side]+point.rotated(angles[side])))
	return polygon

func contact(center: Vector2, radius: float, side: int) -> Dictionary:
	var polygon = paddle_polygon(side)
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

func launch_velocity(side: int, point: Vector2, incoming: Vector2) -> Vector2:
	# The impulse follows the rotating blade's point velocity (tangent to its
	# circular arc). Hinge-to-tip distance controls leverage, never screen centre.
	var hinge=map_point(PIVOTS[side])
	var arm=(point-hinge).rotated(-angles[side])
	var sign_x=1.0 if side==0 else -1.0
	var fraction=clampf(arm.x*sign_x/(86.0*length_factor),0,1)
	# Radial direction differs along the actual blade, so hinge and tip contacts
	# produce different trajectories. Clamp the hinge radius to avoid a singularity.
	var radial=Vector2(sign_x*maxf(18,arm.x*sign_x),arm.y)
	var blade=radial.rotated(angles[side]).normalized()
	var impulse=Vector2(blade.y,-blade.x)*sign_x
	var tangent=incoming.dot(blade)*blade*0.16
	var result=impulse*lerpf(560,650,fraction)+tangent.limit_length(90)
	return result.limit_length(670)*float(arena.run.facilities.force)*LAUNCH_SPEED_MULTIPLIER

