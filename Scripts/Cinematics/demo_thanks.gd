extends Control
## Steam Demo completion screen shown after beating Arena 1.
## Uses an explicit fixed 520x300 Board layout (same pattern as shop/achievements) so large
## textures like discordpixelicon.png (1024x1024) can never expand containers off-screen.

const DISCORD_URL: String = "https://discord.com/invite/ne3U8RS8bA"
const MAIN_MENU_PATH: String = "res://Scenes/main_menu.tscn"
const LOGO_TEX: Texture2D = preload("res://Assets/Sprites/ADVADLOGODEF.png")
const DISCORD_ICON: Texture2D = preload("res://Assets/Sprites/discordpixelicon.png")
const BLIP_SOUND: AudioStream = preload("res://Assets/Audio/344297__musiclegends__blip_select46.wav")
const SELECT_SOUND: AudioStream = preload("res://Assets/Audio/610282__brickdeveloper171__activate-2.wav")

const BASE_SIZE: Vector2 = Vector2(520.0, 300.0)
const COL_BG: Color = Color(0.012, 0.032, 0.048, 1.0)
const COL_PANEL: Color = Color(0.018, 0.055, 0.075, 0.98)
const COL_CYAN: Color = Color("04daff")
const COL_CYAN_LIGHT: Color = Color("a2ffff")
const COL_TEXT: Color = Color(0.82, 0.98, 1.0, 1.0)
const COL_DISCORD: Color = Color(0.38, 0.48, 1.0, 1.0)
const COL_DISCORD_BG: Color = Color(0.08, 0.11, 0.28, 0.98)

var _hover_sound: AudioStreamPlayer
var _select_sound: AudioStreamPlayer
var _bg: ColorRect
var _board: Control
var _menu_button: Button
var _leaving: bool = false


func _ready() -> void:
	GameManager.clear_all_time_scale_requests()
	GameManager.can_pause = false
	GameManager.reset_speedrun()
	AchievementManager.cancel_arena_run()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_build_audio()
	_build_ui()
	_fit_to_viewport()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit_to_viewport):
		vp.size_changed.connect(_fit_to_viewport)

	if is_instance_valid(_menu_button):
		_menu_button.grab_focus()


func _fit_to_viewport() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	position = Vector2.ZERO
	size = vp_size
	if is_instance_valid(_bg):
		_bg.position = Vector2.ZERO
		_bg.size = vp_size
	if is_instance_valid(_board):
		_board.position = Vector2(
			roundf((vp_size.x - BASE_SIZE.x) * 0.5),
			roundf((vp_size.y - BASE_SIZE.y) * 0.5)
		)


func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_to_menu()


func _build_audio() -> void:
	_hover_sound = AudioStreamPlayer.new()
	_hover_sound.stream = BLIP_SOUND
	_hover_sound.pitch_scale = 0.55
	_hover_sound.bus = &"SFX"
	add_child(_hover_sound)

	_select_sound = AudioStreamPlayer.new()
	_select_sound.stream = SELECT_SOUND
	_select_sound.bus = &"SFX"
	add_child(_select_sound)


func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.color = COL_BG
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_board = Control.new()
	_board.name = "Board"
	_board.size = BASE_SIZE
	_board.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_board)

	# Fixed-size framed panel (never auto-expands past 440x236)
	var panel: Panel = Panel.new()
	panel.position = Vector2(40.0, 32.0)
	panel.size = Vector2(440.0, 236.0)
	panel.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_CYAN, 2, 3))
	_board.add_child(panel)

	# ADVAD logo banner
	var logo: TextureRect = TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2(157.0, 12.0)
	logo.size = Vector2(126.0, 36.0)
	logo.texture = LOGO_TEX
	panel.add_child(logo)

	# Title
	var title: Label = _make_label(tr("DEMO COMPLETE!"), 22, COL_CYAN_LIGHT)
	title.position = Vector2(16.0, 52.0)
	title.size = Vector2(408.0, 26.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(title)

	# Divider
	var div: ColorRect = ColorRect.new()
	div.position = Vector2(28.0, 82.0)
	div.size = Vector2(384.0, 2.0)
	div.color = Color(0.016, 0.855, 1.0, 0.5)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(div)

	# Body text
	var body: Label = _make_label(
		tr("THANKS FOR PLAYING THE ADVAD DEMO!\n\nTHE FULL GAME IS STILL IN DEVELOPMENT.\nJOIN OUR DISCORD TO FOLLOW UPDATES AND NEWS!"),
		15,
		COL_TEXT
	)
	body.position = Vector2(22.0, 92.0)
	body.size = Vector2(396.0, 88.0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(body)

	# Discord button (with explicit 18x18 icon child instead of Button.icon on 1024x1024 art)
	var discord_btn: Button = Button.new()
	discord_btn.position = Vector2(60.0, 190.0)
	discord_btn.size = Vector2(156.0, 30.0)
	discord_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(discord_btn, COL_DISCORD_BG, COL_DISCORD, Color.WHITE, 14)
	discord_btn.mouse_entered.connect(_hover_sound.play)
	discord_btn.focus_entered.connect(_hover_sound.play)
	discord_btn.pressed.connect(func():
		_select_sound.play()
		OS.shell_open(DISCORD_URL)
	)
	panel.add_child(discord_btn)

	var d_icon: TextureRect = TextureRect.new()
	d_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	d_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	d_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	d_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_icon.position = Vector2(12.0, 6.0)
	d_icon.size = Vector2(18.0, 18.0)
	d_icon.texture = DISCORD_ICON
	discord_btn.add_child(d_icon)

	var d_lbl: Label = _make_label(tr("JOIN DISCORD!"), 14, Color.WHITE)
	d_lbl.position = Vector2(34.0, 0.0)
	d_lbl.size = Vector2(114.0, 30.0)
	d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	discord_btn.add_child(d_lbl)

	# Main menu button
	_menu_button = Button.new()
	_menu_button.text = tr("MAIN MENU")
	_menu_button.position = Vector2(232.0, 190.0)
	_menu_button.size = Vector2(148.0, 30.0)
	_menu_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_menu_button, COL_PANEL, COL_CYAN, COL_CYAN_LIGHT, 14)
	_menu_button.mouse_entered.connect(_hover_sound.play)
	_menu_button.focus_entered.connect(_hover_sound.play)
	_menu_button.pressed.connect(_go_to_menu)
	panel.add_child(_menu_button)


func _go_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	_select_sound.play()
	SceneTransition.change_scene_to_file(MAIN_MENU_PATH)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", FontManager.PIXEL_FONT)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_box(bg: Color, border: Color, border_width: int, corner_radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(corner_radius)
	box.anti_aliasing = false
	return box


func _style_button(btn: Button, bg: Color, border: Color, text_col: Color, font_size: int) -> void:
	btn.add_theme_font_override("font", FontManager.PIXEL_FONT)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)

	var normal: StyleBoxFlat = _make_box(bg, border, 1, 2)
	var hover: StyleBoxFlat = _make_box(bg.lightened(0.22), COL_CYAN_LIGHT, 1, 2)
	var pressed: StyleBoxFlat = _make_box(border.darkened(0.35), Color.WHITE, 1, 2)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
