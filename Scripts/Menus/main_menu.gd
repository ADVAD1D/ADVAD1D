extends Control

@export var scroll_speed: float = 20.0
@export var next_scene: PackedScene
@export var skin_selector_scene: PackedScene
@export var achievements_scene: PackedScene
@export var shop_scene: PackedScene

@onready var browser_support: bool = GameManager.browser_support
@onready var is_debug_text: bool = GameManager.is_debug_text

@onready var animated_background: AnimatedSprite2D = $Background
@onready var button_sound: AudioStreamPlayer = $ButtonSound
@onready var back_sound: AudioStreamPlayer = $BackSound

@onready var special_thanks_panel: Control = $SpecialThanksPanel

@onready var play_button: TextureButton = get_node_or_null("VBoxContainer/PlayButton")
@onready var play_mode_panel: Control = get_node_or_null("PlayModePanel")

# The "ANGELUS11 - 2027" credit (CreditsLabel) is a link to the developer's website:
# it lights up under the mouse (a lit copy of its LabelSettings) and a click opens the URL.
const WEBSITE_URL: String = "https://www.angelus11.dev/"
const WEBSITE_LIT_FILL: Color = Color(0.0, 0.6, 0.6)
const WEBSITE_LIT_OUTLINE: Color = Color(0.8, 1.0, 1.0)
const WEBSITE_LIT_GLOW: Color = Color(0.0, 1.0, 1.0, 0.5)

# Settings panel (gear button): the controls/FPS/shader/roll toggles live inside it
@onready var settings_button: TextureButton = get_node_or_null("SettingsButton")
@onready var settings_panel: Control = get_node_or_null("SettingsPanel")

@onready var relative_label: Label = $RelativeLabel
@onready var global_label: Label = $GlobalLabel

var is_scrolling: bool = true
var feedback_tween: Tween
var feedback_label_lifetime: float = 2.0
var _reset_save_popup: ResetSaveConfirmPopup = null

var original_positions = {}

func _ready() -> void:
	if has_node("UILayer/ColorRect"):
		var cr = get_node("UILayer/ColorRect")
		if GameManager.mobile_mode_active:
			cr.visible = GameManager.retro_shader_active
		else:
			cr.visible = true # On PC the ColorRect is always visible
			if cr.material is ShaderMaterial:
				ShaderManager.update_crt_shader_quality(cr.material)

	GameManager.can_pause = false
	GameManager.reset_speedrun()
	# Leaving a run for the menu discards its arena clear time
	AchievementManager.cancel_arena_run()
	# Same for an arcade run left from the pause menu (records and diamonds are saved)
	ArcadeManager.leave_arcade()

	global_label.visible = false
	relative_label.visible = false
	
	_setup_buttons()

	# Re-center on every platform: mobile mode expands the viewport beyond 520px wide,
	# so without this the menu stays glued to the left side of the screen
	_save_original_positions()
	get_tree().root.size_changed.connect(_on_window_resized)
	_on_window_resized()

func _save_original_positions() -> void:
	for child in get_children():
		if "position" in child:
			# Ignore full-screen modals
			if child == special_thanks_panel:
				continue
			original_positions[child] = child.position

func _on_window_resized() -> void:
	# The original menu is designed for 520x300 (Center = 260)
	var current_center_x = get_viewport().get_visible_rect().size.x / 2.0
	var offset_x = current_center_x - 260.0
	
	for child in original_positions.keys():
		if is_instance_valid(child):
			child.position.x = original_positions[child].x + offset_x
			
	if is_instance_valid(special_thanks_panel) and special_thanks_panel.has_node("CreditsTexture"):
		special_thanks_panel.get_node("CreditsTexture").position.x = 79.0 + offset_x
func _setup_buttons() -> void:
	# Autoconnect all audio hovers/focuses for any button inside this menu
	_connect_audio_to_buttons(self)
	
	# Connect specific functionalities manually, eliminating the need for 20+ variables
	# Pressing PLAY opens the NORMAL / ARCADE mode picker; ARCADE is locked in the Steam Demo.
	if is_instance_valid(play_button):
		play_button.pressed.connect(_on_play_button_pressed)

	if is_instance_valid(play_mode_panel):
		play_mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		play_mode_panel.get_node("NormalButton").pressed.connect(_start_normal_mode)
		_lock_arcade_button()

	if is_instance_valid(settings_button) and is_instance_valid(settings_panel):
		settings_button.toggled.connect(_set_settings_panel_open)
		settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	if has_node("VBoxContainer/QuitButton"):
		get_node("VBoxContainer/QuitButton").pressed.connect(func():
			if browser_support:
				get_tree().reload_current_scene()
			else:
				get_tree().quit()
		)

	_setup_main_buttons()

	# The settings panel (Scenes/UI/settings_panel.tscn) runs its own toggles; the menu
	# only opens/closes it and reacts to what concerns the menu
	if settings_panel is SettingsPanel:
		settings_panel.controls_changed.connect(show_feedback_label)
		# Close the settings panel first, or the click that follows would only close it
		settings_panel.special_thanks_requested.connect(func():
			_hide_settings_panel()
			special_thanks_panel.show()
		)
		settings_panel.reset_save_requested.connect(_open_reset_save_confirm)

	if has_node("AchievementsButton"):
		var achievements_btn = get_node("AchievementsButton")
		achievements_btn.visible = GameManager.achievements_enabled
		achievements_btn.pressed.connect(func(): SceneTransition.change_scene_to_packed(achievements_scene))

	if has_node("ShopButton"):
		var shop_btn = get_node("ShopButton")
		shop_btn.visible = GameManager.shop_enabled
		shop_btn.pressed.connect(func(): SceneTransition.change_scene_to_packed(shop_scene))

	if has_node("SkinSelectorButton"):
		get_node("SkinSelectorButton").pressed.connect(func(): SceneTransition.change_scene_to_packed(skin_selector_scene))
		
	_setup_website_label()

	if has_node("DiscordButton"):
		get_node("DiscordButton").pressed.connect(func(): OS.shell_open("https://discord.com/invite/ne3U8RS8bA"))
		
