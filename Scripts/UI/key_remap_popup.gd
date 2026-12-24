class_name KeyRemapPopup
extends Control
## Native InputMap key-remapping modal opened from SettingsPanel (Main Menu & Pause Menu).
## Lists all gameplay actions with their live InputMap bindings. Clicking any action opens a
## dedicated capture box that waits for the next keyboard key or gamepad button and registers
## it directly into Godot's InputMap via InputRemapper.

signal closed

const PIXEL_FONT: FontFile = preload("res://Assets/Fonts/Kenney Pixel.ttf")
const BLIP_SOUND: AudioStream = preload(
	"res://Assets/Audio/344297__musiclegends__blip_select46.wav"
)
const CONFIRM_SOUND: AudioStream = preload(
	"res://Assets/Audio/610282__brickdeveloper171__activate-2.wav"
)

const BG_BLACK := Color(0.0, 0.02, 0.03, 0.98)
const BG_ROW := Color(0.0, 0.06, 0.08, 0.96)
const BG_LISTEN := Color(0.0, 0.035, 0.05, 0.99)
const INK_CYAN := Color(0.169, 1.0, 1.0, 1.0)
const INK_LIGHT := Color(0.75, 1.0, 1.0, 1.0)
const INK_DIM := Color(0.169, 1.0, 1.0, 0.55)
const INK_WARN := Color(1.0, 0.82, 0.32, 1.0)

const PANEL_SIZE := Vector2(316.0, 256.0)
const CAPTURE_SIZE := Vector2(236.0, 88.0)

var _closing: bool = false
var _listening_action: StringName = &""
var _pulse_time: float = 0.0

var _dim: ColorRect
var _panel: Panel
var _capture_overlay: ColorRect
var _capture_box: Panel
var _capture_action_label: Label
var _capture_prompt_label: Label
var _action_buttons: Dictionary = {} # StringName -> Button
var _close_button: Button
var _reset_button: Button
var _blip_player: AudioStreamPlayer
var _confirm_player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	GameManager.input_remap_open = true

	_build_audio()
	_build_ui()
	_fit_to_viewport()
	_refresh_labels()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit_to_viewport):
		vp.size_changed.connect(_fit_to_viewport)

	modulate.a = 0.0
	var fade_in: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) \
			.set_ignore_time_scale(true)
	fade_in.tween_property(self, "modulate:a", 1.0, 0.14)
	await fade_in.finished
	if is_instance_valid(_close_button) and not _closing:
		_close_button.grab_focus()


func _exit_tree() -> void:
	GameManager.input_remap_open = false


func _fit_to_viewport() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	position = Vector2.ZERO
	size = vp_size
	if is_instance_valid(_dim):
		_dim.position = Vector2.ZERO
		_dim.size = vp_size
	if is_instance_valid(_panel):
		_panel.position = ((vp_size - PANEL_SIZE) * 0.5).round()
		_panel.size = PANEL_SIZE
	if is_instance_valid(_capture_overlay):
		_capture_overlay.position = Vector2.ZERO
		_capture_overlay.size = vp_size
	if is_instance_valid(_capture_box):
		_capture_box.position = ((vp_size - CAPTURE_SIZE) * 0.5).round()
		_capture_box.size = CAPTURE_SIZE


func _process(delta: float) -> void:
	if _listening_action == &"" or not is_instance_valid(_capture_prompt_label):
		return
	_pulse_time += delta
	_capture_prompt_label.modulate.a = 0.65 + 0.35 * sin(_pulse_time * 7.0)


func _input(event: InputEvent) -> void:
	if _closing:
		return

	# While the capture box is active, consume ALL input so nothing leaks to menus or game.
	if _listening_action != &"":
		if event is InputEventKey:
			var key_ev: InputEventKey = event as InputEventKey
			if not key_ev.pressed or key_ev.echo:
				get_viewport().set_input_as_handled()
				return
			get_viewport().set_input_as_handled()
			if key_ev.keycode == KEY_ESCAPE or key_ev.physical_keycode == KEY_ESCAPE:
				_cancel_listening()
				return
			_commit_rebind(key_ev)
			return

		if event is InputEventJoypadButton:
			var joy_ev: InputEventJoypadButton = event as InputEventJoypadButton
			if not joy_ev.pressed:
				get_viewport().set_input_as_handled()
				return
			get_viewport().set_input_as_handled()
			_commit_rebind(joy_ev)
			return

		if event is InputEventMouseButton:
			# Clicking outside the capture box cancels listening cleanly.
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT \
					and is_instance_valid(_capture_box) \
					and not _capture_box.get_global_rect().has_point(mb.position):
				get_viewport().set_input_as_handled()
				_cancel_listening()
				return
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _build_audio() -> void:
	_blip_player = AudioStreamPlayer.new()
	_blip_player.stream = BLIP_SOUND
	_blip_player.volume_db = -8.0
	_blip_player.max_polyphony = 4
	_blip_player.bus = &"SFX"
	add_child(_blip_player)

	_confirm_player = AudioStreamPlayer.new()
	_confirm_player.stream = CONFIRM_SOUND
	_confirm_player.volume_db = -6.0
	_confirm_player.max_polyphony = 4
	_confirm_player.bus = &"SFX"
	add_child(_confirm_player)


