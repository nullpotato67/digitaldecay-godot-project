extends Node

const EMAIL_04_NUMBER: int = 4
const EMAIL_05_NUMBER: int = 5
const EMAIL_06_NUMBER: int = 6
const DAY_2_MAIL_DELAY_SECONDS: float = 60.0      # Antonio's storm email, 1 min into Day 2
const DAY_4_MAIL_DELAY_SECONDS: float = 2.0
const CIRCUIT_FAILURE_DELAY_SECONDS: float = 30.0  # power outage 30 s after that email (storm days only)
const EMAIL_05_DELAY_AFTER_LOGIN_SECONDS: float = 2.0

var mail_popup
var start_screen
var rng := RandomNumberGenerator.new()
var day_2_schedule_pending: bool = false
var day_2_clock_started: bool = false
var day_4_schedule_pending: bool = false
var day_4_clock_started: bool = false
var blizzard_event_selected: bool = false
var email_04_received: bool = false
var email_06_received: bool = false
var circuit_failure_countdown: float = -1.0
var restart_flow_started: bool = false
var day_2_elapsed_seconds: float = 0.0
var day_4_elapsed_seconds: float = 0.0

func _ready() -> void:
	rng.randomize()
	var scene := get_tree().current_scene
	mail_popup = scene.get_node_or_null("MailPopup")
	start_screen = scene.get_node_or_null("StartScreenController")
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	if not GameCalendar.day_transition_finished.is_connected(_on_day_transition_finished):
		GameCalendar.day_transition_finished.connect(_on_day_transition_finished)

func _process(delta: float) -> void:
	if not GameCalendar.is_timer_running:
		return
	var game_delta := delta * GameCalendar.time_scale
	if day_4_schedule_pending and day_4_clock_started:
		day_4_elapsed_seconds += game_delta
		if day_4_elapsed_seconds >= DAY_4_MAIL_DELAY_SECONDS and not email_06_received:
			email_06_received = true
			day_4_schedule_pending = false
			if mail_popup and mail_popup.has_method("receive_email"):
				mail_popup.call("receive_email", EMAIL_06_NUMBER)
	if not day_2_schedule_pending or not day_2_clock_started:
		return
	
	if not email_04_received:
		day_2_elapsed_seconds += game_delta
		if day_2_elapsed_seconds >= DAY_2_MAIL_DELAY_SECONDS:
			email_04_received = true
			if mail_popup and mail_popup.has_method("receive_email"):
				mail_popup.call("receive_email", EMAIL_04_NUMBER)
			if blizzard_event_selected:
				circuit_failure_countdown = CIRCUIT_FAILURE_DELAY_SECONDS
			else:
				day_2_schedule_pending = false
		return
	if blizzard_event_selected and circuit_failure_countdown >= 0.0:
		circuit_failure_countdown -= game_delta
		if circuit_failure_countdown <= 0.0 and not restart_flow_started:
			restart_flow_started = true
			day_2_schedule_pending = false
			_begin_circuit_failure_sequence()

func _on_day_changed(new_day: int, _week: int, _day_in_week: int) -> void:
	day_2_schedule_pending = new_day == 2
	day_2_clock_started = false
	day_4_schedule_pending = new_day == 4
	day_4_clock_started = false
	day_2_elapsed_seconds = 0.0
	day_4_elapsed_seconds = 0.0
	email_04_received = false
	email_06_received = false
	circuit_failure_countdown = -1.0
	restart_flow_started = false
	if day_2_schedule_pending:
		blizzard_event_selected = rng.randf() < 0.4

func _on_day_transition_finished() -> void:
	if day_2_schedule_pending:
		day_2_clock_started = true
	if day_4_schedule_pending:
		day_4_clock_started = true

func _begin_circuit_failure_sequence() -> void:
	if start_screen == null or not start_screen.has_method("begin_blizzard_restart_flow"):
		push_error("Day 2 blizzard event could not find the restart flow controller.")
		return
	var login_signal := Signal(start_screen, "blizzard_restart_login_completed")
	start_screen.call("begin_blizzard_restart_flow")
	await login_signal
	await get_tree().create_timer(EMAIL_05_DELAY_AFTER_LOGIN_SECONDS).timeout
	if mail_popup and mail_popup.has_method("receive_email"):
		mail_popup.call("receive_email", EMAIL_05_NUMBER)
	GameCalendar.trigger_extreme_weather_rain()
