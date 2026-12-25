class_name HeroLook
extends RefCounted
## How the hero looks (Game Bible section 6: the player chooses the appearance; "am Anfang: wenige
## perfekte, symmetrische Charakteroptionen"). Four start looks, picked once at "Neues Spiel": the
## default and three that change the jacket and the skin of the one player sheet. The choice is a
## flag (`hero.look_1` to `hero.look_3`; none means the default), so it is saved and loaded with
## everything else and changes nothing in the story. The recolour is made once per look at runtime
## from the sheet's own palette and cached.

const FLAGS: PackedStringArray = ["", "hero.look_1", "hero.look_2", "hero.look_3"]
## Translation keys of the rows in the menu, in the order of FLAGS.
const NAME_KEYS: PackedStringArray = ["LOOK_0", "LOOK_1", "LOOK_2", "LOOK_3"]
## Palette swaps per look (index 0 is the original): colour of the sheet to colour it gets.
const SWAPS: Array[Dictionary] = [
	{},
	{
		Color8(99, 193, 184): Color8(240, 200, 120),
		Color8(49, 135, 146): Color8(200, 140, 60),
		Color8(39, 88, 110): Color8(150, 96, 48),
		Color8(33, 55, 77): Color8(96, 62, 40),
	},
	{
		Color8(99, 193, 184): Color8(214, 150, 190),
		Color8(49, 135, 146): Color8(166, 70, 130),
		Color8(39, 88, 110): Color8(110, 46, 92),
		Color8(33, 55, 77): Color8(70, 36, 66),
		Color8(193, 122, 99): Color8(150, 92, 70),
		Color8(231, 172, 137): Color8(184, 128, 98),
	},
	{
		Color8(99, 193, 184): Color8(170, 210, 130),
		Color8(49, 135, 146): Color8(96, 160, 84),
		Color8(39, 88, 110): Color8(60, 110, 72),
		Color8(33, 55, 77): Color8(38, 70, 56),
		Color8(193, 122, 99): Color8(120, 76, 58),
		Color8(231, 172, 137): Color8(160, 108, 82),
	},
]

static var _cache: Dictionary = {}


## The look in the current game (0 is the default).
static func current() -> int:
	for index in range(1, FLAGS.size()):
		if WorldState.has_flag(FLAGS[index]):
			return index
	return 0


## Sets the look of the current game (the flags of the others are cleared).
static func choose(index: int) -> void:
	for i in range(1, FLAGS.size()):
		if i != index and WorldState.has_flag(FLAGS[i]):
			WorldState.clear_flag(FLAGS[i])
	if index > 0 and index < FLAGS.size():
		WorldState.set_flag(FLAGS[index])


## The sheet texture in the colours of `index` (the texture itself for 0).
static func recolored(source: Texture2D, index: int) -> Texture2D:
	if index <= 0 or index >= SWAPS.size() or source == null:
		return source
	var key := "%s#%d" % [source.resource_path, index]
	if _cache.has(key):
		return _cache[key]
	var image := source.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var swaps := SWAPS[index]
	var table := {}
	for from: Color in swaps:
		table[from.to_rgba32()] = (swaps[from] as Color)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a <= 0.0:
				continue
			var hit: Variant = table.get(Color(pixel.r, pixel.g, pixel.b, 1.0).to_rgba32())
			if hit != null:
				var to: Color = hit
				image.set_pixel(x, y, Color(to.r, to.g, to.b, pixel.a))
	var texture := ImageTexture.create_from_image(image)
	_cache[key] = texture
	return texture
