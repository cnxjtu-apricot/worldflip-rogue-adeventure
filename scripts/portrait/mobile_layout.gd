extends RefCounted
## Width stays 720. Extra phone height becomes layout space, never nonuniform
## sprite/physics scale. UI anchors and field cameras own their extra space.
static func frame(safe: Rect2) -> Dictionary:
	var factor=minf(safe.size.x/720.0,safe.size.y/1280.0)
	return {"size":Vector2(720,safe.size.y/factor),"transform":Transform2D(0,Vector2.ONE*factor,0,safe.position+Vector2((safe.size.x-720*factor)*0.5,0))}

static func apply(layer: CanvasLayer, screen: Control) -> void:
	if not preload("res://scripts/portrait/touch_controls.gd").mobile(): return
	var viewport=layer.get_viewport()
	var safe=viewport.get_visible_rect()
	if OS.has_feature("android"):
		var physical=Rect2(DisplayServer.get_display_safe_area())
		if physical.size.x>0 and physical.size.y>0:
			var inverse=viewport.get_screen_transform().affine_inverse()
			safe=safe.intersection(Rect2(inverse*physical.position,physical.size*inverse.get_scale()))
	if safe.size.x<=0 or safe.size.y<=0: return
	var result=frame(safe)
	screen.size=result.size
	layer.transform=result.transform

static func full(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func cover(node: Control) -> void:
	if not preload("res://scripts/portrait/touch_controls.gd").mobile(): return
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
		full(node); node.offset_top=96; node.offset_bottom=-112
	else: vertical(node,1280,0.5)

static func field(container: SubViewportContainer, owner: Control, viewport: SubViewport) -> void:
	var original=viewport.canvas_transform
	var resize=func():
		var height=796+ceili(maxf(0,owner.size.y-1280)/container.scale.y)
		container.size=Vector2(448,height)
		viewport.size=Vector2i(448,height)
		# User PPT: fill the phone with a uniform camera zoom, cropping the sides.
		# No extra input panel and no stretching of art or physics bodies.
		var zoom=float(height)/796.0
		viewport.canvas_transform=Transform2D(0,Vector2.ONE*zoom,0,Vector2(224*(1-zoom),0))*original
	owner.resized.connect(resize)
	container.tree_exiting.connect(func(): if owner.resized.is_connected(resize): owner.resized.disconnect(resize))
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
