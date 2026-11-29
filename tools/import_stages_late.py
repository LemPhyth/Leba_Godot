"""Standalone reproducible asset importer for Stage 7-10, 14 Enemies/Bosses & 3 Endings.

Reads strictly read-only from ../res/ and ../leba/雷巴的冒险EX.swf.
Writes ONLY into:
  - assets/audio/stages_late/
  - assets/atlases/stages_late/
  - generated/animations/stages_late/
  - data/stages_late_manifest.json

Never modifies project.godot, data/asset_catalog.json, or any shared controlled file.
"""
from __future__ import annotations

import hashlib
import json
import math
import shutil
import sys
from pathlib import Path
from PIL import Image

TOOLS_DIR = Path(__file__).resolve().parent
PROJECT = TOOLS_DIR.parent
WORKSPACE = PROJECT.parent
RES = WORKSPACE / "res"
SPRITES_DIR = RES / "sprites"
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"

ATLAS_DIR = PROJECT / "assets" / "atlases" / "stages_late"
AUDIO_DIR = PROJECT / "assets" / "audio" / "stages_late"
ANIM_DIR = PROJECT / "generated" / "animations" / "stages_late"
MANIFEST_PATH = PROJECT / "data" / "stages_late_manifest.json"

sys.path.insert(0, str(TOOLS_DIR))
import import_runtime_assets as shared  # noqa: E402

# ---------------------------------------------------------------------------
# 1. Assigned Audio (100% consumption: 5 BGM + 15 SFX)
# ---------------------------------------------------------------------------
BGM_SPECS: dict[str, dict] = {
    "stage9_gates13": {
        "file": "8678.mp3",
        "source_frame": "frame_43/DoAction.as",
        "stages": ["root_43", "root_45", "root_47", "root_52"],
    },
    "stage9_gate4": {
        "file": "9041.mp3",
        "source_frame": "frame_54/DoAction.as",
        "stages": ["root_54", "root_56", "root_58", "root_60", "root_62"],
    },
    "stage9_boss_r": {
        "file": "9285.mp3",
        "source_frame": "frame_64/DoAction.as",
        "stages": ["root_64"],
    },
    "stage10_boss_pop": {
        "file": "9413.mp3",
        "source_frame": "DefineSprite_9458/frame_3/DoAction.as",
        "stages": ["root_70"],
    },
    "stage10_ending": {
        "file": "9599.mp3",
        "source_frame": "DefineSprite_9614/frame_272/DoAction.as",
        "stages": ["root_71"],
    },
}

SFX_SPECS: dict[str, dict] = {
    "esther_cast": {"sound_id": 8366, "sprite_id": 8432, "frame": 35, "also_frames": [62, 89, 116], "in_point": 0},
    "esther_drop": {"sound_id": 8367, "sprite_id": 8432, "frame": 54, "also_frames": [81, 108, 135], "in_point": 0},
    "leona_flame": {"sound_id": 8383, "sprite_id": 8442, "frame": 44, "also_frames": [], "in_point": 0},
    "crane_revive": {"sound_id": 8694, "sprite_id": 8695, "frame": 5, "also_frames": [20], "in_point": 201},
    "missile_launch": {"sound_id": 8708, "sprite_id": 8709, "frame": 2, "also_frames": [], "in_point": 2400, "out_point": 26733},
    "monk_totem": {"sound_id": 8799, "sprite_id": 8888, "frame": 12, "also_frames": [], "in_point": 0, "out_point": 39195},
    "monk_jab": {"sound_id": 8802, "sprite_id": 8888, "frame": 21, "also_frames": [139, 176], "in_point": 1400, "out_point": 9458},
    "monk_hook": {"sound_id": 8805, "sprite_id": 8888, "frame": 30, "also_frames": [148, 171], "in_point": 200, "out_point": 7253},
    "monk_upper": {"sound_id": 8806, "sprite_id": 8888, "frame": 36, "also_frames": [], "in_point": 0, "out_point": 9246},
    "monk_combo": {"sound_id": 8808, "sprite_id": 8888, "frame": 49, "also_frames": [], "in_point": 0, "out_point": 50250},
    "monk_hurricane": {"sound_id": 8830, "sprite_id": 8888, "frame": 96, "also_frames": [], "in_point": 0, "out_point": 51120},
    "monk_slam": {"sound_id": 8842, "sprite_id": 8888, "frame": 125, "also_frames": [], "in_point": 0, "out_point": 17607},
    "agent_r_heavy": {"sound_id": 9175, "sprite_id": 9252, "frame": 21, "also_frames": [251, 344, 620, 684], "in_point": 0},
    "agent_r_cannon": {"sound_id": 9176, "sprite_id": 9252, "frame": 85, "also_frames": [], "in_point": 0},
    "stage10_quake": {"sound_id": 9440, "sprite_id": 9458, "frame": 42, "also_frames": [], "in_point": 0},
}