## CreditsLabel works as a link: hover lights it (brighter fill and outline, a cyan glow
## instead of the dark drop shadow) with the buttons' hover sound, a left click opens
## WEBSITE_URL. Labels ignore the mouse by default, so it's switched to STOP here.
func _setup_website_label() -> void:
	var label: Label = get_node_or_null("CreditsLabel")
	if label == null or label.label_settings == null:
		return
	var idle: LabelSettings = label.label_settings
	var lit: LabelSettings = idle.duplicate()
	lit.font_color = WEBSITE_LIT_FILL
	lit.outline_color = WEBSITE_LIT_OUTLINE
	lit.shadow_color = WEBSITE_LIT_GLOW
	lit.shadow_offset = Vector2.ZERO
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_entered.connect(func():
		label.label_settings = lit
		button_sound.play()
	)
	label.mouse_exited.connect(func(): label.label_settings = idle)
	label.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			OS.shell_open(WEBSITE_URL)
	)

func _on_play_button_pressed() -> void:
	if is_instance_valid(play_mode_panel):
		_set_play_mode_panel_open(not _is_play_mode_panel_open())
		return
	_start_normal_mode()


## Steam Demo: visually locks the Arcade button (dimmed + padlock) and explains it's full-game only.
func _lock_arcade_button() -> void:
	var arcade_btn: TextureButton = play_mode_panel.get_node_or_null("ArcadeButton") as TextureButton
	if arcade_btn == null:
		return
	arcade_btn.texture_hover = arcade_btn.texture_normal
	arcade_btn.texture_pressed = arcade_btn.texture_normal
	arcade_btn.modulate = Color(0.45, 0.52, 0.56, 0.9)
	arcade_btn.pressed.connect(_on_arcade_locked_pressed)
	var lock_tex: Texture2D = load("res://Assets/Sprites/Achievements/icon_lock.png") as Texture2D
	if lock_tex != null:
		var lock: TextureRect = TextureRect.new()
		lock.texture = lock_tex
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.position = Vector2(arcade_btn.size.x - 11.0, 2.0)
		lock.size = Vector2(9.0, 10.0)
		lock.modulate = Color(1.0, 0.85, 0.45, 1.0)
		arcade_btn.add_child(lock)


func _on_arcade_locked_pressed() -> void:
	back_sound.play()
	_show_banner_message(tr("ARCADE MODE IS ONLY AVAILABLE IN THE FULL GAME"))


func _start_normal_mode() -> void:
	GameManager.reset_game_state()
	SceneTransition.change_scene_to_packed(next_scene)

## PLAY and QUIT (Assets/Sprites/MainMenu/*.svg): hover and focus share the lit
## sprite, and hovering one focuses it, so only one button is ever lit, with the mouse or
## the keyboard. Not while a popup is open, so the hover doesn't pull focus out of it.
func _setup_main_buttons() -> void:
	for button_name in ["PlayButton", "QuitButton"]:
		var button: TextureButton = get_node_or_null("VBoxContainer/" + button_name)
		if button == null:
			continue
		button.mouse_entered.connect(func():
			if not _is_play_mode_panel_open() and not _is_settings_panel_open():
				button.grab_focus()
		)

func _set_play_mode_panel_open(open: bool) -> void:
	play_mode_panel.visible = open
	if open:
		_hide_settings_panel()
		# Focus lets keyboard/gamepad pick a mode (its focus sound is the open feedback)
		play_mode_panel.get_node("NormalButton").grab_focus()
	else:
		back_sound.play()
		if is_instance_valid(play_button):
			play_button.grab_focus()

func _is_play_mode_panel_open() -> bool:
	return is_instance_valid(play_mode_panel) and play_mode_panel.visible

func _set_settings_panel_open(open: bool) -> void:
	if open and settings_panel is SettingsPanel:
		settings_panel.sync_with_settings()
	settings_panel.visible = open
	settings_button.set_pressed_no_signal(open)
	back_sound.play()
	# Only one popup at a time
	if open and _is_play_mode_panel_open():
		play_mode_panel.visible = false

