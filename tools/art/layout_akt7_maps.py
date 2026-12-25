#!/usr/bin/env python3
"""Layout helper for the Act VII maps (docs/akt7/REGIONSBRIEFE.md).

Draws the [map] block of content/maps/kueste.txt (M1).

kueste (96 x 56, class M, ADR-068): the coast. The land lies in the east and the north, the sea in the west (the wind comes from the
west: the morning says that it comes from one side, never where it goes). A forest closes the map on the land side (north, east, south);
in the notch of the northern edge, at the north-east, the door to the road (a cart track runs from it, in loose bends, down to the
dunes). Dunes of pale sand with beach grass lie between the meadow and the beach; the beach is ten cells wide and widens to
sixteen in a bay in the south (the free ground of M2, nothing stands on it). The sea begins at the shore as shallows, walkable
up to the knee (`z`), and three cells further out it is deep and a wall (`Z`): the fallback of the brief (no hard water's edge, the
collision stays a cell wide, KNOWN_ISSUES #15). A pier of planks (`y`) runs from the beach out over the deep water, three cells wide,
with a post at either corner of its end. In the north end of the beach stands a lighthouse (dark: no light). On the dunes east of the
beach a net hangs on two poles. Drift wood, shells, weed along the tide line and a half-buried crate are scattered by the generator;
the stretch of beach in the bay (M2_AREA) holds Mira's camp (M2: `CAMP`) and nothing else.
The sea is seen for the first time from the rim of the dunes (the spot `1`): on the way down from the door it comes into the picture
where the sand begins (the camera's left edge reaches the shore there).

Hand-written head (meta, legend) stays; only the [map] block is replaced.

Usage: python3 tools/art/layout_akt7_maps.py kueste [--write]
Afterwards re-run tools/art/bake_ground.py content/maps/kueste.txt (once the layout is final: ADR-068).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from layout_look_maps import Grid, wobble  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

W, H = 96, 56
DOOR = (80, 1)  # the door to the road, in a notch of the northern forest (five cells wide: 78 to 82)
ARRIVAL = (80, 2)  # one cell inside: the arrival from the road
START = (60, 30)  # a new run: on the meadow, far from every door; room for the benchmark's walk (it sprints right and then down)
SEA_FIRST_Y = 28  # the row of the cart track's end at the dunes: the spot of the first view stands there
M2_AREA = (27, 34, 36, 43)  # (x0, y0, x1, y1), inclusive: the free ground of the beach in the bay, for Mira (M2); nothing stands on it
PIER_ROWS = (18, 19, 20)
PIER_END_X = 10  # the first plank column at the sea end of the pier
POSTS = ((PIER_END_X, 18), (PIER_END_X, 20))
PIER_CUE = (PIER_END_X + 2, 19)  # an invisible spot to look from at the head of the pier
# Mira's camp (M2) stands inside M2_AREA: the boat on its trestles, the stack of planks, the barrel, the sail cloth on its line, and Mira
CAMP = {"B": (32, 40), "P": (28, 36), "O": (35, 36), "S": (34, 43), "N": (29, 39)}
LIGHTHOUSE = (42, 9)
NET = (47, 22)
FURROW = (25, 26)  # the furrow of a keel: the beach south of the pier, dry sand a few cells above the tide line
# the cart track: waypoints from the arrival to the dunes, and its width
TRACK = [(80, 2), (79, 6), (75, 11), (69, 14), (63, 18), (57, 22), (51, 25.5), (45, 27.5), (40, 28)]
TRACK_W = 2.6

GROUND = {  # the ground each glyph of the map paints (the legend of kueste.txt)
    ".": ".", ",": ",", "s": "s", "z": "z", "Z": "Z", "y": "y", "h": "h", "^": "^",
    "D": ",", "d": ",", "@": ".", "1": "s", "2": "y", "L": ".", "A": ".", "Q": "y",
    "W": "s", "X": "s", "x": "s", "K": "s", "M": "s", "m": ".", "r": "s", "R": ".",
    "T": ".", "C": ".", "u": ".", "g": ".", "n": ".",
    "B": "s", "P": "s", "O": "s", "S": "s", "N": "s",
    "F": "s", "V": "s", "f": "s",
}
STAND = set(".,sz")  # grounds a person can stand on (and `y`, the planks: STAND_ALL)
STAND_ALL = STAND | set("y")


def bump(y, centre, width):
    return math.exp(-(((y - centre) / width) ** 2))


def shore(y):
    """The first sand column at row y: the sea lies west of it. A bay in the south (rows 33 to 46) pulls it west."""
    return int(round(26 + 3.0 * math.sin(y / 6.0 + 0.4) + 1.5 * math.sin(y / 2.7 + 1.9) - 4.0 * bump(y, 40, 6.5)))


def dune(y):
    """The first column east of the beach: ten cells of sand at the track, more in the bay (sixteen)."""
    return shore(y) + 10 + int(round(6.0 * bump(y, 40, 6.5))) + int(round(wobble(y, (1.0, 3.7, 0.3), (0.6, 1.9, 1.1))))


def _dune_sand(x, y):
    """Patches of sand east of the beach's line, thinning out over six columns (the dunes are not a ruled edge)."""
    d = dune(y)
    if x < d:
        return True
    if x >= d + 6:
        return False
    n = math.sin(x / 2.3 + y / 3.1) + 0.7 * math.sin(x / 1.4 - y / 2.2 + 1.0) + 0.5 * math.sin((x + y) / 4.7)
    return n > -0.3 + (x - d) * 0.42


