extends PanelContainer

# Reference internal UI nodes
@onready var content_layout: BoxContainer = $ContentLayout
@onready var file_icon: TextureRect = $ContentLayout/FileIcon
@onready var file_name_label: Label = $ContentLayout/TextLayout/FileNameLabel
@onready var file_size_label: Label = $ContentLayout/TextLayout/FileSizeLabel

# Holds the FileItem Resource bound to this card
var file_data: FileItem
var is_incoming_card: bool = false

# Hover-to-see-last-verification state.
var _hover_time: float = 0.0
var _tooltip_shown: bool = false


func _process(delta: float) -> void:
	if _is_hovered():
		_hover_time += delta
		if not _tooltip_shown and _hover_time >= VerificationTooltip.HOVER_DELAY:
			_tooltip_shown = true
			VerificationTooltip.show_for(file_data, self)
	else:
		_reset_hover()


# True when the mouse is directly over this card (or one of its children),
# not covered by a popup, and no drag is in progress.
func _is_hovered() -> bool:
	if file_data == null or not file_data.has_verification_snapshot or not is_visible_in_tree():
		return false
	var viewport := get_viewport()
	if viewport == null or viewport.gui_is_dragging():
		return false
	var hovered := viewport.gui_get_hovered_control()
	return hovered != null and (hovered == self or is_ancestor_of(hovered))


func _reset_hover() -> void:
	_hover_time = 0.0
	if _tooltip_shown:
		_tooltip_shown = false
		VerificationTooltip.hide_for(self)


func _exit_tree() -> void:
	_reset_hover()


# Initialization: Called by IncomingFilesPanel or StorageNetworkPanel
func setup(p_file_data: FileItem, incoming_style: bool = false):
	file_data = p_file_data
	is_incoming_card = incoming_style
	
	# If the node is not ready yet, wait until it is ready before refreshing the UI.
	if not is_node_ready():
		await ready
	_configure_layout()
		
	update_card_ui()


# Compatibility method to support callers that still use setup_file.
func setup_file(p_file_data: FileItem, incoming_style: bool = false):
	setup(p_file_data, incoming_style)

func _configure_layout():
	if content_layout == null:
		return
	if is_incoming_card:
		custom_minimum_size = Vector2(140, 210)
		content_layout.vertical = true
		content_layout.alignment = BoxContainer.ALIGNMENT_BEGIN
		content_layout.add_theme_constant_override("separation", 8)
		file_icon.custom_minimum_size = Vector2(128, 128)
		file_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		file_name_label.add_theme_font_size_override("font_size", 14)
		file_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		file_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		file_name_label.custom_minimum_size.y = 38
		file_size_label.hide()
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		custom_minimum_size = Vector2(0, 60)
		content_layout.vertical = false
		content_layout.alignment = BoxContainer.ALIGNMENT_BEGIN
		content_layout.add_theme_constant_override("separation", 10)
		file_icon.custom_minimum_size = Vector2(64, 64)
		file_icon.size_flags_horizontal = Control.SIZE_FILL
		file_name_label.add_theme_font_size_override("font_size", 18)
		file_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		file_name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		file_name_label.custom_minimum_size.y = 0
		file_size_label.show()


# Refresh the UI after initialization or when file integrity or format changes.
func update_card_ui():
	if file_data == null:
		return
		
	if file_name_label:
		file_name_label.text = file_data.title
		
	if file_size_label:
		if file_data.has_method("get_formatted_size"):
			file_size_label.text = file_data.get_formatted_size()
		else:
			file_size_label.text = _format_file_size(file_data.size_in_bytes)
			
	# Use the icon stored in FileItem when available.
	if file_icon and "icon_texture" in file_data and file_data.icon_texture:
		file_icon.texture = file_data.icon_texture


# Format bytes to human-readable string
func _format_file_size(bytes: int) -> String:
	if bytes < 1024 * 1024:
		return str(snappedf(bytes / 1024.0, 0.1)) + " KB"
	elif bytes < 1024 * 1024 * 1024:
		return str(snappedf(bytes / (1024.0 * 1024.0), 0.1)) + " MB"
	else:
		return str(snappedf(bytes / (1024.0 * 1024.0 * 1024.0), 0.1)) + " GB"


# --- DRAG CORE LOGIC ---
func _get_drag_data(_at_position: Vector2) -> Variant:
	if file_data == null:
		return null
	if GameCalendar.is_storage_unavailable_due_to_weather(file_data.stored_location):
		return null
		
	_reset_hover()
	print("Started dragging file: ", file_data.title)
	
	# Pass the resource reference so changes stay synchronized across the UI.
	var drag_data = {
		"type": "file_item",
		"file_item": file_data,      # Primary key used by consumers.
		"file_resource": file_data,  # Legacy compatibility key.
		"source_node": self,
		"from_location": file_data.stored_location if "stored_location" in file_data else ""
	}
	
	# Create temporary drag preview UI following the cursor
	var preview_panel = PanelContainer.new()
	var preview_layout = HBoxContainer.new()
	
	var preview_icon = TextureRect.new()
	if file_icon and file_icon.texture:
		preview_icon.texture = file_icon.texture
	preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_icon.custom_minimum_size = Vector2(24, 24)
	
	var preview_label = Label.new()
	preview_label.text = file_name_label.text if file_name_label else file_data.title
	
	preview_layout.add_child(preview_icon)
	preview_layout.add_child(preview_label)
	preview_panel.add_child(preview_layout)
	
	set_drag_preview(preview_panel)
	return drag_data
