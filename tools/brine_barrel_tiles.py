"""The Brine Barrel's art, for build_tileset.py (TP Core's since 0.1.83; it was Fruits and Vegetables' Kraut Barrel):
the empty barrel, a standing barrel (a kadka, about 50 L) of straight oak staves narrowing to the top with three iron
hoops, in the Salting Tub's wood and iron so the two read as one cooper's work, the tub widening where the barrel
narrows; its weighted overlay, a linen cloth, a round lid board and a flat stone; and its lidded one, the cloth and
board alone. The barrel's shape is here too
(FOOT_X, TOP, INNER, SQUASH, box, line), for a mod's overlay of what shows in an open barrel (Fruits and Vegetables'
shredded cabbage and turnip: its tools/build_tileset.py imports this file). Moved as it was, so every tile comes out
the same. The stave and hoop pieces are pzart's (light_at, stave_edges, hoop_bands).

Usage: imported by build_tileset.py.
"""
import math
import random

from PIL import Image, ImageChops, ImageDraw

import pzart

SS = 4
FACES = ["S", "E"]

FOOT_X, FOOT_Y = pzart.FOOT
HEIGHT, BASE_RX, RIM_RX = 46, 29.0, 25.0
SQUASH = 0.5
TOP = FOOT_Y - HEIGHT
INNER = RIM_RX - 3
STAVES = 8
HOOPS = [(0.08, 3.0), (0.5, 2.4), (0.88, 2.6)]  # height as a fraction of the barrel, half the band's width

# The Salting Tub's colours: deep reddish wood, dark seams, iron with rust patches.
STAVE = (130, 84, 50)
INSIDE_WOOD = (110, 74, 46)
SEAM = (38, 22, 14, 255)
IRON = (70, 71, 75)
IRON_LIT = (104, 105, 110)
RUST = (84, 60, 44)
RUST_CHANCE = 0.07
SHADOW = (0, 0, 0, 110)
FOOT_SHADE = 0.55
WOOD_WEATHER = 0.2
OVERLAY_WEATHER = 0.15
LINEN = (190, 184, 166)
BOARD = (150, 112, 70)
STONE = (128, 126, 120)


