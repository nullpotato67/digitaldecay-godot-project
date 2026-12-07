extends Control

signal repair_storage_requested(drive: StorageItemCard)
signal begin_scan_requested

const ACCENT = Color("#5b5cf6")
const ACCENT_LIGHT = Color("#ceccff")
const PAGE_BG = Color("#e8e4f4")
const CARD_BG = Color("#f3f0fb")
const TEXT_COLOR = Color("#191824")
const MUTED_TEXT = Color("#686576")
const TRACK_COLOR = Color("#c8c2d6")
const REPAIR_MODAL_BG = preload("res://assets/final/managestorage/ms_notification_base.png")
const REPAIR_CANCEL_TEXTURE = preload("res://assets/final/managestorage/ms_cancelbutton.png")
const REPAIR_CONFIRM_TEXTURE = preload("res://assets/final/managestorage/ms_repairbutton.png")
const REPAIR_ESTIMATE_TEXTURE = preload("res://assets/final/managestorage/ms_est.png")
const SCAN_CONFIRMATION_TEXTURE = preload("res://assets/final/managestorage/startfullstoragescanwindow.png")
const REPAIR_DRIVE_TEXTURES = {
	"Internal Drive": preload("res://assets/final/managestorage/ms_internaldrive.png"),
	"External Drive": preload("res://assets/final/managestorage/ms_externaldrive.png"),
	"Cloud Storage": preload("res://assets/final/managestorage/ms_cloudstorage.png"),
	"Local Server": preload("res://assets/final/managestorage/ms_localserver.png"),
	"USB": preload("res://assets/final/managestorage/ms_usb.png")
}

class CircularScanGauge extends Control:
	const TRACK_COLOR := Color("#c8c2d6")
	const PROGRESS_COLOR := Color("#5b5cf6")
	const RING_WIDTH := 16.0
	var progress: float = 0.0

	func set_progress(value: float):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

	func _draw():
		var center = size * 0.5
		var radius = minf(size.x, size.y) * 0.5 - RING_WIDTH * 0.5 - 2.0
		draw_arc(center, radius, 0.0, TAU, 96, TRACK_COLOR, RING_WIDTH, true)
		if progress <= 0.0:
			return
		var start_angle = -PI * 0.5
		var end_angle = start_angle + TAU * progress
		var point_count = maxi(2, int(ceil(96.0 * progress)))
		draw_arc(center, radius, start_angle, end_angle, point_count, PROGRESS_COLOR, RING_WIDTH, true)
		if progress < 1.0:
			var end_point = center + Vector2(cos(end_angle), sin(end_angle)) * radius
			draw_circle(end_point, RING_WIDTH * 0.5, PROGRESS_COLOR)

var drive_cards: Array[StorageItemCard] = []
var drive_buttons: Array[Button] = []
var drive_button_cards: Array[StorageItemCard] = []
var score_segments: Dictionary = {}
var selected_drive: StorageItemCard
var stats_page: Control
var scan_page: Control
var drive_list: VBoxContainer
var drive_title_label: Label
var capacity_label: Label
var capacity_bar: ProgressBar
var health_value_label: Label
var wear_value_label: Label
var degradation_value_label: Label
var repair_button: Button
var repair_status_label: Label
var repair_confirmation_overlay: Control
var repair_confirmation_drive_art: TextureRect
var pending_repair_drive: StorageItemCard
var scan_confirmation_overlay: Control
var scan_total_label: Label
var scan_never_label: Label
var scan_stale_label: Label
var scan_selected_label: Label
var scan_estimate_label: Label
var scan_ring: CircularScanGauge
var scan_caption_label: Label
var scan_result_label: Label
var begin_scan_button: Button
var is_scanning: bool = false
var scan_elapsed_seconds: float = 0.0
var scan_duration_seconds: float = 0.0
var ui_refresh_elapsed: float = 0.0
var stats_tab: Button
var scan_tab: Button
# Which scan groups are checked. "all" covers every stored file; otherwise the
# scan covers the union of the checked groups.
var scan_selected_kinds := {"all": true, "never": false, "stale": false}
var scan_check_labels := {}
var scan_queue: Array[FileItem] = []
var manage_close_button: Button
var risk_popup: Control

func _ready():
	visible = false
	_build_interface()

func _process(delta: float):
	if is_scanning and GameCalendar.is_timer_running:
		scan_elapsed_seconds += delta * GameCalendar.time_scale
		var scan_progress = clampf(scan_elapsed_seconds / scan_duration_seconds, 0.0, 1.0)
		scan_ring.set_progress(scan_progress)
		scan_selected_label.text = "%d%%" % int(floor(scan_progress * 100.0))
		scan_caption_label.text = "Scanning"
		if scan_elapsed_seconds >= scan_duration_seconds:
			_complete_full_scan()
	if visible and stats_page.visible:
		ui_refresh_elapsed += delta
		if ui_refresh_elapsed >= 0.25:
			ui_refresh_elapsed = 0.0
			if selected_drive and selected_drive.is_repairing:
				_update_repair_controls()

