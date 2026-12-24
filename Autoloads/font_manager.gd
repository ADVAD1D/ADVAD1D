extends Node
## Central font access. Preloads the game's pixel font and builds ready-made
## LabelSettings so scripts don't recreate them from scratch.

const PIXEL_FONT: FontFile = preload("res://Assets/Fonts/Kenney Pixel.ttf")
const JP_PIXEL_FONT: FontFile = preload("res://Assets/Fonts/DotGothic16-Regular.ttf")


func _ready() -> void:
	# Attach DotGothic16 (metrics matched to Kenney Pixel's 0.75 line height) as a fallback
	# on the shared Kenney Pixel FontFile so every Label, Button, Theme and LabelSettings
	# renders crisp Japanese glyphs across PC, Mobile and Web without inflating line height.
	var base_pixel_font: FontFile = PIXEL_FONT
	base_pixel_font.fallbacks = [JP_PIXEL_FONT]

#global font, can use in future cases

##import with color: my_label.label_settings = FontManager.pixel_label_settings(20)
##import without color: my_label.add_theme_font_override("font", FontManager.PIXEL_FONT)

# Pixel style matching the FPS label: teal fill, cyan outline, shadow.
func pixel_label_settings(size: int = 15) -> LabelSettings:
	var settings: LabelSettings = LabelSettings.new()
	settings.font = PIXEL_FONT
	settings.font_size = size
	settings.font_color = Color(0, 0.14569733, 0.14569727, 1)
	settings.outline_size = 2
	settings.outline_color = Color(0, 1, 1, 1)
	settings.shadow_size = 3
	settings.shadow_color = Color(0, 0.31618276, 0.32560238, 1)
	return settings
