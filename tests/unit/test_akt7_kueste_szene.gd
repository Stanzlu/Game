extends GutTest
## Act VII, segment M1: the coast (docs/akt7/REGIONSBRIEFE.md, O2, O3). A map of class M (96 x 56
## cells) with the sea in the west, a cart track down from the door to the rim of the dunes, a pier,
## a lighthouse without light, a net hung to dry and a crate; the scene holds the walk "Zum Meer",
## marks its entry and the first view, and the beach of the bay stays free for Mira (M2). The
## mornings and the door on the road are tested in test_akt7_weg_szene, what the cues say in
## test_akt7_weg.

const KUESTE := preload("res://world/levels/akt7/kueste.tscn")
const QUEST := "main_sea_way"
const SIZE := Vector2i(96, 56)
const START := Vector2i(60, 30)
const ARRIVAL := Vector2i(80, 2)
const DOOR_CELL := Vector2i(80, 1)
const FREE_BEACH := Rect2i(27, 34, 10, 10)
const CUES: PackedStringArray = ["sea_first", "pier", "lighthouse", "net", "crate"]


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	SceneTravel.pending_spawn = ""
	SceneTravel.arrival_fade = -1.0
	SceneTravel.stay = false
	SceneTravel.last_target = ""
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _coast() -> GameScene:
	var scene: GameScene = KUESTE.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _cell(scene: GameScene) -> Vector2i:
	return scene.map.world_to_cell(scene.player.global_position)


## A prop with this cue (a Decor keeps it as meta, a walker as a property), or null.
func _first(scene: GameScene, cue: String) -> Node:
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if node.has_meta(&"cue") and node.get_meta(&"cue") == cue:
			return node
	return null


func _doors_to(scene: GameScene, target: String) -> Array:
	return scene.map.entities.get_children().filter(
		func(node: Node) -> bool:
			return node.get(&"target") == target and not node.is_queued_for_deletion()
	)


# --- The coast ------------------------------------------------------------


func test_the_coast_is_a_map_of_class_m_with_its_markers_and_the_sea_in_the_west() -> void:
	var scene := await _coast()
	var data := scene.map.data
	assert_eq(Vector2i(data.width, data.height), SIZE)
	assert_lte(data.width * data.height, 120 * 70, "class M (ADR-068)")
	assert_eq(data.find_marker("player_spawn")[0]["cell"], START)
	assert_eq(data.find_marker("spawn_land")[0]["cell"], ARRIVAL)
	assert_eq(_cell(scene), START, "a game begun here stands on the meadow")
	assert_true(data.is_solid(Vector2i(0, 30)), "the deep sea at the west edge is a wall")
	assert_eq(data.surface_at_cell(Vector2i(30, 30)), &"sand", "sand under the feet on the beach")
	assert_eq(data.surface_at_cell(Vector2i(60, 30)), &"grass")
	var shore := Vector2i(22, 28)
	assert_eq(data.surface_at_cell(shore), &"water", "the first cell of the sea is shallows")
	assert_false(data.is_solid(shore), "walkable to the knee")
	assert_true(data.is_solid(Vector2i(19, 28)), "and the deep sea is the edge")


func test_a_door_arrival_stands_at_the_arrival_and_the_door_leads_back_to_the_road() -> void:
	SceneTravel.pending_spawn = "land"
	var scene := await _coast()
	assert_eq(_cell(scene), ARRIVAL, "she arrives one cell inside the door")
	var doors := _doors_to(scene, "strasse")
	assert_eq(doors.size(), 1)
	assert_eq(scene.map.world_to_cell(doors[0].global_position), DOOR_CELL)
	assert_eq(doors[0].get(&"spawn"), "salzweg")


func test_the_coast_holds_the_walk_and_marks_its_entry_without_a_morning() -> void:
	var scene := await _coast()
	assert_not_null(scene)
	assert_true(WorldState.is_quest_started(QUEST), "a game begun here has the walk too")
	assert_eq(WorldState.quest_stage(QUEST), "coast")
	assert_true(Beat.reached("kueste_enter"))
	assert_false(Beat.reached("kueste_view"), "the sea is not seen yet")
	assert_false(Chapter.reached("act7"), "M1 never marks the chapter")
	assert_eq(Chapter.LAST, "act7")


func test_the_first_view_marks_the_beat_once_and_the_flag_is_only_the_cues() -> void:
	var scene := await _coast()
	assert_not_null(scene)
	WorldState.set_flag("coast.sea_seen")
	assert_true(Beat.reached("kueste_view"))
	WorldState.clear_flag("coast.sea_seen")
	WorldState.set_flag("coast.sea_seen")
	assert_true(Beat.reached("kueste_view"), "marked once, kept")


