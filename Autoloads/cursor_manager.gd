extends Node
## Replaces the system mouse cursor with a small pixel-art arrow in the game's colours.
## It's a hardware cursor (Input.set_custom_mouse_cursor): no rendering cost and it works on
## web too. Since a hardware cursor isn't scaled with the 520x300 game, the arrow is scaled
## by the same whole factor as the game's pixels and rebuilt when the window is resized.
## While the left button is held it lights up. Not used on phones (touch, no cursor).
## To change the drawing, edit ARROW: one character per pixel, see COLORS.
## While playing (an arena or a tutorial, main mode or arcade) the cursor is hidden; it comes
## back while the game is paused (pause menu) and in every other scene. While playing in the
## player's mouse mode (player.gd), it's a crosshair (CROSSHAIR) confined to the window instead.

## Scenes where the cursor hides: main.gd (every arena) and tutorial.gd join it.
const GAMEPLAY_GROUP: StringName = &"gameplay_scenes"

const ARROW: Array[String] = [
	"O........",
	"OO.......",
	"OLO......",
	"OLCO.....",
	"OLCCO....",
	"OLCCCO...",
	"OLCCCCO..",
	"OLCCCCCO.",
	"OLCCOOOOO",
	"OLOOCDO..",
	"OO..OCDO.",
	".....OCO.",
	".....OO..",
]
## Mouse mode crosshair, same palette; its hotspot is the middle pixel.
const CROSSHAIR: Array[String] = [
	"......OOO......",
	"......OCO......",
	"......OCO......",
	"......OCO......",
	"......OOO......",
	"...............",
	"OOOOO.OOO.OOOOO",
	"OCCCO.OLO.OCCCO",
	"OOOOO.OOO.OOOOO",
	"...............",
	"......OOO......",
	"......OCO......",
	"......OCO......",
	"......OCO......",
	"......OOO......",
]
## Outline, light edge, cyan fill, shade (same palette as the shop and menu UI).
const COLORS: Dictionary = {
	"O": Color("0d1414"),
	"L": Color("a2ffff"),
	"C": Color("04daff"),
	"D": Color("03708a"),
}
## While clicking: the fill lights up.
const PRESSED_COLORS: Dictionary = {
	"O": Color("0d1414"),
	"L": Color("ffffff"),
	"C": Color("a2ffff"),
	"D": Color("04daff"),
}
const BASE_SIZE: Vector2 = Vector2(520, 300)
## Keeps the cursor a sensible size on huge windows (the system limit is 256 px).
const MAX_SCALE: int = 4

## The player is in mouse mode: player.gd sets it every physics tick and clears it when the
## ship dies or leaves the scene.
var aim_cursor_active: bool = false

var _normal: ImageTexture
var _pressed: ImageTexture
var _crosshair: ImageTexture
var _crosshair_pressed: ImageTexture
var _scale: int = 0
var _is_pressed: bool = false
var _showing_crosshair: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _is_touch_device():
		set_process_input(false)
		set_process(false)
		return
	get_tree().root.size_changed.connect(_rebuild)
	_rebuild()


func _process(_delta: float) -> void:
	var playing: bool = _is_playing()
	var crosshair: bool = playing and aim_cursor_active
	var mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
	if crosshair:
		# Mouse mode flies the ship with the cursor: it stays inside the window, so a click
		# never lands outside the game (browsers can't confine it)
		if not OS.has_feature("web"):
			mode = Input.MOUSE_MODE_CONFINED
	elif playing:
		mode = Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode
	if crosshair != _showing_crosshair:
		_showing_crosshair = crosshair
		_apply()


## In a gameplay scene and not paused. Mobile mode forced on desktop keeps the cursor: its
## touch buttons are pressed with the mouse there.
func _is_playing() -> bool:
	if GameManager.mobile_mode_active or get_tree().paused:
		return false
	var scene: Node = get_tree().current_scene
	return scene != null and scene.is_in_group(GAMEPLAY_GROUP)


func _input(event: InputEvent) -> void:
	# On single-threaded Web exports, Input.set_custom_mouse_cursor() synchronously PNG-encodes
	# and Base64-updates the DOM cursor on every click, stalling the main thread and cutting out
	# Web Stream audio. Keep the static pixel arrow on Web without click-swapping.
	if OS.has_feature("web"):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed != _is_pressed:
			_is_pressed = event.pressed
			_apply()


## Rebuilds the arrow when the window changes size, so its pixels match the game's.
func _rebuild() -> void:
	var window: Vector2 = Vector2(get_tree().root.size)
	var factor: float = minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y)
	var new_scale: int = clampi(int(factor), 1, MAX_SCALE)
	if new_scale == _scale:
		return
	_scale = new_scale
	_normal = _make_texture(ARROW, COLORS)
	_pressed = _make_texture(ARROW, PRESSED_COLORS)
	_crosshair = _make_texture(CROSSHAIR, COLORS)
	_crosshair_pressed = _make_texture(CROSSHAIR, PRESSED_COLORS)
	_apply()


func _apply() -> void:
	if _normal == null:
		return
	if _showing_crosshair:
		# Hotspot in the middle of the crosshair's centre pixel
		var middle: Vector2 = (Vector2(CROSSHAIR[0].length(), CROSSHAIR.size()) * 0.5 * _scale).floor()
		Input.set_custom_mouse_cursor(_crosshair_pressed if _is_pressed else _crosshair,
				Input.CURSOR_ARROW, middle)
		return
	# Hotspot (0, 0): the arrow's tip is its top-left pixel
	Input.set_custom_mouse_cursor(_pressed if _is_pressed else _normal)


func _make_texture(art: Array[String], colors: Dictionary) -> ImageTexture:
	var width: int = art[0].length()
	var image: Image = Image.create(width, art.size(), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in art.size():
		for x in width:
			var key: String = art[y][x]
			if colors.has(key):
				image.set_pixel(x, y, colors[key])
	image.resize(width * _scale, art.size() * _scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)


func _is_touch_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") \
			or OS.has_feature("web_ios")
