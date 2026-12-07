extends PanelContainer

const DROP_ZONE_BACKGROUND = preload("res://assets/final/screens/midpanel_og.png")
const FILE_INSPECTOR_BACKGROUND = preload("res://assets/final/screens/midpanel/midpanel_filebase.png")

@onready var drop_zone_ui = $DropZoneUI
@onready var inspector_ui = $InspectorUI
@onready var file_icon: TextureRect = $InspectorUI/FileIcon
@onready var file_name_value: Label = $InspectorUI/FileNameValue
@onready var file_subject_value: Label = $InspectorUI/FileSubjectValue
@onready var file_size_value: Label = $InspectorUI/FileSizeValue
@onready var file_created_value: Label = $InspectorUI/FileCreatedValue
@onready var file_received_value: Label = $InspectorUI/FileReceivedValue
@onready var file_description_label: Label = $InspectorUI/FileDescription

# Button references.
@onready var verify_button: TextureButton = %Verify
@onready var backup_button: TextureButton = $InspectorUI/ActionsRowTop/CreateBackup
@onready var repair_button: TextureButton = %Repair
@onready var repair_dialog = %UACRepairDialog
@onready var storage_dialog = %StorageDialog
@onready var storage_button: TextureButton = %Storage
@onready var delete_button: TextureButton = $InspectorUI/ActionsRowBottom/Delete
@onready var delete_confirmation_dialog = %DeleteConfirmationDialog

# Shared dialog references.
@onready var progress_dialog: ActionProgressDialog = %AcceptDialog

var current_inspecting_file: FileItem
var pending_delete_file: FileItem

# --- Layout measured on ArchiveWorkspace_File_Ref.png (art px, panel-relative) ---
const ART_ICON_RECT := Rect2(120, 276, 544, 685)
const ART_VALUE_X: float = 1160.0
const ART_VALUE_WIDTH: float = 900.0
const ART_VALUE_CAP_TOPS: Array[float] = [351.0, 471.0, 593.0, 711.0, 833.0]
const ART_DESCRIPTION_RECT := Rect2(140, 1092, 1917, 300)
const ART_TEXT_EM: float = 63.0  # Inter: 46px cap height
const ART_BUTTON_SIZE := Vector2(582, 189)
const ART_BUTTON_POSITIONS := {
	"Verify": Vector2(142, 1606),
	"Repair": Vector2(841, 1606),
	"CreateBackup": Vector2(1540, 1606),
	"Storage": Vector2(492, 1885),
	"Delete": Vector2(1190, 1885),
}

func _apply_art_layout():
	var font_size := int(round(UIArt.px(ART_TEXT_EM)))
	# Inter's cap top sits ~0.242 em below a Label's top edge.
	var cap_offset := 0.242 * font_size
	_place(file_icon, Rect2(UIArt.px(ART_ICON_RECT.position), UIArt.px(ART_ICON_RECT.size)))
	var values: Array[Label] = [file_name_value, file_subject_value, file_size_value, file_created_value, file_received_value]
	for i in range(values.size()):
		var value := values[i]
		value.add_theme_font_size_override("font_size", font_size)
		value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		value.clip_text = true
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_place(value, Rect2(UIArt.px(ART_VALUE_X), UIArt.px(ART_VALUE_CAP_TOPS[i]) - cap_offset, UIArt.px(ART_VALUE_WIDTH), font_size * 1.3))
	file_description_label.add_theme_font_size_override("font_size", font_size)
	_place(file_description_label, Rect2(
		UIArt.px(ART_DESCRIPTION_RECT.position.x), UIArt.px(ART_DESCRIPTION_RECT.position.y) - cap_offset,
		UIArt.px(ART_DESCRIPTION_RECT.size.x), UIArt.px(ART_DESCRIPTION_RECT.size.y)))
	for row in [$InspectorUI/ActionsRowTop, $InspectorUI/ActionsRowBottom]:
		_place(row, Rect2(Vector2.ZERO, Vector2.ZERO))
	for button_name in ART_BUTTON_POSITIONS:
		var button: TextureButton = get_node("%" + button_name) if button_name != "CreateBackup" else backup_button
		_place(button, Rect2(UIArt.px(ART_BUTTON_POSITIONS[button_name]), UIArt.px(ART_BUTTON_SIZE)))
		# Slight tint on hover so the art buttons feel clickable.
		button.mouse_entered.connect(_on_action_button_hover.bind(button, true))
		button.mouse_exited.connect(_on_action_button_hover.bind(button, false))

func _on_action_button_hover(button: TextureButton, hovering: bool):
	button.modulate = Color(0.88, 0.88, 1.0) if hovering and not button.disabled else Color.WHITE

