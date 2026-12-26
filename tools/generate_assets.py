#!/usr/bin/env python3
"""
TapFish Procedural 2D Pixel Art & Cozy Audio Asset Generator.

Generates all Phase 1a & 1b visual and audio assets under assets/ following
requirement.md (v0.5) and AGENTS.md:
  - Base viewport: 360x640 portrait, crisp pixel art (Nearest filtering)
  - Warm Stardew Valley / cozy sandbox color palette with dark-brown outlines
  - Modular 48x48 animal avatar layers sharing strict anchor coordinates
  - Pleasant 16-bit PCM mono WAV audio (22050 Hz, soft-limited, loopable BGM)

Dependencies: Pillow (PIL) + Python stdlib (math, random, struct, wave, os).
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
ART_BIOMES = ASSETS / "art" / "biomes"
ART_FISH = ASSETS / "art" / "fish"
ART_AVATARS = ASSETS / "art" / "avatars"
ART_ITEMS = ASSETS / "art" / "items"
ART_UI = ASSETS / "art" / "ui"
AUDIO_DIR = ASSETS / "audio"

RGBA = Tuple[int, int, int, int]

# Shared cozy outline color (warm dark walnut instead of harsh pure black)
OUTLINE: RGBA = (43, 28, 22, 255)
OUTLINE_COOL: RGBA = (28, 34, 48, 255)
TRANSPARENT: RGBA = (0, 0, 0, 0)


# ---------------------------------------------------------------------------
# Color & Pixel Drawing Helpers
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
        max(0, min(255, int(c[0] * factor))),
        max(0, min(255, int(c[1] * factor))),
        max(0, min(255, int(c[2] * factor))),
        c[3],
    )


def new_img(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), TRANSPARENT)


def px(img: Image.Image, x: int, y: int, c: RGBA) -> None:
    if 0 <= x < img.width and 0 <= y < img.height and c[3] > 0:
        img.putpixel((x, y), c)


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


def alpha_composite(dst: Image.Image, src: Image.Image, x: int = 0, y: int = 0) -> None:
    dst.alpha_composite(src, (x, y))


def save_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG")


def paint_gradient_y(img: Image.Image, y0: int, y1: int, stops: Sequence[Tuple[float, RGBA]], dither: bool = True) -> None:
    """Vertical gradient with optional 4x4 Bayer pixel dithering for cozy pixel art skies/water."""
    bayer = (
        (0, 8, 2, 10),
        (12, 4, 14, 6),
        (3, 11, 1, 9),
        (15, 7, 13, 5),
    )
    span = max(1, y1 - y0)
    w = img.width
    pxs = img.load()
    for y in range(max(0, y0), min(img.height, y1 + 1)):
        t = (y - y0) / span
        # find bracket
        c1 = stops[0][1]
        c2 = stops[-1][1]
        local_t = 0.0
        for i in range(len(stops) - 1):
            t0, col0 = stops[i]
            t1, col1 = stops[i + 1]
            if t0 <= t <= t1:
                c1, c2 = col0, col1
                local_t = (t - t0) / max(1e-6, t1 - t0)
                break
        if dither:
            # Quantize softly using Bayer matrix between c1 and c2 across 4 bands
            for x in range(w):
                b = (bayer[y & 3][x & 3] + 0.5) / 16.0
                steps = 4.0
                st = local_t * steps
                i0 = int(math.floor(st))
                frac = st - i0
                band = (i0 + (1 if frac > b else 0)) / steps
                pxs[x, y] = lerp_c(c1, c2, band)
        else:
            col = lerp_c(c1, c2, local_t)
            for x in range(w):
                pxs[x, y] = col


def draw_pixel_cloud(img: Image.Image, cx: int, cy: int, scale: int, col_main: RGBA, col_shadow: RGBA) -> None:
    puffs = [
        (-10, 2, 6, 4), (-4, -2, 7, 6), (4, -1, 8, 6), (11, 2, 6, 4), (0, 3, 12, 3),
    ]
    for ox, oy, rx, ry in puffs:
        ellipse_fill(img, cx + ox * scale, cy + oy * scale + scale, rx * scale, ry * scale, col_shadow)
    for ox, oy, rx, ry in puffs:
        ellipse_fill(img, cx + ox * scale, cy + oy * scale, rx * scale, ry * scale, col_main)


def draw_pine_tree(img: Image.Image, bx: int, by: int, h: int, c_dark: RGBA, c_mid: RGBA, c_hi: RGBA, c_trunk: RGBA) -> None:
    tw = max(4, h // 10)
    rect(img, bx - tw // 2, by - h // 5, bx + tw // 2, by, c_trunk)
    rect(img, bx - tw // 2, by - h // 5, bx - tw // 2 + 1, by, shade(c_trunk, 0.75))
    tiers = 4
    for i in range(tiers):
        ty = by - h // 6 - int(i * (h * 0.21))
        th = int(h * (0.30 - i * 0.03))
        tw_t = int(h * (0.42 - i * 0.07))
        for dy in range(th):
            frac = dy / max(1, th - 1)
            half_w = int(tw_t * (1.0 - frac * 0.85))
            yy = ty - dy
            for x in range(bx - half_w, bx + half_w + 1):
                if x < bx - half_w // 3:
                    col = c_dark
                elif x > bx + half_w // 3:
                    col = c_hi if (dy % 3 != 0) else c_mid
                else:
                    col = c_mid
                px(img, x, yy, col)


def draw_oak_tree(img: Image.Image, bx: int, by: int, r: int, c_dark: RGBA, c_mid: RGBA, c_hi: RGBA, c_trunk: RGBA) -> None:
    rect(img, bx - 4, by - r, bx + 4, by, c_trunk)
    rect(img, bx + 1, by - r, bx + 4, by, shade(c_trunk, 0.8))
    cy = by - r - r // 2
    puffs = [(-r // 2, 2, r * 0.65), (r // 2, 3, r * 0.6), (0, -r // 3, r * 0.75), (-r // 3, -2, r * 0.65), (r // 3, -1, r * 0.6)]
    for ox, oy, pr in puffs:
        ellipse_fill(img, bx + ox, cy + oy + 3, pr, pr * 0.82, c_dark)
    for ox, oy, pr in puffs:
        ellipse_fill(img, bx + ox, cy + oy, pr, pr * 0.78, c_mid)
    for ox, oy, pr in puffs[2:]:
        ellipse_fill(img, bx + ox + 2, cy + oy - 3, pr * 0.58, pr * 0.48, c_hi)


def draw_wooden_dock(img: Image.Image, x0: int, y_top: int, x1: int, y_bot: int, post_positions: Sequence[int]) -> None:
    c_plank_a = hex_c("#B8804A")
    c_plank_b = hex_c("#A36E3E")
    c_plank_hi = hex_c("#D29B62")
    c_plank_dk = hex_c("#754B2A")
    c_post = hex_c("#6B4425")
    c_post_hi = hex_c("#9C6B40")
    c_shadow = hex_c("#1E3E44", 110)

    # Water shadow directly under dock
    sh = new_img(img.width, img.height)
    rect(sh, x0, y_bot + 1, x1 + 4, y_bot + 12, c_shadow)
    alpha_composite(img, sh)

    # Under-deck side apron
    rect(img, x0, y_bot - 5, x1, y_bot + 2, c_plank_dk)
    rect(img, x0, y_bot - 5, x1, y_bot - 4, c_post)

    # Top deck planks
    plank_h = 6
    y = y_top
    idx = 0
    while y < y_bot - 5:
        y_end = min(y_bot - 6, y + plank_h - 1)
        base = c_plank_a if idx % 2 == 0 else c_plank_b
        rect(img, x0, y, x1, y_end, base)
        rect(img, x0, y, x1, y, c_plank_hi)
        rect(img, x0, y_end, x1, y_end, c_plank_dk)
        # subtle vertical wood split / nails
        nail_x = x1 - 5
        px(img, nail_x, y + 2, OUTLINE)
        px(img, nail_x, y_end - 1, OUTLINE)
        if x1 - x0 > 40:
            px(img, x0 + 18 + (idx % 3) * 14, y + 2, OUTLINE)
            px(img, x0 + 18 + (idx % 3) * 14, y_end - 1, OUTLINE)
        y += plank_h
        idx += 1

    # Support pilings dipping into water
    for pxx in post_positions:
        rect(img, pxx - 4, y_top - 10, pxx + 4, y_bot + 14, OUTLINE)
        rect(img, pxx - 3, y_top - 9, pxx + 3, y_bot + 13, c_post)
        rect(img, pxx - 2, y_top - 9, pxx, y_bot + 13, c_post_hi)
        rect(img, pxx - 3, y_top - 9, pxx + 3, y_top - 7, c_plank_hi)
        # Waterline foam ring around piling
        rect(img, pxx - 6, y_bot + 12, pxx + 6, y_bot + 13, hex_c("#E2F6FA", 200))


# ---------------------------------------------------------------------------
# 1. Biomes (360 x 640)
# ---------------------------------------------------------------------------

def generate_biome_pond() -> None:
    """Cozy Stardew-inspired meadow pond with wooden dock, lily pads, reeds, oak trees & warm sky."""
    w, h = 360, 640
    img = new_img(w, h)
    rng = random.Random(101)

    # Sky (0..225)
    paint_gradient_y(img, 0, 225, [
        (0.0, hex_c("#5FA8D3")),
        (0.50, hex_c("#8ED0EC")),
        (0.82, hex_c("#C8EEDB")),
        (1.0, hex_c("#F6E9BC")),
    ])

    # Soft morning sun glow
    ellipse_fill(img, 286, 84, 34, 34, hex_c("#FFF7D4", 90))
    ellipse_fill(img, 286, 84, 22, 22, hex_c("#FFF4B8"))
    ellipse_fill(img, 286, 84, 15, 15, hex_c("#FFFBE0"))

    # Clouds
    draw_pixel_cloud(img, 84, 72, 2, hex_c("#FFFFFF"), hex_c("#D9EEF7"))
    draw_pixel_cloud(img, 206, 54, 1, hex_c("#FFFFFF"), hex_c("#DCEFF7"))
    draw_pixel_cloud(img, 146, 122, 2, hex_c("#FFFDF4"), hex_c("#D7EAF0"))

    # Distant rolling hills
    for x in range(w):
        hy1 = 178 + int(16 * math.sin(x * 0.017) + 8 * math.cos(x * 0.043))
        rect(img, x, hy1, x, 240, hex_c("#6CA581"))
        rect(img, x, hy1, x, hy1 + 3, hex_c("#86BD8F"))
    for x in range(w):
        hy2 = 198 + int(12 * math.sin(x * 0.023 + 1.8) + 6 * math.cos(x * 0.05))
        rect(img, x, hy2, x, 260, hex_c("#4D8C57"))
        rect(img, x, hy2, x, hy2 + 3, hex_c("#6CA862"))

    # Midground cozy trees along far bank
    for tx, ty, r in [(28, 232, 26), (72, 226, 22), (288, 226, 24), (332, 234, 28)]:
        draw_oak_tree(img, tx, ty, r, hex_c("#2B5C34"), hex_c("#468545"), hex_c("#74B254"), hex_c("#6E462A"))
    for tx, ty, th in [(116, 222, 42), (144, 218, 36), (222, 218, 38), (248, 224, 44)]:
        draw_pine_tree(img, tx, ty, th, hex_c("#255237"), hex_c("#38704A"), hex_c("#58965E"), hex_c("#5C3B24"))

    # Far grassy bank strip
    for x in range(w):
        by = 228 + int(4 * math.sin(x * 0.032) + 2 * math.cos(x * 0.09))
        rect(img, x, by, x, 260, hex_c("#65A64B"))
        rect(img, x, by, x, by + 2, hex_c("#8DC95E"))
        # sandy/muddy edge into water
        rect(img, x, 255 + int(2 * math.sin(x * 0.06)), x, 264, hex_c("#9C7B4E"))
        rect(img, x, 262, x, 265, hex_c("#C2A06E"))

    # Tiny cozy cabin hint on far right hill
    rect(img, 170, 198, 200, 220, hex_c("#B88958"))
    rect(img, 170, 216, 200, 220, hex_c("#7D5636"))
    # roof
    for dy in range(13):
        rect(img, 166 + dy, 198 - dy, 204 - dy, 198 - dy, hex_c("#A64232"))
    rect(img, 182, 208, 188, 220, hex_c("#5C3B24"))
    rect(img, 174, 204, 180, 210, hex_c("#FFE699"))
    rect(img, 190, 204, 196, 210, hex_c("#FFE699"))

    # Pond Water (264..640)
    paint_gradient_y(img, 264, 639, [
        (0.0, hex_c("#4BA3A8")),
        (0.18, hex_c("#3C92A1")),
        (0.50, hex_c("#2C738B")),
        (0.82, hex_c("#20536D")),
        (1.0, hex_c("#183E54")),
    ])

    # Gentle shore foam & sunlit reflections near top of pond
    for x in range(w):
        if (x // 6) % 2 == 0:
            px(img, x, 265 + (x % 2), hex_c("#BCEBF0", 170))
    # Horizontal water shimmer streaks
    for i in range(62):
        wy = rng.randint(278, 560)
        wx = rng.randint(6, w - 38)
        wl = rng.randint(10, 34)
        col = hex_c("#8CE0E6", 110) if wy < 400 else hex_c("#5BB5C7", 80)
        rect(img, wx, wy, wx + wl, wy + 1, col)
    # Warm sun reflection on right water
    for ry in range(272, 390, 4):
        spread = int((ry - 270) * 0.25)
        rx0 = 282 - spread + rng.randint(-6, 6)
        rx1 = 294 + spread + rng.randint(-6, 6)
        rect(img, rx0, ry, rx1, ry + 1, hex_c("#FFF2B2", max(40, 150 - (ry - 272))))

    # Lily pads & lotus flowers
    lily_spots = [(238, 336, 16), (274, 348, 12), (264, 412, 18), (308, 424, 14), (44, 492, 16), (78, 506, 12), (318, 514, 17)]
    for lx, ly, lr in lily_spots:
        ellipse_fill(img, lx, ly + 2, lr, lr * 0.45, hex_c("#1A4F5A", 140))
        ellipse_fill(img, lx, ly, lr, lr * 0.42, hex_c("#4F9B4E"))
        ellipse_fill(img, lx - 2, ly - 1, lr * 0.72, lr * 0.28, hex_c("#7AC462"))
        # notch
        line_px(img, lx, ly, lx + lr, ly + 1, hex_c("#2C738B"), 2)
    # Pink lotus blossoms on two lily pads
    for fx, fy in [(236, 333), (264, 408), (318, 510)]:
        ellipse_fill(img, fx, fy, 5, 3, hex_c("#F48FB1"))
        ellipse_fill(img, fx, fy - 2, 3, 2, hex_c("#FCE4EC"))
        px(img, fx, fy - 1, hex_c("#FFD54F"))

    # Cozy reeds / cattails along far bank & corners (x, base_y, height)
    reeds = [
        (14, 268, 34), (24, 266, 28), (36, 270, 38),
        (316, 268, 32), (328, 270, 42), (342, 266, 30),
        (10, 404, 34), (20, 408, 28), (344, 496, 32), (352, 502, 26),
    ]
    for rx_base, base_y, rh in reeds:
        for i in range(rh):
            sway = int(math.sin(i * 0.12) * 2)
            col = hex_c("#3C703B") if i < rh // 2 else hex_c("#5F9E4A")
            rect(img, rx_base + sway, base_y - i, rx_base + sway + 1, base_y - i, col)
        # cattail brown tip
        if rh >= 32:
            sway_top = int(math.sin((rh - 6) * 0.12) * 2)
            rect(img, rx_base + sway_top, base_y - rh + 4, rx_base + sway_top + 2, base_y - rh + 12, hex_c("#6B3E26"))
            px(img, rx_base + sway_top, base_y - rh + 5, hex_c("#8E5738"))

    # Left grassy bank foreground edge supporting the dock
    for y in range(250, 465):
        edge = 54 + int(10 * math.sin(y * 0.025) - (y - 340) * 0.08)
        if y < 380:
            rect(img, 0, y, edge, y, hex_c("#569643"))
            rect(img, max(0, edge - 12), y, edge - 4, y, hex_c("#75B552"))
            rect(img, edge - 3, y, edge, y, hex_c("#B6905D"))
            rect(img, edge + 1, y, edge + 3, y, hex_c("#26606E"))
    # Wildflowers on left bank
    for fx, fy, fcol in [(16, 290, "#FFF59D"), (30, 310, "#F48FB1"), (20, 338, "#FFFFFF"), (38, 350, "#90CAF9")]:
        rect(img, fx, fy, fx + 2, fy + 2, hex_c(fcol))
        px(img, fx + 1, fy + 1, hex_c("#F9A825"))

    # Wooden dock extending horizontally from left bank into pond (prime avatar spot!)
    draw_wooden_dock(img, 0, 322, 168, 368, [46, 104, 158])

    # Subtle bottom foreground meadow shadows for strong lower-half HUD contrast
    for y in range(548, h):
        t = (y - 548) / (h - 548)
        overlay = new_img(w, 1)
        rect(overlay, 0, 0, w - 1, 0, (14, 30, 42, int(90 * t)))
        alpha_composite(img, overlay, 0, y)

    save_png(img, ART_BIOMES / "biome_pond.png")


def generate_biome_river() -> None:
    """Mountain river with snow-capped peaks, layered pines, rocky banks, flowing water & wooden pier."""
    w, h = 360, 640
    img = new_img(w, h)
    rng = random.Random(202)

    # Crisp mountain sky
    paint_gradient_y(img, 0, 220, [
        (0.0, hex_c("#4D88C4")),
        (0.55, hex_c("#86BEE8")),
        (1.0, hex_c("#D7EEF8")),
    ])

    draw_pixel_cloud(img, 108, 60, 2, hex_c("#FFFFFF"), hex_c("#CFE6F5"))
    draw_pixel_cloud(img, 268, 86, 1, hex_c("#FFFFFF"), hex_c("#CFE6F5"))

    # Snow-capped mountain peaks
    peaks = [(65, 92, 110), (185, 70, 130), (302, 104, 112)]
    for px_c, py_t, base_hw in peaks:
        for y in range(py_t, 228):
            frac = (y - py_t) / max(1, 228 - py_t)
            hw = int(base_hw * frac)
            for x in range(max(0, px_c - hw), min(w, px_c + hw + 1)):
                is_left = x < px_c + int(math.sin(y * 0.25) * 4)
                snow_line = py_t + 36 + int(8 * math.sin(x * 0.14))
                if y < snow_line:
                    col = hex_c("#EEF6FC") if is_left else hex_c("#C8DFEE")
                else:
                    col = hex_c("#596F8A") if is_left else hex_c("#748CA6")
                px(img, x, y, col)

    # Foothill treeline
    for x in range(w):
        hy = 192 + int(10 * math.sin(x * 0.03) + 5 * math.cos(x * 0.08))
        rect(img, x, hy, x, 250, hex_c("#2D5E43"))
    for tx in range(10, w, 26):
        ty = 232 + rng.randint(-6, 8)
        th = rng.randint(44, 68)
        draw_pine_tree(img, tx, ty, th, hex_c("#1E4432"), hex_c("#2E6648"), hex_c("#4C8E62"), hex_c("#4E3524"))

    # Rocky moss riverbank along top edge of water
    for x in range(w):
        ry = 240 + int(6 * math.sin(x * 0.04))
        rect(img, x, ry, x, 262, hex_c("#5E6B68"))
        rect(img, x, ry, x, ry + 4, hex_c("#659958"))

    # Flowing mountain river water (262..640)
    paint_gradient_y(img, 262, 639, [
        (0.0, hex_c("#3C9BB8")),
        (0.25, hex_c("#2C81A3")),
        (0.60, hex_c("#206384")),
        (1.0, hex_c("#16435E")),
    ])

    # Dynamic whitewater flow streaks (slightly diagonal)
    for i in range(95):
        wy = rng.randint(270, 620)
        wx = rng.randint(0, w - 42)
        wl = rng.randint(14, 48)
        col = hex_c("#B4ECF5", 130) if i % 4 == 0 else hex_c("#5DC2DC", 95)
        line_px(img, wx, wy, wx + wl, wy + rng.randint(-1, 2), col, 2 if i % 5 == 0 else 1)

    # River boulders with foam eddies
    boulders = [(286, 286, 22, 13), (324, 304, 18, 12), (240, 396, 20, 11), (310, 482, 24, 14), (48, 520, 18, 10)]
    for bx, by, rx, ry in boulders:
        ellipse_fill(img, bx, by + 4, rx + 5, ry * 0.55, hex_c("#DDF6FA", 170))
        ellipse_fill(img, bx, by, rx, ry, hex_c("#5A656B"))
        ellipse_fill(img, bx - 3, by - 3, rx * 0.72, ry * 0.65, hex_c("#7D8A91"))
        ellipse_fill(img, bx - 5, by - 5, rx * 0.38, ry * 0.34, hex_c("#A4B1B8"))
        # moss cap
        ellipse_fill(img, bx - 2, by - ry + 3, rx * 0.45, 3, hex_c("#5A9B52"))

    # Left rocky forested bank
    for y in range(250, 420):
        edge = 52 + int(8 * math.sin(y * 0.04))
        rect(img, 0, y, edge, y, hex_c("#576661"))
        rect(img, 0, y, edge - 10, y, hex_c("#477B4A"))
    draw_pine_tree(img, 24, 298, 56, hex_c("#1E4432"), hex_c("#2E6648"), hex_c("#4C8E62"), hex_c("#4E3524"))

    # Wooden pier extending from left bank
    draw_wooden_dock(img, 0, 326, 172, 372, [44, 106, 162])

    # Subtle lower contrast wash
    for y in range(548, h):
        t = (y - 548) / (h - 548)
        overlay = new_img(w, 1)
        rect(overlay, 0, 0, w - 1, 0, (12, 26, 40, int(92 * t)))
        alpha_composite(img, overlay, 0, y)

    save_png(img, ART_BIOMES / "biome_river.png")


def generate_biome_ocean() -> None:
    """Sunny coastal pier with sandy beach, lighthouse headland, sparkling waves & horizon."""
    w, h = 360, 640
    img = new_img(w, h)
    rng = random.Random(303)

    # Sunny ocean sky
    paint_gradient_y(img, 0, 238, [
        (0.0, hex_c("#3C92D8")),
        (0.50, hex_c("#6CBCEB")),
        (0.84, hex_c("#B4E5F5")),
        (1.0, hex_c("#FFE8BE")),
    ])

    # Sun + golden reflection prep
    ellipse_fill(img, 96, 86, 36, 36, hex_c("#FFF7C9", 80))
    ellipse_fill(img, 96, 86, 22, 22, hex_c("#FFF2A6"))
    ellipse_fill(img, 96, 86, 15, 15, hex_c("#FFFCE0"))

    draw_pixel_cloud(img, 200, 62, 2, hex_c("#FFFFFF"), hex_c("#D2EBF7"))
    draw_pixel_cloud(img, 304, 114, 1, hex_c("#FFFFFF"), hex_c("#D2EBF7"))

    # Tiny distant pixel seagulls
    for gx, gy in [(152, 92), (168, 84), (244, 118)]:
        line_px(img, gx - 4, gy, gx - 1, gy - 2, OUTLINE_COOL)
        line_px(img, gx + 1, gy - 2, gx + 4, gy, OUTLINE_COOL)

    # Ocean horizon (238..640)
    paint_gradient_y(img, 238, 639, [
        (0.0, hex_c("#1E6EA6")),
        (0.22, hex_c("#1F83BA")),
        (0.55, hex_c("#209BC4")),
        (0.85, hex_c("#1A7FA8")),
        (1.0, hex_c("#14597A")),
    ])

    # Sun sparkle path on ocean
    for ry in range(242, 390, 4):
        spread = int((ry - 240) * 0.34)
        rx0 = 96 - spread + rng.randint(-6, 6)
        rx1 = 104 + spread + rng.randint(-6, 6)
        rect(img, rx0, ry, rx1, ry + 1, hex_c("#FFF4BA", max(45, 190 - (ry - 240))))

    # Distant grassy headland + red-and-white striped lighthouse on right
    for x in range(232, w):
        hy = 228 - int(22 * math.sin(min(1.0, (x - 232) / 96.0) * math.pi * 0.65))
        rect(img, x, hy, x, 240, hex_c("#4D8C54"))
        rect(img, x, hy, x, hy + 4, hex_c("#74B263"))
        rect(img, x, 237, x, 242, hex_c("#7E7668"))
        rect(img, x, 242, x, 243, hex_c("#E2F8FF", 160))
    # Lighthouse tower
    lx, ly_b = 298, 212
    for dy in range(44):
        tw = 7 + dy // 9
        stripe = hex_c("#D94A3E") if (dy // 9) % 2 == 0 else hex_c("#F9F6EE")
        rect(img, lx - tw, ly_b - 44 + dy, lx + tw, ly_b - 44 + dy, stripe)
    rect(img, lx - 9, ly_b - 52, lx + 9, ly_b - 44, hex_c("#3B4859"))
    rect(img, lx - 5, ly_b - 50, lx + 5, ly_b - 46, hex_c("#FFF299"))
    for dy in range(7):
        rect(img, lx - 9 + dy, ly_b - 52 - dy, lx + 9 - dy, ly_b - 52 - dy, hex_c("#C93B32"))

    # Rolling whitecap ocean waves (varied organic clusters)
    for wy in range(272, 558, 28):
        for _ in range(5):
            cx = rng.randint(12, w - 36)
            wl = rng.randint(14, 30)
            cy = wy + rng.randint(-6, 6)
            if cy < 460 and cx < 72:
                continue
            rect(img, cx, cy, cx + wl, cy, hex_c("#EAF9FF", 150))
            rect(img, cx + 3, cy + 2, cx + wl - 3, cy + 2, hex_c("#8CE0F0", 110))

    # Golden sandy beach curve on left-foreground
    for y in range(266, 468):
        curve = int(42 + 24 * math.sin((y - 266) * 0.015))
        if y < 448:
            # foam line
            rect(img, curve, y, curve + 5, y, hex_c("#EAF9FF"))
            rect(img, curve + 6, y, curve + 8, y, hex_c("#8CD6E8"))
            # wet sand
            rect(img, max(0, curve - 12), y, curve - 1, y, hex_c("#D7AE6E"))
            # dry sunny sand
            rect(img, 0, y, max(0, curve - 13), y, hex_c("#F2D294"))
    # Little shells & pebbles on beach
    for sx, sy, scol in [(18, 304, "#F7B2C4"), (34, 392, "#FFFFFF"), (16, 412, "#E8A670"), (26, 290, "#FFF2C6")]:
        rect(img, sx, sy, sx + 3, sy + 2, hex_c(scol))

    # Weathered timber coastal pier extending from sandy beach
    draw_wooden_dock(img, 0, 326, 178, 374, [42, 108, 168])
    # Rope between top pilings
    line_px(img, 46, 319, 104, 324, hex_c("#C8A878"), 2)
    line_px(img, 112, 324, 164, 319, hex_c("#C8A878"), 2)

    # Lower contrast wash
    for y in range(548, h):
        t = (y - 548) / (h - 548)
        overlay = new_img(w, 1)
        rect(overlay, 0, 0, w - 1, 0, (10, 28, 44, int(92 * t)))
        alpha_composite(img, overlay, 0, y)

    save_png(img, ART_BIOMES / "biome_ocean.png")


# ---------------------------------------------------------------------------
# 2. Fish Sprites (32 x 32)
# ---------------------------------------------------------------------------

def draw_generic_fish(
    body_main: str,
    body_belly: str,
    body_back: str,
    fin_col: str,
    body_rx: float = 8.5,
    body_ry: float = 5.5,
    cx: float = 17.5,
    cy: float = 16.0,
    tail_len: int = 7,
    tail_spread: int = 6,
    forked: bool = False,
    stripes: Optional[str] = None,
    spots: Optional[str] = None,
    dorsal_h: int = 4,
    whiskers: bool = False,
    crown: bool = False,
    lure: bool = False,
    spiky: bool = False,
    glow_edge: Optional[str] = None,
    eye_col: str = "#1E1612",
    outline_col: RGBA = OUTLINE,
    apply_outline: bool = True,
) -> Image.Image:
    """Renders a crisp, distinctive 32x32 right-facing fish pixel sprite."""
    img = new_img(32, 32)
    c_main = hex_c(body_main)
    c_belly = hex_c(body_belly)
    c_back = hex_c(body_back)
    c_fin = hex_c(fin_col)
    c_fin_dk = shade(c_fin, 0.78)

    # Tail fin (on left side)
    tx = int(cx - body_rx)
    for dx in range(tail_len):
        t = dx / max(1, tail_len - 1)
        half = int(2 + t * (tail_spread - 2))
        x = tx - dx
        for dy in range(-half, half + 1):
            if forked and dx > tail_len // 2 and abs(dy) < (dx - tail_len // 2 + 1):
                continue
            col = c_fin if (abs(dy) < half - 1 or dx % 2 == 0) else c_fin_dk
            px(img, x, int(cy) + dy, col)

    # Dorsal fin
    dx0 = int(cx - body_rx * 0.5)
    dx1 = int(cx + body_rx * 0.3)
    for x in range(dx0, dx1 + 1):
        frac = (x - dx0) / max(1, dx1 - dx0)
        fh = int(dorsal_h * math.sin(frac * math.pi * 0.9 + 0.15)) + 1
        if spiky and (x % 2 == 0):
            fh += 1
        for k in range(fh):
            px(img, x, int(cy - body_ry) - k + 1, c_fin if k < fh - 1 else shade(c_fin, 1.15))

    # Lower pelvic/anal fins
    for x in range(int(cx - body_rx * 0.45), int(cx - body_rx * 0.05)):
        px(img, x, int(cy + body_ry), c_fin_dk)
        px(img, x, int(cy + body_ry) + 1, c_fin)

    # Body shape with top back shading & bright belly
    for y in range(32):
        for x in range(32):
            nx = (x - cx) / body_rx
            ny = (y - cy) / body_ry
            if nx * nx + ny * ny <= 1.0:
                if ny < -0.35:
                    col = c_back
                elif ny > 0.32:
                    col = c_belly
                else:
                    col = c_main
                # subtle scale glint
                if -0.2 < ny < 0.25 and (x + y) % 4 == 0 and x < cx + 2:
                    col = lerp_c(col, c_belly, 0.25)
                px(img, x, y, col)

    # Optional vertical stripes
    if stripes:
        cs = hex_c(stripes)
        for sx_off in [-4, -1, 2]:
            sx = int(cx + sx_off)
            for y in range(32):
                nx = (sx - cx) / body_rx
                ny = (y - cy) / body_ry
                if nx * nx + ny * ny <= 0.85:
                    px(img, sx, y, cs)
                    if body_rx >= 8.0:
                        px(img, sx + 1, y, cs)

    # Optional spots
    if spots:
        cs = hex_c(spots)
        for ox, oy in [(-4, -2), (-1, 0), (1, -2), (-3, 2), (2, 1), (-6, 0)]:
            px(img, int(cx + ox), int(cy + oy), cs)
            px(img, int(cx + ox) + 1, int(cy + oy), cs)

    # Gill curve
    gx = int(cx + body_rx * 0.35)
    for dy in range(-2, 3):
        px(img, gx - (1 if abs(dy) == 2 else 0), int(cy) + dy, shade(c_back, 0.65))

    # Pectoral side fin
    px_f = int(cx + 1)
    py_f = int(cy + 2)
    rect(img, px_f - 2, py_f, px_f, py_f + 1, c_fin)
    px(img, px_f - 3, py_f + 1, c_fin_dk)

    # Mouth accent
    mx = int(cx + body_rx) - 1
    px(img, mx, int(cy + 1), shade(c_back, 0.6))

    # Bright crisp eye
    ex = int(cx + body_rx * 0.58)
    ey = int(cy - body_ry * 0.18)
    rect(img, ex, ey, ex + 1, ey + 1, hex_c(eye_col))
    px(img, ex, ey, hex_c("#FFFFFF"))

    # Whiskers / barbels
    if whiskers:
        cw = hex_c("#FFE49B") if crown else shade(c_back, 0.72)
        line_px(img, mx, int(cy + 1), mx + 3, int(cy + 4), cw)
        line_px(img, mx, int(cy - 1), mx + 3, int(cy - 3), cw)

    # Glowing lure antenna (frogfish)
    if lure:
        line_px(img, int(cx + body_rx * 0.4), int(cy - body_ry), int(cx + body_rx * 0.8), int(cy - body_ry) - 4, hex_c("#D6A756"))
        rect(img, int(cx + body_rx * 0.8), int(cy - body_ry) - 5, int(cx + body_rx * 0.8) + 1, int(cy - body_ry) - 4, hex_c("#FFF176"))

    # Tiny royal crown (Pond King)
    if crown:
        cg = hex_c("#FFD54F")
        ch = hex_c("#FFF59D")
        cr_x = int(cx + 2)
        cr_y = int(cy - body_ry) - 1
        rect(img, cr_x - 3, cr_y - 1, cr_x + 3, cr_y, cg)
        px(img, cr_x - 3, cr_y - 3, ch)
        px(img, cr_x, cr_y - 4, ch)
        px(img, cr_x + 3, cr_y - 3, ch)
        px(img, cr_x, cr_y - 1, hex_c("#EF5350"))

    if glow_edge:
        img = add_outline(img, hex_c(glow_edge))
    return add_outline(img, outline_col) if apply_outline else img


def draw_eel_fish(body_main: str, body_belly: str, fin_col: str, spark_col: str) -> Image.Image:
    """Sinuous serpentine fish (moon loach / storm eel)."""
    img = new_img(32, 32)
    c_m = hex_c(body_main)
    c_b = hex_c(body_belly)
    c_f = hex_c(fin_col)
    c_s = hex_c(spark_col)
    for x in range(4, 28):
        t = (x - 4) / 23.0
        yc = 16.0 + math.sin(t * math.pi * 2.2) * 3.8
        rad = 1.6 + math.sin(t * math.pi * 0.85) * 2.6
        for y in range(int(yc - rad - 1), int(yc + rad + 2)):
            if abs(y - yc) <= rad:
                px(img, x, y, c_b if y > yc + 0.5 else c_m)
        # dorsal crest / spark ridge
        if x < 24:
            px(img, x, int(yc - rad - 1), c_s if (x % 3 == 0) else c_f)
    # head & eye
    ellipse_fill(img, 26, 15, 3, 2.6, c_m)
    px(img, 27, 14, hex_c("#FFF59D"))
    px(img, 28, 16, shade(c_m, 0.6))
    # crescent/electric accents
    for ox, oy in [(10, 18), (16, 13), (21, 17)]:
        px(img, ox, oy, c_s)
    return add_outline(img, OUTLINE_COOL)


def draw_koi_fish() -> Image.Image:
    img = draw_generic_fish("#F8F4EC", "#FFFFFF", "#EAE3D2", "#F4A261", body_rx=8.5, body_ry=5.2, tail_len=8, tail_spread=6, whiskers=True)
    # Bold calico vermilion & ink patches inside existing body
    for x, y, c in [
        (17, 13, "#E6512B"), (18, 13, "#E6512B"), (19, 13, "#E6512B"), (18, 14, "#E6512B"), (19, 14, "#E6512B"),
        (14, 15, "#E6512B"), (15, 15, "#E6512B"), (15, 16, "#E6512B"),
        (22, 14, "#E6512B"), (23, 14, "#E6512B"),
        (16, 13, "#2E2826"), (17, 16, "#2E2826"), (13, 16, "#2E2826"),
    ]:
        px(img, x, y, hex_c(c))
    return img


def draw_betta_fish() -> Image.Image:
    img = new_img(32, 32)
    # Huge dramatic flowing lotus fan tail
    for dx in range(11):
        half = 3 + int(dx * 0.78)
        x = 14 - dx
        for dy in range(-half, half + 1):
            t = abs(dy) / max(1, half)
            col = hex_c("#FF7BAC") if t < 0.4 else (hex_c("#AB47BC") if t < 0.75 else hex_c("#4DD0E1"))
            px(img, x, 16 + dy, col)
    # Flowing upper/lower veils
    for x in range(13, 21):
        rect(img, x, 8, x, 12, hex_c("#F06292") if x % 2 == 0 else hex_c("#8E24AA"))
        rect(img, x, 20, x, 24, hex_c("#26C6DA") if x % 2 == 0 else hex_c("#AB47BC"))
    ellipse_fill(img, 19, 16, 6.5, 4.5, hex_c("#D81B60"))
    ellipse_fill(img, 20, 15, 5.0, 2.5, hex_c("#FF80AB"))
    ellipse_fill(img, 19, 18, 4.5, 2.0, hex_c("#4DD0E1"))
    rect(img, 23, 15, 24, 16, OUTLINE_COOL)
    px(img, 23, 15, hex_c("#FFFFFF"))
    return add_outline(img, OUTLINE_COOL)


def draw_river_dragon() -> Image.Image:
    img = draw_generic_fish(
        "#26A69A", "#B2DFDB", "#00695C", "#FFD54F",
        body_rx=9.2, body_ry=5.2, cx=17.0, cy=16.5,
        tail_len=7, tail_spread=6, forked=True,
        dorsal_h=5, spiky=True, whiskers=True, spots="#80CBC4",
        eye_col="#FFB300", outline_col=OUTLINE_COOL, apply_outline=False,
    )
    # Gold dragon horns
    line_px(img, 22, 11, 18, 6, hex_c("#FFD54F"), 2)
    px(img, 17, 5, hex_c("#FFF59D"))
    line_px(img, 24, 11, 21, 7, hex_c("#FFB300"))
    # Glowing emerald jewel on head
    px(img, 23, 13, hex_c("#69F0AE"))
    return add_outline(img, OUTLINE_COOL)


def draw_ocean_leviathan() -> Image.Image:
    img = draw_generic_fish(
        "#283593", "#4FC3F7", "#1A237E", "#00E5FF",
        body_rx=9.4, body_ry=6.0, cx=17.5, cy=16.5,
        tail_len=7, tail_spread=7, forked=True,
        dorsal_h=5, spiky=True, spots="#84FFFF",
        eye_col="#00E5FF", outline_col=OUTLINE_COOL, apply_outline=False,
    )
    # Glowing bioluminescent horn & crisp fang highlight
    line_px(img, 24, 11, 27, 7, hex_c("#84FFFF"))
    px(img, 27, 6, hex_c("#FFFFFF"))
    rect(img, 24, 19, 26, 19, hex_c("#E0F7FA"))
    img = add_outline(img, hex_c("#00BCD4"))
    return add_outline(img, OUTLINE_COOL)


def generate_all_fish() -> None:
    fish_map: Dict[str, Image.Image] = {
        "fish_minnow.png": draw_generic_fish("#9EB5AD", "#E4ECE8", "#637A72", "#C4D6CE", body_rx=6.5, body_ry=3.2, tail_len=5, tail_spread=4, forked=True, dorsal_h=2),
        "fish_carp.png": draw_generic_fish("#D98E4A", "#F4D4A0", "#9E5B28", "#C47032", body_rx=8.8, body_ry=5.8, whiskers=True, spots="#E8A964"),
        "fish_bluegill.png": draw_generic_fish("#4A90C2", "#F4A24E", "#2C5E87", "#3D7BA8", body_rx=7.8, body_ry=6.4, stripes="#2B5270", dorsal_h=4),
        "fish_perch.png": draw_generic_fish("#E3C24B", "#FAF0B8", "#8C9134", "#E6783C", body_rx=8.5, body_ry=5.0, stripes="#47542A", dorsal_h=5, spiky=True),
        "fish_catfish.png": draw_generic_fish("#5E6B6B", "#A8B5B2", "#3A4444", "#4D5959", body_rx=9.2, body_ry=5.0, whiskers=True, spots="#7A8787"),
        "fish_frogfish.png": draw_generic_fish("#74A64A", "#DCE89E", "#46702B", "#E6B44C", body_rx=8.0, body_ry=6.2, spots="#46702B", lure=True, dorsal_h=3),
        "fish_koi.png": draw_koi_fish(),
        "fish_golden_carp.png": draw_generic_fish("#FFB72B", "#FFF0A6", "#C97E10", "#FFE066", body_rx=9.0, body_ry=5.8, whiskers=True, spots="#FFF8D1", dorsal_h=5),
        "fish_moon_loach.png": draw_eel_fish("#5C6BC0", "#CFD8DC", "#7986CB", "#FFF59D"),
        "fish_storm_eel.png": draw_eel_fish("#4527A0", "#7E57C2", "#00BCD4", "#FFEE58"),
        "fish_frost_pike.png": draw_generic_fish("#78D5E8", "#E6FAFC", "#3489A8", "#B2F0FA", body_rx=10.5, body_ry=3.8, tail_len=6, tail_spread=5, forked=True, spots="#FFFFFF", dorsal_h=3),
        "fish_sakura_dace.png": draw_generic_fish("#F8BBD0", "#FFF4F7", "#EC407A", "#FFCDD2", body_rx=8.2, body_ry=4.4, tail_len=7, tail_spread=5, forked=True, spots="#FFFFFF", dorsal_h=4),
        "fish_lotus_betta.png": draw_betta_fish(),
        "fish_sunfish.png": draw_generic_fish("#FF9E44", "#FFE89E", "#E05A2B", "#FFD54F", body_rx=7.5, body_ry=7.6, cx=17.5, cy=16.0, tail_len=5, tail_spread=5, dorsal_h=5, stripes="#FFCA28"),
        "fish_pond_king.png": draw_generic_fish("#2EB872", "#C9F7D4", "#1A734A", "#FFD54F", body_rx=9.5, body_ry=6.4, cx=17.0, cy=17.0, whiskers=True, crown=True, dorsal_h=5, spots="#FFE066"),
        "fish_trout.png": draw_generic_fish("#7D9C8F", "#EAEFE8", "#4A665C", "#D47C88", body_rx=9.2, body_ry=4.6, stripes="#E88D9C", spots="#3A4F48", forked=True),
        "fish_salmon.png": draw_generic_fish("#D9534F", "#F7C6BE", "#3E7A66", "#B0423E", body_rx=9.5, body_ry=4.8, tail_len=6, tail_spread=5, forked=True, spots="#2C4F43"),
        "fish_river_dragon.png": draw_river_dragon(),
        "fish_sardine.png": draw_generic_fish("#7C9BB5", "#E8F1F8", "#3E5D7A", "#A8C3D9", body_rx=7.8, body_ry=3.4, tail_len=6, tail_spread=4, forked=True, dorsal_h=3),
        "fish_clownfish.png": draw_generic_fish("#FF7828", "#FFB26B", "#D95014", "#FF9A44", body_rx=7.6, body_ry=5.2, stripes="#FFFFFF", dorsal_h=4),
        "fish_tuna.png": draw_generic_fish("#305A8A", "#D8E6F2", "#1C3554", "#FFD54F", body_rx=9.8, body_ry=5.2, tail_len=7, tail_spread=7, forked=True, dorsal_h=5, spiky=True),
        "fish_ocean_leviathan.png": draw_ocean_leviathan(),
    }

    # Mystery silhouette for undiscovered Fishdex entries
    sil_src = draw_generic_fish("#3D3745", "#3D3745", "#3D3745", "#3D3745", body_rx=8.6, body_ry=5.5, eye_col="#5A5266", outline_col=hex_c("#221E28"))
    # Re-tint cleanly to flat mystery silhouette with subtle rim
    sil = new_img(32, 32)
    src_px = sil_src.load()
    for y in range(32):
        for x in range(32):
            if src_px[x, y][3] > 0:
                sil.putpixel((x, y), hex_c("#3C3442") if src_px[x, y] != hex_c("#221E28") else hex_c("#231D29"))
    # Little '?' glint on silhouette
    q_col = hex_c("#8E849C")
    for qx, qy in [(16, 13), (17, 13), (18, 14), (17, 15), (17, 16), (17, 18)]:
        px(sil, qx, qy, q_col)
    fish_map["fish_silhouette.png"] = sil

    for fname, sprite in fish_map.items():
        save_png(sprite, ART_FISH / fname)


# ---------------------------------------------------------------------------
# 3. Modular Animal Avatars & Cosmetics (48 x 48)
# ---------------------------------------------------------------------------
# Shared modular anchor grid (all layers align perfectly across every species):
#   Center X    : 23.5 (pixels 23 & 24)
#   Hat brim Y  : 12   (crown fills y = 2..12, brim x = 12..35)
#   Head box    : x = 14..33, y = 11..26
#   Eye centers : left (19, 20), right (28, 20)
#   Collar Y    : 26..28
#   Torso box   : x = 16..31, y = 27..39
#   Arms        : left x = 13..15, right x = 32..34, y = 28..35
#   Feet base Y : 43

def draw_avatar_base(
    fur_main: str,
    fur_light: str,
    fur_dark: str,
    inner_ear: str,
    ear_style: str = "pointed",
    tail_style: str = "normal",
    tail_tip: Optional[str] = None,
    nose_col: str = "#3B231A",
    cheek_col: str = "#F2A7A0",
    stripes: bool = False,
    spirit_glow: bool = False,
) -> Image.Image:
    img = new_img(48, 48)
    cm = hex_c(fur_main)
    cl = hex_c(fur_light)
    cd = hex_c(fur_dark)
    ce = hex_c(inner_ear)

    # Tail behind torso (right side)
    if tail_style == "fluffy":
        ellipse_fill(img, 35, 36, 5, 4, cm)
        ellipse_fill(img, 37, 34, 4, 3, hex_c(tail_tip) if tail_tip else cl)
    elif tail_style == "wag":
        line_px(img, 31, 37, 36, 32, cm, 3)
        px(img, 37, 31, hex_c(tail_tip) if tail_tip else cl)
    elif tail_style == "stub":
        ellipse_fill(img, 33, 38, 3, 2.5, cd)
    elif tail_style == "otter":
        line_px(img, 30, 38, 37, 39, cd, 4)
        line_px(img, 32, 37, 37, 38, cm, 2)
    elif tail_style == "koi_fin":
        for dx in range(8):
            half = 2 + dx // 2
            for dy in range(-half, half + 1):
                col = hex_c("#FF7043") if abs(dy) < half else hex_c("#FFD54F")
                px(img, 32 + dx, 36 + dy, col)
    elif tail_style == "normal":
        line_px(img, 30, 38, 36, 34, cm, 2)
        line_px(img, 36, 34, 37, 29, cd, 2)

    # Feet (y = 39..43)
    rect(img, 17, 39, 21, 43, cd)
    rect(img, 26, 39, 30, 43, cd)
    rect(img, 17, 42, 21, 43, cm)
    rect(img, 26, 42, 30, 43, cm)

    # Arms (x = 13..15 & 32..34, y = 28..35)
    rect(img, 13, 28, 15, 35, cm)
    rect(img, 32, 28, 34, 35, cm)
    rect(img, 13, 34, 15, 35, cl)
    rect(img, 32, 34, 34, 35, cl)

    # Torso (x = 16..31, y = 27..39)
    rect(img, 16, 27, 31, 39, cm)
    ellipse_fill(img, 23.5, 34, 5.2, 4.8, cl)

    # Ears (behind/top of head)
    if ear_style == "pointed":
        # left ear
        for dy in range(7):
            hw = dy // 2 + 1
            rect(img, 16 - hw + 1, 7 + dy, 16 + hw, 7 + dy, cd if dy < 2 else cm)
        rect(img, 16, 10, 17, 12, ce)
        # right ear
        for dy in range(7):
            hw = dy // 2 + 1
            rect(img, 31 - hw, 7 + dy, 31 + hw - 1, 7 + dy, cd if dy < 2 else cm)
        rect(img, 30, 10, 31, 12, ce)
    elif ear_style == "round":
        ellipse_fill(img, 16, 11, 3.8, 3.6, cm)
        ellipse_fill(img, 16, 11.5, 2.0, 2.0, ce)
        ellipse_fill(img, 31, 11, 3.8, 3.6, cm)
        ellipse_fill(img, 31, 11.5, 2.0, 2.0, ce)
    elif ear_style == "floppy":
        ellipse_fill(img, 13, 18, 3.2, 6.2, cd)
        ellipse_fill(img, 34, 18, 3.2, 6.2, cd)
        ellipse_fill(img, 14, 13, 2.8, 2.5, cm)
        ellipse_fill(img, 33, 13, 2.8, 2.5, cm)
    elif ear_style == "frog":
        ellipse_fill(img, 18, 12, 3.4, 3.0, cm)
        ellipse_fill(img, 29, 12, 3.4, 3.0, cm)
        rect(img, 17, 11, 19, 12, cl)
        rect(img, 28, 11, 30, 12, cl)
    elif ear_style == "koi_spirit":
        # golden fin-ears peeking out sides
        for dy in range(-3, 5):
            rect(img, 10, 14 + dy, 14, 15 + dy, hex_c("#FF8A65") if dy % 2 == 0 else hex_c("#FFD54F"))
            rect(img, 33, 14 + dy, 37, 15 + dy, hex_c("#FF8A65") if dy % 2 == 0 else hex_c("#FFD54F"))

    # Head (standardized rounded block x=14..33, y=11..26)
    ellipse_fill(img, 23.5, 19.0, 10.2, 8.0, cm)
    rect(img, 15, 15, 32, 24, cm)
    # Soft brow highlight
    rect(img, 18, 13, 29, 14, lerp_c(cm, cl, 0.35))

    # Optional tabby/koi forehead marks
    if stripes:
        rect(img, 21, 12, 22, 14, cd)
        rect(img, 25, 12, 26, 14, cd)
        rect(img, 15, 19, 16, 19, cd)
        rect(img, 31, 19, 32, 19, cd)
    if spirit_glow:
        # Koi vermilion forehead crown patch & whiskers
        ellipse_fill(img, 23.5, 13.5, 3.5, 2.0, hex_c("#F4511E"))
        line_px(img, 14, 22, 10, 24, hex_c("#FFD54F"))
        line_px(img, 33, 22, 37, 24, hex_c("#FFD54F"))

    # Cream muzzle / face patch
    ellipse_fill(img, 23.5, 23.0, 5.2, 3.2, cl)

    # Rosy cheeks
    rect(img, 16, 22, 18, 23, hex_c(cheek_col))
    rect(img, 29, 22, 31, 23, hex_c(cheek_col))

    # Eyes (aligned strictly to x=18..19, 28..29, y=19..21 so acc_glasses fits!)
    rect(img, 18, 19, 19, 20, OUTLINE)
    px(img, 18, 19, hex_c("#FFFFFF"))
    rect(img, 28, 19, 29, 20, OUTLINE)
    px(img, 28, 19, hex_c("#FFFFFF"))

    # Nose & cozy smile
    rect(img, 23, 21, 24, 22, hex_c(nose_col))
    px(img, 22, 23, OUTLINE)
    px(img, 25, 23, OUTLINE)
    px(img, 23, 24, OUTLINE)
    px(img, 24, 24, OUTLINE)

    return add_outline(img, hex_c("#6D4C00") if spirit_glow else OUTLINE)


def draw_hat_straw() -> Image.Image:
    img = new_img(48, 48)
    c_main = hex_c("#E8C268")
    c_hi = hex_c("#F7DE8F")
    c_dk = hex_c("#BA8D36")
    c_band = hex_c("#D1493B")
    # Wide brim resting cleanly across y = 11..13
    ellipse_fill(img, 23.5, 12.2, 13.5, 2.5, c_dk)
    ellipse_fill(img, 23.5, 11.4, 13.0, 2.2, c_main)
    rect(img, 14, 10, 33, 10, c_hi)
    # Crown
    rect(img, 16, 5, 31, 10, c_main)
    rect(img, 18, 4, 29, 5, c_hi)
    rect(img, 17, 5, 25, 7, c_hi)
    # Red ribbon band
    rect(img, 16, 9, 31, 10, c_band)
    px(img, 29, 9, hex_c("#FF8A75"))
    return add_outline(img, OUTLINE)


def draw_hat_beanie() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#C94A5A")
    c_hi = hex_c("#E36D7C")
    c_dk = hex_c("#96313E")
    # Pom-pom
    ellipse_fill(img, 23.5, 3.0, 2.6, 2.2, hex_c("#FFF3E0"))
    px(img, 22, 2, hex_c("#FFFFFF"))
    # Dome
    ellipse_fill(img, 23.5, 9.0, 9.2, 5.2, c_m)
    ellipse_fill(img, 22.0, 7.5, 5.5, 2.8, c_hi)
    # Folded ribbed cuff at brim y=10..13
    rect(img, 14, 10, 33, 13, c_dk)
    for x in range(15, 33, 2):
        rect(img, x, 10, x, 12, c_m)
    return add_outline(img, OUTLINE)


def draw_hat_bucket() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#5B8E64")
    c_hi = hex_c("#7DB281")
    c_dk = hex_c("#3C6345")
    # Angled bucket crown
    rect(img, 16, 6, 31, 10, c_m)
    rect(img, 17, 5, 30, 6, c_hi)
    rect(img, 16, 9, 31, 10, c_dk)
    # Wide downward brim
    rect(img, 13, 11, 34, 13, c_m)
    rect(img, 12, 12, 35, 13, c_dk)
    rect(img, 14, 11, 32, 11, c_hi)
    # Cute tiny golden fishing lure pin
    rect(img, 27, 7, 29, 8, hex_c("#FFD54F"))
    px(img, 29, 9, hex_c("#FF5252"))
    return add_outline(img, OUTLINE)


def draw_hat_crown() -> Image.Image:
    img = new_img(48, 48)
    c_g = hex_c("#FFC933")
    c_hi = hex_c("#FFF08F")
    c_dk = hex_c("#C98A14")
    # Base band y=9..12
    rect(img, 16, 9, 31, 12, c_g)
    rect(img, 16, 11, 31, 12, c_dk)
    rect(img, 16, 9, 31, 9, c_hi)
    # 5 crisp crown peaks
    for px_c, ph in [(16, 4), (20, 3), (23, 5), (27, 3), (31, 4)]:
        rect(img, px_c - 1, 9 - ph, px_c + 1, 9, c_g)
        px(img, px_c, 8 - ph, c_hi)
    px(img, 24, 9 - 5, c_g)
    # Gems
    rect(img, 23, 10, 24, 11, hex_c("#E53935"))  # ruby center
    px(img, 18, 10, hex_c("#29B6F6"))  # sapphire
    px(img, 29, 10, hex_c("#66BB6A"))  # emerald
    return add_outline(img, OUTLINE)


def draw_outfit_overalls() -> Image.Image:
    img = new_img(48, 48)
    c_shirt = hex_c("#F5E6CC")
    c_denim = hex_c("#4A74A8")
    c_denim_hi = hex_c("#6A96CC")
    c_denim_dk = hex_c("#304F78")
    c_brass = hex_c("#FFD54F")
    # Cream tee sleeves & chest
    rect(img, 13, 28, 15, 32, c_shirt)
    rect(img, 32, 28, 34, 32, c_shirt)
    rect(img, 16, 27, 31, 31, c_shirt)
    # Overall bib & straps
    rect(img, 18, 27, 20, 32, c_denim)
    rect(img, 27, 27, 29, 32, c_denim)
    rect(img, 18, 30, 29, 35, c_denim)
    # Lower overalls / pants
    rect(img, 16, 33, 31, 39, c_denim)
    rect(img, 16, 38, 31, 39, c_denim_dk)
    rect(img, 23, 36, 24, 39, c_denim_dk)
    # Highlight pocket & brass buttons
    rect(img, 21, 32, 26, 35, c_denim_hi)
    rect(img, 21, 32, 26, 32, c_denim_dk)
    px(img, 19, 30, c_brass)
    px(img, 28, 30, c_brass)
    return add_outline(img, OUTLINE)


def draw_outfit_raincoat() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#F4C430")
    c_hi = hex_c("#FFE169")
    c_dk = hex_c("#C49414")
    # Coat sleeves
    rect(img, 13, 28, 15, 34, c_m)
    rect(img, 32, 28, 34, 34, c_m)
    rect(img, 13, 33, 15, 34, c_dk)
    rect(img, 32, 33, 34, 34, c_dk)
    # Body
    rect(img, 15, 27, 32, 39, c_m)
    rect(img, 16, 27, 21, 37, c_hi)
    rect(img, 15, 38, 32, 39, c_dk)
    # Center placket & wooden toggles
    rect(img, 23, 27, 24, 39, c_dk)
    for ty in [30, 33, 36]:
        rect(img, 22, ty, 25, ty, hex_c("#6B4226"))
    return add_outline(img, OUTLINE)


def draw_outfit_sweater() -> Image.Image:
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
    # Torso
    rect(img, 16, 27, 31, 38, c_teal)
    rect(img, 16, 29, 31, 31, c_cream)
    rect(img, 16, 34, 31, 35, c_cream)
    # Ribbed hem
    rect(img, 16, 37, 31, 39, c_dk)
    for x in range(17, 31, 2):
        px(img, x, 38, c_teal)
    return add_outline(img, OUTLINE)


def draw_outfit_royal_vest() -> Image.Image:
    img = new_img(48, 48)
    c_shirt = hex_c("#FFF8EB")
    c_vel = hex_c("#8E2440")
    c_hi = hex_c("#B83B5E")
    c_gold = hex_c("#FFD54F")
    # Crisp shirt sleeves & collar
    rect(img, 13, 28, 15, 33, c_shirt)
    rect(img, 32, 28, 34, 33, c_shirt)
    rect(img, 20, 27, 27, 32, c_shirt)
    # Velvet vest panels
    rect(img, 16, 27, 20, 39, c_vel)
    rect(img, 27, 27, 31, 39, c_vel)
    rect(img, 18, 32, 29, 39, c_vel)
    rect(img, 17, 28, 19, 35, c_hi)
    # Gold trim & buttons
    rect(img, 20, 27, 20, 32, c_gold)
    rect(img, 27, 27, 27, 32, c_gold)
    rect(img, 16, 38, 31, 38, c_gold)
    px(img, 23, 33, c_gold)
    px(img, 23, 36, c_gold)
    return add_outline(img, OUTLINE)


def draw_acc_scarf() -> Image.Image:
    img = new_img(48, 48)
    c_m = hex_c("#D94A3B")
    c_hi = hex_c("#F07567")
    c_dk = hex_c("#9E2E24")
    # Neck wrap (y = 25..28)
    rect(img, 16, 25, 31, 28, c_m)
    rect(img, 17, 25, 30, 26, c_hi)
    rect(img, 16, 28, 31, 28, c_dk)
    # Hanging tail down left chest
    rect(img, 18, 28, 21, 36, c_m)
    rect(img, 18, 28, 19, 34, c_hi)
    rect(img, 18, 34, 21, 35, hex_c("#FFF3E0"))
    px(img, 18, 37, c_dk)
    px(img, 21, 37, c_dk)
    return add_outline(img, OUTLINE)


def draw_acc_glasses() -> Image.Image:
    img = new_img(48, 48)
    c_frame = hex_c("#3E2C1E")
    c_brass = hex_c("#D6A84E")
    c_lens = hex_c("#A6E7FA", 120)
    # Left lens frame (around eye 18..19, 19..20)
    rect(img, 17, 18, 21, 22, c_frame)
    rect(img, 18, 19, 20, 21, c_lens)
    px(img, 18, 19, hex_c("#FFFFFF", 200))
    # Right lens frame (around eye 28..29, 19..20)
    rect(img, 26, 18, 30, 22, c_frame)
    rect(img, 27, 19, 29, 21, c_lens)
    px(img, 27, 19, hex_c("#FFFFFF", 200))
    # Bridge & temples
    rect(img, 22, 19, 25, 19, c_brass)
    rect(img, 14, 19, 16, 19, c_frame)
    rect(img, 31, 19, 33, 19, c_frame)
    return img


def draw_acc_backpack() -> Image.Image:
    img = new_img(48, 48)
    c_pack = hex_c("#7D8A4E")
    c_dk = hex_c("#535E30")
    c_strap = hex_c("#8A5A36")
    c_brass = hex_c("#FFD54F")
    # Canvas pack sides peeking behind arms/torso
    rect(img, 11, 27, 14, 37, c_pack)
    rect(img, 11, 35, 14, 37, c_dk)
    rect(img, 33, 27, 36, 37, c_pack)
    rect(img, 33, 35, 36, 37, c_dk)
    # Rolled sleeping mat peeking at left shoulder
    rect(img, 11, 25, 15, 27, hex_c("#C96F4A"))
    # Front leather straps over shoulders
    rect(img, 18, 27, 19, 35, c_strap)
    rect(img, 28, 27, 29, 35, c_strap)
    px(img, 18, 33, c_brass)
    px(img, 28, 33, c_brass)
    return add_outline(img, OUTLINE)


def draw_acc_golden_badge() -> Image.Image:
    img = new_img(48, 48)
    c_g = hex_c("#FFD54F")
    c_hi = hex_c("#FFF9C4")
    c_dk = hex_c("#C98A14")
    c_rib = hex_c("#D94A3B")
    # Ribbon tail pinned on left chest (viewer right)
    rect(img, 26, 33, 27, 36, c_rib)
    rect(img, 28, 33, 29, 36, hex_c("#B73228"))
    # Rosette star medal
    ellipse_fill(img, 27.5, 31.0, 2.8, 2.8, c_g)
    px(img, 27, 30, c_hi)
    px(img, 28, 32, c_dk)
    px(img, 27, 31, hex_c("#FFFFFF"))
    return add_outline(img, OUTLINE)


def generate_all_avatars() -> None:
    species = {
        "animal_cat.png": draw_avatar_base("#E8924C", "#FCE6C8", "#B5622A", "#F4A6A6", ear_style="pointed", tail_style="normal", stripes=True),
        "animal_dog.png": draw_avatar_base("#C98E4F", "#F4DEC0", "#8C5B2C", "#D99898", ear_style="floppy", tail_style="wag"),
        "animal_bear.png": draw_avatar_base("#8A5A3C", "#D9B38C", "#5E3A24", "#B88464", ear_style="round", tail_style="stub"),
        "animal_frog.png": draw_avatar_base("#6DB854", "#C8EE9E", "#438534", "#9AD67E", ear_style="frog", tail_style="stub", nose_col="#438534", cheek_col="#F4A2B2"),
        "animal_fox.png": draw_avatar_base("#E06D32", "#FFF4E4", "#4A2C22", "#F4C2B2", ear_style="pointed", tail_style="fluffy", tail_tip="#FFF4E4"),
        "animal_otter.png": draw_avatar_base("#8D6E53", "#E8D4BE", "#5E4532", "#BFA088", ear_style="round", tail_style="otter"),
        "animal_golden_koi_spirit.png": draw_avatar_base("#FFF4CC", "#FFFFFF", "#F4B43B", "#FF8A65", ear_style="koi_spirit", tail_style="koi_fin", nose_col="#F4511E", cheek_col="#FFAB91", spirit_glow=True),
    }
    for fname, sprite in species.items():
        save_png(sprite, ART_AVATARS / fname)

    layers = {
        "hat_straw.png": draw_hat_straw(),
        "hat_beanie.png": draw_hat_beanie(),
        "hat_bucket.png": draw_hat_bucket(),
        "hat_crown.png": draw_hat_crown(),
        "outfit_overalls.png": draw_outfit_overalls(),
        "outfit_raincoat.png": draw_outfit_raincoat(),
        "outfit_sweater.png": draw_outfit_sweater(),
        "outfit_royal_vest.png": draw_outfit_royal_vest(),
        "acc_scarf.png": draw_acc_scarf(),
        "acc_glasses.png": draw_acc_glasses(),
        "acc_backpack.png": draw_acc_backpack(),
        "acc_golden_badge.png": draw_acc_golden_badge(),
    }
    for fname, sprite in layers.items():
        save_png(sprite, ART_AVATARS / fname)


# ---------------------------------------------------------------------------
# 4. Items: Poles, Bait, Bobbers (24 x 24)
# ---------------------------------------------------------------------------

def draw_pole(rod_col: str, grip_col: str, trim_col: str, reel_col: Optional[str] = None, glow: bool = False) -> Image.Image:
    img = new_img(24, 24)
    c_rod = hex_c(rod_col)
    c_grip = hex_c(grip_col)
    c_trim = hex_c(trim_col)
    # Diagonal rod shaft from (4, 19) to (19, 4)
    line_px(img, 4, 19, 19, 4, c_rod, 2)
    # Handle grip
    line_px(img, 3, 20, 8, 15, c_grip, 3)
    # Trim rings / bamboo segments
    for sx, sy in [(10, 13), (14, 9), (18, 5)]:
        px(img, sx, sy, c_trim)
        px(img, sx + 1, sy, c_trim)
    # Optional spinning reel
    if reel_col:
        rect(img, 7, 16, 10, 19, hex_c(reel_col))
        px(img, 8, 17, hex_c("#FFFFFF"))
    # Fishing line hanging from tip
    line_px(img, 20, 4, 20, 14, hex_c("#E2F4FA"))
    # Tiny shiny hook
    px(img, 19, 15, c_trim)
    px(img, 18, 14, c_trim)
    return add_outline(img, hex_c("#3C2D1A") if not glow else hex_c("#1E2C42"))


def generate_all_items() -> None:
    items: Dict[str, Image.Image] = {
        "pole_wooden.png": draw_pole("#9C6B3C", "#6B4425", "#D9C39E"),
        "pole_bamboo.png": draw_pole("#92C45B", "#C94A3B", "#F2E088"),
        "pole_fiberglass.png": draw_pole("#3B8DD4", "#D9B382", "#A8E6FA", reel_col="#C0CDD6"),
        "pole_carbon.png": draw_pole("#394259", "#222736", "#FFD54F", reel_col="#FFD54F", glow=True),
    }

    # bait_worm.png
    worm = new_img(24, 24)
    pts = [(6, 16), (8, 14), (10, 12), (12, 11), (14, 13), (16, 14), (18, 11), (19, 9)]
    for i in range(len(pts) - 1):
        line_px(worm, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], hex_c("#F08A9E") if i % 2 == 0 else hex_c("#DB6E84"), 3)
    rect(worm, 11, 11, 13, 12, hex_c("#FFD1DC"))
    px(worm, 19, 8, OUTLINE)
    items["bait_worm.png"] = add_outline(worm, OUTLINE)

    # bait_cricket.png
    cr = new_img(24, 24)
    ellipse_fill(cr, 12, 13, 5.2, 2.8, hex_c("#7FA84E"))
    ellipse_fill(cr, 13, 12, 4.0, 1.5, hex_c("#A6CC68"))
    # Head & eyes
    ellipse_fill(cr, 17, 12, 2.2, 2.2, hex_c("#5F8236"))
    px(cr, 18, 11, OUTLINE)
    # Antennae
    line_px(cr, 18, 10, 21, 7, hex_c("#A8864E"))
    line_px(cr, 17, 10, 19, 6, hex_c("#A8864E"))
    # Strong bent hind legs
    line_px(cr, 10, 13, 7, 9, hex_c("#54702C"))
    line_px(cr, 7, 9, 5, 16, hex_c("#54702C"))
    line_px(cr, 14, 15, 15, 18, hex_c("#54702C"))
    items["bait_cricket.png"] = add_outline(cr, OUTLINE)

    # bait_golden_chum.png
    chum = new_img(24, 24)
    # Cozy glass jar filled with golden chum pellets
    rect(chum, 7, 9, 16, 19, hex_c("#E2A42B"))
    rect(chum, 8, 10, 15, 18, hex_c("#FFD54F"))
    for px_s, py_s in [(9, 12), (12, 14), (14, 11), (10, 16), (13, 17)]:
        rect(chum, px_s, py_s, px_s + 1, py_s + 1, hex_c("#FFF59D"))
    # Cork lid
    rect(chum, 8, 5, 15, 8, hex_c("#A67242"))
    rect(chum, 9, 5, 14, 6, hex_c("#C99661"))
    # Sparkle motes
    px(chum, 5, 7, hex_c("#FFF59D"))
    px(chum, 19, 6, hex_c("#FFFFFF"))
    items["bait_golden_chum.png"] = add_outline(chum, OUTLINE)

    # bobber_cork.png
    bc = new_img(24, 24)
    rect(bc, 11, 3, 12, 6, hex_c("#FFD54F"))
    ellipse_fill(bc, 11.5, 12.5, 5.5, 5.5, hex_c("#FFF5E0"))
    for y in range(6, 13):
        for x in range(5, 19):
            if (x - 11.5) ** 2 + (y - 12.5) ** 2 <= 30.25:
                px(bc, x, y, hex_c("#E0463A"))
    rect(bc, 8, 9, 9, 10, hex_c("#FFFFFF"))
    rect(bc, 11, 18, 12, 20, hex_c("#8C5A34"))
    items["bobber_cork.png"] = add_outline(bc, OUTLINE)

    # bobber_feather.png
    bf = new_img(24, 24)
    line_px(bf, 6, 19, 17, 6, hex_c("#FFF8EB"), 2)
    for t in range(10):
        cx = int(8 + t * 0.9)
        cy = int(17 - t * 1.1)
        col = hex_c("#26C6DA") if t < 5 else hex_c("#FFFFFF")
        ellipse_fill(bf, cx, cy, 2.8 - t * 0.1, 2.0, col)
    rect(bf, 15, 5, 17, 7, hex_c("#FFD54F"))
    px(bf, 5, 20, hex_c("#E0463A"))
    items["bobber_feather.png"] = add_outline(bf, OUTLINE)

    for fname, sprite in items.items():
        save_png(sprite, ART_ITEMS / fname)


# ---------------------------------------------------------------------------
# 5. UI Icons & Bite Sprites
# ---------------------------------------------------------------------------

def generate_all_ui_icons() -> None:
    icons: Dict[str, Image.Image] = {}

    # icon_coin.png (24x24)
    c = new_img(24, 24)
    ellipse_fill(c, 11.5, 11.5, 8.2, 8.2, hex_c("#E09F1F"))
    ellipse_fill(c, 11.5, 11.5, 6.8, 6.8, hex_c("#FFD54F"))
    ellipse_fill(c, 11.0, 10.5, 5.2, 5.0, hex_c("#FFE885"))
    rect(c, 11, 7, 12, 16, hex_c("#C98314"))
    rect(c, 9, 9, 14, 10, hex_c("#C98314"))
    rect(c, 9, 13, 14, 14, hex_c("#C98314"))
    px(c, 8, 7, hex_c("#FFFFFF"))
    icons["icon_coin.png"] = add_outline(c, OUTLINE)

    # icon_fish.png (24x24)
    fi = new_img(24, 24)
    ellipse_fill(fi, 13, 12, 6.2, 4.2, hex_c("#4CA6E0"))
    ellipse_fill(fi, 13, 10.5, 4.5, 1.8, hex_c("#8CE0FF"))
    ellipse_fill(fi, 13, 14.5, 4.2, 1.4, hex_c("#DDF6FF"))
    for dx in range(5):
        for dy in range(-(1 + dx), 2 + dx):
            px(fi, 7 - dx, 12 + dy, hex_c("#3482B8"))
    rect(fi, 16, 11, 17, 12, OUTLINE_COOL)
    px(fi, 16, 11, hex_c("#FFFFFF"))
    icons["icon_fish.png"] = add_outline(fi, OUTLINE_COOL)

    # icon_market.png (24x24) - cozy striped stall
    mk = new_img(24, 24)
    # Counter & posts
    rect(mk, 4, 12, 19, 19, hex_c("#B87E48"))
    rect(mk, 4, 15, 19, 19, hex_c("#8F5B30"))
    rect(mk, 4, 12, 19, 13, hex_c("#D9A56C"))
    # Coin tray hint on counter
    rect(mk, 8, 11, 10, 12, hex_c("#FFD54F"))
    rect(mk, 13, 11, 16, 12, hex_c("#80CBC4"))
    # Posts
    rect(mk, 4, 8, 5, 12, hex_c("#754B2A"))
    rect(mk, 18, 8, 19, 12, hex_c("#754B2A"))
    # Striped red-cream awning
    for x in range(3, 21):
        col = hex_c("#D94A3B") if ((x - 3) // 3) % 2 == 0 else hex_c("#FFF3E0")
        rect(mk, x, 4, x, 9, col)
    rect(mk, 3, 9, 20, 9, hex_c("#B03629"))
    icons["icon_market.png"] = add_outline(mk, OUTLINE)

    # icon_fishdex.png (24x24) - cozy leather book
    dx = new_img(24, 24)
    rect(dx, 4, 4, 19, 20, hex_c("#8C5230"))
    rect(dx, 4, 4, 7, 20, hex_c("#5E341D"))
    rect(dx, 8, 5, 18, 18, hex_c("#B86E42"))
    rect(dx, 6, 18, 18, 19, hex_c("#F5E6C8"))  # pages edge
    # Golden fish emblem on cover
    ellipse_fill(dx, 13.5, 11.5, 3.2, 2.0, hex_c("#FFD54F"))
    rect(dx, 9, 10, 10, 13, hex_c("#FFD54F"))
    # Bookmark ribbon
    rect(dx, 15, 18, 16, 21, hex_c("#D94A3B"))
    icons["icon_fishdex.png"] = add_outline(dx, OUTLINE)

    # icon_wardrobe.png (24x24) - cozy shirt on wooden hanger
    wd = new_img(24, 24)
    # Hanger hook
    px(wd, 11, 3, hex_c("#C99661"))
    px(wd, 12, 3, hex_c("#C99661"))
    px(wd, 12, 4, hex_c("#C99661"))
    px(wd, 11, 5, hex_c("#A67242"))
    # Warm cozy shirt/vest icon
    rect(wd, 7, 7, 16, 19, hex_c("#5B9EB0"))
    rect(wd, 3, 7, 7, 12, hex_c("#4A8596"))
    rect(wd, 16, 7, 20, 12, hex_c("#4A8596"))
    rect(wd, 9, 7, 14, 9, hex_c("#FFF5E0"))
    rect(wd, 8, 12, 15, 14, hex_c("#FFD54F"))
    icons["icon_wardrobe.png"] = add_outline(wd, OUTLINE)

    # icon_community.png (24x24) - smiling cozy pair
    cm = new_img(24, 24)
    ellipse_fill(cm, 8, 9, 3.3, 3.3, hex_c("#F4B286"))
    px(cm, 7, 9, OUTLINE)
    px(cm, 9, 9, OUTLINE)
    rect(cm, 4, 13, 12, 19, hex_c("#5D9B47"))
    ellipse_fill(cm, 15.5, 10, 3.1, 3.1, hex_c("#E89E70"))
    px(cm, 14, 10, OUTLINE)
    px(cm, 16, 10, OUTLINE)
    rect(cm, 12, 14, 19, 19, hex_c("#4A85C4"))
    # Little heart floating above
    rect(cm, 10, 3, 11, 4, hex_c("#F06292"))
    rect(cm, 12, 3, 13, 4, hex_c("#F06292"))
    rect(cm, 11, 4, 12, 5, hex_c("#F06292"))
    icons["icon_community.png"] = add_outline(cm, OUTLINE)

    # icon_settings.png (24x24) - brass/slate gear
    sg = new_img(24, 24)
    ellipse_fill(sg, 11.5, 11.5, 6.2, 6.2, hex_c("#8E9BA8"))
    for ang in range(0, 360, 45):
        rad = math.radians(ang)
        gx = int(round(11.5 + math.cos(rad) * 7.2))
        gy = int(round(11.5 + math.sin(rad) * 7.2))
        rect(sg, gx - 1, gy - 1, gx + 1, gy + 1, hex_c("#B4C0CC"))
    ellipse_fill(sg, 11.5, 11.5, 5.2, 5.2, hex_c("#A6B3C0"))
    # Cut center hole
    for y in range(24):
        for x in range(24):
            if (x - 11.5) ** 2 + (y - 11.5) ** 2 <= 6.5:
                sg.putpixel((x, y), TRANSPARENT)
    icons["icon_settings.png"] = add_outline(sg, OUTLINE_COOL)

    # icon_star.png (24x24)
    st = new_img(24, 24)
    pts = []
    for i in range(10):
        ang = math.radians(-90 + i * 36)
        r = 8.5 if i % 2 == 0 else 4.0
        pts.append((11.5 + math.cos(ang) * r, 12.0 + math.sin(ang) * r))
    ImageDraw.Draw(st).polygon(pts, fill=hex_c("#FFD54F"))
    ellipse_fill(st, 10.5, 10.0, 2.5, 2.2, hex_c("#FFF59D"))
    icons["icon_star.png"] = add_outline(st, OUTLINE)

    # icon_heart_fav.png (24x24)
    ht = new_img(24, 24)
    ellipse_fill(ht, 8.0, 9.5, 4.2, 4.0, hex_c("#E84A68"))
    ellipse_fill(ht, 15.0, 9.5, 4.2, 4.0, hex_c("#E84A68"))
    ImageDraw.Draw(ht).polygon([(4, 11), (19, 11), (11.5, 20)], fill=hex_c("#E84A68"))
    rect(ht, 6, 8, 7, 9, hex_c("#FFD1DC"))
    icons["icon_heart_fav.png"] = add_outline(ht, OUTLINE)

    # icon_badge.png (24x24) - exclusive achievement rosette badge
    bg = new_img(24, 24)
    ImageDraw.Draw(bg).polygon([(7, 13), (5, 21), (9, 19), (11, 21), (11, 13)], fill=hex_c("#D94A3B"))
    ImageDraw.Draw(bg).polygon([(13, 13), (13, 21), (15, 19), (19, 21), (17, 13)], fill=hex_c("#B83226"))
    ellipse_fill(bg, 11.5, 9.5, 6.2, 6.2, hex_c("#FFC107"))
    ellipse_fill(bg, 11.5, 9.5, 4.4, 4.4, hex_c("#FFE066"))
    rect(bg, 10, 8, 12, 10, hex_c("#FFF9C4"))
    icons["icon_badge.png"] = add_outline(bg, OUTLINE)

    # icon_trophy.png (24x24)
    tr = new_img(24, 24)
    # Handles
    rect(tr, 4, 6, 6, 10, hex_c("#E09F1F"))
    rect(tr, 17, 6, 19, 10, hex_c("#E09F1F"))
    # Cup
    rect(tr, 6, 4, 17, 11, hex_c("#FFD54F"))
    rect(tr, 8, 11, 15, 13, hex_c("#E09F1F"))
    rect(tr, 8, 5, 10, 9, hex_c("#FFF59D"))
    # Stem & base
    rect(tr, 10, 13, 13, 16, hex_c("#E09F1F"))
    rect(tr, 7, 17, 16, 19, hex_c("#8C5A32"))
    rect(tr, 8, 17, 15, 17, hex_c("#FFD54F"))
    icons["icon_trophy.png"] = add_outline(tr, OUTLINE)

    # bobber_water.png (16x16) - crisp round bobber sitting inside water ripple ring
    bw = new_img(16, 16)
    # Water ripple ring around bobber
    ellipse_fill(bw, 7.5, 10.5, 6.2, 2.2, hex_c("#EAF9FF"))
    ellipse_fill(bw, 7.5, 10.5, 4.6, 1.3, hex_c("#4CA6B8"))
    # Round red/cream bobber
    ellipse_fill(bw, 7.5, 7.4, 3.8, 3.8, hex_c("#FFF5E0"))
    for y in range(3, 8):
        for x in range(3, 13):
            if (x - 7.5) ** 2 + (y - 7.4) ** 2 <= 14.44:
                px(bw, x, y, hex_c("#E0463A"))
    rect(bw, 7, 2, 8, 3, hex_c("#FFD54F"))
    px(bw, 6, 5, hex_c("#FFFFFF"))
    # Clean waterline highlight curving in front
    rect(bw, 4, 11, 11, 11, hex_c("#FFFFFF"))
    icons["bobber_water.png"] = add_outline(bw, OUTLINE_COOL)

    # alert_bang.png (16x16) - bold high-contrast bite exclamation bubble
    ab = new_img(16, 16)
    ellipse_fill(ab, 7.5, 7.0, 6.2, 6.0, hex_c("#FFF3C4"))
    ellipse_fill(ab, 7.5, 7.0, 5.2, 5.0, hex_c("#FFD54F"))
    # Exclamation mark in bold crimson/espresso
    rect(ab, 6, 3, 9, 8, hex_c("#C92A2A"))
    rect(ab, 7, 3, 8, 7, hex_c("#FF5252"))
    rect(ab, 6, 10, 9, 11, hex_c("#C92A2A"))
    rect(ab, 7, 10, 8, 10, hex_c("#FF5252"))
    # Speech tail
    rect(ab, 7, 13, 8, 14, hex_c("#FFD54F"))
    icons["alert_bang.png"] = add_outline(ab, OUTLINE)

    for fname, sprite in icons.items():
        save_png(sprite, ART_UI / fname)


# ---------------------------------------------------------------------------
# 6. Procedural Cozy Audio (16-bit PCM mono WAV @ 22050 Hz)
# ---------------------------------------------------------------------------

SR = 22050


def write_wav(path: Path, samples: Sequence[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / peak if peak > 0.88 else 1.0
    frames = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        frames += struct.pack("<h", int(v * 32767.0))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(frames))


def note_freq(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def osc_soft_tri(phase: float) -> float:
    """Warm triangle blended with sine for gentle cozy tone."""
    tri = 2.0 / math.pi * math.asin(math.sin(phase))
    return 0.62 * tri + 0.38 * math.sin(phase)


def osc_music_box(phase: float) -> float:
    return 0.72 * math.sin(phase) + 0.22 * math.sin(phase * 2.0) + 0.06 * math.sin(phase * 3.0)


def osc_pulse(phase: float, duty: float = 0.25) -> float:
    """Softly band-warmed chiptune pulse wave (duty in 0..1)."""
    p = (phase / (2.0 * math.pi)) % 1.0
    raw = 1.0 if p < duty else -1.0
    # Slight blend with sine keeps high notes lively without harshness
    return 0.78 * raw + 0.22 * math.sin(phase)


def highpass_1p(samples: List[float], cutoff_hz: float) -> List[float]:
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SR
    alpha = rc / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    prev_x = 0.0
    for i, x in enumerate(samples):
        y = alpha * (y + x - prev_x)
        prev_x = x
        out[i] = y
    return out


def lowpass_1p(samples: List[float], cutoff_hz: float) -> List[float]:
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y = y + alpha * (x - y)
        out[i] = y
    return out


def env_ad(t: float, dur: float, attack: float = 0.015, decay_pow: float = 1.8) -> float:
    if t < 0.0 or t > dur:
        return 0.0
    if t < attack:
        return t / max(1e-6, attack)
    rel = (t - attack) / max(1e-6, dur - attack)
    return max(0.0, (1.0 - rel) ** decay_pow)


def generate_all_audio() -> None:
    rng = random.Random(777)

    # 1. bgm_cozy_pond.wav — 16.0 seconds exact seamless loop (90 BPM, 24 beats = 6 bars of 4/4)
    bgm_dur = 16.0
    n_bgm = int(SR * bgm_dur)
    bgm = [0.0] * n_bgm
    beat = bgm_dur / 24.0  # 0.6667 s per beat

    # Warm chord progression (Fmaj7 - G6 - Em7 - Am7 - Fmaj7 - Gsus4/G)
    chords = [
        (0.0, [53, 57, 60, 64]),   # Fmaj7
        (4.0, [55, 59, 62, 64]),   # G6
        (8.0, [52, 55, 59, 62]),   # Em7
        (12.0, [57, 60, 64, 67]),  # Am7
        (16.0, [53, 57, 60, 64]),  # Fmaj7
        (20.0, [55, 60, 62, 67]),  # Gsus4 -> warm resolve
    ]
    for b_start, midis in chords:
        st_idx = int(b_start * beat * SR)
        cdur = 4.0 * beat
        cn = int(cdur * SR)
        for j, m in enumerate(midis):
            freq = note_freq(m)
            for k in range(cn):
                idx = (st_idx + k) % n_bgm
                t = k / SR
                env = env_ad(t, cdur, attack=0.14, decay_pow=1.3)
                tone = osc_soft_tri(2.0 * math.pi * freq * t)
                bgm[idx] += 0.055 * tone * env
        # Gentle plucked bass root on beats 0 and 2
        bass_f = note_freq(midis[0] - 12)
        for sub in (0.0, 2.0):
            bi = int((b_start + sub) * beat * SR)
            bd = 1.8 * beat
            for k in range(int(bd * SR)):
                idx = (bi + k) % n_bgm
                t = k / SR
                bgm[idx] += 0.14 * math.sin(2.0 * math.pi * bass_f * t) * env_ad(t, bd, attack=0.02, decay_pow=2.2)

    # Cozy pentatonic melody (time_in_beats, midi, dur_beats)
    melody = [
        (0.0, 72, 1.0), (1.0, 74, 0.5), (1.5, 76, 1.0), (3.0, 72, 1.0),
        (4.0, 71, 1.0), (5.0, 74, 1.0), (6.0, 76, 1.5), (7.5, 74, 0.5),
        (8.0, 72, 1.0), (9.0, 71, 1.0), (10.0, 67, 1.5), (11.5, 69, 0.5),
        (12.0, 72, 1.5), (13.5, 74, 0.5), (14.0, 76, 2.0),
        (16.0, 77, 1.0), (17.0, 76, 1.0), (18.0, 72, 1.0), (19.0, 74, 1.0),
        (20.0, 76, 1.0), (21.0, 74, 1.0), (22.0, 72, 1.0), (23.0, 69, 1.0),
    ]
    for b_start, m, b_len in melody:
        st_idx = int(b_start * beat * SR)
        mdur = b_len * beat * 1.15
        f = note_freq(m)
        for k in range(int(mdur * SR)):
            idx = (st_idx + k) % n_bgm
            t = k / SR
            vibrato = 1.0 + 0.0025 * math.sin(2.0 * math.pi * 4.5 * t)
            env = env_ad(t, mdur, attack=0.015, decay_pow=2.1)
            bgm[idx] += 0.16 * osc_music_box(2.0 * math.pi * f * vibrato * t) * env

    bgm = lowpass_1p(bgm, 2600.0)
    # Crossfade tiny 20ms tail/head for click-free looping
    xf = int(0.02 * SR)
    for i in range(xf):
        t = i / xf
        bgm[i] = bgm[i] * t + bgm[n_bgm - xf + i] * (1.0 - t)
    write_wav(AUDIO_DIR / "bgm_cozy_pond.wav", bgm)

    # 1b. bgm_bumper_harvest.wav — hyper upbeat chiptune festival loop (140 BPM, 32 beats = 8 bars)
    bh_bpm = 140.0
    bh_beats = 32
    bh_beat = 60.0 / bh_bpm                 # 0.428571 s/beat
    bh_dur = bh_beats * bh_beat             # 13.714286 s
    n_bh = int(round(SR * bh_dur))          # 302400 samples @ 22050 Hz
    bh = [0.0] * n_bh
    perc_noise = [0.0] * n_bh

    # Bright joyful C-major progression: C - G - Am - F / F - G - Em - Am - F - G - C turnaround
    bh_chords = [
        (0.0,  4.0, [48, 52, 55]),          # C
        (4.0,  4.0, [43, 47, 50]),          # G
        (8.0,  4.0, [45, 48, 52]),          # Am
        (12.0, 4.0, [41, 45, 48]),          # F
        (16.0, 4.0, [41, 45, 48]),          # F
        (20.0, 4.0, [43, 47, 50]),          # G
        (24.0, 2.0, [40, 43, 47]),          # Em
        (26.0, 2.0, [45, 48, 52]),          # Am
        (28.0, 1.5, [41, 45, 48]),          # F
        (29.5, 1.5, [43, 47, 50]),          # G
        (31.0, 1.0, [43, 47, 50, 53]),      # G7 lift -> resolves cleanly into beat 0 C!
    ]

    # (a) Punchy bouncing octave bassline (driving 8th notes) + (b) 16th-note sparkling arpeggios
    for b_start, b_len, chord_midis in bh_chords:
        root_m = chord_midis[0]
        eighth_steps = int(round(b_len * 2))
        for s in range(eighth_steps):
            sb = b_start + s * 0.5
            si = int(round(sb * bh_beat * SR))
            octave_up = 12 if (s % 2 == 1) else 0
            f = note_freq(root_m - 12 + octave_up)
            nd = 0.42 * bh_beat
            nn = int(nd * SR)
            for k in range(nn):
                idx = (si + k) % n_bh
                t = k / SR
                env = env_ad(t, nd, attack=0.004, decay_pow=2.0)
                tone = 0.68 * osc_soft_tri(2.0 * math.pi * f * t) + 0.32 * osc_pulse(2.0 * math.pi * f * t, 0.25)
                bh[idx] += 0.21 * tone * env

        # Sparkling 16th-note arpeggio flourish (chord tones cycling up an octave)
        arp_notes = [m + 12 for m in chord_midis] + [chord_midis[0] + 24]
        sixteenth_steps = int(round(b_len * 4))
        for s in range(sixteenth_steps):
            sb = b_start + s * 0.25
            si = int(round(sb * bh_beat * SR))
            f = note_freq(arp_notes[s % len(arp_notes)])
            nd = 0.24 * bh_beat
            nn = int(nd * SR)
            accent = 1.0 if (s % 4 == 0) else 0.72
            for k in range(nn):
                idx = (si + k) % n_bh
                t = k / SR
                env = env_ad(t, nd, attack=0.003, decay_pow=2.3)
                bh[idx] += 0.085 * accent * osc_pulse(2.0 * math.pi * f * t, 0.125) * env

    # (c) Catchy hyper upbeat chiptune square/pulse lead melody (start_beat, midi, dur_beats)
    bh_melody = [
        # Bar 1 (C): bouncy rising festival hook!
        (0.0, 72, 0.5), (0.5, 76, 0.5), (1.0, 79, 0.75), (1.75, 76, 0.25),
        (2.0, 84, 0.5), (2.5, 81, 0.5), (3.0, 79, 0.5), (3.5, 76, 0.5),
        # Bar 2 (G): energetic response
        (4.0, 74, 0.5), (4.5, 79, 0.5), (5.0, 83, 0.75), (5.75, 79, 0.25),
        (6.0, 81, 0.5), (6.5, 79, 0.5), (7.0, 74, 1.0),
        # Bar 3 (Am): cheerful leaping bounce
        (8.0, 76, 0.5), (8.5, 81, 0.5), (9.0, 84, 0.5), (9.5, 83, 0.5),
        (10.0, 81, 0.5), (10.5, 76, 0.5), (11.0, 79, 0.5), (11.5, 76, 0.5),
        # Bar 4 (F): joyful cadence lift
        (12.0, 77, 0.5), (12.5, 81, 0.5), (13.0, 84, 1.0),
        (14.0, 81, 0.5), (14.5, 79, 0.5), (15.0, 77, 0.5), (15.5, 76, 0.5),
        # Bar 5 (F): soaring bumper chorus!
        (16.0, 77, 0.5), (16.5, 81, 0.5), (17.0, 84, 0.75), (17.75, 86, 0.25),
        (18.0, 88, 0.5), (18.5, 84, 0.5), (19.0, 81, 1.0),
        # Bar 6 (G): sparkly climbing cascade
        (20.0, 79, 0.5), (20.5, 83, 0.5), (21.0, 86, 0.75), (21.75, 84, 0.25),
        (22.0, 83, 0.5), (22.5, 79, 0.5), (23.0, 86, 0.5), (23.5, 83, 0.5),
        # Bar 7 (Em -> Am): playful dance turn
        (24.0, 84, 0.5), (24.5, 79, 0.5), (25.0, 76, 0.5), (25.5, 79, 0.5),
        (26.0, 81, 0.5), (26.5, 84, 0.5), (27.0, 88, 1.0),
        # Bar 8 (F -> G -> G7 turnaround right back to C!)
        (28.0, 89, 0.5), (28.5, 84, 0.5), (29.0, 81, 0.5),
        (29.5, 83, 0.5), (30.0, 86, 0.5), (30.5, 83, 0.5),
        (31.0, 84, 0.25), (31.25, 86, 0.25), (31.5, 88, 0.25), (31.75, 83, 0.25),
    ]
    for b_start, midi, b_len in bh_melody:
        si = int(round(b_start * bh_beat * SR))
        nd = b_len * bh_beat * 0.94
        nn = int(nd * SR)
        f = note_freq(midi)
        f_harm = note_freq(midi - 12)
        for k in range(nn):
            idx = (si + k) % n_bh
            t = k / SR
            vib = 1.0 + (0.004 * math.sin(2.0 * math.pi * 6.5 * t) if b_len >= 0.75 else 0.0)
            env = env_ad(t, nd, attack=0.005, decay_pow=1.55)
            lead = 0.22 * osc_pulse(2.0 * math.pi * f * vib * t, 0.25)
            # Subtle warm lower octave doubling for jubilant chiptune thickness
            sub_lead = 0.055 * osc_soft_tri(2.0 * math.pi * f_harm * t)
            bh[idx] += (lead + sub_lead) * env

    # (d) Crisp light chiptune percussion: soft kick on beats 0/1/2/3 + pickup, hi-hats on off-beats
    kick_beats = [float(b) for b in range(bh_beats)] + [31.5]
    for kb in kick_beats:
        si = int(round(kb * bh_beat * SR))
        kd = 0.11
        kn = int(kd * SR)
        ph = 0.0
        gain = 0.30 if (kb == int(kb)) else 0.20
        for k in range(kn):
            idx = (si + k) % n_bh
            t = k / SR
            freq = 48.0 + 115.0 * ((1.0 - t / kd) ** 3.2)
            ph += 2.0 * math.pi * freq / SR
            bh[idx] += gain * math.sin(ph) * env_ad(t, kd, attack=0.002, decay_pow=2.6)

    # Off-beat hi-hat ticks (0.5, 1.5, ...) + crisp light snare/clap accent on beats 1 and 3
    for b in range(bh_beats):
        hi_si = int(round((b + 0.5) * bh_beat * SR))
        hd = 0.042
        for k in range(int(hd * SR)):
            idx = (hi_si + k) % n_bh
            t = k / SR
            perc_noise[idx] += 0.13 * rng.uniform(-1.0, 1.0) * env_ad(t, hd, attack=0.001, decay_pow=3.2)
        if b % 2 == 1:
            sn_si = int(round(b * bh_beat * SR))
            sd = 0.075
            for k in range(int(sd * SR)):
                idx = (sn_si + k) % n_bh
                t = k / SR
                perc_noise[idx] += 0.16 * rng.uniform(-1.0, 1.0) * env_ad(t, sd, attack=0.002, decay_pow=2.8)

    perc_hp = highpass_1p(perc_noise, 2600.0)
    bh = [s + p for s, p in zip(bh, perc_hp)]

    # Gentle warm low-pass so hyper chiptune sparkles without harshness
    bh = lowpass_1p(bh, 4400.0)

    # 20ms crossfade tail/head for seamless click-free looping
    xf_bh = int(0.02 * SR)
    for i in range(xf_bh):
        t = i / xf_bh
        bh[i] = bh[i] * t + bh[n_bh - xf_bh + i] * (1.0 - t)

    # Peak normalize strictly to 0.42 (<= 0.45, zero clipping)
    bh_peak = max((abs(s) for s in bh), default=1.0)
    bh_target = 0.42
    if bh_peak > 0.0:
        bh = [s * (bh_target / bh_peak) for s in bh]
    write_wav(AUDIO_DIR / "bgm_bumper_harvest.wav", bh)

    # 2. sfx_cast.wav — breezy gentle whoosh
    dur = 0.28
    n = int(SR * dur)
    raw = [rng.uniform(-1.0, 1.0) * math.sin(math.pi * (i / n)) ** 1.3 for i in range(n)]
    cast = lowpass_1p(raw, 1300.0)
    for i in range(n):
        t = i / SR
        f = 260.0 + 360.0 * math.sin(math.pi * (t / dur))
        cast[i] = cast[i] * 0.45 + 0.18 * math.sin(2.0 * math.pi * f * t) * env_ad(t, dur, 0.04, 1.4)
    write_wav(AUDIO_DIR / "sfx_cast.wav", cast)

    # 3. sfx_splash.wav — cozy water plop + droplet
    dur = 0.36
    n = int(SR * dur)
    sp = [rng.uniform(-1.0, 1.0) * env_ad(i / SR, 0.22, 0.005, 3.0) for i in range(n)]
    sp = lowpass_1p(sp, 950.0)
    ph = 0.0
    for i in range(n):
        t = i / SR
        if t < 0.16:
            f = 190.0 + (t / 0.16) * 320.0
            ph += 2.0 * math.pi * f / SR
            sp[i] = sp[i] * 0.45 + 0.36 * math.sin(ph) * env_ad(t, 0.16, 0.004, 2.2)
        else:
            sp[i] *= 0.42
    write_wav(AUDIO_DIR / "sfx_splash.wav", sp)

    # 4. sfx_bite.wav — cheerful urgent double-ping!
    dur = 0.28
    n = int(SR * dur)
    bt = [0.0] * n
    for offset, midi, nd in [(0.0, 79, 0.12), (0.09, 86, 0.18)]:
        si = int(offset * SR)
        f = note_freq(midi)
        for k in range(int(nd * SR)):
            if si + k < n:
                t = k / SR
                bt[si + k] += 0.45 * osc_music_box(2.0 * math.pi * f * t) * env_ad(t, nd, 0.005, 2.0)
    write_wav(AUDIO_DIR / "sfx_bite.wav", bt)

    # 5. sfx_reel_tick.wav — soft wooden click
    dur = 0.06
    n = int(SR * dur)
    rt = [0.42 * osc_soft_tri(2.0 * math.pi * 620.0 * (i / SR)) * env_ad(i / SR, dur, 0.002, 3.5) for i in range(n)]
    write_wav(AUDIO_DIR / "sfx_reel_tick.wav", lowpass_1p(rt, 2400.0))

    # 6. sfx_catch_success.wav — joyful C-E-G-C arpeggio fanfare
    dur = 0.78
    n = int(SR * dur)
    cs = [0.0] * n
    for offset, midi, nd in [(0.0, 72, 0.22), (0.10, 76, 0.24), (0.20, 79, 0.26), (0.30, 84, 0.48)]:
        si = int(offset * SR)
        f = note_freq(midi)
        for k in range(int(nd * SR)):
            if si + k < n:
                t = k / SR
                cs[si + k] += 0.34 * osc_music_box(2.0 * math.pi * f * t) * env_ad(t, nd, 0.008, 1.9)
    write_wav(AUDIO_DIR / "sfx_catch_success.wav", lowpass_1p(cs, 3800.0))

    # 7. sfx_catch_legendary.wav — shimmering golden major-9th celebration
    dur = 1.35
    n = int(SR * dur)
    lg = [0.0] * n
    notes = [(0.0, 60, 0.6), (0.08, 67, 0.6), (0.16, 72, 0.6), (0.24, 76, 0.65),
             (0.32, 79, 0.7), (0.40, 83, 0.75), (0.48, 86, 0.85), (0.56, 84, 0.78)]
    for offset, midi, nd in notes:
        si = int(offset * SR)
        f = note_freq(midi)
        for k in range(int(nd * SR)):
            if si + k < n:
                t = k / SR
                vib = 1.0 + 0.004 * math.sin(2.0 * math.pi * 6.0 * t)
                lg[si + k] += 0.22 * osc_music_box(2.0 * math.pi * f * vib * t) * env_ad(t, nd, 0.01, 1.6)
    write_wav(AUDIO_DIR / "sfx_catch_legendary.wav", lowpass_1p(lg, 4200.0))

    # 8. sfx_escape.wav — gentle descending sigh
    dur = 0.45
    n = int(SR * dur)
    es = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 420.0 * (0.52 ** (t / dur))
        ph += 2.0 * math.pi * f / SR
        es[i] = 0.38 * osc_soft_tri(ph) * env_ad(t, dur, 0.012, 1.8)
    write_wav(AUDIO_DIR / "sfx_escape.wav", lowpass_1p(es, 1600.0))

    # 9. sfx_coin.wav — sparkling coin clink
    dur = 0.25
    n = int(SR * dur)
    cn = [0.0] * n
    for offset, midi, nd in [(0.0, 88, 0.12), (0.065, 95, 0.18)]:
        si = int(offset * SR)
        f = note_freq(midi)
        for k in range(int(nd * SR)):
            if si + k < n:
                t = k / SR
                cn[si + k] += 0.38 * osc_music_box(2.0 * math.pi * f * t) * env_ad(t, nd, 0.003, 2.4)
    write_wav(AUDIO_DIR / "sfx_coin.wav", cn)

    # 10. sfx_level_up.wav — warm uplifting chime chord
    dur = 0.96
    n = int(SR * dur)
    lu = [0.0] * n
    for offset, midi, nd in [(0.0, 65, 0.45), (0.11, 69, 0.45), (0.22, 72, 0.50), (0.33, 77, 0.62), (0.33, 84, 0.62)]:
        si = int(offset * SR)
        f = note_freq(midi)
        for k in range(int(nd * SR)):
            if si + k < n:
                t = k / SR
                lu[si + k] += 0.28 * osc_music_box(2.0 * math.pi * f * t) * env_ad(t, nd, 0.008, 1.7)
    write_wav(AUDIO_DIR / "sfx_level_up.wav", lowpass_1p(lu, 3900.0))

    # 11. sfx_ui_click.wav — warm cozy wood tap
    dur = 0.07
    n = int(SR * dur)
    ui = [0.40 * osc_soft_tri(2.0 * math.pi * (480.0 - 160.0 * (i / n)) * (i / SR)) * env_ad(i / SR, dur, 0.003, 2.8) for i in range(n)]
    write_wav(AUDIO_DIR / "sfx_ui_click.wav", lowpass_1p(ui, 1900.0))


def main() -> None:
    print("Generating TapFish fish sprites (32x32)...")
    generate_all_fish()

    print("Generating TapFish front-facing modular animal avatars & cosmetics (48x48)...")
    generate_all_avatars()

    print("Generating TapFish item icons (24x24)...")
    generate_all_items()

    print("Generating TapFish UI icons & bite sprites...")
    generate_all_ui_icons()

    print("Generating TapFish procedural cozy WAV audio...")
    generate_all_audio()

    print("Generating TapFish v0.6 top-down biomes, avatars & UI sprites...")
    import sys
    tools_dir = str(Path(__file__).resolve().parent)
    if tools_dir not in sys.path:
        sys.path.insert(0, tools_dir)
    import generate_topdown_assets
    generate_topdown_assets.main()

    print("Done! All TapFish assets written under:", ASSETS)


if __name__ == "__main__":
    main()
