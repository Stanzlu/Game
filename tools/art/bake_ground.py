#!/usr/bin/env python3
"""Bakes a text map into one painted ground texture (look prototype, ADR-017).

The text map stays the source of truth for collision and surfaces. This tool only paints:
organic borders between materials instead of a visible tile grid, shading, edge shadows,
hedge crowns, cliff faces and a water mask for the animated water shader.

Usage: .venv/bin/python tools/art/bake_ground.py content/maps/look_elysia.txt [--preview]
Outputs go to the paths in the map's [meta] block (res:// is the repo root).
Everything is painted as (ramp, index) pairs first and turned into colors at the end, so
light and shadow always stay inside the hand-picked palettes of tools/art/pixelart.py.
"""
import argparse
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pixelart as pa  # noqa: E402
from mapfile import (DEFAULT_SEED, T, load_catalog, paint_of, parse_map,  # noqa: E402
                     res_path, shadow_cells, write_stamp)

MATERIALS = ["void", "grass", "path", "mud", "puddle", "cobble", "water", "planks_v", "planks_h",
             "hedge", "cliff", "marble", "stairs", "fall", "field", "sand", "sea"]
M = {name: i for i, name in enumerate(MATERIALS)}
# Soft materials share one blur so their borders are comparable; (noise amplitude, bias).
SOFT = {"grass": (0.30, 0.0), "path": (0.30, 0.03), "mud": (0.40, 0.0), "cobble": (0.08, 0.06),
        "water": (0.18, -0.04), "cliff": (0.10, 0.0), "void": (0.10, 0.0), "sand": (0.34, 0.02),
        "sea": (0.18, -0.04)}
# The coast (Act VII, M1, docs/akt7/REGIONSBRIEFE.md O2): warm dry sand and the sea. Own ramps, so no style has to carry
# them; the sea runs from a pale turquoise shallows over a clear green-blue to a deep blue (six entries, the most a ramp has).
SAND = np.array([pa.hex_rgb(h) for h in ("#7d6c4e", "#a28e66", "#c6b289", "#e0d1a8", "#f3e9ca")], np.float32)
SEA = np.array([pa.hex_rgb(h) for h in ("#0f3358", "#17537f", "#26809e", "#4fb0b6", "#9ad9d0", "#e4f7ee")], np.float32)
# Sand wind ripples run north to south (the wind comes from the west): one crest every this many pixels.
RIPPLE_PERIOD = 7.0
# How far (pixels) the sea's colour takes to go from the shallows to the deep, and the width of the wet sand along it.
SEA_SHALLOWS = 26
WET_SAND = 7
BLUR = 7
# How far the banks of real-world water wander off the cell grid (score units, see labels).
BANK_WOBBLE = 0.7
# Materials drawn as smooth shapes on top of the soft blend (plazas): (blur, threshold).
SMOOTH = {"cobble": (12, 0.5), "marble": (14, 0.5)}

# Pixel stamps for grass tufts: (dy, dx, index delta). Shadow row at the bottom.
TUFTS = [
    [(0, -1, 1), (0, 1, 1), (1, 0, 1), (2, -1, -1), (2, 0, -1), (2, 1, -1)],
    [(0, -2, 1), (0, 0, 2), (0, 2, 1), (1, -1, 1), (1, 1, 1), (2, -1, -1), (2, 0, -1), (2, 1, -1)],
    [(0, 0, 2), (1, 0, 1), (2, 0, -1)],
    [(0, 0, 1), (1, 0, 1), (0, 2, 1), (1, 1, 1), (2, 0, -1), (2, 1, -1)],
]


# --------------------------------------------------------------------------- helpers
def up(cells):
    return np.repeat(np.repeat(cells, T, 0), T, 1)


def shift(a, dy, dx, fill=False):
    out = np.full_like(a, fill)
    h, w = a.shape
    ys, yd = (slice(0, h - dy), slice(dy, h)) if dy >= 0 else (slice(-dy, h), slice(0, h + dy))
    xs, xd = (slice(0, w - dx), slice(dx, w)) if dx >= 0 else (slice(-dx, w), slice(0, w + dx))
    out[yd, xd] = a[ys, xs]
    return out


def within_below(mask, n):
    """Pixels that have `mask` within n pixels above them (shadow cast downwards)."""
    out = np.zeros_like(mask)
    for k in range(1, n + 1):
        out |= shift(mask, k, 0)
    return out


def near(mask, n):
    out = mask.copy()
    for k in range(1, n + 1):
        out |= shift(mask, k, 0) | shift(mask, -k, 0) | shift(mask, 0, k) | shift(mask, 0, -k)
    return out


def centered(noise):
    return (noise - 0.5) * 2.0


