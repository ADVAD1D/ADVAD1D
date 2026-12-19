class_name ArcadeSkillMenu
extends Control
## In-game roguelike skill draft shown inside UILayer (under the CRT shader) at the start
## of every 5th Arcade phase (5, 10, 15...). Offers 3 random arena powerups with custom
## pixel-art frames and icons, allows at most ONE level upgrade per powerup per visit,
## plays music in slow-motion while open, and gives 5 seconds before sliding away.

signal closed

const MENU_FRAME_PATH: String = "res://Assets/Sprites/Arcade/Skills/skill_menu_frame.png"
const CARD_FRAME_PATH: String = "res://Assets/Sprites/Arcade/Skills/skill_card_frame.png"
const CARD_FRAME_DONE_PATH: String = "res://Assets/Sprites/Arcade/Skills/skill_card_frame_done.png"
const CARD_FRAME_MAX_PATH: String = "res://Assets/Sprites/Arcade/Skills/skill_card_frame_max.png"
const DIAMOND_ICON_PATH: String = "res://Assets/Sprites/Arcade/diamond_big.png"
const DIAMOND_SMALL_PATH: String = "res://Assets/Sprites/Arcade/diamond.png"
const SOUND_BUY_PATH: String = "res://Assets/Audio/171696__nenadsimic__picked-coin-echo.wav"
const SOUND_BLIP_PATH: String = "res://Assets/Audio/344297__musiclegends__blip_select46.wav"

## Real-time seconds the player has to pick upgrades before the menu slides away.
const SELECTION_TIME_LIMIT: float = 5.0
## Exact 1:1 pixel dimensions matching skill_menu_frame.png and skill_card_frame*.png.
const PANEL_SIZE: Vector2 = Vector2(456.0, 232.0)
const CARD_SIZE: Vector2 = Vector2(134.0, 130.0)

## CRT-calibrated palette (deep dark fills so CRT brightness doesn't wash them out).
const COL_DIM: Color = Color(0.0, 0.01, 0.018, 0.66)
const COL_PANEL_BG: Color = Color(0.012, 0.036, 0.052, 0.94)
const COL_CARD_BG: Color = Color(0.018, 0.052, 0.074, 0.95)
const COL_CARD_DONE_BG: Color = Color(0.014, 0.068, 0.058, 0.95)
const COL_CARD_MAX_BG: Color = Color(0.055, 0.052, 0.02, 0.95)
const COL_CYAN: Color = Color(0.0, 0.92, 1.0, 1.0)
const COL_CYAN_LIGHT: Color = Color(0.68, 1.0, 1.0, 1.0)
const COL_CYAN_DARK: Color = Color(0.02, 0.44, 0.56, 1.0)
const COL_MINT: Color = Color(0.18, 1.0, 0.68, 1.0)
const COL_GOLD: Color = Color(1.0, 0.80, 0.28, 1.0)
const COL_RED: Color = Color(1.0, 0.28, 0.38, 1.0)
const COL_RED_DARK: Color = Color(0.18, 0.04, 0.07, 0.95)
const COL_MUTED: Color = Color(0.45, 0.72, 0.78, 0.95)
const COL_PIP_OFF: Color = Color(0.04, 0.12, 0.16, 0.95)
const COL_BAR_BG: Color = Color(0.02, 0.07, 0.10, 0.95)

var target_phase: int = 5

var _skills: Array[Dictionary] = []
var _bought_this_visit: Dictionary = {}
var _card_refs: Dictionary = {}
var _dim: ColorRect
var _center: CenterContainer
var _panel: Control
var _wallet_label: Label
var _timer_label: Label
var _timer_bar_fill: ColorRect
var _timer_bar_bg: Control
var _status_label: Label
var _continue_button: Button
var _buy_sound: AudioStreamPlayer
var _blip_sound: AudioStreamPlayer

var _menu_frame_tex: Texture2D
var _card_frame_tex: Texture2D
var _card_frame_done_tex: Texture2D
var _card_frame_max_tex: Texture2D
var _diamond_tex: Texture2D
var _diamond_small_tex: Texture2D

