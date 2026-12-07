extends Control

## Full-screen overlay that shows one warning card per risky file after a Full
## Storage Scan. High risk (including any file with a virus) comes first, then
## Moderate risk. Dismiss shows the next file.

signal all_dismissed

const HIGH_BG = preload("res://assets/final/popups/HighriskPopup_bg.png")
const HIGH_DISMISS = preload("res://assets/final/popups/HighriskPopup_Dismiss_button.png")
const MODERATE_BG = preload("res://assets/final/popups/ModerateriskPopup_bg.png")
const MODERATE_DISMISS = preload("res://assets/final/popups/ModerateriskPopup_Dismiss_button.png")

# Measured on the 4x art (background includes a 40px shadow margin).
const TITLE_CENTER_Y: float = 255.0
const VALUE_RIGHT_X: float = 858.0
const ROW_CENTERS_Y: Array[float] = [360.0, 452.0, 545.0, 638.0, 731.0, 824.0, 917.0]
const DISMISS_POSITION := Vector2(100.0, 988.0)
const TEXT_ART_PX: float = 46.0

var _queue: Array[FileItem] = []
var _card: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.12, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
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
	_queue.clear()
	_queue.append_array(high)
	_queue.append_array(moderate)
	if _queue.is_empty():
		all_dismissed.emit()
		return
	show()
	move_to_front()
	_show_next()


func _show_next() -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	if _queue.is_empty():
		hide()
		all_dismissed.emit()
		return
	_card = _build_card(_queue.pop_front())
	add_child(_card)
	_card.position = (get_viewport_rect().size - _card.size) * 0.5


func _build_card(file: FileItem) -> Control:
	var high := file.snapshot_risk == GameBalance.RISK_HIGH
	var background := UIArt.texture_rect(HIGH_BG if high else MODERATE_BG)
	var title_color := Color.WHITE if high else Color("#1b1a22")
	var value_color := Color.WHITE if high else Color("#1b1a22")
	var status_color := Color.WHITE if high else Color("#f5c518")

	var title := UIArt.label(file.title, 54.0, title_color, UIArt.FONT_BOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title.size = Vector2(UIArt.px(800.0), UIArt.px(80.0))
	title.position = Vector2(UIArt.px(82.0), UIArt.px(TITLE_CENTER_Y - 40.0))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
		var value := UIArt.label(values[i], TEXT_ART_PX, status_color if is_status else value_color, UIArt.FONT_BOLD if is_status else UIArt.FONT_REGULAR)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.size = Vector2(UIArt.px(480.0), UIArt.px(80.0))
		value.position = Vector2(UIArt.px(VALUE_RIGHT_X - 480.0), UIArt.px(ROW_CENTERS_Y[i] - 40.0))
		background.add_child(value)

	var dismiss := UIArt.texture_button(HIGH_DISMISS if high else MODERATE_DISMISS)
	dismiss.position = UIArt.px(DISMISS_POSITION)
	dismiss.pressed.connect(_show_next)
	background.add_child(dismiss)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	return background


func _last_verified_text(file: FileItem) -> String:
	if file.snapshot_day < 0:
		return "Never"
	if file.snapshot_day == GameCalendar.current_day:
		return "Today"
	return "Day %d" % file.snapshot_day
