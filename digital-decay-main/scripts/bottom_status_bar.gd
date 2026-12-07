extends Control

## Menu bar at the bottom of the desk (art y 2447-2592). Buttons are 44x34 hit
## areas from the WidgetOpen reference: hover rgba(255,255,255,.10), active
## (its widget open) .18. Mail switches to the Mail_Button_Unread art (red dot) while there is unread mail.
## Only one widget is open at a time; clicking the desk closes it.

const BAR_TOP_ART: float = 2447.0
const BAR_TOP_COLOR := Color8(30, 38, 72)
const BAR_BOTTOM_COLOR := Color8(18, 21, 42)
const HIT_SIZE_ART := Vector2(176, 136)
const HIT_TOP_ART: float = 2452.0
const HOVER_FILL := Color(1, 1, 1, 0.10)
const ACTIVE_FILL := Color(1, 1, 1, 0.18)
const CLOCK_RIGHT_ART: float = 4538.0
const CLOCK_CAP_TOP_ART: float = 2494.0
const CLOCK_FONT_ART: float = 63.0

## name -> [hit-area left (art x), icon texture, icon top-left (art)]
const BUTTONS := {
	"power": [48.0, preload("res://assets/final/widgets/bar/Power_Button.png"), Vector2(64, 2480)],
	"mail": [3444.0, preload("res://assets/final/widgets/bar/Mail_Button.png"), Vector2(3488, 2485)],
	"news": [3664.0, preload("res://assets/final/widgets/bar/NewsWeather_Button.png"), Vector2(3708, 2478)],
	"calendar": [3876.0, preload("res://assets/final/widgets/bar/Calendar_Button.png"), Vector2(3925, 2475)],
}
const WIDGET_NODES := {"mail": "MailPopup", "news": "NewsPopup", "calendar": "CalendarPopup"}


class HitArea extends Button:
	var active: bool = false:
		set(value):
			active = value
			queue_redraw()

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var fill := Color(1, 1, 1, 0.18) if active else (Color(1, 1, 1, 0.10) if is_hovered() else Color(0, 0, 0, 0))
		if fill.a > 0.0:
			var box := StyleBoxFlat.new()
			box.bg_color = fill
			box.set_corner_radius_all(int(size.y * 8.0 / 34.0))
			draw_style_box(box, Rect2(Vector2.ZERO, size))


var hit_areas: Dictionary = {}
var widgets: Dictionary = {}
var power_menu: WidgetPopup
var time_label: Label
const MAIL_UNREAD_ICON = preload("res://assets/final/widgets/bar/Mail_Button_Unread.png")
const MAIL_UNREAD_POSITION := Vector2(3488, 2467)
var mail_icon: TextureRect
var mail_unread_icon: TextureRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_background()
	for key in BUTTONS:
		_build_button(key)
	_build_badge()
	_build_clock()
	_connect_widgets.call_deferred()
	if not GameCalendar.time_updated.is_connected(_on_time_updated):
		GameCalendar.time_updated.connect(_on_time_updated)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	_update_clock(GameCalendar.time_left, GameCalendar.DAY_DURATION_SECONDS)


# --- Building ------------------------------------------------------------------

func _build_background() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, BAR_TOP_COLOR)
	gradient.set_color(1, BAR_BOTTOM_COLOR)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 64
	var background := TextureRect.new()
	background.texture = texture
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)


func _build_button(key: String) -> void:
	var spec: Array = BUTTONS[key]
	var hit := HitArea.new()
	hit.name = key.capitalize() + "Button"
	hit.position = UIArt.px(Vector2(spec[0], HIT_TOP_ART - BAR_TOP_ART))
	hit.size = UIArt.px(HIT_SIZE_ART)
	hit.pressed.connect(_on_button_pressed.bind(key))
	add_child(hit)
	var icon := UIArt.texture_rect(spec[1])
	icon.position = UIArt.px(spec[2] - Vector2(spec[0], HIT_TOP_ART))
	hit.add_child(icon)
	hit_areas[key] = hit


func _build_badge() -> void:
	var hit: Control = hit_areas["mail"]
	mail_icon = hit.get_child(0) as TextureRect
	mail_unread_icon = UIArt.texture_rect(MAIL_UNREAD_ICON)
	mail_unread_icon.position = UIArt.px(MAIL_UNREAD_POSITION - Vector2(BUTTONS["mail"][0], HIT_TOP_ART))
	mail_unread_icon.visible = false
	hit.add_child(mail_unread_icon)


