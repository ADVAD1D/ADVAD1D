extends Control

@onready var show_fps: bool = GameManager.show_fps

@onready var objective_label: Label = $ObjectiveLabel
@onready var phase_label: Label = $PhaseLabel
@onready var fps_label: Label = $FPSContainer/FPSLabel
@onready var speedrun_label: Label = $SpeedrunLabel
@onready var mobile_controls_layer: CanvasLayer = $CanvasLayer
## Mobile pause button (top-left). Shown and hidden with the other touch controls, but
## pinned to its corner: it isn't draggable like them.
@onready var pause_button: TouchScreenButton = $CanvasLayer/PauseButton

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if mobile_controls_layer:
		mobile_controls_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
		
	var phase_manager = get_tree().root.get_node("Main/PhaseNode") # Replace with function body.
	fps_toggled()
	# The pause menu's settings panel can change it mid-run
	GameManager.settings_changed.connect(fps_toggled)
	pause_button.pressed.connect(_on_pause_button_pressed)
	pause_button.released.connect(_on_pause_button_released)

	if not GameManager.mobile_mode_active:
		# Hide all virtual buttons and joysticks modularly
		for control in mobile_controls_layer.get_children():
			if control.has_method("hide"):
				control.hide()
	else:
		if not GameManager.using_touch_controls:
			for control in mobile_controls_layer.get_children():
				if control.has_method("hide"):
					control.hide()
		else:
			# Make all mobile controls semi-transparent so they don't block the player's view
			for control in mobile_controls_layer.get_children():
				if "modulate" in control:
					control.modulate.a = 0.5
				
				# Restore user's custom layout position
				var saved_pos = GameManager.get_mobile_layout(control.name)
				if saved_pos != Vector2.INF:
					if "global_position" in control:
						control.global_position = saved_pos
					elif "position" in control:
						control.position = saved_pos
	# Arcade runs don't use the speedrun timer
	if not GameManager.speedrun_mode_active or GameManager.arcade_mode_active:
		speedrun_label.hide()
	else:
		speedrun_label.show()
	if is_instance_valid(objective_label):
		_objective_base_scale = objective_label.scale
	if phase_manager:
		phase_manager.phase_started.connect(_on_phase_started)
		if phase_manager.has_signal("phase_cleared"):
			phase_manager.phase_cleared.connect(_on_phase_cleared)
		if "current_score_requirement" in phase_manager and int(phase_manager.current_score_requirement) > 0:
			_set_objective_display(int(phase_manager.current_score_requirement))
	else:
		print("Error, no se pudo encontrar el Phase Manager")
		
	if GameManager.mobile_mode_active:
		get_tree().root.size_changed.connect(_on_window_resized)
		_on_window_resized()

func _on_window_resized() -> void:
	var center_x = get_viewport().get_visible_rect().size.x / 2.0
	var center_y = get_viewport().get_visible_rect().size.y / 2.0
	
	# Restore original positions relative to center (Original 520x300 -> Center: 260x150)
	
	# PhaseLabel (Original X=251, Y=20 -> Offsets: X=-9, Y=-130)
	phase_label.anchor_left = 0.5
	phase_label.anchor_right = 0.5
	phase_label.anchor_top = 0.5
	phase_label.anchor_bottom = 0.5
	phase_label.position.x = center_x - 9.0
	phase_label.position.y = center_y - 130.0
	
	# ObjectiveLabel (Original X=249, Y=39 -> Offsets: X=-11, Y=-111)
	objective_label.anchor_left = 0.5
	objective_label.anchor_right = 0.5
	objective_label.anchor_top = 0.5
	objective_label.anchor_bottom = 0.5
	objective_label.position.x = center_x - 11.0
	objective_label.position.y = center_y - 111.0
	
	# SpeedrunLabel (Original X=268, Y=243 -> Offsets: X=+8, Y=+93)
	speedrun_label.anchor_left = 0.5
	speedrun_label.anchor_right = 0.5
	speedrun_label.anchor_top = 0.5
	speedrun_label.anchor_bottom = 0.5
	speedrun_label.position.x = center_x + 8.0
	speedrun_label.position.y = center_y + 93.0

## Touches longer than this on the pause button don't pause: only a tap does, so a thumb
## resting on the corner mid-fight doesn't open the menu.
const PAUSE_TAP_MAX_MSEC: int = 350

