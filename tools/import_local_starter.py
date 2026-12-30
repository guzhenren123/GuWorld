import argparse
import json
import re
import shutil
from pathlib import Path
from PIL import Image

MOD_ROOT = Path(r"D:\daima\steam\mods-unpacked\Local-Starter")
OUT_CONTENT = Path(r"d:\daima\GuWorld\content\mod")
OUT_ART = Path(r"d:\daima\GuWorld\art\mod")
OUT_ICONS = OUT_ART / "icons"
OUT_SOULS = OUT_ART / "soul_spirits"
OUT_UI = OUT_ART / "ui"
OUT_HUD = OUT_ART / "hud"
OUT_FONTS = OUT_ART / "fonts"
OUT_ARENAS = OUT_ART / "arenas"
OUT_ENEMIES = OUT_ART / "enemies"
OUT_VFX = OUT_ART / "vfx"
ENEMY_STRIPS = OUT_ART.parent / "source" / "enemy_strips"

for d in [OUT_CONTENT, OUT_ART, OUT_ICONS, OUT_SOULS, OUT_UI, OUT_UI / "refinement", OUT_HUD, OUT_FONTS, OUT_ARENAS, OUT_ENEMIES, OUT_VFX]:
    d.mkdir(parents=True, exist_ok=True)
(OUT_ART / ".gdignore").write_text("# Loaded via Image.load_from_file\n", encoding="utf-8")


def res_to_path(res_str: str) -> Path | None:
    prefix = "res://mods-unpacked/Local-Starter/"
    if res_str.startswith(prefix):
        return MOD_ROOT / res_str[len(prefix):]
    return None


def parse_tres(path: Path) -> tuple[dict[str, str], dict[str, str]]:
    text = path.read_text(encoding="utf-8", errors="replace")
    exts: dict[str, str] = {}
    for m in re.finditer(r'\[ext_resource\s+path="([^"]+)"[^\]]*id=(\d+)\]', text):
        exts[m.group(2)] = m.group(1)
    props: dict[str, str] = {}
    in_res = False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("[resource]"):
            in_res = True
            continue
        if in_res and s.startswith("["):
            break
        if in_res and "=" in s:
            k, v = s.split("=", 1)
            props[k.strip()] = v.strip()
    return exts, props


def unquote(s: str) -> str:
    s = s.strip()
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        s = s[1:-1]
    return s.replace("\\n", "\n").replace('\\"', '"')


def parse_num(s: str, default=0.0) -> float:
    try:
        return float(s.strip())
    except Exception:
        return float(default)


def parse_int(s: str, default=0) -> int:
    try:
        return int(float(s.strip()))
    except Exception:
        return default


def parse_ext_ids(raw: str) -> list[str]:
    return re.findall(r'ExtResource\(\s*(\d+)\s*\)', raw)


