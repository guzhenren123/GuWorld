"""Pack the six authored sprite sheets into the battle atlas."""

import argparse
import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art/source/heroes_ink"
HEROES = ROOT / "art/pixel/heroes"
POSES = ("idle", "run_0", "run_1", "run_2", "run_3", "hurt")
CELL = (240, 240)
BASELINE = 228
PADDING = 6


def divide_strip(name, layout):
    with Image.open(SOURCE / f"{name}.png") as raw:
        if raw.mode != "RGBA":
            raise ValueError(f"{name}: use an RGBA original")
        cols = [0, *layout.get("columns", [round(raw.width / 3), round(raw.width * 2 / 3)]), raw.width]
        rows = [0, layout.get("row", raw.height // 2), raw.height]
        if not (0 < cols[1] < cols[2] < raw.width and 0 < rows[1] < raw.height):
            raise ValueError(f"{name}: invalid cell dividers")
        # Some generated transparent regions contain only a few alpha levels of matte dust.
        alpha = raw.getchannel("A").point(lambda a: 0 if a < 20 else a)
        raw.putalpha(alpha)
        for i, pose in enumerate(POSES):
            col, row = i % 3, i // 3
            cell = raw.crop((cols[col], rows[row], cols[col + 1], rows[row + 1]))
            box = cell.getbbox()
            if not box or min(box[0], box[1], cell.width - box[2], cell.height - box[3]) < 3:
                raise ValueError(f"{name}: the {pose} drawing is missing or touches a cell edge")
            yield cell.crop(box), (cols[col] + box[0], rows[row] + box[1])


def pack_form(name, layout):
    drawings = list(divide_strip(name, layout))
    anchors = layout.get("anchors", [])
    if len(anchors) != len(POSES):
        raise ValueError(f"{name}: record each pose's torso center and sole height in the source sheet")
    figures = []
    for (image, (left, top)), (source_x, source_y) in zip(drawings, anchors):
        pivot = (source_x - left, source_y - top)
        if not 0 < pivot[0] < image.width or abs(pivot[1] - image.height) > 36:
            raise ValueError(f"{name}: anchor lies beyond the torso or sole")
        figures.append((image, pivot))
    # Every pose of a form uses the same scale and a common vertical foot pivot.
    # A wider running stance therefore never shrinks the head or shoulders.
    ratios = []
    for image, (x, y) in figures:
        ratios.extend(((CELL[0] / 2 - PADDING) / max(x, image.width - x),
                       (BASELINE - PADDING) / max(1, y)))
        if image.height > y:
            ratios.append((CELL[1] - BASELINE - PADDING) / (image.height - y))
    scale = min(ratios)
    atlas = Image.new("RGBA", (CELL[0] * 3, CELL[1] * 2))
    regions = {}
    for i, (pose, (image, (x, y))) in enumerate(zip(POSES, figures)):
        left, top = i % 3 * CELL[0], i // 3 * CELL[1]
        size = (round(image.width * scale), round(image.height * scale))
        image = image.resize(size, Image.Resampling.LANCZOS)
        position = (CELL[0] // 2 - round(x * scale), BASELINE - round(y * scale))
        if position[0] < 0 or position[1] < 0 or position[0] + size[0] > CELL[0] or position[1] + size[1] > CELL[1]:
            raise ValueError(f"{name}: packed pose {pose} would overflow its cell")
        atlas.paste(image, (left + position[0], top + position[1]))
        regions[pose] = [left, top, *CELL]
    return atlas, regions


def build(check):
    spec = json.loads((SOURCE / "layout.json").read_text(encoding="utf-8"))
    profiles = json.loads((HEROES / "profiles.json").read_text(encoding="utf-8"))
    active = {form["key"] for hero in profiles.values() for form in hero["forms"]}
    if set(spec) != active:
        raise ValueError("The source layouts must cover every selectable form")
    manifest_path = HEROES / "atlas.json"
    old = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest = {page: regions for page, regions in old.items() if page.endswith("/portraits")}
    outputs = {}
    for key, cfg in sorted(spec.items()):
        name = key.split("/")[-1]
        atlas, cells = pack_form(name, cfg)
        manifest[f"heroes/ink/{name}"] = {f"{key}_{pose}": rect for pose, rect in cells.items()}
        outputs[HEROES / "ink" / f"{name}.png"] = atlas
    if check:
        if old != manifest:
            raise ValueError("Stale atlas manifest")
        for path, atlas in outputs.items():
            with Image.open(path) as image:
                if atlas.size != image.size or atlas.tobytes() != image.convert("RGBA").tobytes():
                    raise ValueError(f"Atlas pixels differ from the source: {path}")
    else:
        (HEROES / "ink").mkdir(exist_ok=True)
        for path, atlas in outputs.items():
            atlas.save(path, optimize=True)
        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{'Verified' if check else 'Packed'} {len(outputs)} forms and {len(outputs) * len(POSES)} anchored poses.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    build(parser.parse_args().check)
