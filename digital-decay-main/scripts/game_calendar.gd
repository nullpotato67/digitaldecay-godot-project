extends Node

# --- Signals ---
# Emitted each second with the remaining and total time.
## The storm cuts the power (computer outage). Anything in progress is damaged.
signal power_outage
signal time_updated(time_left: float, total_time: float)
# Emitted when the day advances with the total day, week, and weekday.
signal day_changed(current_day: int, current_week: int, day_in_week: int)
signal day_transition_started(current_day: int)
signal day_transition_finished
signal shift_ended
signal extreme_weather_rain_started(event_day: int)
signal extreme_weather_rain_ended(event_day: int)
# Emitted when the weekly cycle is settled.
signal week_ended(completed_week: int)

# --- Time and calendar settings ---
const DAY_DURATION_SECONDS: float = 300.0  # Five minutes.
const DAYS_PER_WEEK: int = 5                 # Five workdays per week.

var current_day: int = 1         # Total elapsed day (Day 1, Day 2, ...).
var current_week: int = 1        # Current week number.
var day_in_week: int = 1         # Weekday number (1 to 5).
var time_left: float = DAY_DURATION_SECONDS
var time_scale: float = 1.0

var is_timer_running: bool = false
var is_debug_time_paused: bool = false
var is_day_transition_active: bool = false
var is_shift_ended: bool = false
var is_advancing_day: bool = false
var is_extreme_weather_rain_active: bool = false
var extreme_weather_rain_day: int = -1

## Explicit event port. This is intentionally never called by normal game flow.
func trigger_extreme_weather_rain() -> void:
	if is_extreme_weather_rain_active:
		return
	is_extreme_weather_rain_active = true
	extreme_weather_rain_day = current_day
	extreme_weather_rain_started.emit(current_day)

func is_storage_unavailable_due_to_weather(storage_id: String) -> bool:
	if not is_extreme_weather_rain_active or extreme_weather_rain_day != current_day:
		return false
	return storage_id.to_lower() in ["cloud", "cloud_storage", "local", "local_server"]

func _ready():
	start_day_timer()

func _process(delta: float):
	if not is_timer_running:
		return
		
	time_left = maxf(0.0, time_left - delta * time_scale)
	
	# Emit the remaining time each frame for smooth UI countdown updates.
	emit_signal("time_updated", time_left, DAY_DURATION_SECONDS)
	
	# Advance the day when the five-minute countdown ends.
	if time_left <= 0.0 and not is_shift_ended:
		is_shift_ended = true
		pause_timer()
		shift_ended.emit()

## Start or reset the current day's countdown.
func start_day_timer():
	time_left = DAY_DURATION_SECONDS
	is_shift_ended = false
	is_timer_running = not is_debug_time_paused and not is_day_transition_active

## Pause the countdown, such as when opening a pause menu or settling the day.
func pause_timer():
	is_timer_running = false

func resume_timer():
	if not is_debug_time_paused and not is_day_transition_active:
		is_timer_running = true

func set_debug_time_paused(paused: bool):
	is_debug_time_paused = paused
	if paused:
		pause_timer()
	elif not is_day_transition_active:
		resume_timer()

func set_time_scale(scale: float):
	time_scale = clampf(scale, 0.1, 20.0)

## Set how many seconds of the shift remain (e.g. 30 s after the storm outage).
func set_time_left(seconds: float) -> void:
	time_left = clampf(seconds, 0.0, DAY_DURATION_SECONDS)
	is_shift_ended = false
	time_updated.emit(time_left, DAY_DURATION_SECONDS)

func set_time_to_4_50_pm():
	# The workday runs from 9 AM to 5 PM; 4:50 PM leaves 10 of 480 minutes.
	time_left = DAY_DURATION_SECONDS * (10.0 / 480.0)
	is_shift_ended = false
	time_updated.emit(time_left, DAY_DURATION_SECONDS)

## Advance to the next day when time runs out or a debug control is used.
func advance_to_next_day():
	if is_advancing_day or is_day_transition_active:
		return
	is_advancing_day = true
	FileManager.apply_daily_file_decay()
	pause_timer()
	
	# 1. Generate the end-of-day report.
	var _eod = FileManager.generate_end_of_day_report(current_day)
	print("--- End of Day %d Summary Generated ---" % current_day)
	
	# 2. Check whether the week should be settled.
	if day_in_week >= DAYS_PER_WEEK:
		_handle_end_of_week()
		day_in_week = 1
		current_week += 1
	else:
		day_in_week += 1
		
	current_day += 1
	if is_extreme_weather_rain_active:
		var ended_event_day := extreme_weather_rain_day
		is_extreme_weather_rain_active = false
		extreme_weather_rain_day = -1
		extreme_weather_rain_ended.emit(ended_event_day)
	
	# 3. Ask FileManager to generate six files for the new day.
	FileManager.generate_daily_files(6, current_day)
	
	# 4. Emit the day-changed signal.
	emit_signal("day_changed", current_day, current_week, day_in_week)
	print(">>> Advanced to Day %d (Week %d, Day %d) <<<" % [current_day, current_week, day_in_week])
	
	# Hold the new day's clock until the transition screen is dismissed.
	is_day_transition_active = true
	emit_signal("day_transition_started", current_day)
	await day_transition_finished

	# 5. Start the next day's countdown.
	is_day_transition_active = false
	is_advancing_day = false
	start_day_timer()

## Handle the end-of-week archive.
func _handle_end_of_week():
	var _eow = FileManager.generate_end_of_week_report(current_week, current_day)
	FileManager.archive_weekly_files()
	emit_signal("week_ended", current_week)
	print("=== End of Week %d Archived ===" % current_week)
