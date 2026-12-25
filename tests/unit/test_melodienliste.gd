extends GutTest
## The melodies at home (Game Bible section 31; Nachspiel): a music box in the house, once the
## shelves hang, lists the tunes the player has heard and plays one on a pick. Tunes not heard are
## not listed, nothing counts.

const HAUS := preload("res://world/levels/slice/haus.tscn")


func before_each() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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


func _boxes(scene: GameScene) -> Array:
	var found := []
	for node in scene.map.entities.get_children():
		if node is MelodyBox and not node.is_queued_for_deletion():
			found.append(node)
	return found


func test_only_heard_tunes_are_listed_in_the_order_of_the_journey() -> void:
	assert_eq(MelodyMenu.heard().size(), 0)
	WorldState.set_flag("melody.sea_song")
	WorldState.set_flag("melody.child_hum")
	var names: Array = []
	for tune in MelodyMenu.heard():
		names.append(tune["sound"])
	assert_eq(names, ["child_hum", "sea_song"])


func test_every_tune_has_a_sound_a_row_and_a_caption() -> void:
	for tune in MelodyMenu.TUNES:
		var sound := str(tune["sound"])
		if not sound.is_empty():
			assert_true(
				ResourceLoader.exists("res://assets/generated/sfx/%s_0.wav" % sound),
				"sound " + sound
			)
			assert_true(sound in AudioDirector.CAPTIONS, "caption for " + sound)
		assert_ne(tr(str(tune["key"])), str(tune["key"]), "translated: " + str(tune["key"]))
		assert_true(GameState.is_flag_id(str(tune["flag"])))


func test_the_box_stands_only_with_the_shelves() -> void:
	var bare: HausScene = HAUS.instantiate()
	bare.mira_after = 120.0
	add_child_autofree(bare)
	await wait_physics_frames(3)
	assert_eq(_boxes(bare).size(), 0)
	bare.queue_free()
	await wait_physics_frames(2)
	WorldState.set_flag("house.shelves")
	WorldState.set_flag("house.mira_visited")
	var scene: HausScene = HAUS.instantiate()
	scene.mira_after = 120.0
	add_child_autofree(scene)
	await wait_physics_frames(3)
	assert_eq(_boxes(scene).size(), 1)


func test_the_menu_has_a_row_per_heard_tune_and_back() -> void:
	WorldState.set_flag("melody.child_hum")
	WorldState.set_flag("melody.mira_whistle")
	var menu := MelodyMenu.new()
	add_child_autofree(menu)
	menu.open()
	await wait_process_frames(3)
	var buttons := menu.list.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), 3, "two tunes and Back")
	menu.close()


func test_there_are_twelve_melodies_in_the_game() -> void:
	assert_eq(
		MelodyMenu.TUNES.size() + 1,
		Collection.MELODIES_TOTAL,
		"ten sounds, the theme, and the garden's perfect loop"
	)
