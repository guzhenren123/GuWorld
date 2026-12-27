"""Pack the transparent physique motifs and body marks into runtime atlases."""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "art"
SOURCE = ROOT / "source" / "extreme_physiques"
CELL = 160


def cells(path, columns=2):
    with Image.open(path) as sheet:
        if sheet.mode != "RGBA":
            raise ValueError(f"{path.name} needs an alpha channel")
        for i in range(columns * 2):
            x, y = i % columns, i // columns
            cell = sheet.crop((sheet.width * x // columns, sheet.height * y // 2,
                               sheet.width * (x + 1) // columns, sheet.height * (y + 1) // 2))
            alpha = cell.getchannel("A").point(lambda a: 0 if a < 24 else a)
            box = alpha.getbbox()
            if not box or min(box[0], box[1], cell.width - box[2], cell.height - box[3]) < 3:
                raise ValueError(f"{path.name} cell {i} touches an edge or is empty")
            cell.putalpha(alpha)
            yield cell.crop(box)


atlas = Image.new("RGBA", (CELL * 4, CELL * 2))
for row, sheet in enumerate(("physical.png", "arcane.png")):
    for col, sprite in enumerate(cells(SOURCE / sheet)):
        sprite.thumbnail((CELL - 12, CELL - 12), Image.Resampling.LANCZOS)
        atlas.paste(sprite, (col * CELL + (CELL - sprite.width) // 2,
                             row * CELL + (CELL - sprite.height) // 2))
atlas.save(ROOT / "mod" / "vfx" / "extreme_physique_parts.png", optimize=True)

mark_cell = 80
marks = Image.new("RGBA", (mark_cell * 4, mark_cell * 4))
for row_offset, sheet in ((0, "body_marks_color.png"), (2, "body_marks.png")):
    for i, sprite in enumerate(cells(SOURCE / sheet, 4)):
        sprite.thumbnail((mark_cell - 8, mark_cell - 8), Image.Resampling.LANCZOS)
        marks.paste(sprite, ((i % 4) * mark_cell + (mark_cell - sprite.width) // 2,
                             (i // 4 + row_offset) * mark_cell + (mark_cell - sprite.height) // 2))
marks.save(ROOT / "mod" / "vfx" / "extreme_body_marks.png", optimize=True)