def _forest(x, y):
    north = 3 + int(round(1.2 * math.sin(x / 5.1) + 0.9 * math.sin(x / 2.3 + 1.0)))
    south = H - 4 + int(round(1.2 * math.sin(x / 4.3 + 2.0) + 0.9 * math.sin(x / 2.1)))
    east = W - 7 + int(round(1.4 * math.sin(y / 4.7) + 1.0 * math.sin(y / 2.4 + 0.5)))
    return y < north or y >= south or x >= east


def _centerline(points, widths=None):
    out = []
    for i in range(len(points) - 1):
        p0 = points[max(i - 1, 0)]
        p1, p2 = points[i], points[i + 1]
        p3 = points[min(i + 2, len(points) - 1)]
        for s in range(40):
            t = s / 40
            t2, t3 = t * t, t * t * t
            x, y = (0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                           + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1))
            out.append((x, y, widths[i] + (widths[i + 1] - widths[i]) * t if widths else 0.0))
    out.append((points[-1][0], points[-1][1], widths[-1] if widths else 0.0))
    return out


_TRACK = _centerline(TRACK)


def track_distance(x, y):
    return min(math.hypot(x - sx, y - sy) for sx, sy, _ in _TRACK[::3])


def sea_first_cell():
    """The rim of the dunes where the sea comes into the picture: eight cells east of the shore, on the beach side of the dune line."""
    y = SEA_FIRST_Y
    return shore(y) + 8, y


def land():
    g = Grid(W, H, ".")
    for y in range(H):
        s = shore(y)
        for x in range(W):
            if x < s - 3:
                g.set(x, y, "Z")
            elif x < s:
                g.set(x, y, "z")
            elif _dune_sand(x, y) and x < s + 40:
                g.set(x, y, "s")
    # the forest on the land side: it never covers the sea; along the north and south edges of the map it comes down to the
    # beach's last cells, so the beach ends in a wall of trees and not in the edge of the picture
    for y in range(H):
        for x in range(W):
            ends = y < 3 or y >= H - 4
            if _forest(x, y) and g.get(x, y) in ".s" and x > shore(y) + (3 if ends else 8):
                g.set(x, y, "h")
    # the notch of the door: open ground in the forest, widening to the south
    for y in range(DOOR[1], DOOR[1] + 5):
        for x in range(DOOR[0] - 2 - (y - DOOR[1]), DOOR[0] + 3 + (y - DOOR[1])):
            g.set(x, y, ".")
    # the cart track from the door to the dunes: trodden earth
    for sx, sy, _ in _TRACK:
        r = TRACK_W / 2
        for y in range(int(math.floor(sy - r)), int(math.ceil(sy + r)) + 1):
            for x in range(int(math.floor(sx - r)), int(math.ceil(sx + r)) + 1):
                if math.hypot(x - sx, y - sy) <= r and g.get(x, y) in ".":
                    g.set(x, y, ",")
    # the pier: planks over the shallows and the deep water, out to its end
    for y in PIER_ROWS:
        for x in range(PIER_END_X, shore(y) + 2):
            g.set(x, y, "y")
    # a few more rock cells on the meadow side? none: the coast has no cliffs (the lighthouse stands on the dunes)
    return g


