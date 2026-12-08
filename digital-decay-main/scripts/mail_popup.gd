extends WidgetPopup

## Inbox widget. Rows use the *_Inbox / *_Inbox_read art (newest first, hover
## tint #f1f0f6); opening an email slides the reading page in from the right
## (.38 s, cubic-bezier(.25,.9,.3,1)) and the back button slides it out again.

signal unread_state_changed(has_unread: bool)

const CARD_ART := Vector2(880, 1212)
const CARD_POSITION_ART := Vector2(2995, 1212)   # centred over the mail icon (x 3435)
const ROOT := "res://assets/final/widgets/mail/"
const INBOX_BACKGROUND = preload("res://assets/final/widgets/mail/Email_bg.png")
const READING_BACKGROUND = preload("res://assets/final/widgets/mail/EmailOpen_bg.png")
const BACK_BUTTON = preload("res://assets/final/widgets/mail/EmailOpen_button.png")

## Email number (1-7) -> art name. The order matches the story events.
const EMAIL_ART: Array[String] = [
	"MargaretMercer01",   # 1 Orientation
	"AntonioSerra01",     # 2 Welcome!
	"BryanAbrams01",      # 3 Hey
	"AntonioSerra02",     # 4 Thunder Storm!!
	"BryanAbrams02",      # 5 Damn
	"ITSupport01",        # 6 Increased Suspicious Activities
	"ArchiveSystem01",    # 7 Weekly Report: Week 1
	"ITSupport02",        # 8 Malicious Files Detected in the Main Archive (Day 6, only if a virus was archived)
]
const BREACH_NOTICE_NUMBER: int = 8
const WEEKLY_REPORT_INDEX: int = 6

# Layout (art px, relative to the card)
const LIST_RECT := Rect2(20, 146, 840, 1032)
const ROW_HOVER_COLOR := Color("#f1f0f6")
const BACK_POSITION := Vector2(60, 52)
const READING_RECT := Rect2(20, 152, 840, 1032)
const READING_WIDTH: float = 740.0
const READING_BOTTOM_MARGIN: float = 56.0
const SLIDE_TIME: float = 0.38

# Weekly report values on Vector_Open (750 px art shown 740 wide): left edge just
# after each label, cap top. Same size/colour as the labels.
const WEEKLY_REPORT_VALUE_POSITIONS: Array[Vector2] = [
	Vector2(288, 576), Vector2(308, 615), Vector2(340, 653), Vector2(315, 692),
	Vector2(343, 729), Vector2(339, 768), Vector2(278, 806), Vector2(288, 845),
]
const WEEKLY_REPORT_KEYS: Array[String] = ["archived", "discarded", "lost", "integrity", "breaches", "backups", "subject", "storage"]
const WEEKLY_REPORT_FONT_ART: float = 30.0
const WEEKLY_REPORT_TEXT := Color("#1e1e1e")
const WEEKLY_REPORT_ALERT := Color("#e0103a")   # breaches above 0

var read_status: Array[bool] = [false, false, false, false, false, false, false, false]
var available_email_numbers: Array[int] = [1, 2, 3]
var unread_textures: Array[Texture2D] = []
var read_textures: Array[Texture2D] = []
var open_textures: Array[Texture2D] = []

var inbox_rows: VBoxContainer
var reading_page: Control
var reading_scroll: ScrollContainer
var reading_image: TextureRect
var weekly_report_labels: Array[Label] = []
var reading_open: bool = false
var slide_tween: Tween

# New-mail chime. Emails that arrive while the start/loading/login screen is up
# (Day 1's first three, the Day 6 report) share one chime when the desk appears.
var notification_player: AudioStreamPlayer
var notification_pending: bool = true   # Day 1 inbox
var start_screen: Control


