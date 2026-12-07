extends WidgetPopup

## Calendar widget. The background has the weekday header, WK labels and the
## dates 7-30 painted in; the playable days 1-6 are the Days sprites placed on
## their slots (WK1 Mon-Fri, WK2 Mon). Past days use the unselected sprite, the
## current day the highlighted one, and a clicked day the hover sprite.

const CARD_ART := Vector2(880, 1212)
const CARD_POSITION_ART := Vector2(3132, 1212)   # left 783 / top 303 in the 1152 reference
const BACKGROUND = preload("res://assets/final/widgets/calendar/Calendar_bg.png")
const DAY_SLOT_CENTERS: Array[Vector2] = [
	Vector2(283, 331), Vector2(381, 331), Vector2(478, 331),
	Vector2(576, 331), Vector2(673, 331), Vector2(283, 407),
]
const TITLE_POSITION_ART := Vector2(60, 128)     # cap top of "Day N"
const TITLE_FONT_ART: float = 88.0
const WEEKDAY_POSITION_ART := Vector2(62, 212)
const WEEKDAY_FONT_ART: float = 28.0
const WEEKDAYS: Array[String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]

var unselected_textures: Array[Texture2D] = []
var current_textures: Array[Texture2D] = []
var hover_textures: Array[Texture2D] = []
var day_buttons: Array[TextureButton] = []
var day_title: Label
var weekday_title: Label
var selected_day: int = -1


func _build_card() -> void:
	card.position = UIArt.px(CARD_POSITION_ART)
	card.size = UIArt.px(CARD_ART)
	card.add_child(_card_background(BACKGROUND, CARD_ART))
	var offset := (CARD_ART - BACKGROUND.get_size()) * 0.5
	for i in range(1, 7):
		unselected_textures.append(load("res://assets/final/widgets/calendar/Days_Unselected%02d.png" % i))
		current_textures.append(load("res://assets/final/widgets/calendar/Days_Currentday%02d.png" % i))
		hover_textures.append(load("res://assets/final/widgets/calendar/Days_Hover%02d.png" % i))
	for i in range(6):
		var button := UIArt.texture_button(unselected_textures[i])
		button.position = UIArt.px(offset + DAY_SLOT_CENTERS[i]) - button.size * 0.5
		button.pressed.connect(_on_day_pressed.bind(i + 1))
		card.add_child(button)
		day_buttons.append(button)
	day_title = _cap_label("Day 1", TITLE_FONT_ART, Color("#1d1d1f"), offset + TITLE_POSITION_ART)
	card.add_child(day_title)
	weekday_title = _cap_label("Monday", WEEKDAY_FONT_ART, Color("#6e6e73"), offset + WEEKDAY_POSITION_ART)
	card.add_child(weekday_title)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	_refresh()


func _before_open() -> void:
	_refresh()


func _on_day_pressed(day: int) -> void:
	selected_day = -1 if selected_day == day else day
	_refresh()


func _on_day_changed(_day: int, _week: int, _day_in_week: int) -> void:
	selected_day = -1
	_refresh()


func _refresh() -> void:
	var today: int = GameCalendar.current_day
	day_title.text = "Day %d" % today
	weekday_title.text = WEEKDAYS[(today - 1) % WEEKDAYS.size()]
	for i in range(day_buttons.size()):
		var day := i + 1
		var button := day_buttons[i]
		var texture: Texture2D = unselected_textures[i]
		if day == today:
			texture = current_textures[i]
		elif day == selected_day:
			texture = hover_textures[i]
		button.texture_normal = texture
		button.texture_hover = current_textures[i] if day == today else hover_textures[i]
		button.texture_pressed = button.texture_hover


func _cap_label(text: String, art_font_px: float, color: Color, art_position: Vector2) -> Label:
	var label := UIArt.label(text, art_font_px, color)
	var font_size: int = label.get_theme_font_size("font_size")
	label.position = Vector2(UIArt.px(art_position.x), UIArt.px(art_position.y) - 0.242 * font_size)
	label.size = Vector2(UIArt.px(700.0), font_size * 1.4)
	return label
