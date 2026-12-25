"""Props for Act VII (docs/akt7/REGIONSBRIEFE.md), drawn like make_sprites.py and registered in the same catalog (style "tal",
so they share the atlas of the valley; the coast is the valley's palette with bleached wood, pale sand and a white-washed stone).
Called from make_sprites.build(); `--preview out.png` draws them on one sheet (3x) to look at.

Der Weg zum Meer (M1, prefix `ks_`): the coast is a place of things the sea left and people forgot; nothing here is a person and
nothing says what it is for. Beach grass in three tufts that bend east (the wind comes from the west), flat logs of bleached drift-
wood in two forms, three small scatters of shells, a crate that is half in the sand, a line of dark weed left on the wet sand, a
post at the end of the pier with a rope round it, a net hung to dry between two poles (a float on the top line, one hole in it, a
bit of weed caught in the mesh), the lighthouse (a tall, tapering tower of lime-washed stone, a gallery with a rail, a lantern
room whose glass is dark and a roof of slate; its door stands shut and weathered; no light, no halo, no beam) and the ruts of a
cart on the road (flat, two dark furrows with a pale ridge between; they stand on the cells of the road's older stamp, so they
carry no shadow in the catalog). The things the story takes or changes later (M2 on) are not here. No prop of the coast has a light.
"""
import os
import sys

import numpy as np

import pixelart as pa
from pixelart import ramp

DRIFT = ramp("#403b36", "#6c6256", "#9a8f7e", "#c6bba5", "#e8dfcb")  # wood the sea has bleached and the sun has dried
MARRAM = ramp("#56663a", "#7a8d4a", "#a3b15f", "#c6cd82", "#e6e3a8")  # beach grass: grey-green, yellowing at the tips
SHELL = ramp("#8a6e5a", "#c9a98f", "#ecd6c0", "#fff2e2")
SHELL_PINK = ramp("#8e5a5a", "#c98c88", "#eab8ae", "#fde0d6")
WEED = ramp("#2c3620", "#455230", "#66763f", "#8d9b58")  # dried weed, dark olive
WASH = ramp("#6a6764", "#98938e", "#c6c0b6", "#e6e0d3", "#f6f1e5")  # lime-wash on stone, weathered
WASH_BAND = ramp("#35272a", "#5a3d3a", "#80574a", "#a67a62")  # the dark band the sea air has made of the old red one
LANTERN_GLASS = ramp("#0d171d", "#16262e", "#233a44", "#36525e")  # dark glass: no light behind it
SLATE_ROOF = ramp("#1a2026", "#2b343c", "#3f4b54", "#5b6a74")
ROPE = ramp("#4a3e2a", "#7a6a48", "#a89868", "#d0c490")
CORK = ramp("#6a4a2a", "#a07a46", "#c8a064", "#e4c488")
SAND_DARK = ramp("#7d6c4e", "#a28e66", "#c6b289", "#e0d1a8", "#f3e9ca")  # the sand of the coast, as the ground bakes it
NET_CORD = ramp("#3e3a2e", "#6c6650", "#a09878", "#d0c8a4")


def _poly(c, pts):
    """A mask: the convex polygon through `pts` (clockwise or not) on the canvas grid."""
    px, py = c.xx + 0.5, c.yy + 0.5
    inside = np.ones((c.h, c.w), bool)
    n = len(pts)
    area = sum(pts[k][0] * pts[(k + 1) % n][1] - pts[(k + 1) % n][0] * pts[k][1] for k in range(n))
    sign = 1.0 if area > 0 else -1.0
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        inside &= ((x1 - x0) * (py - y0) - (y1 - y0) * (px - x0)) * sign >= 0
    return inside


def _px(c, x, y, color):
    c.fill(c.rect(x, y, x + 1, y + 1), color)


