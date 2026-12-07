class_name StorageDialog
extends Control

signal storage_completed(file: FileItem, target_drive_type: String)
signal backup_completed(file: FileItem)

@onready var selection_page = %SelectionPage
@onready var saving_page = %SavingPage
@onready var title_label: Label = $PanelContainer/VBoxContainer/TitleBar/TitleLabel
@onready var legacy_panel: Control = $PanelContainer

# Selection-page node references.
@onready var file_icon: TextureRect = %FileIcon
@onready var file_info_label: Label = %FileInfoLabel
@onready var drive_cards = [%InternalCard, %ExternalCard, %CloudCard, %LocalCard, %USBCard]

# Progress-page node references.
@onready var saving_label: Label = %SavingLabel
@onready var progress_bar: ProgressBar = %ProgressBar
@onready var show_details_button: Button = %ShowDetailsButton
@onready var log_text_edit: TextEdit = %LogTextEdit

@onready var confirm_button: Button = %ConfirmationButton
@onready var close_button: Button = %CloseButton

var current_file: FileItem = null
var selected_drive_type: String = "internal"
var selected_card: StorageItemCard = null

var current_tween: Tween = null
var is_saving: bool = false
var is_finished: bool = false
var is_backup_mode: bool = false
var base_file_info_text: String = ""

# Backup-specific artwork. The normal Storage flow keeps its existing layout.
var artwork_overlay: Control
var selection_window: Control
var progress_window: Control
var selection_rows: TextureRect
var selected_row_art: Array[TextureRect] = []
var capacity_labels: Array[Label] = []
var row_hover_art: Array[ColorRect] = []
var art_notice_label: Label
var art_confirm_button: Button
var art_selection_confirm_disabled: TextureRect
var art_progress_confirm_disabled: TextureRect
var art_selection_cancel_button: TextureButton
var art_progress_cancel_button: TextureButton
var art_finish_button: TextureButton
var art_selection_close_button: Button
var art_progress_close_button: Button
var art_progress_bar: ProgressBar
var art_progress_track: TextureRect
var art_progress_fill: TextureRect
var art_progress_status: Label
var art_success_message: TextureRect
var art_show_details_button: TextureButton
var art_log_text: TextEdit

const BACKUP_ASSET_ROOT := "res://assets/final/features/backup/"
const BACKUP_DRIVE_SELECTED_TEXTURES := [
	BACKUP_ASSET_ROOT + "destination/backup_destination_drive_internal_selected.png",
	BACKUP_ASSET_ROOT + "destination/backup_destination_drive_external_selected.png",
	BACKUP_ASSET_ROOT + "destination/backup_destination_drive_cloud_storage_selected.png",
	BACKUP_ASSET_ROOT + "destination/backup_destination_drive_local_server_selected.png",
	BACKUP_ASSET_ROOT + "destination/backup_destination_drive_usb_selected.png",
]

# Preload drive icons from their project paths.
const ICON_LOCAL = preload("res://assets/local.png")
const ICON_CLOUD = preload("res://assets/cloud.png")
const ICON_USB = preload("res://assets/usb.png")
const ICON_EXTERNAL = preload("res://assets/externalstorage.png")

func _ready():
	hide()
	close_button.pressed.connect(_on_close_pressed)
	confirm_button.pressed.connect(_on_action_button_pressed)
	show_details_button.pressed.connect(_on_toggle_details)
	_build_backup_art_ui()
	_init_drive_cards()
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather_rain_started):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather_rain_started)
	if not GameCalendar.day_changed.is_connected(_on_day_changed_refresh_drives):
		GameCalendar.day_changed.connect(_on_day_changed_refresh_drives)
	
	# Connect click and double-click input on the drive cards.
	for card in drive_cards:
		if card:
			card.gui_input.connect(func(event): _on_card_gui_input(event, card))

func open_storage_dialog(file: FileItem):
	_open_dialog(file, false)

func open_backup_dialog(file: FileItem):
	_open_dialog(file, true)

func _open_dialog(file: FileItem, backup_mode: bool):
	current_file = file
	is_backup_mode = backup_mode
	is_saving = false
	is_finished = false
	legacy_panel.visible = not is_backup_mode
	artwork_overlay.visible = is_backup_mode
	
	# Refresh the selection page.
	if title_label:
		title_label.text = "Create Backup" if is_backup_mode else "Storage"
	if is_backup_mode:
		file_info_label.text = "Select where you want to save your backup\n%s\nSize: %s" % [file.title, file.get_formatted_size()]
		file_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		file_info_label.text = "%s\nSize: %s" % [file.title, file.get_formatted_size()]
		file_info_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	base_file_info_text = file_info_label.text
	_sync_drive_cards()
	selection_page.show()
	saving_page.hide()
	log_text_edit.hide()
	show_details_button.text = "Show details"
	if is_backup_mode:
		selection_window.show()
		progress_window.hide()
		selection_rows.texture = load(BACKUP_ASSET_ROOT + "destination/backup_destination_drive_rows_default.png")
		art_log_text.hide()
		art_notice_label.text = ""
		art_notice_label.hide()
		art_progress_status.show()
		art_success_message.hide()
		art_show_details_button.show()
		art_show_details_button.disabled = false
		art_progress_bar.value = 0.0
	
	confirm_button.text = "Confirm"
	confirm_button.disabled = false
	
	# For regular storage, select the first available drive.
	selected_card = null
	confirm_button.disabled = true
	if not is_backup_mode:
		for card in drive_cards:
			var drive_type = _get_type_from_card(card)
			if not _is_live_drive_repairing(drive_type) and not _is_live_drive_weather_unavailable(drive_type):
				_select_card(card, drive_type)
				break
	if is_backup_mode:
		selected_card = null
		selected_drive_type = "internal"
		_refresh_backup_art_selection()
	show()

