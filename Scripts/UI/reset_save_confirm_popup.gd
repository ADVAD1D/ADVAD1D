class_name ResetSaveConfirmPopup
extends Control
## Confirmation modal shown when the player presses the trash (reset save) button in SettingsPanel.
## Matches ADVAD's dark terminal + cyan pixel aesthetic, defaults focus to CANCEL to prevent
## accidental wipes, and emits finished(true) only when the user explicitly confirms DELETE.

signal finished(did_confirm: bool)

const PIXEL_FONT: FontFile = preload("res://Assets/Fonts/Kenney Pixel.ttf")
const BLIP_SOUND: AudioStream = preload(
	"res://Assets/Audio/344297__musiclegends__blip_select46.wav"
)
const CONFIRM_SOUND: AudioStream = preload(
	"res://Assets/Audio/610282__brickdeveloper171__activate-2.wav"
)
const BG_BLACK := Color(0.0, 0.02, 0.03, 0.98)
const INK_CYAN := Color(0.169, 1.0, 1.0, 1.0)
const INK_DIM := Color(0.169, 1.0, 1.0, 0.6)
const INK_DANGER := Color(1.0, 0.25, 0.3, 1.0)

var _closing: bool = false
var _cancel_button: Button
var _delete_button: Button
var _blip_player: AudioStreamPlayer
var _confirm_player: AudioStreamPlayer


func _ready() -> void:
	_fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_audio()
	_build_ui()
	modulate.a = 0.0
	var fade_in: Tween = create_tween()
	fade_in.tween_property(self, "modulate:a", 1.0, 0.18)
	await fade_in.finished
	if is_instance_valid(_cancel_button) and not _closing:
		_cancel_button.grab_focus()


func _fill_rect(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BOTH


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close(false)


func _build_audio() -> void:
	_blip_player = AudioStreamPlayer.new()
	_blip_player.stream = BLIP_SOUND
	_blip_player.volume_db = -8.0
	_blip_player.bus = &"SFX"
	add_child(_blip_player)

	_confirm_player = AudioStreamPlayer.new()
	_confirm_player.stream = CONFIRM_SOUND
	_confirm_player.volume_db = -6.0
	_confirm_player.bus = &"SFX"
	add_child(_confirm_player)


func _build_ui() -> void:
	var dim := ColorRect.new()
	_fill_rect(dim)
	dim.color = Color(0.0, 0.0, 0.0, 0.68)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	_fill_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(290.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_box(BG_BLACK, INK_CYAN, 1, 14, 10))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = tr("DELETE SAVE DATA?")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_settings := LabelSettings.new()
	title_settings.font = PIXEL_FONT
	title_settings.font_size = 16
	title_settings.font_color = Color(0.0, 0.0, 0.0, 1.0)
	title_settings.outline_size = 2
	title_settings.outline_color = INK_CYAN
	title_settings.shadow_size = 4
	title_settings.shadow_color = Color(INK_CYAN, 0.35)
	title_settings.shadow_offset = Vector2.ZERO
	title.label_settings = title_settings
	vbox.add_child(title)

	var message := Label.new()
	message.text = tr(
		"This will erase your progress, records, diamonds, shop items, achievements and pilot name.\nSettings will be kept. Are you sure?"
	)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(262.0, 0.0)
	var msg_settings := LabelSettings.new()
	msg_settings.font = PIXEL_FONT
	msg_settings.font_size = 15
	msg_settings.font_color = INK_CYAN
	message.label_settings = msg_settings
	vbox.add_child(message)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	vbox.add_child(buttons)

	_cancel_button = _make_button(tr("CANCEL"), INK_CYAN, INK_DIM)
	_cancel_button.pressed.connect(func(): _close(false))
	buttons.add_child(_cancel_button)

	_delete_button = _make_button(tr("DELETE"), INK_DANGER, INK_DANGER)
	_delete_button.pressed.connect(func(): _close(true))
	buttons.add_child(_delete_button)


func _make_button(label_text: String, accent: Color, normal_border: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(92.0, 22.0)
	btn.add_theme_font_override("font", PIXEL_FONT)
	btn.add_theme_font_size_override("font_size", 16)
	var black := Color(0.0, 0.0, 0.0, 1.0)
	btn.add_theme_color_override("font_color", accent)
	btn.add_theme_color_override("font_hover_color", black)
	btn.add_theme_color_override("font_focus_color", black)
	btn.add_theme_color_override("font_pressed_color", black)
	btn.add_theme_stylebox_override("normal", _make_box(black, normal_border, 1, 8, 2))
	btn.add_theme_stylebox_override("hover", _make_box(accent, accent, 1, 8, 2))
	btn.add_theme_stylebox_override("focus", _make_box(accent, accent, 1, 8, 2))
	btn.add_theme_stylebox_override("pressed", _make_box(accent, accent, 1, 8, 2))
	btn.mouse_entered.connect(_play_blip)
	return btn


func _make_box(
	bg: Color,
	border: Color,
	border_w: int,
	pad_x: int,
	pad_y: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_w)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


func _play_blip() -> void:
	if is_instance_valid(_blip_player):
		_blip_player.pitch_scale = 1.2
		_blip_player.play()


func _close(did_confirm: bool) -> void:
	if _closing:
		return
	_closing = true
	_cancel_button.disabled = true
	_delete_button.disabled = true
	if is_instance_valid(_confirm_player):
		_confirm_player.play()
	var fade_out: Tween = create_tween()
	fade_out.tween_property(self, "modulate:a", 0.0, 0.18)
	await fade_out.finished
	finished.emit(did_confirm)
	queue_free()