func open_manage_storage(drives: Array[StorageItemCard]):
	drive_cards = drives
	for drive in drive_cards:
		if drive and not drive.repair_state_changed.is_connected(_on_drive_repair_state_changed):
			drive.repair_state_changed.connect(_on_drive_repair_state_changed)
	_build_drive_selector()
	_refresh_scan_data()
	_show_stats_page()
	selected_drive = null
	for drive in drive_cards:
		if drive and not drive.is_repairing:
			_select_drive(drive)
			break
	_update_repair_controls()
	show()
	move_to_front()

func _build_interface():
	var backdrop = ColorRect.new()
	backdrop.color = PAGE_BG
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(backdrop)
	add_child(backdrop)

	var main_layout = VBoxContainer.new()
	main_layout.add_theme_constant_override("separation", 0)
	_fill(main_layout)
	add_child(main_layout)

	main_layout.add_child(_build_header())
	var page_host = Control.new()
	page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_layout.add_child(page_host)

	stats_page = _build_stats_page()
	_fill(stats_page)
	page_host.add_child(stats_page)

	scan_page = _build_scan_page()
	scan_page.visible = false
	_fill(scan_page)
	page_host.add_child(scan_page)
	_build_repair_confirmation_dialog()
	_build_scan_confirmation_dialog()
	risk_popup = preload("res://scripts/risk_popup.gd").new()
	add_child(risk_popup)

func _build_header() -> PanelContainer:
	var header = PanelContainer.new()
	header.custom_minimum_size.y = 56
	header.add_theme_stylebox_override("panel", _panel_style(Color("#f4f0ff"), 0, Color("#d4cfe4"), 1))

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	header.add_child(row)

	var title = _label("Manage Storage", 18, TEXT_COLOR)
	title.custom_minimum_size.x = 230
	row.add_child(title)
	row.add_child(_spacer())

	var tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	stats_tab = _tab_button("Storage Stats")
	scan_tab = _tab_button("Full Storage Scan")
	stats_tab.pressed.connect(_show_stats_page)
	scan_tab.pressed.connect(_show_scan_page)
	tabs.add_child(stats_tab)
	tabs.add_child(scan_tab)
	row.add_child(tabs)
	row.add_child(_spacer())

	row.add_child(_label("●", 16, Color("#d7d2e3")))
	row.add_child(_label("●", 16, Color("#d7d2e3")))
	var close_button = Button.new()
	close_button.text = "●"
	close_button.flat = true
	close_button.add_theme_color_override("font_color", Color("#ff0078"))
	close_button.add_theme_color_override("font_hover_color", Color("#ff4d9d"))
	close_button.tooltip_text = "Close Manage Storage"
	close_button.pressed.connect(close_manage_storage)
	row.add_child(close_button)
	manage_close_button = close_button
	return header

