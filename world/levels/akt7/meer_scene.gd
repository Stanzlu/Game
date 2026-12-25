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
const SECTION_LENGTH := 1200.0
## The signs on the water (M4): the way at which each is read and its cue in navigieren.dialogue.
const SIGNS := [[100.0, "sea_a"], [480.0, "sea_b"], [860.0, "sea_c"]]
## The fog (M5): it thickens over this many pixels of way after the signs, then one question
## is asked, then the second stretch runs this far.
const FOG_RAMP := 360.0
const FOG_LENGTH := 900.0
## The high sea (M6): it rises over this many pixels, then the question, then the stretch runs on.
const SWELL_RAMP := 300.0
const SWELL_LENGTH := 800.0
const SURF_BOOST := 1.6
## The open sea (M7): calm water, three quiet moments (way from the start of the stretch, cue, the
## item it asks about), in this order, the seed last; then the stretch runs on to its length.
const OPEN_LENGTH := 700.0
const MOMENTS := [
	[150.0, "give_stone", "item_stone"],
	[330.0, "give_soup", "item_soup"],
	[510.0, "give_seed", "item_seed"]
]
const SIGN_DIALOGUE := "res://content/dialogue/akt7/navigieren.dialogue"
## The pause after the last line before the stretch is over.
const END_PAUSE := 2.0
## Where the voyage begins on the sea; the world is open, there are no bounds.
const START := Vector2(0, 0)

var model := BoatModel.new()
var boat: Node2D
var sea: SeaSurface
## Tests that cannot answer a box set this: the question is then not asked.
var skip_questions := false
var fog := 0.0
var steer_override := Vector2.ZERO
var sail_override := false
var _sprite: Sprite2D
var _pennant: Line2D
var _frames: Array[Texture2D] = []
var _time := 0.0
var _done := false
var _section := 1
var _fog_start := 0.0
var _asked := false
var _swell_asked := false
var _open_start := 0.0
var _next_moment := 0
var _moment_open := false
var _swell_start := 0.0
var _talking := false
var _next_sign := 0
var _queue: Array[DialogueLine] = []
var _line_wait := 0.0
var _end_wait := -1.0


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
	# the main theme, with as many voices as tunes were heard (O14); the scene's own track is silence
	Collection.collect_melody("main_theme")
	AudioDirector.play_music(AudioDirector.theme_track(WorldState.has_flag), 4.0)
	Beat.mark("meer_enter")
	Beat.mark("sea_start")


func _physics_process(delta: float) -> void:
	if _done or _talking:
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
	_read_signs(delta)
	if _section == 2:
		_step_fog()
	elif _section == 3:
		_step_swell()
	elif _section == 4:
		_step_open()
	var length := _section_end()
	if model.progress >= length and _queue.is_empty() and _line_wait <= 0.0 and not _done:
		_end_wait = END_PAUSE if _end_wait < 0.0 else _end_wait
		_end_wait -= delta
		if _end_wait <= 0.0:
			_end_wait = -1.0
			_end_section()


## The way (pixels of progress) at which the running stretch is over.
func _section_end() -> float:
	if _section == 1:
		return SECTION_LENGTH
	if _section == 2:
		return _fog_start + FOG_LENGTH
	if _section == 3:
		return _swell_start + SWELL_LENGTH
	return _open_start + OPEN_LENGTH


func _end_section() -> void:
	if _section == 1:
		Beat.mark("sea_section_1")
		_section = 2
		_fog_start = model.progress
		if WorldState.quest_stage(QUEST) == "boat":
			WorldState.advance_quest(QUEST, "fog")
		_enqueue("fog_in")
		section_done.emit()
		return
	if _section == 2:
		Beat.mark("sea_section_2")
		_section = 3
		_swell_start = model.progress
		if WorldState.quest_stage(QUEST) == "fog":
			WorldState.advance_quest(QUEST, "swell")
		_enqueue("swell_in")
		section_done.emit()
		return
	if _section == 3:
		Beat.mark("sea_section_3")
		_section = 4
		_open_start = model.progress
		model.rough = 0.0
		model.hands_off = false
		model.boost = 1.0
		if WorldState.quest_stage(QUEST) == "swell":
			WorldState.advance_quest(QUEST, "open")
		_enqueue("open_in")
		section_done.emit()
		return
	_done = true
	Beat.mark("sea_section_4")
	if WorldState.quest_stage(QUEST) == "open":
		WorldState.advance_quest(QUEST, "home")
	section_done.emit()
	SceneTravel.go(self, "haus")