func test_the_things_of_the_coast_are_on_the_map_with_their_cues() -> void:
	var scene := await _coast()
	for cue: String in CUES:
		assert_not_null(_first(scene, cue), cue)
	var rim := _first(scene, "sea_first")
	assert_not_null(rim)
	assert_eq(
		scene.map.world_to_cell(rim.global_position), Vector2i(31, 28), "the rim of the dunes"
	)
	var lighthouse := _first(scene, "lighthouse") as Decor
	assert_eq(lighthouse.sprite_id, "tal/ks_lighthouse")
	assert_eq(lighthouse.lights.size(), 0, "dark: no light, no halo")
	assert_null(lighthouse.get_node_or_null("Emissive"), "and nothing glows in the lantern")


func test_nobody_is_on_the_coast_and_no_prop_has_a_light() -> void:
	var scene := await _coast()
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		var script: Script = node.get_script()
		var path := script.resource_path if script != null else ""
		assert_false(
			path.ends_with("npc_walker.gd"), "no figure on the coast in M1: " + str(node.name)
		)
	assert_eq(scene.get_tree().get_nodes_in_group(&"lamp_props").size(), 0, "no lamp")
	for light in scene.find_children("*", "PointLight2D", true, false):
		assert_false(light.get_parent() is Decor, "no point light on a prop of the coast")


func test_the_beach_of_the_bay_is_free_for_miras_boat() -> void:
	var scene := await _coast()
	var data := scene.map.data
	assert_eq(KuesteScene.FREE_BEACH, FREE_BEACH, "the scene names the same ground as the layout")
	for y in range(FREE_BEACH.position.y - 1, FREE_BEACH.end.y + 1):
		for x in range(FREE_BEACH.position.x - 1, FREE_BEACH.end.x + 1):
			var cell := Vector2i(x, y)
			assert_false(data.is_solid(cell), "walkable at %s" % cell)
			assert_eq(data.surface_at_cell(cell), &"sand", "sand at %s" % cell)
	for placement: Dictionary in data.placements:
		var cell: Vector2i = placement["cell"]
		assert_false(
			Rect2i(FREE_BEACH.position - Vector2i.ONE, FREE_BEACH.size + Vector2i(2, 2)).has_point(
				cell
			),
			"nothing is placed on or beside the free beach: %s at %s" % [placement["prop"], cell]
		)
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion() or not node is Node2D:
			continue
		var at := scene.map.world_to_cell((node as Node2D).global_position)
		var padded := Rect2i(FREE_BEACH.position - Vector2i.ONE, FREE_BEACH.size + Vector2i(2, 2))
		assert_false(padded.has_point(at), "no node on the free beach: %s at %s" % [node.name, at])


func test_the_wind_of_the_coast_blows_the_leaves_to_the_east() -> void:
	var scene := await _coast()
	var leaves := scene.view.world_root.get_node_or_null("Leaves") as CPUParticles2D
	assert_not_null(leaves, "the real world's wind is there")
	assert_gt(leaves.direction.x, 0.0, "it comes from the west, so the leaves drift east")


## The benchmark walks right for 1.6 s and then down for 1.0 s (BenchmarkRunner.PATTERN), sprinting:
## from the start nothing stops her and no door is crossed, so the whole scene scrolls.
func test_the_benchmark_walk_from_the_start_scrolls_the_picture_and_crosses_no_door() -> void:
	var scene := await _coast()
	var from := scene.player.global_position
	Input.action_press(&"sprint")
	for leg: Array in [[&"move_right", 96], [&"move_down", 60]]:
		Input.action_press(leg[0])
		await wait_physics_frames(leg[1])
		Input.action_release(leg[0])
	Input.action_release(&"sprint")
	var moved := scene.player.global_position - from
	assert_gt(moved.x, 100.0, "she ran east")
	assert_gt(moved.y, 60.0, "and south")
	assert_eq(SceneTravel.last_target, "", "no door was crossed")


func test_the_coast_is_in_the_registry_the_smoke_list_and_the_benchmark_with_its_place_name(
) -> void:
	assert_eq(SceneRegistry.path("kueste"), "res://world/levels/akt7/kueste.tscn")
	assert_true("kueste" in SceneRegistry.SMOKE)
	assert_true("kueste" in SceneRegistry.BENCHMARK)
	assert_eq(SceneRegistry.title_key("kueste"), "PLACE_KUESTE")
	assert_eq(tr("PLACE_KUESTE"), "Die Küste")


func test_the_walk_to_the_sea_has_one_stage_with_its_journal_and_no_number() -> void:
	var quest := ContentDB.quest(QUEST)
	assert_not_null(quest)
	assert_eq(quest.first_stage().id, "coast")
	assert_true(quest.stage("coast").is_final(), "the next stages come with the next segments")
	assert_eq(tr("QUEST_MAIN_SEA_WAY_TITLE"), "Zum Meer")
	var line := tr("QUEST_MAIN_SEA_WAY_COAST")
	assert_ne(line, "QUEST_MAIN_SEA_WAY_COAST")
	for digit: String in "0123456789":
		assert_false(line.contains(digit), "numbers are written out")
	for word: String in ["Meer", "Boot", "Mira"]:
		assert_false(line.contains(word), "the journal does not name what lies at the end: " + word)
