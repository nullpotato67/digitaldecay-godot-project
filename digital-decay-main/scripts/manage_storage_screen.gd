extends Control

## Manage Storage window, built from the ManageStorage art (StorageStats /
## FullStorageScan). All layout constants are art px measured on the refs
## (window = 2873 x 1655; the *_bg images add a 24 px shadow margin).

signal repair_storage_requested(drive: StorageItemCard)
signal begin_scan_requested

const ROOT := "res://assets/final/manage/"
const DRIVE_ASSET_NAMES: Array[String] = ["InternalDrive", "ExternalDrive", "CloudStorage", "LocalServer", "USB"]
const DRIVE_IDS: Array[String] = ["internal", "external", "cloud", "local", "usb"]

const WINDOW_SIZE := Vector2(2873, 1655)
const BG_MARGIN := Vector2(24, 24)
const TEXT_DARK := Color("#1d1d24")
const TEXT_MUTED := Color("#6e6e78")
const ACCENT := Color("#585cf5")
const RING_TRACK := Color("#c3bcd3")
const CLOSE_COLOR := Color("#ff0f6f")
const CLOSE_LOCKED_COLOR := Color("#d3cfdd")

# Header
const CLOSE_CENTER := Vector2(2805, 66)
const CLOSE_RADIUS: float = 25.0
const TAB_STATS_POS := Vector2(1062, 27)
const TAB_SCAN_POS := Vector2(1404, 27)
const TAB_SCAN_SELECTED_POS := Vector2(1405, 29)
const TAB_STATS_PILL := Rect2(1062, 27, 336, 80)    # white box behind the selected tab
const TAB_SCAN_PILL := Rect2(1405, 29, 404, 76)
const TAB_PILL_COLOR := Color8(245, 241, 253)
const TAB_GLIDE_SECONDS: float = 0.3
const TAB_STATS_UNSELECTED_POS := Vector2(1058, 29)

# Storage Stats
const SIDE_X: float = 32.0
const SIDE_CENTERS_Y: Array[float] = [321.0, 420.0, 520.0, 620.0, 719.0]
const SIDE_SIZE_RIGHT_X: float = 657.0
const USED_TEXT_RIGHT := Vector2(2790, 371)    # x = right edge, y = cap top
const BAR_POS := Vector2(802, 433)
const BAR_SIZE := Vector2(1992, 96)
const BAR_TRACK_COLOR := Color8(194, 188, 210)
const BAR_FILL_COLOR := Color8(88, 93, 246)
const DEGRADATION_TITLE_POS := Vector2(2203, 701)   # cap top-left
const METRIC_POSITIONS: Array[Vector2] = [Vector2(846, 768), Vector2(1524, 768), Vector2(2200, 768)]
const RATING_CENTERS_Y: Array[float] = [982.0, 1093.0, 1203.0, 1314.0]
const RATING_SEGMENT_X: Array[float] = [1253.0, 1539.0, 1823.0, 2106.0, 2392.0]
const REPAIR_BUTTON_POS := Vector2(2384, 1502)
# Repair confirmation (card at 806,490; Internal Drive art includes a 200 px shadow)
const REPAIR_CARD_POS := Vector2(806, 490)
const REPAIR_CANCEL_POS := Vector2(970, 978)
const REPAIR_CONFIRM_POS := Vector2(1473, 978)
const REPAIR_ESTIMATE_CENTER := Vector2(1437, 880)
const REPAIR_ESTIMATE_CAP_TOP: float = 860.0   # card body line cap top (812) + one line

# Full Storage Scan
const SCAN_ROW_CENTERS_Y: Array[float] = [333.0, 467.0, 600.0]
const SCAN_ROW_RECT_X := Vector2(77, 1675)      # left, right
const SCAN_ROW_HEIGHT: float = 130.0
const SCAN_COUNT_RIGHT_X: float = 1548.0
const RING_CENTER := Vector2(2312, 697)
const RING_DIAMETER: float = 748.0
const RING_WIDTH: float = 58.0
const RING_TEXT_CENTER_Y: float = 655.0
const SCAN_BUTTON_POS := Vector2(2102, 1161)
const ESTIMATE_CENTER := Vector2(2312, 1307)
const SCAN_CONFIRM_POS := Vector2(606, 290)
const CONFIRM_CANCEL_POS := Vector2(969, 979)
const CONFIRM_BEGIN_POS := Vector2(1477, 979)


