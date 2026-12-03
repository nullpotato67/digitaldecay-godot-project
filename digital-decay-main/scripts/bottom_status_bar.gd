extends PanelContainer

const MAIL_ICON_NORMAL = preload("res://assets/final/bars/bar_mailbutton.png")
const MAIL_UNREAD_DOT_COLOR = Color("#ff1b63")
const SHUTDOWN_BASE = preload("res://assets/final/shutdown/shutdown_base.png")
const LOGOUT_BUTTON = preload("res://assets/final/shutdown/logout_button.png")
const SHUTDOWN_BUTTON = preload("res://assets/final/shutdown/shutdownbutton.png")
const POWER_MENU_SCALE: float = 0.32

@onready var start_button: TextureButton = %StartButton
@onready var mail_button: TextureButton = %MailButton
@onready var news_button: TextureButton = %NewsButton
@onready var calendar_button: TextureButton = %CalendarButton
@onready var time_label: Label = %TimeLabel
var mail_unread_dot: Panel
var power_menu: Control
var power_menu_panel: Control

func _ready():
	_apply_bar_style()
	for button in [start_button, mail_button, news_button, calendar_button]:
		_connect_button_feedback(button)
	mail_button.pressed.connect(_on_mail_button_pressed)
	news_button.pressed.connect(_on_news_button_pressed)
	calendar_button.pressed.connect(_on_calendar_button_pressed)
	start_button.pressed.connect(_on_start_button_pressed)
	_build_power_menu.call_deferred()
	mail_button.texture_normal = MAIL_ICON_NORMAL
	mail_button.texture_hover = MAIL_ICON_NORMAL
	mail_button.texture_pressed = MAIL_ICON_NORMAL
	_create_mail_unread_dot()

	if not GameCalendar.time_updated.is_connected(_on_time_updated):
		GameCalendar.time_updated.connect(_on_time_updated)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	var mail_popup = get_tree().current_scene.get_node_or_null("MailPopup")
	if mail_popup:
		if not mail_popup.unread_state_changed.is_connected(_on_mail_unread_state_changed):
			mail_popup.unread_state_changed.connect(_on_mail_unread_state_changed)
		_on_mail_unread_state_changed(mail_popup.has_unread_messages())

	_update_clock(GameCalendar.time_left, GameCalendar.DAY_DURATION_SECONDS)

func _on_mail_unread_state_changed(has_unread: bool):
	if mail_unread_dot:
		mail_unread_dot.visible = has_unread

func _create_mail_unread_dot():
	mail_unread_dot = Panel.new()
	# Anchor the badge to the envelope's upper-right edge. The original unread
	# artwork has a wider transparent canvas than the normal mail icon, so this
	# keeps the badge aligned while the envelope itself stays the same size.
	mail_unread_dot.anchor_left = 0.75
	mail_unread_dot.anchor_right = 0.75
	mail_unread_dot.anchor_top = 0.0
	mail_unread_dot.anchor_bottom = 0.0
	mail_unread_dot.offset_left = 0.0
	mail_unread_dot.offset_top = -1.0
	mail_unread_dot.offset_right = 12.0
	mail_unread_dot.offset_bottom = 11.0
	mail_unread_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mail_unread_dot.visible = false
	var dot_style = StyleBoxFlat.new()
	dot_style.bg_color = MAIL_UNREAD_DOT_COLOR
	dot_style.corner_radius_top_left = 6
	dot_style.corner_radius_top_right = 6
	dot_style.corner_radius_bottom_left = 6
	dot_style.corner_radius_bottom_right = 6
	mail_unread_dot.add_theme_stylebox_override("panel", dot_style)
	mail_button.add_child(mail_unread_dot)

func _on_mail_button_pressed():
	var mail_popup = get_tree().current_scene.get_node_or_null("MailPopup")
	if mail_popup:
		mail_popup.toggle_for(mail_button)

func _on_news_button_pressed():
	var news_popup = get_tree().current_scene.get_node_or_null("NewsPopup")
	if news_popup:
		news_popup.toggle_for(news_button)

func _on_calendar_button_pressed():
	var calendar_popup = get_tree().current_scene.get_node_or_null("CalendarPopup")
	if calendar_popup:
		calendar_popup.toggle_for(calendar_button)

func _apply_bar_style():
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color("171a38")
	panel_style.border_color = Color("363b63")
	panel_style.border_width_top = 2
	panel_style.content_margin_left = 10.0
	panel_style.content_margin_right = 10.0
	add_theme_stylebox_override("panel", panel_style)