func _build_stats_page() -> Control:
	var margin = MarginContainer.new()
	_set_margins(margin, 12, 12, 12, 12)
	var content = HBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	margin.add_child(content)

	var sidebar = PanelContainer.new()
	sidebar.custom_minimum_size.x = 265
	sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_theme_stylebox_override("panel", _panel_style(Color("#e2def0"), 0))
	content.add_child(sidebar)
	var sidebar_layout = VBoxContainer.new()
	sidebar_layout.add_theme_constant_override("separation", 8)
	sidebar.add_child(sidebar_layout)
	sidebar_layout.add_child(_label("Storage", 13, MUTED_TEXT))
	drive_list = VBoxContainer.new()
	drive_list.add_theme_constant_override("separation", 5)
	sidebar_layout.add_child(drive_list)

	var right = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)
	_set_margins(right, 22, 24, 22, 18)

	var title_row = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	right.add_child(title_row)
	var drive_glyph = PanelContainer.new()
	drive_glyph.custom_minimum_size = Vector2(62, 62)
	drive_glyph.add_theme_stylebox_override("panel", _panel_style(ACCENT_LIGHT, 12))
	var glyph_label = _label("▣", 32, ACCENT)
	glyph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drive_glyph.add_child(glyph_label)
	title_row.add_child(drive_glyph)
	drive_title_label = _label("Drive", 23, TEXT_COLOR)
	drive_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(drive_title_label)
	title_row.add_child(_spacer())
	capacity_label = _label("", 13, MUTED_TEXT)
	capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	capacity_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(capacity_label)

	capacity_bar = ProgressBar.new()
	capacity_bar.custom_minimum_size.y = 22
	capacity_bar.show_percentage = false
	capacity_bar.add_theme_stylebox_override("background", _panel_style(TRACK_COLOR, 8))
	capacity_bar.add_theme_stylebox_override("fill", _panel_style(ACCENT, 8))
	right.add_child(capacity_bar)

	var legend = HBoxContainer.new()
	legend.add_theme_constant_override("separation", 12)
	legend.add_child(_label("●", 12, ACCENT))
	legend.add_child(_label("Used", 12, MUTED_TEXT))
	legend.add_child(_label("●", 12, TRACK_COLOR))
	legend.add_child(_label("Free", 12, MUTED_TEXT))
	right.add_child(legend)

	var metric_row = HBoxContainer.new()
	metric_row.add_theme_constant_override("separation", 12)
	right.add_child(metric_row)
	var health_card = _metric_card("Storage Health", "—")
	health_value_label = health_card.value
	metric_row.add_child(health_card.panel)
	var wear_card = _metric_card("Storage Integrity", "—")
	wear_value_label = wear_card.value
	metric_row.add_child(wear_card.panel)
	var degradation_card = _metric_card("Daily Degradation Rate", "0.5%")
	degradation_value_label = degradation_card.value
	metric_row.add_child(degradation_card.panel)

	var score_panel = PanelContainer.new()
	score_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	score_panel.add_theme_stylebox_override("panel", _panel_style(CARD_BG, 14))
	right.add_child(score_panel)
	var score_rows = VBoxContainer.new()
	score_rows.add_theme_constant_override("separation", 2)
	score_panel.add_child(score_rows)
	_add_score_row(score_rows, "Capacity", "capacity")
	_add_score_row(score_rows, "Security", "security")
	_add_score_row(score_rows, "Accessibility", "accessibility")
	_add_score_row(score_rows, "Performance", "performance")

	var footer = HBoxContainer.new()
	footer.add_child(_spacer())
	repair_status_label = _label("Repair takes 1 min; the drive is unavailable during repair.", 12, MUTED_TEXT)
	footer.add_child(repair_status_label)
	footer.add_child(_spacer())
	repair_button = _action_button("Repair Storage")
	repair_button.pressed.connect(_on_repair_button_pressed)
	footer.add_child(repair_button)
	right.add_child(footer)
	return margin

func _build_scan_page() -> Control:
	var margin = MarginContainer.new()
	_set_margins(margin, 28, 30, 28, 26)
	var content = HBoxContainer.new()
	content.add_theme_constant_override("separation", 28)
	margin.add_child(content)

	var left = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	content.add_child(left)
	left.add_child(_label("Scan", 13, MUTED_TEXT))

	var summary_panel = PanelContainer.new()
	summary_panel.add_theme_stylebox_override("panel", _panel_style(CARD_BG, 12))
	left.add_child(summary_panel)
	var summary_rows = VBoxContainer.new()
	summary_rows.add_theme_constant_override("separation", 0)
	summary_panel.add_child(summary_rows)
	_add_scan_count_row(summary_rows, "All files", "all")
	_add_scan_count_row(summary_rows, "Never verified", "never")
	_add_scan_count_row(summary_rows, "Not verified in 2+ days", "stale")

	left.add_child(_label("This scan checks for", 13, MUTED_TEXT))
	var checks_panel = PanelContainer.new()
	checks_panel.add_theme_stylebox_override("panel", _panel_style(CARD_BG, 12))
	left.add_child(checks_panel)
	var checks = VBoxContainer.new()
	checks.add_theme_constant_override("separation", 0)
	checks_panel.add_child(checks)
	_add_scan_check_row(checks, "◇", "File Integrity", "Health of each file")
	_add_scan_check_row(checks, "▧", "Format Compatibility", "Whether each file is still supported")
	_add_scan_check_row(checks, "△", "Risk Status", "Current condition of each file")
	_add_scan_check_row(checks, "⌕", "Malicious File", "Files that could harm other data")
	left.add_child(_spacer())

	var right = VBoxContainer.new()
	right.custom_minimum_size.x = 330
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 14)
	content.add_child(right)

	var gauge = Control.new()
	gauge.custom_minimum_size = Vector2(250, 250)
	gauge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	right.add_child(gauge)
	scan_ring = CircularScanGauge.new()
	scan_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gauge.add_child(scan_ring)
	var gauge_content = VBoxContainer.new()
	gauge_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gauge_content.alignment = BoxContainer.ALIGNMENT_CENTER
	gauge_content.add_theme_constant_override("separation", 0)
	gauge_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.add_child(gauge_content)
	scan_selected_label = _label("0", 56, TEXT_COLOR)
	scan_selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gauge_content.add_child(scan_selected_label)
	scan_caption_label = _label("Files selected", 16, MUTED_TEXT)
	scan_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gauge_content.add_child(scan_caption_label)

	begin_scan_button = _action_button("Begin Scan")
	begin_scan_button.custom_minimum_size.x = 170
	begin_scan_button.pressed.connect(_on_begin_scan_pressed)
	right.add_child(begin_scan_button)
	scan_estimate_label = _label("Estimated time: 0 sec", 13, MUTED_TEXT)
	scan_estimate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(scan_estimate_label)
	scan_result_label = _label("", 12, MUTED_TEXT)
	scan_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scan_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scan_result_label.visible = false
	right.add_child(scan_result_label)
	return margin