# --------------------------------------------------------------------------- beach grass, drift wood, shells, weed, a crate
def marram(ms, seed):
    """A tuft of beach grass: a dozen stiff blades that lean east, grey-green, the tips yellowing, the foot dark in the
    sand. 16 x 22, anchor (8, 20); it sways in the wind (catalog `sway`)."""
    rng = np.random.default_rng(seed)
    st = pa.STYLES["tal"]
    c = ms.Canvas(16, 22)
    blades = int(rng.integers(9, 13))
    for k in range(blades):
        base = 8.0 + rng.uniform(-3.0, 3.0)
        height = rng.uniform(7.0, 14.0)
        lean = rng.uniform(0.15, 0.5) + 0.12 * (base - 8.0) / 3.0  # they all bend east, a hair more at the edges
        tone = rng.uniform(0.0, 1.0)
        for step in range(int(height)):
            t = step / height
            x = base + lean * step + 1.4 * t * t * height * 0.1
            y = 20 - step
            col = MARRAM[min(4, 1 + int(tone * 1.5) + (1 if t > 0.5 else 0) + (1 if t > 0.8 else 0))]
            _px(c, int(round(x)), int(y), col)
            if t < 0.45 and step % 2 == 0:
                _px(c, int(round(x)) + 1, int(y), MARRAM[0 if t < 0.2 else 1])
    c.paint(c.ellipse(8, 20, 5.0, 1.5) & (c.yy >= 19), st["mud"], 0.2, dither=False)
    c.outline(st["outline"])
    return c


def driftwood(ms, seed, length):
    """A log of drift wood lying on the sand: bleached to grey and silver, the grain running its length, a knot or two, one end
    cut by a saw and the other worn round, a dark seam under it where it lies. Flat; `length` x 10, anchor (length / 2, 5)."""
    rng = np.random.default_rng(seed)
    st = pa.STYLES["tal"]
    c = ms.Canvas(length, 10)
    top = 3.0 + 0.8 * np.sin(c.xx / 5.0 + seed)
    body = (c.yy >= top) & (c.yy < top + 5.2) & (c.xx >= 1) & (c.xx < length - 1)
    body &= ~((c.xx < 3) & (np.abs(c.yy - (top + 2.6)) > 1.5 + c.xx))  # the worn end is rounded
    grain = pa.value_noise(10, length, (1, 7), rng)
    c.paint(body, DRIFT, 0.52 + 0.3 * (c.yy < top + 2) - 0.2 * (c.yy > top + 3.6) + 0.14 * (grain - 0.5), contrast=2.0, dither=False)
    for _ in range(2):  # knots
        kx = int(rng.integers(5, length - 5))
        c.paint(c.ellipse(kx, top + 2.6, 1.8, 1.3) & body, DRIFT, 0.18, dither=False)
        c.paint(c.ellipse(kx - 0.5, top + 2.1, 0.8, 0.6) & body, DRIFT, 0.78, dither=False)
    c.paint(c.rect(length - 3, top, length - 1, top + 5) & body, DRIFT, 0.86, dither=False)  # the sawn end, pale
    c.paint(c.ellipse(length / 2, top + 6.2, length / 2 - 1, 1.3) & ~body, st["mud"], 0.22, dither=False)  # the seam
    c.outline(st["outline"])
    return c


def shells(ms, seed):
    """A few small shells lying together: a fan with ribs, a snail's spiral, a plain half; pale, one a little pink. Flat;
    12 x 8, anchor (6, 4)."""
    rng = np.random.default_rng(seed)
    st = pa.STYLES["tal"]
    c = ms.Canvas(12, 8)
    spots = [(3.0, 4.5, 2.6, 1.9), (8.5, 3.0, 2.0, 1.6), (7.0, 6.0, 1.7, 1.2)]
    for k, (cx, cy, rx, ry) in enumerate(spots):
        if k == 2 and seed % 2 == 0:
            continue
        ramp_k = SHELL_PINK if (k + seed) % 3 == 0 else SHELL
        shell = c.ellipse(cx, cy, rx, ry)
        c.paint(shell, ramp_k, 0.62 + 0.3 * (c.yy < cy) - 0.1 * (c.xx > cx), contrast=2.0, dither=False)
        if k == 0:  # the ribs of the fan
            for dx in (-1, 0, 1):
                c.paint(c.rect(cx + dx, cy - ry, cx + dx + 1, cy + ry) & shell, ramp_k, 0.22, dither=False)
        elif k == 1:  # the spiral's middle
            _px(c, int(cx), int(cy), ramp_k[0])
    c.outline(st["outline"])
    return c


