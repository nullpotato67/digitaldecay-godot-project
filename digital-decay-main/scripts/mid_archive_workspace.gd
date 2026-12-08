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
@onready var storage_button: TextureButton = %Storage
@onready var delete_button: TextureButton = $InspectorUI/ActionsRowBottom/Delete

# Verify / Storage / Backup / Repair / Delete windows (built in code from the Action art).
var action_windows: Control

var current_inspecting_file: FileItem

# --- Layout measured on ArchiveWorkspace_File_Ref.png (art px, panel-relative) ---
const ART_ICON_RECT := Rect2(120, 276, 544, 685)
const ART_VALUE_X: float = 1160.0
const ART_VALUE_WIDTH: float = 900.0
const ART_VALUE_CAP_TOPS: Array[float] = [351.0, 471.0, 593.0, 711.0, 833.0]
const ART_DESCRIPTION_RECT := Rect2(120, 1096, 1974, 300)   # icon-left aligned, equal margins left/right (Figma)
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
	action_windows = preload("res://scripts/action_windows.gd").new()
	action_windows.name = "ActionWindows"
	$WorkspaceModalLayer.add_child(action_windows)
	action_windows.action_completed.connect(_on_action_completed)
	action_windows.action_cancelled.connect(_on_action_cancelled)
	verify_button.pressed.connect(_on_verify_pressed)
	backup_button.pressed.connect(_on_backup_pressed)
	repair_button.pressed.connect(_on_repair_pressed)
	storage_button.pressed.connect(_on_storage_button_pressed)
	delete_button.pressed.connect(_on_delete_pressed)
	for button in [verify_button, repair_button, backup_button, storage_button, delete_button]:
		if button:
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather_rain_started):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather_rain_started)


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
	_set_file_name(file.title)
	file_subject_value.text = file.subject if not file.subject.is_empty() else file.file_type.capitalize()
	file_size_value.text = file.get_formatted_size()
	file_created_value.text = file.created_date if not file.created_date.is_empty() else "—"
	file_received_value.text = "Day %d" % file.day_received
	file_description_label.text = file.content_description

# --- 1. Verify button handling ---

func _on_verify_pressed():
	if current_inspecting_file:
		action_windows.open_verify(current_inspecting_file)


func _on_backup_pressed():
	if current_inspecting_file:
		action_windows.open_backup(current_inspecting_file, _get_drive_cards())


func _on_action_cancelled(_kind: String, _file: FileItem):
	_update_display_info()


## Refresh the desk after an action window finishes its work.
func _on_action_completed(kind: String, file: FileItem):
	match kind:
		"verify":
			_refresh_file_icons(file)
		"delete":
			if current_inspecting_file == file:
				reset_to_drop_zone()
			return
	if current_inspecting_file == file:
		_update_display_info()


func _get_drive_cards() -> Array[StorageItemCard]:
	var panel = get_node_or_null("../../RightPanel/StorageNetworkPanel")
	var cards: Array[StorageItemCard] = []
	if panel:
		cards.assign(panel.drive_cards)
	return cards


func _on_extreme_weather_rain_started(_event_day: int) -> void:
	# action_windows handles interrupting a running action (and the 30% damage).
	if current_inspecting_file:
		call_deferred("_update_display_info")


func _set_all_buttons_disabled(disabled: bool):
	if verify_button: verify_button.disabled = disabled
	if repair_button: repair_button.disabled = disabled
	if backup_button: backup_button.disabled = disabled
	if storage_button: storage_button.disabled = disabled
	if delete_button: delete_button.disabled = disabled

func _refresh_file_icons(file: FileItem) -> void:
	file.icon_texture = FileIcons.get_icon(file)
	FileManager.notify_file_display_changed(file)
	if current_inspecting_file == file:
		file_icon.texture = FileIcons.get_icon(file, true)

func reset_to_drop_zone():
	current_inspecting_file = null
	_stop_name_glide()
	var drop_zone_skin = StyleBoxTexture.new()
	drop_zone_skin.texture = DROP_ZONE_BACKGROUND
	add_theme_stylebox_override("panel", drop_zone_skin)
	if inspector_ui: inspector_ui.hide()
	if drop_zone_ui: drop_zone_ui.show()

# Open the UAC dialog when Repair is pressed.
func _on_repair_pressed():
	if current_inspecting_file:
		action_windows.open_repair(current_inspecting_file)


func _on_storage_button_pressed():
	if current_inspecting_file:
		action_windows.open_storage(current_inspecting_file, _get_drive_cards())


func _on_delete_pressed():
	if current_inspecting_file:
		action_windows.open_delete(current_inspecting_file)


## New day / computer restart: close every workspace window and go back to the
## empty drop zone. An unstored file goes back to Incoming Files; a stored file
## simply stays on its drive.
func reset_workspace() -> void:
	if action_windows:
		action_windows.force_close()
	_set_all_buttons_disabled(false)
	if current_inspecting_file != null:
		FileManager.replace_workspace_file(current_inspecting_file, null)
	reset_to_drop_zone()


# --- Gliding file name ------------------------------------------------------------
# A name too long for the Name column is clipped at the column edge and glides
# left, repeating ("...1998.pdf     Research_paper_..."), never past the edge.

const NAME_GLIDE_GAP := "      "
const NAME_GLIDE_SPEED: float = 45.0   # px per second
const NAME_GLIDE_PAUSE: float = 1.2    # seconds before each pass

var _name_clip: Control
var _name_scroll: Label
var _name_tween: Tween


func _set_file_name(text: String) -> void:
	_stop_name_glide()
	var font: Font = file_name_value.get_theme_font("font")
	var font_size: int = file_name_value.get_theme_font_size("font_size")
	var text_width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	file_name_value.text = text
	if text_width <= file_name_value.size.x:
		file_name_value.visible = true
		return
	if _name_clip == null:
		_name_clip = Control.new()
		_name_clip.clip_contents = true
		_name_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		file_name_value.get_parent().add_child(_name_clip)
		_name_scroll = Label.new()
		_name_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_scroll.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_name_clip.add_child(_name_scroll)
	_name_clip.position = file_name_value.position
	_name_clip.size = file_name_value.size
	_name_scroll.add_theme_font_size_override("font_size", font_size)
	_name_scroll.add_theme_color_override("font_color", file_name_value.get_theme_color("font_color"))
	_name_scroll.text = text + NAME_GLIDE_GAP + text
	_name_scroll.size = Vector2(0, file_name_value.size.y)
	_name_scroll.position = Vector2.ZERO
	file_name_value.visible = false
	_name_clip.visible = true
	var distance: float = font.get_string_size(text + NAME_GLIDE_GAP, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_name_tween = create_tween().set_loops()
	_name_tween.tween_interval(NAME_GLIDE_PAUSE)
	_name_tween.tween_property(_name_scroll, "position:x", -distance, distance / NAME_GLIDE_SPEED).from(0.0)


func _stop_name_glide() -> void:
	if _name_tween:
		_name_tween.kill()
		_name_tween = null
	if _name_clip:
		_name_clip.visible = false
	if file_name_value:
		file_name_value.visible = true