func _build_drive_selector():
	for child in drive_list.get_children():
		child.queue_free()
	drive_buttons.clear()
	drive_button_cards.clear()
	for drive in drive_cards:
		if drive == null:
			continue
		var button = Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s    %s    %s" % [_drive_glyph(drive.drive_name), drive.drive_name, _format_size(drive.max_capacity_gb)]
		button.custom_minimum_size.y = 38
		button.pressed.connect(_select_drive.bind(drive))
		button.disabled = drive.is_repairing or drive.is_weather_unavailable
		if drive.is_repairing:
			button.text += "    (Repairing)"
		elif drive.is_weather_unavailable:
			button.text += "    (Unavailable)"
		drive_list.add_child(button)
		drive_buttons.append(button)
		drive_button_cards.append(drive)
	_update_drive_button_styles()

func _select_drive(drive: StorageItemCard):
	if drive == null or drive.is_repairing or drive.is_weather_unavailable:
		return
	selected_drive = drive
	_update_drive_button_styles()
	_update_drive_stats()
	_update_repair_controls()

func _update_drive_button_styles():
	for i in range(drive_buttons.size()):
		var button = drive_buttons[i]
		var drive = drive_button_cards[i]
		var selected = drive == selected_drive
		button.disabled = drive.is_repairing or drive.is_weather_unavailable
		button.text = "%s    %s    %s" % [_drive_glyph(drive.drive_name), drive.drive_name, _format_size(drive.max_capacity_gb)]
		if drive.is_repairing:
			button.text += "    (Repairing)"
		elif drive.is_weather_unavailable:
			button.text += "    (Unavailable)"
		button.add_theme_stylebox_override("normal", _panel_style(Color("#d4d0e2") if selected else Color("#e2def0"), 8))
		button.add_theme_stylebox_override("hover", _panel_style(Color("#d4d0e2"), 8))
		button.add_theme_stylebox_override("pressed", _panel_style(Color("#c8c4dc"), 8))
		button.add_theme_color_override("font_color", TEXT_COLOR)
		button.add_theme_color_override("font_hover_color", TEXT_COLOR)

func _update_drive_stats():
	if selected_drive == null:
		return

	var files = selected_drive.stored_files
	var max_gb = selected_drive.max_capacity_gb
	var used_gb = selected_drive.used_capacity_gb
	var capacity_ratio = clampf(used_gb / max_gb * 100.0, 0.0, 100.0) if max_gb > 0.0 else 0.0
	var integrity_total = 0.0
	var not_corrupted_count = 0
	var verified_count = 0
	for file in files:
		integrity_total += file.integrity
		if not file.is_corrupted:
			not_corrupted_count += 1
		if file.is_verified:
			verified_count += 1
	var average_integrity = integrity_total / files.size() if not files.is_empty() else 100.0
	var security = float(not_corrupted_count) / files.size() * 100.0 if not files.is_empty() else 100.0
	var accessibility = float(verified_count) / files.size() * 100.0 if not files.is_empty() else 100.0
	var wear = selected_drive.storage_integrity

	drive_title_label.text = selected_drive.drive_name
	capacity_label.text = "%s of %s used" % [_format_size(used_gb), _format_size(max_gb)]
	capacity_bar.value = capacity_ratio
	health_value_label.text = "%.0f%%" % average_integrity
	wear_value_label.text = "%.0f%%" % wear
	degradation_value_label.text = "%.1f%% / day" % selected_drive.get_daily_integrity_degradation()
	_set_segments("capacity", capacity_ratio)
	_set_segments("security", security)
	_set_segments("accessibility", accessibility)
	_set_segments("performance", average_integrity)

func _refresh_scan_data():
	var all_files = _get_stored_files()
	var never_verified = 0
	var stale_verified = 0
	for file in all_files:
		if _is_never_verified(file):
			never_verified += 1
		elif _is_stale_verified(file):
			stale_verified += 1
	if scan_total_label:
		scan_total_label.text = "%d files" % all_files.size()
		scan_never_label.text = "%d files" % never_verified
		scan_stale_label.text = "%d files" % stale_verified
	_update_scan_selection_ui()

