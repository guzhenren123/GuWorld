#!/usr/bin/env python3
"""Build and verify the GuWorld Android APK in an isolated staging directory.

Hard-links runtime assets into .tools/android-stage so Godot's --import never
creates .import clutter inside the git working tree.
Defaults to a Release (-O3) arm64-v8a build with ETC2/ASTC VRAM texture
compression for large hand-painted assets.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STAGE_DIR = ROOT / ".tools" / "android-stage"
GODOT_EXE = ROOT / ".tools" / "bin" / "Godot_v4.8-stable_win64_console.exe"
KEYTOOL_EXE = Path(r"C:\Program Files\Java\jdk-17\bin\keytool.exe")
RELEASE_KEYSTORE = Path.home() / ".android" / "guworld-release.keystore"
RELEASE_ALIAS = "guworld"
RELEASE_PASS = "guworld123"

RUNTIME_DIRS = [
    "app",
    "rules",
    "content",
    "adapters",
    "art/pixel",
    "art/mod",
    "art/ui_mcs",
    "audio/bgm",
]
RUNTIME_FILES = [
    "project.godot",
    "export_presets.cfg",
]

VRAM_STD_PREFIXES = (
    "art/mod/vfx/",
    "art/mod/arenas/",
    "art/mod/enemies/",
    "art/mod/props/",
)
VRAM_HQ_PREFIXES = (
    "art/ui_mcs/",
    "art/mod/scenery/",
    "art/mod/hub/",
    "art/mod/arenas/ink/",
    "art/mod/dungeon/",
)
VRAM_HQ_FILES = (
    "art/mod/enemy_battle_atlas.png",
)


def read_version() -> str:
    text = (ROOT / "project.godot").read_text(encoding="utf-8")
    m = re.search(r'config/version="([^"]+)"', text)
    return m.group(1) if m else "0.0.0"


def link_or_copy(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists():
        dst.unlink()
    try:
        os.link(src, dst)
    except OSError:
        shutil.copy2(src, dst)


def vram_profile_for(rel_posix: str) -> tuple[bool, bool] | None:
    """Return (use_vram, high_quality) or None to leave lossless."""
    if not rel_posix.endswith(".png"):
        return None
    if rel_posix in VRAM_HQ_FILES or rel_posix.startswith(VRAM_HQ_PREFIXES):
        return (True, True)
    if rel_posix.startswith(VRAM_STD_PREFIXES):
        return (True, False)
    return None


def write_vram_import_preset(img_path: Path, rel_posix: str, high_quality: bool) -> None:
    import_path = img_path.with_name(img_path.name + ".import")
    hq = "true" if high_quality else "false"
    # Pre-seed import parameters before Godot's --import pass so large painted
    # textures are compressed directly to ETC2/ASTC in hardware memory.
    content = (
        "[remap]\n\n"
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        "[deps]\n\n"
        f'source_file="res://{rel_posix}"\n\n'
        "[params]\n\n"
        "compress/mode=2\n"
        f"compress/high_quality={hq}\n"
        "compress/high_quality_mode=0\n"
        "compress/lossy_quality=0.7\n"
        "compress/uastc_level=0\n"
        "compress/rdo_quality_loss=0.0\n"
        "compress/hdr_compression=1\n"
        "compress/normal_map=0\n"
        "compress/channel_pack=0\n"
        "mipmaps/generate=false\n"
        "mipmaps/limit=-1\n"
        "mipmaps/preserve_alpha_test_coverage=false\n"
        "mipmaps/alpha_test_threshold=0.5\n"
        "roughness/mode=0\n"
        'roughness/src_normal=""\n'
        "process/channel_remap/red=0\n"
        "process/channel_remap/green=1\n"
        "process/channel_remap/blue=2\n"
        "process/channel_remap/alpha=3\n"
        "process/fix_alpha_border=true\n"
        "process/premult_alpha=false\n"
        "process/normal_map_invert_y=false\n"
        "process/hdr_as_srgb=false\n"
        "process/hdr_clamp_exposure=false\n"
        "process/size_limit=0\n"
        "detect_3d/compress_to=1\n"
    )
    import_path.write_text(content, encoding="utf-8")


def ensure_release_keystore() -> Path:
    if RELEASE_KEYSTORE.exists():
        return RELEASE_KEYSTORE
    keytool = KEYTOOL_EXE if KEYTOOL_EXE.exists() else shutil.which("keytool")
    if not keytool:
        raise FileNotFoundError("JDK keytool not found; cannot generate release keystore.")
    RELEASE_KEYSTORE.parent.mkdir(parents=True, exist_ok=True)
    print(f"      Generating local release keystore: {RELEASE_KEYSTORE}")
    proc = subprocess.run(
        [
            str(keytool),
            "-genkeypair",
            "-v",
            "-keystore",
            str(RELEASE_KEYSTORE),
            "-alias",
            RELEASE_ALIAS,
            "-keyalg",
            "RSA",
            "-keysize",
            "2048",
            "-validity",
            "10000",
            "-storepass",
            RELEASE_PASS,
            "-keypass",
            RELEASE_PASS,
            "-dname",
            "CN=GuWorld Local, OU=Dev, O=GuWorld, L=Local, S=Local, C=CN",
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        print(proc.stdout)
        print(proc.stderr, file=sys.stderr)
        raise RuntimeError("Failed to generate release keystore")
    return RELEASE_KEYSTORE


def patch_staged_export_presets(release: bool, universal: bool) -> None:
    cfg_path = STAGE_DIR / "export_presets.cfg"
    text = cfg_path.read_text(encoding="utf-8")
    if universal:
        text = text.replace("architectures/armeabi-v7a=false", "architectures/armeabi-v7a=true")
    else:
        text = text.replace("architectures/armeabi-v7a=true", "architectures/armeabi-v7a=false")

    if release:
        ks = ensure_release_keystore()
        ks_posix = ks.as_posix()
        inject = (
            f'keystore/release="{ks_posix}"\n'
            f'keystore/release_user="{RELEASE_ALIAS}"\n'
            f'keystore/release_password="{RELEASE_PASS}"\n'
        )
        # Keep secrets only inside the disposable staged copy, never in git.
        marker = "[preset.0.options]\n"
        if marker in text:
            text = text.replace(marker, marker + inject, 1)
    cfg_path.write_text(text, encoding="utf-8")


def arena_grounds() -> list[str]:
    arenas = json.loads((ROOT / "content/mod/arenas.json").read_text(encoding="utf-8"))
    return [arena["ground_art"].removeprefix("res://") for arena in arenas]


def prepare_stage(release: bool, universal: bool) -> None:
    print(f"[1/4] Preparing isolated staging directory: {STAGE_DIR}")
    if STAGE_DIR.exists():
        shutil.rmtree(STAGE_DIR)
    STAGE_DIR.mkdir(parents=True, exist_ok=True)

    linked = 0
    vram_seeded = 0
    for rel in RUNTIME_FILES:
        src = ROOT / rel
        if not src.exists():
            raise FileNotFoundError(f"Missing required file: {src}")
        dst = STAGE_DIR / rel
        if rel == "export_presets.cfg":
            # Copy so staged patches never mutate the repository file via hard link.
            shutil.copy2(src, dst)
        else:
            link_or_copy(src, dst)
        linked += 1

    grounds = arena_grounds()
    for rel_dir in RUNTIME_DIRS:
        src_dir = ROOT / rel_dir
        if not src_dir.exists():
            raise FileNotFoundError(f"Missing required directory: {src_dir}")
        for dirpath, _dirnames, filenames in os.walk(src_dir):
            dp = Path(dirpath)
            rel_base = dp.relative_to(ROOT)
            for fn in filenames:
                if fn.endswith(".import") or fn == ".gdignore":
                    continue
                rel_posix = (rel_base / fn).as_posix()
                # Match tools/package.gd and avoid importing unused legacy backgrounds.
                if rel_posix == "art/mod/hub/hub_ground.png":
                    continue
                if rel_base.as_posix() == "art/mod/arenas" and fn.endswith("_ground_art.png") and rel_posix not in grounds:
                    continue
                dst_file = STAGE_DIR / rel_base / fn
                link_or_copy(dp / fn, dst_file)
                linked += 1
                prof = vram_profile_for(rel_posix)
                if prof is not None:
                    write_vram_import_preset(dst_file, rel_posix, high_quality=prof[1])
                    vram_seeded += 1

    # Keep the font notice in the APK even if it is omitted from the checkout.
    notice = Path("art/pixel/font/OFL.txt")
    if not (STAGE_DIR / notice).is_file():
        data = subprocess.check_output(["git", "cat-file", "blob", f"HEAD:{notice.as_posix()}"], cwd=ROOT)
        if not data.strip():
            raise ValueError(f"Empty font notice: {notice}")
        (STAGE_DIR / notice).write_bytes(data)
        linked += 1

    patch_staged_export_presets(release=release, universal=universal)
    print(
        f"      Staged {linked} files ({vram_seeded} textures pre-set for ETC2/ASTC VRAM compression, zero .import in repo)."
    )


def find_apksigner() -> Path | None:
    candidates: list[Path] = []
    appdata = os.environ.get("APPDATA", "")
    local_appdata = os.environ.get("LOCALAPPDATA", "")
    editor_cfg = Path(appdata) / "Godot" / "editor_settings-4.8.tres"
    if editor_cfg.exists():
        txt = editor_cfg.read_text(encoding="utf-8", errors="ignore")
        m = re.search(r'export/android/android_sdk_path\s*=\s*"([^"]+)"', txt)
        if m:
            candidates.append(Path(m.group(1)))
    if os.environ.get("ANDROID_SDK_ROOT"):
        candidates.append(Path(os.environ["ANDROID_SDK_ROOT"]))
    if os.environ.get("ANDROID_HOME"):
        candidates.append(Path(os.environ["ANDROID_HOME"]))
    if local_appdata:
        candidates.append(Path(local_appdata) / "Android" / "Sdk")

    for sdk in candidates:
        bt = sdk / "build-tools"
        if bt.is_dir():
            versions = sorted([p for p in bt.iterdir() if p.is_dir()], reverse=True)
            for v in versions:
                for name in ("apksigner.bat", "apksigner"):
                    tool = v / name
                    if tool.exists():
                        return tool
    return None


def check_toolchain(release: bool) -> Path | None:
    if not GODOT_EXE.exists():
        raise FileNotFoundError(f"Godot console executable not found: {GODOT_EXE}")
    appdata = Path(os.environ.get("APPDATA", ""))
    tpl_dir = appdata / "Godot" / "export_templates" / "4.8.stable"
    tpl_name = "android_release.apk" if release else "android_debug.apk"
    tpl_path = tpl_dir / tpl_name
    if not tpl_path.exists():
        raise FileNotFoundError(f"Missing Godot 4.8 Android export template: {tpl_path}")
    apksigner = find_apksigner()
    if apksigner is None:
        print("WARN: apksigner not found in Android SDK build-tools; signature check will be skipped.")
    else:
        print(f"      Found apksigner: {apksigner}")
    return apksigner


def run_cmd(cmd: list[str], step_label: str) -> None:
    print(f"{step_label}: {' '.join(cmd)}")
    proc = subprocess.run(cmd, cwd=str(ROOT))
    if proc.returncode != 0:
        raise RuntimeError(f"Command failed with exit code {proc.returncode}")


def verify_apk(apk_path: Path, apksigner: Path | None) -> None:
    print(f"[4/4] Verifying APK: {apk_path}")
    if not apk_path.exists() or apk_path.stat().st_size == 0:
        raise RuntimeError(f"APK missing or empty: {apk_path}")
    size_mb = apk_path.stat().st_size / (1024 * 1024)
    print(f"      Size: {size_mb:.2f} MB")

    vram_count = 0
    ctex_bytes = 0
    with zipfile.ZipFile(apk_path, "r") as zf:
        infos = zf.infolist()
        names = {i.filename for i in infos}
        for info in infos:
            if info.filename.endswith(".ctex"):
                ctex_bytes += info.file_size
            elif info.filename.endswith(".png.import"):
                raw = zf.read(info.filename).decode("utf-8", errors="ignore")
                if '"vram_texture": true' in raw:
                    vram_count += 1

    required = [
        "AndroidManifest.xml",
        "classes.dex",
        "lib/arm64-v8a/libgodot_android.so",
        "assets/project.godot|assets/project.binary",
        "assets/app/main.gd|assets/app/main.gdc",
        "assets/app/main.tscn|assets/app/main.tscn.remap",
        "assets/app/touch_controls.gd|assets/app/touch_controls.gdc",
        "assets/content/mod/weapons.json",
        "assets/art/pixel/atlas.json",
        "assets/art/pixel/font/OFL.txt",
        "assets/art/mod/enemy_battle_atlas.json",
        "assets/art/pixel/heroes/profiles.json",
        "assets/art/mod/enemy_battle_atlas.png.import",
        "assets/art/mod/hub/courtyard.png.import",
        *(f"assets/art/mod/scenery/{sheet}.png.import" for sheet in
          ("cover", "south", "north", "journey", "cultivation")),
        "assets/art/mod/fonts/ri_serif_body.otf.import",
        "assets/art/mod/fonts/ri_brush_title.ttf.import",
        "assets/art/ui_mcs/cinnabar_seal.png.import",
        "assets/audio/bgm/qingmao.mp3.import",
    ]
    required.extend(f"assets/{path}.import" for path in arena_grounds())
    adjusted_missing: list[str] = []
    for spec in required:
        options = spec.split("|")
        if not any(opt in names for opt in options):
            adjusted_missing.append(spec)
    if adjusted_missing:
        raise RuntimeError(f"APK missing required entries: {adjusted_missing}")

    imported_count = sum(1 for n in names if n.startswith("assets/.godot/imported/"))
    if imported_count == 0:
        raise RuntimeError("APK contains zero imported assets under assets/.godot/imported/")

    forbidden_prefixes = ("assets/.tools/", "assets/tests/", "assets/art/source/", "assets/docs/")
    leaked = [n for n in names if n.startswith(forbidden_prefixes)]
    if leaked:
        raise RuntimeError(f"APK unexpectedly includes non-runtime files: {leaked[:10]}")

    has_bgm = any("bgm" in n or "qingmao" in n for n in names if n.startswith("assets/"))
    has_shaders = any(n.endswith(".gdshader") for n in names if n.startswith("assets/"))
    archs = sorted({n.split("/")[1] for n in names if n.startswith("lib/") and len(n.split("/")) > 2})
    print(
        f"      Entries: {len(names)} total, {imported_count} imported assets, "
        f"vram_compressed={vram_count}, ctex_raw={ctex_bytes / (1024 * 1024):.2f} MB, "
        f"archs={archs}, bgm={has_bgm}, shaders={has_shaders}"
    )

    if apksigner is not None:
        proc = subprocess.run(
            [str(apksigner), "verify", "--verbose", str(apk_path)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if proc.returncode != 0:
            print(proc.stdout)
            print(proc.stderr, file=sys.stderr)
            raise RuntimeError("apksigner verification failed")
        for line in proc.stdout.splitlines():
            if "Verifies" in line or "Verified using" in line:
                print(f"      {line.strip()}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Export GuWorld Android APK")
    parser.add_argument("--debug", action="store_true", help="Export debug build instead of optimized release build")
    parser.add_argument("--release", action="store_true", help="Export release build (default)")
    parser.add_argument("--universal", action="store_true", help="Include both arm64-v8a and armeabi-v7a")
    parser.add_argument("--output", type=str, default="", help="Custom output APK path")
    args = parser.parse_args()

    release = not args.debug
    version = read_version()
    out_path = Path(args.output) if args.output else (ROOT / "exports" / f"GuWorld-{version}-android.apk")
    if not out_path.is_absolute():
        out_path = (ROOT / out_path).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)

    mode_label = "RELEASE (-O3)" if release else "DEBUG"
    arch_label = "arm64-v8a + armeabi-v7a" if args.universal else "arm64-v8a"
    print(f"Building GuWorld {version} Android APK [{mode_label}, {arch_label}]")

    apksigner = check_toolchain(release)
    prepare_stage(release=release, universal=args.universal)

    run_cmd(
        [str(GODOT_EXE), "--headless", "--path", str(STAGE_DIR), "--import"],
        "[2/4] Importing resources in stage",
    )

    export_flag = "--export-release" if release else "--export-debug"
    run_cmd(
        [str(GODOT_EXE), "--headless", "--path", str(STAGE_DIR), export_flag, "Android", str(out_path)],
        "[3/4] Exporting Android APK",
    )

    verify_apk(out_path, apksigner)
    print(f"SUCCESS: {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