## The fog grows with the way and the one question is asked when it is thick; nothing on the
## screen says where the goal lies.
func _step_fog() -> void:
	fog = clampf((model.progress - _fog_start) / FOG_RAMP, 0.0, 1.0)
	sea.fog = fog
	if fog >= 1.0 and not _asked and _queue.is_empty() and _line_wait <= 0.0:
		_asked = true
		if not skip_questions:
			_ask_fog()


## The sea runs higher while the fog lifts; when it is high the one question of the stretch is
## asked, and what it answers changes the boat (hands off the helm, through the breakers).
func _step_swell() -> void:
	var run := clampf((model.progress - _swell_start) / SWELL_RAMP, 0.0, 1.0)
	model.rough = run
	fog = 1.0 - run
	sea.fog = fog
	if run >= 1.0 and not _swell_asked and _queue.is_empty() and _line_wait <= 0.0:
		_swell_asked = true
		if not skip_questions:
			_ask_swell()


func _ask_swell() -> void:
	_talking = true
	await Talk.present(self, SIGN_DIALOGUE, "swell_choice", null)
	if not is_instance_valid(self):
		return
	_talking = false
	model.hands_off = WorldState.has_flag("sea.swell_hands_off")
	if WorldState.has_flag("sea.swell_surf"):
		model.boost = SURF_BOOST
	Beat.mark("sea_swell")


## The three quiet moments of the open sea: each one only for the one who carries the thing.
func _step_open() -> void:
	fog = 0.0
	sea.fog = 0.0
	if _next_moment >= MOMENTS.size() or _moment_open:
		return
	var moment: Array = MOMENTS[_next_moment]
	if model.progress - _open_start < float(moment[0]) or not _queue.is_empty():
		return
	if _line_wait > 0.0:
		return
	_next_moment += 1
	if skip_questions or not WorldState.has_item(str(moment[2])):
		return
	_ask_moment(str(moment[1]))


func _ask_moment(cue: String) -> void:
	_talking = true
	_moment_open = true
	await Talk.present(self, SIGN_DIALOGUE, cue, null)
	if is_instance_valid(self):
		_talking = false
		_moment_open = false


func _ask_fog() -> void:
	_talking = true
	await Talk.present(self, SIGN_DIALOGUE, "fog_choice", null)
	if is_instance_valid(self):
		_talking = false
		Beat.mark("sea_fog")


## The signs are read when the boat comes to them, line by line, over the picture and never in a
## box (the boat does not stop for them); in play time, so "more time" gives them more room.
func _read_signs(delta: float) -> void:
	if _next_sign < SIGNS.size() and model.progress >= float(SIGNS[_next_sign][0]):
		var cue := str(SIGNS[_next_sign][1])
		_next_sign += 1
		_enqueue(cue)
	_line_wait = maxf(_line_wait - delta, 0.0)
	if _line_wait > 0.0 or _queue.is_empty():
		return
	var line: DialogueLine = _queue.pop_front()
	VoiceLine.speak(self, boat, line.character, line.text)
	_line_wait = (
		float(line.text.length()) * VoiceLine.CHAR_SECONDS / Settings.timing_factor()
		+ VoiceLine.HOLD_SECONDS
		+ VoiceLine.FADE_SECONDS
	)


func _enqueue(cue: String) -> void:
	var resource := load(SIGN_DIALOGUE) as DialogueResource
	var line: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, cue)
	while line != null:
		_queue.append(line)
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