func _on_card_gui_input(event: InputEvent, card: StorageItemCard):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var drive_type = _get_type_from_card(card)
		if _is_live_drive_repairing(drive_type) or _is_live_drive_weather_unavailable(drive_type):
			file_info_label.text = base_file_info_text + "\nThis drive is currently unavailable."
			return
		_select_card(card, drive_type)
		
		# Start immediately on double-click.
		if event.double_click:
			_start_saving_process()

func _on_backup_drive_pressed(index: int):
	if index < 0 or index >= drive_cards.size():
		return
	var card: StorageItemCard = drive_cards[index]
	var drive_type := _get_type_from_card(card)
	if _is_live_drive_repairing(drive_type) or _is_live_drive_weather_unavailable(drive_type):
		_set_backup_notice("This drive is currently unavailable.")
		return
	_set_backup_notice("")
	_select_card(card, drive_type)

func _on_backup_drive_hover(index: int, hovering: bool):
	if index >= 0 and index < row_hover_art.size():
		# Only the hovered row gets a highlight; the other rows keep their default look.
		row_hover_art[index].visible = hovering and selected_card != drive_cards[index]

func _select_card(card: StorageItemCard, drive_type: String):
	if card == null or _is_live_drive_repairing(drive_type) or _is_live_drive_weather_unavailable(drive_type):
		return
	selected_card = card
	selected_drive_type = drive_type
	confirm_button.disabled = false
	file_info_label.text = base_file_info_text
	# Highlight the selected card with modulation or a custom style.
	for c in drive_cards:
		if c:
			var card_type = _get_type_from_card(c)
			c.modulate = Color(0.55, 0.55, 0.6, 1.0) if _is_live_drive_repairing(card_type) else Color.WHITE
	if card:
		card.modulate = Color(1.2, 1.2, 0.8, 1) # Highlight the selected card.
	if is_instance_valid(artwork_overlay):
		_refresh_backup_art_selection()

func _get_type_from_card(card: StorageItemCard) -> String:
	if card == drive_cards[0]: return "internal"
	if card == drive_cards[1]: return "external"
	if card == drive_cards[2]: return "cloud"
	if card == drive_cards[3]: return "local"
	return "usb"

# Handle the bottom-right action button.
func _on_action_button_pressed():
	if is_finished:
		# Finish closes the window.
		hide()
		if not is_backup_mode and get_node_or_null("/root/FileManager") == null:
			emit_signal("storage_completed", current_file, selected_drive_type)
	elif is_saving:
		# Cancel the operation in progress.
		_cancel_saving()
	else:
		# Confirm starts the save operation.
		_start_saving_process()

func _start_saving_process():
	if current_file == null or selected_card == null:
		return
	if _is_live_file_source_weather_unavailable() or _is_live_drive_repairing(selected_drive_type) or _is_live_drive_weather_unavailable(selected_drive_type):
		file_info_label.text = base_file_info_text + "\nThis drive is currently unavailable."
		_set_backup_notice("This drive is currently unavailable.")
		return
	if not is_backup_mode and current_file.stored_location == selected_drive_type:
		file_info_label.text = base_file_info_text + "\nThis file is already stored on this drive."
		return
	var live_drive = _get_live_drive(selected_drive_type)
	var used_gb = live_drive.used_capacity_gb if live_drive else selected_card.used_capacity_gb
	var max_gb = live_drive.max_capacity_gb if live_drive else selected_card.max_capacity_gb
	var file_size_gb = current_file.get_size_gb()
	if used_gb + file_size_gb > max_gb:
		file_info_label.text = base_file_info_text + "\nNot enough free space on this drive."
		_set_backup_notice("Not enough free space on this drive.")
		return
	_set_backup_notice("")
	is_saving = true
	selection_page.hide()
	saving_page.show()
	saving_label.text = "Creating backup..." if is_backup_mode else "Saving..."
	if is_backup_mode:
		selection_window.hide()
		progress_window.show()
		_set_backup_progress_art(false)
		art_progress_status.text = "Creating Backup..."
		art_progress_status.show()
		art_success_message.hide()
		art_progress_cancel_button.show()
		art_finish_button.hide()
		art_confirm_button.hide()
		art_progress_confirm_disabled.show()
		art_show_details_button.show()
		art_progress_bar.value = 0.0
		art_log_text.clear()
	
	confirm_button.text = "Cancel"
	progress_bar.value = 0.0
	log_text_edit.clear()
	
	# Action time from ActionTime.xlsx: base x file size x target drive speed.
	var duration = GameBalance.action_seconds("backup" if is_backup_mode else "store", current_file.get_size_mb(), selected_drive_type)
	
	if current_tween and current_tween.is_running():
		current_tween.kill()
		
	current_tween = create_tween()
	if is_backup_mode:
		current_tween.tween_property(art_progress_bar, "value", 100.0, duration)
	else:
		current_tween.tween_property(progress_bar, "value", 100.0, duration)
	
	_simulate_log_stream(duration)
	
	current_tween.finished.connect(func():
		is_saving = false
		is_finished = true
		if is_backup_mode:
			var backup_created = FileManager.create_backup(current_file, selected_drive_type)
			saving_label.text = "Backup created successfully!" if backup_created else "Backup failed."
			if backup_created:
				emit_signal("backup_completed", current_file)
			_set_backup_progress_art(backup_created)
			art_progress_status.visible = not backup_created
			if not backup_created:
				art_progress_status.text = "Backup failed. Please try again."
			art_success_message.visible = backup_created
			art_progress_cancel_button.hide()
			art_progress_confirm_disabled.hide()
			art_finish_button.show()
			art_show_details_button.visible = backup_created
		else:
			FileManager.store_file(current_file, selected_drive_type)
			saving_label.text = "Saved successfully!"
		confirm_button.text = "Finish"
	)

