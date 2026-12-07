class_name FileIcons
extends RefCounted

## Picks the right file icon for a file:
## - normal icon until the file has been verified
## - "_Error" icon when the last verification found Moderate or High risk
## - virus icon when the last verification found a virus
## Small icons are for Incoming Files / storage lists, workspace icons for the
## Archive Workspace.

const ROOT := "res://assets/final/files/"
const VIRUS_ICON := ROOT + "FileIcon_Workspace_Virus.png"

# File catalog icon name -> asset name.
const KIND_TO_ASSET := {
	"audio": "Audio",
	"image": "Image",
	"img": "Image",
	"pdf": "PDF",
	"sheet": "Sheet",
	"text": "Text",
	"video": "Video",
	"zip": "Zip",
}

static var _cache := {}


static func get_icon(file: FileItem, workspace: bool = false) -> Texture2D:
	if file == null:
		return null
	if file.has_verification_snapshot and file.snapshot_threat_detected:
		return _load(VIRUS_ICON)
	var risk := file.get_risk_status()
	var show_error := risk == GameBalance.RISK_MODERATE or risk == GameBalance.RISK_HIGH
	return _load(icon_path(file.icon_kind, workspace, show_error))


static func icon_path(kind: String, workspace: bool, error: bool) -> String:
	var asset: String = KIND_TO_ASSET.get(kind, "Text")
	return ROOT + "FileIcon_" + asset + ("ArchiveWorkspace" if workspace else "") + ("_Error" if error else "") + ".png"


static func _load(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]
