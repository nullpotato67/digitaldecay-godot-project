extends Control

## Warning cards shown after a Full Storage Scan: one per High risk (including
## any file with a virus) or Moderate risk file. All cards appear at once in
## scattered spots (FullStorageScan reference), can be dragged, and each has
## its own Dismiss button. The overlay itself lets clicks through.

signal all_dismissed

const HIGH_BG = preload("res://assets/final/popups/HighriskPopup_bg.png")
const HIGH_DISMISS = preload("res://assets/final/popups/HighriskPopup_Dismiss_button.png")
const MODERATE_BG = preload("res://assets/final/popups/ModerateriskPopup_bg.png")
const MODERATE_DISMISS = preload("res://assets/final/popups/ModerateriskPopup_Dismiss_button.png")

# Measured on the art (background includes a 40px shadow margin).
const TITLE_CENTER_Y: float = 255.0
const VALUE_RIGHT_X: float = 858.0
const ROW_CENTERS_Y: Array[float] = [360.0, 452.0, 545.0, 638.0, 731.0, 824.0, 917.0]
const DISMISS_POSITION := Vector2(100.0, 988.0)
const TEXT_ART_PX: float = 46.0
# Card spots from the reference (1120 x 630 frame), scaled to 1920 x 1080.
const SPOTS: Array[Vector2] = [Vector2(24, 52), Vector2(262, 90), Vector2(500, 56), Vector2(870, 110), Vector2(120, 300), Vector2(580, 300), Vector2(370, 200), Vector2(760, 330)]
const SPOT_SCALE: float = 1920.0 / 1120.0

var _cards: Array[Control] = []
var _dragging: Control = null
var _drag_offset := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## Show cards for these files (already verified by the scan).
func show_files(files: Array[FileItem]) -> void:
	var high: Array[FileItem] = []
	var moderate: Array[FileItem] = []
	for file in files:
		match file.snapshot_risk:
			GameBalance.RISK_HIGH:
				high.append(file)
			GameBalance.RISK_MODERATE:
				moderate.append(file)
	var queue: Array[FileItem] = []
	queue.append_array(high)
	queue.append_array(moderate)
	if queue.is_empty():
		if _cards.is_empty():
			all_dismissed.emit()
		return
	# Sit above every other screen so the cards stay after Manage Storage closes.
	var scene := get_tree().current_scene
	if scene and get_parent() != scene:
		reparent(scene)
	show()
	move_to_front()
	var viewport_size := get_viewport_rect().size
	# Reverse so the first (most urgent) card ends up on top.
	for i in range(queue.size() - 1, -1, -1):
		var card := _build_card(queue[i])
		add_child(card)
		var spot: Vector2 = SPOTS[(_cards.size()) % SPOTS.size()] * SPOT_SCALE
		card.position = Vector2(
			clampf(spot.x, 0.0, maxf(0.0, viewport_size.x - card.size.x)),
			clampf(spot.y, 0.0, maxf(0.0, viewport_size.y - card.size.y)))
		_cards.append(card)


func dismiss_all() -> void:
	for card in _cards:
		if is_instance_valid(card):
			card.queue_free()
	_cards.clear()
	hide()


func _dismiss(card: Control) -> void:
	_cards.erase(card)
	card.queue_free()
	if _cards.is_empty():
		hide()
		all_dismissed.emit()


func _on_card_input(event: InputEvent, card: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = card
			_drag_offset = card.get_global_mouse_position() - card.global_position
			card.move_to_front()
		else:
			_dragging = null
	elif event is InputEventMouseMotion and _dragging == card:
		var viewport_size := get_viewport_rect().size
		var target := card.get_global_mouse_position() - _drag_offset
		card.global_position = Vector2(
			clampf(target.x, -card.size.x * 0.5, viewport_size.x - card.size.x * 0.5),
			clampf(target.y, 0.0, viewport_size.y - 40.0))


func _build_card(file: FileItem) -> Control:
	var high := file.snapshot_risk == GameBalance.RISK_HIGH
	var background := UIArt.texture_rect(HIGH_BG if high else MODERATE_BG)
	var title_color := Color.WHITE if high else Color("#1b1a22")
	var value_color := Color.WHITE if high else Color("#1b1a22")
	var status_color := Color.WHITE if high else Color("#f5c518")

	var title := UIArt.label(file.title, 54.0, title_color, UIArt.font_bold())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title.size = Vector2(UIArt.px(800.0), UIArt.px(80.0))
	title.position = Vector2(UIArt.px(82.0), UIArt.px(TITLE_CENTER_Y - 40.0))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIArt.fit_file_name(title, file.title)
	background.add_child(title)

	var values := [
		"%.0f%%" % file.snapshot_integrity,
		file.snapshot_format_status,
		str(file.snapshot_backups),
		_last_verified_text(file),
		"1 Found" if file.snapshot_threat_detected else "None",
		"%s risk" % file.snapshot_risk,
		GameBalance.storage_name(file.stored_location) if not file.stored_location.is_empty() else "Incoming Files",
	]
	for i in range(values.size()):
		var is_status := i == 5
		var value := UIArt.label(values[i], TEXT_ART_PX, status_color if is_status else value_color, UIArt.font_bold() if is_status else UIArt.font_regular())
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.size = Vector2(UIArt.px(480.0), UIArt.px(80.0))
		value.position = Vector2(UIArt.px(VALUE_RIGHT_X - 480.0), UIArt.px(ROW_CENTERS_Y[i] - 40.0))
		background.add_child(value)

	var dismiss := UIArt.texture_button(HIGH_DISMISS if high else MODERATE_DISMISS)
	dismiss.position = UIArt.px(DISMISS_POSITION)
	dismiss.pressed.connect(_dismiss.bind(background))
	background.add_child(dismiss)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	background.mouse_default_cursor_shape = Control.CURSOR_MOVE
	background.gui_input.connect(_on_card_input.bind(background))
	return background


func _last_verified_text(file: FileItem) -> String:
	if file.snapshot_day < 0:
		return "Never"
	if file.snapshot_day == GameCalendar.current_day:
		return "Today"
	return "Day %d" % file.snapshot_day
