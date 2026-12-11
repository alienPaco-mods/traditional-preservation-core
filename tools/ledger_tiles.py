"""The Base Ledger's art, for build_tileset.py (ROADMAP section 12, mock WIP/TPCore/art/base_ledger_mock.png, go
2026-12-11): a plank writing desk in the racks' wood, with a large ledger lying open on it and a plain ballpoint pen
beside it. One tile a face.

Usage: imported by build_tileset.py.
"""
import random

from PIL import ImageDraw

import pzart
from pzart import project

SS = 4
FACES = ["S", "E"]
SEEDS = {"S": 11, "E": 12}

BOARD_LIT = (150, 112, 74)
BOARD_MID = (118, 86, 56)
BOARD_DARK = (78, 56, 36)
PAPER = (232, 222, 196)
PAPER_SHADE = (204, 192, 162)
COVER = (96, 46, 34)
PEN = (44, 66, 128)
PEN_SHADE = (28, 42, 86)
PEN_CAP = (226, 226, 230)
PEN_TIP = (170, 170, 176)

HALF_LENGTH, HALF_DEPTH = 0.42, 0.24   # the top: about 1.1 m by 0.6 m
TOP_Z, TOP_THICK = 58, 4               # a writing height, the top one plank thick
LEG = 0.035                            # half a leg's width, in tiles


def pt(face, along, across, z):
    """along runs the desk's length, across its depth (+ toward the viewer's side the desk faces)."""
    if face == "S":
        return project(along, across, z)
    return project(across, along, z)


def poly(draw, points, fill):
    draw.polygon([(x * SS, y * SS) for x, y in points], fill=fill)


def line(draw, a, b, fill, width):
    draw.line([(a[0] * SS, a[1] * SS), (b[0] * SS, b[1] * SS)], fill=fill, width=max(1, int(width * SS)))


def box(draw, face, a0, a1, c0, c1, z0, z1, top, front, side):
    """A block from along a0..a1, across c0..c1, height z0..z1: its two faces toward the viewer and its top."""
    poly(draw, [pt(face, a0, c1, z0), pt(face, a1, c1, z0), pt(face, a1, c1, z1), pt(face, a0, c1, z1)], front)
    poly(draw, [pt(face, a1, c0, z0), pt(face, a1, c1, z0), pt(face, a1, c1, z1), pt(face, a1, c0, z1)], side)
    poly(draw, [pt(face, a0, c0, z1), pt(face, a1, c0, z1), pt(face, a1, c1, z1), pt(face, a0, c1, z1)], top)