## When the current touch on the pause button started (-1 = not pressed).
var _pause_press_msec: int = -1


func _on_pause_button_pressed() -> void:
	_pause_press_msec = Time.get_ticks_msec()


## Same as Esc, on the release of a short tap: opens the pause menu (only while the scene
## allows pausing). The button lives in the pausable layer, so while paused it does
## nothing: the menu's resume unpauses.
func _on_pause_button_released() -> void:
	if _pause_press_msec < 0:
		return
	var held: int = Time.get_ticks_msec() - _pause_press_msec
	_pause_press_msec = -1
	if held <= PAUSE_TAP_MAX_MSEC and GameManager.can_pause and not get_tree().paused:
		GameManager.toggle_pause()


const PHASE_CLEAR_DURATION: float = 0.5
const PHASE_CLEAR_FONT_COLOR: Color = Color(0.03, 0.20, 0.07, 1.0)
const PHASE_CLEAR_OUTLINE_COLOR: Color = Color(0.20, 1.0, 0.42, 1.0)
const PHASE_CLEAR_SHADOW_COLOR: Color = Color(0.0, 0.40, 0.14, 1.0)
const OBJECTIVE_COUNT_DURATION: float = 0.45

var _phase_clear_tween: Tween
var _phase_style_cached: bool = false
var _phase_base_font_color: Color
var _phase_base_outline_color: Color
var _phase_base_shadow_color: Color
var _phase_base_material: Material

var _objective_tween: Tween
var _objective_base_scale: Vector2 = Vector2.ZERO
var _displayed_objective: int = -1


func _on_phase_started(_phase_number: int, score_requirement: int):
	if _objective_base_scale == Vector2.ZERO and is_instance_valid(objective_label):
		_objective_base_scale = objective_label.scale
	if _displayed_objective < 0 or _displayed_objective == score_requirement:
		_set_objective_display(score_requirement)
		return
	_play_objective_roll_animation(_displayed_objective, score_requirement)


func _set_objective_display(value: int) -> void:
	_displayed_objective = value
	if is_instance_valid(objective_label):
		objective_label.text = "> " + str(value)


