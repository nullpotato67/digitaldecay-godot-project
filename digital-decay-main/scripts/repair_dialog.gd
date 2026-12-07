class_name RepairDialog
extends Control

signal repair_finished(file: FileItem, status: String)

@onready var panel_container: PanelContainer = $PanelContainer
@onready var title_label: Label = $PanelContainer/VBoxContainer/TitleBar/TitleLabel
@onready var result_icon: TextureRect = $PanelContainer/VBoxContainer/StatusContainer/HeaderHBox/ResultIcon
@onready var message_label: Label = $PanelContainer/VBoxContainer/StatusContainer/HeaderHBox/MainMessageLabel
@onready var publisher_label: Label = $PanelContainer/VBoxContainer/StatusContainer/PublisherLabel
@onready var details_button: LinkButton = %LinkButton
@onready var progress_bar: ProgressBar = $PanelContainer/VBoxContainer/ProgressBar

@onready var yes_button: Button = %YesButton
@onready var no_button: Button = %NoButton
@onready var close_button: Button = $PanelContainer/VBoxContainer/TitleBar/CloseButton

# --- Custom icon texture resources ---
@export var icon_success: Texture2D
@export var icon_partial: Texture2D
@export var icon_failed: Texture2D
@export var icon_uac_shield: Texture2D

var current_file: FileItem = null
var current_tween: Tween = null

func _ready():
	hide()
	no_button.pressed.connect(_on_no_pressed)
	close_button.pressed.connect(_on_no_pressed)
	yes_button.pressed.connect(_on_yes_pressed)
	if not GameCalendar.extreme_weather_rain_started.is_connected(_on_extreme_weather_rain_started):
		GameCalendar.extreme_weather_rain_started.connect(_on_extreme_weather_rain_started)

func _on_extreme_weather_rain_started(_event_day: int) -> void:
	if not visible or current_file == null or current_tween == null or not current_tween.is_running():
		return
	current_tween.kill()
	current_file.apply_corruption(30.0)
	progress_bar.hide()
	message_label.text = "Extreme weather interrupted the repair. File integrity decreased by 30%."
	yes_button.hide()
	no_button.text = "Close"
	no_button.show()
	repair_finished.emit(current_file, "CANCELLED")

# 1. Open the UAC authorization dialog.
func open_uac_dialog(file: FileItem):
	current_file = file
	title_label.text = "Repair"
	
	# Reset the dialog to the UAC prompt state.
	if icon_uac_shield:
		result_icon.texture = icon_uac_shield
		result_icon.show()
	else:
		result_icon.hide()
		
	message_label.text = "Do you want to allow this app to make changes to your device?\n\n[ Command Processor ]"
	publisher_label.text = "Verified publisher: HexaCore Defense Systems"
	publisher_label.show()
	details_button.show()
	
	progress_bar.hide()
	yes_button.text = "Yes"
	no_button.text = "No"
	yes_button.show()
	no_button.show()
	
	show()

# Close when No or X is clicked.
func _on_no_pressed():
	if current_tween and current_tween.is_running():
		current_tween.kill()
	hide()

# Click Yes to start the repair and determine its result.
func _on_yes_pressed():
	if current_file == null:
		return
		
	# Enter the loading state and hide the confirmation button and UAC details.
	publisher_label.hide()
	details_button.hide()
	yes_button.hide()
	no_button.hide()
	
	message_label.text = "Attempting memory sector patch and registry repair...\nPlease do not turn off your device."
	progress_bar.value = 0.0
	progress_bar.show()
	
	# Set the repair duration based on file size.
	var duration = GameBalance.action_seconds("repair", current_file.get_size_mb(), current_file.stored_location)
	
	if current_tween and current_tween.is_running():
		current_tween.kill()
		
	current_tween = create_tween()
	current_tween.tween_property(progress_bar, "value", 100.0, duration)
	
	current_tween.finished.connect(func():
		_execute_repair_logic()
	)

# 2. Determine the repair result based on file integrity.
func _execute_repair_logic():
	progress_bar.hide()
	if current_file.is_virus:
		_apply_repair_result("SUCCESS")
		return
	
	# Get the current file integrity (the range is 0.0 to 100.0).
	var current_integrity = current_file.integrity
	var roll = randf() * 100.0 # Generate a random value from 0 to 100.
	
	var status = ""
	
	if current_integrity < 30.0:
		# 0-30: Fail is most likely (80% fail, 15% partial, 5% success).
		if roll < 80.0:
			status = "FAILED"
		elif roll < 95.0:
			status = "PARTIAL"
		else:
			status = "SUCCESS"
			
	elif current_integrity <= 60.0:
		# 30-60: Partial repair is most likely (70% partial, 15% fail, 15% success).
		if roll < 70.0:
			status = "PARTIAL"
		elif roll < 85.0:
			status = "FAILED"
		else:
			status = "SUCCESS"
			
	else:
		# 60-100: Success is most likely (80% success, 15% partial, 5% fail).
		if roll < 80.0:
			status = "SUCCESS"
		elif roll < 95.0:
			status = "PARTIAL"
		else:
			status = "FAILED"
			
	# Update the file values and dialog based on the result.
	_apply_repair_result(status)

# 3. Show the repair result and apply the value changes.
func _apply_repair_result(status: String):
	result_icon.show()
	
	match status:
		"SUCCESS":
			title_label.text = "Repair - Completed"
			message_label.text = "Successfully Repaired.\nAll system integrity checks passed."
			result_icon.texture = icon_success
			current_file.integrity = 100.0 # Restore integrity to 100%.
			current_file.integrity_initialized = true
			current_file.pending_integrity_loss = 0.0
			current_file.is_corrupted = false
			
		"PARTIAL":
			title_label.text = "Repair - Warning"
			message_label.text = "Partially Repaired.\nSome damaged sectors could not be fully recovered."
			result_icon.texture = icon_partial
			
		"FAILED":
			title_label.text = "Repair - Critical Error"
			message_label.text = "Repair Failed.\nFile corruption exceeds maximum recoverable threshold."
			result_icon.texture = icon_failed
			current_file.apply_corruption(10.0)
			
	# Replace the action buttons with a single OK button.
	no_button.text = "Close"
	no_button.show()
	
	emit_signal("repair_finished", current_file, status)