func _simulate_log_stream(duration: float):
	var log_lines = [
			"[INIT] Opening target storage handle...",
					"[INFO] Resolving directory allocation table...",
					"[INFO] Checking destination cluster availability...",
					"[SECTOR] Allocated block 0x7F00..0x81FF (4096 KB)",
					"[STREAM] Opening source data stream buffer...",
					"[WRITE] Writing chunk 01/10 [0x0000..0x0400] -> OK",
					"[WRITE] Writing chunk 02/10 [0x0400..0x0800] -> OK",
					"[WRITE] Writing chunk 03/10 [0x0800..0x0C00] -> OK",
					"[WRITE] Writing chunk 04/10 [0x0C00..0x1000] -> OK",
					"[WRITE] Writing chunk 05/10 [0x1000..0x1400] -> OK",
					"[WRITE] Writing chunk 06/10 [0x1400..0x1800] -> OK",
					"[WRITE] Writing chunk 07/10 [0x1800..0x1C00] -> OK",
					"[WRITE] Writing chunk 08/10 [0x1C00..0x2000] -> OK",
					"[WRITE] Writing chunk 09/10 [0x2000..0x2400] -> OK",
					"[WRITE] Writing chunk 10/10 [0x2400..0x2800] -> OK",
					"[VERIFY] Calculating SHA-256 checksum...",
					"[VERIFY] Hash match: e3b0c44298fc1c149afbf4c8996fb924",
					"[SYNC] Flushing memory buffer to physical storage...",
					"[MFT] Updating Master File Table record...",
					"[SECURITY] Writing block encryption header...",
					"[SYSTEM] Closing handle 0x004F...",
					"[STATUS] Storage process completed successfully."
	]
	var interval = duration / log_lines.size()
	
	for i in range(log_lines.size()):
		# Offset each timer so the first log line appears after its interval.
		get_tree().create_timer((i + 1) * interval).timeout.connect(func():
			if is_saving and log_text_edit:
				# Append to the TextEdit and keep it scrolled to the latest line.
				if log_text_edit is TextEdit:
					log_text_edit.text += log_lines[i] + "\n"
					# Scroll to the latest line.
					log_text_edit.set_caret_line(log_text_edit.get_line_count() - 1)
					if is_backup_mode and art_log_text:
						art_log_text.text += log_lines[i] + "\n"
						art_log_text.scroll_vertical = art_log_text.get_line_count()
				
				print("[Log Stream] Appended log: ", log_lines[i]) # Print each line for debugging.
		)

func _cancel_saving():
	if current_tween and current_tween.is_running():
		current_tween.kill()
	is_saving = false
	is_finished = false
	saving_page.hide()
	selection_page.show()
	confirm_button.text = "Confirm"
	if is_backup_mode:
		progress_window.hide()
		selection_window.show()
		art_progress_status.show()
		art_success_message.hide()
		art_selection_cancel_button.show()
		art_finish_button.hide()
		art_selection_confirm_disabled.hide()
		art_confirm_button.show()
		art_show_details_button.hide()
		art_log_text.hide()
		_refresh_backup_art_selection()

func _on_extreme_weather_rain_started(_event_day: int) -> void:
	_sync_drive_cards()
	var affected_file := current_file
	if is_saving and affected_file != null:
		_cancel_saving()
		affected_file.apply_corruption(30.0)
		file_info_label.text = base_file_info_text + "\nExtreme weather interrupted the operation. File integrity decreased by 30%."
		if is_backup_mode and art_notice_label:
			art_notice_label.text = "Extreme weather interrupted the backup. File integrity decreased by 30%."
			art_notice_label.show()
	_refresh_drive_availability()

func _on_day_changed_refresh_drives(_new_day: int, _week: int, _day_in_week: int) -> void:
	_sync_drive_cards()
	_refresh_drive_availability()

