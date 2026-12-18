"""Tests of the coast's baker materials, sand and sea (Act VII, M1): python3 -m unittest discover -s tools/art.

Needs numpy (a dev-only dependency); without it the tests are skipped, like the audio levels in tools/check.sh."""
import math
import os
import tempfile
import unittest

try:
    import numpy as np
    import bake_ground
    import mapfile
except ImportError:  # pragma: no cover
    np = None

SHORE = 16  # the first sand column of the test coast; the sea lies west of it
HEAD = """[meta]
style = "tal"
ground = "res://assets/generated/maps/test_coast_ground.png"
[legend]
. = {"atlas": [0, 0], "surface": "grass", "paint": "grass"}
s = {"atlas": [2, 0], "surface": "sand", "paint": "sand"}
z = {"atlas": [5, 0], "surface": "water", "paint": "sea"}
Z = {"atlas": [5, 0], "surface": "water", "solid": true, "paint": "sea"}
y = {"atlas": [6, 0], "surface": "wood", "paint": "planks_h"}
[map]
"""


def _rows():
    """A coast 48 cells wide and 24 high: deep sea, shallows, sand, grass; a pier of planks across the shallows."""
    rows = []
    for y in range(24):
        shore = SHORE + int(round(1.5 * math.sin(y / 3.0)))
        row = ""
        for x in range(48):
            if x < shore - 3:
                c = "Z"
            elif x < shore:
                c = "z"
            elif x < shore + 9:
                c = "s"
            else:
                c = "."
            if 10 <= y <= 12 and x < shore + 2:
                c = "y"
            row += c
        rows.append(row)
    return rows


def _colors(pixels):
    return {tuple(int(v) for v in p[:3]) for p in pixels.reshape(-1, pixels.shape[-1])}


@unittest.skipIf(np is None, "numpy is missing")
class CoastBakeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.mkdtemp()
        cls.path = os.path.join(cls.dir, "test_coast.txt")
        with open(cls.path, "w", encoding="utf-8", newline="\n") as f:
            f.write(HEAD + "\n".join(_rows()) + "\n")
        meta, symbols, rows = mapfile.parse_map(cls.path)
        cls.rows = rows
        cls.ground, cls.water = bake_ground.Baker(meta, symbols, rows, mapfile.DEFAULT_SEED).bake()

    def _block(self, image, x0, x1, y0, y1):
        t = mapfile.T
        return image[y0 * t:y1 * t, x0 * t:x1 * t]

    def test_the_new_materials_come_last_so_that_the_old_ones_keep_their_numbers(self):
        self.assertEqual(bake_ground.MATERIALS[-2:], ["sand", "sea"])
        self.assertEqual(bake_ground.MATERIALS.index("field"), 14)

    def test_the_legend_paints_sand_and_sea_and_the_surface_is_sand(self):
        _, symbols, _ = mapfile.parse_map(self.path)
        self.assertEqual(mapfile.paint_of("s", symbols), "sand")
        self.assertEqual(mapfile.paint_of("z", symbols), "sea")
        self.assertEqual(mapfile.paint_of("Z", symbols), "sea")
        self.assertEqual(symbols["s"]["surface"], "sand")

    def test_the_middle_of_the_beach_is_painted_only_in_the_sand_ramp(self):
        block = self._block(self.ground, SHORE + 3, SHORE + 7, 2, 8)
        sand = {tuple(int(v) for v in c) for c in bake_ground.SAND}
        self.assertLessEqual(_colors(block[..., :3].copy()), sand)

    def test_the_deep_sea_is_painted_only_in_the_sea_ramp_and_is_dark(self):
        block = self._block(self.ground, 1, SHORE - 7, 2, 8)
        sea = {tuple(int(v) for v in c) for c in bake_ground.SEA}
        self.assertLessEqual(_colors(block[..., :3].copy()), sea)
        mean = block[..., :3].mean(axis=(0, 1))
        self.assertLess(mean[0], 60.0, "deep blue, not green or grey")
        self.assertGreater(mean[2], mean[0] + 30.0)

    def test_the_shallows_are_lighter_than_the_deep(self):
        t = mapfile.T
        row = 3
        deep = self.ground[row * t:(row + 1) * t, 2 * t:4 * t, :3].mean()
        shore = SHORE + int(round(1.5 * math.sin(row / 3.0)))
        shallow = self.ground[row * t:(row + 1) * t, (shore - 2) * t:(shore - 1) * t, :3].mean()
        self.assertGreater(shallow, deep + 20.0)

    def test_the_foam_is_a_line_at_the_sand_and_it_is_the_brightest_part(self):
        t = mapfile.T
        row = 20
        shore = SHORE + int(round(1.5 * math.sin(row / 3.0)))
        strip = self.ground[row * t:(row + 1) * t, (shore - 1) * t:(shore + 1) * t, :3]
        sea = bake_ground.SEA
        foam = tuple(int(v) for v in sea[-1])
        self.assertTrue((strip == np.array(foam)).all(axis=-1).any(), "the foam colour shows at the sand")

    def test_the_water_mask_holds_the_sea_and_nothing_else(self):
        sea_block = self._block(self.water, 1, SHORE - 6, 2, 8)
        self.assertTrue((sea_block[..., 0] == 255).all(), "the sea moves with the water shader")
        sand_block = self._block(self.water, SHORE + 3, SHORE + 7, 2, 8)
        self.assertTrue((sand_block[..., 0] == 0).all(), "the sand lies still")
        grass_block = self._block(self.water, SHORE + 12, 46, 2, 8)
        self.assertTrue((grass_block[..., 0] == 0).all())
        self.assertGreater(float(sea_block[..., 1].mean()), 100.0, "the deep channel: open sea is deep")

    def test_the_pier_is_wood_over_the_sea(self):
        t = mapfile.T
        planks = self.ground[11 * t:12 * t, 3 * t:5 * t, :3]
        self.assertGreater(planks[..., 0].mean(), planks[..., 2].mean() + 20.0, "planks are brown, not blue")

    def test_a_bake_is_the_same_twice(self):
        meta, symbols, rows = mapfile.parse_map(self.path)
        again, _ = bake_ground.Baker(meta, symbols, rows, mapfile.DEFAULT_SEED).bake()
        self.assertTrue((again == self.ground).all())

    def test_a_map_without_sand_and_sea_bakes_as_before(self):
        """The maps of the acts before have no sand and no sea; the labels the baker adds stay empty for them."""
        meta, symbols, rows = mapfile.parse_map(self.path)
        grass_only = ["." * len(rows[0]) for _ in rows]
        baker = bake_ground.Baker(meta, symbols, grass_only, mapfile.DEFAULT_SEED)
        baker.bake()
        for name in ("sand", "sea"):
            self.assertFalse((baker.lab == bake_ground.M[name]).any(), name)


if __name__ == "__main__":
    unittest.main()
