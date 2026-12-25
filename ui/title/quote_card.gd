class_name QuoteCard
extends CanvasLayer
## The credits of the game (Act VII, M9, docs/akt7/REGIONSBRIEFE.md, O19): black, and one line out
## of the game, nothing else: no tools, no licences, no names. It fades in, stays, fades out;
## then `finished`. Accept or cancel (or any key) skips once the line is visible.

signal finished

const SCREEN := Vector2(640, 360)
const FADE_IN := 2.0
const HOLD := 5.0
const FADE_OUT := 2.0

var label: Label
var _tween: Tween
var _done := false
var _key := ""


## Adds the card on top of everything below `parent` and starts it; `key` is the translation key
## of the line.
static func play(parent: Node, key: String) -> QuoteCard:
	var card := QuoteCard.new()
	card.name = "QuoteCard"
	card._key = key
	parent.add_child(card)
	return card


func _ready() -> void:
	layer = 121
	process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	label = Label.new()
	label.text = tr(_key)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = Vector2(SCREEN.x - 160.0, 80.0)
	label.position = Vector2(80.0, (SCREEN.y - 80.0) * 0.5).round()
	label.modulate = Color(1, 1, 1, 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_tween = create_tween()
	_tween.tween_interval(1.0)
	_tween.tween_property(label, ^"modulate:a", 1.0, FADE_IN)
	_tween.tween_interval(HOLD)
	_tween.tween_property(label, ^"modulate:a", 0.0, FADE_OUT)
	_tween.tween_interval(0.8)
	_tween.finished.connect(_finish)
	Log.info(Log.Category.BOOT, "quote card")


func _unhandled_input(event: InputEvent) -> void:
	if label.modulate.a < 0.5:
		return
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if key or event.is_action_pressed("ui_accept") or event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if _tween != null:
		_tween.kill()
	finished.emit()
	queue_free()
