extends Node

# Signals: Triggered when the pending files list is updated
signal pending_files_updated(files: Array[FileItem])
# Signals: Triggered when a file is successfully stored/archived
signal file_stored(file: FileItem, location_id: String)
signal file_moved(file: FileItem, previous_location_id: String, new_location_id: String)
signal file_deleted(file: FileItem)
signal backup_created(original_file: FileItem, backup_copy: FileItem, location_id: String)

# Daily pending files (6 per day)
var pending_files: Array[FileItem] = []

# Global registered system database (stores every file generated in the game)
var registered_files: Array[FileItem] = []

# Weekly database (stores files archived by the player, archived once a week)
var weekly_library: Array[FileItem] = []

# Past historical archives
var archived_history: Array[FileItem] = []

# Files the player deleted this week (counted in the weekly report).
var weekly_deleted_count: int = 0
# Latest weekly report values, shown in the "Weekly Report" email.
var last_weekly_report: Dictionary = {}

# Sample file names and types for simulation
const SAMPLE_FILES = [
	{"name": "research_paper_1998", "type": "pdf", "subject": "Science/Technology", "min_mb": 10, "max_mb": 50},
	{"name": "Rainfall_Recording_2306", "type": "mp3", "subject": "Audio Recording", "min_mb": 1, "max_mb": 10},
	{"name": "newsbroadcast_20050721", "type": "mov", "subject": "News/Media", "min_mb": 500, "max_mb": 2048},
	{"name": "Parliament_record_205", "type": "zip", "subject": "Government Records", "min_mb": 15, "max_mb": 100},
	{"name": "cityscape_photo_2010", "type": "jpg", "subject": "Photography", "min_mb": 2, "max_mb": 8},
	{"name": "financial_audit_v2", "type": "pdf", "subject": "Finance", "min_mb": 5, "max_mb": 20},
	{"name": "system_log_archive", "type": "log", "subject": "System Record", "min_mb": 1, "max_mb": 5},
	{"name": "satellite_image_raw", "type": "png", "subject": "Science/Technology", "min_mb": 100, "max_mb": 800}
]

const ICON_DOCUMENT = preload("res://assets/final/file_document.png")
const ICON_MUSIC = preload("res://assets/final/file_music.png")
const ICON_PDF = preload("res://assets/final/file_pdf.png")
const ICON_PICTURE = preload("res://assets/final/file_picture.png")
const ICON_VIDEO = preload("res://assets/final/file_video.png")
const ICON_ZIP = preload("res://assets/final/file_zip.png")

func _get_file_icon(file_type: String) -> Texture2D:
	match file_type:
		"mp3":
			return ICON_MUSIC
		"pdf":
			return ICON_PDF
		"jpg", "png":
			return ICON_PICTURE
		"mov":
			return ICON_VIDEO
		"zip":
			return ICON_ZIP
		"log":
			return ICON_DOCUMENT
	return ICON_DOCUMENT

func _ready():
	# Generate Day 1 data on startup for testing (6 files)
	generate_daily_files(6, 1)

## Called daily: Generates N new files linked to current_day
func generate_daily_files(count: int = 6, current_day: int = 1):
	var virus_file_index: int = randi_range(0, count - 1) if current_day == 4 and count > 0 else -1
	for i in range(count):
		var sample = SAMPLE_FILES.pick_random()
		var file = FileItem.new()
		file.id = "file_" + str(Time.get_ticks_msec()) + "_" + str(i)
		file.title = sample["name"] + "." + sample["type"]
		file.file_type = sample["type"]
		file.subject = sample["subject"]
		file.icon_texture = _get_file_icon(file.file_type)
		
		# Randomly generate MB size and convert to bytes
		var size_mb = randf_range(sample["min_mb"], sample["max_mb"])
		file.size_in_bytes = int(size_mb * 1024 * 1024)
		
		# Generate random creation date (e.g., 06/17/2008)
		var month = randi_range(1, 12)
		var day = randi_range(1, 28)
		var year = randi_range(1998, 2024)
		file.created_date = "%02d/%02d/%d" % [month, day, year]
		
		# Link with current game calendar day
		file.day_received = current_day
		file.is_virus = i == virus_file_index
		
		# Content description associated with file name
		file.content_description = "Archive system record regarding " + sample["name"] + "."
		
		# Register file in global system registry and pending queue
		registered_files.append(file)
		pending_files.append(file)
		
	# Emit signal to notify UI refresh
	emit_signal("pending_files_updated", pending_files)
	
