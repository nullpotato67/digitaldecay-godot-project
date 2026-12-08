extends Control

## Verify / Storage / Backup / Repair / Delete windows built from the Action art.
## Layout constants are art px measured on the *Ref.png files; the *_bg images
## add a 24 px shadow margin (verify_result has none). Every window is centred
## on screen (ActionWindowPositionRef). Durations come from GameBalance.

signal action_completed(kind: String, file: FileItem)
signal action_cancelled(kind: String, file: FileItem)

const ROOT := "res://assets/final/action/"
const DRIVE_IDS: Array[String] = ["internal", "external", "cloud", "local", "usb"]
const DRIVE_ASSETS: Array[String] = ["InternalDrive", "ExternalDrive", "CloudStorage", "LocalServer", "USB"]

const LARGE := Vector2(2349, 1591)
const SMALL := Vector2(2005, 1009)
const RESULT := Vector2(2005, 817)
const MARGIN := Vector2(24, 24)

const TEXT_DARK := Color("#1d1d24")
const TEXT_LINK := Color("#585df6")
const TEXT_WARN := Color("#e0103a")

# Buttons
const LARGE_LEFT_BUTTON := Vector2(1427, 1387)
const LARGE_RIGHT_BUTTON := Vector2(1868, 1387)
const SMALL_BUTTON := Vector2(1526, 805)
const RESULT_LEFT_BUTTON := Vector2(1085, 611)
const RESULT_RIGHT_BUTTON := Vector2(1525, 612)
# Progress / details
const PROGRESS_POS := Vector2(84, 377)
const PROGRESS_SIZE := Vector2(1812, 79)
const PROGRESS_TRACK_COLOR := Color8(184, 178, 206)
const PROGRESS_FILL_COLOR := Color8(88, 93, 246)
# "Show details  >": right edge lines up with the end of the progress bar (84 + 1812).
const DETAILS_LINK_RECT := Rect2(1896 - 360, 514, 360, 34)
const DETAILS_FONT_ART: float = 47.0
const DETAILS_TEXT_RECT := Rect2(90, 580, 1400, 210)
# Drive rows (Storage / Backup select)
const ROW_X: float = 109.0
const ROW_YS: Array[float] = [549.0, 673.0, 797.0, 920.0, 1044.0]
const ROW_SIZE := Vector2(2134, 116)
const FREE_RIGHT_X: float = 1870.0
const TOTAL_RIGHT_X: float = 2206.0
const NOTICE_POS := Vector2(109, 1250)
# Verify result
const RESULT_VALUES_X: float = 1064.0
const RESULT_VALUE_TOPS: Array[float] = [451.0, 531.0, 609.0, 689.0, 767.0, 847.0]
# Delete
const DELETE_VALUES_X: float = 793.0
const DELETE_VALUE_TOPS: Array[float] = [608.0, 684.0, 760.0]
const PRIMARY_WARNING_POS := Vector2(163, 905)
# Repair
const REPAIR_FILE_POS := Vector2(306, 620)
const CLOSE_SMALL := Vector2(1930, 73)
const CLOSE_LARGE := Vector2(2274, 73)
const CLOSE_RADIUS: float = 33.0

# Backgrounds that already have "Show details >" painted in.


class CloseDot extends Control:
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, Color("#ff0079"))


var kind: String = ""
var current_file: FileItem
var drives: Array[StorageItemCard] = []
var selected_drive: int = -1
var hovered_drive: int = -1
var is_running: bool = false
var progress_tween: Tween

var window: Control
var background: TextureRect
var content: Control
var progress_fill: Panel
var details_label: Label
var details_lines: Array[String] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # modal: blocks the desk behind
	visible = false
	window = Control.new()
	add_child(window)
	resized.connect(_center)
	if not GameCalendar.power_outage.is_connected(_on_power_outage):
		GameCalendar.power_outage.connect(_on_power_outage)
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather)


func is_open() -> bool:
	return visible


# --- Public entry points ------------------------------------------------------

