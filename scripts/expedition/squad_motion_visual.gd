extends Node2D

const WIND_SHADER = preload("res://scripts/expedition/wind_pressure.gdshader")
const LAUNCH_LIFETIME := 0.74
const DASH_LIFETIME := 0.22
const TRACE_STEP := 3.0
const TRACE_BREAK := 48.0

var launch_path: Array[Vector2] = []
var dash_path: Array[Vector2] = []
var launch_time := 0.0
var dash_time := 0.0
var phase := 0.0
var wind := ColorRect.new()
var drew_wake := false

func _ready() -> void:
	z_as_relative=false
	z_index=3 # Above the field and flippers, beneath the head of the squad.
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	wind.size=Vector2(88,92)
	wind.pivot_offset=wind.size*0.5
	wind.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader=WIND_SHADER
	wind.material=material
	wind.hide()
	add_child(wind)

func reset() -> void:
	launch_path.clear()
	dash_path.clear()
	launch_time=0.0
	dash_time=0.0
	drew_wake=false
	wind.hide()
	queue_redraw()

func begin_launch(point: Vector2) -> void:
	launch_path.assign([point])
	launch_time=LAUNCH_LIFETIME

func begin_dash(point: Vector2) -> void:
	dash_path.assign([point])
	dash_time=DASH_LIFETIME

func advance(delta: float) -> void:
	phase=fposmod(phase+delta,TAU)
	launch_time=maxf(0.0,launch_time-delta)
	dash_time=maxf(0.0,dash_time-delta)
	if launch_time==0.0: launch_path.clear()
	if dash_time==0.0: dash_path.clear()

func sample(point: Vector2, is_dashing: bool) -> void:
	if launch_time>0.0: append_point(launch_path,point,92)
	if is_dashing and dash_time>0.0: append_point(dash_path,point,32)

func append_point(path: Array[Vector2], point: Vector2, limit: int) -> void:
	if not path.is_empty():
		var distance := point.distance_to(path.back())
		if distance<TRACE_STEP: return
		if distance>TRACE_BREAK: path.clear() # A portal or catch/court jump leaves no connecting stroke.
	path.append(point)
	if path.size()>limit: path.pop_front()

func _process(_delta: float) -> void:
	var ball: CharacterBody2D=get_parent()
	var arena: Node2D=ball.arena
	visible=arena.active and not arena.skill_startup_active()
	if not visible: return
	var speed := ball.velocity.length()
	var intensity := smoothstep(555.0,925.0,speed)
	if ball.dash_time>0.0: intensity=maxf(intensity,0.8)
	wind.visible=intensity>0.0 and ball.freeze_time<=0.0 and ball.recovery_time<=0.0 and not ball.actors.is_empty() and ball.actors[0].visible
	if wind.visible:
		var lead: Vector2=ball.member_position(ball.actor_ids[0])-ball.position
		wind.position=lead+Vector2(0,5)-wind.pivot_offset
		wind.rotation=ball.velocity.angle()
		wind.material.set_shader_parameter("intensity",intensity)
		wind.material.set_shader_parameter("phase",phase)
	var has_wake := launch_path.size()>1 or dash_path.size()>1
	if has_wake or drew_wake: queue_redraw()
	drew_wake=has_wake

func _draw() -> void:
	var ball: CharacterBody2D=get_parent()
	if ball == null: return
	var origin := ball.position
	if launch_path.size()>1:
		var opacity := minf(1.0,launch_time/0.26)
		draw_flight_stroke(launch_path,origin,Vector2(0,-8),7.0,Color("1f93d1"),opacity*0.22)
		draw_flight_stroke(launch_path,origin,Vector2(0,-8),3.2,Color("47d1fc"),opacity*0.83)
	if dash_path.size()>1:
		var opacity := minf(1.0,dash_time/0.11)
		var direction: Vector2=dash_path.back()-dash_path[dash_path.size()-2]
		var side := direction.normalized().orthogonal()
		var lead_offset := Vector2(0,-13)
		var wake := dash_path.duplicate()
		var release_direction := dash_path[0].direction_to(dash_path[1])
		var exhaust_length := minf(dash_path.front().distance_to(origin)*0.72,39.0)
		wake.push_front(dash_path[0]-release_direction*exhaust_length)
		draw_flight_stroke(wake,origin,lead_offset,28.0,Color("5bd7ff"),opacity*0.35)
		draw_flight_stroke(wake,origin,lead_offset+side*9.5,9.0,Color("99edff"),opacity*0.76)
		draw_flight_stroke(wake,origin,lead_offset-side*6.0,13.0,Color("e0faff"),opacity*0.90)
		if dash_path.front().distance_to(origin)>24.0 and not ball.actors.is_empty():
			var sprite: AnimatedSprite2D=ball.actors[0]
			var frame := sprite.sprite_frames.get_frame_texture(sprite.animation,sprite.frame)
			var size := frame.get_size()*sprite.scale
			var ghost_position: Vector2=dash_path.front()-origin+sprite.offset*sprite.scale-release_direction*(exhaust_length*0.44)
			draw_texture_rect(frame,Rect2(ghost_position-size*0.5,size),false,Color(0.53,0.9,1,0.38*opacity))

func draw_flight_stroke(path: Array[Vector2], origin: Vector2, offset: Vector2, width: float, tint: Color, opacity: float) -> void:
	var distances:=PackedFloat32Array([0.0])
	var length:=0.0
	for index in range(1,path.size()):
		length+=path[index-1].distance_to(path[index])
		distances.append(length)
	if is_zero_approx(length): return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for index in path.size():
		points.append(path[index]-origin+offset)
		var progress := distances[index]/length
		colors.append(Color(tint,opacity*smoothstep(0.0,0.58,progress)))
	draw_polyline_colors(points,colors,width)