def _free(g, x, y, clearance, ground="."):
    return all(g.get(x + dx, y + dy) in ground for dy in range(-clearance, clearance + 1)
               for dx in range(-clearance, clearance + 1))


def build():
    """The grid with the placements: the named spots first, then the things scattered over the sand and the meadow."""
    g = land()
    rng = random.Random(7101)
    named = {}
    shortfall = {}
    trees = []
    reserved = []  # (x0, x1, y0, y1): no tall crown inside (a crown hides what lies behind it, south of its foot)

    def put(glyph, x, y):
        x, y = int(round(x)), int(round(y))
        assert g.get(x, y) == GROUND[glyph], (glyph, x, y, g.get(x, y), GROUND[glyph])
        g.set(x, y, glyph)
        named.setdefault(glyph, []).append((x, y))

    def hidden(x, y):
        return any(x0 <= x <= x1 and y0 <= y <= y1 for x0, x1, y0, y1 in reserved)

    def in_m2(x, y, pad=0):
        x0, y0, x1, y1 = M2_AREA
        return x0 - pad <= x <= x1 + pad and y0 - pad <= y <= y1 + pad

    def near_pier(x, y):
        return PIER_ROWS[0] - 2 <= y <= PIER_ROWS[-1] + 2 and x <= shore(y) + 4

    def near_start(x, y):  # the benchmark sprints right for 1.6 s and down for 1.0 s from START: about fourteen cells east, nine south
        return START[0] - 2 <= x <= START[0] + 16 and START[1] - 2 <= y <= START[1] + 10

    def scatter(glyph, count, ground, region, clearance=0, tall=False, apart=0, track=0.0, test=lambda x, y: True):
        placed = tries = 0
        x0, x1, y0, y1 = region
        while placed < count and tries < 9000:
            tries += 1
            x, y = rng.randint(x0, x1), rng.randint(y0, y1)
            if g.get(x, y) != ground or not _free(g, x, y, clearance, ground) or not test(x, y):
                continue
            if in_m2(x, y, 1) or near_pier(x, y) or near_start(x, y):
                continue
            if tall and hidden(x, y):
                continue
            if track and track_distance(x, y) < track:
                continue
            if apart and any(abs(x - tx) < apart and abs(y - ty) < apart for tx, ty in trees):
                continue
            g.set(x, y, glyph)
            if tall:
                trees.append((x, y))
            named.setdefault(glyph, []).append((x, y))
            placed += 1
        if placed < count:
            shortfall[glyph] = (placed, count)

    # ---- the door, its arrival, the start
    put("D", *DOOR)
    put("d", *ARRIVAL)
    put("@", *START)
    # ---- the first view of the sea, the pier and its posts, the lighthouse, the net
    put("1", *sea_first_cell())
    put("2", *PIER_CUE)
    for px, py in POSTS:
        put("Q", px, py)
    put("L", *LIGHTHOUSE)
    put("A", *NET)
    for glyph, (cx, cy) in CAMP.items():
        put(glyph, cx, cy)
    # ---- no tall crown hides a spot with a cue, nor the track (a crown hides what lies behind it, south of its foot)
    for glyph in "Dd12LA@":
        for x, y in named.get(glyph, []):
            reserved.append((x - 3, x + 3, y + 1, y + 8))
    for sx, sy, _ in _TRACK[::6]:
        reserved.append((int(sx) - 2, int(sx) + 2, int(sy) + 1, int(sy) + 6))
    # ---- trees, bushes and rocks of the meadow, away from the track and the coast
    meadow = lambda x, y: x >= dune(y) + 8
    scatter("T", 9, ".", (44, 88, 6, 50), clearance=1, tall=True, apart=5, track=5.0, test=meadow)
    scatter("C", 4, ".", (44, 88, 6, 50), clearance=1, tall=True, apart=5, track=5.0, test=meadow)
    scatter("u", 14, ".", (44, 88, 6, 52), track=3.0, test=meadow)
    scatter("g", 26, ".", (40, 88, 6, 52), track=2.0, test=lambda x, y: x >= dune(y) + 4)
    scatter("R", 6, ".", (44, 88, 6, 52), clearance=1, track=4.0, test=meadow)
    # ---- beach grass on the dunes: a few tufts in the sand and many on the grass beside it
    scatter("M", 20, "s", (30, 60, 4, 52), track=1.5, test=lambda x, y: x >= dune(y) - 2)
    scatter("m", 9, ".", (36, 70, 4, 52), track=1.5, test=lambda x, y: x < dune(y) + 9)
    # ---- what the sea left: drift wood along the tide line, shells, weed on the wet sand, a crate, a few rocks near the lighthouse
    scatter("W", 8, "s", (14, 44, 4, 52), test=lambda x, y: shore(y) + 2 <= x <= shore(y) + 7)
    scatter("X", 7, "s", (14, 44, 4, 52), test=lambda x, y: shore(y) + 1 <= x <= shore(y) + 9)
    scatter("x", 7, "s", (14, 44, 4, 52), test=lambda x, y: x <= shore(y) + 2)
    scatter("K", 1, "s", (28, 44, 4, 14), clearance=1, test=lambda x, y: shore(y) + 4 <= x <= shore(y) + 7)
    scatter("r", 4, "s", (28, 46, 4, 16), test=lambda x, y: abs(x - LIGHTHOUSE[0]) <= 9 and abs(y - LIGHTHOUSE[1]) <= 6
            and shore(y) + 3 <= x)
    # ---- M11, the things to collect: the furrow of a keel that ends at the water (F) and one of the shell scatters with a splinter in
    # it (V) and a piece of weed with a cork float in it (f). Both are swapped in after the scatter, so that no random number changes: the layout stays as it was baked
    fx, fy = FURROW
    put("F", fx, fy)
    vx, vy = min(named["X"], key=lambda cell: (cell[1], cell[0]))
    g.set(vx, vy, "V")
    named["X"].remove((vx, vy))
    named.setdefault("V", []).append((vx, vy))
    fx2, fy2 = min(named["x"], key=lambda cell: (cell[1], cell[0]))
    g.set(fx2, fy2, "f")
    named["x"].remove((fx2, fy2))
    named.setdefault("f", []).append((fx2, fy2))
    build.shortfall = shortfall
    return g, named


build.shortfall = {}

BUILDERS = {"kueste": build}


def text(name="kueste"):
    return BUILDERS[name]()[0].text()


def write(name="kueste"):
    path = os.path.join(ROOT, "content", "maps", "%s.txt" % name)
    with open(path, encoding="utf-8") as f:
        head = f.read()
    head = head[:head.index("[map]\n") + len("[map]\n")]
    with open(path, "w", encoding="utf-8") as f:
        f.write(head + text(name) + "\n")
    print("wrote [map] block of", os.path.relpath(path, ROOT))
    if BUILDERS[name].shortfall:
        print("note: the scatter placed fewer than asked (glyph: placed, asked):", BUILDERS[name].shortfall)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in BUILDERS:
        sys.exit("usage: layout_akt7_maps.py kueste [--write]")
    if "--write" in sys.argv:
        write(sys.argv[1])
    else:
        print(text(sys.argv[1]))
