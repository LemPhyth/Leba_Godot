"""Deterministic Godot scene/resource & patch manifest generator for Stage 7-10 & 3 Endings.

Reads:
  - data/stages_late_manifest.json (produced by tools/import_stages_late.py)
  - ../res/structure/game.xml (read-only exact root placements)
  - ../res/texts/ (read-only verbatim dialogue texts)

Writes ONLY into exclusive stages_late paths:
  - content/enemies/enemy_<id>.tres & enemy_<id>_actions/*.tres
  - scenes/actors/enemy_<id>.tscn
  - scenes/effects/stages_late/fx_*.tscn & showcase_*.tscn
  - content/stages/root_<F>.tres
  - scenes/stages/root_<F>.tscn
  - data/patches/patch_stages_late.json

Never modifies project.godot or any of the 5 shared controlled files.
"""
from __future__ import annotations

import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
PROJECT = TOOLS_DIR.parent
WORKSPACE = PROJECT.parent
RES = WORKSPACE / "res"
MANIFEST_PATH = PROJECT / "data" / "stages_late_manifest.json"
PATCH_PATH = PROJECT / "data" / "patches" / "patch_stages_late.json"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def gd_val(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(gd_val(x) for x in v) + "]"
    if isinstance(v, dict):
        parts = [f"{json.dumps(str(k), ensure_ascii=False)}: {gd_val(val)}" for k, val in sorted(v.items(), key=lambda kv: str(kv[0]))]
        return "{\n" + ",\n".join(parts) + "\n}"
    raise TypeError(type(v))


def write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def extract_root_placements(target_frames: set[int]) -> dict[int, list[dict]]:
    """Parse exact root frame placements from res/structure/game.xml."""
    state: dict[int, dict] = {}
    out: dict[int, list[dict]] = {}
    frame = 1
    max_f = max(target_frames)
    stack: list = []
    for event, el in ET.iterparse(RES / "structure" / "game.xml", events=("start", "end")):
        if event == "start":
            stack.append(el)
            continue
        if len(stack) == 3 and el.tag == "item":
            tt = el.get("type", "")
            depth_str = el.get("depth")
            if tt.startswith("PlaceObject") and depth_str is not None:
                d = int(depth_str)
                row = state.get(d, {}).copy() if el.get("placeFlagMove") == "true" else {}
                row.update(el.attrib)
                m = el.find("matrix")
                if m is not None:
                    row["matrix"] = [
                        float(m.get("scaleX", 1.0)) if m.get("hasScale") == "true" else 1.0,
                        float(m.get("rotateSkew0", 0.0)),
                        float(m.get("rotateSkew1", 0.0)),
                        float(m.get("scaleY", 1.0)) if m.get("hasScale") == "true" else 1.0,
                        int(m.get("translateX", 0)) / 20.0,
                        int(m.get("translateY", 0)) / 20.0,
                    ]
                state[d] = row
            elif tt.startswith("RemoveObject") and depth_str is not None:
                state.pop(int(depth_str), None)
            elif tt == "ShowFrameTag":
                if frame in target_frames:
                    out[frame] = [
                        {
                            "depth": int(r["depth"]),
                            "cid": int(r["characterId"]),
                            "name": r.get("name", ""),
                            "matrix": r.get("matrix", [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]),
                        }
                        for r in sorted(state.values(), key=lambda x: int(x["depth"]))
                        if "characterId" in r
                    ]
                frame += 1
            el.clear()
        stack.pop()
        if frame > max_f:
            break
    return out


def extract_dialogues(dialogue_sprite_ids: list[int]) -> dict[str, dict]:
    """Extract verbatim dialogue texts from DefineSprite_<id> via game.xml + res/texts/."""
    # Map textId -> string from res/texts/*.txt
    text_by_id: dict[int, str] = {}
    texts_dir = RES / "texts"
    if texts_dir.is_dir():
        for p in texts_dir.glob("*.txt"):
            try:
                tid = int(p.stem.split("_")[0])
            except ValueError:
                continue
            raw = p.read_text(encoding="utf-8", errors="ignore").strip()
            raw = re.sub(r"--- RECORDSEPARATOR ---", " ", raw)
            raw = re.sub(r"\s+", " ", raw).strip()
            if raw:
                text_by_id[tid] = raw

    # Index DefineSprite children recursively for dialogue sprites
    wanted = set(dialogue_sprite_ids)
    sprite_tags: dict[int, ET.Element] = {}
    stack: list = []
    for event, el in ET.iterparse(RES / "structure" / "game.xml", events=("start", "end")):
        if event == "start":
            stack.append(el)
            continue
        if len(stack) == 3 and el.tag == "item":
            if el.get("type") == "DefineSpriteTag":
                sid = int(el.get("spriteId", -1))
                if sid >= 8350 or sid in wanted:
                    sprite_tags[sid] = el
                else:
                    el.clear()
            else:
                el.clear()
        stack.pop()

    def collect_texts_in_symbol(cid: int, depth: int = 0) -> list[str]:
        if depth > 4:
            return []
        if cid in text_by_id:
            return [text_by_id[cid]]
        sp = sprite_tags.get(cid)
        if sp is None:
            return []
        found: list[str] = []
        sub = sp.find("subTags")
        if sub is None:
            return found
        for it in sub:
            if it.get("type", "").startswith("PlaceObject") and it.get("characterId"):
                found.extend(collect_texts_in_symbol(int(it.get("characterId")), depth + 1))
        return found

    result: dict[str, dict] = {}
    for dsid in dialogue_sprite_ids:
        sp = sprite_tags.get(dsid)
        if sp is None:
            continue
        pages: list[dict] = []
        state: dict[int, int] = {}
        fnum = 1
        sub = sp.find("subTags")
        if sub is not None:
            for it in sub:
                tt = it.get("type", "")
                if tt.startswith("PlaceObject") and it.get("depth") is not None:
                    dep = int(it.get("depth"))
                    if it.get("characterId"):
                        state[dep] = int(it.get("characterId"))
                elif tt.startswith("RemoveObject") and it.get("depth") is not None:
                    state.pop(int(it.get("depth")), None)
                elif tt == "ShowFrameTag":
                    lines: list[str] = []
                    for dep in sorted(state.keys()):
                        for t in collect_texts_in_symbol(state[dep]):
                            if t and t not in lines:
                                lines.append(t)
                    if lines:
                        pages.append({"source_frame": fnum, "lines": lines})
                    fnum += 1
        result[f"dialogue_{dsid}"] = {
            "source_sprite_id": dsid,
            "frame_count": fnum - 1,
            "pages": pages,
        }
    return result


# ---------------------------------------------------------------------------
# 1. Enemy/Boss Definitions (16 units covering all 14 assigned IDs + 9271/9276 parts)
# ---------------------------------------------------------------------------
ENEMY_SPECS: list[dict] = [
    {
        "id": "enemy_8326", "sid": 8326, "title": "废墟守护者弗雷德（8326）",
        "hp": 1100.0, "speed": 2.5, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_8326_fred.gd",
        "rewards": {"0": 600, "1": 650, "2": 700, "3": 750, "4": 850},
        "hurt_rect": [-42.0, -110.0, 84.0, 110.0],
        "actions": [
            {"id": "idle", "anim": "enemy8326_idle", "loop": True},
            {"id": "move", "anim": "enemy8326_move", "loop": True},
            {"id": "attack", "anim": "enemy8326_attack", "hit": (9, 49, 3.0, 18.0, "enemy_hit")},
            {"id": "darkness", "anim": "enemy8326_darkness", "hit": (101, 106, 8.0, 24.0, "knockdown")},
            {"id": "ranged", "anim": "enemy8326_ranged", "hit": (121, 153, 3.0, 10.0, "enemy_hit")},
            {"id": "swamp", "anim": "enemy8326_swamp"},
            {"id": "hit", "anim": "enemy8326_hit"},
            {"id": "frozen", "anim": "enemy8326_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8326_dead", "hold": True},
            {"id": "air", "anim": "enemy8326_air"},
        ],
    },
    {
        "id": "enemy_8435", "sid": 8435, "title": "天照的埃斯特（8435）",
        "hp": 850.0, "speed": 2.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_8435_esther.gd",
        "rewards": {"0": 400, "1": 450, "2": 500, "3": 550, "4": 650},
        "hurt_rect": [-36.0, -96.0, 72.0, 96.0],
        "actions": [
            {"id": "idle", "anim": "enemy8435_idle", "loop": True},
            {"id": "move", "anim": "enemy8435_move", "loop": True},
            {"id": "attack", "anim": "enemy8435_attack", "hit": (11, 20, 3.0, 15.0, "enemy_hit")},
            {"id": "pumpkin1", "anim": "enemy8435_pumpkin1", "sfx": [(35, "esther_cast", "8366.mp3", 0.0), (54, "esther_drop", "8367.mp3", 0.0)]},
            {"id": "pumpkin2", "anim": "enemy8435_pumpkin2", "sfx": [(62, "esther_cast", "8366.mp3", 0.0), (81, "esther_drop", "8367.mp3", 0.0)]},
            {"id": "pumpkin3", "anim": "enemy8435_pumpkin3", "sfx": [(89, "esther_cast", "8366.mp3", 0.0), (108, "esther_drop", "8367.mp3", 0.0)]},
            {"id": "pumpkin_all", "anim": "enemy8435_pumpkin_all", "sfx": [(116, "esther_cast", "8366.mp3", 0.0), (135, "esther_drop", "8367.mp3", 0.0)]},
            {"id": "special", "anim": "enemy8435_special", "hit": (148, 160, 3.0, 15.0, "enemy_hit")},
            {"id": "hit", "anim": "enemy8435_hit"},
            {"id": "frozen", "anim": "enemy8435_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8435_dead", "hold": True},
            {"id": "air", "anim": "enemy8435_air"},
        ],
    },
    {
        "id": "enemy_8444", "sid": 8444, "title": "火焰的利昂娜（8444）",
        "hp": 850.0, "speed": 2.2, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_8444_leona.gd",
        "rewards": {"0": 400, "1": 450, "2": 500, "3": 550, "4": 650},
        "hurt_rect": [-36.0, -96.0, 72.0, 96.0],
        "actions": [
            {"id": "idle", "anim": "enemy8444_idle", "loop": True},
            {"id": "move", "anim": "enemy8444_move", "loop": True},
            {"id": "attack", "anim": "enemy8444_attack", "hit": (10, 18, 0.4, 12.0, "enemy_hit")},
            {"id": "flame", "anim": "enemy8444_flame", "sfx": [(44, "leona_flame", "8383.mp3", 0.0)], "hit": (44, 126, 1.5, 18.0, "knockdown")},
            {"id": "hit", "anim": "enemy8444_hit"},
            {"id": "frozen", "anim": "enemy8444_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8444_dead", "hold": True},
            {"id": "air", "anim": "enemy8444_air"},
        ],
    },
    {
        "id": "enemy_8565", "sid": 8565, "title": "特工 T（8565）",
        "hp": 1600.0, "speed": 2.4, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_8565_agent_t.gd",
        "rewards": {"0": 600, "1": 700, "2": 800, "3": 900, "4": 1100},
        "hurt_rect": [-38.0, -96.0, 76.0, 96.0],
        "actions": [
            {"id": "idle", "anim": "enemy8565_idle", "loop": True},
            {"id": "move", "anim": "enemy8565_move", "loop": True},
            {"id": "attack", "anim": "enemy8565_attack", "hit": (6, 31, 4.0, 18.0, "knockdown")},
            {"id": "combo", "anim": "enemy8565_combo", "hit": (48, 143, 5.0, 18.0, "enemy_hit")},
            {"id": "barrage", "anim": "enemy8565_barrage", "hit": (164, 232, 10.0, 22.0, "knockdown")},
            {"id": "revive", "anim": "enemy8565_revive"},
            {"id": "hit", "anim": "enemy8565_hit"},
            {"id": "frozen", "anim": "enemy8565_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8565_dead", "hold": True},
            {"id": "air", "anim": "enemy8565_air"},
        ],
    },
    {
        "id": "enemy_8624", "sid": 8624, "title": "机械丧尸（8624）",
        "hp": 700.0, "speed": 2.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/enemy_8624_zombie.gd",
        "rewards": {"0": 250, "1": 300, "2": 350, "3": 400, "4": 500},
        "hurt_rect": [-32.0, -84.0, 64.0, 84.0],
        "actions": [
            {"id": "idle", "anim": "enemy8624_idle", "loop": True},
            {"id": "move", "anim": "enemy8624_move", "loop": True},
            {"id": "attack", "anim": "enemy8624_attack", "hit": (22, 28, 3.0, 14.0, "enemy_hit")},
            {"id": "slam", "anim": "enemy8624_slam", "hit": (58, 66, 6.0, 20.0, "knockdown")},
            {"id": "escort", "anim": "enemy8624_escort", "loop": True},
            {"id": "explode", "anim": "enemy8624_explode", "hit": (171, 174, 40.0, 28.0, "knockdown")},
            {"id": "hit", "anim": "enemy8624_hit"},
            {"id": "frozen", "anim": "enemy8624_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8624_dead", "hold": True},
            {"id": "air", "anim": "enemy8624_air"},
        ],
    },
    {
        "id": "enemy_8721", "sid": 8721, "title": "导弹炮塔（8721）",
        "hp": 65.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/enemy_8721_turret.gd",
        "rewards": {"0": 200, "1": 250, "2": 300, "3": 350, "4": 450},
        "hurt_rect": [-70.0, -64.0, 140.0, 128.0],
        "actions": [
            {"id": "idle", "anim": "enemy8721_idle", "loop": True},
            {"id": "salvo1", "anim": "enemy8721_salvo1", "sfx": [(2, "missile_launch", "8708.mp3", 0.05), (18, "missile_launch", "8708.mp3", 0.05), (36, "missile_launch", "8708.mp3", 0.05), (51, "missile_launch", "8708.mp3", 0.05)]},
            {"id": "salvo2", "anim": "enemy8721_salvo2", "hit": (83, 125, 4.0, 14.0, "enemy_hit")},
            {"id": "sweep", "anim": "enemy8721_sweep", "hit": (160, 180, 10.0, 24.0, "knockdown")},
            {"id": "dead", "anim": "enemy8721_dead", "hold": True},
            {"id": "air", "anim": "enemy8721_air"},
        ],
    },
    {
        "id": "enemy_8760", "sid": 8760, "title": "特工 G（8760）",
        "hp": 250.0, "speed": 2.6, "facing": 1,
        "controller": "res://scripts/combat/enemies/late/boss_8760_agent_g.gd",
        "rewards": {"0": 650, "1": 750, "2": 850, "3": 950, "4": 1150},
        "hurt_rect": [-28.0, -76.0, 56.0, 76.0],
        "extra_child_visual": ("ShieldVisual", "enemy8760_shield", [0.0, -52.0]),
        "actions": [
            {"id": "idle", "anim": "enemy8760_idle", "loop": True},
            {"id": "move", "anim": "enemy8760_move", "loop": True},
            {"id": "attack", "anim": "enemy8760_attack", "hit": (17, 19, 3.5, 16.0, "enemy_hit")},
            {"id": "counter", "anim": "enemy8760_counter", "hit": (24, 38, 8.0, 22.0, "knockdown")},
            {"id": "hit", "anim": "enemy8760_hit"},
            {"id": "dead", "anim": "enemy8760_dead", "hold": True},
            {"id": "shield", "anim": "enemy8760_shield"},
            {"id": "air", "anim": "enemy8760_air"},
        ],
    },
    {
        "id": "enemy_8890", "sid": 8890, "title": "特工 R 分身（8890）",
        "hp": 900.0, "speed": 2.8, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/enemy_8890_monk_clone.gd",
        "rewards": {"0": 350, "1": 400, "2": 450, "3": 500, "4": 600},
        "hurt_rect": [-32.0, -92.0, 64.0, 92.0],
        "actions": [
            {"id": "idle", "anim": "enemy8890_idle", "loop": True},
            {"id": "move", "anim": "enemy8890_move", "loop": True},
            {"id": "totem", "anim": "enemy8890_totem", "sfx": [(12, "monk_totem", "8799.mp3", 0.0)]},
            {"id": "combo", "anim": "enemy8890_combo", "sfx": [(21, "monk_jab", "8802.mp3", 0.03), (30, "monk_hook", "8805.mp3", 0.01), (36, "monk_upper", "8806.mp3", 0.0), (49, "monk_combo", "8808.mp3", 0.0)], "hit": (23, 64, 3.5, 16.0, "enemy_hit")},
            {"id": "hurricane", "anim": "enemy8890_hurricane", "sfx": [(96, "monk_hurricane", "8830.mp3", 0.0)], "hit": (96, 102, 5.0, 20.0, "enemy_hit")},
            {"id": "slam", "anim": "enemy8890_slam", "sfx": [(125, "monk_slam", "8842.mp3", 0.0)], "hit": (128, 134, 9.0, 22.0, "knockdown")},
            {"id": "rush", "anim": "enemy8890_rush", "sfx": [(139, "monk_jab", "8802.mp3", 0.03), (148, "monk_hook", "8805.mp3", 0.01)], "hit": (141, 148, 3.5, 12.0, "enemy_hit")},
            {"id": "pull", "anim": "enemy8890_pull", "sfx": [(171, "monk_hook", "8805.mp3", 0.01), (176, "monk_jab", "8802.mp3", 0.03)], "hit": (176, 230, 9.0, 22.0, "knockdown")},
            {"id": "hit", "anim": "enemy8890_hit"},
            {"id": "frozen", "anim": "enemy8890_frozen", "hold": True},
            {"id": "dead", "anim": "enemy8890_dead", "hold": True},
            {"id": "air", "anim": "enemy8890_air"},
        ],
    },
    {
        "id": "enemy_8967", "sid": 8967, "title": "监狱警戒机关（8967）",
        "hp": 9999.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/hazard_8967_warning.gd",
        "rewards": {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0},
        "hurt_rect": [-40.0, -40.0, 80.0, 80.0],
        "actions": [
            {"id": "idle", "anim": "enemy8967_idle", "loop": True},
            {"id": "blast", "anim": "enemy8967_blast", "hit": (23, 23, 200.0, 24.0, "knockdown")},
        ],
    },
    {
        "id": "enemy_9036", "sid": 9036, "title": "重型机械警卫（9036）",
        "hp": 900.0, "speed": 2.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/enemy_9036_heavy_mech.gd",
        "rewards": {"0": 450, "1": 500, "2": 550, "3": 650, "4": 800},
        "hurt_rect": [-48.0, -118.0, 96.0, 118.0],
        "actions": [
            {"id": "idle", "anim": "enemy9036_idle", "loop": True},
            {"id": "move", "anim": "enemy9036_move", "loop": True},
            {"id": "melee", "anim": "enemy9036_melee", "hit": (30, 36, 10.0, 22.0, "knockdown")},
            {"id": "gatling", "anim": "enemy9036_gatling", "hit": (57, 81, 4.5, 12.0, "enemy_hit")},
            {"id": "laser", "anim": "enemy9036_laser", "hit": (121, 151, 4.5, 10.0, "enemy_hit")},
            {"id": "overload", "anim": "enemy9036_overload", "hit": (216, 220, 500.0, 28.0, "knockdown")},
            {"id": "charge", "anim": "enemy9036_charge", "hit": (277, 286, 10.0, 24.0, "knockdown")},
            {"id": "hit", "anim": "enemy9036_hit"},
            {"id": "frozen", "anim": "enemy9036_frozen", "hold": True},
            {"id": "dead", "anim": "enemy9036_dead", "hold": True},
            {"id": "air", "anim": "enemy9036_air"},
        ],
    },
    {
        "id": "enemy_9158", "sid": 9158, "title": "坠落残骸机关（9158）",
        "hp": 9999.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/hazard_9158_debris.gd",
        "rewards": {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0},
        "hurt_rect": [-60.0, -60.0, 120.0, 120.0],
        "actions": [
            {"id": "idle", "anim": "enemy9158_idle", "loop": True},
            {"id": "fall", "anim": "enemy9158_fall", "loop": True, "hit": (25, 40, 15.0, 20.0, "knockdown")},
        ],
    },
    {
        "id": "enemy_9260", "sid": 9260, "title": "R 特工终极兵器（9260）",
        "hp": 6500.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_9260_agent_r.gd",
        "rewards": {"0": 1000, "1": 1100, "2": 1200, "3": 1300, "4": 1500},
        "hurt_rect": [-120.0, -280.0, 240.0, 280.0],
        "actions": [
            {"id": "idle", "anim": "enemy9260_idle", "loop": True},
            {"id": "p1_stomp", "anim": "enemy9260_p1_stomp", "sfx": [(21, "agent_r_heavy", "9175.mp3", 0.0)], "hit": (21, 61, 18.0, 26.0, "knockdown")},
            {"id": "p1_cannon", "anim": "enemy9260_p1_cannon", "sfx": [(85, "agent_r_cannon", "9176.mp3", 0.0)], "hit": (109, 136, 8.0, 14.0, "enemy_hit")},
            {"id": "p1_sweep", "anim": "enemy9260_p1_sweep", "hit": (185, 195, 10.0, 20.0, "enemy_hit")},
            {"id": "p1_laser", "anim": "enemy9260_p1_laser", "sfx": [(251, "agent_r_heavy", "9175.mp3", 0.0), (277, "missile_launch", "8708.mp3", 0.05)], "hit": (251, 304, 18.0, 30.0, "knockdown")},
            {"id": "p2_shift", "anim": "enemy9260_p2_shift", "sfx": [(344, "agent_r_heavy", "9175.mp3", 0.0)]},
            {"id": "p2_attack", "anim": "enemy9260_p2_attack", "hit": (382, 437, 18.0, 28.0, "knockdown")},
            {"id": "p3_shift", "anim": "enemy9260_p3_shift"},
            {"id": "p3_grab", "anim": "enemy9260_p3_grab", "sfx": [(620, "agent_r_heavy", "9175.mp3", 0.0)], "hit": (621, 625, 1000.0, 32.0, "knockdown")},
            {"id": "dead", "anim": "enemy9260_dead", "sfx": [(684, "agent_r_heavy", "9175.mp3", 0.0)], "hold": True},
        ],
    },
    {
        "id": "enemy_9271", "sid": 9271, "title": "R 特工辅助机（9271）",
        "hp": 100.0, "speed": 1.5, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/late_enemy_controller.gd",
        "rewards": {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0},
        "hurt_rect": [-32.0, -56.0, 64.0, 56.0],
        "actions": [
            {"id": "idle", "anim": "enemy9271_idle", "loop": False},
            {"id": "air", "anim": "enemy9271_air"},
        ],
    },
    {
        "id": "enemy_9276", "sid": 9276, "title": "R 特工装甲核心（9276）",
        "hp": 6500.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/late_enemy_controller.gd",
        "rewards": {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0},
        "hurt_rect": [-64.0, -180.0, 128.0, 180.0],
        "actions": [
            {"id": "idle", "anim": "enemy9276_core", "loop": False},
        ],
    },
    {
        "id": "enemy_9474", "sid": 9474, "title": "凯丽（奸商 9474）",
        "hp": 500.0, "speed": 0.0, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/enemy_9474_kiri.gd",
        "rewards": {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0},
        "hurt_rect": [-32.0, -120.0, 64.0, 120.0],
        "extra_child_visual": ("RubbleVisual", "enemy9474_rubble", [0.0, 0.0]),
        "actions": [
            {"id": "idle", "anim": "enemy9474_states", "loop": False},
            {"id": "rubble", "anim": "enemy9474_rubble"},
        ],
    },
    {
        "id": "enemy_9526", "sid": 9526, "title": "终极枪炮师大枪（9526）",
        "hp": 3000.0, "speed": 2.6, "facing": -1,
        "controller": "res://scripts/combat/enemies/late/boss_9526_launcher.gd",
        "rewards": {"0": 1000, "1": 1100, "2": 1300, "3": 1500, "4": 1800},
        "hurt_rect": [-40.0, -110.0, 80.0, 110.0],
        "actions": [
            {"id": "idle", "anim": "enemy9526_idle", "loop": True},
            {"id": "move", "anim": "enemy9526_move", "loop": True},
            {"id": "kick", "anim": "enemy9526_kick", "hit": (24, 38, 10.0, 22.0, "knockdown")},
            {"id": "gatling", "anim": "enemy9526_gatling", "hit": (74, 118, 2.0, 10.0, "enemy_hit")},
            {"id": "dash", "anim": "enemy9526_dash", "hit": (127, 156, 10.0, 20.0, "knockdown")},
            {"id": "quantum", "anim": "enemy9526_quantum"},
            {"id": "stinger", "anim": "enemy9526_stinger", "hit": (206, 224, 8.0, 16.0, "enemy_hit")},
            {"id": "laser", "anim": "enemy9526_laser", "hit": (237, 311, 15.0, 26.0, "knockdown")},
            {"id": "steyr", "anim": "enemy9526_steyr", "hit": (345, 355, 6.0, 14.0, "enemy_hit")},
            {"id": "satellite", "anim": "enemy9526_satellite", "sfx": [(382, "agent_r_heavy", "9175.mp3", 0.0)]},
            {"id": "hit", "anim": "enemy9526_hit"},
            {"id": "frozen", "anim": "enemy9526_frozen", "hold": True},
            {"id": "dead", "anim": "enemy9526_dead", "hold": True},
            {"id": "air", "anim": "enemy9526_air"},
        ],
    },
]

# ---------------------------------------------------------------------------
# 2. Effect Prefabs (14 Stage Hazards & Boss Skill FX)
# ---------------------------------------------------------------------------
FX_SPECS: list[dict] = [
    {"name": "fx_swamp_8280", "sid": 8280, "loop": True, "start_frame": 2},
    {"name": "fx_blache_8395", "sid": 8395, "loop": False, "start_frame": 1},
    {"name": "fx_pumpkin_1395", "sid": 1395, "loop": False, "start_frame": 1},
    {"name": "fx_crane_8695", "sid": 8695, "loop": True, "start_frame": 1, "sfx_frame": 5, "sfx_file": "8694.mp3"},
    {"name": "fx_nuclear_8728", "sid": 8728, "loop": False, "start_frame": 1},
    {"name": "fx_totem_8793", "sid": 8793, "loop": False, "start_frame": 2},
    {"name": "fx_order_8910", "sid": 8910, "loop": False, "start_frame": 4},
    {"name": "fx_prison_8968", "sid": 8968, "loop": False, "start_frame": 1},
    {"name": "fx_wind_9161", "sid": 9161, "loop": True, "start_frame": 1},
    {"name": "fx_rboss_missile_9259", "sid": 9259, "loop": False, "start_frame": 1},
    {"name": "fx_quantum_1381", "sid": 1381, "loop": False, "start_frame": 1},
    {"name": "fx_steyr_9529", "sid": 9529, "loop": False, "start_frame": 1},
    {"name": "fx_satellite_9540", "sid": 9540, "loop": False, "start_frame": 1, "sfx_frame": 23, "sfx_file": "9175.mp3"},
    {"name": "fx_magicsword_9457", "sid": 9457, "loop": False, "start_frame": 1},
]

# ---------------------------------------------------------------------------
# 3. Battle Stages (13 frames: 34, 37, 43, 45, 47, 52, 54, 56, 58, 60, 62, 64, 70)
# ---------------------------------------------------------------------------
STAGE_SPECS: list[dict] = [
    {
        "frame": 34, "id": "root_34", "title": "Stage 7 - 废墟",
        "map_id": 8278, "bgm_alias": "battle", "bgm_file": "",
        "next_stage": "root_35", "retry_frame": 33, "dialogue_id": 8409,
        "primary_enemy": "enemy_8326", "primary_hp": 1100.0, "reward": 600,
        "hazards": [
            ("FxSwamp8280", "fx_swamp_8280", [327.65, 336.25], [0.1528, 0.2229], 141, True),
            ("FxBlache8395", "fx_blache_8395", [542.2, 341.6], [0.8043, 0.8043], 332, False),
        ],
    },
    {
        "frame": 37, "id": "root_37", "title": "Stage 8 - 重武器回收站（双 Boss）",
        "map_id": 8419, "bgm_alias": "battle", "bgm_file": "",
        "next_stage": "root_38", "retry_frame": 36, "dialogue_id": 8469,
        "primary_enemy": "enemy_8435", "primary_hp": 850.0, "reward": 400,
        "hazards": [
            ("FxPumpkin1", "fx_pumpkin_1395", [56.7, 351.1], [0.9017, 0.8742], 350, True),
            ("FxPumpkin2", "fx_pumpkin_1395", [258.0, 351.1], [0.9017, 0.8742], 351, True),
            ("FxPumpkin3", "fx_pumpkin_1395", [445.45, 351.05], [0.9017, 0.8751], 352, True),
        ],
    },
    {
        "frame": 43, "id": "root_43", "title": "Stage 9 1闸 - 丧尸防线与特工 T",
        "map_id": 8508, "bgm_alias": "stage9_gates13", "bgm_file": "8678.mp3",
        "next_stage": "root_45", "retry_frame": 42, "dialogue_id": 8677,
        "primary_enemy": "enemy_8565", "primary_hp": 1600.0, "reward": 600,
        "hazards": [],
    },
    {
        "frame": 45, "id": "root_45", "title": "Stage 9 2闸 - 导弹炮塔与特工 G",
        "map_id": 8679, "bgm_alias": "stage9_gates13", "bgm_file": "8678.mp3",
        "next_stage": "root_47", "retry_frame": 44, "dialogue_id": 8775,
        "primary_enemy": "enemy_8760", "primary_hp": 250.0, "reward": 650,
        "hazards": [
            ("FxCrane8695", "fx_crane_8695", [315.95, 158.7], [1.0, 1.0], 104, True),
            ("FxNuclear8728", "fx_nuclear_8728", [335.95, 66.15], [1.0, 1.0], 318, True),
        ],
    },
    {
        "frame": 47, "id": "root_47", "title": "Stage 9 3闸 - 图腾顺序谜题",
        "map_id": 8783, "bgm_alias": "stage9_gates13", "bgm_file": "8678.mp3",
        "next_stage": "root_52", "retry_frame": 46, "dialogue_id": 8930,
        "primary_enemy": "enemy_8890", "primary_hp": 900.0, "reward": 350,
        "hazards": [
            ("FxTotem1", "fx_totem_8793", [457.95, 354.15], [1.0, 1.0], 281, True),
            ("FxTotem2", "fx_totem_8793", [255.85, 354.15], [1.0, 1.0], 282, True),
            ("FxTotem3", "fx_totem_8793", [12.85, 354.15], [1.0, 1.0], 283, True),
            ("FxOrder8910", "fx_order_8910", [260.85, 111.95], [1.0, 1.0], 450, True),
        ],
    },
    {
        "frame": 52, "id": "root_52", "title": "Stage 9 4闸-1 - 监狱护送",
        "map_id": 8967, "bgm_alias": "stage9_gates13", "bgm_file": "8678.mp3",
        "next_stage": "root_54", "retry_frame": 51, "dialogue_id": 8982,
        "primary_enemy": "enemy_8624", "primary_hp": 700.0, "reward": 250,
        "extra_enemies": [("enemy_8967", [296.0, 120.0], [1.0, 1.0], 180)],
        "hazards": [
            ("FxPrison8968", "fx_prison_8968", [194.95, 177.95], [1.0, 1.0], 20, True),
        ],
    },
    {
        "frame": 54, "id": "root_54", "title": "Stage 9 4闸-2 - 重型警卫阻击",
        "map_id": 8967, "bgm_alias": "stage9_gate4", "bgm_file": "9041.mp3",
        "next_stage": "root_56", "retry_frame": 53, "dialogue_id": 9040,
        "primary_enemy": "enemy_9036", "primary_hp": 700.0, "reward": 450,
        "extra_enemies": [("enemy_8967", [296.0, 120.0], [1.0, 1.0], 180)],
        "hazards": [],
    },
    {
        "frame": 56, "id": "root_56", "title": "Stage 9 4闸-3 - 崩塌密室",
        "map_id": 9132, "bgm_alias": "stage9_gate4", "bgm_file": "9041.mp3",
        "next_stage": "root_58", "retry_frame": 55, "dialogue_id": 9139,
        "primary_enemy": "enemy_8967", "primary_hp": 9999.0, "reward": 0,
        "extra_enemies": [("enemy_8967", [280.0, 140.0], [1.0, 1.0], 200)],
        "hazards": [],
    },
    {
        "frame": 58, "id": "root_58", "title": "Stage 9 4闸-4 - 双重型机械警卫",
        "map_id": 9141, "bgm_alias": "stage9_gate4", "bgm_file": "9041.mp3",
        "next_stage": "root_60", "retry_frame": 57, "dialogue_id": 9148,
        "primary_enemy": "enemy_9036", "primary_hp": 900.0, "reward": 450,
        "hazards": [],
    },
    {
        "frame": 60, "id": "root_60", "title": "Stage 9 4闸-5 - 三重型机械警卫",
        "map_id": 9150, "bgm_alias": "stage9_gate4", "bgm_file": "9041.mp3",
        "next_stage": "root_62", "retry_frame": 59, "dialogue_id": 0,
        "primary_enemy": "enemy_9036", "primary_hp": 900.0, "reward": 450,
        "hazards": [],
    },
    {
        "frame": 62, "id": "root_62", "title": "Stage 9 4闸-6 - 狂风坠落逃生",
        "map_id": 9153, "bgm_alias": "stage9_gate4", "bgm_file": "9041.mp3",
        "next_stage": "root_64", "retry_frame": 61, "dialogue_id": 0,
        "primary_enemy": "enemy_9158", "primary_hp": 9999.0, "reward": 0,
        "hazards": [
            ("FxWind9161", "fx_wind_9161", [286.3, 187.75], [1.0, 1.0], 380, True),
        ],
    },
    {
        "frame": 64, "id": "root_64", "title": "Stage 9 Boss - R 特工终极兵器",
        "map_id": 9163, "bgm_alias": "stage9_boss_r", "bgm_file": "9285.mp3",
        "next_stage": "root_65", "retry_frame": 63, "dialogue_id": 9284,
        "primary_enemy": "enemy_9260", "primary_hp": 6500.0, "reward": 1000,
        "hazards": [
            ("FxRbossMissile9259", "fx_rboss_missile_9259", [430.6, 368.15], [1.0, 1.0], 350, False),
        ],
    },
    {
        "frame": 70, "id": "root_70", "title": "Stage 10 - 最终决战（大枪与凯丽）",
        "map_id": 9458, "bgm_alias": "stage10_boss_pop", "bgm_file": "9413.mp3",
        "next_stage": "root_71", "retry_frame": 69, "dialogue_id": 9563,
        "primary_enemy": "enemy_9526", "primary_hp": 3000.0, "reward": 1000,
        "quake_sfx_file": "9440.mp3",
        "hazards": [
            ("FxQuantum1381", "fx_quantum_1381", [285.05, 345.65], [1.0, 1.0], 380, False),
            ("FxSteyr9529", "fx_steyr_9529", [200.95, 301.05], [1.0, 1.0], 381, False),
            ("FxSatellite9540", "fx_satellite_9540", [314.9, 359.15], [1.0, 1.0], 382, False),
            ("FxMagicSword9457", "fx_magicsword_9457", [345.9, 148.6], [1.0, 1.0], 383, False),
        ],
    },
]

CID_TO_ENEMY_ID = {
    8326: "enemy_8326",
    8435: "enemy_8435",
    8444: "enemy_8444",
    8565: "enemy_8565",
    8624: "enemy_8624",
    8721: "enemy_8721",
    8760: "enemy_8760",
    8890: "enemy_8890",
    8967: "enemy_8967",
    9036: "enemy_9036",
    9158: "enemy_9158",
    9260: "enemy_9260",
    9271: "enemy_9271",
    9276: "enemy_9276",
    9474: "enemy_9474",
    9526: "enemy_9526",
}


def build_enemies(manifest: dict) -> list[str]:
    anims = manifest["animations"]
    created_enemy_paths: list[str] = []

    for spec in ENEMY_SPECS:
        eid = spec["id"]
        sid = spec["sid"]
        actions_dir = PROJECT / "content" / "enemies" / f"{eid}_actions"
        action_res_paths: list[str] = []

        for act in spec["actions"]:
            aid = act["id"]
            akey = act["anim"]
            ameta = anims[akey]
            seq = ameta["source_frame_sequence"]
            anim_res = ameta["animation_resource"]

            ext_lines = [
                f'[ext_resource type="Resource" path="{anim_res}" id="1_anim"]',
                '[ext_resource type="Script" path="res://scripts/content/action_definition.gd" id="2_ad"]',
            ]
            sub_blocks: list[str] = []
            event_refs: list[str] = []
            window_refs: list[str] = []
            next_ext_id = 3

            sfx_list = act.get("sfx", [])
            if sfx_list:
                ext_lines.append(f'[ext_resource type="Script" path="res://scripts/content/action_event.gd" id="{next_ext_id}_ae"]')
                ae_id = f"{next_ext_id}_ae"
                next_ext_id += 1
                file_to_ext: dict[str, str] = {}
                for idx, (fnum, alias, mp3, offset_sec) in enumerate(sfx_list):
                    if mp3 not in file_to_ext:
                        ext_lines.append(f'[ext_resource type="AudioStream" path="res://assets/audio/stages_late/{mp3}" id="{next_ext_id}_snd"]')
                        file_to_ext[mp3] = f"{next_ext_id}_snd"
                        next_ext_id += 1
                    sref = f"SubResource(\"Event_{idx}\")"
                    event_refs.append(sref)
                    sub_blocks.append(
                        f'[sub_resource type="Resource" id="Event_{idx}"]\n'
                        f'script = ExtResource("{ae_id}")\n'
                        f"frame = {fnum}\n"
                        f'sound = "{alias}"\n'
                        f'audio_stream = ExtResource("{file_to_ext[mp3]}")\n'
                        f"audio_offset = {offset_sec}\n"
                    )

            hit = act.get("hit")
            if hit:
                ext_lines.append(f'[ext_resource type="Script" path="res://scripts/content/hit_window.gd" id="{next_ext_id}_hw"]')
                hw_id = f"{next_ext_id}_hw"
                next_ext_id += 1
                f0, f1, dmg, kb, kind = hit
                window_refs.append('SubResource("Window_0")')
                sub_blocks.append(
                    f'[sub_resource type="Resource" id="Window_0"]\n'
                    f'script = ExtResource("{hw_id}")\n'
                    f"from_frame = {f0}\n"
                    f"until_frame = {f1}\n"
                    f'kind = "{kind}"\n'
                    f"rectangles = Array[Rect2]([Rect2(-120, -110, 150, 110)])\n"
                    f"damage = {float(dmg)}\n"
                    f"knockback = {float(kb)}\n"
                )

            seq_str = ", ".join(str(x) for x in seq)
            ev_arr = ", ".join(event_refs)
            win_arr = ", ".join(window_refs)
            act_tres = (
                '[gd_resource type="Resource" format=3]\n\n'
                + "\n".join(ext_lines) + "\n\n"
                + ("\n".join(sub_blocks) + "\n" if sub_blocks else "")
                + "[resource]\n"
                'script = ExtResource("2_ad")\n'
                f'identifier = "{aid}"\n'
                f'title = "{aid}"\n'
                'animation = ExtResource("1_anim")\n'
                f'animation_key = "{akey}"\n'
                f"source_parent = {seq[0]}\n"
                f"sequence = PackedInt32Array({seq_str})\n"
                f"loop = {'true' if act.get('loop', False) else 'false'}\n"
                f"hold = {'true' if act.get('hold', False) else 'false'}\n"
                f'next_action = "{"idle" if not act.get("hold", False) else aid}"\n'
                f"events = Array[Resource]([{ev_arr}])\n"
                f"windows = Array[Resource]([{win_arr}])\n"
                f'source = "DefineSprite_{sid} action {aid}"\n'
            )
            act_path = actions_dir / f"{aid}.tres"
            write_text(act_path, act_tres)
            action_res_paths.append("res://" + act_path.relative_to(PROJECT).as_posix())

        # Actor scene scenes/actors/enemy_<id>.tscn
        idle_anim_res = anims[spec["actions"][0]["anim"]]["animation_resource"]
        idle_act_res = action_res_paths[0]
        scene_ext = [
            '[ext_resource type="Script" path="res://scripts/combat/combatant.gd" id="1_comb"]',
            '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_ss"]',
            f'[ext_resource type="Resource" path="{idle_anim_res}" id="3_idle_anim"]',
            '[ext_resource type="Script" path="res://scripts/content/action_preview.gd" id="4_ap"]',
            f'[ext_resource type="Resource" path="{idle_act_res}" id="5_idle_act"]',
            f'[ext_resource type="Script" path="{spec["controller"]}" id="6_ctrl"]',
        ]
        extra_nodes = ""
        if "extra_child_visual" in spec:
            cname, canim, cpos = spec["extra_child_visual"]
            scene_ext.append(f'[ext_resource type="Resource" path="{anims[canim]["animation_resource"]}" id="7_ext_anim"]')
            extra_nodes = (
                f'\n[node name="{cname}" type="Node2D" parent="AuthorOffset"]\n'
                f"position = Vector2({cpos[0]}, {cpos[1]})\n"
                'script = ExtResource("2_ss")\n'
                'source_animation = ExtResource("7_ext_anim")\n'
            )
        actor_scene_text = (
            "[gd_scene format=3]\n\n"
            + "\n".join(scene_ext) + "\n\n"
            '[node name="Actor" type="Node2D"]\n'
            'script = ExtResource("1_comb")\n\n'
            '[node name="AuthorOffset" type="Node2D" parent="."]\n\n'
            '[node name="Visual" type="Node2D" parent="AuthorOffset"]\n'
            'script = ExtResource("2_ss")\n'
            'source_animation = ExtResource("3_idle_anim")\n\n'
            '[node name="ActionPreview" type="Node2D" parent="AuthorOffset"]\n'
            'script = ExtResource("4_ap")\n'
            'action = ExtResource("5_idle_act")\n'
            + extra_nodes
            + '\n[node name="Controller" type="Node" parent="."]\n'
            'script = ExtResource("6_ctrl")\n'
        )
        actor_scene_path = PROJECT / "scenes" / "actors" / f"{eid}.tscn"
        write_text(actor_scene_path, actor_scene_text)
        actor_scene_res = "res://" + actor_scene_path.relative_to(PROJECT).as_posix()

        # Enemy CharacterDefinition content/enemies/enemy_<id>.tres
        cd_exts: list[str] = []
        act_ext_refs: list[str] = []
        for idx, ap in enumerate(action_res_paths, start=1):
            cd_exts.append(f'[ext_resource type="Resource" path="{ap}" id="{idx}_a"]')
            act_ext_refs.append(f'ExtResource("{idx}_a")')
        sc_idx = len(action_res_paths) + 1
        cd_exts.append(f'[ext_resource type="PackedScene" path="{actor_scene_res}" id="{sc_idx}_sc"]')
        cd_exts.append(f'[ext_resource type="Script" path="res://scripts/content/character_definition.gd" id="{sc_idx + 1}_cd"]')

        extra = {
            "source_id": sid,
            "source_facing": spec["facing"],
            "hurt_rect": spec["hurt_rect"],
            "controller_script": spec["controller"],
            "reward_by_nan": spec["rewards"],
            "track": "stages_late",
        }
        cd_text = (
            '[gd_resource type="Resource" format=3]\n\n'
            + "\n".join(cd_exts) + "\n\n"
            "[resource]\n"
            f'script = ExtResource("{sc_idx + 1}_cd")\n'
            f'identifier = "{eid}"\n'
            f'title = "{spec["title"]}"\n'
            "source_crt = -1\n"
            f"max_hp = {spec['hp']}\n"
            "max_mp = 0.0\n"
            f"move_per_tick = {spec['speed']}\n"
            f'actor_scene = ExtResource("{sc_idx}_sc")\n'
            f"actions = Array[Resource]([{', '.join(act_ext_refs)}])\n"
            f"extra = {gd_val(extra)}\n"
            f'source = "DefineSprite_{sid} via tools/build_stages_late_content.py"\n'
        )
        cd_path = PROJECT / "content" / "enemies" / f"{eid}.tres"
        write_text(cd_path, cd_text)
        created_enemy_paths.append("res://" + cd_path.relative_to(PROJECT).as_posix())
    return created_enemy_paths


def build_fx_prefabs(manifest: dict) -> dict[str, str]:
    anims = manifest["animations"]
    out: dict[str, str] = {}
    for fx in FX_SPECS:
        name = fx["name"]
        anim_res = anims[name]["animation_resource"]
        exts = [
            '[ext_resource type="Script" path="res://scripts/combat/enemies/late/late_effect_controller.gd" id="1_ec"]',
            '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_ss"]',
            f'[ext_resource type="Resource" path="{anim_res}" id="3_anim"]',
        ]
        sfx_lines = ""
        if "sfx_file" in fx:
            exts.append(f'[ext_resource type="AudioStream" path="res://assets/audio/stages_late/{fx["sfx_file"]}" id="4_sfx"]')
            sfx_lines = (
                f"trigger_sfx_frame = {fx['sfx_frame']}\n"
                'trigger_sfx_stream = ExtResource("4_sfx")\n'
            )
        tscn = (
            "[gd_scene format=3]\n\n"
            + "\n".join(exts) + "\n\n"
            f'[node name="{name}" type="Node2D"]\n'
            'script = ExtResource("1_ec")\n'
            f'effect_id = "{name}"\n'
            f"source_id = {fx['sid']}\n"
            'source_animation = ExtResource("3_anim")\n'
            f"loop = {'true' if fx['loop'] else 'false'}\n"
            f"start_frame = {fx['start_frame']}\n"
            + sfx_lines + "\n"
            '[node name="Visual" type="Node2D" parent="."]\n'
            'script = ExtResource("2_ss")\n'
            'source_animation = ExtResource("3_anim")\n\n'
            '[node name="SfxPlayer" type="AudioStreamPlayer" parent="."]\n'
        )
        p = PROJECT / "scenes" / "effects" / "stages_late" / f"{name}.tscn"
        write_text(p, tscn)
        out[name] = "res://" + p.relative_to(PROJECT).as_posix()
    return out


def build_battle_stages(manifest: dict, root_placements: dict[int, list[dict]], fx_scenes: dict[str, str]) -> list[str]:
    anims = manifest["animations"]
    created_stages: list[str] = []

    for st in STAGE_SPECS:
        fnum = st["frame"]
        sid_str = st["id"]
        placements = root_placements.get(fnum, [])

        # Extract map, ground, player, enemies from exact SWF placements
        map_p = next((p for p in placements if p["cid"] == st["map_id"] or p["name"] == "맵"), None)
        player_p = next((p for p in placements if p["name"] == "일" or p["cid"] == 6732), None)
        ground_p = next((p for p in placements if p["name"] == "땅" or p["cid"] == 4393), None)

        map_pos = map_p["matrix"][4:6] if map_p else [275.0, 200.0]
        map_sc = [map_p["matrix"][0], map_p["matrix"][3]] if map_p else [1.0, 1.0]
        player_pos = player_p["matrix"][4:6] if player_p else [60.0, 315.0]
        player_sc = [player_p["matrix"][0], player_p["matrix"][3]] if player_p else [0.6369, 0.6525]
        player_depth = int(player_p["depth"]) if player_p else 1450
        ground_y = ground_p["matrix"][5] if ground_p else 360.15

        enemy_spawns: list[dict] = []
        cross_track_spawns: list[dict] = []
        for p in placements:
            cid = p["cid"]
            if cid == 8132:
                cross_track_spawns.append({
                    "instance": p["name"] or "적3",
                    "enemy_id": "enemy_8132",
                    "source_id": 8132,
                    "position": [round(p["matrix"][4], 2), round(p["matrix"][5], 2)],
                    "scale": [round(p["matrix"][0], 4), round(p["matrix"][3], 4)],
                    "depth": p["depth"],
                    "hp": 500.0,
                })
                continue
            if cid in CID_TO_ENEMY_ID and cid != st["map_id"]:
                enemy_spawns.append({
                    "instance": p["name"] or f"enemy_{cid}",
                    "enemy_id": CID_TO_ENEMY_ID[cid],
                    "position": [round(p["matrix"][4], 2), round(p["matrix"][5], 2)],
                    "scale": [round(p["matrix"][0], 4), round(p["matrix"][3], 4)],
                    "depth": min(3900, p["depth"]),
                })
        for eid, pos, sc, dep in st.get("extra_enemies", []):
            enemy_spawns.append({
                "instance": eid,
                "enemy_id": eid,
                "position": pos,
                "scale": sc,
                "depth": dep,
            })

        # 1. StageDefinition .tres
        extra = {
            "source_map_id": st["map_id"],
            "retry_source_root_frame": st["retry_frame"],
            "dialogue_id": st["dialogue_id"],
            "bgm_alias": st["bgm_alias"],
            "track": "stages_late",
            "enemy_roster": [e["enemy_id"] for e in enemy_spawns],
            "enemy_instances": [e["instance"] for e in enemy_spawns],
            "coordinator_script": "res://scripts/combat/enemies/late/late_stage_coordinator.gd",
        }
        if cross_track_spawns:
            extra["cross_track_spawns"] = cross_track_spawns

        stage_tres = (
            '[gd_resource type="Resource" format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/content/stage_definition.gd" id="1_sd"]\n\n'
            "[resource]\n"
            'script = ExtResource("1_sd")\n'
            f'identifier = "{sid_str}"\n'
            f'title = "{st["title"]}"\n'
            f"source_root_frame = {fnum}\n"
            f'enemy_type = "{st["primary_enemy"]}"\n'
            f"enemy_hp = {st['primary_hp']}\n"
            "player_max_hp = 130.0\n"
            "player_max_mp = 130.0\n"
            f'next_stage = "{st["next_stage"]}"\n'
            f'music = "{st["bgm_alias"]}"\n'
            f"reward = {st['reward']}\n"
            "player_hurt_observers = PackedFloat32Array(2)\n"
            f"extra = {gd_val(extra)}\n"
            f'source = "res/scripts/frame_{fnum}; res/structure/game.xml root{fnum}"\n'
        )
        stage_tres_path = PROJECT / "content" / "stages" / f"{sid_str}.tres"
        write_text(stage_tres_path, stage_tres)
        stage_tres_res = "res://" + stage_tres_path.relative_to(PROJECT).as_posix()

        # 2. Stage Scene .tscn
        map_anim_res = anims[f"map_{st['map_id']}"]["animation_resource"]
        exts = [
            '[ext_resource type="Script" path="res://scripts/content/stage_layout.gd" id="1_sl"]',
            f'[ext_resource type="Resource" path="{stage_tres_res}" id="2_rules"]',
            '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="3_ss"]',
            f'[ext_resource type="Resource" path="{map_anim_res}" id="4_map"]',
            '[ext_resource type="Texture2D" path="res://assets/ui/training_ground.png" id="5_gnd"]',
            '[ext_resource type="PackedScene" path="res://scenes/actors/combatant.tscn" id="6_player"]',
            '[ext_resource type="PackedScene" path="res://scenes/ui/source_hud.tscn" id="7_hud"]',
            '[ext_resource type="Script" path="res://scripts/combat/enemies/late/late_stage_coordinator.gd" id="8_coord"]',
        ]
        next_id = 9
        enemy_scene_ext: dict[str, str] = {}
        for e in enemy_spawns:
            eid = e["enemy_id"]
            if eid not in enemy_scene_ext:
                exts.append(f'[ext_resource type="PackedScene" path="res://scenes/actors/{eid}.tscn" id="{next_id}_en"]')
                enemy_scene_ext[eid] = f"{next_id}_en"
                next_id += 1

        fx_scene_ext: dict[str, str] = {}
        for _, fx_key, _, _, _, _ in st.get("hazards", []):
            if fx_key not in fx_scene_ext:
                exts.append(f'[ext_resource type="PackedScene" path="{fx_scenes[fx_key]}" id="{next_id}_fx"]')
                fx_scene_ext[fx_key] = f"{next_id}_fx"
                next_id += 1

        bgm_ext = ""
        if st.get("bgm_file"):
            exts.append(f'[ext_resource type="AudioStream" path="res://assets/audio/stages_late/{st["bgm_file"]}" id="{next_id}_bgm"]')
            bgm_ext = f"{next_id}_bgm"
            next_id += 1

        quake_ext = ""
        if st.get("quake_sfx_file"):
            exts.append(f'[ext_resource type="AudioStream" path="res://assets/audio/stages_late/{st["quake_sfx_file"]}" id="{next_id}_qk"]')
            quake_ext = f"{next_id}_qk"
            next_id += 1

        # Build nodes
        nodes: list[str] = [
            f'[node name="{sid_str}" type="Node2D"]',
            'script = ExtResource("1_sl")',
            'rules = ExtResource("2_rules")',
            "metadata/stages_late = true",
            "",
            '[node name="Map" type="Node2D" parent="."]',
            "z_index = 2",
            f"position = Vector2({round(map_pos[0], 2)}, {round(map_pos[1], 2)})",
            f"scale = Vector2({round(map_sc[0], 4)}, {round(map_sc[1], 4)})",
            'script = ExtResource("3_ss")',
            'source_animation = ExtResource("4_map")',
            "",
            '[node name="SourceGround" type="Sprite2D" parent="."]',
            "z_index = 400",
            f"position = Vector2(-74.65, {round(ground_y - 0.5, 2)})",
            'texture = ExtResource("5_gnd")',
            "centered = false",
            "",
            '[node name="Bounds" type="Node2D" parent="."]',
            "",
            '[node name="Left" type="Marker2D" parent="Bounds"]',
            "",
            '[node name="Right" type="Marker2D" parent="Bounds"]',
            "position = Vector2(550, 0)",
            "",
            '[node name="Floor" type="Area2D" parent="."]',
            f"position = Vector2(0, {round(ground_y, 2)})",
            "monitoring = false",
            "",
            '[node name="Collision" type="CollisionShape2D" parent="Floor"]',
            "position = Vector2(275, 19)",
            'shape = SubResource("Rect_floor")',
            "",
            '[node name="PlayerSpawn" type="Marker2D" parent="."]',
            f"z_index = {min(3800, player_depth)}",
            f"position = Vector2({round(player_pos[0], 2)}, {round(player_pos[1], 2)})",
            f"scale = Vector2({round(player_sc[0], 4)}, {round(player_sc[1], 4)})",
            "",
            '[node name="Actor" parent="PlayerSpawn" instance=ExtResource("6_player")]',
            "",
            '[node name="EnemySpawns" type="Node2D" parent="."]',
            "",
        ]
        for idx, e in enumerate(enemy_spawns):
            nodes.extend([
                f'[node name="Enemy{idx}" type="Marker2D" parent="EnemySpawns"]',
                f"z_index = {e['depth']}",
                f"position = Vector2({e['position'][0]}, {e['position'][1]})",
                f"scale = Vector2({e['scale'][0]}, {e['scale'][1]})",
                f'metadata/enemy_id = "{e["enemy_id"]}"',
                f'metadata/instance_name = "{e["instance"]}"',
                "",
                f'[node name="Actor" parent="EnemySpawns/Enemy{idx}" instance=ExtResource("{enemy_scene_ext[e["enemy_id"]]}")]',
                "",
            ])

        for hname, fx_key, hpos, hsc, hz, hvis in st.get("hazards", []):
            nodes.extend([
                f'[node name="{hname}" parent="." instance=ExtResource("{fx_scene_ext[fx_key]}")]',
                f"z_index = {hz}",
                f"position = Vector2({hpos[0]}, {hpos[1]})",
                f"scale = Vector2({hsc[0]}, {hsc[1]})",
                f"visible = {'true' if hvis else 'false'}",
                "",
            ])

        nodes.extend([
            '[node name="HUD" parent="." instance=ExtResource("7_hud")]',
            "z_index = 600",
            "",
            '[node name="LateCoordinator" type="Node" parent="."]',
            'script = ExtResource("8_coord")',
            "",
        ])

        if bgm_ext:
            nodes.extend([
                '[node name="StageBgm" type="AudioStreamPlayer" parent="."]',
                f'stream = ExtResource("{bgm_ext}")',
                "",
            ])
        if quake_ext:
            nodes.extend([
                '[node name="QuakeSfx" type="AudioStreamPlayer" parent="."]',
                f'stream = ExtResource("{quake_ext}")',
                "",
            ])

        tscn = (
            "[gd_scene format=3]\n\n"
            + "\n".join(exts) + "\n\n"
            '[sub_resource type="RectangleShape2D" id="Rect_floor"]\n'
            "size = Vector2(761.05, 39)\n\n"
            + "\n".join(nodes)
        )
        tscn_path = PROJECT / "scenes" / "stages" / f"{sid_str}.tscn"
        write_text(tscn_path, tscn)
        created_stages.append(sid_str)
    return created_stages


def build_clear_and_ending_scenes(manifest: dict) -> list[str]:
    anims = manifest["animations"]
    created: list[str] = []

    clear_specs = [
        {
            "frame": 35, "id": "root_35", "title": "Stage 7 CLEAR - 废墟通关",
            "reward_text": "废墟关卡完成！\n食用了金枪鱼，移动速度 + 1。",
            "next_stage": "root_37", "retry_stage": "root_34",
            "companion_choice": -1, "speed_bonus": 1,
            "backdrop": "map_8278", "portrait": "enemy8326_idle",
        },
        {
            "frame": 38, "id": "root_38", "title": "Stage 8 CLEAR - 火焰的利昂娜入队",
            "reward_text": "选择了火焰的利昂娜成为同伴！\n(법사변수 / mage_companion_choice = 1，后续关卡可按 3 键召唤利昂娜援助)",
            "next_stage": "root_43", "retry_stage": "root_37",
            "companion_choice": 1, "speed_bonus": 0,
            "backdrop": "map_8419", "portrait": "enemy8444_idle",
        },
        {
            "frame": 39, "id": "root_39", "title": "Stage 8 CLEAR - 天照的埃斯特入队",
            "reward_text": "选择了天照的埃斯特成为同伴！\n(법사변수 / mage_companion_choice = 0，后续关卡可按 3 键召唤埃斯特援助)",
            "next_stage": "root_43", "retry_stage": "root_37",
            "companion_choice": 0, "speed_bonus": 0,
            "backdrop": "map_8419", "portrait": "enemy8435_idle",
        },
        {
            "frame": 65, "id": "root_65", "title": "Stage 9 CLEAR - R 特工终极兵器击破",
            "reward_text": "重武器回收站全 4 闸与 R 特工终极兵器已攻破！\n即将前往 Stage 10 最终决战。",
            "next_stage": "root_70", "retry_stage": "root_43",
            "companion_choice": -1, "speed_bonus": 0,
            "backdrop": "map_9163", "portrait": "enemy9260_idle",
        },
    ]

    for c in clear_specs:
        cid = c["id"]
        stage_tres = (
            '[gd_resource type="Resource" format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/content/stage_definition.gd" id="1_sd"]\n\n'
            "[resource]\n"
            'script = ExtResource("1_sd")\n'
            f'identifier = "{cid}"\n'
            f'title = "{c["title"]}"\n'
            f"source_root_frame = {c['frame']}\n"
            f'next_stage = "{c["next_stage"]}"\n'
            'music = "battle"\n'
            f"extra = {gd_val({'clear_screen': True, 'retry_stage': c['retry_stage'], 'companion_choice': c['companion_choice'], 'speed_bonus': c['speed_bonus'], 'track': 'stages_late'})}\n"
            f'source = "res/scripts/frame_{c["frame"]}"\n'
        )
        write_text(PROJECT / "content" / "stages" / f"{cid}.tres", stage_tres)

        bd_res = anims[c["backdrop"]]["animation_resource"]
        pt_res = anims[c["portrait"]]["animation_resource"]
        tscn = (
            "[gd_scene format=3]\n\n"
            '[ext_resource type="Script" path="res://scripts/stages/late_clear_screen.gd" id="1_cs"]\n'
            '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_ss"]\n'
            f'[ext_resource type="Resource" path="{bd_res}" id="3_bd"]\n'
            f'[ext_resource type="Resource" path="{pt_res}" id="4_pt"]\n\n'
            f'[node name="{cid}" type="Node2D"]\n'
            'script = ExtResource("1_cs")\n'
            f'stage_id = "{cid}"\n'
            f'title_text = "{c["title"]}"\n'
            f'reward_text = {json.dumps(c["reward_text"], ensure_ascii=False)}\n'
            f'next_stage = "{c["next_stage"]}"\n'
            f'retry_stage = "{c["retry_stage"]}"\n'
            f"companion_choice = {c['companion_choice']}\n"
            f"speed_bonus = {c['speed_bonus']}\n"
            'backdrop_animation = ExtResource("3_bd")\n'
            'portrait_animation = ExtResource("4_pt")\n\n'
            '[node name="Backdrop" type="Node2D" parent="."]\n'
            "position = Vector2(275, 220)\n"
            'script = ExtResource("2_ss")\n'
            'source_animation = ExtResource("3_bd")\n\n'
            '[node name="Dim" type="ColorRect" parent="."]\n'
            "offset_right = 550.0\n"
            "offset_bottom = 400.0\n"
            "color = Color(0.05, 0.06, 0.1, 0.58)\n\n"
            '[node name="Portrait" type="Node2D" parent="."]\n'
            "position = Vector2(430, 320)\n"
            'script = ExtResource("2_ss")\n'
            'source_animation = ExtResource("4_pt")\n\n'
            '[node name="CanvasLayer" type="CanvasLayer" parent="."]\n\n'
            '[node name="Panel" type="PanelContainer" parent="CanvasLayer"]\n'
            "offset_left = 24.0\n"
            "offset_top = 44.0\n"
            "offset_right = 340.0\n"
            "offset_bottom = 240.0\n\n"
            '[node name="VBox" type="VBoxContainer" parent="CanvasLayer/Panel"]\n\n'
            '[node name="Title" type="Label" parent="CanvasLayer/Panel/VBox"]\n'
            f'text = "{c["title"]}"\n\n'
            '[node name="Body" type="Label" parent="CanvasLayer/Panel/VBox"]\n'
            "autowrap_mode = 3\n"
            f'text = {json.dumps(c["reward_text"], ensure_ascii=False)}\n'
        )
        write_text(PROJECT / "scenes" / "stages" / f"{cid}.tscn", tscn)
        created.append(cid)

    # Stage 10 Three Endings & Clear Settlement (root_71 / DefineSprite_9614)
    root71_tres = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/stage_definition.gd" id="1_sd"]\n\n'
        "[resource]\n"
        'script = ExtResource("1_sd")\n'
        'identifier = "root_71"\n'
        'title = "Stage 10 - 三大结局与通关结算"\n'
        "source_root_frame = 71\n"
        'next_stage = "root_1"\n'
        'music = "stage10_ending"\n'
        f"extra = {gd_val({'ending_screen': True, 'endings': {'0': '悲剧结局：没能杀死奸商', '1': '普通结局：奸商和BOSS都死了', '2': '隐藏结局：发现了魔剑的秘密'}, 'track': 'stages_late'})}\n"
        'source = "res/scripts/DefineSprite_9614; res/scripts/DefineSprite_9588; res/scripts/DefineSprite_9613"\n'
    )
    write_text(PROJECT / "content" / "stages" / "root_71.tres", root71_tres)

    root71_tscn = (
        "[gd_scene format=3]\n\n"
        '[ext_resource type="Script" path="res://scripts/stages/root_71_ending.gd" id="1_r71"]\n'
        '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_ss"]\n'
        '[ext_resource type="AudioStream" path="res://assets/audio/stages_late/9599.mp3" id="3_bgm"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_clear_panel_9614.tres" id="4_clr"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_all_clear_9569.tres" id="5_ac"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_cards_9588.tres" id="6_card"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_credits_9598.tres" id="7_cred"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_pama_9607.tres" id="8_pama"]\n'
        '[ext_resource type="Resource" path="res://generated/animations/stages_late/ending_unlock_9613.tres" id="9_unlk"]\n\n'
        '[node name="root_71" type="Node2D"]\n'
        'script = ExtResource("1_r71")\n\n'
        '[node name="BlackBackdrop" type="ColorRect" parent="."]\n'
        "offset_right = 550.0\n"
        "offset_bottom = 400.0\n"
        "color = Color(0.03, 0.03, 0.05, 1)\n\n"
        '[node name="ClearPanel" type="Node2D" parent="."]\n'
        "z_index = 10\n"
        "position = Vector2(275.05, 400.0)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("4_clr")\n\n'
        '[node name="AllClearBanner" type="Node2D" parent="."]\n'
        "z_index = 20\n"
        "position = Vector2(275.0, 56.0)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("5_ac")\n\n'
        '[node name="PamaBadge" type="Node2D" parent="."]\n'
        "z_index = 25\n"
        "position = Vector2(266.25, 200.6)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("8_pama")\n\n'
        '[node name="UnlockNotice" type="Node2D" parent="."]\n'
        "z_index = 26\n"
        "position = Vector2(192.15, 226.6)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("9_unlk")\n\n'
        '[node name="EndingCard" type="Node2D" parent="."]\n'
        "z_index = 30\n"
        "position = Vector2(489.25, 384.0)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("6_card")\n\n'
        '[node name="CreditsRoll" type="Node2D" parent="."]\n'
        "visible = false\n"
        "z_index = 35\n"
        "position = Vector2(282.55, 420.0)\n"
        'script = ExtResource("2_ss")\n'
        'source_animation = ExtResource("7_cred")\n\n'
        '[node name="BgmPlayer" type="AudioStreamPlayer" parent="."]\n'
        'stream = ExtResource("3_bgm")\n\n'
        '[node name="CanvasLayer" type="CanvasLayer" parent="."]\n\n'
        '[node name="Overlay" type="VBoxContainer" parent="CanvasLayer"]\n'
        "offset_left = 114.0\n"
        "offset_top = 340.0\n"
        "offset_right = 396.0\n"
        "offset_bottom = 386.0\n"
        "alignment = 1\n\n"
        '[node name="EndingBadge" type="Label" parent="CanvasLayer/Overlay"]\n'
        "theme_override_colors/font_color = Color(0.08, 0.1, 0.16, 1)\n"
        "theme_override_font_sizes/font_size = 14\n"
        "horizontal_alignment = 1\n"
        'text = "普通结局 — 奸商和BOSS都死了"\n\n'
        '[node name="SummaryLabel" type="Label" parent="CanvasLayer/Overlay"]\n'
        "theme_override_colors/font_color = Color(0.18, 0.22, 0.3, 1)\n"
        "theme_override_font_sizes/font_size = 10\n"
        "horizontal_alignment = 1\n"
        'text = "泰拉石+2 | 解锁Slayer/死亡之塔 | 觉醒任务一阶段"\n'
    )
    write_text(PROJECT / "scenes" / "stages" / "root_71.tscn", root71_tscn)
    created.append("root_71")
    return created


