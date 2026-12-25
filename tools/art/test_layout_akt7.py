"""Tests of the Act VII map generator (standard library only): python3 -m unittest discover -s tools/art."""
import math
import os
import re
import struct
import unittest
from collections import deque

import layout_akt7_maps as layout
import mapfile

KUESTE = os.path.join(mapfile.ROOT, "content", "maps", "kueste.txt")
DIALOGUE = os.path.join(mapfile.ROOT, "content", "dialogue", "akt7", "weg.dialogue")
DIALOGUE_RES = "res://content/dialogue/akt7/weg.dialogue"
# ground cells a person can stand on: grass, the cart track, sand, the shallows of the sea and the planks of the pier
STANDABLE = set(".,szy")
# the spots of the coast, each once on the map (the rest of the letters are scattered)
NAMED = "Dd@12LA"
# the cues of the map by glyph (the contract of M1)
CUES = {"1": "sea_first", "2": "pier", "L": "lighthouse", "A": "net", "K": "crate"}
MIRA = os.path.join(mapfile.ROOT, "content", "dialogue", "akt7", "mira.dialogue")
MIRA_RES = "res://content/dialogue/akt7/mira.dialogue"
CAMP_CUES = {"B": "boat", "P": "planks", "O": "barrel", "S": "sail", "N": "mira_meet"}
# M11, what lies on the coast to be found: the furrow of a keel, a shell scatter with a splinter, a cork in the weed
FIND_CUES = {"F": "keel_furrow", "V": "shell_splinter", "f": "weed_float"}
SAMMLUNG = os.path.join(mapfile.ROOT, "content", "dialogue", "akt7", "sammlung.dialogue")
SAMMLUNG_RES = "res://content/dialogue/akt7/sammlung.dialogue"
# a prop with a collision shape: what the benchmark's walk must not meet and what M2's ground must be free of
SOLID_PROPS = set("TCuRrLAQK")


def _map():
    meta, symbols, rows = mapfile.parse_map(KUESTE)
    return meta, symbols, rows


def _ground(symbols, glyph):
    return symbols[glyph].get("ground", glyph)


def _spots(rows):
    found = {}
    for y, row in enumerate(rows):
        for x, glyph in enumerate(row):
            found.setdefault(glyph, []).append((x, y))
    return found


def _solid(symbols, glyph):
    return bool(symbols.get(glyph, {}).get("solid"))


def _reach(rows, symbols, start):
    """The cells a person reaches on foot: every cell whose ground is standable and whose own legend line is no wall."""
    seen = {start}
    queue = deque([start])
    while queue:
        x, y = queue.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= ny < len(rows) and 0 <= nx < len(rows[ny])) or (nx, ny) in seen:
                continue
            glyph = rows[ny][nx]
            ground = _ground(symbols, glyph)
            if ground in STANDABLE and not _solid(symbols, ground):
                seen.add((nx, ny))
                queue.append((nx, ny))
    return seen


def _png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    return struct.unpack(">II", head[16:24])