func _refresh_drive_availability() -> void:
	var selection_invalid := selected_card != null and (_is_live_drive_repairing(selected_drive_type) or _is_live_drive_weather_unavailable(selected_drive_type))
	if selection_invalid:
		selected_card = null
		confirm_button.disabled = true
	for card in drive_cards:
		if card == null:
			continue
		var drive_type := _get_type_from_card(card)
		var unavailable := _is_live_drive_repairing(drive_type) or _is_live_drive_weather_unavailable(drive_type)
		card.modulate = Color(0.55, 0.55, 0.6, 1.0) if unavailable else Color.WHITE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE if unavailable else Control.MOUSE_FILTER_STOP
	if is_instance_valid(artwork_overlay):
		_refresh_backup_art_selection()

func _on_toggle_details():
	log_text_edit.visible = not log_text_edit.visible
	show_details_button.text = "Hide details" if log_text_edit.visible else "Show details"
	if is_backup_mode and art_log_text:
		art_log_text.visible = not art_log_text.visible

func _on_close_pressed():
	if is_saving:
		_cancel_saving()
	hide()
	legacy_panel.hide()
	artwork_overlay.hide()

func _build_backup_art_ui():
	artwork_overlay = Control.new()
	artwork_overlay.name = "BackupArtworkOverlay"
	artwork_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	artwork_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	artwork_overlay.z_index = 10
	artwork_overlay.theme = load("res://scenes/GREENTHEME.tres")
	add_child(artwork_overlay)
	
	var dimmer := ColorRect.new()
	dimmer.name = "BackdropDimmer"
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.055, 0.05, 0.12, 0.46)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	artwork_overlay.add_child(dimmer)
	
	selection_window = Control.new()
	selection_window.name = "BackupDestinationWindow"
	selection_window.mouse_filter = Control.MOUSE_FILTER_STOP
	artwork_overlay.add_child(selection_window)
	var selection_bg := _add_art_texture(selection_window, "WindowBackground", BACKUP_ASSET_ROOT + "destination/backup_destination_window_background.png")
	var selection_title := _add_art_texture(selection_window, "WindowTitle", BACKUP_ASSET_ROOT + "shared/backup_window_title.png")
	var selection_controls := _add_art_texture(selection_window, "WindowControls", BACKUP_ASSET_ROOT + "shared/backup_window_controls_inactive.png")
	var selection_close_dot := _add_art_texture(selection_window, "WindowCloseDot", BACKUP_ASSET_ROOT + "shared/backup_window_close_dot.png")
	var instruction := _add_art_texture(selection_window, "SelectDestinationInstruction", BACKUP_ASSET_ROOT + "destination/backup_destination_instruction.png")
	var table_bg := _add_art_texture(selection_window, "DestinationTableBackground", BACKUP_ASSET_ROOT + "destination/backup_destination_table_background.png")
	var table_headers := _add_art_texture(selection_window, "DestinationTableHeaders", BACKUP_ASSET_ROOT + "destination/backup_destination_table_column_headers.png")
	selection_rows = _add_art_texture(selection_window, "DriveRows", BACKUP_ASSET_ROOT + "destination/backup_destination_drive_rows_default.png")
	selection_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	for i in range(5):
		var hover := ColorRect.new()
		hover.name = "DriveHover%d" % i
		hover.color = Color(0.36, 0.33, 0.90, 0.14)
		hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hover.hide()
		selection_window.add_child(hover)
		row_hover_art.append(hover)
		
		var selected := _add_art_texture(selection_window, "DriveSelected%d" % i, BACKUP_DRIVE_SELECTED_TEXTURES[i])
		selected.hide()
		selected_row_art.append(selected)
		
		var click_area := Button.new()
		click_area.name = "DriveClickArea%d" % i
		click_area.text = ""
		click_area.flat = true
		click_area.focus_mode = Control.FOCUS_NONE
		click_area.mouse_filter = Control.MOUSE_FILTER_STOP
		var clear_style := StyleBoxFlat.new()
		clear_style.bg_color = Color(0, 0, 0, 0)
		click_area.add_theme_stylebox_override("normal", clear_style)
		click_area.add_theme_stylebox_override("hover", clear_style)
		click_area.add_theme_stylebox_override("pressed", clear_style)
		click_area.add_theme_stylebox_override("focus", clear_style)
		click_area.pressed.connect(_on_backup_drive_pressed.bind(i))
		click_area.mouse_entered.connect(_on_backup_drive_hover.bind(i, true))
		click_area.mouse_exited.connect(_on_backup_drive_hover.bind(i, false))
		selection_window.add_child(click_area)
		
		var free_label := _make_capacity_label("FreeSpace%d" % i)
		var total_label := _make_capacity_label("TotalCapacity%d" % i)
		selection_window.add_child(free_label)
		selection_window.add_child(total_label)
		capacity_labels.append(free_label)
		capacity_labels.append(total_label)
	
	art_notice_label = Label.new()
	art_notice_label.name = "BackupNotice"
	art_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	art_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	art_notice_label.add_theme_color_override("font_color", Color(0.72, 0.12, 0.28))
	art_notice_label.hide()
	selection_window.add_child(art_notice_label)
	
	art_selection_cancel_button = _make_texture_button("CancelButton", BACKUP_ASSET_ROOT + "shared/backup_cancel_button.png")
	art_selection_cancel_button.pressed.connect(_on_close_pressed)
	selection_window.add_child(art_selection_cancel_button)
	art_confirm_button = _make_action_button("ConfirmButton", "Confirm")
	art_confirm_button.pressed.connect(_on_action_button_pressed)
	selection_window.add_child(art_confirm_button)
	art_selection_confirm_disabled = _add_art_texture(selection_window, "ConfirmDisabled", BACKUP_ASSET_ROOT + "shared/backup_confirm_disabled.png")
	art_selection_confirm_disabled.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_selection_confirm_disabled.hide()
	
	progress_window = Control.new()
	progress_window.name = "BackupProgressWindow"
	progress_window.mouse_filter = Control.MOUSE_FILTER_STOP
	progress_window.hide()
	artwork_overlay.add_child(progress_window)
	var progress_bg := _add_art_texture(progress_window, "WindowBackground", BACKUP_ASSET_ROOT + "progress/backup_progress_window_background.png")
	progress_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var progress_title := _add_art_texture(progress_window, "WindowTitle", BACKUP_ASSET_ROOT + "shared/backup_window_title.png")
	var progress_controls := _add_art_texture(progress_window, "WindowControls", BACKUP_ASSET_ROOT + "shared/backup_window_controls_inactive.png")
	var progress_close_dot := _add_art_texture(progress_window, "WindowCloseDot", BACKUP_ASSET_ROOT + "shared/backup_window_close_dot.png")
	art_progress_close_button = _make_transparent_button("CloseHotspot")
	art_progress_close_button.pressed.connect(_on_close_pressed)
	progress_window.add_child(art_progress_close_button)
	art_progress_status = Label.new()
	art_progress_status.name = "ProgressStatus"
	art_progress_status.text = "Creating Backup..."
	art_progress_status.add_theme_color_override("font_color", Color(0.08, 0.07, 0.10))
	art_progress_status.add_theme_font_size_override("font_size", 23)
	art_progress_status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	progress_window.add_child(art_progress_status)
	art_success_message = _add_art_texture(progress_window, "SuccessMessage", BACKUP_ASSET_ROOT + "complete/backup_complete_success_message.png")
	art_success_message.hide()
	art_progress_track = _add_art_texture(progress_window, "ProgressTrack", BACKUP_ASSET_ROOT + "progress/backup_progress_bar_track.png")
	art_progress_fill = _add_art_texture(progress_window, "ProgressFill", BACKUP_ASSET_ROOT + "progress/backup_progress_bar_fill.png")
	art_progress_fill.hide()
	art_progress_bar = ProgressBar.new()
	art_progress_bar.name = "ProgressValue"
	art_progress_bar.min_value = 0.0
	art_progress_bar.max_value = 100.0
	art_progress_bar.value = 0.0
	art_progress_bar.show_percentage = false
	art_progress_bar.hide()
	art_progress_bar.value_changed.connect(_update_art_progress_fill)
	progress_window.add_child(art_progress_bar)
	art_show_details_button = _make_texture_button("ShowDetailsButton", BACKUP_ASSET_ROOT + "progress/backup_progress_show_details.png")
	art_show_details_button.pressed.connect(_on_toggle_details)
	progress_window.add_child(art_show_details_button)
	art_log_text = TextEdit.new()
	art_log_text.name = "ProcessLog"
	art_log_text.editable = false
	art_log_text.add_theme_font_size_override("font_size", 13)
	art_log_text.add_theme_color_override("font_color", Color(0.18, 0.17, 0.23))
	var log_style := StyleBoxFlat.new()
	log_style.bg_color = Color(0.96, 0.95, 1.0, 0.95)
	log_style.set_corner_radius_all(8)
	art_log_text.add_theme_stylebox_override("normal", log_style)
	art_log_text.hide()
	progress_window.add_child(art_log_text)
	art_progress_cancel_button = _make_texture_button("CancelButton", BACKUP_ASSET_ROOT + "shared/backup_cancel_button.png")
	art_progress_cancel_button.pressed.connect(_cancel_saving)
	progress_window.add_child(art_progress_cancel_button)
	art_progress_confirm_disabled = _add_art_texture(progress_window, "ConfirmDisabled", BACKUP_ASSET_ROOT + "shared/backup_confirm_disabled.png")
	art_progress_confirm_disabled.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_finish_button = _make_texture_button("FinishButton", BACKUP_ASSET_ROOT + "complete/backup_complete_finish_button.png")
	art_finish_button.pressed.connect(_on_action_button_pressed)
	art_finish_button.hide()
	progress_window.add_child(art_finish_button)
	
	# The close dot and title controls use the same artwork in both backup windows.
	art_selection_close_button = _make_transparent_button("CloseHotspot")
	art_selection_close_button.pressed.connect(_on_close_pressed)
	selection_window.add_child(art_selection_close_button)
	selection_window.move_child(art_selection_close_button, selection_window.get_child_count() - 1)
	
	if get_viewport() and not get_viewport().size_changed.is_connected(_update_backup_art_layout):
		get_viewport().size_changed.connect(_update_backup_art_layout)
	_update_backup_art_layout()
	_refresh_backup_art_selection()