def keel_furrow(ms):
    """The furrow of a keel in the sand (M11, a trace of the world): one groove with a low pale ridge on each side, running
    east to west and ending where the wet sand begins, the far end thinning out; no boat, no person. Flat; 48 x 8, anchor (24, 4).
    Nothing is written on it."""
    rng = np.random.default_rng(2718)
    c = ms.Canvas(48, 8)
    along, across = c.xx, c.yy
    bend = 0.8 * np.sin(along / 9.0 + 0.4)
    bayer = pa.BAYER4[np.arange(8)[:, None] % 4, np.arange(48)[None, :] % 4]
    thin = bayer < np.clip(np.minimum(along - 1, 46 - along) / 8.0, 0, 1)
    groove = (np.abs(across + 0.5 - 4.0 - bend) < 1.2) & (along >= 1) & (along < 47) & thin
    c.paint(groove, SAND_DARK, 0.2 + 0.15 * (pa.value_noise(8, 48, 3, rng) - 0.5), dither=False)
    for off in (-2.4, 2.4):
        ridge = (np.abs(across + 0.5 - 4.0 - bend - off) < 0.8) & (along >= 3) & (along < 45) & thin
        c.paint(ridge & ~groove, SAND_DARK, 0.9, dither=False)
    return c


def weed(ms, seed):
    """A line of dried weed on the wet sand: dark strings and a few small bladders, the sea's last mark. Flat; 40 x 6,
    anchor (20, 3)."""
    rng = np.random.default_rng(seed)
    c = ms.Canvas(40, 6)
    x = 1
    while x < 39:
        y = 3 + int(round(1.4 * np.sin(x / 5.0 + seed)))
        for _ in range(int(rng.integers(2, 5))):
            _px(c, x, y, WEED[int(rng.integers(0, 3))])
            x += 1
            y = int(np.clip(y + int(rng.integers(-1, 2)), 0, 5))
        if rng.random() < 0.28:
            _px(c, x, y, WEED[3])
            _px(c, x + 1, y, WEED[2])
            x += 2
        x += int(rng.integers(0, 3))
    c.outline(pa.STYLES["tal"]["outline"])
    return c


def crate(ms):
    """A crate the sea brought and left, half buried: boards bleached and split, one slat gone, a rope's end through a
    handle hole, sand heaped against its foot. 20 x 16, anchor (10, 14); a small round collision."""
    rng = np.random.default_rng(3101)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(20, 16)
    box = _poly(c, [(2, 6), (4, 2), (17, 2), (19, 6), (18, 13), (3, 13)])
    grain = pa.value_noise(16, 20, (1, 5), rng)
    c.paint(box, DRIFT, 0.5 + 0.22 * (c.yy < 6) + 0.12 * (grain - 0.5), contrast=2.0, dither=False)
    for y in (5, 9):  # the seams of the slats
        c.paint(c.rect(2, y, 19, y + 1) & box, DRIFT, 0.12, dither=False)
    c.paint(c.rect(9, 6, 15, 9) & box, st["mud"], 0.05, dither=False)  # the slat that is gone: a dark gap
    c.fill(c.rect(5, 3, 6, 13) & box, ex["iron"][2])  # a nail line
    c.fill(c.rect(13, 3, 14, 6) & box, ex["iron"][2])
    for x, y in ((7, 8), (8, 8), (9, 9), (10, 10)):  # the rope's end
        _px(c, x, y, ROPE[2])
    heap = c.ellipse(10, 13.5, 11, 3.4) & (c.yy >= 10.5)
    c.paint(heap, pa.STYLES["tal"]["path"], 0.82 + 0.1 * (c.xx < 10) - 0.2 * (c.yy > 13.5), contrast=2.0, dither=False)
    c.outline(st["outline"])
    return c


# --------------------------------------------------------------------------- the pier's post, the net, the lighthouse
def pier_post(ms):
    """The post at the end of the pier: a squared timber, grey and split, a rope round it twice with a loose end, salt crusted white
    at its foot, a dark iron ring on its flat top. 8 x 28, anchor (4, 26); a small round collision."""
    rng = np.random.default_rng(3111)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(8, 28)
    post = c.rect(1, 4, 7, 27)
    grain = pa.value_noise(28, 8, (6, 1), rng)
    c.paint(post, DRIFT, 0.3 + 0.55 * c.cylinder(0, 8) * 0.8 + 0.14 * (grain - 0.5), contrast=2.0, dither=False)
    c.paint(c.rect(1, 3, 7, 5), DRIFT, 0.9, dither=False)  # the top, pale where the rain does not reach
    c.fill(c.rect(2, 3, 5, 4), ex["iron"][3])
    for y in (11, 14):  # the rope, twice round
        c.fill(c.rect(1, y, 7, y + 2) & post, ROPE[2])
        c.fill(c.rect(1, y, 7, y + 1) & post, ROPE[3])
    c.fill(c.rect(5, 15, 6, 22), ROPE[1])  # the loose end
    c.paint(c.rect(1, 22, 7, 27) & post & (grain > 0.35), DRIFT, 0.96, dither=False)  # salt
    c.outline(st["outline"])
    return c


