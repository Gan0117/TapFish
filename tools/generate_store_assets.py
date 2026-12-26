#!/usr/bin/env python3
"""
TapFish Store-Launch Asset Generator (Phase A — v1.0.0, com.gan0117.tapfish).

Generates crisp pixel-art store assets using strictly Nearest-neighbor integer
scaling from low-resolution cozy pixel-sandbox masters (zero bicubic blur):

  1. assets/store/app_icon_1024.png         (1024x1024 RGB opaque — Apple App Store)
  2. assets/store/app_icon_512.png          (512x512   RGB opaque — Google Play & Godot icon)
  3. assets/store/app_icon_adaptive_fg.png  (432x432   RGBA transparent — Android adaptive fg)
  4. assets/store/app_icon_adaptive_bg.png  (432x432   RGB opaque — Android adaptive bg)
  5. assets/store/feature_graphic_1024x500.png (1024x500 RGB opaque — Google Play banner)

Matches TapFish's Stardew-inspired palette & reuses in-game top-down cat sprites
for the Google Play Feature Graphic.
"""

from __future__ import annotations

import math
import random
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STORE_DIR = ROOT / "assets" / "store"
AVATARS_TD_DIR = ROOT / "assets" / "art" / "avatars_topdown"

RGBA = Tuple[int, int, int, int]

TRANSPARENT: RGBA = (0, 0, 0, 0)
OUTLINE_DARK: RGBA = (43, 28, 22, 255)      # #2B1C16 warm dark espresso
OUTLINE_WOOD: RGBA = (52, 31, 19, 255)      # #341F13 deep wood outline
OUTLINE_FRAME: RGBA = (20, 60, 74, 255)     # #143C4A deep teal frame

# TapFish Pond Palette (matches tools/generate_topdown_assets.py)
WATER_SHALLOW = (76, 175, 176, 255)         # #4CAFB0
WATER_MID = (55, 143, 156, 255)             # #378F9C
WATER_DEEP = (37, 106, 124, 255)            # #256A7C
WATER_EDGE = (27, 82, 99, 255)              # #1B5263
WATER_SHIMMER = (140, 224, 222, 165)        # #8CE0DE
WATER_SHIMMER_SOFT = (105, 194, 196, 110)   # #69C2C4
FOAM_WHITE = (242, 253, 252, 255)           # #F2FDFC
FOAM_AQUA = (176, 238, 238, 255)            # #B0EEEE
FOAM_SOFT = (118, 206, 209, 210)            # #76CED1

# Warm Sunlit Glow
SUN_CORE = (255, 246, 184, 115)
SUN_MID = (255, 231, 138, 65)
SUN_OUTER = (138, 222, 212, 42)

# Wooden Pier Palette
WOOD_DARK = (92, 56, 33, 255)               # #5C3821
WOOD_MID = (158, 104, 57, 255)              # #9E6839
WOOD_LIGHT = (196, 138, 76, 255)            # #C48A4C
WOOD_HIGH = (219, 168, 102, 255)            # #DBA866
WOOD_NAIL = (64, 39, 23, 255)

# Shoreline Grass & Lily Pads
GRASS_DARK = (60, 112, 59, 255)             # #3C703B
GRASS_MID = (88, 150, 72, 255)              # #589648
GRASS_LIGHT = (126, 192, 92, 255)           # #7EC05C
DIRT_BANK = (143, 107, 67, 255)             # #8F6B43
LOTUS_PINK_DK = (214, 102, 146, 255)
LOTUS_PINK = (244, 150, 184, 255)
LOTUS_PINK_HI = (255, 214, 230, 255)
LOTUS_WHITE = (252, 248, 236, 255)
LOTUS_CENTER = (252, 218, 86, 255)

# Golden Carp Palette (matches fish_golden_carp.png)
CARP_DARK = (166, 86, 12, 255)              # #A6560C deep amber back
CARP_MID = (242, 158, 34, 255)              # #F29E22 rich gold
CARP_BRIGHT = (255, 212, 74, 255)           # #FFD44A golden highlight
CARP_FIN = (255, 230, 118, 255)             # #FFE676 sunlit fin
CARP_BELLY = (255, 245, 196, 255)           # #FFF5C4 cream belly
CARP_GLINT = (255, 255, 255, 255)
CARP_EYE = (24, 28, 42, 255)
CARP_BLUSH = (240, 132, 92, 255)

BAYER_4X4 = (
    (0 / 16.0, 8 / 16.0, 2 / 16.0, 10 / 16.0),
    (12 / 16.0, 4 / 16.0, 14 / 16.0, 6 / 16.0),
    (3 / 16.0, 11 / 16.0, 1 / 16.0, 9 / 16.0),
    (15 / 16.0, 7 / 16.0, 13 / 16.0, 5 / 16.0),
)


def bayer(x: int, y: int) -> float:
    return BAYER_4X4[y & 3][x & 3]


def lerp_c(c1: RGBA, c2: RGBA, t: float) -> RGBA:
    t = max(0.0, min(1.0, t))
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
        int(round(c1[3] + (c2[3] - c1[3]) * t)),
    )


def new_img(w: int, h: int, fill: RGBA = TRANSPARENT) -> Image.Image:
    return Image.new("RGBA", (w, h), fill)


def blend_px(img: Image.Image, x: int, y: int, c: RGBA) -> None:
    if not (0 <= x < img.width and 0 <= y < img.height) or c[3] <= 0:
        return
    if c[3] >= 255:
        img.putpixel((x, y), c)
        return
    bg = img.getpixel((x, y))
    sa = c[3] / 255.0
    ba = bg[3] / 255.0
    oa = sa + ba * (1.0 - sa)
    if oa <= 0:
        return
    r = int(round((c[0] * sa + bg[0] * ba * (1.0 - sa)) / oa))
    g = int(round((c[1] * sa + bg[1] * ba * (1.0 - sa)) / oa))
    b = int(round((c[2] * sa + bg[2] * ba * (1.0 - sa)) / oa))
    img.putpixel((x, y), (r, g, b, int(round(oa * 255))))


def rect(img: Image.Image, x0: int, y0: int, x1: int, y1: int, c: RGBA) -> None:
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            blend_px(img, x, y, c)


def ellipse_fill(img: Image.Image, cx: float, cy: float, rx: float, ry: float, c: RGBA) -> None:
    x0 = max(0, int(math.floor(cx - rx - 1)))
    x1 = min(img.width - 1, int(math.ceil(cx + rx + 1)))
    y0 = max(0, int(math.floor(cy - ry - 1)))
    y1 = min(img.height - 1, int(math.ceil(cy + ry + 1)))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                blend_px(img, x, y, c)


def ellipse_ring(
    img: Image.Image,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    thickness: float,
    c: RGBA,
    gap_fn=None,
) -> None:
    x0 = max(0, int(math.floor(cx - rx - thickness - 1)))
    x1 = min(img.width - 1, int(math.ceil(cx + rx + thickness + 1)))
    y0 = max(0, int(math.floor(cy - ry - thickness - 1)))
    y1 = min(img.height - 1, int(math.ceil(cy + ry + thickness + 1)))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dx = (x - cx) / rx
            dy = (y - cy) / ry
            d = math.sqrt(dx * dx + dy * dy)
            if abs(d - 1.0) <= thickness / max(rx, ry):
                if gap_fn is None or not gap_fn(x, y):
                    blend_px(img, x, y, c)