func _add_art_texture(parent: Control, node_name: String, texture_path: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = load(texture_path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _make_texture_button(node_name: String, texture_path: String) -> TextureButton:
	var button := TextureButton.new()
	button.name = node_name
	button.texture_normal = load(texture_path)
	button.texture_hover = button.texture_normal
	button.texture_pressed = button.texture_normal
	button.texture_disabled = button.texture_normal
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.focus_mode = Control.FOCUS_NONE
	return button

func _make_transparent_button(node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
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

func _make_action_button(node_name: String, button_text: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = button_text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 20)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.36, 0.34, 0.98)
	normal.set_corner_radius_all(15)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.29, 0.27, 0.90)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.24, 0.22, 0.82)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	return button

func _set_backup_progress_art(success_state: bool):
	var background := progress_window.get_node("WindowBackground") as TextureRect
	var title := progress_window.get_node("WindowTitle") as TextureRect
	var controls := progress_window.get_node("WindowControls") as TextureRect
	if success_state:
		background.texture = load(BACKUP_ASSET_ROOT + "complete/backup_complete_window_background.png")
		title.texture = load(BACKUP_ASSET_ROOT + "complete/backup_complete_window_title.png")
		controls.texture = load(BACKUP_ASSET_ROOT + "complete/backup_complete_window_controls_inactive.png")
		art_progress_track.texture = load(BACKUP_ASSET_ROOT + "complete/backup_complete_progress_bar_track.png")
		art_progress_fill.texture = load(BACKUP_ASSET_ROOT + "complete/backup_complete_progress_bar_fill.png")
		art_show_details_button.texture_normal = load(BACKUP_ASSET_ROOT + "complete/backup_complete_show_details.png")
		art_show_details_button.texture_hover = art_show_details_button.texture_normal
		art_show_details_button.texture_pressed = art_show_details_button.texture_normal
	else:
		background.texture = load(BACKUP_ASSET_ROOT + "progress/backup_progress_window_background.png")
		title.texture = load(BACKUP_ASSET_ROOT + "shared/backup_window_title.png")
		controls.texture = load(BACKUP_ASSET_ROOT + "shared/backup_window_controls_inactive.png")
		art_progress_track.texture = load(BACKUP_ASSET_ROOT + "progress/backup_progress_bar_track.png")
		art_progress_fill.texture = load(BACKUP_ASSET_ROOT + "progress/backup_progress_bar_fill.png")
		art_show_details_button.texture_normal = load(BACKUP_ASSET_ROOT + "progress/backup_progress_show_details.png")
		art_show_details_button.texture_hover = art_show_details_button.texture_normal
		art_show_details_button.texture_pressed = art_show_details_button.texture_normal