func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.72)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_panel = Panel.new()
	_panel.size = PANEL_SIZE
	_panel.add_theme_stylebox_override("panel", _make_box(BG_BLACK, INK_CYAN, 1, 0, 0))
	add_child(_panel)

	# Header
	var title: Label = Label.new()
	title.text = tr("KEYBINDS")
	title.position = Vector2(12.0, 6.0)
	title.size = Vector2(PANEL_SIZE.x - 24.0, 20.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_settings := LabelSettings.new()
	title_settings.font = PIXEL_FONT
	title_settings.font_size = 18
	title_settings.font_color = Color(0.0, 0.0, 0.0, 1.0)
	title_settings.outline_size = 2
	title_settings.outline_color = INK_CYAN
	title_settings.shadow_size = 4
	title_settings.shadow_color = Color(INK_CYAN, 0.35)
	title_settings.shadow_offset = Vector2.ZERO
	title.label_settings = title_settings
	_panel.add_child(title)

	var divider := ColorRect.new()
	divider.position = Vector2(14.0, 28.0)
	divider.size = Vector2(PANEL_SIZE.x - 28.0, 1.0)
	divider.color = Color(INK_CYAN, 0.45)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(divider)

	# 7 remappable action rows
	var row_y: float = 34.0
	var row_step: float = 23.0
	for entry: Dictionary in InputRemapper.ACTIONS:
		var action: StringName = entry["action"]
		var action_label_text: String = tr(String(entry["label"]))

		var row_bg := ColorRect.new()
		row_bg.position = Vector2(14.0, row_y)
		row_bg.size = Vector2(PANEL_SIZE.x - 28.0, 19.0)
		row_bg.color = BG_ROW
		row_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(row_bg)

		var lbl := Label.new()
		lbl.text = action_label_text
		lbl.position = Vector2(22.0, row_y + 1.0)
		lbl.size = Vector2(132.0, 17.0)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", PIXEL_FONT)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", INK_LIGHT)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(lbl)

		var key_btn: Button = _make_button("---", INK_CYAN, INK_DIM, Vector2(136.0, 19.0), 13, 0)
		key_btn.position = Vector2(PANEL_SIZE.x - 152.0, row_y)
		key_btn.size = Vector2(136.0, 19.0)
		key_btn.pressed.connect(_start_listening.bind(action, String(entry["label"])))
		_panel.add_child(key_btn)
		_action_buttons[action] = key_btn

		row_y += row_step

	var bottom_divider := ColorRect.new()
	bottom_divider.position = Vector2(14.0, 204.0)
	bottom_divider.size = Vector2(PANEL_SIZE.x - 28.0, 1.0)
	bottom_divider.color = Color(INK_CYAN, 0.3)
	bottom_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(bottom_divider)

	# Bottom bar: RESET + CLOSE with comfortable padding above the bottom border
	_reset_button = _make_button(tr("RESET"), INK_WARN, INK_WARN, Vector2(104.0, 24.0), 15, 2)
	_reset_button.position = Vector2(44.0, 215.0)
	_reset_button.size = Vector2(104.0, 24.0)
	_reset_button.pressed.connect(_on_reset_pressed)
	_panel.add_child(_reset_button)

	_close_button = _make_button(tr("CLOSE"), INK_CYAN, INK_DIM, Vector2(104.0, 24.0), 15, 2)
	_close_button.position = Vector2(PANEL_SIZE.x - 148.0, 215.0)
	_close_button.size = Vector2(104.0, 24.0)
	_close_button.pressed.connect(_close)
	_panel.add_child(_close_button)

	# Dedicated "Press any key..." capture modal overlay (hidden until an action is clicked)
	_capture_overlay = ColorRect.new()
	_capture_overlay.color = Color(0.0, 0.0, 0.0, 0.65)
	_capture_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_capture_overlay.visible = false
	add_child(_capture_overlay)

	_capture_box = Panel.new()
	_capture_box.size = CAPTURE_SIZE
	_capture_box.add_theme_stylebox_override("panel", _make_box(BG_LISTEN, INK_CYAN, 2, 0, 0))
	_capture_overlay.add_child(_capture_box)

	_capture_action_label = Label.new()
	_capture_action_label.position = Vector2(10.0, 10.0)
	_capture_action_label.size = Vector2(CAPTURE_SIZE.x - 20.0, 20.0)
	_capture_action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_action_label.add_theme_font_override("font", PIXEL_FONT)
	_capture_action_label.add_theme_font_size_override("font_size", 16)
	_capture_action_label.add_theme_color_override("font_color", INK_WARN)
	_capture_box.add_child(_capture_action_label)

	_capture_prompt_label = Label.new()
	_capture_prompt_label.text = tr("PRESS ANY KEY...")
	_capture_prompt_label.position = Vector2(10.0, 34.0)
	_capture_prompt_label.size = Vector2(CAPTURE_SIZE.x - 20.0, 22.0)
	_capture_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_prompt_label.add_theme_font_override("font", PIXEL_FONT)
	_capture_prompt_label.add_theme_font_size_override("font_size", 18)
	_capture_prompt_label.add_theme_color_override("font_color", INK_CYAN)
	_capture_box.add_child(_capture_prompt_label)

	var hint_lbl := Label.new()
	hint_lbl.text = tr("ESC TO CANCEL")
	hint_lbl.position = Vector2(10.0, 62.0)
	hint_lbl.size = Vector2(CAPTURE_SIZE.x - 20.0, 16.0)
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.add_theme_font_override("font", PIXEL_FONT)
	hint_lbl.add_theme_font_size_override("font_size", 13)
	hint_lbl.add_theme_color_override("font_color", INK_DIM)
	_capture_box.add_child(hint_lbl)


