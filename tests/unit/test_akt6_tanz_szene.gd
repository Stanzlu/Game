extends GutTest
## Act VI, R11: the dance on the market (docs/akt6/REGIONSBRIEFE.md, O7, O20). Beside the
## fountain lie two smooth floors, only for whoever came back. "Tanzen." turns her round on the
## spot and lets her hop to the song, in play time, and when it is over the facet "aliveness" is
## set and nothing else: no experience, no gold, no thing, no beat and no autosave. One key, no
## beat to hit, no window of time; the player is locked only while she dances, and
## "Bildschirmwackeln" off takes the hop away and leaves the turning. What the cues say is
## tested in test_akt6_tanz.

const MARKT := preload("res://world/levels/akt1/markt.tscn")
var _polls := 0


func before_each() -> void:
	SceneTravel.stay = true
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.ELYSIA)
	WorldState.set_flag("elysia.woke")
	WorldState.set_flag("elysia.returned")
	WorldState.set_flag("elysia.loops")
	Beat.mark("act6_return")
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 3, false)
	Settings.set_value("display.screen_shake", true, false)


func after_each() -> void:
	Settings.set_value("text.auto_advance", false, false)
	Settings.set_value("text.speed", 1, false)
	Settings.set_value("display.screen_shake", true, false)
	SceneTravel.pending_spawn = ""
	SceneTravel.arrival_fade = -1.0
	SceneTravel.stay = false
	SceneTravel.last_target = ""
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _market() -> MarktScene:
	var scene: MarktScene = MARKT.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	return scene


func _floors(scene: GameScene) -> Array[Node]:
	var found: Array[Node] = []
	for node in scene.map.entities.get_children():
		if node.is_queued_for_deletion():
			continue
		if node.has_meta(&"cue") and node.get_meta(&"cue") == "dance_floor":
			found.append(node)
	return found


func _confirm() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)


## Talks to the floor as the player does and picks the answer; returns once the box is closed.
func _talk_and_choose(scene: GameScene, floor_index: int, answer: String) -> void:
	var floors := _floors(scene)
	(floors[floor_index].get_node("Interactable") as Interactable).interacted.emit(scene.player)
	var next := [false]
	var closed := func() -> bool:
		_polls += 1
		if scene.dialogue_box.is_open():
			if not next[0] and BoxAnswers.pick(scene.dialogue_box, answer):
				next[0] = true
			elif _polls % 6 == 0:
				_confirm()
		return next[0] and not scene.dialogue_box.is_open()
	assert_true(await wait_until(closed, 30.0), "the conversation ends")


## Moves the two lines after the dance on until the box is closed.
func _through(scene: GameScene) -> void:
	await wait_physics_frames(5)
	var closed := func() -> bool:
		_polls += 1
		if scene.dialogue_box.is_open() and _polls % 6 == 0:
			_confirm()
		return not scene.dialogue_box.is_open()
	assert_true(await wait_until(closed, 30.0), "the lines after the dance end")
	await wait_physics_frames(2)


## Everything the game remembers, but for the play time and the flags that are the dance's own.
func _written_down() -> String:
	var state := WorldState.state.to_dict()
	state.erase("playtime_seconds")
	return JSON.stringify(state)


# --- The floors ---------------------------------------------------------------------------------


func test_the_market_has_two_floors_mirrored_around_the_axis_for_whoever_is_back() -> void:
	var scene := await _market()
	var floors := _floors(scene)
	assert_eq(floors.size(), 2, "the market stands twice")
	var cells: Array[Vector2i] = []
	for node in floors:
		cells.append(scene.map.world_to_cell(node.global_position))
	assert_eq(cells[0].y, cells[1].y, "on the same row")
	assert_eq(cells[0].x + cells[1].x, 60, "mirrored around the axis of the market")


func test_whoever_has_not_come_back_finds_no_floor_and_no_dance() -> void:
	WorldState.clear_flag("elysia.returned")
	var scene := await _market()
	assert_eq(_floors(scene).size(), 0, "the floor is not there")
	assert_null(scene.get_node_or_null("MarketDance"), "and nothing watches for a dance")


# --- The dance ----------------------------------------------------------------------------------