class KuesteLayoutTests(unittest.TestCase):
    def test_the_committed_map_is_what_the_generator_draws(self):
        _, _, rows = _map()
        self.assertEqual(rows, layout.text().split("\n"), "run layout_akt7_maps.py kueste --write")

    def test_the_map_is_class_m_and_within_the_briefs_size(self):
        _, _, rows = _map()
        self.assertLessEqual(len(rows), 70, "at most 120 x 70 cells (ADR-068, class M)")
        self.assertLessEqual(len(rows[0]), 120)
        self.assertEqual({len(r) for r in rows}, {len(rows[0])}, "every row is as wide as the first")
        self.assertEqual((len(rows[0]), len(rows)), (layout.W, layout.H))
        self.assertGreater(len(rows) * len(rows[0]), 4000, "bigger than the valley, a map of class M")

    def test_every_named_spot_stands_once_and_the_scatter_placed_all_it_was_asked_to(self):
        _, _, rows = _map()
        text = "".join(rows)
        for glyph in NAMED:
            self.assertEqual(text.count(glyph), 1, glyph)
        self.assertEqual(text.count("Q"), 2, "a post at either corner of the pier's end")
        self.assertEqual(text.count("K"), 1, "one crate")
        layout.build()
        self.assertEqual(layout.build.shortfall, {}, "the scatter placed all it was asked to")

    def test_every_glyph_has_its_own_legend_line_and_every_cue_is_the_contracts(self):
        with open(KUESTE, encoding="utf-8") as f:
            source = f.read()
        _, symbols, rows = _map()
        for glyph in set("".join(rows)):
            self.assertIsNotNone(re.search(r"^%s = " % re.escape(glyph), source, re.M), "no legend line for " + glyph)
        used = {}
        for glyph in set("".join(rows)):
            params = symbols[glyph].get("params", {})
            if "cue" in params:
                used[glyph] = params["cue"]
                expected = MIRA_RES if glyph in CAMP_CUES else SAMMLUNG_RES if glyph in FIND_CUES else DIALOGUE_RES
                self.assertEqual(params["dialogue"], expected, glyph)
        self.assertEqual({g: c for g, c in used.items() if g not in CAMP_CUES and g not in FIND_CUES}, CUES)
        self.assertEqual({g: c for g, c in used.items() if g in FIND_CUES}, FIND_CUES)
        self.assertEqual({g: c for g, c in used.items() if g in CAMP_CUES}, CAMP_CUES)
        with open(DIALOGUE, encoding="utf-8") as f:
            text = f.read()
        with open(MIRA, encoding="utf-8") as f:
            text += f.read()
        with open(SAMMLUNG, encoding="utf-8") as f:
            text += f.read()
        cues = set(re.findall(r"^~ (\w+)", text, re.M))
        self.assertLessEqual(set(used.values()), cues, "every cue of the map is a cue of the dialogue")
        # the second look at the sea is the map's choice (`talk_when`), and its cue exists too
        again = symbols["1"]["params"]["talk_when"]
        self.assertEqual(again, {"coast.sea_seen": {"dialogue": DIALOGUE_RES, "cue": "sea_again"}})
        self.assertIn("sea_again", cues)

    def test_the_legend_grounds_are_the_generators_and_no_placement_changes_the_ground_it_stands_on(self):
        _, symbols, rows = _map()
        land = layout.land()
        for glyph in set("".join(rows)):
            self.assertEqual(_ground(symbols, glyph), layout.GROUND[glyph], glyph)
        for y, row in enumerate(rows):
            for x, glyph in enumerate(row):
                self.assertEqual(_ground(symbols, glyph), land.get(x, y), "%s at %d,%d paints other ground than the layout drew" % (glyph, x, y))

    def test_the_sea_lies_in_the_west_the_sand_in_the_middle_and_the_land_in_the_east(self):
        """The wind comes from the west: in every row the sea is a run from the west edge, then sand, then the land."""
        _, symbols, rows = _map()
        for y, row in enumerate(rows):
            grounds = "".join(_ground(symbols, c) for c in row)
            sea = len(grounds) - len(grounds.lstrip("Zzy"))
            self.assertEqual(row[0], "Z", "deep sea at the west edge of row %d" % y)
            self.assertGreaterEqual(sea, 18, "the sea is at least eighteen cells wide in row %d" % y)
            self.assertLessEqual(sea, 36)
            self.assertEqual(grounds[sea], "s", "the sea is followed by sand in row %d" % y)
            east = grounds[sea:]
            self.assertNotIn("Z", east, "no sea east of the beach (row %d)" % y)
            self.assertNotIn("z", east)
            planks = 2 if y in layout.PIER_ROWS else 0  # the planks run two cells onto the sand
            self.assertEqual(sea, layout.shore(y) + planks, "the generator's shore is where the sea ends (row %d)" % y)
            # the beach is ten cells wide at the track and sixteen in the bay, never narrower than eight
            beach = 0
            while sea + beach < len(grounds) and grounds[sea + beach] in "s":
                beach += 1
            self.assertGreaterEqual(beach, 4 if y < 3 or y >= layout.H - 4 else 8, "the beach in row %d" % y)

    def test_the_sea_is_walkable_to_the_knee_and_a_wall_beyond_it(self):
        """The brief's fallback for the finer shore: shallows (z, water, not solid) three cells wide, then the deep sea (Z, solid)."""
        _, symbols, rows = _map()
        self.assertEqual(symbols["z"]["surface"], "water")
        self.assertFalse(symbols["z"].get("solid"), "the shallows are walked in")
        self.assertEqual(symbols["Z"]["surface"], "water")
        self.assertTrue(symbols["Z"].get("solid"), "the deep sea is the edge")
        self.assertEqual(symbols["z"]["paint"], "sea")
        self.assertEqual(symbols["Z"]["paint"], "sea")
        self.assertEqual(symbols["s"]["surface"], "sand")
        self.assertEqual(symbols["s"]["paint"], "sand")
        self.assertEqual(symbols["y"]["surface"], "wood")
        self.assertFalse(symbols["y"].get("solid"), "the planks are walked on")
        for y, row in enumerate(rows):
            if y in layout.PIER_ROWS:
                continue
            first_shallow = row.index("z")
            self.assertEqual(row[first_shallow - 1], "Z")
            run = len(row[first_shallow:]) - len(row[first_shallow:].lstrip("z"))
            self.assertEqual(run, 3, "three cells of shallows in row %d" % y)

    def test_the_pier_runs_from_the_beach_out_over_the_deep_water_with_a_post_at_each_corner(self):
        _, symbols, rows = _map()
        spots = _spots(rows)
        for y in layout.PIER_ROWS:
            planks = [x for x, c in enumerate(rows[y]) if _ground(symbols, c) == "y"]
            self.assertEqual(planks, list(range(layout.PIER_END_X, layout.shore(y) + 2)), "one run of planks in row %d" % y)
            self.assertEqual(rows[y][planks[-1] + 1], "s", "the planks end on the sand")
            self.assertEqual(rows[y][planks[0] - 1], "Z", "and begin over the deep water")
        self.assertEqual(len(layout.PIER_ROWS), 3, "three cells wide")
        self.assertEqual(sorted(spots["Q"]), sorted(layout.POSTS))
        self.assertEqual(spots["2"][0], layout.PIER_CUE)
        for x, y in spots["Q"] + spots["2"]:
            self.assertEqual(_ground(symbols, rows[y][x]), "y")
        # the pier is a way: from the beach to its end
        reach = _reach(rows, symbols, spots["@"][0])
        self.assertIn(layout.PIER_CUE, reach)
        self.assertIn((layout.PIER_END_X + 1, 19), reach)

    def test_the_door_the_arrival_and_the_start_and_how_far_they_are_from_each_other(self):
        _, symbols, rows = _map()
        spots = _spots(rows)
        self.assertEqual(spots["D"], [layout.DOOR])
        self.assertEqual(spots["d"], [layout.ARRIVAL])
        self.assertEqual(spots["@"], [layout.START])
        self.assertEqual(layout.ARRIVAL, (layout.DOOR[0], layout.DOOR[1] + 1), "the arrival lies one cell inside the door")
        door = symbols["D"]["params"]
        self.assertEqual((door["target"], door["spawn"], door["auto"], door["size"]), ("strasse", "salzweg", True, [5, 1]))
        self.assertNotIn("if", door, "the way back is always there")
        self.assertEqual(symbols["d"]["marker"], "spawn_land")
        self.assertEqual(symbols["@"]["marker"], "player_spawn")
        dx, dy = layout.DOOR
        for x in range(dx - 2, dx + 3):
            self.assertIn(rows[dy][x], ".,D", "the zone lies on open ground at column %d" % x)
            self.assertEqual(rows[dy - 1][x], "h", "forest above the door at column %d" % x)
        self.assertGreater(math.hypot(layout.START[0] - dx, layout.START[1] - dy), 20.0, "the benchmark walks right first: the start is far from the door")

    def test_the_benchmarks_walk_from_the_start_meets_nothing(self):
        """The benchmark sprints right for 1.6 s and then down for 1.0 s: fourteen cells east and nine south of the start are
        standable ground without a prop that has a collision."""
        _, symbols, rows = _map()
        sx, sy = layout.START
        for x in range(sx, sx + 15):
            for y in range(sy, sy + 10):
                glyph = rows[y][x]
                self.assertIn(_ground(symbols, glyph), STANDABLE, "%d,%d" % (x, y))
                self.assertNotIn(glyph, SOLID_PROPS, "a prop in the benchmark's way at %d,%d" % (x, y))

    def test_everything_that_matters_can_be_reached_from_the_start_and_from_the_arrival(self):
        _, symbols, rows = _map()
        spots = _spots(rows)
        for start in (spots["@"][0], spots["d"][0]):
            reach = _reach(rows, symbols, start)
            for glyph in "Dd12":
                self.assertIn(spots[glyph][0], reach, "%s from %s" % (glyph, start))
            # a thing that stands on its cell is used from the floor in front of it
            for glyph in "LAK":
                x, y = spots[glyph][0]
                self.assertTrue(any((x + dx, y + dy) in reach for dx in range(-2, 3) for dy in range(0, 4)), glyph)

    def test_the_track_leads_from_the_arrival_to_the_dunes(self):
        _, symbols, rows = _map()
        spots = _spots(rows)
        track = _spots(rows).get(",", [])
        self.assertGreater(len(track), 100, "a long cart track")
        ax, ay = spots["d"][0]
        self.assertTrue(any(abs(x - ax) <= 2 and abs(y - ay) <= 2 for x, y in track), "it starts at the arrival")
        end = max(track, key=lambda c: -c[0])
        fx, fy = spots["1"][0]
        self.assertLessEqual(math.hypot(end[0] - fx, end[1] - fy), 10.0, "and ends near the rim of the dunes")
        # nothing with a collision stands on the track's ground (a prop on it would narrow the way)
        for y, row in enumerate(rows):
            for x, glyph in enumerate(row):
                if _ground(symbols, glyph) == ",":
                    self.assertNotIn(glyph, SOLID_PROPS, "a prop on the track at %d,%d" % (x, y))

    def test_the_first_view_of_the_sea_is_where_the_picture_reaches_the_shore(self):
        """The camera shows eight cells to the left of the player: from the rim of the dunes (the spot `1`) its left edge reaches the sea."""
        _, symbols, rows = _map()
        spots = _spots(rows)
        x, y = spots["1"][0]
        self.assertEqual(layout.sea_first_cell(), (x, y))
        self.assertEqual(_ground(symbols, rows[y][x]), "s", "on the sand, at the rim of the dunes")
        self.assertEqual(x - layout.shore(y), 8, "eight cells east of the shore: the picture's left edge is the shore")
        # nowhere before it on the track does the sea show: the track's own cells east of it are at least nine cells from the shore
        for tx, ty in _spots(rows).get(",", []):
            self.assertGreater(tx - layout.shore(ty), 8, "the sea is not in the picture before the rim (track at %d,%d)" % (tx, ty))
        self.assertNotIn("sprite", symbols["1"]["params"], "an invisible spot: the picture is the sea, the line comes after")

    def test_the_free_beach_of_the_bay_stays_free_for_miras_boat(self):
        """Mira's camp (M2) stands on this ground: all sand, nothing but the camp's own glyphs on it (and nothing in the cell around it), and big enough."""
        _, symbols, rows = _map()
        x0, y0, x1, y1 = layout.M2_AREA
        self.assertGreaterEqual((x1 - x0 + 1) * (y1 - y0 + 1), 90, "ten by ten cells at least")
        for y in range(y0 - 1, y1 + 2):
            for x in range(x0 - 1, x1 + 2):
                inside = x0 <= x <= x1 and y0 <= y <= y1
                self.assertIn(rows[y][x], "szBPOSN" if inside else "sz", "nothing else is placed on or beside the free beach (%d,%d: %s)" % (x, y, rows[y][x]))
        for glyph, (cx, cy) in layout.CAMP.items():
            self.assertEqual(rows[cy][cx], glyph, "the camp stands where the generator puts it")
            self.assertTrue(x0 + 1 <= cx <= x1 - 1 and y0 + 1 <= cy <= y1, "inside the area, off its edge: " + glyph)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.assertIn(rows[y][x], "sBPOSN", "sand or the camp at %d,%d" % (x, y))
        self.assertGreaterEqual(y0, layout.PIER_ROWS[-1] + 8, "well south of the pier")
        # the sea is within reach of the boat: the shore is at most six cells west of the area
        for y in range(y0, y1 + 1):
            self.assertLessEqual(x0 - layout.shore(y), 6)
        # and it is on the way: reachable from the start
        reach = _reach(rows, symbols, layout.START)
        self.assertTrue(all((x, y) in reach for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)))

    def test_the_lighthouse_the_net_and_the_crate_stand_where_the_brief_has_them(self):
        _, symbols, rows = _map()
        spots = _spots(rows)
        self.assertEqual(spots["L"], [layout.LIGHTHOUSE])
        self.assertEqual(spots["A"], [layout.NET])
        # the lighthouse in the north end of the beach, the net on the dunes east of it, the crate near the lighthouse
        lx, ly = spots["L"][0]
        self.assertLessEqual(ly, 14)
        self.assertGreater(lx, layout.shore(ly) + 8)
        nx, ny = spots["A"][0]
        self.assertGreater(nx, layout.shore(ny) + 8)
        self.assertGreater(ny, layout.PIER_ROWS[-1], "south of the pier, on the way down the beach")
        kx, ky = spots["K"][0]
        self.assertLessEqual(math.hypot(kx - lx, ky - ly), 20.0)
        self.assertEqual(symbols["L"]["params"]["sprite"], "tal/ks_lighthouse")
        self.assertEqual(symbols["A"]["params"]["sprite"], "tal/ks_net_rack")
        self.assertEqual(symbols["K"]["params"]["sprite"], "tal/ks_crate")
        # no crown hides a spot with a cue (a crown hides what lies behind it, south of its foot)
        reach = {"T": (3, 8), "C": (3, 8)}
        for x, y in [spots[g][0] for g in "Dd12LAK"]:
            for dyy in range(1, 9):
                for dxx in range(-3, 4):
                    cell = rows[y + dyy][x + dxx] if y + dyy < len(rows) and 0 <= x + dxx < len(rows[0]) else "h"
                    if cell in reach:
                        wide, high = reach[cell]
                        self.assertFalse(abs(dxx) <= wide and dyy <= high, "a crown hides the prop at %d,%d" % (x, y))

    def test_every_sprite_of_the_map_is_in_the_catalog_and_none_has_a_light(self):
        meta, symbols, rows = _map()
        catalog = mapfile.load_catalog()
        sprites = set()
        for glyph in set("".join(rows)):
            params = symbols[glyph].get("params", {})
            if params.get("sprite"):
                sprites.add(params["sprite"])
        sprites.update(rule["sprite"] for rule in meta["scatter"])
        for sprite in sprites:
            self.assertIn(sprite, catalog, sprite)
            self.assertNotIn("lights", catalog[sprite], "no PointLight2D on the coast: " + sprite)
        for sprite in ("tal/ks_driftwood", "tal/ks_shells", "tal/ks_weed", "tal/ks_cart_ruts"):
            self.assertTrue(catalog[sprite].get("flat"), sprite + " lies on the ground")
        self.assertGreater(catalog["tal/ks_marram"].get("sway", 0), 0, "beach grass sways in the wind")
        for entry in catalog["tal/ks_lighthouse"]["textures"]:
            self.assertTrue(os.path.exists(mapfile.res_path(entry)), entry)
        self.assertNotIn("emissive", catalog["tal/ks_lighthouse"], "the lighthouse has no light and no glow")

    def test_the_meta_names_the_baked_images_and_the_bake_is_current(self):
        meta, _, rows = _map()
        self.assertEqual(meta["style"], "tal")
        self.assertEqual(meta["ground"], "res://assets/generated/maps/kueste_ground.png")
        self.assertEqual(meta["water"], "res://assets/generated/maps/kueste_water.png")
        self.assertNotIn("treeline", meta, "no treeline: the sea lies to the west, the forest closes the other sides")
        for key in ("ground", "water"):
            path = mapfile.res_path(meta[key])
            self.assertTrue(os.path.exists(path), path)
            self.assertEqual(_png_size(path), (len(rows[0]) * 16, len(rows) * 16))
        self.assertEqual(mapfile.stamp(KUESTE), mapfile.read_stamps()["kueste"], "run bake_ground.py content/maps/kueste.txt")

    def test_the_scatter_rules_put_nothing_on_the_sand(self):
        """The free beach stays free of scatter too: the rules grow on grass and the track, never on sand."""
        meta, _, _ = _map()
        for rule in meta["scatter"]:
            self.assertNotIn("s", rule["on"], rule["sprite"])
            self.assertNotIn("y", rule["on"])

    def test_a_cart_track_of_the_road_leads_to_the_door_of_the_coast(self):
        """The generator draws the track from the arrival: its first waypoint is the arrival, its last lies at the dunes."""
        self.assertEqual(layout.TRACK[0], layout.ARRIVAL)
        self.assertEqual(layout.TRACK[-1][1], layout.SEA_FIRST_Y)


if __name__ == "__main__":
    unittest.main()
