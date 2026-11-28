"""ACT07 bounded CRT5 derived runtime subset importer.

Original SWF/extraction and prior character assets stay strictly untouched/byte-identical.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import tempfile
from pathlib import Path
from PIL import Image

import import_runtime_assets as shared

TASK = shared.PROJECT / "artifacts/leba_act07_crt5"


def _hold_stop_snippet(sid: int, stop_frame: int, pad_to: int = 180) -> str:
    return (
        "\n{DefineSpriteTag hold=(DefineSpriteTag)swf.getCharacter(%d);"
        "int count=0;boolean after=false;"
        "for(Tag t:hold.getTags().toArrayList()){"
        "if(after)hold.removeTag(t);"
        "else if(t instanceof ShowFrameTag){count++;if(count==%d)after=true;}}"
        "while(count<%d){hold.addTag(new ShowFrameTag(swf));count++;}"
        "hold.setFrameCount(count);hold.resetTimeline();hold.setModified(true);}\n"
        % (sid, stop_frame, pad_to)
    )


def _extend_snippet(sid: int, target_frames: int) -> str:
    return (
        "\n{DefineSpriteTag ext=(DefineSpriteTag)swf.getCharacter(%d);"
        "int count=0;for(Tag t:ext.getTags())if(t instanceof ShowFrameTag)count++;"
        "while(count<%d){ext.addTag(new ShowFrameTag(swf));count++;}"
        "ext.setFrameCount(count);ext.resetTimeline();ext.setModified(true);}\n"
        % (sid, target_frames)
    )


def _base_setup(plan: dict, targets: set[int]) -> str:
    lines = [f"selectPage(swf,{int(i)},{int(page)});" for i, page in plan.get("selector_pages", {}).items()]
    for sid, children in plan.get("independent_children_removed", {}).items():
        lines.append("omitChildren(swf,%d,new int[]{%s});" % (int(sid), ",".join(map(str, children))))
    for sid, stop in plan.get("render_stop_hold", {}).items():
        if int(sid) in targets:
            continue
        lines.append(_hold_stop_snippet(int(sid), int(stop)))
    return "\n".join(lines)


def import_crt5_ui() -> None:
    shared.verify_catalog()
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    previous = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    hud = shared.hud_source_geometry(5)
    key = "hud_panel_crt5_ready"
    spec = {"source_id": 4391, "mode": "panel_crt5_ready", "source_frame": 6, "stage_position": [12.95, 57.1]}
    with tempfile.TemporaryDirectory(prefix="leba_act07_hud_") as temp:
        images, bounds = shared.render_ui_frames(Path(temp), {key: spec})
        catalog["textures"][key] = shared.store_ui_texture(key, images[key], bounds[key], spec, previous)
    catalog["source_geometry"]["battle_hud_crt5"] = hud
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]
    for field in hud["dynamic_fields"].values():
        provenance.append(shared.source_record(shared.WORKSPACE / field["source_text_definition"]))
    for skill in hud["skills"].values():
        if skill["cooldown"].get("source"):
            provenance.append(shared.source_record(shared.WORKSPACE / skill["cooldown"]["source"]))
        provenance.extend(shared.source_record(p) for p in (shared.SOURCES / f"scripts/DefineSprite_{skill['source_id']}").rglob("*.as"))

    # Warehouse page 7 (CRT5 shares CRT3/4 jewelry family)
    symbols = shared.read_source_symbols({2728, 2349, 2401, 2444, 2502, 2671, 2672, 2673, 2639, 2050, 2635, 2708, 2709, 2710, 2712, 2713, 2714, 2715, 2716, 2717})
    state = shared.source_frames(symbols[2728])[7]

    def row(child: int) -> dict:
        placement = next(r for r in state.values() if r.get("characterId") == str(child))
        return {"source_id": child, "depth": int(placement["depth"]), "matrix": shared.source_matrix(placement.get("matrix", {}))}

    def field_def(child: int) -> dict:
        tag = symbols[child]
        b = tag.find("bounds")
        return {
            **row(child),
            "source_variable": tag.get("variableName"),
            "font_id": int(tag.get("fontId")),
            "font_size_px": int(tag.get("fontHeight")) / 20.0,
            "align": int(tag.get("align")),
            "bounds_local": [int(b.get(k)) / 20.0 for k in ("Xmin", "Ymin", "Xmax", "Ymax")],
            "source_initial_text": tag.get("initialText"),
            "initial_text_rule": "Read current shared profile; source placeholder does not assert ownership.",
        }

    ui = catalog["source_geometry"]["source_ui"]
    ui["buttons"].update(shared.source_button_geometry({"warehouse_crt5_rings": 2639}, symbols))
    controls = {name: {**row(ident), "button_key": name} for name, ident in (("warehouse_close", 2050), ("warehouse_weapons", 2635), ("warehouse_crt5_rings", 2639))}
    ui["warehouse"]["pages"]["7"] = {
        "source_frame": 7,
        "texture": "source_warehouse_crt5_shared_panel",
        "buttons": controls,
        "fields": {name: field_def(child) for name, child in zip(("gold", "clear_cubes", "pama_stones"), (2671, 2672, 2673))},
        "source_character_id": 5,
        "shared_equipment_character_id": 3,
        "render_rule": "Original 2728 page 7, 2401 source 3 (shared bracelet), 2709..2717 source 1 empty. Shares CRT3/4/5 ring family on page 8.",
    }
    shared.append_warehouse_control_metadata(catalog, symbols, pages=(7,))
    specs = {"source_warehouse_crt5_shared_panel": {"source_id": 2728, "mode": "warehouse_static_7"}}
    for state_name in ("up", "over", "down"):
        specs["source_warehouse_crt5_rings_" + state_name] = {"source_id": 2639, "mode": "button_" + state_name}
    outputs = {r["path"]: r for r in catalog["outputs"]}
    out = catalog["textures"][key]["output"]
    outputs[out["path"]] = out
    catalog["outputs"] = list(outputs.values())
    shared.publish_source_ui_parts(catalog, previous, specs, provenance)
    if any(shared.sha256(shared.PROJECT / p) != h for p, h in previous.items()):
        raise ValueError("CRT5 UI changed an unrelated output")
    print(json.dumps({"crt5_ui_imported": [key, *specs.keys()]}))


def import_crt5_animations(keys: list[str]) -> None:
    plan = json.loads((shared.PROJECT / "data/act07_crt5_import.json").read_text(encoding="utf-8"))
    all_normal = plan["ACT07_ANIMATIONS"]
    all_ext = plan["extended_animations"]
    all_keys = list(all_normal) + list(all_ext)
    if "all" in keys:
        keys = all_keys
    if set(keys) - set(all_keys):
        raise ValueError(f"Unknown CRT5 animation key: {set(keys) - set(all_keys)}")
    shared.verify_catalog()
    if shared.sha256(shared.SWF) != shared.EXPECTED_SWF_SHA256:
        raise ValueError("Original SWF changed")
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    before = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    previous = before.copy()
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]
    shared.PARENT_SCALES.update({k: v for k, v in plan.get("parent_scales", {}).items()})

    normal_keys = [k for k in keys if k in all_normal]
    ext_keys = [k for k in keys if k in all_ext]
    filtered_specs = plan.get("filtered_wrappers", {})

    # 1. Normal animations in bounded batches of 7 (avoids FFDec bitmap cache pressure)
    for offset in range(0, len(normal_keys), 7):
        batch = normal_keys[offset : offset + 7]
        specs = {k: tuple(all_normal[k]) for k in batch}
        shared.ANIMATIONS.update(specs)
        shared.FRAME_TRIM_KEYS.update(batch)
        targets = {int(specs[k][0]) for k in batch}
        setup = _base_setup(plan, targets)
        sig = hashlib.sha256(json.dumps({"specs": {k: all_normal[k] for k in batch}, "setup": setup}, sort_keys=True).encode()).hexdigest()
        folder = TASK / "crt5_render" / sig[:20]
        cache = folder / "render.json"
        if cache.is_file():
            memo = json.loads(cache.read_text(encoding="utf-8"))
            folders = {int(k): Path(v) for k, v in memo["folders"].items()}
            bounds = {int(k): v for k, v in memo["bounds"].items()}
        else:
            folders, bounds = shared.render_default_player_frames(folder, batch, source_setup=setup)
            cache.write_text(json.dumps({"signature": sig, "folders": {str(k): str(v) for k, v in folders.items()}, "bounds": bounds}), encoding="utf-8")

        # Handle filtered wrapper overrides in this batch
        filtered_folders = {}
        filtered_bounds = {}
        chosen_filtered = [k for k in batch if k in filtered_specs]
        if chosen_filtered:
            from render_act05_filtered import render_filtered
            wrap_specs = {k: filtered_specs[k] for k in chosen_filtered}
            wrapped = folder / "filtered"
            memo_path = wrapped / "filtered_provenance.json"
            if memo_path.exists():
                memo = json.loads(memo_path.read_text(encoding="utf-8"))
                filtered_bounds = {k: v for k, v in memo["bounds"].items()}
                filtered_folders = {k: next(p for p in (wrapped / k).iterdir() if p.is_dir() and p.name.startswith("DefineSprite_")) for k in chosen_filtered}
            else:
                java_helpers = shared.PLAYER_RENDERER.split("class PlayerRenderer {", 1)[1].split(" public static void main", 1)[0]
                filtered_folders, filtered_bounds = render_filtered(wrapped, wrap_specs, source_setup=setup, java_helpers=java_helpers)

        for key in batch:
            spec = specs[key]
            sid = int(spec[0])
            rfolder = filtered_folders.get(key, folders[sid])
            rbounds = {sid: filtered_bounds[key]} if key in filtered_bounds else bounds
            empty = all(Image.open(rfolder / f"{f}.png").convert("RGBA").getchannel("A").getbbox() is None for f in spec[1])
            catalog["animations"][key] = shared.build_animation(key, spec, rbounds, previous, provenance, rfolder, allow_empty=empty)
            catalog["animations"][key]["render_profile"] = "act07_crt5_default_source"
            if key in plan.get("sparse_visual_mapping", {}):
                catalog["animations"][key]["sparse_visual_mapping"] = plan["sparse_visual_mapping"][key]
        shared.act05_publish(catalog, provenance)
        print(json.dumps({"crt5_batch": batch}), flush=True)

    # 2. Extended single-key composite animations (6609 h/diag 12f, 1192 21f, 1323 21f)
    for key in ext_keys:
        cfg = all_ext[key]
        sid = int(cfg["source_id"])
        frames = list(cfg["frames"])
        spec = (sid, frames, bool(cfg.get("loop", False)), [0.0, 0.0], None, None)
        shared.ANIMATIONS[key] = spec
        shared.FRAME_TRIM_KEYS.add(key)
        setup = _base_setup(plan, {sid})
        if "select_page" in cfg:
            setup += f"\nselectPage(swf,{sid},{int(cfg['select_page'])});"
            setup += _extend_snippet(sid, len(frames))
        elif "extend_to" in cfg:
            setup += _extend_snippet(sid, int(cfg["extend_to"]))
        sig = hashlib.sha256(json.dumps({"key": key, "cfg": cfg, "setup": setup}, sort_keys=True).encode()).hexdigest()
        folder = TASK / "crt5_render" / f"ext_{key}_{sig[:12]}"
        cache = folder / "render.json"
        if cache.is_file():
            memo = json.loads(cache.read_text(encoding="utf-8"))
            folders = {int(k): Path(v) for k, v in memo["folders"].items()}
            bounds = {int(k): v for k, v in memo["bounds"].items()}
        else:
            folders, bounds = shared.render_default_player_frames(folder, [key], source_setup=setup)
            cache.write_text(json.dumps({"signature": sig, "folders": {str(k): str(v) for k, v in folders.items()}, "bounds": bounds}), encoding="utf-8")
        source_map = {f: int(cfg.get("select_page", 1)) for f in frames}
        catalog["animations"][key] = shared.build_animation(key, spec, bounds, previous, provenance, folders[sid], source_frame_map=source_map, allow_empty=False)
        catalog["animations"][key]["render_profile"] = "act07_crt5_extended_composite"
        shared.act05_publish(catalog, provenance)
        print(json.dumps({"crt5_extended": key}), flush=True)

    catalog["render_profiles"]["act07_crt5_default_source"] = {
        "selector_pages": plan["selector_pages"],
        "independent_children_removed": plan["independent_children_removed"],
        "contract": "CRT5 Launcher main parent translation/scale baked once; overlays and world effects are source-local for native Godot scene nodes and PackedScene prefabs.",
    }
    shared.act05_publish(catalog, provenance)
    reviewed = {catalog["animations"][k]["output"]["path"] for k in keys}
    changed = [p for p, h in before.items() if p not in reviewed and shared.sha256(shared.PROJECT / p) != h]
    if changed:
        raise ValueError(f"CRT5 import changed unrelated outputs: {changed}")


def import_crt5_geometry_audio() -> None:
    shared.verify_catalog()
    rules = json.loads((shared.PROJECT / "data/act07_crt5_rules.json").read_text(encoding="utf-8"))
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    before = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    previous = before.copy()
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]

    body = json.loads(json.dumps(rules["body"]))
    catalog["source_geometry"]["act07_crt5_body"] = body
    fx = body["player_hit_fx"]
    catalog["source_geometry"]["player_hit_fx"]["crt_5"] = {
        "source_id": 4689,
        "animation": "player_hit_fx",
        "offset_px": fx["parents"]["196"]["matrix"][4:],
        "offset_by_parent": {k: v["matrix"][4:] for k, v in fx["parents"].items()},
        "source_parent": 6732,
        "source_parent_frames": [196, 197],
        "basis_and_filter_already_baked": True,
        "conversion": "Exact 6732 f196/f197 basis and glow match player_hit_fx; apply only parent translation and actor transform.",
    }
    # Register all CRT5 StartSound assets & events
    existing_by_sid = {
        int(v["source"]["character_id"]): v
        for v in catalog["audio_records"].values()
        if v.get("source", {}).get("character_id") is not None
    }
    count = 0
    for sid_key, events in rules["source_audio"].items():
        for src in events:
            sound_id = int(src["sound_id"])
            record = existing_by_sid.get(sound_id)
            if record is None:
                record = shared.act05_sound_asset(sound_id, previous, provenance)
                existing_by_sid[sound_id] = record
            else:
                provenance.append(record["source"])
            info = src["sound_info"]
            alias = src["alias"]
            ev = {
                "sprite_id": int(src["instance_clock"]),
                "frame": int(src["source_frame"]),
                "sound_id": sound_id,
                "in_point_samples_44100": int(info.get("inPoint", 0)),
                "source_sound_info": info,
                "envelope": [{"sample": int(v["pos44"]), "left": int(v["leftLevel"]), "right": int(v["rightLevel"])} for v in info.get("envelopes", [])],
            }
            if info.get("hasOutPoint") == "true":
                ev["out_point_samples_44100"] = int(info["outPoint"])
            if info.get("hasLoops") == "true":
                ev["loop_count"] = int(info["loopCount"])
            catalog["audio"]["sfx"][alias] = record["path"]
            catalog["audio_records"][alias] = record
            catalog["audio_events"][alias] = ev
            count += 1

    # Register missing shared enemy/status StartSound events (strictly additive)
    shared_enemy_sounds = [
        ("air_hit_marker", 3889, 2, 3880, {"type": "SOUNDINFO", "hasEnvelope": "true", "hasInPoint": "false", "hasLoops": "false", "hasOutPoint": "false", "reserved": "0", "syncNoMultiple": "true", "syncStop": "false"}),
        ("enemy_freeze", 3895, 2, 3894, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "false", "inPoint": "20400", "reserved": "0", "syncNoMultiple": "true", "syncStop": "false"}),
        ("boss7176_freeze", 7167, 2, 3894, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "false", "inPoint": "19600", "reserved": "0", "syncNoMultiple": "true", "syncStop": "false"}),
        ("enemy7437_freeze", 7424, 2, 3894, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "false", "inPoint": "20000", "reserved": "0", "syncNoMultiple": "true", "syncStop": "false"}),
        ("c4_attach_2", 3917, 2, 347, {"type": "SOUNDINFO", "hasEnvelope": "true", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "true", "inPoint": "6900", "outPoint": "14300", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"}),
        ("c4_attach_3", 3917, 3, 347, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "true", "inPoint": "7000", "outPoint": "16281", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"}),
        ("c4_attach_4", 3917, 4, 347, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "true", "hasLoops": "false", "hasOutPoint": "true", "inPoint": "6800", "outPoint": "16884", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"}),
        ("enemy_bleed", 4003, 2, 4002, {"type": "SOUNDINFO", "hasEnvelope": "false", "hasInPoint": "false", "hasLoops": "false", "hasOutPoint": "false", "reserved": "0", "syncNoMultiple": "false", "syncStop": "false"}),
    ]
    for alias, sp_id, fr_num, sound_id, info in shared_enemy_sounds:
        record = existing_by_sid.get(sound_id)
        if record is None:
            record = shared.act05_sound_asset(sound_id, previous, provenance)
            existing_by_sid[sound_id] = record
        else:
            provenance.append(record["source"])
        ev = {
            "sprite_id": sp_id,
            "frame": fr_num,
            "sound_id": sound_id,
            "in_point_samples_44100": int(info.get("inPoint", 0)),
            "source_sound_info": info,
            "envelope": [],
        }
        if info.get("hasOutPoint") == "true":
            ev["out_point_samples_44100"] = int(info["outPoint"])
        catalog["audio"]["sfx"][alias] = record["path"]
        catalog["audio_records"][alias] = record
        catalog["audio_events"][alias] = ev
        count += 1

    shared.act05_publish(catalog, provenance)
    changed = [p for p, h in before.items() if shared.sha256(shared.PROJECT / p) != h]
    if changed:
        raise ValueError(f"CRT5 geometry/audio changed unrelated outputs: {changed}")
    print(json.dumps({"crt5_audio_events": count, "crt5_body_clips": len(body["clips"]), "existing_outputs_unchanged": len(before)}))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--crt5-ui", action="store_true")
    parser.add_argument("--crt5-animations", nargs="+")
    parser.add_argument("--crt5-geometry", action="store_true")
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()
    if args.all:
        import_crt5_ui()
        import_crt5_animations(["all"])
        import_crt5_geometry_audio()
    elif args.crt5_ui:
        import_crt5_ui()
    elif args.crt5_animations:
        import_crt5_animations(args.crt5_animations)
    elif args.crt5_geometry:
        import_crt5_geometry_audio()
    else:
        parser.error("Select --crt5-ui, --crt5-animations, --crt5-geometry, or --all")


if __name__ == "__main__":
    main()
