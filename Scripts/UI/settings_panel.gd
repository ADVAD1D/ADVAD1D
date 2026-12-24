class_name SettingsPanel
extends NinePatchRect
## The settings panel (Scenes/UI/settings_panel.tscn), shared by the main menu (gear
## button) and the pause menu: controls, FPS, full screen, retro shader / shader
## optimization, CRT roll and speedrun toggles, credits, special thanks, language, the mouse
## controls toggle (4th row, PC only), music and SFX volume rows.
## Every toggle writes GameManager and calls GameManager.apply_settings() (saves and emits
## settings_changed) so open
## scenes can react (the HUD's FPS label); CRT changes are applied to every CRT shader of
## the current scene through ShaderManager.refresh_current_scene().
## Opening and closing it is up to the scene that holds it.

## Relative/global controls toggled (the main menu shows a hint label).
signal controls_changed(is_relative: bool)
## The special thanks button was pressed (the main menu opens its panel).
signal special_thanks_requested
## The credits button was pressed (the main menu opens the credits roll).
signal credits_requested
## The trash/reset-save button was pressed (the main menu opens the confirmation modal).
signal reset_save_requested
## The KEYS button was pressed (main menu / pause menu opens the InputMap remap modal).
signal key_remap_requested

## Played when the mouse enters a button.
@export var hover_sound: AudioStream
## Played on every toggle.
@export var toggle_sound: AudioStream
## Shows the special thanks button (the pause menu has nowhere to open it).
@export var show_special_thanks: bool = true
## Shows the credits button (hidden in the pause menu: it would leave the run).
@export var show_credits: bool = true
## Shows the reset-save trash button (hidden in the pause menu so a live run isn't wiped).
@export var show_reset_save: bool = true
## The speedrun timer only starts with a run, so mid-run (pause menu) the toggle is locked.
@export var allow_speedrun_toggle: bool = true

var _hover_player: AudioStreamPlayer
var _toggle_player: AudioStreamPlayer

@onready var controls_button: TextureButton = $ControlsButton
@onready var fps_button: TextureButton = $FPSButton
@onready var retro_button: TextureButton = $RetroShaderButton
@onready var roll_button: TextureButton = $RollButton
@onready var fullscreen_button: TextureButton = $FullScreenButton
@onready var speedrun_button: TextureButton = $SpeedrunButton
@onready var special_thanks_button: TextureButton = $SpecialThanksButton
@onready var credits_button: TextureButton = get_node_or_null("CreditsButton")
## Shows the current language (EN / ES); a press switches to the other one.
@onready var language_button: TextureButton = get_node_or_null("LanguageButton")
## Mouse mode (GameManager.mouse_controls_enabled): the ship follows the cursor instead of
## the movement keys, left click = Shoot and right click = dash (player.gd). Locked and
## dimmed in mobile mode.
@onready var mouse_button: TextureButton = get_node_or_null("MouseButton")
@onready var phase_break_button: TextureButton = get_node_or_null("PhaseBreakButton")
@onready var reset_save_button: TextureButton = get_node_or_null("ResetSaveButton")
@onready var key_remap_button: Button = get_node_or_null("KeyRemapButton")

