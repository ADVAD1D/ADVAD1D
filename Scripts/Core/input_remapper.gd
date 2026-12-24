class_name InputRemapper
extends RefCounted
## Native Godot InputMap remapping helper.
## Captures the project's default InputMap events at startup, applies custom keyboard or
## gamepad bindings directly through InputMap (preserving the other device's events on each
## action), swaps conflicting bindings cleanly, and serializes overrides for GameManager.

const ACTIONS: Array[Dictionary] = [
	{"action": &"Move_Up", "label": "MOVE UP"},
	{"action": &"Move_Down", "label": "MOVE DOWN"},
	{"action": &"Move_Left", "label": "MOVE LEFT"},
	{"action": &"Move_Right", "label": "MOVE RIGHT"},
	{"action": &"Shoot", "label": "SHOOT"},
	{"action": &"dash", "label": "DASH"},
	{"action": &"Skip", "label": "SKIP"},
]

## Default InputEvent snapshots per action captured once before any saved overrides apply.
static var _defaults: Dictionary = {}
## Tracks which actions have custom keyboard or gamepad bindings (only those are serialized).
static var _custom_key_actions: Dictionary = {}
static var _custom_joy_actions: Dictionary = {}


static func capture_defaults() -> void:
	if not _defaults.is_empty():
		return
	for entry: Dictionary in ACTIONS:
		var action: StringName = entry["action"]
		if not InputMap.has_action(action):
			continue
		var snapshot: Array[InputEvent] = []
		for ev: InputEvent in InputMap.action_get_events(action):
			snapshot.append(ev.duplicate())
		_defaults[action] = snapshot


## Rebinds `action` in Godot's InputMap to `incoming_event` (keyboard key or joypad button).
## Preserves bindings from the other input device and swaps if another remappable action
## already uses the same key/button.
static func rebind_action(action: StringName, incoming_event: InputEvent) -> bool:
	capture_defaults()
	if not InputMap.has_action(action):
		return false

	if incoming_event is InputEventKey:
		var key_in: InputEventKey = incoming_event as InputEventKey
		var phys: Key = key_in.physical_keycode
		var keycode: Key = key_in.keycode
		if phys == KEY_ESCAPE or keycode == KEY_ESCAPE:
			return false
		if phys == KEY_NONE and keycode == KEY_NONE:
			return false

		var new_key: InputEventKey = InputEventKey.new()
		if phys != KEY_NONE:
			new_key.physical_keycode = phys
		else:
			new_key.keycode = keycode

		var previous_keys: Array[InputEventKey] = _get_key_events(action)
		_resolve_key_conflict(action, new_key, previous_keys)
		_replace_key_events(action, new_key)
		_custom_key_actions[action] = true
		return true

	if incoming_event is InputEventJoypadButton:
		var joy_in: InputEventJoypadButton = incoming_event as InputEventJoypadButton
		if joy_in.button_index == JOY_BUTTON_INVALID:
			return false

		var new_joy: InputEventJoypadButton = InputEventJoypadButton.new()
		new_joy.button_index = joy_in.button_index

		var previous_joys: Array[InputEventJoypadButton] = _get_joy_button_events(action)
		_resolve_joy_conflict(action, new_joy, previous_joys)
		_replace_joy_button_events(action, new_joy)
		_custom_joy_actions[action] = true
		return true

	return false


## Restores every remappable action in InputMap to its original project.godot defaults.
static func reset_to_defaults() -> void:
	capture_defaults()
	for action: StringName in _defaults:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		for ev: InputEvent in _defaults[action]:
			InputMap.action_add_event(action, ev.duplicate())
	_custom_key_actions.clear()
	_custom_joy_actions.clear()


## Human-readable label for the current InputMap binding(s) of an action.
static func get_action_display_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "---"
	var key_names: PackedStringArray = []
	for ev: InputEventKey in _get_key_events(action):
		var label: String = _format_key_event(ev)
		if label != "" and not key_names.has(label):
			key_names.append(label)
	if not key_names.is_empty():
		return " / ".join(key_names)

	var joy_names: PackedStringArray = []
	for ev: InputEventJoypadButton in _get_joy_button_events(action):
		joy_names.append("GP %d" % ev.button_index)
	if not joy_names.is_empty():
		return " / ".join(joy_names)
	return TranslationServer.translate("UNBOUND")


## Serializes only customized bindings into a JSON-safe dictionary for save_game.json.
static func serialize() -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in ACTIONS:
		var action: StringName = entry["action"]
		var action_data: Dictionary = {}
		if _custom_key_actions.has(action):
			var keys: Array[InputEventKey] = _get_key_events(action)
			if not keys.is_empty():
				if keys[0].physical_keycode != KEY_NONE:
					action_data["physical_keycode"] = int(keys[0].physical_keycode)
				elif keys[0].keycode != KEY_NONE:
					action_data["keycode"] = int(keys[0].keycode)
		if _custom_joy_actions.has(action):
			var joys: Array[InputEventJoypadButton] = _get_joy_button_events(action)
			if not joys.is_empty():
				action_data["joy_button"] = int(joys[0].button_index)
		if not action_data.is_empty():
			out[String(action)] = action_data
	return out