func _build_card() -> void:
	card.position = UIArt.px(CARD_POSITION_ART)
	card.size = UIArt.px(CARD_ART)
	card.clip_contents = true
	for art_name in EMAIL_ART:
		unread_textures.append(load(_inbox_row_path(art_name, "_Inbox")))
		read_textures.append(load(_inbox_row_path(art_name, "_Inbox_read")))
		var open_path := ROOT + ("Vector_Open.png" if art_name == "ArchiveSystem01" else "Email%s_Open.png" % art_name)
		open_textures.append(load(open_path))

	card.add_child(_card_background(INBOX_BACKGROUND, CARD_ART))
	var list_scroll := _hidden_scroll(LIST_RECT)
	card.add_child(list_scroll)
	inbox_rows = VBoxContainer.new()
	inbox_rows.add_theme_constant_override("separation", 0)
	inbox_rows.custom_minimum_size.x = UIArt.px(LIST_RECT.size.x)
	list_scroll.add_child(inbox_rows)

	# Reading page: starts off to the right (translateX(102%)).
	reading_page = Control.new()
	reading_page.size = UIArt.px(CARD_ART)
	reading_page.mouse_filter = Control.MOUSE_FILTER_STOP
	reading_page.visible = false
	card.add_child(reading_page)
	reading_page.add_child(_card_background(READING_BACKGROUND, CARD_ART))
	reading_scroll = _hidden_scroll(READING_RECT)
	reading_page.add_child(reading_scroll)
	var reading_column := Control.new()
	reading_column.mouse_filter = Control.MOUSE_FILTER_PASS
	reading_scroll.add_child(reading_column)
	reading_image = TextureRect.new()
	reading_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	reading_image.stretch_mode = TextureRect.STRETCH_SCALE
	reading_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reading_image.position = Vector2(UIArt.px((READING_RECT.size.x - READING_WIDTH) * 0.5), 0.0)
	reading_column.add_child(reading_image)
	for value_position in WEEKLY_REPORT_VALUE_POSITIONS:
		var value_label := UIArt.label("", WEEKLY_REPORT_FONT_ART, WEEKLY_REPORT_TEXT)
		var font_size: int = value_label.get_theme_font_size("font_size")
		value_label.position = Vector2(UIArt.px(value_position.x), UIArt.px(value_position.y) - 0.242 * font_size)
		value_label.visible = false
		reading_image.add_child(value_label)
		weekly_report_labels.append(value_label)
	var back := UIArt.texture_button(BACK_BUTTON)
	back.position = UIArt.px(BACK_POSITION)
	back.pressed.connect(_close_reading_page)
	back.mouse_entered.connect(_on_back_hover.bind(back, true))
	back.mouse_exited.connect(_on_back_hover.bind(back, false))
	reading_page.add_child(back)

	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	_grant_calendar_emails(GameCalendar.current_day)
	_refresh_inbox_rows()
	notification_player = AudioStreamPlayer.new()
	notification_player.stream = load("res://assets/audio/sfx/email_notification.mp3")
	add_child(notification_player)
	_connect_start_screen.call_deferred()


func _connect_start_screen() -> void:
	start_screen = get_parent().get_node_or_null("StartScreenController")
	if start_screen:
		start_screen.visibility_changed.connect(_on_start_screen_visibility_changed)
	if not _desk_hidden():
		_flush_notification()


func _desk_hidden() -> bool:
	return start_screen != null and start_screen.visible


func _on_start_screen_visibility_changed() -> void:
	if not _desk_hidden():
		_flush_notification()


func _notify_new_mail() -> void:
	notification_pending = true
	if not _desk_hidden():
		_flush_notification()


func _flush_notification() -> void:
	if not notification_pending:
		return
	notification_pending = false
	notification_player.stop()
	notification_player.play()


func _before_open() -> void:
	_set_reading_open(false, true)
	_refresh_inbox_rows()


# --- Public API ----------------------------------------------------------------

func receive_email(email_number: int) -> void:
	if email_number < 1 or email_number > EMAIL_ART.size():
		return
	if _add_email(email_number):
		_notify_new_mail()
	_refresh_inbox_rows()


func has_unread_messages() -> bool:
	return unread_count() > 0


func unread_count() -> int:
	var count := 0
	for email_number in available_email_numbers:
		if not read_status[email_number - 1]:
			count += 1
	return count


# --- Inbox -------------------------------------------------------------------

func _refresh_inbox_rows() -> void:
	if inbox_rows == null:
		return
	for child in inbox_rows.get_children():
		child.queue_free()
	var newest_first := available_email_numbers.duplicate()
	newest_first.reverse()
	for email_number in newest_first:
		var index: int = email_number - 1
		var texture: Texture2D = read_textures[index] if read_status[index] else unread_textures[index]
		var row := Button.new()
		row.flat = true
		row.focus_mode = Control.FOCUS_NONE
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.custom_minimum_size = UIArt.px(Vector2(LIST_RECT.size.x, texture.get_height()))
		var empty := StyleBoxEmpty.new()
		var hover := StyleBoxFlat.new()
		hover.bg_color = ROW_HOVER_COLOR
		hover.set_corner_radius_all(int(UIArt.px(32.0)))
		row.add_theme_stylebox_override("normal", empty)
		row.add_theme_stylebox_override("focus", empty)
		row.add_theme_stylebox_override("hover", hover)
		row.add_theme_stylebox_override("pressed", hover)
		var image := UIArt.texture_rect(texture)
		row.add_child(image)
		row.pressed.connect(_open_email.bind(index))
		inbox_rows.add_child(row)
	unread_state_changed.emit(has_unread_messages())