def net_rack(ms):
    """A net hung to dry and forgotten: two poles with a cross-bar, the net on the bar in loose folds that sag towards the middle,
    cork floats along the top, one hole in it and a strip of weed caught in the mesh. 52 x 40, anchor (26, 38); the two poles block."""
    rng = np.random.default_rng(3121)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(52, 40)
    for x0 in (3, 45):
        pole = c.rect(x0, 3, x0 + 4, 39)
        c.paint(pole, DRIFT, 0.3 + 0.5 * c.cylinder(x0 - 1, x0 + 5) + 0.1 * (pa.value_noise(40, 52, (6, 1), rng) - 0.5), contrast=2.0, dither=False)
        c.paint(c.rect(x0, 36, x0 + 4, 39), DRIFT, 0.18, dither=False)
    bar = c.rect(3, 5, 49, 8)
    c.paint(bar, DRIFT, 0.62 + 0.2 * (c.yy < 6.5), contrast=2.0, dither=False)
    # the net: a lattice that hangs from the bar and sags (its lower edge a shallow curve), diamonds of cord
    sag = 20 + 7.0 * (1.0 - ((c.xx - 26.0) / 22.0) ** 2)
    mesh = (c.xx >= 7) & (c.xx < 45) & (c.yy >= 8) & (c.yy < sag)
    lattice = (((c.xx + c.yy) % 5 == 0) | ((c.xx - c.yy) % 5 == 0)) & mesh
    hole = c.ellipse(32, 20, 4.2, 3.6)
    lattice &= ~hole
    c.fill(lattice, NET_CORD[2])
    c.fill(lattice & ((c.xx + c.yy) % 10 == 0), NET_CORD[3])
    c.fill(lattice & (c.yy > sag - 2), NET_CORD[1])
    for x in range(10, 44, 6):  # the floats on the head line
        c.paint(c.ellipse(x, 9.5, 1.8, 2.1), CORK, 0.6 + 0.25 * (c.xx < x), dither=False)
    c.fill(c.rect(16, 13, 22, 14) & mesh, WEED[2])  # a strip of weed in the mesh
    c.fill(c.rect(18, 14, 20, 17) & mesh, WEED[1])
    c.outline(st["outline"])
    return c


