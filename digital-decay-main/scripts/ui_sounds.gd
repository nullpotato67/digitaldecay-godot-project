extends Node

## Mouse sound effects for the whole game:
##   click       - left mouse button pressed
##   drag_start  - a drag (e.g. a file card) begins
##   drag_end    - the drag is dropped or cancelled

const CLICK = preload("res://assets/audio/sfx/click.wav")
const DRAG_START = preload("res://assets/audio/sfx/drag_start.wav")
const DRAG_END = preload("res://assets/audio/sfx/drag_end.wav")
const VOLUME_DB: float = -6.0
const VOICES: int = 4   # lets quick repeated clicks overlap

var _players: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(VOICES):
		var player := AudioStreamPlayer.new()
		player.volume_db = VOLUME_DB
		add_child(player)
		_players.append(player)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		play(CLICK)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		play(DRAG_START)
	elif what == NOTIFICATION_DRAG_END:
		play(DRAG_END)


func play(stream: AudioStream) -> void:
	if _players.is_empty():
		return
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.play()
