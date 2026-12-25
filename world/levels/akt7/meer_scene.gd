class_name MeerScene
extends GameScene
## Act VII, M3: the boat (docs/akt7/REGIONSBRIEFE.md, O4 to O6, O15, O16, O20). The sea is not a
## text map: a flat water drawn around the camera (`SeaSurface`), the boat as a sprite in three
## pictures of the swell (`BoatModel.roll`), a pennant that shows where the wind blows to, and the
## camera that follows the boat and never shakes. The directions turn the boat, `interact` held
## brings the sail in, nothing else. There is no clock, no score, no failure: a section ends by
## itself when the way is gone (the sea carries the boat if nobody steers, only slower), the
## HUD shows nothing but the journal, and the prototype has no text. The player (the figure on
## foot) does not exist here, so nothing saves in the middle of a section (O16: the game saves
## between the sections).

signal section_done

const QUEST := "main_sea_way"
const BOAT_FRAMES := "res://assets/generated/props/tal/ks_sea_boat_%d.png"
## The length of the first stretch in pixels of way (at about 22 to 50 pixels per second).
const SECTION_LENGTH := 720.0
## Where the voyage begins on the sea; the world is open, there are no bounds.
const START := Vector2(0, 0)

var model := BoatModel.new()
var boat: Node2D
var sea: SeaSurface
var steer_override := Vector2.ZERO
var sail_override := false
var _sprite: Sprite2D
var _pennant: Line2D
var _frames: Array[Texture2D] = []
var _time := 0.0
var _done := false


func _build_world() -> void:
	sea = SeaSurface.new()
	sea.name = "Sea"
	view.world_root.add_child(sea)
	sea.view_size = Vector2(view.view_size)
	boat = Node2D.new()
	boat.name = "Boat"
	boat.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.world_root.add_child(boat)
	for i in 3:
		_frames.append(load(BOAT_FRAMES % i) as Texture2D)
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = _frames[1]
	_sprite.centered = false
	_sprite.offset = Vector2(-24, -42)
	boat.add_child(_sprite)
	_pennant = Line2D.new()
	_pennant.name = "Pennant"
	_pennant.width = 1.0
	_pennant.default_color = Color("#e8dfc4")
	_pennant.points = PackedVector2Array([Vector2(0, -38), Vector2(6, -38)])
	boat.add_child(_pennant)
	model.position = START
	boat.position = START
	view.follow(boat)


func _ready() -> void:
	super()
	hud.hide_area()
	if WorldState.quest_stage(QUEST) in ["coast", "mira"]:
		WorldState.advance_quest(QUEST, "boat")
	Beat.mark("meer_enter")
	Beat.mark("sea_start")


func _physics_process(delta: float) -> void:
	if _done:
		return
	var steer := steer_override
	var sail := sail_override
	if steer == Vector2.ZERO:
		steer = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	sail = sail or Input.is_action_pressed(&"interact")
	advance(delta, steer, sail)


## One tick of the voyage (the scene's physics process calls it; tests and the autopilot too).
func advance(delta: float, steer: Vector2, sail: bool) -> void:
	_time += delta
	model.step(delta, steer, sail)
	boat.position = model.position
	_sprite.texture = _frames[model.roll() + 1]
	_sprite.flip_h = model.heading.x > 0.2
	_sprite.offset = Vector2(-24 if not _sprite.flip_h else -24, -42)
	var wind_dir := 1.0 if BoatModel.WIND_TO.x > 0.0 else -1.0
	_pennant.points = PackedVector2Array(
		[
			Vector2(0, -38),
			Vector2(wind_dir * (8.0 + 2.0 * sin(_time * 3.0)), -38.0 + sin(_time * 2.0))
		]
	)
	sea.focus = model.position
	sea.time = _time
	sea.slow = BoatModel.stretch()
	if model.progress >= SECTION_LENGTH and not _done:
		_done = true
		Beat.mark("sea_section_1")
		section_done.emit()