func _place(control: Control, rect: Rect2):
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.position = rect.position
	control.size = rect.size

func _ready():
	_apply_art_layout()
	reset_to_drop_zone()
	
	if verify_button:
		verify_button.pressed.connect(_on_verify_pressed)
	if backup_button:
		backup_button.pressed.connect(_on_backup_pressed)
		
	# Restore button states when a dialog is canceled.
	if progress_dialog:
		progress_dialog.action_cancelled.connect(_on_action_cancelled)
		
	if repair_button:
		repair_button.pressed.connect(_on_repair_pressed)
		
	if repair_dialog:
		repair_dialog.repair_finished.connect(_on_repair_finished)
	if storage_button:
		storage_button.pressed.connect(_on_storage_button_pressed)
	if storage_dialog:
		storage_dialog.storage_completed.connect(_on_storage_completed)
		storage_dialog.backup_completed.connect(_on_backup_completed)
	if delete_button:
		delete_button.pressed.connect(_on_delete_pressed)
	if delete_confirmation_dialog:
		delete_confirmation_dialog.confirmed.connect(_on_delete_confirmed)
	for button in [verify_button, repair_button, backup_button, storage_button, delete_button]:
		if button:
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather_rain_started):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather_rain_started)


# --- DRAG AND DROP ---

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY or data.get("type") != "file_item":
		return false
	return not GameCalendar.is_storage_unavailable_due_to_weather(str(data.get("from_location", "")))

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if current_inspecting_file and GameCalendar.is_storage_unavailable_due_to_weather(current_inspecting_file.stored_location):
		return
	var file: FileItem = data.get("file_resource")
	if file == null: return
	var previous_file = current_inspecting_file
	var source_location: String = data.get("from_location", "")
	var right_storage_panel = get_node_or_null("../../RightPanel/StorageNetworkPanel")
	
	# Return the previous unstored file and remove the new file from incoming items.
	FileManager.replace_workspace_file(previous_file, file)
	
	# Incoming cards leave the list when opened. A file that is already stored
	# stays on its drive while it is being inspected, so drive capacity does not
	# change just from opening it.
	var source_node = data.get("source_node")
	if source_location.is_empty() and is_instance_valid(source_node):
		source_node.queue_free()

	if right_storage_panel and previous_file != null and previous_file != file and not previous_file.stored_location.is_empty():
		right_storage_panel.restore_file_to_drive(previous_file.stored_location, previous_file)
		
	load_file_to_inspector(file)

func load_file_to_inspector(file: FileItem):
	current_inspecting_file = file
	var file_base_skin = StyleBoxTexture.new()
	file_base_skin.texture = FILE_INSPECTOR_BACKGROUND
	add_theme_stylebox_override("panel", file_base_skin)
	drop_zone_ui.hide()
	inspector_ui.show()
	_update_display_info()

func _update_display_info():
	if current_inspecting_file == null:
		return
	
	var file = current_inspecting_file
	file_icon.texture = FileIcons.get_icon(file, true)
	file_name_value.text = file.title
	file_subject_value.text = file.subject if not file.subject.is_empty() else file.file_type.capitalize()
	file_size_value.text = file.get_formatted_size()
	file_created_value.text = file.created_date if not file.created_date.is_empty() else "—"
	file_received_value.text = "Day %d" % file.day_received
	file_description_label.text = file.content_description

# --- 1. Verify button handling ---

func _on_verify_pressed():
	if current_inspecting_file == null or progress_dialog == null:
		return
		
	var file = current_inspecting_file
	_set_all_buttons_disabled(true)
	
	var on_verified := func() -> String:
		# 1. Update the data in the background.
		if not file.is_verified:
			file.initialize_verification(GameCalendar.current_day)
		else:
			file.last_verified_day = GameCalendar.current_day
		file.is_virus_revealed = file.is_virus
		file.record_verification_snapshot(GameCalendar.current_day)
		progress_dialog.set_virus_warning(file.is_virus)
		_set_all_buttons_disabled(false)
		_refresh_file_icons(file)
		# 2. Show the result in the dialog.
		return _format_verify_report(file)
	progress_dialog.start_task(
		"verify",
		"System Verification - " + file.title,
		"Verifying integrity and sector consistency...\nPlease wait.",
		file.size_in_bytes,
		on_verified,
		GameBalance.action_seconds("verify", file.get_size_mb(), file.stored_location)
	)

func _on_backup_pressed():
	if current_inspecting_file == null or storage_dialog == null:
		return
	storage_dialog.open_backup_dialog(current_inspecting_file)