# --------------------------------------------------------------------------- baking
class Baker:
    def __init__(self, meta, symbols, rows, seed):
        self.style_name = meta.get("style", "elysia")
        self.style = pa.STYLES[self.style_name]
        # mirror axis (cell column) of a symmetric map: the right half is the left half flipped
        self.axis = meta.get("symmetry")
        self.seed = seed
        self.rng = np.random.default_rng(seed)
        self.ch, self.cw = len(rows), len(rows[0])
        self.h, self.w = self.ch * T, self.cw * T
        cells = np.zeros((self.ch, self.cw), np.int32)
        self.meadow_cells = np.zeros((self.ch, self.cw), np.float32)
        for y, row in enumerate(rows):
            for x, c in enumerate(row):
                paint = paint_of(c, symbols)
                if paint == "meadow":
                    self.meadow_cells[y, x] = 1.0
                    paint = "grass"
                cells[y, x] = M[paint]
        self.cells = cells
        # decor placements whose catalog entry asks for a ground shadow
        self.shadows = shadow_cells(rows, symbols, load_catalog())
        self.ramps = []
        self.ramp_ids = {}
        for name in ("grass", "path", "mud", "stone", "water", "wood", "foliage", "cliff"):
            self._ramp(name, self.style[name])
        self._ramp("marble", self.style.get("marble", self.style["stone"]))
        self._ramp("grass_dry", self.style.get("grass_dry", self.style["grass"]))
        self._ramp("grass_lush", self.style.get("grass_lush", self.style["grass"]))
        for i, fl in enumerate(self.style["flowers"]):
            self._ramp("flower%d" % i, fl)
        self._ramp("sand", self.style.get("sand", SAND))
        self._ramp("sea", self.style.get("sea", SEA))
        self.rid = np.zeros((self.h, self.w), np.int32)
        self.idx = np.zeros((self.h, self.w), np.int32)

    def _ramp(self, name, colors):
        self.ramp_ids[name] = len(self.ramps)
        self.ramps.append(colors)

    def n(self, name):
        return len(self.ramps[self.ramp_ids[name]])

    def put(self, mask, name, value, contrast=2.5, dither=True):
        idx = pa.quantize(value, self.n(name), contrast, dither)
        self.rid[mask] = self.ramp_ids[name]
        self.idx[mask] = idx[mask]

    def noise(self, cell, octaves=2):
        return pa.value_noise(self.h, self.w, cell, self.rng, octaves)

    def labels(self):
        score = np.full((len(MATERIALS), self.h, self.w), -9.0, np.float32)
        ragged = centered(self.noise(6)) * 0.75 + centered(self.noise(2, 1)) * 0.25
        # puddle cells blend like the path they lie on; the puddle itself is drawn below
        cells = np.where(self.cells == M["puddle"], M["path"], self.cells)
        for name, i in M.items():
            onehot = (cells == i).astype(np.float32)
            if not onehot.any():
                continue
            if name in SMOOTH:
                continue
            if name in SOFT:
                amp, bias = SOFT[name]
                own = centered(self.noise(6)) * 0.75 + centered(self.noise(2, 1)) * 0.25
                score[i] = pa.box_blur(up(onehot), BLUR, 3) + (own * 0.6 + ragged * 0.4) * amp + bias
            else:
                score[i] = up(onehot) * 3.0 - 1.0
        if self.style_name != "elysia" and (cells == M["water"]).any():
            # Real banks wander: a slow wobble on the water's border, so a run of cells along
            # the grid (the pool of the stepping stones, a straight reach) is not a ruled
            # line with square corners. Every cell painted as water gets it, walkable or not.
            # Own generator, so the rest of the bake keeps its random numbers.
            # Only near water, so no puddle of water appears on a far-off grass/path border.
            rng = np.random.default_rng(self.seed + 1009)
            wobble = centered(pa.value_noise(self.h, self.w, 13, rng, 2))
            close = np.clip(pa.box_blur(up((cells == M["water"]).astype(np.float32)), BLUR, 3) * 3.0, 0, 1)
            score[M["water"]] += wobble * BANK_WOBBLE * close
        if (cells == M["sea"]).any():
            # the sea's shore wanders the same way (an own generator again: the maps without a sea keep theirs)
            rng = np.random.default_rng(self.seed + 1013)
            wobble = centered(pa.value_noise(self.h, self.w, 13, rng, 2))
            close = np.clip(pa.box_blur(up((cells == M["sea"]).astype(np.float32)), BLUR, 3) * 3.0, 0, 1)
            score[M["sea"]] += wobble * BANK_WOBBLE * close
        lab = np.argmax(score, 0)
        for name, (blur, threshold) in SMOOTH.items():
            onehot = (cells == M[name]).astype(np.float32)
            if onehot.any():
                smooth = pa.box_blur(up(onehot), blur, 3) + centered(self.noise(3, 1)) * 0.02
                lab = np.where(smooth > threshold, M[name], lab)
        # puddles: flat irregular ellipses on top of whatever ground the soft blend chose
        wobble = centered(self.noise(3, 1))
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        for cy, cx in zip(*np.nonzero(self.cells == M["puddle"])):
            py = cy * T + 8 + self.rng.uniform(-2, 2)
            px = cx * T + 8 + self.rng.uniform(-2, 2)
            ry, rx = self.rng.uniform(3.0, 4.5), self.rng.uniform(7.0, 10.0)
            y0, y1, x0, x1 = int(py - 8), int(py + 9), int(px - 14), int(px + 15)
            e = ((yy[y0:y1, x0:x1] - py) / ry) ** 2 + ((xx[y0:y1, x0:x1] - px) / rx) ** 2
            inside = e + wobble[y0:y1, x0:x1] * 0.35 < 1.0
            lab[y0:y1, x0:x1][inside] = M["puddle"]
        return lab

    # ------------------------------------------------------------------ materials
    def bake(self):
        lab = self.labels()
        self.lab = lab
        is_ = {name: lab == i for name, i in M.items()}
        # the real world's forests grow: grass under their edges, so where the crowns leave a
        # gap the ground is the meadow's, not a dark block cut along the cell grid. Elysia keeps
        # its clipped hedges.
        self.wild = self.style_name != "elysia"
        under = is_["hedge"] if self.wild else np.zeros_like(is_["hedge"])
        self._grass(is_["grass"] | is_["puddle"] | under)
        self._path(is_["path"])
        self._sand(is_["sand"], is_["sea"])
        self._mud(is_["mud"] | is_["puddle"])
        self._cobble(is_["cobble"])
        self._planks(is_)
        self._marble(is_["marble"])
        self._field(is_["field"])
        self._stairs(is_["stairs"])
        deep = self._water(is_)
        self._sea(is_["sea"])
        self._fall(is_["fall"])
        self._puddles(is_["puddle"])
        self._bare_patches(is_["grass"])
        self._shore(is_)
        self._edges(is_)
        self._meadow(is_["grass"])
        self._grass_clumps(is_["grass"])
        if self.wild:
            # rocks first, so the crowns of the trees on top can hang over their edges
            self._cliff(lab)
            self._hedge(lab)
        else:
            self._hedge(lab)
            self._cliff(lab)
        if self.axis is not None:
            deep = self._mirror(deep)
        self._prop_shadows()

        table = np.zeros((len(self.ramps), 6, 3), np.float32)
        for i, r in enumerate(self.ramps):
            table[i, :len(r)] = r
            table[i, len(r):] = r[-1]
        idx = np.clip(self.idx, 0, 5)
        for i, r in enumerate(self.ramps):
            sel = self.rid == i
            idx[sel] = np.clip(idx[sel], 0, len(r) - 1)
        rgb = table[self.rid, idx]
        alpha = np.where(self.lab == M["void"], 0.0, 255.0)
        # waterfalls dropping into the sky fade out over the last cells of the map (dithered)
        fall = self.lab == M["fall"]
        b = self._bayer()
        fade = np.clip((self.h - np.arange(self.h)[:, None]) / (3.0 * T), 0, 1)
        alpha = np.where(fall & (fade < b), 0.0, alpha)
        ground = np.concatenate([rgb, alpha[..., None]], -1)
        water = np.zeros((self.h, self.w, 4), np.float32)
        wt, pd = (self.lab == M["water"]) | (self.lab == M["sea"]), self.lab == M["puddle"]
        water[..., 0] = (wt | pd | fall) * 255.0
        water[..., 1] = deep * 255.0 * wt + fall * 128.0
        # B: 255 puddle, 128 waterfall, 0 open water
        water[..., 2] = pd * 255.0 + fall * 128.0
        water[..., 3] = 255.0
        return ground, water

    def _flat_contrast(self):
        """Flat colour areas with dither only in narrow bands (ART_DIRECTION: no area noise).
        Elysia keeps its baked look bit for bit (ADR-045, ADR-031)."""
        return 3.0 if self.style_name == "elysia" else 6.0

    def _grass(self, g):
        big = self.noise(36, 3)
        mid = self.noise(11, 2)
        v = 0.5 + 0.13 * centered(big) + 0.07 * centered(mid)
        self.put(g, "grass", v, contrast=self._flat_contrast())
        # natural variation: drier patches and lusher, darker hollows with dithered borders
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        patch = self.noise(48, 3)
        amount = {"elysia": 0.0, "tal": 0.6, "wald": 0.5}.get(self.style_name, 0.5)
        dry = g & ((patch - 0.6) * 10 * amount > b)
        lush = g & ((0.38 - patch) * 10 * amount > b)
        self.rid[dry] = self.ramp_ids["grass_dry"]
        self.rid[lush] = self.ramp_ids["grass_lush"]
        # tufts in loose clusters: shapes, not per-pixel noise
        n = self.h * self.w // 420
        cy = self.rng.integers(3, self.h - 3, n)
        cx = self.rng.integers(3, self.w - 3, n)
        dens = self.noise(20, 1)
        grass_ids = (self.ramp_ids["grass"], self.ramp_ids["grass_dry"], self.ramp_ids["grass_lush"])
        for y0, x0 in zip(cy, cx):
            k = 2 + int(dens[y0, x0] * 6)
            for _ in range(k):
                y = int(y0 + self.rng.normal(0, 3.0))
                x = int(x0 + self.rng.normal(0, 4.0))
                stamp = TUFTS[self.rng.integers(len(TUFTS))]
                for dy, dx, d in stamp:
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < self.h and 0 <= xx < self.w and g[yy, xx] and self.rid[yy, xx] in grass_ids:
                        self.idx[yy, xx] = min(max(self.idx[yy, xx] + d, 0), 4)
        if self.style_name == "elysia":
            self._lawn(g)

    def _lawn(self, g):
        """Elysia's lawn is kept: faint mowing stripes and flower dots in an exact lattice,
        one color per row, so the ground itself already reads as too perfect (Bible §9)."""
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        # stripes run outwards from the mirror axis, two cells wide, dithered at the seams
        c = (self.axis + 0.5) * T if self.axis is not None else self.w / 2.0
        band = np.abs(np.arange(self.w)[None, :] + 0.5 - c) / (2.0 * T)
        light = (np.floor(band) % 2 == 0) & (np.abs(band - np.round(band)) * 2.0 * T > 2.0 * b)
        stripe = g & np.broadcast_to(light, g.shape) & (self.rid == self.ramp_ids["grass"])
        self.idx[stripe] = np.minimum(self.idx[stripe] + 1, 3)
        nfl = len(self.style["flowers"])
        step = 12
        for row, y in enumerate(range(6, self.h - 2, step)):
            fid = self.ramp_ids["flower%d" % (row % nfl)]
            x0 = c + (step / 2.0 if row % 2 else 0.0)
            k0 = -int(x0 // step)
            for k in range(k0, int((self.w - x0) // step) + 1):
                x = int(np.floor(x0 + k * step))
                if 1 <= x < self.w - 1 and g[y, x] and g[y + 1, x] and g[y - 1, x]:
                    self.rid[y, x], self.idx[y, x] = fid, 2
                    self.idx[y + 1, x] = max(self.idx[y + 1, x] - 1, 0)

    def _bayer(self):
        """Ordered dither matrix over the map; mirrored on symmetric maps so dithered edges
        drawn after _mirror (shadows, waterfall fade) stay pixel-identical on both sides."""
        cols = np.arange(self.w)
        if self.axis is not None:
            c2 = int((2 * self.axis + 1) * T)
            cols = np.where(cols >= (c2 + 1) // 2, c2 - 1 - cols, cols)
        return pa.BAYER4[np.arange(self.h)[:, None] % 4, cols[None, :] % 4]

    def _mirror(self, *extra):
        """Copies the left half onto the right half around the axis column (pixel exact)."""
        c2 = int((2 * self.axis + 1) * T)  # 2 * axis center in pixels
        x = np.arange((c2 + 1) // 2, self.w)
        src = c2 - 1 - x
        keep = src >= 0
        x, src = x[keep], src[keep]
        out = []
        for a in (self.rid, self.idx, self.lab) + extra:
            a[:, x] = a[:, src]
            out.append(a)
        return out[3] if len(extra) == 1 else out[3:]

    def _path(self, p):
        soft = pa.box_blur(p.astype(np.float32), 5)
        # trodden earth is calm: less speckle than the swept paths of paradise
        speckle = 0.1 if self.style_name == "elysia" else 0.05
        v = 0.5 + speckle * centered(self.noise(14)) + 0.2 * (soft - 0.5)
        self.put(p, "path", v, contrast=self._flat_contrast())
        if self.style_name == "elysia":
            return  # swept paths: no loose pebbles in paradise
        f1, _, cid = pa.worley(self.h, self.w, 6, self.rng, 0.9)
        pick = (cid % 100) < 30
        size = 1.0 + (cid % 7) / 6.0
        peb = (f1 < size) & pick & p
        lit = pa.bump_light(np.clip(size - f1, 0, 2) * pick, 1.4)
        pid = np.where(lit > 0.56, 4, np.where(lit < 0.44, 1, 3))
        self.idx[peb] = pid[peb]

    def _sand(self, sd, sea):
        """Dry sand of the coast (Act VII, M1): pale and warm, wind ripples that run north to south (the wind comes from
        the west), a darker wet band along the sea and a few flecks of shell and grit. Calm: no area noise."""
        if not sd.any():
            return
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        bend = centered(self.noise((24, 9), 2)) * 3.2 + centered(self.noise(6, 1)) * 0.6
        crest = np.sin((xx / RIPPLE_PERIOD + bend) * np.pi * 2.0)
        v = 0.56 + 0.05 * centered(self.noise(16)) + 0.02 * centered(self.noise(5, 1)) + 0.028 * crest
        self.put(sd, "sand", v, contrast=4.0)
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        if sea.any():
            wet = sd & near(sea, WET_SAND)
            self.idx[wet & (b < 0.6)] = np.maximum(self.idx[wet & (b < 0.6)] - 1, 0)
            self.idx[sd & near(sea, 2)] = 0
            self.idx[sd & near(sea, 3) & ~near(sea, 2) & (b < 0.5)] = 1
        # flecks: a light shell, a dark grain, in loose scatter, never in rows
        n = int(sd.sum()) // 260
        ys = self.rng.integers(1, self.h - 1, n * 3)
        xs = self.rng.integers(1, self.w - 1, n * 3)
        placed = 0
        for y, x in zip(ys, xs):
            if placed >= n or not (sd[y, x] and sd[y, x + 1]):
                continue
            kind = int(self.rng.integers(0, 3))
            if kind == 0:
                self.idx[y, x] = 4
                self.idx[y + 1, x] = max(self.idx[y + 1, x] - 1, 0)
            elif kind == 1:
                self.idx[y, x] = 0
            else:
                self.idx[y, x] = 4
                self.idx[y, x + 1] = 3
            placed += 1

    def _sea(self, sea):
        """The open sea (Act VII, M1): pale turquoise in the shallows over a clear green-blue to deep blue further out,
        low wave streaks across the wind and two lines of foam at the shore, one at the sand and one a little out where
        the breakers stand. The animated water shader moves it (the water mask holds it); this is its colour."""
        if not sea.any():
            return
        shallows = pa.box_blur(sea.astype(np.float32), SEA_SHALLOWS, 2)
        depth = np.clip((shallows - 0.5) * 2.0, 0, 1)
        streak = np.sin((np.mgrid[0:self.h, 0:self.w][0].astype(np.float32) / 3.4
                         + centered(self.noise((3, 22), 2)) * 4.0) * np.pi * 2.0)
        v = 0.86 - 0.7 * depth + 0.05 * centered(self.noise(12)) + 0.045 * streak
        self.put(sea, "sea", v, contrast=2.8)
        land = ~sea & (self.lab != M["void"]) & (self.lab != M["fall"])
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        # the first foam lies right at the sand, the second one is a wandering line where the breakers stand
        self.idx[sea & near(land, 1)] = 5
        self.idx[sea & near(land, 3) & ~near(land, 1) & (b < 0.55)] = 4
        line = np.abs(depth - 0.3) < 0.035 + 0.03 * self.noise((5, 14), 2)
        self.idx[sea & line & (self.noise((4, 12), 2) > 0.45) & (b < 0.8)] = 4

    def _mud(self, md):
        v = 0.47 + 0.12 * centered(self.noise(9)) + 0.06 * centered(self.noise(3, 1))
        self.put(md, "mud", v, contrast=2.0)
        sheen = (self.noise((2, 5), 1) > 0.84) & md
        self.idx[sheen] = 3

    def _cobble(self, cb):
        if not cb.any():
            return
        f1, f2, cid = pa.worley(self.h, self.w, 6, self.rng, 0.75)
        gap = f2 - f1
        height = np.clip((gap - 0.9) / 2.5, 0, 1)
        light = pa.bump_light(height * 2.5)
        tone = ((cid * 7919) % 97) / 97.0
        v = 0.56 + 0.08 * centered(tone) + 0.4 * (light - 0.5)
        v = np.where(gap < 1.1, 0.04, v)
        self.put(cb, "stone", v, contrast=2.5)
        # curb: light ring of edge stones with a dark outer line
        edge = near(~cb, 2) & cb
        self.idx[edge] = 3
        self.idx[near(~cb, 1) & cb] = 4
        self.idx[shift(~cb, -1, 0) & cb] = 1
        out = near(cb, 1) & ~cb & (self.lab != M["water"])
        self.rid[out] = self.ramp_ids["stone"]
        self.idx[out] = 0

    def _planks(self, is_):
        for name, vertical in (("planks_v", True), ("planks_h", False)):
            pk = is_[name]
            if not pk.any():
                continue
            yy, xx = np.mgrid[0:self.h, 0:self.w]
            along, across = (yy, xx) if vertical else (xx, yy)
            board = across // 5
            seam = (across % 5) == 4
            grain = self.noise((9, 1) if vertical else (1, 9), 2)
            btone = ((board * 2654435761) % 89) / 89.0
            v = 0.56 + 0.1 * centered(btone) + 0.14 * centered(grain)
            self.put(pk, "wood", v, contrast=2.0)
            self.idx[seam & pk] = 0
            nail = (((along % 16) == 2) | ((along % 16) == 13)) & ((across % 5) == 2)
            self.idx[nail & pk] = 1
            ahead = (1, 0) if vertical else (0, 1)
            start = pk & ~shift(pk, ahead[0], ahead[1])
            end = pk & ~shift(pk, -ahead[0], -ahead[1])
            self.idx[start] = 4
            self.idx[end] = 0
            self.idx[shift(end, -1, 0) & pk & ~end] = 1
            self.planks = pk if not hasattr(self, "planks") else self.planks | pk

    def _marble(self, mb):
        """White stone slabs in staggered rows with a bright curb (Elysia's architecture)."""
        if not mb.any():
            return
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        row = yy // 8
        slab = (xx + (row % 2) * 6) // 12
        tone = ((row * 7919 + slab * 104729) % 97) / 97.0
        v = 0.66 + 0.08 * centered(tone) + 0.05 * centered(self.noise(9))
        seam = ((yy % 8) == 7) | (((xx + (row % 2) * 6) % 12) == 11)
        v = np.where(seam, 0.38, v)
        v = np.where(((yy % 8) == 0) & ~seam, v + 0.12, v)
        self.put(mb, "marble", v, contrast=3.0, dither=False)
        edge = near(~mb, 2) & mb
        self.idx[edge] = 4
        self.idx[near(~mb, 1) & mb] = 3
        self.idx[shift(~mb, -1, 0) & mb] = 1
        low = shift(mb, 1, 0) & ~mb & ~near(self.lab == M["water"], 0)
        self.rid[low] = self.ramp_ids["marble"]
        self.idx[low] = 0

    def _field(self, fd):
        """Vegetable bed: tilled soil in furrows with rows of small plants, wooden edge."""
        if not fd.any():
            return
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        furrow = (yy % 6)
        v = np.where(furrow == 0, 0.62, np.where(furrow >= 4, 0.18, 0.4))
        self.put(fd, "mud", v + 0.05 * centered(self.noise(4)), contrast=3.0, dither=False)
        fid = self.ramp_ids["foliage"]
        gid = self.ramp_ids["grass"]
        for y in range(0, self.h, 6):
            for x in range(3, self.w, 7):
                py, px = y + 2, x + (y // 6) % 2 * 3
                if not (2 <= py < self.h - 3 and 2 <= px < self.w - 3) or not fd[py, px]:
                    continue
                kind = (x * 31 + y * 17) % 3
                if kind == 0:  # cabbage
                    for dy, dx, i in ((0, 0, 4), (-1, 0, 3), (0, -1, 3), (0, 1, 2), (1, 0, 1), (-1, -1, 2),
                                      (-1, 1, 2), (1, -1, 1), (1, 1, 1)):
                        self.rid[py + dy, px + dx], self.idx[py + dy, px + dx] = fid, i + 1
                else:  # sprouts
                    for dy, dx, i in ((0, 0, 3), (-1, -1, 4), (-1, 1, 4), (1, 0, 1)):
                        self.rid[py + dy, px + dx], self.idx[py + dy, px + dx] = gid, i
        edge = near(~fd, 1) & fd
        self.rid[edge] = self.ramp_ids["wood"]
        self.idx[edge] = 2
        self.idx[edge & shift(~fd, -1, 0)] = 1

    def _stairs(self, st):
        """Stone steps down a cliff: light treads, dark risers, darker side walls."""
        if not st.any():
            return
        yy = np.mgrid[0:self.h, 0:self.w][0]
        v = np.where((yy % 5) == 4, 0.15, np.where((yy % 5) == 0, 0.85, 0.62))
        ramp_name = "marble" if "marble" in self.style else "stone"
        self.put(st, ramp_name, v, contrast=3.0, dither=False)
        walls = st & (near(~st, 2) & ~(shift(~st, 2, 0) | shift(~st, -2, 0)))
        self.idx[walls] = 1
        self.idx[st & near(~st, 0) & ~shift(st, 0, 1)] = 0
        self.idx[st & ~shift(st, 0, -1)] = 0

    def _fall(self, fl):
        """Waterfall: vertical streaks, white lip on top, foam where it lands."""
        if not fl.any():
            return
        col = (self.noise((40, 1), 1) * 3).astype(int)
        v = 0.45 + 0.13 * col + 0.08 * centered(self.noise((14, 1), 1))
        self.put(fl, "water", np.clip(v, 0, 1), contrast=3.0, dither=False)
        self.idx[fl & ~shift(fl, 1, 0)] = 4
        self.idx[fl & ~shift(fl, 2, 0) & shift(fl, 1, 0)] = 3
        self.idx[fl & (~shift(fl, 0, 1) | ~shift(fl, 0, -1))] = 1
        # foam where the fall lands: bright core, dithered spray around it
        pool = self.lab == M["water"]
        core = pool & within_below(fl, 4)
        spray = pool & near(core, 3) & ~core
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        self.idx[core] = 4
        self.idx[spray & (b < 0.6)] = 4
        self.idx[spray & (b >= 0.6)] = 3

    def _water(self, is_):
        wt = is_["water"] | is_["sea"]
        depth = pa.box_blur(wt.astype(np.float32), 9)
        deep = np.clip((depth - 0.5) * 2.0, 0, 1)
        v = 0.8 - 0.68 * deep + 0.05 * centered(self.noise(12))
        # pebbles on the bed show through where the water is shallow
        f1, f2, _ = pa.worley(self.h, self.w, 6, self.rng, 0.9)
        bed = np.clip(1.0 - deep * 1.6, 0, 1)
        v = v + np.where(f2 - f1 < 1.0, -0.12, 0.05) * bed
        self.put(wt, "water", v, contrast=2.6)
        planks = getattr(self, "planks", np.zeros_like(wt))
        land = ~wt & ~is_["void"] & ~planks & ~is_["fall"]
        bank = within_below(land, 4) & wt
        self.idx[bank] = np.maximum(self.idx[bank] - 1, 0)
        self.idx[within_below(land, 2) & wt] = 0
        foam = near(land, 1) & wt & ~within_below(land, 3)
        self.idx[foam] = 4
        under_bridge = within_below(planks, 5) & wt
        self.idx[under_bridge] = np.maximum(self.idx[under_bridge] - 2, 0)
        glint = (self.noise((1, 7), 1) > 0.9) & (deep > 0.25) & wt
        self.idx[glint] = 3
        return deep

    def _puddles(self, pd):
        if not pd.any():
            return
        # dark sky reflection, a light streak, dark bank on top and a wet light rim below
        v = 0.42 + 0.06 * centered(self.noise(5))
        self.put(pd, "water", v, contrast=2.0)
        streak = pd & (self.noise((1, 5), 1) > 0.62) & shift(pd, 2, 0) & shift(pd, -1, 0)
        self.idx[streak] = 3
        self.idx[pd & ~shift(pd, 1, 0)] = 0
        mud = self.ramp_ids["mud"]
        top_rim = shift(pd, -1, 0) & ~pd
        low_rim = shift(pd, 1, 0) & ~pd
        side = (shift(pd, 0, 1) | shift(pd, 0, -1)) & ~pd & ~top_rim & ~low_rim
        for mask, i in ((top_rim, 0), (side, 1), (low_rim, 3)):
            self.rid[mask], self.idx[mask] = mud, i

    def _bare_patches(self, g):
        """Small worn, bare spots in the grass (fewer in perfect Elysia)."""
        rate = {"elysia": 0.0, "tal": 0.9, "wald": 0.6}.get(self.style_name, 0.5)
        if rate <= 0:
            return
        spots = self.noise(7, 2)
        bare = g & (spots > 1.0 - 0.07 * rate) & ~near(~g, 6)
        v = 0.42 + 0.1 * centered(self.noise(3, 1))
        idx = pa.quantize(v, self.n("path"), 2.5)
        self.rid[bare] = self.ramp_ids["path"]
        self.idx[bare] = idx[bare]

    def _shore(self, is_):
        """A narrow band of damp sand and earth between grass and open water."""
        wt = is_["water"] | is_["sea"]
        g = is_["grass"]
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        band = g & near(wt, 3)
        inner = g & near(wt, 1)
        self.rid[band & (b < 0.5)] = self.ramp_ids["path"]
        self.idx[band & (b < 0.5)] = 1
        self.rid[inner] = self.ramp_ids["path"]
        self.idx[inner] = 0

    def _edges(self, is_):
        g = is_["grass"]
        low = is_["path"] | is_["mud"] | is_["cobble"] | is_["sand"]
        self.idx[within_below(g, 1) & low] -= 2
        self.idx[(within_below(g, 3) & ~within_below(g, 1)) & low] -= 1
        lip = g & shift(low, -1, 0)
        self.idx[lip] = np.minimum(self.idx[lip] + 1, 4)
        self.idx[:] = np.maximum(self.idx, 0)

    def _glow_meadow(self, g):
        """Night clearing: soft moss with scattered small glowing flowers (no bushes)."""
        density = pa.box_blur(up(self.meadow_cells), 6) + centered(self.noise(6)) * 0.3
        area = g & (density > 0.45)
        moss = area & (self.noise(5, 2) > 0.45)
        self.idx[moss] = np.minimum(self.idx[moss] + 1, 4)
        fl = self.style["flowers"]
        n = int(self.meadow_cells.sum() * T * T / 22)
        ys = self.rng.integers(2, self.h - 2, n)
        xs = self.rng.integers(2, self.w - 2, n)
        for y, x in zip(ys, xs):
            if not area[y, x]:
                continue
            fid = self.ramp_ids["flower%d" % self.rng.integers(len(fl))]
            if self.rng.random() < 0.4:
                for dy, dx, i in ((0, 0, 2), (-1, 0, 1), (0, -1, 1), (0, 1, 1), (1, 0, 0)):
                    self.rid[y + dy, x + dx], self.idx[y + dy, x + dx] = fid, i
            else:
                self.rid[y, x], self.idx[y, x] = fid, 2
                self.idx[y + 1, x] = max(self.idx[y + 1, x] - 1, 0)

    def _grass_clumps(self, g):
        """Leafy bright grass clumps in patches (lush detail like hand-made tilesets)."""
        density = self.noise(26, 2)
        area = g & ~near(~g, 5)
        blobs = []
        for cy in range(4, self.h - 4, 9):
            for cx in range(4, self.w - 4, 9):
                y = int(cy + self.rng.uniform(-4, 4))
                x = int(cx + self.rng.uniform(-4, 4))
                if not area[y, x] or self.meadow_cells[y // T, x // T] > 0:
                    continue
                sparse = 0.75 if self.style_name == "wald" else 0.35
                if density[y, x] < 0.58 or self.rng.random() < sparse:
                    continue
                for _ in range(self.rng.integers(2, 6)):
                    blobs.append((y + self.rng.uniform(-3, 3), x + self.rng.uniform(-5, 5),
                                  self.rng.uniform(2.6, 4.0)))
        if not blobs:
            return
        alpha, value = pa.render_foliage((self.h, self.w), blobs, self.rng, small=(2.0, 3.0))
        alpha &= area
        gid = self.ramp_ids["grass"]
        idx = pa.quantize(np.clip(value * 0.8 + 0.28, 0, 1), self.n("grass"), 3.0, dither=False)
        self.rid[alpha] = gid
        self.idx[alpha] = idx[alpha]
        # dark outline below and right of each clump
        rim = (shift(alpha, 1, 0) | shift(alpha, 0, 1)) & ~alpha & g
        self.idx[rim] = 0

    def _meadow(self, g):
        if self.meadow_cells.sum() == 0:
            return
        if self.style_name == "wald":
            self._glow_meadow(g)
            return
        density = pa.box_blur(up(self.meadow_cells), 6) + centered(self.noise(6)) * 0.3
        area = g & (density > 0.5)
        blobs = []
        for cy in range(0, self.h, 5):
            for cx in range(0, self.w, 5):
                y = cy + self.rng.uniform(-2, 2)
                x = cx + self.rng.uniform(-2, 2)
                iy, ix = int(np.clip(y, 0, self.h - 1)), int(np.clip(x, 0, self.w - 1))
                if area[iy, ix]:
                    blobs.append((y, x, self.rng.uniform(2.6, 4.2)))
        _, alpha, value = pa.render_blobs((self.h, self.w), blobs, self.style["foliage"], self.rng,
                                          leaf_cell=3)
        bush = alpha & g
        idx = pa.quantize(np.clip(value + 0.12, 0, 1), self.n("foliage"), 2.0)
        self.rid[bush] = self.ramp_ids["foliage"]
        self.idx[bush] = idx[bush]
        # blossoms on the upper half of each little bush, colors in drifts
        drift = self.noise(18, 1)
        nfl = len(self.style["flowers"])
        for y, x, r in sorted(blobs):
            if self.rng.random() < 0.15:
                continue
            fy, fx = int(y - r * 0.4), int(x + self.rng.uniform(-1, 1))
            if not (1 <= fy < self.h - 1 and 1 <= fx < self.w - 1):
                continue
            k = int(drift[fy, fx] * nfl) % nfl if self.rng.random() < 0.85 else self.rng.integers(nfl)
            fid = self.ramp_ids["flower%d" % k]
            for dy, dx, i in ((0, 0, 2), (-1, 0, 1), (1, 0, 0), (0, -1, 1), (0, 1, 0)):
                self.rid[fy + dy, fx + dx], self.idx[fy + dy, fx + dx] = fid, i
        # soft shadow under the meadow edge
        sh = within_below(bush, 1) & g & ~bush
        self.idx[sh] = np.maximum(self.idx[sh] - 1, 0)

    def _hedge(self, lab):
        """Forest edges as individual tree crowns (each a cluster of leaf clumps with its own
        tone), trunks visible where the crowns meet open ground, soft shade below."""
        hd = lab == M["hedge"]
        if not hd.any():
            return
        reach = pa.box_blur(hd.astype(np.float32), 5) + centered(self.noise(5)) * 0.2
        rock = lab == M["cliff"]
        if self.wild:
            # trees standing at a rock step lean over its edge; the face below stays open
            rock = rock & ~near(hd, 7)
        clip = (hd | (reach > 0.12)) & (lab != M["void"]) & ~rock & (lab != M["fall"])
        trees = []
        for cy in range(-6, self.h + 6, 17):
            for cx in range(-6, self.w + 6, 17):
                y = cy + self.rng.uniform(-6, 6)
                x = cx + self.rng.uniform(-6, 6)
                iy, ix = int(np.clip(y, 0, self.h - 1)), int(np.clip(x, 0, self.w - 1))
                if hd[iy, ix]:
                    trees.append((y, x, self.rng.uniform(10.5, 15.5), self.rng.uniform(-0.12, 0.1)))
        # a closer row of crowns along the edge, set back a little into the forest, so the edge
        # is a line of trees with bays and bulges rather than the cell grid
        dense = pa.box_blur(hd.astype(np.float32), 4)
        gy, gx = np.gradient(dense)
        edge = hd & near(~hd, 2) if self.wild else np.zeros_like(hd)
        for ey in range(0, self.h, 9):
            for ex in range(0, self.w, 9):
                patch = edge[ey:ey + 9, ex:ex + 9]
                if not patch.any():
                    continue
                py, px = np.argwhere(patch)[self.rng.integers(int(patch.sum()))]
                y, x = ey + py, ex + px
                g = np.array([gy[y, x], gx[y, x]])
                inward = g / (np.linalg.norm(g) + 1e-6)
                depth = self.rng.uniform(2.0, 6.0)
                trees.append((y + inward[0] * depth, x + inward[1] * depth,
                              self.rng.uniform(9.0, 13.0), self.rng.uniform(-0.12, 0.1)))
        trees.sort(key=lambda t: t[0])
        value = np.zeros((self.h, self.w), np.float32)
        alpha = np.zeros((self.h, self.w), bool)
        for y, x, r, tone in trees:
            y0, y1 = int(max(y - r - 6, 0)), int(min(y + r + 6, self.h))
            x0, x1 = int(max(x - r - 6, 0)), int(min(x + r + 6, self.w))
            if y0 >= y1 or x0 >= x1:
                continue
            blobs = [(y - y0, x - x0, r * 0.62)]
            for k in range(7):
                a = k / 7 * 2 * np.pi + self.rng.uniform(-0.3, 0.3)
                d = r * self.rng.uniform(0.35, 0.62)
                blobs.append((y - y0 + np.sin(a) * d * 0.85, x - x0 + np.cos(a) * d, r * self.rng.uniform(0.38, 0.5)))
            a_loc, v_loc = pa.render_foliage((y1 - y0, x1 - x0), blobs, self.rng, clip=clip[y0:y1, x0:x1],
                                             small=(3.0, 4.6))
            sub_v, sub_a = value[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
            sub_v[a_loc] = np.clip(v_loc[a_loc] + tone, 0, 1)
            sub_a |= a_loc
        fid = self.ramp_ids["foliage"]
        # deep inside the forest the floor is in shade; near its edge the meadow shows through
        # (the edge is drawn by the crowns, never by the cell grid)
        deep = hd & ~near(~hd, 10) if self.wild else hd
        self.rid[deep] = fid
        self.idx[deep] = 0
        idx = pa.quantize(value, self.n("foliage"), 3.0, dither=False)
        self.rid[alpha] = fid
        self.idx[alpha] = idx[alpha]
        # trunks below the crowns that stand at the edge toward open ground
        wid = self.ramp_ids["wood"]
        trunks = np.zeros((self.h, self.w), bool)
        for y, x, r, _ in trees:
            probe_y = int(y + r + 3)
            ix = int(np.clip(x, 0, self.w - 1))
            below = self.lab[probe_y, ix] if probe_y < self.h else M["void"]
            # no trunks standing in the stream or on rock (they read as posts)
            if probe_y >= self.h or hd[probe_y, ix] or below in (M["void"], M["cliff"]):
                continue
            if self.wild and below in (M["water"], M["fall"], M["puddle"]):
                continue
            tw = 4 if r < 13 else 5
            for yy in range(int(y + r * 0.4), min(int(y + r + 5), self.h)):
                for xx in range(int(x - tw / 2), int(x + tw / 2) + 1):
                    if 0 <= xx < self.w and not alpha[yy, xx]:
                        trunks[yy, xx] = True
                        self.rid[yy, xx] = wid
                        rel = (xx - (x - tw / 2)) / tw
                        self.idx[yy, xx] = 2 if rel < 0.35 else (1 if rel < 0.75 else 0)
        # shade follows the crowns' outline, not the cells
        cover = alpha | deep | trunks
        below = within_below(cover, 6) & ~cover & (lab != M["void"])
        b = pa.BAYER4[np.arange(self.h)[:, None] % 4, np.arange(self.w)[None, :] % 4]
        d1 = within_below(cover, 2) & below
        self.idx[d1] -= 2
        self.idx[below & ~d1 & (b < 0.55)] -= 1
        side = near(cover, 2) & ~cover & ~below & (lab != M["void"])
        self.idx[side] -= 1
        self.idx[:] = np.maximum(self.idx, 0)

    def _prop_shadows(self):
        """Soft palette shadows under trees, rocks and furniture (light from the top left)."""
        b = self._bayer()
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        # Elysia's light falls straight from above so shadows stay symmetric
        lean = 0 if self.axis is not None else 2
        for cy, cx, (rx, ry) in self.shadows:
            y0, y1 = max(int(cy - ry - 2), 0), min(int(cy + ry + 3), self.h)
            x0, x1 = max(int(cx - rx - 2), 0), min(int(cx + rx + 4), self.w)
            e = ((yy[y0:y1, x0:x1] + 0.5 - cy) / ry) ** 2 + ((xx[y0:y1, x0:x1] + 0.5 - cx - lean) / rx) ** 2
            core = e < 0.55
            rim = (e < 1.0) & ~core & (b[y0:y1, x0:x1] < 0.6)
            sub = self.idx[y0:y1, x0:x1]
            sub[core] -= 2
            sub[rim] -= 1
            np.maximum(sub, 0, out=sub)

    def _cliff(self, lab):
        """Cliff faces in layered stone (wide flat slabs), a rounded grass cap with hanging
        vines on top, ambient occlusion under the cap and a contact shadow at the foot."""
        cl = lab == M["cliff"]
        if not cl.any():
            return
        f1, f2, cid = pa.worley(self.h, self.w, (7, 16), self.rng, 0.7)
        slab = np.clip((f2 - f1) / 2.2, 0, 1)
        light = pa.bump_light(slab * 2.2, 1.2)
        tone = ((cid * 7919) % 97) / 97.0
        top = np.zeros((self.h, self.w), np.float32)
        run = np.zeros((self.h, self.w), np.float32)
        for x in range(self.w):
            col = cl[:, x]
            y = 0
            while y < self.h:
                if col[y]:
                    y0 = y
                    while y < self.h and col[y]:
                        y += 1
                    top[y0:y, x] = np.arange(y - y0)
                    run[y0:y, x] = y - y0
                else:
                    y += 1
        rel = np.where(run > 0, top / np.maximum(run, 1), 0)
        v = 0.74 - 0.42 * rel + 0.1 * centered(tone) + 0.5 * (light - 0.5)
        v = np.where(slab < 0.14, v - 0.26, v)
        v = np.where(top < 4, v - 0.22, v)
        v = np.where(top < 2, v - 0.2, v)
        self.put(cl, "cliff", np.clip(v, 0, 1), contrast=2.6, dither=False)
        # rounded grass cap: scallops of 8-14 px hanging over the edge, light rim on top
        grass = (lab == M["grass"]) | (lab == M["hedge"])
        gid = self.ramp_ids["grass"]
        fid = self.ramp_ids["foliage"]
        period = 11.0
        phase = self.noise((1, 30), 1) * 6.0
        vine = self.noise((1, 1), 1)
        for x in range(self.w):
            col = cl[:, x]
            for y0 in np.nonzero(col[1:] & ~col[:-1])[0] + 1:
                if not grass[y0 - 1, x]:
                    continue
                u = ((x + phase[y0, x] * period) % period) / (period / 2.0) - 1.0
                n = 3 + int(round(3.5 * np.sqrt(max(0.0, 1.0 - u * u))))
                for k in range(n):
                    if y0 + k < self.h and cl[y0 + k, x]:
                        self.rid[y0 + k, x] = gid
                        self.idx[y0 + k, x] = 3 if k < n - 2 else (2 if k < n - 1 else 1)
                # light rim on the grass right above the edge
                for k in (1, 2):
                    if y0 - k >= 0 and grass[y0 - k, x] and self.rid[y0 - k, x] == gid:
                        self.idx[y0 - k, x] = 4 if k == 1 else max(self.idx[y0 - k, x], 3)
                yb = y0 + n
                if yb < self.h and cl[yb, x]:
                    self.idx[yb, x] = 0
                # hanging vines here and there
                if vine[y0, x] > 0.93:
                    length = 5 + int(vine[min(y0 + 3, self.h - 1), x] * 14)
                    for k in range(length):
                        yy = yb + 1 + k
                        if yy < self.h and cl[yy, x]:
                            self.rid[yy, x] = fid
                            self.idx[yy, x] = 3 if k % 3 == 0 else 2
                            if k % 3 == 1 and x + 1 < self.w and cl[yy, x + 1]:
                                self.rid[yy, x + 1], self.idx[yy, x + 1] = fid, 4
        # jagged bottom above void: hanging rocks with a dark outline
        void = lab == M["void"]
        bottom = cl & shift(void, -1, 0)
        jag = (((cid * 104729) % 13) - 2).clip(0, 9)
        for x in range(self.w):
            for y in np.nonzero(bottom[:, x])[0]:
                cut = int(jag[y, x])
                if cut > 0:
                    self.lab[y - cut + 1:y + 1, x] = M["void"]
                self.idx[y - cut, x] = 0
        # contact shadow where the cliff meets ground below, darker right at the foot
        foot = within_below(cl, 4) & ~cl & (self.lab != M["void"]) & (self.lab != M["fall"])
        self.idx[foot] = np.maximum(self.idx[foot] - 1, 0)
        foot1 = within_below(cl, 1) & foot
        self.idx[foot1] = np.maximum(self.idx[foot1] - 1, 0)


# The treeline strip (ADR-045): world pixels above and below the map's top edge.
TREELINE_ABOVE = 64
TREELINE_BELOW = 32
# The forest beyond the treeline (playtest 10.10.: one row of crowns looked cut off before
# the mountains), far to near: height of the crown centers above the map's top edge, crown
# radius range, hill amplitude, haze and opacity. Farther rows are smaller, flatter in
# contrast and hazier, and let a little of the sky's mist through, so the rain hides them too.
TREELINE_ROWS = [
    (40.0, (2.2, 3.0), 7.0, 0.6, 0.7),
    (32.0, (3.0, 4.2), 5.5, 0.46, 0.82),
    (23.0, (4.4, 6.0), 4.0, 0.3, 0.93),
    (13.0, (6.5, 9.0), 2.5, 0.15, 1.0),
]
TREELINE_HAZE = np.array([150, 170, 168], np.float32)


def _hills(rng, w, amplitude):
    """Gentle rises and dips of a forested slope (two slow waves)."""
    x = np.arange(w, dtype=np.float32)
    waves = np.zeros(w, np.float32)
    for length, weight in ((rng.uniform(220, 320), 0.65), (rng.uniform(90, 140), 0.35)):
        waves += weight * np.sin(x / length * 2 * np.pi + rng.uniform(0, 2 * np.pi))
    return waves * amplitude


def _crown_row(rng, h, w, base, radii, amplitude):
    """One row of crowns whose centers follow `base` (strip y) over gentle hills; the canopy
    below the centers is filled in, so no sky shows between this row and the next nearer one.
    Returns (alpha, value)."""
    value = np.zeros((h, w), np.float32)
    alpha = np.zeros((h, w), bool)
    centre = base - _hills(rng, w, amplitude)
    yy = np.arange(h, dtype=np.float32)[:, None]
    # only above the map: below its top edge the map's own forest shows
    under = (yy >= centre[None, :]) & (yy < TREELINE_ABOVE)
    shade = pa.value_noise(h, w, 3, rng)
    value[under] = (0.24 + 0.22 * shade)[under]
    alpha |= under
    lo, hi = radii
    x = -hi
    while x < w + hi:
        r = rng.uniform(lo, hi)
        cy = float(centre[int(np.clip(x, 0, w - 1))]) + rng.uniform(-0.35, 0.3) * r
        pad = int(r) + 3
        y0, y1 = int(max(cy - r - pad, 0)), int(min(cy + r + pad, h))
        x0, x1 = int(max(x - r - pad, 0)), int(min(x + r + pad, w))
        if x1 > x0 and y1 > y0:
            blobs = [(cy - y0, x - x0, r * 0.7)]
            for k in range(4):
                a = k / 4 * 2 * np.pi + rng.uniform(-0.4, 0.4)
                d = r * rng.uniform(0.3, 0.55)
                blobs.append((cy - y0 + np.sin(a) * d * 0.8, x - x0 + np.cos(a) * d, r * rng.uniform(0.4, 0.55)))
            small = (max(1.1, r * 0.3), max(1.6, r * 0.46))
            a_loc, v_loc = pa.render_foliage((y1 - y0, x1 - x0), blobs, rng, small=small)
            sub_v, sub_a = value[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
            sub_v[a_loc] = v_loc[a_loc]
            sub_a |= a_loc
        x += rng.uniform(r * 0.8, r * 1.3)
    return alpha, value


def bake_treeline(baker):
    """The forest's top edge as a strip in front of the map's first rows: crowns of the same
    foliage as the map's forest, of different sizes and some standing tall, so the edge against
    the sky is a silhouette and not the map's border. Behind it the forest goes on over gentle
    hills in rows that grow smaller and hazier up to the foot of the mountains. Where the
    stream leaves the map it flows out from under the nearest row."""
    h, w = TREELINE_ABOVE + TREELINE_BELOW, baker.w
    rng = np.random.default_rng(431)
    far_rng = np.random.default_rng(432)
    ramp = np.array(baker.style["foliage"], np.float32)
    out = np.zeros((h, w, 4), np.float32)
    for height, radii, amplitude, haze, opacity in TREELINE_ROWS:
        alpha, value = _crown_row(far_rng, h, w, TREELINE_ABOVE - height, radii, amplitude)
        flat = 0.5 + (value - 0.5) * (1.0 - haze * 0.6) + haze * 0.12
        idx = pa.quantize(flat, len(ramp), 3.0, dither=False)
        rgb = ramp[np.clip(idx, 0, len(ramp) - 1)] * (1.0 - haze) + TREELINE_HAZE * haze
        out[alpha, :3] = rgb[alpha]
        out[alpha, 3] = opacity * 255.0
    value = np.zeros((h, w), np.float32)
    alpha = np.zeros((h, w), bool)
    x = -8.0
    while x < w + 8:
        r = rng.uniform(10.0, 15.0)
        if rng.random() < 0.14:
            r = rng.uniform(16.0, 19.0)
        cy = TREELINE_ABOVE + 6 + rng.uniform(-2, 4) - (r - 12.0) * 0.5
        tone = rng.uniform(-0.12, 0.1)
        y0, y1 = int(max(cy - r - 6, 0)), int(min(cy + r + 6, h))
        x0, x1 = int(max(x - r - 6, 0)), int(min(x + r + 6, w))
        if x1 > x0:
            blobs = [(cy - y0, x - x0, r * 0.62)]
            for k in range(7):
                a = k / 7 * 2 * np.pi + rng.uniform(-0.3, 0.3)
                d = r * rng.uniform(0.35, 0.62)
                blobs.append((cy - y0 + np.sin(a) * d * 0.85, x - x0 + np.cos(a) * d, r * rng.uniform(0.38, 0.5)))
            a_loc, v_loc = pa.render_foliage((y1 - y0, x1 - x0), blobs, rng, small=(3.0, 4.6))
            sub_v, sub_a = value[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
            sub_v[a_loc] = np.clip(v_loc[a_loc] + tone, 0, 1)
            sub_a |= a_loc
        x += rng.uniform(r * 0.75, r * 1.2)
    idx = pa.quantize(value, len(ramp), 3.0, dither=False)
    rgb = ramp[np.clip(idx, 0, len(ramp) - 1)]
    out[alpha, :3] = rgb[alpha]
    out[alpha, 3] = 255.0
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("map")
    ap.add_argument("--seed", type=int, default=DEFAULT_SEED)
    ap.add_argument("--preview-dir", help="also write <name>_preview.png (sky behind void) here")
    args = ap.parse_args()
    meta, symbols, rows = parse_map(args.map)
    if "ground" not in meta:
        sys.exit("map has no [meta] ground path: %s" % args.map)
    baker = Baker(meta, symbols, rows, args.seed)
    ground, water = baker.bake()
    pa.save_rgba(res_path(meta["ground"]), ground)
    if "water" in meta:
        pa.save_rgba(res_path(meta["water"]), water)
    if "treeline" in meta:
        pa.save_rgba(res_path(meta["treeline"]), bake_treeline(baker))
    write_stamp(args.map, args.seed)
    print("baked %s -> %s (%dx%d)" % (args.map, meta["ground"], baker.w, baker.h))
    if args.preview_dir:
        from PIL import Image
        sky = np.array([150, 205, 235], np.float32) if baker.style_name == "elysia" else np.zeros(3)
        a = ground[..., 3:4] / 255.0
        prev = ground[..., :3] * a + sky * (1 - a)
        name = os.path.splitext(os.path.basename(args.map))[0]
        img = Image.fromarray(prev.clip(0, 255).astype(np.uint8))
        img.save(os.path.join(args.preview_dir, name + "_preview.png"))


if __name__ == "__main__":
    main()
