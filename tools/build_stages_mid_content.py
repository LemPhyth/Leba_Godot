"""Generates all Stage 3-6 (Mid-Mainline) authored resources, scenes & integration patch.

Reads:
  - data/patches/stages_mid_import_manifest.json (produced by tools/import_stages_mid.py)

Writes ONLY inside this worktree's exclusive Stage 3-6 paths:
  - content/enemies/enemy_<id>.tres + content/enemies/enemy_<id>_actions/*.tres (9 enemies)
  - scenes/actors/enemy_<id>.tscn (9 enemy scenes)
  - scenes/effects/stages_mid/*.tscn (5 stage gimmick/hazard scenes)
  - content/stages/root_{12,14,16,17,19,20,22,24,25,27,29,31,32}.tres (13 stage configs)
  - scenes/stages/root_{12,14,16,17,19,20,22,24,25,27,29,31,32}.tscn (13 stage scenes)
  - data/patches/patch_stages_mid.json

NEVER modifies project.godot or the 5 controlled files.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
MANIFEST = json.loads((PROJECT / "data/patches/stages_mid_import_manifest.json").read_text(encoding="utf-8"))

# Audio path shortcuts (all 3 BGM + 20 SFX from assets/audio/stages_mid/)
BGM = MANIFEST["audio"]["music"]
SFX = MANIFEST["audio"]["sfx"]
TEX = MANIFEST["textures"]
ANIMS = MANIFEST["animations"]


def gd_val(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        if v.is_integer():
            return f"{v:.1f}"
        return f"{v:.6f}".rstrip("0").rstrip(".")
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(gd_val(x) for x in v) + "]"
    if isinstance(v, dict):
        if not v:
            return "{}"
        lines = [f"{json.dumps(k, ensure_ascii=False)}: {gd_val(val)}" for k, val in sorted(v.items())]
        return "{\n" + ",\n".join(lines) + "\n}"
    raise TypeError(f"Unsupported gd_val type: {type(v)}")


def write_text(rel_path: str, content: str) -> None:
    p = PROJECT / rel_path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content, encoding="utf-8", newline="\n")


def build_action_tres(
    rel_path: str,
    identifier: str,
    anim_key: str,
    sequence: list[int],
    *,
    source_parent: int = 1,
    loop: bool = False,
    hold: bool = False,
    hold_at: list[int] | None = None,
    next_action: str = "idle",
    events: list[dict] | None = None,
    windows: list[dict] | None = None,
    source: str = "",
    extra: dict | None = None,
) -> str:
    anim_tres = ANIMS[anim_key]["animation_tres"]
    exts: list[tuple[str, str, str]] = [
        ("Resource", anim_tres, "1_anim"),
        ("Script", "res://scripts/content/action_definition.gd", "2_act"),
    ]
    ev_list = events or []
    win_list = windows or []
    if ev_list:
        exts.append(("Script", "res://scripts/content/action_event.gd", "3_ev"))
    if win_list:
        exts.append(("Script", "res://scripts/content/hit_window.gd", "4_win"))

    audio_ext_ids: dict[str, str] = {}
    next_ext_idx = 5
    for ev in ev_list:
        ap = ev.get("audio_path")
        if ap and ap not in audio_ext_ids:
            eid = f"{next_ext_idx}_sfx"
            next_ext_idx += 1
            audio_ext_ids[ap] = eid
            exts.append(("AudioStream", ap, eid))

    lines = ['[gd_resource type="Resource" format=3]', ""]
    for typ, path, eid in exts:
        lines.append(f'[ext_resource type="{typ}" path="{path}" id="{eid}"]')
    lines.append("")

    sub_ev_ids = []
    for i, ev in enumerate(ev_list):
        sid = f"SubEv_{i}"
        sub_ev_ids.append(sid)
        lines.append(f'[sub_resource type="Resource" id="{sid}"]')
        lines.append('script = ExtResource("3_ev")')
        lines.append(f'frame = {int(ev["frame"])}')
        lines.append(f'kind = {gd_val(ev.get("kind", "sound"))}')
        if ev.get("kind", "sound") == "sound":
            lines.append(f'sound = {gd_val(ev.get("sound", ""))}')
            if ev.get("audio_path"):
                lines.append(f'audio_stream = ExtResource("{audio_ext_ids[ev["audio_path"]]}")')
            if ev.get("offset", 0.0):
                lines.append(f'audio_offset = {gd_val(float(ev["offset"]))}')
        if ev.get("parameters"):
            lines.append(f'parameters = {gd_val(ev["parameters"])}')
        lines.append("")

    sub_win_ids = []
    for i, w in enumerate(win_list):
        sid = f"SubWin_{i}"
        sub_win_ids.append(sid)
        lines.append(f'[sub_resource type="Resource" id="{sid}"]')
        lines.append('script = ExtResource("4_win")')
        lines.append(f'from_frame = {int(w["from"])}')
        lines.append(f'until_frame = {int(w["until"])}')
        lines.append(f'kind = {gd_val(w["kind"])}')
        rects_str = ", ".join(f"Rect2({r[0]}, {r[1]}, {r[2]}, {r[3]})" for r in w["rects"])
        lines.append(f"rectangles = Array[Rect2]([{rects_str}])")
        lines.append(f'damage = {gd_val(float(w.get("damage", 0.0)))}')
        lines.append(f'knockback = {gd_val(float(w.get("knockback", 0.0)))}')
        lines.append(f'once_per_action = {"true" if w.get("once_per_action", False) else "false"}')
        if w.get("parameters"):
            lines.append(f'parameters = {gd_val(w["parameters"])}')
        lines.append("")

    lines.append("[resource]")
    lines.append('script = ExtResource("2_act")')
    lines.append(f'identifier = {gd_val(identifier)}')
    lines.append(f'title = {gd_val(identifier)}')
    lines.append('animation = ExtResource("1_anim")')
    lines.append(f'animation_key = {gd_val(anim_key)}')
    lines.append(f"source_parent = {int(source_parent)}")
    lines.append(f'sequence = PackedInt32Array({", ".join(str(x) for x in sequence)})')
    lines.append(f'input_id = {gd_val(identifier)}')
    lines.append('allowed_states = PackedStringArray("idle", "move", "basic")')
    if loop:
        lines.append("loop = true")
    if hold:
        lines.append("hold = true")
    ha = hold_at or []
    lines.append(f'hold_at = PackedInt32Array({", ".join(str(x) for x in ha)})')
    lines.append(f'next_action = {gd_val(next_action)}')
    if sub_ev_ids:
        lines.append(f'events = Array[Resource]([{", ".join(f"SubResource({gd_val(x)})" for x in sub_ev_ids)}])')
    if sub_win_ids:
        lines.append(f'windows = Array[Resource]([{", ".join(f"SubResource({gd_val(x)})" for x in sub_win_ids)}])')
    lines.append(f'source = {gd_val(source)}')
    if extra:
        lines.append(f"extra = {gd_val(extra)}")

    write_text(rel_path, "\n".join(lines) + "\n")
    return "res://" + rel_path


def build_enemy_scene(enemy_id: str, controller_script: str, idle_anim_key: str, idle_action_res: str) -> str:
    rel_path = f"scenes/actors/{enemy_id}.tscn"
    idle_anim_res = ANIMS[idle_anim_key]["animation_tres"]
    content = (
        '[gd_scene format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/combat/combatant.gd" id="1_comb"]\n'
        '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_vis"]\n'
        f'[ext_resource type="Resource" path="{idle_anim_res}" id="3_anim"]\n'
        '[ext_resource type="Script" path="res://scripts/content/action_preview.gd" id="4_prev"]\n'
        f'[ext_resource type="Resource" path="{idle_action_res}" id="5_act"]\n'
        f'[ext_resource type="Script" path="{controller_script}" id="6_ctrl"]\n\n'
        '[node name="Actor" type="Node2D"]\n'
        'script = ExtResource("1_comb")\n\n'
        '[node name="AuthorOffset" type="Node2D" parent="."]\n\n'
        '[node name="Visual" type="Node2D" parent="AuthorOffset"]\n'
        'script = ExtResource("2_vis")\n'
        'source_animation = ExtResource("3_anim")\n\n'
        '[node name="ActionPreview" type="Node2D" parent="AuthorOffset"]\n'
        'script = ExtResource("4_prev")\n'
        'action = ExtResource("5_act")\n\n'
        '[node name="Controller" type="Node" parent="."]\n'
        'script = ExtResource("6_ctrl")\n'
    )
    write_text(rel_path, content)
    return "res://" + rel_path


def build_enemy_tres(
    enemy_id: str,
    title: str,
    max_hp: float,
    move_per_tick: float,
    actor_scene_res: str,
    action_paths: list[str],
    extra: dict,
    source: str,
    air_anim_key: str | None = None,
) -> str:
    rel_path = f"content/enemies/{enemy_id}.tres"
    lines = ['[gd_resource type="Resource" format=3]', ""]
    ext_idx = 1
    act_ids = []
    for ap in action_paths:
        eid = f"{ext_idx}_act"
        ext_idx += 1
        act_ids.append(eid)
        lines.append(f'[ext_resource type="Resource" path="{ap}" id="{eid}"]')
    scene_eid = f"{ext_idx}_scn"
    ext_idx += 1
    lines.append(f'[ext_resource type="PackedScene" path="{actor_scene_res}" id="{scene_eid}"]')
    script_eid = f"{ext_idx}_scr"
    ext_idx += 1
    lines.append(f'[ext_resource type="Script" path="res://scripts/content/character_definition.gd" id="{script_eid}"]')
    air_eid = None
    if air_anim_key:
        air_eid = f"{ext_idx}_air"
        ext_idx += 1
        lines.append(f'[ext_resource type="Resource" path="{ANIMS[air_anim_key]["animation_tres"]}" id="{air_eid}"]')
    lines.append("")

    # Build extra dict (inject ExtResource ref for air animation so probe_health sees 100% direct reference)
    extra_lines = []
    for k, v in sorted(extra.items()):
        extra_lines.append(f"{json.dumps(k, ensure_ascii=False)}: {gd_val(v)}")
    if air_eid:
        extra_lines.append(f'"air_animation_resource": ExtResource("{air_eid}")')

    lines.append("[resource]")
    lines.append(f'script = ExtResource("{script_eid}")')
    lines.append(f"identifier = {gd_val(enemy_id)}")
    lines.append(f"title = {gd_val(title)}")
    lines.append("source_crt = -1")
    lines.append(f"max_hp = {gd_val(float(max_hp))}")
    lines.append("max_mp = 0.0")
    lines.append(f"move_per_tick = {gd_val(float(move_per_tick))}")
    lines.append(f'actor_scene = ExtResource("{scene_eid}")')
    lines.append(f'actions = Array[Resource]([{", ".join(f"ExtResource({gd_val(x)})" for x in act_ids)}])')
    lines.append("extra = {\n" + ",\n".join(extra_lines) + "\n}")
    lines.append(f"source = {gd_val(source)}")

    write_text(rel_path, "\n".join(lines) + "\n")
    return "res://" + rel_path


def build_all_9_enemies() -> tuple[list[dict], dict]:
    enemies_index: list[dict] = []
    air_markers: dict[str, dict] = {}

    def reg_air_marker(sid: int, ox: float, oy: float, sx: float = 0.594, sy: float = 0.61) -> None:
        air_markers[str(sid)] = {
            "animation": "enemy7437_air_hit_marker",
            "source_id": 7422,
            "offset_px": [ox, oy],
            "scale": [sx, sy],
        }

    # ------------------------------------------------------------------
    # 1. ENEMY 7497 — Stage 3 阿拉德鬼剑士 / 街头疯癫鬼剑士
    # ------------------------------------------------------------------
    e7497_acts = [
        build_action_tres("content/enemies/enemy_7497_actions/idle.tres", "idle", "enemy7497_idle", [1], hold=True, source="DefineSprite_7494 F1"),
        build_action_tres("content/enemies/enemy_7497_actions/move.tres", "move", "enemy7497_move", list(range(1, 11)), source_parent=2, loop=True, source="DefineSprite_7494 F2 -> 7481"),
        build_action_tres("content/enemies/enemy_7497_actions/recover.tres", "recover", "enemy7497_idle", [1], next_action="idle", source="DefineSprite_7494 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_7497_actions/attack.tres", "attack", "enemy7497_attack", list(range(5, 25)),
            source_parent=5, next_action="recover",
            windows=[
                {"from": 12, "until": 12, "kind": "enemy_knockdown", "rects": [[-124.75, -101.47, 98.28, 107.44]], "damage": 4.0, "knockback": 10.0},
                {"from": 13, "until": 15, "kind": "enemy_knockdown", "rects": [[-123.08, -127.41, 160.61, 131.32]], "damage": 4.0, "knockback": 10.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7494 F5..24",
        ),
        build_action_tres(
            "content/enemies/enemy_7497_actions/ranged.tres", "ranged", "enemy7497_ranged", [*range(25, 56), *range(67, 78)],
            source_parent=25, next_action="recover",
            events=[{"frame": 40, "kind": "sound", "sound": "enemy7497_slash", "audio_path": SFX["enemy7497_slash"], "parameters": {"source_sound_id": 7487}}],
            windows=[{"from": 40, "until": 43, "kind": "enemy_hit", "rects": [[-156.32, -158.48, 183.35, 178.05]], "damage": 4.0, "knockback": 10.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7494 F25..55, 67..77; StartSound 7487 at F40",
        ),
        build_action_tres("content/enemies/enemy_7497_actions/hit.tres", "hit", "enemy7497_hit", list(range(56, 64)), source_parent=56, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7494 F56..63"),
        build_action_tres("content/enemies/enemy_7497_actions/evade.tres", "evade", "enemy7497_evade", list(range(1, 36)), source_parent=66, next_action="recover", source="DefineSprite_7494 F66 -> 7493"),
        build_action_tres("content/enemies/enemy_7497_actions/frozen.tres", "frozen", "enemy7497_frozen", list(range(1, 8)), source_parent=64, hold=True, hold_at=[1], source="DefineSprite_7494 F64 -> 7489/7488"),
        build_action_tres(
            "content/enemies/enemy_7497_actions/dead.tres", "dead", "enemy7497_dead", list(range(1, 8)),
            source_parent=65, hold=True, hold_at=[7],
            events=[{"frame": 3, "kind": "death_settled"}],
            source="DefineSprite_7494 F65 -> 7492",
        ),
    ]
    e7497_scn = build_enemy_scene("enemy_7497", "res://scripts/combat/enemies/mid/enemy_7497_controller.gd", "enemy7497_idle", e7497_acts[0])
    e7497_res = build_enemy_tres(
        "enemy_7497", "阿拉德鬼剑士（7497）", 380.0, 3.0, e7497_scn, e7497_acts,
        {
            "source_id": 7497, "source_facing": -1,
            "air_animation": "enemy7497_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy7497_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-23.52, -90.65, 62.19, 89.24],
            "hurt_rect": [-21.82, -98.5, 56.66, 99.38],
            "air_hurt_rect": [-21.82, -98.5, 56.66, 99.38],
            "move_rect": [-502.74, -142.24, 498.08, 148.15],
            "proximity_rect": [-37.01, -60.66, 37.61, 47.2],
            "ranged_rect": [-86.67, -99.24, 8.52, 109.35],
            "reward_by_difficulty": {"expert": 150, "master": 170, "king": 200, "slayer": 220, "beast": 300},
            "drops": [{"flag": "b_1", "source_var": "하암", "item_window_frame": 17, "base_rate": 0.04, "nan_step": 0.01}],
        },
        "res/scripts/frame_12 & frame_14 PlaceObject3_7497; DefineSprite_7494",
        air_anim_key="enemy7497_air",
    )
    reg_air_marker(7497, 5.3, -16.75)
    enemies_index.append({"id": "enemy_7497", "resource": e7497_res, "scene": e7497_scn})

    # ------------------------------------------------------------------
    # 2. ENEMY 7657 — Stage 3 Boss 阿基里斯 (root_16)
    # ------------------------------------------------------------------
    e7657_acts = [
        build_action_tres("content/enemies/enemy_7657_actions/idle.tres", "idle", "enemy7657_idle", [1], hold=True, source="DefineSprite_7646 F1"),
        build_action_tres("content/enemies/enemy_7657_actions/move.tres", "move", "enemy7657_move", list(range(1, 11)), source_parent=2, loop=True, source="DefineSprite_7646 F2 -> 7630"),
        build_action_tres("content/enemies/enemy_7657_actions/recover.tres", "recover", "enemy7657_idle", [1], next_action="idle", source="DefineSprite_7646 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_7657_actions/combo.tres", "combo", "enemy7657_combo", list(range(5, 48)),
            source_parent=5, next_action="recover",
            windows=[
                {"from": 12, "until": 13, "kind": "enemy_hit", "rects": [[-98.64, -105.97, 129.19, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 24, "until": 25, "kind": "enemy_hit", "rects": [[-85.82, -108.75, 161.39, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 35, "until": 36, "kind": "enemy_knockdown", "rects": [[-127.79, -110.16, 161.39, 116.26]], "damage": 5.0, "knockback": 4.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7646 F5..47",
        ),
        build_action_tres(
            "content/enemies/enemy_7657_actions/slash_grab.tres", "slash_grab", "enemy7657_slash_grab", list(range(48, 75)),
            source_parent=48, next_action="recover",
            windows=[
                {"from": 52, "until": 53, "kind": "enemy_hit", "rects": [[-117.88, -109.74, 161.39, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 60, "until": 62, "kind": "enemy_hit", "rects": [[-125.29, -109.17, 161.39, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 69, "until": 71, "kind": "enemy_knockdown", "rects": [[-137.1, -109.17, 161.39, 116.26]], "damage": 5.0, "knockback": 5.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7646 F48..74",
        ),
        build_action_tres(
            "content/enemies/enemy_7657_actions/ranged.tres", "ranged", "enemy7657_ranged", list(range(75, 96)),
            source_parent=75, next_action="recover",
            windows=[
                {"from": 81, "until": 82, "kind": "enemy_hit", "rects": [[-133.33, -105.97, 161.39, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 85, "until": 86, "kind": "enemy_hit", "rects": [[-133.33, -105.97, 161.39, 116.26]], "damage": 4.0, "knockback": 1.0},
                {"from": 89, "until": 90, "kind": "enemy_knockdown", "rects": [[-177.57, -86.33, 199.63, 116.26]], "damage": 5.0, "knockback": 6.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7646 F75..95",
        ),
        build_action_tres(
            "content/enemies/enemy_7657_actions/burst.tres", "burst", "enemy7657_burst", list(range(96, 136)),
            source_parent=96, next_action="recover",
            windows=[
                {"from": 96, "until": 97, "kind": "enemy_knockdown", "rects": [[-91.09, -90.33, 199.63, 116.26]], "damage": 5.0, "knockback": 5.0},
                {"from": 118, "until": 120, "kind": "enemy_knockdown", "rects": [[-91.09, -90.33, 199.63, 116.26]], "damage": 5.0, "knockback": 5.0},
                {"from": 123, "until": 124, "kind": "enemy_knockdown", "rects": [[-91.09, -90.33, 199.63, 116.26]], "damage": 5.0, "knockback": 5.0},
                {"from": 127, "until": 130, "kind": "enemy_knockdown", "rects": [[-91.09, -90.33, 199.63, 116.26]], "damage": 5.0, "knockback": 6.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7646 F96..135",
        ),
        build_action_tres("content/enemies/enemy_7657_actions/hazard_cast.tres", "hazard_cast", "enemy7657_hazard_cast", list(range(136, 151)), source_parent=136, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7646 F136..150; F143 triggers 장판1 7616"),
        build_action_tres("content/enemies/enemy_7657_actions/hit.tres", "hit", "enemy7657_hit", list(range(151, 157)), source_parent=151, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7646 F151..156"),
        build_action_tres("content/enemies/enemy_7657_actions/evade.tres", "evade", "enemy7657_evade", list(range(1, 32)), source_parent=159, next_action="recover", source="DefineSprite_7646 F159 -> 7645"),
        build_action_tres("content/enemies/enemy_7657_actions/frozen.tres", "frozen", "enemy7657_frozen", list(range(1, 8)), source_parent=157, hold=True, hold_at=[1], source="DefineSprite_7646 F157 -> 7643/7642"),
        build_action_tres("content/enemies/enemy_7657_actions/dead.tres", "dead", "enemy7657_dead", list(range(1, 7)), source_parent=158, hold=True, hold_at=[6], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_7646 F158 -> 7644"),
    ]
    e7657_scn = build_enemy_scene("enemy_7657", "res://scripts/combat/enemies/mid/enemy_7657_controller.gd", "enemy7657_idle", e7657_acts[0])
    e7657_res = build_enemy_tres(
        "enemy_7657", "阿基里斯（Stage3 Boss · 7657）", 600.0, 5.0, e7657_scn, e7657_acts,
        {
            "source_id": 7657, "source_facing": -1, "is_boss": True,
            "air_animation": "enemy7657_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy7657_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-24.47, -91.1, 62.19, 89.24],
            "hurt_rect": [-22.85, -79.47, 44.04, 81.01],
            "air_hurt_rect": [-22.85, -79.47, 44.04, 81.01],
            "move_rect": [-428.83, -145.64, 434.7, 178.54],
            "proximity_rect": [-58.0, -62.7, 95.67, 46.07],
            "ranged_rect": [-134.07, -69.57, 122.99, 59.81],
            "reward_by_difficulty": {"expert": 300, "master": 350, "king": 400, "slayer": 450, "beast": 550},
            "drops": [
                {"flag": "w_crt2_3", "source_var": "멜티", "item_window_frame": 10, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt2_7", "source_var": "엘레", "item_window_frame": 32, "base_rate": 0.04, "nan_step": 0.01},
                {"flag": "r_3", "source_var": "킥앤", "item_window_frame": 39, "base_rate": 0.04, "nan_step": 0.01},
            ],
        },
        "res/scripts/frame_16 PlaceObject3_7657_467; DefineSprite_7646",
        air_anim_key="enemy7657_air",
    )
    reg_air_marker(7657, -2.35, -16.65)
    enemies_index.append({"id": "enemy_7657", "resource": e7657_res, "scene": e7657_scn})

    # ------------------------------------------------------------------
    # 3. ENEMY 7782 — Stage 4 Boss 孩子王 特丽卡 (root_19)
    # ------------------------------------------------------------------
    e7782_acts = [
        build_action_tres("content/enemies/enemy_7782_actions/idle.tres", "idle", "enemy7782_idle", [1], hold=True, source="DefineSprite_7772 F1"),
        build_action_tres("content/enemies/enemy_7782_actions/move.tres", "move", "enemy7782_move", list(range(1, 17)), source_parent=2, loop=True, source="DefineSprite_7772 F2 -> 7700"),
        build_action_tres("content/enemies/enemy_7782_actions/recover.tres", "recover", "enemy7782_idle", [1], next_action="idle", source="DefineSprite_7772 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_7782_actions/melee.tres", "melee", "enemy7782_melee", list(range(5, 50)),
            source_parent=5, next_action="recover",
            events=[
                {"frame": 14, "kind": "sound", "sound": "enemy7782_f14", "audio_path": SFX["enemy7782_f14"], "parameters": {"source_sound_id": 7708}},
                {"frame": 32, "kind": "sound", "sound": "enemy7782_hit", "audio_path": SFX["enemy7782_hit"], "parameters": {"source_sound_id": 7719}},
            ],
            windows=[
                {"from": 17, "until": 19, "kind": "enemy_knockdown", "rects": [[-85.28, -92.05, 63.56, 95.0]], "damage": 4.0, "knockback": 5.0},
                {"from": 32, "until": 33, "kind": "enemy_hit", "rects": [[-92.21, -57.15, 89.73, 48.51]], "damage": 5.0, "knockback": 5.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7772 F5..49; StartSound 7708 F14, 7719 F32; super armor F5..13; grab F42..44",
        ),
        build_action_tres(
            "content/enemies/enemy_7782_actions/grab_slam.tres", "grab_slam", "enemy7782_grab_slam", list(range(50, 90)),
            source_parent=50, next_action="recover",
            events=[{"frame": 65, "kind": "sound", "sound": "enemy7782_slam", "audio_path": SFX["enemy7782_slam"], "parameters": {"source_sound_id": 7729}}],
            windows=[{"from": 66, "until": 68, "kind": "enemy_knockdown", "rects": [[-147.55, -107.51, 95.2, 91.32]], "damage": 5.0, "knockback": 8.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7772 F50..89; StartSound 7729 F65",
        ),
        build_action_tres(
            "content/enemies/enemy_7782_actions/net_pull.tres", "net_pull", "enemy7782_net_pull", list(range(90, 142)),
            source_parent=90, next_action="recover",
            events=[
                {"frame": 90, "kind": "sound", "sound": "enemy7782_net", "audio_path": SFX["enemy7782_net"], "parameters": {"source_sound_id": 7734}},
                {"frame": 122, "kind": "sound", "sound": "enemy7782_pound", "audio_path": SFX["enemy7782_pound"], "parameters": {"source_sound_id": 7745}},
            ],
            windows=[
                {"from": 124, "until": 125, "kind": "enemy_hit", "rects": [[-53.8, -64.75, 74.05, 61.05]], "damage": 5.0, "knockback": 5.0},
                {"from": 128, "until": 131, "kind": "enemy_hit", "rects": [[-53.8, -64.75, 74.05, 61.05]], "damage": 5.0, "knockback": 5.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7772 F90..141; StartSound 7734 F90, 7745 F122; net F95..102; pull F103..109; mount F136..140",
        ),
        build_action_tres(
            "content/enemies/enemy_7782_actions/mount_pummel.tres", "mount_pummel", "enemy7782_mount_pummel", list(range(142, 219)),
            source_parent=142, next_action="recover",
            events=[
                {"frame": 142, "kind": "sound", "sound": "enemy7782_mount", "audio_path": SFX["enemy7782_mount"], "parameters": {"source_sound_id": 7754}},
                {"frame": 158, "kind": "sound", "sound": "enemy7782_pound", "audio_path": SFX["enemy7782_pound"], "parameters": {"source_sound_id": 7745}},
                {"frame": 164, "kind": "sound", "sound": "enemy7782_hit", "audio_path": SFX["enemy7782_hit"], "parameters": {"source_sound_id": 7719}},
                {"frame": 170, "kind": "sound", "sound": "enemy7782_combo", "audio_path": SFX["enemy7782_combo"], "parameters": {"source_sound_id": 7765}},
                {"frame": 176, "kind": "sound", "sound": "enemy7782_hit", "audio_path": SFX["enemy7782_hit"], "parameters": {"source_sound_id": 7719}},
                {"frame": 182, "kind": "sound", "sound": "enemy7782_hit", "audio_path": SFX["enemy7782_hit"], "parameters": {"source_sound_id": 7719}},
                {"frame": 188, "kind": "sound", "sound": "enemy7782_combo", "audio_path": SFX["enemy7782_combo"], "parameters": {"source_sound_id": 7765}},
                {"frame": 194, "kind": "sound", "sound": "enemy7782_combo", "audio_path": SFX["enemy7782_combo"], "parameters": {"source_sound_id": 7765}},
                {"frame": 206, "kind": "sound", "sound": "enemy7782_pound", "audio_path": SFX["enemy7782_pound"], "parameters": {"source_sound_id": 7745}},
            ],
            windows=[{"from": 206, "until": 207, "kind": "enemy_hit", "rects": [[-54.3, -112.15, 127.35, 116.5]], "damage": 5.0, "knockback": 5.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7772 F142..218; 8x -3hp ground pound + 7754/7745/7719/7765 SFX",
        ),
        build_action_tres("content/enemies/enemy_7782_actions/hit.tres", "hit", "enemy7782_hit", list(range(219, 231)), source_parent=219, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7772 F219..230"),
        build_action_tres("content/enemies/enemy_7782_actions/evade.tres", "evade", "enemy7782_evade", list(range(1, 31)), source_parent=232, next_action="recover", source="DefineSprite_7772 F232 -> 7770"),
        build_action_tres("content/enemies/enemy_7782_actions/frozen.tres", "frozen", "enemy7782_frozen", list(range(1, 8)), source_parent=231, hold=True, hold_at=[1], source="DefineSprite_7772 F231 -> 7769/7768"),
        build_action_tres("content/enemies/enemy_7782_actions/dead.tres", "dead", "enemy7782_dead", list(range(1, 11)), source_parent=233, hold=True, hold_at=[10], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_7772 F233 -> 7771"),
    ]
    e7782_scn = build_enemy_scene("enemy_7782", "res://scripts/combat/enemies/mid/enemy_7782_controller.gd", "enemy7782_idle", e7782_acts[0])
    e7782_res = build_enemy_tres(
        "enemy_7782", "孩子王 特丽卡（Stage4 Boss · 7782）", 700.0, 4.5, e7782_scn, e7782_acts,
        {
            "source_id": 7782, "source_facing": -1, "is_boss": True,
            "air_animation": "enemy7782_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy7782_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-45.5, -118.95, 88.85, 113.35],
            "hurt_rect": [-41.25, -76.94, 81.3, 81.59],
            "air_hurt_rect": [-41.25, -76.94, 81.3, 81.59],
            "move_rect": [-669.82, -83.06, 652.61, 86.92],
            "proximity_rect": [-36.83, -64.92, 68.21, 60.64],
            "ranged_rect": [-267.88, -64.92, 68.21, 60.64],
            "ranged_target_body": "normal",
            "super_armor_frames": list(range(5, 14)),
            "combo_shockwave_thresholds": [15, 20, 25, 30],
            "timer": {"source_id": 7786, "cycle_ticks": 240, "events": [{"tick": 220, "action": "net_pull"}]},
            "reward_by_difficulty": {"expert": 300, "master": 350, "king": 400, "slayer": 450, "beast": 550},
            "drops": [
                {"flag": "w_crt0_2", "source_var": "강확", "item_window_frame": 3, "base_rate": 0.06, "nan_step": 0.01},
                {"flag": "n_1", "source_var": "하네", "item_window_frame": 14, "base_rate": 0.07, "nan_step": 0.01},
                {"flag": "w_crt3_6", "source_var": "마부", "item_window_frame": 30, "base_rate": 0.03, "nan_step": 0.01},
            ],
        },
        "res/scripts/frame_19 PlaceObject3_7782_403; DefineSprite_7772",
        air_anim_key="enemy7782_air",
    )
    reg_air_marker(7782, -4.0, -35.0)
    enemies_index.append({"id": "enemy_7782", "resource": e7782_res, "scene": e7782_scn})

    # ------------------------------------------------------------------
    # 4. ENEMY 7887 — Stage 5 女朋友有男 (Exorcist Mob, root_22)
    # ------------------------------------------------------------------
    e7887_acts = [
        build_action_tres("content/enemies/enemy_7887_actions/idle.tres", "idle", "enemy7887_idle", [1], hold=True, source="DefineSprite_7877 F1"),
        build_action_tres("content/enemies/enemy_7887_actions/move.tres", "move", "enemy7887_move", list(range(1, 9)), source_parent=2, loop=True, source="DefineSprite_7877 F2 -> 7822"),
        build_action_tres("content/enemies/enemy_7887_actions/recover.tres", "recover", "enemy7887_idle", [1], next_action="idle", source="DefineSprite_7877 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_7887_actions/melee.tres", "melee", "enemy7887_melee", list(range(5, 51)),
            source_parent=5, next_action="recover",
            events=[
                {"frame": 22, "kind": "sound", "sound": "enemy_exorcist_swing", "audio_path": SFX["enemy_exorcist_swing"], "parameters": {"source_sound_id": 7824}},
                {"frame": 25, "kind": "sound", "sound": "enemy_heavy_slam", "audio_path": SFX["enemy_heavy_slam"], "offset": 3200.0 / 44100.0, "parameters": {"source_sound_id": 564}},
            ],
            windows=[
                {"from": 21, "until": 23, "kind": "enemy_knockdown", "rects": [[-100.97, -101.64, 119.07, 110.2]], "damage": 2.0, "knockback": 4.0},
                {"from": 25, "until": 27, "kind": "enemy_hit", "rects": [[26.12, -68.9, 96.98, 83.88]], "damage": 1.0, "knockback": 2.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7877 F5..50; super armor F8..19; StartSound 7824 F22, 564 F25",
        ),
        build_action_tres(
            "content/enemies/enemy_7887_actions/ranged.tres", "ranged", "enemy7887_ranged", list(range(59, 111)),
            source_parent=59, next_action="recover",
            windows=[{"from": 83, "until": 87, "kind": "enemy_hit", "rects": [[-130.87, -105.92, 136.93, 118.75]], "damage": 1.0, "knockback": 2.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7877 F59..110",
        ),
        build_action_tres("content/enemies/enemy_7887_actions/hit.tres", "hit", "enemy7887_hit", list(range(51, 57)), source_parent=51, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7877 F51..56"),
        build_action_tres("content/enemies/enemy_7887_actions/frozen.tres", "frozen", "enemy7887_frozen", list(range(1, 8)), source_parent=57, hold=True, hold_at=[1], source="DefineSprite_7877 F57 -> 7827/7826"),
        build_action_tres("content/enemies/enemy_7887_actions/dead.tres", "dead", "enemy7887_dead", list(range(1, 6)), source_parent=58, hold=True, hold_at=[5], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_7877 F58 -> 7828"),
    ]
    e7887_scn = build_enemy_scene("enemy_7887", "res://scripts/combat/enemies/mid/enemy_7887_controller.gd", "enemy7887_idle", e7887_acts[0])
    e7887_res = build_enemy_tres(
        "enemy_7887", "女朋友有男（7887）", 550.0, 3.0, e7887_scn, e7887_acts,
        {
            "source_id": 7887, "source_facing": -1,
            "air_animation": "enemy7887_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy7887_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-30.92, -93.85, 62.19, 89.24],
            "hurt_rect": [-25.69, -81.05, 52.89, 81.2],
            "air_hurt_rect": [-25.69, -81.05, 52.89, 81.2],
            "move_rect": [-421.41, -152.35, 446.88, 176.59],
            "proximity_rect": [-53.58, -82.66, 88.64, 81.2],
            "ranged_rect": [-88.21, -82.66, 106.91, 81.2],
            "super_armor_frames": list(range(8, 20)),
            "reward_by_difficulty": {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 300},
            "drops": [
                {"flag": "w_crt2_6", "source_var": "노움", "item_window_frame": 22, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt3_7", "source_var": "웨데", "item_window_frame": 31, "base_rate": 0.02, "nan_step": 0.01},
            ],
        },
        "res/scripts/frame_22 PlaceObject3_7887; DefineSprite_7877",
        air_anim_key="enemy7887_air",
    )
    reg_air_marker(7887, 3.0, -30.0)
    enemies_index.append({"id": "enemy_7887", "resource": e7887_res, "scene": e7887_scn})

    # ------------------------------------------------------------------
    # 5. ENEMY 7960 — Stage 5 Boss 农夫加德 (root_24)
    # ------------------------------------------------------------------
    e7960_acts = [
        build_action_tres("content/enemies/enemy_7960_actions/idle.tres", "idle", "enemy7960_idle", [1], hold=True, source="DefineSprite_7948 F1"),
        build_action_tres("content/enemies/enemy_7960_actions/move.tres", "move", "enemy7960_move", list(range(1, 9)), source_parent=2, loop=True, source="DefineSprite_7948 F2 -> 7631"),
        build_action_tres("content/enemies/enemy_7960_actions/recover.tres", "recover", "enemy7960_idle", [1], next_action="idle", source="DefineSprite_7948 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_7960_actions/melee1.tres", "melee1", "enemy7960_melee1", list(range(5, 42)),
            source_parent=5, next_action="recover",
            events=[
                {"frame": 14, "kind": "sound", "sound": "enemy_exorcist_swing", "audio_path": SFX["enemy_exorcist_swing"], "parameters": {"source_sound_id": 7824}},
                {"frame": 24, "kind": "sound", "sound": "enemy_heavy_slam", "audio_path": SFX["enemy_heavy_slam"], "offset": 3200.0 / 44100.0, "parameters": {"source_sound_id": 564}},
            ],
            windows=[
                {"from": 20, "until": 23, "kind": "enemy_knockdown", "rects": [[-98.64, -105.97, 129.19, 116.26]], "damage": 5.0, "knockback": 4.0},
                {"from": 24, "until": 26, "kind": "enemy_hit", "rects": [[57.01, -71.45, 105.21, 88.5]], "damage": 3.0, "knockback": 3.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F5..41; StartSound 7824 F14, 564 F24",
        ),
        build_action_tres(
            "content/enemies/enemy_7960_actions/grab_throw.tres", "grab_throw", "enemy7960_grab_throw", list(range(50, 116)),
            source_parent=50, next_action="recover",
            events=[
                {"frame": 82, "kind": "sound", "sound": "enemy7960_throw_a", "audio_path": SFX["enemy7960_throw_a"], "parameters": {"source_sound_id": 7923}},
                {"frame": 83, "kind": "sound", "sound": "enemy7960_throw_b", "audio_path": SFX["enemy7960_throw_b"], "parameters": {"source_sound_id": 7926}},
            ],
            windows=[{"from": 82, "until": 84, "kind": "enemy_knockdown", "rects": [[-240.51, -140.63, 247.67, 147.96]], "damage": 8.0, "knockback": 8.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F50..115; StartSound 7923 F82, 7926 F83",
        ),
        build_action_tres(
            "content/enemies/enemy_7960_actions/frenzy_slam.tres", "frenzy_slam", "enemy7960_frenzy_slam", list(range(116, 175)),
            source_parent=116, next_action="recover",
            events=[{"frame": 156, "kind": "sound", "sound": "enemy_heavy_slam", "audio_path": SFX["enemy_heavy_slam"], "parameters": {"source_sound_id": 564}}],
            windows=[
                {"from": 119, "until": 121, "kind": "enemy_hit", "rects": [[-216.96, -119.27, 200.61, 144.54]], "damage": 3.0, "knockback": 3.0},
                {"from": 127, "until": 129, "kind": "enemy_hit", "rects": [[-216.96, -119.27, 200.61, 144.54]], "damage": 3.0, "knockback": 3.0},
                {"from": 135, "until": 137, "kind": "enemy_hit", "rects": [[-216.96, -119.27, 200.61, 144.54]], "damage": 3.0, "knockback": 3.0},
                {"from": 143, "until": 145, "kind": "enemy_hit", "rects": [[-216.96, -119.27, 200.61, 144.54]], "damage": 3.0, "knockback": 3.0},
                {"from": 156, "until": 158, "kind": "enemy_knockdown", "rects": [[-204.16, -158.37, 242.19, 196.3]], "damage": 5.0, "knockback": 6.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F116..174; super armor; StartSound 564 F156",
        ),
        build_action_tres(
            "content/enemies/enemy_7960_actions/cyclone_cut.tres", "cyclone_cut", "enemy7960_cyclone_cut", list(range(234, 303)),
            source_parent=234, next_action="recover",
            windows=[
                {"from": 247, "until": 286, "kind": "enemy_hit", "rects": [[-164.28, -161.39, 242.19, 196.3]], "damage": 3.0, "knockback": 3.0},
                {"from": 290, "until": 291, "kind": "enemy_knockdown", "rects": [[-164.28, -161.39, 242.19, 196.3]], "damage": 5.0, "knockback": 6.0},
                {"from": 302, "until": 302, "kind": "enemy_knockdown", "rects": [[-240.51, -140.63, 247.67, 147.96]], "damage": 5.0, "knockback": 6.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F234..302; chase speed 3 from F247",
        ),
        build_action_tres(
            "content/enemies/enemy_7960_actions/summon.tres", "summon", "enemy7960_summon", list(range(303, 331)),
            source_parent=303, next_action="recover",
            events=[{"frame": 304, "kind": "sound", "sound": "enemy7960_summon", "audio_path": SFX["enemy7960_summon"], "parameters": {"source_sound_id": 7943}}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F303..330; StartSound 7943 F304; F316 summons Hyunmoo 8045 + 7913",
        ),
        build_action_tres(
            "content/enemies/enemy_7960_actions/melee2.tres", "melee2", "enemy7960_melee2", list(range(331, 356)),
            source_parent=331, next_action="recover",
            windows=[{"from": 336, "until": 339, "kind": "enemy_hit", "rects": [[-114.95, -88.61, 192.57, 99.2]], "damage": 3.0, "knockback": 3.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_7948 F331..355",
        ),
        build_action_tres("content/enemies/enemy_7960_actions/hit.tres", "hit", "enemy7960_hit", list(range(226, 232)), source_parent=226, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_7948 F226..231"),
        build_action_tres("content/enemies/enemy_7960_actions/evade.tres", "evade", "enemy7960_evade", list(range(1, 32)), source_parent=356, next_action="recover", source="DefineSprite_7948 F356 -> 7947"),
        build_action_tres("content/enemies/enemy_7960_actions/frozen.tres", "frozen", "enemy7960_frozen", list(range(1, 8)), source_parent=232, hold=True, hold_at=[1], source="DefineSprite_7948 F232 -> 7941/7940"),
        build_action_tres("content/enemies/enemy_7960_actions/dead.tres", "dead", "enemy7960_dead", list(range(1, 8)), source_parent=233, hold=True, hold_at=[7], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_7948 F233 -> 7942"),
    ]
    e7960_scn = build_enemy_scene("enemy_7960", "res://scripts/combat/enemies/mid/enemy_7960_controller.gd", "enemy7960_idle", e7960_acts[0])
    e7960_res = build_enemy_tres(
        "enemy_7960", "农夫加德（Stage5 Boss · 7960）", 900.0, 4.5, e7960_scn, e7960_acts,
        {
            "source_id": 7960, "source_facing": -1, "is_boss": True,
            "air_animation": "enemy7960_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy7960_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-24.47, -91.1, 62.19, 89.24],
            "hurt_rect": [-22.85, -79.47, 44.04, 81.01],
            "air_hurt_rect": [-22.85, -79.47, 44.04, 81.01],
            "move_rect": [-358.81, -149.59, 380.53, 178.54],
            "proximity_rect": [-58.0, -62.7, 95.67, 46.07],
            "ranged_rect": [-134.07, -69.57, 122.99, 59.81],
            "super_armor_frames": [*range(7, 19), *range(116, 175), *range(238, 304)],
            "combo_shockwave_thresholds": [10, 15, 20, 25, 30],
            "reward_by_difficulty": {"expert": 400, "master": 450, "king": 500, "slayer": 550, "beast": 700},
            "drops": [
                {"flag": "w_crt2_2", "source_var": "강맹", "item_window_frame": 8, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt3_1", "source_var": "용안", "item_window_frame": 23, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt1_9", "source_var": "후아", "item_window_frame": 28, "base_rate": 0.01, "nan_step": 0.005},
            ],
        },
        "res/scripts/frame_24 PlaceObject3_7960_248; DefineSprite_7948",
        air_anim_key="enemy7960_air",
    )
    reg_air_marker(7960, -2.0, -18.0)
    enemies_index.append({"id": "enemy_7960", "resource": e7960_res, "scene": e7960_scn})

    # ------------------------------------------------------------------
    # 6. ENEMY 8045 — Stage 5 玄武 (Black Dog Summon in root_24)
    # ------------------------------------------------------------------
    e8045_acts = [
        build_action_tres("content/enemies/enemy_8045_actions/dormant.tres", "dormant", "enemy8045_dormant", [1], source_parent=1, hold=True, source="DefineSprite_8045 F1"),
        build_action_tres("content/enemies/enemy_8045_actions/idle.tres", "idle", "enemy8045_idle", list(range(1, 11)), source_parent=2, loop=True, source="DefineSprite_8045 F2 -> 7977"),
        build_action_tres("content/enemies/enemy_8045_actions/move.tres", "move", "enemy8045_move", list(range(1, 15)), source_parent=3, loop=True, source="DefineSprite_8045 F3 -> 7981"),
        build_action_tres(
            "content/enemies/enemy_8045_actions/pounce.tres", "pounce", "enemy8045_pounce", list(range(6, 34)),
            source_parent=6, next_action="idle",
            events=[{"frame": 23, "kind": "sound", "sound": "enemy8045_pounce", "audio_path": SFX["enemy8045_pounce"], "parameters": {"source_sound_id": 7982}}],
            windows=[{"from": 27, "until": 33, "kind": "enemy_hit", "rects": [[-55.6, -89.05, 120.81, 113.06]], "damage": 3.0, "knockback": 12.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8045 F6..33; StartSound 7982 F23; leap speed 10 F22..33",
        ),
        build_action_tres(
            "content/enemies/enemy_8045_actions/bite_pin.tres", "bite_pin", "enemy8045_bite_pin", list(range(34, 139)),
            source_parent=34, next_action="idle",
            windows=[{"from": 34, "until": 126, "kind": "enemy_hit", "rects": [[-55.6, -89.05, 120.81, 113.06]], "damage": 2.0, "knockback": 0.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8045 F34..138; pins player X to Hyunmoo X F35..126",
        ),
        build_action_tres("content/enemies/enemy_8045_actions/hit.tres", "hit", "enemy8045_idle", [1], next_action="idle", source="DefineSprite_8045"),
        build_action_tres("content/enemies/enemy_8045_actions/dead.tres", "dead", "enemy8045_dormant", [1], hold=True, events=[{"frame": 1, "kind": "death_settled"}], source="DefineSprite_8045 returns dormant F1"),
    ]
    e8045_scn = build_enemy_scene("enemy_8045", "res://scripts/combat/enemies/mid/enemy_8045_controller.gd", "enemy8045_idle", e8045_acts[1])
    e8045_res = build_enemy_tres(
        "enemy_8045", "玄武（8045）", 150.0, 2.0, e8045_scn, e8045_acts,
        {
            "source_id": 8045, "source_facing": 1, "is_summon_companion": True,
            "gravity_rect": [-40.0, -70.0, 80.0, 70.0],
            "hurt_rect": [-40.0, -70.0, 80.0, 70.0],
            "air_hurt_rect": [-40.0, -70.0, 80.0, 70.0],
            "move_rect": [-2.83, -57.66, 343.57, 64.79],
            "proximity_rect": [-1.4, -84.1, 120.81, 113.06],
            "reward_by_difficulty": {"expert": 0, "master": 0, "king": 0, "slayer": 0, "beast": 0},
        },
        "res/scripts/frame_24 PlaceObject3_8045_2972; DefineSprite_8045",
        air_anim_key=None,
    )
    enemies_index.append({"id": "enemy_8045", "resource": e8045_res, "scene": e8045_scn})

    # ------------------------------------------------------------------
    # 7. ENEMY 8132 — Stage 6 天空士兵 (root_27 & root_29)
    # ------------------------------------------------------------------
    def build_sky_soldier_actions(prefix: str, elite_strike: bool) -> list[str]:
        follow_events = [{"frame": 66, "kind": "sound", "sound": "enemy8132_lance", "audio_path": SFX["enemy8132_lance"], "offset": 3400.0 / 44100.0, "parameters": {"source_sound_id": 8108}}]
        if elite_strike:
            follow_events.append({"frame": 66, "kind": "sound", "sound": "enemy8160_elite_strike", "audio_path": SFX["enemy8160_elite_strike"], "parameters": {"source_sound_id": 8309}})
        return [
            build_action_tres(f"content/enemies/{prefix}_actions/idle.tres", "idle", "enemy8132_idle", [1], hold=True, source="DefineSprite_8130 F1"),
            build_action_tres(
                f"content/enemies/{prefix}_actions/move.tres", "move", "enemy8132_move", list(range(1, 19)),
                source_parent=2, loop=True,
                events=[{"frame": 3, "kind": "sound", "sound": "enemy8132_step", "audio_path": SFX["enemy8132_step"], "offset": 3100.0 / 44100.0, "parameters": {"source_sound_id": 8104}}],
                source="DefineSprite_8130 F2 -> 8105; StartSound 8104 F3",
            ),
            build_action_tres(f"content/enemies/{prefix}_actions/recover.tres", "recover", "enemy8132_idle", [1], next_action="idle", source="DefineSprite_8130 F4 -> F1"),
            build_action_tres(
                f"content/enemies/{prefix}_actions/melee.tres", "melee", "enemy8132_melee", list(range(5, 41)),
                source_parent=5, next_action="recover",
                events=[{"frame": 7, "kind": "sound", "sound": "enemy8132_lance", "audio_path": SFX["enemy8132_lance"], "offset": 4300.0 / 44100.0, "parameters": {"source_sound_id": 8108}}],
                windows=[
                    {"from": 21, "until": 22, "kind": "enemy_hit", "rects": [[-61.9, -137.3, 120.3, 103.5]], "damage": 3.0, "knockback": 7.0},
                    {"from": 23, "until": 24, "kind": "enemy_hit", "rects": [[-78.7, -117.75, 124.6, 139.55]], "damage": 3.0, "knockback": 7.0},
                ],
                extra={"parent_from_source_frame": True},
                source="DefineSprite_8130 F5..40; super armor F5..17; StartSound 8108 F7",
            ),
            build_action_tres(
                f"content/enemies/{prefix}_actions/ranged_dash.tres", "ranged_dash", "enemy8132_ranged_dash", list(range(41, 66)),
                source_parent=41, next_action="follow_thrust",
                windows=[{"from": 53, "until": 59, "kind": "enemy_hit", "rects": [[-118.74, -82.27, 109.5, 46.25]], "damage": 3.0, "knockback": 10.0}],
                extra={"parent_from_source_frame": True},
                source="DefineSprite_8130 F41..65; super armor F42..52; dash speed 17 F53..60",
            ),
            build_action_tres(
                f"content/enemies/{prefix}_actions/follow_thrust.tres", "follow_thrust", "enemy8132_follow_thrust", list(range(66, 101)),
                source_parent=66, next_action="recover",
                events=follow_events,
                windows=[
                    {"from": 73, "until": 76, "kind": "enemy_hit", "rects": [[-96.79, -77.57, 109.5, 46.25]], "damage": 3.0, "knockback": 10.0},
                    {"from": 85, "until": 85, "kind": "enemy_hit", "rects": [[-96.79, -77.57, 109.5, 46.25]], "damage": 3.0, "knockback": 10.0},
                ],
                extra={"parent_from_source_frame": True},
                source="DefineSprite_8130 F66..100; StartSound 8108 F66; dash speed 17 F73..85",
            ),
            build_action_tres(f"content/enemies/{prefix}_actions/hit.tres", "hit", "enemy8132_hit", list(range(101, 106)), source_parent=101, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_8130 F101..105"),
            build_action_tres(
                f"content/enemies/{prefix}_actions/evade.tres", "evade", "enemy8132_evade", list(range(1, 41)),
                source_parent=108, next_action="recover",
                events=[{"frame": 3, "kind": "sound", "sound": "enemy8132_step", "audio_path": SFX["enemy8132_step"], "offset": 3100.0 / 44100.0, "parameters": {"source_sound_id": 8104}}],
                source="DefineSprite_8130 F108 -> 8129 -> 8105; StartSound 8104 F3",
            ),
            build_action_tres(f"content/enemies/{prefix}_actions/frozen.tres", "frozen", "enemy8132_frozen", list(range(1, 8)), source_parent=106, hold=True, hold_at=[1], source="DefineSprite_8130 F106 -> 8127/8126"),
            build_action_tres(f"content/enemies/{prefix}_actions/dead.tres", "dead", "enemy8132_dead", list(range(1, 5)), source_parent=107, hold=True, hold_at=[4], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_8130 F107 -> 8128"),
        ]

    e8132_acts = build_sky_soldier_actions("enemy_8132", False)
    e8132_scn = build_enemy_scene("enemy_8132", "res://scripts/combat/enemies/mid/enemy_8132_controller.gd", "enemy8132_idle", e8132_acts[0])
    e8132_res = build_enemy_tres(
        "enemy_8132", "驱逐者 天空士兵（8132）", 500.0, 3.0, e8132_scn, e8132_acts,
        {
            "source_id": 8132, "source_facing": -1,
            "air_animation": "enemy8132_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy8132_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-28.52, -95.35, 62.19, 89.24],
            "hurt_rect": [-27.29, -95.65, 56.66, 99.38],
            "air_hurt_rect": [-27.29, -95.65, 56.66, 99.38],
            "move_rect": [-626.5, -176.27, 637.99, 200.24],
            "proximity_rect": [-65.35, -93.95, 65.8, 79.7],
            "ranged_rect": [-249.4, -94.95, 65.8, 79.7],
            "super_armor_frames": [*range(5, 18), *range(42, 53)],
            "reward_by_difficulty": {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 300},
            "drops": [{"flag": "w_crt1_6", "source_var": "미트", "item_window_frame": 21, "base_rate": 0.02, "nan_step": 0.01}],
        },
        "res/scripts/frame_27 & frame_29 PlaceObject3_8132; DefineSprite_8130",
        air_anim_key="enemy8132_air",
    )
    reg_air_marker(8132, 1.0, -45.0)
    enemies_index.append({"id": "enemy_8132", "resource": e8132_res, "scene": e8132_scn})

    # ------------------------------------------------------------------
    # 8. ENEMY 8160 — Stage 6 精英驱逐者 (적5 in root_29)
    # ------------------------------------------------------------------
    e8160_acts = build_sky_soldier_actions("enemy_8160", True)
    e8160_scn = build_enemy_scene("enemy_8160", "res://scripts/combat/enemies/mid/enemy_8160_controller.gd", "enemy8132_idle", e8160_acts[0])
    e8160_res = build_enemy_tres(
        "enemy_8160", "精英驱逐者（8160）", 800.0, 1.8, e8160_scn, e8160_acts,
        {
            "source_id": 8160, "source_facing": -1, "is_elite": True,
            "air_animation": "enemy8132_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy8132_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-28.52, -95.35, 62.19, 89.24],
            "hurt_rect": [-27.29, -95.65, 56.66, 99.38],
            "air_hurt_rect": [-27.29, -95.65, 56.66, 99.38],
            "move_rect": [-626.5, -176.27, 637.99, 200.24],
            "proximity_rect": [-65.35, -93.95, 65.8, 79.7],
            "ranged_rect": [-249.4, -94.95, 65.8, 79.7],
            "super_armor_frames": [*range(5, 18), *range(42, 53)],
            "timer": {"source_id": 8161, "cycle_ticks": 115, "events": [{"tick": 115, "action": "melee"}]},
            "reward_by_difficulty": {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 330},
            "drops": [
                {"flag": "w_crt1_3", "source_var": "알피", "item_window_frame": 7, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt3_5", "source_var": "울티", "item_window_frame": 26, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "b_5", "source_var": "창공", "item_window_frame": 37, "base_rate": 0.02, "nan_step": 0.01},
            ],
        },
        "res/scripts/frame_29 PlaceObject3_8160_43; shares inner DefineSprite_8130",
        air_anim_key="enemy8132_air",
    )
    reg_air_marker(8160, 1.0, -45.0)
    enemies_index.append({"id": "enemy_8160", "resource": e8160_res, "scene": e8160_scn})

    # ------------------------------------------------------------------
    # 9. ENEMY 8243 — Stage 6 Boss 天空守护者 利维登斯 (root_31)
    # ------------------------------------------------------------------
    e8243_acts = [
        build_action_tres("content/enemies/enemy_8243_actions/idle.tres", "idle", "enemy8243_idle", [1], hold=True, source="DefineSprite_8231 F1"),
        build_action_tres("content/enemies/enemy_8243_actions/move.tres", "move", "enemy8243_move", list(range(1, 11)), source_parent=2, loop=True, source="DefineSprite_8231 F2 -> 8189"),
        build_action_tres("content/enemies/enemy_8243_actions/recover.tres", "recover", "enemy8243_idle", [1], next_action="idle", source="DefineSprite_8231 F4 -> F1"),
        build_action_tres(
            "content/enemies/enemy_8243_actions/melee.tres", "melee", "enemy8243_melee", list(range(5, 36)),
            source_parent=5, next_action="recover",
            windows=[
                {"from": 12, "until": 12, "kind": "enemy_knockdown", "rects": [[-138.38, -114.09, 106.18, 121.22]], "damage": 4.0, "knockback": 4.0},
                {"from": 13, "until": 15, "kind": "enemy_knockdown", "rects": [[-136.56, -143.36, 173.52, 148.16]], "damage": 4.0, "knockback": 4.0},
                {"from": 24, "until": 26, "kind": "enemy_knockdown", "rects": [[-136.56, -143.36, 173.52, 148.16]], "damage": 4.0, "knockback": 4.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8231 F5..35",
        ),
        build_action_tres(
            "content/enemies/enemy_8243_actions/guard.tres", "guard", "enemy8243_guard", list(range(36, 101)),
            source_parent=36, next_action="recover",
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8231 F36..100; super armor guard -> hit counters into F101",
        ),
        build_action_tres(
            "content/enemies/enemy_8243_actions/counter.tres", "counter", "enemy8243_counter", list(range(101, 197)),
            source_parent=101, next_action="recover",
            events=[{"frame": 171, "kind": "sound", "sound": "enemy8243_slash", "audio_path": SFX["enemy8243_slash"], "parameters": {"source_sound_id": 8217}}],
            windows=[
                {"from": 103, "until": 108, "kind": "enemy_hit", "rects": [[-165.56, -91.8, 146.81, 95.71]], "damage": 4.0, "knockback": 1.0},
                {"from": 119, "until": 122, "kind": "enemy_knockdown", "rects": [[-136.56, -143.36, 173.52, 148.16]], "damage": 4.0, "knockback": 3.0},
                {"from": 131, "until": 133, "kind": "enemy_knockdown", "rects": [[-136.56, -143.36, 173.52, 148.16]], "damage": 4.0, "knockback": 3.0},
                {"from": 145, "until": 146, "kind": "enemy_hit", "rects": [[-132.97, -102.26, 156.5, 100.46]], "damage": 4.0, "knockback": 1.0},
                {"from": 153, "until": 155, "kind": "enemy_hit", "rects": [[-141.8, -149.47, 162.75, 172.95]], "damage": 4.0, "knockback": 1.0},
                {"from": 156, "until": 157, "kind": "enemy_knockdown", "rects": [[-156.21, -125.55, 170.96, 137.7]], "damage": 4.0, "knockback": 4.0},
                {"from": 171, "until": 172, "kind": "enemy_knockdown", "rects": [[-140.41, -107.34, 160.67, 108.66]], "damage": 4.0, "knockback": 4.0},
                {"from": 182, "until": 186, "kind": "enemy_hit", "rects": [[-182.72, -107.98, 187.44, 112.88]], "damage": 4.0, "knockback": 1.0},
                {"from": 187, "until": 189, "kind": "enemy_knockdown", "rects": [[-212.51, -101.77, 218.39, 100.46]], "damage": 4.0, "knockback": 6.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8231 F101..196; StartSound 8217 F171; pull-in 8200 F103..108",
        ),
        build_action_tres(
            "content/enemies/enemy_8243_actions/ranged_dash.tres", "ranged_dash", "enemy8243_ranged_dash", list(range(197, 223)),
            source_parent=197, next_action="counter",
            windows=[
                {"from": 197, "until": 200, "kind": "enemy_hit", "rects": [[-98.67, -107.5, 187.44, 112.88]], "damage": 4.0, "knockback": 1.0},
                {"from": 206, "until": 209, "kind": "enemy_hit", "rects": [[-98.67, -107.5, 187.44, 112.88]], "damage": 4.0, "knockback": 1.0},
                {"from": 214, "until": 216, "kind": "enemy_knockdown", "rects": [[-104.6, -136.37, 173.52, 148.16]], "damage": 4.0, "knockback": 4.0},
            ],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8231 F197..222; dash speed 8 F197..210; chains into F113",
        ),
        build_action_tres(
            "content/enemies/enemy_8243_actions/timer_special.tres", "timer_special", "enemy8243_timer_special", list(range(223, 239)),
            source_parent=223, next_action="recover",
            events=[{"frame": 230, "kind": "sound", "sound": "enemy8160_elite_strike", "audio_path": SFX["enemy8160_elite_strike"], "parameters": {"source_sound_id": 8309}}],
            windows=[{"from": 230, "until": 237, "kind": "enemy_knockdown", "rects": [[-169.14, -97.98, 341.9, 99.86]], "damage": 4.0, "knockback": 8.0}],
            extra={"parent_from_source_frame": True},
            source="DefineSprite_8231 F223..238; timer 8245 tick 300; wave slash 8227",
        ),
        build_action_tres("content/enemies/enemy_8243_actions/hit.tres", "hit", "enemy8243_hit", list(range(239, 244)), source_parent=239, next_action="recover", extra={"parent_from_source_frame": True}, source="DefineSprite_8231 F239..243"),
        build_action_tres("content/enemies/enemy_8243_actions/frozen.tres", "frozen", "enemy8243_frozen", list(range(1, 8)), source_parent=244, hold=True, hold_at=[1], source="DefineSprite_8231 F244 -> 8229/8228"),
        build_action_tres("content/enemies/enemy_8243_actions/dead.tres", "dead", "enemy8243_dead", list(range(1, 5)), source_parent=245, hold=True, hold_at=[4], events=[{"frame": 3, "kind": "death_settled"}], source="DefineSprite_8231 F245 -> 8230"),
    ]
    e8243_scn = build_enemy_scene("enemy_8243", "res://scripts/combat/enemies/mid/enemy_8243_controller.gd", "enemy8243_idle", e8243_acts[0])
    e8243_res = build_enemy_tres(
        "enemy_8243", "天空守护者 利维登斯（Stage6 Boss · 8243）", 1100.0, 5.0, e8243_scn, e8243_acts,
        {
            "source_id": 8243, "source_facing": -1, "is_boss": True,
            "air_animation": "enemy8243_air", "air_hit_animation": "enemy7437_air_hit_marker", "frozen_animation": "enemy8243_frozen",
            "freeze_duration": 145, "airborne_drift_per_tick": 0.8,
            "gravity_rect": [-27.07, -93.5, 62.19, 89.24],
            "hurt_rect": [-27.14, -87.66, 64.13, 86.29],
            "air_hurt_rect": [-27.14, -87.66, 64.13, 86.29],
            "move_rect": [-670.58, -150.63, 681.34, 172.44],
            "proximity_rect": [-36.76, -72.82, 74.47, 61.04],
            "mid_rect": [-121.28, -72.82, 89.49, 61.04],
            "ranged_rect": [-245.32, -72.82, 74.47, 61.04],
            "super_armor_frames": list(range(36, 100)),
            "combo_shockwave_thresholds": [10, 15, 20, 25, 30],
            "timer": {"source_id": 8245, "cycle_ticks": 355, "events": [{"tick": 300, "action": "timer_special"}]},
            "reward_by_difficulty": {"expert": 600, "master": 650, "king": 700, "slayer": 750, "beast": 850},
            "drops": [
                {"flag": "w_crt1_2", "source_var": "리벤", "item_window_frame": 6, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt3_2", "source_var": "아토", "item_window_frame": 24, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt2_8", "source_var": "슬레", "item_window_frame": 33, "base_rate": 0.01, "nan_step": 0.005},
            ],
        },
        "res/scripts/frame_31 PlaceObject3_8243_145; DefineSprite_8231",
        air_anim_key="enemy8243_air",
    )
    reg_air_marker(8243, -5.0, -30.0)
    enemies_index.append({"id": "enemy_8243", "resource": e8243_res, "scene": e8243_scn})

    return enemies_index, air_markers


def build_effect_scenes() -> dict[str, str]:
    specs = [
        ("flying_sword_7600", "flying_sword_7600", "fx_7600", 51, True, True),
        ("hazard_zone_7616", "hazard_7616", "fx_7616", 10, False, True),
        ("hyunmoo_zone_7913", "hyunmoo_7913", "fx_7913", 10, False, True),
        ("hidden_door_8159", "hidden_door_8159", "prop_8159", 2, False, True),
        ("guardian_aura_8233", "aura_8233", "enemy8243_aura", 8, False, False),
    ]
    out: dict[str, str] = {}
    for file_key, gid, anim_key, frames, start_active, hold_last in specs:
        rel_path = f"scenes/effects/stages_mid/{file_key}.tscn"
        anim_res = ANIMS[anim_key]["animation_tres"]
        content = (
            '[gd_scene format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/combat/enemies/mid/stage_gimmick_node.gd" id="1_gim"]\n'
            '[ext_resource type="Script" path="res://scripts/combat/source_sprite.gd" id="2_vis"]\n'
            f'[ext_resource type="Resource" path="{anim_res}" id="3_anim"]\n\n'
            f'[node name="{file_key}" type="Node2D"]\n'
            'script = ExtResource("1_gim")\n'
            f'gimmick_id = "{gid}"\n'
            f"total_frames = {frames}\n"
            f'start_active = {"true" if start_active else "false"}\n'
            f'hold_last_frame = {"true" if hold_last else "false"}\n\n'
            '[node name="Visual" type="Node2D" parent="."]\n'
            'script = ExtResource("2_vis")\n'
            'source_animation = ExtResource("3_anim")\n'
        )
        write_text(rel_path, content)
        out[file_key] = "res://" + rel_path
    return out


def build_battle_stage(
    stage_id: str,
    title: str,
    root_frame: int,
    map_key: str,
    map_source_pos: tuple[float, float],
    map_depth: int,
    ground_depth: int,
    player_pos: tuple[float, float],
    player_depth: int,
    music_alias: str,
    player_hp: float,
    player_mp: float,
    next_stage: str,
    reward_by_diff: dict[str, int],
    hurt_obs: list[float],
    kd_obs: list[float],
    enemies: list[dict],
    extra: dict,
    props: list[dict] | None = None,
    gimmicks: list[dict] | None = None,
    source_note: str = "",
) -> dict:
    # 1. Stage .tres
    rules_rel = f"content/stages/{stage_id}.tres"
    bgm_path = BGM[music_alias]
    full_extra = dict(extra)
    full_extra["enemy_types"] = [e["id"] for e in enemies]
    full_extra["enemy_hps"] = [float(e["hp"]) for e in enemies]
    full_extra["enemy_move_speeds"] = [float(e["speed"]) for e in enemies]
    full_extra["knockdown_hurt_observers"] = [float(x) for x in kd_obs]
    full_extra["reward_by_difficulty"] = reward_by_diff
    full_extra["source_depths"] = {
        "enemies": [int(e["depth"]) for e in enemies],
        "ground": int(ground_depth),
        "hp": int(ground_depth) + 10,
        "hud": 2832,
        "mp": int(ground_depth) + 8,
        "player": int(player_depth),
        "skills": 595,
        "sniper": 2734,
        "y": int(ground_depth) + 15,
    }
    full_extra["source_map_key"] = map_key
    full_extra["source_map_id"] = int(TEX[map_key]["source_sprite_id"])

    extra_lines = [f'{json.dumps(k, ensure_ascii=False)}: {gd_val(v)}' for k, v in sorted(full_extra.items())]
    extra_lines.append('"music_stream": ExtResource("2_bgm")')

    rules_txt = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/stage_definition.gd" id="1_sd"]\n'
        f'[ext_resource type="AudioStream" path="{bgm_path}" id="2_bgm"]\n\n'
        '[resource]\n'
        'script = ExtResource("1_sd")\n'
        f'identifier = {gd_val(stage_id)}\n'
        f'title = {gd_val(title)}\n'
        f'source_root_frame = {root_frame}\n'
        f'enemy_type = {gd_val(enemies[0]["id"])}\n'
        f'enemy_hp = {gd_val(float(enemies[0]["hp"]))}\n'
        f'player_max_hp = {gd_val(float(player_hp))}\n'
        f'player_max_mp = {gd_val(float(player_mp))}\n'
        f'next_stage = {gd_val(next_stage)}\n'
        f'music = {gd_val(music_alias)}\n'
        f'reward = {int(reward_by_diff["expert"])}\n'
        f'player_hurt_observers = PackedFloat32Array({", ".join(gd_val(float(x)) for x in hurt_obs)})\n'
        'extra = {\n' + ",\n".join(extra_lines) + '\n}\n'
        f'source = {gd_val(source_note)}\n'
    )
    write_text(rules_rel, rules_txt)

    # 2. Stage .tscn
    scene_rel = f"scenes/stages/{stage_id}.tscn"
    map_info = TEX[map_key]
    map_pos_x = round(map_source_pos[0] - map_info["pivot"][0], 3)
    map_pos_y = round(map_source_pos[1] - map_info["pivot"][1], 3)

    exts: list[tuple[str, str, str]] = [
        ("Script", "res://scripts/content/stage_layout.gd", "1_layout"),
        ("Resource", "res://" + rules_rel, "2_rules"),
        ("Texture2D", map_info["path"], "3_map"),
        ("Texture2D", "res://assets/ui/training_ground.png", "4_ground"),
        ("PackedScene", "res://scenes/actors/combatant.tscn", "5_player"),
        ("PackedScene", "res://scenes/ui/source_hud.tscn", "6_hud"),
    ]
    next_id = 7
    enemy_scene_ext: dict[str, str] = {}
    for e in enemies:
        scn = f'res://scenes/actors/{e["id"]}.tscn'
        if scn not in enemy_scene_ext:
            eid = f"{next_id}_en"
            next_id += 1
            enemy_scene_ext[scn] = eid
            exts.append(("PackedScene", scn, eid))

    prop_tex_ext: dict[str, str] = {}
    for pr in (props or []):
        tpath = TEX[pr["tex_key"]]["path"]
        if tpath not in prop_tex_ext:
            eid = f"{next_id}_pr"
            next_id += 1
            prop_tex_ext[tpath] = eid
            exts.append(("Texture2D", tpath, eid))

    gim_scene_ext: dict[str, str] = {}
    for gm in (gimmicks or []):
        gpath = gm["scene"]
        if gpath not in gim_scene_ext:
            eid = f"{next_id}_gm"
            next_id += 1
            gim_scene_ext[gpath] = eid
            exts.append(("PackedScene", gpath, eid))

    lines = ['[gd_scene format=3]', ""]
    for typ, path, eid in exts:
        lines.append(f'[ext_resource type="{typ}" path="{path}" id="{eid}"]')
    lines.append("")
    lines.append('[sub_resource type="RectangleShape2D" id="Rect_floor"]')
    lines.append("size = Vector2(761.05, 39)")
    lines.append("")
    lines.append(f'[node name="{stage_id}" type="Node2D"]')
    lines.append('script = ExtResource("1_layout")')
    lines.append('rules = ExtResource("2_rules")')
    lines.append("metadata/act04_crt2_hud = true")
    lines.append("metadata/act05_crt3_hud = true")
    lines.append("metadata/act06_crt4_hud = true")
    lines.append("metadata/act07_crt5_hud = true")
    lines.append("")
    lines.append('[node name="Map" type="Sprite2D" parent="."]')
    lines.append(f"z_index = {map_depth}")
    lines.append(f"position = Vector2({map_pos_x}, {map_pos_y})")
    lines.append('texture = ExtResource("3_map")')
    lines.append("centered = false")
    lines.append("")
    lines.append('[node name="SourceGround" type="Sprite2D" parent="."]')
    lines.append(f"z_index = {ground_depth}")
    lines.append("position = Vector2(-74.65, 359.65)")
    lines.append('texture = ExtResource("4_ground")')
    lines.append("centered = false")
    lines.append("")

    # Props (graffiti 7684, farm grass 1441, etc.)
    if props:
        lines.append('[node name="Props" type="Node2D" parent="."]')
        lines.append("")
        for idx, pr in enumerate(props):
            ti = TEX[pr["tex_key"]]
            eid = prop_tex_ext[ti["path"]]
            sx, sy = pr.get("scale", (1.0, 1.0))
            px, py = pr["pos"]
            lines.append(f'[node name="{pr.get("name", f"Prop{idx}")}" type="Node2D" parent="Props"]')
            lines.append(f'z_index = {int(pr["depth"])}')
            lines.append(f"position = Vector2({px}, {py})")
            if (sx, sy) != (1.0, 1.0):
                lines.append(f"scale = Vector2({sx}, {sy})")
            if pr.get("rotation", 0.0):
                lines.append(f'rotation = {gd_val(float(pr["rotation"]))}')
            if pr.get("modulate"):
                r, g, b, a = pr["modulate"]
                lines.append(f"modulate = Color({r}, {g}, {b}, {a})")
            lines.append("")
            lines.append(f'[node name="Sprite" type="Sprite2D" parent="Props/{pr.get("name", f"Prop{idx}")}"]')
            lines.append(f'position = Vector2({round(-ti["pivot"][0], 3)}, {round(-ti["pivot"][1], 3)})')
            lines.append(f'texture = ExtResource("{eid}")')
            lines.append("centered = false")
            lines.append("")

    # Gimmicks / Hazards
    if gimmicks:
        lines.append('[node name="Gimmicks" type="Node2D" parent="."]')
        lines.append("")
        for gm in gimmicks:
            eid = gim_scene_ext[gm["scene"]]
            px, py = gm["pos"]
            sx, sy = gm.get("scale", (1.0, 1.0))
            lines.append(f'[node name="{gm["name"]}" parent="Gimmicks" instance=ExtResource("{eid}")]')
            lines.append(f'z_index = {int(gm["depth"])}')
            lines.append(f"position = Vector2({px}, {py})")
            if (sx, sy) != (1.0, 1.0):
                lines.append(f"scale = Vector2({sx}, {sy})")
            if gm.get("modulate"):
                r, g, b, a = gm["modulate"]
                lines.append(f"modulate = Color({r}, {g}, {b}, {a})")
            if not gm.get("visible", True):
                lines.append("visible = false")
            lines.append("")

    lines.append('[node name="Bounds" type="Node2D" parent="."]')
    lines.append("")
    lines.append('[node name="Left" type="Marker2D" parent="Bounds"]')
    lines.append("")
    lines.append('[node name="Right" type="Marker2D" parent="Bounds"]')
    lines.append("position = Vector2(550, 0)")
    lines.append("")
    lines.append('[node name="Floor" type="Area2D" parent="."]')
    lines.append("position = Vector2(0, 360.15)")
    lines.append("monitoring = false")
    lines.append("")
    lines.append('[node name="Collision" type="CollisionShape2D" parent="Floor"]')
    lines.append("position = Vector2(305.875, 19)")
    lines.append('shape = SubResource("Rect_floor")')
    lines.append("")
    lines.append('[node name="PlayerSpawn" type="Marker2D" parent="."]')
    lines.append(f"z_index = {player_depth}")
    lines.append(f"position = Vector2({player_pos[0]}, {player_pos[1]})")
    lines.append("scale = Vector2(0.6369171, 0.65245056)")
    lines.append("")
    lines.append('[node name="Actor" parent="PlayerSpawn" instance=ExtResource("5_player")]')
    lines.append("")
    lines.append('[node name="EnemySpawns" type="Node2D" parent="."]')
    lines.append("")
    for idx, e in enumerate(enemies):
        scn = f'res://scenes/actors/{e["id"]}.tscn'
        eid = enemy_scene_ext[scn]
        ex, ey = e["pos"]
        esx, esy = e.get("scale", (1.0, 1.0))
        lines.append(f'[node name="Enemy{idx}" type="Marker2D" parent="EnemySpawns"]')
        lines.append(f'z_index = {int(e["depth"])}')
        lines.append(f"position = Vector2({ex}, {ey})")
        if (esx, esy) != (1.0, 1.0):
            lines.append(f"scale = Vector2({esx}, {esy})")
        lines.append(f'metadata/enemy_type = {gd_val(e["id"])}')
        lines.append(f'metadata/enemy_hp = {gd_val(float(e["hp"]))}')
        lines.append("")
        lines.append(f'[node name="Actor" parent="EnemySpawns/Enemy{idx}" instance=ExtResource("{eid}")]')
        lines.append("")

    lines.append('[node name="HUD" parent="." instance=ExtResource("6_hud")]')
    lines.append("z_index = 595")
    lines.append("")

    write_text(scene_rel, "\n".join(lines))
    return {"id": stage_id, "rules": "res://" + rules_rel, "scene": "res://" + scene_rel}


def build_clear_stage(
    stage_id: str,
    clear_title: str,
    root_frame: int,
    reward_note: str,
    retry_stage: str,
    continue_stage: str,
    badges: list[tuple[str, tuple[float, float], tuple[float, float]]],
    *,
    hp_bonus: int = 0,
    mp_bonus: int = 0,
    speed_bonus: float = 0.0,
    unlock_companion: str = "",
    asura_upgrade: bool = False,
    reset_asura_on_retry: bool = False,
    source_note: str = "",
) -> dict:
    rules_rel = f"content/stages/{stage_id}.tres"
    extra = {
        "clear_screen": True,
        "intermission_id": f"intermission_{root_frame}",
        "stage_clear_title": clear_title,
        "reward_note": reward_note,
        "retry_stage": retry_stage,
        "continue_stage": continue_stage,
        "reward_hp_bonus": hp_bonus,
        "reward_mp_bonus": mp_bonus,
        "reward_speed_bonus": speed_bonus,
        "unlock_companion_id": unlock_companion,
        "asura_weapon_upgrade": asura_upgrade,
        "reset_asura_skill_on_retry": reset_asura_on_retry,
    }
    rules_txt = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/stage_definition.gd" id="1_sd"]\n\n'
        '[resource]\n'
        'script = ExtResource("1_sd")\n'
        f'identifier = {gd_val(stage_id)}\n'
        f'title = {gd_val(clear_title)}\n'
        f'source_root_frame = {root_frame}\n'
        'enemy_type = "enemy_7497"\n'
        'enemy_hp = 0.0\n'
        f'next_stage = {gd_val(continue_stage)}\n'
        'music = "title"\n'
        'reward = 0\n'
        'player_hurt_observers = PackedFloat32Array()\n'
        f'extra = {gd_val(extra)}\n'
        f'source = {gd_val(source_note)}\n'
    )
    write_text(rules_rel, rules_txt)

    scene_rel = f"scenes/stages/{stage_id}.tscn"
    exts: list[tuple[str, str, str]] = [
        ("Script", "res://scripts/combat/enemies/mid/stage_clear_screen.gd", "1_clr"),
        ("Resource", "res://" + rules_rel, "2_rules"),
    ]
    badge_exts = []
    for i, (tk, _, _) in enumerate(badges):
        eid = f"{i + 3}_icon"
        badge_exts.append(eid)
        exts.append(("Texture2D", TEX[tk]["path"], eid))

    lines = ['[gd_scene format=3]', ""]
    for typ, path, eid in exts:
        lines.append(f'[ext_resource type="{typ}" path="{path}" id="{eid}"]')
    lines.append("")
    lines.append(f'[node name="{stage_id}" type="Node2D"]')
    lines.append('script = ExtResource("1_clr")')
    lines.append('rules = ExtResource("2_rules")')
    lines.append(f'stage_clear_title = {gd_val(clear_title)}')
    lines.append(f'reward_note = {gd_val(reward_note)}')
    lines.append(f'retry_stage = {gd_val(retry_stage)}')
    lines.append(f'continue_stage = {gd_val(continue_stage)}')
    lines.append(f'reset_asura_skill_on_retry = {"true" if reset_asura_on_retry else "false"}')
    lines.append(f'unlock_companion_id = {gd_val(unlock_companion)}')
    lines.append(f'reward_hp_bonus = {hp_bonus}')
    lines.append(f'reward_mp_bonus = {mp_bonus}')
    lines.append(f'reward_speed_bonus = {gd_val(float(speed_bonus))}')
    lines.append(f'asura_weapon_upgrade = {"true" if asura_upgrade else "false"}')
    lines.append("")
    lines.append('[node name="Background" type="ColorRect" parent="."]')
    lines.append("offset_right = 550.0")
    lines.append("offset_bottom = 400.0")
    lines.append("color = Color(0.11, 0.13, 0.19, 1)")
    lines.append("")
    lines.append('[node name="Panel" type="ColorRect" parent="."]')
    lines.append("offset_left = 40.0")
    lines.append("offset_top = 60.0")
    lines.append("offset_right = 510.0")
    lines.append("offset_bottom = 350.0")
    lines.append("color = Color(0.92, 0.92, 0.95, 0.95)")
    lines.append("")
    for i, ((tk, pos, scl), eid) in enumerate(zip(badges, badge_exts)):
        lines.append(f'[node name="Badge{i}" type="Sprite2D" parent="."]')
        lines.append(f"position = Vector2({pos[0]}, {pos[1]})")
        lines.append(f"scale = Vector2({scl[0]}, {scl[1]})")
        lines.append(f'texture = ExtResource("{eid}")')
        lines.append("")
    lines.append('[node name="Canvas" type="Control" parent="."]')
    lines.append("offset_right = 550.0")
    lines.append("offset_bottom = 400.0")
    lines.append("")
    lines.append('[node name="TitleLabel" type="Label" parent="Canvas"]')
    lines.append("offset_left = 140.0")
    lines.append("offset_top = 14.0")
    lines.append("offset_right = 420.0")
    lines.append("offset_bottom = 52.0")
    lines.append("theme_override_colors/font_color = Color(1, 0.96, 0.85, 1)")
    lines.append("theme_override_font_sizes/font_size = 24")
    lines.append(f'text = {gd_val(clear_title)}')
    lines.append("horizontal_alignment = 1")
    lines.append("")
    lines.append('[node name="ClearTimeLabel" type="Label" parent="Canvas"]')
    lines.append("offset_left = 150.0")
    lines.append("offset_top = 86.0")
    lines.append("offset_right = 340.0")
    lines.append("offset_bottom = 118.0")
    lines.append("theme_override_colors/font_color = Color(0.12, 0.14, 0.2, 1)")
    lines.append("theme_override_font_sizes/font_size = 18")
    lines.append('text = "00分 00秒 00"')
    lines.append("")
    lines.append('[node name="RewardNoteLabel" type="Label" parent="Canvas"]')
    lines.append("offset_left = 70.0")
    lines.append("offset_top = 156.0")
    lines.append("offset_right = 330.0")
    lines.append("offset_bottom = 228.0")
    lines.append("theme_override_colors/font_color = Color(0.1, 0.12, 0.18, 1)")
    lines.append("theme_override_font_sizes/font_size = 16")
    lines.append(f'text = {gd_val(reward_note)}')
    lines.append("")
    lines.append('[node name="RetryButton" type="Button" parent="Canvas"]')
    lines.append("offset_left = 130.0")
    lines.append("offset_top = 250.0")
    lines.append("offset_right = 240.0")
    lines.append("offset_bottom = 282.0")
    lines.append('text = "◀ 重新挑战"')
    lines.append("")
    lines.append('[node name="WarehouseButton" type="Button" parent="Canvas"]')
    lines.append("offset_left = 260.0")
    lines.append("offset_top = 250.0")
    lines.append("offset_right = 370.0")
    lines.append("offset_bottom = 282.0")
    lines.append('text = "查看仓库"')
    lines.append("")
    lines.append('[node name="ContinueButton" type="Button" parent="Canvas"]')
    lines.append("offset_left = 180.0")
    lines.append("offset_top = 296.0")
    lines.append("offset_right = 360.0")
    lines.append("offset_bottom = 332.0")
    lines.append('text = "进入下一关 (Space)"')
    lines.append("")

    write_text(scene_rel, "\n".join(lines))
    return {"id": stage_id, "rules": "res://" + rules_rel, "scene": "res://" + scene_rel}


def make_dialogue(
    sprite_id: int,
    entry_frame: int,
    space_target: int,
    finish: str,
    next_stage: str,
    frames: list[tuple[int, int, str, int, str]],
    *,
    requires_item_frame: bool = False,
    choice_frame: dict | None = None,
) -> dict:
    d = {
        "click": "nextFrame",
        "entry_frame": float(entry_frame),
        "finish": finish,
        "next_stage": next_stage,
        "source_sprite_id": float(sprite_id),
        "space_target": float(space_target),
        "source": f"res/scripts/DefineSprite_{sprite_id}",
        "frames": [
            {
                "source_frame": float(sf),
                "texts": [
                    {"source_text_id": float(sp_id), "source_path": f"res/texts/{sp_id}.txt", "text": sp_txt},
                    {"source_text_id": float(ln_id), "source_path": f"res/texts/{ln_id}.txt", "text": ln_txt},
                ],
            }
            for sf, sp_id, sp_txt, ln_id, ln_txt in frames
        ],
    }
    if requires_item_frame:
        d["space_requires_item_window_frame"] = 1.0
    if choice_frame:
        d["choice_frame"] = choice_frame
    return d


def build_dialogues() -> dict:
    return {
        "root_12_open": make_dialogue(7598, 1, 7, "resume_battle", "", [
            (1, 6988, "- 雷巴", 7579, "嗯...这里就是赫顿玛尔了\n问问看有没有人知道大枪的消息吧"),
            (2, 6988, "- 雷巴", 7580, "？问一问那边的鬼剑士吧"),
            (3, 6988, "- 雷巴", 7581, "打扰一下"),
            (4, 7586, "- 常见的阿拉德鬼剑士", 7587, "为什么\n凯丽不见了，这里变得很混乱"),
            (5, 6988, "- 雷巴", 7588, "？？？不管怎样\n你们知道枪炮师在哪里吗？"),
            (6, 7586, "- 常见的阿拉德鬼剑士", 7589, "你找大枪问我干什么\n关我什么事"),
        ]),
        "root_12_clear": make_dialogue(7598, 8, 15, "root.gotoAndPlay(13)", "root_14", [
            (8, 7586, "- 常见的阿拉德鬼剑士", 7590, "呃啊啊啊，太厉害了\n都是因为凯丽不在没得强化"),
            (9, 6988, "- 雷巴", 7591, "凯丽不见了？\n请问知道她大概在哪里吗"),
            (10, 7586, "- 常见的阿拉德鬼剑士", 7592, "嗯...虽然我是不太清楚，\n不过特丽卡应该知道。"),
            (11, 6988, "- 雷巴", 7593, "特丽卡？"),
            (12, 7586, "- 常见的阿拉德鬼剑士", 7594, "特丽卡是后街的霸王\n我也不清楚，她可能在赫顿玛尔的后街\n但要见她可不是一件简单的事情"),
            (13, 6988, "- 雷巴", 7595, "谢啦\n这是谢礼，收下吧"),
            (14, 7586, "- 常见的阿拉德鬼剑士", 7597, "0.0 你人还怪好嘞"),
        ], requires_item_frame=True),
        "root_14_open": make_dialogue(7614, 1, 4, "resume_battle", "", [
            (1, 6988, "- 雷巴", 7603, "嗯，应该还要再往里面走一点"),
            (2, 6988, "- 雷巴", 7604, "我的天...那是什么"),
            (3, 7605, "- 街头的疯癫鬼剑士", 7606, "呃啊哇啊哇啊哇！"),
        ]),
        "root_14_clear": make_dialogue(7614, 5, 8, "root.gotoAndPlay(15)", "root_16", [
            (5, 6988, "- 雷巴", 7607, "这些疯子速度真快"),
            (6, 7611, "- 阿基里斯", 7612, "呜哇！你刚才有看到一把大剑飞过吗？"),
            (7, 6988, "- 雷巴", 7613, "你也是一伙的么，来吧！！"),
        ], requires_item_frame=True),
        "root_16_clear": make_dialogue(7663, 2, 7, "root.gotoAndStop(17)", "root_17", [
            (2, 6988, "- 雷巴", 7658, "为什么奇怪的鬼剑士这么多"),
            (3, 7443, "- 巨剑阿修罗", 7659, "恐怕是大枪对他们做了些什么"),
            (4, 6988, "- 雷巴", 7660, "... 你也是其中之一好吧"),
            (5, 7443, "- 巨剑阿修罗", 7661, "只要按下 1键就可以召唤我了\n这会帮上你很大的忙"),
            (6, 6988, "- 雷巴", 7662, "嗯\n前面有个小巷子，就是那里了"),
        ], requires_item_frame=True),
        "root_19_open": make_dialogue(7809, 1, 9, "resume_battle", "", [
            (1, 6988, "- 雷巴", 7787, "好...他妈黑啊"),
            (2, 6988, "- 雷巴", 7788, "没有人吗？"),
            (3, 7795, "- 孩子王 特丽卡", 7796, "我等你很久了。"),
            (4, 6988, "- 雷巴", 7797, "晕，你就是特丽卡啊"),
            (5, 7795, "- 孩子王 特丽卡", 7798, "我已经从部下那里听说了\n我确实知道枪炮师的消息"),
            (6, 6988, "- 雷巴", 7799, "嗯...那...那么"),
            (7, 7795, "- 孩子王 特丽卡", 7800, "在此之前先陪我钓鱼吧，\n你来当鱼！"),
            (8, 6988, "- 雷巴", 7801, "天...天罗地网！？"),
        ]),
        "root_19_clear": make_dialogue(7809, 10, 17, "root.gotoAndStop(20)", "root_20", [
            (10, 7795, "- 孩子王 特丽卡", 7802, "果然如同传闻一般身手不凡"),
            (11, 6988, "- 雷巴", 7803, "快告诉我大枪在哪里，你这渔民"),
            (12, 7795, "- 孩子王 特丽卡", 7804, "枪炮师现在把凯莉绑架到了回收站，\n强迫她强化自己的重武器"),
            (13, 6988, "- 雷巴", 7805, "啊，所以刚才那些鬼剑士才一直说凯丽的事情"),
            (14, 7795, "- 孩子王 特丽卡", 7806, "他的重武器会大幅度的加强\n如果不赶紧阻止的话还会发生更可怕的事情"),
            (15, 7795, "- 孩子王 特丽卡", 7807, "嗯...天空之城后面有一个回收站\n去那里看看如何？"),
            (16, 6988, "- 雷巴", 7808, "嗯，不错，相当有用的情报\n既然得到了这么好的消息，就放你一马吧"),
        ], requires_item_frame=True),
        "root_22_open": make_dialogue(7909, 1, 8, "resume_battle", "", [
            (1, 6988, "- 雷巴", 7890, "前面就是天空之城了，加快脚步吧"),
            (2, 7894, "- 女朋友有男", 7895, "见到你很高兴 吃饭了吗?"),
            (3, 6988, "- 雷巴", 7896, "什么情况"),
            (4, 7894, "- 女朋友有男", 7897, "在我家睡觉一起上班吧."),
            (5, 6988, "- 雷巴", 7898, "我还得去天空之城呢，让开"),
            (6, 7894, "- 女朋友有男", 7901, "我来教你韩语吧........"),
            (7, 6988, "- 雷巴", 7902, "噢？看来你们不想让开是嘛"),
        ]),
        "root_22_clear": make_dialogue(7909, 9, 13, "root.gotoAndPlay(23)", "root_24", [
            (9, 6988, "- 雷巴", 7903, "啧，真是奇怪的家伙"),
            (10, 7905, "- 加德", 7906, "你这该死的家伙，竟然把我的田给...！"),
            (11, 6988, "- 雷巴", 7907, "不...不是...我没有，是那些家伙"),
            (12, 7905, "- 加德", 7908, "废话少说！我要用镰刀把你撕成碎片！"),
        ], requires_item_frame=True),
        "root_24_clear": make_dialogue(8051, 2, 7, "root.gotoAndStop(25)", "root_25", [
            (2, 7905, "- 加德", 8046, "我曾经是天空之城的骑士...\n是个相当厉害的家伙"),
            (3, 7905, "- 加德", 8047, "你不会是准备去天空之城吧？"),
            (4, 6988, "- 雷巴", 8048, "是啊，怎么了"),
            (5, 7905, "- 加德", 8049, "嗯...那你能带上我一起去吗\n我也有点事情需要处理"),
            (6, 6988, "- 雷巴", 8050, "好吧，那就跟上来"),
        ], requires_item_frame=True),
        "root_27_open": make_dialogue(8155, 1, 4, "resume_battle", "", [
            (1, 6988, "- 雷巴", 8149, "这里就是天空之城么，出口在哪里？"),
            (2, 7443, "- 巨剑阿修罗", 8150, "如果要通过这里恐怕我们得先解决掉他们。"),
            (3, 7905, "- 加德", 8151, "看起来数量很多，别停下脚步\n按 1可以召唤阿修罗，按 2的话 \n就可以召唤我了，记住了么"),
        ]),
        "root_27_clear": make_dialogue(8155, 5, 8, "root.gotoAndPlay(28)", "root_29", [
            (5, 6988, "- 雷巴", 8152, "我觉得这些家伙也太多了"),
            (6, 7905, "- 加德", 8153, "往前面看看，白痴，那里还有更多"),
            (7, 7443, "- 巨剑阿修罗", 8154, "就是这样"),
        ], requires_item_frame=True),
        "root_29_clear": make_dialogue(8172, 2, 7, "root.gotoAndPlay(30)", "root_31", [
            (2, 6988, "- 雷巴", 8162, "现在好了，出去吧"),
            (3, 8167, "- 利维登斯", 8168, "你想去哪里\n进来的可以随便你，但出去的时候可由不得你！"),
            (4, 6988, "- 雷巴", 8169, "你是什么人"),
            (5, 8167, "- 利维登斯", 8170, "我是天空之城的守护者\n既然玷污了天空之城,就得付出代价！"),
            (6, 8167, "- 利维登斯", 8171, "成为我短剑上的亡灵吧"),
        ], requires_item_frame=True),
        "root_31_clear": make_dialogue(8260, 2, 10, "root.gotoAndPlay(32)", "root_32", [
            (2, 6988, "- 雷巴", 8246, "你的武器是短剑啊，酷诶"),
            (3, 8167, "- 利维登斯", 8247, "作为天空守护者的我居然被打败了\n你们可以走了"),
            (4, 8167, "- 利维登斯", 8248, "看你的样子，应该是个阿修罗"),
            (5, 8249, "- 巨剑阿修罗", 8250, "是的"),
            (6, 8167, "- 利维登斯", 8251, "那就拿上这把短剑，选一个技能吧..."),
            (7, 8249, "- 巨剑阿修罗", 8252, "（选择阿修罗技能：波动剑-刺轮 / 波动剑-天照）"),
            (8, 8167, "- 利维登斯", 8258, "也许比那把巨剑更适合你...\n好了，快走吧，冒险家们"),
            (9, 8167, "- 利维登斯", 8259, "但是请你们记住\n阿拉德大陆即将灭亡..."),
        ], requires_item_frame=True, choice_frame={
            "source_frame": 7,
            "options": [
                {"button_id": 8254, "text": "让阿修罗使用 波动剑-刺轮 ▶", "set_flag": "asura_skill_variant", "value": 1, "source_var": "수라변수=1"},
                {"button_id": 8257, "text": "让阿修罗使用 波动剑-天照 ▶", "set_flag": "asura_skill_variant", "value": 0, "source_var": "수라변수=0"},
            ],
        }),
    }


def build_intermissions() -> dict:
    all_chars = ["crt_0", "crt_1", "crt_2", "crt_3", "crt_4", "crt_5"]
    return {
        "intermission_10": {
            "id": "root_10", "title": "STAGE2 CLEAR",
            "source_root_frame": 10.0,
            "subtitle": "-  '巨剑阿修罗' 成为了同伴.",
            "note": "-  '巨剑阿修罗' 成为了同伴.",
            "retry_stage": "root_9", "continue_stage": "root_12", "next_stage": "root_12",
            "continue_implemented": True,
            "allow_inventory": True, "allow_retry": True,
            "source_retry_cleanup_frame": 8.0, "source_continue_cleanup_frame": 11.0,
            "supported_characters": all_chars,
            "unlock_companion": "asura",
        },
        "intermission_17": {
            "id": "root_17", "title": "STAGE3 CLEAR",
            "source_root_frame": 17.0,
            "subtitle": "- HP, MP增加 10",
            "note": "- HP, MP增加 10",
            "retry_stage": "root_12", "continue_stage": "root_19", "next_stage": "root_19",
            "continue_implemented": True,
            "allow_inventory": True, "allow_retry": True,
            "source_retry_cleanup_frame": 11.0, "source_continue_cleanup_frame": 18.0,
            "supported_characters": all_chars,
            "reward_hp_bonus": 10, "reward_mp_bonus": 10,
            "source_title_text_id": 7667.0, "source_note_text_id": 7664.0,
            "buttons": [
                {"source_button_id": 7665.0, "root_target": 11.0, "followup_root": 12.0, "text": "◀ 重新挑战", "trigger": "release"},
                {"source_button_id": 7668.0, "root_target": 18.0, "followup_root": 19.0, "text": "进入下一关", "trigger": "release or Space"},
                {"source_button_id": 7345.0, "inventory_frame": "2+crt", "text": "查看仓库", "trigger": "release"},
            ],
        },
        "intermission_20": {
            "id": "root_20", "title": "STAGE4 CLEAR",
            "source_root_frame": 20.0,
            "subtitle": "- 移动速度+ 1.",
            "note": "- 移动速度+ 1.",
            "retry_stage": "root_19", "continue_stage": "root_22", "next_stage": "root_22",
            "continue_implemented": True,
            "allow_inventory": True, "allow_retry": True,
            "source_retry_cleanup_frame": 18.0, "source_continue_cleanup_frame": 21.0,
            "supported_characters": all_chars,
            "reward_speed_bonus": 1.0,
            "source_title_text_id": 7814.0, "source_note_text_id": 7811.0,
            "buttons": [
                {"source_button_id": 7812.0, "root_target": 18.0, "followup_root": 19.0, "text": "◀ 重新挑战", "trigger": "release"},
                {"source_button_id": 7815.0, "root_target": 21.0, "followup_root": 22.0, "text": "进入下一关", "trigger": "release or Space"},
                {"source_button_id": 7345.0, "inventory_frame": "2+crt", "text": "查看仓库", "trigger": "release"},
            ],
        },
        "intermission_25": {
            "id": "root_25", "title": "STAGE5 CLEAR",
            "source_root_frame": 25.0,
            "subtitle": "- '加德' 成为了同伴.",
            "note": "- '加德' 成为了同伴.",
            "retry_stage": "root_22", "continue_stage": "root_27", "next_stage": "root_27",
            "continue_implemented": True,
            "allow_inventory": True, "allow_retry": True,
            "source_retry_cleanup_frame": 21.0, "source_continue_cleanup_frame": 26.0,
            "supported_characters": all_chars,
            "unlock_companion": "garder",
            "source_title_text_id": 8055.0, "source_note_text_id": 8052.0,
            "buttons": [
                {"source_button_id": 8053.0, "root_target": 21.0, "followup_root": 22.0, "text": "◀ 重新挑战", "trigger": "release"},
                {"source_button_id": 8056.0, "root_target": 26.0, "followup_root": 27.0, "text": "进入下一关", "trigger": "release or Space"},
                {"source_button_id": 7345.0, "inventory_frame": "2+crt", "text": "查看仓库", "trigger": "release"},
            ],
        },
        "intermission_32": {
            "id": "root_32", "title": "STAGE6 CLEAR",
            "source_root_frame": 32.0,
            "subtitle": "- HP, MP增加 20.\n- 巨剑阿修罗更换了武器.",
            "note": "- HP, MP增加 20.\n- 巨剑阿修罗更换了武器.",
            "retry_stage": "root_27", "continue_stage": "root_34", "next_stage": "root_34",
            "continue_implemented": True,
            "allow_inventory": True, "allow_retry": True,
            "source_retry_cleanup_frame": 26.0, "source_continue_cleanup_frame": 33.0,
            "supported_characters": all_chars,
            "reward_hp_bonus": 20, "reward_mp_bonus": 20,
            "asura_weapon_upgrade": True,
            "retry_resets_asura_skill_var": True,
            "source_title_text_id": 8264.0, "source_note_text_id": 8261.0,
            "buttons": [
                {"source_button_id": 8262.0, "root_target": 26.0, "followup_root": 27.0, "text": "◀ 重新挑战", "trigger": "release", "resets_asura_var": True},
                {"source_button_id": 8265.0, "root_target": 33.0, "followup_root": 34.0, "text": "进入下一关", "trigger": "release or Space"},
                {"source_button_id": 7345.0, "inventory_frame": "2+crt", "text": "查看仓库", "trigger": "release"},
            ],
        },
    }


def main() -> None:
    enemies_index, air_markers = build_all_9_enemies()
    fx_scenes = build_effect_scenes()
    stages_index: list[dict] = []

    # ---- Stage 3: 赫顿玛尔 闹市 (root_12, root_14, root_16, root_17) ----
    stages_index.append(build_battle_stage(
        "root_12", "STAGE3 - 赫顿玛尔 闹市 · 第一场", 12,
        "map_7478", (315.2, 401.15), 3, 832,
        (61.55, 316.9), 1340,
        "stage3_5_town", 100.0, 100.0, "root_14",
        {"expert": 150, "master": 170, "king": 200, "slayer": 220, "beast": 300},
        [4.0, 4.0, 4.0], [0.5, 0.5, 1.0],
        [
            {"id": "enemy_7497", "hp": 380.0, "speed": 3.0, "pos": (331.95, 358.95), "depth": 476},
            {"id": "enemy_7497", "hp": 380.0, "speed": 3.0, "pos": (411.1, 358.95), "depth": 353},
            {"id": "enemy_7497", "hp": 380.0, "speed": 3.0, "pos": (487.6, 358.95), "depth": 230},
        ],
        {
            "open_dialogue": "root_12_open", "clear_dialogue": "root_12_clear",
            "clear_counter_frame": 4, "retry_source_root_frame": 11,
            "enemy_timers": [
                {"source_id": 7572, "cycle_ticks": 202, "events": [{"tick": 50, "action": "evade"}]},
                {"source_id": 7573, "cycle_ticks": 160, "events": [{"tick": 90, "action": "evade"}]},
                {"source_id": 7574, "cycle_ticks": 219, "events": [{"tick": 120, "action": "evade"}]},
            ],
            "drops": [{"flag": "b_1", "source_var": "하암", "item_window_frame": 17, "base_rate": 0.04, "nan_step": 0.01}],
        },
        source_note="res/scripts/frame_12; DefineSprite_7478/7497/7572..7574/7598",
    ))

    stages_index.append(build_battle_stage(
        "root_14", "STAGE3 - 赫顿玛尔 闹市 · 第二场", 14,
        "map_7478", (315.2, 401.15), 3, 711,
        (297.9, 317.45), 1219,
        "stage3_5_town", 100.0, 100.0, "root_16",
        {"expert": 150, "master": 170, "king": 200, "slayer": 220, "beast": 350},
        [5.0, 5.0], [1.5, 1.5],
        [
            {"id": "enemy_7497", "hp": 450.0, "speed": 9.0, "pos": (498.6, 361.95), "depth": 232},
            {"id": "enemy_7497", "hp": 450.0, "speed": 9.0, "pos": (84.9, 362.6), "scale": (0.6113, 0.6113), "depth": 355},
        ],
        {
            "open_dialogue": "root_14_open", "clear_dialogue": "root_14_clear",
            "clear_counter_frame": 3, "retry_source_root_frame": 11,
            "crazy_swordsman_sfx": True,
            "enemy_timers": [
                {"source_id": 7572, "cycle_ticks": 202, "events": [{"tick": 50, "action": "evade"}]},
                {"source_id": 7573, "cycle_ticks": 160, "events": [{"tick": 90, "action": "evade"}]},
            ],
            "drops": [{"flag": "w_crt0_1", "source_var": "마이", "item_window_frame": 2, "base_rate": 0.04, "nan_step": 0.01}],
        },
        gimmicks=[{"name": "FlyingSword7600", "scene": fx_scenes["flying_sword_7600"], "pos": (-83.35, 104.6), "scale": (0.6017, 0.6017), "depth": 124}],
        source_note="res/scripts/frame_14; crazy speed 9; 적2 attachSound(10/40); ss 7600",
    ))

    stages_index.append(build_battle_stage(
        "root_16", "STAGE3 - 赫顿玛尔 闹市 · Boss 阿基里斯", 16,
        "map_7478", (315.2, 401.15), 3, 799,
        (259.45, 317.45), 1307,
        "stage3_5_town", 100.0, 100.0, "root_17",
        {"expert": 300, "master": 350, "king": 400, "slayer": 450, "beast": 550},
        [4.0], [5.0],
        [{"id": "enemy_7657", "hp": 600.0, "speed": 5.0, "pos": (371.5, 358.05), "scale": (1.198, 1.198), "depth": 467}],
        {
            "clear_dialogue": "root_16_clear", "clear_counter_frame": 2, "retry_source_root_frame": 11,
            "is_boss_stage": True,
            "drops": [
                {"flag": "w_crt2_3", "source_var": "멜티", "item_window_frame": 10, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt2_7", "source_var": "엘레", "item_window_frame": 32, "base_rate": 0.04, "nan_step": 0.01},
                {"flag": "r_3", "source_var": "킥앤", "item_window_frame": 39, "base_rate": 0.04, "nan_step": 0.01},
            ],
        },
        gimmicks=[{"name": "HazardZone7616", "scene": fx_scenes["hazard_zone_7616"], "pos": (374.55, 344.45), "depth": 463}],
        source_note="res/scripts/frame_16; Boss 7657 Achilles; 장판1 7616; Dialogue 7663",
    ))

    stages_index.append(build_clear_stage(
        "root_17", "STAGE3 CLEAR", 17, "- HP, MP增加 10", "root_12", "root_19",
        [("clear_icon_7670", (395.05, 207.5), (0.9157, 0.8409))],
        hp_bonus=10, mp_bonus=10,
        source_note="res/scripts/frame_17; STAGE3 CLEAR",
    ))

    # ---- Stage 4: 赫顿玛尔 后街 (root_19, root_20) ----
    stages_index.append(build_battle_stage(
        "root_19", "STAGE4 - 赫顿玛尔 后街 · Boss 特丽卡", 19,
        "map_7679", (-95.35, 177.55), 3, 388,
        (76.5, 317.45), 1355,
        "stage4_alley", 110.0, 110.0, "root_20",
        {"expert": 300, "master": 350, "king": 400, "slayer": 450, "beast": 550},
        [5.0], [4.0],
        [{"id": "enemy_7782", "hp": 700.0, "speed": 4.5, "pos": (449.05, 358.05), "depth": 403}],
        {
            "open_dialogue": "root_19_open", "clear_dialogue": "root_19_clear",
            "clear_counter_frame": 2, "retry_source_root_frame": 18,
            "is_boss_stage": True,
            "drops": [
                {"flag": "w_crt0_2", "source_var": "강확", "item_window_frame": 3, "base_rate": 0.06, "nan_step": 0.01},
                {"flag": "n_1", "source_var": "하네", "item_window_frame": 14, "base_rate": 0.07, "nan_step": 0.01},
                {"flag": "w_crt3_6", "source_var": "마부", "item_window_frame": 30, "base_rate": 0.03, "nan_step": 0.01},
            ],
        },
        props=[{
            "name": "Graffiti7684", "tex_key": "prop_7684", "pos": (339.7, 235.4),
            "scale": (0.9921, 0.9921), "rotation": round(math.atan2(-0.1222, 0.9921), 4),
            "depth": 45, "modulate": (0.6016, 0.6016, 0.6016, 1.0),
        }],
        source_note="res/scripts/frame_19; Map 7679; Graffiti 7684; Boss 7782 Terica; BGM 7810.mp3",
    ))

    stages_index.append(build_clear_stage(
        "root_20", "STAGE4 CLEAR", 20, "- 移动速度+ 1.", "root_19", "root_22",
        [("clear_icon_7817", (398.05, 209.55), (0.7299, 0.7633))],
        speed_bonus=1.0,
        source_note="res/scripts/frame_20; STAGE4 CLEAR",
    ))

    # ---- Stage 5: 农田 (root_22, root_24, root_25) ----
    farm_grass_22 = [
        {"name": f"Grass{i}", "tex_key": "prop_1441", "pos": pos, "scale": (-0.8476, 0.7121), "depth": 3760 + i * 2}
        for i, pos in enumerate([
            (77.65, 380.15), (144.85, 380.15), (214.3, 380.15), (279.4, 380.15),
            (343.6, 381.75), (398.25, 381.75), (461.4, 382.3), (521.65, 382.3),
        ])
    ]
    farm_grass_24 = [
        {"name": f"Grass{i}", "tex_key": "prop_1441", "pos": (p["pos"][0], round(p["pos"][1] + 1.0, 2)), "scale": (-0.8476, 0.7121), "depth": 3814 + i * 2}
        for i, p in enumerate(farm_grass_22)
    ]

    stages_index.append(build_battle_stage(
        "root_22", "STAGE5 - 农田 · 第一场", 22,
        "map_1442", (288.7, 206.05), 1, 1394,
        (61.55, 316.9), 1902,
        "stage3_5_town", 110.0, 110.0, "root_24",
        {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 300},
        [1.0, 1.0, 1.0], [2.0, 2.0, 2.0],
        [
            {"id": "enemy_7887", "hp": 550.0, "speed": 3.0, "pos": (463.5, 356.2), "depth": 246},
            {"id": "enemy_7887", "hp": 550.0, "speed": 3.0, "pos": (399.5, 356.2), "depth": 551},
            {"id": "enemy_7887", "hp": 550.0, "speed": 3.0, "pos": (331.35, 356.2), "depth": 856},
        ],
        {
            "open_dialogue": "root_22_open", "clear_dialogue": "root_22_clear",
            "clear_counter_frame": 4, "retry_source_root_frame": 21,
            "drops": [
                {"flag": "w_crt2_6", "source_var": "노움", "item_window_frame": 22, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt3_7", "source_var": "웨데", "item_window_frame": 31, "base_rate": 0.02, "nan_step": 0.01},
            ],
        },
        props=farm_grass_22,
        source_note="res/scripts/frame_22; Map 1442; 3x 7887; 8x foreground grass 1441",
    ))

    stages_index.append(build_battle_stage(
        "root_24", "STAGE5 - 农田 · Boss 农夫加德", 24,
        "map_1442", (288.7, 206.05), 1, 1401,
        (61.55, 316.9), 1909,
        "stage3_5_town", 110.0, 110.0, "root_25",
        {"expert": 400, "master": 450, "king": 500, "slayer": 550, "beast": 700},
        [3.0], [5.0],
        [
            {"id": "enemy_7960", "hp": 900.0, "speed": 4.5, "pos": (434.4, 359.1), "depth": 248},
            {"id": "enemy_8045", "hp": 150.0, "speed": 2.0, "pos": (378.8, 357.9), "scale": (1.0, 1.0), "depth": 2972},
        ],
        {
            "clear_dialogue": "root_24_clear", "clear_counter_frame": 2, "retry_source_root_frame": 21,
            "is_boss_stage": True, "hyunmoo_starts_dormant": True,
            "boss_kill_clears_stage": True,
            "drops": [
                {"flag": "w_crt2_2", "source_var": "강맹", "item_window_frame": 8, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt3_1", "source_var": "용안", "item_window_frame": 23, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt1_9", "source_var": "후아", "item_window_frame": 28, "base_rate": 0.01, "nan_step": 0.005},
            ],
        },
        props=farm_grass_24,
        gimmicks=[{"name": "HyunmooZone7913", "scene": fx_scenes["hyunmoo_zone_7913"], "pos": (336.0, 353.35), "depth": 140, "modulate": (1.0, 1.0, 1.0, 0.6211)}],
        source_note="res/scripts/frame_24; Boss 7960 Garder + 8045 Hyunmoo + 7913 Hyunmoo circle",
    ))

    stages_index.append(build_clear_stage(
        "root_25", "STAGE5 CLEAR", 25, "- '加德' 成为了同伴.", "root_22", "root_27",
        [("clear_icon_8058", (418.8, 208.45), (0.8037, 0.8781))],
        unlock_companion="garder",
        source_note="res/scripts/frame_25; STAGE5 CLEAR; Garder joins party",
    ))

    # ---- Stage 6: 天空之城 (root_27, root_29, root_31, root_32) ----
    stages_index.append(build_battle_stage(
        "root_27", "STAGE6 - 天空之城 · 第一场", 27,
        "map_8086", (287.9, 177.55), 3, 666,
        (61.55, 316.9), 1174,
        "stage6_sky", 110.0, 110.0, "root_29",
        {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 300},
        [3.0, 3.0, 3.0], [3.0, 3.0, 3.0],
        [
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (463.6, 361.8), "depth": 145},
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (383.9, 361.8), "depth": 241},
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (302.95, 361.8), "depth": 337},
        ],
        {
            "open_dialogue": "root_27_open", "clear_dialogue": "root_27_clear",
            "clear_counter_frame": 4, "retry_source_root_frame": 26,
            "enemy_timers": [
                {"source_id": 8140, "cycle_ticks": 121, "events": [{"tick": 70, "action": "evade"}]},
                {"source_id": 8141, "cycle_ticks": 150, "events": [{"tick": 105, "action": "evade"}]},
                {"source_id": 8142, "cycle_ticks": 150, "events": [{"tick": 150, "action": "evade"}]},
            ],
            "drops": [{"flag": "w_crt1_6", "source_var": "미트", "item_window_frame": 21, "base_rate": 0.02, "nan_step": 0.01}],
        },
        source_note="res/scripts/frame_27; Map 8086; 3x 8132; BGM 8156.mp3",
    ))

    stages_index.append(build_battle_stage(
        "root_29", "STAGE6 - 天空之城 · 第二场", 29,
        "map_8086", (287.9, 177.55), 3, 764,
        (61.55, 316.9), 1272,
        "stage6_sky", 110.0, 110.0, "root_31",
        {"expert": 150, "master": 170, "king": 200, "slayer": 230, "beast": 330},
        [2.0, 2.0, 2.0, 2.0], [3.0, 3.0, 3.0, 3.0],
        [
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (479.6, 361.5), "depth": 243},
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (411.4, 361.8), "depth": 339},
            {"id": "enemy_8132", "hp": 500.0, "speed": 3.0, "pos": (339.95, 361.8), "depth": 435},
            {"id": "enemy_8160", "hp": 800.0, "speed": 1.8, "pos": (533.2, 360.4), "scale": (1.1941, 1.1681), "depth": 43},
        ],
        {
            "clear_dialogue": "root_29_clear", "clear_counter_frame": 5, "retry_source_root_frame": 26,
            "enemy_timers": [
                {"source_id": 8140, "cycle_ticks": 121, "events": [{"tick": 70, "action": "evade"}]},
                {"source_id": 8141, "cycle_ticks": 150, "events": [{"tick": 105, "action": "evade"}]},
                {"source_id": 8142, "cycle_ticks": 150, "events": [{"tick": 150, "action": "evade"}]},
                {"source_id": 8161, "cycle_ticks": 115, "events": [{"tick": 115, "action": "melee"}]},
            ],
            "drops": [
                {"flag": "w_crt1_6", "source_var": "미트", "item_window_frame": 21, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt1_3", "source_var": "알피", "item_window_frame": 7, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "w_crt3_5", "source_var": "울티", "item_window_frame": 26, "base_rate": 0.02, "nan_step": 0.01},
                {"flag": "b_5", "source_var": "창공", "item_window_frame": 37, "base_rate": 0.02, "nan_step": 0.01},
            ],
        },
        gimmicks=[{"name": "HiddenDoor8159", "scene": fx_scenes["hidden_door_8159"], "pos": (243.4, 348.6), "depth": 39}],
        source_note="res/scripts/frame_29; 3x 8132 + 1x 8160 (scale 1.1941x1.1681) + HiddenDoor 8159",
    ))

    stages_index.append(build_battle_stage(
        "root_31", "STAGE6 - 天空之城 · Boss 利维登斯", 31,
        "map_8086", (287.9, 177.55), 3, 908,
        (61.55, 316.9), 1416,
        "stage6_sky", 110.0, 110.0, "root_32",
        {"expert": 600, "master": 650, "king": 700, "slayer": 750, "beast": 850},
        [4.0], [4.0],
        [{"id": "enemy_8243", "hp": 1100.0, "speed": 5.0, "pos": (435.15, 356.6), "depth": 145}],
        {
            "clear_dialogue": "root_31_clear", "clear_counter_frame": 2, "retry_source_root_frame": 26,
            "is_boss_stage": True,
            "drops": [
                {"flag": "w_crt1_2", "source_var": "리벤", "item_window_frame": 6, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt3_2", "source_var": "아토", "item_window_frame": 24, "base_rate": 0.03, "nan_step": 0.01},
                {"flag": "w_crt2_8", "source_var": "슬레", "item_window_frame": 33, "base_rate": 0.01, "nan_step": 0.005},
            ],
        },
        gimmicks=[{"name": "GuardianAura8233", "scene": fx_scenes["guardian_aura_8233"], "pos": (437.4, 294.3), "depth": 150, "visible": False}],
        source_note="res/scripts/frame_31; Boss 8243 Lividens; timer 8245; aura 8241/8233; Dialogue 8260",
    ))

    stages_index.append(build_clear_stage(
        "root_32", "STAGE6 CLEAR", 32, "- HP, MP增加 20.\n- 巨剑阿修罗更换了武器.", "root_27", "root_34",
        [
            ("clear_icon_7670", (322.6, 208.6), (0.9157, 0.8409)),
            ("clear_icon_8181", (416.45, 208.5), (0.862, 0.862)),
        ],
        hp_bonus=20, mp_bonus=20, asura_upgrade=True, reset_asura_on_retry=True,
        source_note="res/scripts/frame_32; STAGE6 CLEAR; retry resets 수라변수=0",
    ))

    # ---- Build data/patches/patch_stages_mid.json ----
    patch = {
        "schema_version": 1,
        "track": "stages_mid",
        "owner": "@worker-stages-mid",
        "branch": "swarm/stages-mid",
        "asset_catalog_patch": {
            "textures": TEX,
            "animations": ANIMS,
            "audio": MANIFEST["audio"],
            "source_geometry": {
                "air_hit_markers": air_markers,
            },
        },
        "content_index_patch": {
            "stages": stages_index,
            "enemies": enemies_index,
            "effects": fx_scenes,
        },
        "flow_patch": {
            "routes": [
                {"from": "root_10", "to": "root_12", "via_cleanup_frame": 11},
                {"from": "root_12", "to": "root_14", "via_cleanup_frame": 13},
                {"from": "root_14", "to": "root_16", "via_cleanup_frame": 15},
                {"from": "root_16", "to": "root_17"},
                {"from": "root_17", "to": "root_19", "via_cleanup_frame": 18, "retry": "root_12"},
                {"from": "root_19", "to": "root_20"},
                {"from": "root_20", "to": "root_22", "via_cleanup_frame": 21, "retry": "root_19"},
                {"from": "root_22", "to": "root_24", "via_cleanup_frame": 23},
                {"from": "root_24", "to": "root_25"},
                {"from": "root_25", "to": "root_27", "via_cleanup_frame": 26, "retry": "root_22"},
                {"from": "root_27", "to": "root_29", "via_cleanup_frame": 28},
                {"from": "root_29", "to": "root_31", "via_cleanup_frame": 30},
                {"from": "root_31", "to": "root_32"},
                {"from": "root_32", "to": "root_34", "via_cleanup_frame": 33, "retry": "root_27", "retry_resets_asura_var": True},
            ],
            "dialogues": build_dialogues(),
            "intermissions": build_intermissions(),
        },
        "battle_hooks": {
            "subsystem_script": "res://scripts/combat/enemies/mid/mid_enemy_subsystem.gd",
            "per_spawn_enemy_resolution": "In battle.gd setup loop (line 232), read stage.enemy_types[index] and stage.enemy_hps[index] when present so mixed-enemy stages (root_24: 7960+8045, root_29: 3x8132+1x8160) spawn exact per-slot definitions and HPs.",
            "stage_attach_hook": "After spawning enemies in battle.gd, instantiate MidEnemySubsystem and call mid_subsystem.attach_stage(self, authored_stage, stage, enemies, audio).",
            "tick_hook": "In battle.gd step(), call mid_subsystem.step_tick(player, stage.bounds, _tick()) to drive MidEnemyController AI, cooldowns, super armor, grab/mount/pin, dash, timers, screen shake, and StageGimmickNode hazards.",
            "damage_hook": "In battle.gd deal_damage() / enemy hit reaction, check mid_subsystem.handle_enemy_damage(target, amount, combo) before applying hit stagger so super armor (7782/7887/7960/8132/8160/8243) and guard-counter (8243) trigger accurately.",
            "difficulty_multiplier_fix": "Use MidEnemySubsystem.evaluate_difficulty_multiplier(difficulty_id, moretb) matching DefineSprite_6968 F1 (1.0 / 1.5 / 2.0 / 3.0 / max(1, moretb)).",
        },
        "stage_0_to_2_audit": {
            "source_evidence": "res/scripts/DefineSprite_6968/frame_1/DoAction.as & PlaceObject2_6958_1; res/scripts/frame_{2,4,6,9,41}/",
            "difficulty_multiplier_discrepancies": [
                {
                    "difficulty": "slayer (nan=3)",
                    "current_godot": 2.5,
                    "original_swf": 3.0,
                    "fix": "Update content_db.gd difficulties.slayer.enemy_hp_multiplier from 2.5 to 3.0.",
                },
                {
                    "difficulty": "beast (nan=4)",
                    "current_godot": "max(3.0, moretb * 0.5)",
                    "original_swf": "moretb (direct multiplier applied to hp & hpm)",
                    "fix": "Apply max(1, moretb) directly when difficulty_id == 'beast' (DefineSprite_6968 F1).",
                },
                {
                    "mechanic": "Difficulty extra player hurt damage (DefineSprite_6968 PlaceObject2_6958_1)",
                    "current_godot": "Not applied",
                    "original_swf": "When player hurt F2 or air F3, subtract additional (1 + nan) HP.",
                    "fix": "Apply MidEnemySubsystem.evaluate_difficulty_hurt_bonus(nan) in _observe_player_hurt().",
                },
            ],
            "boss_drop_tables": {
                "root_2": {"enemies": "1x 4030 (HP 200)", "drops": []},
                "root_4": {"enemies": "4x 4030 (HP 200)", "drops": []},
                "root_6": {
                    "enemies": "1x 7176 Boss (HP 380)",
                    "drops": [
                        {"flag": "w_crt1_1", "source_var": "헤븐", "item_window_frame": 5, "formula": "0.11 + (nan if nan<4 else moretb) * 0.01"},
                        {"flag": "haring", "source_var": "하링", "item_window_frame": 19, "formula": "0.008 + (nan if nan<4 else moretb) * 0.001"},
                    ],
                },
                "root_9": {
                    "enemies": "1x 7437 Boss (HP 500)",
                    "drops": [
                        {"flag": "w_crt0_6", "source_var": "스틸", "item_window_frame": 20, "formula": "0.05 + (nan if nan<4 else moretb) * 0.01"},
                        {"flag": "w_crt1_7", "source_var": "크래", "item_window_frame": 27, "formula": "0.05 + (nan if nan<4 else moretb) * 0.01"},
                    ],
                },
                "root_41": {"enemies": "1x 4030 Training (HP 1e22)", "drops": [], "note": "Training dummy; difficulty_observer disabled, no gold/item drops."},
            },
        },
    }

    write_text("data/patches/patch_stages_mid.json", json.dumps(patch, ensure_ascii=False, indent=2) + "\n")
    print(f"Generated {len(enemies_index)} enemies, {len(fx_scenes)} effects, {len(stages_index)} stages, and data/patches/patch_stages_mid.json")


if __name__ == "__main__":
    main()
