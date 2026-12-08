extends Control

signal blizzard_restart_login_completed

## After the storm outage, the player logs back in with one of these amounts of
## shift left (picked at random): the outage skipped most of the day in game time.
const BLIZZARD_RESTART_SHIFT_CHOICES: Array[float] = [30.0, 45.0]

const LOADING_LOGO = preload("res://assets/final/startingscreen/loading_logo.png")
const LOADING_BLANK = preload("res://assets/final/startingscreen/loading_blank.png")
const LOADING_FILLER = preload("res://assets/final/startingscreen/loading_filler.png")
const STARTING_SCREEN = preload("res://assets/final/startingscreen/STARTING SCREEN.png")
const TRANSITION_BACKGROUND = preload("res://assets/final/startingscreen/Daytransition_03_bg.png")
const TRANSITION_LOGIN = preload("res://assets/final/startingscreen/Daytransition_03_button_login.png")
const TRANSITION_QUIT = preload("res://assets/final/startingscreen/Daytransition_03_button_quit.png")
const SHIFT_ENDED_BACKGROUND = preload("res://assets/final/notification/ShiftEnded.png")
const SHIFT_ENDED_BUTTON = preload("res://assets/final/notification/ShiftEnded_button.png")
const DEMO_ENDED_BACKGROUND = preload("res://assets/final/notification/DemoEnded.png")
const DEMO_ENDED_BUTTON = preload("res://assets/final/notification/DemoEnded_button.png")

var black_screen: ColorRect
var loading_layer: Control
var loading_logo: TextureRect
var loading_track: TextureRect
var filler_clip: Control
var loading_filler: TextureRect
var start_page: Control
var transition_page: Control
var start_game_button: Button
var start_quit_button: Button
var transition_login_button: TextureButton
var transition_quit_button: TextureButton
var shift_ended_layer: Control
var shift_ended_panel: Control
var shift_ended_background: TextureRect
var shift_ended_button: TextureButton
var restart_placeholder_layer: Control
var track_size := Vector2.ZERO
var loading_progress := 0.0
var startup_sound: AudioStreamPlayer
var is_blizzard_restart_flow: bool = false

func _ready():
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	GameCalendar.pause_timer()
	if not GameCalendar.day_transition_started.is_connected(_on_day_transition_started):
		GameCalendar.day_transition_started.connect(_on_day_transition_started)
	if not GameCalendar.shift_ended.is_connected(_on_shift_ended):
		GameCalendar.shift_ended.connect(_on_shift_ended)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_layout_loading()
	_run_loading_sequence(false)