class ScanRing extends Control:
	const RING_COLOR := Color("#585cf5")
	const RING_ART_WIDTH: float = 58.0
	var progress: float = 0.0
	var show_dot: bool = true

	func set_progress(value: float) -> void:
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var width: float = UIArt.px(RING_ART_WIDTH)
		var radius := minf(size.x, size.y) * 0.5 - width * 0.5
		var start := -PI * 0.5
		if progress > 0.0:
			var end := start + TAU * progress
			draw_arc(center, radius, start, end, maxi(2, int(ceil(128.0 * progress))), RING_COLOR, width, true)
			draw_circle(center + Vector2(cos(start), sin(start)) * radius, width * 0.5, RING_COLOR)
			draw_circle(center + Vector2(cos(end), sin(end)) * radius, width * 0.5, RING_COLOR)
		elif show_dot:
			draw_circle(center + Vector2(cos(start), sin(start)) * radius, width * 0.42, RING_COLOR)


class CloseDot extends Control:
	var color := Color("#ff0f6f")

	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, color)


var drive_cards: Array[StorageItemCard] = []
var selected_drive: StorageItemCard
var window: Control
var close_dot: CloseDot
var tab_stats_button: TextureButton
var tab_pill: Panel
var tab_pill_tween: Tween
var tab_scan_button: TextureButton
var stats_page: Control
var scan_page: Control
var stats_background: TextureRect
var side_buttons: Array[TextureButton] = []
var side_size_labels: Array[Label] = []
var used_label: Label
var bar_fill: Panel
var metric_labels: Array[Label] = []
var rating_segments: Array = []   # [row] -> Array[TextureRect]
var repair_button: TextureButton
var repair_status_label: Label
var repair_overlay: Control
var repair_card: TextureRect
var repair_estimate_label: Label
var pending_repair_drive: StorageItemCard

var scan_background: TextureRect
var scan_row_check: TextureRect
var scan_count_labels: Array[Label] = []
var scan_ring: ScanRing
var ring_big_label: Label
var scan_button: TextureButton
var scan_estimate_label: Label
var scan_confirmation_overlay: Control
var risk_popup: Control

var scan_option: int = 0          # 0 all, 1 never verified, 2 not verified in 2+ days
var scan_state: String = "idle"   # idle / running / done
var is_scanning: bool = false
var scan_elapsed_seconds: float = 0.0
var scan_duration_seconds: float = 0.0
var scan_queue: Array[FileItem] = []
var ui_refresh_elapsed: float = 0.0

var GRAPH_TEXTURES: Array[Texture2D] = []


func _ready() -> void:
	visible = false
	GRAPH_TEXTURES = [load(ROOT + "graph0.png"), load(ROOT + "graph1.png"), load(ROOT + "graph2.png")]
	_build_interface()
	GameCalendar.power_outage.connect(_on_power_outage)


func _process(delta: float) -> void:
	if is_scanning and GameCalendar.is_timer_running:
		scan_elapsed_seconds += delta * GameCalendar.time_scale
		var scan_progress := clampf(scan_elapsed_seconds / scan_duration_seconds, 0.0, 1.0)
		scan_ring.set_progress(scan_progress)
		ring_big_label.text = "%d%%" % int(floor(scan_progress * 100.0))
		if scan_elapsed_seconds >= scan_duration_seconds:
			_complete_full_scan()
	if visible and stats_page.visible:
		ui_refresh_elapsed += delta
		if ui_refresh_elapsed >= 0.25:
			ui_refresh_elapsed = 0.0
			_update_repair_controls()


# --- Opening / closing -------------------------------------------------------

func open_manage_storage(drives: Array[StorageItemCard]) -> void:
	drive_cards = drives
	for drive in drive_cards:
		if drive and not drive.repair_state_changed.is_connected(_on_drive_repair_state_changed):
			drive.repair_state_changed.connect(_on_drive_repair_state_changed)
	selected_drive = null
	for drive in drive_cards:
		if drive and not drive.is_repairing and not drive.is_weather_unavailable:
			selected_drive = drive
			break
	if selected_drive == null and not drive_cards.is_empty():
		selected_drive = drive_cards[0]
	_show_stats_page()
	show()
	move_to_front()


## Close button: cancels a running scan; the scan page goes back to its
## default state ("N Files selected") for the next visit.
func close_manage_storage() -> void:
	if is_scanning:
		_cancel_full_scan()
	_reset_scan_to_default()
	hide()


