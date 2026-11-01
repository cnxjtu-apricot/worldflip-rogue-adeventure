extends RefCounted
## Fit the entire 720x1280 UI inside the visible safe area, uniformly. The arena
## lives in its own unscaled physics viewport; this only changes presentation.
static func fit(safe: Rect2) -> Transform2D:
	var scale_factor=minf(safe.size.x/720.0,safe.size.y/1280.0)
	return Transform2D(0,Vector2.ONE*scale_factor,0,safe.position+(safe.size-Vector2(720,1280)*scale_factor)*0.5)

static func apply(layer: CanvasLayer) -> void:
	if not OS.has_feature("android"): return
	var viewport=layer.get_viewport()
	var screen_safe=Rect2(DisplayServer.get_display_safe_area())
	if screen_safe.size.x<=0 or screen_safe.size.y<=0: return
	var transform=viewport.get_screen_transform().affine_inverse()
	var safe=Rect2(transform*screen_safe.position,screen_safe.size*transform.get_scale())
	safe=safe.intersection(Rect2(0,0,720,1280))
	if safe.size.x>0 and safe.size.y>0: layer.transform=fit(safe)