func _connect_button_feedback(button: TextureButton):
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.pivot_offset = button.custom_minimum_size / 2.0
	button.mouse_entered.connect(func():
		button.modulate = Color(1.25, 1.25, 1.25, 1.0)
	)
	button.mouse_exited.connect(func():
		button.modulate = Color.WHITE
		button.scale = Vector2.ONE
	)
	button.button_down.connect(func():
		button.scale = Vector2(0.88, 0.88)
		button.modulate = Color(0.78, 0.82, 1.0, 1.0)
	)
	button.button_up.connect(func():
		button.scale = Vector2.ONE
		button.modulate = Color(1.25, 1.25, 1.25, 1.0) if button.is_hovered() else Color.WHITE
	)

func _on_time_updated(time_left: float, total_time: float):
	_update_clock(time_left, total_time)

func _on_day_changed(_new_day: int, _week: int, _day_in_week: int):
	_update_clock(GameCalendar.time_left, GameCalendar.DAY_DURATION_SECONDS)

func _update_clock(time_left: float, total_time: float):
	if time_label == null or total_time <= 0.0:
		return

	# Map the five-minute day timer to the 9 AM–5 PM workday.
	var day_progress = 1.0 - clampf(time_left / total_time, 0.0, 1.0)
	var minutes_since_start = int(day_progress * 8.0 * 60.0)
	var minute_of_day = 9 * 60 + minutes_since_start
	var hour_24 = minute_of_day / 60
	var minute = minute_of_day % 60
	var period = "AM" if hour_24 < 12 else "PM"
	var hour_12 = hour_24 % 12
	if hour_12 == 0:
		hour_12 = 12

	time_label.text = "Day %d, %d:%02d %s" % [GameCalendar.current_day, hour_12, minute, period]

# --- Power menu (Log Out / Shut Down) ---

func _build_power_menu():
	var scene := get_tree().current_scene
	if scene == null:
		return
	power_menu = Control.new()
	power_menu.name = "PowerMenu"
	power_menu.visible = false
	power_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	power_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Clicking anywhere outside the menu closes it.
	power_menu.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			close_power_menu()
	)
	scene.add_child(power_menu)

	power_menu_panel = TextureRect.new()
	var base := power_menu_panel as TextureRect
	base.texture = SHUTDOWN_BASE
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.stretch_mode = TextureRect.STRETCH_SCALE
	base.mouse_filter = Control.MOUSE_FILTER_STOP
	base.size = SHUTDOWN_BASE.get_size() * POWER_MENU_SCALE
	power_menu.add_child(base)

	# The base art is split into two rows by a divider at its vertical middle.
	var row_height := base.size.y * 0.5
	var logout := _power_menu_button(LOGOUT_BUTTON, 0.0, row_height)
	logout.pressed.connect(_on_logout_pressed)
	base.add_child(logout)
	var shutdown := _power_menu_button(SHUTDOWN_BUTTON, row_height, row_height)
	shutdown.pressed.connect(_on_shutdown_pressed)
	base.add_child(shutdown)

func _power_menu_button(texture: Texture2D, top: float, row_height: float) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = texture
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var button_size := texture.get_size() * POWER_MENU_SCALE
	var panel_width := SHUTDOWN_BASE.get_size().x * POWER_MENU_SCALE
	button.size = button_size
	button.position = Vector2((panel_width - button_size.x) * 0.5, top + (row_height - button_size.y) * 0.5)
	button.mouse_entered.connect(func(): button.modulate = Color(0.85, 0.83, 1.0))
	button.mouse_exited.connect(func(): button.modulate = Color.WHITE)
	return button

func _on_start_button_pressed():
	if power_menu == null:
		return
	if power_menu.visible:
		close_power_menu()
		return
	var button_rect := start_button.get_global_rect()
	power_menu_panel.position = Vector2(
		button_rect.position.x,
		button_rect.position.y - power_menu_panel.size.y - 10.0
	)
	power_menu.show()
	power_menu.move_to_front()

func close_power_menu():
	if power_menu:
		power_menu.hide()

## Log Out ends the shift early and goes to the next day (same as the end-of-shift logout).
func _on_logout_pressed():
	close_power_menu()
	if GameCalendar.is_advancing_day or GameCalendar.is_day_transition_active:
		return
	if GameCalendar.current_day >= 6:
		get_tree().quit()
		return
	GameCalendar.advance_to_next_day()

func _on_shutdown_pressed():
	close_power_menu()
	get_tree().quit()