func _build_interface():
	black_screen = ColorRect.new()
	black_screen.color = Color.BLACK
	black_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(black_screen)
	add_child(black_screen)

	loading_layer = Control.new()
	loading_layer.visible = false
	_fill(loading_layer)
	add_child(loading_layer)
	var loading_background = ColorRect.new()
	loading_background.color = Color.BLACK
	loading_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(loading_background)
	loading_layer.add_child(loading_background)

	loading_logo = _texture_rect(LOADING_LOGO)
	loading_layer.add_child(loading_logo)
	loading_track = _texture_rect(LOADING_BLANK)
	loading_layer.add_child(loading_track)
	filler_clip = Control.new()
	filler_clip.clip_contents = true
	filler_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_layer.add_child(filler_clip)
	loading_filler = _texture_rect(LOADING_FILLER)
	filler_clip.add_child(loading_filler)

	start_page = Control.new()
	start_page.visible = false
	_fill(start_page)
	add_child(start_page)
	var start_background = _texture_rect(STARTING_SCREEN)
	start_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(start_background)
	start_page.add_child(start_background)
	start_game_button = _transparent_button()
	_set_anchors(start_game_button, 0.39, 0.505, 0.61, 0.58)
	start_game_button.pressed.connect(_on_start_game_pressed)
	start_page.add_child(start_game_button)
	start_quit_button = _transparent_button()
	_set_anchors(start_quit_button, 0.46, 0.81, 0.54, 0.95)
	start_quit_button.pressed.connect(_quit_game)
	start_page.add_child(start_quit_button)

	transition_page = Control.new()
	transition_page.visible = false
	_fill(transition_page)
	add_child(transition_page)
	var transition_bg = _texture_rect(TRANSITION_BACKGROUND)
	transition_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(transition_bg)
	transition_page.add_child(transition_bg)
	transition_login_button = _texture_button(TRANSITION_LOGIN)
	_set_anchors(transition_login_button, 0.39, 0.515, 0.61, 0.58)
	transition_login_button.pressed.connect(_on_transition_login_pressed)
	transition_page.add_child(transition_login_button)
	transition_quit_button = _texture_button(TRANSITION_QUIT)
	# Match the quit artwork's size relative to the day-transition background.
	_set_anchors(transition_quit_button, 0.48795, 0.8441, 0.51205, 0.9259)
	transition_quit_button.pressed.connect(_quit_game)
	transition_page.add_child(transition_quit_button)

	shift_ended_layer = Control.new()
	shift_ended_layer.visible = false
	shift_ended_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(shift_ended_layer)
	add_child(shift_ended_layer)
	var shift_overlay = ColorRect.new()
	shift_overlay.color = Color(0.298, 0.298, 0.357, 0.35)
	shift_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(shift_overlay)
	shift_ended_layer.add_child(shift_overlay)
	shift_ended_panel = Control.new()
	shift_ended_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shift_ended_layer.add_child(shift_ended_panel)
	shift_ended_background = _texture_rect(SHIFT_ENDED_BACKGROUND)
	shift_ended_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(shift_ended_background)
	shift_ended_panel.add_child(shift_ended_background)
	shift_ended_button = _texture_button(SHIFT_ENDED_BUTTON)
	shift_ended_button.pressed.connect(_on_shift_ended_logout_pressed)
	shift_ended_panel.add_child(shift_ended_button)
	_layout_shift_ended()

	restart_placeholder_layer = Control.new()
	restart_placeholder_layer.name = "RestartAnimationPlaceholder"
	restart_placeholder_layer.visible = false
	restart_placeholder_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill(restart_placeholder_layer)
	add_child(restart_placeholder_layer)
	var restart_background := ColorRect.new()
	restart_background.color = Color.BLACK
	restart_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill(restart_background)
	restart_placeholder_layer.add_child(restart_background)
	var restart_center := CenterContainer.new()
	_fill(restart_center)
	restart_placeholder_layer.add_child(restart_center)
	var restart_placeholder_label := Label.new()
	restart_placeholder_label.text = "placeholder: restart screen animation"
	restart_placeholder_label.add_theme_font_size_override("font_size", 24)
	restart_placeholder_label.add_theme_color_override("font_color", Color.WHITE)
	restart_center.add_child(restart_placeholder_label)

func _run_loading_sequence(is_day_transition: bool):
	start_page.hide()
	transition_page.hide()
	loading_layer.hide()
	shift_ended_layer.hide()
	black_screen.show()
	await get_tree().create_timer(1.5).timeout
	black_screen.hide()
	loading_layer.show()
	_play_startup_sound()
	loading_progress = 0.0
	_layout_loading()
	var tween = create_tween()
	tween.tween_method(_set_loading_progress, 0.0, 1.0, 2.0)
	await tween.finished
	loading_layer.hide()
	if is_day_transition:
		transition_page.show()
	else:
		start_page.show()

## Startup chime, played when the loading screen (logo + progress bar) appears.
func _play_startup_sound() -> void:
	if startup_sound == null:
		startup_sound = AudioStreamPlayer.new()
		startup_sound.stream = load("res://assets/audio/sfx/starting_screen.mp3")
		startup_sound.pitch_scale = 0.94   # slightly lower
		add_child(startup_sound)
	startup_sound.stop()
	startup_sound.play()

func _set_loading_progress(progress: float):
	loading_progress = progress
	filler_clip.size.x = track_size.x * loading_progress

func _layout_loading():
	var viewport_size = get_viewport_rect().size
	var reference_scale = minf(viewport_size.x / 958.0, viewport_size.y / 538.0)
	var logo_size = 84.0 * reference_scale
	loading_logo.size = Vector2.ONE * logo_size
	loading_logo.position = Vector2((viewport_size.x - logo_size) * 0.5, viewport_size.y * 0.43 - logo_size * 0.5)
	track_size = Vector2(354.0, 9.0) * reference_scale
	var track_position = Vector2((viewport_size.x - track_size.x) * 0.5, viewport_size.y * 0.63 - track_size.y * 0.5)
	loading_track.position = track_position
	loading_track.size = track_size
	filler_clip.position = track_position
	filler_clip.size = Vector2(track_size.x * loading_progress, track_size.y)
	loading_filler.position = Vector2.ZERO
	loading_filler.size = track_size

