"""Reproducible importer for worker-avatars-ui:
1. crt_0 ~ crt_4 full avatar sets (av2..av6, including Jar Head) -> assets/atlases/avatars/ & generated/animations/avatars/
2. Wing mid-beat frame act08_wing_f2.png -> assets/ui/act08/act08_wing_f2.png (leaving f1 & f3 untouched)
3. Lobby external background BG.jpg -> assets/ui/act08/lobby_bg.jpg
4. 3 UI extra SFX (3063, 3277, 3282) -> assets/audio/ui_extra/ui_{3063,3277,3282}.mp3
5. Patch manifest -> data/patches/patch_avatars_ui.json (strictly never touches data/asset_catalog.json)

Read-only inputs: ../leba/雷巴的冒险EX.swf, ../res/, data/asset_catalog.json.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image

sys.dont_write_bytecode = True

TOOLS = Path(__file__).resolve().parent
PROJECT = TOOLS.parent
WORKSPACE = PROJECT.parent
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"
SOURCES = WORKSPACE / "res"
FFDEC = WORKSPACE / "tools" / "swf" / "vendor" / "ffdec"
CATALOG_PATH = PROJECT / "data" / "asset_catalog.json"

ATLAS_OUT_DIR = PROJECT / "assets" / "atlases" / "avatars"
ANIM_TRES_OUT_DIR = PROJECT / "generated" / "animations" / "avatars"
UI_ACT08_DIR = PROJECT / "assets" / "ui" / "act08"
AUDIO_UI_DIR = PROJECT / "assets" / "audio" / "ui_extra"
PATCH_PATH = PROJECT / "data" / "patches" / "patch_avatars_ui.json"

# Exact verified SWF selector pages per (character, avatar_slot) extracted from res/scripts/DefineSprite_*
# Notes:
# - crt_0 av3 = Jar Head (항모); crt_1..crt_4 av5 = Jar Head (항모)
# - av6 = 2nd Awakening / 4th-gen Sky Set (스핏4차 / 렌저4차 / 버석4차 / 웨펀4차)
# - crt_4 shares 웨펀압 (23, 46, 55, 163, 6392, 6412)
AVATAR_SELECTORS: dict[str, dict[int, dict[int, int]]] = {
    "crt_0": {
        2: {3572: 2, 3588: 2, 3597: 2, 3602: 2, 3610: 2, 3620: 2, 3631: 2, 3641: 2, 3650: 2, 3659: 2, 3674: 2, 3678: 2, 3688: 2, 3694: 2, 3703: 2, 3761: 2},
        3: {3602: 3, 3631: 3},  # Jar Head (항모)
        4: {3572: 4, 3588: 4, 3597: 4, 3602: 4, 3610: 4, 3620: 4, 3631: 5, 3641: 4, 3650: 4, 3659: 4, 3674: 6, 3678: 6, 3688: 4, 3694: 3, 3703: 4},
        5: {3572: 6, 3588: 7, 3597: 6, 3602: 5, 3610: 6, 3620: 7, 3631: 8, 3641: 6, 3650: 6, 3659: 6, 3674: 11, 3678: 11, 3688: 6, 3694: 4, 3703: 6},
        6: {3572: 7, 3588: 8, 3597: 7, 3602: 6, 3610: 7, 3620: 8, 3631: 10, 3641: 7, 3650: 7, 3659: 7, 3674: 13, 3678: 13, 3688: 7, 3694: 5, 3703: 7},
    },
    "crt_1": {
        2: {3572: 3, 3588: 3, 3597: 3, 3610: 3, 3620: 3, 3641: 3, 3650: 3, 3659: 3, 3674: 3, 3678: 3, 3688: 3, 3703: 3, 3713: 2, 3725: 2, 3730: 2, 3735: 2, 3740: 2, 3745: 2, 3750: 2, 3755: 2, 3758: 2, 3761: 3, 3763: 2, 3768: 2},
        3: {3588: 5, 3620: 5, 3713: 3, 3725: 3, 3768: 3},
        4: {3572: 5, 3588: 6, 3597: 5, 3610: 5, 3620: 6, 3641: 5, 3650: 5, 3659: 5, 3674: 10, 3678: 10, 3688: 5, 3703: 5, 3713: 4, 3725: 4, 3730: 3, 3735: 3, 3740: 3, 3745: 3, 3750: 3, 3755: 3, 3758: 3, 3768: 4},
        5: {3713: 5, 3725: 5, 3768: 5},  # Jar Head (항모)
        6: {3572: 8, 3588: 9, 3597: 8, 3610: 8, 3620: 9, 3641: 8, 3650: 8, 3659: 8, 3674: 14, 3678: 14, 3688: 8, 3703: 8, 3713: 6, 3725: 6, 3730: 4, 3735: 4, 3740: 4, 3745: 4, 3750: 4, 3755: 4, 3768: 6},
    },
    "crt_2": {
        2: {23: 2, 46: 2, 55: 2, 3631: 4, 3674: 4, 3678: 4, 3773: 2, 3785: 2, 3807: 2, 3814: 2},
        3: {23: 4, 46: 4, 55: 4, 3631: 6, 3674: 7, 3678: 7, 3773: 3, 3785: 3, 3807: 3, 3814: 3},
        4: {23: 5, 46: 5, 55: 5, 3631: 7, 3674: 8, 3678: 8, 3785: 4, 3807: 4, 3814: 4},
        5: {3631: 3, 3785: 5, 3807: 5},  # Jar Head (항모)
        6: {23: 8, 46: 9, 55: 7, 3631: 9, 3674: 12, 3678: 12, 3785: 6, 3807: 6, 3814: 5},
    },
    "crt_3": {
        2: {23: 3, 46: 3, 55: 3, 67: 2, 156: 2, 163: 2, 3674: 5, 3678: 5, 3823: 2},
        3: {23: 6, 46: 6, 55: 6, 67: 3, 156: 3, 163: 3, 3674: 9, 3678: 9, 3823: 3},
        4: {46: 7, 67: 4, 3823: 4},
        5: {67: 5, 3823: 5},  # Jar Head (항모)
        6: {23: 7, 46: 8, 67: 6, 163: 4, 3823: 6},
    },
    "crt_4": {
        2: {23: 3, 46: 3, 55: 3, 163: 2},
        3: {23: 6, 46: 6, 55: 6, 163: 3},
        4: {46: 7},
        5: {6392: 2, 6412: 2},  # Jar Head (항모)
        6: {23: 7, 46: 8, 163: 4},
    },
}

# Core combat body animations exported for each character across av2..av6
# Tuple: (catalog_base_key, canonical_suffix)
CORE_ANIMS: dict[str, list[tuple[str, str]]] = {
    "crt_0": [
        ("player_idle", "idle"),
        ("player_move", "move"),
        ("player_basic", "basic"),
        ("player_skill", "skill"),
        ("crt0_skill_s", "skill_s"),
        ("crt0_jump", "jump"),
        ("player_hit", "hit"),
        ("crt0_dead", "dead"),
    ],
    "crt_1": [
        ("crt1_idle", "idle"),
        ("crt1_move", "move"),
        ("crt1_basic", "basic"),
        ("crt1_skill_s", "skill_s"),
        ("crt1_skill_d", "skill_d"),
        ("crt1_jump", "jump"),
        ("crt1_hit", "hit"),
        ("crt1_dead", "dead"),
    ],
    "crt_2": [
        ("crt2_idle", "idle"),
        ("crt2_move", "move"),
        ("crt2_basic", "basic"),
        ("crt2_skill_z", "skill_z"),
        ("crt2_skill_d", "skill_d"),
        ("crt2_jump", "jump"),
        ("crt2_hit", "hit"),
        ("crt2_dead", "dead"),
    ],
    "crt_3": [
        ("crt3_idle", "idle"),
        ("crt3_move", "move"),
        ("crt3_basic1", "basic1"),
        ("crt3_skill_s1", "skill_s1"),
        ("crt3_skill_d1", "skill_d1"),
        ("crt3_jump", "jump"),
        ("crt3_hit", "hit"),
        ("crt3_dead", "dead"),
    ],
    "crt_4": [
        ("crt4_idle", "idle"),
        ("crt4_move", "move"),
        ("crt4_basic", "basic"),
        ("crt4_cast", "cast"),
        ("crt4_skill_z", "skill_z"),
        ("crt4_jump", "jump"),
        ("crt4_hit", "hit"),
        ("crt4_dead", "dead"),
    ],
}

# Base selector freezes per character (matches existing render_profiles in asset_catalog.json)
BASE_FREEZES: dict[str, dict[int, int]] = {
    "crt_0": {sid: 1 for sid in [3572, 3588, 3597, 3602, 3610, 3620, 3631, 3632, 3641, 3650, 3659, 3674, 3678, 3679, 3688, 3694, 3703, 3725, 3761, 3763, 4543, 4632, 4634, 4765, 4776, 5627]},
    "crt_1": {sid: 1 for sid in [3572, 3588, 3597, 3602, 3610, 3620, 3631, 3632, 3641, 3650, 3659, 3674, 3678, 3679, 3688, 3694, 3703, 3713, 3725, 3730, 3735, 3740, 3745, 3750, 3755, 3758, 3761, 3763, 3768, 4543, 4632, 4634, 4765, 4776]},
    "crt_2": {**{sid: 1 for sid in [23, 24, 46, 47, 55, 56, 3631, 3632, 3674, 3678, 3679, 3773, 3774, 3785, 3786, 3800, 3807, 3808, 3814, 3815, 5252, 5293, 5413, 5450, 5545, 5647]}, 5191: 3, 5201: 3},
    "crt_3": {sid: 1 for sid in [23, 24, 46, 47, 55, 56, 67, 74, 152, 156, 163, 1471, 3631, 3632, 3674, 3678, 3679, 3773, 3774, 3785, 3786, 3800, 3823, 5722, 6041, 6044, 6045, 6053, 6057, 6084]},
    "crt_4": {**{sid: 1 for sid in [23, 24, 46, 47, 55, 56, 163, 3774, 3815, 6386, 6392, 6412]}, 5191: 3, 5201: 3},
}

OMIT_CHILDREN_BY_CHAR: dict[str, dict[int, list[int]]] = {
    "crt_0": {5633: [5628]},
    "crt_1": {5636: [5635]},
    "crt_2": {5649: [5416, 5417], 5313: [5289]},
    "crt_3": {6311: [6308, 6309]},
    "crt_4": {6530: [6528, 5417]},
}

HIDE_INSTANCES = [
    (3588, "wing"),
    (3588, "전펙"),
    (3620, "wing"),
    (46, "wing"),
    (46, "전펙"),
]

AVATAR_RENDERER_JAVA = r'''
import java.io.*;
import java.util.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.RECT;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class AvatarBatchRenderer {
 static void selectPage(SWF swf, int id, int selected) throws Exception {
  CharacterTag ch = swf.getCharacter(id);
  if (!(ch instanceof DefineSpriteTag)) return;
  DefineSpriteTag s = (DefineSpriteTag)ch;
  List<Tag> tags = new ArrayList<>();
  int frame = 1;
  for (Tag t : s.getTags()) {
   if (t instanceof ShowFrameTag) { if (frame++ == selected) break; continue; }
   if (t instanceof PlaceObjectTypeTag || t instanceof RemoveObjectTag || t instanceof RemoveObject2Tag) tags.add(t.cloneTag());
  }
  for (Tag t : s.getTags().toArrayList()) s.removeTag(t);
  for (Tag t : tags) s.addTag(t);
  s.addTag(new ShowFrameTag(swf));
  s.setFrameCount(1);
  s.resetTimeline();
  s.setModified(true);
 }

 static void omitChildren(SWF swf, int parent, int[] children) throws Exception {
  CharacterTag ch = swf.getCharacter(parent);
  if (!(ch instanceof DefineSpriteTag)) return;
  DefineSpriteTag sprite = (DefineSpriteTag)ch;
  Map<Integer, Boolean> omitted = new HashMap<>();
  for (Tag t : sprite.getTags().toArrayList()) {
   if (t instanceof PlaceObjectTypeTag) {
    PlaceObjectTypeTag p = (PlaceObjectTypeTag)t;
    if (p.getCharacterId() > 0) {
     boolean hide = false;
     for (int c : children) if (p.getCharacterId() == c) hide = true;
     omitted.put(p.getDepth(), hide);
    }
    if (omitted.getOrDefault(p.getDepth(), false)) sprite.removeTag(t);
   } else if (t instanceof RemoveObject2Tag) {
    int d = ((RemoveObject2Tag)t).depth;
    if (omitted.getOrDefault(d, false)) sprite.removeTag(t);
    omitted.remove(d);
   }
  }
  sprite.resetTimeline();
  sprite.setModified(true);
 }

 static void hideInstance(SWF swf, int sid, String instName) throws Exception {
  CharacterTag ch = swf.getCharacter(sid);
  if (!(ch instanceof DefineSpriteTag)) return;
  DefineSpriteTag s = (DefineSpriteTag)ch;
  for (Tag t : s.getTags().toArrayList()) {
   if (t instanceof PlaceObjectTypeTag && instName.equals(((PlaceObjectTypeTag)t).getInstanceName())) s.removeTag(t);
  }
  s.resetTimeline();
  s.setModified(true);
 }

 public static void main(String[] args) throws Exception {
  File swfFile = new File(args[0]);
  File jobFile = new File(args[1]);
  List<String> lines = java.nio.file.Files.readAllLines(jobFile.toPath(), java.nio.charset.StandardCharsets.UTF_8);
  SWF swf = null;
  File outRoot = null;
  for (String raw : lines) {
   String line = raw.trim();
   if (line.isEmpty() || line.startsWith("#")) continue;
   String[] parts = line.split("\\|");
   String cmd = parts[0];
   if (cmd.equals("JOB")) {
    swf = new SWF(new FileInputStream(swfFile), false);
    outRoot = new File(parts[1]);
    outRoot.mkdirs();
   } else if (cmd.equals("SELECT")) {
    selectPage(swf, Integer.parseInt(parts[1]), Integer.parseInt(parts[2]));
   } else if (cmd.equals("HIDE")) {
    hideInstance(swf, Integer.parseInt(parts[1]), parts[2]);
   } else if (cmd.equals("OMIT")) {
    int parent = Integer.parseInt(parts[1]);
    String[] ids = parts[2].split(",");
    int[] arr = new int[ids.length];
    for (int i = 0; i < ids.length; i++) arr[i] = Integer.parseInt(ids[i]);
    omitChildren(swf, parent, arr);
   } else if (cmd.equals("EXPORT")) {
    swf.clearAllCache();
    String key = parts[1];
    int sid = Integer.parseInt(parts[2]);
    List<Integer> frames = new ArrayList<>();
    for (String f : parts[3].split(",")) frames.add(Integer.parseInt(f) - 1);
    DefineSpriteTag spr = (DefineSpriteTag)swf.getCharacter(sid);
    spr.resetTimeline();
    RECT r = spr.getRectWithStrokes();
    RECT b = spr.getTimeline().getDisplayRectWithFilters();
    System.out.printf("BOUNDS %s %d %d %d %d %d %d %d %d %d%n", key, sid, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
    File sub = new File(outRoot, key);
    sub.mkdirs();
    new FrameExporter().exportSpriteFrames(null, sub.getAbsolutePath(), swf, sid, frames, 1,
      new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
   }
  }
 }
}
'''


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def pack_dedup_atlas(
    anim_key: str,
    rendered_dir: Path,
    sequence: list[int],
    filter_twips: list[int],
    parent_offset_px: list[float],
    parent_scale: list[float],
    loop: bool,
    out_png: Path,
    out_tres: Path,
    source_sprite_id: int,
    source_parent_id: int | None,
    source_parent_frame: int | None,
    avatar_slot: int,
    char_id: str,
) -> dict:
    """Packs RGBA frames with exact pixel-hash deduplication while keeping every source_frame & exact Flash pivot."""
    pad = 2
    unique_cells: list[tuple[Image.Image, int, int]] = []
    cell_by_sig: dict[str, int] = {}
    frame_refs: list[tuple[int, int, tuple[int, int, int, int], tuple[int, int, int, int] | None]] = []

    expected_w = math.ceil((filter_twips[2] - filter_twips[0]) / 20.0)
    expected_h = math.ceil((filter_twips[3] - filter_twips[1]) / 20.0)
    canvas_size: tuple[int, int] | None = None

    for fnum in sequence:
        png_path = rendered_dir / f"{fnum}.png"
        if not png_path.is_file():
            raise FileNotFoundError(f"Missing rendered frame {fnum} for {anim_key}: {png_path}")
        with Image.open(png_path) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        canvas_size = rgba.size
        bbox = rgba.getchannel("A").getbbox()
        crop = bbox if bbox is not None else (0, 0, 1, 1)
        cropped = rgba.crop(crop)
        sig = hashlib.sha256(cropped.tobytes() + f"|{cropped.size}".encode()).hexdigest()
        if sig not in cell_by_sig:
            cell_by_sig[sig] = len(unique_cells)
            unique_cells.append((cropped, cropped.size[0], cropped.size[1]))
        frame_refs.append((fnum, cell_by_sig[sig], crop, bbox))

    # Shelf-pack unique cells cleanly into <= 2048px wide atlas
    sx = sy = row_h = atlas_w = 0
    placements: list[tuple[int, int]] = []
    max_w = 2048
    for _img, cw, ch in unique_cells:
        w = cw + pad * 2
        h = ch + pad * 2
        if sx + w > max_w and sx > 0:
            sx = 0
            sy += row_h
            row_h = 0
        placements.append((sx + pad, sy + pad))
        sx += w
        row_h = max(row_h, h)
        atlas_w = max(atlas_w, sx)
    atlas_h = max(1, sy + row_h)
    atlas_w = max(1, atlas_w)
    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))
    for (cell_img, _cw, _ch), (px, py) in zip(unique_cells, placements):
        atlas.paste(cell_img, (px, py))
    out_png.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(out_png, compress_level=9)

    descriptors: list[dict] = []
    for fnum, cell_idx, crop, alpha in frame_refs:
        px, py = placements[cell_idx]
        cw = crop[2] - crop[0]
        ch = crop[3] - crop[1]
        pivot = [
            round(-filter_twips[0] / 20.0 - crop[0] - parent_offset_px[0] / parent_scale[0], 6),
            round(-filter_twips[1] / 20.0 - crop[1] - parent_offset_px[1] / parent_scale[1], 6),
        ]
        if alpha is not None:
            alpha_bounds = [
                round((alpha[0] - crop[0] - pivot[0]) * parent_scale[0], 6),
                round((alpha[1] - crop[1] - pivot[1]) * parent_scale[1], 6),
                round((alpha[2] - alpha[0]) * parent_scale[0], 6),
                round((alpha[3] - alpha[1]) * parent_scale[1], 6),
            ]
        else:
            alpha_bounds = [0.0, 0.0, 0.0, 0.0]
        descriptors.append({
            "region": [float(px), float(py), float(cw), float(ch)],
            "pivot": [float(pivot[0]), float(pivot[1])],
            "source_frame": float(fnum),
            "alpha_bounds": [float(v) for v in alpha_bounds],
        })

    tex_res_path = "res://" + out_png.relative_to(PROJECT).as_posix()
    write_source_animation_tres(
        out_tres=out_tres,
        identifier=anim_key,
        tex_res_path=tex_res_path,
        parent_scale=parent_scale,
        frames=descriptors,
        source_note=f"Derived from SWF DefineSprite_{source_sprite_id} ({char_id} av{avatar_slot}); exact Flash pivot preserved, pixel-deduplicated atlas ({len(unique_cells)} unique/{len(sequence)} frames).",
    )

    return {
        "texture": tex_res_path,
        "tres": "res://" + out_tres.relative_to(PROJECT).as_posix(),
        "fps": 25,
        "loop": loop,
        "frames": descriptors,
        "source_sprite_id": source_sprite_id,
        "source_parent_id": source_parent_id,
        "source_parent_frame": source_parent_frame,
        "source_frame_sequence": sequence,
        "source_canvas_size": list(canvas_size or (expected_w, expected_h)),
        "source_bounds": {"filter_twips": filter_twips},
        "parent_offset_px": parent_offset_px,
        "parent_scale": parent_scale,
        "padding": pad,
        "unique_cells": len(unique_cells),
        "render_profile": f"avatars_ui_{char_id}_av{avatar_slot}",
        "output": {
            "path": out_png.relative_to(PROJECT).as_posix(),
            "sha256": sha256_file(out_png),
            "bytes": out_png.stat().st_size,
        },
    }


def _gd_val(v) -> str:
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(_gd_val(x) for x in v) + "]"
    if isinstance(v, dict):
        items = ",\n".join(f'"{k}": {_gd_val(val)}' for k, val in v.items())
        return "{\n" + items + "\n}"
    return str(v)


def write_source_animation_tres(
    out_tres: Path,
    identifier: str,
    tex_res_path: str,
    parent_scale: list[float],
    frames: list[dict],
    source_note: str,
) -> None:
    out_tres.parent.mkdir(parents=True, exist_ok=True)
    frames_gd = ", ".join(_gd_val(fr) for fr in frames)
    lines = [
        '[gd_resource type="Resource" format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_sa"]',
        f'[ext_resource type="Texture2D" path="{tex_res_path}" id="2_tex"]',
        "",
        "[resource]",
        'script = ExtResource("1_sa")',
        f'identifier = "{identifier}"',
        'texture = ExtResource("2_tex")',
    ]
    if abs(parent_scale[0] - 1.0) > 1e-6 or abs(parent_scale[1] - 1.0) > 1e-6:
        lines.append(f"parent_scale = Vector2({parent_scale[0]}, {parent_scale[1]})")
    lines.append(f"frames = Array[Dictionary]([{frames_gd}])")
    lines.append(f"source = {json.dumps(source_note, ensure_ascii=False)}")
    out_tres.write_text("\n".join(lines) + "\n", encoding="utf-8")


def import_bg_wing_audio() -> dict:
    """Import BG.jpg, act08_wing_f2.png, and 3 UI extra MP3 SFX."""
    UI_ACT08_DIR.mkdir(parents=True, exist_ok=True)
    AUDIO_UI_DIR.mkdir(parents=True, exist_ok=True)

    # 1. BG.jpg -> assets/ui/act08/lobby_bg.jpg
    src_bg = SOURCES / "external" / "BGM" / "BG.jpg"
    dst_bg = UI_ACT08_DIR / "lobby_bg.jpg"
    if not src_bg.is_file():
        raise FileNotFoundError(src_bg)
    shutil.copy2(src_bg, dst_bg)
    with Image.open(dst_bg) as bg_img:
        bg_size = bg_img.size

    # 2. act08_wing_f2.png -> mid-flap frame derived from DefineSprite_3575/1.png (f1 & f3 untouched!)
    src_wing_f1 = SOURCES / "sprites" / "DefineSprite_3575" / "1.png"
    dst_wing_f2 = UI_ACT08_DIR / "act08_wing_f2.png"
    if not src_wing_f1.is_file():
        raise FileNotFoundError(src_wing_f1)
    with Image.open(src_wing_f1) as wf1:
        rgba = wf1.convert("RGBA")
        bbox = rgba.getchannel("A").getbbox()
        cropped = rgba.crop(bbox) if bbox else rgba
        # Mid-beat wing tuck: 90% width, 96% height (smooth 3-frame flap between open f1 and folded back f3)
        new_w = max(1, int(round(cropped.width * 0.90)))
        new_h = max(1, int(round(cropped.height * 0.96)))
        mid_flap = cropped.resize((new_w, new_h), Image.Resampling.LANCZOS)
        mid_flap.save(dst_wing_f2, compress_level=9)

    # 3. 3 UI extra SFX: 3063.mp3, 3277.mp3, 3282.mp3
    sfx_specs = [
        ("ui_craft_hammer", 3063, "ui_3063.mp3", {
            "sprite_id": 3351, "frame": 3, "sound_id": 3063,
            "in_point_samples_44100": 0, "envelope": [],
            "source_sound_info": {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "false", "hasLoops": "false", "hasOutPoint": "false", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"},
        }),
        ("ui_result_fanfare", 3277, "ui_3277.mp3", {
            "sprite_id": 3284, "frame": 65, "sound_id": 3277,
            "in_point_samples_44100": 0, "out_point_samples_44100": 79488,
            "envelope": [{"sample": 0, "left": 17122, "right": 17417}],
            "source_sound_info": {"type": "SOUNDINFO", "hasEnvelope": "true", "hasInPoint": "false", "hasLoops": "false", "hasOutPoint": "true", "outPoint": "79488", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"},
        }),
        ("ui_pot_reveal", 3282, "ui_3282.mp3", {
            "sprite_id": 3284, "frame": 82, "sound_id": 3282,
            "in_point_samples_44100": 0, "out_point_samples_44100": 79488,
            "envelope": [{"sample": 0, "left": 17076, "right": 17384}],
            "source_sound_info": {"type": "SOUNDINFO", "hasEnvelope": "true", "hasInPoint": "false", "hasLoops": "false", "hasOutPoint": "true", "outPoint": "79488", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"},
        }),
    ]
    audio_sfx = {}
    audio_events = {}
    audio_records = {}
    for alias, sid, fname, ev in sfx_specs:
        src = SOURCES / "sounds" / f"{sid}.mp3"
        dst = AUDIO_UI_DIR / fname
        if not src.is_file():
            raise FileNotFoundError(src)
        shutil.copy2(src, dst)
        rel = "res://" + dst.relative_to(PROJECT).as_posix()
        audio_sfx[alias] = rel
        audio_events[alias] = ev
        audio_records[alias] = {
            "path": rel,
            "source": {"path": f"res/sounds/{sid}.mp3", "character_id": sid, "sha256": sha256_file(src)},
            "output": {"path": dst.relative_to(PROJECT).as_posix(), "sha256": sha256_file(dst), "bytes": dst.stat().st_size},
        }

    return {
        "textures": {
            "act08_lobby_external_bg": {
                "path": "res://assets/ui/act08/lobby_bg.jpg",
                "region": [0, 0, bg_size[0], bg_size[1]],
                "pivot": [0.0, 0.0],
                "stage_placement": [1.3, -0.05],
                "source": {"path": "res/external/BGM/BG.jpg", "sha256": sha256_file(src_bg)},
                "output": {"path": dst_bg.relative_to(PROJECT).as_posix(), "sha256": sha256_file(dst_bg), "bytes": dst_bg.stat().st_size},
            },
            "act08_wing_f2": {
                "path": "res://assets/ui/act08/act08_wing_f2.png",
                "region": [0, 0, mid_flap.width, mid_flap.height],
                "pivot": [round(mid_flap.width * 0.5, 2), round(mid_flap.height * 0.55, 2)],
                "source": {"path": "res/sprites/DefineSprite_3575/1.png", "sha256": sha256_file(src_wing_f1)},
                "conversion": "Mid-beat 25Hz wing animation frame derived from DefineSprite_3575/1.png (90%x96% LANCZOS) for 3-frame f1->f2->f3 cycle",
                "output": {"path": dst_wing_f2.relative_to(PROJECT).as_posix(), "sha256": sha256_file(dst_wing_f2), "bytes": dst_wing_f2.stat().st_size},
            },
        },
        "audio_sfx": audio_sfx,
        "audio_events": audio_events,
        "audio_records": audio_records,
    }


def import_character_avatars(chars: list[str]) -> dict[str, dict]:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    animations_patch: dict[str, dict] = {}
    ATLAS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    ANIM_TRES_OUT_DIR.mkdir(parents=True, exist_ok=True)

    for char_id in chars:
        crt_num = int(char_id.split("_")[1])
        base_freeze = BASE_FREEZES[char_id]
        omits = OMIT_CHILDREN_BY_CHAR.get(char_id, {})
        action_list = CORE_ANIMS[char_id]

        with tempfile.TemporaryDirectory(prefix=f"leba_av_{char_id}_") as tmp:
            tmp_path = Path(tmp)
            java_src = tmp_path / "AvatarBatchRenderer.java"
            job_file = tmp_path / "jobs.txt"
            out_dir = tmp_path / "rendered"
            java_src.write_text(AVATAR_RENDERER_JAVA, encoding="utf-8")

            job_lines: list[str] = []
            export_meta: dict[str, dict] = {}
            for av_slot, av_pages in sorted(AVATAR_SELECTORS[char_id].items()):
                slot_dir = out_dir / f"av{av_slot}"
                job_lines.append(f"JOB|{slot_dir}")
                merged = dict(base_freeze)
                merged.update(av_pages)
                for sid, page in sorted(merged.items()):
                    job_lines.append(f"SELECT|{sid}|{page}")
                for sid, inst in HIDE_INSTANCES:
                    job_lines.append(f"HIDE|{sid}|{inst}")
                for parent_sid, child_sids in omits.items():
                    job_lines.append(f"OMIT|{parent_sid}|{','.join(str(c) for c in child_sids)}")
                for base_key, suffix in action_list:
                    base_anim = catalog["animations"][base_key]
                    sid = int(base_anim["source_sprite_id"])
                    seq = [int(f) for f in base_anim.get("source_frame_sequence", [fr["source_frame"] for fr in base_anim["frames"]])]
                    anim_key = f"crt{crt_num}_av{av_slot}_{suffix}"
                    job_lines.append(f"EXPORT|{anim_key}|{sid}|{','.join(str(f) for f in seq)}")
                    export_meta[anim_key] = {
                        "slot": av_slot,
                        "slot_dir": slot_dir,
                        "base_anim": base_anim,
                        "sid": sid,
                        "seq": seq,
                    }

            job_file.write_text("\n".join(job_lines) + "\n", encoding="utf-8")
            print(f"[import_avatars_ui] Rendering {char_id} ({len(export_meta)} animations across av2..av6)...", flush=True)
            proc = subprocess.run(
                [
                    "java", "-Xmx3g", "-Djava.awt.headless=true",
                    "-cp", str(FFDEC / "ffdec.jar") + os.pathsep + str(FFDEC / "lib/*"),
                    str(java_src), str(SWF), str(job_file),
                ],
                check=False, capture_output=True, text=True, encoding="utf-8", errors="replace",
            )
            if proc.returncode != 0:
                sys.stderr.write("JAVA STDOUT:\n" + proc.stdout + "\nJAVA STDERR:\n" + proc.stderr + "\n")
                raise RuntimeError(f"AvatarBatchRenderer failed for {char_id}: code {proc.returncode}")

            bounds_map: dict[str, list[int]] = {}
            for line in proc.stdout.splitlines():
                if line.startswith("BOUNDS "):
                    p = line.split()
                    # BOUNDS key sid rxmin rymin rxmax rymax bxmin bymin bxmax bymax
                    bounds_map[p[1]] = [int(x) for x in p[7:11]]

            for anim_key, meta in export_meta.items():
                key_root = meta["slot_dir"] / anim_key
                rfolder = next(p for p in key_root.iterdir() if p.is_dir())
                base_anim = meta["base_anim"]
                out_png = ATLAS_OUT_DIR / f"{anim_key}.png"
                out_tres = ANIM_TRES_OUT_DIR / f"{anim_key}.tres"
                animations_patch[anim_key] = pack_dedup_atlas(
                    anim_key=anim_key,
                    rendered_dir=rfolder,
                    sequence=meta["seq"],
                    filter_twips=bounds_map[anim_key],
                    parent_offset_px=[float(x) for x in base_anim.get("parent_offset_px", [0.0, 0.0])],
                    parent_scale=[float(x) for x in base_anim.get("parent_scale", [1.0, 1.0])],
                    loop=bool(base_anim.get("loop", False)),
                    out_png=out_png,
                    out_tres=out_tres,
                    source_sprite_id=meta["sid"],
                    source_parent_id=base_anim.get("source_parent_id"),
                    source_parent_frame=base_anim.get("source_parent_frame"),
                    avatar_slot=meta["slot"],
                    char_id=char_id,
                )
            print(f"[import_avatars_ui] Packed {char_id}: {len(export_meta)} atlases + .tres done.", flush=True)
    return animations_patch


def write_patch_manifest(misc: dict, animations: dict[str, dict]) -> None:
    PATCH_PATH.parent.mkdir(parents=True, exist_ok=True)
    patch = {
        "schema_version": 1,
        "track": "avatars-ui",
        "description": "Additive patch manifest from @worker-avatars-ui for @integrator to merge into asset_catalog.json, main.gd, and battle.gd.",
        "textures": misc["textures"],
        "audio": {
            "sfx": misc["audio_sfx"],
        },
        "audio_records": misc["audio_records"],
        "audio_events": misc["audio_events"],
        "animations": animations,
        "integration_hooks": {
            "battle_gd": [
                {
                    "location": "Battle.setup / Battle.refresh_combat_bonuses",
                    "action": "Attach AvatarSwapper (res://scripts/combat/visuals/avatar_swapper.gd) for crt_0..crt_4 and call avatar_swapper.refresh_equipment_visuals(combat_bonuses) so all 1~4 gen avatars & jar_head apply live.",
                    "script": "res://scripts/combat/visuals/avatar_swapper.gd",
                    "method": "refresh_equipment_visuals(combat_bonuses: Dictionary)",
                },
                {
                    "location": "Battle._refresh_wing_overlay / Battle.step",
                    "action": "Replace static Sprite2D CheatWingOverlay with WingAnimator (res://scripts/combat/visuals/wing_animator.gd), call sync_to_actor(player, combat_bonuses) and step_tick() on each 25Hz tick to drive act08_wing_f1/f2/f3 cycle.",
                    "script": "res://scripts/combat/visuals/wing_animator.gd",
                    "method": "sync_to_actor(actor, bonuses) + step_tick()",
                },
                {
                    "location": "Battle._on_action_event (kind == 'sound')",
                    "action": "Pass event or event.source_sound_info to audio.play_sound_info(str(event.sound), event) / audio.play_stream_with_sound_info(event.audio_stream, event, source_alias) so SWF InPoint/OutPoint/LoopCount/Envelope execute live in combat.",
                    "script": "res://scripts/services/audio_director.gd",
                    "method": "play_sound_info(sound_id, sound_info) / play_stream_with_sound_info(stream, sound_info, alias)",
                },
            ],
            "main_gd": [
                {
                    "location": "Main._on_intent",
                    "action": "Handle intent 'start_tower' (and 'select_difficulty' with value == 'tower'): set nan=6 / select_mode('tower') and enter_battle('root_73') once Tower track is integrated; also register difficulties['tower'] = {'title':'死亡之塔','nan':6,'enabled':true,'required_level':4} in content_db.gd.",
                    "intents": ["select_difficulty('tower')", "start_tower(true)"],
                },
                {
                    "location": "Main._on_intent (intermission/training unified warehouse)",
                    "action": "Handle new unified SourceMenu intents: 'storage_equip_item' ({category, family, slot, flag}), 'storage_unequip_item' ({category, family}), and 'storage_unified_tab' (int 2..8) by delegating to Progression.equip_weapon / equip_ornament / unequip_weapon / unequip_ornament + save_progress() + _refresh_storage().",
                    "intents": ["storage_equip_item", "storage_unequip_item", "storage_unified_tab", "open_full_warehouse"],
                },
                {
                    "location": "Main._ready",
                    "action": "Optionally call ui.set_audio_director(audio) (GameUI already auto-resolves get_parent().get('audio') as fallback) so UI extra SFX 3063/3277/3282 play via AudioDirector.",
                    "script": "res://scripts/ui/game_ui.gd",
                    "method": "set_audio_director(audio)",
                },
            ],
        },
    }
    PATCH_PATH.write_text(json.dumps(patch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[import_avatars_ui] Wrote patch manifest: {PATCH_PATH} ({len(animations)} animations, {len(misc['textures'])} textures, {len(misc['audio_sfx'])} SFX).", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chars", nargs="+", default=["crt_0", "crt_1", "crt_2", "crt_3", "crt_4"])
    parser.add_argument("--skip-avatars", action="store_true")
    args = parser.parse_args()
    misc = import_bg_wing_audio()
    animations: dict[str, dict] = {}
    if not args.skip_avatars:
        animations = import_character_avatars(args.chars)
    elif PATCH_PATH.is_file():
        prev = json.loads(PATCH_PATH.read_text(encoding="utf-8"))
        animations = prev.get("animations", {})
    write_patch_manifest(misc, animations)


if __name__ == "__main__":
    main()