def build_showcase_scenes() -> None:
    showcases = [
        (
            "showcase_stage8.tscn",
            "res://scenes/stages/root_37.tscn",
            "Stage 8 Dual Boss - Esther & Leona",
            -1,
            {"FxPumpkin1": 2, "FxPumpkin2": 18, "FxPumpkin3": 35},
            {},
            {
                "Enemy0": "res://generated/animations/stages_late/enemy8435_pumpkin_all.tres",
                "Enemy1": "res://generated/animations/stages_late/enemy8444_flame.tres",
            },
        ),
        (
            "showcase_stage9_boss.tscn",
            "res://scenes/stages/root_64.tscn",
            "Stage 9 Boss - Agent R Ultimate Weapon",
            -1,
            {"FxRbossMissile9259": 2},
            {},
            {
                "Enemy0": "res://generated/animations/stages_late/enemy9260_p1_cannon.tres",
            },
        ),
        (
            "showcase_stage10_boss.tscn",
            "res://scenes/stages/root_70.tscn",
            "Stage 10 Final Boss - Launcher Pop & Kiri",
            1,
            {"FxSatellite9540": 10},
            {"FxSatellite9540": [155.0, 359.15]},
            {
                "Enemy1": "res://generated/animations/stages_late/enemy9526_gatling.tres",
            },
        ),
    ]
    for fname, st_path, lbl, mf, fx_map, fx_pos, act_anims in showcases:
        tscn = (
            "[gd_scene format=3]\n\n"
            '[ext_resource type="Script" path="res://scripts/stages/late_showcase_stage.gd" id="1_sh"]\n'
            f'[ext_resource type="PackedScene" path="{st_path}" id="2_st"]\n\n'
            f'[node name="{fname.replace(".tscn", "")}" type="Node2D"]\n'
            'script = ExtResource("1_sh")\n'
            'stage_scene = ExtResource("2_st")\n'
            f'stage_label = "{lbl}"\n'
            f"showcase_map_frame = {mf}\n"
            "hide_hud = false\n"
            f"show_fx_frames = {gd_val(fx_map)}\n"
            f"fx_position_overrides = {gd_val(fx_pos)}\n"
            f"actor_animations = {gd_val(act_anims)}\n"
        )
        write_text(PROJECT / "scenes" / "effects" / "stages_late" / fname, tscn)


