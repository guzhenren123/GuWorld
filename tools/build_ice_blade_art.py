"""Pack ImageGen's ice-blade drawings without drawing new pixels."""

from pathlib import Path
from PIL import Image


ROOT = Path(__file__).resolve().parents[1] / "art"
SOURCE = ROOT / "source" / "ice_blade"


def place_strip(atlas, filename, first_cell, cell_size, step):
    with Image.open(SOURCE / filename) as source:
        if source.mode != "RGBA" or source.width != 3 * source.height:
            raise ValueError(f"{filename} must be a transparent three-cell square strip")
        for i in range(3):
            side = source.height
            cell = source.crop((i * side, 0, (i + 1) * side, side))
            # Remove the faint matte around the generated ice, preserving edge antialiasing.
            alpha = cell.getchannel("A").point(lambda a: max(0, round((a - 28) * 255 / 227)))
            bounds = alpha.getbbox()
            if not bounds or bounds[0] < 3 or bounds[2] > side - 3 or bounds[1] < 3 or bounds[3] > side - 3:
                raise ValueError(f"{filename}, cell {i}: empty, clipped or crossing its neighbor")
            cell.putalpha(alpha)
            cell = cell.crop(bounds)
            cell.thumbnail((cell_size[0] - 8, cell_size[1] - 8), Image.Resampling.LANCZOS)
            atlas.paste(cell, (first_cell[0] + i * step + (cell_size[0] - cell.width) // 2,
                               first_cell[1] + (cell_size[1] - cell.height) // 2))


def main():
    atlas = Image.new("RGBA", (768, 192))
    place_strip(atlas, "blade_poses.png", (0, 0), (256, 96), 256)
    place_strip(atlas, "ice_pieces.png", (0, 96), (96, 96), 96)
    atlas.save(ROOT / "mod" / "vfx" / "ice_blade_animation.png", optimize=True)


if __name__ == "__main__":
    main()
