extends Control
## First-launch terminal language selector shown once right after the splash screen
## (when GameManager.language_selected is false). Styled after ADVAD's in-game SimTerminal
## with ASCII ship art, animated ASCII wave background, CRT shader, and live localized
## preview as the player highlights each language.

const NEXT_SCENE_PATH: String = "res://Scenes/main_menu.tscn"
const BLIP_SOUND: AudioStream = preload("res://Assets/Audio/344297__musiclegends__blip_select46.wav")
const CONFIRM_SOUND: AudioStream = preload("res://Assets/Audio/610282__brickdeveloper171__activate-2.wav")
const SIM_TERMINAL_SCRIPT: GDScript = preload("res://Scripts/Console/sim_terminal.gd")

const FRAME_SIZE: Vector2 = Vector2(440.0, 240.0)

## Display metadata and live preview strings for every code in GameManager.LANGUAGES.
const LANGUAGE_INFO: Dictionary = {
	"en": {
		"label": "ENGLISH",
		"code": "EN",
		"header": "[*] SIM-OS v4.7 // FIRST-RUN LOCALE SETUP",
		"ready": "SIMULATION TERMINAL READY",
		"prompt": "Choose your language to begin:",
		"sub": "(Changeable anytime in Settings)",
		"hint_pc": "[UP/DOWN] MOVE   [ENTER / CLICK] CONFIRM   [1-3] QUICK PICK",
		"hint_mobile": "TAP A LANGUAGE TO CONTINUE",
		"confirm": "LOCALE SET: EN -> LAUNCHING...",
	},
	"es": {
		"label": "ESPAÑOL",
		"code": "ES",
		"header": "[*] SIM-OS v4.7 // CONFIGURACIÓN DE IDIOMA",
		"ready": "TERMINAL DE SIMULACIÓN LISTA",
		"prompt": "Elige tu idioma para comenzar:",
		"sub": "(Puedes cambiarlo luego en Ajustes)",
		"hint_pc": "[ARRIBA/ABAJO] MOVER   [ENTER / CLIC] CONFIRMAR   [1-3] RÁPIDO",
		"hint_mobile": "TOCA UN IDIOMA PARA CONTINUAR",
		"confirm": "IDIOMA GUARDADO: ES -> INICIANDO...",
	},
	"ja": {
		"label": "日本語",
		"code": "JP",
		"header": "[*] SIM-OS v4.7 // 初回言語セットアップ",
		"ready": "シミュレーション端末 準備完了",
		"prompt": "開始する言語を選択してください:",
		"sub": "（設定からいつでも変更できます）",
		"hint_pc": "[上下] 選択   [ENTER / クリック] 決定   [1-3] 直接選択",
		"hint_mobile": "言語をタップして続行",
		"confirm": "言語設定完了: JP -> 起動中...",
	},
}

const COLOR_PANEL_BG: Color = Color(0.0, 0.035, 0.05, 0.90)
const COLOR_HEADER_BG: Color = Color(0.015, 0.14, 0.17, 0.95)
const COLOR_CYAN: Color = Color(0.0, 1.0, 0.82, 1.0)
const COLOR_CYAN_DIM: Color = Color(0.0, 0.55, 0.58, 0.55)
const COLOR_TEXT: Color = Color(0.635, 1.0, 1.0, 1.0)
const COLOR_TEXT_BRIGHT: Color = Color(0.90, 1.0, 0.98, 1.0)
const COLOR_MUTED: Color = Color(0.553, 0.706, 0.682, 1.0)

var _languages: Array[String] = []
var _buttons: Array[Button] = []
var _selected_index: int = 0
var _confirmed: bool = false
var _cursor_visible: bool = true
var _cursor_timer: float = 0.0

var _frame: Panel
var _header_title: Label
var _intro_label: RichTextLabel
var _status_label: RichTextLabel
var _hint_label: Label
var _blip_player: AudioStreamPlayer
var _confirm_player: AudioStreamPlayer


