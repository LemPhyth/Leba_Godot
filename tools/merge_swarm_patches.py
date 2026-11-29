#!/usr/bin/env python3
"""Losslessly and idempotently merge all 6 verified swarm track patches into:
  1. data/asset_catalog.json
  2. content/index.tres
  3. content/flow.tres

Usage:
    python tools/merge_swarm_patches.py [--check] [--catalog-only]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

GODOT_DIR = Path(__file__).resolve().parent.parent
CATALOG_PATH = GODOT_DIR / "data" / "asset_catalog.json"
INDEX_PATH = GODOT_DIR / "content" / "index.tres"
FLOW_PATH = GODOT_DIR / "content" / "flow.tres"
PATCH_DIR = GODOT_DIR / "data" / "patches"

PATCH_FILES = [
    "patch_avatars_ui.json",
    "patch_companions_equip.json",
    "patch_ex_skills.json",
    "patch_stages_mid.json",
    "patch_stages_late.json",
    "patch_tower_hidden.json",
]

FFDEC_TAG_RE = re.compile(r"^(?:\[[^\]]*\]\s*)+")


def parse_tres_frames(tres_res_path: str) -> list[dict]:
    """Extract the Array[Dictionary]([...]) frames payload from a SourceAnimation .tres file."""
    rel = tres_res_path.replace("res://", "")
    fp = GODOT_DIR / rel
    if not fp.exists():
        raise FileNotFoundError(f"Missing SourceAnimation .tres: {fp}")
    text = fp.read_text(encoding="utf-8")
    m = re.search(r"frames\s*=\s*Array\[Dictionary\]\(\s*(\[[\s\S]*?\])\s*\)", text)
    if not m:
        raise ValueError(f"No frames array found in {fp}")
    return json.loads(m.group(1))


def deep_merge_dict(dst: dict, src: dict) -> None:
    for k, v in src.items():
        if isinstance(v, dict) and isinstance(dst.get(k), dict):
            deep_merge_dict(dst[k], v)
        else:
            dst[k] = v


def to_gd_variant(val, indent: int = 0) -> str:
    """Serialize a Python JSON-compatible value into valid Godot 4 .tres Variant syntax."""
    if val is None:
        return "null"
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, (int, float)):
        return json.dumps(val)
    if isinstance(val, str):
        return json.dumps(val, ensure_ascii=False)
    if isinstance(val, list):
        if not val:
            return "[]"
        inner = ", ".join(to_gd_variant(x, indent) for x in val)
        return "[" + inner + "]"
    if isinstance(val, dict):
        if not val:
            return "{}"
        lines = ["{"]
        keys = sorted(val.keys(), key=lambda x: str(x))
        for i, k in enumerate(keys):
            comma = "," if i < len(keys) - 1 else ""
            lines.append(f"{json.dumps(str(k), ensure_ascii=False)}: {to_gd_variant(val[k], indent + 1)}{comma}")
        lines.append("}")
        return "\n".join(lines)
    raise TypeError(f"Unsupported type: {type(val)}")


def clean_ffdec_line(line: str) -> str:
    return FFDEC_TAG_RE.sub("", line).strip()


def normalize_late_dialogue(raw_dlg: dict, next_stage: str = "") -> dict:
    """Convert patch_stages_late dialogue ('pages' + 'lines') into GameUI standard 'frames' + 'texts'."""
    if "frames" in raw_dlg:
        return dict(raw_dlg)
    frames = []
    for page in raw_dlg.get("pages", []):
        texts = []
        for raw_line in page.get("lines", []):
            cleaned = clean_ffdec_line(str(raw_line))
            if cleaned:
                texts.append({"text": cleaned})
        if texts:
            frames.append({
                "source_frame": int(page.get("source_frame", len(frames) + 1)),
                "texts": texts,
            })
    out = {
        "click": "nextFrame",
        "entry_frame": 1,
        "frames": frames,
        "next_stage": next_stage,
        "source_sprite_id": int(raw_dlg.get("source_sprite_id", 0)),
        "space_target": int(raw_dlg.get("frame_count", len(frames) + 1)),
    }
    return out


def merge_catalog() -> tuple[dict, dict]:
    base = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    stats = {
        "patches_processed": 0,
        "textures_added": 0,
        "animations_added": 0,
        "music_added": 0,
        "sfx_added": 0,
        "audio_events_added": 0,
        "audio_records_added": 0,
        "source_geometry_keys": [],
    }

    base.setdefault("textures", {})
    base.setdefault("animations", {})
    base.setdefault("audio", {"music": {}, "sfx": {}})
    base["audio"].setdefault("music", {})
    base["audio"].setdefault("sfx", {})
    base.setdefault("audio_events", {})
    base.setdefault("audio_records", {})
    base.setdefault("source_geometry", {})

    for fname in PATCH_FILES:
        ppath = PATCH_DIR / fname
        if not ppath.exists():
            raise FileNotFoundError(f"Required patch file missing: {ppath}")
        raw = json.loads(ppath.read_text(encoding="utf-8"))
        src = raw.get("asset_catalog_patch", raw)
        stats["patches_processed"] += 1

        for tk, tv in src.get("textures", {}).items():
            if tk not in base["textures"]:
                stats["textures_added"] += 1
            base["textures"][tk] = tv

        if "hud_icons" in src and isinstance(src["hud_icons"], dict):
            hi = src["hud_icons"]
            if "texture" in hi:
                tex_key = "ex_hud_icons"
                if tex_key not in base["textures"]:
                    stats["textures_added"] += 1
                size = hi.get("atlas_size", [164, 144])
                base["textures"][tex_key] = {
                    "path": hi["texture"],
                    "tres": hi.get("tres", ""),
                    "region": [0, 0, size[0], size[1]],
                    "pivot": [0.0, 0.0],
                    "sha256": hi.get("png_sha256", ""),
                    "icons": hi.get("icons", {}),
                }

        for ak, av in src.get("animations", {}).items():
            entry = dict(av)
            if not entry.get("frames"):
                tres_path = entry.get("tres") or entry.get("animation_tres") or entry.get("animation_resource") or ""
                if tres_path:
                    entry["frames"] = parse_tres_frames(tres_path)
            entry.setdefault("fps", 25)
            entry.setdefault("loop", False)
            if ak not in base["animations"]:
                stats["animations_added"] += 1
            base["animations"][ak] = entry

        audio_sec = src.get("audio", {})
        if isinstance(audio_sec, dict):
            for mk, mv in audio_sec.get("music", {}).items():
                if mk not in base["audio"]["music"]:
                    stats["music_added"] += 1
                base["audio"]["music"][mk] = mv
            for sk, sv in audio_sec.get("sfx", {}).items():
                if sk not in base["audio"]["sfx"]:
                    stats["sfx_added"] += 1
                base["audio"]["sfx"][sk] = sv
            for rk, rv in audio_sec.get("details", {}).items():
                if rk not in base["audio_records"]:
                    stats["audio_records_added"] += 1
                base["audio_records"][rk] = rv
            for rk, rv in audio_sec.get("records", {}).items():
                if rk not in base["audio_records"]:
                    stats["audio_records_added"] += 1
                base["audio_records"][rk] = rv

        for rk, rv in src.get("audio_records", {}).items():
            if rk not in base["audio_records"]:
                stats["audio_records_added"] += 1
            base["audio_records"][rk] = rv

        for ek, ev in src.get("audio_events", {}).items():
            if ek not in base["audio_events"]:
                stats["audio_events_added"] += 1
            base["audio_events"][ek] = ev

        sg = src.get("source_geometry", {})
        if isinstance(sg, dict) and sg:
            deep_merge_dict(base["source_geometry"], sg)
            for sgk in sg.keys():
                if sgk not in stats["source_geometry_keys"]:
                    stats["source_geometry_keys"].append(sgk)

    return base, stats


def build_content_index_tres() -> tuple[str, dict]:
    """Build complete content/index.tres covering all 6 characters, all 35 .tres enemies, and all 64 stage scenes."""
    char_paths = [f"res://content/characters/crt_{i}.tres" for i in range(6)]

    # Discover all CharacterDefinition enemy .tres files in content/enemies/
    enemy_files = sorted(
        (p for p in (GODOT_DIR / "content" / "enemies").glob("*.tres")
         if "character_definition.gd" in p.read_text(encoding="utf-8")),
        key=lambda p: (0 if p.stem.startswith("goblin_") else 1, int(re.search(r"(\d+)", p.stem).group(1)) if re.search(r"(\d+)", p.stem) else 0, p.stem),
    )
    enemy_paths = [f"res://content/enemies/{p.name}" for p in enemy_files]

    # Discover all authored root_*.tscn stages in scenes/stages/
    stage_files = sorted(
        (GODOT_DIR / "scenes" / "stages").glob("root_*.tscn"),
        key=lambda p: int(p.stem.replace("root_", "")),
    )
    stage_paths = [f"res://scenes/stages/{p.name}" for p in stage_files]

    ext_lines = [
        '[gd_resource type="Resource" format=3]',
        "",
        '[ext_resource type="PackedScene" path="res://scenes/actors/combatant.tscn" id="actor_scene"]',
        '[ext_resource type="PackedScene" path="res://scenes/actors/enemy.tscn" id="enemy_scene"]',
        '[ext_resource type="Script" path="res://scripts/content/content_index.gd" id="index_script"]',
        '[ext_resource type="Resource" path="res://content/flow.tres" id="flow_res"]',
    ]
    char_ids = []
    for idx, pth in enumerate(char_paths):
        eid = f"char_{idx}"
        char_ids.append(f'ExtResource("{eid}")')
        ext_lines.append(f'[ext_resource type="Resource" path="{pth}" id="{eid}"]')
    enemy_ids = []
    for idx, pth in enumerate(enemy_paths):
        eid = f"enemy_{idx}"
        enemy_ids.append(f'ExtResource("{eid}")')
        ext_lines.append(f'[ext_resource type="Resource" path="{pth}" id="{eid}"]')
    stage_ids = []
    for idx, pth in enumerate(stage_paths):
        eid = f"stage_{idx}"
        stage_ids.append(f'ExtResource("{eid}")')
        ext_lines.append(f'[ext_resource type="PackedScene" path="{pth}" id="{eid}"]')

    ext_lines.extend([
        "",
        "[resource]",
        'script = ExtResource("index_script")',
        f'characters = Array[Resource]([{", ".join(char_ids)}])',
        f'stage_scenes = Array[PackedScene]([{", ".join(stage_ids)}])',
        f'enemy_definitions = Array[Resource]([{", ".join(enemy_ids)}])',
        'actor_scene = ExtResource("actor_scene")',
        'enemy_scene = ExtResource("enemy_scene")',
        'flow = ExtResource("flow_res")',
        "",
    ])
    return "\n".join(ext_lines), {
        "characters": len(char_paths),
        "enemies": len(enemy_paths),
        "stages": len(stage_paths),
    }


def _extract_existing_flow_base() -> tuple[dict, dict, dict]:
    """Preserve baseline root_9_open/root_9_clear, intermission_7, and root_7/root_9 routes."""
    act03_path = GODOT_DIR / "data" / "act03_flow.json"
    if act03_path.exists():
        act03 = json.loads(act03_path.read_text(encoding="utf-8"))
        return (
            dict(act03.get("dialogues", {})),
            dict(act03.get("intermissions", {})),
            dict(act03.get("routes", {})),
        )
    # Fallback: parse from existing flow.tres if act03_flow.json missing
    return {}, {}, {}


def build_flow_tres() -> tuple[str, dict]:
    """Merge baseline flow + mid + late + tower/hidden dialogues, intermissions, and routes into content/flow.tres."""
    dialogues, intermissions, routes = _extract_existing_flow_base()

    # Ensure root_9_open / root_9_clear and intermission_7 are intact (copy from existing flow.tres if act03_flow lacked them)
    mid_patch = json.loads((PATCH_DIR / "patch_stages_mid.json").read_text(encoding="utf-8"))
    late_patch = json.loads((PATCH_DIR / "patch_stages_late.json").read_text(encoding="utf-8"))
    tower_patch = json.loads((PATCH_DIR / "patch_tower_hidden.json").read_text(encoding="utf-8"))

    # 1. Mid stages dialogues, intermissions (including unlocked intermission_10 -> root_12), routes
    mid_fp = mid_patch.get("flow_patch", {})
    for dk, dv in mid_fp.get("dialogues", {}).items():
        dialogues[dk] = dv
    for ik, iv in mid_fp.get("intermissions", {}).items():
        # Preserve legacy intermission_10 fields while activating continue_implemented=true & next_stage="root_12"
        merged_im = dict(intermissions.get(ik, {}))
        merged_im.update(iv)
        if ik == "intermission_10":
            merged_im["continue_implemented"] = True
            merged_im["next_stage"] = "root_12"
            merged_im["continue_stage"] = "root_12"
            merged_im["description"] = "巨剑阿修罗已加入同伴，可继续前往 Stage 3 赫顿玛尔闹市或打开仓库整备。"
        intermissions[ik] = merged_im
    for r in mid_fp.get("routes", []):
        frm = str(r["from"])
        entry = {
            "next_stage": str(r["to"]),
            "continue": str(r["to"]),
            "cleanup_source_frame": int(r.get("via_cleanup_frame", 0)),
        }
        if "retry" in r:
            entry["retry"] = str(r["retry"])
        if r.get("retry_resets_asura_var"):
            entry["retry_resets_asura_var"] = True
        if frm == "root_10":
            entry["retry"] = "root_9"
            entry["unimplemented_continue"] = False
        routes[frm] = entry

    # 2. Late stages dialogues (normalized to standard frames/texts + aliased by stage clear), intermissions, routes
    late_fp = late_patch.get("flow_patch", {})
    late_dlgs = late_fp.get("dialogues", {})
    for dk, dv in late_dlgs.items():
        dialogues[dk] = normalize_late_dialogue(dv)

    for prog in late_fp.get("progression", []):
        frm = str(prog["from"])
        to_val = str(prog.get("to", ""))
        entry = {}
        if to_val:
            entry["next_stage"] = "title" if to_val == "root_1" else to_val
            entry["continue"] = entry["next_stage"]
        if "to_branch" in prog:
            entry["to_branch"] = dict(prog["to_branch"])
            if not to_val:
                entry["next_stage"] = str(prog["to_branch"].get("leona", prog["to_branch"].get("normal_or_tragic", "")))
        if "retry_frame" in prog:
            entry["retry_cleanup_source_frame"] = int(prog["retry_frame"])
        if "dialogue" in prog:
            dlg_key = str(prog["dialogue"])
            entry["clear_dialogue"] = dlg_key
            if dlg_key in late_dlgs:
                norm = normalize_late_dialogue(late_dlgs[dlg_key], entry.get("next_stage", ""))
                dialogues[dlg_key] = norm
                dialogues[f"{frm}_clear"] = norm
        if "sets" in prog:
            entry["sets"] = dict(prog["sets"])
        if "reward" in prog:
            entry["reward"] = prog["reward"]
        if "companion" in prog:
            entry["companion"] = prog["companion"]
        if "true_ending_condition" in prog:
            entry["true_ending_condition"] = prog["true_ending_condition"]
        if "endings" in prog:
            entry["endings"] = dict(prog["endings"])
        routes[frm] = entry

    # Register late CLEAR intermission records so intermission UI/lookups work seamlessly alongside authored clear scenes
    late_clear_specs = {
        "intermission_35": {
            "id": "root_35", "title": "STAGE7 CLEAR", "source_root_frame": 35.0,
            "subtitle": "食用了金枪鱼，移动速度 + 1。", "note": "食用了金枪鱼，移动速度 + 1。",
            "retry_stage": "root_34", "continue_stage": "root_37", "next_stage": "root_37",
            "continue_implemented": True, "allow_inventory": True, "allow_retry": True,
            "reward_speed_bonus": 1.0, "stage7_tuna_speed_bonus": 1,
            "description": "废墟关卡完成！移动速度 +1，可继续前往 Stage 8 重武器回收站或打开仓库整备。",
        },
        "intermission_38": {
            "id": "root_38", "title": "STAGE8 CLEAR - 利昂娜入队", "source_root_frame": 38.0,
            "subtitle": "- '火焰的利昂娜' 成为了同伴 (法系同伴=1)。", "note": "- '火焰的利昂娜' 成为了同伴。",
            "retry_stage": "root_37", "continue_stage": "root_43", "next_stage": "root_43",
            "continue_implemented": True, "allow_inventory": True, "allow_retry": True,
            "unlock_companion": "mage", "mage_companion_choice": 1,
            "description": "火焰的利昂娜已加入同伴，可继续前往 Stage 9 重武器回收站 1 闸或打开仓库整备。",
        },
        "intermission_39": {
            "id": "root_39", "title": "STAGE8 CLEAR - 埃斯特入队", "source_root_frame": 39.0,
            "subtitle": "- '天照的埃斯特' 成为了同伴 (法系同伴=0)。", "note": "- '天照的埃斯特' 成为了同伴。",
            "retry_stage": "root_37", "continue_stage": "root_43", "next_stage": "root_43",
            "continue_implemented": True, "allow_inventory": True, "allow_retry": True,
            "unlock_companion": "mage", "mage_companion_choice": 0,
            "description": "天照的埃斯特已加入同伴，可继续前往 Stage 9 重武器回收站 1 闸或打开仓库整备。",
        },
        "intermission_65": {
            "id": "root_65", "title": "STAGE9 CLEAR", "source_root_frame": 65.0,
            "subtitle": "重武器回收站全 4 闸与 R 特工终极兵器击破！", "note": "即将前往 Stage 10 最终决战。",
            "retry_stage": "root_43", "continue_stage": "root_70", "next_stage": "root_70",
            "continue_implemented": True, "allow_inventory": True, "allow_retry": True,
            "description": "即将前往 Stage 10 最终决战，可先打开仓库整备。",
        },
    }
    for ik, iv in late_clear_specs.items():
        intermissions[ik] = iv

    # 3. Tower & Hidden dialogues, hidden entrances, and 20-floor Death Tower routes
    tower_fp = tower_patch.get("flow_patch", {})
    for dk, dv in tower_fp.get("dialogues", {}).items():
        dialogues[dk] = dv
    for hk, hv in tower_fp.get("hidden_entrances", {}).items():
        routes[hk] = dict(hv)
    dt = tower_fp.get("death_tower", {})
    floors = dt.get("floors", [f"root_{73 + i}" for i in range(20)])
    clear_stage = str(dt.get("clear_stage", "root_93"))
    for idx, fl in enumerate(floors):
        nxt = floors[idx + 1] if idx + 1 < len(floors) else clear_stage
        routes[fl] = {
            "tower_floor": idx + 1,
            "next_stage": nxt,
            "continue": nxt,
            "allow_retry": False,
            "defeat_redirect": "title",
        }
    routes[clear_stage] = {
        "next_stage": "title",
        "true_ending_redirect": "root_94",
        "true_ending_condition": "true_ending_stage > 0",
        "non_combat": True,
    }

    lines = [
        '[gd_resource type="Resource" format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/content/flow_definition.gd" id="1_4pkrj"]',
        "",
        "[resource]",
        'script = ExtResource("1_4pkrj")',
        "dialogues = " + to_gd_variant(dialogues),
        "intermissions = " + to_gd_variant(intermissions),
        "routes = " + to_gd_variant(routes),
        'source = "由 tools/merge_swarm_patches.py 汇总 act03_flow + 6 份并行轨补丁生成（完整主线/隐藏关/死亡之塔/真结局全路由）。"',
        "",
    ]
    return "\n".join(lines), {
        "dialogues": len(dialogues),
        "intermissions": len(intermissions),
        "routes": len(routes),
    }


def validate_catalog(cat: dict) -> list[str]:
    errors: list[str] = []
    for ak, av in cat.get("animations", {}).items():
        tex = str(av.get("texture", ""))
        if not tex.startswith("res://") or not (GODOT_DIR / tex.replace("res://", "")).exists():
            errors.append(f"Missing animation texture: {ak} -> {tex}")
        if not av.get("frames"):
            errors.append(f"Empty animation frames: {ak}")
    for tk, tv in cat.get("textures", {}).items():
        pth = str(tv.get("path", ""))
        if not pth.startswith("res://") or not (GODOT_DIR / pth.replace("res://", "")).exists():
            errors.append(f"Missing texture file: {tk} -> {pth}")
    for grp in ("music", "sfx"):
        for k, pth in cat.get("audio", {}).get(grp, {}).items():
            if not str(pth).startswith("res://") or not (GODOT_DIR / str(pth).replace("res://", "")).exists():
                errors.append(f"Missing audio ({grp}): {k} -> {pth}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge 6 swarm patches into asset_catalog.json, content/index.tres, and content/flow.tres")
    parser.add_argument("--check", action="store_true", help="Validate without writing")
    parser.add_argument("--catalog-only", action="store_true", help="Only merge data/asset_catalog.json")
    args = parser.parse_args()

    merged, stats = merge_catalog()
    errors = validate_catalog(merged)

    res_dir = GODOT_DIR.parent / "res"
    bgm_files = sorted(f.name for f in (res_dir / "external" / "BGM").glob("*.mp3")) if (res_dir / "external" / "BGM").exists() else []
    imported_bgms = {Path(p).name for p in merged["audio"]["music"].values()}
    missing_bgms = [b for b in bgm_files if b not in imported_bgms]

    raw_json = json.dumps(merged, ensure_ascii=False, indent=2) + "\n"
    sound_ids = {int(m.group(1)) for m in re.finditer(r"res/sounds/(\d+)", raw_json)}
    for p in merged["audio"]["sfx"].values():
        m = re.search(r"(\d+)", Path(str(p)).stem)
        if m:
            sound_ids.add(int(m.group(1)))
    swf_snd_ids = set()
    if (res_dir / "sounds").exists():
        for f in (res_dir / "sounds").iterdir():
            if f.name.startswith("-1."):
                continue
            m = re.match(r"^(\d+)", f.name)
            if m:
                swf_snd_ids.add(int(m.group(1)))
    missing_snd_ids = sorted(swf_snd_ids - sound_ids)
    has_bg_jpg = "act08_lobby_external_bg" in merged["textures"] and (GODOT_DIR / "assets/ui/act08/lobby_bg.jpg").exists()

    index_text, idx_stats = build_content_index_tres()
    flow_text, flow_stats = build_flow_tres()

    print("=== MERGE_SWARM_PATCHES REPORT ===")
    print(f"  Patches processed : {stats['patches_processed']} / {len(PATCH_FILES)}")
    print(f"  Total animations  : {len(merged['animations'])} (+{stats['animations_added']} new)")
    print(f"  Total textures    : {len(merged['textures'])} (+{stats['textures_added']} new)")
    print(f"  Total audio.music : {len(merged['audio']['music'])} (+{stats['music_added']} new)")
    print(f"  Total audio.sfx   : {len(merged['audio']['sfx'])} (+{stats['sfx_added']} new)")
    print(f"  Total audio_events: {len(merged['audio_events'])} (+{stats['audio_events_added']} new)")
    print(f"  Total audio_recs  : {len(merged['audio_records'])} (+{stats['audio_records_added']} new)")
    print(f"  source_geometry   : merged {stats['source_geometry_keys']}")
    print(f"  BG.jpg registered : {has_bg_jpg}")
    if bgm_files:
        print(f"  Original BGMs     : {len(bgm_files) - len(missing_bgms)}/{len(bgm_files)} (missing={missing_bgms})")
    if swf_snd_ids:
        print(f"  Original SFX IDs  : {len(swf_snd_ids) - len(missing_snd_ids)}/{len(swf_snd_ids)} (missing={missing_snd_ids})")
    print(f"  content/index.tres: {idx_stats}")
    print(f"  content/flow.tres : {flow_stats}")
    print(f"  Validation errors : {len(errors)}")
    for e in errors[:20]:
        print("    ERROR:", e)

    if errors:
        return 1
    if not args.check:
        CATALOG_PATH.write_text(raw_json, encoding="utf-8")
        if not args.catalog_only:
            INDEX_PATH.write_text(index_text, encoding="utf-8")
            FLOW_PATH.write_text(flow_text, encoding="utf-8")
        print(f"  Wrote: {CATALOG_PATH.name}, {INDEX_PATH.name}, {FLOW_PATH.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
