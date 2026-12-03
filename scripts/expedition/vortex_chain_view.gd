extends Node2D
## Screen-space co-op skill history. Real time keeps the rail moving through a local cut-in.
const Art = preload("res://scripts/expedition/native_art.gd")
const Hud = preload("res://scripts/expedition/native_hud.gd")
const Portrait = preload("res://scripts/expedition/vortex_chain_portrait.gdshader")
const LAN = preload("res://scripts/expedition/vortex_lan.gd")
const REVEAL_MSEC := 72
const BURST_MSEC := 940
const ORIGINAL_ROWS := {4:[2,2], 5:[2,1,2], 6:[1,2,2,1], 7:[2,3,2], 8:[1,2,2,2,1], 9:[1,2,3,2,1]}
var pending: Array[Dictionary] = []
var badges: Array[Sprite2D] = []
var last_reveal := 0
var last_cast := 0
var burst_start := 0
var burst_count := 0
var burst_cells: Array[Vector2] = []
var captions := Node2D.new()

func _ready() -> void:
	name = "CoopSkillHistory"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(captions)
	captions.z_index = 2
	captions.draw.connect(_draw_captions)
	clear()

func clear() -> void:
	pending.clear()
	_remove_badges()
	burst_count = 0
	burst_cells.clear()
	last_reveal = 0
	hide()
	set_process(false)

func _remove_badges() -> void:
	for badge in badges:
		badge.hide()
		badge.queue_free()
	badges.clear()

func push(cast_info: Dictionary) -> void:
	if cast_info.count == 1 or burst_count > 0: clear()
	last_cast = Time.get_ticks_msec()
	# Beyond 27 the latest caster still takes the top position.
	pending.append(cast_info)
	show()
	set_process(true)
	if badges.is_empty(): _reveal_next(last_cast)

func _make_badge(cast_info: Dictionary) -> Sprite2D:
	var badge := Sprite2D.new()
	badge.texture = Art.texture("res://assets/portrait/faces/%s.png" % cast_info.hero)
	var ink := ShaderMaterial.new()
	ink.shader = Portrait
	ink.set_shader_parameter("hex_mask",Hud.texture("chain_hex"))
	badge.material = ink
	badge.set_meta("cast",cast_info)
	add_child(badge)
	return badge

func _reveal_next(now: int) -> void:
	last_reveal = now
	badges.push_front(_make_badge(pending.pop_front()))
	if badges.size() > 3:
		var oldest: Sprite2D = badges.pop_back()
		oldest.hide()
		oldest.queue_free()

func finish(history: Array[Dictionary]) -> void:
	if history.size() < 4:
		clear()
		return
	clear()
	burst_count = history.size()
	burst_start = Time.get_ticks_msec()
	burst_cells = _cells(burst_count)
	for entry in history: badges.append(_make_badge(entry))
	show()
	set_process(true)

func _cells(count: int) -> Array[Vector2]:
	var cells: Array[Vector2] = []
	if ORIGINAL_ROWS.has(count):
		var rows: Array = ORIGINAL_ROWS[count]
		for row in rows.size():
			for column in int(rows[row]):
				cells.append(Vector2(column-(float(rows[row])-1.0)*0.5,(row-(rows.size()-1)*0.5)*0.86))
	else:
		# Grow the original point-up honeycomb around its centre for 10–27 casts.
		for row in range(-3,4):
			for column in range(-3,4):
				cells.append(Vector2(column+row*0.5,row*0.86))
		cells.sort_custom(func(a: Vector2,b: Vector2):
			if is_equal_approx(a.length_squared(),b.length_squared()): return a.angle()<b.angle()
			return a.length_squared()<b.length_squared())
		cells.resize(count)
		cells.sort_custom(func(a: Vector2,b: Vector2): return a.x<b.x if a.y==b.y else a.y<b.y)
	return cells

