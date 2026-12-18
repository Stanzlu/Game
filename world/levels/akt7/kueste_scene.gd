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
## in M1.
const FREE_BEACH := Rect2i(27, 34, 10, 10)


func _build_world() -> void:
	super()
	_blow_from_the_west()


func _ready() -> void:
	super()
	WorldState.flag_changed.connect(_on_flag_changed)
	# the way to the sea: the walk begins with the morning, a game begun on the coast has it too
	if not WorldState.is_quest_started(QUEST):
		WorldState.start_quest(QUEST)
	Beat.mark("kueste_enter")


func _on_flag_changed(id: String, value: bool) -> void:
	if value and id == "coast.sea_seen":
		Beat.mark("kueste_view")


## The leaves of the real world's wind drift west by default (they are blown from the east); here
## the wind
## comes from the west, so they drift east.
func _blow_from_the_west() -> void:
	var leaves := view.world_root.get_node_or_null("Leaves") as CPUParticles2D
	if leaves == null:
		return
	leaves.direction = Vector2(1.0, 0.15)
	leaves.gravity = Vector2(18.0, 10.0)