func _is_never_verified(file: FileItem) -> bool:
	return not file.is_verified

func _is_stale_verified(file: FileItem) -> bool:
	return file.is_verified and GameCalendar.current_day - file.last_verified_day >= 2

## Files the scan will cover, based on the checked rows.
func _get_files_to_scan() -> Array[FileItem]:
	var all_files := _get_stored_files()
	if scan_selected_kinds["all"]:
		return all_files
	var selected: Array[FileItem] = []
	for file in all_files:
		if (scan_selected_kinds["never"] and _is_never_verified(file)) or (scan_selected_kinds["stale"] and _is_stale_verified(file)):
			selected.append(file)
	return selected

func _toggle_scan_kind(kind: String):
	if is_scanning:
		return
	scan_selected_kinds[kind] = not scan_selected_kinds[kind]
	# "All files" and the specific groups are exclusive: picking a group unchecks
	# "All files", picking "All files" unchecks the groups.
	if scan_selected_kinds[kind]:
		if kind == "all":
			scan_selected_kinds["never"] = false
			scan_selected_kinds["stale"] = false
		else:
			scan_selected_kinds["all"] = false
	_reset_scan_result_view()
	_update_scan_selection_ui()

func _reset_scan_result_view():
	scan_ring.set_progress(0.0)
	scan_selected_label.add_theme_font_size_override("font_size", 56)
	scan_caption_label.text = "Files selected"
	scan_result_label.hide()
	scan_estimate_label.show()
	begin_scan_button.text = "Begin Scan"

func _update_scan_selection_ui():
	for kind in scan_check_labels:
		var check: Label = scan_check_labels[kind]
		# Keep the slot so the counts don't shift when a row is unchecked.
		check.modulate.a = 1.0 if scan_selected_kinds[kind] else 0.0
	if is_scanning or scan_selected_label == null:
		return
	if scan_caption_label.text == "Scan complete":
		return
	var count := _get_files_to_scan().size()
	scan_selected_label.text = str(count)
	scan_estimate_label.text = "Estimated time: %d sec" % (count * 3)
	begin_scan_button.disabled = count == 0

## Files stored on drives (never files still in Incoming Files), no duplicates.
func _get_stored_files() -> Array[FileItem]:
	var files: Array[FileItem] = []
	for drive in drive_cards:
		if drive == null or drive.is_weather_unavailable:
			continue
		for file in drive.stored_files:
			if file.stored_location.is_empty() or FileManager.pending_files.has(file) or files.has(file):
				continue
			files.append(file)
	return files

func _on_repair_button_pressed():
	if selected_drive == null or selected_drive.is_repairing or selected_drive.is_weather_unavailable:
		return
	pending_repair_drive = selected_drive
	var drive_texture: Texture2D = REPAIR_DRIVE_TEXTURES.get(pending_repair_drive.drive_name, REPAIR_DRIVE_TEXTURES["USB"])
	repair_confirmation_drive_art.texture = drive_texture
	repair_confirmation_overlay.show()
	repair_confirmation_overlay.move_to_front()

func _build_repair_confirmation_dialog():
	repair_confirmation_overlay = Control.new()
	repair_confirmation_overlay.visible = false
	repair_confirmation_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(repair_confirmation_overlay)
	add_child(repair_confirmation_overlay)

	var dimmer = ColorRect.new()
	dimmer.color = Color(0.08, 0.07, 0.12, 0.30)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(dimmer)
	repair_confirmation_overlay.add_child(dimmer)

	var centering = CenterContainer.new()
	_fill(centering)
	repair_confirmation_overlay.add_child(centering)

	var modal = Control.new()
	modal.custom_minimum_size = Vector2(405, 217)
	modal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	centering.add_child(modal)

	var background = TextureRect.new()
	background.texture = REPAIR_MODAL_BG
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(background)
	modal.add_child(background)

	var content = MarginContainer.new()
	_set_margins(content, 34, 3, 34, 11)
	_fill(content)
	modal.add_child(content)
	var layout = VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 0)
	content.add_child(layout)

	repair_confirmation_drive_art = TextureRect.new()
	repair_confirmation_drive_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	repair_confirmation_drive_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	repair_confirmation_drive_art.custom_minimum_size = Vector2(337, 142)
	repair_confirmation_drive_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	repair_confirmation_drive_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(repair_confirmation_drive_art)

	var estimate = TextureRect.new()
	estimate.texture = REPAIR_ESTIMATE_TEXTURE
	estimate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	estimate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	estimate.custom_minimum_size = Vector2(158, 13)
	estimate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	estimate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(estimate)

	var button_row = HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	button_row.add_theme_constant_override("separation", 20)
	layout.add_child(button_row)
	var cancel_button = _repair_image_button(REPAIR_CANCEL_TEXTURE)
	cancel_button.pressed.connect(_on_cancel_repair_confirmation)
	button_row.add_child(cancel_button)
	var confirm_repair_button = _repair_image_button(REPAIR_CONFIRM_TEXTURE)
	confirm_repair_button.pressed.connect(_on_confirm_repair_pressed)
	button_row.add_child(confirm_repair_button)

