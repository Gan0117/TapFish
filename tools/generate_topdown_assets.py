#!/usr/bin/env python3
"""
TapFish v0.6 Top-Down (俯视) Pixel Sandbox Asset Generator.

Generates all top-down visual assets while preserving existing front-facing
assets/art/avatars/*.png intact:
  1. Top-down 360x640 pixel-sandbox biomes (centered wooden pier x=116..244,
     y=392..640; spotless open casting lane x=125..235, y=85..385):
       - assets/art/biomes/biome_pond.png
       - assets/art/biomes/biome_river.png
       - assets/art/biomes/biome_ocean.png
  2. Top-down back-facing modular animal avatars (48x48 RGBA, Nearest):
       - 7 species x 4 poses (idle, walk_1, walk_2, cast) = 28 PNGs
       - 12 aligned back-facing cosmetic layers (4 hats, 4 outfits, 4 accessories)
       All saved under assets/art/avatars_topdown/
  3. Top-down UI & sandbox sprites under assets/art/ui/:
       - icon_menu.png (24x24)
       - fish_shadow.png (24x12)
       - rod_topdown.png (12x44)

Shared Back-Facing Top-Down Rig Anchors (48x48 canvas, center X = 23.5):
  - Head (back of skull): x = 14..33, y = 11..26 (center 23.5, 19.0, rx=10.0, ry=7.8)
  - Ears: top/side aligned with front-facing rig (pointed/round/floppy/frog/koi)
  - Neck / scarf zone: x = 16..31, y = 25..28
  - Torso / outfit zone: x = 16..31, y = 27..39
  - Sleeves / shoulders (idle): left x = 13..15, right x = 32..34, y = 28..35
  - Feet (idle): left x = 17..21, right x = 26..30, y = 39..43
  - Hat brim anchor: y = 10..13 (centered at x = 23.5)
  - Glasses temple/strap anchor: y = 18..20 (edges x = 11..15 & 32..36, level strap y=19)
  - Backpack anchor: x = 16..31, y = 27..37 (bedroll y = 24..27)
  - Badge anchor: rosette centered at (27.5, 31.0), ribbon tails y = 33..36
"""

from __future__ import annotations

import math
import random
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
ART_BIOMES = ASSETS / "art" / "biomes"
ART_AVATARS_TD = ASSETS / "art" / "avatars_topdown"
ART_UI = ASSETS / "art" / "ui"

RGBA = Tuple[int, int, int, int]

OUTLINE: RGBA = (43, 28, 22, 255)
OUTLINE_COOL: RGBA = (28, 34, 48, 255)
OUTLINE_WOOD: RGBA = (52, 31, 19, 255)
TRANSPARENT: RGBA = (0, 0, 0, 0)

# Pier geometry locked to v0.6 top-down spec
PIER_X0 = 116
PIER_X1 = 244
PIER_Y0 = 392
PIER_Y1 = 639

# Open casting lane that must remain completely unobstructed
LANE_X0 = 125
LANE_X1 = 235
LANE_Y0 = 85
LANE_Y1 = 385

# Ordered 4x4 Bayer matrix normalized to [0, 1)
BAYER_4X4 = (
    (0 / 16.0, 8 / 16.0, 2 / 16.0, 10 / 16.0),
    (12 / 16.0, 4 / 16.0, 14 / 16.0, 6 / 16.0),
    (3 / 16.0, 11 / 16.0, 1 / 16.0, 9 / 16.0),
    (15 / 16.0, 7 / 16.0, 13 / 16.0, 5 / 16.0),
)


# ---------------------------------------------------------------------------
# Color & Pixel Helpers
# ---------------------------------------------------------------------------

def hex_c(h: str, a: int = 255) -> RGBA:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def lerp_c(c1: RGBA, c2: RGBA, t: float) -> RGBA:
    t = max(0.0, min(1.0, t))
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
        int(round(c1[3] + (c2[3] - c1[3]) * t)),
    )


def shade(c: RGBA, factor: float) -> RGBA:
    return (
        max(0, min(255, int(round(c[0] * factor)))),
        max(0, min(255, int(round(c[1] * factor)))),
        max(0, min(255, int(round(c[2] * factor)))),
        c[3],
    )


def new_img(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), TRANSPARENT)


def px(img: Image.Image, x: int, y: int, c: RGBA) -> None:
    if 0 <= x < img.width and 0 <= y < img.height and c[3] > 0:
        if c[3] >= 255:
            img.putpixel((x, y), c)
        else:
            bg = img.getpixel((x, y))
            sa = c[3] / 255.0
            ba = bg[3] / 255.0
            oa = sa + ba * (1.0 - sa)
            if oa <= 0:
                return
            r = int(round((c[0] * sa + bg[0] * ba * (1.0 - sa)) / oa))
            g = int(round((c[1] * sa + bg[1] * ba * (1.0 - sa)) / oa))
            b = int(round((c[2] * sa + bg[2] * ba * (1.0 - sa)) / oa))
            img.putpixel((x, y), (r, g, b, int(round(oa * 255.0))))


def rect(img: Image.Image, x0: int, y0: int, x1: int, y1: int, c: RGBA) -> None:
    if c[3] == 0:
        return
    if c[3] >= 255:
        for y in range(max(0, y0), min(img.height, y1 + 1)):
            for x in range(max(0, x0), min(img.width, x1 + 1)):
                img.putpixel((x, y), c)
    else:
        layer = new_img(img.width, img.height)
        for y in range(max(0, y0), min(img.height, y1 + 1)):
            for x in range(max(0, x0), min(img.width, x1 + 1)):
                layer.putpixel((x, y), c)
        img.alpha_composite(layer)


def ellipse_fill(img: Image.Image, cx: float, cy: float, rx: float, ry: float, c: RGBA) -> None:
    if rx <= 0 or ry <= 0 or c[3] == 0:
        return
    target = img if c[3] >= 255 else new_img(img.width, img.height)
    for y in range(max(0, int(math.floor(cy - ry))), min(img.height, int(math.ceil(cy + ry)) + 1)):
        for x in range(max(0, int(math.floor(cx - rx))), min(img.width, int(math.ceil(cx + rx)) + 1)):
            dx = (x - cx) / rx
            dy = (y - cy) / ry
            if dx * dx + dy * dy <= 1.0:
                target.putpixel((x, y), c)
    if target is not img:
        img.alpha_composite(target)


def ellipse_ring(
    img: Image.Image,
    cx: float,
    cy: float,
    rx_out: float,
    ry_out: float,
    rx_in: float,
    ry_in: float,
    c: RGBA,
    y_min: Optional[int] = None,
    y_max: Optional[int] = None,
) -> None:
    target = new_img(img.width, img.height)
    y0 = max(0, int(math.floor(cy - ry_out))) if y_min is None else max(0, y_min)
    y1 = min(img.height - 1, int(math.ceil(cy + ry_out))) if y_max is None else min(img.height - 1, y_max)
    for y in range(y0, y1 + 1):
        for x in range(max(0, int(math.floor(cx - rx_out))), min(img.width, int(math.ceil(cx + rx_out)) + 1)):
            do = ((x - cx) / rx_out) ** 2 + ((y - cy) / ry_out) ** 2
            di = ((x - cx) / rx_in) ** 2 + ((y - cy) / ry_in) ** 2
            if do <= 1.0 and di > 1.0:
                target.putpixel((x, y), c)
    img.alpha_composite(target)


def line_px(img: Image.Image, x0: int, y0: int, x1: int, y1: int, c: RGBA, thickness: int = 1) -> None:
    dx = abs(x1 - x0)
    dy = abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx - dy
    x, y = x0, y0
    while True:
        if thickness <= 1:
            px(img, x, y, c)
        else:
            r = thickness // 2
            rect(img, x - r, y - r, x + (thickness - 1 - r), y + (thickness - 1 - r), c)
        if x == x1 and y == y1:
            break
        e2 = 2 * err
        if e2 > -dy:
            err -= dy
            x += sx
        if e2 < dx:
            err += dx
            y += sy


def add_outline(img: Image.Image, color: RGBA = OUTLINE, corners: bool = False) -> Image.Image:
    out = img.copy()
    w, h = img.size
    src = img.load()
    dst = out.load()
    offsets = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    if corners:
        offsets += [(-1, -1), (1, -1), (-1, 1), (1, 1)]
    for y in range(h):
        for x in range(w):
            if src[x, y][3] == 0:
                for ox, oy in offsets:
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 10:
                        dst[x, y] = color
                        break
    return out


def bayer(x: int, y: int) -> float:
    return BAYER_4X4[y & 3][x & 3]


def save_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG")


def is_in_lane(x: int, y: int, pad: int = 0) -> bool:
    return (LANE_X0 - pad <= x <= LANE_X1 + pad) and (LANE_Y0 - pad <= y <= LANE_Y1 + pad)


# ---------------------------------------------------------------------------
# 1. Shared Top-Down Wooden Pier & Water Helpers (360 x 640)
# ---------------------------------------------------------------------------

