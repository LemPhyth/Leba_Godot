"""Reproducible asset importer for Track: tower_hidden.

Imports:
- 6 hidden/tower stage maps (8946, 9295, 9361, 9631, 9888, 9982)
- Death Tower clear & Conqueror's Pot UI (9885, 9884)
- Xiaozhiche crash cutscene (9977) & True Ending screens (9614, 9588, 9587)
- 8 exclusive enemies/bosses (9307, 9336, 9398, 9690, 9753, 9838, 9962, 10008)
  including FFDec-rendered clean air poses (stripped independent hit marker) and
  boss/tower special effects (9329, 9843, 9529, 1381, 9992, 8728, 8793)
- 2 assigned BGMs (9411.mp3, 9638.mp3) and 3 assigned SFX (9320.mp3, 9327.mp3, 9328.mp3)

Strictly writes only inside this worktree under:
- assets/atlases/tower_hidden/
- assets/audio/tower_hidden/
- generated/animations/tower_hidden/
- data/patches/patch_tower_hidden.json (updates `asset_catalog_patch` section only)

Never modifies `project.godot`, `data/asset_catalog.json`, `content/index.tres`,
`content/flow.tres`, `scripts/main.gd`, `scripts/combat/battle.gd`, or `../res/`.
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

PROJECT = Path(__file__).resolve().parent.parent
WORKSPACE = PROJECT.parent
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"
RES = WORKSPACE / "res"
SPRITES_DIR = RES / "sprites"
FFDEC = WORKSPACE / "tools" / "swf" / "vendor" / "ffdec"

OUT_ATLAS = PROJECT / "assets" / "atlases" / "tower_hidden"
OUT_AUDIO = PROJECT / "assets" / "audio" / "tower_hidden"
OUT_ANIM = PROJECT / "generated" / "animations" / "tower_hidden"
PATCH_PATH = PROJECT / "data" / "patches" / "patch_tower_hidden.json"

PADDING = 2
MAX_ATLAS_WIDTH = 2048

JAVA_HELPER = r'''
import java.io.*;
import java.util.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.RECT;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class TowerHiddenHelper {
    public static void main(String[] args) throws Exception {
        SWF swf = new SWF(new FileInputStream(args[0]), false);
        File outRoot = new File(args[1]);
        outRoot.mkdirs();

        // Mode 1: BOUNDS:<id> -> print display rect with filters for pre-exported sprites
        // Mode 2: AIR:<id> -> strip independent "타격" child and render frames 1,2
        // Mode 3: RENDER:<id>:<f1,f2,...> -> render selected frames from SWF directly
        for (int i = 2; i < args.length; i++) {
            String[] parts = args[i].split(":");
            String mode = parts[0];
            int sid = Integer.parseInt(parts[1]);
            DefineSpriteTag s = (DefineSpriteTag) swf.getCharacter(sid);
            if (s == null) {
                System.out.printf("MISSING %d%n", sid);
                continue;
            }
            if ("BOUNDS".equals(mode)) {
                s.resetTimeline();
                RECT r = s.getRectWithStrokes();
                RECT b = s.getTimeline().getDisplayRectWithFilters();
                System.out.printf("BOUNDS %d %d %d %d %d %d %d %d %d%n",
                    sid, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
            } else if ("AIR".equals(mode)) {
                for (Tag t : s.getTags().toArrayList()) {
                    if (t instanceof PlaceObjectTypeTag && "\ud0c0\uaca9".equals(((PlaceObjectTypeTag) t).getInstanceName())) {
                        s.removeTag(t);
                    }
                }
                s.resetTimeline();
                s.setModified(true);
                swf.clearAllCache();
                RECT r = s.getRectWithStrokes();
                RECT b = s.getTimeline().getDisplayRectWithFilters();
                System.out.printf("AIRBOUNDS %d %d %d %d %d %d %d %d %d%n",
                    sid, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
                File outDir = new File(outRoot, "air_" + sid);
                outDir.mkdirs();
                List<Integer> frames = Arrays.asList(0, 1);
                new FrameExporter().exportSpriteFrames(null, outDir.getAbsolutePath(), swf, sid, frames, 1, new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
            } else if ("RENDER".equals(mode)) {
                s.resetTimeline();
                RECT r = s.getRectWithStrokes();
                RECT b = s.getTimeline().getDisplayRectWithFilters();
                System.out.printf("RENDERBOUNDS %d %d %d %d %d %d %d %d %d%n",
                    sid, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
                File outDir = new File(outRoot, "render_" + sid);
                outDir.mkdirs();
                List<Integer> frames = new ArrayList<>();
                for (String f : parts[2].split(",")) {
                    frames.add(Integer.parseInt(f) - 1);
                }
                new FrameExporter().exportSpriteFrames(null, outDir.getAbsolutePath(), swf, sid, frames, 1, new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
            } else if ("OMIT".equals(mode)) {
                // OMIT:<sid>:<frame>:<omit_cid1,omit_cid2,...>
                int targetFrame = Integer.parseInt(parts[2]);
                Set<Integer> omitSet = new HashSet<>();
                for (String c : parts[3].split(",")) {
                    omitSet.add(Integer.parseInt(c));
                }
                Map<Integer, Boolean> omittedDepths = new HashMap<>();
                for (Tag t : s.getTags().toArrayList()) {
                    if (t instanceof PlaceObjectTypeTag) {
                        PlaceObjectTypeTag p = (PlaceObjectTypeTag) t;
                        if (p.getCharacterId() > 0) {
                            omittedDepths.put(p.getDepth(), omitSet.contains(p.getCharacterId()));
                        }
                        if (omittedDepths.getOrDefault(p.getDepth(), false)) {
                            s.removeTag(t);
                        }
                    } else if (t instanceof RemoveObject2Tag) {
                        int d = ((RemoveObject2Tag) t).depth;
                        if (omittedDepths.getOrDefault(d, false)) {
                            s.removeTag(t);
                        }
                        omittedDepths.remove(d);
                    }
                }
                s.resetTimeline();
                s.setModified(true);
                swf.clearAllCache();
                RECT r = s.getRectWithStrokes();
                RECT b = s.getTimeline().getDisplayRectWithFilters();
                System.out.printf("OMITBOUNDS %d_%d %d %d %d %d %d %d %d %d%n",
                    sid, targetFrame, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
                File outDir = new File(outRoot, "omit_" + sid + "_" + targetFrame);
                outDir.mkdirs();
                List<Integer> frames = Arrays.asList(targetFrame - 1);
                new FrameExporter().exportSpriteFrames(null, outDir.getAbsolutePath(), swf, sid, frames, 1, new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
            }
        }
    }
}
'''

# Exact map placements from res/structure/game.xml
MAP_SPECS = [
    ("map_8946", 8946, [241.35, 211.45], 1, "root_50 奇怪的房子"),
    ("map_9295", 9295, [267.65, 93.0], 2, "root_66 哥布林王国"),
    ("map_9361", 9361, [391.45, 198.9], 2, "root_68 天空之城下方"),
    ("map_9631", 9631, [275.25, 202.45], 1, "root_73..root_92 死亡之塔"),
    ("map_9888", 9888, [307.55, 274.45], 1, "root_94 控制室"),
    ("map_9982", 9982, [270.0, 209.9], 1, "root_96 坠落的飞船"),
]

# Outer enemy -> (inner_sok_id, outer_offset_px, outer_scale, air_id, air_marker_info, hp_bar_info, frozen_info)
ENEMY_META = {
    9307: {
        "sok": 9307,
        "offset": [0.0, 0.0],
        "scale": [1.0, 1.0],
        "air": None,
        "bars": {},
        "frozen": None,
    },
    9336: {
        "sok": 9330,
        "offset": [7.05, -45.95],
        "scale": [1.0, 1.0],
        "air": 9335,
        "air_marker": {"source_id": 3889, "parent_id": 9335, "offset_px": [-16.5, 38.05], "scale": [0.7, 0.807]},
        "bars": {
            "3900": {"matrix": [0.546, 0.0, 0.0, 0.546, -30.65, 3.6], "depth": 55, "role": "frame", "texture_key": "enemy_hp_frame"},
            "9301": {"matrix": [1.0, 0.0, 0.0, 1.0, -30.25, 2.6], "depth": 57, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 16,
    },
    9398: {
        "sok": 9392,
        "offset": [-5.55, -67.05],
        "scale": [1.0, 1.0],
        "air": 9397,
        "air_marker": {"source_id": 8125, "parent_id": 9397, "offset_px": [-0.55, 45.6], "scale": [0.657, 0.744]},
        "bars": {
            "3900": {"matrix": [0.546, 0.0, 0.0, 0.546, -30.65, 3.6], "depth": 79, "role": "frame", "texture_key": "enemy_hp_frame"},
            "9301": {"matrix": [1.0, 0.0, 0.0, 1.0, -30.25, 2.6], "depth": 81, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 17,
    },
    9690: {
        "sok": 9684,
        "offset": [-0.5, -48.0],
        "scale": [0.908, 0.942],
        "air": 9689,
        "air_marker": {"source_id": 7422, "parent_id": 9689, "offset_px": [-1.85, 36.2], "scale": [0.594, 0.61]},
        "bars": {
            "3900": {"matrix": [0.594, 0.0, 0.0, 0.518, -28.45, 10.95], "depth": 142, "role": "frame", "texture_key": "enemy_hp_frame"},
            "7495": {"matrix": [1.0, 0.0, 0.0, 1.0, -28.45, 10.95], "depth": 144, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 157,
    },
    9753: {
        "sok": 9740,
        "offset": [-0.5, -48.0],
        "scale": [0.908, 0.942],
        "air": 9752,
        "air_marker": {"source_id": 7422, "parent_id": 9752, "offset_px": [-1.85, 36.2], "scale": [0.594, 0.61]},
        "bars": {
            "3900": {"matrix": [0.594, 0.0, 0.0, 0.518, -28.45, 10.95], "depth": 596, "role": "frame", "texture_key": "enemy_hp_frame"},
            "7495": {"matrix": [1.0, 0.0, 0.0, 1.0, -28.45, 10.95], "depth": 598, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 232,
    },
    9838: {
        "sok": 9830,
        "offset": [1.0, -55.7],
        "scale": [1.0, 1.0],
        "air": 9837,
        "air_marker": {"source_id": 7422, "parent_id": 9837, "offset_px": [3.25, -34.6], "scale": [0.594, 0.61]},
        "bars": {
            "3900": {"matrix": [0.546, 0.0, 0.0, 0.546, -30.65, 3.6], "depth": 552, "role": "frame", "texture_key": "enemy_hp_frame"},
            "9301": {"matrix": [1.0, 0.0, 0.0, 1.0, -30.25, 2.6], "depth": 554, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 17,
    },
    9962: {
        "sok": 9955,
        "offset": [-0.3, -48.15],
        "scale": [0.908, 0.942],
        "air": 9961,
        "air_marker": {"source_id": 7422, "parent_id": 9961, "offset_px": [0.85, 36.15], "scale": [0.594, 0.61]},
        "bars": {
            "3900": {"matrix": [0.594, 0.0, 0.0, 0.518, -28.45, 10.95], "depth": 210, "role": "frame", "texture_key": "enemy_hp_frame"},
            "7495": {"matrix": [1.0, 0.0, 0.0, 1.0, -28.45, 10.95], "depth": 212, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 157,
    },
    10008: {
        "sok": 9999,
        "offset": [-0.3, -48.15],
        "scale": [0.908, 0.942],
        "air": 10007,
        "air_marker": {"source_id": 9994, "parent_id": 10007, "offset_px": [0.85, 36.15], "scale": [0.594, 0.61]},
        "bars": {
            "3900": {"matrix": [0.594, 0.0, 0.0, 0.518, -28.45, 10.95], "depth": 44, "role": "frame", "texture_key": "enemy_hp_frame"},
            "7495": {"matrix": [1.0, 0.0, 0.0, 1.0, -28.45, 10.95], "depth": 46, "role": "fill", "texture_key": "enemy_hp_fill"},
        },
        "frozen_frame": 157,
    },
}

# Animation atlas specifications:
# key -> (source_sprite_id, frame_list, loop, parent_offset_px, parent_scale, mode)
# mode: "exported" (from ../res/sprites/DefineSprite_<id>), "air" (rendered without 타격), "render" (rendered from SWF)
def _rng(a: int, b: int) -> list[int]:
    return list(range(a, b + 1))


ANIM_SPECS: dict[str, tuple] = {
    # 9307 Goblin Kingdom Tree
    "enemy_9307_idle": (9307, [1], True, [0.0, 0.0], [1.0, 1.0], "exported"),
    "enemy_9307_fall": (9306, _rng(1, 35), False, [0.0, 0.0], [1.0, 1.0], "exported"),

    # 9336 Boss Tuoh (千人大将 图奥)
    "enemy_9336_base": (9330, _rng(1, 17), True, [7.05, -45.95], [1.0, 1.0], "exported"),
    "enemy_9336_attack": (9330, _rng(19, 83), False, [7.05, -45.95], [1.0, 1.0], "exported"),
    "enemy_9336_melee": (9330, _rng(85, 140), False, [7.05, -45.95], [1.0, 1.0], "exported"),
    "enemy_9336_ranged": (9330, _rng(141, 215), False, [7.05, -45.95], [1.0, 1.0], "exported"),
    "enemy_9336_dead": (9321, _rng(1, 11), False, [7.05, -45.95], [1.0, 1.0], "exported"),
    "enemy_9336_air": (9335, [1, 2], False, [0.0, -45.95], [1.0, 1.0], "air"),
    "fx_9329_wave": (9329, _rng(1, 5), False, [0.0, 0.0], [1.0, 1.0], "exported"),

    # 9398 Sky Castle Underground Boss
    "enemy_9398_base": (9392, _rng(1, 18), True, [-5.55, -67.05], [1.0, 1.0], "exported"),
    "enemy_9398_attack": (9392, _rng(20, 43) + _rng(64, 118), False, [-5.55, -67.05], [1.0, 1.0], "exported"),
    "enemy_9398_special": (9392, _rng(119, 220), False, [-5.55, -67.05], [1.0, 1.0], "exported"),
    "enemy_9398_dont_move": (9392, _rng(221, 345), False, [-5.55, -67.05], [1.0, 1.0], "exported"),
    "enemy_9398_dead": (9391, _rng(1, 37), False, [-5.55, -67.05], [1.0, 1.0], "exported"),
    "enemy_9398_air": (9397, [1, 2], False, [0.0, -67.05], [1.0, 1.0], "air"),

    # 9690 Duran (杜兰, Tower 5F/19F)
    "enemy_9690_base": (9684, _rng(1, 4) + _rng(151, 157), True, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9690_skills_a": (9684, _rng(5, 95), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9690_skills_b": (9684, _rng(96, 150) + _rng(161, 222), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9690_dead": (9668, _rng(1, 6), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9690_air": (9689, [1, 2], False, [0.0, -48.0], [1.0, 1.0], "air"),

    # 9753 Young Gade / Sky Knight (年轻的加德, Tower 10F)
    "enemy_9753_base": (9740, _rng(1, 4) + _rng(226, 232), True, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9753_skills_a": (9740, _rng(5, 41) + _rng(50, 115), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9753_skills_b": (9740, _rng(116, 174) + _rng(235, 330) + _rng(357, 403), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9753_dead": (9733, _rng(1, 7), False, [-0.5, -48.0], [0.908, 0.942], "exported"),
    "enemy_9753_air": (9752, [1, 2], False, [0.0, -48.0], [1.0, 1.0], "air"),

    # 9838 Ted Ray (泰德 雷, Tower 20F)
    "enemy_9838_base": (9830, _rng(1, 18), True, [1.0, -55.7], [1.0, 1.0], "exported"),
    "enemy_9838_skills_a": (9830, _rng(20, 46) + _rng(51, 108), False, [1.0, -55.7], [1.0, 1.0], "exported"),
    "enemy_9838_skills_b": (9830, _rng(109, 197), False, [1.0, -55.7], [1.0, 1.0], "exported"),
    "enemy_9838_satellite": (9830, _rng(198, 279), False, [1.0, -55.7], [1.0, 1.0], "exported"),
    "enemy_9838_dead": (9783, _rng(1, 50), False, [1.0, -55.7], [1.0, 1.0], "exported"),
    "enemy_9838_air": (9837, [1, 2], False, [0.0, -55.7], [1.0, 1.0], "air"),
    "fx_9843_neil": (9843, _rng(1, 33), False, [0.0, 0.0], [1.0, 1.0], "exported"),
    "fx_9529_steyr": (9529, _rng(1, 56), False, [0.0, 0.0], [1.0, 1.0], "exported"),
    "fx_1381_quantum": (1381, [1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50], False, [0.0, 0.0], [1.0, 1.0], "render"),

    # 9962 Fred (弗雷德, Control Room F94)
    "enemy_9962_base": (9955, _rng(1, 4) + _rng(151, 157), True, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_9962_skills_a": (9955, _rng(5, 150), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_9962_skills_b": (9955, _rng(161, 300), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_9962_skills_c": (9955, _rng(301, 374), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_9962_dead": (9927, _rng(1, 17), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_9962_air": (9961, [1, 2], False, [0.0, -48.15], [1.0, 1.0], "air"),

    # 10008 Magic Sword Hyperion (魔剑 亥伯龙神, Crashed Ship F96)
    "enemy_10008_base": (9999, _rng(1, 4) + _rng(151, 157), True, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_10008_skills_a": (9999, _rng(5, 149), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_10008_counter": (9999, _rng(161, 213), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_10008_dead": (9998, _rng(1, 69), False, [-0.3, -48.15], [0.908, 0.942], "exported"),
    "enemy_10008_air": (10007, [1, 2], False, [0.0, -48.15], [1.0, 1.0], "air"),
    "fx_9989_hyperion_wave": (9989, _rng(1, 18), False, [0.0, 0.0], [1.0, 1.0], "exported"),

    # Tower Floor Hazards & Cutscene
    "fx_8728_nuke": (8728, _rng(1, 40), False, [0.0, 0.0], [1.0, 1.0], "exported"),
    "fx_8793_totem": (8793, _rng(1, 40), True, [0.0, 0.0], [1.0, 1.0], "exported"),
    "cutscene_9977": (9977, [1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 53, 60, 70], False, [0.0, 0.0], [1.0, 1.0], "exported"),
}

AUDIO_SPECS = {
    "bgm": [
        ("bgm_9411", RES / "external" / "BGM" / "9411.mp3", "9411.mp3", "天空之城下方(root_68)/控制室(root_94) BGM"),
        ("bgm_9638", RES / "external" / "BGM" / "9638.mp3", "9638.mp3", "哥布林王国(root_66)/死亡之塔(root_73..92) BGM"),
    ],
    "sfx": [
        ("sfx_9320", RES / "sounds" / "9320.mp3", "9320.mp3", 9320, 9330, 19, 0, "千人大将 图奥 攻击/死亡音效 (9330 f19 & 9321 f5 inPoint=1900)"),
        ("sfx_9327", RES / "sounds" / "9327.mp3", "9327.mp3", 9327, 9330, 86, 0, "千人大将 图奥 重砸音效 (9330 f86)"),
        ("sfx_9328", RES / "sounds" / "9328.mp3", "9328.mp3", 9328, 9329, 2, 0, "千人大将 图奥 冲击波音效 (9329 f2)"),
    ],
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def run_java_helper(temp_dir: Path) -> tuple[dict[int, dict], dict[int, Path]]:
    helper = temp_dir / "TowerHiddenHelper.java"
    helper.write_text(JAVA_HELPER, encoding="utf-8")

    bounds_ids: set[int] = set()
    for _, sid, _, _, _ in MAP_SPECS:
        bounds_ids.add(sid)
    for sid in (9885, 9884, 9614, 9588, 9587):
        bounds_ids.add(sid)
    air_ids: set[int] = set()
    render_specs: dict[int, list[int]] = {}
    for _, (sid, frames, _, _, _, mode) in ANIM_SPECS.items():
        if mode == "exported":
            bounds_ids.add(sid)
        elif mode == "air":
            air_ids.add(sid)
        elif mode == "render":
            render_specs[sid] = frames

    cmd = [
        "java", "-Xmx2g", "-Djava.awt.headless=true",
        "-cp", str(FFDEC / "ffdec.jar") + os.pathsep + str(FFDEC / "lib" / "*"),
        str(helper), str(SWF), str(temp_dir),
    ]
    for sid in sorted(bounds_ids):
        cmd.append(f"BOUNDS:{sid}")
    for sid in sorted(air_ids):
        cmd.append(f"AIR:{sid}")
    for sid, frames in sorted(render_specs.items()):
        cmd.append(f"RENDER:{sid}:" + ",".join(map(str, frames)))
    # Clean UI renders for root_93 (omit placeholder cleartime 9850 & child pot 9884 from 9885 f2;
    # omit static baked open button 9859 from 9884 f1)
    cmd.append("OMIT:9885:2:9850,9884")
    cmd.append("OMIT:9884:1:9859")

    res = subprocess.run(cmd, cwd=WORKSPACE, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0:
        raise RuntimeError(f"FFDec helper failed:\n{res.stdout}\n{res.stderr}")

    bounds: dict[int | str, dict] = {}
    rendered_dirs: dict[int | str, Path] = {}
    for line in res.stdout.splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] in ("BOUNDS", "AIRBOUNDS", "RENDERBOUNDS"):
            sid = int(parts[1])
            vals = list(map(int, parts[2:10]))
            bounds[sid] = {"stroke_twips": vals[:4], "filter_twips": vals[4:]}
            if parts[0] == "AIRBOUNDS":
                d = temp_dir / f"air_{sid}"
                sub = list(d.glob("DefineSprite_*"))
                rendered_dirs[sid] = sub[0] if sub else d
            elif parts[0] == "RENDERBOUNDS":
                d = temp_dir / f"render_{sid}"
                sub = list(d.glob("DefineSprite_*"))
                rendered_dirs[sid] = sub[0] if sub else d
        elif parts[0] == "OMITBOUNDS":
            okey = parts[1]
            vals = list(map(int, parts[2:10]))
            bounds[okey] = {"stroke_twips": vals[:4], "filter_twips": vals[4:]}
            d = temp_dir / f"omit_{okey}"
            sub = list(d.glob("DefineSprite_*"))
            rendered_dirs[okey] = sub[0] if sub else d
    return bounds, rendered_dirs


def shelf_pack(crops: list[tuple[str, Image.Image]], max_w: int = MAX_ATLAS_WIDTH) -> tuple[Image.Image, dict[str, list[int]]]:
    """Pack unique cropped RGBA images onto a shelf-packed RGBA atlas."""
    if not crops:
        img = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
        return img, {}
    # Sort taller frames first for tighter packing
    ordered = sorted(crops, key=lambda kv: (-kv[1].height, -kv[1].width))
    # Ensure max_w accommodates widest frame
    widest = max(im.width for _, im in ordered) + PADDING * 2
    width = max(max_w, widest)
    x = PADDING
    y = PADDING
    row_h = 0
    placements: dict[str, list[int]] = {}
    max_used_x = PADDING
    for digest, im in ordered:
        w, h = im.size
        if x + w + PADDING > width and x > PADDING:
            x = PADDING
            y += row_h + PADDING
            row_h = 0
        placements[digest] = [x, y, w, h]
        x += w + PADDING
        max_used_x = max(max_used_x, x)
        row_h = max(row_h, h)
    total_h = y + row_h + PADDING
    total_w = min(width, max_used_x)
    atlas = Image.new("RGBA", (max(4, total_w), max(4, total_h)), (0, 0, 0, 0))
    for digest, im in ordered:
        px, py, _, _ = placements[digest]
        atlas.paste(im, (px, py))
    return atlas, placements


def write_source_animation_tres(key: str, rel_png: str, parent_scale: list[float], frames: list[dict], source_note: str) -> Path:
    out = OUT_ANIM / f"{key}.tres"
    lines = [
        '[gd_resource type="Resource" format=3]',
        '',
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_script"]',
        f'[ext_resource type="Texture2D" path="{rel_png}" id="2_tex"]',
        '',
        '[resource]',
        'script = ExtResource("1_script")',
        f'identifier = "{key}"',
        'texture = ExtResource("2_tex")',
    ]
    if parent_scale != [1.0, 1.0]:
        lines.append(f'parent_scale = Vector2({parent_scale[0]}, {parent_scale[1]})')
    # Format frames array in Godot .tres syntax
    frame_strs = []
    for f in frames:
        r = [float(v) for v in f["region"]]
        p = [float(v) for v in f["pivot"]]
        sf = float(f["source_frame"])
        frame_strs.append(
            '{\n'
            f'"pivot": [{p[0]}, {p[1]}],\n'
            f'"region": [{r[0]}, {r[1]}, {r[2]}, {r[3]}],\n'
            f'"source_frame": {sf}\n'
            '}'
        )
    lines.append('frames = Array[Dictionary]([' + ', '.join(frame_strs) + '])')
    safe_note = source_note.replace('"', '\\"')
    lines.append(f'source = "{safe_note}"')
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return out


def import_all() -> dict:
    OUT_ATLAS.mkdir(parents=True, exist_ok=True)
    OUT_AUDIO.mkdir(parents=True, exist_ok=True)
    OUT_ANIM.mkdir(parents=True, exist_ok=True)

    textures_patch: dict = {}
    animations_patch: dict = {}
    audio_patch: dict = {"music": {}, "sfx": {}}
    audio_events_patch: dict = {}
    outputs_patch: list[dict] = []

    with tempfile.TemporaryDirectory(prefix="leba_tower_hidden_") as tmp:
        temp_dir = Path(tmp)
        bounds, rendered_dirs = run_java_helper(temp_dir)

        # 1. Import 6 stage maps
        for key, sid, stage_pos, depth, note in MAP_SPECS:
            src_png = SPRITES_DIR / f"DefineSprite_{sid}" / "1.png"
            if not src_png.is_file():
                raise FileNotFoundError(f"Missing map sprite PNG: {src_png}")
            with Image.open(src_png) as raw:
                rgba = raw.convert("RGBA")
                rgba.load()
            ft = bounds[sid]["filter_twips"]
            crop = rgba.getchannel("A").getbbox()
            if crop is None:
                raise ValueError(f"Map {key} is completely transparent")
            cropped = rgba.crop(crop)
            out_png = OUT_ATLAS / f"{key}.png"
            cropped.save(out_png, compress_level=9)
            rel_path = "res://" + out_png.relative_to(PROJECT).as_posix()
            pivot = [round(-ft[0] / 20.0 - crop[0], 6), round(-ft[1] / 20.0 - crop[1], 6)]
            textures_patch[key] = {
                "path": rel_path,
                "region": [0, 0, cropped.width, cropped.height],
                "pivot": pivot,
                "source_bounds_twips": ft,
                "source_canvas_size": list(rgba.size),
                "union_crop": list(crop),
                "source_frame": 1,
                "source_id": sid,
                "stage_position": stage_pos,
                "stage_scale": [1.0, 1.0],
                "source_depth": depth,
                "note": note,
            }
            outputs_patch.append({"path": out_png.relative_to(PROJECT).as_posix(), "sha256": sha256_file(out_png), "bytes": out_png.stat().st_size})
            print(f"[MAP] {key}: {cropped.size}, pivot={pivot}, stage_pos={stage_pos}")

        # 2. Import UI / Clear / True Ending textures
        def export_ui_single(key: str, sid: int, frame_num: int, note: str, viewport_crop: tuple[int, int, int, int] | None = None, omit_key: str | None = None) -> None:
            if omit_key is not None and omit_key in rendered_dirs:
                src_png = rendered_dirs[omit_key] / f"{frame_num}.png"
                ft = bounds[omit_key]["filter_twips"]
            else:
                src_png = SPRITES_DIR / f"DefineSprite_{sid}" / f"{frame_num}.png"
                ft = bounds[sid]["filter_twips"]
            with Image.open(src_png) as raw:
                rgba = raw.convert("RGBA")
                rgba.load()
            if viewport_crop is not None:
                # viewport_crop is (vx0, vy0, vx1, vy1) in Flash stage coords relative to origin (0,0)
                ox = -ft[0] / 20.0
                oy = -ft[1] / 20.0
                cx0 = max(0, int(round(ox + viewport_crop[0])))
                cy0 = max(0, int(round(oy + viewport_crop[1])))
                cx1 = min(rgba.width, int(round(ox + viewport_crop[2])))
                cy1 = min(rgba.height, int(round(oy + viewport_crop[3])))
                cropped = rgba.crop((cx0, cy0, cx1, cy1))
                pivot = [round(ox - cx0, 6), round(oy - cy0, 6)]
                crop_box = [cx0, cy0, cx1, cy1]
            else:
                crop = rgba.getchannel("A").getbbox()
                if crop is None:
                    raise ValueError(f"UI texture {key} frame {frame_num} is empty")
                cropped = rgba.crop(crop)
                pivot = [round(-ft[0] / 20.0 - crop[0], 6), round(-ft[1] / 20.0 - crop[1], 6)]
                crop_box = list(crop)
            out_png = OUT_ATLAS / f"{key}.png"
            cropped.save(out_png, compress_level=9)
            rel_path = "res://" + out_png.relative_to(PROJECT).as_posix()
            textures_patch[key] = {
                "path": rel_path,
                "region": [0, 0, cropped.width, cropped.height],
                "pivot": pivot,
                "source_bounds_twips": ft,
                "union_crop": crop_box,
                "source_frame": frame_num,
                "source_id": sid,
                "note": note,
            }
            outputs_patch.append({"path": out_png.relative_to(PROJECT).as_posix(), "sha256": sha256_file(out_png), "bytes": out_png.stat().st_size})
            print(f"[UI]  {key}: {cropped.size}, pivot={pivot}")

        # F93 Death Tower Clear UI & Conqueror Pot (clean SWF renders omitting baked placeholder timer 9850, baked pot 9884, and baked button 9859)
        export_ui_single("ui_9885_clear", 9885, 2, "root_93 死亡之塔 CLEAR 结算底板 (9885 f2, omit 9850/9884)", omit_key="9885_2")
        export_ui_single("ui_9884_pot_closed", 9884, 1, "root_93 征服者袖珍罐待开启 (9884 f1, omit baked button 9859)", omit_key="9884_1")
        export_ui_single("ui_9884_pot_open", 9884, 2, "root_93 征服者袖珍罐开启中 (9884 f2)")
        # F97 True Ending screens (alpha bbox matches exact 550x400 viewport cleanly without vertical scroll canvas)
        export_ui_single("ending_9614_clear", 9614, 50, "root_97 ALL STAGE CLEAR (9614 f50)")
        export_ui_single("ending_9614_card", 9614, 140, "root_97 真结局演出主图 (9614 f140)")
        export_ui_single("ending_9614_settle", 9614, 273, "root_97 真结局结算面板 (9614 f273)")
        export_ui_single("ending_9588_hidden", 9588, 3, "root_97 隐藏结局文本: 发现了魔剑的秘密 (9588 f3)")
        export_ui_single("ending_9587_unlock", 9587, 2, "root_97 解锁提示: 隐藏角色大枪解锁 (9587 f2)")

        # 3. Import all deduplicated shelf-packed animations for 8 bosses + FX + F95 cutscene
        for key, (sid, frames, loop, parent_off, parent_scale, mode) in ANIM_SPECS.items():
            src_dir = rendered_dirs[sid] if mode in ("air", "render") else (SPRITES_DIR / f"DefineSprite_{sid}")
            ft = bounds[sid]["filter_twips"]
            unique_crops: dict[str, Image.Image] = {}
            frame_records: list[dict] = []
            last_valid_record: dict | None = None

            for fr in frames:
                png_path = src_dir / f"{fr}.png"
                if not png_path.is_file():
                    raise FileNotFoundError(f"Missing frame {fr} for {key} in {src_dir}")
                with Image.open(png_path) as raw:
                    rgba = raw.convert("RGBA")
                    rgba.load()
                # For cutscene 9977 (placed at stage (297.95, 185.5)), crop to exact 550x400 stage viewport
                if key == "cutscene_9977":
                    ox = -ft[0] / 20.0
                    oy = -ft[1] / 20.0
                    cx0 = max(0, int(round(ox - 298)))
                    cy0 = max(0, int(round(oy - 185)))
                    cx1 = min(rgba.width, int(round(ox + 252)))
                    cy1 = min(rgba.height, int(round(oy + 215)))
                    crop_box = (cx0, cy0, cx1, cy1)
                else:
                    crop_box = rgba.getchannel("A").getbbox()
                if crop_box is None:
                    # Transparent hold frame: reuse 2x2 transparent stub
                    stub = Image.new("RGBA", (2, 2), (0, 0, 0, 0))
                    digest = "empty_2x2"
                    unique_crops[digest] = stub
                    frame_records.append({"source_frame": fr, "digest": digest, "pivot": [0.0, 0.0]})
                    continue
                cropped = rgba.crop(crop_box)
                digest = hashlib.md5(cropped.tobytes() + f"{cropped.width}x{cropped.height}".encode()).hexdigest()
                if digest not in unique_crops:
                    unique_crops[digest] = cropped
                px = round(-ft[0] / 20.0 - crop_box[0] - parent_off[0] / parent_scale[0], 6)
                py = round(-ft[1] / 20.0 - crop_box[1] - parent_off[1] / parent_scale[1], 6)
                rec = {"source_frame": fr, "digest": digest, "pivot": [px, py]}
                frame_records.append(rec)
                last_valid_record = rec

            # Choose sensible max_width so atlas stays well below 4096x4096
            pack_w = MAX_ATLAS_WIDTH
            atlas_img, placements = shelf_pack(list(unique_crops.items()), max_w=pack_w)
            if atlas_img.height > 4096:
                atlas_img, placements = shelf_pack(list(unique_crops.items()), max_w=4096)
            if atlas_img.width > 4096 or atlas_img.height > 4096:
                raise RuntimeError(f"Atlas {key} exceeds 4096px limit: {atlas_img.size}")

            out_png = OUT_ATLAS / f"{key}.png"
            atlas_img.save(out_png, compress_level=9)
            rel_png = "res://" + out_png.relative_to(PROJECT).as_posix()

            out_frames = []
            for rec in frame_records:
                region = placements[rec["digest"]]
                out_frames.append({
                    "source_frame": rec["source_frame"],
                    "region": region,
                    "pivot": rec["pivot"],
                })

            source_note = f"DefineSprite_{sid} ({mode}); {len(frames)} frames ({len(unique_crops)} unique tiles); parent_off={parent_off}, parent_scale={parent_scale}"
            tres_path = write_source_animation_tres(key, rel_png, parent_scale, out_frames, source_note)

            animations_patch[key] = {
                "texture": rel_png,
                "tres": "res://" + tres_path.relative_to(PROJECT).as_posix(),
                "fps": 25,
                "loop": loop,
                "parent_scale": parent_scale,
                "parent_offset_px": parent_off,
                "source_sprite_id": sid,
                "frames": out_frames,
            }
            outputs_patch.append({"path": out_png.relative_to(PROJECT).as_posix(), "sha256": sha256_file(out_png), "bytes": out_png.stat().st_size})
            print(f"[ANIM] {key:24s}: {len(frames):3d}f -> {len(unique_crops):3d} unique tiles, atlas={atlas_img.size}")

    # 4. Copy assigned 2 BGMs + 3 SFX byte-identically
    for alias, src_path, dst_name, note in AUDIO_SPECS["bgm"]:
        if not src_path.is_file():
            raise FileNotFoundError(f"Missing assigned BGM: {src_path}")
        dst = OUT_AUDIO / dst_name
        shutil.copy2(src_path, dst)
        rel = "res://" + dst.relative_to(PROJECT).as_posix()
        audio_patch["music"][alias] = rel
        outputs_patch.append({"path": dst.relative_to(PROJECT).as_posix(), "sha256": sha256_file(dst), "bytes": dst.stat().st_size, "note": note})
        print(f"[BGM] {alias} -> {rel} ({dst.stat().st_size} bytes)")

    for alias, src_path, dst_name, sid, sp_id, fr_num, in_pt, note in AUDIO_SPECS["sfx"]:
        if not src_path.is_file():
            raise FileNotFoundError(f"Missing assigned SFX: {src_path}")
        dst = OUT_AUDIO / dst_name
        shutil.copy2(src_path, dst)
        rel = "res://" + dst.relative_to(PROJECT).as_posix()
        audio_patch["sfx"][alias] = rel
        audio_events_patch[alias] = {
            "sprite_id": sp_id,
            "frame": fr_num,
            "sound_id": sid,
            "in_point_samples_44100": in_pt,
            "note": note,
        }
        outputs_patch.append({"path": dst.relative_to(PROJECT).as_posix(), "sha256": sha256_file(dst), "bytes": dst.stat().st_size, "note": note})
        print(f"[SFX] {alias} -> {rel} ({dst.stat().st_size} bytes)")

    # Add 9320 death cue variant with exact SWF inPoint=1900 (DefineSprite_9321 f5)
    audio_patch["sfx"]["sfx_9320_death"] = audio_patch["sfx"]["sfx_9320"]
    audio_events_patch["sfx_9320_death"] = {
        "sprite_id": 9321,
        "frame": 5,
        "sound_id": 9320,
        "in_point_samples_44100": 1900,
        "note": "千人大将 图奥 死亡音效 (DefineSprite_9321 f5, inPoint=1900)",
    }

    # 5. Build source_geometry entries for all 8 enemies
    air_hit_markers = {}
    enemy_bars = {}
    enemy_frozen = {}
    for eid, meta in ENEMY_META.items():
        enemy_bars[str(eid)] = meta["bars"]
        if meta.get("air_marker"):
            am = meta["air_marker"]
            air_hit_markers[str(eid)] = {
                "animation": "enemy7437_air_hit_marker",
                "source_id": am["source_id"],
                "parent_id": am["parent_id"],
                "parent_frame": 1,
                "offset_px": am["offset_px"],
                "scale": am["scale"],
                "removed_parent_frame": 2,
                "source_frame_count": 7,
            }
        if meta.get("frozen_frame"):
            enemy_frozen[str(eid)] = {
                "inner_source_id": meta["sok"],
                "inner_source_frame": meta["frozen_frame"],
                "inner_root_placement": {"source_id": meta["sok"], "depth": 1, "name": "속", "matrix": [1.0, 0.0, 0.0, 1.0, 0.0, 0.0], "alpha_mult": 256},
                "inner_display_list": [
                    {"source_id": 7424, "depth": 1, "name": "얼음", "matrix": [1.0, 0.0, 0.0, 1.0, -5.55, 6.55], "alpha_mult": 256},
                    {"source_id": 7157, "depth": 3, "name": "얼음몸빵", "matrix": [1.0, 0.0, 0.0, 1.0, -1.1, -50.95], "alpha_mult": 0},
                ],
                "body_animation": "enemy7437_frozen",
                "container_frame_count": 145,
            }

    asset_catalog_patch = {
        "textures": textures_patch,
        "animations": animations_patch,
        "audio": audio_patch,
        "audio_events": audio_events_patch,
        "source_geometry": {
            "air_hit_markers": air_hit_markers,
            "battle_hud": {"enemy_bars": enemy_bars},
            "enemy_status": {"frozen": enemy_frozen},
        },
        "outputs": outputs_patch,
    }

    # Update or create data/patches/patch_tower_hidden.json
    PATCH_PATH.parent.mkdir(parents=True, exist_ok=True)
    patch_doc = {}
    if PATCH_PATH.is_file():
        patch_doc = json.loads(PATCH_PATH.read_text(encoding="utf-8"))
    patch_doc["track"] = "tower_hidden"
    patch_doc["asset_catalog_patch"] = asset_catalog_patch
    PATCH_PATH.write_text(json.dumps(patch_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\nDone! Imported {len(textures_patch)} textures, {len(animations_patch)} animations, {len(AUDIO_SPECS['bgm'])} BGMs, {len(AUDIO_SPECS['sfx'])} SFX.")
    print(f"Updated asset_catalog_patch in {PATCH_PATH}")
    return asset_catalog_patch


if __name__ == "__main__":
    import_all()
