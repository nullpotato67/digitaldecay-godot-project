extends Node

## Game-wide mouse cursor (Mouse.png). The art is drawn at the 4608 x 2592 art
## scale; Godot does not scale custom cursors with the window, so the image is
## resized whenever the window size changes. The hotspot is the arrow tip.

const CURSOR_PATH := "res://assets/final/cursor/Mouse.png"
const HOTSPOT_ART := Vector2(4, 3)
const CURSOR_SIZE: float = 0.35   # extra shrink on top of the art scale (~14 px wide at 1920x1080)
const SHAPES: Array[Input.CursorShape] = [
	Input.CURSOR_ARROW,
	Input.CURSOR_POINTING_HAND,
	Input.CURSOR_DRAG,
	Input.CURSOR_CAN_DROP,
	Input.CURSOR_MOVE,
	Input.CURSOR_FORBIDDEN,   # shown while dragging over places a file can't be dropped
]

var _source: Image
var _last_scale: float = -1.0


func _ready() -> void:
	var texture: Texture2D = load(CURSOR_PATH)
	if texture == null:
		return
	_source = texture.get_image()
	if _source.is_compressed():
		_source.decompress()
	get_tree().root.size_changed.connect(_apply)
	_apply()


func _apply() -> void:
	if _source == null:
		return
	var window_size := Vector2(get_tree().root.size)
	var window_scale := minf(window_size.x / 1920.0, window_size.y / 1080.0)
	var scale := UIArt.ART_SCALE * CURSOR_SIZE * maxf(window_scale, 0.25)
	if absf(scale - _last_scale) < 0.01:
		return
	_last_scale = scale
	var image := _source.duplicate() as Image
	var width := clampi(int(round(_source.get_width() * scale)), 8, 256)
	var height := clampi(int(round(_source.get_height() * scale)), 8, 256)
	image.resize(width, height, Image.INTERPOLATE_LANCZOS)
	var cursor := ImageTexture.create_from_image(image)
	var hotspot := (HOTSPOT_ART * scale).floor()
	for shape in SHAPES:
		Input.set_custom_mouse_cursor(cursor, shape, hotspot)
