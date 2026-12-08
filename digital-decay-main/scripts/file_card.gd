extends PanelContainer

# Reference internal UI nodes
@onready var content_layout: BoxContainer = $ContentLayout
@onready var file_icon: TextureRect = $ContentLayout/FileIcon
@onready var file_name_label: Label = $ContentLayout/TextLayout/FileNameLabel
@onready var file_size_label: Label = $ContentLayout/TextLayout/FileSizeLabel

# Holds the FileItem Resource bound to this card
var file_data: FileItem

const INCOMING_NAME_FONT_SIZE: int = 14
# Grid cell size in art px (Incoming Files: 396 x 528, open drive: 378 x 524).
var incoming_cell_art := Vector2(396, 528)
const INCOMING_NAME_WIDTH: float = 150.0
var is_incoming_card: bool = false

# Hover-to-see-last-verification state.
var _hover_started_ms: int = -1   # real-time clock, so frame hitches never stretch the wait
var _tooltip_shown: bool = false


func _process(_delta: float) -> void:
	if _is_hovered():
		if _hover_started_ms < 0:
			_hover_started_ms = Time.get_ticks_msec()
		var waited := (Time.get_ticks_msec() - _hover_started_ms) / 1000.0
		if not _tooltip_shown and waited >= VerificationTooltip.HOVER_DELAY:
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
	_hover_started_ms = -1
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
		# Measured on IncomingFilesRef: cells 396 x 528, icons 280 x 352 (art px).
		custom_minimum_size = UIArt.px(incoming_cell_art)
		content_layout.vertical = true
		content_layout.alignment = BoxContainer.ALIGNMENT_BEGIN
		content_layout.add_theme_constant_override("separation", int(UIArt.px(24.0)))
		file_icon.custom_minimum_size = UIArt.px(Vector2(280, 352))
		file_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		file_name_label.add_theme_font_size_override("font_size", INCOMING_NAME_FONT_SIZE)
		file_name_label.add_theme_color_override("font_color", Color.WHITE)
		file_name_label.add_theme_constant_override("line_spacing", -2)
		file_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		file_name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		file_name_label.clip_text = false
		file_name_label.custom_minimum_size = Vector2(INCOMING_NAME_WIDTH, 0)
		file_name_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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
		file_name_label.text = _two_line_name(file_data.title) if is_incoming_card else file_data.title
		
	if file_size_label:
		if file_data.has_method("get_formatted_size"):
			file_size_label.text = file_data.get_formatted_size()
		else:
			file_size_label.text = file_data.get_formatted_size()
			
	# Normal / error / virus icon depending on the last verification.
	if file_icon:
		file_icon.texture = FileIcons.get_icon(file_data)


## Long names become two lines with the middle cut out, like
## "X-ray _and_electron" / "...adhesive_tape.pdf".
func _two_line_name(full_name: String) -> String:
	var font: Font = file_name_label.get_theme_font("font")
	var fits := func(text: String) -> bool:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, INCOMING_NAME_FONT_SIZE).x <= INCOMING_NAME_WIDTH
	if fits.call(full_name):
		return full_name
	var head_length := 1
	while head_length < full_name.length() and fits.call(full_name.substr(0, head_length + 1)):
		head_length += 1
	var head := full_name.substr(0, head_length)
	var rest := full_name.substr(head_length)
	if fits.call(rest):
		return head + "\n" + rest
	var tail_length := 1
	while tail_length < rest.length() and fits.call("..." + rest.substr(rest.length() - tail_length - 1)):
		tail_length += 1
	return head + "\n..." + rest.substr(rest.length() - tail_length)


func _on_file_display_changed(file: FileItem) -> void:
	if file == file_data:
		update_card_ui()


func _enter_tree() -> void:
	if not FileManager.file_display_changed.is_connected(_on_file_display_changed):
		FileManager.file_display_changed.connect(_on_file_display_changed)


# Format bytes to human-readable string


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
	
	# The card left behind darkens while its file is being dragged.
	_set_drag_shadow(true)

	# Drag preview: just the file icon, centred on the mouse, with our arrow cursor
	# drawn at the mouse so a cursor is always visible while dragging.
	var preview := Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_size: Vector2 = UIArt.px(Vector2(280, 352))
	var preview_icon := TextureRect.new()
	preview_icon.texture = file_icon.texture if file_icon else FileIcons.get_icon(file_data)
	preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_icon.size = icon_size
	preview_icon.position = -icon_size * 0.5
	preview.add_child(preview_icon)

	var arrow_texture: Texture2D = load(CustomCursor.CURSOR_PATH)
	if arrow_texture:
		var arrow := TextureRect.new()
		arrow.texture = arrow_texture
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_SCALE
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var arrow_scale := UIArt.ART_SCALE * CustomCursor.CURSOR_SIZE
		arrow.size = arrow_texture.get_size() * arrow_scale
		arrow.position = -CustomCursor.HOTSPOT_ART * arrow_scale
		preview.add_child(arrow)

	set_drag_preview(preview)
	return drag_data


# --- Drag shadow ------------------------------------------------------------------

const DRAG_SHADOW = preload("res://assets/final/files/File_dragged_shadow.png")
var _drag_shadow: TextureRect


## Darken the icon (File_dragged_shadow over it) while the file is being dragged.
func _set_drag_shadow(on: bool) -> void:
	if file_icon == null:
		return
	if _drag_shadow == null:
		_drag_shadow = TextureRect.new()
		_drag_shadow.texture = DRAG_SHADOW
		_drag_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_drag_shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_drag_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_drag_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		file_icon.add_child(_drag_shadow)
	_drag_shadow.visible = on


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_drag_shadow(false)