def resolve_icon(icon_tres_path: Path | None, slug: str) -> str:
    if not icon_tres_path or not icon_tres_path.exists():
        return ""
    if icon_tres_path.suffix.lower() == ".png":
        src_img = Image.open(icon_tres_path).convert("RGBA")
        return _save_icon(src_img, slug)
    exts, props = parse_tres(icon_tres_path)
    if "source_path" in props:
        src = res_to_path(unquote(props["source_path"]))
        if src and src.exists():
            return _save_icon(Image.open(src).convert("RGBA"), slug)
    if "cell" in props:
        cell = parse_int(props["cell"], -1)
        if cell >= 0:
            ten_paths = any(p.endswith("/paths/ten/icon.gd") for p in exts.values())
            sheet_index = min(cell // 12, 2) if ten_paths else cell // 12
            local_cell = cell - sheet_index * 12
            directory = "ten" if ten_paths else "nine"
            sheet_path = MOD_ROOT / f"paths/{directory}/sheet_{sheet_index}.png"
            if sheet_path.exists():
                sheet = Image.open(sheet_path).convert("RGBA")
                x = (local_cell % 4) * 362
                y = (local_cell // 4) * 362
                w, h = 362, 362
                if not ten_paths and cell == 5:
                    x, y, w, h = 352, 362, 380, 362
                elif not ten_paths and cell == 6:
                    x += 10
                    w -= 10
                elif not ten_paths and cell == 28:
                    w += 12
                elif not ten_paths and cell == 29:
                    x += 12
                    w -= 12
                crop = sheet.crop((x, y, min(sheet.width, x + w), min(sheet.height, y + h)))
                return _save_icon(crop, slug)
    for ext_p in exts.values():
        if ext_p.lower().endswith(".png"):
            p = res_to_path(ext_p)
            if p and p.exists():
                return _save_icon(Image.open(p).convert("RGBA"), slug)
    return ""


def _save_icon(img: Image.Image, slug: str) -> str:
    bbox = img.getbbox()
    if bbox:
        img = img.crop(bbox)
    w, h = img.size
    if w <= 0 or h <= 0:
        return ""
    scale = min(60.0 / w, 60.0 / h)
    nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    canvas.paste(resized, ((64 - nw) // 2, (64 - nh) // 2), resized)
    safe = re.sub(r"[^a-zA-Z0-9_\-]", "_", slug)
    out = OUT_ICONS / f"{safe}.png"
    canvas.save(out)
    return f"res://art/mod/icons/{safe}.png"


def extract_effects(effect_paths: list[Path | None]) -> tuple[dict[str, float], list[str]]:
    stats: dict[str, float] = {}
    descs: list[str] = []
    for p in effect_paths:
        if not p or not p.exists():
            continue
        _, props = parse_tres(p)
        k = unquote(props.get("key", "")).strip()
        if k and "value" in props:
            v = parse_num(props["value"], 0.0)
            if v != 0.0:
                stats[k] = stats.get(k, 0.0) + v
        tk = unquote(props.get("text_key", "")).strip()
        if tk and not tk.startswith("EFFECT_") and tk not in descs:
            descs.append(tk)
    return stats, descs


def inline_item_stats(path: Path, effects: str) -> dict[str, float]:
    used = set(re.findall(r"SubResource\(\s*(\d+)\s*\)", effects))
    stats = {}
    sections = re.split(r"(?=^\[)", path.read_text(encoding="utf-8"), flags=re.M)
    for section in sections:
        heading = re.match(r'\[sub_resource .*?id=(\d+)\]', section)
        if not heading or heading[1] not in used:
            continue
        key = re.search(r'^key\s*=\s*"(stat_[a-z_]+)"', section, re.M)
        value = re.search(r"^value\s*=\s*([-+\d.]+)", section, re.M)
        if key and value:
            stats[key[1]] = stats.get(key[1], 0.0) + float(value[1])
    return stats


def load_catalog_maps():
    cat_text = (MOD_ROOT / "systems/gu_master/catalog.gd").read_text(encoding="utf-8")

    def parse_str_map(const_name: str) -> dict[str, str]:
        m = re.search(rf"const\s+{const_name}\s*=\s*\{{(.*?)\n\}}", cat_text, re.S)
        res = {}
        if m:
            for km in re.finditer(r'"([^"]+)"\s*:\s*"([^"]+)"', m.group(1)):
                res[km.group(1)] = km.group(2)
        return res

    def parse_float_map(const_name: str) -> dict[str, float]:
        m = re.search(rf"const\s+{const_name}\s*=\s*\{{(.*?)\n\}}", cat_text, re.S)
        res = {}
        if m:
            for km in re.finditer(r'"([^"]+)"\s*:\s*([0-9.]+)', m.group(1)):
                res[km.group(1)] = float(km.group(2))
        return res

    w_map = parse_str_map("WEAPON_PATH_MAP")
    i_map = parse_str_map("ITEM_PATH_MAP")
    e_weights = parse_float_map("WEAPON_ESSENCE_WEIGHTS")

    for reg in (MOD_ROOT / "paths").glob("*/register.gd"):
        t = reg.read_text(encoding="utf-8", errors="replace")
        pm = re.search(r'"path_id"\s*:\s*"([^"]+)"', t)
        if not pm:
            continue
        pid = pm.group(1)
        for tres in reg.parent.glob("*.tres"):
            _, props = parse_tres(tres)
            if "weapon_id" in props:
                w_map.setdefault(unquote(props["weapon_id"]), pid)
            if "my_id" in props and unquote(props["my_id"]).startswith("item_"):
                i_map.setdefault(unquote(props["my_id"]), pid)
    i_map["item_ri_hidden_stone_gu"] = "shadow"
    return w_map, i_map, e_weights


def parse_scaling(raw: str) -> list[list]:
    res = []
    for m in re.finditer(r'\[\s*"([^"]+)"\s*,\s*([0-9.\-]+)\s*\]', raw):
        res.append([m.group(1), float(m.group(2))])
    return res


def extract_weapons(w_path_map: dict[str, str], e_weights: dict[str, float], only: set[str] | None = None) -> list[dict]:
    families: dict[str, dict] = {}
    candidates = list((MOD_ROOT / "content/weapons").rglob("*.tres")) + list((MOD_ROOT / "paths").rglob("*.tres"))
    for p in candidates:
        exts, props = parse_tres(p)
        if "weapon_id" not in props or "stats" not in props:
            continue
        fam_id = unquote(props["weapon_id"])
        if only is not None and fam_id not in only:
            continue
        my_id = unquote(props.get("my_id", fam_id))
        name = unquote(props.get("name", fam_id))
        tier = parse_int(props.get("tier", "0"), 0)
        value = parse_int(props.get("value", "15"), 15)
        wtype = parse_int(props.get("type", "1"), 1)
        can_loot = props.get("can_be_looted", "true").strip().lower() == "true"

        stat_ids = parse_ext_ids(props.get("stats", ""))
        stat_props: dict[str, str] = {}
        if stat_ids and stat_ids[0] in exts:
            sp = res_to_path(exts[stat_ids[0]])
            if sp and sp.exists():
                _, stat_props = parse_tres(sp)

        eff_paths = [res_to_path(exts[eid]) for eid in parse_ext_ids(props.get("effects", "")) if eid in exts]
        _, descs = extract_effects(eff_paths)

        path_id = w_path_map.get(fam_id, "")
        if not path_id:
            rel = p.relative_to(MOD_ROOT)
            path_id = rel.parts[1] if (rel.parts[0] == "paths" and len(rel.parts) >= 2) else "strength"

        icon_ids = parse_ext_ids(props.get("icon", ""))
        icon_path = ""
        if icon_ids and icon_ids[0] in exts:
            ip = res_to_path(exts[icon_ids[0]])
            if ip:
                icon_path = resolve_icon(ip, f"w_{fam_id}")
        if not icon_path and fam_id == "weapon_ri_water_surge":
            icon_path = resolve_icon(MOD_ROOT / "paths/water/water_gu_v2.png", f"w_{fam_id}")

        tier_data = {
            "id": my_id,
            "tier": tier,
            "value": value,
            "damage": max(1, parse_int(stat_props.get("damage", "8"), 8)),
            "cooldown": max(12, parse_int(stat_props.get("cooldown", "45"), 45)),
            "range": max(70, parse_int(stat_props.get("max_range", "360" if wtype == 1 else "145"), 360 if wtype == 1 else 145)),
            "knockback": parse_num(stat_props.get("knockback", "3"), 3.0),
            "crit_chance": parse_num(stat_props.get("crit_chance", "0.05"), 0.05),
            "crit_damage": parse_num(stat_props.get("crit_damage", "1.5"), 1.5),
            "piercing": parse_int(stat_props.get("piercing", "0"), 0),
            "bounce": parse_int(stat_props.get("bounce", "0"), 0),
            "nb_projectiles": max(1, parse_int(stat_props.get("nb_projectiles", "1"), 1)),
            "spread": parse_num(stat_props.get("projectile_spread", "0.15"), 0.15),
            "projectile_speed": max(450, parse_int(stat_props.get("projectile_speed", "1100"), 1100)),
            "lifesteal": parse_num(stat_props.get("lifesteal", "0.0"), 0.0),
            "scaling": parse_scaling(stat_props.get("scaling_stats", "")),
        }

        if fam_id not in families:
            shop_tag = ""
            if fam_id == "weapon_ri_bone_spear":
                shop_tag = "milk_spring"
            elif fam_id == "weapon_ri_moon_radiance":
                shop_tag = "canon_fusion"
            families[fam_id] = {
                "id": fam_id,
                "name": name,
                "path": path_id,
                "kind": "melee" if wtype == 0 else "ranged",
                "essence_weight": e_weights.get(fam_id, 1.0),
                "description": "\n".join(descs) if descs else f"{name}（{path_id}）",
                "icon": icon_path,
                "can_loot": can_loot and shop_tag == "",
                "shop_tag": shop_tag,
                "tiers": {},
            }
        else:
            if not families[fam_id]["icon"] and icon_path:
                families[fam_id]["icon"] = icon_path
            if descs and len("\n".join(descs)) > len(families[fam_id]["description"]):
                families[fam_id]["description"] = "\n".join(descs)
        families[fam_id]["tiers"][tier] = tier_data

    # Enrich specific missing weapon descriptions from Local-Starter registers
    extra_w_desc = {
        "weapon_ri_bone_spear": "白骨传承攻伐蛊：一转射出细长白骨枪；二转高速自旋钻穿直线敌群。",
        "weapon_ri_myriad_self": "力道终极虚影武器：约每0.25秒召出一道力道虚影，最多同场12道，造成50%武器威能的力道突袭。",
        "weapon_ri_moon_radiance": "合炼二转月道武器（月光蛊+2×小光蛊）：高穿透银白月刃，月道流派核心。",
    }
    # These attacks have local rules the imported weapon records do not know.
    combat_descriptions = {
        "weapon_ri_moon_blade": "月刃直线穿敌，小光蛊增伤两成，同类不叠加。右键连发两刃，蛊意六成时连发三刃。月道心得达 100 时普攻齐发四刃。",
        "weapon_ri_white_boar_gu": "每波近身命中六次，贴身攻伐永久 +1。本局最多 +3，换蛊仍保留。每两击显出兽影，持全力以赴蛊则每击必现。",
        "weapon_ri_ice_blade": "贴身旋扫并减速敌群，右键扩大冰刃范围。集齐狂风蛊、旋踵蛊可领悟冰刃风暴。",
        "weapon_ri_sword_gu": "近身化剑挥斩，远处放出 1~4 柄回剑。右键散手御剑定点弧斩。兼持砺锋蛊、归鞘蛊，每三击施展「万剑归宗」。",
    }

    result = []
    for fam_id in sorted(families.keys()):
        fam = families[fam_id]
        if fam_id in combat_descriptions:
            fam["description"] = combat_descriptions[fam_id]
        elif fam_id in extra_w_desc and "（" in fam["description"] and "：" not in fam["description"]:
            fam["description"] = extra_w_desc[fam_id]
        elif fam_id in extra_w_desc and len(fam["description"]) < 24:
            fam["description"] = extra_w_desc[fam_id]
        tdict = fam["tiers"]
        if not tdict:
            continue
        base_t = tdict[min(tdict.keys())]
        tier_list = []
        for t in range(4):
            if t in tdict:
                tier_list.append(tdict[t])
            else:
                prev = tier_list[-1] if tier_list else base_t
                scaled = dict(prev)
                scaled["tier"] = t
                scaled["id"] = f"{fam_id}_t{t+1}"
                scaled["value"] = int(round(prev["value"] * 1.9))
                scaled["damage"] = int(round(prev["damage"] * 1.45)) + 2
                scaled["cooldown"] = max(16, int(round(prev["cooldown"] * 0.92)))
                tier_list.append(scaled)
        fam["tiers"] = tier_list
        result.append(fam)
    return result


EXTRA_ITEM_DESCS = {
    "item_ri_rib_shield_gu": "白骨山传承：护甲 +5，移速 -4%。",
    "item_ri_flying_bone_shield_gu": "白骨山传承：绕身飞盾环绕守护，闪避 +8%，护甲 +1。",
    "item_ri_arm_bone_wings_gu": "白骨山传承：骨翼振翅，攻速 +10%，移速 +5%。",
    "item_ri_flesh_bone_kinship_gu": "情同骨肉蛊（白骨继承）：与己方同伴/分身真元共振，危急时分摊压力并持续滋养真元。",
    "item_ri_hidden_stone_gu": "石林隐藏奇蛊（击杀玉眼石猴王解锁）：闪避 +8%，影道道痕增幅与隐鳞蛊合炼备选原料。",
    "item_ri_liquor_sour_wine": "酒虫升炼辅材 · 南疆名酿杨梅酸酒（可作四味酒虫合炼药引）。",
    "item_ri_liquor_sweet_wine": "酒虫升炼辅材 · 黄金蜜甜酒（可作四味酒虫合炼药引）。",
    "item_ri_liquor_bitter_wine": "酒虫升炼辅材 · 苦贝醇酒（可作四味酒虫合炼药引）。",
    "item_ri_liquor_spicy_wine": "酒虫升炼辅材 · 烈性白粮辣酒（可作四味酒虫合炼药引）。",
    "item_ri_liquor_seven_spices": "酒虫升炼辅材 · 秘制七香料包（可将四味酒虫升炼为七香酒虫）。",
    "item_ri_liquor_nine_eyes": "酒虫升炼辅材 · 百兽王秘酿九眼酒引（可将七香酒虫升炼为九眼酒虫）。",
    "item_ri_white_jade_gu": "二转防身极品蛊：护甲大幅提升并周期展开白玉护体光环（耗元抵御冲击并提升+12护甲）。",
    "item_ri_strength_qi_gu": "三转力道关键蛊：使力道虚影具象化冲击周围敌群，冷却4秒，耗最大真元5%。",
}


def extract_items(i_path_map: dict[str, str], only: set[str] | None = None) -> list[dict]:
    items: dict[str, dict] = {}
    candidates = list((MOD_ROOT / "content").rglob("*.tres")) + list((MOD_ROOT / "paths").rglob("*.tres"))
    special_tags = {
        "item_ri_hidden_stone_gu": "stone_forest_king",
        "item_ri_rib_shield_gu": "bone_pillar",
        "item_ri_flying_bone_shield_gu": "bone_pillar",
        "item_ri_arm_bone_wings_gu": "bone_pillar",
        "item_ri_flesh_bone_kinship_gu": "bone_kinship",
        "item_ri_white_jade_gu": "canon_fusion",
        "item_ri_hidden_scale_gu": "canon_fusion",
        "item_ri_strength_qi_gu": "canon_fusion",
        "item_ri_liquor_worm_2": "liquor_fusion",
        "item_ri_liquor_worm_3": "liquor_fusion",
        "item_ri_liquor_worm_4": "liquor_fusion",
    }
    shang_waves = {
        "item_ri_self_reliance_gu": 8,
        "item_ri_bitter_strength_gu": 12,
        "item_ri_wind_qi_gu": 14,
    }
    for p in candidates:
        exts, props = parse_tres(p)
        my_id = unquote(props.get("my_id", ""))
        if not my_id.startswith("item_") or "weapon_id" in props:
            continue
        if only is not None and my_id not in only:
            continue
        name = unquote(props.get("name", my_id))
        tier = parse_int(props.get("tier", "0"), 0)
        value = parse_int(props.get("value", "20"), 20)
        max_nb = parse_int(props.get("max_nb", "-1"), -1)
        can_loot = props.get("can_be_looted", "true").strip().lower() == "true"
        eff_paths = [res_to_path(exts[eid]) for eid in parse_ext_ids(props.get("effects", "")) if eid in exts]
        stats, descs = extract_effects(eff_paths)
        if my_id in {"item_ri_sword_sword_coat_gu", "item_ri_sword_edge_guide_gu"}:
            for key, amount in inline_item_stats(p, props.get("effects", "")).items():
                stats[key] = stats.get(key, 0.0) + amount

        path_id = i_path_map.get(my_id, "")
        if not path_id:
            rel = p.relative_to(MOD_ROOT)
            path_id = rel.parts[1] if (rel.parts[0] == "paths" and len(rel.parts) >= 2) else "general"

        icon_ids = parse_ext_ids(props.get("icon", ""))
        icon_path = ""
        if icon_ids and icon_ids[0] in exts:
            ip = res_to_path(exts[icon_ids[0]])
            if ip:
                icon_path = resolve_icon(ip, f"i_{my_id}")
        if not icon_path and my_id == "item_ri_hidden_stone_gu":
            icon_path = resolve_icon(MOD_ROOT / "assets/hidden_stone_gu.png", f"i_{my_id}")

        desc = "\n".join(descs) if descs else EXTRA_ITEM_DESCS.get(my_id, "")
        if my_id in EXTRA_ITEM_DESCS and len(desc) < 12:
            desc = EXTRA_ITEM_DESCS[my_id]

        items[my_id] = {
            "id": my_id,
            "name": name,
            "path": path_id,
            "tier": tier,
            "value": value,
            "max_nb": max_nb,
            "stats": stats,
            "description": desc,
            "icon": icon_path,
            "can_loot": can_loot and my_id not in special_tags,
            "shop_tag": special_tags.get(my_id, ""),
            "shang_wave": shang_waves.get(my_id, 0),
        }
    return [items[k] for k in sorted(items.keys())]


def extract_characters() -> list[dict]:
    profiles_spec = {
        "character_ri_fang_yuan_proto": {
            "awakening_mode": "random",
            "physique": "",
            "physique_name": "开窍资质随战场或随机决定，可自选十绝体",
            "mechanisms": ["cicada", "refinement", "food"],
            "description": "effect_pickup_range\n初入修行按战场开窍或随机取得甲、乙、丙、丁等资质，也可在开窍大典自选十绝体。依一至五转积蓄真元破境，实战催蛊累积流派熟练与道痕。自带「春秋蝉」：致死时回到本波开场，本波所得随之回退，消耗元海上限 20% 的真元，本局气运 -10，可叠加。每波最多一次，每局最多两次。",
            "bio": "初入修行可自选十绝体，自带本命春秋蝉。致死时逆流回到本波开场，每次回溯折损本局 10 点气运。",
        },
        "character_ri_bai_ning_bing": {
            "awakening_mode": "fixed_extreme",
            "physique": "beiming_bingpo",
            "physique_name": "北冥冰魄体（十绝体 · 冰道）",
            "tizhi_path": "ice",
            "mechanisms": ["refinement", "food"],
            "bio": "先天十成北冥冰魄满海，开局获冰道 60 心印与 60 熟练度，真元≥60%每4秒触发寒冰环；需留心空窍压力与潮涌。",
        },
        "character_ri_hei_lou_lan": {
            "awakening_mode": "fixed_extreme",
            "physique": "dali_zhenwu",
            "physique_name": "大力真武体（十绝体 · 力道）",
            "tizhi_path": "strength",
            "mechanisms": ["refinement", "food"],
            "bio": "先天大力真武十绝体，最大生命+6，受击减免15%，十连击发真武冲击波；空窍压力≥50触发4秒霸体真武狂潮。",
        },
    }
    chars = []
    for fname in ["fang_yuan.tres", "bai_ning_bing.tres", "hei_lou_lan.tres"]:
        p = MOD_ROOT / "content/characters" / fname
        exts, props = parse_tres(p)
        cid = unquote(props["my_id"])
        name = unquote(props["name"])
        eff_paths = [res_to_path(exts[eid]) for eid in parse_ext_ids(props.get("effects", "")) if eid in exts]
        stats, descs = extract_effects(eff_paths)
        start_weapons = []
        for eid in parse_ext_ids(props.get("starting_weapons", "")):
            if eid in exts:
                wp = res_to_path(exts[eid])
                if wp and wp.exists():
                    _, wprops = parse_tres(wp)
                    if "weapon_id" in wprops:
                        start_weapons.append(unquote(wprops["weapon_id"]))
        icon_ids = parse_ext_ids(props.get("icon", ""))
        icon_path = ""
        if icon_ids and icon_ids[0] in exts:
            ip = res_to_path(exts[icon_ids[0]])
            if ip:
                icon_path = resolve_icon(ip, f"c_{cid}")
        extra = profiles_spec.get(cid, {})
        chars.append({
            "id": cid,
            "name": name,
            "stats": stats,
            "starting_weapons": start_weapons,
            "icon": icon_path,
            "description": "\n".join(descs) if descs else extra.get("bio", ""),
            **extra,
        })
    return chars


PATH_MILESTONES = {
    "moon": {25: "月相流转：速→暴击→全伤轮替", 50: "满月荡波(1.5x范围波)", 75: "月相攻击第4下射月刃", 100: "满月四向月刃齐发"},
    "strength": {25: "近战攻击命中额外爆发力道震击", 50: "受击减伤并积蓄反震之力", 75: "血量高于半数时近战伤害与击退强化", 100: "每次普攻附带破甲拳罡"},
    "sword": {25: "飞剑连携暴击附加剑气穿透", 50: "移动间歇蓄积剑势", 75: "高攻速下触发多道飞剑齐射", 100: "剑道宗师：穿透与暴伤大幅跃升"},
    "flame": {25: "炽炎灼烧延续并扩散余烬", 50: "击杀燃尽之敌触发爆炎波", 75: "火势叠加提高元素伤害", 100: "周身常驻赤炎焦土灼烧"},
    "ice": {25: "寒霜减速敌人并降低攻频", 50: "受击周围扩散霜冻护环", 75: "对冻伤目标伤害提升", 100: "冰封爆裂造成冰道范围真伤"},
    "lightning": {25: "攻击几率连锁跳跃电弧", 50: "移动充能引动落雷", 75: "高暴击时触发麻痹雷域", 100: "天雷洗礼连击不绝"},
    "poison": {25: "中毒敌怪移速下降且持续叠层", 50: "毒发身亡溅射毒雾", 75: "多层毒伤按最大生命比例侵蚀", 100: "万毒噬心：剧毒每秒双倍跳伤"},
    "soul": {25: "摄魂印记延长并加深魂伤", 50: "杀敌小概率凝聚魂火", 75: "魂体抵御部分魂伤反噬", 100: "魂海共鸣大幅增强魂召唤物"},
    "water": {25: "水浪飞弹溅射柔缓敌群", 50: "真元充盈时提升生命再生", 75: "水盾减免远程弹幕冲击", 100: "江潮怒涛周期击退周身敌群"},
    "earth": {25: "驻足或受击凝聚厚土护盾", 50: "护甲按比例转化为近战底伤", 75: "周期震碎地面减速周围敌人", 100: "不动如山：高额减伤并反震近敌"},
    "blood": {25: "攻击触发流血并微幅吸血", 50: "低血量越战越勇(+全伤/+吸血)", 75: "血刃暴击引发血月新星", 100: "血海滔天：击杀回复生命与真元"},
    "formation": {25: "周身阵纹光环护体", 50: "多样流派×3%全伤(最高+18%)，2.5秒近身震退", 75: "每4秒设阵域持续2秒：减速+工程伤害", 100: "阵域每0.75秒额外降下金色阵雷"},
    "time": {25: "周期宙道加速(+15%攻速/+15%移速)", 50: "杀招与流派技能冷却速度 +12%", 75: "每5秒展开光阴滞环按最大生命2.5%侵蚀", 100: "生命跌破30%全场敌怪时滞暴缓"},
    "space": {25: "射程与弹道穿透增强", 50: "命中>220距离外敌人附带18%宇道穿刺", 75: "每10秒与闪避触发瞬步震退(+15%移速/+10%闪避)", 100: "25%概率空间折跃连锁打击邻近敌人"},
    "luck": {25: "每15幸运+2%暴击(最高+12%)", 50: "击杀有12%额外掉材料(上限20+波次)", 75: "暴击25%概率触发额外幸运真伤", 100: "定期获幸运护盾，破盾获12材料"},
    "rule": {25: "直接命中每第5击附带35%律道裁决", 50: "对>75%血量敌人首击附20%重判", 75: "抵消50%负面临时属性，重击过半血可回血", 100: "每第10次直接命中重演80%全额打击"},
    "human": {25: "生命<60%触发人定胜天(+15%全伤/+12%攻速)", 50: "收获与最大生命稳步成长", 75: "受击2秒获+8%吸血并反震周围敌群", 100: "生命<35%每0.5秒回血并+18%暴击/+12%闪避"},
    "enslavement": {25: "召唤1名青铜奴道战仆协同扑杀", 50: "有友军时+5护甲，受击回血12%", 75: "奴道战仆增至3名，友军命中10%回1血", 100: "每10秒狂暴化，友军数量额外+3%全伤(最高+30%)"},
    "refinement": {25: "炼蛊材料每波补给增加", 50: "炼蛊获炼道心印+3，铭刻/参悟费用8折", 75: "拆解武器额外多1核心材料，炼蛊底率+5%", 100: "铭刻/参悟费用65折，极品与异变率大幅跃升"},
    "wisdom": {25: "炼蛊可提前预览下一道异象", 50: "升级爆智道波震伤敌并得材料", 75: "暴击加速冷却，技能与流派冷却速度 +15%", 100: "每4秒标记最高血敌，命中额外+25%真实伤害"},
    "transformation": {25: "最高减免20点跨道冲突(心印25)", 50: "最高减免40点跨道冲突(心印50)", 75: "每6秒轮换熊/豹/雕三态(+8甲/+15攻速/+10闪)", 100: "三态常驻同开且45%最高输出属性互通共鸣"},
    "bone": {25: "每15杀获2层骨盾护体", 50: "骨盾消耗时向六方发射穿透骨刺", 75: "每5秒向正反两向发射远距骨枪", 100: "骨盾翻倍为4层并常驻+10%暴击/+3%吸血"},
    "wood": {25: "自然草木再生加快", 50: "每5秒扩散木道毒缓波(减速20%+治疗转化伤害)", 75: "拾取果子/回血叠加+2%全伤(最高+24%)", 100: "每秒稳定回1血，受致命重击自动回35%伤并+6甲"},
    "metal": {25: "近战受击向攻击者发射金道反击射线", 50: "对精英与首领额外造成18%金道破甲伤", 75: "站定0.8秒进入锻金态(+6护甲/+6%暴击)", 100: "全攻击额外+25%金道伤害，受击回血"},
    "shadow": {25: "每4.5秒身后留影诱敌并射影线减速", 50: "对受减速或背对之敌额外+20%影击", 75: "闪避突刺最近敌并击杀诱饵旁敌群触发影袭", 100: "开场及每18秒获1层影盾(破盾反震)"},
    "food": {25: "拾取果子25%额外获2材料", 50: "炼酒额外累计食道道痕", 75: "每击杀40敌额外获食道道痕(每波上限+4)", 100: "满血拾取果子直接永久+1最大生命"},
    "qi": {25: "每4秒释放大气波击退周围敌人", 50: "常驻+12护甲气墙，受击触发气浪推散", 75: "气浪命中敌怪每名+2%攻速持续3秒(最高20%)", 100: "气浪扩大至215并直接震散范围内敌方弹幕"},
    "wind": {25: "持续移动0.4秒后+10%攻速", 50: "闪避释放风压圈击退敌群并造成移速伤害", 75: "每10移速额外+4%全伤(上限+28%)", 100: "移动每1.1秒自动向最近敌挥斩4穿风刃"},
    "light": {25: "每5秒闪耀光波致盲减速敌群", 50: "对灼烧或减速目标额外造成15%光伤", 75: "光波范围扩至240并带高额元素伤害", 100: "周期缩减至3.5秒且每波至多回10次生命"},
    "dark": {25: "对<40%血量残敌额外造成22%暗蚀斩杀伤", 50: "暗道技能范围与穿透深化", 75: "每6次击杀蓄满致命暗蚀(下击附损失血量12%真伤)", 100: "开局6秒与闪避后进入暗影帷幕(+40%暴击/+15%闪避)"},
    "sound": {25: "每第8次命中释放音波击伤敌群", 50: "音波沿途穿透3名敌人并施加重度减速", 75: "音波触发3秒战歌(+12%全伤/+8%移速)", 100: "每3道音波化作285全向震耳声浪"},
    "star": {25: "每3.5秒降下星芒光柱打击380内敌人", 50: "星芒标记目标4秒，受击额外+12星伤", 75: "星柱一次劈3目标，击杀标星敌缩短星落冷却", 100: "每9秒对敌群最密处轰下毁灭坠星大爆炸"},
    "cloud": {25: "移动每3秒留下持续3.5秒的缓速云域", 50: "+4护甲，闪避或受击按比例温和回血", 75: "3秒不受伤获得轻云加成(+15%移速/+12%全伤)", 100: "受>25%血重击清散周围弹幕并深缓敌群"},
    "dream": {25: "每4秒使2名近敌入梦(减速50%+1.5秒)", 50: "梦境滞留效果延伸至高危敌怪", 75: "对入梦或定身目标额外+18%梦道伤", 100: "每9秒展开梦幻大域清弹定身并终局爆伤"},
    "blade": {25: "命中/击杀叠加刀势(每层+1近战/+2%攻速，上限10层)", 50: "暴击额外+25%刀伤并标记精英增伤12%", 75: "每第6击向前扇形斩出重型刀罡", 100: "刀势上限升至18层，满层暴击或斩杀爆圆环刀阵"},
    "phantom": {25: "每8秒进入2秒虚化相位(+15%闪避/+12%移速)", 50: "虚化期间一切攻击额外+20%虚道伤", 75: "虚化穿过敌人直接引发85半径相位震爆", 100: "退相或低血几率获得虚幻替身护盾"},
    "theft": {25: "暴击击杀或打精英12%偷取金材料", 50: "偷取效率与范围提高", 75: "每4秒盗取近敌移速并永久+4%全伤(每波最多+24%)", 100: "高额偷盗反哺商店与战利产出"},
    "heaven": {25: "小幅统御天地异象抗性", 50: "自动削减10%全局多道冲突衰减", 75: "提升各类天地法则事件收益", 100: "削减22%全局跨道冲突，成就多道无碍根基"},
}


def extract_paths() -> dict:
    loc_text = (MOD_ROOT / "systems/fang_yuan_localization.gd").read_text(encoding="utf-8")
    m = re.search(r"const\s+PATH_NAMES\s*=\s*\{(.*?)\n\}", loc_text, re.S)
    names = {}
    if m:
        for km in re.finditer(r'"([^"]+)"\s*:\s*"([^"]+)"', m.group(1)):
            names[km.group(1)] = km.group(2)

    cat_text = (MOD_ROOT / "systems/gu_master/path_catalog.gd").read_text(encoding="utf-8")
    gm = re.search(r"const\s+PATH_GROUPS\s*=\s*\{(.*?)\n\}", cat_text, re.S)
    groups = {}
    if gm:
        for line in gm.group(1).splitlines():
            lm = re.match(r'\s*"([^"]+)"\s*:\s*\[(.*?)\]', line)
            if lm:
                groups[lm.group(1)] = re.findall(r'"([^"]+)"', lm.group(2))

    path_bonuses = {
        "moon": {"stat_elemental_damage": 2, "stat_attack_speed": 6, "color": "#7af9e0"},
        "strength": {"stat_melee_damage": 2, "stat_max_hp": 4, "color": "#ff9e68"},
        "sword": {"stat_attack_speed": 8, "stat_crit_chance": 4, "color": "#d6ecff"},
        "flame": {"stat_elemental_damage": 3, "stat_percent_damage": 5, "color": "#ff6a45"},
        "ice": {"stat_elemental_damage": 2, "stat_armor": 1, "color": "#79d8ff"},
        "lightning": {"stat_attack_speed": 9, "stat_crit_chance": 3, "color": "#ffe169"},
        "poison": {"stat_elemental_damage": 2, "stat_hp_regeneration": 1, "color": "#7ae582"},
        "soul": {"stat_max_hp": 4, "stat_lifesteal": 2, "color": "#c792ea"},
        "water": {"stat_hp_regeneration": 2, "stat_speed": 4, "color": "#5cc8ff"},
        "earth": {"stat_armor": 2, "stat_max_hp": 5, "color": "#d8a86b"},
        "blood": {"stat_lifesteal": 3, "stat_percent_damage": 6, "color": "#e84a5f"},
        "formation": {"stat_engineering": 3, "stat_armor": 1, "color": "#9be8d8"},
        "time": {"stat_attack_speed": 10, "stat_dodge": 4, "color": "#b4e7ff"},
        "space": {"stat_range": 25, "stat_dodge": 4, "color": "#a8b5ff"},
        "luck": {"stat_luck": 12, "stat_crit_chance": 4, "color": "#ffe680"},
        "rule": {"stat_percent_damage": 6, "stat_armor": 1, "color": "#e5d4ff"},
        "human": {"stat_max_hp": 5, "stat_harvesting": 6, "color": "#ffd29d"},
        "enslavement": {"stat_engineering": 3, "stat_max_hp": 3, "color": "#b99eff"},
        "refinement": {"stat_harvesting": 8, "stat_luck": 8, "color": "#f4b961"},
        "wisdom": {"stat_elemental_damage": 3, "stat_range": 15, "color": "#9bd4ff"},
        "transformation": {"stat_melee_damage": 2, "stat_armor": 1, "color": "#f28f6b"},
        "bone": {"stat_armor": 2, "stat_melee_damage": 2, "color": "#e4e0d5"},
        "wood": {"stat_hp_regeneration": 2, "stat_max_hp": 4, "color": "#7fd47c"},
        "metal": {"stat_armor": 2, "stat_ranged_damage": 2, "color": "#d4dce6"},
        "shadow": {"stat_dodge": 5, "stat_crit_chance": 4, "color": "#9388c7"},
        "food": {"stat_max_hp": 5, "stat_hp_regeneration": 2, "color": "#f7c873"},
        "qi": {"stat_armor": 2, "stat_attack_speed": 6, "color": "#c8f0ff"},
        "wind": {"stat_speed": 6, "stat_attack_speed": 6, "color": "#7df7d4"},
        "light": {"stat_elemental_damage": 2, "stat_speed": 4, "color": "#fff5aa"},
        "dark": {"stat_crit_chance": 5, "stat_dodge": 4, "color": "#9162d6"},
        "sound": {"stat_percent_damage": 5, "stat_speed": 4, "color": "#89e391"},
        "star": {"stat_elemental_damage": 3, "stat_range": 20, "color": "#8cbfff"},
        "cloud": {"stat_dodge": 4, "stat_hp_regeneration": 2, "color": "#beeae5"},
        "dream": {"stat_elemental_damage": 2, "stat_dodge": 5, "color": "#c98bf7"},
        "blade": {"stat_melee_damage": 3, "stat_crit_chance": 4, "color": "#ff6678"},
        "phantom": {"stat_dodge": 6, "stat_speed": 5, "color": "#9bc2ff"},
        "theft": {"stat_harvesting": 10, "stat_speed": 4, "color": "#7de087"},
        "heaven": {"stat_luck": 10, "stat_armor": 2, "color": "#ffe8a3"},
    }
    return {
        "names": names,
        "groups": groups,
        "group_names": {
            "combat_weapons": "兵伐攻杀",
            "supreme_laws": "天地法则",
            "nature_mystic": "五行幽微",
            "craft_command": "御道百艺",
        },
        "synergy": path_bonuses,
        "milestones": PATH_MILESTONES,
    }


def extract_physiques() -> dict:
    bodies = [
        {
            "key": "beiming_bingpo", "legacy_id": 1, "path": "ice", "secondary_path": "",
            "name": "北冥冰魄体", "starting_marks": {"ice": 60}, "starting_proficiency": {"ice": 60.0},
            "stat_bonuses": {}, "pressure_rate_mult": 1.0, "artificial": False,
            "desc": "冰道绝体：真元≥60%每4秒扩散极寒冰环减速并伤敌；压力≥50触发「北冥冰潮」扩域冻结并泄压-15。"
        },
        {
            "key": "dali_zhenwu", "legacy_id": 3, "path": "strength", "secondary_path": "",
            "name": "大力真武体", "starting_marks": {"strength": 60}, "starting_proficiency": {"strength": 60.0},
            "stat_bonuses": {"stat_max_hp": 6}, "pressure_rate_mult": 1.0, "artificial": False,
            "desc": "力道绝体：最大生命+6，受击减免15%，攻击叠10层「真武劲」爆发冲击波；压力≥50触发4秒霸体狂攻并泄压-15。"
        },
        {
            "key": "yanhuang_leize", "legacy_id": 0, "path": "flame", "secondary_path": "lightning",
            "name": "炎煌雷泽体", "starting_marks": {"flame": 45, "lightning": 25}, "starting_proficiency": {"flame": 60.0, "lightning": 35.0},
            "stat_bonuses": {}, "pressure_rate_mult": 1.0, "artificial": False, "adaptation": True,
            "desc": "炎雷双道绝体（炎/雷互斥减免50%，游戏改编）：周期降下炎雷交轰并减免25%弹幕伤害；压力≥50连降三道炎雷柱并泄压-15。"
        },
        {
            "key": "xiaoyao_zhixin", "legacy_id": 0, "path": "wisdom", "secondary_path": "",
            "name": "逍遥智心体", "starting_marks": {"wisdom": 60}, "starting_proficiency": {"wisdom": 60.0},
            "stat_bonuses": {"stat_crit_chance": 6}, "pressure_rate_mult": 1.0, "artificial": False,
            "desc": "智道绝体：暴击+6%，杀招与流派冷却流速+15%，商店免费刷新+1且参悟7折；压力≥50标记3名高血敌增伤回元并泄压-15。"
        },
        {
            "key": "wanjin_miaohua", "legacy_id": 0, "path": "water", "secondary_path": "metal",
            "name": "万金妙华体", "starting_marks": {"water": 40, "metal": 20}, "starting_proficiency": {"water": 50.0, "metal": 30.0},
            "stat_bonuses": {"stat_harvesting": 10}, "pressure_rate_mult": 1.0, "artificial": False,
            "desc": "水金共修，全局化解20%跨道冲突；战斗积财(15命中或8杀+2材料)，商店生息，妙华金潮+18%全伤并泄压-15。"
        },
        {
            "key": "tairi_yangmang", "legacy_id": 0, "path": "light", "secondary_path": "space",
            "name": "太日阳莽体", "starting_marks": {"light": 45, "space": 25}, "starting_proficiency": {"light": 60.0, "space": 35.0},
            "stat_bonuses": {"stat_range": 45}, "pressure_rate_mult": 1.0, "artificial": False, "adaptation": True,
            "desc": "光宇双道（游戏改编）：+45射程，日环清弹减速，远击(>200)附20%光伤；压力≥50太日耀界大范围清弹泄压-15。"
        },
        {
            "key": "guyue_yinhuang", "legacy_id": 0, "path": "dark", "secondary_path": "time",
            "name": "古月阴荒体", "starting_marks": {"dark": 45, "time": 25}, "starting_proficiency": {"dark": 60.0, "time": 35.0},
            "stat_bonuses": {"stat_crit_chance": 8}, "pressure_rate_mult": 1.0, "artificial": False, "adaptation": True,
            "desc": "暗宙双道（游戏改编）：+8%暴击，阴时波减速，残血(<45%)追击附暗伤并回8真元；压力≥50古月阴蚀对<35%血敌双倍真伤斩杀。"
        },
        {
            "key": "chunmeng_qiuzhen", "legacy_id": 0, "path": "dream", "secondary_path": "",
            "name": "纯梦求真体", "starting_marks": {"dream": 60}, "starting_proficiency": {"dream": 60.0},
            "stat_bonuses": {}, "pressure_rate_mult": 1.20, "artificial": True,
            "desc": "砚石老人所造人造十绝体（彩蛋独立位）：梦域清弹重缓，潮涌增梦道心印+3，空窍压力增速×1.20。"
        },
    ]
    return {
        "bodies": bodies,
        "reserved": ["森海轮回（原著有名，玩法待实装）", "原生十绝·未详位（九）", "原生十绝·未详位（十）"],
    }


def extract_killer_moves(only: set[str] | None = None) -> list[dict]:
    raw = json.loads((MOD_ROOT / "data/killer_moves.json").read_text(encoding="utf-8"))
    out = []
    for r in raw.get("recipes", []):
        move_id = r["killer_move_id"]
        if only is not None and move_id not in only:
            continue
        icon_p = res_to_path(r.get("icon", ""))
        icon_out = resolve_icon(icon_p, f"km_{move_id}") if icon_p else ""
        description = r.get("description", "")
        if move_id == "ri_sword_three_talents_mortal_v1":
            description = "同人模组杀招。锁定方向，两侧切斩后交叉重斩。每段对每个敌人至多命中一次。"
        elif move_id == "ri_ice_blade_storm_mortal_v1":
            description = "冰刃蛊、狂风蛊、旋踵蛊依次催动。风暴随身旋转，基础持续 3.2 秒，每 0.25 秒伤敌并减速，半径由 208 增至 368，威力由 80% 渐增至 130%。冰道痕达到 25、50、75 时依次提升伤害、范围、持续时间与减速效果。"
        out.append({
            "id": move_id,
            "name": r["killer_move_name"],
            "path": r["path"],
            "type": r.get("killer_move_type", "area"),
            "morphology": r.get("attack_morphology", "ring"),
            "cooldown": float(r.get("cooldown", 12)),
            "duration": float(r.get("duration", 1.2)),
            "hit_interval": float(r.get("hit_interval", 0.25)),
            "range": float(r.get("range", 280)),
            "radius": float(r.get("effect_radius", 150)),
            "damage": int(r.get("damage", 26)),
            "scaling": r.get("stat_scaling", {}),
            "required_gu": r.get("required_gu", []),
            "optional_gu": r.get("optional_gu", []),
            "alternate_required_gu": r.get("alternate_required_gu", []),
            "dao_mark_bonus": r.get("dao_mark_bonus", {}),
            "level_rules": r.get("level_rules", {}),
            "melee_damage_bonus": float(r.get("melee_damage_bonus", 0.0)),
            "melee_speed_bonus": float(r.get("melee_speed_bonus", 0.0)),
            "description": description,
            "icon": icon_out,
        })
    return out


def extract_arenas() -> list[dict]:
    return [
        {
            "id": "qingmao", "zone_id": 7310, "name": "青茅山狼潮", "terrain": "bamboo",
            "prop_art": "res://art/mod/props/qingmao.png", "prop_size": 86,
            "ground_art": "res://art/mod/arenas/ink/qingmao.png",
            "dao_materials": ["lightning", "moon"],
            "opening": {"rank": 1, "stage": 1, "grade": "bing", "capacity": 440},
            "event_title": "天雷狼啸", "event_waves": [5, 10, 15],
            "event_hint": "引狼群入雷区反杀 · 站入中央灵泉回复生命得元石",
            "sub_event": "",
            "prop_name": "青茅灵竹", "prop_icon": "",
            "enemies": [
                {"name": "电狼", "icon": "res://art/mod/enemies/lightning_wolf.png", "kind": "rush", "hp": 20, "speed": 108},
                {"name": "豪电狼", "icon": "res://art/mod/enemies/bold_lightning_wolf.png", "kind": "shooter", "hp": 32, "speed": 88},
                {"name": "狂电狼", "icon": "res://art/mod/enemies/frenzied_lightning_wolf.png", "kind": "charger", "hp": 38, "speed": 136},
                {"name": "狡电狈", "icon": "res://art/mod/enemies/lightning_lycan.png", "kind": "elite", "hp": 115, "speed": 118},
            ],
            "boss": "雷冠头狼", "boss_icon": "res://art/mod/enemies/thunder_crown_wolf.png", "accent": "#6ce6cd",
            "boss_attacks": ["fan", "lunge", "fan", "slam"],
            "description": "一转青茅山兽潮经典开局，电狼、豪电狼、狂电狼与第 20 波雷冠头狼压境。",
        },
        {
            "id": "stone_forest", "zone_id": 7311, "name": "石林秘洞", "terrain": "ravine",
            "prop_art": "res://art/mod/props/stone_forest.png", "prop_size": 82,
            "ground_art": "res://art/mod/arenas/ink/stone_forest.png",
            "dao_materials": ["earth", "shadow", "moon"],
            "opening": {"rank": 2, "stage": 2, "grade": "bing", "capacity": 440},
            "event_title": "地动落石雨", "event_waves": [6, 12, 16],
            "event_hint": "躲避落石预警（可砸伤敌怪）· 拾取碎石灵玉 · 击败玉眼石猴王解锁隐石蛊",
            "sub_event": "石柱破宝 & 玉眼石猴王解锁「隐石蛊」",
            "prop_name": "古石柱", "prop_icon": "",
            "enemies": [
                {"name": "石猴", "icon": "res://art/mod/enemies/stone_monkey.png", "kind": "rush", "hp": 26, "speed": 112},
                {"name": "守柱石猴", "icon": "res://art/mod/enemies/pillar_watch_monkey.png", "kind": "shooter", "hp": 38, "speed": 84, "attacks": ["fan"]},
                {"name": "石林守卫", "icon": "res://art/mod/enemies/stone_forest_guardian.png", "kind": "tank", "hp": 68, "speed": 72},
            ],
            "boss": "玉眼石猴王", "boss_icon": "res://art/mod/enemies/stone_monkey_king.png", "accent": "#e9bb70",
            "boss_attacks": ["slam", "stomp", "ring"],
            "description": "二转中阶潜入花酒地下石林，击碎石柱夺宝并击败玉眼石猴王可解锁奇蛊「隐石蛊」。",
        },
        {
            "id": "huanglong", "zone_id": 7313, "name": "黄龙江畔", "terrain": "courtyard",
            "prop_art": "res://art/mod/props/huanglong.png", "prop_size": 77,
            "ground_art": "res://art/mod/arenas/ink/huanglong.png",
            "dao_materials": ["water", "flame", "wood"],
            "opening": {"rank": 1, "stage": 1, "grade": "jia", "capacity": 900},
            "event_title": "江潮夺宝竹筏", "event_waves": [6, 11, 16],
            "event_hint": "踏上江畔金光竹筏坚持 2 秒，打捞宝藏并震退群兽",
            "sub_event": "宝箱六足鳄额外掉落精材与元石",
            "prop_name": "江畔礁木", "prop_icon": "",
            "enemies": [
                {"name": "毒针蜂", "icon": "res://art/mod/enemies/needle_bee.png", "kind": "rush", "hp": 22, "speed": 135},
                {"name": "白猿", "icon": "res://art/mod/enemies/white_ape.png", "kind": "charger", "hp": 42, "speed": 124},
                {"name": "六足鳄", "icon": "res://art/mod/enemies/six_legged_crocodile.png", "kind": "tank", "hp": 64, "speed": 76},
                {"name": "百宝鳄", "icon": "res://art/mod/enemies/six_legged_crocodile_chest.png", "kind": "elite", "hp": 110, "speed": 88, "attacks": ["stomp"]},
                {"name": "轩辕神鸡", "icon": "res://art/mod/enemies/xuanyuan_divine_chicken.png", "kind": "shooter", "hp": 46, "speed": 102},
            ],
            "boss": "熔岩鳄王", "boss_icon": "res://art/mod/enemies/magma_crocodile_king.png", "accent": "#6ce3d5",
            "boss_attacks": ["slam", "fan", "stomp"],
            "description": "血颅升甲等后出山南行，六足鳄、轩辕神鸡与熔岩鳄王并至，江潮竹筏藏珍宝。",
        },
        {
            "id": "white_bone", "zone_id": 7314, "name": "白骨山脉", "terrain": "ravine",
            "prop_art": "res://art/mod/props/white_bone.png", "prop_size": 76,
            "ground_art": "res://art/mod/arenas/ink/white_bone.png",
            "dao_materials": ["bone", "dark", "blood"],
            "opening": {"rank": 1, "stage": 3, "grade": "jia", "capacity": 900},
            "event_title": "灰骨喷涌", "event_waves": [7, 13, 17],
            "event_hint": "闪避三轮破土白骨锥 · 第4/6/9波赴奶泉领骨枪 · 第8/11/14波骨柱三选一",
            "sub_event": "奶泉领「骨枪/螺旋骨枪」 · 肉柱「肋骨盾/飞骨盾/臂骨翼」三选一",
            "prop_name": "白骨晶簇", "prop_icon": "",
            "enemies": [
                {"name": "灰骨鸵", "icon": "res://art/mod/enemies/grey_bone_ostrich.png", "kind": "charger", "hp": 36, "speed": 134},
                {"name": "白骨兽", "icon": "res://art/mod/enemies/bone_beast.png", "kind": "rush", "hp": 27, "speed": 110},
                {"name": "骨刺兽", "icon": "res://art/mod/enemies/bone_spike_beast.png", "kind": "shooter", "hp": 39, "speed": 88, "attacks": ["fan"]},
                {"name": "披甲骨兽", "icon": "res://art/mod/enemies/armored_bone_beast.png", "kind": "tank", "hp": 73, "speed": 72},
                {"name": "百家追兵", "icon": "res://art/mod/enemies/bai_clan_pursuer.png", "kind": "elite", "hp": 118, "speed": 110, "attacks": ["lunge", "fan"]},
            ],
            "boss": "百战温", "boss_icon": "res://art/mod/enemies/bai_zhan_wen.png", "accent": "#a6f6e5",
            "boss_attacks": ["ring", "fan", "lunge"],
            "description": "白骨传承秘境：第 4/6/9 波可于奶泉领炼骨枪蛊，第 8/11/14 波可在三座传承肉柱前停留 1 秒三选一。",
        },
        {
            "id": "shang_arena", "zone_id": 7315, "name": "商家城演武场", "terrain": "courtyard",
            "prop_art": "res://art/mod/props/shang_arena.png", "prop_size": 80,
            "ground_art": "res://art/mod/arenas/ink/shang_arena.png",
            "dao_materials": ["strength", "metal", "qi"],
            "opening": {"rank": 3, "stage": 1, "grade": "jia", "capacity": 900},
            "event_title": "赏金死斗擂台", "event_waves": [5, 10, 15],
            "event_hint": "第6/10/14/18波于场心报名，12秒擂台圈内击杀5敌领15元石 · 坊市开放赌石解石与力道奇蛊",
            "sub_event": "商家坊市（第6波后）：星辰石切石 + 自力更生蛊/苦力蛊/风气蛊专属售卖",
            "prop_name": "演武木桩", "prop_icon": "",
            "enemies": [
                {"name": "演武拳师", "icon": "res://art/mod/enemies/arena_brawler.png", "kind": "rush", "hp": 34, "speed": 114},
                {"name": "演武刀客", "icon": "res://art/mod/enemies/arena_saber.png", "kind": "charger", "hp": 46, "speed": 132},
                {"name": "演武枪手", "icon": "res://art/mod/enemies/arena_spear.png", "kind": "shooter", "hp": 42, "speed": 94},
                {"name": "炎突", "icon": "res://art/mod/enemies/yan_tu.png", "kind": "elite", "hp": 128, "speed": 108, "attacks": ["fan", "stomp"]},
                {"name": "魏央", "icon": "res://art/mod/enemies/wei_yang.png", "kind": "elite", "hp": 132, "speed": 122, "attacks": ["lunge", "aimed"]},
            ],
            "boss": "巨开碑", "boss_icon": "res://art/mod/enemies/ju_kai_bei.png", "accent": "#ffd86b",
            "boss_attacks": ["stomp", "slam", "aimed"],
            "description": "三转入主商家城演武场：演武擂台死斗赢赏金，商铺特供切石开「全力以赴蛊」与「自力更生/苦力/风气蛊」。",
        },
        {
            "id": "sancha", "zone_id": 7312, "name": "三叉山传承", "terrain": "bamboo",
            "prop_art": "res://art/mod/props/sancha.png", "prop_size": 87,
            "ground_art": "res://art/mod/arenas/ink/sancha.png",
            "dao_materials": ["enslavement", "lightning", "strength"],
            "opening": {"rank": 4, "stage": 1, "grade": "jia", "capacity": 900},
            "event_title": "三王传承光柱", "event_waves": [6, 11, 16],
            "event_hint": "踏入古石传承光柱 1.5 秒夺王级祝福 · 靠近生命低于45%的犬兽停留0.55秒即可驯服助战！",
            "sub_event": "受伤犬兽驯服（贴近<45%生命犬兽 0.55秒收服为战宠8秒）",
            "prop_name": "三王传承碑", "prop_icon": "",
            "enemies": [
                {"name": "秋天狗", "icon": "res://art/mod/enemies/autumn_dog.png", "kind": "hound", "hp": 34, "speed": 122},
                {"name": "电文狗", "icon": "res://art/mod/enemies/lightning_dog.png", "kind": "hound_shooter", "hp": 42, "speed": 102},
                {"name": "铁甲狗", "icon": "res://art/mod/enemies/ironclad_dog.png", "kind": "hound_tank", "hp": 68, "speed": 84},
                {"name": "豪猪狗", "icon": "res://art/mod/enemies/hedgehog_dog.png", "kind": "hound", "hp": 47, "speed": 116},
                {"name": "大铁甲狗", "icon": "res://art/mod/enemies/large_ironclad_dog.png", "kind": "elite", "hp": 140, "speed": 88, "attacks": ["stomp"]},
            ],
            "boss": "大电文狗王", "boss_icon": "res://art/mod/enemies/large_lightning_dog.png", "accent": "#ffad5c",
            "boss_attacks": ["fan", "ring", "fan", "lunge"],
            "description": "四转纵横三叉山：接近残血(<45%)普通犬兽可驯服倒戈助战，踏入三王光柱夺取传承祝福。",
        },
        {
            "id": "hu_immortal", "zone_id": 7316, "name": "狐仙福地", "terrain": "ravine",
            "prop_art": "res://art/mod/props/hu_immortal.png", "prop_size": 73,
            "ground_art": "res://art/mod/arenas/ink/hu_immortal.png",
            "dao_materials": ["soul", "wood", "star"],
            "opening": {"rank": 4, "stage": 3, "grade": "jia", "capacity": 900},
            "event_title": "荡魂钟鸣", "event_waves": [6, 10, 14, 18, 20],
            "event_hint": "守住山坪1.2秒释放荡魂震波击伤泥沼蟹 · 站胆石旁0.7秒吸取胆识蛊(+6魂道痕) · 魂魄获取双倍",
            "sub_event": "荡魂山坪震波 + 胆石(第6/10/14/18波) + 双倍魂魄底蕴沉淀",
            "prop_name": "胆识结晶石", "prop_icon": "",
            "enemies": [
                {"name": "轻 swift蟹", "icon": "res://art/mod/enemies/crab_swift.png", "kind": "rush", "hp": 36, "speed": 124},
                {"name": "针刺蟹", "icon": "res://art/mod/enemies/crab_needle.png", "kind": "shooter", "hp": 46, "speed": 96, "attacks": ["fan"]},
                {"name": "重甲蟹", "icon": "res://art/mod/enemies/crab_heavy.png", "kind": "tank", "hp": 78, "speed": 74},
                {"name": "魅蓝电影", "icon": "res://art/mod/enemies/blue_lightning_shadow.png", "kind": "charger", "hp": 77, "speed": 146},
            ],
            "boss": "荒兽泥沼蟹", "boss_icon": "res://art/mod/enemies/mud_swamp_crab.png", "accent": "#f0a0c0",
            "boss_attacks": ["ring", "stomp", "slam", "ring"],
            "description": "四转高阶执掌狐仙福地，所有摄魂与胆识收获双倍；站立山坪触发荡魂钟波，可采胆石永久提高魂道道痕。",
        },
    ]


def extract_recipes() -> dict:
    weapon_upgrades = [
        {"id": "weapon_upgrade_1", "category": "weapon_upgrade", "from_rank": 1, "to_rank": 2, "rank": 2, "name": "二转升炼（同源进阶）", "gold": 20, "materials": {"mortal": 2}, "base_rate": 0.82, "prof_win": 20.0, "prof_fail": 10.0, "steps": 3, "desc": "将装备中的 1 转凡蛊升炼为 2 转（控制躁动处于稳定区可提升成率，全环精准额外精进炼道熟练度）。"},
        {"id": "weapon_upgrade_2", "category": "weapon_upgrade", "from_rank": 2, "to_rank": 3, "rank": 3, "name": "三转升炼（凝纹化髓）", "gold": 42, "materials": {"mortal": 1, "spirit": 2}, "base_rate": 0.7, "prof_win": 30.0, "prof_fail": 15.0, "steps": 4, "desc": "将装备中的 2 转蛊升炼为 3 转，底伤、节奏与射程全面跃升。"},
        {"id": "weapon_upgrade_3", "category": "weapon_upgrade", "from_rank": 3, "to_rank": 4, "rank": 4, "name": "四转升炼（法相蜕变）", "gold": 75, "materials": {"spirit": 1, "rare": 2}, "base_rate": 0.58, "prof_win": 42.0, "prof_fail": 20.0, "steps": 4, "desc": "将装备中的 3 转蛊升炼为 4 转高阶仙苗。"},
        {"id": "weapon_upgrade_4", "category": "weapon_upgrade", "from_rank": 4, "to_rank": 5, "rank": 5, "name": "五转破限（本命超凡）", "gold": 120, "materials": {"spirit": 1, "rare": 3}, "base_rate": 0.48, "prof_win": 60.0, "prof_fail": 28.0, "steps": 5, "desc": "将 4 转蛊升炼至五转巅峰（+30%伤害、-8%冷却、+6%要害率、+12%射程）！"},
    ]
    relics = [
        {"id": "relic_1", "category": "relic", "rank": 1, "name": "炼制 · 青铜舍利蛊", "gold": 22, "materials": {"mortal": 2}, "base_rate": 0.8, "prof_win": 18.0, "prof_fail": 9.0, "steps": 3, "desc": "直接推升 1 转修为 1 小阶（初/中/高→巅峰）。"},
        {"id": "relic_2", "category": "relic", "rank": 2, "name": "炼制 · 赤铁舍利蛊", "gold": 38, "materials": {"mortal": 2, "spirit": 1}, "base_rate": 0.72, "prof_win": 24.0, "prof_fail": 12.0, "steps": 3, "desc": "直接推升 2 转修为 1 小阶。"},
        {"id": "relic_3", "category": "relic", "rank": 3, "name": "炼制 · 白银舍利蛊", "gold": 60, "materials": {"spirit": 2, "rare": 1}, "base_rate": 0.64, "prof_win": 32.0, "prof_fail": 16.0, "steps": 4, "desc": "直接推升 3 转修为 1 小阶。"},
        {"id": "relic_4", "category": "relic", "rank": 4, "name": "炼制 · 黄金舍利蛊", "gold": 90, "materials": {"rare": 3}, "base_rate": 0.56, "prof_win": 42.0, "prof_fail": 20.0, "steps": 4, "desc": "直接推升 4 转修为 1 小阶。"},
        {"id": "relic_5", "category": "relic", "rank": 5, "name": "炼制 · 紫晶舍利蛊", "gold": 130, "materials": {"rare": 4}, "base_rate": 0.5, "prof_win": 55.0, "prof_fail": 25.0, "steps": 5, "desc": "直接推升 5 转修为 1 小阶。"},
    ]
    aptitudes = [
        {"id": "aptitude_essence", "category": "aptitude", "rank": 2, "kind": "essence", "name": "资质蕴华蛊", "gold": 35, "materials": {"mortal": 2, "spirit": 1}, "base_rate": 0.72, "cap_gain": 40.0, "blood_marks": 0, "prof_win": 26.0, "prof_fail": 13.0, "steps": 3, "desc": "温和洗涤空窍壁障，真元容量上限永久 +40（最多炼成 4 次，上限 990）。"},
        {"id": "aptitude_blood_skull", "category": "aptitude", "rank": 3, "kind": "blood_skull", "name": "血颅夺资术", "gold": 55, "materials": {"spirit": 1, "rare": 2}, "base_rate": 0.65, "cap_gain": 120.0, "blood_marks": 15, "prof_win": 36.0, "prof_fail": 18.0, "steps": 4, "desc": "本作衍生术。血道魔功淬窍，真元容量上限永久 +120 并附赠 血道+15 道痕（上限 990）。"},
    ]
    canon_fusions = [
        {"id": "white_jade", "category": "canon_fusion", "rank": 2, "path": "earth", "name": "合炼 · 白玉蛊", "gold": 22, "materials": {"mortal": 2}, "base_rate": 0.82, "prof_win": 20.0, "prof_fail": 10.0, "steps": 3, "input_weapon": "weapon_ri_white_boar_gu", "input_item": "item_ri_jade_skin_gu", "input_count": 1, "input_reward": "", "out_id": "item_ri_white_jade_gu", "out_weapon": True, "desc": "白豕蛊 + 玉皮蛊 → 二转「白玉蛊」（装备后受击耗元护体）。"},
        {"id": "moon_radiance", "category": "canon_fusion", "rank": 2, "path": "moon", "name": "合炼 · 月芒蛊", "gold": 24, "materials": {"mortal": 2}, "base_rate": 0.82, "prof_win": 20.0, "prof_fail": 10.0, "steps": 3, "input_weapon": "weapon_ri_moon_blade", "input_item": "item_ri_little_light_gu", "input_count": 2, "input_reward": "", "out_id": "weapon_ri_moon_radiance", "out_weapon": True, "desc": "月光蛊 + 2×小光蛊 → 二转月道穿透神兵「月芒蛊」。"},
        {"id": "hidden_scale", "category": "canon_fusion", "rank": 2, "path": "shadow", "name": "合炼 · 隐鳞蛊", "gold": 22, "materials": {"mortal": 2}, "base_rate": 0.82, "prof_win": 20.0, "prof_fail": 10.0, "steps": 3, "input_weapon": "", "input_item": "item_ri_fish_scale_gu", "input_count": 1, "required_item": "item_ri_hidden_stone_gu", "out_id": "item_ri_hidden_scale_gu", "out_weapon": False, "desc": "隐石蛊 + 鱼鳞蛊 → 二转「隐鳞蛊」。装备后冲刺耗元隐匿并留下幻影。"},
        {"id": "rev_strength_qi", "category": "canon_fusion", "rank": 4, "path": "qi", "name": "复炼 · 力气返风", "gold": 48, "materials": {"mortal": 1, "spirit": 2, "rare": 1}, "base_rate": 0.8, "prof_win": 36.0, "prof_fail": 18.0, "steps": 4, "input_weapon": "", "input_item": "item_ri_strength_qi_gu", "input_count": 1, "input_reward": "", "out_id": "item_ri_wind_qi_gu", "out_weapon": False, "desc": "本作配方。将三转力气蛊合炼复炼为四转风气蛊。"},
    ]
    liquor = [
        {"id": "liquor_1", "category": "liquor", "from_rank": 0, "to_rank": 1, "rank": 1, "path": "food", "name": "炼制 · 酒虫", "gold": 12, "materials": {"mortal": 1}, "base_rate": 0.9, "prof_win": 16.0, "prof_fail": 8.0, "steps": 3, "worm_count": 0, "reagents": [], "out_id": "item_ri_liquor_worm_1", "desc": "炼出一转酒虫：可于商店将 100 普通真元提纯为 50 精元（相当于 120 突破真元）。"},
        {"id": "liquor_2", "category": "liquor", "from_rank": 1, "to_rank": 2, "rank": 2, "path": "food", "name": "升炼 · 四味酒虫", "gold": 14, "materials": {}, "base_rate": 0.86, "prof_win": 22.0, "prof_fail": 11.0, "steps": 3, "worm_count": 2, "reagents": ["item_ri_liquor_sour_wine", "item_ri_liquor_sweet_wine", "item_ri_liquor_bitter_wine", "item_ri_liquor_spicy_wine"], "out_id": "item_ri_liquor_worm_2", "desc": "2×酒虫 + 酸甜苦辣四味酒 → 二转「四味酒虫」（商店可直接买齐缺失四酒辅材）。"},
        {"id": "liquor_3", "category": "liquor", "from_rank": 2, "to_rank": 3, "rank": 3, "path": "food", "name": "升炼 · 七香酒虫", "gold": 24, "materials": {"mortal": 1}, "base_rate": 0.82, "prof_win": 30.0, "prof_fail": 15.0, "steps": 4, "worm_count": 2, "reagents": ["item_ri_liquor_seven_spices"], "out_id": "item_ri_liquor_worm_3", "desc": "2×四味酒虫 + 七香料包 → 三转「七香酒虫」。"},
        {"id": "liquor_4", "category": "liquor", "from_rank": 3, "to_rank": 4, "rank": 4, "path": "food", "name": "升炼 · 九眼酒虫", "gold": 40, "materials": {"spirit": 1, "rare": 1}, "base_rate": 0.78, "prof_win": 42.0, "prof_fail": 20.0, "steps": 4, "worm_count": 2, "reagents": ["item_ri_liquor_nine_eyes"], "out_id": "item_ri_liquor_worm_4", "desc": "2×七香酒虫 + 九眼酒引 → 四转「九眼酒虫」。"},
    ]
    return {
        "weapon_upgrade": weapon_upgrades,
        "relic": relics,
        "aptitude": aptitudes,
        "canon_fusion": canon_fusions,
        "liquor": liquor,
        "reverse": [
            {"id": "strength_qi", "input_id": "item_ri_wind_qi_gu", "output_id": "item_ri_strength_qi_gu", "gold": 12, "materials": {"spirit": 1}, "name": "逆炼 · 力气蛊", "desc": "原著配方。将四转风气蛊逆炼为三转力气蛊，可催动力道虚影化实，返还 1 灵材。"},
            {"id": "rev_white_jade", "input_id": "item_ri_white_jade_gu", "output_id": "item_ri_jade_skin_gu", "gold": 8, "materials": {"mortal": 1}, "name": "逆炼 · 白玉还原", "desc": "将二转「白玉蛊」逆炼还原为「玉皮蛊」，并返还 1 凡材。"},
        ],
        "caravan": {
            "mortal": {"name": "凡材", "gold": 10, "min_wave": 1},
            "spirit": {"name": "灵材", "gold": 22, "min_wave": 8},
            "rare": {"name": "珍材", "gold": 45, "min_wave": 13},
        },
        "reagent_prices": {
            "item_ri_liquor_sour_wine": 4,
            "item_ri_liquor_sweet_wine": 5,
            "item_ri_liquor_bitter_wine": 6,
            "item_ri_liquor_spicy_wine": 5,
            "item_ri_liquor_seven_spices": 18,
            "item_ri_liquor_nine_eyes": 34,
        },
    }


def extract_themes() -> dict:
    return {
        "default": "eyecare_paper",
        "order": ["eyecare_paper", "eyecare_bamboo", "obsidian_gold"],
        "presets": {
            "eyecare_paper": {
                "label": "护眼宣纸黄",
                "bg_paper": "#f3ecdc", "bg_card": "#fbf7ee", "bg_card_alt": "#eae0ca", "bg_sidebar": "#e8dfcb", "bg_furnace": "#efe7d4",
                "border_gold": "#b59049", "border_warm": "#cfc0a0", "accent": "#2f8f6e", "accent_hover": "#3aa681", "accent_pressed": "#237156",
                "ink_primary": "#2b2318", "ink_muted": "#6a5d4b", "ink_title": "#5c3f14", "btn_on_accent": "#faf6ec", "pill_bg": "#e9e0cc", "progress_track": "#ddd2ba"
            },
            "eyecare_bamboo": {
                "label": "竹青护眼",
                "bg_paper": "#e4efe6", "bg_card": "#f1f7f2", "bg_card_alt": "#d4e5d7", "bg_sidebar": "#d7e7da", "bg_furnace": "#dceadf",
                "border_gold": "#6e9c7b", "border_warm": "#a8c4af", "accent": "#2b8567", "accent_hover": "#379978", "accent_pressed": "#226e55",
                "ink_primary": "#1f2d24", "ink_muted": "#4f6658", "ink_title": "#1f4f3a", "btn_on_accent": "#faf6ec", "pill_bg": "#d4e5d7", "progress_track": "#c4d9c8"
            },
            "obsidian_gold": {
                "label": "玄墨鎏金",
                "bg_paper": "#0f151a", "bg_card": "#172128", "bg_card_alt": "#1b2730", "bg_sidebar": "#0b1014", "bg_furnace": "#091015",
                "border_gold": "#c9a452", "border_warm": "#354954", "accent": "#1c6f59", "accent_hover": "#248c70", "accent_pressed": "#145443",
                "ink_primary": "#f3efe4", "ink_muted": "#9fb1ba", "ink_title": "#f2cf78", "btn_on_accent": "#faf6ec", "pill_bg": "#141d24", "progress_track": "#090e12"
            },
        },
    }


def extract_tutorial() -> list[dict]:
    return [
        {
            "id": "quickstart", "nav": "1. 新手上手", "title": "三分钟上手 · 蛊师核心玩法循环",
            "subtitle": "从选角开窍到破境炼蛊，一图看懂整局成长路线",
            "summary": "本版本完整移植《蛊真人》开窍修行、38种道痕、7阶魂魄底蕴、同心圆环炼蛊与24式自动杀招，打造纯正的《蛊真人 × 土豆兄弟》玩法。",
            "sections": [
                {"heading": "第一步：选择蛊师与原著战场", "body": "可选古月方源（先天春秋蝉）、白凝冰（北冥冰魄体）、黑楼兰（大力真武体）。地图可选七大原著战场（青茅山、石林、黄龙江、白骨山、商家城、三叉山、狐仙福地），每图带独立大事件、独占奇遇与道痕精材掉落。"},
                {"heading": "第二步：第 1 波开窍觉醒与双珠 HUD", "body": "首次入战弹出开窍大典，觉醒甲/乙/丙/丁资质或十绝体（方源亦可逆天改十绝或自选主修）。战中顶部极简「双珠 HUD」展示：左真元珠、中间气血与修为/经验、右魂魄珠与杀招符牌栏。"},
                {"heading": "第三步：战中控真元、吃事件、打精材", "body": "催动蛊虫消耗真元，自然回元不足时按 R 碎石补元（或开启「自动碎石」）。击杀精英/首领与砍破场景石柱/翠竹稳定掉落当前地图对应流派「道痕精材」。"},
                {"heading": "第四步：波次间「蛊师宝鉴」五栏全养成", "body": "波次间隙可在「商铺 / 修行宝鉴」一站式完成：空窍冲关破转、七阶魂魄壮魂/澄魂/养魄、38道痕心印锁定与铭刻、全屏同心圆环炼蛊、查看并手/自动催动杀招。"},
            ],
            "controls": "移动：WASD/方向键 · 碎石补元：[R] · 主动杀招：[Space] 或 [1-4] · 手动瞄准：[M]/按住左键 · 教程：[F1]",
            "tip": "新手建议在宝鉴打开「自动碎石」避免真元枯竭断输出；集齐同流派核心蛊与辅助蛊激活强力自动杀招！"
        },
        {
            "id": "aperture", "nav": "2. 空窍与十绝体", "title": "空窍修行、真元管理与十绝体",
            "subtitle": "一转到五转破境成长，高风险高回报的十绝体机制",
            "summary": "境界决定真元颜色、上限、回复与高转蛊虫耗元；修为攒满巅峰后在宝鉴突破并自选 8 大破境天赋。",
            "sections": [
                {"heading": "一转至五转与四小阶", "body": "每转分初/中/高/巅峰四阶。巅峰后向破境池注入等效真元（酒虫提纯精元 ×2.4 倍效率）达标后必成破境，还可在 8 大突破天赋中选择 1 项永久加成。"},
                {"heading": "真元策略与高/低转压制", "body": "同转正常耗元，越一转耗元翻倍，高转压低转耗元减半且附 +5%（真元压制天赋 +9%）威能；真元策略可选「均衡 / 优先杀招 / 优先主蛊」。"},
                {"heading": "十绝体空窍压力博弈", "body": "已实装北冥冰魄、大力真武、炎煌雷泽、逍遥智心、万金妙华、太日阳莽、古月阴荒 7 大原生十绝及彩蛋纯梦求真体。商店压涨至≥50战中触发专属「潮涌」泄压-15，商店可花金「镇压空窍」-30，满100触发一次性绝体爆窍保命（真元暂封800两波）。"},
            ],
            "controls": "宝鉴 → 第1栏「空窍突破」 · 顶栏可一键开关「自动碎石」与切换「真元分配策略」",
            "tip": "持有同转酒虫时可在宝鉴将 100 普通真元提纯为 50 精元（相当于 120 突破真元），每波最多 2 次。"
        },
        {
            "id": "refinement", "nav": "3. 圆环炼蛊", "title": "同心圆环轨道炼蛊完全指南",
            "subtitle": "把控公转时机精准投料，冲击极品与异变成色",
            "summary": "选定四大分类任意配方进入全屏同心圆环炼蛊台，精准投料直接决定成色（凡品/灵品/极品/异变）与成功率。",
            "sections": [
                {"heading": "四大配方分类", "body": "① 蛊虫升炼（装备武器 2~5 转突破） ② 舍利与资质（提升小阶或洗髓提资，血颅术另加15血道道痕） ③ 合炼与转炼（白玉蛊、月芒蛊、隐鳞蛊、力气蛊） ④ 四味/七香/九眼酒虫合炼。"},
                {"heading": "同心圆环操作要点", "body": "开启炼制后材料沿高亮轨道公转，正上方有垂直准星与绿/橙扇区：绿区[完美]大量增率、橙区[良好]小幅增率，按「投入 / Space / Enter」落料！全槽完美触发「完美无暇」加码。"},
                {"heading": "人族隔绝流、毛民天地流与本命保护", "body": "· 人族隔绝流（青铜鼎）：稳定安全(+8金)，爆炉不碎主蛊（或仅轻伤1波可用凡材养愈）。\n· 毛民天地流（天地炉）：更高几率出灵/极/异变高品，但非本命主蛊爆炉有25%销毁风险！可随时点「封存蛊胚」暂停续炼。"},
            ],
            "controls": "投入：[Space]/[Enter]/点击投入 · 封存蛊胚并退出：点「封存并返回」 · 同配方连败2次必定保底100%成功",
            "tip": "战利品「道痕精材」与「养蛊护持」皆能显著拉高成功率并防止误损。"
        },
        {
            "id": "soul", "nav": "4. 魂魄与魂海", "title": "七阶魂魄底蕴与魂海观想",
            "subtitle": "从常人魂蜕变至百万人魂，统御魂兽并抗衡魂伤",
            "summary": "魂魄分七阶（常人→十人→百人→千人→万人→十万人→百万人），影响魂伤抗性、魂兽统御上限与荡魂山收益。",
            "sections": [
                {"heading": "魂杂、魂伤与每波魂修次数", "body": "击杀摄魂印记怪积攒下波魂修；魂杂过高会折损收获率(100%/75%/50%)；魂伤≥60%进入重伤减益。每波可在「魂魄修界」执行至多 2 次操作（壮魂 / 澄魂祛杂 / 养魂安魄），持有「胆识蛊」大幅降价增产。"},
                {"heading": "魂兽统御与魂灯护持", "body": "持有「魂兽令蛊」时可根据魂魄阶位召出 1~4 只同源魂兽协同冲锋撕咬；持有「魂灯蛊」每秒可为受伤友军回血护道。"},
            ],
            "controls": "宝鉴 → 第2栏「魂魄修界」查看 8 态魂灵圣像（含重伤态）与各项数值",
            "tip": "在「狐仙福地 · 荡魂山」，魂魄摄取翻倍，踩中胆石还可直接服用胆识蛊获 +6 魂道道痕。"
        },
        {
            "id": "dao_killer", "nav": "5. 道痕与杀招", "title": "38 种道痕质变与 24 式自动杀招",
            "subtitle": "心印 25/50/75/100 节点全实装 · 升级免费机缘参悟",
            "summary": "38 种流派覆盖四大体系，心印达 25/50/75/100 解锁专属实战质变特效；每升 1 级波次结束免费获得「机缘参悟 3 选 1」。",
            "sections": [
                {"heading": "锁道主修、铭刻与归流", "body": "在「道痕流派」可锁定主修（使商店非本道刷新有 45%武器/32%辅助蛊替换为本道！）、消耗铭刻额度将高阶心印直接铭刻为永久实打实「道痕」，或以「异道归流」化异道为己用；变道宗师还可大幅抵消多道冲突衰减。"},
                {"heading": "24 式凡人杀招", "body": "凑齐所需蛊虫（如律令+界壁+二蛊 → 万律界域；剑蛊+砺锋+归鞘 → 万剑归宗；白豕+全力以赴 → 巨灵变等）即可战中自动或手按 [Space/1-4] 施展！"},
            ],
            "controls": "查看配方与道痕里程碑：宝鉴 → 第3栏「道痕流派」/ 第5栏「杀招图鉴」",
            "tip": "多留意不占武器格的辅助蛊，往往差一件就能立刻点亮高伤全屏杀招！"
        },
        {
            "id": "maps", "nav": "6. 七大原著地图", "title": "七大原著战场、奇遇事件与精材池",
            "subtitle": "每张图拥有独立怪群、专属奇遇与道痕精材产出",
            "summary": "7 张原著地图全复刻，包含各自破坏物、专属首领与原著机制。",
            "sections": [
                {"heading": "南疆五大战场", "body": "· 青茅山（雷/月精材）：电狼潮与雷冠头狼、中央灵泉。\n· 石林（土/影/月精材）：砸石柱掉精材，斩玉眼石猴王永久解锁「隐石蛊」。\n· 黄龙江（水/炎/木精材）：江潮竹筏与百宝鳄、熔岩鳄王。\n· 白骨山（骨/暗/血精材）：第4/6/9波赴奶泉领/升「骨枪蛊」，第8/11/14波三肉柱领护身奇蛊。\n· 商家城（力/金/气精材）：第6/10/14/18波擂台赢赏金，商店第8/12/14波专供「自力更生/苦力/风气蛊」。"},
                {"heading": "三叉山与狐仙福地", "body": "· 三叉山（奴/雷/力精材）：三王光柱，贴近血量<45%的犬兽 0.55 秒直接驯服倒戈助战！\n· 狐仙福地（魂/木/星精材）：荡魂山坪震伤泥沼蟹、采集胆石+6魂道痕、全程双倍魂魄沉淀。"},
            ],
            "controls": "出征界面切换 7 大原著战场",
            "tip": "目标炼哪一路极品蛊，就去对应的原著战场刷精材！"
        },
        {
            "id": "controls_coop", "nav": "7. 配色与快捷键", "title": "护眼宣纸配色与操作快捷键速查",
            "subtitle": "五套主题即时预览，自动保存偏好",
            "summary": "可选择「觅长生·水墨宣纸」「墨玉鎏金」「护眼宣纸黄」「竹青护眼」或「玄墨鎏金」。",
            "sections": [
                {"heading": "界面配色切换", "body": "从标题或蛊师宝鉴进入「配色」，点选画面下方的主题即可切换。也可在 F10 设置中调整画质、触控和战斗界面。"},
                {"heading": "全键位速查", "body": "WASD 或方向键移动，空格或 Shift 腾挪。左键催蛊，M 切换自发御蛊，右键或 1–4 催招。Q 护体，E 或 C 控敌，F 炼化野蛊。R 元海潮涌，T 碎石，X 越阶强催。Esc 暂停，F5 保存，F9 读取。"},
            ],
            "controls": "F1 随时唤出/关闭教程 · ESC 关闭弹窗/返回",
            "tip": "F6 切换战斗界面，F7 切换 2D 与 2.5D。守擂与问道分别存档，Ctrl+F9 可读取问道进度。"
        },
    ]


def copy_assets():
    # 1. Fonts
    for fp in (MOD_ROOT / "assets/fonts").glob("*"):
        if fp.suffix.lower() in (".ttf", ".otf"):
            shutil.copy2(fp, OUT_FONTS / fp.name)

    # 2. Soul spirits
    for sp in (MOD_ROOT / "assets/soul_spirits").glob("*.png"):
        shutil.copy2(sp, OUT_SOULS / sp.name)

    # 3. UI & refinement icons & HUD
    for up in (MOD_ROOT / "assets/ui").glob("*.png"):
        shutil.copy2(up, OUT_UI / up.name)
    for rp in (MOD_ROOT / "assets/ui/refinement").glob("*.png"):
        shutil.copy2(rp, OUT_UI / "refinement" / rp.name)
    for hp in (MOD_ROOT / "assets/hud").glob("*.png"):
        shutil.copy2(hp, OUT_HUD / hp.name)

    # 4. Arena grounds & enemies
    for gp in (MOD_ROOT / "content").rglob("*ground_art*.png"):
        shutil.copy2(gp, OUT_ARENAS / gp.name)
    enemy_dirs = ["arena", "huanglong_river", "hu_immortal", "sancha_trials", "shang_arena", "stone_forest", "white_bone_mountain"]
    for ed in enemy_dirs:
        pdir = MOD_ROOT / "content" / ed
        if pdir.exists():
            for ep in pdir.glob("*.png"):
                target = OUT_ENEMIES / ep.name
                # An authored strip owns its fallback icon, even on a clean import.
                if "ground_art" in ep.name or (ENEMY_STRIPS / ep.name).is_file():
                    continue
                shutil.copy2(ep, target)

    # 5. VFX sprites
    vfx_sources = list((MOD_ROOT / "content/textures/vfx").glob("*.png"))
    for name in [
        "blood_crescent_effect.png", "boar_phantom.png", "boar_strike.png",
        "fire_dragon_v2.png", "fire_sea_v2.png", "fire_snake_attack_v2.png",
        "ice_blade_effect.png", "moon_blade_projectile.png", "myriad_phantom_effect.png",
        "soul_beast_effect.png", "thunder_dome_effect.png", "fang_yuan_spectral_phantom.png",
        "rule_domain_killer_move.png", "soul_domain_killer_move.png",
    ]:
        p = MOD_ROOT / "assets" / name
        if p.exists():
            vfx_sources.append(p)
    for rel in [
        "paths/nine/sheet_3.png",
        "paths/water/water_projectile_v2.png",
        "paths/water/assets/spiral_water_arrow_proj.png",
        "paths/water/assets/water_dragon_claw.png",
        "paths/water/assets/water_dragon_sweep.png",
        "paths/sword/assets/flying_sword.png",
        "paths/moon/canon/moon_radiance_projectile.png",
        "paths/earth/assets/earth_dragon_strike.png",
        "paths/wood/flying_leaf.png",
        "paths/lightning/assets/rail_discharge.png",
        "paths/lightning/assets/thunder_stake.png",
    ]:
        p = MOD_ROOT / rel
        if p.exists():
            vfx_sources.append(p)
    for vp in vfx_sources:
        shutil.copy2(vp, OUT_VFX / vp.name)


def import_sword_set():
    w_map, i_map, e_weights = load_catalog_maps()
    weapons = extract_weapons(w_map, e_weights, {"weapon_ri_sword_split_light"})
    items = extract_items(i_map, {"item_ri_sword_sword_coat_gu", "item_ri_sword_edge_guide_gu"})
    moves = extract_killer_moves({"ri_sword_three_talents_mortal_v1"})
    if (len(weapons), len(items), len(moves)) != (1, 2, 1) or not all(
        entry["icon"] for entry in weapons + items + moves
    ):
        raise ValueError("The source Mod is missing sword content or icons")
    trail = MOD_ROOT / "paths/sword/assets/jade_sword_cut.png"
    with Image.open(trail) as image:
        image = image.convert("RGBA")
        bounds = image.getchannel("A").point(lambda a: 0 if a < 8 else a).getbbox()
        if bounds is None:
            raise ValueError("The sword cut texture is empty")
        image.crop(bounds).save(OUT_VFX / "jade_sword_cut.png")
    for name, entries in (("weapons", weapons), ("items", items), ("killer_moves", moves)):
        dest = OUT_CONTENT / f"{name}.json"
        current = json.loads(dest.read_text(encoding="utf-8"))
        by_id = {row["id"]: row for row in current}
        by_id.update({row["id"]: row for row in entries})
        dest.write_text(json.dumps(list(by_id.values()), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("Imported 1 sword weapon family, 2 sword items, and 1 sword finisher.")


def main(gu_only: bool = False):
    w_map, i_map, e_weights = load_catalog_maps()
    weapons = extract_weapons(w_map, e_weights)
    items = extract_items(i_map)
    km = extract_killer_moves()
    for name, data in (("weapons", weapons), ("items", items), ("killer_moves", km)):
        (OUT_CONTENT / f"{name}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    ten_vfx = MOD_ROOT / "paths/ten/sheet_3.png"
    if ten_vfx.is_file():
        shutil.copyfile(ten_vfx, OUT_VFX / "ten_paths_3.png")
    if gu_only:
        print(f"Migrated: {len(weapons)} weapon families, {len(items)} items, {len(km)} killer moves")
        return

    chars = extract_characters()
    paths = extract_paths()
    physiques = extract_physiques()
    arenas = extract_arenas()
    recipes = extract_recipes()
    themes = extract_themes()
    copy_assets()

    (OUT_CONTENT / "characters.json").write_text(json.dumps(chars, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (OUT_CONTENT / "paths.json").write_text(json.dumps(paths, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (OUT_CONTENT / "physiques.json").write_text(json.dumps(physiques, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (OUT_CONTENT / "arenas.json").write_text(json.dumps(arenas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    flat_recipes = recipes["canon_fusion"] + recipes["relic"] + recipes["aptitude"] + recipes["liquor"]
    (OUT_CONTENT / "recipes.json").write_text(json.dumps(flat_recipes, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (OUT_CONTENT / "recipes_full.json").write_text(json.dumps(recipes, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (OUT_CONTENT / "themes.json").write_text(json.dumps(themes, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    # The local handbook describes the game's own controls and combat rules.
    handbook = OUT_CONTENT / "tutorial.json"
    if not handbook.exists():
        handbook.write_text(json.dumps(extract_tutorial(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        f"Migrated: {len(chars)} chars, {len(weapons)} weapon families, {len(items)} items, "
        f"{len(paths['names'])} paths, {len(physiques['bodies'])} physiques, {len(km)} killer_moves, "
        f"{len(arenas)} arenas, icons={len(list(OUT_ICONS.glob('*.png')))}, souls={len(list(OUT_SOULS.glob('*.png')))}, "
        f"ui={len(list(OUT_UI.rglob('*.png')))}, enemies={len(list(OUT_ENEMIES.glob('*.png')))}, vfx={len(list(OUT_VFX.glob('*.png')))}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Import Local-Starter content into GuWorld.")
    parser.add_argument("--gu-only", action="store_true", help="Import weapons, items, killer moves and their assets only.")
    parser.add_argument("--sword-set", action="store_true", help="Merge only Split Light, Sword Mantle, Edge Guide, and Three Talents.")
    args = parser.parse_args()
    if args.sword_set:
        import_sword_set()
    else:
        main(gu_only=args.gu_only)
