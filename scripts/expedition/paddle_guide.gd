extends Node2D

const REACH := 180.0
var beam := Line2D.new()
var halo := Line2D.new()
var contact := ContactSpark.new()

func _ready() -> void:
	configure_line(halo,9.0,[Color("7be9ff2b"),Color("a7eeff60"),Color("8cd7ff30"),Color("8cd7ff00")])
	configure_line(beam,2.6,[Color("e3fcff8a"),Color("f2ffff"),Color("ceecffc2"),Color("ceecff00")])
	contact.z_index=2 # The beam is behind the paddle, the marker above its surface.
	add_child(contact)
	hide()

func configure_line(line: Line2D, width: float, colors: Array[Color]) -> void:
	line.width=width
	line.gradient=Gradient.new()
	line.gradient.offsets=PackedFloat32Array([0.0,0.17,0.55,1.0])
	line.gradient.colors=PackedColorArray(colors)
	add_child(line)

func show_aim(aim: Dictionary, ball_center: Vector2) -> void:
	visible=not aim.is_empty()
	if not visible: return
	var direction: Vector2=aim.start_velocity.normalized()
	var start := ball_center+direction*8.0
	var end := ball_center+direction*REACH
	var points := PackedVector2Array([start,start.lerp(end,0.17),start.lerp(end,0.55),end])
	beam.points=points
	halo.points=points
	contact.position=(aim.marker as Vector2).round()

class ContactSpark extends Node2D:
	func _draw() -> void:
		draw_rect(Rect2(-3,-1,6,2),Color("eaffff"))
		draw_rect(Rect2(-1,-5,2,4),Color("f7ffff"))
		draw_rect(Rect2(-1,1,2,6),Color("c1eeff"))
		draw_rect(Rect2(-5,-1,2,2),Color("ade5ff8c"))
		draw_rect(Rect2(3,-1,2,2),Color("ade5ff8c"))