def build_patch_manifest(manifest: dict, dialogues: dict[str, dict], stages: list[str], clears: list[str]) -> None:
    all_stages = stages + clears
    content_index_stages = {
        sid: {
            "definition": f"res://content/stages/{sid}.tres",
            "scene": f"res://scenes/stages/{sid}.tscn",
        }
        for sid in all_stages
    }
    content_index_enemies = {
        spec["id"]: {
            "definition": f"res://content/enemies/{spec['id']}.tres",
            "scene": f"res://scenes/actors/{spec['id']}.tscn",
            "source_id": spec["sid"],
            "controller": spec["controller"],
        }
        for spec in ENEMY_SPECS
    }

    patch = {
        "schema_version": 1,
        "track": "stages_late",
        "source_swf": manifest["source_swf"],
        "asset_catalog_patch": {
            "audio": manifest["audio"],
            "audio_events": manifest["audio_events"],
            "animations": {
                k: {
                    "texture": v["texture"],
                    "animation_resource": v["animation_resource"],
                    "fps": v["fps"],
                    "loop": v["loop"],
                    "source_sprite_id": v["source_sprite_id"],
                    "source_frame_sequence": v["source_frame_sequence"],
                    "parent_scale": v["parent_scale"],
                    "frames": v["frames"],
                    "sha256": v["sha256"],
                    "bytes": v["bytes"],
                }
                for k, v in manifest["animations"].items()
            },
        },
        "content_index_patch": {
            "stages": content_index_stages,
            "enemies": content_index_enemies,
            "effects": {fx["name"]: f"res://scenes/effects/stages_late/{fx['name']}.tscn" for fx in FX_SPECS},
        },
        "flow_patch": {
            "skipped_root_frames": [41, 50, 66, 68],
            "progression": [
                {"from": "root_34", "to": "root_35", "retry_frame": 33, "dialogue": "dialogue_8409"},
                {"from": "root_35", "to": "root_37", "reward": "stage7_tuna_speed_bonus"},
                {"from": "root_37", "to_branch": {"leona": "root_38", "esther": "root_39"}, "retry_frame": 36, "dialogue": "dialogue_8469"},
                {"from": "root_38", "to": "root_43", "sets": {"mage_companion_choice": 1}, "companion": "leona_8444"},
                {"from": "root_39", "to": "root_43", "sets": {"mage_companion_choice": 0}, "companion": "esther_8435"},
                {"from": "root_43", "to": "root_45", "retry_frame": 42, "dialogue": "dialogue_8677"},
                {"from": "root_45", "to": "root_47", "retry_frame": 44, "dialogue": "dialogue_8775"},
                {"from": "root_47", "to": "root_52", "retry_frame": 46, "dialogue": "dialogue_8930"},
                {"from": "root_52", "to": "root_54", "retry_frame": 51, "dialogue": "dialogue_8982"},
                {"from": "root_54", "to": "root_56", "retry_frame": 53, "dialogue": "dialogue_9040"},
                {"from": "root_56", "to": "root_58", "retry_frame": 55, "dialogue": "dialogue_9139"},
                {"from": "root_58", "to": "root_60", "retry_frame": 57, "dialogue": "dialogue_9148"},
                {"from": "root_60", "to": "root_62", "retry_frame": 59},
                {"from": "root_62", "to": "root_64", "retry_frame": 61},
                {"from": "root_64", "to": "root_65", "retry_frame": 63, "dialogue": "dialogue_9284"},
                {"from": "root_65", "to": "root_70"},
                {"from": "root_70", "to": "root_71", "to_branch": {"normal_or_tragic": "root_71", "magic_sword_true_ending": "root_95"}, "true_ending_condition": "true_ending_progress == 2 -> DefineSprite_9457 f201 car() -> root_95 -> root_96 -> root_97", "retry_frame": 69, "dialogue": "dialogue_9563"},
                {"from": "root_71", "to": "root_1", "endings": {"0": "悲剧结局", "1": "普通结局", "2": "隐藏结局"}},
            ],
            "dialogues": dialogues,
        },
        "battle_hooks": {
            "stage_coordinator": {
                "script": "res://scripts/combat/enemies/late/late_stage_coordinator.gd",
                "stages": stages,
                "methods": [
                    "setup_stage",
                    "step_tick",
                    "handle_enemy_event",
                    "notify_gate1_zombie_killed",
                    "resolve_ending_type",
                ],
            },
            "enemy_controllers": {spec["id"]: spec["controller"] for spec in ENEMY_SPECS},
            "cross_track_dependencies": [
                {
                    "stage": "root_34",
                    "enemy_id": "enemy_8132",
                    "owner_track": "stages_mid",
                    "instance": "적3",
                    "position": [476.4, 360.8],
                    "hp": 500.0,
                }
            ],
        },
        "main_hooks": {
            "clear_screens": {
                "script": "res://scripts/stages/late_clear_screen.gd",
                "stages": ["root_35", "root_38", "root_39", "root_65"],
            },
            "ending_screen": {
                "script": "res://scripts/stages/root_71_ending.gd",
                "stage": "root_71",
                "settlement_method": "LateStageCoordinator.compute_stage10_settlement",
            },
        },
        "save_fields": {
            "ending_type": {"type": "int", "default": 0, "swf_var": "엔딩종류", "values": {"0": "tragic", "1": "normal", "2": "hidden"}},
            "true_ending_progress": {"type": "int", "default": 0, "swf_var": "진엔딩", "values": {"0": "none", "1": "gate4_unlocked", "2": "magic_sword_ready"}},
            "mage_companion_choice": {"type": "int", "default": 0, "swf_var": "법사변수", "values": {"0": "esther", "1": "leona"}},
            "stage7_tuna_speed_bonus": {"type": "int", "default": 0, "swf_var": "stage7_tuna_speed"},
            "difficulty_level": {"type": "int", "default": 0, "swf_var": "난이도변수", "unlock_value": 4},
            "tower_unlocked": {"type": "int", "default": 0, "swf_var": "패탑", "unlock_value": 2},
            "pama_stones": {"type": "int", "default": 0, "swf_var": "파마석"},
            "awaken_1_1": {"type": "int", "default": 0, "swf_var": "각퀘1_1"},
            "awaken_2_1": {"type": "int", "default": 0, "swf_var": "각퀘2_1"},
            "awaken_3_1": {"type": "int", "default": 0, "swf_var": "각퀘3_1"},
            "awaken_4_1": {"type": "int", "default": 0, "swf_var": "각퀘4_1"},
            "daily_4": {"type": "int", "default": 0, "swf_var": "일퀘4"},
            "ending_seen_flags": {"type": "Array[int]", "default": []},
        },
    }
    write_text(PATCH_PATH, json.dumps(patch, ensure_ascii=False, indent=2) + "\n")


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    target_frames = {st["frame"] for st in STAGE_SPECS} | {35, 38, 39, 65, 71}
    print(f"[build_stages_late_content] Extracting root placements for {len(target_frames)} frames...", flush=True)
    root_placements = extract_root_placements(target_frames)

    print("[build_stages_late_content] Building 16 enemies/bosses...", flush=True)
    enemies = build_enemies(manifest)

    print("[build_stages_late_content] Building 14 FX prefabs...", flush=True)
    fx_scenes = build_fx_prefabs(manifest)

    print("[build_stages_late_content] Building 13 battle stages...", flush=True)
    battle_stages = build_battle_stages(manifest, root_placements, fx_scenes)

    print("[build_stages_late_content] Building 4 CLEAR screens & Stage 10 3-Endings scene...", flush=True)
    clear_and_ending = build_clear_and_ending_scenes(manifest)

    print("[build_stages_late_content] Building 3 real-GL showcase scenes...", flush=True)
    build_showcase_scenes()

    print("[build_stages_late_content] Extracting 11 verbatim Chinese dialogues & writing patch_stages_late.json...", flush=True)
    dialogues = extract_dialogues([8409, 8469, 8677, 8775, 8930, 8982, 9040, 9139, 9148, 9284, 9563])
    build_patch_manifest(manifest, dialogues, battle_stages, clear_and_ending)

    print(json.dumps({
        "enemies": len(enemies),
        "fx_prefabs": len(fx_scenes),
        "battle_stages": len(battle_stages),
        "clear_and_ending": len(clear_and_ending),
        "dialogues": len(dialogues),
        "patch": str(PATCH_PATH),
    }, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