## Close everything immediately (new day / computer crash), cancelling any scan.
func force_close() -> void:
	if is_scanning:
		_cancel_full_scan()
	if scan_confirmation_overlay:
		scan_confirmation_overlay.hide()
	if repair_overlay:
		repair_overlay.hide()
	if risk_popup:
		risk_popup.dismiss_all()
	_reset_scan_to_default()
	if stats_page:
		_show_stats_page()
	hide()


# --- Building ----------------------------------------------------------------

func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.11, 0.09, 0.2, 0.28)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(backdrop)
	add_child(backdrop)

	window = Control.new()
	window.size = UIArt.px(WINDOW_SIZE)
	window.position = (Vector2(1920, 1080) - window.size) * 0.5
	add_child(window)
	resized.connect(_center_window)

	stats_page = _build_stats_page()
	window.add_child(stats_page)
	scan_page = _build_scan_page()
	window.add_child(scan_page)

	# Header controls (shared by both pages).
	# Tabs: text-only art as buttons (no hover effect) over a white pill that
	# glides to the selected tab.
	tab_pill = Panel.new()
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = TAB_PILL_COLOR
	pill_style.set_corner_radius_all(int(round(UIArt.px(14.0))))
	pill_style.anti_aliasing = true
	tab_pill.add_theme_stylebox_override("panel", pill_style)
	tab_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_pill.position = UIArt.px(TAB_STATS_PILL.position)
	tab_pill.size = UIArt.px(TAB_STATS_PILL.size)
	window.add_child(tab_pill)
	tab_stats_button = UIArt.texture_button(load(ROOT + "tab_stats.png"))
	tab_stats_button.position = UIArt.px(TAB_STATS_UNSELECTED_POS)
	tab_stats_button.pressed.connect(_show_stats_page)
	window.add_child(tab_stats_button)
	tab_scan_button = UIArt.texture_button(load(ROOT + "tab_scan.png"))
	tab_scan_button.position = UIArt.px(TAB_SCAN_POS)
	tab_scan_button.pressed.connect(_show_scan_page)
	window.add_child(tab_scan_button)
	close_dot = CloseDot.new()
	close_dot.size = Vector2.ONE * UIArt.px(CLOSE_RADIUS * 2.0)
	close_dot.position = UIArt.px(CLOSE_CENTER) - close_dot.size * 0.5
	close_dot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_dot.gui_input.connect(_on_close_dot_input)
	close_dot.tooltip_text = "Close Manage Storage"
	window.add_child(close_dot)

	_build_repair_confirmation()
	_build_scan_confirmation()
	risk_popup = preload("res://scripts/risk_popup.gd").new()
	add_child(risk_popup)


func _center_window() -> void:
	if window:
		window.position = (size - window.size) * 0.5


