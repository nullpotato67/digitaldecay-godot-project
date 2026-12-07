extends Node

## Mouse sound effects for the whole game:
##   click       - left mouse button pressed (on something draggable, like a
##                 file card, it waits for the release and is skipped if a drag happened)
##   drag_start  - a drag (e.g. a file card) begins
##   drag_end    - the drag is dropped or cancelled

# Loaded at runtime (not preloaded) so this autoload compiles on a fresh checkout.
var CLICK: AudioStream
var DRAG_START: AudioStream
var DRAG_END: AudioStream
const VOLUME_DB: float = -6.0
const VOICES: int = 4   # lets quick repeated clicks overlap

var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _click_on_release: bool = false
var _dragging: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	CLICK = load("res://assets/audio/sfx/click.wav")
	DRAG_START = load("res://assets/audio/sfx/drag_start.wav")
	DRAG_END = load("res://assets/audio/sfx/drag_end.wav")
	for i in range(VOICES):
		var player := AudioStreamPlayer.new()
		player.volume_db = VOLUME_DB
		add_child(player)
		_players.append(player)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_dragging = false
		if _pressed_on_draggable():
			_click_on_release = true
		else:
			_click_on_release = false
			play(CLICK)
	else:
		if _click_on_release and not _dragging:
			play(CLICK)
		_click_on_release = false


## True when the control under the mouse (or one of its parents) can start a drag.
func _pressed_on_draggable() -> bool:
	var node: Node = get_viewport().gui_get_hovered_control()
	while node != null:
		if node.has_method("_get_drag_data"):
			return true
		node = node.get_parent()
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_dragging = true
		play(DRAG_START)
	elif what == NOTIFICATION_DRAG_END:
		play(DRAG_END)


func play(stream: AudioStream) -> void:
	if _players.is_empty() or stream == null:
		return
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.play()
