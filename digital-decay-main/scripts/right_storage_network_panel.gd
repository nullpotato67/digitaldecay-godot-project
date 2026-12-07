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

var art_root: Control
var state_layers: Array = []      # [state][layer] TextureRect, back to front
var state_tops: Array = []        # [state] -> Array[float] folder top per drive (back to front)
var capacity_bar_bg: Panel
var capacity_bar_fill: Panel
var capacity_text: Label
var open_view: Control
var open_background: TextureRect
var open_title: Label
var open_back_button: TextureButton
var open_grid: GridContainer
var shown_state: int = -1         # index into DRIVE_IDS (expanded folder)


func _build_folder_art() -> void:
	art_root = Control.new()
	art_root.name = "FolderArt"
	art_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(art_root)
	art_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_root.gui_input.connect(_on_art_gui_input)
	art_root.mouse_exited.connect(func(): _show_state(0))

	for state in range(DRIVE_IDS.size()):
		var layers: Array = []
		var tops: Array[float] = []
		for layer in range(DRIVE_IDS.size()):
			var texture: Texture2D = load("res://assets/final/storage/state%d_layer%d.png" % [state + 1, layer + 1])
			var rect := UIArt.texture_rect(texture)
			var top := FOLDER_BOTTOM - texture.get_height()
			rect.position = UIArt.px(Vector2(0, top))
			rect.visible = false
			art_root.add_child(rect)
			layers.append(rect)
			tops.append(top)
		state_layers.append(layers)
		state_tops.append(tops)

	capacity_bar_bg = Panel.new()
	capacity_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capacity_bar_bg.add_theme_stylebox_override("panel", _bar_style(Color(0, 0, 0, 0), Color.WHITE, 3))
	art_root.add_child(capacity_bar_bg)
	capacity_bar_fill = Panel.new()
	capacity_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capacity_bar_fill.add_theme_stylebox_override("panel", _bar_style(Color("#e6e5f2"), Color(0, 0, 0, 0), 0))
	capacity_bar_bg.add_child(capacity_bar_fill)
	capacity_text = UIArt.label("", 33.0, Color.WHITE)
	art_root.add_child(capacity_text)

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
	_show_state(0)


func _bar_style(fill: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(64)
	return style


## Expand the folder of DRIVE_IDS[state] and show its capacity.
func _show_state(state: int) -> void:
	if open_view != null and open_view.visible:
		return
	if state == shown_state and capacity_text.visible:
		_update_capacity(state)
		return
	shown_state = state
	for s in range(state_layers.size()):
		for rect in state_layers[s]:
			rect.visible = s == state
	_update_capacity(state)


func _update_capacity(state: int) -> void:
	var card := drive_cards[state]
	var position_art: Vector2 = CAPACITY_POSITIONS[state]
	capacity_bar_bg.position = UIArt.px(position_art)
	capacity_bar_bg.size = UIArt.px(CAPACITY_BAR_SIZE)
	var used_ratio := 0.0 if card.max_capacity_gb <= 0.0 else clampf(card.used_capacity_gb / card.max_capacity_gb, 0.0, 1.0)
	var inset := 3.0
	capacity_bar_fill.position = Vector2(inset, inset)
	capacity_bar_fill.size = Vector2(maxf((capacity_bar_bg.size.x - inset * 2.0) * used_ratio, 0.0), capacity_bar_bg.size.y - inset * 2.0)
	capacity_bar_fill.visible = used_ratio > 0.0
	capacity_text.position = UIArt.px(position_art + Vector2(0, CAPACITY_TEXT_OFFSET_Y))
	if card.is_weather_unavailable:
		capacity_text.text = "Unavailable (extreme weather)"
	elif card.is_repairing:
		capacity_text.text = "Repairing..."
	else:
		var free_mb := maxf(card.max_capacity_gb - card.used_capacity_gb, 0.0) * 1000.0
		capacity_text.text = "%s free of %s" % [_spaced_size(free_mb), _spaced_size(card.max_capacity_gb * 1000.0)]
	capacity_text.visible = true
	capacity_bar_bg.visible = true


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
	var tops: Array = state_tops[maxi(shown_state, 0)]
	var found := -1
	for i in range(tops.size()):
		if art_y >= float(tops[i]):
			found = i
	if art_y > FOLDER_BOTTOM:
		return -1
	return found


func _on_art_gui_input(event: InputEvent) -> void:
	if open_view.visible:
		return
	if event is InputEventMouseMotion:
		var drive := _drive_at(event.position)
		_show_state(drive if drive >= 0 else 0)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var drive := _drive_at(event.position)
		if drive >= 0:
			_open_drive_detail(drive_cards[drive])


## Back to the default view: closed folders, Internal Drive expanded.
func reset_to_default() -> void:
	_on_back_button_pressed()
	_show_state(0)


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
	for rect in state_layers[shown_state]:
		rect.visible = false
	capacity_bar_bg.visible = false
	capacity_text.visible = false
	open_view.show()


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
	var state := maxi(shown_state, 0)
	shown_state = -1
	_show_state(state)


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
