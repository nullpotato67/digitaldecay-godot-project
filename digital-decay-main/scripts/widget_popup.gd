class_name WidgetPopup
extends Control

## Base for the menu-bar widgets (Mail, News, Calendar, Power), following the
## WidgetOpen reference ("glide"):
##   closed: translateY(34px) scale(.95), opacity 0
##   open:   transform cubic-bezier(.18,1.22,.38,1) over DURATION, fade-in DURATION*.45 (ease-out)
##   close:  transform cubic-bezier(.45,0,.9,.55) over DURATION*.55, fade-out DURATION*.45 (ease-in)
## A transparent shade over the desk (everything above the menu bar) closes the
## widget when clicked. Positions are art px (4608 x 2592 frame).

signal opened
signal closed

const DURATION: float = 0.45
const GLIDE_OFFSET_ART: float = 136.0          # 34px in the 1152-wide reference
const CLOSED_SCALE: float = 0.95
const MENU_BAR_TOP_ART: float = 2447.0

var card: Control
var is_open: bool = false
var shade: Control
var _tween: Tween
var _progress: float = 0.0   # 0 = closed pose, 1 = open pose (eased value, may overshoot)
var _alpha: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	shade = Control.new()
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.position = Vector2.ZERO
	shade.size = Vector2(1920.0, UIArt.px(MENU_BAR_TOP_ART))
	shade.gui_input.connect(_on_shade_input)
	add_child(shade)
	card = Control.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	_build_card()
	card.pivot_offset = _pivot_art() * UIArt.ART_SCALE
	_base_position = card.position
	_apply_pose()


## Subclasses add their art to `card`, set card.position / card.size (screen px).
func _build_card() -> void:
	pass


## transform-origin of the card, in art px relative to the card.
func _pivot_art() -> Vector2:
	return Vector2(440, 1308)   # bottom centre: grows out of the icon below


var _base_position: Vector2


func toggle() -> void:
	if is_open:
		close_widget()
	else:
		open_widget()


func open_widget() -> void:
	if is_open:
		return
	is_open = true
	_before_open()
	visible = true
	move_to_front()
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_animate(1.0, DURATION, Vector4(0.18, 1.22, 0.38, 1.0), 1.0, DURATION * 0.45, Tween.EASE_OUT)
	opened.emit()


func close_widget(instant: bool = false) -> void:
	if not is_open and not visible:
		return
	is_open = false
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if instant:
		if _tween:
			_tween.kill()
		_progress = 0.0
		_alpha = 0.0
		_apply_pose()
		visible = false
		closed.emit()
		return
	_animate(0.0, DURATION * 0.55, Vector4(0.45, 0.0, 0.9, 0.55), 0.0, DURATION * 0.45, Tween.EASE_IN)
	_tween.finished.connect(_on_close_finished)
	closed.emit()


func _on_close_finished() -> void:
	if not is_open:
		visible = false


## Hook for subclasses (refresh content before showing).
func _before_open() -> void:
	pass


func _animate(target: float, move_time: float, bezier: Vector4, alpha_target: float, alpha_time: float, alpha_ease: Tween.EaseType) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	var from_progress := _progress
	var move := func(t: float) -> void:
		_progress = lerpf(from_progress, target, _cubic_bezier(bezier, t))
		_apply_pose()
	_tween.tween_method(move, 0.0, 1.0, move_time)
	_tween.tween_method(_set_alpha, _alpha, alpha_target, alpha_time).set_trans(Tween.TRANS_QUAD).set_ease(alpha_ease)


func _set_progress(value: float) -> void:
	_progress = value
	_apply_pose()


func _set_alpha(value: float) -> void:
	_alpha = value
	_apply_pose()


func _apply_pose() -> void:
	if card == null:
		return
	var closed_amount := 1.0 - _progress
	card.position = _base_position + Vector2(0.0, UIArt.px(GLIDE_OFFSET_ART) * closed_amount)
	var s := 1.0 - (1.0 - CLOSED_SCALE) * closed_amount
	card.scale = Vector2(s, s)
	card.modulate.a = clampf(_alpha, 0.0, 1.0)


func _on_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close_widget()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_widget()
		get_viewport().set_input_as_handled()


## CSS cubic-bezier(x1, y1, x2, y2) evaluated at time t (0..1).
static func _cubic_bezier(b: Vector4, t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	# Solve x(s) = t for s with Newton's method, falling back to bisection.
	var s := t
	for i in range(8):
		var x := _bezier_axis(b.x, b.z, s) - t
		var dx := _bezier_axis_derivative(b.x, b.z, s)
		if absf(x) < 0.0001:
			break
		if absf(dx) < 0.000001:
			break
		s -= x / dx
	s = clampf(s, 0.0, 1.0)
	if absf(_bezier_axis(b.x, b.z, s) - t) > 0.001:
		var lo := 0.0
		var hi := 1.0
		for i in range(20):
			s = (lo + hi) * 0.5
			if _bezier_axis(b.x, b.z, s) < t:
				lo = s
			else:
				hi = s
	return _bezier_axis(b.y, b.w, s)


static func _bezier_axis(p1: float, p2: float, s: float) -> float:
	var inv := 1.0 - s
	return 3.0 * inv * inv * s * p1 + 3.0 * inv * s * s * p2 + s * s * s


static func _bezier_axis_derivative(p1: float, p2: float, s: float) -> float:
	var inv := 1.0 - s
	return 3.0 * inv * inv * p1 + 6.0 * inv * s * (p2 - p1) + 3.0 * s * s * (1.0 - p2)


## Centred texture inside a card of card_art_size.
func _card_background(texture: Texture2D, card_art_size: Vector2) -> TextureRect:
	var rect := UIArt.texture_rect(texture)
	rect.position = UIArt.px((card_art_size - texture.get_size()) * 0.5)
	return rect
