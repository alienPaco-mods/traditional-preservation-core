"""The racks' art, for build_tileset.py (TP Core's since 0.1.85; they were Fish & Meat's): the Drying Frame, two
A-shaped ends of long sticks joined by a top and a low rail, and the Hanging Beam and Gantry, two posts and a beam
with iron hooks. The geometry is here too (rail_point, SLOTS, the hooks), for a mod's art of what hangs on them (Fish &
Meat's fish and meat: its tools/build_tileset.py imports this file). Moved as it was, so every tile comes out the same.

Usage: imported by build_tileset.py.
"""
import math
import random

from PIL import Image, ImageDraw

import pzart
from pzart import FOOT, TILE_W, TILE_H, project, shrink, tint

SS = 4
FACES = ["S", "E"]
IRON = (70, 71, 75)
IRON_LIT = (104, 105, 110)
STICK_WEATHER = 0.32
SHADOW = (0, 0, 0, 110)
# How far a hook moves along its beam, to the right on screen, so the fish below looks centred on it.
HOOK_SHIFT = 1.3
# The hooks on each beam: the Hanging Beam's spots, the Gantry's.
MEDIUM_HOOKS, LARGE_HOOKS = 4, 2

# The frame: two A-shaped ends joined by a top and a low rail, with the fish on twine.
FRAME_HALF_LENGTH = 0.44
FRAME_LEG_SPREAD = 0.3
FRAME_TOP_Z = 128
RAILS_Z = [118, 66]
RAIL_SLOTS = [0.14, 0.38, 0.62, 0.86]
SLOTS = [(rail, t) for rail in RAILS_Z for t in RAIL_SLOTS]
# Sticks take their colours from vanilla's butcher hook.
STICK_LIT = (98, 68, 44)
STICK_MID = (74, 50, 33)
STICK_DARK = (44, 30, 20)
STICK_GRAIN = (0.72, 0.84, 0.92, 1.08, 1.2)
END_GRAIN = (186, 146, 116)
STRAW = [(150, 104, 42), (118, 80, 34), (84, 58, 30)]
LEG_RADIUS, BRACE_RADIUS, RAIL_RADIUS = 2.5, 1.8, 2.1
FRAME_BRACE_Z = 34
FRAME_FOOT_SHADE = 0.5
TWINE = (150, 132, 98)
TWINE_DROP = 7

# The beams: heavier timber than the frame, and iron hooks like vanilla's butcher hook.
POST_RADIUS, BEAM_RADIUS = 4.2, 3.4
LARGE_POST_RADIUS, LARGE_BEAM_RADIUS = 5.6, 4.6
MEDIUM_HALF_LENGTH, MEDIUM_BEAM_Z, MEDIUM_HOOK_SIZE, MEDIUM_FISH_SCALE = 0.46, 132, 9, 1.3
LARGE_HALF_LENGTH, LARGE_BEAM_Z, LARGE_HOOK_SIZE, LARGE_FISH_SCALE = 0.46, 160, 17.5, 1.9


def new_layer():
    return pzart.new_layer(SS)


def scaled(points):
    return [(x * SS, y * SS) for x, y in points]


def ellipse(draw, cx, cy, rx, ry, fill):
    draw.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], fill=fill)


def weather(tile, seed, depth, streaks=False):
    """Mottles a finished tile with dirt and grain, and water stains running down it when streaks is set."""
    return pzart.weather(tile, random.Random(seed * 31 + 7), depth, streaks)


def rail_point(face, along, across=0.0, z=0.0):
    """along runs the length of the frame, across its width."""
    if face == "S":
        return project(along, across, z)
    return project(across, along, z)