var _timer_active: bool = false
var _deadline_msec: int = 0
var _last_warn_sec: int = 4
var _is_closing: bool = false
var _status_reset_tween: Tween


func setup(phase_number: int, offered_skills: Array[Dictionary]) -> void:
	target_phase = phase_number
	_skills = offered_skills


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_fit_to_viewport()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit_to_viewport):
		vp.size_changed.connect(_fit_to_viewport)

	if _skills.is_empty():
		_skills = ArcadeManager.pick_random_skills_for_scene(get_tree().current_scene, 3)

	_load_textures()
	_build_audio()
	_build_ui()
	_fit_to_viewport()
	_refresh_all_cards()
	_play_entrance_animation()

	if not CurrencyManager.diamonds_changed.is_connected(_on_diamonds_changed):
		CurrencyManager.diamonds_changed.connect(_on_diamonds_changed)


func _exit_tree() -> void:
	# Safety net: never leave music stuck in slow mode if the scene changes abruptly.
	if is_instance_valid(MusicPlayer):
		MusicPlayer.set_skill_menu_slow_mode(false)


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
	if is_instance_valid(_center):
		_center.position = Vector2.ZERO
		_center.size = vp_size


func _load_textures() -> void:
	if ResourceLoader.exists(MENU_FRAME_PATH):
		_menu_frame_tex = ResourceLoader.load(MENU_FRAME_PATH, "Texture2D") as Texture2D
	if ResourceLoader.exists(CARD_FRAME_PATH):
		_card_frame_tex = ResourceLoader.load(CARD_FRAME_PATH, "Texture2D") as Texture2D
	if ResourceLoader.exists(CARD_FRAME_DONE_PATH):
		_card_frame_done_tex = ResourceLoader.load(CARD_FRAME_DONE_PATH, "Texture2D") as Texture2D
	if ResourceLoader.exists(CARD_FRAME_MAX_PATH):
		_card_frame_max_tex = ResourceLoader.load(CARD_FRAME_MAX_PATH, "Texture2D") as Texture2D
	if ResourceLoader.exists(DIAMOND_ICON_PATH):
		_diamond_tex = ResourceLoader.load(DIAMOND_ICON_PATH, "Texture2D") as Texture2D
	if ResourceLoader.exists(DIAMOND_SMALL_PATH):
		_diamond_small_tex = ResourceLoader.load(DIAMOND_SMALL_PATH, "Texture2D") as Texture2D
	if _diamond_small_tex == null:
		_diamond_small_tex = _diamond_tex


func _process(_delta: float) -> void:
	if not _timer_active or _is_closing:
		return

	var left_ms: int = _deadline_msec - Time.get_ticks_msec()
	var left_sec: float = maxf(float(left_ms) / 1000.0, 0.0)
	var ratio: float = clampf(left_sec / SELECTION_TIME_LIMIT, 0.0, 1.0)

	var bar_color: Color = COL_CYAN
	if left_sec <= 1.5:
		bar_color = COL_RED
	elif left_sec <= 2.8:
		bar_color = COL_GOLD

	if is_instance_valid(_timer_bar_fill) and is_instance_valid(_timer_bar_bg):
		_timer_bar_fill.size.x = roundf(_timer_bar_bg.size.x * ratio)
		_timer_bar_fill.color = bar_color

	if is_instance_valid(_timer_label):
		_timer_label.text = "%.1fs" % left_sec
		_timer_label.add_theme_color_override("font_color", bar_color)
		if left_sec <= 1.5:
			var pulse: float = 0.65 + 0.35 * absf(sin(left_sec * 12.0))
			_timer_label.modulate.a = pulse
		else:
			_timer_label.modulate.a = 1.0

	# Warning tick blips at 3s, 2s, 1s remaining.
	var whole_sec: int = ceili(left_sec)
	if whole_sec <= 3 and whole_sec >= 1 and whole_sec < _last_warn_sec:
		_last_warn_sec = whole_sec
		if is_instance_valid(_blip_sound):
			_blip_sound.pitch_scale = 0.78 + float(3 - whole_sec) * 0.14
			_blip_sound.play()

	if left_ms <= 0:
		_on_time_expired()