## Returns true if any email was new.
func _grant_calendar_emails(day_number: int) -> bool:
	var added := false
	if day_number >= 6:
		added = _add_email(6) or added
		added = _add_email(7) or added
		# IT's security notice only goes out if a malicious file reached the main archive.
		if int(FileManager.last_weekly_report.get("breaches", 0)) > 0:
			added = _add_email(BREACH_NOTICE_NUMBER) or added
	return added


## Inbox row art; until EmailITSupport02's rows exist, IT Support's first rows stand in.
func _inbox_row_path(art_name: String, suffix: String) -> String:
	var path := ROOT + "Email%s%s.png" % [art_name, suffix]
	if not ResourceLoader.exists(path) and art_name == "ITSupport02":
		path = ROOT + "EmailITSupport01%s.png" % suffix
	return path


func _add_email(email_number: int) -> bool:
	if available_email_numbers.has(email_number):
		return false
	available_email_numbers.append(email_number)
	available_email_numbers.sort()
	return true


func _on_day_changed(day_number: int, _week: int, _day_in_week: int) -> void:
	if _grant_calendar_emails(day_number):
		_notify_new_mail()
	_refresh_inbox_rows()


# --- Reading page ----------------------------------------------------------------

func _open_email(index: int) -> void:
	read_status[index] = true
	var texture := open_textures[index]
	reading_image.texture = texture
	var art_height := READING_WIDTH * texture.get_height() / texture.get_width()
	reading_image.size = UIArt.px(Vector2(READING_WIDTH, art_height))
	var column: Control = reading_image.get_parent()
	column.custom_minimum_size = UIArt.px(Vector2(READING_RECT.size.x, art_height + READING_BOTTOM_MARGIN))
	reading_scroll.scroll_vertical = 0
	_update_weekly_report_values(index == WEEKLY_REPORT_INDEX)
	_refresh_inbox_rows()
	_set_reading_open(true)


func _close_reading_page() -> void:
	_set_reading_open(false)


func _set_reading_open(open: bool, instant: bool = false) -> void:
	reading_open = open
	if slide_tween:
		slide_tween.kill()
	var hidden_x: float = UIArt.px(CARD_ART.x) * 1.02
	var target_x: float = 0.0 if open else hidden_x
	if instant:
		reading_page.position.x = target_x
		reading_page.visible = open
		return
	reading_page.visible = true
	if open:
		reading_page.position.x = hidden_x
	var start_x := reading_page.position.x
	var slide := func(t: float) -> void:
		reading_page.position.x = lerpf(start_x, target_x, WidgetPopup._cubic_bezier(Vector4(0.25, 0.9, 0.3, 1.0), t))
	slide_tween = create_tween()
	slide_tween.tween_method(slide, 0.0, 1.0, SLIDE_TIME)
	if not open:
		slide_tween.finished.connect(_hide_reading_page)


func _hide_reading_page() -> void:
	if not reading_open:
		reading_page.visible = false


func _update_weekly_report_values(show_values: bool) -> void:
	var report: Dictionary = FileManager.last_weekly_report
	for i in range(weekly_report_labels.size()):
		var key := WEEKLY_REPORT_KEYS[i]
		weekly_report_labels[i].visible = show_values
		weekly_report_labels[i].text = str(report.get(key, "—"))
		var alert := key == "breaches" and int(report.get(key, 0)) > 0
		weekly_report_labels[i].add_theme_color_override("font_color", WEEKLY_REPORT_ALERT if alert else WEEKLY_REPORT_TEXT)


func _on_back_hover(button: TextureButton, hovering: bool) -> void:
	button.self_modulate = Color(0.9, 0.9, 0.95) if hovering else Color.WHITE


# --- Helpers -------------------------------------------------------------------

func _hidden_scroll(rect: Rect2) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.position = UIArt.px(rect.position)
	scroll.size = UIArt.px(rect.size)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	return scroll
