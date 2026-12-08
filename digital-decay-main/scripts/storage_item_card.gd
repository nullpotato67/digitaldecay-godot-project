class_name StorageItemCard
extends HBoxContainer

@export var drive_name: String = "Internal Drive"
@export var icon_texture: Texture2D
@export var max_capacity_gb: float = 500.0
@export var used_capacity_gb: float = 0.0

signal card_clicked(card: StorageItemCard)
signal repair_state_changed(card: StorageItemCard)
signal capacity_changed

const DAILY_INTEGRITY_DEGRADATION: float = 0.5
const STORAGE_REPAIR_DURATION_SECONDS: float = 60.0

var stored_files: Array[FileItem] = []
var is_expanded: bool = false
var storage_integrity: float = 100.0
## Drive health (Storage Health in Manage Storage). See GameBalance.storage_health.
var storage_health: float = 100.0
const OUTAGE_HEALTH_LOSS: float = 10.0
var is_repairing: bool = false
var is_weather_unavailable: bool = false
var repair_time_remaining: float = 0.0

@onready var icon_rect: TextureRect = %IconTexture
@onready var name_label: Label = %NameLabel
@onready var value_label: Label = %ValueLabel
@onready var progress_bar: ProgressBar = %StorageProgressBar
@onready var file_list_container: VBoxContainer = %FileListContainer
@onready var capacity_row: Control = get_node_or_null("RightVBox/CapacityHBox")

## Show or hide the capacity text and bar (the name always stays visible).
func set_capacity_visible(show_capacity: bool) -> void:
	if capacity_row:
		capacity_row.visible = show_capacity
	if progress_bar:
		progress_bar.visible = show_capacity


func _ready():
	# Connect the mouse input handler.
	gui_input.connect(_on_card_gui_input)
	# Keep a fixed icon slot so Internal Drive aligns with the other drive names.
	icon_rect.custom_minimum_size = Vector2(48, 48)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	if not GameCalendar.power_outage.is_connected(_on_power_outage):
		GameCalendar.power_outage.connect(_on_power_outage)
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather_rain_started):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather_rain_started)
	# Refresh the display as soon as the node is ready.
	update_display()

func _process(delta: float):
	if not is_repairing or not GameCalendar.is_timer_running:
		return
	repair_time_remaining = maxf(0.0, repair_time_remaining - delta * GameCalendar.time_scale)
	if repair_time_remaining <= 0.0:
		_finish_storage_repair()

## Repair time for this drive (45-90 s, from its Performance level).
func get_repair_duration() -> float:
	var storage_id := GameBalance.storage_id_for_name(drive_name)
	return GameBalance.storage_repair_seconds(storage_id) if not storage_id.is_empty() else STORAGE_REPAIR_DURATION_SECONDS

func begin_storage_repair() -> bool:
	if is_repairing or is_weather_unavailable:
		return false
	is_repairing = true
	repair_time_remaining = get_repair_duration()
	update_display()
	repair_state_changed.emit(self)
	return true

func _finish_storage_repair():
	# Repair file health up to the drive's current physical integrity. The drive's
	# own integrity is intentionally irreversible and continues to degrade daily.
	for file in stored_files:
		if file.is_verified:
			file.integrity = maxf(file.integrity, storage_integrity)
			file.is_corrupted = file.integrity < 75.0
	is_repairing = false
	repair_time_remaining = 0.0
	# A completed repair brings the drive back to full health (default decay rate).
	_set_storage_health(100.0)
	update_display()
	repair_state_changed.emit(self)

## Power outage during a storage repair: the repair is lost and the drive
## loses 10% health (+1% daily file degradation per 10% lost).
func _on_power_outage() -> void:
	if not is_repairing:
		return
	is_repairing = false
	repair_time_remaining = 0.0
	_set_storage_health(storage_health - OUTAGE_HEALTH_LOSS)
	update_display()
	repair_state_changed.emit(self)

func _set_storage_health(value: float) -> void:
	storage_health = clampf(value, 0.0, 100.0)
	var storage_id := GameBalance.storage_id_for_name(drive_name)
	if not storage_id.is_empty():
		GameBalance.storage_health[storage_id] = storage_health

