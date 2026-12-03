class_name FileItem
extends Resource

## Core data structure for files

@export var id: String                  # Unique identifier, e.g., "file_001"
@export var title: String               # File name, e.g., "research_paper_1998.pdf"
@export var size_in_bytes: int          # File size in bytes, e.g., 35651584 (approx. 34MB)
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
@export var format_status: String = ""    # "Compatible" or "Outdated".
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

## Store the current verified values as the "latest verified result".
func record_verification_snapshot(current_day: int) -> void:
	has_verification_snapshot = true
	snapshot_integrity = integrity
	snapshot_format_status = format_status
	snapshot_backups = backups
	snapshot_day = current_day
	snapshot_threat_detected = is_virus or is_malicious

## Initialize file data on its first verification.
func initialize_verification(current_day: int):
	if is_verified:
		return
		
	is_verified = true
	# Generate initial integrity once, then apply damage accumulated before verification.
	if not integrity_initialized:
		integrity = randf_range(76.0, 100.0)
		integrity = maxf(integrity - pending_integrity_loss, 0.0)
		pending_integrity_loss = 0.0
		integrity_initialized = true
		_update_corruption_flag()
	# Randomly choose Compatible or Outdated.
	format_status = "Compatible" if randf() > 0.5 else "Outdated"
	last_verified_day = current_day

## Apply daily natural degradation when Calendar or FileManager advances the day.
func update_daily_decay():
	if not is_verified:
		return
	apply_corruption(0.5)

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
	if size_in_bytes < 1024 * 1024:
		return str(snappedf(size_in_bytes / 1024.0, 0.1)) + " KB"
	elif size_in_bytes < 1024 * 1024 * 1024:
		return str(snappedf(size_in_bytes / (1024.0 * 1024.0), 0.1)) + " MB"
	else:
		return str(snappedf(size_in_bytes / (1024.0 * 1024.0 * 1024.0), 0.1)) + " GB"
