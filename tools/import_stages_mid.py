"""Reproducible Stage 3-6 (Mid-Mainline) asset importer for Leba Godot 4.6.3.

Derives all Stage 3-6 maps, props, hazards, CLEAR icons, 9 enemy animation atlases,
SourceAnimation .tres resources, and all 3 BGM + 20 SFX audio files strictly from the
read-only workspace sources (../leba/雷巴的冒险EX.swf, ../res/external/BGM/, ../res/sounds/).

Strictly writes ONLY to:
  - assets/atlases/stages_mid/
  - assets/audio/stages_mid/
  - generated/animations/stages_mid/
  - data/patches/stages_mid_import_manifest.json

Never modifies data/asset_catalog.json, content/index.tres, content/flow.tres,
project.godot, scripts/main.gd, or scripts/combat/battle.gd.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from PIL import Image, __version__ as PILLOW_VERSION

PROJECT = Path(__file__).resolve().parents[1]
WORKSPACE = PROJECT.parent
SOURCES = WORKSPACE / "res"
SWF = WORKSPACE / "leba" / "雷巴的冒险EX.swf"
FFDEC = WORKSPACE / "tools" / "swf" / "vendor" / "ffdec"
EXPECTED_SWF_SHA256 = "afef4c43153780e9140eca7234b5af26c4a751596efefeb071d35428435a909d"

ATLAS_DIR = PROJECT / "assets" / "atlases" / "stages_mid"
AUDIO_DIR = PROJECT / "assets" / "audio" / "stages_mid"
ANIM_DIR = PROJECT / "generated" / "animations" / "stages_mid"
MANIFEST_PATH = PROJECT / "data" / "patches" / "stages_mid_import_manifest.json"

# Assigned BGM (3) and SFX (20) from GAP_REPORT.md for @worker-stages-mid
ASSIGNED_BGM = [
    ("stage3_5_town", "7599.mp3"),
    ("stage4_alley", "7810.mp3"),
    ("stage6_sky", "8156.mp3"),
]

ASSIGNED_SFX = [
    ("enemy7497_crazy_10", "7_10.mp3", 7),
    ("enemy7497_crazy_40", "8_40.mp3", 8),
    ("enemy7497_slash", "7487.mp3", 7487),
    ("enemy7782_f14", "7708.mp3", 7708),
    ("enemy7782_hit", "7719.mp3", 7719),
    ("enemy7782_slam", "7729.mp3", 7729),
    ("enemy7782_net", "7734.mp3", 7734),
    ("enemy7782_pound", "7745.mp3", 7745),
    ("enemy7782_mount", "7754.mp3", 7754),
    ("enemy7782_combo", "7765.mp3", 7765),
    ("enemy_heavy_slam", "564.mp3", 564),
    ("enemy_exorcist_swing", "7824.mp3", 7824),
    ("enemy7960_throw_a", "7923.mp3", 7923),
    ("enemy7960_throw_b", "7926.mp3", 7926),
    ("enemy7960_summon", "7943.mp3", 7943),
    ("enemy8045_pounce", "7982.mp3", 7982),
    ("enemy8132_step", "8104.mp3", 8104),
    ("enemy8132_lance", "8108.mp3", 8108),
    ("enemy8243_slash", "8217.mp3", 8217),
    ("enemy8160_elite_strike", "8309.mp3", 8309),
]

# All shared player avatar/limb/weapon selector sprites found inside the 9 enemies' subtrees.
# In AS2 they check `if (this._target.indexOf("일") != -1)`, so for every enemy ("적") they stay on page 1.
# Also hide `wing` and `전펙` inside sprite 3588 (identical to import_runtime_assets.py).
GLOBAL_FREEZE_PAGE1 = [
    23, 24, 3572, 3588, 3602, 3610, 3631, 3632, 3674, 3678, 3679,
    3773, 3774, 3785, 3786, 3807, 3808, 5191, 5201,
]

# Render job specs:
# Each job defines a chain of (parent_sprite_id, parent_frame, child_sprite_id) placements
# cloned verbatim from the SWF so FFDec renders at the exact Flash vector transform into outer space.
# If chain is empty, renders `sprite_id` directly at identity.
RENDER_JOBS = [
    # --- Stage 3-6 Maps, Props, Hazards & CLEAR Icons ---
    {"key": "map_7478", "sprite_id": 7478, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "map_7679", "sprite_id": 7679, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "map_1442", "sprite_id": 1442, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "map_8086", "sprite_id": 8086, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "prop_7684", "sprite_id": 7684, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "prop_1441", "sprite_id": 1441, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "clear_icon_7670", "sprite_id": 7670, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "clear_icon_7817", "sprite_id": 7817, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "clear_icon_8058", "sprite_id": 8058, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "clear_icon_8181", "sprite_id": 8181, "chain": [], "frames": [1], "kind": "texture"},
    {"key": "fx_7600", "sprite_id": 7600, "chain": [], "frames": list(range(1, 52)), "kind": "anim", "loop": False},
    {"key": "fx_7616", "sprite_id": 7616, "chain": [], "frames": list(range(1, 11)), "kind": "anim", "loop": False},
    {"key": "fx_7913", "sprite_id": 7913, "chain": [], "frames": list(range(1, 11)), "kind": "anim", "loop": False},
    {"key": "prop_8159", "sprite_id": 8159, "chain": [], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 7497 (Stage 3 Swordsman, inner 7494, air 7496) ---
    {"key": "e7497_main", "sprite_id": 7494, "chain": [(7497, 1, 7494)],
     "frames": [1, *range(5, 25), *range(25, 64), *range(67, 78)], "kind": "multi",
     "clips": {
         "enemy7497_idle": ([1], True),
         "enemy7497_attack": (list(range(5, 25)), False),
         "enemy7497_ranged": ([*range(25, 56), *range(67, 78)], False),
         "enemy7497_hit": (list(range(56, 64)), False),
     }},
    {"key": "enemy7497_move", "sprite_id": 7481, "chain": [(7497, 1, 7494), (7494, 2, 7481)], "frames": list(range(1, 11)), "kind": "anim", "loop": True},
    {"key": "enemy7497_frozen", "sprite_id": 7488, "chain": [(7497, 1, 7494), (7494, 64, 7489), (7489, 1, 7488)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7497_dead", "sprite_id": 7492, "chain": [(7497, 1, 7494), (7494, 65, 7492)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7497_evade", "sprite_id": 7493, "chain": [(7497, 1, 7494), (7494, 66, 7493)], "frames": list(range(1, 36)), "kind": "anim", "loop": False},
    {"key": "enemy7497_air", "sprite_id": 7496, "chain": [(7497, 2, 7496)], "omit": [7422], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 7657 (Stage 3 Boss Achilles, inner 7646, air 7656) ---
    {"key": "e7657_main", "sprite_id": 7646, "chain": [(7657, 1, 7646)],
     "frames": [1, *range(5, 157)], "kind": "multi",
     "clips": {
         "enemy7657_idle": ([1], True),
         "enemy7657_combo": (list(range(5, 48)), False),
         "enemy7657_slash_grab": (list(range(48, 75)), False),
         "enemy7657_ranged": (list(range(75, 96)), False),
         "enemy7657_burst": (list(range(96, 136)), False),
         "enemy7657_hazard_cast": (list(range(136, 151)), False),
         "enemy7657_hit": (list(range(151, 157)), False),
     }},
    {"key": "enemy7657_move", "sprite_id": 7630, "chain": [(7657, 1, 7646), (7646, 2, 7630)], "frames": list(range(1, 11)), "kind": "anim", "loop": True},
    {"key": "enemy7657_frozen", "sprite_id": 7642, "chain": [(7657, 1, 7646), (7646, 157, 7643), (7643, 1, 7642)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7657_dead", "sprite_id": 7644, "chain": [(7657, 1, 7646), (7646, 158, 7644)], "frames": list(range(1, 7)), "kind": "anim", "loop": False},
    {"key": "enemy7657_evade", "sprite_id": 7645, "chain": [(7657, 1, 7646), (7646, 159, 7645)], "frames": list(range(1, 32)), "kind": "anim", "loop": False},
    {"key": "enemy7657_air", "sprite_id": 7656, "chain": [(7657, 2, 7656)], "omit": [7422], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 7782 (Stage 4 Boss Terica, inner 7772, air 7781) ---
    {"key": "e7782_main", "sprite_id": 7772, "chain": [(7782, 1, 7772)],
     "frames": [1, *range(5, 231)], "kind": "multi",
     "clips": {
         "enemy7782_idle": ([1], True),
         "enemy7782_melee": (list(range(5, 50)), False),
         "enemy7782_grab_slam": (list(range(50, 90)), False),
         "enemy7782_net_pull": (list(range(90, 142)), False),
         "enemy7782_mount_pummel": (list(range(142, 219)), False),
         "enemy7782_hit": (list(range(219, 231)), False),
     }},
    {"key": "enemy7782_move", "sprite_id": 7700, "chain": [(7782, 1, 7772), (7772, 2, 7700)], "frames": list(range(1, 17)), "kind": "anim", "loop": True},
    {"key": "enemy7782_frozen", "sprite_id": 7768, "chain": [(7782, 1, 7772), (7772, 231, 7769), (7769, 1, 7768)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7782_evade", "sprite_id": 7770, "chain": [(7782, 1, 7772), (7772, 232, 7770)], "frames": list(range(1, 31)), "kind": "anim", "loop": False},
    {"key": "enemy7782_dead", "sprite_id": 7771, "chain": [(7782, 1, 7772), (7772, 233, 7771)], "frames": list(range(1, 11)), "kind": "anim", "loop": False},
    {"key": "enemy7782_air", "sprite_id": 7781, "chain": [(7782, 2, 7781)], "omit": [7766], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 7887 (Stage 5 Exorcist Mob, inner 7877, air 7886) ---
    {"key": "e7887_main", "sprite_id": 7877, "chain": [(7887, 1, 7877)],
     "frames": [1, *range(5, 57), *range(59, 111)], "kind": "multi",
     "clips": {
         "enemy7887_idle": ([1], True),
         "enemy7887_melee": (list(range(5, 51)), False),
         "enemy7887_ranged": (list(range(59, 111)), False),
         "enemy7887_hit": (list(range(51, 57)), False),
     }},
    {"key": "enemy7887_move", "sprite_id": 7822, "chain": [(7887, 1, 7877), (7877, 2, 7822)], "frames": list(range(1, 9)), "kind": "anim", "loop": True},
    {"key": "enemy7887_frozen", "sprite_id": 7826, "chain": [(7887, 1, 7877), (7877, 57, 7827), (7827, 1, 7826)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7887_dead", "sprite_id": 7828, "chain": [(7887, 1, 7877), (7877, 58, 7828)], "frames": list(range(1, 6)), "kind": "anim", "loop": False},
    {"key": "enemy7887_air", "sprite_id": 7886, "chain": [(7887, 2, 7886)], "omit": [7422], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 7960 (Stage 5 Boss Garder, inner 7948, air 7959) ---
    {"key": "e7960_main", "sprite_id": 7948, "chain": [(7960, 1, 7948)],
     "frames": [1, *range(5, 42), *range(50, 175), *range(226, 232), *range(234, 356)], "kind": "multi",
     "clips": {
         "enemy7960_idle": ([1], True),
         "enemy7960_melee1": (list(range(5, 42)), False),
         "enemy7960_grab_throw": (list(range(50, 116)), False),
         "enemy7960_frenzy_slam": (list(range(116, 175)), False),
         "enemy7960_hit": (list(range(226, 232)), False),
         "enemy7960_cyclone_cut": (list(range(234, 303)), False),
         "enemy7960_summon": (list(range(303, 331)), False),
         "enemy7960_melee2": (list(range(331, 356)), False),
     }},
    {"key": "enemy7960_move", "sprite_id": 7631, "chain": [(7960, 1, 7948), (7948, 2, 7631)], "frames": list(range(1, 9)), "kind": "anim", "loop": True},
    {"key": "enemy7960_frozen", "sprite_id": 7940, "chain": [(7960, 1, 7948), (7948, 232, 7941), (7941, 1, 7940)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7960_dead", "sprite_id": 7942, "chain": [(7960, 1, 7948), (7948, 233, 7942)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy7960_evade", "sprite_id": 7947, "chain": [(7960, 1, 7948), (7948, 356, 7947)], "frames": list(range(1, 32)), "kind": "anim", "loop": False},
    {"key": "enemy7960_air", "sprite_id": 7959, "chain": [(7960, 2, 7959)], "omit": [7422], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 8045 (Stage 5 Hyunmoo Black Dog) ---
    {"key": "e8045_main", "sprite_id": 8045, "chain": [],
     "frames": [1, *range(6, 139)], "kind": "multi", "allow_empty": True,
     "clips": {
         "enemy8045_dormant": ([1], True),
         "enemy8045_pounce": (list(range(6, 34)), False),
         "enemy8045_bite_pin": (list(range(34, 139)), False),
     }},
    {"key": "enemy8045_idle", "sprite_id": 7977, "chain": [(8045, 2, 7977)], "frames": list(range(1, 11)), "kind": "anim", "loop": True},
    {"key": "enemy8045_move", "sprite_id": 7981, "chain": [(8045, 3, 7981)], "frames": list(range(1, 15)), "kind": "anim", "loop": True},

    # --- Enemy 8132 & 8160 (Stage 6 Sky Soldier / Elite, shared inner 8130 & air 8131) ---
    {"key": "e8132_main", "sprite_id": 8130, "chain": [(8132, 1, 8130)],
     "frames": [1, *range(5, 106)], "kind": "multi",
     "clips": {
         "enemy8132_idle": ([1], True),
         "enemy8132_melee": (list(range(5, 41)), False),
         "enemy8132_ranged_dash": (list(range(41, 66)), False),
         "enemy8132_follow_thrust": (list(range(66, 101)), False),
         "enemy8132_hit": (list(range(101, 106)), False),
     }},
    {"key": "enemy8132_move", "sprite_id": 8105, "chain": [(8132, 1, 8130), (8130, 2, 8105)], "frames": list(range(1, 19)), "kind": "anim", "loop": True},
    {"key": "enemy8132_frozen", "sprite_id": 8126, "chain": [(8132, 1, 8130), (8130, 106, 8127), (8127, 1, 8126)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy8132_dead", "sprite_id": 8128, "chain": [(8132, 1, 8130), (8130, 107, 8128)], "frames": list(range(1, 5)), "kind": "anim", "loop": False},
    {"key": "enemy8132_evade", "sprite_id": 8129, "chain": [(8132, 1, 8130), (8130, 108, 8129)], "frames": list(range(1, 41)), "kind": "anim", "loop": False},
    {"key": "enemy8132_air", "sprite_id": 8131, "chain": [(8132, 2, 8131)], "omit": [8125], "frames": [1, 2], "kind": "anim", "loop": False},

    # --- Enemy 8243 (Stage 6 Boss Sky Guardian Lividens, inner 8231, air 8242, aura 8233) ---
    {"key": "e8243_main", "sprite_id": 8231, "chain": [(8243, 1, 8231)],
     "frames": [1, *range(5, 244)], "kind": "multi",
     "clips": {
         "enemy8243_idle": ([1], True),
         "enemy8243_melee": (list(range(5, 36)), False),
         "enemy8243_guard": (list(range(36, 101)), False),
         "enemy8243_counter": (list(range(101, 197)), False),
         "enemy8243_ranged_dash": (list(range(197, 223)), False),
         "enemy8243_timer_special": (list(range(223, 239)), False),
         "enemy8243_hit": (list(range(239, 244)), False),
     }},
    {"key": "enemy8243_move", "sprite_id": 8189, "chain": [(8243, 1, 8231), (8231, 2, 8189)], "frames": list(range(1, 11)), "kind": "anim", "loop": True},
    {"key": "enemy8243_frozen", "sprite_id": 8228, "chain": [(8243, 1, 8231), (8231, 244, 8229), (8229, 1, 8228)], "frames": list(range(1, 8)), "kind": "anim", "loop": False},
    {"key": "enemy8243_dead", "sprite_id": 8230, "chain": [(8243, 1, 8231), (8231, 245, 8230)], "frames": list(range(1, 5)), "kind": "anim", "loop": False},
    {"key": "enemy8243_air", "sprite_id": 8242, "chain": [(8243, 2, 8242)], "omit": [7422], "frames": [1, 2], "kind": "anim", "loop": False},
    {"key": "enemy8243_aura", "sprite_id": 8233, "chain": [(8243, 1, 8233)], "frames": list(range(1, 9)), "kind": "anim", "loop": False, "allow_empty": True},
]


MID_RENDERER_JAVA = r'''
import java.io.*;
import java.util.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.*;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class MidRenderer {
 static void selectPage(SWF swf, int id, int selected) throws Exception {
  DefineSpriteTag s = (DefineSpriteTag) swf.getCharacter(id);
  List<Tag> tags = new ArrayList<>();
  int frame = 1;
  for (Tag t : s.getTags()) {
   if (t instanceof ShowFrameTag) { if (frame++ == selected) break; continue; }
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
  DefineSpriteTag sprite = (DefineSpriteTag) swf.getCharacter(parent);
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

 static PlaceObjectTypeTag findPlacement(SWF swf, int parentId, int targetFrame, int childId) throws Exception {
  DefineSpriteTag parent = (DefineSpriteTag) swf.getCharacter(parentId);
  int f = 1;
  PlaceObjectTypeTag found = null;
  for (Tag t : parent.getTags()) {
   if (t instanceof ShowFrameTag) {
    if (f == targetFrame && found != null) return found;
    f++;
   } else if (t instanceof PlaceObjectTypeTag) {
    PlaceObjectTypeTag p = (PlaceObjectTypeTag) t;
    if (p.getCharacterId() == childId && f <= targetFrame) {
     found = p;
    }
   }
  }
  if (found == null) throw new IllegalStateException("Placement not found: " + parentId + " F" + targetFrame + " -> " + childId);
  return found;
 }

 static DefineSpriteTag wrapWithPlacement(SWF swf, PlaceObjectTypeTag sourcePlace, int innerSpriteId, int frameCount) throws Exception {
  DefineSpriteTag w = new DefineSpriteTag(swf);
  w.setCharacterId(swf.getNextCharacterId());
  PlaceObject2Tag p = new PlaceObject2Tag(swf);
  p.placeFlagHasCharacter = true;
  p.characterId = innerSpriteId;
  p.depth = 1;
  if (sourcePlace.getMatrix() != null) {
   p.placeFlagHasMatrix = true;
   p.matrix = new MATRIX(sourcePlace.getMatrix());
  } else {
   p.placeFlagHasMatrix = true;
   p.matrix = new MATRIX();
  }
  w.addTag(p);
  for (int i = 0; i < frameCount; i++) w.addTag(new ShowFrameTag(swf));
  w.setFrameCount(frameCount);
  swf.addTag(w);
  swf.updateCharacters();
  w.resetTimeline();
  w.setModified(true);
  return w;
 }

 static void applyEnemySelectorFreeze(SWF swf, int[] globalFreeze) throws Exception {
  for (int fid : globalFreeze) {
   if (swf.getCharacter(fid) instanceof DefineSpriteTag) {
    selectPage(swf, fid, 1);
   }
  }
  // Hide hidden player-only wing/aura layers inside shared torso 3588
  if (swf.getCharacter(3588) instanceof DefineSpriteTag) {
   DefineSpriteTag s3588 = (DefineSpriteTag) swf.getCharacter(3588);
   for (Tag t : s3588.getTags().toArrayList()) {
    if (t instanceof PlaceObjectTypeTag) {
     String nm = ((PlaceObjectTypeTag) t).getInstanceName();
     if ("wing".equals(nm) || "\uc804\ud399".equals(nm)) s3588.removeTag(t);
    }
   }
   s3588.resetTimeline();
   s3588.setModified(true);
  }
 }

 public static void main(String[] args) throws Exception {
  String swfPath = args[0];
  File outRoot = new File(args[1]);
  File specFile = new File(args[2]);
  int[] globalFreeze = new int[]{23,24,3572,3588,3602,3610,3631,3632,3674,3678,3679,3773,3774,3785,3786,3807,3808,5191,5201};
  List<String> lines = new ArrayList<>();
  try (BufferedReader br = new BufferedReader(new FileReader(specFile))) {
   String line;
   while ((line = br.readLine()) != null) {
    line = line.trim();
    if (!line.isEmpty()) lines.add(line);
   }
  }
  SWF swfNormal = new SWF(new FileInputStream(swfPath), false);
  applyEnemySelectorFreeze(swfNormal, globalFreeze);

  for (String line : lines) {
   // Format: key|spriteId|chain(p:f:c,...)|omit(id,...)|freeze(id,...)|frames(1,2,3...)
   String[] parts = line.split("\\|", -1);
   String key = parts[0];
   int spriteId = Integer.parseInt(parts[1]);
   String chainStr = parts[2];
   String omitStr = parts[3];
   String framesStr = parts[5];

   SWF swf;
   if (!omitStr.isEmpty()) {
    swf = new SWF(new FileInputStream(swfPath), false);
    applyEnemySelectorFreeze(swf, globalFreeze);
   } else {
    swf = swfNormal;
   }

   if (!omitStr.isEmpty()) {
    String[] oParts = omitStr.split(",");
    int[] omitIds = new int[oParts.length];
    for (int i = 0; i < oParts.length; i++) omitIds[i] = Integer.parseInt(oParts[i]);
    omitChildren(swf, spriteId, omitIds);
   }

   List<Integer> frameIndices = new ArrayList<>();
   int maxFrame = 1;
   for (String fs : framesStr.split(",")) {
    int fn = Integer.parseInt(fs);
    if (fn > maxFrame) maxFrame = fn;
    frameIndices.add(fn - 1);
   }

   int targetId = spriteId;
   if (!chainStr.isEmpty()) {
    String[] steps = chainStr.split(",");
    // Apply chain from innermost to outermost!
    for (int i = steps.length - 1; i >= 0; i--) {
     String[] s = steps[i].split(":");
     int pId = Integer.parseInt(s[0]);
     int pFr = Integer.parseInt(s[1]);
     int cId = Integer.parseInt(s[2]);
     PlaceObjectTypeTag place = findPlacement(swf, pId, pFr, cId);
     DefineSpriteTag w = wrapWithPlacement(swf, place, targetId, maxFrame);
     targetId = w.getCharacterId();
    }
   }

   swf.clearAllCache();
   DefineSpriteTag target = (DefineSpriteTag) swf.getCharacter(targetId);
   target.resetTimeline();
   RECT b = target.getTimeline().getDisplayRectWithFilters();
   System.out.printf("BOUNDS %s %d %d %d %d%n", key, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
   File outDir = new File(outRoot, key);
   outDir.mkdirs();
   new FrameExporter().exportSpriteFrames(
    null, outDir.getAbsolutePath(), swf, targetId, frameIndices, 1,
    new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null
   );
  }
 }
}
'''


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_swf_integrity() -> None:
    if not SWF.is_file():
        raise FileNotFoundError(f"SWF missing: {SWF}")
    actual = sha256(SWF)
    if actual != EXPECTED_SWF_SHA256:
        raise RuntimeError(f"SWF sha256 mismatch: {actual} != {EXPECTED_SWF_SHA256}")


def run_ffdec_jobs(temp_dir: Path, jobs: list[dict]) -> tuple[dict[str, Path], dict[str, list[int]]]:
    java_path = temp_dir / "MidRenderer.java"
    java_path.write_text(MID_RENDERER_JAVA, encoding="utf-8")
    spec_lines = []
    for job in jobs:
        chain_s = ",".join(f"{p}:{f}:{c}" for p, f, c in job.get("chain", []))
        omit_s = ",".join(str(x) for x in job.get("omit", []))
        freeze_s = ",".join(str(x) for x in job.get("freeze", []))
        frames_s = ",".join(str(x) for x in job["frames"])
        spec_lines.append(f"{job['key']}|{job['sprite_id']}|{chain_s}|{omit_s}|{freeze_s}|{frames_s}")
    spec_path = temp_dir / "jobs.txt"
    spec_path.write_text("\n".join(spec_lines) + "\n", encoding="utf-8")

    out_root = temp_dir / "rendered"
    out_root.mkdir(parents=True, exist_ok=True)
    cp = str(FFDEC / "ffdec.jar") + os.pathsep + str(FFDEC / "lib" / "*")
    cmd = ["java", "-Xmx3g", "-Djava.awt.headless=true", "-cp", cp, str(java_path), str(SWF), str(out_root), str(spec_path)]
    res = subprocess.run(cmd, cwd=WORKSPACE, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0:
        raise RuntimeError(f"MidRenderer failed (rc={res.returncode}):\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}")

    bounds: dict[str, list[int]] = {}
    for line in res.stdout.splitlines():
        if line.startswith("BOUNDS "):
            parts = line.split()
            bounds[parts[1]] = [int(x) for x in parts[2:6]]

    folders: dict[str, Path] = {}
    for job in jobs:
        key = job["key"]
        sub = out_root / key
        # FFDec creates a DefineSprite_<id> folder inside out_root/key
        sprite_dirs = [p for p in sub.iterdir() if p.is_dir()]
        if len(sprite_dirs) != 1:
            raise RuntimeError(f"Expected 1 rendered folder for {key}, found {sprite_dirs}")
        folders[key] = sprite_dirs[0]
        if key not in bounds:
            raise RuntimeError(f"Missing BOUNDS output for {key}")
    return folders, bounds


def pack_animation(clip_key: str, frames_list: list[int], loop: bool, folder: Path, rect_twips: list[int], sprite_id: int, allow_empty: bool = False) -> dict:
    imgs = []
    size = None
    for fnum in frames_list:
        p = folder / f"{fnum}.png"
        if not p.is_file():
            raise FileNotFoundError(f"Missing rendered frame {fnum} for {clip_key}: {p}")
        with Image.open(p) as im:
            rgba = im.convert("RGBA")
            rgba.load()
        if size is not None and rgba.size != size:
            raise ValueError(f"Canvas size mismatch in {clip_key}: {rgba.size} != {size}")
        size = rgba.size
        imgs.append(rgba)

    expected_w = max(1, math.ceil((rect_twips[2] - rect_twips[0]) / 20.0))
    expected_h = max(1, math.ceil((rect_twips[3] - rect_twips[1]) / 20.0))
    if size != (expected_w, expected_h):
        # Allow 1px rounding tolerance only if zero-bounds empty sprite
        if not (allow_empty and (rect_twips[2] - rect_twips[0]) <= 0):
            raise ValueError(f"Bounds mismatch for {clip_key}: img={size} vs expected={(expected_w, expected_h)} rect={rect_twips}")

    crops = []
    any_opaque = False
    for im in imgs:
        bb = im.getchannel("A").getbbox()
        if bb is not None:
            any_opaque = True
            crops.append(bb)
        else:
            crops.append((0, 0, 1, 1))
    if not any_opaque and not allow_empty:
        raise ValueError(f"All frames transparent for {clip_key}")

    pad = 2
    max_w = 4096
    sx = sy = row_h = atlas_w = 0
    placements = []
    for crop in crops:
        w = crop[2] - crop[0] + pad * 2
        h = crop[3] - crop[1] + pad * 2
        if w > max_w:
            raise ValueError(f"Frame wider than {max_w} in {clip_key}: {w}")
        if sx + w > max_w:
            sx = 0
            sy += row_h
            row_h = 0
        placements.append((sx + pad, sy + pad))
        sx += w
        row_h = max(row_h, h)
        atlas_w = max(atlas_w, sx)
    atlas_h = sy + row_h
    if atlas_h > 4096:
        raise ValueError(f"Atlas exceeds 4096px height for {clip_key}: {atlas_w}x{atlas_h}")

    atlas = Image.new("RGBA", (max(1, atlas_w), max(1, atlas_h)), (0, 0, 0, 0))
    descriptors = []
    for fnum, im, crop, (px, py) in zip(frames_list, imgs, crops, placements):
        atlas.paste(im.crop(crop), (px, py))
        pivot = [
            round(-rect_twips[0] / 20.0 - crop[0], 6),
            round(-rect_twips[1] / 20.0 - crop[1], 6),
        ]
        bb = im.getchannel("A").getbbox()
        if bb is not None:
            alpha_bounds = [
                round(bb[0] - crop[0] - pivot[0], 6),
                round(bb[1] - crop[1] - pivot[1], 6),
                round(float(bb[2] - bb[0]), 6),
                round(float(bb[3] - bb[1]), 6),
            ]
        else:
            alpha_bounds = [0.0, 0.0, 0.0, 0.0]
        descriptors.append({
            "region": [float(px), float(py), float(crop[2] - crop[0]), float(crop[3] - crop[1])],
            "pivot": pivot,
            "source_frame": float(fnum),
            "alpha_bounds": alpha_bounds,
        })

    ATLAS_DIR.mkdir(parents=True, exist_ok=True)
    out_png = ATLAS_DIR / f"{clip_key}.png"
    atlas.save(out_png, compress_level=9)
    res_png = "res://" + out_png.relative_to(PROJECT).as_posix()

    # Write SourceAnimation .tres
    ANIM_DIR.mkdir(parents=True, exist_ok=True)
    out_tres = ANIM_DIR / f"{clip_key}.tres"
    frames_gd = format_gd_array_of_dicts(descriptors)
    tres_content = (
        '[gd_resource type="Resource" format=3]\n\n'
        '[ext_resource type="Script" path="res://scripts/content/source_animation.gd" id="1_sa"]\n'
        f'[ext_resource type="Texture2D" path="{res_png}" id="2_tex"]\n\n'
        '[resource]\n'
        'script = ExtResource("1_sa")\n'
        f'identifier = "{clip_key}"\n'
        'texture = ExtResource("2_tex")\n'
        'parent_scale = Vector2(1, 1)\n'
        f'frames = Array[Dictionary]({frames_gd})\n'
        f'source = "stages_mid FFDec sprite {sprite_id}; exact outer-space registration baked."\n'
    )
    out_tres.write_text(tres_content, encoding="utf-8")

    return {
        "texture": res_png,
        "animation_tres": "res://" + out_tres.relative_to(PROJECT).as_posix(),
        "fps": 25,
        "loop": loop,
        "frames": descriptors,
        "source_sprite_id": sprite_id,
        "source_bounds_twips": rect_twips,
        "atlas_size": [atlas.width, atlas.height],
        "sha256": sha256(out_png),
    }


def store_single_texture(key: str, folder: Path, rect_twips: list[int], sprite_id: int) -> dict:
    p = folder / "1.png"
    with Image.open(p) as im:
        rgba = im.convert("RGBA")
        rgba.load()
    crop = rgba.getchannel("A").getbbox()
    if crop is None:
        raise ValueError(f"Empty single texture: {key}")
    cropped = rgba.crop(crop)
    ATLAS_DIR.mkdir(parents=True, exist_ok=True)
    out_png = ATLAS_DIR / f"{key}.png"
    cropped.save(out_png, compress_level=9)
    pivot = [
        round(-rect_twips[0] / 20.0 - crop[0], 6),
        round(-rect_twips[1] / 20.0 - crop[1], 6),
    ]
    res_png = "res://" + out_png.relative_to(PROJECT).as_posix()
    return {
        "path": res_png,
        "region": [0, 0, cropped.width, cropped.height],
        "pivot": pivot,
        "source_sprite_id": sprite_id,
        "source_bounds_twips": rect_twips,
        "union_crop": list(crop),
        "size": [cropped.width, cropped.height],
        "sha256": sha256(out_png),
    }


def format_gd_value(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        if isinstance(v, float) and v.is_integer():
            return f"{v:.1f}"
        return repr(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(format_gd_value(x) for x in v) + "]"
    if isinstance(v, dict):
        items = [f'{json.dumps(k, ensure_ascii=False)}: {format_gd_value(val)}' for k, val in sorted(v.items())]
        return "{\n" + ",\n".join(items) + "\n}"
    raise TypeError(type(v))


def format_gd_array_of_dicts(items: list[dict]) -> str:
    return "[" + ", ".join(format_gd_value(d) for d in items) + "]"


def import_audio() -> dict:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    music = {}
    sfx = {}
    records = {}

    for alias, filename in ASSIGNED_BGM:
        src = SOURCES / "external" / "BGM" / filename
        if not src.is_file():
            raise FileNotFoundError(f"Missing BGM source: {src}")
        dst = AUDIO_DIR / filename
        shutil.copy2(src, dst)
        res_path = "res://" + dst.relative_to(PROJECT).as_posix()
        music[alias] = res_path
        records[alias] = {
            "path": res_path,
            "kind": "bgm",
            "source_path": src.relative_to(WORKSPACE).as_posix(),
            "sha256": sha256(dst),
            "bytes": dst.stat().st_size,
        }

    for alias, filename, sid in ASSIGNED_SFX:
        src = SOURCES / "sounds" / filename
        if not src.is_file():
            raise FileNotFoundError(f"Missing SFX source: {src}")
        dst = AUDIO_DIR / filename
        shutil.copy2(src, dst)
        res_path = "res://" + dst.relative_to(PROJECT).as_posix()
        sfx[alias] = res_path
        records[alias] = {
            "path": res_path,
            "kind": "sfx",
            "sound_id": sid,
            "source_path": src.relative_to(WORKSPACE).as_posix(),
            "sha256": sha256(dst),
            "bytes": dst.stat().st_size,
        }

    return {"music": music, "sfx": sfx, "records": records}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audio-only", action="store_true")
    parser.add_argument("--graphics-only", action="store_true")
    args = parser.parse_args()

    ensure_swf_integrity()
    manifest = {
        "schema_version": 1,
        "track": "stages_mid",
        "source_swf": {"path": SWF.relative_to(WORKSPACE).as_posix(), "sha256": EXPECTED_SWF_SHA256},
        "conversion_environment": {"ffdec": "26.2.1", "pillow": PILLOW_VERSION},
        "textures": {},
        "animations": {},
        "audio": {"music": {}, "sfx": {}, "records": {}},
    }
    if MANIFEST_PATH.is_file() and (args.audio_only or args.graphics_only):
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))

    if not args.graphics_only:
        manifest["audio"] = import_audio()
        print(f"Imported audio: {len(manifest['audio']['music'])} BGM + {len(manifest['audio']['sfx'])} SFX")

    if not args.audio_only:
        with tempfile.TemporaryDirectory(prefix="leba_stages_mid_") as td:
            folders, bounds = run_ffdec_jobs(Path(td), RENDER_JOBS)
            for job in RENDER_JOBS:
                key = job["key"]
                kind = job["kind"]
                sid = job["sprite_id"]
                rect = bounds[key]
                folder = folders[key]
                if kind == "texture":
                    manifest["textures"][key] = store_single_texture(key, folder, rect, sid)
                elif kind == "anim":
                    manifest["animations"][key] = pack_animation(
                        key, job["frames"], bool(job.get("loop", False)), folder, rect, sid, bool(job.get("allow_empty", False))
                    )
                elif kind == "multi":
                    for clip_key, (clip_frames, clip_loop) in job["clips"].items():
                        manifest["animations"][clip_key] = pack_animation(
                            clip_key, clip_frames, clip_loop, folder, rect, sid, bool(job.get("allow_empty", False))
                        )
        print(f"Imported graphics: {len(manifest['textures'])} textures + {len(manifest['animations'])} animations")

    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Manifest written: {MANIFEST_PATH}")


if __name__ == "__main__":
    main()