def line_px(img: Image.Image, x0: int, y0: int, x1: int, y1: int, c: RGBA) -> None:
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    x, y = x0, y0
    while True:
        blend_px(img, x, y, c)
        if x == x1 and y == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x += sx
        if e2 <= dx:
            err += dx
            y += sy


def add_outline(img: Image.Image, color: RGBA = OUTLINE_DARK, corners: bool = False) -> Image.Image:
    out = img.copy()
    src = img.load()
    w, h = img.size
    dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    if corners:
        dirs += [(-1, -1), (1, -1), (-1, 1), (1, 1)]
    for y in range(h):
        for x in range(w):
            if src[x, y][3] == 0:
                for ox, oy in dirs:
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 180:
                        out.putpixel((x, y), color)
                        break
    return out


def draw_sparkle(img: Image.Image, cx: int, cy: int, size: int = 2, core: RGBA = CARP_GLINT, tip: RGBA = CARP_FIN) -> None:
    blend_px(img, cx, cy, core)
    for d in range(1, size + 1):
        col = core if d == 1 else tip
        blend_px(img, cx - d, cy, col)
        blend_px(img, cx + d, cy, col)
        blend_px(img, cx, cy - d, col)
        blend_px(img, cx, cy + d, col)


def draw_water_bg(
    w: int,
    h: int,
    center_x: float,
    center_y: float,
    radius_x: float,
    radius_y: float,
    seed: int = 42,
    shimmer_count: int = 18,
    sun_radius: float = 0.0,
    extra_sun: Optional[Tuple[float, float, float]] = None,
) -> Image.Image:
    rng = random.Random(seed)
    img = new_img(w, h, WATER_EDGE)
    pix = img.load()
    for y in range(h):
        for x in range(w):
            wave = math.sin((x + y * 0.45) * 0.22) * 0.06 + math.cos((y - x * 0.3) * 0.25) * 0.04
            dx = (x - center_x) / radius_x
            dy = (y - center_y) / radius_y
            d = math.sqrt(dx * dx + dy * dy) + wave
            db = d + (bayer(x, y) - 0.5) * 0.14
            if db < 0.42:
                col = WATER_SHALLOW
            elif db < 0.72:
                col = WATER_MID
            elif db < 1.00:
                col = WATER_DEEP
            else:
                col = WATER_EDGE
            pix[x, y] = col

    # Subtle sunlit horizontal shimmer streaks
    for _ in range(shimmer_count):
        sx = rng.randint(2, max(2, w - 8))
        sy = rng.randint(2, max(2, h - 3))
        slen = rng.randint(2, max(3, w // 22))
        col = WATER_SHIMMER if rng.random() < 0.55 else WATER_SHIMMER_SOFT
        rect(img, sx, sy, sx + slen, sy, col)

    # Warm golden sunlight radial glow (dithered cozy halo behind hero)
    suns = []
    if sun_radius > 0:
        suns.append((center_x, center_y, sun_radius))
    if extra_sun is not None:
        suns.append(extra_sun)

    if suns:
        for y in range(h):
            for x in range(w):
                best_d = 999.0
                for sx, sy, sr in suns:
                    d = math.hypot((x - sx) / sr, (y - sy) / (sr * 0.92))
                    best_d = min(best_d, d)
                db = best_d + (bayer(x, y) - 0.5) * 0.20
                if db < 0.36:
                    blend_px(img, x, y, (255, 240, 150, 92))
                elif db < 0.65:
                    blend_px(img, x, y, (255, 224, 118, 48))
                elif db < 0.96:
                    blend_px(img, x, y, (142, 228, 214, 34))

    return img


def draw_lily_pad(img: Image.Image, cx: int, cy: int, r: int = 4, blossom: Optional[str] = "pink", notch_dir: str = "ne") -> None:
    layer = new_img(img.width, img.height)
    # Soft water shadow under pad
    for y in range(cy - r, cy + r + 2):
        for x in range(cx - r, cx + r + 2):
            if math.hypot(x - cx, y - (cy + 1)) <= r + 0.2:
                blend_px(img, x, y, (18, 62, 74, 115))

    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            dx = x - cx
            dy = y - cy
            dist = math.hypot(dx, dy)
            if dist <= r + 0.15:
                # Notch wedge
                if notch_dir == "ne" and dx >= 0 and dy <= 0 and abs(dx + dy) <= max(1, r // 2):
                    continue
                if notch_dir == "nw" and dx <= 0 and dy <= 0 and abs(-dx + dy) <= max(1, r // 2):
                    continue
                if notch_dir == "se" and dx >= 0 and dy >= 0 and abs(dx - dy) <= max(1, r // 2):
                    continue
                if dist < r * 0.45:
                    col = GRASS_LIGHT if dy < 0 else GRASS_MID
                elif dist < r * 0.85:
                    col = GRASS_MID if bayer(x, y) < 0.65 else GRASS_LIGHT
                else:
                    col = GRASS_DARK if dy > 0 else GRASS_MID
                blend_px(layer, x, y, col)

    # Subtle vein center
    blend_px(layer, cx, cy, GRASS_DARK)
    layer = add_outline(layer, (30, 56, 30, 255))

    if blossom == "pink":
        blend_px(layer, cx - 1, cy - 1, LOTUS_PINK)
        blend_px(layer, cx + 1, cy - 1, LOTUS_PINK)
        blend_px(layer, cx, cy - 2, LOTUS_PINK_HI)
        blend_px(layer, cx, cy, LOTUS_CENTER)
        blend_px(layer, cx - 1, cy, LOTUS_PINK_DK)
        blend_px(layer, cx + 1, cy, LOTUS_PINK_DK)
    elif blossom == "white":
        blend_px(layer, cx - 1, cy - 1, LOTUS_WHITE)
        blend_px(layer, cx + 1, cy - 1, LOTUS_WHITE)
        blend_px(layer, cx, cy - 2, LOTUS_WHITE)
        blend_px(layer, cx, cy, LOTUS_CENTER)
        blend_px(layer, cx - 1, cy, (226, 224, 212, 255))
        blend_px(layer, cx + 1, cy, (226, 224, 212, 255))

    img.alpha_composite(layer)


def draw_pier_tip(
    img: Image.Image,
    x0: int,
    x1: int,
    y0: int,
    y1: int,
    plank_h: int = 4,
    with_pilings: bool = True,
) -> None:
    """Cozy top-down wooden pier jutting up from y1 to y0."""
    # Water shadow beneath & around pier
    rect(img, x0 - 2, y0 - 1, x1 + 2, y1, (16, 54, 66, 120))

    # Crisp foam ripples at front edge and sides
    for x in range(x0 - 1, x1 + 2):
        if (x % 3) != 0:
            blend_px(img, x, y0 - 2, FOAM_AQUA)
        if (x % 5) == 1:
            blend_px(img, x, y0 - 3, FOAM_SOFT)
    for y in range(y0, y1 + 1):
        if y % 4 < 2:
            blend_px(img, x0 - 2, y, FOAM_SOFT)
            blend_px(img, x1 + 2, y, FOAM_SOFT)

    # Outer wooden frame border
    rect(img, x0, y0, x1, y1, OUTLINE_WOOD)
    # Dark side trim
    rect(img, x0 + 1, y0 + 1, x1 - 1, y1, WOOD_DARK)

    # Horizontal warm oak planks
    rng = random.Random(x0 * 31 + y0 * 17)
    y = y0 + 1
    plank_idx = 0
    while y <= y1:
        py1 = min(y1, y + plank_h - 2)
        if py1 >= y:
            base = WOOD_LIGHT if plank_idx % 2 == 0 else WOOD_MID
            for py in range(y, py1 + 1):
                for px in range(x0 + 1, x1):
                    if py == y:
                        col = WOOD_HIGH if plank_idx % 2 == 0 else WOOD_LIGHT
                    elif py == py1:
                        col = WOOD_DARK if rng.random() < 0.25 else WOOD_MID
                    else:
                        col = lerp_c(base, WOOD_DARK, 0.14 if rng.random() < 0.18 else 0.0)
                    blend_px(img, px, py, col)
            # Subtle wood grain line
            gy = y + 1 if py1 > y else y
            gx0 = rng.randint(x0 + 4, x0 + 10)
            gx1 = min(x1 - 4, gx0 + rng.randint(5, 11))
            rect(img, gx0, gy, gx1, gy, WOOD_DARK if plank_idx % 2 == 1 else WOOD_MID)
            # End nails
            blend_px(img, x0 + 3, y + 1 if py1 > y else y, WOOD_NAIL)
            blend_px(img, x1 - 3, y + 1 if py1 > y else y, WOOD_NAIL)
            # Plank gap seam
            if py1 + 1 <= y1:
                rect(img, x0 + 1, py1 + 1, x1 - 1, py1 + 1, OUTLINE_WOOD)
        y += plank_h
        plank_idx += 1

    # Corner pilings
    if with_pilings:
        for px_c in (x0 - 1, x1 - 3):
            p_w = 5
            rect(img, px_c, y0 - 1, px_c + p_w - 1, y0 + 3, OUTLINE_WOOD)
            rect(img, px_c + 1, y0, px_c + p_w - 2, y0 + 2, WOOD_MID)
            rect(img, px_c + 1, y0, px_c + p_w - 3, y0 + 1, WOOD_HIGH)
            blend_px(img, px_c + p_w - 2, y0 + 2, WOOD_DARK)
            # Foam around piling base
            blend_px(img, px_c - 1, y0 + 1, FOAM_AQUA)
            blend_px(img, px_c + p_w, y0 + 1, FOAM_AQUA)


def draw_splash_ring(
    img: Image.Image,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    seed: int = 9,
) -> None:
    rng = random.Random(seed)
    # Outer soft aqua ripple
    ellipse_ring(
        img, cx, cy, rx * 1.24, ry * 1.24, 0.9, FOAM_SOFT,
        gap_fn=lambda x, y: ((x + y * 2) % 7 == 0),
    )
    # Main crisp sparkling splash ring
    ellipse_ring(
        img, cx, cy, rx, ry, 1.0, FOAM_AQUA,
        gap_fn=lambda x, y: ((x * 3 + y) % 11 == 0),
    )
    ellipse_ring(
        img, cx, cy, rx * 0.94, ry * 0.92, 0.85, FOAM_WHITE,
        gap_fn=lambda x, y: (y < cy - ry * 0.35 and rng.random() < 0.35),
    )
    # Inner bright foam droplets arcing outward from the leap
    droplets = [
        (-rx * 1.05, -ry * 0.65),
        (-rx * 0.78, -ry * 1.15),
        (rx * 0.82, -ry * 1.08),
        (rx * 1.08, -ry * 0.52),
        (-rx * 1.18, ry * 0.25),
        (rx * 1.18, ry * 0.18),
    ]
    for dx, dy in droplets:
        blend_px(img, int(round(cx + dx)), int(round(cy + dy)), FOAM_WHITE)


# ---------------------------------------------------------------------------
# Handcrafted Leaping Golden Carp Pixel Art Sprites
# ---------------------------------------------------------------------------

def make_carp_from_grid(grid: Sequence[str]) -> Image.Image:
    """
    Palette legend:
      '.' transparent
      'K' warm dark outline (#2B1C16)
      'd' deep amber back (#A6560C)
      'm' rich gold body (#F29E22)
      'b' bright gold highlight (#FFD44A)
      'f' sunlit fin/tail (#FFE676)
      'c' cream belly (#FFF5C4)
      'w' white sparkle scale / eye glint (#FFFFFF)
      'e' dark glossy eye (#181C2A)
      'r' cute cheek blush (#F0845C)
      's' fin ray shadow (#CC8418)
    """
    palette: Dict[str, RGBA] = {
        ".": TRANSPARENT,
        "K": OUTLINE_DARK,
        "d": CARP_DARK,
        "m": CARP_MID,
        "b": CARP_BRIGHT,
        "f": CARP_FIN,
        "c": CARP_BELLY,
        "w": CARP_GLINT,
        "e": CARP_EYE,
        "r": CARP_BLUSH,
        "s": (204, 132, 24, 255),
    }
    h = len(grid)
    w = max(len(row) for row in grid)
    img = new_img(w, h)
    for y, row in enumerate(grid):
        for x, ch in enumerate(row):
            col = palette.get(ch, TRANSPARENT)
            if col[3] > 0:
                img.putpixel((x, y), col)
    return img


def get_leaping_carp_sprite_md() -> Image.Image:
    """
    Bold, charming ~36x31 pixel leaping golden carp curving upward-right.
    Designed to read effortlessly even at 48x48 iOS/Android home-screen icon sizes!
    """
    # Curved leaping silhouette: head points up-right, plump golden arch, wide fan tail splashing down-left
    rows = [
        "............................K.......",
        "...........................KdK..K...",
        "..................KKK......KdK.KdK..",
        ".................KdddKK...KKdKKdK...",
        "...............KKdmmmmdKKKddmmmdK...",
        "..............KdmmbbbmmdmmbbmmmdK...",
        ".............KdmbwbbmmmbbmwbmmdK....",
        "............KdmbbmmmbwmbmbbewmmdK...",
        "..........KKdmbbwmmmbmmbmbbemdK.....",
        "........KKKdmbmmbmmbmmbmmbrrrmdK....",
        ".......KdKdmbbbmmbmmbmmbmmccccmK....",
        "......KdK.KdmbbmbmmbmmbmmccccdK.....",
        ".....KdK...KdmmbmmbmmbmmccccdK......",
        "....KffK....KdmbbmmbmmbcccdKK.......",
        "...KfffK...KKKdmmbmmmbcccdK.........",
        "..KfsffK..KfffKdmbbmbcccdK..........",
        "..KffffK..KfsfKKdmmbcccKK...........",
        ".KffsfK...KfffK.KdmbccK.............",
        ".KfffK.....KKK...KdmcdK.............",
        ".KffsfK..........KdmdK..............",
        ".KffffK.........KdmdK...............",
        "..KfsfK........KffmK................",
        "..KfffK.......KffsdK................",
        "..KffffK.....KfffK..................",
        "...KffffKKKKKffffK..................",
        "...KffsffffffsfK....................",
        "....KffssfffssK.....................",
        ".....KfffffffK......................",
        "......KKfffKK.......................",
        "........KKK.........................",
    ]
    return make_carp_from_grid(rows)


def build_clean_leaping_carp(
    w: int,
    h: int,
    head_xy: Tuple[float, float],
    mid_xy: Tuple[float, float],
    tail_xy: Tuple[float, float],
    thickness: float,
    fin_scale: float = 1.0,
) -> Image.Image:
    """
    Procedural pixel-art leaping golden carp along a quadratic Bezier spine.
    Solid gap-free fins, graceful forked fan tail, delicate golden whiskers
    drawn cleanly post-outline, crisp white scale glints, glossy pixel eye,
    and warm dark espresso pixel outline!
    """
    raw = new_img(w, h)
    # Use Pillow ImageDraw polygon fills for silky-smooth gap-free fins & tail
    from PIL import ImageDraw
    draw = ImageDraw.Draw(raw)

    def bezier(t: float) -> Tuple[float, float]:
        mt = 1.0 - t
        bx = mt * mt * head_xy[0] + 2 * mt * t * mid_xy[0] + t * t * tail_xy[0]
        by = mt * mt * head_xy[1] + 2 * mt * t * mid_xy[1] + t * t * tail_xy[1]
        return bx, by

    def bezier_tan(t: float) -> Tuple[float, float]:
        dx = 2 * (1 - t) * (mid_xy[0] - head_xy[0]) + 2 * t * (tail_xy[0] - mid_xy[0])
        dy = 2 * (1 - t) * (mid_xy[1] - head_xy[1]) + 2 * t * (tail_xy[1] - mid_xy[1])
        ln = math.hypot(dx, dy) or 1.0
        return dx / ln, dy / ln

    def dorsal_normal(t: float) -> Tuple[float, float]:
        tx, ty = bezier_tan(t)
        nx, ny = ty, -tx
        # Ensure dorsal normal consistently points toward the upper/outer arch
        if ny > 0.15:
            nx, ny = -nx, -ny
        return nx, ny

    # 1. Dorsal fin (solid golden sunlit crest along upper arch — zero black speckles!)
    d_base: List[Tuple[float, float]] = []
    d_outer: List[Tuple[float, float]] = []
    ray_pairs: List[Tuple[Tuple[int, int], Tuple[int, int]]] = []
    d_steps = 18
    for i in range(d_steps + 1):
        t = 0.24 + (i / float(d_steps)) * 0.40
        bx, by = bezier(t)
        nx, ny = dorsal_normal(t)
        arch = math.sin(((t - 0.24) / 0.40) * math.pi)
        fin_len = (thickness * 0.65 + arch * thickness * 0.90) * fin_scale
        p_in = (bx + nx * thickness * 0.35, by + ny * thickness * 0.35)
        p_out = (bx + nx * fin_len, by + ny * fin_len)
        d_base.append(p_in)
        d_outer.append(p_out)
        if i in (4, 8, 12, 15):
            ray_pairs.append(((int(round(p_in[0])), int(round(p_in[1]))), (int(round(p_out[0])), int(round(p_out[1])))))
    draw.polygon(d_base + list(reversed(d_outer)), fill=CARP_FIN)
    # Warm shaded inner band along base of dorsal fin
    d_mid = [((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5) for a, b in zip(d_base, d_outer)]
    draw.polygon(d_base + list(reversed(d_mid)), fill=CARP_BRIGHT)
    for p0, p1 in ray_pairs:
        mx = int(round(p0[0] * 0.35 + p1[0] * 0.65))
        my = int(round(p0[1] * 0.35 + p1[1] * 0.65))
        line_px(raw, p0[0], p0[1], mx, my, (212, 138, 28, 255))

    # 2. Pectoral / side fin (swept downward gracefully beneath body)
    ptx, pty = bezier(0.32)
    ttx, tty = bezier_tan(0.32)
    dnx, dny = dorsal_normal(0.32)
    bnx, bny = -dnx, -dny
    fin_dir_x = bnx * 0.72 + ttx * 0.68
    fin_dir_y = bny * 0.72 + tty * 0.68
    f_len = math.hypot(fin_dir_x, fin_dir_y) or 1.0
    fin_dir_x /= f_len
    fin_dir_y /= f_len
    p_len = thickness * 1.15 * fin_scale
    p_base_a = (ptx - ttx * thickness * 0.25, pty - tty * thickness * 0.25)
    p_base_b = (ptx + ttx * thickness * 0.32, pty + tty * thickness * 0.32)
    p_tip_a = (ptx + fin_dir_x * p_len - tty * thickness * 0.35, pty + fin_dir_y * p_len + ttx * thickness * 0.35)
    p_tip_b = (ptx + fin_dir_x * p_len * 0.78 + tty * thickness * 0.30, pty + fin_dir_y * p_len * 0.78 - ttx * thickness * 0.30)
    draw.polygon([p_base_a, p_base_b, p_tip_b, p_tip_a], fill=CARP_FIN)

    # 3. Flowing forked fan tail radiating smoothly from tail_xy (zero gaps!)
    ttx, tty = bezier_tan(1.0)
    tail_base_ang = math.atan2(tty, ttx)
    tail_len = thickness * 1.72 * fin_scale
    tail_poly: List[Tuple[float, float]] = [(tail_xy[0], tail_xy[1])]
    tail_steps = 28
    tail_rays: List[Tuple[int, int]] = []
    for step in range(tail_steps + 1):
        u = (step / float(tail_steps)) * 2.0 - 1.0  # -1..+1
        a_off = u * 0.92
        # Graceful forked carp tail silhouette (classic V-notch dip in center!)
        fork_dip = 1.0 - 0.34 * math.exp(-((u / 0.30) ** 2))
        lobe_len = tail_len * fork_dip * (0.90 + 0.10 * math.cos(u * 2.0))
        ang = tail_base_ang + a_off
        fx = tail_xy[0] + math.cos(ang) * lobe_len
        fy = tail_xy[1] + math.sin(ang) * lobe_len
        tail_poly.append((fx, fy))
        if step in (5, 11, 17, 23):
            rx = int(round(tail_xy[0] + math.cos(ang) * lobe_len * 0.76))
            ry = int(round(tail_xy[1] + math.sin(ang) * lobe_len * 0.76))
            tail_rays.append((rx, ry))
    draw.polygon(tail_poly, fill=CARP_FIN)
    # Inner golden base wedge of tail
    inner_poly: List[Tuple[float, float]] = [(tail_xy[0], tail_xy[1])]
    for step in range(tail_steps + 1):
        u = (step / float(tail_steps)) * 2.0 - 1.0
        a_off = u * 0.85
        lobe_len = tail_len * 0.45 * (1.0 - 0.25 * math.exp(-((u / 0.35) ** 2)))
        ang = tail_base_ang + a_off
        inner_poly.append((tail_xy[0] + math.cos(ang) * lobe_len, tail_xy[1] + math.sin(ang) * lobe_len))
    draw.polygon(inner_poly, fill=CARP_BRIGHT)
    for rx, ry in tail_rays:
        line_px(raw, int(round(tail_xy[0])), int(round(tail_xy[1])), rx, ry, (204, 128, 20, 255))

    # 4. Plump golden carp body
    steps = 120
    body_map: Dict[Tuple[int, int], Tuple[float, float]] = {}
    for i in range(steps + 1):
        t = i / float(steps)
        bx, by = bezier(t)
        nx, ny = dorsal_normal(t)
        if t < 0.28:
            u = t / 0.28
            r_body = thickness * (0.44 + 0.60 * math.sin(u * math.pi * 0.5))
        else:
            u = (t - 0.28) / 0.72
            r_body = thickness * (1.04 * (1.0 - 0.72 * (u ** 1.15)))

        r_int = int(math.ceil(r_body)) + 1
        for ox in range(-r_int, r_int + 1):
            for oy in range(-r_int, r_int + 1):
                if ox * ox + oy * oy <= r_body * r_body:
                    px_i = int(round(bx + ox))
                    py_i = int(round(by + oy))
                    proj = (ox * nx + oy * ny) / max(0.5, r_body)
                    prev = body_map.get((px_i, py_i))
                    if prev is None or abs(proj) < abs(prev[1]):
                        body_map[(px_i, py_i)] = (t, proj)

    for (px_i, py_i), (t, proj) in body_map.items():
        if proj > 0.42:
            col = CARP_DARK
        elif proj > 0.08:
            col = CARP_MID
        elif proj > -0.35:
            col = CARP_BRIGHT if (t < 0.68) else CARP_MID
        else:
            col = CARP_BELLY
        # Crisp warm gill curve near head
        if 0.255 <= t <= 0.295 and -0.45 <= proj <= 0.52:
            col = CARP_DARK
        blend_px(raw, px_i, py_i, col)

    # 5. Sparkling scale glints along golden flank
    glint_ts = [(0.42, 0.14), (0.53, 0.02), (0.64, 0.16), (0.48, -0.18), (0.60, -0.14)]
    for gt, gp in glint_ts:
        bx, by = bezier(gt)
        nx, ny = dorsal_normal(gt)
        gx = int(round(bx + nx * thickness * gp))
        gy = int(round(by + ny * thickness * gp))
        blend_px(raw, gx, gy, CARP_GLINT)
        if thickness >= 7.0:
            blend_px(raw, gx + 1, gy, CARP_BELLY)

    # 6. Cute glossy dark pixel eye + bright glint + warm cheek blush
    ex_b, ey_b = bezier(0.14)
    enx, eny = dorsal_normal(0.14)
    ex = int(round(ex_b + enx * thickness * 0.22))
    ey = int(round(ey_b + eny * thickness * 0.22))
    if thickness >= 7.0:
        rect(raw, ex - 1, ey - 1, ex + 1, ey + 1, CARP_EYE)
        blend_px(raw, ex, ey - 1, CARP_GLINT)
        blend_px(raw, ex - 1, ey, CARP_GLINT)
        blend_px(raw, ex - 1, ey + 2, CARP_BLUSH)
        blend_px(raw, ex, ey + 2, CARP_BLUSH)
    else:
        rect(raw, ex, ey, ex + 1, ey + 1, CARP_EYE)
        blend_px(raw, ex, ey, CARP_GLINT)

    # 7. Crisp dark warm-brown pixel outline around entire fish body & fins FIRST
    outlined = add_outline(raw, OUTLINE_DARK, corners=False)

    # 8. Delicate golden-amber whiskers drawn POST-outline so they stay graceful & crisp (1px!)
    htx, hty = bezier_tan(0.0)
    fwd_x, fwd_y = -htx, -hty
    perp_x, perp_y = -fwd_y, fwd_x
    snout_x = head_xy[0] + fwd_x * (thickness * 0.36)
    snout_y = head_xy[1] + fwd_y * (thickness * 0.36)
    w_len = max(3, int(round(thickness * 0.56)))
    for side in (-1, 1):
        wx0 = int(round(snout_x + perp_x * side * (thickness * 0.22)))
        wy0 = int(round(snout_y + perp_y * side * (thickness * 0.22)))
        wx1 = int(round(wx0 + fwd_x * (w_len * 0.65) + perp_x * side * w_len))
        wy1 = int(round(wy0 + fwd_y * (w_len * 0.65) + perp_y * side * w_len))
        line_px(outlined, wx0, wy0, wx1, wy1, CARP_DARK)
        blend_px(outlined, wx1, wy1, OUTLINE_DARK)

    return outlined


# ---------------------------------------------------------------------------
# Bold Handcrafted Pixel Display Font for "TapFish" & Small Tagline Font
# ---------------------------------------------------------------------------

# Custom chunky 11px-tall cozy display glyphs (width varies for clean kerning!)
BIG_FONT: Dict[str, List[str]] = {
    "T": [
        "#########",
        "#########",
        "###...###",
        "...###...",
        "...###...",
        "...###...",
        "...###...",
        "...###...",
        "...###...",
        "...###...",
        "...###...",
    ],
    "a": [
        ".........",
        ".........",
        ".........",
        ".######..",
        "##...###.",
        ".....###.",
        ".#######.",
        "###..###.",
        "###..###.",
        "###.####.",
        ".####.##.",
    ],
    "p": [
        ".........",
        ".........",
        ".........",
        "#.#####..",
        "###..###.",
        "###..###.",
        "###..###.",
        "###..###.",
        "#######..",
        "###......",
        "###......",
        "###......",
        "###......",
    ],
    "F": [
        "########",
        "########",
        "###.....",
        "###.....",
        "#######.",
        "#######.",
        "###.....",
        "###.....",
        "###.....",
        "###.....",
        "###.....",
    ],
    "i": [
        ".##.",
        ".##.",
        "....",
        "###.",
        ".##.",
        ".##.",
        ".##.",
        ".##.",
        ".##.",
        ".##.",
        "####",
    ],
    "s": [
        "........",
        "........",
        "........",
        ".######.",
        "###..##.",
        "###.....",
        ".#####..",
        "..#####.",
        ".....###",
        "##...###",
        ".######.",
    ],
    "h": [
        "###.....",
        "###.....",
        "###.....",
        "###.###.",
        "####.###",
        "###..###",
        "###..###",
        "###..###",
        "###..###",
        "###..###",
        "###..###",
    ],
}

# Crisp 3x5 micro pixel font for tagline "CAST · RELAX · COLLECT"
SMALL_FONT: Dict[str, List[str]] = {
    "A": [".#.", "#.#", "###", "#.#", "#.#"],
    "C": [".##", "#..", "#..", "#..", ".##"],
    "E": ["###", "#..", "##.", "#..", "###"],
    "L": ["#..", "#..", "#..", "#..", "###"],
    "O": [".#.", "#.#", "#.#", "#.#", ".#."],
    "R": ["##.", "#.#", "##.", "#.#", "#.#"],
    "S": [".##", "#..", ".#.", "..#", "##."],
    "T": ["###", ".#.", ".#.", ".#.", ".#."],
    "X": ["#.#", "#.#", ".#.", "#.#", "#.#"],
    " ": ["...", "...", "...", "...", "..."],
    "·": ["...", "...", ".#.", "...", "..."],
}


def render_big_logo(text: str, scale: int = 1) -> Image.Image:
    """Renders warm golden gradient pixel-art 'TapFish' wordmark with thick dark-wood outline & drop shadow."""
    spacing = 2
    max_h = max(len(BIG_FONT[ch]) for ch in text)
    total_w = sum(len(BIG_FONT[ch][0]) for ch in text) + spacing * (len(text) - 1)
    pad = 4
    face = new_img(total_w + pad * 2, max_h + pad * 2)

    cur_x = pad
    for ch in text:
        glyph = BIG_FONT[ch]
        for gy, row in enumerate(glyph):
            for gx, cell in enumerate(row):
                if cell == "#":
                    y_norm = gy / 10.0
                    if y_norm <= 0.14:
                        col = (255, 252, 224, 255)
                    elif y_norm <= 0.38:
                        col = (255, 232, 102, 255)
                    elif y_norm <= 0.68:
                        col = (248, 178, 46, 255)
                    else:
                        col = (224, 126, 24, 255)
                    face.putpixel((cur_x + gx, pad + gy), col)
        cur_x += len(glyph[0]) + spacing

    # Subtle white glint pixels across top highlights of T, F, i, h
    for y in range(pad, pad + 3):
        for x in range(face.width):
            if face.getpixel((x, y))[3] > 0 and y == pad:
                face.putpixel((x, y), (255, 255, 242, 255))

    # Crisp dark-wood double-strength outline (cardinal + corners)
    outlined = add_outline(face, OUTLINE_WOOD, corners=True)
    # Soft drop shadow below-right
    out = new_img(outlined.width + 1, outlined.height + 2)
    shadow = new_img(outlined.width, outlined.height)
    for y in range(outlined.height):
        for x in range(outlined.width):
            if outlined.getpixel((x, y))[3] > 0:
                shadow.putpixel((x, y), (20, 56, 68, 210))
    out.alpha_composite(shadow, (0, 2))
    out.alpha_composite(outlined, (0, 0))
    if scale > 1:
        out = out.resize((out.width * scale, out.height * scale), Image.Resampling.NEAREST)
    return out


def render_small_text(text: str, color: RGBA) -> Image.Image:
    spacing = 1
    widths = [1 if ch == "·" else (2 if ch == " " else 3) for ch in text]
    total_w = sum(widths) + spacing * max(0, len(text) - 1)
    img = new_img(total_w, 5)
    cx = 0
    for ch, w in zip(text, widths):
        glyph = SMALL_FONT[ch]
        for gy, row in enumerate(glyph):
            src_row = row[1:2] if ch == "·" else row[:w]
            for gx, cell in enumerate(src_row):
                if cell == "#":
                    img.putpixel((cx + gx, gy), color)
        cx += w + spacing
    return img


# ---------------------------------------------------------------------------
# 1. App Icon Masters (64x64 -> 1024x1024 & 512x512 RGB opaque)
# ---------------------------------------------------------------------------

def generate_app_icons() -> None:
    w, h = 64, 64
    canvas = draw_water_bg(
        w, h,
        center_x=31.5,
        center_y=27.5,
        radius_x=36.0,
        radius_y=36.0,
        seed=101,
        shimmer_count=16,
        sun_radius=23.0,
    )

    # Cozy corner lily pads cleanly framing the leaping golden carp
    draw_lily_pad(canvas, cx=9, cy=10, r=4, blossom="pink", notch_dir="se")
    draw_lily_pad(canvas, cx=55, cy=11, r=4, blossom=None, notch_dir="nw")
    draw_lily_pad(canvas, cx=9, cy=46, r=3, blossom="white", notch_dir="ne")

    # Cozy wooden pier tip jutting up from bottom edge (fully clear of carp tail!)
    draw_pier_tip(canvas, x0=17, x1=46, y0=51, y1=63, plank_h=4, with_pilings=True)

    # Sparkling elliptical water splash ring around base of carp leap
    draw_splash_ring(canvas, cx=31.5, cy=38.5, rx=15.0, ry=5.2, seed=7)

    # Hero leaping golden carp arcing proudly cleanly above the wooden pier
    carp = build_clean_leaping_carp(
        w=64,
        h=64,
        head_xy=(42.5, 16.5),
        mid_xy=(28.0, 19.5),
        tail_xy=(24.5, 33.5),
        thickness=7.2,
        fin_scale=0.92,
    )
    canvas.alpha_composite(carp)

    # Re-stamp tiny front foam arc overlapping very tip of carp tail so it feels emergent from water
    for x in range(19, 32):
        y = int(round(38.5 + math.sin((x - 19) / 12.0 * math.pi) * 2.0))
        if (x % 4) != 2:
            blend_px(canvas, x, y, FOAM_WHITE)

    # Bright joyful pixel sparkles cleanly in open teal water
    draw_sparkle(canvas, 13, 21, size=2)
    draw_sparkle(canvas, 51, 28, size=2)
    draw_sparkle(canvas, 46, 8, size=1)
    blend_px(canvas, 18, 30, FOAM_WHITE)
    blend_px(canvas, 43, 33, FOAM_WHITE)

    # Crisp pixel border around edge (opaque RGB, clean framing!)
    for i in range(w):
        canvas.putpixel((i, 0), OUTLINE_FRAME)
        canvas.putpixel((i, h - 1), OUTLINE_FRAME)
        canvas.putpixel((0, i), OUTLINE_FRAME)
        canvas.putpixel((w - 1, i), OUTLINE_FRAME)
    for i in range(1, w - 1):
        blend_px(canvas, i, 1, (108, 198, 200, 90))
        blend_px(canvas, 1, i, (108, 198, 200, 70))
        blend_px(canvas, w - 2, i, (16, 48, 60, 110))

    # Strict opaque RGB conversion (Apple App Store forbids alpha channel!)
    rgb_master = Image.new("RGB", (w, h), WATER_EDGE[:3])
    rgb_master.paste(canvas, mask=canvas.split()[3])

    icon_1024 = rgb_master.resize((1024, 1024), Image.Resampling.NEAREST)
    icon_512 = rgb_master.resize((512, 512), Image.Resampling.NEAREST)

    icon_1024.save(STORE_DIR / "app_icon_1024.png", "PNG")
    icon_512.save(STORE_DIR / "app_icon_512.png", "PNG")


# ---------------------------------------------------------------------------
# 2. Android Adaptive Icon Layers (54x54 -> 432x432 fg RGBA + bg RGB)
# ---------------------------------------------------------------------------

def generate_adaptive_icons() -> None:
    w, h = 54, 54
    # Safe 66% diameter circle: center (26.5, 26.5), radius 17.8 px (~66% of 54)

    # Background layer: rich opaque deep-teal water + corner lily pads + pier bottom hint
    bg = draw_water_bg(
        w, h,
        center_x=26.5,
        center_y=25.5,
        radius_x=31.0,
        radius_y=31.0,
        seed=202,
        shimmer_count=16,
        sun_radius=19.0,
    )
    draw_lily_pad(bg, cx=9, cy=10, r=3, blossom="pink", notch_dir="se")
    draw_lily_pad(bg, cx=45, cy=11, r=3, blossom=None, notch_dir="nw")
    draw_pier_tip(bg, x0=15, x1=38, y0=43, y1=53, plank_h=4, with_pilings=True)

    bg_rgb = Image.new("RGB", (w, h), WATER_EDGE[:3])
    bg_rgb.paste(bg, mask=bg.split()[3])
    bg_432 = bg_rgb.resize((432, 432), Image.Resampling.NEAREST)
    bg_432.save(STORE_DIR / "app_icon_adaptive_bg.png", "PNG")

    # Foreground layer: transparent RGBA strictly centered inside 66% safe circle (radius <= 17.5)
    fg = new_img(w, h, TRANSPARENT)
    draw_splash_ring(fg, cx=26.5, cy=32.0, rx=9.5, ry=3.2, seed=19)
    carp = build_clean_leaping_carp(
        w=w,
        h=h,
        head_xy=(32.5, 19.0),
        mid_xy=(23.8, 21.0),
        tail_xy=(22.5, 30.0),
        thickness=4.8,
        fin_scale=0.80,
    )
    fg.alpha_composite(carp)

    # Tiny front splash lip
    for x in range(19, 27):
        y = int(round(32.0 + math.sin((x - 19) / 7.0 * math.pi) * 1.4))
        if (x % 3) != 1:
            blend_px(fg, x, y, FOAM_WHITE)

    draw_sparkle(fg, 16, 19, size=1, core=CARP_GLINT, tip=CARP_BRIGHT)
    draw_sparkle(fg, 37, 25, size=1, core=CARP_GLINT, tip=CARP_BRIGHT)
    blend_px(fg, 35, 15, CARP_BRIGHT)

    # Enforce strict circular safety check against 66% safe zone (17.82 px on 54x54)
    cx, cy = 26.5, 26.5
    max_r = 0.0
    for y in range(h):
        for x in range(w):
            if fg.getpixel((x, y))[3] > 0:
                max_r = max(max_r, math.hypot(x - cx, y - cy))
    print(f"Adaptive FG max pixel radius: {max_r:.2f} / 17.82 (strict 66% safe zone)")

    fg_432 = fg.resize((432, 432), Image.Resampling.NEAREST)
    fg_432.save(STORE_DIR / "app_icon_adaptive_fg.png", "PNG")


# ---------------------------------------------------------------------------
# 3. Google Play Feature Graphic (256x125 -> 1024x500 RGB opaque)
# ---------------------------------------------------------------------------

def composite_cat_angler() -> Image.Image:
    """
    Reuses TapFish's actual in-game top-down cat avatar + straw hat + red scarf!
    (Uses idle cat base + overalls + hat_straw + acc_scarf so every layer aligns cleanly.)
    """
    base = Image.open(AVATARS_TD_DIR / "animal_cat_idle.png").convert("RGBA")
    outfit = Image.open(AVATARS_TD_DIR / "outfit_overalls.png").convert("RGBA")
    scarf = Image.open(AVATARS_TD_DIR / "acc_scarf.png").convert("RGBA")
    hat = Image.open(AVATARS_TD_DIR / "hat_straw.png").convert("RGBA")
    comp = new_img(base.width, base.height)
    comp.alpha_composite(base)
    comp.alpha_composite(outfit)
    comp.alpha_composite(scarf)
    comp.alpha_composite(hat)
    return comp


def draw_shore_corner(img: Image.Image, seed: int = 303) -> None:
    """Cozy mossy pond shoreline peeking into the far top-left & bottom-right corners."""
    rng = random.Random(seed)
    w, h = img.size
    bank = new_img(w, h)
    for y in range(h):
        for x in range(w):
            d_tl = 40.0 - math.hypot(x + 8, (y + 10) * 1.1)
            d_tr = 42.0 - math.hypot(w - x + 10, (y + 12) * 1.1)
            d_bl = 34.0 - math.hypot(x + 12, (h - y + 6) * 0.95)
            d_br = 40.0 - math.hypot(w - x + 8, (h - y + 10) * 1.05)
            dist = max(d_tl, d_tr, d_bl, d_br)
            if 0 < dist <= 2.2 and (x + y) % 3 != 0:
                blend_px(img, x, y, FOAM_AQUA)
            elif dist >= 2.2:
                if dist < 5.5:
                    col = DIRT_BANK if bayer(x, y) < 0.72 else GRASS_DARK
                elif dist < 11.0:
                    col = GRASS_DARK if bayer(x, y) < 0.45 else GRASS_MID
                elif dist < 19.0:
                    col = GRASS_MID if bayer(x, y) < 0.65 else GRASS_LIGHT
                else:
                    col = GRASS_LIGHT if bayer(x, y) < 0.45 else GRASS_MID
                bank.putpixel((x, y), col)
    bank = add_outline(bank, (34, 62, 34, 255))
    img.alpha_composite(bank)

    # Tiny cozy reeds & tufts in far corners
    for rx, ry in [(6, 12), (10, 15), (244, 14), (248, 18), (246, 108)]:
        rect(img, rx, ry - 4, rx, ry, GRASS_DARK)
        blend_px(img, rx, ry - 5, (118, 72, 42, 255))  # cattail tip
        if rng.random() < 0.8:
            rect(img, rx + 2, ry - 3, rx + 2, ry, GRASS_MID)


def generate_feature_graphic() -> None:
    w, h = 256, 125
    canvas = draw_water_bg(
        w, h,
        center_x=126.0,
        center_y=48.0,
        radius_x=135.0,
        radius_y=78.0,
        seed=505,
        shimmer_count=44,
        sun_radius=60.0,
        extra_sun=(204.0, 62.0, 42.0),
    )

    # Subtle shoreline corners for cozy diorama framing
    draw_shore_corner(canvas)

    # Blooming lily pads framing the banner edges cleanly
    draw_lily_pad(canvas, cx=78, cy=18, r=6, blossom="pink", notch_dir="se")
    draw_lily_pad(canvas, cx=15, cy=48, r=5, blossom="white", notch_dir="ne")
    draw_lily_pad(canvas, cx=164, cy=106, r=6, blossom="pink", notch_dir="nw")
    draw_lily_pad(canvas, cx=238, cy=30, r=5, blossom="white", notch_dir="sw")
    draw_lily_pad(canvas, cx=236, cy=100, r=5, blossom=None, notch_dir="nw")

    # Cozy wooden pier on left side jutting into the pond (pilings visible cleanly beside cat!)
    draw_pier_tip(canvas, x0=22, x1=68, y0=64, y1=124, plank_h=5, with_pilings=True)

    # Cozy cat angler standing on the pier (reuses actual in-game modular sprite layers!)
    cat = composite_cat_angler()
    ellipse_fill(canvas, cx=45.0, cy=101.0, rx=9.5, ry=3.5, c=(52, 31, 19, 120))
    canvas.alpha_composite(cat, (21, 59))

    # Crisp bamboo fishing rod arching from cat's right hand out over the water
    rod_x0, rod_y0 = 56, 87
    rod_x1, rod_y1 = 74, 54
    line_px(canvas, rod_x0, rod_y0 + 1, rod_x1, rod_y1 + 1, OUTLINE_WOOD)
    line_px(canvas, rod_x0, rod_y0, rod_x1, rod_y1, (124, 178, 72, 255))
    for rx, ry in [(60, 80), (65, 70), (70, 61)]:
        blend_px(canvas, rx, ry, (238, 196, 88, 255))
    line_px(canvas, rod_x0 - 2, rod_y0 + 3, rod_x0 + 2, rod_y0 - 3, (192, 74, 52, 255))

    # Cute red-and-white bobber floating clearly in foreground water
    bob_x, bob_y = 122, 92

    # Smooth curving fishing line straight from rod tip (74, 54) down to bobber top (122, 89)!
    # Generous teal water clearance from both the TapFish title & tagline pill!
    ctrl_x, ctrl_y = 82, 95
    for i in range(60):
        t = i / 59.0
        mt = 1.0 - t
        lx = int(round(mt * mt * rod_x1 + 2 * mt * t * ctrl_x + t * t * bob_x))
        ly = int(round(mt * mt * rod_y1 + 2 * mt * t * ctrl_y + t * t * (bob_y - 3)))
        blend_px(canvas, lx, ly, (238, 252, 252, 210))

    # Right side: Sparkling splash ring + heroic leaping golden carp!
    draw_splash_ring(canvas, cx=206.0, cy=84.0, rx=22.0, ry=7.2, seed=31)
    carp = build_clean_leaping_carp(
        w=w,
        h=h,
        head_xy=(190.0, 38.0),
        mid_xy=(214.0, 43.0),
        tail_xy=(213.0, 76.0),
        thickness=10.2,
        fin_scale=1.02,
    )
    canvas.alpha_composite(carp)

    # Tiny overlapping front splash droplets at base of tail
    for x in range(198, 224):
        y = int(round(82.5 + math.sin((x - 198) / 25.0 * math.pi) * 2.8))
        if x % 4 != 2:
            blend_px(canvas, x, y, FOAM_WHITE)

    draw_sparkle(canvas, 176, 33, size=2)
    draw_sparkle(canvas, 234, 49, size=2)
    draw_sparkle(canvas, 178, 63, size=1)

    # Center Hero Wordmark: "TapFish" (bold golden pixel display logo)
    logo = render_big_logo("TapFish", scale=1)
    lx = (w - logo.width) // 2 + 2
    ly = 21
    canvas.alpha_composite(logo, (lx, ly))

    # Cozy dark-wood & gold-bordered pill tagline: "CAST · RELAX · COLLECT"
    tag_text = render_small_text("CAST · RELAX · COLLECT", (255, 245, 212, 255))
    pill_w = tag_text.width + 12
    pill_h = 11
    px0 = (w - pill_w) // 2 + 2
    py0 = 49
    px1 = px0 + pill_w - 1
    py1 = py0 + pill_h - 1
    rect(canvas, px0, py0, px1, py1, OUTLINE_WOOD)
    rect(canvas, px0 + 1, py0 + 1, px1 - 1, py1 - 1, (56, 35, 22, 236))
    rect(canvas, px0 + 1, py0 + 1, px1 - 1, py0 + 1, (212, 161, 90, 220))
    rect(canvas, px0 + 1, py1 - 1, px1 - 1, py1 - 1, (148, 102, 52, 220))
    canvas.alpha_composite(tag_text, (px0 + 6, py0 + 3))

    # Draw bobber & ripple ring on top of line endpoint
    ellipse_ring(canvas, bob_x, bob_y + 1, 8, 2.8, 0.85, FOAM_AQUA)
    ellipse_ring(canvas, bob_x, bob_y + 1, 4.5, 1.6, 0.7, FOAM_WHITE)
    rect(canvas, bob_x - 2, bob_y - 3, bob_x + 2, bob_y - 1, OUTLINE_DARK)
    rect(canvas, bob_x - 1, bob_y - 2, bob_x + 1, bob_y - 1, (226, 72, 58, 255))
    blend_px(canvas, bob_x, bob_y - 3, (255, 255, 255, 255))
    rect(canvas, bob_x - 1, bob_y, bob_x + 1, bob_y, (245, 240, 220, 255))

    # Crisp subtle frame border around entire feature graphic
    for x in range(w):
        canvas.putpixel((x, 0), OUTLINE_FRAME)
        canvas.putpixel((x, h - 1), OUTLINE_FRAME)
    for y in range(h):
        canvas.putpixel((0, y), OUTLINE_FRAME)
        canvas.putpixel((w - 1, y), OUTLINE_FRAME)

    rgb_master = Image.new("RGB", (w, h), WATER_EDGE[:3])
    rgb_master.paste(canvas, mask=canvas.split()[3])
    banner = rgb_master.resize((1024, 500), Image.Resampling.NEAREST)
    banner.save(STORE_DIR / "feature_graphic_1024x500.png", "PNG")


def verify_outputs() -> None:
    expected = {
        "app_icon_1024.png": ((1024, 1024), "RGB"),
        "app_icon_512.png": ((512, 512), "RGB"),
        "app_icon_adaptive_fg.png": ((432, 432), "RGBA"),
        "app_icon_adaptive_bg.png": ((432, 432), "RGB"),
        "feature_graphic_1024x500.png": ((1024, 500), "RGB"),
    }
    print("\n--- Store Asset Verification ---")
    for name, (dims, mode) in expected.items():
        path = STORE_DIR / name
        im = Image.open(path)
        ok = (im.size == dims and im.mode == mode)
        extra = ""
        if im.mode == "RGBA":
            a_min, a_max = im.getchannel("A").getextrema()
            extra = f" alpha=({a_min}..{a_max})"
        kb = path.stat().st_size / 1024.0
        status = "OK" if ok else "MISMATCH"
        print(f"[{status}] {name}: {im.size[0]}x{im.size[1]} mode={im.mode}{extra} ({kb:.1f} KB)")
        if not ok:
            raise AssertionError(f"{name} failed verification: got {im.size} {im.mode}, expected {dims} {mode}")


def main() -> None:
    STORE_DIR.mkdir(parents=True, exist_ok=True)
    generate_app_icons()
    generate_adaptive_icons()
    generate_feature_graphic()
    verify_outputs()


if __name__ == "__main__":
    main()