func _repair_image_button(texture: Texture2D) -> TextureButton:
	var button = TextureButton.new()
	button.texture_normal = texture
	button.texture_hover = texture
	button.texture_pressed = texture
	button.texture_focused = texture
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.custom_minimum_size = Vector2(132, 31)
	button.size = button.custom_minimum_size
	return button

func _on_cancel_repair_confirmation():
	repair_confirmation_overlay.hide()
	pending_repair_drive = null

func _on_confirm_repair_pressed():
	var drive_to_repair = pending_repair_drive
	repair_confirmation_overlay.hide()
	pending_repair_drive = null
	if drive_to_repair == null or drive_to_repair.is_repairing or drive_to_repair.is_weather_unavailable:
		return
	repair_status_label.text = "Repair started. This drive is temporarily unavailable."
	repair_storage_requested.emit(drive_to_repair)
	_update_repair_controls()

func _on_drive_repair_state_changed(drive: StorageItemCard):
	_update_drive_button_styles()
	if drive == selected_drive and drive.is_weather_unavailable:
		selected_drive = null
		for candidate in drive_cards:
			if candidate and not candidate.is_repairing and not candidate.is_weather_unavailable:
				_select_drive(candidate)
				return
		_update_drive_button_styles()
		_update_repair_controls()
		return
	if selected_drive == null and drive and not drive.is_repairing and not drive.is_weather_unavailable:
		_select_drive(drive)
		return
	if drive != selected_drive:
		return
	_update_drive_stats()
	_update_repair_controls()
	if not drive.is_repairing:
		repair_status_label.text = "Repair complete. Verified files were restored up to the drive integrity."

func _update_repair_controls():
	if repair_button == null:
		return
	if selected_drive == null:
		repair_button.disabled = true
		repair_button.text = "Repair Storage"
		return
	if selected_drive.is_repairing or selected_drive.is_weather_unavailable:
		repair_button.disabled = true
		if selected_drive.is_repairing:
			repair_button.text = "Repairing... %ds" % int(ceil(selected_drive.repair_time_remaining))
			repair_status_label.text = "This drive is unavailable while repair is in progress."
		else:
			repair_button.text = "Unavailable"
			repair_status_label.text = "Cloud Storage and Local Server are unavailable during extreme weather."
	else:
		repair_button.disabled = false
		repair_button.text = "Repair Storage"

func _on_begin_scan_pressed():
	if is_scanning:
		_cancel_full_scan()
		return
	scan_confirmation_overlay.show()
	scan_confirmation_overlay.move_to_front()

func _on_cancel_scan_confirmation():
	scan_confirmation_overlay.hide()

func _on_confirm_scan_pressed():
	scan_confirmation_overlay.hide()
	begin_scan_requested.emit()
	scan_elapsed_seconds = 0.0
	scan_queue = _get_files_to_scan()
	scan_duration_seconds = maxf(float(scan_queue.size()) * 3.0, 1.0)
	is_scanning = true
	scan_ring.set_progress(0.0)
	scan_selected_label.add_theme_font_size_override("font_size", 56)
	scan_selected_label.text = "0%"
	scan_caption_label.text = "Scanning"
	scan_result_label.hide()
	scan_estimate_label.hide()
	begin_scan_button.disabled = false
	begin_scan_button.text = "Cancel"
	_set_scan_lock(true)

func _build_scan_confirmation_dialog():
	scan_confirmation_overlay = Control.new()
	scan_confirmation_overlay.name = "ScanConfirmationOverlay"
	scan_confirmation_overlay.visible = false
	scan_confirmation_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(scan_confirmation_overlay)
	add_child(scan_confirmation_overlay)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.08, 0.07, 0.12, 0.30)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(dimmer)
	scan_confirmation_overlay.add_child(dimmer)

	var centering := CenterContainer.new()
	_fill(centering)
	scan_confirmation_overlay.add_child(centering)

	var modal := Control.new()
	# The PNG includes transparent shadow margins. At this scale its visible card
	# matches the 405x217 repair confirmation card.
	var art_scale: float = 405.0 / 1682.0
	var art_size := Vector2(2082.0, 1300.0) * art_scale
	modal.custom_minimum_size = art_size
	modal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	centering.add_child(modal)

	var background := TextureRect.new()
	background.texture = SCAN_CONFIRMATION_TEXTURE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(background)
	modal.add_child(background)

	var cancel_button := _scan_image_button()
	cancel_button.position = Vector2(418.0, 852.0) * art_scale
	cancel_button.custom_minimum_size = Vector2(555.0, 130.0) * art_scale
	cancel_button.size = cancel_button.custom_minimum_size
	cancel_button.pressed.connect(_on_cancel_scan_confirmation)
	modal.add_child(cancel_button)

	var begin_button := _scan_image_button()
	begin_button.position = Vector2(1095.0, 852.0) * art_scale
	begin_button.custom_minimum_size = Vector2(553.0, 130.0) * art_scale
	begin_button.size = begin_button.custom_minimum_size
	begin_button.pressed.connect(_on_confirm_scan_pressed)
	modal.add_child(begin_button)

