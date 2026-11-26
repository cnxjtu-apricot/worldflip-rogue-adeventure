extends RefCounted
## Menus use the extra phone height. Battle and practice keep their authored
## 720x1280 composition inside the device safe area, with native outer trim.
static func frame(safe: Rect2, fixed: bool=false) -> Dictionary:
	var factor=minf(safe.size.x/720.0,safe.size.y/1280.0)
	var extent=Vector2(720,1280) if fixed else Vector2(720,safe.size.y/factor)
	return {"size":extent,"transform":Transform2D(0,Vector2.ONE*factor,0,safe.position+(safe.size-extent*factor)*0.5)}

static func safe_rect(viewport: Viewport, physical: Rect2=Rect2()) -> Rect2:
	var visible=viewport.get_visible_rect()
	if not physical.has_area(): return visible
	var inverse=viewport.get_screen_transform().affine_inverse()
	var safe=visible.intersection(Rect2(inverse*physical.position,physical.size*inverse.get_scale()))
	return safe if safe.has_area() else visible

static func apply(layer: CanvasLayer, screen: Control, fixed: bool=false, safe_override: Rect2=Rect2()) -> void:
	if not preload("res://scripts/portrait/touch_map.gd").mobile(): return
	var viewport=layer.get_viewport()
	var physical=Rect2()
	if OS.has_feature("android"):
		physical=Rect2(DisplayServer.get_display_safe_area())
	var safe=safe_rect(viewport,physical)
	# A caller can supply viewport-space insets for previewing a device profile.
	if safe_override.has_area(): safe=safe.intersection(safe_override)
	if not safe.has_area(): return
	var result=frame(safe,fixed)
	screen.size=result.size
	layer.transform=result.transform

static func full(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func cover(node: Control) -> void:
	if not preload("res://scripts/portrait/touch_map.gd").mobile(): return
	var owner=node.get_parent() as Control
	var resize=func():
		var factor=maxf(owner.size.x/720.0,owner.size.y/1280.0)
		node.scale=Vector2.ONE*factor
		node.position=(owner.size-Vector2(720,1280)*factor)*0.5
	owner.resized.connect(resize)
	node.tree_exiting.connect(func(): if owner.resized.is_connected(resize): owner.resized.disconnect(resize))
	resize.call()

static func vertical(node: Control, reference_height: float=1280, weight: float=1.0) -> void:
	var top=node.position.y-reference_height*weight
	var bottom=top+node.size.y
	node.anchor_top=weight; node.anchor_bottom=weight
	node.offset_top=top; node.offset_bottom=bottom

static func page(node: Control, expand: bool) -> void:
	if expand:
		full(node); node.offset_top=64; node.offset_bottom=-112
	else: vertical(node,1280,0.5)

static func field_transform(original: Transform2D, extent: Vector2, container_scale: float, protected_points: PackedVector2Array, arena_origin: Vector2, native_frame: Rect2) -> Transform2D:
	# Fit the camera rather than the physics bodies. Keep a left HUD gutter.
	var zoom=1.0
	var art=Rect2()
	if native_frame.has_area():
		art=Rect2(original*(native_frame.position+arena_origin),native_frame.size*original.get_scale())
		zoom=maxf(zoom,maxf(extent.x/art.size.x,extent.y/art.size.y))
	var offset=extent.x*0.5*(1-zoom)
	if not protected_points.is_empty():
		var minimum=INF; var maximum=-INF
		for point in protected_points:
			var x=(original*(point+arena_origin)).x
			minimum=minf(minimum,x); maximum=maxf(maximum,x)
		var left=70.0/container_scale
		var right=extent.x-16.0/container_scale
		zoom=minf(zoom,(right-left)/maxf(1.0,maximum-minimum))
		offset=clampf(extent.x*0.5*(1-zoom),left-zoom*minimum,right-zoom*maximum)
	var vertical=0.0
	if art.has_area():
		if art.size.y*zoom>=extent.y-0.01:
			vertical=clampf(0,extent.y-art.end.y*zoom,-art.position.y*zoom)
		else:
			# Preserve all playable walls even for unusually small artwork.
			vertical=(extent.y-art.size.y*zoom)*0.5-art.position.y*zoom
	return Transform2D(0,Vector2.ONE*zoom,0,Vector2(offset,vertical))*original

static func field(container: SubViewportContainer, owner: Control, viewport: SubViewport, protected_points: PackedVector2Array=PackedVector2Array(), arena_origin: Vector2=Vector2.ZERO, native_frame: Rect2=Rect2()) -> void:
	var original: Transform2D=viewport.get_meta("field_base_transform",viewport.canvas_transform)
	viewport.set_meta("field_base_transform",original)
	if container.has_meta("field_resize_callback"):
		var previous: Callable=container.get_meta("field_resize_callback")
		if owner.resized.is_connected(previous): owner.resized.disconnect(previous)
	var resize=func():
		# Screen length never changes the camera or the playable board. The
		# surrounding UI frame owns any space beyond the authored composition.
		var extent=Vector2(448,796)
		container.size=extent
		viewport.size=Vector2i(extent)
		viewport.canvas_transform=field_transform(original,extent,container.scale.x,protected_points,arena_origin,native_frame)
	owner.resized.connect(resize)
	if not container.has_meta("field_resize_callback"):
		container.tree_exiting.connect(func():
			var current: Callable=container.get_meta("field_resize_callback")
			if owner.resized.is_connected(current): owner.resized.disconnect(current))
	container.set_meta("field_resize_callback",resize)
	resize.call()

static func modal(node: Control, shade: Control) -> void:
	vertical(node,1280,0.5)
	var parent=node.get_parent() as Control
	var resize=func():
		shade.position=Vector2(0,-(parent.size.y-1280)*0.5)
		shade.size=parent.size
	parent.resized.connect(resize)
	# Disconnect when the short-lived modal closes, even if its parent persists.
	node.tree_exiting.connect(func(): if parent.resized.is_connected(resize): parent.resized.disconnect(resize))
	resize.call()
