"""The Salting Tub's art, for build_tileset.py (TP Core's since 0.1.82; it was Fish & Meat's): the empty tub, a wide
coopered bucket of tilted staves with two iron hoops, and its weighted overlay, a round board on the salt held down by
field stones. The bed of salt is here too (salt_layer), for a mod's overlay of what shows in a tub being packed (Fish &
Meat's fish and meat: its tools/build_tileset.py imports this file). Moved as it was, so every tile comes out the
same.

Usage: imported by build_tileset.py, which passes the game's folder for vanilla's Item_Boulder icon.
"""
import math
import random

from PIL import Image, ImageDraw, ImageFilter

import pzart
from pzart import FOOT, TILE_W, TILE_H, light_at, project, shrink, tint

SS = 4

# The tub: a wide coopered bucket of tilted staves with two iron hoops. Radii and heights in pixels.
TUB_BASE_RX, TUB_RIM_RX, TUB_HEIGHT = 27.0, 33.0, 44.0
SQUASH = 0.5
STAVES = 8
HOOPS = [(0.08, 3.2), (0.5, 2.6), (0.85, 2.6)]  # height as a fraction of the tub, half the band's width
# Colours follow vanilla's rain barrels: deep reddish wood and dark seams.
STAVE = (130, 84, 50)
SEAM = (38, 22, 14)
TUB_INSIDE = (110, 74, 46)
TUB_INSIDE_STAVES = 7
TUB_INSIDE_DEPTH = 22.0
TUB_FLOOR_SIZE = 0.78
TUB_FLOOR_LIGHT = 0.62
TUB_INSIDE_SHADE = 0.62
TUB_RIM_LIGHT = 1.1
TUB_FOOT_SHADE = 0.55
IRON = (70, 71, 75)
IRON_LIT = (104, 105, 110)
RUST = (84, 60, 44)
RUST_CHANCE = 0.07  # of a patch starting at each step round a hoop
SALT = (192, 188, 170)
SALT_SHADE = (150, 144, 124)
WOOD_WEATHER = 0.3
SALT_WEATHER = 0.3
BOARD = (98, 68, 44)
BOARD_EDGE = (60, 42, 28)
STONE_BLUR = 1.2  # in the oversized layer, so its edges sit into the art
# Field stones side by side on the board, back to front: x and y in tiles, half width in pixels.
# One overhangs the board's edge, and the big one on the right fills the board for an even press.
STONES = [(-0.02, -0.14, 9.5), (-0.1, 0.09, 10.5), (0.19, 0.03, 13.5)]
TURNED_STONES = [(-0.02, -0.14, 9.5), (-0.07, 0.11, 13.5), (0.24, 0.02, 10.0)]
BOARD_RX, BOARD_DROP = 22.0, 2.0  # the tub's opening is 30 wide
OUTLINE_SHADE, OUTLINE_DEPTH = 0.62, 3
SHADOW = (0, 0, 0, 110)


def new_layer():
    return pzart.new_layer(SS)


def scaled(points):
    return [(x * SS, y * SS) for x, y in points]


def ellipse(draw, cx, cy, rx, ry, fill):
    draw.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], fill=fill)


def ring_point(cy, rx, angle):
    return (FOOT[0] + rx * math.cos(angle), cy + rx * SQUASH * math.sin(angle))


def weather(tile, seed, depth, streaks=False):
    """Mottles a finished tile with dirt and grain, and water stains running down it when streaks is set.
    Vanilla art is hand painted and never flat, so everything goes through this."""
    return pzart.weather(tile, random.Random(seed * 31 + 7), depth, streaks)


def tub_rim_y():
    return FOOT[1] - TUB_HEIGHT