func _build_stats_page() -> Control:
	var page := Control.new()
	page.size = UIArt.px(WINDOW_SIZE)
	stats_background = _art_rect("stats_InternalDrive.png", -BG_MARGIN)
	page.add_child(stats_background)

	for i in range(DRIVE_ASSET_NAMES.size()):
		var button := TextureButton.new()
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_SCALE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_side_button_pressed.bind(i))
		page.add_child(button)
		side_buttons.append(button)
		var size_label := UIArt.label("", 32.0, TEXT_MUTED)
		size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		size_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		size_label.size = UIArt.px(Vector2(260, 80))
		size_label.position = UIArt.px(Vector2(SIDE_SIZE_RIGHT_X - 260.0, SIDE_CENTERS_Y[i] - 40.0))
		page.add_child(size_label)
		side_size_labels.append(size_label)

	used_label = _cap_label(33.0, TEXT_DARK, UIArt.font_regular(), USED_TEXT_RIGHT, 900.0, HORIZONTAL_ALIGNMENT_RIGHT)
	page.add_child(used_label)

	# Used-space bar: rounded pills drawn in code (the bar art was only a reference).
	var bar_track := _pill(BAR_TRACK_COLOR, 0.0)
	bar_track.position = UIArt.px(BAR_POS)
	bar_track.size = UIArt.px(BAR_SIZE)
	page.add_child(bar_track)
	bar_fill = _pill(BAR_FILL_COLOR, 1.0)
	bar_fill.position = bar_track.position
	page.add_child(bar_fill)

	# Third card title, drawn here (the art had a typo: "Degration").
	var degradation_title := _cap_label(34.0, Color("#5a5a5f"), UIArt.font_regular(), DEGRADATION_TITLE_POS, 600.0, HORIZONTAL_ALIGNMENT_LEFT)
	degradation_title.text = "Daily Degradation Rate"
	page.add_child(degradation_title)

	for position_art in METRIC_POSITIONS:
		var metric := _cap_label(72.0, TEXT_DARK, UIArt.font_bold(), position_art, 600.0, HORIZONTAL_ALIGNMENT_LEFT)
		page.add_child(metric)
		metric_labels.append(metric)

	for row in range(RATING_CENTERS_Y.size()):
		var segments: Array = []
		for segment_x in RATING_SEGMENT_X:
			var segment := TextureRect.new()
			segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
			segment.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			segment.stretch_mode = TextureRect.STRETCH_SCALE
			segment.position = UIArt.px(Vector2(segment_x, RATING_CENTERS_Y[row] - 20.0))
			segment.size = UIArt.px(Vector2(240, 40))
			page.add_child(segment)
			segments.append(segment)
		rating_segments.append(segments)

	repair_button = _art_button("repair_storage_button.png", REPAIR_BUTTON_POS)
	repair_button.pressed.connect(_on_repair_button_pressed)
	page.add_child(repair_button)
	repair_status_label = UIArt.label("", 30.0, TEXT_MUTED)
	repair_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	repair_status_label.size = UIArt.px(Vector2(1400, 50))
	repair_status_label.position = UIArt.px(Vector2(REPAIR_BUTTON_POS.x - 1440.0, REPAIR_BUTTON_POS.y + 24.0))
	page.add_child(repair_status_label)
	return page


func _build_scan_page() -> Control:
	var page := Control.new()
	page.size = UIArt.px(WINDOW_SIZE)
	page.visible = false
	scan_background = _art_rect("scan_idle.png", -BG_MARGIN)
	page.add_child(scan_background)

	for i in range(SCAN_ROW_CENTERS_Y.size()):
		var row := Control.new()
		row.position = UIArt.px(Vector2(SCAN_ROW_RECT_X.x, SCAN_ROW_CENTERS_Y[i] - SCAN_ROW_HEIGHT * 0.5))
		row.size = UIArt.px(Vector2(SCAN_ROW_RECT_X.y - SCAN_ROW_RECT_X.x, SCAN_ROW_HEIGHT))
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.gui_input.connect(_on_scan_row_input.bind(i))
		page.add_child(row)
		var count := UIArt.label("", 35.0, TEXT_MUTED)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.size = UIArt.px(Vector2(300, 80))
		count.position = UIArt.px(Vector2(SCAN_COUNT_RIGHT_X - 300.0, SCAN_ROW_CENTERS_Y[i] - 40.0))
		page.add_child(count)
		scan_count_labels.append(count)
	scan_row_check = _art_rect("scan_row_selected.png", Vector2.ZERO)
	page.add_child(scan_row_check)

	scan_ring = ScanRing.new()
	scan_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_base := _art_rect("ring_base.png", RING_CENTER - Vector2.ONE * RING_DIAMETER * 0.5)
	page.add_child(ring_base)
	scan_ring.position = ring_base.position
	scan_ring.size = ring_base.size
	page.add_child(scan_ring)

	ring_big_label = UIArt.label("", 210.0, TEXT_DARK, load("res://assets/fonts/Inter-Light.otf"))
	ring_big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ring_big_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ring_big_label.size = UIArt.px(Vector2(700, 280))
	ring_big_label.position = UIArt.px(Vector2(RING_CENTER.x - 350.0, RING_TEXT_CENTER_Y - 140.0))
	page.add_child(ring_big_label)

	scan_button = _art_button("begin_scan.png", SCAN_BUTTON_POS)
	scan_button.pressed.connect(_on_scan_button_pressed)
	page.add_child(scan_button)

	scan_estimate_label = UIArt.label("", 38.0, TEXT_MUTED)
	scan_estimate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scan_estimate_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scan_estimate_label.size = UIArt.px(Vector2(900, 60))
	scan_estimate_label.position = UIArt.px(ESTIMATE_CENTER - Vector2(450, 30))
	page.add_child(scan_estimate_label)

	return page