func test_dancing_turns_her_round_and_sets_the_facet_and_nothing_else() -> void:
	var scene := await _market()
	var before := _written_down()
	var kept_beats := WorldState.state.flags.keys().filter(
		func(flag: String) -> bool: return flag.begins_with("beat.")
	)
	await _talk_and_choose(scene, 0, "Tanzen.")
	# she dances: locked, and the facing goes round
	var seen := {}
	var locked := [false]
	var hopped := [false]
	var done := func() -> bool:
		if scene.player.is_locked():
			locked[0] = true
			seen[scene.player.facing] = true
		if scene.player.sprite.position.y != 0.0:
			hopped[0] = true
		return WorldState.has_flag("elysia.danced")
	assert_true(await wait_until(done, 30.0), "the dance ends by itself")
	assert_true(locked[0], "she was held while she danced")
	assert_true(hopped[0], "and she hopped with the shake on")
	assert_gte(seen.size(), 4, "she turned to every side")
	assert_true(WorldState.has_facet("aliveness"), "the facet is set")
	await _through(scene)
	assert_false(scene.player.is_locked(), "and she is free again")
	assert_eq(scene.player.sprite.position.y, 0.0, "the hop is over")
	# what it gave: nothing but the facet and its own flags
	WorldState.state.facets.erase("aliveness")
	WorldState.clear_flag("elysia.danced")
	assert_eq(_written_down(), before, "no experience, no gold, no thing, nothing else")
	var beats_after := WorldState.state.flags.keys().filter(
		func(flag: String) -> bool: return flag.begins_with("beat.")
	)
	assert_eq(beats_after, kept_beats, "no beat, so no autosave")


func test_the_dance_can_be_danced_again_and_the_floor_remembers() -> void:
	var scene := await _market()
	await _talk_and_choose(scene, 0, "Tanzen.")
	assert_true(await wait_until(func() -> bool: return WorldState.has_flag("elysia.danced"), 30.0))
	await _through(scene)
	await _talk_and_choose(scene, 1, "Tanzen.")
	var again := [0]
	var turning := func() -> bool:
		if scene.player.is_locked():
			again[0] += 1
		return again[0] > 10
	assert_true(await wait_until(turning, 30.0), "the second floor dances as well")


func test_walking_on_dances_nothing() -> void:
	var scene := await _market()
	await _talk_and_choose(scene, 0, "Weitergehen.")
	await wait_physics_frames(60)
	assert_false(scene.player.is_locked())
	assert_false(WorldState.has_flag("elysia.danced"))
	assert_false(WorldState.has_facet("aliveness"))


func test_with_the_shake_off_she_turns_but_does_not_hop() -> void:
	Settings.set_value("display.screen_shake", false, false)
	var scene := await _market()
	await _talk_and_choose(scene, 0, "Tanzen.")
	var hopped := [false]
	var done := func() -> bool:
		if scene.player.sprite.position.y != 0.0:
			hopped[0] = true
		return WorldState.has_flag("elysia.danced")
	assert_true(await wait_until(done, 30.0))
	assert_false(hopped[0], "no hop without the shake")
	assert_true(WorldState.has_facet("aliveness"), "the dance is the same")


func test_a_wish_left_over_from_a_closed_game_is_not_a_wish_of_this_visit() -> void:
	WorldState.set_flag("elysia.dance_asked")
	var scene := await _market()
	await wait_physics_frames(30)
	assert_false(WorldState.has_flag("elysia.dance_asked"), "the market forgot it")
	assert_false(scene.player.is_locked(), "and nobody dances on loading")


func test_the_aliveness_has_its_readers_and_two_setters() -> void:
	# the setters: the basin (R3) and the dance (R11); the readers: the host and the gardener
	var dance := FileAccess.get_file_as_string("res://world/levels/akt6/market_dance.gd")
	assert_true(dance.contains('WorldState.set_facet("aliveness")'))
	var garden := FileAccess.get_file_as_string("res://content/dialogue/akt6/garten.dialogue")
	assert_true(garden.contains('set_facet("aliveness")'), "the basin is the first setter")
	var host := FileAccess.get_file_as_string("res://content/dialogue/akt6/aufstehen.dialogue")
	assert_true(host.contains('has_facet("aliveness")'), "the host reads it")
	assert_true(garden.contains('has_facet("aliveness")'), "the gardener reads it")