def paint_stick(draw, rng, start, end, radius, cap=True):
    """A long stick with the butcher hook's colours: round, so lit down one side and dark down the other,
    wandering a little and changing thickness along its length, with pale end grain where it was cut."""
    span = math.dist(start, end)
    ux, uy = (end[0] - start[0]) / span, (end[1] - start[1]) / span
    nx, ny = -uy, ux
    if (abs(uy) > abs(ux) and nx > 0) or (abs(uy) <= abs(ux) and ny > 0):
        nx, ny = -nx, -ny  # points to the lit side
    steps = max(3, int(span / 9))
    nodes = []
    for i in range(steps + 1):
        t = i / steps
        wander = 0.0 if i in (0, steps) else rng.uniform(-0.7, 0.7)
        nodes.append((start[0] + (end[0] - start[0]) * t + nx * wander, start[1] + (end[1] - start[1]) * t + ny * wander, radius * rng.uniform(0.84, 1.12)))

    def edge(offset):
        return [(x + nx * offset * r, y + ny * offset * r) for x, y, r in nodes]

    for near, far, colour in ((1.0, 0.25, STICK_LIT), (0.25, -0.35, STICK_MID), (-0.35, -1.0, STICK_DARK)):
        draw.polygon(scaled(edge(near) + edge(far)[::-1]), fill=colour + (255,))
    for _ in range(int(span * radius * 0.9)):
        t = rng.random()
        run = min(rng.uniform(2, 9) / span, 1 - t)
        across = rng.uniform(-0.9, 0.9) * radius
        first = (start[0] + (end[0] - start[0]) * t + nx * across, start[1] + (end[1] - start[1]) * t + ny * across)
        second = (first[0] + (end[0] - start[0]) * run, first[1] + (end[1] - start[1]) * run)
        draw.line(scaled([first, second]), fill=tint(STICK_MID, rng.choice(STICK_GRAIN)), width=rng.choice((1, 2, 2, 3)))
    if cap:
        ellipse(draw, end[0], end[1], radius * 1.05, radius * 0.75, END_GRAIN + (255,))
        ellipse(draw, end[0], end[1], radius * 0.45, radius * 0.3, tint(END_GRAIN, 0.8))


