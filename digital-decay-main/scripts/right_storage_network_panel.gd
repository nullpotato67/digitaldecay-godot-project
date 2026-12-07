class_name StorageNetworkPanel
extends Control

# Preload the FileCard scene.
const FILE_CARD_SCENE = preload("res://scenes/FileCard.tscn") # Update this path if the scene is moved.

# View controls.
@onready var drive_list_view: VBoxContainer = $MainVBox/DriveListView
@onready var drive_detail_view: VBoxContainer = $MainVBox/DriveDetailView

# Drive cards.
@onready var drive_cards: Array[StorageItemCard] = [
	%InternalDriveCard,
	%ExternalDriveCard,
	%CloudStorageCard,
	%LocalServerCard,
	%USBCard
]

# Drive detail page UI.
@onready var back_button: Button = %BackButton
@onready var manage_button: TextureButton = %ManageButton
@onready var selected_drive_label: Label = %SelectedDriveLabel
@onready var file_list_vbox: VBoxContainer = %FileListVBox

var current_selected_card: StorageItemCard = null

# --- Folder art (measured on Storage01Ref..05Ref, panel = 1289 x 2208 art px) ---
const DRIVE_IDS: Array[String] = ["internal", "external", "cloud", "local", "usb"]
const FOLDER_BOTTOM: float = 1951.0
const FOLDER_CORNER_RADIUS: float = 44.0   # bottom corner radius of the folder art
const MANAGE_BUTTON_POSITION := Vector2(60, 1996)
# Capacity bar + "x free of y" text for the expanded folder of each state.
const CAPACITY_POSITIONS: Array[Vector2] = [Vector2(544, 720), Vector2(544, 964), Vector2(546, 1204), Vector2(544, 1444), Vector2(546, 1688)]
const CAPACITY_BAR_SIZE := Vector2(700, 48)
const CAPACITY_TEXT_OFFSET_Y: float = 62.0
# Open drive view (StorageOpen refs): folder image sits at y = 184.
const OPEN_FOLDER_TOP: float = 184.0
const OPEN_TITLE_POSITION := Vector2(137, 144)   # cap top, folder-relative
const OPEN_BACK_POSITION := Vector2(1148, 132)   # folder-relative
const OPEN_GRID_POSITION := Vector2(79, 312)     # folder-relative
const OPEN_GRID_CELL := Vector2(378, 524)
const OPEN_GRID_COLUMNS: int = 3

