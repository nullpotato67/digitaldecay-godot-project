class_name UIArt
extends RefCounted

## Shared helpers for placing exported artwork.
## Art is exported at 4608 x 2592 (2.4x), the game runs at 1920 x 1080,
## so 1 art pixel = 1920 / 4608 screen pixels.
const ART_SCALE: float = 1920.0 / 4608.0

## Fonts are loaded on first use (not preloaded) so this script also compiles
## when an autoload uses it before the editor has imported the fonts.
static var _fonts: Dictionary = {}

static func _font(weight: String) -> Font:
	if not _fonts.has(weight):
		_fonts[weight] = load("res://assets/fonts/Inter-%s.otf" % weight)
	return _fonts[weight]

static func font_regular() -> Font:
	return _font("Regular")

static func font_medium() -> Font:
	return _font("Medium")

static func font_semibold() -> Font:
	return _font("SemiBold")

static func font_bold() -> Font:
	return _font("Bold")


## Size of a texture on screen.
static func screen_size(texture: Texture2D) -> Vector2:
	return texture.get_size() * ART_SCALE


## Convert a position/size measured on the art into screen pixels.
static func px(value: Variant) -> Variant:
	return value * ART_SCALE


static func texture_rect(texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = screen_size(texture)
	return rect


static func texture_button(normal: Texture2D, hover: Texture2D = null, pressed: Texture2D = null) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = normal
	if hover:
		button.texture_hover = hover
	if pressed:
		button.texture_pressed = pressed
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.size = screen_size(normal)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


## art_font_px: the font size used in the art (font size in art pixels).
static func label(text: String, art_font_px: float, color: Color, font: Font = null) -> Label:
	if font == null:
		font = font_regular()
	var result := Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", font)
	result.add_theme_font_size_override("font_size", maxi(int(round(art_font_px * ART_SCALE)), 8))
	result.add_theme_color_override("font_color", color)
	return result
