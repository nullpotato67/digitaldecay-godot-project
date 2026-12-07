class_name UIArt
extends RefCounted

## Shared helpers for placing exported artwork.
## Art is exported at 4x from a 1150 x 647 frame, the game runs at 1920 x 1080,
## so 1 art pixel = 1920 / 4600 screen pixels.
const ART_SCALE: float = 1920.0 / 4600.0

const FONT_REGULAR = preload("res://assets/fonts/Inter-Regular.otf")
const FONT_MEDIUM = preload("res://assets/fonts/Inter-Medium.otf")
const FONT_SEMIBOLD = preload("res://assets/fonts/Inter-SemiBold.otf")
const FONT_BOLD = preload("res://assets/fonts/Inter-Bold.otf")


## Size of a texture on screen.
static func screen_size(texture: Texture2D) -> Vector2:
	return texture.get_size() * ART_SCALE


## Convert a position/size measured on the 4x art into screen pixels.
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


## art_font_px: the text height used in the 4x art (font size in art pixels).
static func label(text: String, art_font_px: float, color: Color, font: Font = FONT_REGULAR) -> Label:
	var result := Label.new()
	result.text = text
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", font)
	result.add_theme_font_size_override("font_size", maxi(int(round(art_font_px * ART_SCALE)), 8))
	result.add_theme_color_override("font_color", color)
	return result
