extends CanvasLayer
## Passive animation in viewport coordinates. It never consumes the input event.

const DISPLAY_WIDTH := 90.0
const MAX_MARKS := 16

var frames: SpriteFrames

func _ready() -> void:
	layer = 1100
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	if frames == null or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		play_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		play_at(event.position)

func play_at(point: Vector2) -> void:
	if not frames.has_animation("tap") or frames.get_frame_count("tap") == 0:
		return
	if get_child_count() >= MAX_MARKS:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var mark := Sprite2D.new()
	mark.position = point
	mark.texture = frames.get_frame_texture("tap", 0)
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mark.scale = Vector2.ONE * (DISPLAY_WIDTH / maxf(1.0, mark.texture.get_width()))
	add_child(mark)
	var player := mark.create_tween().set_ignore_time_scale(true)
	var fps := maxf(1.0, frames.get_animation_speed("tap"))
	for index in frames.get_frame_count("tap"):
		if index > 0:
			player.tween_callback(mark.set_texture.bind(frames.get_frame_texture("tap", index)))
		player.tween_interval(frames.get_frame_duration("tap", index) / fps)
	player.tween_callback(mark.queue_free)
