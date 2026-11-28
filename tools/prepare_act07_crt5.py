"""Prepare bounded CRT5 (Launcher) source facts and selective import contract.

Only writes data/act07_crt5_{rules,import}.json. Original SWF/XML/AS stay read-only.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
PROJECT = TOOLS.parent
WORKSPACE = PROJECT.parent
SOURCES = WORKSPACE / "res"
sys.path.insert(0, str(TOOLS))
import import_runtime_assets as shared  # noqa: E402

IDENTITY = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]

# All main action sprites of CRT5 under DefineSprite_6732 frames 178..209.
MAIN_ACTION_SPECS = [
    # (name, source_id, parent_frame, sequence, loop, hold, input_id, cost, req_mp, cubes, req_cubes, cd_ticks, slot_id)
    ("idle", 6577, 178, list(range(1, 13)), True, False, "", 0, 0, 0, 0, 0, 0),
    ("move", 6576, 178, list(range(1, 11)), True, False, "", 0, 0, 0, 0, 0, 0),
    ("basic", 6591, 182, list(range(1, 28)), False, False, "attack", 0, 0, 0, 0, 0, 0),
    ("basic2", 6592, 183, list(range(1, 24)), False, False, "attack", 0, 0, 0, 0, 0, 0),
    ("skill_z", 6594, 184, list(range(1, 15)), False, False, "skill_z", 3, 3, 0, 0, 67, 4390),
    ("move_z", 6595, 185, list(range(1, 23)), False, False, "skill_z", 0, 0, 0, 0, 0, 0),
    ("skill_f", 6602, 186, list(range(1, 22)), False, False, "load_f", 5, 5, 0, 0, 134, 4364),
    ("skill_s", 6603, 187, list(range(1, 21)), False, False, "skill_s", 3, 3, 0, 0, 85, 4356),
    ("skill_d", 6610, 188, list(range(1, 66)), False, False, "skill", 5, 5, 0, 0, 134, 4360),
    ("skill_g", 6620, 189, list(range(1, 90)), False, False, "load_g", 6, 6, 0, 0, 189, 4369),
    ("skill_h", 6626, 190, list(range(1, 91)), False, False, "load_h", 8, 6, 1, 1, 322, 4372),
    ("skill_w", 6666, 191, list(range(1, 104)), False, False, "skill_w", 6, 6, 0, 0, 189, 4380),
    ("skill_q", 6668, 192, list(range(1, 20)), False, False, "skill_q", 5, 5, 0, 0, 574, 4376),
    ("skill_v", 6670, 193, list(range(1, 77)), False, False, "skill_v", 6, 6, 0, 0, 214, 4389),
    ("backstep", 6672, 194, list(range(1, 13)), False, False, "down", 0, 0, 0, 0, 0, 0),
    ("skill_a", 6674, 195, list(range(1, 23)), False, False, "skill_a", 5, 5, 0, 0, 134, 4353),
    ("hit", 6675, 196, list(range(1, 15)), False, False, "", 0, 0, 0, 0, 0, 0),
    ("knockdown", 6677, 197, list(range(1, 31)), False, False, "", 0, 0, 0, 0, 0, 0),
    ("fallen", 6679, 200, [1], False, True, "", 0, 0, 0, 0, 0, 0),
    ("dead", 6680, 201, list(range(1, 26)), False, True, "", 0, 0, 0, 0, 0, 0),
    ("skill_e", 6684, 202, list(range(1, 30)), False, False, "skill_e", 6, 6, 1, 1, 548, 4384),
    ("skill_r", 6686, 203, list(range(1, 10)), False, False, "skill_r", 10, 10, 2, 2, 554, 4388),
    ("jump", 6691, 204, list(range(1, 34)), False, False, "jump", 0, 0, 0, 0, 0, 0),
    ("skill_t", 6729, 207, list(range(1, 77)), False, False, "skill_t", 10, 10, 2, 2, 554, 4340),
    ("skill_y", 6730, 208, list(range(1, 28)), False, False, "skill_y", 20, 20, 5, 5, 0, 4344),
    ("skill_space", 6731, 209, list(range(1, 20)), False, False, "skill_space", 30, 30, 0, 5, 0, 4349),
]

ALLOWED_BY_ACTION = {
    "basic": ["idle", "move"],
    "basic2": ["basic"],
    "jump": ["idle", "move"],
    "backstep": ["idle", "move", "basic", "basic2"],
    "move_z": ["move"],
    "skill_z": ["idle", "basic", "basic2", "hit"],
    "skill_a": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q"],
    "skill_s": ["idle", "move", "basic", "basic2"],
    "skill_d": ["idle", "move", "basic", "basic2", "skill_f", "skill_g", "skill_h", "skill_w", "skill_e", "skill_t"],
    "skill_f": ["idle", "move", "basic", "basic2", "skill_d", "skill_g", "skill_h", "skill_w", "skill_e", "skill_t"],
    "skill_g": ["idle", "move", "basic", "basic2", "skill_f", "skill_d", "skill_h", "skill_w", "skill_e", "skill_t"],
    "skill_h": ["idle", "move", "basic", "basic2", "skill_f", "skill_d", "skill_g", "skill_w", "skill_e", "skill_t"],
    "skill_q": ["idle", "move", "basic", "basic2"],
    "skill_w": ["idle", "move", "basic", "basic2", "skill_f", "skill_d", "skill_g", "skill_h", "skill_e", "skill_t"],
    "skill_e": ["idle", "move", "basic", "basic2", "skill_f", "skill_d", "skill_g", "skill_h", "skill_w", "skill_t"],
    "skill_r": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q"],
    "skill_v": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q"],
    "skill_t": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q", "skill_e", "skill_r", "skill_y"],
    "skill_y": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q", "skill_e", "skill_r", "skill_t", "skill_y"],
    "skill_space": ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q"],
}

# Helper sprites whose XML shapeBounds define exact collision rectangles.
HELPER_IDS = [300, 1234, 1085, 1181, 289, 174, 651, 5652, 4509, 524, 344, 224, 6688, 297, 787, 1269, 401, 414]
BODY_IDS = [4546, 4547, 6407, 4673, 4745]
AUDIO_SPRITE_IDS = [
    6576, 6581, 6590, 6592, 6594, 6595, 6602, 6603, 6610, 6620, 6626,
    6666, 6668, 6670, 6672, 6674, 6680, 6684, 6686, 6691, 6729, 6731,
    172, 298, 303, 372, 430, 585, 800, 1054, 1062, 1070, 1074, 1104, 4517,
]

# Nested stopped sprites padded during FFDec rendering so they never loop prematurely.
RENDER_STOP_HOLD = {
    "6590": 13, "297": 1, "298": 8, "302": 1, "787": 1, "1269": 1,
    "331": 15, "341": 8, "369": 10, "412": 5, "428": 13, "585": 7,
    "1102": 21, "1186": 10, "1189": 9, "1191": 21, "1182": 20, "1322": 20,
    "6700": 4, "6711": 19, "6716": 13, "6722": 21, "6728": 21,
    "1062": 5, "1067": 15, "1069": 21, "6661": 14,
}


def mul(a: list[float], b: list[float]) -> list[float]:
    return [
        a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1],
        a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
        a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5],
    ]


def tx_rect(rect: list[float], m: list[float]) -> list[float]:
    x, y, w, h = rect
    pts = [
        (m[0] * px + m[2] * py + m[4], m[1] * px + m[3] * py + m[5])
        for px, py in ((x, y), (x + w, y), (x, y + h), (x + w, y + h))
    ]
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return [round(min(xs), 6), round(min(ys), 6), round(max(xs) - min(xs), 6), round(max(ys) - min(ys), 6)]


def clean_row(row: dict) -> dict:
    out = {
        "source_id": int(row["characterId"]),
        "depth": int(row["depth"]),
        "matrix": [round(v, 7) for v in shared.source_matrix(row.get("matrix", {}))],
    }
    if row.get("name"):
        out["name"] = row["name"]
    ct = row.get("colorTransform")
    if ct:
        out["alpha_mult"] = int(ct.get("alphaMultTerm", 256))
    return out


def collect_symbols() -> dict:
    base_ids = (
        {6732, 4021, 6835, 6917, 4517, 6581, 6590, 6609, 6661, 6687, 6689, 6716, 1446}
        | {row[1] for row in MAIN_ACTION_SPECS}
        | set(HELPER_IDS)
        | set(BODY_IDS)
        | set(AUDIO_SPRITE_IDS)
        | {303, 302, 301, 788, 428, 1270, 1324, 175, 176, 586, 1192, 1182, 1323, 1322, 982, 372, 800, 1104, 430, 402, 1074, 1070, 1054, 1056, 1062, 1067, 1069, 801, 1023, 593}
    )
    symbols = shared.read_source_symbols(base_ids)
    # Expand child definitions of helpers and body clips for exact shapeBounds.
    pending = set()
    for sid in set(HELPER_IDS) | set(BODY_IDS):
        for st in shared.source_frames(symbols[sid]).values():
            for row in st.values():
                cid = int(row.get("characterId", -1))
                if cid > 0 and cid not in symbols:
                    pending.add(cid)
    while pending:
        found = shared.read_source_symbols(pending)
        symbols.update(found)
        nxt = set()
        for sid, tag in found.items():
            if tag.get("type") == "DefineSpriteTag":
                for st in shared.source_frames(tag).values():
                    for row in st.values():
                        cid = int(row.get("characterId", -1))
                        if cid > 0 and cid not in symbols:
                            nxt.add(cid)
        pending = nxt
    return symbols


def shape_rects(symbols: dict, sid: int, frame: int = 1, matrix: list[float] | None = None, trail: tuple[int, ...] = ()) -> list[list[float]]:
    if sid in trail:
        raise ValueError(f"Cyclic shape bounds: {trail} -> {sid}")
    m = matrix or IDENTITY
    tag = symbols[sid]
    b = tag.find("shapeBounds")
    if b is not None:
        r = [
            int(b.get("Xmin")) / 20.0,
            int(b.get("Ymin")) / 20.0,
            (int(b.get("Xmax")) - int(b.get("Xmin"))) / 20.0,
            (int(b.get("Ymax")) - int(b.get("Ymin"))) / 20.0,
        ]
        return [tx_rect(r, m)]
    res: list[list[float]] = []
    if tag.get("type") == "DefineSpriteTag":
        sf = shared.source_frames(tag)
        if frame in sf:
            for row in sf[frame].values():
                cid = int(row.get("characterId", -1))
                if cid in symbols:
                    res.extend(shape_rects(symbols, cid, 1, mul(m, shared.source_matrix(row.get("matrix", {}))), trail + (sid,)))
    return res


def extract_sounds(symbols: dict, sid: int, frame_filter: set[int] | None = None) -> list[dict]:
    out = []
    frame = 1
    idx = 0
    for tag in symbols[sid].find("subTags"):
        typ = tag.get("type")
        if typ == "ShowFrameTag":
            frame += 1
        elif typ == "StartSoundTag":
            if frame_filter is not None and frame not in frame_filter:
                continue
            idx += 1
            info = tag.find("soundInfo")
            info_dict = dict(info.attrib) if info is not None else {}
            envelopes = [dict(e.attrib) for e in info.findall("envelopeRecords/item")] if info is not None else []
            info_dict["envelopes"] = envelopes
            out.append({
                "source_frame": frame,
                "sound_id": int(tag.get("soundId")),
                "sound_info": info_dict,
                "kind": "start_sound",
                "instance_clock": sid,
                "alias": f"crt5_source_{sid}_sound_{idx}",
            })
    return out


def helper_track(symbols: dict, owner_id: int, helper_id: int, depth: int | None = None, frames: range | list[int] | None = None) -> dict[str, list[list[float]]]:
    sf = shared.source_frames(symbols[owner_id])
    h_rects = shape_rects(symbols, helper_id, 1)
    out: dict[str, list[list[float]]] = {}
    for f, st in sf.items():
        if frames is not None and f not in frames:
            continue
        boxes: list[list[float]] = []
        for d, row in st.items():
            if int(row.get("characterId", -1)) != helper_id:
                continue
            if depth is not None and int(d) != depth:
                continue
            m = shared.source_matrix(row.get("matrix", {}))
            for r in h_rects:
                boxes.append(tx_rect(r, m))
        if boxes:
            out[str(f)] = boxes
    return out


def child_matrix_track(symbols: dict, owner_id: int, child_id: int, name_filter: str | None = None) -> dict[str, list[float]]:
    sf = shared.source_frames(symbols[owner_id])
    out: dict[str, list[float]] = {}
    for f, st in sf.items():
        for row in st.values():
            if int(row.get("characterId", -1)) != child_id:
                continue
            if name_filter is not None and row.get("name", "") != name_filter:
                continue
            out[str(f)] = [round(v, 6) for v in shared.source_matrix(row.get("matrix", {}))]
            break
    return out


def build_body_geometry(symbols: dict) -> dict:
    sf6732 = shared.source_frames(symbols[6732])
    parents = {}
    for f in range(178, 210):
        row_map = {}
        for row in sf6732[f].values():
            nm = row.get("name", "")
            if nm in ("몸빵", "중력몸빵", "타격"):
                row_map[nm] = clean_row(row)
        parents[str(f)] = row_map
    clips = {}
    for cid in BODY_IDS:
        sf = shared.source_frames(symbols[cid])
        stops = []
        sdir = SOURCES / f"scripts/DefineSprite_{cid}"
        if sdir.exists():
            for p in sorted(sdir.glob("frame_*/DoAction*.as")):
                if re.search(r"(?<!\.)\bstop\s*\(", p.read_text(encoding="utf-8", errors="replace")):
                    stops.append(int(p.parent.name.split("_")[1]))
        clips[str(cid)] = {
            "source_id": cid,
            "frame_count": len(sf),
            "stop_frames": stops,
            "stop_source_frame": min(stops) if stops else len(sf),
            "rects_by_source_frame": {str(f): shape_rects(symbols, cid, f) for f in sf},
        }
    return {
        "parents": parents,
        "clips": clips,
        "absence_is_empty": True,
        "player_hit_fx": {
            "animation": "player_hit_fx",
            "source_id": 4689,
            "baked_parent_transform": True,
            "runtime_scale": [1.0, 1.0],
            "parents": {str(f): parents[str(f)]["타격"] for f in (196, 197)},
        },
    }


def make_window(owner_id: int, helper_id: int, depth: int, from_f: int, until_f: int, kind: str, rule: dict, symbols: dict) -> dict:
    rects_by_frame = helper_track(symbols, owner_id, helper_id, depth, range(from_f, until_f + 1))
    return {
        "source_id": owner_id,
        "helper_source_id": helper_id,
        "source_depth": depth,
        "from": from_f,
        "until": until_f,
        "kind": kind,
        "default_rule": rule,
        "local_rects_by_source_frame": rects_by_frame,
        "local_rects": rects_by_frame.get(str(from_f), []),
    }


def main() -> None:
    symbols = collect_symbols()
    sf6732 = shared.source_frames(symbols[6732])

    # 1. Source audio across all CRT5 sprites + enemy 4021 f66..96
    source_audio: dict[str, list[dict]] = {}
    for sid in AUDIO_SPRITE_IDS:
        ev = extract_sounds(symbols, sid)
        if ev:
            source_audio[str(sid)] = ev
    sticky_sounds = extract_sounds(symbols, 4021, set(range(66, 97)))
    if sticky_sounds:
        source_audio["4021_sticky"] = sticky_sounds

    # 2. Build all 26 main actions
    actions: dict[str, dict] = {}
    for name, sid, pf, seq, loop, hold, inp, cost, req_mp, cubes, req_cubes, cd, slot_id in MAIN_ACTION_SPECS:
        if name == "move":
            p_idle = next(r for r in sf6732[178].values() if int(r.get("characterId", -1)) == 6577)
            p_move = next(r for r in shared.source_frames(symbols[6577])[13].values() if int(r.get("characterId", -1)) == 6576)
            pm = mul(shared.source_matrix(p_idle.get("matrix", {})), shared.source_matrix(p_move.get("matrix", {})))
        else:
            pl = next(r for r in sf6732[pf].values() if int(r.get("characterId", -1)) == sid)
            pm = shared.source_matrix(pl.get("matrix", {}))
        pm = [round(v, 7) for v in pm]
        actions[name] = {
            "source_id": sid,
            "source_parent": pf,
            "parent_matrix": pm,
            "animation": f"crt5_{name}",
            "sequence": seq,
            "input": inp,
            "cost": cost,
            "required_mp": req_mp,
            "cubes": cubes,
            "required_cubes": req_cubes,
            "cooldown_ticks": cd,
            "cooldown_key": inp if cd > 0 else "",
            "slot_source_id": slot_id,
            "allowed_states": ALLOWED_BY_ACTION.get(name, []),
            "loop": loop,
            "hold": hold,
            "hold_at": [],
            "next_action": "idle",
            "windows": [],
            "events": [],
            "source_displacement": [],
            "nested_audio": [],
        }

    # Exact hold_at frames (stopped action frames controlled by Crt5Controller)
    actions["skill_w"]["hold_at"] = [25]
    actions["skill_r"]["hold_at"] = [5]
    actions["skill_t"]["hold_at"] = [39]
    actions["skill_space"]["hold_at"] = [19]
    actions["fallen"]["hold_at"] = [1]
    actions["dead"]["hold_at"] = [25]

    # Exact combo metadata for basic -> basic2
    actions["basic"]["combo_next"] = "basic2"
    actions["basic"]["combo_from"] = 18
    actions["basic"]["combo_until"] = 27

    # Exact source displacements per tick (facing-relative)
    displacements = {
        "move_z": [[7, 10, 20.0], [11, 14, 10.0], [15, 18, 6.0], [19, 22, 4.0]],
        "skill_f": [[11, 14, -6.0], [15, 18, -4.0]],
        "skill_w": [[45, 48, -12.0], [49, 52, -7.0], [53, 56, -4.0], [85, 88, -7.0], [89, 92, -4.0], [93, 96, -2.0]],
        "backstep": [[1, 11, -5.0]],
    }
    for act_name, rows in displacements.items():
        actions[act_name]["source_displacement"] = [
            {"from": a, "until": b, "dx_per_tick": dx, "facing_relative": True}
            for a, b, dx in rows
        ]

    # Exact melee/spray hit windows on main action timelines
    actions["basic"]["windows"] = [
        make_window(6591, 300, 49, 4, 6, "crt5_hit", {"gravity": -5.0, "gacc_delta": 0.1, "damage": 0.0, "marker_seek": 0}, symbols),
        make_window(6591, 300, 40, 11, 13, "crt5_hit", {"gravity": -7.0, "gacc_set": 0.1, "damage": 30.0, "marker_seek": 0, "observer_damage": 30.0}, symbols),
    ]
    actions["basic2"]["windows"] = [
        make_window(6592, 300, 80, 3, 5, "crt5_hit", {"gravity": -5.0, "gacc_delta": 0.1, "damage": 0.0, "marker_seek": 0}, symbols),
        make_window(6592, 300, 41, 10, 12, "crt5_hit", {"gravity": -11.0, "gacc_set": 0.1, "damage": 30.0, "marker_seek": 0, "observer_damage": 30.0}, symbols),
    ]
    actions["skill_z"]["windows"] = [
        make_window(6594, 1234, 35, 6, 8, "crt5_z_launch", {"gravity": -15.0, "gacc_delta": 0.1, "damage": 0.0, "flying_interval": True}, symbols),
    ]
    actions["move_z"]["windows"] = [
        make_window(6595, 300, 42, 7, 10, "crt5_hit", {"gravity": -15.0, "gacc_delta": 0.1, "damage": 0.0, "marker_seek": 0}, symbols),
    ]
    actions["skill_f"]["windows"] = [
        make_window(6602, 1085, 57, 5, 7, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_x": 30.0}, symbols),
    ]
    actions["skill_s"]["windows"] = [
        make_window(6603, 300, 80, 3, 5, "crt5_hit", {"gravity": -5.0, "gacc_delta": 0.1, "damage": 0.0, "marker_seek": 0}, symbols),
        make_window(6603, 300, 41, 9, 11, "crt5_hit", {"gravity": -15.0, "gacc_delta": 0.1, "damage": 40.0, "marker_seek": 2}, symbols),
    ]
    actions["skill_d"]["windows"] = [
        make_window(6610, 1085, 65, 3, 5, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_x": 40.0}, symbols),
    ]
    actions["skill_g"]["windows"] = [
        make_window(6620, 1085, 65, 7, 9, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_x": 40.0}, symbols),
        make_window(6620, 289, 64, 12, 13, "crt5_flame_hit", {"gravity": -2.5, "gacc_delta": 0.1, "damage": 3.0, "marker_seek": 2, "spawn_fire_fx": True, "once_per_window": True}, symbols),
        make_window(6620, 174, 32, 16, 80, "crt5_flame_hit", {"gravity": -2.5, "gacc_delta": 0.1, "damage": 7.0, "marker_seek": 2, "spawn_fire_fx": True, "tick_interval": 4}, symbols),
    ]
    actions["skill_h"]["windows"] = [
        make_window(6626, 1085, 75, 7, 9, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_x": 40.0}, symbols),
        make_window(6626, 289, 74, 12, 13, "crt5_ice_hit", {"gravity": -2.5, "gacc_delta": 0.1, "damage": 3.0, "marker_seek": 2, "freeze": True, "once_per_window": True}, symbols),
        make_window(6626, 174, 37, 16, 80, "crt5_ice_hit", {"gravity": -2.5, "gacc_delta": 0.1, "damage": 10.0, "marker_seek": 2, "freeze": True, "tick_interval": 4}, symbols),
    ]
    actions["skill_w"]["windows"] = [
        make_window(6666, 1085, 62, 7, 9, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_x": 40.0}, symbols),
    ]
    actions["skill_e"]["windows"] = [
        make_window(6684, 1085, 62, 8, 10, "crt5_heavy_melee", {"gravity": -4.0, "gacc_delta": 0.1, "damage": 20.0, "frozen_damage": 15.0, "marker_seek": 2, "push_away": 7.0}, symbols),
    ]
    actions["skill_a"]["windows"] = [
        make_window(6674, 300, 80, 3, 5, "crt5_hit", {"gravity": -5.0, "gacc_delta": 0.1, "damage": 0.0, "marker_seek": 0}, symbols),
    ]
    # V BBQ grab: grab check f6..8, rapid machine-gun hits f26,30,34,38,42,46,50,54,58,62,66, finish f69
    v_windows = [
        make_window(6670, 1234, 1, 6, 8, "crt5_v_grab", {"seek_frame": 15}, symbols),
    ]
    for f_hit in (26, 30, 34, 38, 42, 46, 50, 54, 58, 62):
        v_windows.append(make_window(6670, 651, 121, f_hit, f_hit + 1, "crt5_v_hit", {"gravity": -1.0, "gacc_delta": 0.1, "damage": 5.0, "marker_seek": 2}, symbols))
    v_windows.append(make_window(6670, 651, 121, 66, 67, "crt5_v_hit", {"gravity": -0.1, "gacc_set": 0.0, "damage": 5.0, "marker_seek": 2}, symbols))
    v_windows.append(make_window(6670, 651, 121, 69, 70, "crt5_v_hit", {"gravity": -8.0, "gacc_delta": 0.1, "damage": 10.0, "marker_seek": 2}, symbols))
    actions["skill_v"]["windows"] = v_windows

    # Nested bust / spray sounds triggered on exact action frames
    actions["basic"]["nested_audio"] = [{"source_frame": 13, "alias": "crt5_source_6590_sound_1"}]
    actions["basic2"]["nested_audio"] = [{"source_frame": 12, "alias": "crt5_source_6590_sound_1"}]
    actions["skill_s"]["nested_audio"] = [{"source_frame": 11, "alias": "crt5_source_6590_sound_1"}]
    actions["skill_g"]["nested_audio"] = [{"source_frame": f, "alias": "crt5_source_172_sound_1"} for f in range(18, 81, 8)]
    actions["skill_h"]["nested_audio"] = [{"source_frame": f, "alias": "crt5_source_172_sound_1"} for f in range(18, 81, 8)]

    # Action-frame events dispatched to Crt5Controller.on_action_event
    actions["move_z"]["events"] = [{"frame": 11, "kind": "crt5_slide_dust"}]
    actions["skill_f"]["events"] = [{"frame": 10, "kind": "crt5_spawn_steyr"}]
    actions["skill_q"]["events"] = [{"frame": 11, "kind": "crt5_start_buff"}]
    actions["skill_a"]["events"] = [
        {"frame": 7, "kind": "crt5_spawn_cannonball"},
        {"frame": 18, "kind": "crt5_shake", "dx": 6, "dy": 0},
        {"frame": 19, "kind": "crt5_shake", "dx": -6, "dy": -6},
        {"frame": 20, "kind": "crt5_shake", "dx": 0, "dy": 6},
        {"frame": 21, "kind": "crt5_shake", "dx": 0, "dy": 0},
    ]
    actions["skill_w"]["events"] = [
        {"frame": 26, "kind": "crt5_spawn_laser_charged"},
        {"frame": 45, "kind": "crt5_spawn_laser_dust"},
        {"frame": 68, "kind": "crt5_spawn_laser_normal"},
        {"frame": 85, "kind": "crt5_spawn_laser_dust"},
    ]
    actions["skill_e"]["events"] = [
        {"frame": 14, "kind": "crt5_spawn_stinger_far"},
        {"frame": 22, "kind": "crt5_spawn_stinger_near"},
    ]
    actions["skill_r"]["events"] = [{"frame": 4, "kind": "crt5_spawn_quantum"}]
    actions["skill_t"]["events"] = [{"frame": 38, "kind": "crt5_spawn_extruder"}]
    actions["skill_y"]["events"] = [
        {"frame": 1, "kind": "crt5_spawn_satellite"},
        {"frame": 2, "kind": "crt5_cutin", "source_frame": 162},
    ]
    actions["skill_space"]["events"] = [{"frame": 1, "kind": "crt5_start_gaebolg"}]
    actions["skill_g"]["events"] = [{"frame": 81, "kind": "crt5_spawn_flame_end"}]
    actions["skill_h"]["events"] = [{"frame": 81, "kind": "crt5_spawn_ice_end"}]
    actions["dead"]["events"] = [{"frame": 1, "kind": "crt5_clear_buffs"}, {"frame": 25, "kind": "stop_all_sounds"}]

    # 3. Overlays & exact tracks
    sf6581 = shared.source_frames(symbols[6581])
    buff_unique_frames: list[int] = []
    buff_sparse_map: dict[str, int] = {}
    prev_sig = None
    last_sample = 1
    for f, st in sf6581.items():
        sig = sorted(
            (int(d), int(r.get("characterId", -1)), [round(v, 3) for v in shared.source_matrix(r.get("matrix", {}))], int(r.get("colorTransform", {}).get("alphaMultTerm", 256)))
            for d, r in st.items()
        )
        if sig != prev_sig:
            buff_unique_frames.append(f)
            last_sample = f
            prev_sig = sig
        buff_sparse_map[str(f)] = last_sample

    overlays = {
        "buff_timer": {
            "source_id": 6581,
            "parent_matrix": clean_row(next(r for r in sf6732[178].values() if int(r.get("characterId", -1)) == 6581))["matrix"],
            "total_frames": len(sf6581),
            "active_start_frame": 9,
            "late_bonus_start_frame": 554,
            "marker2_bonus_normal": 8.0,
            "marker2_bonus_late": 15.0,
            "sparse_frames": buff_unique_frames,
            "sparse_map": buff_sparse_map,
        },
        "gatling": {
            "source_id": 6609,
            "parent_action_id": 6610,
            "active_action_frames": [7, 64],
            "local_matrix": clean_row(next(r for r in shared.source_frames(symbols[6610])[7].values() if int(r.get("characterId", -1)) == 6609))["matrix"],
            "fire_period_normal": 4,
            "fire_period_buffed": 3,
            "push_horizontal": 1.0,
            "push_diagonal": 5.0,
            "marker2_damage": 5.0,
        },
        "jump": {
            "source_id": 6691,
            "parent_matrix": actions["jump"]["parent_matrix"],
            "rise_track": child_matrix_track(symbols, 6691, 6687),
            "air_track": child_matrix_track(symbols, 6691, 6689),
            "air_cannon_hitbox": helper_track(symbols, 6689, 6688, 91),
            "air_cannon_damage": 30.0,
            "air_cannon_gravity": -15.0,
            "air_move_speed": 4.0,
            "recoil_per_tick": -3.0,
            "glide_forward": 6.0,
            "glide_backward": -28.0,
        },
        "h_dust": {
            "source_id": 1446,
            "parent_matrix": clean_row(next(r for r in sf6732[190].values() if int(r.get("characterId", -1)) == 1446))["matrix"],
            "total_frames": 14,
        },
        "laser_charge": {
            "source_id": 6661,
            "local_matrix": clean_row(next(r for r in shared.source_frames(symbols[6666])[25].values() if int(r.get("characterId", -1)) == 6661))["matrix"],
            "total_frames": 14,
        },
        "extruder_charge": {
            "source_id": 6716,
            "local_matrix": clean_row(next(r for r in shared.source_frames(symbols[6729])[39].values() if int(r.get("characterId", -1)) == 6716))["matrix"],
            "total_frames": 13,
        },
        "v_anchor": {
            "source_id": 5652,
            "track": child_matrix_track(symbols, 6670, 5652),
        },
        "t_suction": {
            "source_id": 4509,
            "local_rects": helper_track(symbols, 6729, 4509, 3).get("39", []),
            "target_x_offset": 170.0,
            "pull_speed": 6.0,
        },
    }

    # 4. World effects exact tracks, hitboxes, shakes, and rules
    # Compose laser hitboxes into 1192/1323 space (1192->1182, 1323->1322)
    m_1182_in_1192 = shared.source_matrix(next(r for r in shared.source_frames(symbols[1192])[1].values() if int(r.get("characterId", -1)) == 1182).get("matrix", {}))
    m_1322_in_1323 = shared.source_matrix(next(r for r in shared.source_frames(symbols[1323])[1].values() if int(r.get("characterId", -1)) == 1322).get("matrix", {}))
    laser_normal_rects = [tx_rect(r, m_1182_in_1192) for r in helper_track(symbols, 1182, 300, 7).get("1", [])]
    laser_charged_rects = [tx_rect(r, m_1322_in_1323) for r in helper_track(symbols, 1322, 300, 29).get("1", [])]
    m_402_in_430 = shared.source_matrix(next(r for r in shared.source_frames(symbols[430])[31].values() if int(r.get("characterId", -1)) == 402).get("matrix", {}))
    m_401_in_402 = shared.source_matrix(next(r for r in shared.source_frames(symbols[402])[1].values() if int(r.get("characterId", -1)) == 401).get("matrix", {}))
    extruder_grab_rects = [tx_rect(r, mul(m_402_in_430, m_401_in_402)) for r in shape_rects(symbols, 401, 1)]
    sat_beam_m = shared.source_matrix(next(r for r in shared.source_frames(symbols[1070])[22].values() if int(r.get("characterId", -1)) == 1054).get("matrix", {}))
    sat_hit1_rects = [tx_rect(r, sat_beam_m) for r in helper_track(symbols, 1054, 300, 61).get("1", [])]
    sat_hit2_rects = [tx_rect(r, sat_beam_m) for r in helper_track(symbols, 1054, 300, 81).get("9", [])]

    world_effects = {
        "cannonball": {
            "source_id": 303,
            "charge_frames": 10,
            "charged_track": {str(f): child_matrix_track(symbols, 303, 302)[str(f)] for f in range(11, 25)},
            "uncharged_track": {str(f): child_matrix_track(symbols, 303, 302)[str(f)] for f in range(26, 35)},
            "shot_rect": shape_rects(symbols, 297, 1),
            "blast_rects": helper_track(symbols, 301, 300, 15).get("1", []),
            "blast_damage": 65.0,
            "blast_gravity": -11.0,
            "contact_gravity": -8.0,
        },
        "steyr_rocket": {
            "source_id": 788,
            "track": child_matrix_track(symbols, 788, 787),
            "hit_rects": shape_rects(symbols, 787, 1),
            "duration": 17,
        },
        "steyr_sticky": {
            "source_id": 4021,
            "start_frame": 66,
            "end_frame": 96,
            "initial_damage": 50.0,
            "initial_gravity": -4.0,
            "initial_push": 8.0,
            "blast_frame": 83,
            "blast_damage": 160.0,
            "blast_gravity": -6.0,
            "blast_rects": helper_track(symbols, 4021, 300, 3, range(83, 86)).get("83", []),
            "visual_bursts": [
                {"frame": 83, "offset": [35.7, 39.4]},
                {"frame": 87, "offset": [-4.25, -41.55]},
                {"frame": 91, "offset": [-44.25, 23.4]},
            ],
        },
        "gatling_bullet": {
            "source_id": 1270,
            "track": child_matrix_track(symbols, 1270, 1269),
            "hit_rects": shape_rects(symbols, 1269, 1),
            "gravity": -2.5,
            "duration": 15,
        },
        "gatling_bullet_diag": {
            "source_id": 1324,
            "track": child_matrix_track(symbols, 1324, 1269),
            "hit_rects": shape_rects(symbols, 1269, 1),
            "gravity": -2.5,
            "duration": 15,
        },
        "flame_end": {
            "source_id": 175,
            "duration": 14,
            "hit_rects": helper_track(symbols, 175, 174, 3).get("1", []),
            "damage": 7.0,
            "gravity": -2.5,
        },
        "ice_end": {
            "source_id": 176,
            "duration": 20,
            "hit_rects": helper_track(symbols, 176, 174, 3).get("1", []),
            "damage": 10.0,
            "gravity": -2.5,
            "freeze": True,
        },
        "fire_hit_fx": {"source_id": 586, "duration": 9},
        "laser_normal": {
            "source_id": 1192,
            "duration": 21,
            "scale": [1.0, 2.0],
            "hit_frames": [1, 3],
            "hit_rects": laser_normal_rects,
            "damage": 200.0,
            "gravity": -6.0,
            "shock": True,
            "buff_stun_chance": 0.5,
            "push_frames": [1, 8],
            "push_speed": 7.0,
        },
        "laser_charged": {
            "source_id": 1323,
            "duration": 21,
            "spawn_offset": [-100.0, 0.0],
            "scale": [2.0, 2.0],
            "hit_frames": [1, 3],
            "hit_rects": laser_charged_rects,
            "damage": 300.0,
            "gravity": -6.0,
            "shock": True,
            "buff_stun_chance": 0.5,
            "push_frames": [1, 18],
            "push_speed": 7.0,
            "shakes": {"1": [9, 0], "2": [-9, -9], "3": [0, 9], "4": [5, 0], "5": [-5, 5], "6": [0, -5], "7": [0, 0]},
        },
        "laser_dust": {"source_id": 982, "duration": 7},
        "stinger_far": {
            "source_id": 372,
            "duration": 75,
            "mid_hit_frames": [27, 28],
            "mid_hit_rects": helper_track(symbols, 372, 224, 24).get("27", []),
            "mid_damage": 3.0,
            "mid_gravity": -2.0,
            "blast_frames": [36, 39, 42, 45],
            "blast_rects": helper_track(symbols, 372, 344, 38).get("36", []),
            "blast_damage": 75.0,
            "blast_gravity": -8.0,
            "shakes": {"23": [6, 0], "24": [-6, -6], "25": [0, 6], "26": [3, 0], "27": [-3, 3], "28": [0, -3], "29": [0, 0]},
        },
        "stinger_near": {
            "source_id": 800,
            "duration": 66,
            "mid_hit_frames": [17, 18],
            "mid_hit_rects": helper_track(symbols, 800, 224, 35).get("17", []),
            "mid_damage": 3.0,
            "mid_gravity": -2.0,
            "blast_frames": [26, 29, 32, 35],
            "blast_rects": helper_track(symbols, 800, 344, 49).get("26", []),
            "blast_damage": 75.0,
            "blast_gravity": -8.0,
            "shakes": {"13": [6, 0], "14": [-6, -6], "15": [0, 6], "16": [3, 0], "17": [-3, 3], "18": [0, -3], "19": [0, 0]},
        },
        "quantum_bomb": {
            "source_id": 1104,
            "duration": 89,
            "aim_speed": 13.0,
            "aim_timeout": 60,
            "drop_hit_frames": [31, 33],
            "drop_hit_rects": helper_track(symbols, 1104, 1085, 5).get("31", []),
            "drop_damage": 50.0,
            "drop_gravity": -8.0,
            "blast_frames": [46, 48],
            "blast_rects": helper_track(symbols, 1104, 300, 5).get("46", []),
            "blast_damage": 300.0,
            "blast_gravity": -9.0,
            "shock": True,
            "shakes": {
                "32": [5, 0], "33": [-5, -5], "34": [0, 5], "35": [3, 0], "36": [-3, 3], "37": [0, -3], "38": [0, 0],
                "46": [9, 0], "47": [-9, -9], "48": [0, 9], "49": [5, 0], "50": [-5, 5], "51": [0, -5], "52": [0, 0],
            },
        },
        "extruder_orb": {
            "source_id": 430,
            "spawn_offset": [170.0, 30.0],
            "scale": [2.0, 2.0],
            "charge_stop_frame": 30,
            "charge_timeout": 70,
            "flight_speed": 10.0,
            "branches": {
                "tier1": {"start": 31, "end": 72, "flight_end": 55, "hit_frames": [56, 58], "damage": 300.0, "gravity": -6.0},
                "tier2": {"start": 73, "end": 114, "flight_end": 97, "hit_frames": [98, 100], "damage": 380.0, "gravity": -6.0},
                "tier3": {"start": 115, "end": 156, "flight_end": 139, "hit_frames": [140, 142], "damage": 460.0, "gravity": -6.0},
            },
            "hit_rects": {
                "tier1": helper_track(symbols, 430, 300, 7, range(56, 59)).get("56", []),
                "tier2": helper_track(symbols, 430, 300, 7, range(98, 101)).get("98", []),
                "tier3": helper_track(symbols, 430, 300, 7, range(140, 143)).get("140", []),
            },
            "grab_rects": extruder_grab_rects,
            "anchor_offset": clean_row(next(r for r in shared.source_frames(symbols[430])[31].values() if int(r.get("characterId", -1)) == 414))["matrix"][4:6],
        },
        "satellite_beam": {
            "source_id": 1070,
            "caller_id": 1074,
            "spawn_offset": [150.0, 0.0],
            "aim_frames": 21,
            "aim_speed": 13.0,
            "beam_duration": 245,
            "track_speed": 10.0,
            "beam_loop_frames": 24,
            "beam_hit_windows": [[1, 3], [9, 11], [17, 19]],
            "scorch_frames": [5, 15, 24],
            "beam_hit_rects_a": sat_hit1_rects,
            "beam_hit_rects_b": sat_hit2_rects,
            "beam_damage": 40.0,
            "beam_gravity": -3.0,
            "beam_shock": True,
            "beam_offset": [round(v, 4) for v in sat_beam_m[4:]],
            "flash_matrix": clean_row(next(r for r in shared.source_frames(symbols[1070])[22].values() if int(r.get("characterId", -1)) == 1062))["matrix"],
            "sparks": [
                clean_row(r)["matrix"]
                for r in shared.source_frames(symbols[1070])[22].values()
                if int(r.get("characterId", -1)) == 1067
            ],
            "end_offset": [2.15, -157.65],
            "end_frames": 21,
        },
        "satellite_scorch": {"source_id": 801, "duration": 30},
        "gaebolg_punch": {
            "source_id": 4517,
            "start_frame": 2,
            "end_frame": 81,
            "return_actor_frame": 49,
            "hit_frames": [27, 49],
            "hit_rects": helper_track(symbols, 4517, 4509, 15, range(27, 50)),
            "damage": 20.0,
            "gravity": -5.0,
            "push_frames": [33, 49],
            "push_speed": 10.0,
            "root_placements": shared.selected_root_placements({4517}, {2, 4, 6, 9, 41}),
        },
        "slide_dust_right": {"source_id": 1023, "duration": 7},
        "slide_dust_left": {"source_id": 593, "duration": 7},
    }

    rules = {
        "schema_version": 1,
        "character_id": "crt_5",
        "source_crt": 5,
        "default_profile": {
            "adventure_hp": 100.0,
            "adventure_mp": 100.0,
            "training_hp": 130.0,
            "training_mp": 130.0,
            "lightning_damage": 8.0,
            "lightning_duration": 200,
            "equipment_family": "crt_3",
        },
        "movement": {
            "root_move": 6.0,
            "crt5_extra_move": 2.5,
            "static_normal_total": 8.5,
        },
        "body": build_body_geometry(symbols),
        "actions": actions,
        "overlays": overlays,
        "world_effects": world_effects,
        "source_audio": source_audio,
    }

    # 5. Build import plan (ACT07_ANIMATIONS)
    animations: dict[str, list] = {}
    parent_scales: dict[str, list[float]] = {}
    for name, row in actions.items():
        key = row["animation"]
        pm = row["parent_matrix"]
        sx, sy = round(pm[0], 7), round(pm[3], 7)
        if name == "move":
            animations[key] = [row["source_id"], row["sequence"], True, pm[4:6], 6577, 13]
        else:
            animations[key] = [row["source_id"], row["sequence"], row["loop"], pm[4:6], 6732, row["source_parent"]]
        if abs(sx - 1.0) > 1e-5 or abs(sy - 1.0) > 1e-5:
            parent_scales[key] = [sx, sy]

    # Overlays (source-local, parent offset handled by Godot scene nodes!)
    animations["crt5_buff_timer"] = [6581, buff_unique_frames, False, [0.0, 0.0], None, None]
    animations["crt5_jump_rise"] = [6687, list(range(1, 8)), False, [0.0, 0.0], None, None]
    animations["crt5_jump_air"] = [6689, list(range(1, 8)), False, [0.0, 0.0], None, None]
    animations["crt5_h_dust"] = [1446, list(range(1, 15)), False, [0.0, 0.0], None, None]
    animations["crt5_laser_charge"] = [6661, list(range(1, 15)), False, [0.0, 0.0], None, None]
    animations["crt5_extruder_charge"] = [6716, list(range(1, 14)), False, [0.0, 0.0], None, None]
    # Extended composite animations rendered in dedicated single-key batches
    extended_animations = {
        "crt5_d_fire_h": {"source_id": 6609, "select_page": 1, "frames": list(range(1, 13)), "loop": True},
        "crt5_d_fire_diag": {"source_id": 6609, "select_page": 2, "frames": list(range(1, 13)), "loop": True},
        "crt5_laser_normal": {"source_id": 1192, "extend_to": 21, "frames": list(range(1, 22)), "loop": False},
        "crt5_laser_charged": {"source_id": 1323, "extend_to": 21, "frames": list(range(1, 22)), "loop": False},
    }
    # World effect animations (source-local, owned by standalone .tscn prefabs!)
    world_anims = {
        "crt5_cannonball_charge": [303, list(range(1, 11)), False, [0.0, 0.0], None, None],
        "crt5_cannonball_shot": [297, [1], False, [0.0, 0.0], None, None],
        "crt5_cannonball_blast": [301, list(range(1, 11)), False, [0.0, 0.0], None, None],
        "crt5_steyr_rocket": [788, list(range(1, 18)), False, [0.0, 0.0], None, None],
        "crt5_steyr_sticky": [428, list(range(1, 15)), False, [0.0, 0.0], None, None],
        "crt5_gatling_bullet": [1270, list(range(1, 16)), False, [0.0, 0.0], None, None],
        "crt5_gatling_bullet_diag": [1324, list(range(1, 16)), False, [0.0, 0.0], None, None],
        "crt5_flame_end": [175, list(range(1, 15)), False, [0.0, 0.0], None, None],
        "crt5_ice_end": [176, list(range(1, 21)), False, [0.0, 0.0], None, None],
        "crt5_fire_hit_fx": [586, list(range(1, 10)), False, [0.0, 0.0], None, None],
        "crt5_laser_dust": [982, list(range(1, 8)), False, [0.0, 0.0], None, None],
        "crt5_stinger_far": [372, list(range(1, 76)), False, [0.0, 0.0], None, None],
        "crt5_stinger_near": [800, list(range(1, 67)), False, [0.0, 0.0], None, None],
        "crt5_quantum_bomb": [1104, list(range(1, 90)), False, [0.0, 0.0], None, None],
        "crt5_quantum_crater": [1087, [1], False, [0.0, 0.0], None, None],
        "crt5_quantum_dome": [1093, list(range(1, 14)), False, [0.0, 0.0], None, None],
        "crt5_quantum_cloud": [1102, list(range(1, 22)), False, [0.0, 0.0], None, None],
        "crt5_quantum_puddle": [371, [1], False, [0.0, 0.0], None, None],
        "crt5_extruder_orb": [430, list(range(1, 157)), False, [0.0, 0.0], None, None],
        "crt5_y_caller": [1074, list(range(1, 22)), False, [0.0, 0.0], None, None],
        "crt5_y_aim": [1070, list(range(1, 22)), False, [0.0, 0.0], None, None],
        "crt5_y_beam": [1054, list(range(1, 25)), True, [0.0, 0.0], None, None],
        "crt5_y_flash": [1062, list(range(1, 6)), False, [0.0, 0.0], None, None],
        "crt5_y_spark": [1067, list(range(1, 17)), False, [0.0, 0.0], None, None],
        "crt5_y_end": [1069, list(range(1, 22)), False, [0.0, 0.0], None, None],
        "crt5_y_scorch": [801, list(range(1, 31)), False, [0.0, 0.0], None, None],
        "crt5_gaebolg_punch": [4517, list(range(2, 82)), False, [0.0, 0.0], None, None],
        "crt5_slide_dust_right": [1023, list(range(1, 8)), False, [0.0, 0.0], None, None],
        "crt5_slide_dust_left": [593, list(range(1, 8)), False, [0.0, 0.0], None, None],
        "hud_crt5_cutin": [6835, list(range(162, 194)), False, [0.0, 0.0], 6917, 1],
    }
    animations.update(world_anims)

    plan = {
        "schema_version": 1,
        "ACT07_ANIMATIONS": animations,
        "extended_animations": extended_animations,
        "parent_scales": parent_scales,
        "selector_pages": {"3703": 1, "6572": 1},
        "independent_children_removed": {
            "6610": [6609],
            "6666": [6661],
            "6691": [6687, 6689],
            "6729": [6716],
        },
        "render_stop_hold": RENDER_STOP_HOLD,
        "sparse_visual_mapping": {
            "crt5_buff_timer": {
                "source_frame_to_sample": buff_sparse_map,
                "source_clock_frames": len(sf6581),
            }
        },
        "filtered_wrappers": {
            "crt5_y_spark": {"source_id": 1067, "parent_id": 1070, "parent_source_frame": 22, "depth": 88, "frames": list(range(1, 17)), "bake_basis": False},
        },
    }

    (PROJECT / "data/act07_crt5_rules.json").write_text(json.dumps(rules, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (PROJECT / "data/act07_crt5_import.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "actions": len(actions),
        "animations": len(animations),
        "extended_animations": len(extended_animations),
        "audio_sources": len(source_audio),
        "audio_events": sum(len(v) for v in source_audio.values()),
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
