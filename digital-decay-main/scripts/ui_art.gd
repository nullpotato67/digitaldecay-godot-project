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


## Long file names shortened in the middle, keeping the end and extension:
## "Soundspace_web_arc...2009.zip". max_width in screen px.
static func middle_ellipsis(text: String, font: Font, font_size: int, max_width: float) -> String:
	if font == null or max_width <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var dot := text.rfind(".")
	var extension_length := text.length() - dot if dot > 0 and text.length() - dot <= 6 else 0
	var tail_length := mini(extension_length + 5, text.length() - 1)
	while tail_length > extension_length:
		var tail := text.substr(text.length() - tail_length)
		var head_length := 0
		while head_length < text.length() - tail_length:
			var candidate := text.substr(0, head_length + 1) + "..." + tail
			if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
				break
			head_length += 1
		if head_length >= 3:
			return text.substr(0, head_length) + "..." + tail
		tail_length -= 1
	return text.substr(0, 3) + "..." + text.substr(text.length() - extension_length)


## Put a file name into a label, shortened in the middle to the label's width.
static func fit_file_name(label: Label, text: String, width_factor: float = 1.0) -> void:
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	label.text = middle_ellipsis(text, font, font_size, label.size.x * width_factor - 2.0)