func _build_repair_confirmation() -> void:
	repair_overlay = Control.new()
	repair_overlay.visible = false
	repair_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	repair_overlay.size = UIArt.px(WINDOW_SIZE)
	window.add_child(repair_overlay)
	repair_overlay.add_child(_art_rect("shade.png", Vector2.ZERO))
	repair_card = _art_rect("repair_ExternalDrive.png", REPAIR_CARD_POS)
	repair_overlay.add_child(repair_card)
	# Same size/colour as the card's "Storage will be unavailable..." line, one line below it,
	# snapped to whole pixels so it renders sharp.
	repair_estimate_label = UIArt.label("Estimated time: 1 min", 40.0, Color("#1d1d25"))
	repair_estimate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var estimate_font_size: int = repair_estimate_label.get_theme_font_size("font_size")
	repair_estimate_label.size = Vector2(round(UIArt.px(1100.0)), round(estimate_font_size * 1.4))
	repair_estimate_label.position = Vector2(round(UIArt.px(REPAIR_ESTIMATE_CENTER.x - 550.0)), round(UIArt.px(REPAIR_ESTIMATE_CAP_TOP) - 0.242 * estimate_font_size))
	repair_overlay.add_child(repair_estimate_label)
	var cancel := _art_button("repair_cancel.png", REPAIR_CANCEL_POS)
	cancel.pressed.connect(_on_cancel_repair_confirmation)
	repair_overlay.add_child(cancel)
	var confirm := _art_button("repair_confirm.png", REPAIR_CONFIRM_POS)
	confirm.pressed.connect(_on_confirm_repair_pressed)
	repair_overlay.add_child(confirm)


func _build_scan_confirmation() -> void:
	scan_confirmation_overlay = Control.new()
	scan_confirmation_overlay.visible = false
	scan_confirmation_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	scan_confirmation_overlay.size = UIArt.px(WINDOW_SIZE)
	window.add_child(scan_confirmation_overlay)
	scan_confirmation_overlay.add_child(_art_rect("shade.png", Vector2.ZERO))
	scan_confirmation_overlay.add_child(_art_rect("scan_confirm.png", SCAN_CONFIRM_POS))
	var cancel := _art_button("confirm_cancel.png", CONFIRM_CANCEL_POS)
	cancel.pressed.connect(func(): scan_confirmation_overlay.hide())
	scan_confirmation_overlay.add_child(cancel)
	var begin := _art_button("begin_scan.png", CONFIRM_BEGIN_POS)
	begin.pressed.connect(_on_confirm_scan_pressed)
	scan_confirmation_overlay.add_child(begin)


# --- Storage Stats -----------------------------------------------------------

func _show_stats_page() -> void:
	if is_scanning:
		_cancel_full_scan()
	_reset_scan_to_default()
	stats_page.visible = true
	scan_page.visible = false
	_update_tabs()
	_update_side_buttons()
	_update_drive_stats()
	_update_repair_controls()


func _on_side_button_pressed(index: int) -> void:
	if index >= drive_cards.size():
		return
	var drive := drive_cards[index]
	if drive == null or drive.is_weather_unavailable:
		return
	selected_drive = drive
	_update_side_buttons()
	_update_drive_stats()
	_update_repair_controls()


func _update_side_buttons() -> void:
	for i in range(side_buttons.size()):
		var drive: StorageItemCard = drive_cards[i] if i < drive_cards.size() else null
		var selected := drive != null and drive == selected_drive
		var texture: Texture2D = load(ROOT + "side_%s%s.png" % [DRIVE_ASSET_NAMES[i], "_selected" if selected else ""])
		var button := side_buttons[i]
		button.texture_normal = texture
		button.size = UIArt.screen_size(texture)
		button.position = UIArt.px(Vector2(SIDE_X, SIDE_CENTERS_Y[i] - texture.get_height() * 0.5))
		var unavailable := drive == null or drive.is_weather_unavailable
		button.disabled = unavailable
		button.modulate = Color(1, 1, 1, 0.45) if unavailable else Color.WHITE
		side_size_labels[i].text = _format_size(drive.max_capacity_gb) if drive else ""
		side_size_labels[i].move_to_front()