def paint_lashing(draw, rng, point, radius):
    """Turns of twine round a joint."""
    for i in range(-2, 3):
        y = point[1] + i * 1.1
        draw.line(scaled([(point[0] - radius - 0.8, y + 0.7), (point[0] + radius + 0.8, y - 0.7)]), fill=tint(TWINE, rng.uniform(0.62, 1.0)), width=SS // 2 + 2)


def paint_tuft(draw, rng, foot):
    """Trodden dirt and dry straw where a post goes into the ground."""
    ellipse(draw, foot[0], foot[1] + 0.5, 6.5, 3.2, SHADOW)
    for _ in range(26):
        angle = rng.uniform(0, math.tau)
        reach = rng.uniform(2, 9)
        start = (foot[0] + math.cos(angle) * reach * 0.4, foot[1] + math.sin(angle) * reach * 0.2)
        stop = (foot[0] + math.cos(angle) * reach, foot[1] + math.sin(angle) * reach * 0.5)
        draw.line(scaled([start, stop]), fill=tint(rng.choice(STRAW), rng.uniform(0.7, 1.1)), width=rng.choice((2, 3)))


def paint_frame(face):
    layer = new_layer()
    draw = ImageDraw.Draw(layer)
    rng = random.Random(FACES.index(face) + 70)
    half, spread = FRAME_HALF_LENGTH, FRAME_LEG_SPREAD
    ends = sorted([-half, half], key=lambda along: rail_point(face, along)[1])

    def paint_end(along):
        top = rail_point(face, along, 0.0, FRAME_TOP_Z)
        back, front = rail_point(face, along, -spread), rail_point(face, along, spread)
        brace_at = 1 - FRAME_BRACE_Z / FRAME_TOP_Z
        brace = [rail_point(face, along, -spread * brace_at, FRAME_BRACE_Z), rail_point(face, along, spread * brace_at, FRAME_BRACE_Z)]
        paint_stick(draw, rng, back, top, LEG_RADIUS)
        paint_stick(draw, rng, front, top, LEG_RADIUS)
        paint_stick(draw, rng, brace[0], brace[1], BRACE_RADIUS, cap=False)
        for point in brace:
            paint_lashing(draw, rng, point, BRACE_RADIUS)
        paint_lashing(draw, rng, (top[0], top[1] + 8), LEG_RADIUS)

    paint_end(ends[0])
    for z in RAILS_Z:
        first, second = rail_point(face, -half - 0.05, 0.0, z), rail_point(face, half + 0.05, 0.0, z)
        paint_stick(draw, rng, first, second, RAIL_RADIUS)
        for along in (-half, half):
            paint_lashing(draw, rng, rail_point(face, along, 0.0, z), RAIL_RADIUS)
    paint_end(ends[1])
    layer = pzart.darken_down(layer, FOOT[1] - 74, FOOT[1] + 30, FRAME_FOOT_SHADE, SS)

    ground = new_layer()
    ground_draw = ImageDraw.Draw(ground)
    feet = [rail_point(face, along, across) for along in ends for across in (-spread, spread)]
    for foot in sorted(feet, key=lambda point: point[1]):
        paint_tuft(ground_draw, rng, foot)
    ground.alpha_composite(layer)
    return weather(shrink(ground), FACES.index(face) + 70, STICK_WEATHER, streaks=True)


def hook_tip(point, size):
    """The end of a hook's straight drop, which goes into a fish's tail."""
    return (point[0], point[1] + size * 0.8)


def paint_hook(draw, point, tip):
    x, y = point
    shape = [(x, y), (x, tip)]
    draw.line(scaled(shape), fill=tint(IRON, 0.75), width=int(SS * 1.6))
    draw.line(scaled([(a - 0.5, b) for a, b in shape]), fill=tint(IRON_LIT, 1.05), width=SS // 2 + 1)


def finish_beam(layer, rng, feet, face):
    layer = pzart.darken_down(layer, FOOT[1] - 74, FOOT[1] + 30, FRAME_FOOT_SHADE, SS)
    ground = new_layer()
    ground_draw = ImageDraw.Draw(ground)
    for foot in sorted(feet, key=lambda point: point[1]):
        paint_tuft(ground_draw, rng, foot)
    ground.alpha_composite(layer)
    return weather(shrink(ground), FACES.index(face) + 90, STICK_WEATHER, streaks=True)


def shifted(face, point, scale):
    """Moves a hook along its beam, to the right on screen, so it ends where the fish's body looks centred."""
    shift = HOOK_SHIFT * scale
    return (point[0] + shift, point[1] + shift * (0.5 if face == "S" else -0.5))


def medium_hooks(face):
    half = MEDIUM_HALF_LENGTH
    return [shifted(face, rail_point(face, -half + 2 * half * (hook + 0.5) / MEDIUM_HOOKS, 0.0, MEDIUM_BEAM_Z - BEAM_RADIUS - 2), MEDIUM_FISH_SCALE) for hook in range(MEDIUM_HOOKS)]


def large_hooks(face):
    along = LARGE_HALF_LENGTH / 2
    return sorted((shifted(face, rail_point(face, side * along, 0.0, LARGE_BEAM_Z - LARGE_BEAM_RADIUS - 2), LARGE_FISH_SCALE) for side in (-1, 1)), key=lambda point: point[1])


def paint_beam(face, seed, half, top, post_radius, beam_radius, hooks, hook_size):
    """Two posts and a long beam, with the hooks along it."""
    layer = new_layer()
    draw = ImageDraw.Draw(layer)
    rng = random.Random(FACES.index(face) + seed)
    ends = sorted([-half, half], key=lambda along: rail_point(face, along)[1])
    paint_stick(draw, rng, rail_point(face, ends[0]), rail_point(face, ends[0], 0.0, top + 8), post_radius)
    paint_stick(draw, rng, rail_point(face, -half - 0.06, 0.0, top), rail_point(face, half + 0.06, 0.0, top), beam_radius)
    paint_stick(draw, rng, rail_point(face, ends[1]), rail_point(face, ends[1], 0.0, top + 8), post_radius)
    for point in hooks:
        paint_hook(draw, point, hook_tip(point, hook_size)[1])
    return finish_beam(layer, rng, [rail_point(face, end) for end in ends], face)


def paint_medium_beam(face):
    return paint_beam(face, 90, MEDIUM_HALF_LENGTH, MEDIUM_BEAM_Z, POST_RADIUS, BEAM_RADIUS, medium_hooks(face), MEDIUM_HOOK_SIZE)


def paint_large_beam(face):
    return paint_beam(face, 95, LARGE_HALF_LENGTH, LARGE_BEAM_Z, LARGE_POST_RADIUS, LARGE_BEAM_RADIUS, large_hooks(face), LARGE_HOOK_SIZE)


def rack_tiles(face_index):
    """The three racks' bodies for one facing (index 0 S, 1 E), seeded as Fish & Meat seeded them."""
    face = FACES[face_index]
    return paint_frame(face), paint_medium_beam(face), paint_large_beam(face)