## Apply daily natural degradation to every registered file.
func apply_daily_file_decay():
	for file in registered_files:
		file.update_daily_decay()

## Scan the files currently stored in drives and return the issues found.
func run_full_storage_scan(files_to_scan: Array[FileItem], current_day: int) -> Dictionary:
	var results = {"files": files_to_scan.size(), "corrupted": 0, "outdated": 0, "malicious": 0}
	for file in files_to_scan:
		if not file.is_verified:
			file.initialize_verification(current_day)
		else:
			file.last_verified_day = current_day
		file.record_verification_snapshot(current_day)
		if file.is_corrupted or file.integrity < 75.0:
			results["corrupted"] += 1
		if file.format_status == "Outdated":
			results["outdated"] += 1
		if file.is_malicious:
			results["malicious"] += 1
	return results

## Generate End of Day Report
func generate_end_of_day_report(current_day: int) -> FileItem:
	var report = FileItem.new()
	report.id = "report_eod_" + str(current_day)
	report.title = "EOD_Report_Day_%d.log" % current_day
	report.file_type = "log"
	report.subject = "System Report"
	report.icon_texture = _get_file_icon(report.file_type)
	report.size_in_bytes = randi_range(1024, 50000)
	report.created_date = Time.get_date_string_from_system()
	report.day_received = current_day
	report.content_description = "Automated daily summary report generated at the end of Day %d." % current_day
	
	registered_files.append(report)
	return report

## Generate End of Week Report
func generate_end_of_week_report(current_week: int, current_day: int) -> FileItem:
	var report = FileItem.new()
	report.id = "report_eow_" + str(current_week)
	report.title = "EOW_Summary_Week_%d.log" % current_week
	report.file_type = "log"
	report.subject = "System Report"
	report.icon_texture = _get_file_icon(report.file_type)
	report.size_in_bytes = randi_range(50000, 500000)
	report.created_date = Time.get_date_string_from_system()
	report.day_received = current_day
	report.content_description = "Weekly overview report for Week %d." % current_week
	
	registered_files.append(report)
	return report

## Called when the player confirms storing a file on a drive.
func store_file(file: FileItem, storage_id: String) -> bool:
	if file == null or GameCalendar.is_storage_unavailable_due_to_weather(storage_id) or GameCalendar.is_storage_unavailable_due_to_weather(file.stored_location):
		return false
	var previous_location = file.stored_location

	# 1. Record the storage location.
	file.stored_location = storage_id
	
	# 2. Remove the file from incoming items and add it to this week's archive.
	if pending_files.has(file):
		pending_files.erase(file)
		
	if not weekly_library.has(file):
		weekly_library.append(file)
	
	# 3. Notify the UI. Move an already-stored file from its old drive to the new one.
	if not previous_location.is_empty() and previous_location != storage_id:
		emit_signal("file_moved", file, previous_location, storage_id)
	else:
		emit_signal("file_stored", file, storage_id)
	emit_signal("pending_files_updated", pending_files)
	
	print("[FileManager] File stored successfully: ", storage_id, " | Filename: ", file.title)
	return true

## Update incoming files when a new file enters the workspace; return any unstored file.
func replace_workspace_file(previous_file: FileItem, new_file: FileItem):
	var files_changed = false

	if pending_files.has(new_file):
		pending_files.erase(new_file)
		files_changed = true

	if previous_file != null and previous_file != new_file:
		var previous_file_is_returnable = (
			registered_files.has(previous_file)
			and previous_file.stored_location.is_empty()
			and not pending_files.has(previous_file)
		)
		if previous_file_is_returnable:
			pending_files.append(previous_file)
			files_changed = true

	if files_changed:
		emit_signal("pending_files_updated", pending_files)

