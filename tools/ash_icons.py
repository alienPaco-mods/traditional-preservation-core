"""The Wood Ash icon (mock WIP/TPCore/art/soap_mock.png; user, session 104: B): a low heap of pale grey ash with
flecks of charcoal through it, a one-pixel outline in a dark of its own grey.

Usage: python3 tools/ash_icons.py  (also run by build_tileset.py)
"""
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pzart  # noqa: E402

ICON, SS = 32, 8
ASH = [(96, 94, 90), (128, 126, 121), (158, 156, 150), (186, 184, 178)]
ASH_EDGE = (62, 60, 58)
CHARCOAL = [(40, 38, 36), (60, 56, 52)]


def ellipse(draw, cx, cy, rx, ry, colour):
    draw.ellipse(((cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS), fill=colour + (255,))


def specks(layer, colours, count, box, size, seed):
    """Small blobs clipped to what is already drawn."""
    grain = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(grain)
    rng = random.Random(seed)
    x0, y0, x1, y1 = box
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        r = rng.uniform(size * 0.6, size * 1.3)
        draw.ellipse(((x - r) * SS, (y - r * 0.8) * SS, (x + r) * SS, (y + r * 0.8) * SS), fill=rng.choice(colours) + (255,))
    clipped = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    clipped.paste(grain, (0, 0), layer.split()[3])
    layer.alpha_composite(clipped)


def outlined(image, colour):
    """A one-pixel outline round the opaque pixels."""
    out = image.copy()
    src, px = image.load(), out.load()
    for y in range(image.height):
        for x in range(image.width):
            if src[x, y][3] >= 128:
                continue
            near = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if any(0 <= nx < image.width and 0 <= ny < image.height and src[nx, ny][3] >= 128 for nx, ny in near):
                px[x, y] = colour + (255,)
    return out


def wood_ash_icon():
    layer = Image.new("RGBA", (ICON * SS, ICON * SS), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx, foot, rx, height = 16, 24, 12.5, 12
    ellipse(draw, cx, foot, rx + 0.5, 4, ASH[0])
    draw.chord(((cx - rx) * SS, (foot - height) * SS, (cx + rx) * SS, (foot + height) * SS), 180, 360, fill=ASH[1] + (255,))
    draw.chord(((cx - rx + 1) * SS, (foot - height + 1) * SS, (cx + rx - 3) * SS, (foot + height - 4) * SS), 180, 360,
               fill=ASH[3] + (255,))
    specks(layer, [ASH[1], ASH[2], ASH[3]], 50, (cx - rx, foot - height, cx + rx, foot + 4), 0.8, 7)
    specks(layer, CHARCOAL, 14, (cx - rx + 2, foot - height + 3, cx + rx - 2, foot + 2), 0.7, 9)
    return outlined(pzart.hard_edges(layer.resize((ICON, ICON), Image.LANCZOS)), ASH_EDGE)


def write_icons(textures):
    wood_ash_icon().save(textures / "Item_WoodAsh.png")


if __name__ == "__main__":
    write_icons(Path(__file__).resolve().parent.parent / "42" / "media" / "textures")
