extends CanvasLayer

## Autoload "VerificationTooltip".
## Shows a file's LAST verification result (snapshot) when a file card is
## hovered for HOVER_DELAY seconds. Values are frozen at verification time;
## the player must verify again to see the file's current state.

const HOVER_DELAY: float = 2.0
const MOUSE_OFFSET := Vector2(18, 18)
const SCREEN_MARGIN: float = 12.0

const BG_COLOR := Color(0.957, 0.945, 0.992, 0.97)
const BORDER_COLOR := Color(1, 1, 1, 0.9)
const TEXT_COLOR := Color("#191824")
const MUTED_TEXT := Color("#686576")
const ACCENT := Color("#5b5cf6")
const GOOD_COLOR := Color("#2f9e6b")
const WARN_COLOR := Color("#d08a12")
const BAD_COLOR := Color("#d23a5f")

var _panel: PanelContainer
var _title_label: Label
var _integrity_value: Label
var _format_value: Label
var _backups_value: Label
var _verified_value: Label
var _threats_value: Label
var _risk_value: Label
var _owner: Control = null


func _ready() -> void:
	layer = 100
	_build()
	_panel.hide()


func show_for(file: FileItem, card: Control) -> void:
	if file == null or not file.has_verification_snapshot:
		return
	_owner = card
	_title_label.text = file.title
	_integrity_value.text = "%.0f%%" % file.snapshot_integrity
	_integrity_value.add_theme_color_override("font_color", _integrity_color(file.snapshot_integrity))
	_format_value.text = file.snapshot_format_status if not file.snapshot_format_status.is_empty() else "—"
	_format_value.add_theme_color_override("font_color", WARN_COLOR if file.snapshot_format_status == "Unsupported" else TEXT_COLOR)
	_backups_value.text = str(file.snapshot_backups)
	_verified_value.text = _days_ago_text(file.snapshot_day)
	_threats_value.text = "1 Found" if file.snapshot_threat_detected else "None"
	_threats_value.add_theme_color_override("font_color", BAD_COLOR if file.snapshot_threat_detected else TEXT_COLOR)
	_risk_value.text = "%s Risk" % file.snapshot_risk
	_risk_value.add_theme_color_override("font_color", _risk_color(file.snapshot_risk))
	_panel.reset_size()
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
	var panel_size := _panel.get_combined_minimum_size()
	var pos := mouse + MOUSE_OFFSET
	# Flip to the other side of the cursor near the right/bottom edges.
	if pos.x + panel_size.x > viewport_size.x - SCREEN_MARGIN:
		pos.x = mouse.x - MOUSE_OFFSET.x - panel_size.x
	if pos.y + panel_size.y > viewport_size.y - SCREEN_MARGIN:
		pos.y = mouse.y - MOUSE_OFFSET.y - panel_size.y
	pos.x = clampf(pos.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, viewport_size.x - panel_size.x - SCREEN_MARGIN))
	pos.y = clampf(pos.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, viewport_size.y - panel_size.y - SCREEN_MARGIN))
	_panel.position = pos


func _days_ago_text(day: int) -> String:
	var diff := GameCalendar.current_day - day
	if diff <= 0:
		return "Day %d (today)" % day
	if diff == 1:
		return "Day %d (1 day ago)" % day
	return "Day %d (%d days ago)" % [day, diff]


func _risk_color(risk: String) -> Color:
	match risk:
		GameBalance.RISK_HIGH:
			return BAD_COLOR
		GameBalance.RISK_MODERATE:
			return WARN_COLOR
	return GOOD_COLOR


func _integrity_color(value: float) -> Color:
	if value < 75.0:
		return BAD_COLOR
	if value < 90.0:
		return WARN_COLOR
	return GOOD_COLOR


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "VerificationTooltipPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = BG_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0.10, 0.06, 0.25, 0.28)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)

	var header := _label("Last Verification Result", 12, ACCENT)
	column.add_child(header)
	_title_label = _label("", 15, TEXT_COLOR)
	_title_label.custom_minimum_size.x = 260
	_title_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	column.add_child(_title_label)

	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(separator)

	_integrity_value = _add_row(column, "Integrity")
	_format_value = _add_row(column, "Format")
	_backups_value = _add_row(column, "Backups")
	_verified_value = _add_row(column, "Last Verified")
	_threats_value = _add_row(column, "Threats Detected")
	_risk_value = _add_row(column, "Risk Status")

	var footer := _label("Verify again to see current status.", 11, MUTED_TEXT)
	column.add_child(footer)


func _add_row(parent: VBoxContainer, title: String) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	var title_label := _label(title, 13, MUTED_TEXT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_label)
	var value := _label("", 13, TEXT_COLOR)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	parent.add_child(row)
	return value


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