func _build_clock() -> void:
	time_label = UIArt.label("Day 1, 9:00 AM", CLOCK_FONT_ART, Color.WHITE)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var font_size: int = time_label.get_theme_font_size("font_size")
	var width: float = UIArt.px(900.0)
	time_label.size = Vector2(width, font_size * 1.4)
	time_label.position = Vector2(UIArt.px(CLOCK_RIGHT_ART) - width, UIArt.px(CLOCK_CAP_TOP_ART - BAR_TOP_ART) - 0.242 * font_size)
	add_child(time_label)


func _connect_widgets() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	for key in WIDGET_NODES:
		var widget: WidgetPopup = scene.get_node_or_null(WIDGET_NODES[key])
		if widget == null:
			continue
		widgets[key] = widget
		widget.opened.connect(_refresh_active)
		widget.closed.connect(_refresh_active)
	power_menu = preload("res://scripts/power_menu.gd").new()
	power_menu.name = "PowerMenu"
	scene.add_child(power_menu)
	var mail_widget = widgets.get("mail")
	if mail_widget:
		scene.move_child(power_menu, mail_widget.get_index() + 1)
		mail_widget.unread_state_changed.connect(_on_unread_changed)
	widgets["power"] = power_menu
	power_menu.opened.connect(_refresh_active)
	power_menu.closed.connect(_refresh_active)
	power_menu.logout_requested.connect(_on_logout_pressed)
	power_menu.shutdown_requested.connect(_on_shutdown_pressed)
	_on_unread_changed(false)


# --- Widgets -------------------------------------------------------------------

func _on_button_pressed(key: String) -> void:
	var target: WidgetPopup = widgets.get(key)
	if target == null:
		return
	if target.is_open:
		target.close_widget()
		return
	for other_key in widgets:
		var other: WidgetPopup = widgets[other_key]
		if other != target and other.is_open:
			other.close_widget()
	target.open_widget()


func _refresh_active() -> void:
	for key in hit_areas:
		var widget: WidgetPopup = widgets.get(key)
		hit_areas[key].active = widget != null and widget.is_open


func close_all_widgets(instant: bool = true) -> void:
	for key in widgets:
		var widget: WidgetPopup = widgets[key]
		if widget.is_open or widget.visible:
			widget.close_widget(instant)


## Kept for older callers.
func close_power_menu() -> void:
	if power_menu:
		power_menu.close_widget(true)


func _on_unread_changed(_has_unread: bool) -> void:
	var mail_widget = widgets.get("mail")
	var has_unread: bool = mail_widget != null and mail_widget.has_unread_messages()
	mail_unread_icon.visible = has_unread
	mail_icon.visible = not has_unread


# --- Clock ---------------------------------------------------------------------

func _on_time_updated(time_left: float, total_time: float) -> void:
	_update_clock(time_left, total_time)


func _on_day_changed(_new_day: int, _week: int, _day_in_week: int) -> void:
	_update_clock(GameCalendar.time_left, GameCalendar.DAY_DURATION_SECONDS)


func _update_clock(time_left: float, total_time: float) -> void:
	if time_label == null or total_time <= 0.0:
		return
	# Map the five-minute day timer to the 9 AM - 5 PM workday.
	var day_progress := 1.0 - clampf(time_left / total_time, 0.0, 1.0)
	var minute_of_day := 9 * 60 + int(day_progress * 8.0 * 60.0)
	var hour_24 := minute_of_day / 60
	var minute := minute_of_day % 60
	var period := "AM" if hour_24 < 12 else "PM"
	var hour_12 := hour_24 % 12
	if hour_12 == 0:
		hour_12 = 12
	time_label.text = "Day %d, %d:%02d %s" % [GameCalendar.current_day, hour_12, minute, period]


# --- Power ---------------------------------------------------------------------

## Log Out ends the shift early and goes to the next day (same as the end-of-shift logout).
func _on_logout_pressed() -> void:
	if GameCalendar.is_advancing_day or GameCalendar.is_day_transition_active:
		return
	if GameCalendar.current_day >= 6:
		get_tree().quit()
		return
	GameCalendar.advance_to_next_day()


func _on_shutdown_pressed() -> void:
	get_tree().quit()