def draw_pier_shadow_and_ripples(img: Image.Image, shadow_col: RGBA, foam_col: RGBA, subtle_col: RGBA) -> None:
    """Warm dark-teal drop shadow and gentle foam lapping rings hugging the pier."""
    # Deep water shadow directly below pier front apron & flanking sides
    shadow = new_img(img.width, img.height)
    # Soft outer halo shadow around pier sides and top edge
    rect(shadow, PIER_X0 - 11, PIER_Y0 - 12, PIER_X1 + 11, PIER_Y1, (shadow_col[0], shadow_col[1], shadow_col[2], 70))
    rect(shadow, PIER_X0 - 6, PIER_Y0 - 7, PIER_X1 + 6, PIER_Y1, (shadow_col[0], shadow_col[1], shadow_col[2], 125))
    # Extra depth shadow directly under the overhanging north edge (top-down sun from upper-left/front)
    rect(shadow, PIER_X0 - 2, PIER_Y0 - 3, PIER_X1 + 4, PIER_Y0 + 16, (shadow_col[0], shadow_col[1], shadow_col[2], 150))
    # Right-side shadow slightly thicker for soft sunlight from upper-left
    rect(shadow, PIER_X1 + 1, PIER_Y0 - 2, PIER_X1 + 14, PIER_Y1, (shadow_col[0], shadow_col[1], shadow_col[2], 95))
    img.alpha_composite(shadow)

    # Gentle water foam lines hugging the north front face of pier
    for x in range(PIER_X0 - 4, PIER_X1 + 5):
        wave = int(round(math.sin(x * 0.24) * 1.1))
        if (x // 3) % 4 != 0:
            px(img, x, PIER_Y0 - 4 + wave, foam_col)
        if (x + 2) % 6 < 3:
            px(img, x, PIER_Y0 - 7 + wave, subtle_col)

    # Gentle side edge water ripple streaks
    for y in range(PIER_Y0 + 6, PIER_Y1, 2):
        if ((y // 4) % 3) != 0:
            px(img, PIER_X0 - 4 - ((y // 8) % 2), y, foam_col)
            px(img, PIER_X1 + 4 + ((y // 10) % 2), y, foam_col)
        if (y % 14) in (0, 1, 2, 3):
            px(img, PIER_X0 - 8, y, subtle_col)
            px(img, PIER_X1 + 8, y, subtle_col)


def draw_piling_post(
    img: Image.Image,
    cx: int,
    cy: int,
    foam_col: RGBA,
    foam_soft: RGBA,
    shadow_col: RGBA,
    wood_tint: float = 1.0,
) -> None:
    """Crisp top-down square-rounded wooden piling jutting off the pier edge with water foam ring."""
    # Water shadow under post
    ellipse_fill(img, cx + 2, cy + 4, 8.8, 7.2, (shadow_col[0], shadow_col[1], shadow_col[2], 125))
    # Subtle white water foam rings hugging base where post meets water
    ellipse_ring(img, cx, cy + 1, 10.6, 8.8, 8.8, 7.0, foam_soft)
    ellipse_ring(img, cx, cy + 1, 8.8, 7.1, 7.0, 5.4, foam_col)

    post = new_img(img.width, img.height)
    c_top_hi = shade(hex_c("#D29C63"), wood_tint)
    c_top_mid = shade(hex_c("#B47A44"), wood_tint)
    c_ring = shade(hex_c("#8E5A2E"), wood_tint)
    c_side = shade(hex_c("#7B4A26"), wood_tint)
    c_side_dk = shade(hex_c("#593319"), wood_tint)

    # Vertical submerged trunk visible slightly south/below top cap
    rect(post, cx - 5, cy - 1, cx + 5, cy + 6, c_side)
    rect(post, cx + 2, cy - 1, cx + 5, cy + 6, c_side_dk)
    rect(post, cx - 3, cy + 1, cx - 2, cy + 5, shade(c_side, 1.15))

    # Top cut cap (11x9 rounded timber block)
    rect(post, cx - 5, cy - 5, cx + 5, cy + 2, c_top_mid)
    rect(post, cx - 4, cy - 6, cx + 4, cy + 3, c_top_mid)
    # Sunlit bevel highlight (top-left)
    rect(post, cx - 4, cy - 5, cx + 2, cy - 4, c_top_hi)
    rect(post, cx - 4, cy - 4, cx - 3, cy + 1, c_top_hi)
    # Concentric cut wood-grain ring
    rect(post, cx - 2, cy - 3, cx + 2, cy + 0, c_ring)
    rect(post, cx - 1, cy - 2, cx + 1, cy - 1, c_top_hi)
    px(post, cx, cy - 1, c_ring)
    # Bevel bottom rim
    rect(post, cx - 4, cy + 2, cx + 4, cy + 2, c_side_dk)
    px(post, cx - 4, cy - 5, shade(c_top_hi, 1.1))

    post_ol = add_outline(post, OUTLINE_WOOD)
    img.alpha_composite(post_ol)


def draw_wooden_pier(
    img: Image.Image,
    rng: random.Random,
    foam_col: RGBA,
    foam_soft: RGBA,
    shadow_col: RGBA,
    plank_hue_shift: Tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> None:
    """
    Draw the centered top-down wooden pier (x=116..244, y=392..640) matching the
    user's draft sketch: crisp horizontal planks, bevel highlights, nail dots,
    and protruding side wooden pilings with white water foam rings.
    """
    def tint(h: str) -> RGBA:
        r, g, b, a = hex_c(h)
        return (
            max(0, min(255, int(round(r * plank_hue_shift[0])))),
            max(0, min(255, int(round(g * plank_hue_shift[1])))),
            max(0, min(255, int(round(b * plank_hue_shift[2])))),
            a,
        )

    draw_pier_shadow_and_ripples(img, shadow_col, foam_col, foam_soft)

    pier_layer = new_img(img.width, img.height)

    # Support beams visible slightly as subtle dark edges underneath planks
    c_beam = tint("#5E381D")
    c_beam_dk = tint("#432613")
    rect(pier_layer, PIER_X0 + 1, PIER_Y0 - 1, PIER_X1 - 1, PIER_Y1, c_beam)
    # Under-pier thickness apron peeking slightly at the north top face (y=390..394)
    rect(pier_layer, PIER_X0 + 1, PIER_Y0 - 2, PIER_X1 - 1, PIER_Y0 + 1, c_beam_dk)
    # Left & right structural stringers peeking beneath plank ends
    rect(pier_layer, PIER_X0, PIER_Y0, PIER_X0 + 2, PIER_Y1, c_beam)
    rect(pier_layer, PIER_X1 - 2, PIER_Y0, PIER_X1, PIER_Y1, c_beam)

    plank_palettes = [
        (tint("#B97E47"), tint("#D39B62"), tint("#8F592C")),
        (tint("#AE743F"), tint("#C78F57"), tint("#855227")),
        (tint("#C0854E"), tint("#DAA46B"), tint("#965E2F")),
        (tint("#A66D3A"), tint("#BE8550"), tint("#7D4C24")),
    ]
    c_nail = tint("#42281A")
    c_nail_hi = tint("#7A5236")
    c_seam = tint("#4E2E19")
    c_crack = tint("#6E4223")

    plank_h = 11
    y = PIER_Y0
    idx = 0
    while y <= PIER_Y1:
        y_end = min(PIER_Y1, y + plank_h - 1)
        base, hi, dk = plank_palettes[(idx + rng.randint(0, 1)) % len(plank_palettes)]

        # Subtle natural plank end variation (0..2 px)
        lx = PIER_X0 + (1 if idx % 3 == 0 else 0)
        rx = PIER_X1 - (1 if idx % 4 == 1 else 0)

        # Fill plank body
        rect(pier_layer, lx, y, rx, y_end - 1, base)
        # Top-edge sunlit bevel highlight
        rect(pier_layer, lx + 1, y, rx - 1, y, hi)
        # Slightly softer secondary highlight line
        for x in range(lx + 4, rx - 4):
            if rng.random() < 0.25:
                px(pier_layer, x, y + 1, lerp_c(base, hi, 0.45))

        # Horizontal wood grain streaks
        for _ in range(rng.randint(5, 8)):
            gy = rng.randint(y + 2, max(y + 2, y_end - 2))
            gx0 = rng.randint(lx + 6, rx - 22)
            glen = rng.randint(8, 22)
            gc = dk if rng.random() < 0.65 else lerp_c(base, hi, 0.35)
            rect(pier_layer, gx0, gy, min(rx - 4, gx0 + glen), gy, gc)

        # Occasional cozy wood knot
        if rng.random() < 0.38 and y_end - y >= 8:
            kx = rng.randint(lx + 24, rx - 24)
            ky = y + rng.randint(3, 5)
            rect(pier_layer, kx, ky, kx + 2, ky + 1, dk)
            px(pier_layer, kx + 1, ky, c_crack)

        # Subtle vertical plank butt-joint (offset every row like real timber decking)
        if idx % 2 == 0 and idx > 0:
            jx = 180 + rng.randint(-14, 14)
            rect(pier_layer, jx, y, jx, y_end - 1, c_seam)
            px(pier_layer, jx - 1, y + 1, dk)
            px(pier_layer, jx + 1, y + 1, lerp_c(base, hi, 0.5))
            # Nails flanking the butt-joint
            px(pier_layer, jx - 3, y + 2, c_nail)
            px(pier_layer, jx - 3, y_end - 3, c_nail)
            px(pier_layer, jx + 3, y + 2, c_nail)
            px(pier_layer, jx + 3, y_end - 3, c_nail)

        # Side edge plank darkening (subtle bevel along left/right ends)
        rect(pier_layer, lx, y, lx + 1, y_end - 1, dk)
        rect(pier_layer, rx - 1, y, rx, y_end - 1, shade(dk, 0.9))

        # Horizontal nail pairs near left & right support stringers
        for nx in (PIER_X0 + 7, PIER_X0 + 13, PIER_X1 - 13, PIER_X1 - 7):
            ny1 = y + 2
            ny2 = max(y + 4, y_end - 3)
            px(pier_layer, nx, ny1, c_nail)
            px(pier_layer, nx + 1, ny1, c_nail_hi)
            px(pier_layer, nx, ny2, c_nail)
            px(pier_layer, nx + 1, ny2, c_nail_hi)

        # Bottom plank groove shadow line
        rect(pier_layer, lx, y_end - 1, rx, y_end - 1, dk)
        rect(pier_layer, PIER_X0, y_end, PIER_X1, y_end, c_seam)

        y += plank_h
        idx += 1

    # Highlight very top north edge of pier so it separates sharply from water
    rect(pier_layer, PIER_X0 + 1, PIER_Y0, PIER_X1 - 1, PIER_Y0, tint("#ECC08A"))
    rect(pier_layer, PIER_X0 + 1, PIER_Y0 + 1, PIER_X1 - 1, PIER_Y0 + 1, tint("#D9A368"))

    # Crisp walnut outer perimeter around pier body
    pier_ol = add_outline(pier_layer, OUTLINE_WOOD)
    img.alpha_composite(pier_ol)

    # Cozy coiled rope prop near bottom-left edge of pier (well clear of fishing spot y=392..470)
    rope = new_img(img.width, img.height)
    rc_mid = hex_c("#C9A66B")
    rc_hi = hex_c("#E8CE96")
    rc_dk = hex_c("#8E6E3E")
    ellipse_fill(rope, 134, 594, 8.2, 6.0, rc_dk)
    ellipse_fill(rope, 134, 593, 7.2, 5.0, rc_mid)
    ellipse_ring(rope, 134, 593, 6.2, 4.2, 4.4, 2.8, rc_hi)
    ellipse_ring(rope, 134, 593, 3.4, 2.2, 1.8, 1.0, rc_dk)
    # Soft curved S-tail tucked beside the coil (reads unmistakably as coiled rope)
    px(rope, 141, 595, rc_mid)
    px(rope, 142, 596, rc_mid)
    px(rope, 143, 597, rc_mid)
    px(rope, 144, 597, rc_hi)
    px(rope, 145, 598, rc_mid)
    px(rope, 145, 599, rc_dk)
    px(rope, 144, 600, rc_mid)
    img.alpha_composite(add_outline(rope, OUTLINE_WOOD))

    # Protruding side wooden pilings (matching user draft sketch side posts!)
    post_ys = [398, 458, 518, 578, 630]
    tint_mul = (plank_hue_shift[0] + plank_hue_shift[1] + plank_hue_shift[2]) / 3.0
    for py in post_ys:
        draw_piling_post(img, PIER_X0 - 4, py, foam_col, foam_soft, shadow_col, tint_mul)
        draw_piling_post(img, PIER_X1 + 4, py, foam_col, foam_soft, shadow_col, tint_mul)


# ---------------------------------------------------------------------------
# 2. Biome Detail Props (strictly OUTSIDE center casting lane x=125..235, y=85..385)
# ---------------------------------------------------------------------------

def draw_lily_pad(
    img: Image.Image,
    cx: int,
    cy: int,
    r: float,
    notch_ang: float,
    has_flower: bool = False,
    flower_pink: bool = True,
) -> None:
    """Cozy top-down lily pad with notch, radial leaf vein highlight, shadow & optional lotus."""
    # Water shadow
    ellipse_fill(img, cx + 1, cy + 2, r + 1.0, r * 0.85 + 0.8, (20, 62, 68, 115))
    # Subtle ripple around pad
    ellipse_ring(img, cx, cy + 1, r + 2.8, r * 0.85 + 2.4, r + 1.6, r * 0.85 + 1.3, (215, 248, 250, 120))

    pad = new_img(img.width, img.height)
    c_dk = hex_c("#3B7A43")
    c_mid = hex_c("#58A656")
    c_hi = hex_c("#86D16C")
    c_vein = hex_c("#478C48")

    ry = r * 0.84
    for y in range(max(0, int(cy - ry - 1)), min(img.height, int(cy + ry + 2))):
        for x in range(max(0, int(cx - r - 1)), min(img.width, int(cx + r + 2))):
            dx = x - cx
            dy = (y - cy) / 0.84
            dist = math.hypot(dx, dy)
            if dist <= r:
                ang = math.atan2(dy, dx)
                diff = abs((ang - notch_ang + math.pi) % (2 * math.pi) - math.pi)
                if diff > 0.34 or dist < 1.5:
                    if dist > r - 1.2:
                        col = c_dk
                    elif dx < 0 and dy < 0 and dist < r * 0.65:
                        col = c_hi
                    elif abs(dx) <= 0.7 or abs(dy) <= 0.7:
                        col = c_vein
                    else:
                        col = c_mid
                    pad.putpixel((x, y), col)
    img.alpha_composite(add_outline(pad, hex_c("#224228")))

    if has_flower:
        fl = new_img(img.width, img.height)
        c_p1 = hex_c("#F48FB1") if flower_pink else hex_c("#FFF1E6")
        c_p2 = hex_c("#FCE4EC") if flower_pink else hex_c("#FFFFFF")
        c_p3 = hex_c("#D85B88") if flower_pink else hex_c("#E8C4B4")
        c_ctr = hex_c("#FFD54F")
        # Outer petal ring
        for a_deg in (0, 60, 120, 180, 240, 300):
            ar = math.radians(a_deg)
            px_x = cx + math.cos(ar) * (r * 0.36)
            px_y = cy - 1 + math.sin(ar) * (r * 0.28)
            ellipse_fill(fl, px_x, px_y, 2.5, 2.0, c_p3 if a_deg in (60, 120) else c_p1)
        for a_deg in (30, 90, 150, 210, 270, 330):
            ar = math.radians(a_deg)
            px_x = cx + math.cos(ar) * (r * 0.24)
            px_y = cy - 1 + math.sin(ar) * (r * 0.19)
            ellipse_fill(fl, px_x, px_y, 2.0, 1.6, c_p2)
        ellipse_fill(fl, cx, cy - 1, 1.8, 1.4, c_ctr)
        px(fl, cx, cy - 2, hex_c("#FFF9C4"))
        img.alpha_composite(add_outline(fl, hex_c("#632E40") if flower_pink else hex_c("#6E584E")))


def draw_reeds_clump(img: Image.Image, cx: int, cy: int, rng: random.Random, cattails: int = 2) -> None:
    """Top-down cluster of pond reeds and cozy brown cattails."""
    clump = new_img(img.width, img.height)
    c_stem_dk = hex_c("#386636")
    c_stem_mid = hex_c("#588F44")
    c_stem_hi = hex_c("#8AC25F")
    c_cat = hex_c("#7D472A")
    c_cat_hi = hex_c("#A6643C")

    for i in range(6):
        ox = rng.randint(-9, 9)
        oy = rng.randint(-5, 5)
        h = rng.randint(12, 22)
        tilt = rng.randint(-4, 4)
        col = c_stem_hi if i % 3 == 0 else (c_stem_mid if i % 2 == 0 else c_stem_dk)
        line_px(clump, cx + ox, cy + oy, cx + ox + tilt, cy + oy - h, col, 2 if i < 2 else 1)
        if i < cattails:
            tx = cx + ox + tilt
            ty = cy + oy - h + 4
            rect(clump, tx - 1, ty, tx + 1, ty + 5, c_cat)
            px(clump, tx - 1, ty + 1, c_cat_hi)
            px(clump, tx, ty - 2, c_stem_hi)
    img.alpha_composite(add_outline(clump, hex_c("#1E361E")))


def draw_river_boulder(img: Image.Image, cx: int, cy: int, rx: float, ry: float, moss: bool = True) -> None:
    """Smooth mossy alpine river boulder with crisp upstream whitewater foam arc."""
    # Water shadow below/right
    ellipse_fill(img, cx + 2, cy + 3, rx + 2.0, ry + 1.5, (18, 60, 72, 125))
    # Upstream whitewater wake arc (top of boulder where current splits)
    ellipse_ring(
        img, cx, cy - 1, rx + 4.4, ry + 3.2, rx + 2.1, ry + 1.3,
        (232, 250, 255, 190), y_max=int(cy + ry * 0.4),
    )
    ellipse_ring(
        img, cx, cy + 2, rx + 3.2, ry + 2.6, rx + 1.8, ry + 1.2,
        (195, 240, 250, 120), y_min=int(cy),
    )

    rock = new_img(img.width, img.height)
    c_dk = hex_c("#50606B")
    c_mid = hex_c("#748692")
    c_hi = hex_c("#A6B8C4")
    c_moss = hex_c("#4D8F52")
    c_moss_hi = hex_c("#78BA65")

    ellipse_fill(rock, cx, cy, rx, ry, c_dk)
    ellipse_fill(rock, cx - 1, cy - 1, rx * 0.88, ry * 0.82, c_mid)
    ellipse_fill(rock, cx - rx * 0.25, cy - ry * 0.28, rx * 0.52, ry * 0.42, c_hi)
    if moss:
        ellipse_fill(rock, cx + rx * 0.18, cy - ry * 0.22, rx * 0.42, ry * 0.34, c_moss)
        ellipse_fill(rock, cx + rx * 0.12, cy - ry * 0.30, rx * 0.25, ry * 0.20, c_moss_hi)
    img.alpha_composite(add_outline(rock, hex_c("#28353D")))


def draw_pine_canopy(img: Image.Image, cx: int, cy: int, scale: float = 1.0) -> None:
    """Cozy top-down dark evergreen pine crown peeking from shoreline corners."""
    # Ground shadow
    ellipse_fill(img, cx + 3, cy + 4, 21 * scale, 19 * scale, (14, 38, 30, 120))
    pine = new_img(img.width, img.height)
    layers = [
        (18 * scale, hex_c("#1E4433")),
        (14 * scale, hex_c("#2A5E42")),
        (9.5 * scale, hex_c("#3C7D53")),
        (5.2 * scale, hex_c("#59A165")),
    ]
    for idx, (rad, col) in enumerate(layers):
        for a_deg in range(0, 360, 45):
            ar = math.radians(a_deg + idx * 22)
            ox = cx + math.cos(ar) * (rad * 0.46) - (idx * 0.5)
            oy = cy + math.sin(ar) * (rad * 0.46) - (idx * 0.7)
            ellipse_fill(pine, ox, oy, rad * 0.58, rad * 0.54, col)
        ellipse_fill(pine, cx - idx * 0.5, cy - idx * 0.7, rad * 0.52, rad * 0.48, col)
    img.alpha_composite(add_outline(pine, hex_c("#132A20")))


def draw_coral_cluster(img: Image.Image, cx: int, cy: int, kind: int, water_tint: RGBA) -> None:
    """Subtle underwater coral/kelp silhouette blended softly beneath ocean water."""
    c_layer = new_img(img.width, img.height)
    if kind == 0:
        # Coral fan (soft submerged rose/peach)
        c1 = lerp_c(hex_c("#D96B7C"), water_tint, 0.42)
        c2 = lerp_c(hex_c("#F4A4A0"), water_tint, 0.45)
        ellipse_fill(c_layer, cx, cy, 10, 7, (c1[0], c1[1], c1[2], 145))
        for ox, oy, r in [(-6, -3, 4.5), (0, -5, 5.0), (6, -2, 4.2), (-3, 2, 4.0), (4, 3, 3.8)]:
            ellipse_fill(c_layer, cx + ox, cy + oy, r, r * 0.85, (c2[0], c2[1], c2[2], 130))
    elif kind == 1:
        # Submerged golden sea-sponge / reef rock
        c1 = lerp_c(hex_c("#C99E4E"), water_tint, 0.52)
        c2 = lerp_c(hex_c("#E8C87A"), water_tint, 0.54)
        ellipse_fill(c_layer, cx, cy, 12, 8.5, (c1[0], c1[1], c1[2], 140))
        ellipse_fill(c_layer, cx - 2, cy - 2, 7, 5, (c2[0], c2[1], c2[2], 135))
        ellipse_fill(c_layer, cx + 6, cy + 2, 5, 4, (c1[0], c1[1], c1[2], 130))
    else:
        # Submerged kelp ribbons
        c1 = lerp_c(hex_c("#2F7D6A"), water_tint, 0.35)
        c2 = lerp_c(hex_c("#52A88B"), water_tint, 0.40)
        for ox in (-7, -1, 5):
            for k in range(14):
                sx = cx + ox + int(round(math.sin(k * 0.5 + ox) * 2.2))
                sy = cy - 7 + k
                px(c_layer, sx, sy, (c2[0], c2[1], c2[2], 135))
                px(c_layer, sx + 1, sy, (c1[0], c1[1], c1[2], 125))
    img.alpha_composite(c_layer)


# ---------------------------------------------------------------------------
# 3. Top-Down Biomes (360 x 640 RGBA)
# ---------------------------------------------------------------------------

def generate_biome_pond() -> None:
    w, h = 360, 640
    rng = random.Random(601)
    img = new_img(w, h)

    # Cozy sunlit pond water palette (bright clear center casting lane, rich deep teal edges)
    c_shallow = hex_c("#4CAFB0")
    c_mid = hex_c("#378F9C")
    c_deep = hex_c("#256A7C")
    c_edge = hex_c("#1B5263")

    pix = img.load()
    for y in range(h):
        for x in range(w):
            # Subtle 32x32 cozy pixel-sandbox tile wave variation
            tx = (x % 32) / 32.0
            ty = (y % 32) / 32.0
            tile_ripple = math.sin((x + y * 0.4) * 0.085) * 0.05 + math.cos((y - x * 0.25) * 0.11) * 0.04
            # Distance from open casting lane center (180, 260)
            dx = (x - 180.0) / 175.0
            dy = (y - 285.0) / 325.0
            d = math.sqrt(dx * dx + dy * dy) + tile_ripple
            d_bayer = d + (bayer(x, y) - 0.5) * 0.11
            if d_bayer < 0.44:
                col = c_shallow
            elif d_bayer < 0.72:
                col = c_mid
            elif d_bayer < 0.96:
                col = c_deep
            else:
                col = c_edge
            # Very soft sandbox tile border glimmer (subtle!)
            if (x % 32 == 0 or y % 32 == 0) and rng.random() < 0.06:
                col = lerp_c(col, hex_c("#74CCD0"), 0.25)
            pix[x, y] = col

    # Subtle ambient water shimmer streaks (kept sparse & bright in open casting lane)
    c_shimmer = hex_c("#8CE0DE", 110)
    c_shimmer_soft = hex_c("#69C2C4", 80)
    for _ in range(110):
        sx = rng.randint(10, w - 26)
        sy = rng.randint(16, h - 16)
        slen = rng.randint(6, 16)
        # Keep center lane serene and uncrowded
        if is_in_lane(sx, sy, pad=-2) and rng.random() < 0.55:
            continue
        col = c_shimmer if rng.random() < 0.45 else c_shimmer_soft
        rect(img, sx, sy, sx + slen, sy, col)
        if rng.random() < 0.28:
            rect(img, sx + 2, sy + 2, sx + max(3, slen - 5), sy + 2, c_shimmer_soft)

    # Cozy mossy shoreline grass banks peeking into far top & left/right corners ONLY
    # (Strictly outside x=112..248 and leaving wide open water!)
    bank = new_img(w, h)
    c_dirt = hex_c("#8F6B43")
    c_grass_dk = hex_c("#3C703B")
    c_grass_mid = hex_c("#589648")
    c_grass_hi = hex_c("#7EC05C")
    c_foam = hex_c("#DCF7F5", 170)

    def edge_grass(x: int, y: int) -> float:
        """Return >0 distance inside shoreline corner patches."""
        best = -999.0
        # Far top-left curving bank
        best = max(best, 84.0 - math.hypot(x + 12, (y + 10) * 1.05))
        # Far top-right curving bank
        best = max(best, 86.0 - math.hypot(w - x + 12, (y + 12) * 1.05))
        # Left narrow mossy shore strip
        wave_l = math.sin(y * 0.032) * 12.0 + math.cos(y * 0.075) * 5.0
        best = max(best, (34.0 + wave_l) - x)
        # Right narrow mossy shore strip
        wave_r = math.cos(y * 0.029) * 13.0 + math.sin(y * 0.068) * 5.0
        best = max(best, x - (w - 34.0 - wave_r))
        # Far bottom corners flanking bottom edge
        best = max(best, 76.0 - math.hypot(x - 10, (h - y) * 0.9))
        best = max(best, 76.0 - math.hypot(w - x - 10, (h - y) * 0.9))
        return best

    bpx = bank.load()
    for y in range(h):
        for x in range(w):
            dist = edge_grass(x, y)
            if 0 < dist <= 3.0 and (x + y) % 5 < 3:
                px(img, x, y, c_foam)
            elif dist >= 3.0:
                if dist < 8.5:
                    col = c_dirt if bayer(x, y) < 0.72 else c_grass_dk
                elif dist < 17.0:
                    col = c_grass_dk if bayer(x, y) < 0.5 else c_grass_mid
                elif dist < 34.0:
                    col = c_grass_mid if bayer(x, y) < 0.65 else c_grass_hi
                else:
                    col = c_grass_hi if bayer(x, y) < 0.35 else c_grass_mid
                bpx[x, y] = col

    # Soft water bank shadow and shoreline grass outline
    bank_shadow = new_img(w, h)
    bs_px = bank_shadow.load()
    for y in range(h):
        for x in range(w):
            d = edge_grass(x, y)
            if -5.0 <= d < 3.0:
                bs_px[x, y] = (18, 52, 62, 110)
    img.alpha_composite(bank_shadow)
    img.alpha_composite(bank)

    # Cozy grass tufts, mossy pebbles & tiny meadow wildflowers on shoreline banks
    flower_cols = [hex_c("#FFE066"), hex_c("#F7A1C4"), hex_c("#FFF8E7")]
    for _ in range(95):
        fx = rng.randint(2, w - 3)
        fy = rng.randint(2, h - 3)
        d = edge_grass(fx, fy)
        if d > 13.0:
            if rng.random() < 0.22:
                fc = rng.choice(flower_cols)
                px(img, fx, fy, fc)
                px(img, fx + 1, fy, fc)
                px(img, fx, fy + 1, hex_c("#FFF5CC"))
            elif rng.random() < 0.55:
                px(img, fx, fy, c_grass_hi)
                px(img, fx + 1, fy - 1, c_grass_hi)
                px(img, fx + 2, fy, c_grass_dk)
            else:
                rect(img, fx, fy, fx + 2, fy + 1, hex_c("#9BA8A0"))
                px(img, fx, fy, hex_c("#C8D4CC"))

    # Lily pads & pink/cream lotus blossoms along left & right edges + top corners
    # Strictly outside center casting lane (x=125..235, y=85..385)!
    pads = [
        (58, 128, 13, 0.4, True, True),
        (82, 152, 9, -0.6, False, False),
        (52, 224, 15, 1.1, True, False),
        (84, 248, 10, -1.2, False, False),
        (60, 326, 13, 0.9, False, False),
        (88, 358, 10, -0.4, True, True),
        (72, 434, 14, 0.2, True, False),
        (58, 520, 12, 1.6, False, False),
        # Right side
        (298, 122, 14, 2.5, True, True),
        (274, 148, 9, 1.8, False, False),
        (306, 214, 15, -2.3, True, False),
        (276, 244, 10, 2.8, False, False),
        (300, 318, 13, -1.7, True, True),
        (272, 350, 10, 2.1, False, False),
        (288, 430, 14, 2.6, False, False),
        (302, 514, 13, -2.5, True, True),
        # Far top corners (above y=80)
        (112, 52, 12, 0.7, False, False),
        (246, 48, 13, 2.3, True, True),
    ]
    for cx, cy, r, ang, fl, pink in pads:
        draw_lily_pad(img, cx, cy, r, ang, has_flower=fl, flower_pink=pink)

    # Reeds & cattails hugging the far side banks and top corners
    reeds_pts = [
        (32, 98, 2), (24, 196, 1), (30, 294, 2), (26, 398, 2), (34, 496, 1),
        (328, 94, 2), (336, 188, 2), (328, 286, 1), (334, 390, 2), (324, 492, 2),
        (68, 36, 1), (294, 34, 1),
    ]
    for rx, ry, ct in reeds_pts:
        draw_reeds_clump(img, rx, ry, rng, cattails=ct)

    # Cozy soft top corners tree canopy hints
    draw_pine_canopy(img, 14, 14, 0.95)
    draw_pine_canopy(img, w - 12, 12, 0.95)

    # Centered top-down wooden pier
    draw_wooden_pier(
        img, rng,
        foam_col=hex_c("#EAFDFC", 215),
        foam_soft=hex_c("#BCEBEB", 120),
        shadow_col=hex_c("#143E4A"),
        plank_hue_shift=(1.02, 1.00, 0.97),
    )
    save_png(img, ART_BIOMES / "biome_pond.png")


def generate_biome_river() -> None:
    w, h = 360, 640
    rng = random.Random(602)
    img = new_img(w, h)

    # Cool alpine turquoise river water palette
    c_shallow = hex_c("#4CC2CE")
    c_mid = hex_c("#2F9FB8")
    c_deep = hex_c("#1F7A99")
    c_edge = hex_c("#155A75")

    pix = img.load()
    for y in range(h):
        for x in range(w):
            # Directional flow modulation sweeping top-left -> bottom-right gently
            flow = math.sin((y * 0.045) + math.sin(x * 0.03) * 1.4) * 0.07
            bank_dist = abs(x - 180.0) / 172.0
            d = bank_dist * 0.85 + flow + (bayer(x, y) - 0.5) * 0.11
            if d < 0.34:
                col = c_shallow
            elif d < 0.62:
                col = c_mid
            elif d < 0.86:
                col = c_deep
            else:
                col = c_edge
            pix[x, y] = col

    # Crisp directional pixel current streaks flowing gently downward
    c_cur_hi = hex_c("#B8F4FA", 130)
    c_cur_mid = hex_c("#74DCE8", 95)
    for _ in range(135):
        sx = rng.randint(24, w - 24)
        sy = rng.randint(8, h - 26)
        slen = rng.randint(10, 24)
        # Keep center casting lane crisp & airy
        if is_in_lane(sx, sy, pad=-2) and rng.random() < 0.58:
            continue
        drift = rng.choice((0, 0, 1))
        col = c_cur_hi if rng.random() < 0.42 else c_cur_mid
        line_px(img, sx, sy, sx + drift, sy + slen, col, 1)
        if rng.random() < 0.25:
            line_px(img, sx + 2, sy + 4, sx + 2 + drift, sy + slen - 3, c_cur_mid, 1)

    # Cool alpine pebble/moss riverbanks on far left & right edges
    bank = new_img(w, h)
    c_pebble_dk = hex_c("#5F6F75")
    c_pebble_mid = hex_c("#839499")
    c_pebble_hi = hex_c("#AEBFC2")
    c_moss_dk = hex_c("#2B5C43")
    c_moss_mid = hex_c("#438057")
    c_foam = hex_c("#E8FBFF", 190)

    def edge_bank(x: int, y: int) -> float:
        wave_l = math.sin(y * 0.038) * 10.0 + math.cos(y * 0.09) * 4.0
        wave_r = math.cos(y * 0.035) * 11.0 + math.sin(y * 0.082) * 4.0
        d = max((36.0 + wave_l) - x, x - (w - 36.0 - wave_r))
        d = max(d, 74.0 - math.hypot(x - 6, y + 6))
        d = max(d, 74.0 - math.hypot(w - x - 6, y + 6))
        return d

    bpx = bank.load()
    for y in range(h):
        for x in range(w):
            dist = edge_bank(x, y)
            if 0 < dist <= 3.2 and (y % 6 < 4):
                px(img, x, y, c_foam)
            elif dist >= 3.2:
                # Organic mottled riverbank pebbles & mossy edge (less checkerboard!)
                n = math.sin(x * 0.45 + y * 0.25) * 0.25 + math.cos(y * 0.55 - x * 0.15) * 0.25
                if dist < 13.0:
                    col = c_pebble_dk if (n + bayer(x, y) * 0.35) < 0.18 else c_pebble_mid
                elif dist < 24.0:
                    col = c_pebble_mid if (n + bayer(x, y) * 0.35) < 0.22 else c_pebble_hi
                else:
                    col = c_moss_dk if (n + bayer(x, y) * 0.35) < 0.15 else c_moss_mid
                bpx[x, y] = col

    # Bank water shadow
    bs = new_img(w, h)
    bs_px = bs.load()
    for y in range(h):
        for x in range(w):
            d = edge_bank(x, y)
            if -5.0 <= d < 3.2:
                bs_px[x, y] = (14, 48, 66, 120)
    img.alpha_composite(bs)
    img.alpha_composite(bank)

    # Tiny smooth river pebbles along banks
    for _ in range(85):
        px_x = rng.randint(2, w - 3)
        px_y = rng.randint(4, h - 4)
        d = edge_bank(px_x, px_y)
        if 4.0 < d < 26.0:
            r = rng.uniform(1.6, 3.2)
            ellipse_fill(img, px_x, px_y, r, r * 0.8, c_pebble_dk if rng.random() < 0.5 else c_pebble_hi)

    # Mossy river boulders with white upstream foam arcs along left & right sides
    # Strictly outside casting lane (x=125..235, y=85..385)!
    boulders = [
        (56, 118, 15, 11, True),
        (80, 158, 9, 7, False),
        (54, 246, 17, 12, True),
        (86, 312, 10, 8, True),
        (60, 394, 15, 11, True),
        (58, 496, 14, 10, False),
        # Right bank
        (304, 112, 16, 12, True),
        (280, 162, 10, 8, False),
        (302, 258, 16, 11, True),
        (274, 326, 9, 7, True),
        (300, 412, 15, 12, True),
        (304, 512, 14, 10, False),
        # Very top corners (y < 72)
        (106, 48, 12, 9, True),
        (254, 52, 13, 9, True),
    ]
    for bx, by, rx, ry, m in boulders:
        draw_river_boulder(img, bx, by, rx, ry, moss=m)

    # Dark alpine pine canopies peeking into far top & side corners
    pines = [
        (10, 16, 1.25), (34, -2, 0.9), (6, 200, 0.85), (4, 376, 0.95), (10, 560, 1.0),
        (w - 10, 16, 1.25), (w - 34, -2, 0.9), (w - 6, 210, 0.85), (w - 4, 372, 0.95), (w - 10, 568, 1.0),
    ]
    for px_c, py_c, sc in pines:
        draw_pine_canopy(img, px_c, py_c, sc)

    # Centered top-down wooden pier (slightly cooler weathered alpine driftwood tone)
    draw_wooden_pier(
        img, rng,
        foam_col=hex_c("#F0FCFF", 225),
        foam_soft=hex_c("#C2F0F7", 130),
        shadow_col=hex_c("#0E3C52"),
        plank_hue_shift=(0.95, 0.97, 1.03),
    )
    save_png(img, ART_BIOMES / "biome_river.png")


def generate_biome_ocean() -> None:
    w, h = 360, 640
    rng = random.Random(603)
    img = new_img(w, h)

    # Deep coastal ocean gradient from sunlit pier shallows to deep sapphire-teal
    c_crest = hex_c("#4CC5D9")
    c_bright = hex_c("#269BBF")
    c_mid = hex_c("#1876A3")
    c_deep = hex_c("#105480")
    c_abyss = hex_c("#0B3A5E")

    pix = img.load()
    for y in range(h):
        yn = y / float(h - 1)  # 0 top (deep sea) -> 1 bottom (sunlit coast shallows)
        for x in range(w):
            swell = math.sin(y * 0.055 + math.cos(x * 0.04) * 1.1) * 0.055
            dx = abs(x - 180.0) / 180.0
            d = (1.0 - yn) * 0.72 + dx * 0.24 + swell + (bayer(x, y) - 0.5) * 0.10
            if d < 0.26:
                col = c_crest
            elif d < 0.48:
                col = c_bright
            elif d < 0.70:
                col = c_mid
            elif d < 0.88:
                col = c_deep
            else:
                col = c_abyss
            pix[x, y] = col

    # Subtle turquoise coastal sandbar glow softly blended under shallow pier zone
    sand_glow = new_img(w, h)
    sg_px = sand_glow.load()
    for y in range(360, h):
        yn = (y - 360) / float(h - 360)
        for x in range(w):
            # Soft glowing shallow apron gently fanning around pier
            a = int(max(0.0, min(42.0, yn * 40.0 + math.sin(x * 0.04 + y * 0.03) * 8.0)))
            if a > 0 and bayer(x, y) < (a / 52.0):
                sg_px[x, y] = (76, 204, 212, 30)
    img.alpha_composite(sand_glow)

    # Subtle underwater coral & reef silhouettes strictly along left & right edges
    corals = [
        (46, 118, 0), (80, 178, 2), (42, 242, 1), (78, 304, 0), (48, 376, 2), (70, 468, 1), (46, 540, 0),
        (314, 126, 1), (282, 186, 0), (316, 250, 2), (284, 316, 1), (312, 392, 0), (292, 474, 2), (314, 548, 1),
        (92, 52, 1), (268, 58, 0),
    ]
    for cx, cy, kind in corals:
        draw_coral_cluster(img, cx, cy, kind, c_mid)

    # Crisp staggered ocean pixel wave crests & seafoam ripples
    c_foam_hi = hex_c("#E8FAFF", 190)
    c_foam_md = hex_c("#9BE3F2", 125)
    for row_y in range(20, h - 18, 26):
        offset_x = 18 if ((row_y // 26) % 2 == 0) else 0
        for col_x in range(14 + offset_x, w - 26, 54):
            wx = col_x + rng.randint(-10, 10)
            wy = row_y + rng.randint(-6, 6)
            # Keep open casting lane light and crystal-clear
            if is_in_lane(wx, wy, pad=-4) and rng.random() < 0.62:
                continue
            wlen = rng.randint(10, 20)
            # Gentle curved crest
            for k in range(wlen):
                arc = int(round(math.sin((k / max(1, wlen - 1)) * math.pi) * 1.8))
                px(img, wx + k, wy - arc, c_foam_hi if k in range(3, wlen - 3) else c_foam_md)
            if rng.random() < 0.45:
                rect(img, wx + 4, wy + 2, wx + wlen - 4, wy + 2, c_foam_md)

    # Dark coastal basalt tide-pool rocks tucked in very far side corners with broken organic surf
    coast_rocks = [
        (16, 20, 28, 22), (8, 52, 16, 12), (10, 588, 24, 18),
        (w - 16, 20, 28, 22), (w - 8, 56, 16, 12), (w - 10, 590, 24, 18),
    ]
    for rx, ry, radx, rady in coast_rocks:
        for deg in range(0, 360, 10):
            if rng.random() < 0.25:
                continue
            ar = math.radians(deg)
            fx = int(round(rx + math.cos(ar) * (radx + 3.0)))
            fy = int(round(ry + math.sin(ar) * (rady + 2.5)))
            px(img, fx, fy, hex_c("#E2FAFF", 165))
            px(img, fx + 1, fy, hex_c("#AEEBF7", 115))
        rk = new_img(w, h)
        ellipse_fill(rk, rx, ry, radx, rady, hex_c("#3C4854"))
        ellipse_fill(rk, rx - 3, ry - 3, radx * 0.72, rady * 0.66, hex_c("#586878"))
        ellipse_fill(rk, rx - 5, ry - 5, radx * 0.38, rady * 0.32, hex_c("#7D91A3"))
        img.alpha_composite(add_outline(rk, hex_c("#1E2832")))

    # Centered top-down weathered coastal pier
    draw_wooden_pier(
        img, rng,
        foam_col=hex_c("#F4FDFF", 230),
        foam_soft=hex_c("#B4EDF7", 140),
        shadow_col=hex_c("#082942"),
        plank_hue_shift=(0.94, 0.94, 0.98),
    )
    save_png(img, ART_BIOMES / "biome_ocean.png")


# ---------------------------------------------------------------------------
# 4. Top-Down Back-Facing Modular Animal Avatars (48 x 48 RGBA)
# ---------------------------------------------------------------------------

def draw_topdown_avatar(
    main_col: str,
    light_col: str,
    dark_col: str,
    ear_style: str = "pointed",
    tail_style: str = "normal",
    pose: str = "idle",
    stripes: bool = False,
    tail_tip: Optional[str] = None,
    spirit_glow: bool = False,
) -> Image.Image:
    """
    Draw a cozy chibi animal character seen from BEHIND / top-down (facing UP
    toward the fishing water). Shares strict anchor coordinates across ALL 7
    species and ALL 4 poses so hats/outfits/accessories fit seamlessly!
    """
    img = new_img(48, 48)
    cm = hex_c(main_col)
    cl = hex_c(light_col)
    cd = hex_c(dark_col)
    ctip = hex_c(tail_tip) if tail_tip else cd
    c_hi = lerp_c(cm, hex_c("#FFFFFF"), 0.25)

    # Pose-specific offsets (head & torso stay firmly anchored at x=23.5, y=11..39!)
    if pose == "idle":
        l_foot_y, r_foot_y = (39, 43), (39, 43)
        l_arm = (13, 28, 15, 35)
        r_arm = (32, 28, 34, 35)
        tail_dx, tail_dy = 0, 0
        head_dy = 0
        shoulder_wide = False
    elif pose == "walk_1":
        l_foot_y, r_foot_y = (37, 41), (40, 44)  # left foot forward, right trailing
        l_arm = (13, 26, 15, 33)
        r_arm = (32, 30, 34, 37)
        tail_dx, tail_dy = -2, 0
        head_dy = 0
        shoulder_wide = False
    elif pose == "walk_2":
        l_foot_y, r_foot_y = (40, 44), (37, 41)  # right foot forward, left trailing
        l_arm = (13, 30, 15, 37)
        r_arm = (32, 26, 34, 33)
        tail_dx, tail_dy = 2, 0
        head_dy = 0
        shoulder_wide = False
    elif pose == "cast":
        l_foot_y, r_foot_y = (38, 42), (40, 44)  # braced throwing stance
        l_arm = (12, 22, 15, 31)                 # left arm balanced up-left
        r_arm = (32, 17, 35, 30)                 # right arm casting UP toward water
        tail_dx, tail_dy = 1, -1
        head_dy = 0
        shoulder_wide = True
    else:
        raise ValueError(f"Unknown pose: {pose}")

    # Body drawn first on clean canvas so outline hugs character silhouette (NOT spirit aura!)

    # 1. Feet (back-facing paws/soles clearly readable in walk cycle!)
    rect(img, 17, l_foot_y[0], 21, l_foot_y[1], cd)
    rect(img, 17, l_foot_y[1] - 1, 21, l_foot_y[1], cm)
    rect(img, 26, r_foot_y[0], 30, r_foot_y[1], cd)
    rect(img, 26, r_foot_y[1] - 1, 30, r_foot_y[1], cm)
    # Cute paw-pad pixel hint on trailing raised sole during walk
    if pose == "walk_1":
        px(img, 28, r_foot_y[1] - 1, cl)
    elif pose == "walk_2":
        px(img, 19, l_foot_y[1] - 1, cl)

    # 2. Arms (behind or beside torso — casting arm reaches UP clearly!)
    rect(img, l_arm[0], l_arm[1], l_arm[2], l_arm[3], cm)
    rect(img, l_arm[0], l_arm[1], l_arm[2], l_arm[1] + 1, cl if pose == "cast" else cm)
    if pose != "cast":
        rect(img, l_arm[0], l_arm[3] - 1, l_arm[2], l_arm[3], cl)

    rect(img, r_arm[0], r_arm[1], r_arm[2], r_arm[3], cm)
    rect(img, r_arm[0], r_arm[1], r_arm[2], r_arm[1] + 1, cl if pose == "cast" else cm)
    if pose != "cast":
        rect(img, r_arm[0], r_arm[3] - 1, r_arm[2], r_arm[3], cl)

    # 3. Torso (standardized back block x=16..31, y=27..39)
    tx0 = 15 if shoulder_wide else 16
    tx1 = 32 if shoulder_wide else 31
    rect(img, tx0, 27, tx1, 30, cm)
    rect(img, 16, 28, 31, 39, cm)
    # Subtle back-of-shoulder light shading so back looks rounded
    rect(img, 18, 28, 29, 32, lerp_c(cm, c_hi, 0.35))
    rect(img, 16, 37, 31, 39, cd)
    if stripes:
        rect(img, 19, 30, 28, 31, cd)
        rect(img, 20, 34, 27, 35, cd)

    # 4. Back-Facing Ears (outer fur color — NO front pink inner ear!)
    if ear_style == "pointed":
        # Cat & Fox: cute pointed ears seen from behind with darker tips
        for base_cx in (16, 31):
            for dy in range(7):
                hw = dy // 2 + 1
                col = cd if dy < 3 else cm
                rect(img, base_cx - hw + 1, 7 + dy + head_dy, base_cx + hw, 7 + dy + head_dy, col)
            # Soft back-ridge highlight
            px(img, base_cx, 10 + head_dy, c_hi)
            px(img, base_cx, 11 + head_dy, c_hi)
    elif ear_style == "round":
        # Bear & Otter: plump rounded ears from behind
        ellipse_fill(img, 16, 11 + head_dy, 3.8, 3.6, cd)
        ellipse_fill(img, 16, 10.5 + head_dy, 2.7, 2.4, cm)
        px(img, 15, 9 + head_dy, c_hi)
        ellipse_fill(img, 31, 11 + head_dy, 3.8, 3.6, cd)
        ellipse_fill(img, 31, 10.5 + head_dy, 2.7, 2.4, cm)
        px(img, 30, 9 + head_dy, c_hi)
    elif ear_style == "floppy":
        # Dog: soft drooping ears hanging beside back of skull
        ellipse_fill(img, 13, 18 + head_dy, 3.3, 6.2, cd)
        ellipse_fill(img, 13, 16 + head_dy, 2.2, 4.0, cm)
        ellipse_fill(img, 34, 18 + head_dy, 3.3, 6.2, cd)
        ellipse_fill(img, 34, 16 + head_dy, 2.2, 4.0, cm)
        ellipse_fill(img, 14, 13 + head_dy, 2.8, 2.4, cm)
        ellipse_fill(img, 33, 13 + head_dy, 2.8, 2.4, cm)
    elif ear_style == "frog":
        # Frog: raised eye bumps seen from behind
        ellipse_fill(img, 18, 12 + head_dy, 3.5, 3.1, cd)
        ellipse_fill(img, 18, 11.4 + head_dy, 2.8, 2.4, cm)
        rect(img, 17, 10 + head_dy, 19, 10 + head_dy, cl)
        ellipse_fill(img, 29, 12 + head_dy, 3.5, 3.1, cd)
        ellipse_fill(img, 29, 11.4 + head_dy, 2.8, 2.4, cm)
        rect(img, 28, 10 + head_dy, 30, 10 + head_dy, cl)
    elif ear_style == "koi_spirit":
        # Golden Koi Spirit: radiant sweeping side fin-ears seen from behind
        for dy in range(-3, 5):
            col = hex_c("#FF8A65") if dy % 2 == 0 else hex_c("#FFD54F")
            rect(img, 10, 14 + dy + head_dy, 14, 15 + dy + head_dy, col)
            rect(img, 33, 14 + dy + head_dy, 37, 15 + dy + head_dy, col)

    # 5. Back of Head (rounded chibi skull strictly x=14..33, y=11..26)
    ellipse_fill(img, 23.5, 19.0 + head_dy, 10.2, 8.0, cm)
    rect(img, 15, 15 + head_dy, 32, 24 + head_dy, cm)
    # Rounded top crown highlight (sunlit from above/front)
    ellipse_fill(img, 23.5, 14.5 + head_dy, 6.8, 2.8, c_hi)
    # Subtle nape shadow at base of skull
    rect(img, 18, 25 + head_dy, 29, 26 + head_dy, cd)

    # Back-of-head fur markings for instant species identity from behind!
    if stripes:
        # Tabby cat dorsal stripes across crown & sides of back head
        rect(img, 22, 12 + head_dy, 25, 16 + head_dy, cd)
        rect(img, 18, 14 + head_dy, 19, 17 + head_dy, cd)
        rect(img, 28, 14 + head_dy, 29, 17 + head_dy, cd)
        rect(img, 15, 19 + head_dy, 16, 20 + head_dy, cd)
        rect(img, 31, 19 + head_dy, 32, 20 + head_dy, cd)
    if ear_style == "frog":
        # Subtle darker mottled pond-frog back spots
        rect(img, 20, 17 + head_dy, 22, 19 + head_dy, cd)
        rect(img, 26, 20 + head_dy, 27, 21 + head_dy, cd)
    if spirit_glow:
        # Koi Spirit vermilion crown patch & gold dorsal ridge visible from behind
        ellipse_fill(img, 23.5, 14.5 + head_dy, 4.0, 2.6, hex_c("#F4511E"))
        ellipse_fill(img, 23.5, 22.0 + head_dy, 2.4, 2.0, hex_c("#FFD54F"))
        ellipse_fill(img, 23.5, 31.0, 3.0, 3.2, hex_c("#F4511E"))
        line_px(img, 14, 22 + head_dy, 9, 24 + head_dy, hex_c("#FFD54F"))
        line_px(img, 33, 22 + head_dy, 38, 24 + head_dy, hex_c("#FFD54F"))

    # 6. Tail (prominent & adorable from behind, wags smoothly in walk_1 / walk_2 / cast!)
    if tail_style == "normal":
        # Cat: curved striped tail sweeping cleanly outward beside right hip so it reads clearly on all poses!
        tx = 29 + tail_dx // 2
        line_px(img, tx, 38, tx + 6, 35 + tail_dy, cd, 3)
        line_px(img, tx + 6, 35 + tail_dy, tx + 8 + (tail_dx // 2), 29 + tail_dy, cm, 3)
        px(img, tx + 7 + (tail_dx // 2), 32 + tail_dy, cd)
        px(img, tx + 8 + (tail_dx // 2), 29 + tail_dy, c_hi)
    elif tail_style == "wag":
        # Dog: short cheerful wagging tail peeking crisply past lower-right hip (with subtle base shadow!)
        tx = 29 + tail_dx // 2
        line_px(img, tx, 37, tx + 5, 34 + tail_dy, cd, 3)
        line_px(img, tx + 4, 34 + tail_dy, tx + 6 + (tail_dx // 2), 31 + tail_dy, cl, 2)
        px(img, tx - 1, 38, cd)
    elif tail_style == "stub":
        # Bear / Frog: cute round tail nub centered on lower back with crisp base shade
        cx_t = 23.5 + tail_dx * 0.5
        if ear_style == "round":
            ellipse_fill(img, cx_t, 37.5, 3.2, 2.8, shade(cd, 0.78))
            ellipse_fill(img, cx_t - 0.3, 37.0, 2.4, 2.0, cm)
            px(img, int(round(cx_t - 1)), 36, c_hi)
        else:
            # Tiny subtle frog bump
            ellipse_fill(img, cx_t, 37.8, 1.8, 1.4, cd)
    elif tail_style == "fluffy":
        # Fox: iconic big fluffy white-tipped brush tail!
        tx = 25 + tail_dx
        ellipse_fill(img, tx + 3, 37 + tail_dy, 6.2, 4.2, cm)
        ellipse_fill(img, tx + 7, 35 + tail_dy, 4.8, 3.6, cm)
        ellipse_fill(img, tx + 10, 34 + tail_dy, 3.0, 2.5, ctip)
        px(img, tx + 11, 33 + tail_dy, hex_c("#FFFFFF"))
    elif tail_style == "otter":
        # Otter: thick sturdy swimming tail curving down-right
        tx = 24 + tail_dx
        line_px(img, tx, 37, tx + 7 + tail_dx // 2, 40 + tail_dy, cd, 4)
        line_px(img, tx + 1, 37, tx + 7 + tail_dx // 2, 39 + tail_dy, cm, 2)
    elif tail_style == "koi_fin":
        # Golden Koi Spirit: radiant fanned koi tailfin flowing out from back!
        tx = 23 + tail_dx
        for dy in range(7):
            hw = 2 + dy // 2
            y_row = 36 + dy + tail_dy
            for dx in range(-hw, hw + 1):
                col = hex_c("#FF7043") if abs(dx) < hw else hex_c("#FFD54F")
                px(img, tx + dx, y_row, col)
        px(img, tx, 38 + tail_dy, hex_c("#FFF59D"))

    outlined = add_outline(img, hex_c("#6D4C00") if spirit_glow else OUTLINE)
    if spirit_glow:
        # Composite soft radiant aura strictly BEHIND the outlined koi spirit!
        aura = new_img(48, 48)
        ellipse_fill(aura, 23.5, 25.0, 17.5, 19.5, hex_c("#FFE066", 62))
        ellipse_fill(aura, 23.5, 22.0, 13.8, 15.0, hex_c("#FFF59D", 78))
        aura.alpha_composite(outlined)
        return aura
    return outlined


# ---------------------------------------------------------------------------
# 5. Back-Facing Aligned Modular Cosmetics (48 x 48 RGBA)
# ---------------------------------------------------------------------------

def draw_td_hat_straw() -> Image.Image:
    img = new_img(48, 48)
    c_main = hex_c("#E8C268")
    c_hi = hex_c("#F7DE8F")
    c_dk = hex_c("#BA8D36")
    c_band = hex_c("#D1493B")
    c_band_dk = hex_c("#9E2F24")
    # Wide woven brim
    ellipse_fill(img, 23.5, 12.2, 13.5, 2.8, c_dk)
    ellipse_fill(img, 23.5, 11.4, 13.0, 2.4, c_main)
    rect(img, 14, 10, 33, 10, c_hi)
    # Crown
    rect(img, 16, 5, 31, 10, c_main)
    rect(img, 18, 4, 29, 5, c_hi)
    rect(img, 17, 5, 25, 7, c_hi)
    # Red ribbon band wrapping across back + cute bow knot & trailing tails!
    rect(img, 16, 9, 31, 10, c_band)
    rect(img, 22, 9, 25, 11, c_band_dk)
    px(img, 23, 9, hex_c("#FF8A75"))
    # Ribbon tails fluttering down back brim
    rect(img, 21, 11, 22, 15, c_band)
    rect(img, 25, 11, 26, 15, c_band)
    px(img, 21, 15, c_band_dk)
    px(img, 26, 15, c_band_dk)
    return add_outline(img, OUTLINE)


def draw_td_hat_beanie() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#C94A5A")
    c_hi = hex_c("#E36D7C")
    c_dk = hex_c("#96313E")
    # Cream pom-pom
    ellipse_fill(img, 23.5, 3.0, 2.7, 2.3, hex_c("#FFF3E0"))
    px(img, 22, 2, hex_c("#FFFFFF"))
    # Ribbed back dome
    ellipse_fill(img, 23.5, 9.0, 9.2, 5.2, c_m)
    ellipse_fill(img, 22.0, 7.5, 5.5, 2.8, c_hi)
    for x in range(17, 31, 3):
        rect(img, x, 6, x, 9, c_dk)
    # Thick folded back cuff
    rect(img, 14, 10, 33, 14, c_dk)
    for x in range(15, 33, 2):
        rect(img, x, 10, x, 13, c_m)
    return add_outline(img, OUTLINE)


def draw_td_hat_bucket() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#5B8E64")
    c_hi = hex_c("#7DB281")
    c_dk = hex_c("#3C6345")
    # Back crown
    rect(img, 16, 6, 31, 10, c_m)
    rect(img, 17, 5, 30, 6, c_hi)
    rect(img, 16, 9, 31, 10, c_dk)
    # Wide downward stitched brim covering back of skull
    rect(img, 13, 11, 34, 13, c_m)
    rect(img, 12, 12, 35, 14, c_dk)
    rect(img, 14, 11, 32, 11, c_hi)
    # Tiny stitched band line + small golden lure pin peeking at right back side
    rect(img, 14, 13, 33, 13, hex_c("#4D7854"))
    rect(img, 28, 7, 30, 8, hex_c("#FFD54F"))
    px(img, 30, 9, hex_c("#FF5252"))
    return add_outline(img, OUTLINE)


def draw_td_hat_crown() -> Image.Image:
    img = new_img(48, 48)
    c_g = hex_c("#FFC933")
    c_hi = hex_c("#FFF08F")
    c_dk = hex_c("#C98A14")
    # Base band wrapping back of head
    rect(img, 16, 9, 31, 12, c_g)
    rect(img, 16, 11, 31, 12, c_dk)
    rect(img, 16, 9, 31, 9, c_hi)
    # 5 crown peaks
    for px_c, ph in [(16, 4), (20, 3), (23, 5), (27, 3), (31, 4)]:
        rect(img, px_c - 1, 9 - ph, px_c + 1, 9, c_g)
        px(img, px_c, 8 - ph, c_hi)
    px(img, 24, 9 - 5, c_g)
    # Back jewels
    rect(img, 23, 10, 24, 11, hex_c("#29B6F6"))  # sapphire back center
    px(img, 18, 10, hex_c("#E53935"))  # ruby
    px(img, 29, 10, hex_c("#66BB6A"))  # emerald
    return add_outline(img, OUTLINE)


def draw_td_outfit_overalls() -> Image.Image:
    img = new_img(48, 48)
    c_shirt = hex_c("#F5E6CC")
    c_denim = hex_c("#4A74A8")
    c_denim_hi = hex_c("#6A96CC")
    c_denim_dk = hex_c("#304F78")
    c_brass = hex_c("#FFD54F")
    # Cream tee sleeves & upper back
    rect(img, 13, 28, 15, 32, c_shirt)
    rect(img, 32, 28, 34, 32, c_shirt)
    rect(img, 16, 27, 31, 32, c_shirt)
    # Crossed X-back denim straps!
    line_px(img, 18, 27, 29, 33, c_denim, 2)
    line_px(img, 29, 27, 18, 33, c_denim, 2)
    # Lower back denim panel & trousers
    rect(img, 16, 32, 31, 39, c_denim)
    rect(img, 16, 38, 31, 39, c_denim_dk)
    rect(img, 23, 36, 24, 39, c_denim_dk)
    # Cute brass center cross-tack & back hip pockets
    px(img, 23, 30, c_brass)
    px(img, 24, 30, c_brass)
    rect(img, 17, 34, 21, 36, c_denim_hi)
    rect(img, 26, 34, 30, 36, c_denim_hi)
    rect(img, 17, 34, 21, 34, c_denim_dk)
    rect(img, 26, 34, 30, 34, c_denim_dk)
    return add_outline(img, OUTLINE)


def draw_td_outfit_raincoat() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#F4C430")
    c_hi = hex_c("#FFE169")
    c_dk = hex_c("#C49414")
    # Sleeves
    rect(img, 13, 28, 15, 34, c_m)
    rect(img, 32, 28, 34, 34, c_m)
    rect(img, 13, 33, 15, 34, c_dk)
    rect(img, 32, 33, 34, 34, c_dk)
    # Slicker body
    rect(img, 15, 27, 32, 39, c_m)
    rect(img, 16, 27, 22, 37, c_hi)
    rect(img, 15, 38, 32, 39, c_dk)
    # Draped fisherman rain hood resting flat across upper back!
    ellipse_fill(img, 23.5, 28.0, 6.2, 3.0, c_dk)
    ellipse_fill(img, 23.5, 27.6, 5.4, 2.3, c_hi)
    # Back rain flap & center vent seam
    rect(img, 16, 33, 31, 33, c_dk)
    rect(img, 23, 34, 24, 39, c_dk)
    return add_outline(img, OUTLINE)


def draw_td_outfit_sweater() -> Image.Image:
    img = new_img(48, 48)
    c_teal = hex_c("#3B8C88")
    c_cream = hex_c("#F5EBD6")
    c_dk = hex_c("#26605D")
    # Sleeves
    rect(img, 13, 28, 15, 34, c_teal)
    rect(img, 32, 28, 34, 34, c_teal)
    rect(img, 13, 30, 15, 31, c_cream)
    rect(img, 32, 30, 34, 31, c_cream)
    rect(img, 13, 33, 15, 34, c_dk)
    rect(img, 32, 33, 34, 34, c_dk)
    # Torso wrapping Nordic fair-isle pattern seamlessly around back
    rect(img, 16, 27, 31, 38, c_teal)
    rect(img, 16, 29, 31, 31, c_cream)
    for x in range(17, 31, 3):
        px(img, x, 30, c_teal)
    rect(img, 16, 34, 31, 35, c_cream)
    # Ribbed hem
    rect(img, 16, 37, 31, 39, c_dk)
    for x in range(17, 31, 2):
        px(img, x, 38, c_teal)
    return add_outline(img, OUTLINE)


def draw_td_outfit_royal_vest() -> Image.Image:
    img = new_img(48, 48)
    c_shirt = hex_c("#FFF8EB")
    c_vel = hex_c("#8E2440")
    c_hi = hex_c("#B83B5E")
    c_dk = hex_c("#63162B")
    c_gold = hex_c("#FFD54F")
    # Crisp white shirt sleeves
    rect(img, 13, 28, 15, 33, c_shirt)
    rect(img, 32, 28, 34, 33, c_shirt)
    # Velvet waistcoat back panel
    rect(img, 16, 27, 31, 39, c_vel)
    rect(img, 17, 28, 22, 35, c_hi)
    # Center seam & bottom coat split
    rect(img, 23, 27, 24, 39, c_dk)
    # Gold collar trim & bottom hem trim
    rect(img, 19, 27, 28, 27, c_shirt)
    rect(img, 16, 38, 31, 38, c_gold)
    # Adjustable gold-buckled back cinch belt
    rect(img, 17, 33, 30, 34, c_dk)
    rect(img, 22, 33, 25, 34, c_gold)
    px(img, 23, 33, hex_c("#FFF9C4"))
    return add_outline(img, OUTLINE)


def draw_td_acc_scarf() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#D94A3B")
    c_hi = hex_c("#F07567")
    c_dk = hex_c("#9E2E24")
    c_stripe = hex_c("#FFF3E0")
    # Back neck wrap
    rect(img, 16, 25, 31, 28, c_m)
    rect(img, 17, 25, 30, 26, c_hi)
    rect(img, 16, 28, 31, 28, c_dk)
    # Two fluttering scarf tails hanging down the center-left back!
    rect(img, 20, 28, 23, 37, c_m)
    rect(img, 20, 28, 21, 35, c_hi)
    rect(img, 20, 34, 23, 35, c_stripe)
    px(img, 20, 38, c_dk)
    px(img, 22, 38, c_dk)
    # Shorter second tail
    rect(img, 24, 28, 26, 35, c_dk)
    rect(img, 24, 28, 25, 33, c_m)
    rect(img, 24, 32, 26, 33, c_stripe)
    px(img, 25, 36, c_dk)
    return add_outline(img, OUTLINE)


def draw_td_acc_glasses() -> Image.Image:
    img = new_img(48, 48)
    c_frame = hex_c("#3E2C1E")
    c_brass = hex_c("#E8BD5E")
    c_strap = hex_c("#6E482C", 165)
    # Prominent walnut & brass glasses temple arms hugging left & right outer edges of head
    rect(img, 11, 18, 15, 20, c_frame)
    rect(img, 12, 18, 14, 18, c_brass)
    px(img, 11, 20, c_brass)
    rect(img, 32, 18, 36, 20, c_frame)
    rect(img, 33, 18, 35, 18, c_brass)
    px(img, 36, 20, c_brass)
    # Subtle level hairline glasses retainer cord straight across back (never curves like a smile!)
    rect(img, 15, 19, 32, 19, c_strap)
    px(img, 16, 19, c_brass)
    px(img, 31, 19, c_brass)
    return img


def draw_td_acc_backpack() -> Image.Image:
    img = new_img(48, 48)
    c_pack = hex_c("#7D8A4E")
    c_pack_hi = hex_c("#9CAC68")
    c_pack_dk = hex_c("#535E30")
    c_strap = hex_c("#8A5A36")
    c_brass = hex_c("#FFD54F")
    c_roll = hex_c("#C96F4A")
    c_roll_hi = hex_c("#E6926E")

    # Rolled cozy sleeping mat strapped along top of backpack
    rect(img, 16, 24, 31, 27, c_roll)
    rect(img, 17, 24, 30, 25, c_roll_hi)
    # Leather straps holding roll
    rect(img, 18, 24, 19, 28, c_strap)
    rect(img, 28, 24, 29, 28, c_strap)

    # Side canvas pockets peeking out slightly
    rect(img, 15, 31, 16, 36, c_pack_dk)
    rect(img, 31, 31, 32, 36, c_pack_dk)

    # Main square backpack body centered on back
    rect(img, 17, 27, 30, 37, c_pack)
    rect(img, 17, 35, 30, 37, c_pack_dk)
    # Top flap
    rect(img, 17, 27, 30, 31, c_pack_hi)
    rect(img, 17, 31, 30, 31, c_pack_dk)
    # Vertical leather clasp straps + brass buckles
    rect(img, 19, 28, 20, 34, c_strap)
    rect(img, 27, 28, 28, 34, c_strap)
    px(img, 19, 32, c_brass)
    px(img, 27, 32, c_brass)
    # Lower zippered pocket
    rect(img, 21, 33, 26, 36, c_pack_dk)
    rect(img, 21, 33, 26, 34, c_pack_hi)
    return add_outline(img, OUTLINE)


def draw_td_acc_golden_badge() -> Image.Image:
    img = new_img(48, 48)
    c_g = hex_c("#FFD54F")
    c_hi = hex_c("#FFF9C4")
    c_dk = hex_c("#C98A14")
    c_rib = hex_c("#D94A3B")
    # Ribbon tails pinned on right shoulder/back
    rect(img, 26, 33, 27, 36, c_rib)
    rect(img, 28, 33, 29, 36, hex_c("#B73228"))
    # Gilded star rosette medal
    ellipse_fill(img, 27.5, 31.0, 2.8, 2.8, c_g)
    px(img, 27, 30, c_hi)
    px(img, 28, 32, c_dk)
    px(img, 27, 31, hex_c("#FFFFFF"))
    return add_outline(img, OUTLINE)


def generate_all_avatars_topdown() -> None:
    species_defs = [
        ("animal_cat", "#E8924C", "#FCE6C8", "#B5622A", "pointed", "normal", True, None, False),
        ("animal_dog", "#C98E4F", "#F4DEC0", "#8C5B2C", "floppy", "wag", False, None, False),
        ("animal_bear", "#8A5A3C", "#D9B38C", "#5E3A24", "round", "stub", False, None, False),
        ("animal_frog", "#6DB854", "#C8EE9E", "#438534", "frog", "stub", False, None, False),
        ("animal_fox", "#E06D32", "#FFF4E4", "#4A2C22", "pointed", "fluffy", False, "#FFF4E4", False),
        ("animal_otter", "#8D6E53", "#E8D4BE", "#5E4532", "round", "otter", False, None, False),
        ("animal_golden_koi_spirit", "#FFF4CC", "#FFFFFF", "#F4B43B", "koi_spirit", "koi_fin", False, None, True),
    ]
    poses = ("idle", "walk_1", "walk_2", "cast")

    for sid, mc, lc, dc, ear_s, tail_s, stripes, tip, glow in species_defs:
        for pose in poses:
            sprite = draw_topdown_avatar(
                main_col=mc,
                light_col=lc,
                dark_col=dc,
                ear_style=ear_s,
                tail_style=tail_s,
                pose=pose,
                stripes=stripes,
                tail_tip=tip,
                spirit_glow=glow,
            )
            save_png(sprite, ART_AVATARS_TD / f"{sid}_{pose}.png")

    cosmetics = {
        "hat_straw.png": draw_td_hat_straw(),
        "hat_beanie.png": draw_td_hat_beanie(),
        "hat_bucket.png": draw_td_hat_bucket(),
        "hat_crown.png": draw_td_hat_crown(),
        "outfit_overalls.png": draw_td_outfit_overalls(),
        "outfit_raincoat.png": draw_td_outfit_raincoat(),
        "outfit_sweater.png": draw_td_outfit_sweater(),
        "outfit_royal_vest.png": draw_td_outfit_royal_vest(),
        "acc_scarf.png": draw_td_acc_scarf(),
        "acc_glasses.png": draw_td_acc_glasses(),
        "acc_backpack.png": draw_td_acc_backpack(),
        "acc_golden_badge.png": draw_td_acc_golden_badge(),
    }
    for fname, sprite in cosmetics.items():
        save_png(sprite, ART_AVATARS_TD / fname)


# ---------------------------------------------------------------------------
# 6. Top-Down UI & Sandbox Sprites
# ---------------------------------------------------------------------------

def generate_topdown_ui_sprites() -> None:
    # icon_menu.png (24x24) — crisp warm wood/cream hamburger [≡] with generous spacing
    menu = new_img(24, 24)
    c_hi = hex_c("#FFF5DE")
    c_mid = hex_c("#F2D7A4")
    c_shd = hex_c("#B88950")
    for y0 in (4, 11, 18):
        rect(menu, 4, y0, 19, y0 + 2, c_mid)
        rect(menu, 5, y0, 18, y0, c_hi)
        rect(menu, 4, y0 + 2, 19, y0 + 2, c_shd)
    save_png(add_outline(menu, OUTLINE), ART_UI / "icon_menu.png")

    # fish_shadow.png (24x12) — subtle dark-teal pixel fish shadow pointing RIGHT
    fs = new_img(24, 12)
    c_outer = (16, 52, 64, 78)
    c_inner = (12, 42, 54, 126)
    c_fin = (16, 52, 64, 86)
    # Soft outer silhouette
    ellipse_fill(fs, 13.0, 5.5, 6.8, 3.8, c_outer)
    # Tail fin (left side, forked gently)
    for dx in range(6):
        hh = 1 + dx // 2
        for dy in range(-hh, hh + 1):
            if not (dx >= 4 and dy == 0):
                px(fs, 6 - dx, 5 + dy, c_fin)
    # Tiny pectoral fins
    rect(fs, 12, 1, 14, 2, c_fin)
    rect(fs, 12, 9, 14, 10, c_fin)
    # Richer inner body core
    ellipse_fill(fs, 13.5, 5.5, 5.0, 2.5, c_inner)
    save_png(fs, ART_UI / "fish_shadow.png")

    # rod_topdown.png (12x44) — top-down fishing rod pointing straight UP
    rod = new_img(12, 44)
    c_cork_hi = hex_c("#E6C08A")
    c_cork = hex_c("#C2945B")
    c_cork_dk = hex_c("#8E6434")
    c_butt = hex_c("#5C3A21")
    c_shaft = hex_c("#9BD15E")
    c_shaft_dk = hex_c("#639434")
    c_shaft_hi = hex_c("#D2F09E")
    c_guide = hex_c("#D8E6ED")
    c_reel = hex_c("#7E919E")
    c_reel_hi = hex_c("#C8D6DE")
    c_gold = hex_c("#FFD54F")

    # Tapered rod shaft (pointing straight up from handle y=33 to tip y=2)
    rect(rod, 5, 2, 5, 13, c_shaft)
    px(rod, 5, 2, c_gold)  # golden tip eyelet
    rect(rod, 5, 14, 6, 33, c_shaft)
    rect(rod, 6, 14, 6, 33, c_shaft_dk)
    rect(rod, 5, 14, 5, 26, c_shaft_hi)

    # Metallic guide rings spaced cleanly up shaft
    for gy in (8, 16, 24, 30):
        px(rod, 4, gy, c_guide)
        px(rod, 6 if gy >= 14 else 5, gy, c_guide)

    # Spinning reel nub protruding gently right of handle
    rect(rod, 7, 33, 9, 36, c_reel)
    px(rod, 8, 34, c_reel_hi)
    px(rod, 9, 34, c_gold)

    # Cork handle grip at bottom (y=33..41)
    rect(rod, 4, 33, 7, 40, c_cork)
    rect(rod, 4, 33, 5, 39, c_cork_hi)
    rect(rod, 7, 33, 7, 40, c_cork_dk)
    # Gold collar ring between cork and shaft
    rect(rod, 4, 32, 7, 32, c_gold)
    # Butt cap
    rect(rod, 4, 41, 7, 42, c_butt)

    save_png(add_outline(rod, OUTLINE_WOOD), ART_UI / "rod_topdown.png")


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------

def main() -> None:
    print("Generating TapFish v0.6 top-down biomes (360x640)...")
    generate_biome_pond()
    generate_biome_river()
    generate_biome_ocean()

    print("Generating TapFish v0.6 top-down back-facing modular avatars (48x48)...")
    generate_all_avatars_topdown()

    print("Generating TapFish v0.6 top-down UI & sandbox sprites...")
    generate_topdown_ui_sprites()

    print("Done! Top-down assets written under:", ASSETS)


if __name__ == "__main__":
    main()