func _on_viewport_size_changed():
	_layout_loading()
	_layout_shift_ended()

## Close every window and put the desk back to its default state.
func reset_workstation():
	var scene := get_tree().current_scene
	if scene == null:
		return
	VerificationTooltip.hide_tooltip()
	var workspace = scene.get_node_or_null("RootLayout/MainLayout/MidPanel/ArchiveWorkspace")
	if workspace and workspace.has_method("reset_workspace"):
		workspace.reset_workspace()
	var network = scene.get_node_or_null("RootLayout/MainLayout/RightPanel/StorageNetworkPanel")
	if network and network.has_method("reset_to_default"):
		network.reset_to_default()
	var manage_screen = scene.get_node_or_null("ManageStorageScreen")
	if manage_screen and manage_screen.has_method("force_close"):
		manage_screen.force_close()
	var bottom_bar = scene.get_node_or_null("BottomBar")
	if bottom_bar and bottom_bar.has_method("close_all_widgets"):
		bottom_bar.close_all_widgets(true)

func _on_day_transition_started(_new_day: int):
	reset_workstation()
	show()
	move_to_front()
	_run_loading_sequence(true)

func begin_blizzard_restart_flow() -> void:
	if is_blizzard_restart_flow:
		return
	is_blizzard_restart_flow = true
	# Damage whatever was in progress before the windows get closed.
	GameCalendar.power_outage.emit()
	GameCalendar.pause_timer()
	reset_workstation()
	restart_placeholder_layer.hide()
	show()
	move_to_front()
	# Same black screen -> loading -> login sequence as the day transition.
	await _run_loading_sequence(true)

func _on_shift_ended():
	# Ending the shift takes priority: cancel any running action, scan or drag and
	# close every window before the Shift Ended screen appears.
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	reset_workstation()
	start_page.hide()
	transition_page.hide()
	loading_layer.hide()
	black_screen.hide()
	var is_demo_ended = GameCalendar.current_day >= 6
	shift_ended_background.texture = DEMO_ENDED_BACKGROUND if is_demo_ended else SHIFT_ENDED_BACKGROUND
	shift_ended_button.texture_normal = DEMO_ENDED_BUTTON if is_demo_ended else SHIFT_ENDED_BUTTON
	shift_ended_button.texture_hover = shift_ended_button.texture_normal
	shift_ended_button.texture_pressed = shift_ended_button.texture_normal
	show()
	move_to_front()
	_layout_shift_ended()
	shift_ended_layer.show()

func _on_shift_ended_logout_pressed():
	shift_ended_layer.hide()
	if GameCalendar.current_day >= 6:
		get_tree().quit()
		return
	GameCalendar.advance_to_next_day()

func _layout_shift_ended():
	if not is_instance_valid(shift_ended_panel):
		return
	var viewport_size = get_viewport_rect().size
	var reference_scale = minf(viewport_size.x / 958.0, viewport_size.y / 538.0)
	shift_ended_panel.size = Vector2(217.0, 149.8) * reference_scale
	shift_ended_panel.position = (viewport_size - shift_ended_panel.size) * 0.5
	_set_anchors(shift_ended_button, 0.08, 0.73, 0.92, 0.92)

func _on_start_game_pressed():
	hide()
	GameCalendar.resume_timer()

func _on_transition_login_pressed():
	hide()
	if restart_placeholder_layer and is_blizzard_restart_flow:
		is_blizzard_restart_flow = false
		GameCalendar.set_time_left(BLIZZARD_RESTART_SHIFT_CHOICES.pick_random())
		GameCalendar.resume_timer()
		blizzard_restart_login_completed.emit()
	else:
		GameCalendar.day_transition_finished.emit()

func _quit_game():
	get_tree().quit()

func _texture_rect(texture: Texture2D) -> TextureRect:
	var result = TextureRect.new()
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_SCALE
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

func _texture_button(texture: Texture2D) -> TextureButton:
	var result = TextureButton.new()
	result.texture_normal = texture
	result.texture_hover = texture
	result.texture_pressed = texture
	result.ignore_texture_size = true
	result.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return result

func _transparent_button() -> Button:
	var result = Button.new()
	result.flat = true
	result.text = ""
	result.focus_mode = Control.FOCUS_NONE
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style_name in ["normal", "hover", "pressed", "focus"]:
		result.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	return result

func _set_anchors(control: Control, left: float, top: float, right: float, bottom: float):
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0

func _fill(control: Control):
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