func _place(badge: Sprite2D, center: Vector2, width: float, ring: float, charge: float, flash: float) -> void:
	badge.position = center
	badge.scale = Vector2(width,width*1.125)/badge.texture.get_size()
	badge.material.set_shader_parameter("active_ring",ring)
	badge.material.set_shader_parameter("charge",charge)
	badge.material.set_shader_parameter("flash",flash)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var screen_size := get_viewport_rect().size
	if burst_count > 0:
		var age := float(now-burst_start)/BURST_MSEC
		if age>=1.0:
			clear()
			return
		var widest := 0.0
		for cell in burst_cells: widest = maxf(widest,absf(cell.x))
		var span := minf(screen_size.x*0.23,screen_size.x*0.83/(widest*2.0+1.0))
		var settle := ease(clampf(age*5.0,0.0,1.0),0.30)
		for i in badges.size():
			var center := screen_size*Vector2(0.5,0.47)+burst_cells[i]*span*(1.24-settle*0.24)
			_place(badges[i],center,span*(0.8+0.2*settle),0,1.0,(1.0-settle)*0.65)
		modulate.a = clampf((1.0-age)*6.0,0.0,1.0)
	else:
		# Catch up after a burst of packets without throwing away the first casters.
		var cadence := mini(REVEAL_MSEC, maxi(1, 1200 / maxi(1,pending.size())))
		if not pending.is_empty() and now-last_reveal>=cadence: _reveal_next(now)
		var age := float(now-last_reveal)/1000.0
		var slide := ease(clampf(age/0.18,0.0,1.0),0.35)
		var charge := clampf(1.0-float(now-last_cast)/LAN.CHAIN_MSEC,0.0,1.0)
		var span := screen_size.x*0.21
		var right := screen_size.x-span*0.10
		var top := screen_size.y*0.21
		for i in badges.size():
			var small := span*0.51
			var width := lerpf(small,span,slide) if i==0 else (lerpf(span,small,slide) if i==1 else small)
			var y := top if i==0 else top+span*(0.92+0.70*(i-1))
			if i>0: y -= (1.0-slide)*span*(0.92 if i==1 else 0.7)
			_place(badges[i],Vector2(right-width*0.5,y),width,float(i==0),charge,(1.0-slide)*0.90 if i==0 else 0.0)
		modulate.a = 1.0
	queue_redraw()
	captions.queue_redraw()

func _draw() -> void:
	if burst_count == 0: return
	var view := get_viewport_rect().size
	var width := view.x*0.94
	var rect := Rect2(view*Vector2(0.5,0.47)-Vector2.ONE*width*0.5,Vector2.ONE*width)
	draw_texture_rect(Hud.texture("chain_flare"),rect,false,Color(1.0,0.91,0.59,0.69))

func _glyphs(count: int) -> Array[Texture2D]:
	var digits: Array[Texture2D] = []
	for digit in str(count):
		digits.append(Hud.texture(("chain_" if int(digit)>=4 else "combo/")+digit))
	return digits

func _number(count: int, at: Vector2, height: float) -> void:
	var glyphs := _glyphs(count)
	var w := 0.0
	for glyph in glyphs: w+=glyph.get_width()*height/glyph.get_height()
	at.x-=w
	for glyph in glyphs:
		var size := glyph.get_size()*height/glyph.get_height()
		captions.draw_texture_rect(glyph,Rect2(at,size),false)
		at.x+=size.x

func _draw_captions() -> void:
	if badges.is_empty(): return
	var screen_size := get_viewport_rect().size
	var word := Hud.texture("chain_label")
	if burst_count>0:
		var center := screen_size*Vector2(0.5,0.55)
		var height := screen_size.x*0.098
		var label_size := word.get_size()*height*0.59/word.get_height()
		var number_width := 0.0
		for digit in _glyphs(burst_count): number_width+=digit.get_width()*height/digit.get_height()
		var split := center.x+(number_width-label_size.x)*0.5
		_number(burst_count,Vector2(split,center.y-height*0.55),height)
		captions.draw_texture_rect(word,Rect2(Vector2(split+1,center.y-label_size.y*0.40),label_size),false)
		return
	for i in badges.size():
		var badge := badges[i]
		var count := int(badge.get_meta("cast").count)
		if count < 4: continue
		var width := badge.scale.x*badge.texture.get_width()
		_number(count,badge.position+Vector2(width*0.53,-width*0.57),width*(0.4 if i==0 else 0.39))
		if i==0:
			var size := word.get_size()*width*0.20/word.get_height()
			captions.draw_texture_rect(word,Rect2(badge.position+Vector2(-size.x*0.5,width*0.21),size),false)
