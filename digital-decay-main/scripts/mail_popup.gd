extends Control

signal unread_state_changed(has_unread: bool)

const INBOX_BASE = preload("res://assets/final/mails/inbox_base.png")
const EMAIL_BACKGROUND = preload("res://assets/final/mails/Email_bg.png")
const RETURN_BUTTON = preload("res://assets/final/mails/email_returnbutton.png")
const LONG_EMAIL_01 = preload("res://assets/final/mails/orientation_fulllength.png")
const UNREAD_ROW_IMAGES: Array[Texture2D] = [
	preload("res://assets/final/mails/unread/EmailUnread_01.png"),
	preload("res://assets/final/mails/unread/EmailUnread_02.png"),
	preload("res://assets/final/mails/unread/EmailUnread_03.png"),
	preload("res://assets/final/mails/unread/EmailUnread_04.png"),
	preload("res://assets/final/mails/unread/EmailUnread_05.png"),
	preload("res://assets/final/mails/unread/EmailUnread_06.png"),
	preload("res://assets/final/mails/unread/EmailUnread_07.png")
]
const READ_ROW_IMAGES: Array[Texture2D] = [
	preload("res://assets/final/mails/read/EmailRead01.png"),
	preload("res://assets/final/mails/read/EmailRead02.png"),
	preload("res://assets/final/mails/read/EmailRead03.png"),
	preload("res://assets/final/mails/read/EmailRead04.png"),
	preload("res://assets/final/mails/read/EmailRead05.png"),
	preload("res://assets/final/mails/read/EmailRead06.png"),
	preload("res://assets/final/mails/read/EmailRead07.png")
]
const FULL_EMAIL_IMAGES: Array[Texture2D] = [
	preload("res://assets/final/mails/emails_fullcontents/email_full_02.png"),
	preload("res://assets/final/mails/emails_fullcontents/email_full_03.png"),
	preload("res://assets/final/mails/emails_fullcontents/email_full_04.png"),
	preload("res://assets/final/mails/emails_fullcontents/email_full_05.png"),
	preload("res://assets/final/mails/emails_fullcontents/email_full_06.png"),
	preload("res://assets/final/mails/emails_fullcontents/email_full_07.png")
]

const WINDOW_SIZE := Vector2(400, 559)
const DETAIL_SIZE := Vector2(400, 552)

var popup_anchor: Control
var inbox_page: Control
var detail_page: Control
var inbox_scroll: ScrollContainer
var inbox_rows: VBoxContainer
var detail_background: TextureRect
var detail_image: TextureRect
var long_email_scroll: ScrollContainer
var long_email_content: TextureRect
var return_button: TextureButton
var embedded_return_button: Button
var read_status: Array[bool] = [false, false, false, false, false, false, false]
var available_email_numbers: Array[int] = [1, 2, 3]
var weekly_report_labels: Array[Label] = []

const WEEKLY_REPORT_EMAIL_INDEX: int = 6  # email_full_07 (Weekly Report: Week 1)
# Where each value starts on email_full_07.png (877 x 1211 px): end of the label + gap, line top.
const WEEKLY_REPORT_VALUE_POSITIONS: Array[Vector2] = [
	Vector2(362, 718), Vector2(455, 757), Vector2(344, 797), Vector2(360, 835)
]
const WEEKLY_REPORT_KEYS: Array[String] = ["archived", "discarded", "subject", "storage"]

func _ready():
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_pages()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	_grant_calendar_emails(GameCalendar.current_day)
	_emit_unread_state()

func receive_email(email_number: int) -> void:
	if email_number < 1 or email_number > UNREAD_ROW_IMAGES.size():
		return
	_add_email(email_number)
	_refresh_inbox_rows()

func toggle_for(_anchor_button: Control):
	if visible:
		hide()
		return
	popup_anchor = _anchor_button
	_show_inbox()
	_position_pages(popup_anchor)
	show()
	move_to_front()