func _start_listening(action: StringName, label_key: String) -> void:
	if _closing:
		return
	_play_confirm()
	_listening_action = action
	_pulse_time = 0.0
	_capture_action_label.text = tr("REMAP: %s") % tr(label_key)
	_capture_prompt_label.modulate.a = 1.0
	_capture_overlay.visible = true


func _commit_rebind(ev: InputEvent) -> void:
	var action: StringName = _listening_action
	_listening_action = &""
	_capture_overlay.visible = false
	if InputRemapper.rebind_action(action, ev):
		GameManager.save_data()
		_play_confirm()
		_refresh_labels()
	if _action_buttons.has(action) and is_instance_valid(_action_buttons[action]):
		(_action_buttons[action] as Button).grab_focus()


func _cancel_listening() -> void:
	var action: StringName = _listening_action
	_listening_action = &""
	_capture_overlay.visible = false
	_play_blip()
	if _action_buttons.has(action) and is_instance_valid(_action_buttons[action]):
		(_action_buttons[action] as Button).grab_focus()


func _on_reset_pressed() -> void:
	if _closing or _listening_action != &"":
		return
	InputRemapper.reset_to_defaults()
	GameManager.save_data()
	_play_confirm()
	_refresh_labels()


func _refresh_labels() -> void:
	for action: StringName in _action_buttons:
		var btn: Button = _action_buttons[action]
		if is_instance_valid(btn):
			btn.text = InputRemapper.get_action_display_text(action)


func _make_button(label_text: String, accent: Color, normal_border: Color,
		min_size: Vector2, font_size: int, pad_y: int = 1) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_size
	btn.clip_text = true
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", PIXEL_FONT)
	btn.add_theme_font_size_override("font_size", font_size)
	var black := Color(0.0, 0.0, 0.0, 1.0)
	btn.add_theme_color_override("font_color", accent)
	btn.add_theme_color_override("font_hover_color", black)
	btn.add_theme_color_override("font_focus_color", black)
	btn.add_theme_color_override("font_pressed_color", black)
	btn.add_theme_stylebox_override("normal", _make_box(black, normal_border, 1, 4, pad_y))
	btn.add_theme_stylebox_override("hover", _make_box(accent, accent, 1, 4, pad_y))
	btn.add_theme_stylebox_override("focus", _make_box(accent, accent, 1, 4, pad_y))
	btn.add_theme_stylebox_override("pressed", _make_box(accent, accent, 1, 4, pad_y))
	btn.mouse_entered.connect(_play_blip)
	return btn


func _make_box(bg: Color, border: Color, border_w: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_w)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	style.anti_aliasing = false
	return style


func _play_blip() -> void:
	if is_instance_valid(_blip_player):
		_blip_player.pitch_scale = 1.2
		_blip_player.play()


func _play_confirm() -> void:
	if is_instance_valid(_confirm_player):
		_confirm_player.play()


func _close() -> void:
	if _closing:
		return
	_closing = true
	_listening_action = &""
	_capture_overlay.visible = false
	_play_confirm()
	var fade_out: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) \
			.set_ignore_time_scale(true)
	fade_out.tween_property(self, "modulate:a", 0.0, 0.14)
	await fade_out.finished
	GameManager.input_remap_open = false
	closed.emit()
	queue_free()