func _update_drive_stats() -> void:
	if selected_drive == null:
		return
	var index := drive_cards.find(selected_drive)
	stats_background.texture = load(ROOT + "stats_%s.png" % DRIVE_ASSET_NAMES[index])
	var files := selected_drive.stored_files
	var max_gb := selected_drive.max_capacity_gb
	var used_gb := selected_drive.used_capacity_gb
	var used_ratio := clampf(used_gb / max_gb, 0.0, 1.0) if max_gb > 0.0 else 0.0
	var integrity_total := 0.0
	var healthy := 0
	var verified := 0
	for file in files:
		integrity_total += file.integrity
		if not file.is_corrupted:
			healthy += 1
		if file.is_verified:
			verified += 1

	used_label.text = "%s of %s used" % [_format_size(used_gb), _format_size(max_gb)]
	var bar_size: Vector2 = UIArt.px(BAR_SIZE)
	bar_fill.visible = used_ratio > 0.0 or not files.is_empty()
	# At least a small rounded sliver once the drive holds any file.
	bar_fill.size = Vector2(maxf(bar_size.x * used_ratio, bar_size.y * 1.6), bar_size.y)
	metric_labels[0].text = "%.0f%%" % selected_drive.storage_health   # the drive's own health
	metric_labels[1].text = "%.0f%%" % selected_drive.storage_integrity
	metric_labels[2].text = _trim_percent(GameBalance.storage_daily_decay(DRIVE_IDS[index]))
	# Each storage's own Capacity / Security / Accessibility / Performance levels (out of 5).
	var levels: Array = GameBalance.storage_levels(DRIVE_IDS[index])
	for row in range(levels.size()):
		_set_rating(row, float(levels[row]) / 5.0)


## 0..1 -> 10 points over 5 segments (each segment holds 0, 1 or 2 points).
func _set_rating(row: int, ratio: float) -> void:
	var points := int(round(clampf(ratio, 0.0, 1.0) * 10.0))
	for i in range(rating_segments[row].size()):
		var segment_points := clampi(points - i * 2, 0, 2)
		var segment: TextureRect = rating_segments[row][i]
		segment.texture = GRAPH_TEXTURES[segment_points]


func _on_repair_button_pressed() -> void:
	if selected_drive == null or selected_drive.is_repairing or selected_drive.is_weather_unavailable:
		return
	pending_repair_drive = selected_drive
	var index := drive_cards.find(selected_drive)
	var texture: Texture2D = load(ROOT + "repair_%s.png" % DRIVE_ASSET_NAMES[index])
	repair_card.texture = texture
	repair_card.size = UIArt.screen_size(texture)
	# The Internal Drive art includes its 200 px shadow; the others do not.
	var shadow := (texture.get_size() - Vector2(1263, 676)) * 0.5
	repair_card.position = UIArt.px(REPAIR_CARD_POS - shadow)
	repair_estimate_label.text = "Estimated time: %s" % _format_duration(selected_drive.get_repair_duration())
	repair_overlay.show()
	repair_overlay.move_to_front()


func _on_cancel_repair_confirmation() -> void:
	repair_overlay.hide()
	pending_repair_drive = null


func _on_confirm_repair_pressed() -> void:
	var drive_to_repair := pending_repair_drive
	repair_overlay.hide()
	pending_repair_drive = null
	if drive_to_repair == null or drive_to_repair.is_repairing or drive_to_repair.is_weather_unavailable:
		return
	repair_storage_requested.emit(drive_to_repair)
	_update_repair_controls()


func _on_drive_repair_state_changed(drive: StorageItemCard) -> void:
	if drive == selected_drive and drive.is_weather_unavailable:
		for candidate in drive_cards:
			if candidate and not candidate.is_weather_unavailable:
				selected_drive = candidate
				break
	if visible:
		_update_side_buttons()
		_update_drive_stats()
		_update_repair_controls()
	if not drive.is_repairing and drive == selected_drive and repair_status_label:
		repair_status_label.text = ""


func _update_repair_controls() -> void:
	if repair_button == null or selected_drive == null:
		return
	if selected_drive.is_repairing:
		repair_button.disabled = true
		repair_button.modulate = Color(1, 1, 1, 0.5)
		repair_status_label.text = "Repairing · %s" % _format_duration(selected_drive.repair_time_remaining)
	elif selected_drive.is_weather_unavailable:
		repair_button.disabled = true
		repair_button.modulate = Color(1, 1, 1, 0.5)
		repair_status_label.text = "Unavailable during extreme weather"
	else:
		repair_button.disabled = false
		repair_button.modulate = Color.WHITE
		repair_status_label.text = ""


# --- Full Storage Scan -------------------------------------------------------

func _show_scan_page() -> void:
	if is_scanning:
		return
	stats_page.visible = false
	scan_page.visible = true
	_update_tabs()
	_refresh_scan_view()


