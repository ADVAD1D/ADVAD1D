extends Sprite2D
## Wave layer over an arena background (Shaders/background_waves.gdshader). Put it as a
## child of the background Sprite2D: it draws the same texture at the same place, so the
## shader can find the background's empty areas, and it follows the background's
## grayscale_amount (arena won, time slow) every frame. It also feeds the shader its clock:
## it only advances while this node processes, so the waves stop when the game is paused
## (and slow down with the time slow powerup, like everything else).
##
## Only the texture rows the shader can draw on (its `min_texture_y` down) are drawn: this
## layer is a second background, lit by every light like the first, so the full copy cost
## ~2.9 ms of GPU per frame at 1080p on a Ryzen laptop iGPU (arena 2), most of the GPU time
## the arena needs to fit at the low clock the GPU sits at after a menu or a scene change.
## Above that row the shaders draw nothing, so the picture is the same.

var _background: Sprite2D
var _time: float = 0.0


func _ready() -> void:
	_background = get_parent() as Sprite2D
	if _background == null:
		push_warning("BackgroundWaves needs a Sprite2D parent")
		set_process(false)
		return
	texture = _background.texture
	centered = _background.centered
	offset = _background.offset
	_draw_only_effect_rows()


## Crops the sprite to the rows from the shader's min_texture_y down, in the same place.
func _draw_only_effect_rows() -> void:
	var own: ShaderMaterial = material as ShaderMaterial
	if own == null or texture == null:
		return
	var min_y: Variant = own.get_shader_parameter("min_texture_y")
	if min_y == null:
		return
	var size: Vector2 = texture.get_size()
	var top: float = clampf(floorf(float(min_y)), 0.0, size.y)
	if top <= 0.0:
		return
	region_enabled = true
	region_rect = Rect2(0.0, top, size.x, size.y - top)
	# A region is drawn where the whole texture's top was (or around the centre): move it
	# down to its rows' place (UV keeps the texture's own coordinates)
	offset.y += top / 2.0 if centered else top


func _process(delta: float) -> void:
	var own: ShaderMaterial = material as ShaderMaterial
	if own == null:
		return
	_time += delta
	own.set_shader_parameter("time", _time)
	var source: ShaderMaterial = _background.material as ShaderMaterial
	if source:
		var amount: Variant = source.get_shader_parameter("grayscale_amount")
		if amount != null:
			own.set_shader_parameter("grayscale_amount", amount)