func _unhandled_input(event: InputEvent) -> void:
	if _is_closing:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close_menu(false)


func _build_audio() -> void:
	_buy_sound = AudioStreamPlayer.new()
	_buy_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(SOUND_BUY_PATH):
		_buy_sound.stream = ResourceLoader.load(SOUND_BUY_PATH)
	_buy_sound.volume_db = -3.0
	add_child(_buy_sound)

	_blip_sound = AudioStreamPlayer.new()
	_blip_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(SOUND_BLIP_PATH):
		_blip_sound.stream = ResourceLoader.load(SOUND_BLIP_PATH)
	_blip_sound.volume_db = -6.0
	add_child(_blip_sound)


func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.color = COL_DIM
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Non-layout wrapper lets us animate panel position/scale freely without fighting CenterContainer.
	var panel_slot: Control = Control.new()
	panel_slot.custom_minimum_size = PANEL_SIZE
	panel_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(panel_slot)

	# Explicitly locked to exact PANEL_SIZE (zero anchor offset doubling).
	_panel = Control.new()
	_panel.position = Vector2.ZERO
	_panel.size = PANEL_SIZE
	_panel.pivot_offset = PANEL_SIZE * 0.5
	panel_slot.add_child(_panel)

	# Custom 1:1 pixel-art cyber frame PNG (editable in Aseprite)
	if _menu_frame_tex != null:
		var frame_bg: TextureRect = TextureRect.new()
		frame_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame_bg.stretch_mode = TextureRect.STRETCH_SCALE
		frame_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		frame_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame_bg.position = Vector2.ZERO
		frame_bg.size = PANEL_SIZE
		frame_bg.texture = _menu_frame_tex
		_panel.add_child(frame_bg)
	else:
		var fallback: Panel = Panel.new()
		fallback.position = Vector2.ZERO
		fallback.size = PANEL_SIZE
		fallback.add_theme_stylebox_override("panel", _make_box(COL_PANEL_BG, COL_CYAN, 2, 2))
		_panel.add_child(fallback)

	var margin: MarginContainer = MarginContainer.new()
	margin.position = Vector2.ZERO
	margin.size = PANEL_SIZE
	margin.custom_minimum_size = PANEL_SIZE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	margin.add_child(vbox)

	# --- Header (aligned inside the top bay y=8..36 above the frame's y=38 divider) ---
	var header: HBoxContainer = HBoxContainer.new()
	header.custom_minimum_size = Vector2(0.0, 26.0)
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	var title_col: VBoxContainer = VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 0)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title_col)

	var title_lbl: Label = _make_label(tr("ARCADE SKILLS"), 15, COL_CYAN_LIGHT)
	title_col.add_child(title_lbl)

	var bonus_pct: int = ArcadeManager.get_checkpoint_tier() * int(roundf(
			ArcadeManager.CHECKPOINT_SCORE_BONUS_PER_STEP * 100.0))
	var sub_text: String = tr("PHASE %d - CHECKPOINT") % target_phase
	if bonus_pct > 0:
		sub_text += "  (+%d%% PTS)" % bonus_pct
	var sub_lbl: Label = _make_label(sub_text, 10, COL_CYAN)
	title_col.add_child(sub_lbl)

	# Countdown readout
	_timer_label = _make_label("%.1fs" % SELECTION_TIME_LIMIT, 15, COL_CYAN)
	_timer_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timer_label.custom_minimum_size = Vector2(36.0, 0.0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_timer_label)

	# Wallet badge
	var wallet_panel: PanelContainer = PanelContainer.new()
	wallet_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_panel.add_theme_stylebox_override("panel", _make_box(COL_CARD_BG, COL_CYAN_DARK, 1, 2))
	header.add_child(wallet_panel)

	var wallet_margin: MarginContainer = MarginContainer.new()
	wallet_margin.add_theme_constant_override("margin_left", 5)
	wallet_margin.add_theme_constant_override("margin_right", 6)
	wallet_margin.add_theme_constant_override("margin_top", 2)
	wallet_margin.add_theme_constant_override("margin_bottom", 2)
	wallet_panel.add_child(wallet_margin)

	var wallet_box: HBoxContainer = HBoxContainer.new()
	wallet_box.add_theme_constant_override("separation", 4)
	wallet_box.alignment = BoxContainer.ALIGNMENT_CENTER
	wallet_margin.add_child(wallet_box)

	if _diamond_tex != null:
		var gem_icon: TextureRect = TextureRect.new()
		gem_icon.custom_minimum_size = Vector2(12.0, 12.0)
		gem_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gem_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gem_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		gem_icon.texture = _diamond_tex
		wallet_box.add_child(gem_icon)

	_wallet_label = _make_label(str(CurrencyManager.diamonds), 14, COL_CYAN_LIGHT)
	wallet_box.add_child(_wallet_label)

	# --- 5s Countdown Bar ---
	_timer_bar_bg = ColorRect.new()
	_timer_bar_bg.custom_minimum_size = Vector2(0.0, 4.0)
	_timer_bar_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_timer_bar_bg as ColorRect).color = COL_BAR_BG
	vbox.add_child(_timer_bar_bg)

	_timer_bar_fill = ColorRect.new()
	_timer_bar_fill.color = COL_CYAN
	_timer_bar_fill.position = Vector2.ZERO
	_timer_bar_fill.size = Vector2(PANEL_SIZE.x - 28.0, 4.0)
	_timer_bar_bg.add_child(_timer_bar_fill)

	# --- 3 Random Skill Cards Row ---
	var cards_row: HBoxContainer = HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(cards_row)

	for skill in _skills:
		var slot: Control = _build_skill_card_slot(skill)
		cards_row.add_child(slot)

	# --- Footer (aligned inside the bottom bay below the frame's y=198 divider) ---
	var footer: HBoxContainer = HBoxContainer.new()
	footer.custom_minimum_size = Vector2(0.0, 22.0)
	footer.add_theme_constant_override("separation", 8)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(footer)

	_status_label = _make_label(tr("MAX 1 LEVEL PER POWERUP"), 10, COL_MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status_label)

	_continue_button = Button.new()
	_continue_button.text = tr("CONTINUE")
	_continue_button.custom_minimum_size = Vector2(96.0, 20.0)
	_continue_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_continue_button, COL_PANEL_BG, COL_CYAN, COL_CYAN_LIGHT, 12)
	_continue_button.pressed.connect(_close_menu.bind(false))
	footer.add_child(_continue_button)


