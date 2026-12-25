extends GutTest
## Act VII, segment M3: the boat (docs/akt7/REGIONSBRIEFE.md, O4 to O6, O20). The model has
## inertia, the sail and the helm matter but nothing is a failure, the sea carries the boat on
## if nobody steers, "more time" and the pace calm the swell, and the scene shows it with a
## sprite in three pictures and a camera that never shakes.

const MEER := preload("res://world/levels/akt7/meer.tscn")
const QUEST := "main_sea_way"


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)


func after_each() -> void:
	SceneTravel.stay = false
	WorldState.new_game()
	Settings.set_value("access.timing", 0, false)
	Settings.set_value("access.encounter_speed", 0, false)


func _run(model: BoatModel, seconds: float, steer: Vector2, sail: bool) -> void:
	var delta := 1.0 / 60.0
	for i in int(seconds / delta):
		model.step(delta, steer, sail)


# --- The model -------------------------------------------------------------------------------


func test_the_sea_carries_the_boat_on_when_nobody_steers() -> void:
	var model := BoatModel.new()
	_run(model, 20.0, Vector2.ZERO, false)
	assert_gt(
		model.progress, BoatModel.DRIFT_PROGRESS * 19.0, "at least the drift, whatever happens"
	)
	assert_lt(model.position.x, -200.0, "and it went west, to the sea")


func test_the_sail_makes_the_boat_faster_and_the_wind_across_the_most() -> void:
	var loose := BoatModel.new()
	var sailed := BoatModel.new()
	_run(loose, 12.0, Vector2.ZERO, false)
	_run(sailed, 12.0, Vector2.ZERO, true)
	assert_gt(sailed.progress, loose.progress, "the held sail brings way")
	var across := Vector2(-BoatModel.WIND_TO.y, BoatModel.WIND_TO.x)
	assert_gt(BoatModel.wind_factor(across), BoatModel.wind_factor(-BoatModel.WIND_TO), "across")
	assert_gt(BoatModel.wind_factor(-BoatModel.WIND_TO), 0.5, "straight into the wind it works")


func test_the_boat_turns_with_a_limit_and_keeps_gliding_when_the_keys_are_let_go() -> void:
	var model := BoatModel.new()
	_run(model, 3.0, Vector2.ZERO, true)
	var speed := model.velocity.length()
	model.step(1.0 / 60.0, Vector2.DOWN, true)
	assert_lt(
		absf(model.heading.angle_to(Vector2.LEFT)),
		BoatModel.TURN_RATE / 60.0 + 0.001,
		"a small turn per tick"
	)
	var heading := model.heading
	_run(model, 0.1, Vector2.ZERO, true)
	assert_almost_eq(model.heading.angle_to(heading), 0.0, 0.0001, "no key, no turn")
	assert_gt(model.velocity.length(), speed * 0.8, "it keeps its way for a while")


func test_a_wave_costs_way_never_the_boat_and_the_count_never_goes_down() -> void:
	var model := BoatModel.new()
	var last := 0.0
	var delta := 1.0 / 60.0
	for i in 3000:
		model.step(delta, Vector2.RIGHT, i % 3 == 0)  # steering against the goal, a rough hand
		assert_gte(model.progress, last, "progress only grows")
		last = model.progress
	assert_gt(model.progress, 0.0)


func test_more_time_and_a_calmer_pace_calm_the_swell() -> void:
	Settings.set_value("access.timing", 0, false)
	var normal := BoatModel.stretch()
	Settings.set_value("access.timing", 2)
	assert_gt(BoatModel.stretch(), normal, "more time stretches the swell")
	assert_lte(BoatModel.stretch(), 4.0)


func test_the_swell_gives_three_pictures_and_changes_slowly() -> void:
	var model := BoatModel.new()
	var seen := {}
	var flips := 0
	var last := 99
	var delta := 1.0 / 60.0
	for i in 1800:
		model.step(delta, Vector2.ZERO, false)
		seen[model.roll()] = true
		if model.roll() != last:
			flips += 1
			last = model.roll()
	assert_eq(seen.size(), 3, "bow up, level, stern up")
	assert_lt(flips, 40, "thirty seconds of swell do not flicker (no strobe)")


# --- The scene -----------------------------------------------------------------------------------


func test_the_scene_has_no_figure_on_foot_a_boat_and_nothing_to_save_in_the_middle() -> void:
	WorldState.start_quest(QUEST)
	var scene: MeerScene = MEER.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	assert_null(scene.player)
	assert_not_null(scene.boat)
	assert_false(scene.is_saveable(), "a section is never saved in the middle (O16)")
	assert_eq(WorldState.quest_stage(QUEST), "boat", "the stage of the walk")
	assert_true(WorldState.has_flag("beat.sea_start"))


func test_a_section_ends_by_itself_without_a_single_key() -> void:
	WorldState.start_quest(QUEST)
	var scene: MeerScene = MEER.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(2)
	var ended := [false]
	scene.section_done.connect(func() -> void: ended[0] = true)
	var delta := 1.0 / 60.0
	for i in int(120.0 / delta):
		scene.advance(delta, Vector2.ZERO, false)
		if ended[0]:
			break
	assert_true(ended[0], "the sea carries the boat to the end of the stretch")
	assert_true(WorldState.has_flag("beat.sea_section_1"))


func test_the_camera_follows_the_boat_and_the_screen_never_shakes() -> void:
	var scene: MeerScene = MEER.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(2)
	assert_eq(scene.view.target, scene.boat)
	assert_false(scene.view.bounds.has_area(), "open water, no bounds")
	scene.advance(1.0 / 60.0, Vector2.ZERO, true)
	assert_eq(scene.boat.position, scene.model.position)


func test_the_quest_has_the_boat_and_fog_stages_and_the_journal_helps_with_the_steering() -> void:
	var quest := ContentDB.quest(QUEST)
	assert_false(quest.stage("boat").is_final())
	assert_false(quest.stage("fog").is_final())
	assert_false(quest.stage("swell").is_final())
	assert_false(quest.stage("open").is_final())
	assert_true(quest.stage("done").is_final())
	assert_false(quest.stage("mira").is_final())
	var help := tr("QUEST_MAIN_SEA_WAY_BOAT")
	assert_ne(help, "QUEST_MAIN_SEA_WAY_BOAT")
	for word: String in ["Pfeiltasten", "Segel", "Welle"]:
		assert_true(help.contains(word), word)
	for digit: String in "0123456789":
		assert_false(help.contains(digit))