func open_verify(file: FileItem) -> void:
	_begin("verify", file)
	_run_progress("verify_progress", "verify", file.stored_location, ["[INIT] Reading file header...", "[CHECK] Hashing data blocks...", "[CHECK] Comparing checksums...", "[SCAN] Looking for malicious signatures...", "[DONE] Verification finished."], _on_verify_done)


func open_storage(file: FileItem, drive_cards: Array[StorageItemCard]) -> void:
	_begin("store", file)
	drives = drive_cards
	_show_select("storage_select")


func open_backup(file: FileItem, drive_cards: Array[StorageItemCard]) -> void:
	_begin("backup", file)
	drives = drive_cards
	_show_select("backup_select")


func open_repair(file: FileItem) -> void:
	_begin("repair", file)
	_show_window("repair_ask", LARGE)
	var name_label := _cap_label(file.title, 50.0, TEXT_DARK, UIArt.font_regular(), REPAIR_FILE_POS, 1700.0)
	UIArt.fit_file_name(name_label, file.title)
	content.add_child(name_label)
	_add_details_link(Rect2(1911, 797, 326, 34), false)
	_add_button("btn_no.png", LARGE_LEFT_BUTTON, close)
	_add_button("btn_yes.png", LARGE_RIGHT_BUTTON, _start_repair)


func open_delete(file: FileItem) -> void:
	_begin("delete", file)
	_show_window("delete_ask", LARGE)
	var values := [file.title, str(file.backups), "Day %d" % file.last_verified_day if file.is_verified else "Never"]
	for i in range(values.size()):
		var value_label := _cap_label(values[i], 45.0, TEXT_DARK, UIArt.font_regular(), Vector2(DELETE_VALUES_X, DELETE_VALUE_TOPS[i]), 1300.0)
		if i == 0:
			UIArt.fit_file_name(value_label, file.title)
		content.add_child(value_label)
	if file.backups <= 0:
		content.add_child(_art_rect("primary_warning.png", PRIMARY_WARNING_POS))
	_add_button("btn_no.png", LARGE_LEFT_BUTTON, close)
	_add_button("btn_yes.png", LARGE_RIGHT_BUTTON, func(): _run_progress("delete_progress", "delete", current_file.stored_location, ["[INIT] Locating file entries...", "[DELETE] Releasing allocated blocks...", "[DONE] File removed."], _on_delete_done))


## Close immediately (new day / crash). A running action is cancelled.
func force_close() -> void:
	if is_running:
		_cancel_running()
	close()


func close() -> void:
	if progress_tween and progress_tween.is_running():
		progress_tween.kill()
	is_running = false
	visible = false
	if is_instance_valid(content):
		content.queue_free()
	VerificationTooltip.hide_tooltip()


# --- Verify -------------------------------------------------------------------

func _on_verify_done() -> void:
	var file := current_file
	if not file.is_verified:
		file.initialize_verification(GameCalendar.current_day)
	else:
		file.last_verified_day = GameCalendar.current_day
	file.is_virus_revealed = file.is_virus
	file.record_verification_snapshot(GameCalendar.current_day)
	action_completed.emit("verify", file)
	_show_window("verify_done", SMALL)
	_add_progress(1.0)
	_add_details_link(DETAILS_LINK_RECT, true)
	_add_button("btn_continue.png", SMALL_BUTTON, _show_verify_result)


func _show_verify_result() -> void:
	var file := current_file
	_show_window("verify_result", LARGE, false)
	var values := [
		file.title,
		"%.0f%%" % file.snapshot_integrity,
		file.snapshot_format_status,
		str(file.snapshot_backups),
		"Day %d" % file.snapshot_day,
		"1 Found" if file.snapshot_threat_detected else "None",
	]
	for i in range(values.size()):
		var color := TEXT_WARN if i == 5 and file.snapshot_threat_detected else TEXT_DARK
		# verify_result has no shadow margin, so its art coordinates are the ref coordinates.
		var value_label := _cap_label(values[i], 45.0, color, UIArt.font_regular(), Vector2(RESULT_VALUES_X, RESULT_VALUE_TOPS[i]), 1100.0)
		if i == 0:
			UIArt.fit_file_name(value_label, file.title)
		content.add_child(value_label)
	_add_button("btn_finish.png", LARGE_RIGHT_BUTTON, close)