## Closes the settings panel without a sound (another popup is opening).
func _hide_settings_panel() -> void:
	if _is_settings_panel_open():
		settings_panel.visible = false
		settings_button.set_pressed_no_signal(false)

func _is_settings_panel_open() -> bool:
	return is_instance_valid(settings_panel) and settings_panel.visible

## True when a press lands on the popup or on the button that opens it.
func _is_on_popup(point: Vector2, popup: Control, opener: Control) -> bool:
	return popup.get_global_rect().has_point(point) or opener.get_global_rect().has_point(point)

func _connect_audio_to_buttons(node: Node) -> void:
	# The settings panel plays its own hover sound
	if node is SettingsPanel:
		return
	if node is BaseButton:
		if not node.mouse_entered.is_connected(button_sound.play):
			node.mouse_entered.connect(button_sound.play)
		if not node.focus_entered.is_connected(button_sound.play):
			node.focus_entered.connect(button_sound.play)
	for child in node.get_children():
		_connect_audio_to_buttons(child)

func _process(delta: float) -> void:
	if is_scrolling:
		animated_background.position.y -= scroll_speed * delta

func _input(event: InputEvent) -> void:
	if is_instance_valid(_reset_save_popup):
		return
	# A click/touch outside an open popup (mode picker, settings) only closes it
	if _is_press(event):
		var point: Vector2 = event.position
		if _is_play_mode_panel_open() \
				and not _is_on_popup(point, play_mode_panel, play_button):
			_set_play_mode_panel_open(false)
			get_viewport().set_input_as_handled()
			return
		if _is_settings_panel_open() and not _is_on_popup(point, settings_panel, settings_button):
			_set_settings_panel_open(false)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("pause"):
		if _is_play_mode_panel_open():
			_set_play_mode_panel_open(false)
			return
		if _is_settings_panel_open():
			_set_settings_panel_open(false)
			return
		back_sound.play()
		if special_thanks_panel.visible:
			special_thanks_panel.hide()
		else:	
			if browser_support == true:
				get_tree().reload_current_scene()
			else:
				get_tree().quit()

func _is_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	# Touch is also emulated as mouse on desktop; real touch only matters on mobile
	return event is InputEventScreenTouch and event.pressed

func show_feedback_label(is_relative: bool):
	if feedback_tween:
		feedback_tween.kill()
		
	global_label.visible = false
	relative_label.visible = false
	
	var target_label = relative_label if is_relative else global_label
	target_label.visible = true
	target_label.modulate.a = 1.0
	
	feedback_tween = create_tween()
	feedback_tween.tween_interval(feedback_label_lifetime)
	feedback_tween.tween_property(target_label, "modulate:a", 0.0, 0.5)


func _open_reset_save_confirm() -> void:
	if is_instance_valid(_reset_save_popup):
		return
	_hide_settings_panel()
	var popup := ResetSaveConfirmPopup.new()
	_reset_save_popup = popup
	var ui_layer: Node = get_node_or_null("UILayer")
	var crt_rect: Node = ui_layer.get_node_or_null("ColorRect") if ui_layer else null
	if ui_layer != null:
		ui_layer.add_child(popup)
		if crt_rect != null:
			ui_layer.move_child(popup, crt_rect.get_index())
	else:
		add_child(popup)
	popup.finished.connect(_on_reset_save_confirm_finished)


func _on_reset_save_confirm_finished(did_confirm: bool) -> void:
	_reset_save_popup = null
	if not did_confirm:
		return
	GameManager.reset_save_progress()
	_show_reset_feedback()


func _show_reset_feedback() -> void:
	_show_banner_message(tr("SAVE DATA DELETED"))


func _show_banner_message(msg: String) -> void:
	var ui_layer: Node = get_node_or_null("UILayer")
	var crt_rect: Node = ui_layer.get_node_or_null("ColorRect") if ui_layer else null
	var banner := Label.new()
	banner.text = msg
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	banner.offset_top = -34.0
	banner.offset_bottom = -12.0
	if is_instance_valid(global_label) and global_label.label_settings != null:
		banner.label_settings = global_label.label_settings
	if ui_layer != null:
		ui_layer.add_child(banner)
		if crt_rect != null:
			ui_layer.move_child(banner, crt_rect.get_index())
	else:
		add_child(banner)
	var tween: Tween = banner.create_tween()
	tween.tween_interval(feedback_label_lifetime)
	tween.tween_property(banner, "modulate:a", 0.0, 0.5)
	tween.tween_callback(banner.queue_free)

func _on_scroll_timer_timeout() -> void:
	is_scrolling = false

func _log_message(message):
	if is_debug_text == true:
		var final_string = ""
		if typeof(message) == TYPE_ARRAY:
			for arg in message:
				final_string += str(arg) + " "
			final_string = final_string.strip_edges()
		else:
			final_string = str(message)
		print_rich("[color=yellow][DEV LOG][/color] " + final_string)