def box(cx, cy, rx, ry):
    return [(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS]


def poly(draw, points, colour):
    draw.polygon([(x * SS, y * SS) for x, y in points], fill=colour)


def line(draw, start, end, colour, width):
    draw.line([start[0] * SS, start[1] * SS, end[0] * SS, end[1] * SS], fill=colour, width=max(1, int(width * SS)))


def barrel_point(level, angle, out=0.0):
    """A point on the barrel's side, level being its height as a fraction of the barrel's; out pushes it outward."""
    rx = BASE_RX + (RIM_RX - BASE_RX) * level + out
    return (FOOT_X + rx * math.cos(angle), FOOT_Y - HEIGHT * level + rx * SQUASH * math.sin(angle))


def paint_body(rng):
    """The shadow, the staves darkening to the ground, then three iron hoops."""
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    draw.ellipse(box(FOOT_X + 1, FOOT_Y + 1, BASE_RX + 2, (BASE_RX + 2) * SQUASH), fill=SHADOW)
    levels = [0.0, 1.0]
    edges = pzart.stave_edges(rng, STAVES, 0.8, 1.2)
    for first, second in zip(edges, edges[1:]):
        tone = pzart.light_at((first + second) / 2) * rng.uniform(0.95, 1.05)
        left = [barrel_point(level, first) for level in levels]
        right = [barrel_point(level, second) for level in levels]
        poly(draw, left + right[::-1], pzart.tint(STAVE, tone))
        for _ in range(4):
            across = first + (second - first) * rng.random()
            start = rng.random()
            end = min(1.0, start + rng.uniform(0.1, 0.3))
            line(draw, barrel_point(start, across), barrel_point(end, across), pzart.tint(STAVE, tone * rng.uniform(0.88, 1.05)), 0.4)
        draw.line([(x * SS, y * SS) for x, y in left], fill=SEAM, width=max(1, SS * 3 // 4))
    layer = pzart.darken_down(layer, TOP, FOOT_Y, FOOT_SHADE, SS)
    draw = ImageDraw.Draw(layer)
    for level, half_height in HOOPS:
        for first, second, colour, tone in pzart.hoop_bands(rng, RUST_CHANCE, IRON, RUST):
            low, high = HEIGHT * level - half_height, HEIGHT * level + half_height
            points = []
            for z, angle in ((high, first), (high, second), (low, second), (low, first)):
                x, y = barrel_point(level, angle, 0.7)
                points.append((x, y + HEIGHT * level - z))
            poly(draw, points, pzart.tint(colour, tone))
            line(draw, points[0], points[1], pzart.tint(IRON_LIT, tone), 0.5)
            line(draw, points[2], points[3], pzart.tint(IRON, tone * 0.45), 1)
    return layer


def paint_inside(rng):
    """The rim, then the far wall's staves running down into the dark."""
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    draw.ellipse(box(FOOT_X, TOP, RIM_RX, RIM_RX * SQUASH), fill=pzart.tint(STAVE, 1.1))
    inside = pzart.new_layer(SS)
    idraw = ImageDraw.Draw(inside)
    depth, floor_rx = 22.0, INNER * 0.9

    def ring(cy, radius, angle):
        return (FOOT_X + radius * math.cos(angle), cy + radius * SQUASH * math.sin(angle))

    idraw.ellipse(box(FOOT_X, TOP, INNER, INNER * SQUASH), fill=pzart.tint(INSIDE_WOOD, 0.6))
    edges = pzart.stave_edges(rng, STAVES, 0.85, 1.15, start=math.pi)
    for first, second in zip(edges, edges[1:]):
        tone = pzart.inside_light((first + second) / 2) * rng.uniform(0.95, 1.05)
        poly(idraw, [ring(TOP, INNER, first), ring(TOP, INNER, second), ring(TOP + depth, floor_rx, second), ring(TOP + depth, floor_rx, first)],
             pzart.tint(INSIDE_WOOD, tone))
        line(idraw, ring(TOP, INNER, second), ring(TOP + depth, floor_rx, second), SEAM, 0.6)
    idraw.ellipse(box(FOOT_X, TOP + depth, floor_rx, floor_rx * SQUASH), fill=pzart.tint(INSIDE_WOOD, 0.4))
    mask = Image.new("L", layer.size, 0)
    ImageDraw.Draw(mask).ellipse(box(FOOT_X, TOP, INNER, INNER * SQUASH), fill=255)
    inside.putalpha(ImageChops.multiply(inside.getchannel("A"), mask))
    layer.alpha_composite(inside)
    return layer


def paint_barrel(facing):
    rng = random.Random(3 + FACES.index(facing))
    layer = paint_body(rng)
    layer.alpha_composite(paint_inside(rng))
    return pzart.weather(pzart.shrink(layer), random.Random(11 + FACES.index(facing)), WOOD_WEATHER, streaks=True)


def paint_weighted(seed):
    """Weighed down: a linen cloth over the kraut, a round board on it and a flat stone on the board."""
    rng = random.Random(seed)
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    y = TOP + 2
    draw.ellipse(box(FOOT_X, y, INNER, INNER * SQUASH), fill=pzart.tint(LINEN, 0.92))
    for _ in range(18):
        angle = rng.uniform(0, 2 * math.pi)
        reach = rng.uniform(0.6, 0.95) * INNER
        x, cy = FOOT_X + reach * math.cos(angle), y + reach * SQUASH * math.sin(angle)
        line(draw, (x, cy), (FOOT_X + reach * 0.8 * math.cos(angle), y + reach * 0.8 * SQUASH * math.sin(angle)), pzart.tint(LINEN, 0.75), 0.5)
    board_rx = INNER * 0.78
    draw.ellipse(box(FOOT_X, y - 1.5, board_rx, board_rx * SQUASH), fill=pzart.tint(BOARD, 0.7))
    draw.ellipse(box(FOOT_X, y - 2.5, board_rx, board_rx * SQUASH), fill=pzart.tint(BOARD, 1.0))
    for offset in (-5, 0, 5):
        line(draw, (FOOT_X + offset - board_rx * 0.6, y - 2.5 + offset * SQUASH * 0.2), (FOOT_X + offset + board_rx * 0.6, y - 2.5 + offset * SQUASH * 0.2),
             pzart.tint(BOARD, 0.7), 0.4)
    stone_y = y - 5
    draw.ellipse(box(FOOT_X + 1, stone_y + 2, 9, 4), fill=(0, 0, 0, 70))
    draw.ellipse(box(FOOT_X, stone_y, 9, 5), fill=pzart.tint(STONE, 0.8))
    draw.ellipse(box(FOOT_X - 1, stone_y - 1.2, 7.5, 3.8), fill=pzart.tint(STONE, 1.05))
    return pzart.weather(pzart.shrink(layer), random.Random(seed + 1), OVERLAY_WEATHER)


def paint_lidded(seed):
    """Sealed with the lid alone (a kind whose seal takes no stone, Dairy's brined cheese): the cloth and the board, as
    the weighted overlay paints them, and nothing on the board (mock WIP/TPCore/art/brined_cheese_mock.png)."""
    rng = random.Random(seed)
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    y = TOP + 2
    draw.ellipse(box(FOOT_X, y, INNER, INNER * SQUASH), fill=pzart.tint(LINEN, 0.92))
    for _ in range(18):
        angle = rng.uniform(0, 2 * math.pi)
        reach = rng.uniform(0.6, 0.95) * INNER
        x, cy = FOOT_X + reach * math.cos(angle), y + reach * SQUASH * math.sin(angle)
        line(draw, (x, cy), (FOOT_X + reach * 0.8 * math.cos(angle), y + reach * 0.8 * SQUASH * math.sin(angle)), pzart.tint(LINEN, 0.75), 0.5)
    board_rx = INNER * 0.78
    draw.ellipse(box(FOOT_X, y - 1.5, board_rx, board_rx * SQUASH), fill=pzart.tint(BOARD, 0.7))
    draw.ellipse(box(FOOT_X, y - 2.5, board_rx, board_rx * SQUASH), fill=pzart.tint(BOARD, 1.0))
    for offset in (-5, 0, 5):
        line(draw, (FOOT_X + offset - board_rx * 0.6, y - 2.5 + offset * SQUASH * 0.2), (FOOT_X + offset + board_rx * 0.6, y - 2.5 + offset * SQUASH * 0.2),
             pzart.tint(BOARD, 0.7), 0.4)
    return pzart.weather(pzart.shrink(layer), random.Random(seed + 1), OVERLAY_WEATHER)


def paint_covered(seed):
    """Covered (Cover with a Plank, a kind with cover: Dairy's limed eggs): a round board cut from the plank to the
    barrel's mouth, sitting on the rim, its boards' joints and two cleats across, no cloth (mock
    WIP/TPCore/art/barrel_cover_mock.png, A; user, 2026-12-14)."""
    rng = random.Random(seed)
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    y = TOP + 1
    rx = RIM_RX - 1.5
    draw.ellipse(box(FOOT_X, y + 1.2, rx, rx * SQUASH), fill=pzart.tint(BOARD, 0.55))
    draw.ellipse(box(FOOT_X, y, rx, rx * SQUASH), fill=pzart.tint(BOARD, 1.0))
    for offset in (-12, -6, 0, 6, 12):
        reach = math.sqrt(max(rx * rx - offset * offset, 0)) * 0.95
        joint = pzart.tint(BOARD, 0.62 if offset in (-6, 6) else 0.8)
        line(draw, (FOOT_X - reach, y + offset * SQUASH), (FOOT_X + reach, y + offset * SQUASH), joint, 0.45)
    for _ in range(10):
        gx, gy = rng.uniform(-rx * 0.7, rx * 0.7), rng.uniform(-rx * 0.4, rx * 0.4) * SQUASH
        line(draw, (FOOT_X + gx - 3, y + gy), (FOOT_X + gx + 3, y + gy), pzart.tint(BOARD, 0.85), 0.3)
    for cx in (-8, 8):
        poly(draw, [(FOOT_X + cx - 1.6, y - rx * 0.42 * SQUASH - 1), (FOOT_X + cx + 1.6, y - rx * 0.42 * SQUASH - 1),
                    (FOOT_X + cx + 1.6, y + rx * 0.42 * SQUASH - 1), (FOOT_X + cx - 1.6, y + rx * 0.42 * SQUASH - 1)],
             pzart.tint(BOARD, 0.78))
    return pzart.weather(pzart.shrink(layer), random.Random(seed + 1), OVERLAY_WEATHER)


def barrel_tiles(face):
    """The empty barrel facing face (an index into FACES), its weighted overlay and its lidded one."""
    return paint_barrel(FACES[face]), paint_weighted(41 + face), paint_lidded(41 + face)