func _scan_image_button() -> Button:
	var button := Button.new()
	button.text = ""
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	var clear_style := StyleBoxFlat.new()
	clear_style.bg_color = Color(0, 0, 0, 0)
	button.add_theme_stylebox_override("normal", clear_style)
	button.add_theme_stylebox_override("hover", clear_style)
	button.add_theme_stylebox_override("pressed", clear_style)
	button.add_theme_stylebox_override("focus", clear_style)
	return button

func _cancel_full_scan():
	is_scanning = false
	_set_scan_lock(false)
	scan_queue.clear()
	_reset_scan_result_view()
	begin_scan_button.disabled = false
	_update_scan_selection_ui()

func _complete_full_scan():
	is_scanning = false
	_set_scan_lock(false)
	scan_elapsed_seconds = scan_duration_seconds
	scan_ring.set_progress(1.0)
	# Drop files that were deleted or moved off-network during the scan.
	var still_stored := _get_stored_files()
	var scanned: Array[FileItem] = []
	for file in scan_queue:
		if still_stored.has(file):
			scanned.append(file)
	scan_queue.clear()
	var result = FileManager.run_full_storage_scan(scanned, GameCalendar.current_day)
	_refresh_scan_data()
	scan_selected_label.text = "Done"
	scan_selected_label.add_theme_font_size_override("font_size", 42)
	scan_caption_label.text = "Scan complete"
	scan_estimate_label.hide()
	scan_result_label.text = "%d high risk  •  %d moderate risk  •  %d threats" % [result["high"], result["moderate"], result["threats"]]
	scan_result_label.show()
	begin_scan_button.disabled = false
	begin_scan_button.text = "Scan Again"
	# One warning card per High / Moderate risk file (viruses are always High).
	risk_popup.show_files(scanned)

func _add_scan_count_row(parent: VBoxContainer, title: String, kind: String):
	var row = HBoxContainer.new()
	row.custom_minimum_size.y = 48
	row.add_theme_constant_override("separation", 10)
	_set_margins(row, 16, 8, 16, 8)
	var title_label = _label(title, 13, TEXT_COLOR)
	row.add_child(title_label)
	row.add_child(_spacer())
	var value = _label("0 files", 12, MUTED_TEXT)
	row.add_child(value)
	var check = _label("✓", 17, ACCENT)
	check.custom_minimum_size.x = 18
	row.add_child(check)
	scan_check_labels[kind] = check
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_toggle_scan_kind(kind)
	)
	parent.add_child(row)
	match kind:
		"all": scan_total_label = value
		"never": scan_never_label = value
		"stale": scan_stale_label = value
	if kind != "stale":
		var separator = HSeparator.new()
		parent.add_child(separator)

func _add_scan_check_row(parent: VBoxContainer, glyph: String, title: String, description: String):
	var row = HBoxContainer.new()
	row.custom_minimum_size.y = 52
	row.add_theme_constant_override("separation", 12)
	_set_margins(row, 14, 6, 14, 6)
	var icon = PanelContainer.new()
	icon.custom_minimum_size = Vector2(32, 32)
	icon.add_theme_stylebox_override("panel", _panel_style(ACCENT_LIGHT, 8))
	var icon_label = _label(glyph, 16, ACCENT)
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_child(icon_label)
	row.add_child(icon)
	var text_column = VBoxContainer.new()
	text_column.add_theme_constant_override("separation", 1)
	text_column.add_child(_label(title, 13, TEXT_COLOR))
	text_column.add_child(_label(description, 11, MUTED_TEXT))
	row.add_child(text_column)
	parent.add_child(row)
	if parent.get_child_count() % 2 == 0:
		parent.add_child(HSeparator.new())