def lighthouse(ms):
    """The lighthouse, without light: a tall tapering tower of lime-washed stone, weathered, a dark band round its middle where
    the old red has faded, three slit windows, a shut door of grey planks at the foot; above it the gallery with a rail,
    the lantern room whose glass is dark (nothing glows in it: no halo, no beam) and a roof of slate with a ball on its
    point. 40 x 112, anchor (20, 108); the foot blocks."""
    rng = np.random.default_rng(3131)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(40, 112)
    left = 6.0 + 2.2 * (1.0 - (c.yy - 44.0) / 64.0)
    right = 34.0 - 2.2 * (1.0 - (c.yy - 44.0) / 64.0)
    tower = (c.yy >= 44) & (c.yy < 108) & (c.xx >= left) & (c.xx < right)
    noise = pa.value_noise(112, 40, 3, rng)
    cyl = c.cylinder(5, 35)
    c.paint(tower, WASH, 0.22 + 0.62 * cyl + 0.1 * (noise - 0.5), contrast=2.2, dither=False)
    # the courses of stone: faint horizontal joints, shifted every other row
    for y in range(48, 106, 6):
        c.paint(c.rect(0, y, 40, y + 1) & tower, WASH, 0.1 + 0.3 * cyl[y, 20], dither=False)
    c.paint(tower & (c.yy >= 70) & (c.yy < 78), WASH_BAND, 0.2 + 0.62 * cyl + 0.1 * (noise - 0.5), contrast=2.0, dither=False)
    c.paint(tower & (noise > 0.72) & (c.yy < 70), WASH, 0.06, dither=False)  # the weather's stains
    for y in (56, 84, 96):  # slit windows
        c.fill(c.rect(19, y, 21, y + 5) & tower, LANTERN_GLASS[0])
        c.fill(c.rect(19, y + 4, 21, y + 5) & tower, WASH[3])
    door = c.rect(15, 94, 24, 108)
    door &= ~((c.yy < 98) & (np.abs(c.xx + 0.5 - 19.5) > 4.5 - (98 - c.yy) * 0.6))  # a low round arch
    c.paint(door, DRIFT, 0.28 + 0.2 * (c.xx < 19) + 0.1 * (pa.value_noise(112, 40, (1, 4), rng) - 0.5), contrast=2.0, dither=False)
    c.paint(c.rect(19, 94, 20, 108) & door, DRIFT, 0.06, dither=False)
    c.fill(c.rect(21, 101, 23, 102) & door, ex["iron"][3])
    # the gallery: a slab, a rail of posts and a bar
    slab = c.rect(4, 40, 36, 45)
    c.paint(slab, WASH, 0.4 + 0.4 * (c.yy < 42), contrast=2.0, dither=False)
    c.paint(c.rect(4, 44, 36, 45), WASH, 0.05, dither=False)
    for x in range(5, 36, 5):
        c.fill(c.rect(x, 35, x + 1, 40), ex["iron"][2])
    c.fill(c.rect(4, 34, 36, 36), ex["iron"][3])
    # the lantern room: dark glass between four iron mullions, a cornice above
    room = c.rect(10, 18, 30, 40)
    c.paint(room, LANTERN_GLASS, 0.3 + 0.5 * cyl * 0.6 + 0.1 * (c.yy < 30), contrast=2.0, dither=False)
    c.fill(c.rect(11, 20, 14, 23) & room, LANTERN_GLASS[3])  # a pale reflection of the sky, on the glass only
    for x in (10, 16, 22, 28):
        c.fill(c.rect(x, 18, x + 2, 40), ex["iron"][2])
    c.fill(c.rect(10, 28, 30, 30), ex["iron"][2])
    c.paint(c.rect(8, 16, 32, 19), WASH, 0.5 + 0.3 * (c.yy < 17), dither=False)
    # the roof and the ball
    roof = _poly(c, [(6, 18), (20, 5), (34, 18)])
    c.paint(roof, SLATE_ROOF, 0.28 + 0.6 * c.cylinder(5, 35), contrast=2.2, dither=False)
    c.fill(c.rect(19, 1, 22, 5), ex["iron"][3])
    c.paint(c.ellipse(20.5, 3, 2.2, 2.2), SLATE_ROOF, 0.9, dither=False)
    c.outline(st["outline"])
    return c


def cart_ruts(ms):
    """The ruts of a cart on a dry road, running north to south: two furrows side by side, dark in their bottoms and lit on the
    ridge between, a few pebbles thrown to the sides, the ends thinning out. Flat; 20 x 72, anchor (10, 36). Nothing is written
    on it."""
    rng = np.random.default_rng(3141)
    st = pa.STYLES["tal"]
    c = ms.Canvas(20, 72)
    along, across = c.yy, c.xx
    bend = 1.4 * np.sin(along / 11.0 + 0.6)
    bayer = pa.BAYER4[np.arange(72)[:, None] % 4, np.arange(20)[None, :] % 4]
    thin = bayer < np.clip(np.minimum(along - 2, 70 - along) / 10.0, 0, 1)
    for x0 in (4.5, 12.5):
        furrow = (np.abs(across + 0.5 - x0 - bend) < 1.5) & (along >= 2) & (along < 70) & thin
        c.paint(furrow, st["path"], 0.12 + 0.1 * (pa.value_noise(72, 20, 3, rng) - 0.5), dither=False)
        edge = (np.abs(across + 0.5 - x0 - bend - 1.7) < 0.9) & (along >= 2) & (along < 70) & thin
        c.paint(edge & ~furrow, st["path"], 0.9, dither=False)
    ridge = (np.abs(across + 0.5 - 8.5 - bend) < 1.1) & (along >= 4) & (along < 68)
    c.paint(ridge & (pa.value_noise(72, 20, 2, rng) > 0.5), st["path"], 0.78, dither=False)
    for _ in range(7):  # pebbles thrown to the sides
        _px(c, int(rng.integers(1, 19)), int(rng.integers(3, 69)), st["path"][4])
    return c


# --------------------------------------------------------------------------- Mira's camp (M2, prefix `ks_`)
TAR = ramp("#14110f", "#2a231d", "#463a2e", "#6a5744")  # tar: the lettering on the bow, the seams
CANVAS_CLOTH = ramp("#7a6e58", "#a79a7e", "#cbbf9f", "#e8dfc4", "#f6efd9")  # sail cloth the sea brought, dried stiff