def paint_desk(face, seed):
    """The desk facing face (S or E), floor shadow and all, at 1x."""
    rng = random.Random(seed)
    layer = pzart.new_layer(SS)
    draw = ImageDraw.Draw(layer)
    # The shadow on the floor, then the legs (back ones first), the apron, the top.
    shadow = pzart.new_layer(SS)
    sd = ImageDraw.Draw(shadow)
    poly(sd, [pt(face, -HALF_LENGTH, -HALF_DEPTH, 0), pt(face, HALF_LENGTH, -HALF_DEPTH, 0),
              pt(face, HALF_LENGTH + 0.05, HALF_DEPTH + 0.05, 0), pt(face, -HALF_LENGTH + 0.05, HALF_DEPTH + 0.05, 0)],
         (0, 0, 0, 90))
    legs = [(-1, -1), (1, -1), (-1, 1), (1, 1)]
    for sa, sc in legs:
        a = sa * (HALF_LENGTH - 0.05)
        c = sc * (HALF_DEPTH - 0.05)
        box(draw, face, a - LEG, a + LEG, c - LEG, c + LEG, 0, TOP_Z - TOP_THICK,
            pzart.tint(BOARD_MID, 1.0), pzart.tint(BOARD_MID, 0.92), pzart.tint(BOARD_DARK, 1.0))
    # The apron under the top, front and side, and a stretcher low between the end legs.
    box(draw, face, -HALF_LENGTH + 0.04, HALF_LENGTH - 0.04, HALF_DEPTH - 0.06, HALF_DEPTH - 0.04,
        TOP_Z - TOP_THICK - 9, TOP_Z - TOP_THICK, pzart.tint(BOARD_MID, 1.0), pzart.tint(BOARD_MID, 0.95), pzart.tint(BOARD_DARK, 1.0))
    box(draw, face, HALF_LENGTH - 0.07, HALF_LENGTH - 0.04, -HALF_DEPTH + 0.04, HALF_DEPTH - 0.04,
        TOP_Z - TOP_THICK - 9, TOP_Z - TOP_THICK, pzart.tint(BOARD_MID, 1.0), pzart.tint(BOARD_MID, 0.9), pzart.tint(BOARD_DARK, 1.0))
    box(draw, face, HALF_LENGTH - 0.07, HALF_LENGTH - 0.04, -HALF_DEPTH + 0.06, HALF_DEPTH - 0.06,
        12, 16, pzart.tint(BOARD_MID, 1.0), pzart.tint(BOARD_MID, 0.9), pzart.tint(BOARD_DARK, 1.0))
    # The top: three planks along its length, a shade apart, with the board lines and two nail heads at each end.
    planks = 3
    for i in range(planks):
        c0 = -HALF_DEPTH + i * 2 * HALF_DEPTH / planks
        c1 = c0 + 2 * HALF_DEPTH / planks
        shade = rng.uniform(0.9, 1.08)
        box(draw, face, -HALF_LENGTH, HALF_LENGTH, c0, c1, TOP_Z - TOP_THICK, TOP_Z,
            pzart.tint(BOARD_LIT, shade), pzart.tint(BOARD_MID, shade), pzart.tint(BOARD_DARK, shade))
        line(draw, pt(face, -HALF_LENGTH, c1, TOP_Z), pt(face, HALF_LENGTH, c1, TOP_Z), pzart.tint(BOARD_DARK, 0.9), 0.5)
        for a in (-HALF_LENGTH + 0.04, HALF_LENGTH - 0.04):
            x, y = pt(face, a, (c0 + c1) / 2, TOP_Z)
            draw.ellipse([(x - 0.5) * SS, (y - 0.3) * SS, (x + 0.5) * SS, (y + 0.3) * SS], fill=(60, 60, 64, 255))
    # The ledger: a thick book lying open, its two pages bowed up a little, a red-brown cover showing round them.
    a0, a1, c0, c1 = -0.24, 0.16, -0.15, 0.13
    box(draw, face, a0, a1, c0, c1, TOP_Z, TOP_Z + 3, pzart.tint(COVER, 1.0), pzart.tint(COVER, 0.85), pzart.tint(COVER, 0.7))
    mid = (a0 + a1) / 2
    for left in (True, False):
        p0, p1 = (a0 + 0.015, mid) if left else (mid, a1 - 0.015)
        bow = 2.2
        poly(draw, [pt(face, p0, c0 + 0.015, TOP_Z + 3), pt(face, p1, c0 + 0.015, TOP_Z + 3 + (bow if left else 0)),
                    pt(face, p1, c1 - 0.015, TOP_Z + 3 + (bow if left else 0)), pt(face, p0, c1 - 0.015, TOP_Z + 3)],
             pzart.tint(PAPER if left else PAPER_SHADE, 1.0))
        # Ruled lines of entries, finer than a pixel at 1x: they read as writing.
        for k in range(6):
            c = c0 + 0.04 + k * (c1 - c0 - 0.08) / 5
            line(draw, pt(face, p0 + 0.02, c, TOP_Z + 3.4), pt(face, p1 - 0.03, c, TOP_Z + 3.4),
                 (90, 84, 96, 200), 0.35)
    line(draw, pt(face, mid, c0 + 0.01, TOP_Z + 3.5), pt(face, mid, c1 - 0.01, TOP_Z + 3.5), pzart.tint(COVER, 0.6), 0.6)
    # A plain ballpoint pen lying on the boards beside the book, slanting, its white cap end away from the reader.
    tip_a, tip_c, end_a, end_c = 0.24, 0.1, 0.33, -0.12
    line(draw, pt(face, tip_a, tip_c, TOP_Z + 0.6), pt(face, end_a, end_c, TOP_Z + 0.6), pzart.tint(PEN_SHADE, 1.0), 1.4)
    line(draw, pt(face, tip_a, tip_c, TOP_Z + 1.2), pt(face, end_a, end_c, TOP_Z + 1.2), pzart.tint(PEN, 1.0), 1.0)
    line(draw, pt(face, tip_a, tip_c, TOP_Z + 1.2), pt(face, tip_a + 0.015, tip_c - 0.035, TOP_Z + 1.2), PEN_TIP, 1.0)
    line(draw, pt(face, end_a - 0.025, end_c + 0.06, TOP_Z + 1.3), pt(face, end_a, end_c, TOP_Z + 1.3), PEN_CAP, 1.0)
    desk = pzart.hard_edges(pzart.weather(pzart.shrink(layer), random.Random(seed + 3), 0.22))
    floor = pzart.shrink(shadow)
    floor.alpha_composite(desk)
    return floor


def ledger_tiles(face_index):
    """The desk's tile for a face index (0 S, 1 E)."""
    face = FACES[face_index]
    return paint_desk(face, SEEDS[face])
