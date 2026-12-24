class_name SpanishTextures
extends Node
## Child of a TextureButton or TextureRect whose image has English text drawn in it (the
## main menu's PLAY / CREDITS / QUIT / NORMAL / ARCADE, the shop's BUY button and sign).
## Keeps the parent's own textures as the English ones and swaps in Spanish or Japanese
## variants according to GameManager.language, including live language switches.
## Empty slots fall back to the English texture.

@export_group("Spanish")
@export var normal: Texture2D
@export var hover: Texture2D
@export var pressed: Texture2D
@export var focused: Texture2D
@export var disabled: Texture2D
## For a TextureRect parent.
@export var texture: Texture2D

@export_group("Japanese")
@export var ja_normal: Texture2D
@export var ja_hover: Texture2D
@export var ja_pressed: Texture2D
@export var ja_focused: Texture2D
@export var ja_disabled: Texture2D
## For a TextureRect parent.
@export var ja_texture: Texture2D

## Parent property -> Spanish export, for the properties the parent has.
const SLOTS: Dictionary = {
	&"texture_normal": &"normal",
	&"texture_hover": &"hover",
	&"texture_pressed": &"pressed",
	&"texture_focused": &"focused",
	&"texture_disabled": &"disabled",
	&"texture": &"texture",
}

## Parent property -> Japanese export.
const JA_SLOTS: Dictionary = {
	&"texture_normal": &"ja_normal",
	&"texture_hover": &"ja_hover",
	&"texture_pressed": &"ja_pressed",
	&"texture_focused": &"ja_focused",
	&"texture_disabled": &"ja_disabled",
	&"texture": &"ja_texture",
}

var _english: Dictionary = {}


func _ready() -> void:
	var target: Node = get_parent()
	for property: StringName in SLOTS:
		if property in target:
			_english[property] = target.get(property)
	GameManager.language_changed.connect(_apply.unbind(1))
	_apply()


func _apply() -> void:
	var target: Node = get_parent()
	var lang: String = GameManager.language
	for property: StringName in _english:
		var localized: Texture2D = null
		if lang == "es":
			localized = get(SLOTS[property])
		elif lang == "ja":
			localized = get(JA_SLOTS[property])
		target.set(property, localized if localized else _english[property])