func _build_skill_card_slot(skill: Dictionary) -> Control:
	var skill_id: StringName = skill["id"]
	var max_lv: int = int(skill.get("max_level", 4))

	# Wrapper lets us freely animate card scale, tilt, bounce and shake inside HBoxContainer.
	var slot: Control = Control.new()
	slot.custom_minimum_size = CARD_SIZE
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card: Control = Control.new()
	card.position = Vector2.ZERO
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	slot.add_child(card)

	# Custom 1:1 pixel-art card frame PNG (locked to exact CARD_SIZE)
	var card_bg: TextureRect = TextureRect.new()
	card_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_bg.stretch_mode = TextureRect.STRETCH_SCALE
	card_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_bg.position = Vector2.ZERO
	card_bg.size = CARD_SIZE
	card_bg.texture = _card_frame_tex
	card.add_child(card_bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.position = Vector2.ZERO
	margin.size = CARD_SIZE
	margin.custom_minimum_size = CARD_SIZE
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 7)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	card.add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 2)
	margin.add_child(col)

	# Custom 32x32 skill icon centered cleanly inside the card's top pedestal bay (y=8..40)
	var icon_box: CenterContainer = CenterContainer.new()
	icon_box.custom_minimum_size = Vector2(0.0, 32.0)
	col.add_child(icon_box)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(32.0, 32.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var icon_path: String = String(skill.get("icon_path", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		icon_rect.texture = ResourceLoader.load(icon_path, "Texture2D") as Texture2D
	icon_box.add_child(icon_rect)

	# Small gap below socket border before title
	var socket_gap: Control = Control.new()
	socket_gap.custom_minimum_size = Vector2(0.0, 3.0)
	col.add_child(socket_gap)

	# Title
	var title_lbl: Label = _make_label(tr(String(skill.get("title", ""))), 12, Color.WHITE)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	col.add_child(title_lbl)

	# Level pips
	var pips_row: HBoxContainer = HBoxContainer.new()
	pips_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pips_row.add_theme_constant_override("separation", 3)
	col.add_child(pips_row)

	var pips: Array[ColorRect] = []
	for _i in range(max_lv):
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = Vector2(11.0, 4.0)
		pip.color = COL_PIP_OFF
		pips_row.add_child(pip)
		pips.append(pip)

	# Stat label
	var stat_title: Label = _make_label(tr(String(skill.get("stat_label", ""))), 10, COL_MUTED)
	stat_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_title.clip_text = true
	col.add_child(stat_title)

	# Stat transition value
	var stat_val: Label = _make_label("", 12, COL_CYAN_LIGHT)
	stat_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(stat_val)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	# Buy button
	var buy_btn: Button = Button.new()
	buy_btn.custom_minimum_size = Vector2(0.0, 21.0)
	buy_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	buy_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _diamond_small_tex != null:
		buy_btn.icon = _diamond_small_tex
		buy_btn.expand_icon = false
		buy_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	buy_btn.pressed.connect(_on_buy_pressed.bind(skill_id))
	buy_btn.mouse_entered.connect(_on_card_hover.bind(skill_id, true))
	buy_btn.mouse_exited.connect(_on_card_hover.bind(skill_id, false))
	col.add_child(buy_btn)

	_card_refs[skill_id] = {
		"card": card,
		"bg": card_bg,
		"pips": pips,
		"stat_val": stat_val,
		"button": buy_btn,
	}
	return slot


func _refresh_all_cards() -> void:
	if is_instance_valid(_wallet_label):
		_wallet_label.text = str(CurrencyManager.diamonds)

	for skill in _skills:
		var skill_id: StringName = skill["id"]
		if not _card_refs.has(skill_id):
			continue
		var refs: Dictionary = _card_refs[skill_id]
		var card_bg: TextureRect = refs["bg"]
		var pips: Array = refs["pips"]
		var stat_val: Label = refs["stat_val"]
		var buy_btn: Button = refs["button"]

		var level: int = ArcadeManager.get_skill_level(skill_id)
		var max_lv: int = ArcadeManager.get_skill_max_level(skill_id)
		var maxed: bool = level >= max_lv
		var bought_now: bool = _bought_this_visit.has(skill_id)
		var cost: int = ArcadeManager.get_skill_cost(skill_id)
		var can_buy: bool = not maxed and not bought_now and cost > 0 and CurrencyManager.can_afford(cost)

		# Swap custom pixel-art card frame texture by state
		if bought_now and _card_frame_done_tex != null:
			card_bg.texture = _card_frame_done_tex
		elif maxed and _card_frame_max_tex != null:
			card_bg.texture = _card_frame_max_tex
		elif _card_frame_tex != null:
			card_bg.texture = _card_frame_tex

		# Level pips
		for i in range(pips.size()):
			var pip: ColorRect = pips[i]
			if i < level:
				if maxed:
					pip.color = COL_GOLD
				elif bought_now and i == level - 1:
					pip.color = COL_MINT
				else:
					pip.color = COL_CYAN
			else:
				pip.color = COL_PIP_OFF

		# Stat preview (if already upgraded this visit, show the new current stat!)
		stat_val.text = _format_stat_preview(skill_id, level, maxed or bought_now)
		if bought_now:
			stat_val.add_theme_color_override("font_color", COL_MINT)
		elif maxed:
			stat_val.add_theme_color_override("font_color", COL_GOLD)
		else:
			stat_val.add_theme_color_override("font_color", COL_CYAN_LIGHT)

		# Buy button state
		if bought_now:
			buy_btn.icon = null
			buy_btn.text = tr("UPGRADED")
			buy_btn.disabled = true
			_style_button(buy_btn, COL_CARD_DONE_BG, COL_MINT, COL_MINT, 11)
		elif maxed:
			buy_btn.icon = null
			buy_btn.text = tr("MAX")
			buy_btn.disabled = true
			_style_button(buy_btn, COL_CARD_MAX_BG, COL_GOLD, COL_GOLD, 12)
		else:
			buy_btn.icon = _diamond_small_tex
			buy_btn.text = str(cost)
			buy_btn.disabled = false
			if can_buy:
				_style_button(buy_btn, COL_PANEL_BG, COL_CYAN, COL_CYAN_LIGHT, 12)
			else:
				_style_button(buy_btn, COL_RED_DARK, COL_RED, COL_RED, 12)


func _format_stat_preview(skill_id: StringName, level: int, show_current_only: bool) -> String:
	match skill_id:
		&"ally_saw":
			var cur: float = maxf(0.50 - float(level) * ArcadeManager.ALLY_SAW_RATE_STEP,
					ArcadeManager.ALLY_SAW_MIN_RATE)
			if show_current_only:
				return "%.2fs" % cur
			var nxt: float = maxf(0.50 - float(level + 1) * ArcadeManager.ALLY_SAW_RATE_STEP,
					ArcadeManager.ALLY_SAW_MIN_RATE)
			return "%.2fs > %.2fs" % [cur, nxt]
		&"shield":
			var cur_s: int = 5 + level * int(ArcadeManager.SHIELD_DURATION_STEP)
			if show_current_only:
				return "%ds" % cur_s
			return "%ds > %ds" % [cur_s, cur_s + int(ArcadeManager.SHIELD_DURATION_STEP)]
		&"timewarp":
			var cur_t: int = 3 + level * int(ArcadeManager.TIMEWARP_DURATION_STEP)
			if show_current_only:
				return "%ds" % cur_t
			return "%ds > %ds" % [cur_t, cur_t + int(ArcadeManager.TIMEWARP_DURATION_STEP)]
		&"quad_laser":
			var cur_q: int = 4 + level
			if show_current_only:
				return "%dX" % cur_q
			return "%dX > %dX" % [cur_q, cur_q + 1]
		&"triple_shot":
			var cur_x: int = 3 + level
			if show_current_only:
				return "%dX" % cur_x
			return "%dX > %dX" % [cur_x, cur_x + 1]
		&"scanner":
			var cur_r: int = 600 + level * int(ArcadeManager.SCANNER_RADIUS_STEP)
			if show_current_only:
				return "%dpx" % cur_r
			return "%d > %dpx" % [cur_r, cur_r + int(ArcadeManager.SCANNER_RADIUS_STEP)]
	return ""


func _on_buy_pressed(skill_id: StringName) -> void:
	if _is_closing:
		return
	# Strictly 1 level per powerup per menu visit.
	if _bought_this_visit.has(skill_id) or ArcadeManager.is_skill_maxed(skill_id):
		return

	if ArcadeManager.buy_skill(skill_id):
		_bought_this_visit[skill_id] = true
		if is_instance_valid(_buy_sound):
			_buy_sound.pitch_scale = randf_range(0.98, 1.08)
			_buy_sound.play()
		_refresh_all_cards()
		_punch_card(skill_id, COL_MINT)
		_show_status(tr("UPGRADED!"), COL_MINT)
		if _are_all_cards_finished():
			_timer_active = false
			var auto_tween: Tween = create_tween() \
					.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
			auto_tween.tween_interval(0.38)
			auto_tween.tween_callback(_close_menu.bind(false))
	else:
		if is_instance_valid(_blip_sound):
			_blip_sound.pitch_scale = 0.62
			_blip_sound.play()
		_shake_card(skill_id)
		_show_status(tr("NOT ENOUGH DIAMONDS"), COL_RED)


func _are_all_cards_finished() -> bool:
	for skill in _skills:
		var skill_id: StringName = skill["id"]
		if not _bought_this_visit.has(skill_id) and not ArcadeManager.is_skill_maxed(skill_id):
			return false
	return true


func _on_diamonds_changed(_new_amount: int) -> void:
	_refresh_all_cards()


func _on_card_hover(skill_id: StringName, hovered: bool) -> void:
	if _is_closing or not _card_refs.has(skill_id):
		return
	var card: Control = _card_refs[skill_id]["card"]
	if not is_instance_valid(card):
		return
	var target_scale: Vector2 = Vector2(1.045, 1.045) if hovered else Vector2.ONE
	var tween: Tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(card, "scale", target_scale, 0.09) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _punch_card(skill_id: StringName, flash_color: Color) -> void:
	if not _card_refs.has(skill_id):
		return
	var card: Control = _card_refs[skill_id]["card"]
	if not is_instance_valid(card):
		return
	card.modulate = flash_color * 1.4
	card.scale = Vector2(1.12, 1.12)
	var tween: Tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(card, "modulate", Color.WHITE, 0.24) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", Vector2.ONE, 0.24) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake_card(skill_id: StringName) -> void:
	if not _card_refs.has(skill_id):
		return
	var card: Control = _card_refs[skill_id]["card"]
	if not is_instance_valid(card):
		return
	var tween: Tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(card, "position:x", -4.0, 0.032)
	tween.tween_property(card, "position:x", 4.0, 0.032)
	tween.tween_property(card, "position:x", -2.5, 0.032)
	tween.tween_property(card, "position:x", 0.0, 0.032)


func _show_status(text: String, color: Color) -> void:
	if not is_instance_valid(_status_label):
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)
	if _status_reset_tween and _status_reset_tween.is_valid():
		_status_reset_tween.kill()
	_status_reset_tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_status_reset_tween.tween_interval(1.15)
	_status_reset_tween.tween_callback(func():
		if is_instance_valid(_status_label) and not _is_closing:
			_status_label.text = tr("MAX 1 LEVEL PER POWERUP")
			_status_label.add_theme_color_override("font_color", COL_MUTED)
	)


func _play_entrance_animation() -> void:
	# 1. Backdrop fades in gently while the main panel pops up from below with elastic bounce.
	_dim.modulate.a = 0.0
	_panel.modulate.a = 0.0
	_panel.position.y = 48.0
	_panel.scale = Vector2(0.76, 0.64)

	var intro: Tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	intro.set_parallel(true)
	intro.tween_property(_dim, "modulate:a", 1.0, 0.20) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	intro.tween_property(_panel, "modulate:a", 1.0, 0.16) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	intro.tween_property(_panel, "position:y", 0.0, 0.30) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	intro.tween_property(_panel, "scale", Vector2.ONE, 0.30) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 2. The 3 cards pop in one by one with a playful tilt and ascending retro blips.
	var tilts: Array[float] = [-6.0, 2.0, 6.0]
	for i in range(_skills.size()):
		var skill_id: StringName = _skills[i]["id"]
		if not _card_refs.has(skill_id):
			continue
		var card: Control = _card_refs[skill_id]["card"]
		card.modulate.a = 0.0
		card.scale = Vector2(0.35, 0.35)
		card.position.y = 18.0
		card.rotation_degrees = tilts[i % tilts.size()]

		var delay: float = 0.08 + float(i) * 0.065
		var pitch: float = 0.96 + float(i) * 0.16
		var ct: Tween = create_tween() \
				.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		ct.tween_interval(delay)
		ct.tween_callback(func():
			if is_instance_valid(_blip_sound) and not _is_closing:
				_blip_sound.pitch_scale = pitch
				_blip_sound.play()
		)
		ct.tween_property(card, "modulate:a", 1.0, 0.14) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ct.parallel().tween_property(card, "scale", Vector2.ONE, 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ct.parallel().tween_property(card, "position:y", 0.0, 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ct.parallel().tween_property(card, "rotation_degrees", 0.0, 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 3. Start the full 5.0-second decision timer right as the cards settle in.
	var start_timer_tween: Tween = create_tween() \
			.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	start_timer_tween.tween_interval(0.28)
	start_timer_tween.tween_callback(func():
		if not _is_closing and is_inside_tree() and not _are_all_cards_finished():
			_deadline_msec = Time.get_ticks_msec() + int(SELECTION_TIME_LIMIT * 1000.0)
			_timer_active = true
			if is_instance_valid(_continue_button):
				_continue_button.grab_focus()
	)


func _on_time_expired() -> void:
	if _is_closing:
		return
	_timer_active = false
	if is_instance_valid(_timer_label):
		_timer_label.text = "0.0s"
		_timer_label.modulate.a = 1.0
		_timer_label.add_theme_color_override("font_color", COL_RED)
	if is_instance_valid(_timer_bar_fill):
		_timer_bar_fill.size.x = 0.0
	if is_instance_valid(_status_label):
		_status_label.text = tr("TIME'S UP!")
		_status_label.add_theme_color_override("font_color", COL_RED)
	if is_instance_valid(_blip_sound):
		_blip_sound.pitch_scale = 0.52
		_blip_sound.play()
	_close_menu(true)


func _close_menu(timed_out: bool) -> void:
	if _is_closing:
		return
	_is_closing = true
	_timer_active = false

	# Lock every button immediately so no late clicks register during exit animation.
	if is_instance_valid(_continue_button):
		_continue_button.disabled = true
	for skill in _skills:
		var skill_id: StringName = skill["id"]
		if _card_refs.has(skill_id):
			var btn: Button = _card_refs[skill_id]["button"]
			if is_instance_valid(btn):
				btn.disabled = true

	if not timed_out and is_instance_valid(_blip_sound):
		_blip_sound.pitch_scale = 1.18
		_blip_sound.play()

	# Cascade cards downward and zip the panel smoothly out of the viewport.
	if is_instance_valid(_panel):
		if timed_out:
			_panel.modulate = Color(1.4, 0.58, 0.62, 1.0)
			await get_tree().create_timer(0.14, true, false, true).timeout
			if not is_inside_tree() or not is_instance_valid(_panel):
				closed.emit()
				queue_free()
				return
			_panel.modulate = Color.WHITE

		var outro: Tween = create_tween() \
				.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		outro.set_parallel(true)
		var card_idx: int = 0
		for skill in _skills:
			var skill_id: StringName = skill["id"]
			if _card_refs.has(skill_id):
				var card: Control = _card_refs[skill_id]["card"]
				if is_instance_valid(card):
					var drop_tilt: float = -5.0 if card_idx == 0 else (5.0 if card_idx == 2 else 0.0)
					outro.tween_property(card, "position:y", 22.0, 0.18) \
							.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
					outro.tween_property(card, "rotation_degrees", drop_tilt, 0.18)
			card_idx += 1
		outro.tween_property(_panel, "position:y", 52.0, 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		outro.tween_property(_panel, "scale", Vector2(0.78, 0.66), 0.24) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		outro.tween_property(_panel, "modulate:a", 0.0, 0.22) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		outro.tween_property(_dim, "modulate:a", 0.0, 0.22) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await outro.finished

	closed.emit()
	queue_free()


func _make_label(text: String, size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", FontManager.PIXEL_FONT)
	lbl.add_theme_font_size_override("font_size", size)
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
	btn.add_theme_color_override("font_disabled_color", text_col)

	var normal: StyleBoxFlat = _make_box(bg, border, 1, 2)
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	var hover: StyleBoxFlat = _make_box(bg.lightened(0.16), COL_CYAN_LIGHT, 1, 2)
	hover.content_margin_left = 6
	hover.content_margin_right = 6
	hover.content_margin_top = 2
	hover.content_margin_bottom = 2
	var pressed: StyleBoxFlat = _make_box(border.darkened(0.42), Color.WHITE, 1, 2)
	pressed.content_margin_left = 6
	pressed.content_margin_right = 6
	pressed.content_margin_top = 2
	pressed.content_margin_bottom = 2

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", normal)