func _on_backup_completed(file: FileItem):
	if current_inspecting_file == file:
		_update_display_info()

func _on_action_cancelled(_task_id: String):
	_set_all_buttons_disabled(false)

func _on_extreme_weather_rain_started(_event_day: int) -> void:
	if current_inspecting_file == null:
		return
	if progress_dialog and progress_dialog.is_running and progress_dialog.current_task_id == "verify":
		progress_dialog.cancel_current_task()
		current_inspecting_file.apply_corruption(30.0)
		_update_display_info()
	if current_inspecting_file:
		_update_display_info()

func _set_all_buttons_disabled(disabled: bool):
	if verify_button: verify_button.disabled = disabled
	if repair_button: repair_button.disabled = disabled
	if backup_button: backup_button.disabled = disabled
	if storage_button: storage_button.disabled = disabled
	if delete_button: delete_button.disabled = disabled

func _format_verify_report(file: FileItem) -> String:
	return """%s
Integrity: %.0f%% 
Format: %s
Backups: %d
Last Verified: Day %d
Threats Detected: %s
Risk Status: %s Risk""" % [
		file.title, file.integrity, file.format_status, file.backups, file.last_verified_day,
		"1 Found" if file.is_virus or file.is_malicious else "None", file.snapshot_risk
	]

## Swap the file's icon to match its latest verification (error / virus icons).
func _refresh_file_icons(file: FileItem) -> void:
	file.icon_texture = FileIcons.get_icon(file)
	FileManager.notify_file_display_changed(file)
	if current_inspecting_file == file:
		file_icon.texture = FileIcons.get_icon(file, true)

func reset_to_drop_zone():
	current_inspecting_file = null
	var drop_zone_skin = StyleBoxTexture.new()
	drop_zone_skin.texture = DROP_ZONE_BACKGROUND
	add_theme_stylebox_override("panel", drop_zone_skin)
	if inspector_ui: inspector_ui.hide()
	if drop_zone_ui: drop_zone_ui.show()

# Open the UAC dialog when Repair is pressed.
func _on_repair_pressed():
	if current_inspecting_file == null or repair_dialog == null:
		return
		
	repair_dialog.open_uac_dialog(current_inspecting_file)

# Handle the workspace after repair completes.
func _on_repair_finished(file: FileItem, _status: String):
	# Refresh the current inspector text and risk state.
	if current_inspecting_file == file:
		_update_display_info()
		
func _on_storage_button_pressed():
	if current_inspecting_file:
		storage_dialog.open_storage_dialog(current_inspecting_file)
		
# Handle a completed storage operation.
func _on_storage_completed(file: FileItem, target_drive_type: String):
	# Tell StoragePanel to add the file to the destination drive's list.
	var right_panel = get_node_or_null("../../RightPanel/StorageNetworkPanel")
	if right_panel:
		right_panel.add_file_to_drive(target_drive_type, file)

func _on_delete_pressed():
	if current_inspecting_file == null or delete_confirmation_dialog == null:
		return

	pending_delete_file = current_inspecting_file
	delete_confirmation_dialog.open_dialog()

func _on_delete_confirmed():
	if pending_delete_file == null or progress_dialog == null:
		return
	var file := pending_delete_file
	pending_delete_file = null
	_set_all_buttons_disabled(true)
	var on_deleted := func() -> String:
		_set_all_buttons_disabled(false)
		if FileManager.delete_file(file):
			if current_inspecting_file == file:
				reset_to_drop_zone()
			return "%s was deleted." % file.title
		return "%s could not be deleted." % file.title
	progress_dialog.start_task(
		"delete",
		"Delete - " + file.title,
		"Deleting file...\nPlease wait.",
		file.size_in_bytes,
		on_deleted,
		GameBalance.action_seconds("delete", file.get_size_mb(), file.stored_location)
	)

## New day / computer restart: close every workspace window and go back to the
## empty drop zone. An unstored file goes back to Incoming Files; a stored file
## simply stays on its drive.
func reset_workspace() -> void:
	if progress_dialog:
		if progress_dialog.is_running:
			progress_dialog.cancel_current_task()
		progress_dialog.hide()
	if repair_dialog and repair_dialog.visible:
		repair_dialog._on_no_pressed()
	if storage_dialog and storage_dialog.visible:
		storage_dialog._on_close_pressed()
	if delete_confirmation_dialog:
		delete_confirmation_dialog.hide()
	pending_delete_file = null
	_set_all_buttons_disabled(false)
	if current_inspecting_file != null:
		FileManager.replace_workspace_file(current_inspecting_file, null)
	reset_to_drop_zone()