def paint_hoop(draw, rng, level, half_height):
    """A flat iron band round the front of the tub, level being its height as a fraction of the tub's."""
    base_y, rim_y = FOOT[1], tub_rim_y()
    rx = TUB_BASE_RX + (TUB_RIM_RX - TUB_BASE_RX) * level + 0.7
    cy = base_y + (rim_y - base_y) * level
    for first, second, colour, shade in pzart.hoop_bands(rng, RUST_CHANCE, IRON, RUST):
        band = [ring_point(cy - half_height, rx, first), ring_point(cy - half_height, rx, second),
                ring_point(cy + half_height, rx, second), ring_point(cy + half_height, rx, first)]
        draw.polygon(scaled(band), fill=tint(colour, shade))
        draw.line(scaled(band[:2]), fill=tint(IRON_LIT, shade), width=SS // 2 + 1)
        draw.line(scaled(band[2:]), fill=tint(IRON, shade * 0.45), width=SS)


def paint_tub_inside(rng):
    """The far wall's staves running down to the floor, as vanilla's buckets show. The light comes from the
    left, so it lands on the inside of the right-hand wall."""
    layer = new_layer()
    draw = ImageDraw.Draw(layer)
    rim_y = tub_rim_y() + 0.6
    floor_y = rim_y + TUB_INSIDE_DEPTH
    rim_rx = TUB_RIM_RX - 3
    floor_rx = rim_rx * TUB_FLOOR_SIZE
    ellipse(draw, FOOT[0], rim_y, rim_rx, rim_rx * SQUASH, TUB_INSIDE + (255,))

    edges = pzart.stave_edges(rng, TUB_INSIDE_STAVES, 0.8, 1.2, start=math.pi)
    for first, second in zip(edges, edges[1:]):
        shade = pzart.inside_light((first + second) / 2) * rng.uniform(0.95, 1.05)
        quad = [ring_point(rim_y, rim_rx, first), ring_point(rim_y, rim_rx, second),
                ring_point(floor_y, floor_rx, second), ring_point(floor_y, floor_rx, first)]
        draw.polygon(scaled(quad), fill=tint(TUB_INSIDE, shade))
        for _ in range(14):
            t = rng.random()
            top = ring_point(rim_y, rim_rx, first + (second - first) * t)
            bottom = ring_point(floor_y, floor_rx, first + (second - first) * t)
            start, length = rng.random(), rng.uniform(0.2, 0.5)
            line = [(top[0] + (bottom[0] - top[0]) * u, top[1] + (bottom[1] - top[1]) * u) for u in (start, min(1, start + length))]
            draw.line(scaled(line), fill=tint(TUB_INSIDE, shade * rng.uniform(0.82, 1.14)), width=2)
        draw.line(scaled([ring_point(rim_y, rim_rx, second), ring_point(floor_y, floor_rx, second)]), fill=SEAM + (255,), width=SS // 2 + 1)

    ellipse(draw, FOOT[0], floor_y, floor_rx, floor_rx * SQUASH, tint(TUB_INSIDE, TUB_FLOOR_LIGHT))
    return pzart.darken_down(layer, rim_y, floor_y + floor_rx * SQUASH, TUB_INSIDE_SHADE, SS)


def paint_tub(seed):
    layer = new_layer()
    draw = ImageDraw.Draw(layer)
    rng = random.Random(seed)
    base_y, rim_y = FOOT[1], tub_rim_y()

    ellipse(draw, FOOT[0] + 1, base_y + 1, TUB_BASE_RX + 2, (TUB_BASE_RX + 2) * SQUASH, SHADOW)
    ellipse(draw, FOOT[0], rim_y, TUB_RIM_RX, TUB_RIM_RX * SQUASH, tint(STAVE, TUB_RIM_LIGHT))
    layer.alpha_composite(clipped(paint_tub_inside(rng), inside_mask()))

    edges = pzart.stave_edges(rng, STAVES, 0.75, 1.25)
    for first, second in zip(edges, edges[1:]):
        shade = light_at((first + second) / 2) * rng.uniform(0.94, 1.06)
        quad = [ring_point(rim_y, TUB_RIM_RX, first), ring_point(rim_y, TUB_RIM_RX, second),
                ring_point(base_y, TUB_BASE_RX, second), ring_point(base_y, TUB_BASE_RX, first)]
        draw.polygon(scaled(quad), fill=tint(STAVE, shade))
        draw.line(scaled([quad[0], quad[3]]), fill=SEAM + (255,), width=SS)

    layer = pzart.darken_down(layer, rim_y, base_y, TUB_FOOT_SHADE, SS)
    draw = ImageDraw.Draw(layer)
    for level, half_height in HOOPS:
        paint_hoop(draw, rng, level, half_height)
    return weather(shrink(layer), seed, WOOD_WEATHER, streaks=True)


def clipped(art, mask):
    """Keeps only the part of a layer inside mask. Pasting straight onto art would also copy its clear pixels."""
    result = Image.new("RGBA", art.size, (0, 0, 0, 0))
    result.paste(art, (0, 0), mask)
    return result


def inside_mask():
    """The tub's opening, which limits what sits inside it."""
    mask = Image.new("L", (TILE_W * SS, TILE_H * SS), 0)
    rx = TUB_RIM_RX - 3
    ellipse(ImageDraw.Draw(mask), FOOT[0], tub_rim_y() + 0.6, rx, rx * SQUASH, 255)
    return mask


def salt_layer(seed, contents=None):
    """A bed of salt just below the rim. Uncovered, the top layer of what is in it shows through: contents(draw, rng,
    cy) paints it (a mod's: Fish & Meat's fish and meat), cy the salt's middle, with the same random numbers in the
    same order as before it moved here."""
    layer = new_layer()
    draw = ImageDraw.Draw(layer)
    rng = random.Random(seed)
    cy = tub_rim_y() + 4
    ellipse(draw, FOOT[0], cy, TUB_RIM_RX, TUB_RIM_RX * SQUASH, SALT + (255,))
    if contents:
        contents(draw, rng, cy)
    for _ in range(130 if contents else 320):
        angle = rng.uniform(0, math.tau)
        reach = math.sqrt(rng.random()) * TUB_RIM_RX
        x, y = FOOT[0] + reach * math.cos(angle), cy + reach * SQUASH * math.sin(angle)
        ellipse(draw, x, y, 0.8, 0.5, rng.choice([SALT, SALT, SALT_SHADE]) + (255,))

    return clipped(layer, inside_mask())


def paint_stone(layer, rng, boulder, cx, cy, rx):
    """Vanilla's large stone, turned and sized, with its base at (cx, cy)."""
    draw = ImageDraw.Draw(layer)
    ellipse(draw, cx + 1.5, cy + rx * 0.45, rx * 1.05, rx * 0.34, (30, 24, 18, 120))
    stone = soften_outline(boulder).rotate(rng.choice([0, 12, -14, 170, 190]), resample=Image.BICUBIC, expand=True)
    stone = stone.crop(stone.getbbox())
    if rng.random() < 0.5:
        stone = stone.transpose(Image.FLIP_LEFT_RIGHT)
    width = round(rx * 2 * SS)
    stone = stone.resize((width, round(width * stone.height / stone.width * rng.uniform(0.86, 1.0))), Image.BICUBIC)
    stone = stone.filter(ImageFilter.GaussianBlur(STONE_BLUR))
    layer.alpha_composite(stone, (round(cx * SS - stone.width / 2), round(cy * SS - stone.height / 2)))


def paint_weighted(seed, turned, boulder):
    """A round board sunk into the tub on the salt, which shows around it, held down by stones."""
    layer = salt_layer(seed)
    draw = ImageDraw.Draw(layer)
    cy = tub_rim_y() + BOARD_DROP
    rx = BOARD_RX
    ellipse(draw, FOOT[0], cy + 3, rx + 2, (rx + 2) * SQUASH, tint(SALT_SHADE, 0.7))
    ellipse(draw, FOOT[0], cy + 1.8, rx, rx * SQUASH, BOARD_EDGE + (255,))
    ellipse(draw, FOOT[0], cy, rx, rx * SQUASH, BOARD + (255,))

    grain = new_layer()
    grain_draw = ImageDraw.Draw(grain)
    slope = -0.5 if turned else 0.5
    for i in range(-2, 3):
        offset = i * 5.5
        first = (FOOT[0] - 40, cy + offset - 40 * slope)
        second = (FOOT[0] + 40, cy + offset + 40 * slope)
        grain_draw.line(scaled([first, second]), fill=BOARD_EDGE + (255,), width=SS // 2 + 1)
    mask = Image.new("L", layer.size, 0)
    ellipse(ImageDraw.Draw(mask), FOOT[0], cy, rx, rx * SQUASH, 255)
    layer.alpha_composite(clipped(grain, mask))

    rng = random.Random(seed + 40)
    for x, y, rx in TURNED_STONES if turned else STONES:
        px, py = project(y, x, TUB_HEIGHT - BOARD_DROP + 3) if turned else project(x, y, TUB_HEIGHT - BOARD_DROP + 3)
        paint_stone(layer, rng, boulder, px, py, rx)
    return shrink(layer)


def soften_outline(fish):
    """Enlarging a fish thickens its dark outline, so the edge takes the fish's own colour instead."""
    result = fish.copy()
    solid = [fish.getpixel((x, y))[:3] for x in range(fish.width) for y in range(fish.height) if fish.getpixel((x, y))[3] > 200]
    middle = sorted(solid, key=sum)[len(solid) // 2]
    edge = tuple(int(c * OUTLINE_SHADE) for c in middle)
    for (x, y), depth in edge_distances(fish).items():
        pixel = fish.getpixel((x, y))
        if depth <= OUTLINE_DEPTH and sum(pixel[:3]) < sum(edge) * 1.1:
            result.putpixel((x, y), edge + (pixel[3],))
    return result


def edge_distances(image):
    """How many pixels each solid pixel is from the edge of the art."""
    solid = {(x, y) for x in range(image.width) for y in range(image.height) if image.getpixel((x, y))[3] > 200}
    distances, ring, depth = {}, solid, 0
    while ring:
        depth += 1
        inner = {(x, y) for x, y in ring if all(near in ring for near in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))}
        distances.update({pixel: depth for pixel in ring - inner})
        ring = inner
    return distances


def boulder(game):
    """Vanilla's Item_Boulder icon, the stones on the board."""
    return pzart.extract_sprites(game / "media/texturepacks/UI2.pack", {"Item_Boulder"})["Item_Boulder"].convert("RGBA")


def tub_tiles(face_index, face, stone):
    """The empty tub and its weighted overlay for one facing (index 0 S, 1 E), seeded as Fish & Meat seeded them."""
    tub = paint_tub(40 + face_index)
    weighted = weather(shrink(paint_weighted(50 + face_index, face == "E", stone)), 60 + face_index, WOOD_WEATHER)
    return tub, weighted