def boat(ms):
    """Mira's boat on two trestles, not finished and not for lack of trying: a hull of mismatched planks (three boards, three
    shades of grey), the bow half planked and the stern half still ribs, a name in tar on the bow (the boat has not earned it),
    one plank laid across as a seat, a mast stump with a rolled sail lashed to it. 64 x 38, anchor (32, 36); the hull blocks."""
    rng = np.random.default_rng(3201)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(64, 38)
    for x0 in (14, 46):  # the trestles
        c.paint(c.rect(x0, 24, x0 + 3, 37), DRIFT, 0.35, contrast=2.0, dither=False)
        c.paint(c.rect(x0 - 3, 35, x0 + 6, 37), DRIFT, 0.28, dither=False)
    hull = _poly(c, [(4, 14), (60, 14), (56, 26), (40, 31), (22, 31), (8, 24)])
    grain = pa.value_noise(38, 64, (1, 6), rng)
    shade = np.zeros((38, 64))
    for k, (y0, y1) in enumerate(((14, 19), (19, 24), (24, 31))):  # three boards, each its own grey
        shade[y0:y1, :] = (0.34, 0.58, 0.44)[k]
    c.paint(hull, DRIFT, shade + 0.1 * (grain - 0.5) + 0.12 * c.cylinder(14, 31), contrast=2.0, dither=False)
    for y in (19, 24):
        c.paint(c.rect(4, y, 60, y + 1) & hull, DRIFT, 0.1, dither=False)
    # the stern half is ribs: the planking stops, dark gaps between pale ribs
    ribs = c.rect(36, 15, 59, 30) & hull
    c.paint(ribs, st["mud"], 0.04, dither=False)
    for x in range(38, 58, 5):
        c.paint(c.rect(x, 15, x + 2, 30) & hull, DRIFT, 0.7, dither=False)
    c.paint(c.rect(36, 14, 60, 16), DRIFT, 0.8, dither=False)  # the gunwale
    for x in range(8, 34, 7):  # nails along the planks
        _px(c, x, 21, ex["iron"][2])
        _px(c, x + 3, 26, ex["iron"][2])
    for x, y in ((11, 16), (12, 16), (14, 16), (15, 16), (16, 17), (18, 16), (19, 16)):  # a name in tar on the bow
        _px(c, x, y, TAR[1])
    c.paint(c.rect(26, 11, 40, 13), DRIFT, 0.74, dither=False)  # the seat plank across the hull
    c.fill(c.rect(17, 3, 20, 14), DRIFT[2])  # the mast stump
    c.paint(c.ellipse(18.5, 8.5, 5.5, 2.6), CANVAS_CLOTH, 0.62, contrast=1.6, dither=False)  # the rolled sail round it
    c.fill(c.rect(14, 8, 24, 9) & c.ellipse(18.5, 8.5, 5.5, 2.6), ROPE[2])
    c.outline(st["outline"])
    return c


def planks(ms):
    """A stack of planks from the pier, no two the same: five boards of different length, one with a rope's end, a saw left on top,
    a few shavings in the sand beside. 30 x 16, anchor (15, 14); a flat rectangle blocks."""
    rng = np.random.default_rng(3211)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(30, 16)
    for k, (x0, x1) in enumerate(((2, 27), (4, 24), (1, 22), (5, 28), (3, 25))):
        y = 3 + 2 * k
        c.paint(c.rect(x0, y, x1, y + 2), DRIFT, 0.3 + 0.12 * k + 0.1 * rng.random(), contrast=2.0, dither=False)
        c.fill(c.rect(x0, y + 1, x1, y + 2), DRIFT[1])
    c.fill(c.rect(9, 1, 20, 2), ex["iron"][2])  # the saw: a blade
    c.fill(c.rect(20, 0, 23, 2), DRIFT[0])  # its handle
    for x, y in ((4, 14), (8, 13), (12, 14), (24, 14), (27, 13)):  # shavings
        _px(c, x, y, SHELL[3])
    c.outline(st["outline"])
    return c


def barrel(ms):
    """A barrel that floats: grey staves, three iron hoops, the lid knocked in and pegged shut with a bung of wood that does not
    match. 14 x 18, anchor (7, 16); a small round collision."""
    rng = np.random.default_rng(3221)
    st, ex = pa.STYLES["tal"], ms.EXTRA["tal"]
    c = ms.Canvas(14, 18)
    body = c.ellipse(7, 10, 6.4, 7.6) | c.rect(1, 6, 13, 14)
    c.paint(body, DRIFT, 0.3 + 0.55 * c.cylinder(0, 14) + 0.08 * (pa.value_noise(18, 14, (6, 1), rng) - 0.5), contrast=2.0, dither=False)
    for y in (5, 9, 14):
        c.fill(c.rect(1, y, 13, y + 1) & body, ex["iron"][2])
    c.paint(c.ellipse(7, 3.4, 4.6, 1.6), DRIFT, 0.9, dither=False)  # the lid
    c.fill(c.rect(9, 3, 11, 4), DRIFT[1])  # the bung
    c.outline(st["outline"])
    return c


