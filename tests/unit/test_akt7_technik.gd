extends GutTest
## Act VII, segment M1: the technique of the coast (docs/akt7/REGIONSBRIEFE.md, O2). Sand is a
## surface of its own with its own steps (the fallback would have been dirt), and the map text
## reads it. The baker's materials sand and sea are tested in tools/art/test_bake_coast.py.

const LEGEND := {
	"tile_size": 16,
	"symbols":
	{
		".": {"atlas": [0, 0], "surface": "grass"},
		"s": {"atlas": [2, 0], "surface": "sand", "paint": "sand"},
		"z": {"atlas": [5, 0], "surface": "water", "paint": "sea"},
		"Z": {"atlas": [5, 0], "surface": "water", "solid": true, "paint": "sea"},
	},
}


func test_sand_has_steps_of_its_own_and_all_of_its_variants() -> void:
	assert_eq(FootstepPlayer.SURFACE_SOUNDS[&"sand"], "footstep_sand")
	var stream := SoundBank.stream("footstep_sand") as AudioStreamRandomizer
	assert_eq(stream.streams_count, SoundBank.MAX_VARIANTS, "eight variants, like every surface")
	var other := SoundBank.stream("footstep_dirt") as AudioStreamRandomizer
	assert_ne(stream.get_stream(0), other.get_stream(0), "not the dirt's steps under another name")


func test_sand_walks_softly_between_grass_and_dirt_and_the_ground_stays_within_six_decibels(
) -> void:
	var levels := FootstepPlayer.SURFACE_DB
	for column: int in [0, 1]:
		var sand: float = levels[&"sand"][column]
		assert_gte(sand, float(levels[&"grass"][column]), "not softer than grass")
		assert_lte(sand, float(levels[&"dirt"][column]), "not harder than dirt")
		var low := 99.0
		var high := -99.0
		for surface: StringName in [&"grass", &"dirt", &"sand", &"stone", &"wood", &"puddle"]:
			low = minf(low, float(levels[surface][column]))
			high = maxf(high, float(levels[surface][column]))
		assert_lte(high - low, 6.0, "ground levels within 6 dB (%s)" % ["walk", "run"][column])


func test_a_footstep_on_sand_plays_its_own_sound() -> void:
	WorldState.set_ui_mode(GameState.UiMode.REAL)
	var player := FootstepPlayer.new()
	add_child_autofree(player)
	player.play_surface(&"sand", false)
	var stream := player.stream as AudioStreamRandomizer
	assert_eq(stream, SoundBank.stream("footstep_sand"))
	assert_eq(player.volume_db, FootstepPlayer.SURFACE_DB[&"sand"].x)
	player.stop()


func test_the_map_text_reads_sand_and_the_shallow_sea_as_ground_and_the_deep_sea_as_a_wall(
) -> void:
	var data := MapData.parse("Zzs..\nZzs..", LEGEND, "t")
	assert_eq(data.surface_at_cell(Vector2i(2, 0)), &"sand")
	assert_false(data.is_solid(Vector2i(2, 0)), "the beach is walked on")
	assert_eq(
		data.surface_at_cell(Vector2i(1, 0)), &"water", "the shallows are water under the feet"
	)
	assert_false(data.is_solid(Vector2i(1, 0)), "walkable up to the knee")
	assert_true(data.is_solid(Vector2i(0, 0)), "and the deep sea behind it is the edge")
	assert_eq(data.surface_at_cell(Vector2i(4, 1)), &"grass")


func test_running_on_sand_raises_dust_like_on_dirt() -> void:
	var source := FileAccess.get_file_as_string("res://world/fx/footstep_fx.gd")
	assert_true(source.contains('surface == &"sand"'), "the dust of a run on sand")