# ---------------------------------------------------------------------------
# 2. Animation Specs: key -> (sprite_id, frames, loop, offset_px, parent_scale, max_atlas_dim)
#    All offsets and parent_scales come straight from XML DefineSprite outer->inner placements.
# ---------------------------------------------------------------------------
def _rng(a: int, b: int, step: int = 1, must_include: list[int] | None = None) -> list[int]:
    seq = list(range(a, b + 1, step))
    if b not in seq:
        seq.append(b)
    if must_include:
        for f in must_include:
            if a <= f <= b and f not in seq:
                seq.append(f)
        seq.sort()
    return seq


ANIMATION_SPECS: dict[str, dict] = {
    # --- Enemy 8326 (Stage 7 Boss Fred) ---
    "enemy8326_idle": {"sid": 8317, "frames": [1], "loop": True, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_move": {"sid": 8317, "frames": [1, 2, 3, 4], "loop": True, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_attack": {"sid": 8317, "frames": _rng(5, 64, 2, [9, 16, 28, 46, 49, 64]), "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_darkness": {"sid": 8317, "frames": _rng(65, 114, 2, [70, 100, 101, 114]), "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_ranged": {"sid": 8317, "frames": _rng(115, 185, 2, [121, 126, 130, 134, 138, 142, 145, 149, 153, 185]), "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_swamp": {"sid": 8317, "frames": _rng(186, 225, 2, [211, 225]), "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_hit": {"sid": 8317, "frames": [226, 227, 228, 229, 230], "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_frozen": {"sid": 8317, "frames": [231], "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_dead": {"sid": 8317, "frames": [232], "loop": False, "offset": [0.0, -75.2], "scale": [1.0, 1.0]},
    "enemy8326_air": {"sid": 8325, "frames": [1, 2], "loop": False, "offset": [33.0, -76.9], "scale": [1.0, 1.0]},

    # --- Enemy 8435 (Stage 8 Dual Boss 1 - Amaterasu Esther) ---
    "enemy8435_idle": {"sid": 8432, "frames": [1], "loop": True, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_move": {"sid": 8432, "frames": [1, 2, 3, 4], "loop": True, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_attack": {"sid": 8432, "frames": _rng(5, 33, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_pumpkin1": {"sid": 8432, "frames": _rng(34, 60, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_pumpkin2": {"sid": 8432, "frames": _rng(61, 87, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_pumpkin3": {"sid": 8432, "frames": _rng(88, 114, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_pumpkin_all": {"sid": 8432, "frames": _rng(115, 141, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_special": {"sid": 8432, "frames": _rng(142, 169, 1), "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_hit": {"sid": 8432, "frames": [170, 171, 172, 173, 174, 175], "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_frozen": {"sid": 8432, "frames": [176], "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_dead": {"sid": 8432, "frames": [177], "loop": False, "offset": [5.5, -60.0], "scale": [1.0, 1.0]},
    "enemy8435_air": {"sid": 8434, "frames": [1, 2], "loop": False, "offset": [-1.9, -52.2], "scale": [0.99, 0.99]},

    # --- Enemy 8444 (Stage 8 Dual Boss 2 - Flame Leona) ---
    "enemy8444_idle": {"sid": 8442, "frames": [1], "loop": True, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_move": {"sid": 8442, "frames": [1, 2, 3, 4], "loop": True, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_attack": {"sid": 8442, "frames": _rng(5, 31, 1), "loop": False, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_flame": {"sid": 8442, "frames": _rng(32, 147, 2, [32, 44, 58, 72, 84, 96, 106, 115, 126, 147]), "loop": False, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_hit": {"sid": 8442, "frames": [148, 149, 150, 151, 152, 153], "loop": False, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_frozen": {"sid": 8442, "frames": [154], "loop": False, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_dead": {"sid": 8442, "frames": [155], "loop": False, "offset": [5.0, -69.0], "scale": [1.0, 1.0]},
    "enemy8444_air": {"sid": 8443, "frames": [1, 2], "loop": False, "offset": [12.5, -53.5], "scale": [1.0, 1.0]},

    # --- Enemy 8565 (Stage 9 Gate 1 Boss - Agent T) ---
    "enemy8565_idle": {"sid": 8556, "frames": [1], "loop": True, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_move": {"sid": 8556, "frames": [1, 2, 3, 4], "loop": True, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_attack": {"sid": 8556, "frames": _rng(5, 45, 1), "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_combo": {"sid": 8556, "frames": _rng(46, 162, 3, [48, 140, 143, 162]), "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_barrage": {"sid": 8556, "frames": _rng(164, 239, 2, [164, 175, 183, 194, 202, 213, 221, 232, 239]), "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_revive": {"sid": 8556, "frames": _rng(240, 291, 2, [240, 256, 262, 266, 282, 288, 291]), "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_hit": {"sid": 8556, "frames": _rng(292, 300, 1), "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_frozen": {"sid": 8556, "frames": [301], "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_dead": {"sid": 8556, "frames": [302], "loop": False, "offset": [0.0, -46.5], "scale": [1.0, 1.0]},
    "enemy8565_air": {"sid": 8564, "frames": [1, 2], "loop": False, "offset": [2.1, -38.8], "scale": [1.0, 1.0]},

    # --- Enemy 8624 (Stage 9 Cyber Zombie) ---
    "enemy8624_idle": {"sid": 8620, "frames": [1], "loop": True, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_move": {"sid": 8620, "frames": [1, 2, 3, 4], "loop": True, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_attack": {"sid": 8620, "frames": _rng(5, 40, 1), "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_slam": {"sid": 8620, "frames": _rng(41, 76, 1), "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_hit": {"sid": 8620, "frames": [77, 78, 79, 80, 81, 82], "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_frozen": {"sid": 8620, "frames": [83], "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_dead": {"sid": 8620, "frames": [84], "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_escort": {"sid": 8620, "frames": [151, 152, 153, 154], "loop": True, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_explode": {"sid": 8620, "frames": _rng(155, 178, 1), "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},
    "enemy8624_air": {"sid": 8623, "frames": [1, 2], "loop": False, "offset": [0.0, -41.0], "scale": [1.0, 1.0]},

    # --- Enemy 8721 (Stage 9 Gate 2 - Missile Turret) ---
    "enemy8721_idle": {"sid": 8719, "frames": [1], "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy8721_salvo1": {"sid": 8719, "frames": _rng(2, 74, 3, [2, 18, 36, 51, 74]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy8721_salvo2": {"sid": 8719, "frames": _rng(76, 159, 4, [76, 83, 102, 121, 159]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy8721_sweep": {"sid": 8719, "frames": _rng(160, 225, 3, [160, 225]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy8721_dead": {"sid": 8719, "frames": [226], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy8721_air": {"sid": 8720, "frames": _rng(1, 10, 1), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},

    # --- Enemy 8760 (Stage 9 Gate 2 Boss - Agent G, inner scaleX = -1.0) ---
    "enemy8760_idle": {"sid": 8752, "frames": [1], "loop": True, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_move": {"sid": 8752, "frames": [1, 2, 3, 4], "loop": True, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_attack": {"sid": 8752, "frames": _rng(5, 19, 1), "loop": False, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_counter": {"sid": 8752, "frames": _rng(21, 42, 1), "loop": False, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_hit": {"sid": 8752, "frames": _rng(43, 50, 1), "loop": False, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_dead": {"sid": 8752, "frames": [51], "loop": False, "offset": [1.1, -32.0], "scale": [-1.0, 1.0]},
    "enemy8760_shield": {"sid": 8755, "frames": [1, 2, 3, 4], "loop": False, "offset": [-0.3, -48.9], "scale": [1.0, 1.0]},
    "enemy8760_air": {"sid": 8759, "frames": [1, 2], "loop": False, "offset": [0.1, -32.0], "scale": [-1.0, 1.0]},

    # --- Enemy 8890 (Stage 9 Gate 3 - Agent R Clones / Monk) ---
    "enemy8890_idle": {"sid": 8888, "frames": [1], "loop": True, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_move": {"sid": 8888, "frames": [1, 2, 3, 4], "loop": True, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_totem": {"sid": 8888, "frames": _rng(5, 20, 1), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_combo": {"sid": 8888, "frames": _rng(21, 80, 2, [21, 23, 30, 36, 37, 48, 49, 51, 58, 64, 80]), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_hurricane": {"sid": 8888, "frames": _rng(81, 110, 1), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_slam": {"sid": 8888, "frames": _rng(111, 138, 1), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_rush": {"sid": 8888, "frames": _rng(139, 154, 1), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_hit": {"sid": 8888, "frames": _rng(155, 161, 1), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_frozen": {"sid": 8888, "frames": [162], "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_dead": {"sid": 8888, "frames": [163], "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_pull": {"sid": 8888, "frames": _rng(166, 245, 2, [171, 176, 195, 196, 224, 230, 245]), "loop": False, "offset": [0.0, -47.0], "scale": [1.0, 1.0]},
    "enemy8890_air": {"sid": 8889, "frames": [1, 2], "loop": False, "offset": [-2.3, -47.4], "scale": [1.0, 1.0]},

    # --- Enemy 8967 (Stage 9 Gate 4 Room 1/2 - Prison Warning Laser 8966) ---
    "enemy8967_idle": {"sid": 8966, "frames": [1], "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "enemy8967_blast": {"sid": 8966, "frames": _rng(2, 23, 1), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},

    # --- Enemy 9036 (Stage 9 Gate 4 - Heavy Mech Robot) ---
    "enemy9036_idle": {"sid": 9031, "frames": [1], "loop": True, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_move": {"sid": 9031, "frames": [1, 2, 3, 4], "loop": True, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_melee": {"sid": 9031, "frames": _rng(5, 44, 1), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_gatling": {"sid": 9031, "frames": _rng(45, 96, 2, [45, 57, 69, 81, 96]), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_laser": {"sid": 9031, "frames": _rng(97, 184, 3, [97, 115, 121, 125, 129, 133, 139, 145, 151, 184]), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_overload": {"sid": 9031, "frames": _rng(186, 249, 2, [186, 216, 249]), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_hit": {"sid": 9031, "frames": _rng(250, 256, 1), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_frozen": {"sid": 9031, "frames": [257], "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_dead": {"sid": 9031, "frames": [258], "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_charge": {"sid": 9031, "frames": _rng(259, 295, 1), "loop": False, "offset": [8.4, -66.5], "scale": [1.0, 1.0]},
    "enemy9036_air": {"sid": 9035, "frames": [1, 2], "loop": False, "offset": [0.0, -62.0], "scale": [1.0, 1.0]},

    # --- Enemy 9158 (Stage 9 Gate 4 Room 6 - Falling Debris Hazard) ---
    "enemy9158_idle": {"sid": 9158, "frames": [1], "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy9158_fall": {"sid": 9158, "frames": _rng(2, 63, 3, [2, 25, 33, 40, 62, 63]), "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},

    # --- Enemy 9260 / 9271 / 9276 (Stage 9 Boss - Agent R Ultimate Weapon) ---
    "enemy9260_idle": {"sid": 9252, "frames": [1], "loop": True, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p1_stomp": {"sid": 9252, "frames": _rng(2, 75, 4, [2, 21, 58, 61, 75]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p1_cannon": {"sid": 9252, "frames": _rng(76, 155, 4, [76, 85, 109, 117, 127, 136, 155]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p1_sweep": {"sid": 9252, "frames": _rng(156, 223, 4, [156, 185, 223]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p1_laser": {"sid": 9252, "frames": _rng(224, 313, 4, [224, 251, 277, 292, 304, 313]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p2_shift": {"sid": 9252, "frames": _rng(314, 365, 3, [314, 344, 365]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p2_attack": {"sid": 9252, "frames": _rng(366, 510, 6, [366, 382, 401, 437, 455, 510]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p3_shift": {"sid": 9252, "frames": _rng(511, 551, 3, [511, 551]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_p3_grab": {"sid": 9252, "frames": _rng(552, 640, 4, [552, 580, 594, 620, 621, 640]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9260_dead": {"sid": 9252, "frames": _rng(641, 724, 4, [641, 684, 706, 724]), "loop": False, "offset": [-20.0, -153.1], "scale": [1.0, 1.0]},
    "enemy9271_idle": {"sid": 9267, "frames": [1, 2, 3], "loop": False, "offset": [-0.8, -25.2], "scale": [1.0, 1.0]},
    "enemy9271_air": {"sid": 9270, "frames": [1, 2], "loop": False, "offset": [-1.0, 0.0], "scale": [1.0, 1.0]},
    "enemy9276_core": {"sid": 9275, "frames": [1, 2], "loop": False, "offset": [-2.8, -76.7], "scale": [1.0, 1.0], "allow_empty": True},

    # --- Enemy 9474 (Stage 10 Auxiliary - Kiri / 奸商) ---
    "enemy9474_states": {"sid": 9473, "frames": [1, 2, 3], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "enemy9474_rubble": {"sid": 9470, "frames": _rng(1, 12, 1), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},

    # --- Enemy 9526 (Stage 10 Final Boss - Launcher Pop) ---
    "enemy9526_idle": {"sid": 9509, "frames": [1, 5], "loop": True, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_move": {"sid": 9509, "frames": [1, 2, 3, 4], "loop": True, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_hit": {"sid": 9509, "frames": _rng(6, 16, 1), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_frozen": {"sid": 9509, "frames": [17], "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_dead": {"sid": 9486, "frames": _rng(1, 50, 2, [1, 50]), "loop": False, "offset": [9.0, 0.0], "scale": [1.0, 1.0]},
    "enemy9526_kick": {"sid": 9509, "frames": _rng(20, 50, 1), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_gatling": {"sid": 9509, "frames": _rng(51, 122, 2, [51, 57, 74, 82, 94, 107, 118, 122]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_dash": {"sid": 9509, "frames": _rng(123, 163, 2, [123, 127, 141, 147, 156, 163]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_quantum": {"sid": 9509, "frames": _rng(164, 180, 1), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_stinger": {"sid": 9509, "frames": _rng(181, 230, 2, [181, 198, 206, 230]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_laser": {"sid": 9509, "frames": _rng(231, 340, 3, [231, 237, 272, 282, 285, 311, 340]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_steyr": {"sid": 9509, "frames": _rng(341, 378, 2, [341, 345, 350, 378]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_satellite": {"sid": 9509, "frames": _rng(379, 535, 5, [379, 382, 420, 460, 500, 535]), "loop": False, "offset": [1.0, -55.7], "scale": [1.0, 1.0]},
    "enemy9526_air": {"sid": 9525, "frames": [1, 2], "loop": False, "offset": [0.2, 10.4], "scale": [1.0, 1.0]},

    # --- Stage Hazards & Boss Skill Effects ---
    "fx_swamp_8280": {"sid": 8280, "frames": [1, 2, 20, 36, 72], "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_blache_8395": {"sid": 8395, "frames": [1, 2], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_pumpkin_1395": {"sid": 1395, "frames": _rng(1, 49, 2, [1, 2, 37, 41, 49]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_crane_8695": {"sid": 8695, "frames": _rng(1, 32, 2, [1, 5, 17, 20, 32]), "loop": False, "offset": [85.4, 35.8], "scale": [1.0, 1.0]},
    "fx_nuclear_8728": {"sid": 8728, "frames": _rng(1, 40, 2, [1, 17, 18, 29, 32, 40]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_totem_8793": {"sid": 8793, "frames": _rng(1, 40, 2, [1, 2, 20, 40]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_order_8910": {"sid": 8910, "frames": [1, 2, 3, 4, 5], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_prison_8968": {"sid": 8968, "frames": _rng(1, 11, 1), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "fx_wind_9161": {"sid": 9161, "frames": [1, 2], "loop": True, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_rboss_missile_9259": {"sid": 9259, "frames": _rng(1, 32, 2, [1, 2, 3, 16, 32]), "loop": False, "offset": [-178.1, -41.6], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_quantum_1381": {"sid": 1381, "frames": _rng(1, 103, 4, [1, 2, 35, 45, 53, 86, 96, 103]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_steyr_9529": {"sid": 9529, "frames": _rng(1, 56, 3, [1, 2, 30, 34, 38, 56]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_satellite_9540": {"sid": 9540, "frames": _rng(1, 44, 2, [1, 2, 21, 23, 34, 44]), "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},
    "fx_magicsword_9457": {"sid": 9457, "frames": [1, 30, 69, 100, 124, 160, 201], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0], "allow_empty": True},

    # --- Stage Maps (Static + Animated Keyframes) ---
    "map_8278": {"sid": 8278, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_8419": {"sid": 8419, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_8508": {"sid": 8508, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_8679": {"sid": 8679, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_8783": {"sid": 8783, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_8967": {"sid": 8967, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9132": {"sid": 9132, "frames": [1, 35, 76, 110], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9141": {"sid": 9141, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9150": {"sid": 9150, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9153": {"sid": 9153, "frames": [1, 72, 86, 304], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9163": {"sid": 9163, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "map_9458": {"sid": 9458, "frames": [1, 42, 85, 173, 185], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},

    # --- Stage 10 Endings & Clear UI (DefineSprite_9614 family) ---
    "ending_all_clear_9569": {"sid": 9569, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "ending_cards_9588": {"sid": 9588, "frames": [1, 2, 3], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "ending_credits_9598": {"sid": 9598, "frames": [1], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "ending_clear_panel_9614": {"sid": 9614, "frames": [273], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "ending_pama_9607": {"sid": 9607, "frames": [1, 2, 3], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
    "ending_unlock_9613": {"sid": 9613, "frames": [2], "loop": False, "offset": [0.0, 0.0], "scale": [1.0, 1.0]},
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def find_sprite_dir(sid: int) -> Path:
    exact = SPRITES_DIR / f"DefineSprite_{sid}"
    if exact.is_dir():
        return exact
    matches = sorted(SPRITES_DIR.glob(f"DefineSprite_{sid}_*"))
    if matches:
        return matches[0]
    raise FileNotFoundError(f"Missing extracted sprite folder for DefineSprite_{sid} in {SPRITES_DIR}")


def pack_animation(key: str, spec: dict, bounds: dict[int, dict]) -> dict:
    sid = int(spec["sid"])
    sequence: list[int] = list(spec["frames"])
    loop = bool(spec.get("loop", False))
    offset = list(spec.get("offset", [0.0, 0.0]))
    parent_scale = list(spec.get("scale", [1.0, 1.0]))
    allow_empty = bool(spec.get("allow_empty", False))

    sdir = find_sprite_dir(sid)
    rect = bounds[sid]["filter_twips"]
    expected_size = (math.ceil((rect[2] - rect[0]) / 20), math.ceil((rect[3] - rect[1]) / 20))

    # Load and trim frames, deduplicating identical trimmed pixel buffers losslessly
    unique_crops: list[tuple[str, Image.Image, tuple[int, int]]] = []
    hash_to_idx: dict[str, int] = {}
    frame_meta: list[dict] = []

    for fnum in sequence:
        p = sdir / f"{fnum}.png"
        if not p.is_file():
            raise FileNotFoundError(f"Missing source frame {p} for {key}")
        with Image.open(p) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        if rgba.size != expected_size:
            raise ValueError(f"Bounds mismatch for {key} sid={sid} f={fnum}: {rgba.size} != {expected_size}")
        box = rgba.getchannel("A").getbbox()
        if box is None:
            if not allow_empty and len(sequence) == 1:
                raise ValueError(f"Empty frame for single-frame animation {key} sid={sid} f={fnum}")
            crop = (0, 0, 1, 1)
            cropped = Image.new("RGBA", (1, 1), (0, 0, 0, 0))
            alpha_box = None
        else:
            crop = box
            cropped = rgba.crop(crop)
            alpha_box = box

        # Lossless deduplication key: dimensions + raw RGBA bytes hash
        digest = hashlib.sha256(f"{cropped.size[0]}x{cropped.size[1]}:".encode() + cropped.tobytes()).hexdigest()
        if digest not in hash_to_idx:
            hash_to_idx[digest] = len(unique_crops)
            unique_crops.append((digest, cropped, cropped.size))
        uidx = hash_to_idx[digest]

        pivot = [
            round(-rect[0] / 20.0 - crop[0] - offset[0] / parent_scale[0], 6),
            round(-rect[1] / 20.0 - crop[1] - offset[1] / parent_scale[1], 6),
        ]
        if alpha_box:
            ab = [
                round((alpha_box[0] - crop[0] - pivot[0]) * parent_scale[0], 6),
                round((alpha_box[1] - crop[1] - pivot[1]) * parent_scale[1], 6),
                round((alpha_box[2] - alpha_box[0]) * parent_scale[0], 6),
                round((alpha_box[3] - alpha_box[1]) * parent_scale[1], 6),
            ]
        else:
            ab = [0.0, 0.0, 0.0, 0.0]

        frame_meta.append({
            "unique_idx": uidx,
            "source_frame": fnum,
            "pivot": pivot,
            "alpha_bounds": ab,
            "crop": list(crop),
        })

    # Shelf-pack unique crops (sorted by descending height for tight packing)
    pad = 2
    max_w = 4096
    order = sorted(range(len(unique_crops)), key=lambda idx: (-unique_crops[idx][2][1], -unique_crops[idx][2][0]))
    placements: dict[int, tuple[int, int, int, int]] = {}
    sx = sy = row_h = atlas_w = 0
    for uidx in order:
        w, h = unique_crops[uidx][2]
        cell_w = w + pad * 2
        cell_h = h + pad * 2
        if cell_w > max_w:
            raise ValueError(f"Single frame wider than {max_w}px in {key}: {w}x{h}")
        if sx + cell_w > max_w:
            sx = 0
            sy += row_h
            row_h = 0
        placements[uidx] = (sx + pad, sy + pad, w, h)
        sx += cell_w
        row_h = max(row_h, cell_h)
        atlas_w = max(atlas_w, sx)
    atlas_h = sy + row_h
    if atlas_h > 4096:
        raise ValueError(f"Atlas {key} exceeds 4096px height: {atlas_w}x{atlas_h} ({len(unique_crops)} unique frames)")

    atlas = Image.new("RGBA", (max(1, atlas_w), max(1, atlas_h)), (0, 0, 0, 0))
    for uidx, (_, img, _) in enumerate(unique_crops):
        px, py, _, _ = placements[uidx]
        atlas.paste(img, (px, py))

    ATLAS_DIR.mkdir(parents=True, exist_ok=True)
    png_path = ATLAS_DIR / f"{key}.png"
    atlas.save(png_path, compress_level=6)
    res_png = "res://" + png_path.relative_to(PROJECT).as_posix()

    descriptors = []
    for fm in frame_meta:
        px, py, w, h = placements[fm["unique_idx"]]
        descriptors.append({
            "region": [float(px), float(py), float(w), float(h)],
            "pivot": fm["pivot"],
            "source_frame": float(fm["source_frame"]),
            "alpha_bounds": fm["alpha_bounds"],
        })

    # Write SourceAnimation .tres
    ANIM_DIR.mkdir(parents=True, exist_ok=True)
    tres_path = ANIM_DIR / f"{key}.tres"
    res_tres = "res://" + tres_path.relative_to(PROJECT).as_posix()
    write_source_animation_tres(tres_path, key, res_png, parent_scale, descriptors, sid)

    return {
        "key": key,
        "texture": res_png,
        "animation_resource": res_tres,
        "fps": 25,
        "loop": loop,
        "source_sprite_id": sid,
        "source_frame_sequence": sequence,
        "unique_packed_frames": len(unique_crops),
        "atlas_size": [atlas_w, atlas_h],
        "parent_offset_px": offset,
        "parent_scale": parent_scale,
        "frames": descriptors,
        "sha256": sha256_file(png_path),
        "bytes": png_path.stat().st_size,
    }


def _gd_val(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(float(v)) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(_gd_val(x) for x in v) + "]"
    if isinstance(v, dict):
        items = [f"{json.dumps(k, ensure_ascii=False)}: {_gd_val(val)}" for k, val in sorted(v.items())]
        return "{\n" + ",\n".join(items) + "\n}"
    raise TypeError(type(v))


def write_source_animation_tres(
    path: Path,
    identifier: str,
    texture_res_path: str,
    parent_scale: list[float],
    frames: list[dict],
    sid: int,
) -> None:
    frames_str = ", ".join(_gd_val(f) for f in frames)
    scale_line = ""
    if parent_scale != [1.0, 1.0]:
        scale_line = f"parent_scale = Vector2({parent_scale[0]}, {parent_scale[1]})\n"
    text = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_sa"]\n'
        f'[ext_resource type="Texture2D" path="{texture_res_path}" id="2_tex"]\n\n'
        "[resource]\n"
        'script = ExtResource("1_sa")\n'
        f'identifier = "{identifier}"\n'
        'texture = ExtResource("2_tex")\n'
        f"{scale_line}"
        f"frames = Array[Dictionary]([{frames_str}])\n"
        f'source = "DefineSprite_{sid} via tools/import_stages_late.py; lossless pivot-preserving atlas."\n'
    )
    path.write_text(text, encoding="utf-8")


def import_audio() -> tuple[dict, dict, list[dict]]:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    music_map: dict[str, str] = {}
    sfx_map: dict[str, str] = {}
    audio_events: dict[str, dict] = {}
    records: list[dict] = []

    for alias, info in BGM_SPECS.items():
        src = RES / "external" / "BGM" / info["file"]
        if not src.is_file():
            raise FileNotFoundError(f"Missing BGM source: {src}")
        dst = AUDIO_DIR / info["file"]
        shutil.copy2(src, dst)
        res_path = "res://" + dst.relative_to(PROJECT).as_posix()
        music_map[alias] = res_path
        records.append({
            "kind": "bgm",
            "alias": alias,
            "path": res_path,
            "source": src.relative_to(WORKSPACE).as_posix(),
            "sha256": sha256_file(dst),
            "bytes": dst.stat().st_size,
            "stages": info["stages"],
            "source_frame": info["source_frame"],
        })

    for alias, info in SFX_SPECS.items():
        fname = f"{info['sound_id']}.mp3"
        src = RES / "sounds" / fname
        if not src.is_file():
            raise FileNotFoundError(f"Missing SFX source: {src}")
        dst = AUDIO_DIR / fname
        shutil.copy2(src, dst)
        res_path = "res://" + dst.relative_to(PROJECT).as_posix()
        sfx_map[alias] = res_path
        ev = {
            "sprite_id": info["sprite_id"],
            "frame": info["frame"],
            "also_frames": info.get("also_frames", []),
            "sound_id": info["sound_id"],
            "in_point_samples_44100": info.get("in_point", 0),
        }
        if "out_point" in info:
            ev["out_point_samples_44100"] = info["out_point"]
        audio_events[alias] = ev
        records.append({
            "kind": "sfx",
            "alias": alias,
            "path": res_path,
            "source": src.relative_to(WORKSPACE).as_posix(),
            "sha256": sha256_file(dst),
            "bytes": dst.stat().st_size,
            "event": ev,
        })

    return {"music": music_map, "sfx": sfx_map}, audio_events, records


def main() -> None:
    if sha256_file(SWF) != shared.EXPECTED_SWF_SHA256:
        raise ValueError("SWF SHA-256 mismatch; aborting import.")

    needed_ids = sorted({int(s["sid"]) for s in ANIMATION_SPECS.values()})
    print(f"[import_stages_late] Computing Flash bounds for {len(needed_ids)} sprites...", flush=True)
    bounds = shared.flash_bounds(needed_ids)

    print(f"[import_stages_late] Importing 5 BGMs + 15 SFX to {AUDIO_DIR}...", flush=True)
    audio_map, audio_events, audio_records = import_audio()

    print(f"[import_stages_late] Packing {len(ANIMATION_SPECS)} sprite atlases + SourceAnimation .tres...", flush=True)
    animations: dict[str, dict] = {}
    total_atlas_bytes = 0
    for key, spec in ANIMATION_SPECS.items():
        row = pack_animation(key, spec, bounds)
        animations[key] = row
        total_atlas_bytes += row["bytes"]

    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    manifest = {
        "track": "stages_late",
        "source_swf": {
            "path": SWF.relative_to(WORKSPACE).as_posix(),
            "sha256": shared.EXPECTED_SWF_SHA256,
        },
        "summary": {
            "bgm_count": len(BGM_SPECS),
            "sfx_count": len(SFX_SPECS),
            "animation_count": len(animations),
            "total_atlas_bytes": total_atlas_bytes,
            "total_audio_bytes": sum(r["bytes"] for r in audio_records),
        },
        "audio": audio_map,
        "audio_events": audio_events,
        "audio_records": audio_records,
        "animations": animations,
        "ffdec_bounds": {str(k): v for k, v in bounds.items()},
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest["summary"], ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