func _make_capacity_label(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.15, 0.14, 0.19))
	return label

func _update_backup_art_layout():
	if not is_instance_valid(selection_window) or not is_instance_valid(progress_window):
		return
	var viewport_size := get_viewport_rect().size
	var available_width := maxf(360.0, viewport_size.x - 32.0)
	var available_height := maxf(240.0, viewport_size.y - 32.0)
	var selection_width := minf(clampf(viewport_size.x * 0.52, 588.0, 960.0), available_width)
	selection_width = minf(selection_width, available_height * (2349.0 / 1591.0))
	var selection_height := selection_width * (1591.0 / 2349.0)
	selection_window.position = (viewport_size - Vector2(selection_width, selection_height)) * 0.5
	selection_window.size = Vector2(selection_width, selection_height)
	_layout_selection_window(selection_width, selection_height)
	
	var progress_width := minf(selection_width * (2005.0 / 2349.0), available_width)
	var progress_height := progress_width * (1009.0 / 2005.0)
	if progress_height > available_height:
		progress_height = available_height
		progress_width = progress_height * (2005.0 / 1009.0)
	progress_window.position = (viewport_size - Vector2(progress_width, progress_height)) * 0.5
	progress_window.size = Vector2(progress_width, progress_height)
	_layout_progress_window(progress_width, progress_height)

