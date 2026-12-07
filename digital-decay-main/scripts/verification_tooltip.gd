extends CanvasLayer

## Autoload "VerificationTooltip".
## Shows a file's LAST verification result (snapshot) when a file card is
## hovered for HOVER_DELAY seconds. Values are frozen at verification time;
## the player must verify again to see the file's current state.
## Art: VerifiedFilesStatsHover, drawn at the same scale as every other image
## (UIArt.ART_SCALE). All layout constants below are in art px.

const HOVER_DELAY: float = 2.0
const MOUSE_OFFSET := Vector2(18, 18)
const SCREEN_MARGIN: float = 12.0

const BACKGROUND_PATH := "res://assets/final/hover/FileStatsHover_bg.png"
const ICON_ROOT := "res://assets/final/hover/FileIcon_"
# The background has a 16 px shadow margin around the 401 x 430 card.
const CARD_OFFSET := Vector2(16, 16)
const ICON_POSITION := Vector2(26, 24)
const TITLE_RECT := Rect2(108, 20, 265, 95)
const VALUE_RIGHT_X: float = 372.0
const VALUE_CAP_TOPS: Array[float] = [131.0, 174.0, 217.0, 259.0, 303.0, 345.0, 388.0]
const VALUE_FONT_SIZE: int = 22
const TITLE_FONT_SIZE: int = 20

const TEXT_COLOR := Color.WHITE
const LOW_COLOR := Color("#75ff20")
const MODERATE_COLOR := Color("#ffcb20")
const HIGH_COLOR := Color("#ff434c")

var _panel: TextureRect
var _icon: TextureRect
var _title_label: Label
var _value_labels: Array[Label] = []
var _owner: Control = null


func _ready() -> void:
	layer = 100
	_build()
	_panel.hide()


func show_for(file: FileItem, card: Control) -> void:
	if file == null or not file.has_verification_snapshot:
		return
	_owner = card
	_icon.texture = load(_icon_path(file))
	# Up to two lines; long names are shortened in the middle, keeping the extension.
	UIArt.fit_file_name(_title_label, file.title, 1.85)
	var values := [
		"%.0f%%" % file.snapshot_integrity,
		file.snapshot_format_status if not file.snapshot_format_status.is_empty() else "—",
		str(file.snapshot_backups),
		_last_verified_text(file),
		"1 Found" if file.snapshot_threat_detected else "None",
		"%s risk" % file.snapshot_risk,
		GameBalance.storage_name(file.stored_location) if not file.stored_location.is_empty() else "Incoming Files",
	]
	for i in range(_value_labels.size()):
		_value_labels[i].text = values[i]
	_value_labels[5].add_theme_color_override("font_color", _risk_color(file.snapshot_risk))
	_panel.show()
	_place_near_mouse()


func hide_for(card: Control) -> void:
	if _owner == card:
		hide_tooltip()


func hide_tooltip() -> void:
	_owner = null
	if _panel:
		_panel.hide()


func _process(_delta: float) -> void:
	if not _panel.visible:
		return
	if not is_instance_valid(_owner) or not _owner.is_visible_in_tree():
		hide_tooltip()
		return
	_place_near_mouse()


func _place_near_mouse() -> void:
	var viewport_size := _panel.get_viewport_rect().size
	var mouse := _panel.get_viewport().get_mouse_position()
	var panel_size := _panel.size
	var card_offset: Vector2 = UIArt.px(CARD_OFFSET)
	var pos := mouse + MOUSE_OFFSET - card_offset
	# Flip to the other side of the cursor near the right/bottom edges.
	if pos.x + panel_size.x > viewport_size.x - SCREEN_MARGIN:
		pos.x = mouse.x - MOUSE_OFFSET.x - panel_size.x + card_offset.x
	if pos.y + panel_size.y > viewport_size.y - SCREEN_MARGIN:
		pos.y = mouse.y - MOUSE_OFFSET.y - panel_size.y + card_offset.y
	pos.x = clampf(pos.x, 0.0, maxf(0.0, viewport_size.x - panel_size.x))
	pos.y = clampf(pos.y, 0.0, maxf(0.0, viewport_size.y - panel_size.y))
	_panel.position = pos


func _icon_path(file: FileItem) -> String:
	if file.snapshot_threat_detected:
		return ICON_ROOT + "Virus_verifiedhover.png"
	var asset: String = FileIcons.KIND_TO_ASSET.get(file.icon_kind, "Text")
	var error := file.snapshot_risk == GameBalance.RISK_MODERATE or file.snapshot_risk == GameBalance.RISK_HIGH
	return ICON_ROOT + asset + ("_Error" if error else "") + "_verifiedhover.png"


func _last_verified_text(file: FileItem) -> String:
	var diff := GameCalendar.current_day - file.snapshot_day
	if diff <= 0:
		return "Today"
	if diff == 1:
		return "Yesterday"
	return "%d days ago" % diff


func _risk_color(risk: String) -> Color:
	match risk:
		GameBalance.RISK_HIGH:
			return HIGH_COLOR
		GameBalance.RISK_MODERATE:
			return MODERATE_COLOR
	return LOW_COLOR


func _build() -> void:
	_panel = TextureRect.new()
	_panel.name = "VerificationTooltipPanel"
	var background: Texture2D = load(BACKGROUND_PATH)
	_panel.texture = background
	_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_panel.stretch_mode = TextureRect.STRETCH_SCALE
	_panel.size = UIArt.screen_size(background)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	_icon = TextureRect.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_icon.position = UIArt.px(CARD_OFFSET + ICON_POSITION)
	_icon.size = UIArt.px(Vector2(69, 87))
	_panel.add_child(_icon)

	_title_label = _label(TITLE_FONT_SIZE, UIArt.font_bold())
	_title_label.position = UIArt.px(CARD_OFFSET + TITLE_RECT.position)
	_title_label.size = UIArt.px(TITLE_RECT.size)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_title_label.max_lines_visible = 2
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_panel.add_child(_title_label)

	for i in range(VALUE_CAP_TOPS.size()):
		var value := _label(VALUE_FONT_SIZE, UIArt.font_bold() if i == 5 else UIArt.font_regular())
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size = UIArt.px(Vector2(220, VALUE_FONT_SIZE * 1.3))
		value.position = UIArt.px(CARD_OFFSET + Vector2(VALUE_RIGHT_X - 220.0, VALUE_CAP_TOPS[i] - 0.242 * VALUE_FONT_SIZE))
		_panel.add_child(value)
		_value_labels.append(value)


func _label(font_size: int, font: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", maxi(int(round(font_size * UIArt.ART_SCALE)), 6))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	return label
