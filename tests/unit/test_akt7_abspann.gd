extends GutTest
## Act VII, segment M9: the credits (docs/akt7/REGIONSBRIEFE.md, O18, O19). After the quiet end of
## the act: black, one line out of the game (no tools, no licences, no names), skippable with any
## key, then the title without a line, the beat `act7_credits` and the start menu; the start menu
## says a new closing line from the end of the act on; a game closed in between plays the credits
## on its first entry in the house.

const HAUS := preload("res://world/levels/slice/haus.tscn")
var _polls := 0


func before_each() -> void:
	SceneTravel.stay = true
	Credits.menu_scene = ""
	WorldState.new_game()
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	Settings.set_value("text.auto_advance", false, false)


func after_each() -> void:
	Credits.menu_scene = Credits.MAIN_MENU
	SceneTravel.stay = false
	WorldState.new_game()
	ScreenFade.fade_in(0.0)
	get_tree().paused = false


func _press() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"ui_accept"
		event.pressed = pressed
		Input.parse_input_event(event)


func test_the_line_is_one_line_of_the_game_and_the_menu_closes_with_a_new_one() -> void:
	assert_ne(tr("CREDITS_QUOTE"), "CREDITS_QUOTE")
	assert_ne(tr("END_OF_GAME"), "END_OF_GAME")
	assert_ne(tr("END_OF_GAME"), tr("END_OF_SLICE"), "not the prototype's line any more")
	for never: String in ["Godot", "GUT", "Lizenz", "CC0", "selbst erzeugt"]:
		assert_false(tr("CREDITS_QUOTE").contains(never), never)
	assert_false(tr("CREDITS_QUOTE").is_empty())


func test_the_quote_card_fades_in_and_any_key_skips_it_once_it_is_visible() -> void:
	var card := QuoteCard.play(self, "CREDITS_QUOTE")
	var done := [false]
	card.finished.connect(func() -> void: done[0] = true)
	await wait_physics_frames(2)
	assert_eq(card.label.text, tr("CREDITS_QUOTE"))
	var early := InputEventKey.new()
	early.keycode = KEY_SPACE
	early.pressed = true
	card._unhandled_input(early)
	assert_false(done[0], "invisible yet: a key does not skip")
	card.label.modulate.a = 1.0
	card._unhandled_input(early)
	assert_true(done[0], "a key skips it")


func test_the_credits_are_due_between_the_end_of_the_act_and_their_own_end() -> void:
	assert_false(Credits.due())
	Beat.mark("act7_home")
	assert_true(Credits.due())
	Beat.mark("act7_credits")
	assert_false(Credits.due())


func test_a_game_closed_before_the_credits_ended_plays_them_in_the_house_to_the_beat() -> void:
	WorldState.start_quest("main_sea_way")
	for next: String in ["boat", "fog", "swell", "open", "home", "done"]:
		WorldState.advance_quest("main_sea_way", next)
	Beat.mark("act7_morning")
	Beat.mark("act7_home")
	var scene: HausScene = HAUS.instantiate()
	add_child_autofree(scene)
	await wait_physics_frames(3)
	assert_not_null(scene.get_node_or_null("Credits"), "they wait in the house")
	var reached: bool = await wait_until(
		func() -> bool:
			_polls += 1
			if _polls % 6 == 0:
				_press()
			return Beat.reached("act7_credits"),
		60.0
	)
	assert_true(reached, "the line, the title and the beat")
	assert_false(Credits.due())
