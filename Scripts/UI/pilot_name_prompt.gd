class_name PilotNamePrompt
extends Control
## First-run pilot name dialog shown upon entering Abduction.tscn when GameManager.player_name
## is still empty. Matches the abduction feed's pure black + celeste/blue terminal palette and
## saves directly to GameManager.player_name + GameManager.save_data().

signal completed(pilot_name: String)

const PIXEL_FONT: FontFile = preload("res://Assets/Fonts/Kenney Pixel.ttf")
const BLIP_SOUND: AudioStream = preload(
	"res://Assets/Audio/344297__musiclegends__blip_select46.wav"
)
const CONFIRM_SOUND: AudioStream = preload(
	"res://Assets/Audio/610282__brickdeveloper171__activate-2.wav"
)
const MAX_NAME_LENGTH: int = 12
const BG_BLACK := Color(0.0, 0.0, 0.0, 1.0)
const INK_BLUE := Color(0.169, 1.0, 1.0, 1.0)
const INK_DIM := Color(0.169, 1.0, 1.0, 0.55)
const INK_SUBTLE := Color(0.169, 1.0, 1.0, 0.35)

var _closing: bool = false
var _name_input: LineEdit
var _hint_label: Label
var _confirm_button: Button
var _skip_button: Button
var _blip_player: AudioStreamPlayer
var _confirm_player: AudioStreamPlayer


func _ready() -> void:
	_fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_audio()
	_build_ui()
	get_viewport().size_changed.connect(_sync_to_viewport)
	_sync_to_viewport()
	modulate.a = 0.0
	var fade_in: Tween = create_tween()
	fade_in.tween_property(self, "modulate:a", 1.0, 0.25)
	await fade_in.finished
	if is_instance_valid(_name_input) and not _closing:
		_name_input.grab_focus()


func _sync_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _fill_rect(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BOTH


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_finish_prompt("")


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
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	_fill_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(280.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_box(BG_BLACK, INK_BLUE, 1, 14, 10))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = tr("SUBJECT IDENTIFICATION")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_settings := LabelSettings.new()
	title_settings.font = PIXEL_FONT
	title_settings.font_size = 16
	title_settings.font_color = BG_BLACK
	title_settings.outline_size = 2
	title_settings.outline_color = INK_BLUE
	title_settings.shadow_size = 4
	title_settings.shadow_color = Color(INK_BLUE, 0.35)
	title_settings.shadow_offset = Vector2.ZERO
	title.label_settings = title_settings
	vbox.add_child(title)

	var question := Label.new()
	question.text = tr("What is your name, soldier?")
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var q_settings := LabelSettings.new()
	q_settings.font = PIXEL_FONT
	q_settings.font_size = 16
	q_settings.font_color = INK_BLUE
	question.label_settings = q_settings
	vbox.add_child(question)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = tr("Enter your name...")
	_name_input.max_length = MAX_NAME_LENGTH
	_name_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_input.custom_minimum_size = Vector2(220.0, 26.0)
	_name_input.caret_blink = true
	_name_input.add_theme_font_override("font", PIXEL_FONT)
	_name_input.add_theme_font_size_override("font_size", 18)
	_name_input.add_theme_color_override("font_color", INK_BLUE)
	_name_input.add_theme_color_override("font_placeholder_color", INK_SUBTLE)
	_name_input.add_theme_color_override("caret_color", INK_BLUE)
	_name_input.add_theme_color_override("selection_color", Color(INK_BLUE, 0.3))
	_name_input.add_theme_stylebox_override("normal", _make_box(BG_BLACK, INK_DIM, 1, 6, 3))
	_name_input.add_theme_stylebox_override("focus", _make_box(BG_BLACK, INK_BLUE, 1, 6, 3))
	_name_input.text_submitted.connect(_on_submitted)
	vbox.add_child(_name_input)

	_hint_label = Label.new()
	_hint_label.text = ""
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.visible = false
	var h_settings := LabelSettings.new()
	h_settings.font = PIXEL_FONT
	h_settings.font_size = 12
	h_settings.font_color = INK_BLUE
	_hint_label.label_settings = h_settings
	vbox.add_child(_hint_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	vbox.add_child(buttons)

	_confirm_button = _make_button(tr("CONFIRM"), true)
	_confirm_button.pressed.connect(func(): _on_submitted(_name_input.text))
	buttons.add_child(_confirm_button)

	_skip_button = _make_button(tr("SKIP"), false)
	_skip_button.pressed.connect(func(): _finish_prompt(""))
	buttons.add_child(_skip_button)


func _make_button(label_text: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(88.0, 22.0)
	btn.add_theme_font_override("font", PIXEL_FONT)
	btn.add_theme_font_size_override("font_size", 16)
	var border: Color = INK_BLUE if primary else INK_DIM
	var fg: Color = INK_BLUE if primary else INK_DIM
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", BG_BLACK)
	btn.add_theme_color_override("font_focus_color", BG_BLACK)
	btn.add_theme_color_override("font_pressed_color", BG_BLACK)
	btn.add_theme_stylebox_override("normal", _make_box(BG_BLACK, border, 1, 8, 2))
	btn.add_theme_stylebox_override("hover", _make_box(INK_BLUE, INK_BLUE, 1, 8, 2))
	btn.add_theme_stylebox_override("focus", _make_box(INK_BLUE, INK_BLUE, 1, 8, 2))
	btn.add_theme_stylebox_override("pressed", _make_box(INK_BLUE, INK_BLUE, 1, 8, 2))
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


func _on_submitted(raw_text: String) -> void:
	if _closing:
		return
	var final_name: String = raw_text.strip_edges()
	if final_name.is_empty():
		_hint_label.text = tr("ENTER A NAME OR PRESS SKIP")
		_hint_label.visible = true
		_play_blip()
		_name_input.grab_focus()
		return
	GameManager.player_name = final_name
	GameManager.save_data()
	_finish_prompt(final_name)


func _finish_prompt(saved_name: String) -> void:
	if _closing:
		return
	_closing = true
	_name_input.editable = false
	_confirm_button.disabled = true
	_skip_button.disabled = true
	if is_instance_valid(_confirm_player):
		_confirm_player.play()
	var fade_out: Tween = create_tween()
	fade_out.tween_property(self, "modulate:a", 0.0, 0.25)
	await fade_out.finished
	completed.emit(saved_name)
	queue_free()
