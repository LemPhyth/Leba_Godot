"""Reproducible asset importer for the Companions & Equipment Effects module.

Strictly writes inside this worktree only:
  - assets/audio/companions/*
  - assets/atlases/companions/*
  - generated/animations/companions/*.tres
  - data/patches/patch_companions_equip.json

NEVER modifies data/asset_catalog.json, project.godot, or source files in ../res/ or ../leba/.
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import shutil
import subprocess
import tempfile
from pathlib import Path
from PIL import Image

PROJECT = Path(__file__).resolve().parents[1]
WORKSPACE = PROJECT.parent
SOURCES = WORKSPACE / "res"
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"
FFDEC = WORKSPACE / "tools" / "swf" / "vendor" / "ffdec"
EXPECTED_SWF_SHA256 = "afef4c43153780e9140eca7234b5af26c4a751596efefeb071d35428435a909d"

ASSETS_ATLAS = PROJECT / "assets" / "atlases" / "companions"
ASSETS_AUDIO = PROJECT / "assets" / "audio" / "companions"
GEN_ANIMS = PROJECT / "generated" / "animations" / "companions"
PATCH_PATH = PROJECT / "data" / "patches" / "patch_companions_equip.json"

BOUNDS_HELPER = r'''
import java.io.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.DefineSpriteTag;
import com.jpexs.decompiler.flash.tags.base.BoundedTag;
import com.jpexs.decompiler.flash.types.RECT;
class CompBounds {
 public static void main(String[] args) throws Exception {
  SWF swf = new SWF(new FileInputStream(args[0]), false);
  for (int i = 1; i < args.length; i++) {
   int id = Integer.parseInt(args[i]);
   BoundedTag tag = (BoundedTag) swf.getCharacter(id);
   RECT r = tag.getRectWithStrokes();
   RECT f = tag.getRectWithFilters();
   RECT d = f;
   if (tag instanceof DefineSpriteTag) {
    d = ((DefineSpriteTag) tag).getTimeline().getDisplayRectWithFilters();
   }
   System.out.printf("BOUNDS %d %d %d %d %d %d %d %d %d %d %d %d %d%n",
    id,
    r.Xmin, r.Ymin, r.Xmax, r.Ymax,
    f.Xmin, f.Ymin, f.Xmax, f.Ymax,
    d.Xmin, d.Ymin, d.Xmax, d.Ymax);
  }
 }
}
'''

# Audio assets assigned exclusively to worker-companions-equip (5 original SFX)
AUDIO_SPECS = {
    "sfx_crt3_gugu": ("sounds/3_구구.mp3", "3_gugu.mp3", 3, "crt_3 Pigeon avatar (웨펀압==4) slash cue (DefineSprite_1481/1489/1496)"),
    "sfx_comp_garder_7514": ("sounds/7514.mp3", "7514.mp3", 7514, "Companion 2 Garder normal slash entry (8391 f58)"),
    "sfx_comp_garder_7523": ("sounds/7523.mp3", "7523.mp3", 7523, "Companion 2 Garder finisher impact (8391 f94 inPoint=0.08617s, f400)"),
    "sfx_comp_garder_7548": ("sounds/7548.mp3", "7548.mp3", 7548, "Companion 2 Garder enhanced slash hit (8391 f358..386)"),
    "sfx_comp_garder_7553": ("sounds/7553.mp3", "7553.mp3", 7553, "Companion 2 Garder enhanced slash climax (8391 f391)"),
}

# Static HUD icons (cropped RGBA PNGs)
HUD_ICON_SPECS = {
    "comp_icon_asura": (7576, 1, "Companion 1 Asura HUD icon (7576)"),
    "comp_icon_garder": (8137, 1, "Companion 2 Farmer Garder HUD icon (8137)"),
    "comp_icon_esther": (8631, 1, "Companion 3 Esther HUD icon (8631 f1)"),
    "comp_icon_leona": (8631, 3, "Companion 3 Leona HUD icon (8631 f3)"),
    "comp_icon_fred": (10032, 1, "Companion 4 Hidden Fred HUD icon (10032 f1)"),
}

# Sprite animations: key -> (source_sprite_id, frame_list, loop, parent_offset_px, description)
ANIMATION_SPECS = {
    # 4 Companions
    "comp_asura_normal": (8391, list(range(2, 55)), False, [0.0, 0.0], "Companion 1 Asura normal (8391 f2..54)"),
    "comp_asura_enhanced": (8391, list(range(110, 163)), False, [0.0, 0.0], "Companion 1 Asura enhanced (8391 f110..162)"),
    "comp_garder_normal": (8391, list(range(55, 110)), False, [0.0, 0.0], "Companion 2 Garder normal (8391 f55..109)"),
    "comp_garder_slash": (8391, list(range(352, 415)), False, [0.0, 0.0], "Companion 2 Garder slash (8391 f352..414)"),
    "comp_esther": (8391, list(range(163, 238)), False, [0.0, 0.0], "Companion 3 Esther (8391 f163..237)"),
    "comp_leona": (8391, list(range(238, 352)), False, [0.0, 0.0], "Companion 3 Leona (8391 f238..351)"),
    "comp_fred_body": (10028, list(range(2, 27)), False, [0.0, 0.0], "Companion 4 Hidden Fred entry/stance/exit (10028 f2..26)"),
    "comp_fred_storm_1": (10025, list(range(1, 61)), False, [-8.8, -135.3], "Companion 4 Hidden Fred blade storm phase 1 (10025 f1..60)"),
    "comp_fred_storm_2": (10025, list(range(61, 93)), False, [-8.8, -135.3], "Companion 4 Hidden Fred blade storm phase 2 (10025 f61..92)"),
    "comp_fred_storm_3": (10025, list(range(93, 121)), False, [-8.8, -135.3], "Companion 4 Hidden Fred blade storm phase 3 (10025 f93..120)"),
    "comp_fred_storm_4": (10025, list(range(121, 149)), False, [-8.8, -135.3], "Companion 4 Hidden Fred blade storm phase 4 (10025 f121..148)"),
    # Equipment Combat Effects
    "equip_ice_needle": (691, list(range(1, 23)), False, [0.0, 0.0], "crt_0 w5 10% Ice Needle (691)"),
    "equip_explosion": (731, list(range(2, 67)), False, [0.0, 0.0], "crt_2 w1/w9 & crt_3 w4/w9 Explosion (731)"),
    "equip_fire_blast": (1443, list(range(1, 9)), False, [0.0, 0.0], "crt_3 w9 10% Fire Blast (1443)"),
    "equip_light_flame": (1236, list(range(1, 11)), False, [0.0, 0.0], "crt_3 w4/w9 Light Flame (1236)"),
    "equip_tombstone": (723, list(range(1, 33)), False, [0.0, 0.0], "crt_2 w5 44% Tombstone (724/723)"),
    "equip_dark_thunderbolt": (1155, list(range(1, 50)), False, [0.0, 0.0], "crt_2 w5 44% on-hurt Dark Thunderbolt (1155)"),
    "equip_lava": (551, list(range(1, 14)), False, [0.0, 0.0], "crt_2 w9 8% Lava (552/551)"),
    "equip_earthquake_wave": (617, list(range(1, 25)), False, [0.0, 0.0], "crt_2 w6 & crt_3 w2 Earthquake Shockwave (617)"),
    "equip_lightning": (964, list(range(1, 14)), False, [0.0, 0.0], "crt_3 w7 20% Shock Lightning (965/964)"),
    "equip_fury_burst": (654, list(range(1, 36)), False, [0.0, 0.0], "crt_2 w8 30% Secondary Fury & n3 1% Fury (654)"),
    "equip_demon_clone": (1013, list(range(1, 21)), False, [0.0, 0.0], "crt_3 w8 Demon Clone (1013)"),
    "equip_kalla_aura": (4523, list(range(1, 10)), True, [0.0, 0.0], "r8 Kalla Black Flame contact ring (4524/4523)"),
    "equip_secret_weapon_crt3": (152, [11], True, [0.0, 0.0], "secretweapon visual override for crt_3 (152 f11)"),
    "equip_secret_weapon_crt2": (3800, [11], True, [0.0, 0.0], "secretweapon visual override for crt_2 (3800 f11)"),
}


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sprite_dir(ident: int) -> Path:
    candidates = [
        p
        for p in (SOURCES / "sprites").glob(f"DefineSprite_{ident}*")
        if p.name == f"DefineSprite_{ident}" or p.name.startswith(f"DefineSprite_{ident}_")
    ]
    if len(candidates) != 1:
        raise FileNotFoundError(f"Expected 1 sprite folder for {ident}, got {candidates}")
    return candidates[0]


def query_bounds(ids: list[int]) -> dict[int, dict]:
    with tempfile.TemporaryDirectory(prefix="leba_comp_bounds_") as td:
        helper = Path(td) / "CompBounds.java"
        helper.write_text(BOUNDS_HELPER, encoding="utf-8")
        cp = str(FFDEC / "ffdec.jar") + os.pathsep + str(FFDEC / "lib" / "*")
        cmd = ["java", "-Xmx2g", "-Djava.awt.headless=true", "-cp", cp, str(helper), str(SWF)] + [str(i) for i in sorted(set(ids))]
        res = subprocess.run(cmd, cwd=WORKSPACE, capture_output=True, text=True, encoding="utf-8", errors="replace")
        if res.returncode != 0:
            raise RuntimeError(f"Bounds query failed:\n{res.stdout}\n{res.stderr}")
        out = {}
        for line in res.stdout.splitlines():
            if line.startswith("BOUNDS "):
                vals = list(map(int, line.split()[1:]))
                out[vals[0]] = {
                    "stroke_twips": vals[1:5],
                    "filter_twips": vals[5:9],
                    "display_twips": vals[9:13],
                }
        return out


def pick_matching_rect(ident: int, size: tuple[int, int], bounds_map: dict[int, dict]) -> list[int]:
    entry = bounds_map[ident]
    for key in ("filter_twips", "display_twips", "stroke_twips"):
        rect = entry[key]
        exp = (math.ceil((rect[2] - rect[0]) / 20.0), math.ceil((rect[3] - rect[1]) / 20.0))
        if exp == size:
            return rect
    # Allow 1px rounding tolerance if Flash filter halo rounded up
    for key in ("filter_twips", "display_twips", "stroke_twips"):
        rect = entry[key]
        exp = (math.ceil((rect[2] - rect[0]) / 20.0), math.ceil((rect[3] - rect[1]) / 20.0))
        if abs(exp[0] - size[0]) <= 2 and abs(exp[1] - size[1]) <= 2:
            return rect
    raise ValueError(f"Bounds mismatch for sprite {ident}: image {size} vs {entry}")


def format_gd_num(val: float) -> str:
    if isinstance(val, int) or float(val).is_integer():
        return f"{float(val):.1f}"
    return f"{round(float(val), 6)}"


def write_source_animation_tres(key: str, texture_res_path: str, descriptors: list[dict], loop: bool, source_desc: str) -> Path:
    GEN_ANIMS.mkdir(parents=True, exist_ok=True)
    out_path = GEN_ANIMS / f"{key}.tres"
    frame_blocks = []
    for d in descriptors:
        ab = ", ".join(format_gd_num(v) for v in d["alpha_bounds"])
        pv = ", ".join(format_gd_num(v) for v in d["pivot"])
        rg = ", ".join(format_gd_num(v) for v in d["region"])
        sc = ", ".join(format_gd_num(v) for v in d["source_crop"])
        sf = format_gd_num(d["source_frame"])
        frame_blocks.append(
            "{\n"
            f'"alpha_bounds": [{ab}],\n'
            f'"pivot": [{pv}],\n'
            f'"region": [{rg}],\n'
            f'"source_crop": [{sc}],\n'
            f'"source_frame": {sf}\n'
            "}"
        )
    frames_str = ", ".join(frame_blocks)
    content = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_sa"]\n'
        f'[ext_resource type="Texture2D" path="{texture_res_path}" id="2_tex"]\n\n'
        "[resource]\n"
        'script = ExtResource("1_sa")\n'
        f'identifier = "{key}"\n'
        'texture = ExtResource("2_tex")\n'
        f"frames = Array[Dictionary]([{frames_str}])\n"
        f"loop = {'true' if loop else 'false'}\n"
        f'source = "{source_desc}"\n'
    )
    out_path.write_text(content, encoding="utf-8")
    return out_path


def pack_animation(key: str, spec: tuple, bounds_map: dict[int, dict]) -> tuple[dict, Path]:
    ident, sequence, loop, offset, desc = spec
    sdir = sprite_dir(ident)
    frames = []
    size = None
    for fnum in sequence:
        fp = sdir / f"{fnum}.png"
        if not fp.is_file():
            raise FileNotFoundError(f"Missing frame {fp} for {key}")
        with Image.open(fp) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        if size is not None and rgba.size != size:
            raise ValueError(f"Canvas mismatch inside {ident}: {rgba.size} != {size}")
        size = rgba.size
        frames.append((fnum, rgba))

    rect = pick_matching_rect(ident, size, bounds_map)
    pad = 2
    max_atlas_w = 4096

    # Deduplicate identical cropped tiles by SHA-256 while preserving every source_frame & pivot!
    unique_tiles: list[tuple[Image.Image, int, int]] = []
    tile_index_by_hash: dict[str, int] = {}
    frame_meta = []
    for fnum, rgba in frames:
        box = rgba.getchannel("A").getbbox()
        crop = box if box is not None else (0, 0, 1, 1)
        cropped = rgba.crop(crop)
        tile_hash = hashlib.sha256(
            f"{cropped.size[0]}x{cropped.size[1]}:".encode() + cropped.tobytes()
        ).hexdigest()
        if tile_hash not in tile_index_by_hash:
            tile_index_by_hash[tile_hash] = len(unique_tiles)
            unique_tiles.append((cropped, cropped.size[0], cropped.size[1]))
        frame_meta.append((fnum, crop, box, tile_index_by_hash[tile_hash]))

    # Shelf-pack unique tiles (sorted by height desc for compact atlases)
    order = sorted(range(len(unique_tiles)), key=lambda i: (-unique_tiles[i][2], -unique_tiles[i][1]))
    placements: dict[int, tuple[int, int]] = {}
    sx = 0
    sy = 0
    row_h = 0
    atlas_w = 0
    for idx in order:
        _, tw, th = unique_tiles[idx]
        cw = tw + pad * 2
        ch = th + pad * 2
        if cw > max_atlas_w:
            raise ValueError(f"Single tile exceeds {max_atlas_w}px for {key}: {cw}")
        if sx + cw > max_atlas_w:
            sx = 0
            sy += row_h
            row_h = 0
        placements[idx] = (sx + pad, sy + pad)
        sx += cw
        row_h = max(row_h, ch)
        atlas_w = max(atlas_w, sx)
    atlas_h = sy + row_h
    if atlas_h > 4096:
        raise ValueError(f"Atlas height exceeds 4096px for {key}: {atlas_w}x{atlas_h}")

    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))
    for idx, (tile_img, _, _) in enumerate(unique_tiles):
        px, py = placements[idx]
        atlas.paste(tile_img, (px, py))

    ASSETS_ATLAS.mkdir(parents=True, exist_ok=True)
    out_png = ASSETS_ATLAS / f"{key}.png"
    atlas.save(out_png, compress_level=9)
    tex_res = "res://" + out_png.relative_to(PROJECT).as_posix()

    descriptors = []
    for fnum, crop, alpha_box, tidx in frame_meta:
        px, py = placements[tidx]
        w = crop[2] - crop[0]
        h = crop[3] - crop[1]
        pivot = [
            round(-rect[0] / 20.0 - crop[0] - offset[0], 6),
            round(-rect[1] / 20.0 - crop[1] - offset[1], 6),
        ]
        alpha_bounds = (
            [
                round(alpha_box[0] - crop[0] - pivot[0], 6),
                round(alpha_box[1] - crop[1] - pivot[1], 6),
                round(alpha_box[2] - alpha_box[0], 6),
                round(alpha_box[3] - alpha_box[1], 6),
            ]
            if alpha_box is not None
            else [0.0, 0.0, 0.0, 0.0]
        )
        descriptors.append(
            {
                "region": [px, py, w, h],
                "pivot": pivot,
                "source_frame": fnum,
                "alpha_bounds": alpha_bounds,
                "source_crop": list(crop),
            }
        )

    source_desc = f"patch_companions_equip.animations.{key}; {desc}"
    tres_path = write_source_animation_tres(key, tex_res, descriptors, loop, source_desc)

    meta = {
        "texture": tex_res,
        "tres": "res://" + tres_path.relative_to(PROJECT).as_posix(),
        "fps": 25,
        "loop": loop,
        "source_sprite_id": ident,
        "source_frame_sequence": sequence,
        "unique_tiles": len(unique_tiles),
        "atlas_size": [atlas_w, atlas_h],
        "parent_offset_px": offset,
        "source_bounds_twips": rect,
        "frames": descriptors,
        "output": {
            "path": out_png.relative_to(PROJECT).as_posix(),
            "sha256": sha256(out_png),
            "bytes": out_png.stat().st_size,
        },
    }
    return meta, out_png


def import_hud_icons(bounds_map: dict[int, dict]) -> dict[str, dict]:
    ASSETS_ATLAS.mkdir(parents=True, exist_ok=True)
    out = {}
    for key, (ident, frame_num, desc) in HUD_ICON_SPECS.items():
        fp = sprite_dir(ident) / f"{frame_num}.png"
        with Image.open(fp) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        rect = pick_matching_rect(ident, rgba.size, bounds_map)
        crop = rgba.getchannel("A").getbbox()
        if crop is None:
            raise ValueError(f"Empty HUD icon {key}")
        out_png = ASSETS_ATLAS / f"{key}.png"
        rgba.crop(crop).save(out_png, compress_level=9)
        res_path = "res://" + out_png.relative_to(PROJECT).as_posix()
        out[key] = {
            "path": res_path,
            "source_id": ident,
            "source_frame": frame_num,
            "region": [0, 0, crop[2] - crop[0], crop[3] - crop[1]],
            "pivot": [round(-rect[0] / 20.0 - crop[0], 6), round(-rect[1] / 20.0 - crop[1], 6)],
            "description": desc,
            "output": {
                "path": out_png.relative_to(PROJECT).as_posix(),
                "sha256": sha256(out_png),
                "bytes": out_png.stat().st_size,
            },
        }
    return out


def import_audio() -> dict[str, dict]:
    ASSETS_AUDIO.mkdir(parents=True, exist_ok=True)
    out = {}
    for alias, (src_rel, dst_name, sound_id, desc) in AUDIO_SPECS.items():
        src = SOURCES / src_rel
        if not src.is_file():
            raise FileNotFoundError(f"Missing source audio: {src}")
        dst = ASSETS_AUDIO / dst_name
        shutil.copy2(src, dst)
        out[alias] = {
            "path": "res://" + dst.relative_to(PROJECT).as_posix(),
            "sound_id": sound_id,
            "source_path": src.relative_to(WORKSPACE).as_posix(),
            "source_sha256": sha256(src),
            "description": desc,
            "output": {
                "path": dst.relative_to(PROJECT).as_posix(),
                "sha256": sha256(dst),
                "bytes": dst.stat().st_size,
            },
        }
    return out


def main() -> None:
    if sha256(SWF) != EXPECTED_SWF_SHA256:
        raise ValueError("Original SWF checksum mismatch!")

    all_ids = [s[0] for s in ANIMATION_SPECS.values()] + [s[0] for s in HUD_ICON_SPECS.values()]
    bounds_map = query_bounds(all_ids)

    audio_meta = import_audio()
    icon_meta = import_hud_icons(bounds_map)
    anim_meta = {}
    for key, spec in ANIMATION_SPECS.items():
        meta, _ = pack_animation(key, spec, bounds_map)
        anim_meta[key] = meta
        print(f"Packed {key}: {meta['atlas_size'][0]}x{meta['atlas_size'][1]} ({len(meta['frames'])}f, {meta['unique_tiles']} unique)")

    patch = {
        "module": "companions_equip",
        "owner": "worker-companions-equip",
        "swf_sha256": EXPECTED_SWF_SHA256,
        "audio": {
            "sfx": {alias: row["path"] for alias, row in audio_meta.items()},
            "details": audio_meta,
        },
        "textures": icon_meta,
        "animations": anim_meta,
        "prefabs": {
            "companions": {
                "asura_normal": "res://scenes/effects/companions/asura_normal.tscn",
                "asura_enhanced": "res://scenes/effects/companions/asura_enhanced.tscn",
                "garder_normal": "res://scenes/effects/companions/garder_normal.tscn",
                "garder_slash": "res://scenes/effects/companions/garder_slash.tscn",
                "esther": "res://scenes/effects/companions/esther.tscn",
                "leona": "res://scenes/effects/companions/leona.tscn",
                "hidden_fred": "res://scenes/effects/companions/hidden_fred.tscn",
            },
            "hud": {
                "companion_hud": "res://scenes/ui/companion_hud.tscn",
            },
            "equipment_effects": {
                "gaebolg_punch": "res://scenes/effects/crt5/gaebolg_punch.tscn",
                "ice_needle": "res://scenes/effects/companions/fx_ice_needle.tscn",
                "explosion": "res://scenes/effects/companions/fx_explosion.tscn",
                "fire_blast": "res://scenes/effects/companions/fx_fire_blast.tscn",
                "light_flame": "res://scenes/effects/companions/fx_light_flame.tscn",
                "tombstone": "res://scenes/effects/companions/fx_tombstone.tscn",
                "dark_thunderbolt": "res://scenes/effects/companions/fx_dark_thunderbolt.tscn",
                "lava": "res://scenes/effects/companions/fx_lava.tscn",
                "earthquake_wave": "res://scenes/effects/companions/fx_earthquake_wave.tscn",
                "lightning": "res://scenes/effects/companions/fx_lightning.tscn",
                "fury_burst": "res://scenes/effects/companions/fx_fury_burst.tscn",
                "demon_clone": "res://scenes/effects/companions/fx_demon_clone.tscn",
                "kalla_aura": "res://scenes/effects/companions/fx_kalla_aura.tscn",
                "sword_wave_gugu": "res://scenes/effects/companions/fx_sword_wave_gugu.tscn",
                "secret_weapon_overlay": "res://scenes/effects/companions/fx_secret_weapon_overlay.tscn",
            },
            "showcase": "res://scenes/effects/companions/companions_showcase.tscn",
        },
        "integration_hooks": {
            "companion_manager": {
                "script": "res://scripts/combat/companions/companion_manager.gd",
                "class_name": "CompanionManager",
                "methods": [
                    "configure(profile, stage_context)",
                    "handle_input(commands)",
                    "try_summon(slot, player_state, mp_available)",
                    "step_tick(enemies, player_state, audio)",
                    "snapshot()",
                ],
                "input_keys": ["companion_1", "companion_2", "companion_3", "companion_4"],
            },
            "companion_hud": {
                "scene": "res://scenes/ui/companion_hud.tscn",
                "script": "res://scripts/combat/companions/companion_hud.gd",
                "methods": ["sync_from_manager(manager_snapshot)"],
            },
            "equipment_effect_engine": {
                "script": "res://scripts/combat/equipment_effects/equipment_effect_engine.gd",
                "class_name": "EquipmentEffectEngine",
                "methods": [
                    "configure(bonuses, profile)",
                    "on_attack(context)",
                    "on_hit_enemy(context)",
                    "on_player_hurt(context)",
                    "on_kill(context)",
                    "on_skill_cast(context)",
                    "modify_cooldown(skill_id, base_frames, context)",
                    "modify_damage(base_damage, context)",
                    "step_tick(context)",
                ],
            },
            "settlement_rules": {
                "script": "res://scripts/core/settlement_rules.gd",
                "class_name": "SettlementRules",
                "methods": [
                    "apply_stage_victory(profile, stage_id, context)",
                    "apply_tower_clear(profile, context)",
                    "roll_enemy_drops(profile, stage_id, enemy_id, context)",
                    "is_naked_loadout(profile, character_id)",
                    "compute_drop_chance(base_prob, step_prob, difficulty, moretb, is_final_ship_boss)",
                ],
            },
        },
    }

    PATCH_PATH.parent.mkdir(parents=True, exist_ok=True)
    PATCH_PATH.write_text(json.dumps(patch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote patch manifest: {PATCH_PATH} ({len(audio_meta)} SFX, {len(icon_meta)} icons, {len(anim_meta)} animations)")


if __name__ == "__main__":
    main()
