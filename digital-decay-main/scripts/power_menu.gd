extends WidgetPopup

## Power menu (Log Out / Shut Down) above the power button, using the
## Powerbutton art; rows highlight on hover like the reference (rgba(75,63,181,.12)).

signal logout_requested
signal shutdown_requested

const BACKGROUND = preload("res://assets/final/widgets/power/Powerbutton_bg.png")
const LOGOUT_ART = preload("res://assets/final/widgets/power/Logout_button.png")
const SHUTDOWN_ART = preload("res://assets/final/widgets/power/Shutdown_button.png")
const CARD_POSITION_ART := Vector2(64, 2212)
const LOGOUT_POSITION := Vector2(75, 32)
const SHUTDOWN_POSITION := Vector2(74, 136)
const LOGOUT_ROW := Rect2(18, 12, 832, 92)
const SHUTDOWN_ROW := Rect2(18, 112, 832, 92)
const ROW_HOVER := Color(75.0 / 255.0, 63.0 / 255.0, 181.0 / 255.0, 0.12)


func _pivot_art() -> Vector2:
	return Vector2(56, 336)   # transform-origin 14px 84px


func _build_card() -> void:
	card.position = UIArt.px(CARD_POSITION_ART)
	card.size = UIArt.screen_size(BACKGROUND)
	card.add_child(UIArt.texture_rect(BACKGROUND))
	_add_row(LOGOUT_ROW, LOGOUT_ART, LOGOUT_POSITION, _on_logout)
	_add_row(SHUTDOWN_ROW, SHUTDOWN_ART, SHUTDOWN_POSITION, _on_shutdown)


func _add_row(row_rect: Rect2, art: Texture2D, art_position: Vector2, on_pressed: Callable) -> void:
	var row := Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.position = UIArt.px(row_rect.position)
	row.size = UIArt.px(row_rect.size)
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = ROW_HOVER
	hover.set_corner_radius_all(int(UIArt.px(24.0)))
	row.add_theme_stylebox_override("normal", empty)
	row.add_theme_stylebox_override("focus", empty)
	row.add_theme_stylebox_override("hover", hover)
	row.add_theme_stylebox_override("pressed", hover)
	row.pressed.connect(on_pressed)
	card.add_child(row)
	var label := UIArt.texture_rect(art)
	label.position = UIArt.px(art_position)
	card.add_child(label)


func _on_logout() -> void:
	close_widget()
	logout_requested.emit()


func _on_shutdown() -> void:
	close_widget()
	shutdown_requested.emit()