## Permanently remove a file from all game-managed collections.
func delete_file(file: FileItem) -> bool:
	if file == null or not registered_files.has(file):
		return false

	pending_files.erase(file)
	registered_files.erase(file)
	weekly_library.erase(file)
	archived_history.erase(file)
	if not file.family_id.is_empty():
		_refresh_family_backup_count(file.family_id)
	weekly_deleted_count += 1

	emit_signal("pending_files_updated", pending_files)
	emit_signal("file_deleted", file)
	print("[FileManager] File permanently deleted: ", file.title)
	return true

## Create an independent stored copy without moving the original file.
func create_backup(file: FileItem, storage_id: String) -> bool:
	if file == null or GameCalendar.is_storage_unavailable_due_to_weather(storage_id) or GameCalendar.is_storage_unavailable_due_to_weather(file.stored_location):
		return false
	if file == null or not registered_files.has(file):
		return false

	var backup_copy := file.duplicate(true) as FileItem
	if backup_copy == null:
		return false

	# Name copies after the file they were made from:
	# file.png -> file_01.png, file_02.png; a backup of file_01.png -> file_01_01.png
	if file.family_id.is_empty():
		file.family_id = file.id
	file.backup_name_counter += 1
	var backup_suffix = "_%02d" % file.backup_name_counter
	backup_copy.id = file.id + backup_suffix
	var extension_separator = file.title.rfind(".")
	if extension_separator > 0:
		backup_copy.title = file.title.substr(0, extension_separator) + backup_suffix + file.title.substr(extension_separator)
	else:
		backup_copy.title = file.title + backup_suffix
	backup_copy.family_id = file.family_id
	backup_copy.backup_name_counter = 0
	backup_copy.stored_location = storage_id
	backup_copy.is_virus_revealed = false
	registered_files.append(backup_copy)
	_refresh_family_backup_count(file.family_id)

	emit_signal("backup_created", file, backup_copy, storage_id)
	print("[FileManager] Backup created: ", backup_copy.title, " | Drive: ", storage_id)
	return true
	
## Archive cleanup called at the end of the week
func archive_weekly_files():
	_build_weekly_report()
	# Files still waiting in Incoming Files were never archived and are removed.
	for file in pending_files:
		registered_files.erase(file)
	pending_files.clear()
	weekly_deleted_count = 0
	emit_signal("pending_files_updated", pending_files)
	archived_history.append_array(weekly_library)
	weekly_library.clear()
	print("All files for this week have been packaged and moved to the historical archive!")

## Backups = how many copies of the original file currently exist
## (every file in the family except one). Shared by the original and all copies.
func _refresh_family_backup_count(family: String) -> void:
	var members: Array[FileItem] = []
	for registered in registered_files:
		if registered.family_id == family:
			members.append(registered)
	for member in members:
		member.backups = maxi(members.size() - 1, 0)

const STORAGE_DISPLAY_NAMES := {
	"internal": "Internal Drive",
	"external": "External Drive",
	"cloud": "Cloud Storage",
	"local": "Local Server",
	"usb": "USB",
}

## Summarize this week's work for the Weekly Report email.
func _build_weekly_report() -> void:
	var subject_counts := {}
	var storage_counts := {}
	var archived_count := 0
	for file in weekly_library:
		if not registered_files.has(file) or file.stored_location.is_empty():
			continue
		archived_count += 1
		var subject := file.subject if not file.subject.is_empty() else file.file_type.capitalize()
		subject_counts[subject] = int(subject_counts.get(subject, 0)) + 1
		storage_counts[file.stored_location] = int(storage_counts.get(file.stored_location, 0)) + 1
	var most_used_id := _most_common_key(storage_counts)
	last_weekly_report = {
		"archived": archived_count,
		"discarded": weekly_deleted_count + pending_files.size(),
		"subject": _most_common_key(subject_counts) if not subject_counts.is_empty() else "None",
		"storage": STORAGE_DISPLAY_NAMES.get(most_used_id, "None"),
	}

func _most_common_key(counts: Dictionary) -> String:
	var best_key := ""
	var best_count := -1
	for key in counts:
		if int(counts[key]) > best_count:
			best_count = int(counts[key])
			best_key = str(key)
	return best_key