def sailcloth(ms):
    """Sail cloth hung over a line between two poles to dry, a patch sewn on in thread of another colour, one corner weighted with a
    stone. 44 x 36, anchor (22, 34); the two poles block, the cloth does not (it hangs high enough to walk behind)."""
    rng = np.random.default_rng(3231)
    st = pa.STYLES["tal"]
    c = ms.Canvas(44, 36)
    for x0 in (2, 38):
        c.paint(c.rect(x0, 3, x0 + 3, 35), DRIFT, 0.3 + 0.5 * c.cylinder(x0 - 1, x0 + 4), contrast=2.0, dither=False)
    c.fill(c.rect(2, 4, 41, 5), ROPE[2])
    hang = c.rect(6, 5, 37, 25) & (c.yy < 22 + 2.5 * np.sin(c.xx / 5.0))
    fold = np.abs(np.sin(c.xx / 3.2)) * 0.18
    c.paint(hang, CANVAS_CLOTH, 0.55 + fold + 0.1 * (pa.value_noise(36, 44, (4, 4), rng) - 0.5), contrast=1.8, dither=False)
    c.fill(c.rect(15, 11, 23, 17) & hang, SHELL_PINK[2])  # a patch of another cloth
    for x in range(15, 24, 2):
        _px(c, x, 11, ROPE[3])
        _px(c, x, 17, ROPE[3])
    c.paint(c.ellipse(34, 25.5, 2.4, 2.0), WASH, 0.5, dither=False)  # the stone on the corner
    c.outline(st["outline"])
    return c


# --------------------------------------------------------------------------- the boat at sea (M3, prefix `ks_`)
def sea_boat(ms, tilt):
    """Mira's boat under way, seen from the side with its bow to the west: the hull of mismatched grey planks, a mast, a sail of the cloth with the pink
    patch, a dark waterline. `tilt` -1, 0, 1 lifts the bow, keeps level or lifts the stern (the swell is a change of picture, never a movement of the camera).
    48 x 52, anchor (24, 42)."""
    rng = np.random.default_rng(3301)
    st = pa.STYLES["tal"]
    c = ms.Canvas(48, 52)
    bow, stern = 30 - 2 * (tilt == -1) + 2 * (tilt == 1), 30 + 2 * (tilt == -1) - 2 * (tilt == 1)
    hull = _poly(c, [(3, bow), (45, stern), (40, 42 + (tilt == 1)), (9, 42 - (tilt == -1))])
    shade = np.where(c.yy < 35, 0.36, np.where(c.yy < 39, 0.6, 0.46))
    c.paint(hull, DRIFT, shade + 0.08 * (pa.value_noise(52, 48, (1, 6), rng) - 0.5), contrast=2.0, dither=False)
    c.fill(c.rect(3, 40, 45, 42) & hull, TAR[2])  # the waterline
    c.fill(c.rect(21, 4, 24, 32), DRIFT[2])  # the mast
    sail = _poly(c, [(25, 6), (25, 29 + tilt), (43, 29 + tilt)])
    c.paint(sail, CANVAS_CLOTH, 0.6 + 0.22 * (c.xx < 33) - 0.1 * (c.yy > 24), contrast=1.8, dither=False)
    c.fill(c.rect(30, 21, 36, 26) & sail, SHELL_PINK[2])
    c.fill(c.rect(25, 29 + tilt, 44, 30 + tilt), ROPE[2])  # the boom
    c.outline(st["outline"])
    return c


