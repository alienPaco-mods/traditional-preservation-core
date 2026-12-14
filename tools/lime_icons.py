"""The two Slaked Lime icons (mock WIP/TPCore/art/slaked_lime_icons_mock.png; user, session 99: A and X), made from
vanilla's Quicklime heap so the three read as one stuff at three stages: Slaked Lime (Fresh) the heap bright white
(hydrated lime is whiter than quicklime), its dark outline kept; Slaked Lime (Air-Slaked) the heap dull yellow-grey,
a crust cracked across it (turned back to chalk).

Usage: python3 tools/lime_icons.py [game folder]  (also run by build_tileset.py)
"""
import random
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pzart  # noqa: E402

DEFAULT_GAME = Path.home() / ".steam/steam/steamapps/common/ProjectZomboid/projectzomboid"
FRESH = (250, 251, 253)
AIR_SLAKED = (214, 206, 186)
CRACK = (120, 112, 96, 255)


def quicklime(game):
    for pack in ("UI.pack", "UI2.pack"):
        try:
            found = pzart.extract_sprites(game / "media/texturepacks" / pack, {"Item_Quicklime"})
        except SystemExit:
            continue
        if "Item_Quicklime" in found:
            art = found["Item_Quicklime"].convert("RGBA")
            return art.crop(art.getbbox())
    raise SystemExit("vanilla Item_Quicklime not found")


def on32(art):
    canvas = Image.new("RGBA", (32, 32))
    canvas.alpha_composite(art, ((32 - art.width) // 2, (32 - art.height) // 2))
    return canvas


def recolour(base, colour, light_from, spread):
    """base's shading over colour: its lightness, stretched, times colour; the dark outline kept."""
    art = base.copy()
    px = art.load()
    top = max(sum(px[x, y][:3]) / 765 for y in range(art.height) for x in range(art.width) if px[x, y][3] > 128)
    for y in range(art.height):
        for x in range(art.width):
            r, g, b, a = px[x, y]
            if a:
                light = (r + g + b) / 765 / top
                if light < 0.45:
                    continue
                k = light_from + (1 - light_from) * light ** spread
                px[x, y] = (min(int(colour[0] * k), 255), min(int(colour[1] * k), 255), min(int(colour[2] * k), 255), a)
    return art


def fresh_icon(base):
    return on32(recolour(base, FRESH, 0.62, 0.8))


def air_slaked_icon(base):
    art = on32(recolour(base, AIR_SLAKED, 0.5, 0.7))
    px = art.load()
    rng = random.Random(3)
    for x, y in ((9, 16), (16, 13), (21, 18)):
        for _ in range(7):
            if 0 <= x < 32 and 0 <= y < 32 and px[x, y][3]:
                px[x, y] = CRACK
            x += rng.choice((-1, 0, 1))
            y += 1
    return art


def write_icons(textures, game=DEFAULT_GAME):
    base = quicklime(game)
    fresh_icon(base).save(textures / "Item_SlakedLime.png")
    air_slaked_icon(base).save(textures / "Item_AirSlakedLime.png")


if __name__ == "__main__":
    write_icons(Path(__file__).resolve().parent.parent / "42" / "media" / "textures",
                Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_GAME)
