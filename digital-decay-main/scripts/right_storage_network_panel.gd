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
# The drive currently showing its capacity. Internal Drive by default; any other
# drive shows its capacity only while hovered.
var capacity_shown_card: StorageItemCard = null


func _process(_delta: float) -> void:
	if not drive_list_view.visible:
		return
	var target: StorageItemCard = _get_hovered_drive_card()
	if target == null:
		target = drive_cards[0]
	if target != capacity_shown_card:
		_show_capacity_for(target)


func _get_hovered_drive_card() -> StorageItemCard:
	var viewport := get_viewport()
	if viewport == null:
		return null
	var hovered := viewport.gui_get_hovered_control()
	if hovered == null:
		return null
	for card in drive_cards:
		if card and (hovered == card or card.is_ancestor_of(hovered)):
			return card
	return null


func _show_capacity_for(target: StorageItemCard) -> void:
	capacity_shown_card = target
	for card in drive_cards:
		if card:
			card.set_capacity_visible(card == target)


## Back to the default view: drive list, Internal Drive capacity showing.
func reset_to_default() -> void:
	_on_back_button_pressed()
	_show_capacity_for(drive_cards[0])


func _ready():
	# Initialize the view state.
	drive_list_view.show()
	drive_detail_view.hide()
	
	# Connect the Back button.
	if back_button:
		back_button.pressed.connect(_on_back_button_pressed)
	if manage_button:
		manage_button.pressed.connect(_on_manage_button_pressed)
	
	# Connect click signals or input handlers for the drive cards.
	for card in drive_cards:
		if card:
			# Prefer the StorageItemCard card_clicked signal when available.
			if card.has_signal("card_clicked"):
				card.card_clicked.connect(_open_drive_detail)
			else:
				# Otherwise, listen for gui_input.
				card.gui_input.connect(func(event):
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
						_open_drive_detail(card)
				)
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


# Open the selected drive details.
func _open_drive_detail(card: StorageItemCard):
	if card == null or card.is_repairing or card.is_weather_unavailable:
		return
	current_selected_card = card
	
	# 1. Update the header with the selected drive name.
	if selected_drive_label:
		selected_drive_label.text = card.drive_name
		
	# 2. Render the stored files.
	_render_drive_files(card)
	
	# 3. Switch views.
	drive_list_view.hide()
	drive_detail_view.show()


func _render_drive_files(card: StorageItemCard):
	if file_list_vbox == null:
		return
		
	# Clear the previous view.
	for child in file_list_vbox.get_children():
		child.queue_free()
	if card.is_repairing or card.is_weather_unavailable:
		var repairing_label = Label.new()
		repairing_label.text = "This drive is unavailable due to extreme weather." if card.is_weather_unavailable else "This drive is currently being repaired."
		repairing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		file_list_vbox.add_child(repairing_label)
		return
		
	if card.stored_files.size() == 0:
		var empty_lbl = Label.new()
		empty_lbl.text = "No files stored in this drive."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.modulate = Color(0.6, 0.6, 0.6, 1.0)
		file_list_vbox.add_child(empty_lbl)
		return

	# Render a card for each file, newest first.
	var newest_first := card.stored_files.duplicate()
	newest_first.reverse()
	for file in newest_first:
		var file_card_instance = FILE_CARD_SCENE.instantiate()
		file_list_vbox.add_child(file_card_instance)
		
		# Pass the file resource so the card can bind its data and drag payload.
		if file_card_instance.has_method("setup"):
			file_card_instance.setup(file)


func name_lbl_or_size(size_lbl: Label, file: FileItem):
	if file.has_method("get_formatted_size"):
		size_lbl.text = file.get_formatted_size()
	else:
		size_lbl.text = "%.2f MB" % (file.size_in_bytes / (1024.0 * 1024.0))


# Return to the drive list.
func _on_back_button_pressed():
	drive_detail_view.hide()
	drive_list_view.show()
	current_selected_card = null


# External API called after storing a file; refresh the open drive details immediately.
func refresh_current_view():
	if drive_detail_view.visible and current_selected_card:
		_render_drive_files(current_selected_card)
func add_file_to_drive(file: FileItem, drive_type: String):
	var target_card = _get_drive_card(drive_type)
			
	if target_card:
		# 1. Add the file to the drive card and update its used capacity and progress bar.
		target_card.add_stored_file(file)
		
		# 2. Refresh the file list if this drive's details are currently open.
		if drive_detail_view.visible and current_selected_card == target_card:
			_render_drive_files(target_card)
func _on_file_stored_in_manager(file: FileItem, location_id: String):
	var target_card = _get_drive_card(location_id)
			
	if target_card:
		# 1. Add the file to the card and update its capacity and UI.
		target_card.add_stored_file(file)
		
		# 2. Refresh the FileCard list if the player currently has this drive open.
		if drive_detail_view.visible and current_selected_card == target_card:
			_render_drive_files(target_card)

func _on_file_deleted_from_manager(file: FileItem):
	for card in drive_cards:
		if card:
			card.remove_stored_file(file)

	if drive_detail_view.visible and current_selected_card:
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
	if drive_detail_view.visible and current_selected_card == target_card:
		_render_drive_files(target_card)

func restore_file_to_drive(location_id: String, file: FileItem):
	var target_card = _get_drive_card(location_id)
	if target_card == null or target_card.is_weather_unavailable:
		return

	target_card.add_stored_file(file)
	if drive_detail_view.visible and current_selected_card == target_card:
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