func _on_scan_row_input(event: InputEvent, index: int) -> void:
	if is_scanning:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		scan_option = index
		scan_state = "idle"
		_refresh_scan_view()


func _is_never_verified(file: FileItem) -> bool:
	return not file.is_verified


func _is_stale_verified(file: FileItem) -> bool:
	return file.is_verified and GameCalendar.current_day - file.last_verified_day >= 2


func _get_files_for_option(option: int) -> Array[FileItem]:
	var result: Array[FileItem] = []
	for file in _get_stored_files():
		if option == 0 or (option == 1 and _is_never_verified(file)) or (option == 2 and _is_stale_verified(file)):
			result.append(file)
	return result


func _get_files_to_scan() -> Array[FileItem]:
	return _get_files_for_option(scan_option)


## Files stored on drives (never files still in Incoming Files), no duplicates.
func _get_stored_files() -> Array[FileItem]:
	var files: Array[FileItem] = []
	for drive in drive_cards:
		if drive == null or drive.is_weather_unavailable or drive.is_repairing:
			continue
		for file in drive.stored_files:
			if file.stored_location.is_empty() or FileManager.pending_files.has(file) or files.has(file):
				continue
			files.append(file)
	return files


func _refresh_scan_view() -> void:
	for i in range(scan_count_labels.size()):
		scan_count_labels[i].text = "%d files" % _get_files_for_option(i).size()
	scan_row_check.position = UIArt.px(Vector2(SCAN_ROW_RECT_X.x - 3.0, SCAN_ROW_CENTERS_Y[scan_option] - 66.0))
	var count := _get_files_to_scan().size()
	match scan_state:
		"running":
			scan_background.texture = load(ROOT + "scan_running.png")
			scan_estimate_label.text = ""
			_set_scan_button("cancel_scan.png")
		"done":
			scan_background.texture = load(ROOT + "scan_done.png")
			ring_big_label.text = "Done"
			scan_ring.set_progress(1.0)
			scan_estimate_label.text = "Estimated time: %s" % _format_duration(count * GameBalance.FULL_SCAN_SECONDS_PER_FILE)
			_set_scan_button("begin_scan.png")
		_:
			scan_background.texture = load(ROOT + "scan_idle.png")
			scan_ring.set_progress(0.0)
			ring_big_label.text = str(count)
			scan_estimate_label.text = "Estimated time: %s" % _format_duration(count * GameBalance.FULL_SCAN_SECONDS_PER_FILE)
			_set_scan_button("begin_scan.png")
			scan_button.disabled = count == 0
			scan_button.modulate = Color(1, 1, 1, 0.5) if count == 0 else Color.WHITE


func _set_scan_button(texture_name: String) -> void:
	var texture: Texture2D = load(ROOT + texture_name)
	scan_button.texture_normal = texture
	scan_button.size = UIArt.screen_size(texture)
	scan_button.disabled = false
	scan_button.modulate = Color.WHITE


func _on_scan_button_pressed() -> void:
	if is_scanning:
		_cancel_full_scan()
		return
	if _get_files_to_scan().is_empty():
		return
	scan_confirmation_overlay.show()
	scan_confirmation_overlay.move_to_front()


func _on_confirm_scan_pressed() -> void:
	scan_confirmation_overlay.hide()
	begin_scan_requested.emit()
	scan_queue = _get_files_to_scan()
	scan_elapsed_seconds = 0.0
	scan_duration_seconds = maxf(float(scan_queue.size()) * GameBalance.FULL_SCAN_SECONDS_PER_FILE, 1.0)
	is_scanning = true
	scan_state = "running"
	scan_ring.set_progress(0.0)
	ring_big_label.text = "0%"
	_refresh_scan_view()


func _cancel_full_scan() -> void:
	is_scanning = false
	scan_queue.clear()
	scan_state = "idle"
	_set_scan_lock(false)
	_refresh_scan_view()


func _complete_full_scan() -> void:
	is_scanning = false
	_set_scan_lock(false)
	# Drop files that were deleted or moved off-network during the scan.
	var still_stored := _get_stored_files()
	var scanned: Array[FileItem] = []
	for file in scan_queue:
		if still_stored.has(file):
			scanned.append(file)
	scan_queue.clear()
	FileManager.run_full_storage_scan(scanned, GameCalendar.current_day)
	scan_state = "done"
	_refresh_scan_view()
	# One warning card per High / Moderate risk file (viruses are always High).
	risk_popup.show_files(scanned)