## Rolls the ObjectiveLabel requirement smoothly from the previous phase's goal to the new one.
func _play_objective_roll_animation(from_value: int, to_value: int) -> void:
	if not is_instance_valid(objective_label):
		_displayed_objective = to_value
		return
	if _objective_tween and _objective_tween.is_valid():
		_objective_tween.kill()

	objective_label.pivot_offset = objective_label.size * 0.5
	objective_label.scale = _objective_base_scale

	_objective_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_objective_tween.tween_method(
		func(v: float): _set_objective_display(int(roundf(v))),
		float(from_value),
		float(to_value),
		OBJECTIVE_COUNT_DURATION
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_objective_tween.tween_property(objective_label, "scale", _objective_base_scale * 1.16, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_objective_tween.tween_property(objective_label, "scale", _objective_base_scale, 0.33) \
			.set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_objective_tween.chain().tween_callback(func():
		_set_objective_display(to_value)
		if is_instance_valid(objective_label):
			objective_label.scale = _objective_base_scale
	)


func _on_phase_cleared(_phase_number: int) -> void:
	_play_phase_clear_animation()


## Animates the PhaseLabel in vibrant green for 0.5s whenever a phase is cleared.
func _play_phase_clear_animation() -> void:
	if not is_instance_valid(phase_label):
		return
	if not _phase_style_cached:
		if phase_label.label_settings != null:
			phase_label.label_settings = phase_label.label_settings.duplicate()
			_phase_base_font_color = phase_label.label_settings.font_color
			_phase_base_outline_color = phase_label.label_settings.outline_color
			_phase_base_shadow_color = phase_label.label_settings.shadow_color
		_phase_base_material = phase_label.material
		_phase_style_cached = true

	if _phase_clear_tween and _phase_clear_tween.is_valid():
		_phase_clear_tween.kill()

	# Scale & tilt cleanly from the label's centre.
	phase_label.pivot_offset = phase_label.size * 0.5
	phase_label.scale = Vector2.ONE
	phase_label.rotation_degrees = 0.0

	# Bypass ArenaUiTint hue shift during the celebration so green stays pure green in all arenas.
	phase_label.material = null
	var ls: LabelSettings = phase_label.label_settings
	if ls != null:
		ls.font_color = PHASE_CLEAR_FONT_COLOR
		ls.outline_color = PHASE_CLEAR_OUTLINE_COLOR
		ls.shadow_color = PHASE_CLEAR_SHADOW_COLOR

	_phase_clear_tween = create_tween().set_ignore_time_scale(true)
	# 0.00 -> 0.12s: punchy pop-up + slight tilt
	_phase_clear_tween.set_parallel(true)
	_phase_clear_tween.tween_property(phase_label, "scale", Vector2(1.36, 1.36), 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_phase_clear_tween.tween_property(phase_label, "rotation_degrees", -5.0, 0.12) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 0.12 -> 0.24s: playful counter-tilt while glowing green
	_phase_clear_tween.chain().tween_property(phase_label, "rotation_degrees", 2.5, 0.12) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 0.24 -> 0.50s: settle back to normal scale, angle, and arena color
	_phase_clear_tween.chain().set_parallel(true)
	_phase_clear_tween.tween_property(phase_label, "scale", Vector2.ONE, 0.26) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_phase_clear_tween.tween_property(phase_label, "rotation_degrees", 0.0, 0.26) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if ls != null:
		_phase_clear_tween.tween_property(ls, "font_color", _phase_base_font_color, 0.26) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_phase_clear_tween.tween_property(ls, "outline_color", _phase_base_outline_color, 0.26) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_phase_clear_tween.tween_property(ls, "shadow_color", _phase_base_shadow_color, 0.26) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_phase_clear_tween.chain().tween_callback(func():
		if is_instance_valid(phase_label):
			phase_label.scale = Vector2.ONE
			phase_label.rotation_degrees = 0.0
			phase_label.material = _phase_base_material
	)

var dragged_node: Node = null
var drag_offset: Vector2 = Vector2.ZERO

func _input(event: InputEvent) -> void:
	if GameManager.mobile_mode_active and mobile_controls_layer:
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if not GameManager.disable_auto_hide_mobile_controls:
				GameManager.using_touch_controls = false
				if mobile_controls_layer.visible:
					mobile_controls_layer.hide()
		elif event is InputEventScreenTouch or event is InputEventScreenDrag:
			GameManager.using_touch_controls = true
			# OPTIMIZATION: Only call .show() if hidden. InputEventScreenDrag fires 60+ times
			# per second. Redundant .show() calls force UI recalculation and cause severe lag.
			if not mobile_controls_layer.visible:
				mobile_controls_layer.show()
			
		# Layout dragging logic during pause
		if get_tree().paused and mobile_controls_layer.visible:
			if event is InputEventScreenTouch:
				if event.pressed:
					for control in mobile_controls_layer.get_children():
						if control == pause_button:
							continue
						if _is_point_inside(control, event.position):
							dragged_node = control
							var node_pos = control.global_position if "global_position" in control else control.position
							drag_offset = node_pos - event.position
							get_viewport().set_input_as_handled()
							break
				else:
					if dragged_node != null:
						var final_pos = dragged_node.global_position if "global_position" in dragged_node else dragged_node.position
						GameManager.save_mobile_layout(dragged_node.name, final_pos)
						GameManager.save_data() # Persist to disk immediately
					dragged_node = null
					
			elif event is InputEventScreenDrag and dragged_node != null:
				if "global_position" in dragged_node:
					dragged_node.global_position = event.position + drag_offset
				elif "position" in dragged_node:
					dragged_node.position = event.position + drag_offset
				get_viewport().set_input_as_handled()

func _is_point_inside(node: Node, point: Vector2) -> bool:
	if node is Control:
		var rect = Rect2(node.global_position, node.size * node.scale)
		return rect.has_point(point)
	elif node.is_class("TouchScreenButton"):
		if node.texture_normal:
			var rect = Rect2(node.global_position, node.texture_normal.get_size() * node.global_scale)
			return rect.has_point(point)
	return false

func _process(_delta: float) -> void:
	if GameManager.speedrun_mode_active and not GameManager.arcade_mode_active:
		speedrun_label.text = GameManager.get_formatted_speedrun_time()
		
func fps_toggled():
	show_fps = GameManager.show_fps
	fps_label.visible = show_fps