func _layout_selection_window(window_width: float, window_height: float):
	var bg := selection_window.get_node("WindowBackground") as TextureRect
	var title := selection_window.get_node("WindowTitle") as TextureRect
	var controls := selection_window.get_node("WindowControls") as TextureRect
	var close_dot := selection_window.get_node("WindowCloseDot") as TextureRect
	var instruction := selection_window.get_node("SelectDestinationInstruction") as TextureRect
	var table_bg := selection_window.get_node("DestinationTableBackground") as TextureRect
	var table_headers := selection_window.get_node("DestinationTableHeaders") as TextureRect
	bg.position = Vector2.ZERO
	bg.size = Vector2(window_width, window_height)
	_set_art_rect(title, Vector2(window_width * 0.462, window_height * 0.035), Vector2(window_width * 0.076, window_height * 0.033))
	_set_art_rect(controls, Vector2(window_width * 0.856, window_height * 0.024), Vector2(window_width * 0.076, window_height * 0.037))
	_set_art_rect(close_dot, Vector2(window_width * 0.935, window_height * 0.027), Vector2(window_width * 0.029, window_width * 0.029))
	_set_art_rect(instruction, Vector2(window_width * 0.068, window_height * 0.171), Vector2(window_width * 0.87, window_height * 0.061))
	_set_art_rect(table_bg, Vector2(window_width * 0.068, window_height * 0.306), Vector2(window_width * 0.876, window_height * 0.467))
	_set_art_rect(table_headers, Vector2(window_width * 0.127, window_height * 0.323), Vector2(window_width * 0.83, window_height * 0.046))
	var rows_x := window_width * 0.073
	var rows_y := window_height * 0.379
	var rows_width := window_width * 0.87
	var rows_height := window_height * 0.387
	_set_art_rect(selection_rows, Vector2(rows_x, rows_y), Vector2(rows_width, rows_height))
	var row_height := rows_height * 0.19
	var row_step := rows_height * 0.20
	for i in range(5):
		var row_position := Vector2(rows_x, rows_y + i * row_step)
		var row_size := Vector2(rows_width, row_height)
		_set_art_rect(row_hover_art[i], row_position, row_size)
		_set_art_rect(selected_row_art[i], row_position, row_size)
		var click_area := selection_window.get_node("DriveClickArea%d" % i) as Button
		_set_art_rect(click_area, row_position, row_size)
		var free_label := capacity_labels[i * 2]
		var total_label := capacity_labels[i * 2 + 1]
		_set_art_rect(free_label, Vector2(window_width * 0.655, row_position.y), Vector2(window_width * 0.14, row_size.y))
		_set_art_rect(total_label, Vector2(window_width * 0.817, row_position.y), Vector2(window_width * 0.12, row_size.y))
		var capacity_font_size := maxi(12, roundi(window_width * 0.025))
		free_label.add_theme_font_size_override("font_size", capacity_font_size)
		total_label.add_theme_font_size_override("font_size", capacity_font_size)
	_set_art_rect(art_notice_label, Vector2(window_width * 0.07, window_height * 0.79), Vector2(window_width * 0.75, window_height * 0.055))
	_set_art_rect(art_selection_cancel_button, Vector2(window_width * 0.607, window_height * 0.868), Vector2(window_width * 0.16, window_height * 0.084))
	_set_art_rect(art_confirm_button, Vector2(window_width * 0.785, window_height * 0.868), Vector2(window_width * 0.16, window_height * 0.084))
	_set_art_rect(art_selection_confirm_disabled, Vector2(window_width * 0.785, window_height * 0.868), Vector2(window_width * 0.16, window_height * 0.084))
	_set_art_rect(art_selection_close_button, Vector2(window_width * 0.932, window_height * 0.037), Vector2(window_width * 0.052, window_height * 0.075))

func _layout_progress_window(window_width: float, window_height: float):
	var bg := progress_window.get_node("WindowBackground") as TextureRect
	var title := progress_window.get_node("WindowTitle") as TextureRect
	var controls := progress_window.get_node("WindowControls") as TextureRect
	var close_dot := progress_window.get_node("WindowCloseDot") as TextureRect
	bg.position = Vector2.ZERO
	bg.size = Vector2(window_width, window_height)
	_set_art_rect(title, Vector2(window_width * 0.462, window_height * 0.046), Vector2(window_width * 0.076, window_height * 0.041))
	_set_art_rect(controls, Vector2(window_width * 0.846, window_height * 0.040), Vector2(window_width * 0.076, window_height * 0.055))
	_set_art_rect(close_dot, Vector2(window_width * 0.935, window_height * 0.040), Vector2(window_width * 0.029, window_width * 0.029))
	_set_art_rect(art_progress_close_button, Vector2(window_width * 0.932, window_height * 0.037), Vector2(window_width * 0.052, window_height * 0.09))
	_set_art_rect(art_progress_status, Vector2(window_width * 0.095, window_height * 0.235), Vector2(window_width * 0.78, window_height * 0.10))
	art_progress_status.add_theme_font_size_override("font_size", maxi(14, roundi(window_width * 0.027)))
	_set_art_rect(art_success_message, Vector2(window_width * 0.095, window_height * 0.225), Vector2(window_width * 0.51, window_height * 0.075))
	var progress_track_position := Vector2(window_width * 0.095, window_height * 0.37)
	var progress_track_size := Vector2(window_width * 0.90, window_height * 0.082)
	_set_art_rect(art_progress_track, progress_track_position, progress_track_size)
	_set_art_rect(art_progress_fill, progress_track_position, Vector2(progress_track_size.x, progress_track_size.y))
	art_progress_fill.size.x = progress_track_size.x * (art_progress_bar.value / 100.0)
	art_progress_fill.visible = art_progress_bar.value > 0.0
	_set_art_rect(art_show_details_button, Vector2(window_width * 0.775, window_height * 0.505), Vector2(window_width * 0.18, window_height * 0.075))
	_set_art_rect(art_log_text, Vector2(window_width * 0.095, window_height * 0.56), Vector2(window_width * 0.81, window_height * 0.19))
	_set_art_rect(art_progress_cancel_button, Vector2(window_width * 0.595, window_height * 0.795), Vector2(window_width * 0.192, window_height * 0.14))
	_set_art_rect(art_progress_confirm_disabled, Vector2(window_width * 0.815, window_height * 0.795), Vector2(window_width * 0.192, window_height * 0.14))
	_set_art_rect(art_finish_button, Vector2(window_width * 0.815, window_height * 0.795), Vector2(window_width * 0.192, window_height * 0.14))

