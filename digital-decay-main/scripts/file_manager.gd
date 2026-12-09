extends Node

# Signals: Triggered when the pending files list is updated
signal pending_files_updated(files: Array[FileItem])
# Signals: Triggered when a file is successfully stored/archived
signal file_stored(file: FileItem, location_id: String)
signal file_moved(file: FileItem, previous_location_id: String, new_location_id: String)
signal file_deleted(file: FileItem)
signal backup_created(original_file: FileItem, backup_copy: FileItem, location_id: String)
# A file's icon or verification info changed (cards refresh themselves).
signal file_display_changed(file: FileItem)

func notify_file_display_changed(file: FileItem) -> void:
	emit_signal("file_display_changed", file)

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
var weekly_backup_count: int = 0   # backups made this week (weekly report)
## Every original file handed out this week (the weekly report is built from these).
var week_received: Array[FileItem] = []
# Latest weekly report values, shown in the "Weekly Report" email.
var last_weekly_report: Dictionary = {}

# Catalog entries already handed out (each catalog file arrives only once).
var _used_catalog_indices: Array[int] = []

const VIRUS_ARRIVAL_DAY: int = 4  # first day the virus file can appear (IT Support warns about malware that day)
const VIRUS_FIRST_DAY_CHANCE: float = 0.7   # chance on Day 4
const VIRUS_DAILY_CHANCE: float = 0.5       # chance on each later day until it arrives

func _ready():
	# Generate Day 1 data on startup (6 files)
	generate_daily_files(6, 1)

## Called daily: hands out N new files from the file catalog (GameBalance.FILE_CATALOG).
## The virus file arrives on Day 4; all other files are picked at random.
func generate_daily_files(count: int = 6, current_day: int = 1):
	var picks: Array[int] = []
	# From Day 4 the virus file can show up: 70% on Day 4, then 50% each day until it has arrived.
	var virus_chance := VIRUS_FIRST_DAY_CHANCE if current_day == VIRUS_ARRIVAL_DAY else VIRUS_DAILY_CHANCE
	if current_day >= VIRUS_ARRIVAL_DAY and randf() < virus_chance:
		for index in range(GameBalance.FILE_CATALOG.size()):
			if GameBalance.FILE_CATALOG[index]["virus"] and not _used_catalog_indices.has(index):
				picks.append(index)
				break
	# Files with a fixed arrival day always come on that day.
	for index in range(GameBalance.FILE_CATALOG.size()):
		var fixed_entry: Dictionary = GameBalance.FILE_CATALOG[index]
		if int(fixed_entry.get("arrival_day", -1)) == current_day and not _used_catalog_indices.has(index) and not picks.has(index):
			picks.append(index)
	var available: Array[int] = []
	for index in range(GameBalance.FILE_CATALOG.size()):
		var entry: Dictionary = GameBalance.FILE_CATALOG[index]
		if entry["virus"] or entry.has("arrival_day") or _used_catalog_indices.has(index) or picks.has(index):
			continue
		available.append(index)
	available.shuffle()
	while picks.size() < count and not available.is_empty():
		picks.append(available.pop_back())
	picks.shuffle()

	for i in range(picks.size()):
		_used_catalog_indices.append(picks[i])
		var file := create_file_from_catalog(GameBalance.FILE_CATALOG[picks[i]], current_day, i)
		registered_files.append(file)
		pending_files.append(file)
		week_received.append(file)

	emit_signal("pending_files_updated", pending_files)

func create_file_from_catalog(entry: Dictionary, current_day: int, index: int = 0) -> FileItem:
	var file := FileItem.new()
	file.id = "file_%d_%d" % [Time.get_ticks_msec(), index]
	file.title = entry["name"]
	var kind: String = entry["icon"]
	file.icon_kind = "image" if kind == "img" else kind
	file.file_type = file.icon_kind
	file.subject = entry["subject"]
	file.size_mb = float(entry["size_mb"])
	file.size_in_bytes = int(file.size_mb * 1024.0 * 1024.0)
	file.created_date = entry["created"]
	file.content_description = entry["description"]
	file.is_virus = entry["virus"]
	file.format_supported = entry["format_supported"]
	file.day_received = current_day
	file.icon_texture = FileIcons.get_icon(file)
	# Starting integrity is hidden until the file is verified.
	file.integrity = GameBalance.roll_starting_integrity()
	file.integrity_initialized = true
	file._update_corruption_flag()
	return file

