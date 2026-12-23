## Steam Demo SkinManager.
## Only ships genuinely unlockable in the Demo (ship1 + the 6 Arena 1 achievement rewards)
## include their sprite assets. All other 28 full-game ships are stripped from the build
## and locked behind the padlock in the Ship Selector.
extends Node

signal ship_selection_changed(new_ship_data)
signal ship_colors_changed

const PALETTE: ShipColorPalette = preload("res://Resources/ship_color_palette.tres")
const SHIP_COLOR_SHADER: Shader = preload("res://Shaders/ship_color.gdshader")

## Only indices 0, 1, 2, 4, 7, 12, 16 have ship sprites in the Demo build.
var ship_data: Array[Dictionary] = [
	{"name": "ship1", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ship1.png")},
	{"name": "ship2", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship2.png")},
	{"name": "ship3", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship3.png")},
	{"name": "ship4", "author": "???", "texture": null},
	{"name": "ship5", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship5.png")},
	{"name": "ship6", "author": "???", "texture": null},
	{"name": "ship7", "author": "???", "texture": null},
	{"name": "ship8", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship8.png")},
	{"name": "ship9", "author": "???", "texture": null},
	{"name": "ship10", "author": "???", "texture": null},
	{"name": "ship11", "author": "???", "texture": null},
	{"name": "ship12", "author": "???", "texture": null},
	{"name": "ship13", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship13.png")},
	{"name": "ship14", "author": "???", "texture": null},
	{"name": "ship15", "author": "???", "texture": null},
	{"name": "ship16", "author": "???", "texture": null},
	{"name": "ship17", "author": "ANGELUS11", "texture": preload("res://Assets/Sprites/Ships/ship17.png")},
	{"name": "ship18", "author": "???", "texture": null},
	{"name": "ship19", "author": "???", "texture": null},
	{"name": "ship20", "author": "???", "texture": null},
	{"name": "ship21", "author": "???", "texture": null},
	{"name": "ship22", "author": "???", "texture": null},
	{"name": "ship23", "author": "???", "texture": null},
	{"name": "ship24", "author": "???", "texture": null},
	{"name": "ship25", "author": "???", "texture": null},
	{"name": "ship26", "author": "???", "texture": null},
	{"name": "ship27", "author": "???", "texture": null},
	{"name": "ship28", "author": "???", "texture": null},
	{"name": "ship29", "author": "???", "texture": null},
	{"name": "ship30", "author": "???", "texture": null},
	{"name": "ship31", "author": "???", "texture": null},
	{"name": "ship32", "author": "???", "texture": null},
	{"name": "ship33", "author": "???", "texture": null},
	{"name": "ship34", "author": "???", "texture": null},
	{"name": "ship35", "author": "???", "texture": null},
]

var selected_ship_index: int = 0
var equipped_ship_index: int = 0
var default_unlocked_ships: Array[int] = [0]

var color1_index: int = PALETTE.default_color1
var color2_index: int = PALETTE.default_color2


func select_next_ship() -> void:
	selected_ship_index += 1
	if selected_ship_index >= ship_data.size():
		selected_ship_index = 0
	_equip_if_unlocked()
	ship_selection_changed.emit(ship_data[selected_ship_index])


func select_previous_ship() -> void:
	selected_ship_index -= 1
	if selected_ship_index < 0:
		selected_ship_index = ship_data.size() - 1
	_equip_if_unlocked()
	ship_selection_changed.emit(ship_data[selected_ship_index])


func is_ship_unlocked(index: int) -> bool:
	if index < 0 or index >= ship_data.size():
		return false
	if ship_data[index]["texture"] == null:
		return false
	if index in default_unlocked_ships:
		return true
	return AchievementManager.is_ship_reward_unlocked(index)


func is_ship_locked(index: int) -> bool:
	return not is_ship_unlocked(index)


func _equip_if_unlocked() -> void:
	if not is_ship_locked(selected_ship_index):
		equipped_ship_index = selected_ship_index


func restore_equipped_ship() -> void:
	selected_ship_index = equipped_ship_index


func load_equipped_ship(index: int) -> void:
	if index < 0 or index >= ship_data.size() or is_ship_locked(index):
		index = default_unlocked_ships[0] if not default_unlocked_ships.is_empty() else 0
	equipped_ship_index = index
	selected_ship_index = index


func get_selected_ship_data() -> Dictionary:
	return ship_data[selected_ship_index]


func get_equipped_ship_texture() -> Texture2D:
	var tex: Texture2D = ship_data[equipped_ship_index]["texture"]
	return tex if tex != null else ship_data[0]["texture"]


func get_color(palette_index: int) -> Color:
	return PALETTE.colors[clampi(palette_index, 0, PALETTE.size() - 1)]


func is_color_unlocked(palette_index: int) -> bool:
	if palette_index < 0 or palette_index >= PALETTE.size():
		return false
	return PALETTE.is_free(palette_index)


func get_ship_color_index(layer: int) -> int:
	return color1_index if layer == 1 else color2_index


func set_ship_color(layer: int, palette_index: int) -> bool:
	if not is_color_unlocked(palette_index):
		return false
	if layer == 1:
		color1_index = palette_index
	else:
		color2_index = palette_index
	ship_colors_changed.emit()
	return true


func load_ship_colors(saved_color1: int, saved_color2: int) -> void:
	color1_index = saved_color1 if is_color_unlocked(saved_color1) else PALETTE.default_color1
	color2_index = saved_color2 if is_color_unlocked(saved_color2) else PALETTE.default_color2


func apply_ship_colors(item: CanvasItem, _ship_index: int, palette1: int = -1,
		palette2: int = -1) -> void:
	var mat: ShaderMaterial = item.material as ShaderMaterial
	if mat == null or mat.shader != SHIP_COLOR_SHADER:
		mat = ShaderMaterial.new()
		mat.shader = SHIP_COLOR_SHADER
		item.material = mat
	mat.set_shader_parameter("color1", get_color(color1_index if palette1 < 0 else palette1))
	mat.set_shader_parameter("color2", get_color(color2_index if palette2 < 0 else palette2))