## language -> [normal, hover] textures of the language button.
const LANGUAGE_TEXTURES: Dictionary = {
	"en": [preload("res://Assets/Sprites/Settings/language_en.png"),
			preload("res://Assets/Sprites/Settings/language_en_hover.png")],
	"es": [preload("res://Assets/Sprites/Settings/language_es.png"),
			preload("res://Assets/Sprites/Settings/language_es_hover.png")],
	"ja": [preload("res://Assets/Sprites/Settings/language_ja.png"),
			preload("res://Assets/Sprites/Settings/language_ja_hover.png")],
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hover_player = _make_player(hover_sound, 0.5)
	_toggle_player = _make_player(toggle_sound, 1.0)
	_connect_hover_sounds(self)
	sync_with_settings()

	controls_button.pressed.connect(_play_toggle)
	controls_button.toggled.connect(func(on: bool):
		GameManager.relative_control_active = on
		_save()
		controls_changed.emit(on)
	)

	fps_button.pressed.connect(_play_toggle)
	fps_button.toggled.connect(func(on: bool):
		GameManager.show_fps = on
		_save()
	)

	fullscreen_button.toggled.connect(func(on: bool):
		if on:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	)

	speedrun_button.toggled.connect(func(on: bool):
		GameManager.speedrun_mode_active = on
		_play_toggle()
		_save()
	)

	# Mobile: the button turns the retro (CRT) shader on/off. PC: it is the "optimize
	# shaders" toggle (lighter CRT, which never rolls)
	retro_button.pressed.connect(_play_toggle)
	retro_button.toggled.connect(func(on: bool):
		if GameManager.mobile_mode_active:
			GameManager.retro_shader_active = on
		else:
			GameManager.pc_optimize_shaders = on
		_save()
		ShaderManager.refresh_current_scene()
		_update_roll_button()
	)

	# Pressed = roll off (like the shader button: pressed = lighter effects)
	roll_button.pressed.connect(_play_toggle)
	roll_button.toggled.connect(func(on: bool):
		GameManager.crt_roll_enabled = not on
		_save()
		ShaderManager.refresh_current_scene()
	)

	special_thanks_button.visible = show_special_thanks
	special_thanks_button.pressed.connect(special_thanks_requested.emit)

	if credits_button:
		credits_button.visible = show_credits
		credits_button.pressed.connect(func():
			_play_toggle()
			credits_requested.emit()
		)

	if reset_save_button:
		reset_save_button.visible = show_reset_save
		reset_save_button.pressed.connect(func():
			_play_toggle()
			reset_save_requested.emit()
		)

	if mouse_button:
		mouse_button.pressed.connect(_play_toggle)
		mouse_button.toggled.connect(func(on: bool):
			GameManager.mouse_controls_enabled = on
			_save()
		)

	if phase_break_button:
		phase_break_button.tooltip_text = tr("ARCADE PHASE BREAK")
		phase_break_button.pressed.connect(_play_toggle)
		phase_break_button.toggled.connect(func(on: bool):
			GameManager.arcade_phase_break_enabled = on
			_save()
		)

	if language_button:
		language_button.pressed.connect(func():
			_play_toggle()
			var idx: int = GameManager.LANGUAGES.find(GameManager.language)
			var next_lang: String = GameManager.LANGUAGES[(idx + 1) % GameManager.LANGUAGES.size()]
			GameManager.set_language(next_lang)
			_update_language_button()
			if key_remap_button:
				key_remap_button.text = tr("KEYS")
		)

	if key_remap_button:
		key_remap_button.pressed.connect(func():
			_play_toggle()
			key_remap_requested.emit()
		)


## Puts every toggle in line with GameManager (without firing their signals). Called on
## ready and every time the panel opens, since another scene may have changed something.
func sync_with_settings() -> void:
	controls_button.set_pressed_no_signal(GameManager.relative_control_active)
	fps_button.set_pressed_no_signal(GameManager.show_fps)
	fullscreen_button.set_pressed_no_signal(
			DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	speedrun_button.set_pressed_no_signal(GameManager.speedrun_mode_active)
	speedrun_button.disabled = not allow_speedrun_toggle
	speedrun_button.modulate.a = 1.0 if allow_speedrun_toggle else 0.4
	if GameManager.mobile_mode_active:
		retro_button.set_pressed_no_signal(GameManager.retro_shader_active)
	else:
		retro_button.set_pressed_no_signal(GameManager.pc_optimize_shaders)
	roll_button.set_pressed_no_signal(not GameManager.crt_roll_enabled)
	_update_roll_button()
	_update_language_button()
	if mouse_button:
		mouse_button.set_pressed_no_signal(GameManager.mouse_controls_enabled)
		# No mouse in mobile mode (forced on desktop its touch buttons take the clicks)
		mouse_button.disabled = GameManager.mobile_mode_active
		mouse_button.modulate.a = 0.4 if GameManager.mobile_mode_active else 1.0
	if phase_break_button:
		phase_break_button.set_pressed_no_signal(GameManager.arcade_phase_break_enabled)
		phase_break_button.tooltip_text = tr("ARCADE PHASE BREAK")
	if key_remap_button:
		key_remap_button.text = tr("KEYS")


func _update_language_button() -> void:
	if language_button == null:
		return
	var textures: Array = LANGUAGE_TEXTURES.get(GameManager.language, LANGUAGE_TEXTURES["en"])
	language_button.texture_normal = textures[0]
	language_button.texture_hover = textures[1]
	language_button.texture_pressed = textures[1]


## Disabled (dimmed) where the CRT never rolls anyway: mobile, web and optimized shaders.
func _update_roll_button() -> void:
	roll_button.disabled = not ShaderManager.is_roll_supported()


func _save() -> void:
	GameManager.apply_settings()


func _play_toggle() -> void:
	if _toggle_player:
		_toggle_player.play()


func _make_player(stream: AudioStream, pitch: float) -> AudioStreamPlayer:
	if stream == null:
		return null
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.pitch_scale = pitch
	player.max_polyphony = 4
	player.bus = &"SFX"
	add_child(player)
	return player


func _connect_hover_sounds(node: Node) -> void:
	if node is BaseButton and _hover_player:
		node.mouse_entered.connect(_hover_player.play)
	for child in node.get_children():
		_connect_hover_sounds(child)
