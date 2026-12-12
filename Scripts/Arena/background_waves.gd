extends Sprite2D
## Wave layer over an arena background (Shaders/background_waves.gdshader). Put it as a
## child of the background Sprite2D: it draws the same texture at the same place, so the
## shader can find the background's empty areas, and it follows the background's
## grayscale_amount (arena won, time slow) and phase-change glitch (burst, burst_seed)
## every frame. It also feeds the shader its clock:
## it only advances while this node processes, so the waves stop when the game is paused
## (and slow down with the time slow powerup, like everything else).
##
## Only the texture rows the shader can draw on (its `min_texture_y` down) are drawn: this
## layer is a second background, lit by every light like the first, so the full copy cost
## ~2.9 ms of GPU per frame at 1080p on a Ryzen laptop iGPU (arena 2), most of the GPU time
## the arena needs to fit at the low clock the GPU sits at after a menu or a scene change.
## Above that row the shaders draw nothing, so the picture is the same.
##
## Low-cost path (mobile_mode_active, web, force_web_mode): the shader no longer runs per
## screen pixel every frame. It paints the effect rows at the texture's own resolution
## (arena2.png: 400x320 texels) into a small SubViewport, only low_cost_fps times per
## second, and this sprite just shows that picture unlit (no light passes over it). The
## waves are pixel art in texture pixels, so the picture is the same, only steppier.

## Shader parameters copied from the background every frame.
const COPIED_PARAMS: Array[StringName] = [&"grayscale_amount", &"burst", &"burst_seed"]

## Times per second the cached picture is repainted on the low-cost path.
@export var low_cost_fps: float = 15.0

var _background: Sprite2D
var _time: float = 0.0
## The material that runs the shader (moved into the SubViewport on the low-cost path).
var _effect_material: ShaderMaterial
## Low-cost path only: where the shader paints the effect rows, and the repaint countdown.
var _cache_viewport: SubViewport
var _refresh_left: float = 0.0


func _ready() -> void:
	_background = get_parent() as Sprite2D
	if _background == null:
		push_warning("BackgroundWaves needs a Sprite2D parent")
		set_process(false)
		return
	texture = _background.texture
	centered = _background.centered
	offset = _background.offset
	_effect_material = material as ShaderMaterial
	if _use_low_cost_path():
		_setup_cached_effect()
	else:
		_draw_only_effect_rows()


## Phones and web: the cached picture instead of the live full-resolution shader.
func _use_low_cost_path() -> bool:
	return GameManager.mobile_mode_active or OS.has_feature("web") \
			or GameManager.force_web_mode


## First texture row the shader can draw on (0 = the whole texture).
func _effect_top() -> float:
	if _effect_material == null or texture == null:
		return 0.0
	var min_y: Variant = _effect_material.get_shader_parameter("min_texture_y")
	if min_y == null:
		return 0.0
	return clampf(floorf(float(min_y)), 0.0, texture.get_size().y)


## Crops the sprite to the rows from the shader's min_texture_y down, in the same place.
func _draw_only_effect_rows() -> void:
	var top: float = _effect_top()
	if top <= 0.0:
		return
	var size: Vector2 = texture.get_size()
	region_enabled = true
	region_rect = Rect2(0.0, top, size.x, size.y - top)
	# A region is drawn where the whole texture's top was (or around the centre): move it
	# down to its rows' place (UV keeps the texture's own coordinates)
	offset.y += top / 2.0 if centered else top


## Low-cost path: a SubViewport the size of the effect rows (in texels) holds a sprite with
## the shader; this sprite shows its texture, unlit, where the rows are.
func _setup_cached_effect() -> void:
	if _effect_material == null or texture == null:
		_draw_only_effect_rows()
		return
	var size: Vector2 = texture.get_size()
	var top: float = _effect_top()
	var rows: Vector2i = Vector2i(int(size.x), int(size.y - top))
	if rows.x <= 0 or rows.y <= 0:
		return

	_cache_viewport = SubViewport.new()
	_cache_viewport.size = rows
	_cache_viewport.transparent_bg = true
	_cache_viewport.disable_3d = true
	_cache_viewport.gui_disable_input = true
	_cache_viewport.canvas_item_default_texture_filter = \
			Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_cache_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cache_viewport)

	# Same texture rows, same UVs (a region keeps the whole texture's UVs), at 1 texel = 1 px
	var painter: Sprite2D = Sprite2D.new()
	painter.texture = texture
	painter.centered = false
	painter.region_enabled = true
	painter.region_rect = Rect2(0.0, top, size.x, rows.y)
	painter.material = _effect_material
	_cache_viewport.add_child(painter)

	# No light passes on this layer (the background under it is still lit)
	var unlit: CanvasItemMaterial = CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	texture = _cache_viewport.get_texture()
	region_enabled = false
	offset.y += top / 2.0 if centered else top


func _process(delta: float) -> void:
	if _effect_material == null:
		return
	_time += delta
	if _cache_viewport == null:
		_apply_params()
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = 1.0 / maxf(low_cost_fps, 1.0)
	_apply_params()
	_cache_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## The clock, plus the background's grayscale_amount and phase-change glitch
## (Shaders/phase_glitch.gdshaderinc), so this layer slides with the background.
func _apply_params() -> void:
	_effect_material.set_shader_parameter("time", _time)
	var source: ShaderMaterial = _background.material as ShaderMaterial
	if source == null:
		return
	for param: StringName in COPIED_PARAMS:
		var value: Variant = source.get_shader_parameter(param)
		if value != null:
			_effect_material.set_shader_parameter(param, value)