func _ready() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	GameManager.can_pause = false

	_languages.clear()
	for code: String in GameManager.LANGUAGES:
		_languages.append(code)
	_selected_index = maxi(_languages.find(GameManager.language), 0)

	_setup_audio()
	_build_ui()
	get_viewport().size_changed.connect(_center_frame)
	_center_frame()
	_refresh_selection(false)

	# Elegant two-stage fade-in from the splash screen's black screen:
	# 1) Full-screen dark veil lifts smoothly to reveal the animated ASCII waves inside the CRT.
	# 2) The terminal frame rises subtly and fades in right behind it.
	var veil: ColorRect = ColorRect.new()
	veil.color = Color(0.0, 0.0, 0.0, 1.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var target_pos: Vector2 = _frame.position
	_frame.modulate.a = 0.0
	_frame.position = target_pos + Vector2(0.0, 10.0)

	var intro_tween: Tween = create_tween().set_parallel(true)
	intro_tween.tween_property(veil, "color:a", 0.0, 0.60) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	intro_tween.tween_property(_frame, "modulate:a", 1.0, 0.55) \
			.set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	intro_tween.tween_property(_frame, "position:y", target_pos.y, 0.55) \
			.set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	intro_tween.chain().tween_callback(veil.queue_free)


func _process(delta: float) -> void:
	if _confirmed:
		return
	_cursor_timer += delta
	if _cursor_timer >= 0.45:
		_cursor_timer = 0.0
		_cursor_visible = not _cursor_visible
		_update_button_labels()
		_update_status_prompt()


func _input(event: InputEvent) -> void:
	if _confirmed:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode
		if key == KEY_UP or key == KEY_W:
			get_viewport().set_input_as_handled()
			_move_selection(-1)
			return
		if key == KEY_DOWN or key == KEY_S:
			get_viewport().set_input_as_handled()
			_move_selection(1)
			return
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_confirm_selection(_selected_index)
			return
		# Quick-select with number keys 1..N (both top row and numpad)
		var digit_index: int = -1
		if key >= KEY_1 and key <= KEY_9:
			digit_index = int(key - KEY_1)
		elif key >= KEY_KP_1 and key <= KEY_KP_9:
			digit_index = int(key - KEY_KP_1)
		if digit_index >= 0 and digit_index < _languages.size():
			get_viewport().set_input_as_handled()
			_selected_index = digit_index
			_refresh_selection(false)
			_confirm_selection(_selected_index)
			return

	if event.is_action_pressed("ui_up"):
		get_viewport().set_input_as_handled()
		_move_selection(-1)
	elif event.is_action_pressed("ui_down"):
		get_viewport().set_input_as_handled()
		_move_selection(1)
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_confirm_selection(_selected_index)


func _setup_audio() -> void:
	_blip_player = AudioStreamPlayer.new()
	_blip_player.stream = BLIP_SOUND
	_blip_player.pitch_scale = 0.72
	_blip_player.max_polyphony = 4
	_blip_player.bus = &"SFX"
	add_child(_blip_player)

	_confirm_player = AudioStreamPlayer.new()
	_confirm_player.stream = CONFIRM_SOUND
	_confirm_player.bus = &"SFX"
	add_child(_confirm_player)


func _build_ui() -> void:
	# Centered terminal window floating over the animated ASCII Waves CanvasLayer
	_frame = Panel.new()
	_frame.size = FRAME_SIZE
	_frame.custom_minimum_size = FRAME_SIZE
	var frame_style: StyleBoxFlat = StyleBoxFlat.new()
	frame_style.bg_color = COLOR_PANEL_BG
	frame_style.border_color = COLOR_CYAN
	frame_style.set_border_width_all(1)
	frame_style.anti_aliasing = false
	_frame.add_theme_stylebox_override("panel", frame_style)
	add_child(_frame)

	# Top title bar
	var header: Panel = Panel.new()
	header.position = Vector2(1.0, 1.0)
	header.size = Vector2(FRAME_SIZE.x - 2.0, 20.0)
	var header_style: StyleBoxFlat = StyleBoxFlat.new()
	header_style.bg_color = COLOR_HEADER_BG
	header_style.border_width_bottom = 1
	header_style.border_color = COLOR_CYAN_DIM
	header_style.anti_aliasing = false
	header.add_theme_stylebox_override("panel", header_style)
	_frame.add_child(header)

	_header_title = _make_label("", 14, COLOR_TEXT_BRIGHT)
	_header_title.position = Vector2(8.0, 3.0)
	_header_title.size = Vector2(360.0, 14.0)
	header.add_child(_header_title)

	var header_tty: Label = _make_label("TTY0", 14, COLOR_MUTED)
	header_tty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_tty.position = Vector2(FRAME_SIZE.x - 62.0, 3.0)
	header_tty.size = Vector2(52.0, 14.0)
	header.add_child(header_tty)

	# Left column: ADVAD ASCII ship art + mini system spec (SimTerminal fastfetch style)
	var ascii_box: RichTextLabel = RichTextLabel.new()
	ascii_box.bbcode_enabled = true
	ascii_box.fit_content = false
	ascii_box.scroll_active = false
	ascii_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ascii_box.position = Vector2(12.0, 30.0)
	ascii_box.size = Vector2(146.0, 182.0)
	ascii_box.add_theme_font_override("normal_font", FontManager.PIXEL_FONT)
	ascii_box.add_theme_font_size_override("normal_font_size", 14)
	ascii_box.add_theme_constant_override("line_separation", 0)
	ascii_box.add_theme_constant_override("table_h_separation", 0)
	ascii_box.add_theme_constant_override("table_v_separation", 0)
	ascii_box.text = _build_ascii_panel_bbcode()
	_frame.add_child(ascii_box)

	# Vertical terminal divider between ASCII art and menu
	var vdiv: ColorRect = ColorRect.new()
	vdiv.position = Vector2(162.0, 29.0)
	vdiv.size = Vector2(1.0, 184.0)
	vdiv.color = Color(0.0, 1.0, 0.82, 0.28)
	vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(vdiv)

	# Right column: live-localized terminal prompt + language choices + status
	_intro_label = RichTextLabel.new()
	_intro_label.bbcode_enabled = true
	_intro_label.scroll_active = false
	_intro_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_label.position = Vector2(174.0, 30.0)
	_intro_label.size = Vector2(256.0, 58.0)
	_intro_label.add_theme_font_override("normal_font", FontManager.PIXEL_FONT)
	_intro_label.add_theme_font_size_override("normal_font_size", 15)
	_intro_label.add_theme_constant_override("line_separation", 2)
	_frame.add_child(_intro_label)

	var list_box: VBoxContainer = VBoxContainer.new()
	list_box.position = Vector2(174.0, 94.0)
	list_box.size = Vector2(252.0, 88.0)
	list_box.add_theme_constant_override("separation", 5)
	_frame.add_child(list_box)

	_buttons.clear()
	for i: int in _languages.size():
		var btn: Button = Button.new()
		btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		btn.custom_minimum_size = Vector2(252.0, 25.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", FontManager.PIXEL_FONT)
		btn.add_theme_font_size_override("font_size", 16)
		btn.mouse_entered.connect(_on_button_hovered.bind(i))
		btn.pressed.connect(_confirm_selection.bind(i))
		list_box.add_child(btn)
		_buttons.append(btn)

	# Status prompt line under options
	_status_label = RichTextLabel.new()
	_status_label.bbcode_enabled = true
	_status_label.scroll_active = false
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.position = Vector2(174.0, 189.0)
	_status_label.size = Vector2(254.0, 22.0)
	_status_label.add_theme_font_override("normal_font", FontManager.PIXEL_FONT)
	_status_label.add_theme_font_size_override("normal_font_size", 14)
	_frame.add_child(_status_label)

	# Bottom divider + live-localized control hint bar
	var hdiv: ColorRect = ColorRect.new()
	hdiv.position = Vector2(8.0, FRAME_SIZE.y - 22.0)
	hdiv.size = Vector2(FRAME_SIZE.x - 16.0, 1.0)
	hdiv.color = Color(0.0, 1.0, 0.82, 0.25)
	hdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(hdiv)

	_hint_label = _make_label("", 13, COLOR_MUTED)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.position = Vector2(8.0, FRAME_SIZE.y - 18.0)
	_hint_label.size = Vector2(FRAME_SIZE.x - 16.0, 14.0)
	_frame.add_child(_hint_label)


func _build_ascii_panel_bbcode() -> String:
	var ship_art: Array = SIM_TERMINAL_SCRIPT.SHIP_ART
	var art_colors: Dictionary = SIM_TERMINAL_SCRIPT.ART_COLORS
	var outline: String = SIM_TERMINAL_SCRIPT.ART_OUTLINE
	var width: int = (ship_art[0] as String).length()

	var table: String = "[table=%d]" % width
	for row_text: String in ship_art:
		for col: int in width:
			var ch: String = row_text[col] if col < row_text.length() else " "
			if ch == " ":
				table += "[cell][color=#00000000]#[/color][/cell]"
			else:
				var col_hex: String = art_colors.get(ch, outline)
				table += "[cell][color=%s]%s[/color][/cell]" % [col_hex, ch.replace("[", "[lb]")]
	table += "[/table]\n"

	var swatches: String = ""
	for swatch_hex: String in SIM_TERMINAL_SCRIPT.PALETTE:
		swatches += "[color=%s]##[/color]" % swatch_hex

	var info: String = (
		"\n[color=#40a4f4]HOST:[/color] [color=#a2ffff]ADVAD-SIM[/color]\n"
		+ "[color=#40a4f4]BOOT:[/color] [color=#7dffb0]FIRST RUN[/color]\n"
		+ "[color=#40a4f4]LANG:[/color] [color=#a2ffff]EN / ES / JP[/color]\n"
		+ swatches
	)
	return table + info


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.text = text
	lbl.add_theme_font_override("font", FontManager.PIXEL_FONT)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_button_style(selected: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.21, 0.25, 0.95) if selected else Color(0.0, 0.06, 0.08, 0.70)
	sb.border_color = COLOR_CYAN if selected else Color(0.0, 0.45, 0.48, 0.45)
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	sb.anti_aliasing = false
	return sb


func _center_frame() -> void:
	if not is_instance_valid(_frame):
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	_frame.position = ((view - FRAME_SIZE) * 0.5).round()


func _current_meta() -> Dictionary:
	var code: String = _languages[_selected_index] if _selected_index < _languages.size() else "en"
	return LANGUAGE_INFO.get(code, LANGUAGE_INFO["en"])


func _move_selection(delta: int) -> void:
	if _languages.is_empty():
		return
	var next_index: int = posmod(_selected_index + delta, _languages.size())
	if next_index != _selected_index:
		_selected_index = next_index
		_refresh_selection(true)


func _on_button_hovered(index: int) -> void:
	if _confirmed or index == _selected_index:
		return
	_selected_index = index
	_refresh_selection(true)


func _refresh_selection(play_sound: bool) -> void:
	_cursor_visible = true
	_cursor_timer = 0.0
	for i: int in _buttons.size():
		var selected: bool = (i == _selected_index)
		var btn: Button = _buttons[i]
		var style: StyleBoxFlat = _make_button_style(selected)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		var fg: Color = COLOR_TEXT_BRIGHT if selected else COLOR_TEXT
		btn.add_theme_color_override("font_color", fg)
		btn.add_theme_color_override("font_hover_color", COLOR_TEXT_BRIGHT)
		btn.add_theme_color_override("font_pressed_color", COLOR_TEXT_BRIGHT)
	_update_preview_copy()
	_update_button_labels()
	_update_status_prompt()
	if play_sound and is_instance_valid(_blip_player):
		_blip_player.play()


func _update_preview_copy() -> void:
	var meta: Dictionary = _current_meta()
	if is_instance_valid(_header_title):
		_header_title.text = String(meta["header"])
	if is_instance_valid(_intro_label):
		_intro_label.text = (
			"[color=#40a4f4]adnex@sim:~$[/color] [color=#e6fffa]./select_locale[/color]\n"
			+ "[color=#7dffb0][lb]OK][/color] [color=#8db4ae]%s[/color]\n" % String(meta["ready"])
			+ "[color=#a2ffff]%s[/color]\n" % String(meta["prompt"])
			+ "[color=#8db4ae]%s[/color]" % String(meta["sub"])
		)
	if is_instance_valid(_hint_label):
		_hint_label.text = String(meta["hint_mobile"] if GameManager.mobile_mode_active else meta["hint_pc"])


func _update_button_labels() -> void:
	for i: int in _buttons.size():
		var code: String = _languages[i]
		var meta: Dictionary = LANGUAGE_INFO.get(code, LANGUAGE_INFO["en"])
		var prefix: String = "> " if (i == _selected_index and (_cursor_visible or _confirmed)) else "  "
		_buttons[i].text = "%s[%d]  %s   (%s)" % [prefix, i + 1, meta["label"], meta["code"]]


func _update_status_prompt() -> void:
	if _confirmed or not is_instance_valid(_status_label):
		return
	var caret: String = "_" if _cursor_visible else " "
	var code: String = _languages[_selected_index] if _selected_index < _languages.size() else "en"
	_status_label.text = "[color=#40a4f4]adnex@sim:~$[/color] [color=#7fd8d8]set-locale --lang=%s%s[/color]" % [code, caret]


func _confirm_selection(index: int) -> void:
	if _confirmed or index < 0 or index >= _languages.size():
		return
	_confirmed = true
	_selected_index = index
	_refresh_selection(false)

	var code: String = _languages[index]
	var meta: Dictionary = _current_meta()
	GameManager.set_language(code)

	if is_instance_valid(_confirm_player):
		_confirm_player.play()

	if is_instance_valid(_status_label):
		_status_label.text = "[color=#7dffb0][lb]OK] %s[/color]" % String(meta["confirm"])

	await get_tree().create_timer(0.45).timeout
	SceneTransition.change_scene_to_file(NEXT_SCENE_PATH)