def seed_bed(ms):
    """The bed in the valley after the seed was planted (M8, `ks_seed_bed`, 12 x 14, anchor (6, 12) like the sprout): a low smooth heap of
    dark earth with a small hollow in the middle and one pale crumb in it. Nothing grows yet and nobody knows what will."""
    rng = np.random.default_rng(3101)
    st = pa.STYLES["tal"]
    c = ms.Canvas(12, 14)
    heap = c.ellipse(6.0, 11.4, 4.9, 2.0) & (c.yy >= 10)
    c.paint(heap, st["mud"], 0.34 + 0.2 * (c.xx < 6) + 0.1 * (pa.value_noise(14, 12, 2, rng) - 0.5), contrast=2.0, dither=False)
    c.paint(heap & (c.yy >= 12), st["mud"], 0.1, dither=False)
    c.fill(c.rect(5, 10, 8, 11) & heap, st["mud"][1])
    c.fill(c.rect(6, 10, 7, 11), st["sand"][3] if "sand" in st else st["mud"][3])
    c.outline(st["outline"])
    return c


# --------------------------------------------------------------------------- catalog
def build(ms):
    """Registers the sprites of Act VII in the catalog (no light anywhere). The cart ruts stand on cells of the road's older
    stamp (strasse is not baked again) and carry no shadow, and so do the things that the story may take or change later;
    everything the coast's own map holds may cast one (kueste is baked after the props)."""
    ms.save("tal", "ks_marram", [marram(ms, 3001), marram(ms, 3002), marram(ms, 3003)], (8, 20), sway=0.9)
    ms.save("tal", "ks_driftwood", [driftwood(ms, 3011, 34), driftwood(ms, 3012, 26)], (17, 5), flat=True)
    ms.save("tal", "ks_shells", [shells(ms, 3021), shells(ms, 3022), shells(ms, 3023)], (6, 4), flat=True)
    ms.save("tal", "ks_seed_bed", seed_bed(ms), (6, 12))
    ms.save("tal", "ks_keel_furrow", keel_furrow(ms), (24, 4), flat=True)
    ms.save("tal", "ks_weed", [weed(ms, 3031), weed(ms, 3032)], (20, 3), flat=True)
    ms.save("tal", "ks_crate", crate(ms), (10, 14), shape={"circle": 6, "offset": [0, -3]}, shadow=[9, 3])
    ms.save("tal", "ks_pier_post", pier_post(ms), (4, 26), shape={"circle": 3, "offset": [0, -2]}, shadow=[5, 2])
    ms.save("tal", "ks_net_rack", net_rack(ms), (26, 38), shape={"rect": [46, 5], "offset": [0, -3]}, shadow=[22, 3])
    ms.save("tal", "ks_lighthouse", lighthouse(ms), (20, 108), shape={"rect": [24, 10], "offset": [0, -5]}, shadow=[17, 4])
    ms.save("tal", "ks_cart_ruts", cart_ruts(ms), (10, 36), flat=True)
    # Mira's camp (M2): the free beach was left unbaked for it, so no prop of the camp casts a shadow in the catalog
    ms.save("tal", "ks_boat", boat(ms), (32, 36), shape={"rect": [52, 12], "offset": [0, -8]})
    ms.save("tal", "ks_planks", planks(ms), (15, 14), shape={"rect": [24, 6], "offset": [0, -3]})
    ms.save("tal", "ks_barrel", barrel(ms), (7, 16), shape={"circle": 5, "offset": [0, -3]})
    ms.save("tal", "ks_sailcloth", sailcloth(ms), (22, 34), shape={"rect": [38, 4], "offset": [0, -2]})
    # the boat at sea (M3): three pictures of the swell (bow up, level, stern up), no shadow, no collision
    ms.save("tal", "ks_sea_boat", [sea_boat(ms, -1), sea_boat(ms, 0), sea_boat(ms, 1)], (24, 42))


def preview(path):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import make_sprites as ms
    from PIL import Image
    items = [marram(ms, 3001), marram(ms, 3002), marram(ms, 3003), driftwood(ms, 3011, 34), driftwood(ms, 3012, 26),
             shells(ms, 3021), shells(ms, 3022), shells(ms, 3023), weed(ms, 3031), weed(ms, 3032), crate(ms), pier_post(ms),
             net_rack(ms), lighthouse(ms), cart_ruts(ms), boat(ms), planks(ms), barrel(ms), sailcloth(ms), sea_boat(ms, -1), sea_boat(ms, 0), sea_boat(ms, 1)]
    sheet = Image.new("RGBA", (780, 130), (200, 184, 142, 255))
    x = 6
    for item in items:
        img = Image.fromarray(item.rgba().astype(np.uint8), "RGBA")
        if x + img.width > 774:
            break
        sheet.alpha_composite(img, (x, 126 - img.height if img.height < 126 else 0))
        x += img.width + 6
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save(path)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--preview":
        preview(sys.argv[2])
