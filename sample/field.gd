extends Node2D
## Small playable field for the public source. Paddle contact, stroke and
## launch velocity use the production board implementation.
const Board = preload("res://scripts/expedition/prototype_board.gd")
const Art = preload("res://art/provider.gd")
const TARGET := Vector2(280, 162)
const START := Vector2(280, 350)
signal hit
var board := Board.new()
var ball := START
var motion := Vector2(175, -305)
var hp := 100.0
var trigger := [false, false]
var run := TrainingRun.new()
var player := AudioStreamPlayer.new()

class TrainingRun:
	var facilities := {"length":1.0, "force":1.0}
	func current_field() -> String: return ""

func _ready() -> void:
	add_child(board)
	board.setup(self)
	add_child(player)

func pf_charge() -> Dictionary:
	return {"stage":0,"progress":0.0}

func play_sound(key: String, volume: float) -> void:
	var sample := Art.sound(key)
	if sample == null: return
	player.stream = sample
	player.volume_db = volume
	player.play()

func _physics_process(dt: float) -> void:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) or bool(trigger[0])
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) or bool(trigger[1])
	board.advance(dt, left, right)
	motion.y += 455.0 * dt
	ball += motion * dt
	if ball.x < 130 or ball.x > 432:
		ball.x = clampf(ball.x, 130, 432)
		motion.x *= -1
	if ball.y < 63:
		ball.y = 63
		motion.y = absf(motion.y)
	var offset := ball - TARGET
	if hp > 0 and offset.length() <= 35 and motion.dot(offset) < 0:
		motion = motion.bounce(offset.normalized())
		hit.emit()
	for side in 2:
		var contact: Dictionary = board.contact(ball, 9.0, side)
		if contact.is_empty(): continue
		var normal: Vector2 = contact.normal
		if board.can_launch(side):
			board.consume_stroke(side)
			motion = board.launch_velocity(side, ball, motion, normal)
		elif motion.dot(normal) < 0:
			motion = motion.bounce(normal) * 0.82
		ball = contact.point
	if ball.y > 550:
		ball = START
		motion = Vector2(155, -378)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(119,52,323,475), Color("edf2f3"))
	draw_rect(Rect2(119,52,323,475), Color("8fa8af"), false, 2.0)
	if hp > 0:
		draw_circle(TARGET,25,Color("e8af58"),true,-1,true)
	draw_circle(ball,9,Color("244f63"),true,-1,true)