func _add_score_row(parent: VBoxContainer, title: String, key: String):
	var row = HBoxContainer.new()
	row.custom_minimum_size.y = 38
	row.add_theme_constant_override("separation", 12)
	var title_label = _label(title, 13, TEXT_COLOR)
	title_label.custom_minimum_size.x = 130
	row.add_child(title_label)
	var segments = HBoxContainer.new()
	segments.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segments.add_theme_constant_override("separation", 8)
	row.add_child(segments)
	var segment_list: Array[PanelContainer] = []
	for i in range(5):
		var segment = PanelContainer.new()
		segment.custom_minimum_size = Vector2(48, 14)
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.add_theme_stylebox_override("panel", _panel_style(TRACK_COLOR, 8))
		segments.add_child(segment)
		segment_list.append(segment)
	parent.add_child(row)
	score_segments[key] = segment_list
	if key != "performance":
		parent.add_child(HSeparator.new())

func _set_segments(key: String, value: float):
	if not score_segments.has(key):
		return
	var filled = int(ceil(clampf(value, 0.0, 100.0) / 20.0))
	for index in range(score_segments[key].size()):
		var segment: PanelContainer = score_segments[key][index]
		var color = ACCENT if index < filled else TRACK_COLOR
		segment.add_theme_stylebox_override("panel", _panel_style(color, 8))

func _metric_card(title: String, initial_value: String) -> Dictionary:
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.y = 78
	panel.add_theme_stylebox_override("panel", _panel_style(CARD_BG, 14))
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	column.add_child(_label(title, 12, MUTED_TEXT))
	var value = _label(initial_value, 25, TEXT_COLOR)
	column.add_child(value)
	return {"panel": panel, "value": value}

func _drive_glyph(drive_name: String) -> String:
	if drive_name.contains("Cloud"):
		return "☁"
	if drive_name == "USB":
		return "▯"
	if drive_name.contains("Server"):
		return "▤"
	return "▣"

func _format_size(gigabytes: float) -> String:
	if gigabytes >= 1000.0:
		return "%.1f TB" % (gigabytes / 1000.0)
	return "%.0f GB" % gigabytes

## Close button: blocked while a scan is running. The scan page goes back to its
## default "files selected" state for the next visit.
func close_manage_storage():
	if is_scanning:
		return
	_reset_scan_to_default()
	hide()

## Close everything immediately (new day / computer crash), cancelling any scan.
func force_close():
	if is_scanning:
		_cancel_full_scan()
	if scan_confirmation_overlay:
		scan_confirmation_overlay.hide()
	if repair_confirmation_overlay:
		repair_confirmation_overlay.hide()
	if risk_popup:
		risk_popup.hide()
	_reset_scan_to_default()
	if stats_page:
		_show_stats_page()
	hide()

func _reset_scan_to_default():
	if is_scanning or scan_ring == null:
		return
	scan_selected_kinds = {"all": true, "never": false, "stale": false}
	_reset_scan_result_view()
	_refresh_scan_data()

## While scanning, only the scan's Cancel button can be used.
func _set_scan_lock(locked: bool):
	if manage_close_button:
		manage_close_button.disabled = locked
	if stats_tab:
		stats_tab.disabled = locked
	if scan_tab:
		scan_tab.disabled = locked

func _show_stats_page():
	_reset_scan_to_default()
	stats_page.visible = true
	scan_page.visible = false
	_update_tab_styles()

func _show_scan_page():
	stats_page.visible = false
	scan_page.visible = true
	_refresh_scan_data()
	_update_tab_styles()

func _update_tab_styles():
	var stats_selected = stats_page.visible
	_style_button(stats_tab, Color("#faf8ff") if stats_selected else Color("#d7d2e3"), Color("#d4cfe4"), 8)
	_style_button(scan_tab, Color("#faf8ff") if not stats_selected else Color("#d7d2e3"), Color("#d4cfe4"), 8)

func _tab_button(text: String) -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(140, 34)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", TEXT_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", TEXT_COLOR)
	button.add_theme_color_override("font_focus_color", TEXT_COLOR)
	return button

func _action_button(text: String) -> Button:
	var button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 38)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	_style_button(button, ACCENT, Color("#5051e4"), 9)
	return button

func _style_button(button: Button, normal_color: Color, hover_color: Color, radius: int):
	button.add_theme_stylebox_override("normal", _panel_style(normal_color, radius))
	button.add_theme_stylebox_override("hover", _panel_style(hover_color, radius))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("#bdb9d1"), radius))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _label(text: String, font_size: int, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _spacer() -> Control:
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer

func _panel_style(background: Color, radius: int = 0, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = background
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.content_margin_left = 12
	style.content_margin_top = 8
	style.content_margin_right = 12
	style.content_margin_bottom = 8
	return style

func _set_margins(container: Control, left: int, top: int, right: int, bottom: int):
	container.add_theme_constant_override("margin_left", left)
	container.add_theme_constant_override("margin_top", top)
	container.add_theme_constant_override("margin_right", right)
	container.add_theme_constant_override("margin_bottom", bottom)

func _fill(control: Control):
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