# --- Storage / Backup ------------------------------------------------------------

func _show_select(background_name: String) -> void:
	_show_window(background_name, LARGE)
	selected_drive = -1
	hovered_drive = -1
	for i in range(DRIVE_IDS.size()):
		var row := TextureButton.new()
		row.ignore_texture_size = true
		row.stretch_mode = TextureButton.STRETCH_SCALE
		row.position = UIArt.px(Vector2(ROW_X, ROW_YS[i]))
		row.size = UIArt.px(ROW_SIZE)
		row.name = "Row%d" % i
		var unavailable := _drive_unavailable(i)
		row.disabled = unavailable
		row.modulate = Color(1, 1, 1, 0.4) if unavailable else Color.WHITE
		row.mouse_default_cursor_shape = Control.CURSOR_ARROW if unavailable else Control.CURSOR_POINTING_HAND
		row.pressed.connect(_on_row_pressed.bind(i))
		row.mouse_entered.connect(_on_row_hover.bind(i, true))
		row.mouse_exited.connect(_on_row_hover.bind(i, false))
		content.add_child(row)
		var card: StorageItemCard = drives[i] if i < drives.size() else null
		var free := _spaced_size(maxf(card.max_capacity_gb - card.used_capacity_gb, 0.0)) if card else ""
		var total := _spaced_size(card.max_capacity_gb) if card else ""
		var free_label := _cap_label(free, 54.0, TEXT_DARK, UIArt.font_regular(), Vector2(FREE_RIGHT_X, ROW_YS[i] + 39.0), 500.0, HORIZONTAL_ALIGNMENT_RIGHT)
		free_label.name = "Free%d" % i
		row.add_child(free_label)
		free_label.position -= row.position
		var total_label := _cap_label(total, 54.0, TEXT_DARK, UIArt.font_regular(), Vector2(TOTAL_RIGHT_X, ROW_YS[i] + 39.0), 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
		total_label.name = "Total%d" % i
		row.add_child(total_label)
		total_label.position -= row.position
	var notice := _cap_label("", 40.0, TEXT_WARN, UIArt.font_regular(), NOTICE_POS, 1250.0)
	notice.name = "Notice"
	content.add_child(notice)
	_add_button("btn_cancel.png", LARGE_LEFT_BUTTON, close)
	var confirm := _add_button("btn_confirm.png", LARGE_RIGHT_BUTTON, _on_confirm_drive)
	confirm.name = "Confirm"
	confirm.visible = false   # the disabled Confirm is painted on the background
	_refresh_rows()


func _on_row_pressed(index: int) -> void:
	selected_drive = index
	_set_notice("")
	_refresh_rows()


func _on_row_hover(index: int, hovering: bool) -> void:
	if hovering:
		hovered_drive = index
	elif hovered_drive == index:
		hovered_drive = -1
	_refresh_rows()


func _refresh_rows() -> void:
	for i in range(DRIVE_IDS.size()):
		var row: TextureButton = content.get_node_or_null("Row%d" % i)
		if row == null:
			continue
		var state := ""
		if i == selected_drive:
			state = "_select"
		elif i == hovered_drive and not row.disabled:
			state = "_hover"
		row.texture_normal = load(ROOT + "row_%s%s.png" % [DRIVE_ASSETS[i], state])
		# Only the selected (blue) row uses white text; the light hover row keeps dark text.
		var text_color := Color.WHITE if state == "_select" else TEXT_DARK
		for label_name in ["Free%d" % i, "Total%d" % i]:
			var label: Label = row.get_node(label_name)
			label.add_theme_color_override("font_color", text_color)
	var confirm: Control = content.get_node_or_null("Confirm")
	if confirm:
		confirm.visible = selected_drive >= 0


func _on_confirm_drive() -> void:
	if selected_drive < 0:
		return
	var drive_id := DRIVE_IDS[selected_drive]
	var card := drives[selected_drive]
	if _drive_unavailable(selected_drive) or GameCalendar.is_storage_unavailable_due_to_weather(current_file.stored_location):
		_set_notice("This drive is currently unavailable.")
		return
	if kind == "store" and current_file.stored_location == drive_id:
		_set_notice("This file is already stored on this drive.")
		return
	if card.used_capacity_gb + current_file.get_size_gb() > card.max_capacity_gb:
		_set_notice("Not enough free space on this drive.")
		return
	var lines := ["[INIT] Opening %s..." % card.drive_name, "[INFO] Allocating space...", "[WRITE] Writing data blocks...", "[CHECK] Verifying written blocks...", "[DONE] Write complete."]
	if kind == "backup":
		_run_progress("backup_progress", "backup", drive_id, lines, _on_backup_done.bind(drive_id))
	else:
		_run_progress("storage_progress", "store", drive_id, lines, _on_store_done.bind(drive_id))


func _on_store_done(drive_id: String) -> void:
	FileManager.store_file(current_file, drive_id)
	action_completed.emit("store", current_file)
	_show_finished("storage_done")


func _on_backup_done(drive_id: String) -> void:
	if FileManager.create_backup(current_file, drive_id):
		action_completed.emit("backup", current_file)
		_show_finished("backup_done")
	else:
		_show_select("backup_select")
		_set_notice("Backup failed. Please try again.")


# --- Repair -------------------------------------------------------------------

func _start_repair() -> void:
	_run_progress("repair_progress", "repair", current_file.stored_location, ["[INIT] Starting Archive Restoration Service...", "[SCAN] Mapping damaged sectors...", "[PATCH] Rebuilding data blocks...", "[CHECK] Validating repaired blocks...", "[DONE] Repair pass finished."], _on_repair_progress_done)


func _on_repair_progress_done() -> void:
	# Full bar + Continue, then the result.
	_show_window("repair_progress", SMALL)
	_add_progress(1.0)
	_add_details_link(DETAILS_LINK_RECT, true)
	_add_button("btn_continue.png", SMALL_BUTTON, _show_repair_result)


func _show_repair_result() -> void:
	var status := _roll_repair_result()
	match status:
		"SUCCESS":
			current_file.integrity = 100.0
			current_file.integrity_initialized = true
			current_file.pending_integrity_loss = 0.0
			current_file.is_corrupted = false
			_show_window("repair_success", RESULT)
			_add_button("btn_finish.png", RESULT_RIGHT_BUTTON, close)
		"PARTIAL":
			# Some sectors recovered: integrity moves halfway back to 100%.
			current_file.integrity = minf(current_file.integrity + (100.0 - current_file.integrity) * 0.5, 100.0)
			_show_window("repair_partial", RESULT)
			_add_button("btn_finish.png", RESULT_RIGHT_BUTTON, close)
		_:
			current_file.apply_corruption(10.0)
			_show_window("repair_fail", RESULT)
			_add_button("btn_close.png", RESULT_LEFT_BUTTON, close)
			_add_button("btn_tryagain.png", RESULT_RIGHT_BUTTON, _start_repair)
	action_completed.emit("repair", current_file)


## Repair odds depend on integrity (same table as before).
func _roll_repair_result() -> String:
	if current_file.is_virus:
		return "SUCCESS"
	var roll := randf() * 100.0
	var integrity := current_file.integrity
	if integrity < 30.0:
		return "FAILED" if roll < 80.0 else ("PARTIAL" if roll < 95.0 else "SUCCESS")
	if integrity <= 60.0:
		return "PARTIAL" if roll < 70.0 else ("FAILED" if roll < 85.0 else "SUCCESS")
	return "SUCCESS" if roll < 80.0 else ("PARTIAL" if roll < 95.0 else "FAILED")


# --- Delete -------------------------------------------------------------------

func _on_delete_done() -> void:
	var file := current_file
	FileManager.delete_file(file)
	action_completed.emit("delete", file)
	_show_finished("delete_done")


# --- Shared flow ----------------------------------------------------------------

func _begin(action: String, file: FileItem) -> void:
	if progress_tween and progress_tween.is_running():
		progress_tween.kill()
	kind = action
	current_file = file
	is_running = false
	details_lines.clear()
	visible = true
	move_to_front()


## Progress window with Cancel; on_done runs when the bar fills.
func _run_progress(background_name: String, action: String, drive_id: String, lines: Array, on_done: Callable) -> void:
	_show_window(background_name, SMALL)
	_add_progress(0.0)
	_add_details_link(DETAILS_LINK_RECT, true)
	_add_button("btn_cancel.png", SMALL_BUTTON, _on_cancel_pressed)
	details_lines.clear()
	var duration := GameBalance.action_seconds(action, current_file.get_size_mb(), drive_id)
	is_running = true
	progress_tween = create_tween()
	progress_tween.tween_method(_set_progress, 0.0, 1.0, duration)
	for i in range(lines.size()):
		progress_tween.parallel().tween_callback(_add_detail_line.bind(str(lines[i]))).set_delay(duration * float(i) / lines.size())
	progress_tween.finished.connect(_on_progress_finished.bind(on_done))


func _on_progress_finished(on_done: Callable) -> void:
	is_running = false
	on_done.call()


func _show_finished(background_name: String) -> void:
	_show_window(background_name, SMALL)
	_add_progress(1.0)
	_add_details_link(DETAILS_LINK_RECT, true)
	_add_button("btn_finish.png", SMALL_BUTTON, close)


func _on_cancel_pressed() -> void:
	_cancel_running()
	close()


func _cancel_running() -> void:
	if progress_tween and progress_tween.is_running():
		progress_tween.kill()
	is_running = false
	action_cancelled.emit(kind, current_file)


## Extreme weather interrupts a running action and damages the file.
func _on_extreme_weather(_event_day: int) -> void:
	if not is_running or current_file == null:
		return
	var file := current_file
	_cancel_running()
	file.apply_corruption(30.0)
	close()


# --- Building helpers ---------------------------------------------------------------

func _show_window(background_name: String, window_size: Vector2, has_margin: bool = true) -> void:
	if is_instance_valid(content):
		content.queue_free()
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(content)
	window.size = UIArt.px(window_size)
	_center()
	var texture: Texture2D = load(ROOT + background_name + ".png")
	background = UIArt.texture_rect(texture)
	background.position = -UIArt.px(MARGIN) if has_margin else Vector2.ZERO
	content.add_child(background)
	var dot := CloseDot.new()
	dot.size = Vector2.ONE * UIArt.px(CLOSE_RADIUS * 2.0)
	dot.position = UIArt.px(CLOSE_LARGE if window_size == LARGE else CLOSE_SMALL) - dot.size * 0.5
	dot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dot.gui_input.connect(_on_close_dot_input)
	content.add_child(dot)


func _on_close_dot_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_running:
			_cancel_running()
		close()


func _center() -> void:
	if window:
		window.position = ((size if size != Vector2.ZERO else Vector2(1920, 1080)) - window.size) * 0.5


func _add_progress(ratio: float) -> void:
	# Rounded pill drawn in code (the bar art was only a reference).
	var track := _pill(PROGRESS_TRACK_COLOR)
	track.position = UIArt.px(PROGRESS_POS)
	track.size = UIArt.px(PROGRESS_SIZE)
	content.add_child(track)
	progress_fill = _pill(PROGRESS_FILL_COLOR, 1.0)
	progress_fill.position = track.position
	content.add_child(progress_fill)
	_set_progress(ratio)


func _pill(color: Color, grow: float = 0.0) -> Panel:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_expand_margin_all(grow)
	style.set_corner_radius_all(int(ceil(UIArt.px(PROGRESS_SIZE.y) * 0.5)))
	style.anti_aliasing = true
	var pill := Panel.new()
	pill.add_theme_stylebox_override("panel", style)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pill


func _set_progress(ratio: float) -> void:
	if not is_instance_valid(progress_fill):
		return
	var full: Vector2 = UIArt.px(PROGRESS_SIZE)
	progress_fill.visible = ratio > 0.0
	progress_fill.size = Vector2(maxf(full.x * clampf(ratio, 0.0, 1.0), full.y), full.y)


## "Show details >" toggles the log lines under the bar.
func _add_details_link(rect: Rect2, draw_text: bool) -> void:
	var link := Button.new()
	link.flat = true
	link.focus_mode = Control.FOCUS_NONE
	link.position = UIArt.px(rect.position) - Vector2(4, 4)
	link.size = UIArt.px(rect.size) + Vector2(8, 8)
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if draw_text:
		var text := _cap_label("Show details  >", DETAILS_FONT_ART, TEXT_LINK, UIArt.font_regular(), Vector2(rect.end.x, rect.position.y), rect.size.x, HORIZONTAL_ALIGNMENT_RIGHT)
		content.add_child(text)
	content.add_child(link)
	details_label = UIArt.label("\n".join(details_lines), 30.0, TEXT_DARK.lightened(0.25))
	details_label.position = UIArt.px(DETAILS_TEXT_RECT.position)
	details_label.size = UIArt.px(DETAILS_TEXT_RECT.size)
	details_label.clip_text = true
	details_label.visible = false
	content.add_child(details_label)
	link.pressed.connect(func(): details_label.visible = not details_label.visible)


func _add_detail_line(line: String) -> void:
	details_lines.append(line)
	if is_instance_valid(details_label):
		details_label.text = "\n".join(details_lines.slice(maxi(0, details_lines.size() - 5)))


func _add_button(texture_name: String, art_position: Vector2, on_pressed: Callable) -> TextureButton:
	var button := UIArt.texture_button(load(ROOT + texture_name))
	button.position = UIArt.px(art_position)
	button.pressed.connect(on_pressed)
	button.mouse_entered.connect(_on_button_hover.bind(button, true))
	button.mouse_exited.connect(_on_button_hover.bind(button, false))
	content.add_child(button)
	return button


func _on_button_hover(button: TextureButton, hovering: bool) -> void:
	if is_instance_valid(button):
		button.self_modulate = Color(0.92, 0.92, 1.0) if hovering else Color.WHITE


func _art_rect(texture_name: String, art_position: Vector2) -> TextureRect:
	var rect := UIArt.texture_rect(load(ROOT + texture_name))
	rect.position = UIArt.px(art_position)
	return rect


## Label whose cap top sits at art_position.y (x = left edge, or right edge when right-aligned).
func _cap_label(text: String, art_font_px: float, color: Color, font: Font, art_position: Vector2, art_width: float, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := UIArt.label(text, art_font_px, color, font)
	var font_size: int = label.get_theme_font_size("font_size")
	label.horizontal_alignment = align
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size = Vector2(UIArt.px(art_width), font_size * 1.4)
	var left: float = art_position.x - (art_width if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0)
	label.position = Vector2(UIArt.px(left), UIArt.px(art_position.y) - 0.242 * font_size)
	return label


func _set_notice(text: String) -> void:
	var notice: Label = content.get_node_or_null("Notice")
	if notice:
		notice.text = text


func _drive_unavailable(index: int) -> bool:
	if index >= drives.size() or drives[index] == null:
		return true
	return drives[index].is_repairing or drives[index].is_weather_unavailable


func _spaced_size(gigabytes: float) -> String:
	var text := FileItem.format_size_mb(gigabytes * 1000.0)
	for unit in ["KB", "MB", "GB", "TB"]:
		if text.ends_with(unit):
			return text.trim_suffix(unit) + " " + unit
	return text


## Power outage while an action is running: the file loses 15% integrity.
const OUTAGE_FILE_DAMAGE: float = 15.0

func _on_power_outage() -> void:
	if not is_running or current_file == null:
		return
	var file := current_file
	_cancel_running()
	file.apply_corruption(OUTAGE_FILE_DAMAGE)
	close()