## Apply daily natural degradation to every registered file.
func apply_daily_file_decay():
	for file in registered_files:
		file.update_daily_decay()

## Scan the files currently stored in drives and return the issues found.
func run_full_storage_scan(files_to_scan: Array[FileItem], current_day: int) -> Dictionary:
	var results = {"files": files_to_scan.size(), "high": 0, "moderate": 0, "low": 0, "threats": 0}
	for file in files_to_scan:
		if not file.is_verified:
			file.initialize_verification(current_day)
		else:
			file.last_verified_day = current_day
		# A scan finds viruses just like Verify does.
		file.is_virus_revealed = file.is_virus
		file.record_verification_snapshot(current_day)
		file.icon_texture = FileIcons.get_icon(file)
		notify_file_display_changed(file)
		match file.snapshot_risk:
			GameBalance.RISK_HIGH:
				results["high"] += 1
			GameBalance.RISK_MODERATE:
				results["moderate"] += 1
			_:
				results["low"] += 1
		if file.snapshot_threat_detected:
			results["threats"] += 1
	return results

## Generate End of Day Report
func generate_end_of_day_report(current_day: int) -> FileItem:
	var report = FileItem.new()
	report.id = "report_eod_" + str(current_day)
	report.title = "EOD_Report_Day_%d.log" % current_day
	report.file_type = "log"
	report.subject = "System Report"
	report.icon_kind = "text"
	report.icon_texture = FileIcons.get_icon(report)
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
	report.icon_kind = "text"
	report.icon_texture = FileIcons.get_icon(report)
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

	weekly_backup_count += 1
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
	weekly_backup_count = 0
	emit_signal("pending_files_updated", pending_files)
	archived_history.append_array(weekly_library)
	weekly_library.clear()
	week_received.clear()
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

## Summarize this week's work for the Weekly Report email. Each file received
## this week counts once, together with all of its backup copies:
##   archived   - at least one stored copy with integrity above 0%
##   discarded  - deleted (every copy) or never stored (left in Incoming Files)
##   lost       - stored, but every stored copy decayed to 0%
##   integrity  - average over archived files, using each file's best copy
##   breaches   - malicious (virus) files that were archived
##   backups    - backup copies made this week
##   subject    - subject archived most often
##   storage    - drive holding the most of this week's copies (backups included)
func _build_weekly_report() -> void:
	var subject_counts := {}
	var storage_counts := {}
	var archived_count := 0
	var discarded_count := 0
	var lost_count := 0
	var breach_count := 0
	var integrity_total := 0.0
	for original in week_received:
		var family := original.family_id if not original.family_id.is_empty() else original.id
		var best_integrity := -1.0
		var has_stored_copy := false
		for copy in registered_files:
			var copy_family := copy.family_id if not copy.family_id.is_empty() else copy.id
			if copy_family != family or copy.stored_location.is_empty():
				continue
			has_stored_copy = true
			storage_counts[copy.stored_location] = int(storage_counts.get(copy.stored_location, 0)) + 1
			best_integrity = maxf(best_integrity, copy.integrity)
		if not has_stored_copy:
			discarded_count += 1
			continue
		if best_integrity <= 0.0:
			lost_count += 1
			continue
		archived_count += 1
		integrity_total += best_integrity
		if original.is_virus:
			breach_count += 1
		var subject := original.subject if not original.subject.is_empty() else original.file_type.capitalize()
		subject_counts[subject] = int(subject_counts.get(subject, 0)) + 1
	last_weekly_report = {
		"archived": archived_count,
		"discarded": discarded_count,
		"lost": lost_count,
		"integrity": ("%.0f%%" % (integrity_total / archived_count)) if archived_count > 0 else "—",
		"breaches": breach_count,
		"backups": weekly_backup_count,
		"subject": _most_common_key(subject_counts) if not subject_counts.is_empty() else "None",
		"storage": STORAGE_DISPLAY_NAMES.get(_most_common_key(storage_counts), "None"),
	}

func _most_common_key(counts: Dictionary) -> String:
	var best_key := ""
	var best_count := -1
	for key in counts:
		if int(counts[key]) > best_count:
			best_count = int(counts[key])
			best_key = str(key)
	return best_key