func _build_pages():
	var dimmer = ColorRect.new()
	dimmer.color = Color(0.0, 0.0, 0.0, 0.45)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	inbox_page = Control.new()
	inbox_page.size = WINDOW_SIZE
	inbox_page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(inbox_page)
	var inbox_background = _make_texture_rect(INBOX_BASE, WINDOW_SIZE)
	inbox_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inbox_page.add_child(inbox_background)

	inbox_scroll = ScrollContainer.new()
	inbox_scroll.position = Vector2(14, 65)
	inbox_scroll.size = Vector2(372, 478)
	inbox_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inbox_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	inbox_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	inbox_page.add_child(inbox_scroll)
	inbox_rows = VBoxContainer.new()
	inbox_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inbox_rows.add_theme_constant_override("separation", 0)
	inbox_scroll.add_child(inbox_rows)
	_refresh_inbox_rows()

	detail_page = Control.new()
	detail_page.size = DETAIL_SIZE
	detail_page.visible = false
	detail_page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(detail_page)
	detail_background = _make_texture_rect(EMAIL_BACKGROUND, DETAIL_SIZE)
	detail_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_page.add_child(detail_background)

	detail_image = _make_texture_rect(null, DETAIL_SIZE)
	detail_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_page.add_child(detail_image)

	# Live values written next to the blank fields of the weekly report email.
	var art_scale := DETAIL_SIZE.x / 877.0
	for value_position in WEEKLY_REPORT_VALUE_POSITIONS:
		var value_label := Label.new()
		value_label.position = value_position * art_scale
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		value_label.add_theme_font_size_override("font_size", 12)
		value_label.add_theme_color_override("font_color", Color("#191824"))
		value_label.visible = false
		detail_page.add_child(value_label)
		weekly_report_labels.append(value_label)

	long_email_scroll = ScrollContainer.new()
	long_email_scroll.position = Vector2(24, 72)
	long_email_scroll.size = Vector2(361, 468)
	long_email_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	long_email_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	long_email_scroll.visible = false
	detail_page.add_child(long_email_scroll)
	long_email_content = _make_texture_rect(LONG_EMAIL_01, Vector2(344, 836))
	long_email_content.custom_minimum_size = Vector2(344, 836)
	long_email_content.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	long_email_content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	long_email_scroll.add_child(long_email_content)

	return_button = TextureButton.new()
	return_button.texture_normal = RETURN_BUTTON
	return_button.texture_hover = RETURN_BUTTON
	return_button.texture_pressed = RETURN_BUTTON
	return_button.ignore_texture_size = true
	return_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	return_button.position = Vector2(12, 18)
	return_button.size = Vector2(60, 38)
	return_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return_button.pressed.connect(_show_inbox)
	detail_page.add_child(return_button)

	embedded_return_button = Button.new()
	embedded_return_button.position = Vector2(20, 30)
	embedded_return_button.size = Vector2(60, 38)
	embedded_return_button.focus_mode = Control.FOCUS_NONE
	embedded_return_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	embedded_return_button.text = ""
	embedded_return_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	embedded_return_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	embedded_return_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	embedded_return_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	embedded_return_button.pressed.connect(_show_inbox)
	detail_page.add_child(embedded_return_button)

func _show_inbox():
	if inbox_page == null:
		return
	inbox_page.visible = true
	detail_page.visible = false
	_refresh_inbox_rows()

func _refresh_inbox_rows():
	if inbox_rows == null:
		return
	for child in inbox_rows.get_children():
		child.queue_free()
	# Newest email at the top.
	var newest_first := available_email_numbers.duplicate()
	newest_first.reverse()
	for email_number in newest_first:
		var index: int = email_number - 1
		var row = TextureButton.new()
		row.ignore_texture_size = true
		row.stretch_mode = TextureButton.STRETCH_SCALE
		row.custom_minimum_size = Vector2(372, 90)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.texture_normal = READ_ROW_IMAGES[index] if read_status[index] else UNREAD_ROW_IMAGES[index]
		row.texture_hover = row.texture_normal
		row.texture_pressed = row.texture_normal
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.pressed.connect(_open_email.bind(index))
		inbox_rows.add_child(row)
	_emit_unread_state()