const SLIDE_SECONDS: float = 0.38
const SLIDE_CURVE := Vector4(0.3, 0.7, 0.2, 1.0)   # cubic-bezier from the hover reference
const HOVER_SETTLE_MS: int = 80   # pointer must stay on a new folder this long before it opens
const FADE_SECONDS: float = 0.25
const NAME_ROW_OFFSET: float = 168.0     # name row center below a folder's top
# Folder names are painted in the art; these place the padlock right after each name.
const NAME_RIGHT_EDGES: Array[float] = [497.0, 515.0, 529.0, 476.0, 231.0]
const NAME_BASELINE: float = 191.0
const LOCK_ICON_SIZE := Vector2(40, 52)
const GRAYSCALE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	// lighter grey with a slight cool purple tint
	vec3 grey = vec3(g * 0.6 + 0.38);
	COLOR = vec4(grey * vec3(0.92, 0.91, 1.0), c.a);
}
"""

var art_root: Control
var drive_layers: Array[TextureRect] = []   # one per drive, back (internal) to front (usb)
var state_textures: Array = []              # [state][drive] Texture2D
var state_tops: Array = []                  # [state] -> Array[float] folder tops per drive
var lock_rows: Array[Control] = []
var lock_labels: Array[Label] = []
var lock_icons: Array[Control] = []
var _grayscale: ShaderMaterial
var capacity_root: Control
var capacity_bar_bg: Panel
var capacity_bar_fill: Panel
var capacity_text: Label
var open_view: Control
var open_background: TextureRect
var open_title: Label
var open_back_button: TextureButton
var open_grid: GridContainer
var shown_state: int = -1         # index into DRIVE_IDS (expanded folder)
var slide_tween: Tween
var folder_clip: Control                  # folders never draw below FOLDER_BOTTOM
var pending_layer_textures: Dictionary = {}   # drive -> Texture2D swapped in when its slide ends
var slide_from: Array[float] = []
var slide_to: Array[float] = []
var hover_candidate: int = -1
var hover_candidate_ms: int = 0


func _build_folder_art() -> void:
	art_root = Control.new()
	art_root.name = "FolderArt"
	art_root.mouse_filter = Control.MOUSE_FILTER_STOP
	art_root.clip_contents = true
	add_child(art_root)
	art_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_root.gui_input.connect(_on_art_gui_input)
	art_root.mouse_exited.connect(_on_art_mouse_exited)
	# Mask with the folders' rounded bottom corners, so a folder sliding past
	# the bottom of the stack is cut along the same curve instead of a straight edge.
	var clip_panel := Panel.new()
	var mask := StyleBoxFlat.new()
	mask.bg_color = Color.WHITE
	mask.corner_radius_bottom_left = int(round(UIArt.px(FOLDER_CORNER_RADIUS)))
	mask.corner_radius_bottom_right = int(round(UIArt.px(FOLDER_CORNER_RADIUS)))
	mask.anti_aliasing = true
	clip_panel.add_theme_stylebox_override("panel", mask)
	clip_panel.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	folder_clip = clip_panel
	folder_clip.name = "FolderClip"
	folder_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	folder_clip.anchor_right = 1.0
	folder_clip.offset_bottom = UIArt.px(FOLDER_BOTTOM)
	art_root.add_child(folder_clip)

	for state in range(DRIVE_IDS.size()):
		var textures: Array = []
		var tops: Array[float] = []
		for layer in range(DRIVE_IDS.size()):
			var texture: Texture2D = load("res://assets/final/storage/state%d_layer%d.png" % [state + 1, layer + 1])
			textures.append(texture)
			tops.append(FOLDER_BOTTOM - texture.get_height())
		state_textures.append(textures)
		state_tops.append(tops)

	for drive in range(DRIVE_IDS.size()):
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		folder_clip.add_child(rect)
		drive_layers.append(rect)
		_build_lock_badge(rect)

	capacity_root = Control.new()
	capacity_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capacity_bar_bg = Panel.new()
	capacity_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capacity_bar_bg.add_theme_stylebox_override("panel", _bar_style(Color(0, 0, 0, 0), Color.WHITE, 3))
	capacity_root.add_child(capacity_bar_bg)
	capacity_bar_fill = Panel.new()
	capacity_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capacity_bar_fill.add_theme_stylebox_override("panel", _bar_style(Color("#e6e5f2"), Color(0, 0, 0, 0), 0))
	capacity_bar_bg.add_child(capacity_bar_fill)
	capacity_text = UIArt.label("", 33.0, Color.WHITE)
	capacity_root.add_child(capacity_text)

	# Open drive view.
	open_view = Control.new()
	open_view.visible = false
	open_view.mouse_filter = Control.MOUSE_FILTER_STOP
	art_root.add_child(open_view)
	open_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	open_background = TextureRect.new()
	open_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	open_background.stretch_mode = TextureRect.STRETCH_SCALE
	open_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_background.position = UIArt.px(Vector2(0, OPEN_FOLDER_TOP))
	open_view.add_child(open_background)
	open_title = UIArt.label("", 66.0, Color.WHITE)
	var title_font_size: int = open_title.get_theme_font_size("font_size")
	open_title.position = UIArt.px(Vector2(OPEN_TITLE_POSITION.x, OPEN_FOLDER_TOP + OPEN_TITLE_POSITION.y)) - Vector2(0, 0.242 * title_font_size)
	open_view.add_child(open_title)
	open_back_button = UIArt.texture_button(load("res://assets/final/storage/open_back_internal.png"))
	open_back_button.position = UIArt.px(Vector2(OPEN_BACK_POSITION.x, OPEN_FOLDER_TOP + OPEN_BACK_POSITION.y))
	open_back_button.pressed.connect(_on_back_button_pressed)
	open_view.add_child(open_back_button)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.position = UIArt.px(Vector2(OPEN_GRID_POSITION.x, OPEN_FOLDER_TOP + OPEN_GRID_POSITION.y))
	scroll.size = UIArt.px(Vector2(OPEN_GRID_CELL.x * OPEN_GRID_COLUMNS + 40.0, FOLDER_BOTTOM - OPEN_FOLDER_TOP - OPEN_GRID_POSITION.y - 20.0))
	open_view.add_child(scroll)
	open_grid = GridContainer.new()
	open_grid.columns = OPEN_GRID_COLUMNS
	open_grid.add_theme_constant_override("h_separation", 0)
	open_grid.add_theme_constant_override("v_separation", 0)
	scroll.add_child(open_grid)

	# The Manage Storage button moves onto the art at its exact spot.
	manage_button.reparent(art_root)
	manage_button.custom_minimum_size = Vector2.ZERO
	manage_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	manage_button.position = UIArt.px(MANAGE_BUTTON_POSITION)
	manage_button.size = UIArt.screen_size(manage_button.texture_normal)
	manage_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	manage_button.move_to_front()

	# The old list UI only keeps the drive data now.
	$MainVBox.visible = false
	_show_state(0, false)


## Lock icon + "Repairing · m:ss" on the folder's name row and a thin progress
## bar along the bottom of its visible strip (Storage Network hover reference).
func _build_lock_badge(layer: TextureRect) -> void:
	var drive := drive_layers.size() - 1
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.visible = false
	layer.add_child(row)
	var label := UIArt.label("", 34.0, Color.WHITE, UIArt.font_semibold())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = UIArt.px(Vector2(800, 80))
	label.position = UIArt.px(Vector2(1210 - 800, NAME_ROW_OFFSET - 40))
	row.add_child(label)
	# Padlock right after the folder name, as tall as the name's capitals.
	var icon := LockIcon.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = UIArt.px(LOCK_ICON_SIZE)
	icon.position = UIArt.px(Vector2(NAME_RIGHT_EDGES[drive] + 26.0, NAME_BASELINE - LOCK_ICON_SIZE.y))
	row.add_child(icon)
	lock_icons.append(icon)
	lock_rows.append(row)
	lock_labels.append(label)

## Small padlock drawn in code (sits left of the "Repairing" text).
class LockIcon extends Control:
	func _draw() -> void:
		var body := Rect2(0, size.y * 0.45, size.x, size.y * 0.55)
		draw_rect(body, Color.WHITE)
		var radius := size.x * 0.32
		draw_arc(Vector2(size.x * 0.5, size.y * 0.45), radius, PI, TAU, 16, Color.WHITE, size.x * 0.16, true)



func _is_locked(drive: int) -> bool:
	var card := drive_cards[drive]
	return card == null or card.is_repairing or card.is_weather_unavailable


func _first_unlocked(preferred: int) -> int:
	if preferred >= 0 and not _is_locked(preferred):
		return preferred
	for drive in range(DRIVE_IDS.size()):
		if not _is_locked(drive):
			return drive
	return maxi(preferred, 0)


func _process(_delta: float) -> void:
	if hover_candidate >= 0 and Time.get_ticks_msec() - hover_candidate_ms >= HOVER_SETTLE_MS:
		var candidate := hover_candidate
		hover_candidate = -1
		if not _is_locked(candidate) and not open_view.visible:
			_show_state(candidate)
	# Locked folders turn grey and show the repair time left.
	for drive in range(DRIVE_IDS.size()):
		var locked := _is_locked(drive)
		lock_rows[drive].visible = locked
		drive_layers[drive].material = _grayscale_material() if locked else null
		if not locked:
			continue
		var card := drive_cards[drive]
		if card.is_repairing:
			var left := int(ceil(card.repair_time_remaining))
			lock_labels[drive].text = "Repair time remaining: %02d:%02d" % [left / 60, left % 60]
		else:
			lock_labels[drive].text = "Unavailable"
	if shown_state >= 0 and _is_locked(shown_state) and not open_view.visible:
		_show_state(_first_unlocked(0))


func _bar_style(fill: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(64)
	return style


## Expand the folder of DRIVE_IDS[state] (slides the folders like the
## Storage Network hover reference) and show its capacity.
func _show_state(state: int, animate: bool = true) -> void:
	if open_view != null and open_view.visible:
		return
	if state == shown_state:
		_update_capacity(state)
		return
	var previous := shown_state
	shown_state = state
	if slide_tween and slide_tween.is_running():
		slide_tween.kill()
	# Final textures not yet applied stay pending; each layer keeps showing the
	# taller of its current and final art while it moves, so its bottom always
	# reaches past the stack bottom and nothing behind it can show through.
	pending_layer_textures.clear()
	var tops: Array = state_tops[state]
	var animated := animate and previous >= 0
	slide_from.clear()
	slide_to.clear()
	for drive in range(drive_layers.size()):
		var rect := drive_layers[drive]
		var texture: Texture2D = state_textures[state][drive]
		var target_y: float = UIArt.px(float(tops[drive]))
		rect.visible = true
		if not animated or rect.texture == null:
			_set_layer_texture(rect, texture)
			rect.position = Vector2(0, target_y)
		else:
			if texture.get_height() >= rect.texture.get_height():
				_set_layer_texture(rect, texture)
			else:
				pending_layer_textures[drive] = texture
		slide_from.append(rect.position.y)
		slide_to.append(target_y)
	if animated:
		slide_tween = create_tween()
		slide_tween.tween_method(_slide_step, 0.0, 1.0, SLIDE_SECONDS)
		slide_tween.finished.connect(_on_slide_finished)
	# The capacity bar rides on the expanded folder and fades in.
	if capacity_root.get_parent():
		capacity_root.get_parent().remove_child(capacity_root)
	drive_layers[state].add_child(capacity_root)
	capacity_root.position = Vector2.ZERO
	_update_capacity(state)
	if animate and previous >= 0:
		capacity_root.modulate.a = 0.0
		create_tween().tween_property(capacity_root, "modulate:a", 1.0, FADE_SECONDS).set_delay(SLIDE_SECONDS * 0.4)
	else:
		capacity_root.modulate.a = 1.0


## One frame of the folder slide: top moves on cubic-bezier(.3,.7,.2,1)
## (the Storage Network hover reference).
func _slide_step(t: float) -> void:
	var eased := WidgetPopup._cubic_bezier(SLIDE_CURVE, t)
	for drive in range(mini(drive_layers.size(), slide_from.size())):
		drive_layers[drive].position.y = lerpf(slide_from[drive], slide_to[drive], eased)


func _on_slide_finished() -> void:
	for drive in pending_layer_textures.keys():
		_set_layer_texture(drive_layers[drive], pending_layer_textures[drive])
	pending_layer_textures.clear()


func _set_layer_texture(rect: TextureRect, texture: Texture2D) -> void:
	rect.texture = texture
	rect.size = UIArt.screen_size(texture)


func _update_capacity(state: int) -> void:
	var card := drive_cards[state]
	var tops: Array = state_tops[state]
	# Positions are relative to the expanded folder's own top.
	var position_art: Vector2 = CAPACITY_POSITIONS[state] - Vector2(0, float(tops[state]))
	capacity_bar_bg.position = UIArt.px(position_art)
	capacity_bar_bg.size = UIArt.px(CAPACITY_BAR_SIZE)
	var used_ratio := 0.0 if card.max_capacity_gb <= 0.0 else clampf(card.used_capacity_gb / card.max_capacity_gb, 0.0, 1.0)
	var inset := 3.0
	capacity_bar_fill.position = Vector2(inset, inset)
	var fill_height := capacity_bar_bg.size.y - inset * 2.0
	var has_files := not card.stored_files.is_empty() or used_ratio > 0.0
	# Any stored file shows at least a small rounded sliver, even if it is tiny.
	var fill_width := (capacity_bar_bg.size.x - inset * 2.0) * used_ratio
	if has_files:
		fill_width = maxf(fill_width, fill_height * 1.6)
	capacity_bar_fill.size = Vector2(fill_width, fill_height)
	capacity_bar_fill.visible = has_files
	capacity_text.position = UIArt.px(position_art + Vector2(0, CAPACITY_TEXT_OFFSET_Y))
	var free_mb := maxf(card.max_capacity_gb - card.used_capacity_gb, 0.0) * 1000.0
	capacity_text.text = "%s free of %s" % [_spaced_size(free_mb), _spaced_size(card.max_capacity_gb * 1000.0)]
	capacity_root.visible = true


func _on_drive_capacity_changed() -> void:
	if shown_state >= 0 and not open_view.visible:
		_update_capacity(shown_state)


## "276.5 GB" style size text.
func _spaced_size(mb: float) -> String:
	var text := FileItem.format_size_mb(mb)
	for unit in ["KB", "MB", "GB", "TB"]:
		if text.ends_with(unit):
			return text.trim_suffix(unit) + " " + unit
	return text


## Which drive's folder is under this art-local point (back-to-front tops).
func _drive_at(local_position: Vector2) -> int:
	var art_y: float = local_position.y / UIArt.ART_SCALE
	if art_y > FOLDER_BOTTOM:
		return -1
	var tops: Array = state_tops[maxi(shown_state, 0)]
	var found := -1
	for i in range(tops.size()):
		if art_y >= float(tops[i]):
			found = i
	return found


func _on_art_gui_input(event: InputEvent) -> void:
	if open_view.visible:
		return
	if event is InputEventMouseMotion:
		var drive := _drive_at(event.position)
		# Hover stays on the last folder pointed at; locked folders can't be opened or hovered.
		# A new folder only opens once the pointer has rested on it briefly, so the
		# stack doesn't flip back and forth at folder edges.
		if drive < 0 or _is_locked(drive) or drive == shown_state:
			hover_candidate = -1
		elif drive != hover_candidate:
			hover_candidate = drive
			hover_candidate_ms = Time.get_ticks_msec()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var drive := _drive_at(event.position)
		if drive >= 0 and not _is_locked(drive):
			_open_drive_detail(drive_cards[drive])


## Back to the default view: closed folders, Internal Drive expanded.
func reset_to_default() -> void:
	_on_back_button_pressed()
	_show_state(_first_unlocked(0), false)


func _ready():
	_build_folder_art()
	if manage_button:
		manage_button.pressed.connect(_on_manage_button_pressed)
	for card in drive_cards:
		if card:
			card.capacity_changed.connect(_on_drive_capacity_changed)
	var file_manager = get_node_or_null("/root/FileManager")
	if file_manager:
		file_manager.file_stored.connect(_on_file_stored_in_manager)
		file_manager.file_moved.connect(_on_file_moved_in_manager)
		file_manager.file_deleted.connect(_on_file_deleted_from_manager)
		file_manager.backup_created.connect(_on_backup_created_in_manager)
	for card in drive_cards:
		if card and not card.repair_state_changed.is_connected(_on_drive_repair_state_changed):
			card.repair_state_changed.connect(_on_drive_repair_state_changed)
	var manage_screen = get_tree().current_scene.get_node_or_null("ManageStorageScreen")
	if manage_screen and not manage_screen.repair_storage_requested.is_connected(_on_repair_storage_requested):
		manage_screen.repair_storage_requested.connect(_on_repair_storage_requested)


func _on_manage_button_pressed():
	var manage_screen = get_tree().current_scene.get_node_or_null("ManageStorageScreen")
	if manage_screen:
		manage_screen.open_manage_storage(drive_cards)


# Open the selected drive (folder view with its files).
func _open_drive_detail(card: StorageItemCard):
	if card == null or card.is_repairing or card.is_weather_unavailable:
		return
	current_selected_card = card
	var drive_id: String = DRIVE_IDS[drive_cards.find(card)]
	var background: Texture2D = load("res://assets/final/storage/open_%s.png" % drive_id)
	open_background.texture = background
	open_background.size = UIArt.screen_size(background)
	open_back_button.texture_normal = load("res://assets/final/storage/open_back_%s.png" % drive_id)
	open_title.text = card.drive_name
	_render_drive_files(card)
	# Other folders fade out while the opened one takes over the panel.
	open_view.modulate.a = 0.0
	open_view.show()
	var fade := create_tween().set_parallel(true)
	fade.tween_property(open_view, "modulate:a", 1.0, FADE_SECONDS)
	for rect in drive_layers:
		fade.tween_property(rect, "modulate:a", 0.0, FADE_SECONDS)


func _render_drive_files(card: StorageItemCard):
	for child in open_grid.get_children():
		child.queue_free()
	# Newest file top-left, oldest bottom-right.
	var newest_first := card.stored_files.duplicate()
	newest_first.reverse()
	for file in newest_first:
		var file_card_instance = FILE_CARD_SCENE.instantiate()
		file_card_instance.incoming_cell_art = OPEN_GRID_CELL
		open_grid.add_child(file_card_instance)
		file_card_instance.setup(file, true)


# Close the open drive and go back to the folders.
func _on_back_button_pressed():
	current_selected_card = null
	if open_view == null:
		return
	open_view.hide()
	for rect in drive_layers:
		rect.modulate.a = 1.0
	_show_state(_first_unlocked(maxi(shown_state, 0)))


func _is_detail_open() -> bool:
	return open_view != null and open_view.visible and current_selected_card != null


# External API called after storing a file; refresh the open drive details immediately.
func refresh_current_view():
	if _is_detail_open() and current_selected_card:
		_render_drive_files(current_selected_card)
func add_file_to_drive(file: FileItem, drive_type: String):
	var target_card = _get_drive_card(drive_type)
			
	if target_card:
		# 1. Add the file to the drive card and update its used capacity and progress bar.
		target_card.add_stored_file(file)
		
		# 2. Refresh the file list if this drive's details are currently open.
		if _is_detail_open() and current_selected_card == target_card:
			_render_drive_files(target_card)
func _on_file_stored_in_manager(file: FileItem, location_id: String):
	var target_card = _get_drive_card(location_id)
			
	if target_card:
		# 1. Add the file to the card and update its capacity and UI.
		target_card.add_stored_file(file)
		
		# 2. Refresh the FileCard list if the player currently has this drive open.
		if _is_detail_open() and current_selected_card == target_card:
			_render_drive_files(target_card)

func _on_file_deleted_from_manager(file: FileItem):
	for card in drive_cards:
		if card:
			card.remove_stored_file(file)

	if _is_detail_open() and current_selected_card:
		_render_drive_files(current_selected_card)

func _on_backup_created_in_manager(_original_file: FileItem, backup_copy: FileItem, location_id: String):
	_on_file_stored_in_manager(backup_copy, location_id)

func _on_repair_storage_requested(card: StorageItemCard):
	if card and card.begin_storage_repair() and current_selected_card == card:
		_on_back_button_pressed()

func _on_drive_repair_state_changed(card: StorageItemCard):
	if card and (card.is_repairing or card.is_weather_unavailable) and current_selected_card == card:
		_on_back_button_pressed()

func remove_file_from_drive(location_id: String, file: FileItem):
	var target_card = _get_drive_card(location_id)
	if target_card == null or target_card.is_weather_unavailable:
		return

	target_card.remove_stored_file(file)
	if _is_detail_open() and current_selected_card == target_card:
		_render_drive_files(target_card)

func restore_file_to_drive(location_id: String, file: FileItem):
	var target_card = _get_drive_card(location_id)
	if target_card == null or target_card.is_weather_unavailable:
		return

	target_card.add_stored_file(file)
	if _is_detail_open() and current_selected_card == target_card:
		_render_drive_files(target_card)

func _on_file_moved_in_manager(file: FileItem, previous_location_id: String, new_location_id: String):
	remove_file_from_drive(previous_location_id, file)
	add_file_to_drive(file, new_location_id)

func _get_drive_card(location_id: String) -> StorageItemCard:
	match location_id:
		"internal":
			return %InternalDriveCard
		"external":
			return %ExternalDriveCard
		"cloud":
			return %CloudStorageCard
		"local":
			return %LocalServerCard
		"usb":
			return %USBCard
	return null


func _grayscale_material() -> ShaderMaterial:
	if _grayscale == null:
		var shader := Shader.new()
		shader.code = GRAYSCALE_SHADER
		_grayscale = ShaderMaterial.new()
		_grayscale.shader = shader
	return _grayscale


func _on_art_mouse_exited() -> void:
	hover_candidate = -1
