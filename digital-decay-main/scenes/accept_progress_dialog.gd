class_name ActionProgressDialog
extends Control

signal action_completed(task_id: String)
signal action_cancelled(task_id: String)

# UI node references.
@onready var panel_container: PanelContainer = $PanelContainer
@onready var title_bar: Control = $PanelContainer/VBoxContainer/TitleBar
@onready var title_label: Label = $PanelContainer/VBoxContainer/TitleBar/TitleLabel
@onready var dialog_label: Label = $PanelContainer/VBoxContainer/DialogLabel
@onready var virus_warning_row: Control = $PanelContainer/VBoxContainer/VirusWarningRow
@onready var progress_bar: ProgressBar = $PanelContainer/VBoxContainer/ProgressBar
@onready var confirm_button: Button = $PanelContainer/VBoxContainer/ConfirmButton
@onready var close_button: Button = $PanelContainer/VBoxContainer/TitleBar/CloseButton

var current_task_id: String = ""
var current_tween: Tween = null
var is_running: bool = false

# --- Window drag state ---
var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO

func _ready():
	hide() # Hidden by default.
	
	# Connect the X close button.
	if close_button:
		close_button.pressed.connect(_on_close_pressed)
		
	# Connect the OK confirmation button.
	if confirm_button:
		confirm_button.pressed.connect(_on_confirm_pressed)
		
	# Connect mouse-drag input on the title bar.
	if title_bar:
		title_bar.gui_input.connect(_on_title_bar_gui_input)

# --- Title bar drag handling ---

func _on_title_bar_gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				is_dragging = true
				# Store the mouse offset from the PanelContainer's top-left corner.
				drag_offset = panel_container.global_position - get_global_mouse_position()
			else:
				is_dragging = false

	elif event is InputEventMouseMotion and is_dragging:
		# Move the PanelContainer while leaving the full-screen ColorRect in place.
		panel_container.global_position = get_global_mouse_position() + drag_offset

# --- Task startup and processing ---

## duration_seconds < 0 falls back to a size-based estimate.
func start_task(task_id: String, title_text: String, start_msg: String, file_size_bytes: int, on_complete_callback: Callable, duration_seconds: float = -1.0):
	current_task_id = task_id
	is_running = true
	virus_warning_row.hide()
	
	title_label.text = title_text
	dialog_label.text = start_msg
	
	var size_mb = file_size_bytes / (1024.0 * 1024.0)
	var duration = duration_seconds if duration_seconds > 0.0 else clampf(0.5 + size_mb * 0.05, 0.5, 3.0)
	
	progress_bar.value = 0.0
	progress_bar.show()
	confirm_button.hide() # Hide the confirmation button while loading.
	
	show()
	_center_container() # Center the dialog each time it opens.
	
	if current_tween and current_tween.is_running():
		current_tween.kill()
		
	current_tween = create_tween()
	current_tween.tween_property(progress_bar, "value", 100.0, duration)
	
	current_tween.finished.connect(func():
		is_running = false
		progress_bar.hide()
		confirm_button.show() # Show the OK button when loading finishes.
		
		# Update the data and display the result in the dialog.
		if on_complete_callback.is_valid():
			dialog_label.text = on_complete_callback.call()
			
		emit_signal("action_completed", current_task_id)
	)

func set_virus_warning(visible_value: bool) -> void:
	virus_warning_row.visible = visible_value

func cancel_current_task() -> void:
	if not is_running:
		return
	is_running = false
	if current_tween and current_tween.is_running():
		current_tween.kill()
	progress_bar.hide()
	confirm_button.hide()
	hide()
	action_cancelled.emit(current_task_id)

# Center the PanelContainer dialog.
func _center_container():
	if panel_container:
		panel_container.anchor_left = 0.5
		panel_container.anchor_top = 0.5
		panel_container.anchor_right = 0.5
		panel_container.anchor_bottom = 0.5
		panel_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel_container.grow_vertical = Control.GROW_DIRECTION_BOTH

func _on_close_pressed():
	if is_running:
		cancel_current_task()
	hide()

func _on_confirm_pressed():
	hide()
