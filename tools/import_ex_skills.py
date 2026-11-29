"""Reproducible EX / 2nd Awakening / Weapon EX / Master EX asset importer.

Strictly scoped to the isolated ex_skills module directories:
  - assets/audio/ex_skills/
  - assets/atlases/ex_skills/
  - generated/animations/ex_skills/
  - data/patches/ex_skills_import_manifest.json

Never modifies ../leba, ../res, data/asset_catalog.json, or any existing assets.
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

PROJECT = Path(__file__).resolve().parents[1]
WORKSPACE = PROJECT.parent
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"
SOURCES = WORKSPACE / "res"
FFDEC = WORKSPACE / "tools" / "swf" / "vendor" / "ffdec"

AUDIO_OUT = PROJECT / "assets" / "audio" / "ex_skills"
ATLAS_OUT = PROJECT / "assets" / "atlases" / "ex_skills"
ANIM_OUT = PROJECT / "generated" / "animations" / "ex_skills"
MANIFEST_OUT = PROJECT / "data" / "patches" / "ex_skills_import_manifest.json"

MAX_ATLAS_WIDTH = 4096
MAX_ATLAS_HEIGHT = 8192
PAD = 2

# All 66 assigned original sounds (43 core + 13 general FX + 10 hit/combo/component)
SOUND_GROUPS: dict[str, list[int]] = {
    "core43": [
        688, 4548, 4559, 4633, 4658, 4659, 4667, 4762, 4763, 4877, 4916,
        4958, 4990, 5008, 5014, 5015, 5023, 5028, 5036, 5037, 5038, 5072,
        5304, 5344, 5352, 5353, 5354, 5399, 5788, 5944, 5945, 5961, 5962,
        5963, 5973, 5985, 6004, 6009, 6087, 6122, 6150, 6153, 6154,
    ],
    "general13": [
        765, 3980, 3987, 4116, 4132, 4135, 4481, 4488, 4764, 4893, 4896,
        4899, 5767,
    ],
    "hit10": [
        438, 489, 500, 522, 859, 1141, 1286, 1297, 1300, 1309,
    ],
}

HUD_ICON_IDS: list[tuple[int, str, int]] = [
    # (sprite_id, skill_id, ready_frame)
    (4088, "crt0_m61_mine", 301),
    (4092, "crt0_flying_c4", 620),
    (4103, "crt0_danger_close", 800),
    (4110, "crt0_supernova", 402),
    (4151, "crt1_ultimate_multi_hs", 701),
    (4155, "crt1_ex_air_raid", 188),
    (4165, "crt1_fast_draw", 800),
    (4172, "crt1_seventh_flow", 402),
    (4209, "crt2_burst_fury", 550),
    (4213, "crt2_ex_soul_capture", 375),
    (4221, "crt2_blood_boom", 800),
    (4227, "crt2_blood_riven", 405),
    (4272, "crt3_charge_burst", 405),
    (4276, "crt3_extreme_draw", 559),
    (4283, "crt3_heart_slayer", 800),
    (4288, "crt3_igi", 402),
]

# Animation specifications:
# key -> {profile, sprite_id, frames, offset, scale, loop, extend_to (optional)}
ANIM_SPECS: dict[str, dict] = {
    # --- CRT0 (Spitfire) ---
    "ex_crt0_flying_c4": {
        "profile": "crt0", "sprite_id": 4777, "frames": list(range(17, 28)),
        "offset": [-3.35, 1.5], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_supernova_cast": {
        "profile": "crt0", "sprite_id": 4668, "frames": list(range(18, 55)),
        "offset": [14.95, 0.75], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_m61_cast": {
        "profile": "crt0", "sprite_id": 6010, "frames": list(range(11, 21)),
        "offset": [4.65, 11.8], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_danger_cast": {
        "profile": "crt0", "sprite_id": 6010, "frames": list(range(31, 50)),
        "offset": [4.65, 11.8], "scale": [1.0, 1.0], "loop": False,
    },
    # --- CRT1 (Ranger) ---
    "ex_crt1_ultimate_hs": {
        "profile": "crt1", "sprite_id": 5114, "frames": list(range(24, 106)),
        "offset": [3.25, -12.5], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt1_seventh_flow_p1": {
        "profile": "crt1", "sprite_id": 5073, "frames": list(range(28, 70)),
        "offset": [6.05, -11.35], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt1_seventh_flow_p2": {
        "profile": "crt1", "sprite_id": 5073, "frames": list(range(70, 110)),
        "offset": [6.05, -11.35], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt1_ex_air_raid": {
        "profile": "crt1", "sprite_id": 4954, "frames": list(range(32, 71)),
        "offset": [3.6, -8.7], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt1_fast_draw": {
        "profile": "crt1", "sprite_id": 4917, "frames": list(range(18, 66)),
        "offset": [13.85, -0.7], "scale": [1.000412, 1.0], "loop": False,
    },
    # --- CRT2 (Berserker) ---
    "ex_crt2_burst_fury_p1": {
        "profile": "crt2", "sprite_id": 5361, "frames": list(range(82, 146)),
        "offset": [0.0, 26.4], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_burst_fury_p2": {
        "profile": "crt2", "sprite_id": 5361, "frames": list(range(146, 214)),
        "offset": [0.0, 26.4], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_charge": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(56, 111)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv1_a": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(111, 146)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv1_b": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(146, 161)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv2_a": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(161, 191)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv2_b": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(191, 203)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv2_c": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(203, 211)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv3_a": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(211, 239)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv3_b": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(239, 243)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv3_c": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(243, 247)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv3_d": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(247, 253)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_riven_lv3_e": {
        "profile": "crt2", "sprite_id": 6007, "frames": list(range(253, 261)),
        "offset": [10.6, 20.05], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_ex_soul_capture": {
        "profile": "crt2", "sprite_id": 5313, "frames": list(range(41, 93)),
        "offset": [12.0, 20.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_blood_boom_cast": {
        "profile": "crt2", "sprite_id": 5361, "frames": list(range(215, 258)),
        "offset": [0.0, 26.4], "scale": [1.0, 1.0], "loop": False,
    },
    # --- CRT3 (Blade Master) ---
    "ex_crt3_extreme_draw": {
        "profile": "crt3", "sprite_id": 6333, "frames": list(range(1, 80)),
        "offset": [10.1, -17.3], "scale": [1.0165863, 1.0165863], "loop": False,
    },
    "ex_crt3_igi_cast": {
        "profile": "crt3", "sprite_id": 6155, "frames": list(range(20, 68)),
        "offset": [-0.2, 26.2], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_charge_burst": {
        "profile": "crt3", "sprite_id": 6328, "frames": list(range(1, 55)),
        "offset": [3.25, 25.0], "scale": [1.5620575, 1.5385132], "loop": False,
    },
    "ex_crt3_w3_draw_wave": {
        "profile": "crt3", "sprite_id": 6124, "frames": list(range(59, 90)),
        "offset": [17.2, -17.2], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_heart_slayer": {
        "profile": "crt3", "sprite_id": 6124, "frames": list(range(148, 229)),
        "offset": [17.2, -17.2], "scale": [1.0, 1.0], "loop": False,
    },
    # --- Standalone Effect Prefabs (profile = fx) ---
    "ex_crt0_supernova_p1": {
        "profile": "fx", "sprite_id": 1305, "frames": list(range(1, 89)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_supernova_p2": {
        "profile": "fx", "sprite_id": 1305, "frames": list(range(89, 109)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_supernova_p3": {
        "profile": "fx", "sprite_id": 1305, "frames": list(range(109, 145)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_m61_mine_r": {
        "profile": "fx", "sprite_id": 283, "frames": list(range(1, 64)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_m61_mine_l": {
        "profile": "fx", "sprite_id": 268, "frames": list(range(1, 64)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt0_danger_aura": {
        "profile": "fx", "sprite_id": 4556,
        "frames": [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 505, 508, 513],
        "offset": [-2.1, -110.7], "scale": [1.6522827, 1.8341064], "loop": True,
    },
    "ex_crt0_danger_strike": {
        "profile": "fx", "sprite_id": 1142, "frames": list(range(1, 58)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt1_fast_bullet": {
        "profile": "fx", "sprite_id": 589, "frames": list(range(1, 12)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt2_burst_fury_end": {
        "profile": "fx_ext", "sprite_id": 1078, "frames": list(range(1, 21)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False, "extend_to": 20,
    },
    "ex_crt2_blood_boom_fx": {
        "profile": "fx", "sprite_id": 860, "frames": list(range(1, 45)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_extreme_wave_r": {
        "profile": "fx", "sprite_id": 1160, "frames": list(range(1, 62)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_extreme_wave_l": {
        "profile": "fx", "sprite_id": 1325, "frames": list(range(1, 62)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_array": {
        "profile": "fx", "sprite_id": 5789, "frames": list(range(2, 59)),
        "offset": [5.35, -149.35], "scale": [1.5977173, 1.5977173], "loop": False,
    },
    "ex_crt3_igi_sword": {
        "profile": "fx", "sprite_id": 1131, "frames": list(range(1, 71)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hit": {
        "profile": "fx", "sprite_id": 3988, "frames": list(range(1, 8)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p1": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(1, 71)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p2": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(71, 111)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p3": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(111, 151)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p4": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(151, 176)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p5": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(176, 197)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_igi_hold_p6": {
        "profile": "fx", "sprite_id": 534, "frames": list(range(197, 219)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
    "ex_crt3_heart_charge_fx": {
        "profile": "fx", "sprite_id": 3984, "frames": list(range(1, 41)),
        "offset": [0.0, 0.0], "scale": [1.0, 1.0], "loop": False,
    },
}

JAVA_RENDERER = r'''
import java.io.*;
import java.util.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.RECT;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class ExSkillsRenderer {
    static void selectPage(SWF swf, int id, int selected) throws Exception {
        CharacterTag ch = swf.getCharacter(id);
        if (!(ch instanceof DefineSpriteTag)) return;
        DefineSpriteTag s = (DefineSpriteTag) ch;
        List<Tag> tags = new ArrayList<>();
        int frame = 1;
        for (Tag t : s.getTags()) {
            if (t instanceof ShowFrameTag) {
                if (frame++ == selected) break;
                continue;
            }
            if (t instanceof PlaceObjectTypeTag || t instanceof RemoveObjectTag || t instanceof RemoveObject2Tag) {
                tags.add(t.cloneTag());
            }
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
        DefineSpriteTag sprite = (DefineSpriteTag) ch;
        Map<Integer, Boolean> omitted = new HashMap<>();
        for (Tag t : sprite.getTags().toArrayList()) {
            if (t instanceof PlaceObjectTypeTag) {
                PlaceObjectTypeTag p = (PlaceObjectTypeTag) t;
                if (p.getCharacterId() > 0) {
                    boolean hide = false;
                    for (int child : children) if (p.getCharacterId() == child) hide = true;
                    omitted.put(p.getDepth(), hide);
                }
                if (omitted.getOrDefault(p.getDepth(), false)) sprite.removeTag(t);
            } else if (t instanceof RemoveObject2Tag) {
                int depth = ((RemoveObject2Tag) t).depth;
                if (omitted.getOrDefault(depth, false)) sprite.removeTag(t);
                omitted.remove(depth);
            }
        }
        sprite.resetTimeline();
        sprite.setModified(true);
    }

    static void extendSprite(SWF swf, int id, int targetFrames) throws Exception {
        DefineSpriteTag ext = (DefineSpriteTag) swf.getCharacter(id);
        int count = 0;
        for (Tag t : ext.getTags()) if (t instanceof ShowFrameTag) count++;
        while (count < targetFrames) {
            ext.addTag(new ShowFrameTag(swf));
            count++;
        }
        ext.setFrameCount(count);
        ext.resetTimeline();
        ext.setModified(true);
    }

    static void hideWings(SWF swf, int id) throws Exception {
        CharacterTag ch = swf.getCharacter(id);
        if (!(ch instanceof DefineSpriteTag)) return;
        DefineSpriteTag torso = (DefineSpriteTag) ch;
        for (Tag t : torso.getTags().toArrayList()) {
            if (t instanceof PlaceObjectTypeTag && Arrays.asList("wing", "전펙").contains(((PlaceObjectTypeTag) t).getInstanceName())) {
                torso.removeTag(t);
            }
        }
        torso.resetTimeline();
        torso.setModified(true);
    }

    public static void main(String[] args) throws Exception {
        SWF swf = new SWF(new FileInputStream(args[0]), false);
        String outRoot = args[1];
        String profile = args[2];

        if (profile.equals("crt0") || profile.equals("crt1")) {
            selectPage(swf, 541, 1);
            int[] freeze = new int[]{
                3572,3588,3597,3602,3610,3620,3631,3632,3641,3650,3659,
                3674,3678,3679,3688,3694,3725,3761,3763,4543,4632,4634,
                4765,4776,542,5627,4935
            };
            for (int id : freeze) {
                if (id == 3588 || id == 3620) hideWings(swf, id);
                selectPage(swf, id, 1);
            }
        } else if (profile.equals("crt2")) {
            for (int id : new int[]{24,47,56,3632,3679,3774,3786,3808,3815,5545}) selectPage(swf, id, 1);
            for (int id : new int[]{23,46,55,3773,3785,3807,3814,3800,5252,5293,5413,5450,5647}) selectPage(swf, id, 1);
            for (int id : new int[]{5191,5201}) selectPage(swf, id, 3);
            hideWings(swf, 46);
            omitChildren(swf, 5313, new int[]{5289});
        } else if (profile.equals("crt3")) {
            int[] s1 = new int[]{
                23,24,46,47,55,56,67,74,152,156,163,1471,3631,3632,3674,
                3678,3679,3773,3774,3785,3786,3800,3823,5722,6084,6041,
                6044,6045,6053,6057
            };
            for (int id : s1) selectPage(swf, id, 1);
            hideWings(swf, 46);
        } else if (profile.equals("fx_ext")) {
            extendSprite(swf, 1078, 20);
        }

        swf.clearAllCache();
        for (int n = 3; n < args.length; n++) {
            String[] pieces = args[n].split(":");
            int id = Integer.parseInt(pieces[0]);
            List<Integer> frames = new ArrayList<>();
            for (String f : pieces[1].split(",")) frames.add(Integer.parseInt(f) - 1);
            DefineSpriteTag s = (DefineSpriteTag) swf.getCharacter(id);
            s.resetTimeline();
            RECT r = s.getRectWithStrokes();
            RECT b = s.getTimeline().getDisplayRectWithFilters();
            System.out.printf("BOUNDS %d %d %d %d %d %d %d %d %d%n",
                id, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
            File out = new File(outRoot, Integer.toString(id));
            out.mkdirs();
            new FrameExporter().exportSpriteFrames(
                null, out.getAbsolutePath(), swf, id, frames, 1,
                new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null
            );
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


def fmt_godot_num(val: float) -> str:
    if isinstance(val, int):
        return f"{val}.0"
    s = f"{float(val):.6f}".rstrip("0").rstrip(".")
    if "." not in s:
        s += ".0"
    return s


def write_source_animation_tres(
    key: str,
    texture_res_path: str,
    parent_scale: list[float],
    frames: list[dict],
    source_desc: str,
) -> Path:
    ANIM_OUT.mkdir(parents=True, exist_ok=True)
    out = ANIM_OUT / f"{key}.tres"
    lines = [
        '[gd_resource type="Resource" format=3]',
        '',
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_sa"]',
        f'[ext_resource type="Texture2D" path="{texture_res_path}" id="2_tex"]',
        '',
        '[resource]',
        'script = ExtResource("1_sa")',
        f'identifier = "{key}"',
        'texture = ExtResource("2_tex")',
    ]
    if abs(parent_scale[0] - 1.0) > 1e-6 or abs(parent_scale[1] - 1.0) > 1e-6:
        lines.append(f'parent_scale = Vector2({fmt_godot_num(parent_scale[0])}, {fmt_godot_num(parent_scale[1])})')
    frame_blocks = []
    for fd in frames:
        ab = ", ".join(fmt_godot_num(v) for v in fd["alpha_bounds"])
        pv = ", ".join(fmt_godot_num(v) for v in fd["pivot"])
        rg = ", ".join(fmt_godot_num(v) for v in fd["region"])
        sc = ", ".join(fmt_godot_num(v) for v in fd["source_crop"])
        sf = fmt_godot_num(fd["source_frame"])
        block = (
            "{\n"
            f'"alpha_bounds": [{ab}],\n'
            f'"pivot": [{pv}],\n'
            f'"region": [{rg}],\n'
            f'"source_crop": [{sc}],\n'
            f'"source_frame": {sf}\n'
            "}"
        )
        frame_blocks.append(block)
    lines.append("frames = Array[Dictionary]([" + ", ".join(frame_blocks) + "])")
    esc_src = source_desc.replace("\\", "\\\\").replace('"', '\\"')
    lines.append(f'source = "{esc_src}"')
    lines.append("")
    out.write_text("\n".join(lines), encoding="utf-8")
    return out


def pack_frames_to_atlas(
    key: str,
    sequence: list[int],
    frame_dir: Path,
    bounds_twips: list[int],
    offset: list[float],
    parent_scale: list[float],
    source_desc: str,
) -> dict:
    """Alpha-crop and pixel-deduplicate rendered frames into a <=4096x4096 RGBA atlas."""
    ATLAS_OUT.mkdir(parents=True, exist_ok=True)
    expected_w = math.ceil((bounds_twips[2] - bounds_twips[0]) / 20.0)
    expected_h = math.ceil((bounds_twips[3] - bounds_twips[1]) / 20.0)

    unique_bitmaps: dict[str, tuple[Image.Image, int, int]] = {}
    unique_order: list[str] = []
    frame_records: list[tuple[int, str, tuple[int, int, int, int], tuple[int, int, int, int] | None]] = []

    for fnum in sequence:
        p = frame_dir / f"{fnum}.png"
        if not p.is_file():
            raise FileNotFoundError(f"Missing rendered frame {key}: {p}")
        with Image.open(p) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        if rgba.size != (expected_w, expected_h):
            raise ValueError(f"Canvas mismatch {key} f{fnum}: {rgba.size} vs {(expected_w, expected_h)}")
        alpha_box = rgba.getchannel("A").getbbox()
        crop = alpha_box if alpha_box is not None else (0, 0, 1, 1)
        cropped = rgba.crop(crop)
        digest = hashlib.md5(cropped.tobytes()).hexdigest()
        if digest not in unique_bitmaps:
            unique_bitmaps[digest] = (cropped, cropped.size[0], cropped.size[1])
            unique_order.append(digest)
        frame_records.append((fnum, digest, crop, alpha_box))

    # Shelf-pack unique bitmaps sorted by height descending for tightest packing
    sorted_keys = sorted(unique_order, key=lambda d: (-unique_bitmaps[d][2], -unique_bitmaps[d][1]))
    sx = sy = row_h = atlas_w = 0
    packed_pos: dict[str, tuple[int, int]] = {}
    for digest in sorted_keys:
        _, cw, ch = unique_bitmaps[digest]
        cell_w = cw + PAD * 2
        cell_h = ch + PAD * 2
        if cell_w > MAX_ATLAS_WIDTH:
            raise ValueError(f"Single frame width {cell_w} exceeds {MAX_ATLAS_WIDTH} in {key}")
        if sx + cell_w > MAX_ATLAS_WIDTH:
            sx = 0
            sy += row_h
            row_h = 0
        packed_pos[digest] = (sx + PAD, sy + PAD)
        sx += cell_w
        row_h = max(row_h, cell_h)
        atlas_w = max(atlas_w, sx)
    atlas_h = sy + row_h
    if atlas_w > MAX_ATLAS_WIDTH or atlas_h > MAX_ATLAS_HEIGHT:
        raise ValueError(
            f"Atlas {key} exceeds {MAX_ATLAS_WIDTH}x{MAX_ATLAS_HEIGHT}: {(atlas_w, atlas_h)} "
            f"(unique={len(unique_order)}/{len(sequence)}) — split frame sequence into phases!"
        )

    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))
    for digest in sorted_keys:
        img, _, _ = unique_bitmaps[digest]
        px, py = packed_pos[digest]
        atlas.paste(img, (px, py))

    atlas_path = ATLAS_OUT / f"{key}.png"
    atlas.save(atlas_path, compress_level=9)
    tex_res = "res://" + atlas_path.relative_to(PROJECT).as_posix()

    descriptors: list[dict] = []
    for fnum, digest, crop, alpha_box in frame_records:
        px, py = packed_pos[digest]
        cw = crop[2] - crop[0]
        ch = crop[3] - crop[1]
        pivot = [
            round(-bounds_twips[0] / 20.0 - crop[0] - offset[0] / parent_scale[0], 6),
            round(-bounds_twips[1] / 20.0 - crop[1] - offset[1] / parent_scale[1], 6),
        ]
        if alpha_box is not None:
            alpha_bounds = [
                round((alpha_box[0] - crop[0] - pivot[0]) * parent_scale[0], 6),
                round((alpha_box[1] - crop[1] - pivot[1]) * parent_scale[1], 6),
                round((alpha_box[2] - alpha_box[0]) * parent_scale[0], 6),
                round((alpha_box[3] - alpha_box[1]) * parent_scale[1], 6),
            ]
        else:
            alpha_bounds = [0.0, 0.0, 0.0, 0.0]
        descriptors.append({
            "region": [px, py, cw, ch],
            "pivot": pivot,
            "source_frame": fnum,
            "alpha_bounds": alpha_bounds,
            "source_crop": list(crop),
        })

    tres_path = write_source_animation_tres(key, tex_res, parent_scale, descriptors, source_desc)
    return {
        "key": key,
        "texture": tex_res,
        "tres": "res://" + tres_path.relative_to(PROJECT).as_posix(),
        "atlas_size": [atlas_w, atlas_h],
        "frame_count": len(sequence),
        "unique_frames": len(unique_order),
        "parent_offset_px": offset,
        "parent_scale": parent_scale,
        "source_bounds_twips": bounds_twips,
        "png_sha256": sha256_file(atlas_path),
        "png_bytes": atlas_path.stat().st_size,
    }


def import_audio() -> dict:
    AUDIO_OUT.mkdir(parents=True, exist_ok=True)
    records: dict[str, dict] = {}
    for group_name, ids in SOUND_GROUPS.items():
        for sid in ids:
            src = SOURCES / "sounds" / f"{sid}.mp3"
            if not src.is_file():
                raise FileNotFoundError(f"Missing assigned sound {sid}: {src}")
            dst = AUDIO_OUT / f"sfx_{sid}.mp3"
            shutil.copy2(src, dst)
            src_hash = sha256_file(src)
            dst_hash = sha256_file(dst)
            if src_hash != dst_hash:
                raise RuntimeError(f"SHA mismatch copying sound {sid}")
            records[str(sid)] = {
                "sound_id": sid,
                "group": group_name,
                "res_path": "res://" + dst.relative_to(PROJECT).as_posix(),
                "source_path": src.relative_to(WORKSPACE).as_posix(),
                "sha256": dst_hash,
                "bytes": dst.stat().st_size,
            }
    if len(records) != 66:
        raise RuntimeError(f"Expected 66 sounds, got {len(records)}")
    print(f"[audio] Imported 66/66 original MP3s to {AUDIO_OUT}", flush=True)
    return records


def import_hud_icons() -> dict:
    """Extract clean ~32x32 ready skill icons for all 16 EX/2nd-Awaken/Weapon/Master HUD slots."""
    ATLAS_OUT.mkdir(parents=True, exist_ok=True)
    crops: list[tuple[int, str, Image.Image]] = []
    for sid, skill_id, ready_frame in HUD_ICON_IDS:
        src = SOURCES / "sprites" / f"DefineSprite_{sid}" / f"{ready_frame}.png"
        if not src.is_file():
            raise FileNotFoundError(f"Missing HUD icon frame {src}")
        with Image.open(src) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        w, h = rgba.size
        # Awakening / Master HUD sprites place stray passive indicators far top-left;
        # the actual skill icon always sits at the bottom-right (~36x34 box).
        if w > 64 or h > 64:
            sub = rgba.crop((max(0, w - 46), max(0, h - 42), w, h))
            box = sub.getchannel("A").getbbox()
            if box is None:
                raise RuntimeError(f"Empty bottom-right HUD icon for {sid}")
            icon = sub.crop(box)
        else:
            box = rgba.getchannel("A").getbbox()
            if box is None:
                raise RuntimeError(f"Empty HUD icon for {sid}")
            icon = rgba.crop(box)
        crops.append((sid, skill_id, icon))

    max_w = max(ic.size[0] for _, _, ic in crops)
    max_h = max(ic.size[1] for _, _, ic in crops)
    cols = 4
    rows = math.ceil(len(crops) / cols)
    cell_w = max_w + PAD * 2
    cell_h = max_h + PAD * 2
    atlas = Image.new("RGBA", (cols * cell_w, rows * cell_h), (0, 0, 0, 0))
    descriptors: list[dict] = []
    icon_map: dict[str, dict] = {}
    for idx, (sid, skill_id, ic) in enumerate(crops):
        col = idx % cols
        row = idx // cols
        px = col * cell_w + PAD
        py = row * cell_h + PAD
        iw, ih = ic.size
        atlas.paste(ic, (px, py))
        descriptors.append({
            "region": [px, py, iw, ih],
            "pivot": [round(iw * 0.5, 4), round(ih * 0.5, 4)],
            "source_frame": sid,
            "alpha_bounds": [round(-iw * 0.5, 4), round(-ih * 0.5, 4), iw, ih],
            "source_crop": [0, 0, iw, ih],
        })
        icon_map[skill_id] = {
            "hud_sprite_id": sid,
            "ready_frame": next(rf for s, _, rf in HUD_ICON_IDS if s == sid),
            "region": [px, py, iw, ih],
        }

    atlas_path = ATLAS_OUT / "ex_hud_icons.png"
    atlas.save(atlas_path, compress_level=9)
    tex_res = "res://" + atlas_path.relative_to(PROJECT).as_posix()
    tres_path = write_source_animation_tres(
        "ex_hud_icons",
        tex_res,
        [1.0, 1.0],
        descriptors,
        "16 HUD EX/2nd-Awakening/Weapon-EX/Master-EX ready icons from DefineSprite_4391 slots",
    )
    print(f"[icons] Packed 16 HUD icons -> {atlas_path.name} ({atlas.size[0]}x{atlas.size[1]})", flush=True)
    return {
        "texture": tex_res,
        "tres": "res://" + tres_path.relative_to(PROJECT).as_posix(),
        "atlas_size": list(atlas.size),
        "png_sha256": sha256_file(atlas_path),
        "icons": icon_map,
    }


def render_profile_batch(profile: str, keys: list[str]) -> dict[str, dict]:
    """Run bounded FFDec Java export for one class/effect profile and pack atlases."""
    if not keys:
        return {}
    by_sprite: dict[int, set[int]] = {}
    for k in keys:
        sp = ANIM_SPECS[k]
        by_sprite.setdefault(int(sp["sprite_id"]), set()).update(sp["frames"])

    results: dict[str, dict] = {}
    with tempfile.TemporaryDirectory(prefix=f"leba_ex_{profile}_") as tmp_str:
        tmp = Path(tmp_str)
        helper = tmp / "ExSkillsRenderer.java"
        helper.write_text(JAVA_RENDERER, encoding="utf-8")
        cp = str(FFDEC / "ffdec.jar") + os.pathsep + str(FFDEC / "lib" / "*")

        # Process up to 4 sprites per Java invocation to avoid heap/bitmap cache pressure
        sprite_items = list(by_sprite.items())
        bounds_map: dict[int, list[int]] = {}
        folders_map: dict[int, Path] = {}
        for i in range(0, len(sprite_items), 4):
            chunk = sprite_items[i : i + 4]
            cmd = [
                "java", "-Xmx3g", "-Djava.awt.headless=true",
                "-cp", cp, str(helper), str(SWF), str(tmp), profile,
            ]
            for sid, frames_set in chunk:
                cmd.append(f"{sid}:" + ",".join(str(f) for f in sorted(frames_set)))
            proc = subprocess.run(cmd, cwd=WORKSPACE, capture_output=True, text=True, encoding="utf-8", errors="replace")
            if proc.returncode != 0:
                raise RuntimeError(f"FFDec failed for profile={profile} chunk={[s for s, _ in chunk]}:\n{proc.stdout}\n{proc.stderr}")
            for line in proc.stdout.splitlines():
                if line.startswith("BOUNDS "):
                    vals = list(map(int, line.split()[1:]))
                    bounds_map[vals[0]] = vals[5:9]  # filter_twips
            for sid, _ in chunk:
                cands = [p for p in (tmp / str(sid)).iterdir() if p.is_dir() and p.name.startswith("DefineSprite_")]
                if len(cands) != 1:
                    raise RuntimeError(f"Expected 1 export folder for sprite {sid}, got {cands}")
                folders_map[sid] = cands[0]

        for k in keys:
            sp = ANIM_SPECS[k]
            sid = int(sp["sprite_id"])
            rec = pack_frames_to_atlas(
                key=k,
                sequence=sp["frames"],
                frame_dir=folders_map[sid],
                bounds_twips=bounds_map[sid],
                offset=sp["offset"],
                parent_scale=sp["scale"],
                source_desc=f"DefineSprite_{sid} f{sp['frames'][0]}..{sp['frames'][-1]} (profile={profile})",
            )
            results[k] = rec
            print(
                f"[{profile}] {k}: {rec['atlas_size'][0]}x{rec['atlas_size'][1]} "
                f"({rec['unique_frames']} uniq / {rec['frame_count']} frames)",
                flush=True,
            )
    return results


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audio", action="store_true")
    parser.add_argument("--icons", action="store_true")
    parser.add_argument("--profiles", nargs="+", choices=["crt0", "crt1", "crt2", "crt3", "fx", "fx_ext"])
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()

    if not SWF.is_file():
        raise FileNotFoundError(f"Original SWF not found: {SWF}")

    manifest: dict = {}
    if MANIFEST_OUT.is_file():
        manifest = json.loads(MANIFEST_OUT.read_text(encoding="utf-8"))
    manifest.setdefault("animations", {})
    manifest.setdefault("audio", {})

    do_audio = args.all or args.audio
    do_icons = args.all or args.icons
    profiles = ["crt0", "crt1", "crt2", "crt3", "fx", "fx_ext"] if args.all else (args.profiles or [])

    if not (do_audio or do_icons or profiles):
        parser.error("Specify --all, --audio, --icons, or --profiles ...")

    if do_audio:
        manifest["audio"] = import_audio()
    if do_icons:
        manifest["hud_icons"] = import_hud_icons()
    for prof in profiles:
        keys = [k for k, v in ANIM_SPECS.items() if v["profile"] == prof]
        manifest["animations"].update(render_profile_batch(prof, keys))
        MANIFEST_OUT.parent.mkdir(parents=True, exist_ok=True)
        MANIFEST_OUT.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    MANIFEST_OUT.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_OUT.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"[done] Wrote manifest -> {MANIFEST_OUT} (audio={len(manifest['audio'])}, anims={len(manifest['animations'])})", flush=True)


if __name__ == "__main__":
    main()
