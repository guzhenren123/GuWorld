"""Pack the battle pickups and their contact shadow into one texture."""

from pathlib import Path

from PIL import Image

ART = Path(__file__).resolve().parents[1] / "art"
CELL = 64
GRADES = ("mixed", "lower", "middle", "higher", "special")


def pack(atlas, index, sprite, ground_aligned=True):
    alpha = sprite.getchannel("A").point(lambda value: 0 if value < 12 else value)
    box = alpha.getbbox()
    if box is None:
        raise ValueError(f"Empty pickup sprite in cell {index}")
    sprite.putalpha(alpha)
    sprite = sprite.crop(box)
    sprite.thumbnail((56, 56), Image.Resampling.LANCZOS)
    x = (index % 4) * CELL + (CELL - sprite.width) // 2
    y = (index // 4) * CELL
    y += 60 - sprite.height if ground_aligned else (CELL - sprite.height) // 2
    atlas.paste(sprite, (x, y))


atlas = Image.new("RGBA", (4 * CELL, 3 * CELL))
with Image.open(ART / "source/pickups/primeval_and_fruit.png") as sheet:
    for index in range(4):
        x, y = index % 2, index // 2
        pack(atlas, index, sheet.crop((sheet.width * x // 2, sheet.height * y // 2,
                                       sheet.width * (x + 1) // 2, sheet.height * (y + 1) // 2)))

for index, grade in enumerate(GRADES, start=4):
    with Image.open(ART / f"mod/ui/rough_{grade}.png") as stone:
        pack(atlas, index, stone)

with Image.open(ART / "source/enemy_shadow.png") as shadow:
    pack(atlas, 9, shadow, ground_aligned=False)

atlas.save(ART / "mod/ui/battle_pickups.png", optimize=True)