func _set_art_rect(control: Control, position_value: Vector2, size_value: Vector2):
	control.position = position_value
	control.size = size_value

func _update_art_progress_fill(value: float):
	if not is_instance_valid(art_progress_track) or not is_instance_valid(art_progress_fill):
		return
	art_progress_fill.size.x = art_progress_track.size.x * (value / 100.0)
	art_progress_fill.visible = value > 0.0

func _refresh_backup_art_selection():
	if not is_instance_valid(art_confirm_button):
		return
	var has_selection := selected_card != null and not _is_live_drive_repairing(selected_drive_type) and not _is_live_drive_weather_unavailable(selected_drive_type)
	art_confirm_button.visible = has_selection
	art_selection_confirm_disabled.visible = not has_selection
	for i in range(5):
		selected_row_art[i].visible = has_selection and selected_card == drive_cards[i]
		var click_area := selection_window.get_node("DriveClickArea%d" % i) as Button
		var drive_type := _get_type_from_card(drive_cards[i])
		var unavailable := _is_live_drive_repairing(drive_type) or _is_live_drive_weather_unavailable(drive_type)
		click_area.disabled = unavailable
		click_area.modulate = Color(1, 1, 1, 0.45) if unavailable else Color.WHITE
	_refresh_backup_art_capacity_labels()

func _refresh_backup_art_capacity_labels():
	if capacity_labels.size() != 10:
		return
	for i in range(5):
		var drive_type := _get_type_from_card(drive_cards[i])
		var drive: StorageItemCard = _get_live_drive(drive_type)
		var fallback_card: StorageItemCard = drive_cards[i]
		var used_gb: float = drive.used_capacity_gb if drive != null else fallback_card.used_capacity_gb
		var max_gb: float = drive.max_capacity_gb if drive != null else fallback_card.max_capacity_gb
		capacity_labels[i * 2].text = _format_capacity(maxf(max_gb - used_gb, 0.0))
		capacity_labels[i * 2 + 1].text = _format_capacity(max_gb)

func _format_capacity(gigabytes: float) -> String:
	if gigabytes < 1.0:
		return "%d MB" % roundi(gigabytes * 1024.0)
	if gigabytes >= 1000.0:
		var terabytes := gigabytes / 1000.0
		return "%.0f TB" % terabytes if is_equal_approx(terabytes, roundf(terabytes)) else "%.1f TB" % terabytes
	return "%.0f GB" % gigabytes if is_equal_approx(gigabytes, roundf(gigabytes)) else "%.1f GB" % gigabytes

func _set_backup_notice(message: String):
	if not is_instance_valid(art_notice_label):
		return
	art_notice_label.text = message
	art_notice_label.visible = not message.is_empty()

func _init_drive_cards():
	if drive_cards.size() >= 5:
		if drive_cards[0]:
			drive_cards[0].setup_drive("Internal Drive", 0.0, GameBalance.storage_capacity_gb("internal"))
		if drive_cards[1]:
			drive_cards[1].setup_drive("External Drive", 0.0, GameBalance.storage_capacity_gb("external"), ICON_EXTERNAL)
		if drive_cards[2]:
			drive_cards[2].setup_drive("Cloud Storage", 0.0, GameBalance.storage_capacity_gb("cloud"), ICON_CLOUD)
		if drive_cards[3]:
			drive_cards[3].setup_drive("Local Server", 0.0, GameBalance.storage_capacity_gb("local"), ICON_LOCAL)
		if drive_cards[4]:
			drive_cards[4].setup_drive("USB", 0.0, GameBalance.storage_capacity_gb("usb"), ICON_USB)

func _sync_drive_cards():
	for card in drive_cards:
		if card == null:
			continue
		var live_drive = _get_live_drive(_get_type_from_card(card))
		if live_drive == null:
			continue
		card.setup_drive(live_drive.drive_name, live_drive.used_capacity_gb, live_drive.max_capacity_gb)
		var unavailable: bool = live_drive.is_repairing or live_drive.is_weather_unavailable
		card.modulate = Color(0.55, 0.55, 0.6, 1.0) if unavailable else Color.WHITE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE if unavailable else Control.MOUSE_FILTER_STOP
	if is_instance_valid(artwork_overlay):
		_refresh_backup_art_capacity_labels()

func _get_live_drive(drive_type: String) -> StorageItemCard:
	var scene = get_tree().current_scene
	if scene == null:
		return null
	var network = scene.get_node_or_null("RootLayout/MainLayout/RightPanel/StorageNetworkPanel")
	if network == null:
		return null
	return network._get_drive_card(drive_type)

func _is_live_drive_repairing(drive_type: String) -> bool:
	var live_drive = _get_live_drive(drive_type)
	return live_drive != null and live_drive.is_repairing

func _is_live_drive_weather_unavailable(drive_type: String) -> bool:
	var live_drive = _get_live_drive(drive_type)
	return live_drive != null and live_drive.is_weather_unavailable

func _is_live_file_source_weather_unavailable() -> bool:
	return current_file != null and GameCalendar.is_storage_unavailable_due_to_weather(current_file.stored_location)