func _grant_calendar_emails(day_number: int) -> void:
	if day_number >= 6:
		_add_email(6)
		_add_email(7)

func _add_email(email_number: int) -> void:
	if not available_email_numbers.has(email_number):
		available_email_numbers.append(email_number)
		available_email_numbers.sort()

func _on_day_changed(day_number: int, _week: int, _day_in_week: int):
	_grant_calendar_emails(day_number)
	_refresh_inbox_rows()

func has_unread_messages() -> bool:
	for email_number in available_email_numbers:
		var index := email_number - 1
		if not read_status[index]:
			return true
	return false

func _emit_unread_state():
	unread_state_changed.emit(has_unread_messages())

func _open_email(index: int):
	read_status[index] = true
	_emit_unread_state()
	inbox_page.visible = false
	detail_page.visible = true
	detail_image.visible = index > 0
	long_email_scroll.visible = index == 0
	return_button.visible = index == 0
	embedded_return_button.visible = index > 0
	if index == 0:
		long_email_content.texture = LONG_EMAIL_01
		long_email_scroll.scroll_vertical = 0
	else:
		detail_image.texture = FULL_EMAIL_IMAGES[index - 1]
	_update_weekly_report_values(index == WEEKLY_REPORT_EMAIL_INDEX)

func _update_weekly_report_values(show_values: bool) -> void:
	var report: Dictionary = FileManager.last_weekly_report
	for i in range(weekly_report_labels.size()):
		var value_label := weekly_report_labels[i]
		value_label.visible = show_values
		value_label.text = str(report.get(WEEKLY_REPORT_KEYS[i], "—"))

func _make_texture_rect(texture: Texture2D, rect_size: Vector2) -> TextureRect:
	var texture_rect = TextureRect.new()
	texture_rect.texture = texture
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	texture_rect.size = rect_size
	return texture_rect

func _position_pages(anchor_button: Control):
	var screen_size = get_viewport_rect().size
	var anchor_rect = anchor_button.get_global_rect()
	var inbox_scale = _fit_scale(screen_size, WINDOW_SIZE)
	var detail_scale = _fit_scale(screen_size, DETAIL_SIZE)
	inbox_page.scale = Vector2.ONE * inbox_scale
	detail_page.scale = Vector2.ONE * detail_scale
	var inbox_size = WINDOW_SIZE * inbox_scale
	var detail_size = DETAIL_SIZE * detail_scale
	inbox_page.position = _anchor_position(screen_size, inbox_size, anchor_rect)
	detail_page.position = _anchor_position(screen_size, detail_size, anchor_rect)

func _anchor_position(screen_size: Vector2, page_size: Vector2, anchor_rect: Rect2) -> Vector2:
	var target = Vector2(anchor_rect.end.x - page_size.x, anchor_rect.position.y - page_size.y - 10.0)
	var max_x = maxf(8.0, screen_size.x - page_size.x - 8.0)
	var max_y = maxf(8.0, screen_size.y - page_size.y - 8.0)
	return Vector2(clampf(target.x, 8.0, max_x), clampf(target.y, 8.0, max_y))

func _fit_scale(screen_size: Vector2, page_size: Vector2) -> float:
	var horizontal_scale = (screen_size.x - 32.0) / page_size.x
	var vertical_scale = (screen_size.y - 32.0) / page_size.y
	return maxf(0.1, minf(1.0, minf(horizontal_scale, vertical_scale)))

func _on_viewport_size_changed():
	if visible and is_instance_valid(popup_anchor):
		_reposition_after_resize()

func _reposition_after_resize():
	await get_tree().process_frame
	if visible and is_instance_valid(popup_anchor):
		_position_pages(popup_anchor)

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var active_page = detail_page if detail_page.visible else inbox_page
		if not active_page.get_global_rect().has_point(event.global_position):
			hide()
			accept_event()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide()
		accept_event()
