extends CanvasLayer
## Passive animation in viewport coordinates. It never consumes the input event.

const DISPLAY_WIDTH := 270.0
const MAX_MARKS := 16
const FRAME_DURATION_SCALE := 1.25
const RING_DURATION := 0.40
const RING_INITIAL_DIAMETER := 22.5
const RING_FINAL_DIAMETER := 153.75

var frames: SpriteFrames
var ring_quarter: Texture2D

func _ready() -> void:
	layer = 1100
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		play_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		play_at(event.position)

func play_at(point: Vector2) -> void:
	if frames == null or not frames.has_animation("tap") or frames.get_frame_count("tap") == 0:
		return
	if get_child_count() >= MAX_MARKS:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var mark := Node2D.new()
	mark.position = point
	add_child(mark)
	if ring_quarter != null:
		_play_ring(mark)

	var burst := Sprite2D.new()
	burst.texture = frames.get_frame_texture("tap", 0)
	burst.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	burst.scale = Vector2.ONE * (DISPLAY_WIDTH / maxf(1.0, burst.texture.get_width()))
	mark.add_child(burst)
	var player := mark.create_tween().set_ignore_time_scale(true)
	var fps := maxf(1.0, frames.get_animation_speed("tap"))
	for index in frames.get_frame_count("tap"):
		if index > 0:
			player.tween_callback(burst.set_texture.bind(frames.get_frame_texture("tap", index)))
		player.tween_interval(frames.get_frame_duration("tap", index) * FRAME_DURATION_SCALE / fps)
	player.tween_callback(mark.queue_free)

func _play_ring(mark: Node2D) -> void:
	var ring := Node2D.new()
	var quarter_size := ring_quarter.get_size()
	for index in 4:
		var quarter := Sprite2D.new()
		quarter.texture = ring_quarter
		quarter.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		quarter.rotation = index * PI * 0.5
		quarter.offset = -quarter_size * 0.5
		ring.add_child(quarter)
	mark.add_child(ring)
	_update_ring(0.0, ring, quarter_size.x * 2.0)
	var player := ring.create_tween().set_ignore_time_scale(true)
	player.tween_method(_update_ring.bind(ring, quarter_size.x * 2.0), 0.0, 1.0, RING_DURATION)
	player.tween_callback(ring.queue_free)

func _update_ring(progress: float, ring: Node2D, texture_diameter: float) -> void:
	var diameter := lerpf(RING_INITIAL_DIAMETER, RING_FINAL_DIAMETER, ease(progress, 0.5))
	ring.scale = Vector2.ONE * (diameter / texture_diameter)
	var appear := smoothstep(0.0, 0.14, progress)
	var fade := 1.0 - smoothstep(0.23, 0.94, progress)
	ring.modulate = Color(0.87, 0.98, 1.0, 0.84 * appear * fade)
