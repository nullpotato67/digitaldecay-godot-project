class_name FileItem
extends Resource

## Core data structure for files

@export var id: String                  # Unique identifier, e.g., "file_001"
@export var title: String               # File name, e.g., "research_paper_1998.pdf"
@export var size_in_bytes: int          # File size in bytes (size_mb * 1024 * 1024, kept for older code)
@export var size_mb: float = 0.0        # File size in MB as listed in the file catalog (decimal: 1 GB = 1000 MB)
@export var icon_kind: String = "text"  # pdf, zip, text, image, sheet, video, audio (picks the icon set)
@export var file_type: String           # File category/type, e.g., "History", "Log", "Media"
@export var subject: String = ""        # Human-readable subject/category shown in the workspace
@export var content_description: String # File content summary or text preview
@export var icon_texture: Texture2D     # Icon shown on file cards

# Additional Metadata & Status Flags
@export var created_date: String = ""   # Automatic creation date string, e.g., "06/17/2008"
@export var stored_location: String = ""# Current storage location (e.g., "local_server", "cloud", "usb", etc.)
@export var is_corrupted: bool = false  # Whether the file is corrupted
@export var is_malicious: bool = false # Whether a full scan should flag this file as malicious
@export var is_virus: bool = false
@export var is_virus_revealed: bool = false
@export var day_received: int = 1       # Linked to the game day calendar (e.g., Day 2)

# --- VERIFICATION & ARCHIVE DATA ---
@export var is_verified: bool = false     # Whether the file has been verified.
@export var integrity: float = 100.0      # Integrity percentage (80.0 to 100.0).
@export var format_status: String = ""    # "Supported" or "Unsupported" (revealed on verification).
@export var format_supported: bool = true # From the file catalog.
@export var backups: int = 0              # Total copies of the original file (shared by the original and its backups).
@export var family_id: String = ""        # id of the original file; shared by every backup made from it.
@export var backup_name_counter: int = 0  # Used to name this file's own backups (_01, _02...).
@export var last_verified_day: int = -1   # Day of the most recent verification.
@export var integrity_initialized: bool = false
@export var pending_integrity_loss: float = 0.0

# --- LAST VERIFICATION SNAPSHOT ---
# A frozen copy of what the player saw the last time this file was verified
# (via Verify or a Full Storage Scan). The hover tooltip shows this snapshot,
# NOT the live values, so the player has to verify again to see current stats.
@export var has_verification_snapshot: bool = false
@export var snapshot_integrity: float = 0.0
@export var snapshot_format_status: String = ""
@export var snapshot_backups: int = 0
@export var snapshot_day: int = -1
@export var snapshot_threat_detected: bool = false
@export var snapshot_risk: String = ""   # Low / Moderate / High at the last verification.

## Store the current verified values as the "latest verified result".
func record_verification_snapshot(current_day: int) -> void:
	has_verification_snapshot = true
	snapshot_integrity = integrity
	snapshot_format_status = format_status
	snapshot_backups = backups
	snapshot_day = current_day
	snapshot_threat_detected = is_virus or is_malicious
	snapshot_risk = GameBalance.risk_status(integrity, backups, format_supported, snapshot_threat_detected)

## Initialize file data on its first verification.
func initialize_verification(current_day: int):
	if is_verified:
		return
		
	is_verified = true
	# Integrity is set when the file arrives (see FileManager); older saves fall back here.
	if not integrity_initialized:
		integrity = maxf(GameBalance.roll_starting_integrity() - pending_integrity_loss, 0.0)
		pending_integrity_loss = 0.0
		integrity_initialized = true
		_update_corruption_flag()
	format_status = "Supported" if format_supported else "Unsupported"
	last_verified_day = current_day

## Daily degradation depends on the drive the file is stored on (files still in
## Incoming Files do not decay). Happens whether or not the file was verified.
func update_daily_decay():
	if stored_location.is_empty():
		return
	apply_corruption(GameBalance.storage_daily_decay(stored_location))

func apply_corruption(amount: float) -> void:
	if amount <= 0.0:
		return
	if integrity_initialized:
		integrity = clampf(integrity - amount, 0.0, 100.0)
		_update_corruption_flag()
	else:
		pending_integrity_loss += amount

func _update_corruption_flag() -> void:
	if integrity < 75.0:
		is_corrupted = true

## Helper function: Formats size_in_bytes into readable KB/MB/GB string
func get_formatted_size() -> String:
	return format_size_mb(get_size_mb())

func get_size_mb() -> float:
	if size_mb > 0.0:
		return size_mb
	return size_in_bytes / (1024.0 * 1024.0)

func get_size_gb() -> float:
	return get_size_mb() / 1000.0

static func format_size_mb(mb: float) -> String:
	if mb < 1.0:
		return "%sKB" % _trim_number(mb * 1000.0)
	if mb < 1000.0:
		return "%sMB" % _trim_number(mb)
	if mb < 1000000.0:
		return "%sGB" % _trim_number(mb / 1000.0)
	return "%sTB" % _trim_number(mb / 1000000.0)

static func _trim_number(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(int(roundf(rounded)))
	return str(rounded)

## Risk status from the last verification ("" if never verified).
func get_risk_status() -> String:
	if not has_verification_snapshot:
		return ""
	return snapshot_risk