func _reset_scan_to_default() -> void:
	if is_scanning or scan_ring == null:
		return
	scan_option = 0
	scan_state = "idle"
	_refresh_scan_view()


## While scanning, only Cancel works: tabs and the close button are locked.
func _set_scan_lock(locked: bool) -> void:
	tab_stats_button.disabled = locked
	tab_scan_button.disabled = locked
	tab_stats_button.modulate = Color(1, 1, 1, 0.5) if locked else Color.WHITE
	close_dot.color = CLOSE_LOCKED_COLOR if locked else CLOSE_COLOR
	close_dot.mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
	close_dot.queue_redraw()


func _update_tabs() -> void:
	var target: Rect2 = TAB_STATS_PILL if stats_page.visible else TAB_SCAN_PILL
	if tab_pill_tween:
		tab_pill_tween.kill()
	if not visible:
		tab_pill.position = UIArt.px(target.position)
		tab_pill.size = UIArt.px(target.size)
		return
	tab_pill_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tab_pill_tween.tween_property(tab_pill, "position", UIArt.px(target.position), TAB_GLIDE_SECONDS)
	tab_pill_tween.tween_property(tab_pill, "size", UIArt.px(target.size), TAB_GLIDE_SECONDS)


# --- Helpers -----------------------------------------------------------------

func _art_rect(texture_name: String, art_position: Vector2) -> TextureRect:
	var rect := UIArt.texture_rect(load(ROOT + texture_name))
	rect.position = UIArt.px(art_position)
	return rect


func _art_button(texture_name: String, art_position: Vector2) -> TextureButton:
	var button := UIArt.texture_button(load(ROOT + texture_name))
	button.position = UIArt.px(art_position)
	button.mouse_entered.connect(_on_art_button_hover.bind(button, true))
	button.mouse_exited.connect(_on_art_button_hover.bind(button, false))
	return button


func _on_art_button_hover(button: TextureButton, hovering: bool) -> void:
	button.self_modulate = Color(0.92, 0.92, 1.0) if hovering and not button.disabled else Color.WHITE


func _set_button_art(button: TextureButton, texture_name: String, art_position: Vector2) -> void:
	var texture: Texture2D = load(ROOT + texture_name)
	button.texture_normal = texture
	button.size = UIArt.screen_size(texture)
	button.position = UIArt.px(art_position)


## Label whose cap top sits at art_position.y (x is the left or right edge).
func _cap_label(art_font_px: float, color: Color, font: Font, art_position: Vector2, art_width: float, align: HorizontalAlignment) -> Label:
	var label := UIArt.label("", art_font_px, color, font)
	var font_size: int = label.get_theme_font_size("font_size")
	label.horizontal_alignment = align
	label.size = Vector2(UIArt.px(art_width), font_size * 1.4)
	var left: float = art_position.x - (art_width if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0)
	label.position = Vector2(UIArt.px(left), UIArt.px(art_position.y) - 0.242 * font_size)
	return label


func _format_size(gigabytes: float) -> String:
	var text := FileItem.format_size_mb(gigabytes * 1000.0)
	for unit in ["KB", "MB", "GB", "TB"]:
		if text.ends_with(unit):
			return text.trim_suffix(unit) + " " + unit
	return text


func _format_duration(seconds: float) -> String:
	var total := int(ceil(seconds))
	if total >= 60:
		var minutes := total / 60
		var rest := total % 60
		return "%d min" % minutes if rest == 0 else "%d min %d sec" % [minutes, rest]
	return "%d sec" % total


func _trim_percent(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d%%" % int(roundf(value))
	return "%.1f%%" % value


func _fill(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_close_dot_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		close_manage_storage()


func _pill(color: Color, grow: float) -> Panel:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(ceil(UIArt.px(BAR_SIZE.y) * 0.5)))
	style.set_expand_margin_all(grow)
	style.anti_aliasing = true
	var pill := Panel.new()
	pill.add_theme_stylebox_override("panel", style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pill


## Power outage during a Full Storage Scan: every file being scanned loses 15%.
const OUTAGE_FILE_DAMAGE: float = 15.0

func _on_power_outage() -> void:
	if not is_scanning:
		return
	for file in scan_queue:
		file.apply_corruption(OUTAGE_FILE_DAMAGE)
	_cancel_full_scan()
