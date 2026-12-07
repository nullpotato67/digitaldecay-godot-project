extends WidgetPopup

## News & Weather widget. Day 2 always shows the thunderstorm edition; other
## days draw from a shuffled deck so the same edition never repeats back to back.

const CARD_ART := Vector2(880, 1212)
const CARD_POSITION_ART := Vector2(2920, 1212)   # left 730 / top 303 in the 1152 reference
const STORM_EDITION = preload("res://assets/final/widgets/news/NewsWeather02.png")
const EDITIONS: Array[Texture2D] = [
	preload("res://assets/final/widgets/news/NewsWeather01.png"),
	preload("res://assets/final/widgets/news/NewsWeather03.png"),
	preload("res://assets/final/widgets/news/NewsWeather04.png"),
	preload("res://assets/final/widgets/news/NewsWeather06.png"),
]

var news_card: TextureRect
var news_deck: Array[Texture2D] = []
var current_news: Texture2D


func _build_card() -> void:
	card.position = UIArt.px(CARD_POSITION_ART)
	card.size = UIArt.px(CARD_ART)
	news_card = _card_background(EDITIONS[0], CARD_ART)
	card.add_child(news_card)
	if not GameCalendar.day_changed.is_connected(_on_day_changed):
		GameCalendar.day_changed.connect(_on_day_changed)
	_show_news_for_day(GameCalendar.current_day)


func _show_news_for_day(day_number: int) -> void:
	if day_number == 2:
		current_news = STORM_EDITION
	else:
		if news_deck.is_empty():
			_refill_news_deck()
		current_news = news_deck.pop_back()
	news_card.texture = current_news


func _refill_news_deck() -> void:
	news_deck.assign(EDITIONS)
	news_deck.shuffle()
	# Avoid showing the same edition twice in a row across a reshuffle.
	if current_news != null and news_deck.size() > 1 and news_deck.back() == current_news:
		var swap_index := randi_range(0, news_deck.size() - 2)
		var last := news_deck.size() - 1
		var held := news_deck[last]
		news_deck[last] = news_deck[swap_index]
		news_deck[swap_index] = held


func _on_day_changed(new_day: int, _week: int, _day_in_week: int) -> void:
	_show_news_for_day(new_day)