## Applies saved bindings loaded from save_game.json onto Godot's InputMap.
static func apply_serialized(saved: Variant) -> void:
	capture_defaults()
	reset_to_defaults()
	if typeof(saved) != TYPE_DICTIONARY:
		return
	var saved_dict: Dictionary = saved as Dictionary
	for entry: Dictionary in ACTIONS:
		var action: StringName = entry["action"]
		var key_str: String = String(action)
		if not saved_dict.has(key_str) or typeof(saved_dict[key_str]) != TYPE_DICTIONARY:
			continue
		var action_data: Dictionary = saved_dict[key_str]
		if action_data.has("physical_keycode"):
			var ev: InputEventKey = InputEventKey.new()
			ev.physical_keycode = int(action_data["physical_keycode"]) as Key
			if ev.physical_keycode != KEY_NONE and ev.physical_keycode != KEY_ESCAPE:
				_replace_key_events(action, ev)
				_custom_key_actions[action] = true
		elif action_data.has("keycode"):
			var ev: InputEventKey = InputEventKey.new()
			ev.keycode = int(action_data["keycode"]) as Key
			if ev.keycode != KEY_NONE and ev.keycode != KEY_ESCAPE:
				_replace_key_events(action, ev)
				_custom_key_actions[action] = true
		if action_data.has("joy_button"):
			var joy_ev: InputEventJoypadButton = InputEventJoypadButton.new()
			joy_ev.button_index = int(action_data["joy_button"]) as JoyButton
			if joy_ev.button_index != JOY_BUTTON_INVALID:
				_replace_joy_button_events(action, joy_ev)
				_custom_joy_actions[action] = true


static func _get_key_events(action: StringName) -> Array[InputEventKey]:
	var result: Array[InputEventKey] = []
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			result.append(ev as InputEventKey)
	return result


static func _get_joy_button_events(action: StringName) -> Array[InputEventJoypadButton]:
	var result: Array[InputEventJoypadButton] = []
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			result.append(ev as InputEventJoypadButton)
	return result


static func _replace_key_events(action: StringName, new_event: InputEventKey) -> void:
	for ev: InputEventKey in _get_key_events(action):
		InputMap.action_erase_event(action, ev)
	InputMap.action_add_event(action, new_event)


static func _replace_joy_button_events(action: StringName, new_event: InputEventJoypadButton) -> void:
	for ev: InputEventJoypadButton in _get_joy_button_events(action):
		InputMap.action_erase_event(action, ev)
	InputMap.action_add_event(action, new_event)


static func _resolve_key_conflict(target_action: StringName, new_key: InputEventKey,
		previous_keys: Array[InputEventKey]) -> void:
	for entry: Dictionary in ACTIONS:
		var other: StringName = entry["action"]
		if other == target_action or not InputMap.has_action(other):
			continue
		var other_keys: Array[InputEventKey] = _get_key_events(other)
		var matched: InputEventKey = null
		for ev: InputEventKey in other_keys:
			if _same_key(ev, new_key):
				matched = ev
				break
		if matched == null:
			continue
		InputMap.action_erase_event(other, matched)
		# If erasing left the conflicting action without any keyboard key, swap in the
		# target action's previous primary key so every action remains playable.
		if _get_key_events(other).is_empty() and not previous_keys.is_empty():
			var swap_ev: InputEventKey = InputEventKey.new()
			swap_ev.physical_keycode = previous_keys[0].physical_keycode
			swap_ev.keycode = previous_keys[0].keycode
			InputMap.action_add_event(other, swap_ev)
		_custom_key_actions[other] = true


static func _resolve_joy_conflict(target_action: StringName, new_joy: InputEventJoypadButton,
		previous_joys: Array[InputEventJoypadButton]) -> void:
	for entry: Dictionary in ACTIONS:
		var other: StringName = entry["action"]
		if other == target_action or not InputMap.has_action(other):
			continue
		var matched: InputEventJoypadButton = null
		for ev: InputEventJoypadButton in _get_joy_button_events(other):
			if ev.button_index == new_joy.button_index:
				matched = ev
				break
		if matched == null:
			continue
		InputMap.action_erase_event(other, matched)
		if _get_joy_button_events(other).is_empty() and not previous_joys.is_empty():
			var swap_ev: InputEventJoypadButton = InputEventJoypadButton.new()
			swap_ev.button_index = previous_joys[0].button_index
			InputMap.action_add_event(other, swap_ev)
		_custom_joy_actions[other] = true


static func _same_key(a: InputEventKey, b: InputEventKey) -> bool:
	if a.physical_keycode != KEY_NONE and b.physical_keycode != KEY_NONE:
		return a.physical_keycode == b.physical_keycode
	return a.keycode != KEY_NONE and a.keycode == b.keycode


static func _format_key_event(ev: InputEventKey) -> String:
	var code: Key = ev.keycode
	if ev.physical_keycode != KEY_NONE:
		var mapped: Key = DisplayServer.keyboard_get_keycode_from_physical(ev.physical_keycode)
		code = mapped if mapped != KEY_NONE else ev.physical_keycode
	var name: String = OS.get_keycode_string(code).to_upper()
	match name:
		"UP":
			return "UP"
		"DOWN":
			return "DOWN"
		"LEFT":
			return "LEFT"
		"RIGHT":
			return "RIGHT"
		"ESCAPE":
			return "ESC"
		"BACKSPACE":
			return "BKSP"
		"CONTROL":
			return "CTRL"
		"ENTER", "KP ENTER":
			return "ENTER"
	return name
