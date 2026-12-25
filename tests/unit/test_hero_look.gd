extends GutTest
## The hero's start look (Game Bible section 6: a few perfect, symmetric options at the start).
## Four looks, saved as flags, a recoloured copy of the player sheet for the three others.

const SHEET := preload("res://entities/character/sheet_player_look.tres")
const JACKET := Color8(49, 135, 146)


func before_each() -> void:
	WorldState.new_game()


func after_each() -> void:
	WorldState.new_game()


func test_the_default_look_is_the_sheet_itself() -> void:
	assert_eq(HeroLook.current(), 0)
	assert_eq(HeroLook.recolored(SHEET.texture, 0), SHEET.texture)


func test_a_choice_is_a_flag_and_replaces_the_one_before() -> void:
	HeroLook.choose(2)
	assert_eq(HeroLook.current(), 2)
	assert_true(WorldState.has_flag("hero.look_2"))
	HeroLook.choose(3)
	assert_eq(HeroLook.current(), 3)
	assert_false(WorldState.has_flag("hero.look_2"))
	HeroLook.choose(0)
	assert_eq(HeroLook.current(), 0)
	assert_false(WorldState.has_flag("hero.look_3"))


func test_the_other_looks_change_the_jacket_and_keep_the_shape() -> void:
	var base := SHEET.texture.get_image()
	base.convert(Image.FORMAT_RGBA8)
	var first_jacket := Vector2i(-1, -1)
	for y in base.get_height():
		for x in base.get_width():
			if base.get_pixel(x, y).is_equal_approx(JACKET):
				first_jacket = Vector2i(x, y)
				break
		if first_jacket.x >= 0:
			break
	assert_gt(first_jacket.x, -1, "the jacket colour is on the sheet")
	for index in range(1, HeroLook.FLAGS.size()):
		var texture := HeroLook.recolored(SHEET.texture, index)
		var image := texture.get_image()
		assert_eq(image.get_size(), base.get_size())
		assert_false(image.get_pixelv(first_jacket).is_equal_approx(JACKET), "look %d" % index)
		assert_eq(image.get_pixelv(Vector2i(0, 0)).a, base.get_pixelv(Vector2i(0, 0)).a)
		assert_eq(HeroLook.recolored(SHEET.texture, index), texture, "cached")


func test_the_sheet_builds_frames_for_every_look() -> void:
	for index in HeroLook.FLAGS.size():
		var frames := SHEET.build_frames(index)
		assert_true(frames.has_animation(CharacterSheet.animation_name("idle", Facing.Dir.S)))
	assert_ne(SHEET.build_frames(0), SHEET.build_frames(1))


func test_every_look_has_a_name() -> void:
	for key in HeroLook.NAME_KEYS:
		assert_ne(tr(key), key)
	assert_eq(HeroLook.NAME_KEYS.size(), HeroLook.FLAGS.size())
	assert_eq(HeroLook.SWAPS.size(), HeroLook.FLAGS.size())


func test_the_menu_emits_the_row_that_was_picked() -> void:
	var menu := AppearanceMenu.new()
	add_child_autofree(menu)
	menu.open()
	await wait_process_frames(3)
	var picked := [-1]
	menu.chosen.connect(func(index: int) -> void: picked[0] = index)
	var buttons := menu.list.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), HeroLook.FLAGS.size() + 1, "the looks and Back")
	(buttons[2] as Button).pressed.emit()
	assert_eq(picked[0], 2)
