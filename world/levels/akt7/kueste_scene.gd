class_name KuesteScene
extends LookScene
## Act VII, M1: the coast (docs/akt7/REGIONSBRIEFE.md). The land lies in the east and the north,
## the sea in the west; the wind comes from the west (the leaves drift east). A cart track runs
## from the door in the north-east down to the dunes, and from the rim of the dunes the sea is
## seen for the first time. A pier, a lighthouse without light, a net hung to dry and forgotten;
## the beach in the bay stays free (`FREE_BEACH`, Mira's boat is built there from M2 on). No
## figure, no cutscene, no lock: everything on the map lives in props with `if`/`unless` and in
## the dialogue; this script only holds the hero's walk and marks the beats.

const QUEST := "main_sea_way"
## The free ground of the beach in the bay (cells x0, y0, x1, y1, inclusive): nothing stands on it
## in M1; M2 builds Mira's camp there.
const FREE_BEACH := Rect2i(27, 34, 10, 10)
## Mira's camp stands on it (M2): the cells of the boat, the planks, the barrel, the sail cloth and
## Mira herself (the generator's `CAMP`).
const CAMP := {
	"B": Vector2i(32, 40),
	"P": Vector2i(28, 36),
	"O": Vector2i(35, 36),
	"S": Vector2i(34, 43),
	"N": Vector2i(29, 39)
}
## M11: what the coast sings. Mira whistles at her work, heard when the player comes near the
## camp (never while somebody speaks), and the water sings at the head of the pier (the cell of
## the generator's `PIER_CUE`). Both are one-shot tunes (`melody.*`), no fragment, nothing counted.
const PIER_HEAD := Vector2i(12, 19)
const WHISTLE_RANGE := 9
const SONG_RANGE := 4


func _build_world() -> void:
	super()
	_blow_from_the_west()


func _ready() -> void:
	super()
	WorldState.flag_changed.connect(_on_flag_changed)
	# the way to the sea: the walk begins with the morning, a game begun on the coast has it too
	if not WorldState.is_quest_started(QUEST):
		WorldState.start_quest(QUEST)
	if WorldState.has_flag("coast.mira_met") and WorldState.quest_stage(QUEST) == "coast":
		WorldState.advance_quest(QUEST, "mira")
	Beat.mark("kueste_enter")


func _physics_process(_delta: float) -> void:
	if player == null or dialogue_box.is_open():
		return
	var cell := map.world_to_cell(player.global_position)
	if not WorldState.has_flag("melody.mira_whistle"):
		var camp: Vector2i = CAMP["N"]
		if absi(cell.x - camp.x) <= WHISTLE_RANGE and absi(cell.y - camp.y) <= WHISTLE_RANGE:
			WorldState.set_flag("melody.mira_whistle")
	if not WorldState.has_flag("melody.sea_song"):
		if absi(cell.x - PIER_HEAD.x) <= SONG_RANGE and absi(cell.y - PIER_HEAD.y) <= SONG_RANGE:
			WorldState.set_flag("melody.sea_song")


func _on_flag_changed(id: String, value: bool) -> void:
	if value and id == "melody.mira_whistle":
		AudioDirector.sfx("mira_whistle", -2.0, 1.0)
	elif value and id == "melody.sea_song":
		AudioDirector.sfx("sea_song", -2.0, 1.0)
	elif value and id == "coast.sea_seen":
		Beat.mark("kueste_view")
	elif value and id == "coast.mira_met":
		_mira_met()
	elif value and id == "sea.cast_off":
		# the answer "Ablegen." (navigieren.dialogue, `pier_cast`) sets it: the boat leaves when
		# the box has closed, and the flag is a request, not a state (asking again works)
		WorldState.clear_flag("sea.cast_off")
		dialogue_box.finished.connect(_cast_off, CONNECT_ONE_SHOT)


## The first talk with Mira (`mira_meet` sets the flag on its first line) moves the walk to its
## next stage; a game loaded after it finds it done. Nothing else hangs on it (never a lock).
func _mira_met() -> void:
	if WorldState.quest_stage(QUEST) == "coast":
		WorldState.advance_quest(QUEST, "mira")
	Beat.mark("kueste_mira")


## M4: the pier's boat sets out (the voyage is the scene `meer`).
func _cast_off() -> void:
	Beat.mark("kueste_cast_off")
	SceneTravel.go(self, "meer")


## The leaves of the real world's wind drift west by default (they are blown from the east); here
## the wind
## comes from the west, so they drift east.
func _blow_from_the_west() -> void:
	var leaves := view.world_root.get_node_or_null("Leaves") as CPUParticles2D
	if leaves == null:
		return
	leaves.direction = Vector2(1.0, 0.15)
	leaves.gravity = Vector2(18.0, 10.0)