func _on_day_changed(_new_day: int, _week: int, _day_in_week: int):
	is_weather_unavailable = false
	storage_integrity = maxf(0.0, storage_integrity - get_daily_integrity_degradation())
	var contains_virus := false
	for file in stored_files:
		if file.is_virus:
			contains_virus = true
			break
	if contains_virus:
		for file in stored_files:
			file.apply_corruption(15.0)
	update_display()
	repair_state_changed.emit(self)

func _on_extreme_weather_rain_started(_event_day: int) -> void:
	if drive_name in ["Cloud Storage", "Local Server"]:
		is_weather_unavailable = true
		storage_integrity = maxf(0.0, storage_integrity - 5.0)
		update_display()
		repair_state_changed.emit(self)

func get_daily_integrity_degradation() -> float:
	return DAILY_INTEGRITY_DEGRADATION * float(GameCalendar.current_week)


# Set or update drive data and refresh every visual state.
func setup_drive(p_name: String, p_used_gb: float, p_max_gb: float, p_icon: Texture2D = null):
	drive_name = p_name
	used_capacity_gb = p_used_gb
	max_capacity_gb = p_max_gb
	
	if p_icon:
		icon_texture = p_icon
	
	# Refresh immediately if initialization is complete, even if the node is not ready yet.
	# The _ready() callback also refreshes the display when the node enters the scene tree.
	if is_node_ready():
		update_display()


# Refresh the UI progress bar and text.
func update_display():
	capacity_changed.emit()
	var is_unavailable := is_repairing or is_weather_unavailable
	modulate = Color(0.55, 0.55, 0.6, 1.0) if is_unavailable else Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE if is_unavailable else Control.MOUSE_FILTER_STOP
	if name_label:
		name_label.text = "%s  (Repairing)" % drive_name if is_repairing else ("%s  (Unavailable)" % drive_name if is_weather_unavailable else drive_name)
		
	if value_label:
		value_label.text = "%.1f GB / %.1f GB" % [used_capacity_gb, max_capacity_gb]
		
	if progress_bar:
		var percentage = (used_capacity_gb / max_capacity_gb) * 100.0 if max_capacity_gb > 0 else 0.0
		progress_bar.value = clampf(percentage, 0.0, 100.0)

	if icon_rect and icon_texture:
		icon_rect.texture = icon_texture


# Add used capacity, such as when storing or backing up a file.
func add_used_space(gb_amount: float) -> bool:
	if is_repairing or is_weather_unavailable:
		return false
	if used_capacity_gb + gb_amount > max_capacity_gb:
		return false # Not enough free space.
	used_capacity_gb += gb_amount
	update_display()
	return true


# Store a file and update the drive capacity.
func add_stored_file(file: FileItem):
	if is_repairing or is_weather_unavailable:
		return
	if stored_files.has(file):
		return
	stored_files.append(file)
	
	# Add the file size to used capacity, converting MB to GB.
	var file_size_gb = file.get_size_gb()
	used_capacity_gb = minf(used_capacity_gb + file_size_gb, max_capacity_gb)
	
	update_display()

func remove_stored_file(file: FileItem):
	if not stored_files.has(file):
		return

	stored_files.erase(file)
	var file_size_gb = file.get_size_gb()
	used_capacity_gb = maxf(used_capacity_gb - file_size_gb, 0.0)
	update_display()
	_refresh_file_list_ui()


# Handle single-click and double-click input.
func _on_card_gui_input(event: InputEvent):
	if is_repairing or is_weather_unavailable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		# Emit the selection signal so the network panel can respond.
		emit_signal("card_clicked", self)
		
		# A double-click also expands or collapses the file list.
		if event.double_click:
			toggle_expand()


func toggle_expand():
	is_expanded = not is_expanded
	if file_list_container:
		file_list_container.visible = is_expanded


func _refresh_file_list_ui():
	if file_list_container == null: 
		return
	
	# Clear the current display.
	for child in file_list_container.get_children():
		child.queue_free()
		
	# Add an entry for each stored file.
	for file in stored_files:
		var lbl = Label.new()
		lbl.text = " 📄 " + file.title
		file_list_container.add_child(lbl)
