"""ACT08 strictly additive UI, item icon, avatar, wing, and CRT5 Avatar6 importer.

Derives runtime PNG assets directly from the read-only SWF via FFDec in memory.
Never modifies any prior verified output file in godot/assets/.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
PROJECT = TOOLS.parent
sys.path.insert(0, str(TOOLS))
import import_runtime_assets as shared  # noqa: E402
import import_act07_assets as act07  # noqa: E402

ACT08_UI_DIR = shared.ASSETS / "ui" / "act08"
TASK = PROJECT / "artifacts" / "leba_act08_systems"

# Exact Flash stage offset of DefineSprite_3549 ("메인") on Root Frame 1: (-88.95, +271.40)
STAGE_3549_OFFSET = (-88.95, 271.40)

ACT08_RENDERER_JAVA = r'''
import java.io.*;
import java.util.*;
import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import javax.imageio.ImageIO;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.*;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class Act08Renderer {
 static void selectPage(SWF swf, int id, int selected) throws Exception {
  DefineSpriteTag s = (DefineSpriteTag)swf.getCharacter(id);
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

 static void omitIds(SWF swf, int parentId, Set<Integer> omitChars, boolean omitEditText) throws Exception {
  DefineSpriteTag s = (DefineSpriteTag)swf.getCharacter(parentId);
  Map<Integer, Boolean> hiddenDepth = new HashMap<>();
  for (Tag t : s.getTags().toArrayList()) {
   if (t instanceof PlaceObjectTypeTag) {
    PlaceObjectTypeTag p = (PlaceObjectTypeTag)t;
    int cid = p.getCharacterId();
    if (cid > 0) {
     boolean hide = omitChars.contains(cid);
     if (!hide && omitEditText && (swf.getCharacter(cid) instanceof DefineEditTextTag)) hide = true;
     hiddenDepth.put(p.getDepth(), hide);
    }
    if (hiddenDepth.getOrDefault(p.getDepth(), false)) s.removeTag(t);
   } else if (t instanceof RemoveObject2Tag) {
    int d = ((RemoveObject2Tag)t).depth;
    if (hiddenDepth.getOrDefault(d, false)) s.removeTag(t);
    hiddenDepth.remove(d);
   }
  }
  s.resetTimeline();
  s.setModified(true);
 }

 static DefineSpriteTag wrapButtonState(SWF swf, int buttonId, int stateIdx) throws Exception {
  // stateIdx: 0=up, 1=over, 2=down
  DefineButton2Tag btn = (DefineButton2Tag)swf.getCharacter(buttonId);
  DefineSpriteTag wrap = new DefineSpriteTag(swf);
  wrap.setCharacterId(swf.getNextCharacterId());
  int depth = 1;
  for (BUTTONRECORD r : btn.characters) {
   boolean match = (stateIdx == 0 && r.buttonStateUp) || (stateIdx == 1 && r.buttonStateOver) || (stateIdx == 2 && r.buttonStateDown);
   if (!match) continue;
   PlaceObject3Tag p = new PlaceObject3Tag(swf);
   p.characterId = r.characterId;
   p.placeFlagHasCharacter = true;
   p.depth = r.placeDepth > 0 ? r.placeDepth : depth++;
   p.matrix = new MATRIX(r.placeMatrix);
   p.placeFlagHasMatrix = true;
   if (r.colorTransform != null) { p.colorTransform = r.colorTransform; p.placeFlagHasColorTransform = true; }
   if (r.filterList != null && !r.filterList.isEmpty()) { p.surfaceFilterList = r.filterList; p.placeFlagHasFilterList = true; }
   if (r.blendMode > 0) { p.blendMode = r.blendMode; p.placeFlagHasBlendMode = true; }
   wrap.addTag(p);
  }
  wrap.addTag(new ShowFrameTag(swf));
  wrap.setFrameCount(1);
  swf.addTag(wrap);
  swf.updateCharacters();
  return wrap;
 }

 static void exportSingleFrame(SWF swf, int spriteId, int frame1Based, File outPng, String key) throws Exception {
  DefineSpriteTag spr = (DefineSpriteTag)swf.getCharacter(spriteId);
  boolean hasDrawable = false;
  for (Tag t : spr.getTags()) {
   if (t instanceof PlaceObjectTypeTag) { hasDrawable = true; break; }
  }
  if (!hasDrawable) {
   BufferedImage empty = new BufferedImage(1, 1, BufferedImage.TYPE_INT_ARGB);
   ImageIO.write(empty, "PNG", outPng);
   System.out.printf("EXPORT %s 0 0 20 20%n", key);
   return;
  }
  File tmpDir = new File(outPng.getParentFile(), "_tmp_" + key);
  tmpDir.mkdirs();
  spr.resetTimeline();
  RECT rect = spr.getTimeline().getDisplayRectWithFilters();
  swf.clearAllCache();
  new FrameExporter().exportSpriteFrames(null, tmpDir.getAbsolutePath(), swf, spriteId, Arrays.asList(frame1Based - 1), 1,
    new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
  File found = null;
  File[] listing = tmpDir.listFiles();
  if (listing != null) {
   for (File d : listing) {
    if (d.isDirectory()) {
     File f = new File(d, frame1Based + ".png");
     if (f.exists()) { found = f; break; }
     File[] sub = d.listFiles();
     if (sub != null) for (File sf : sub) if (sf.getName().endsWith(".png")) { found = sf; break; }
     if (found != null) break;
    } else if (d.getName().endsWith(".png")) {
     found = d; break;
    }
   }
  }
  if (found == null) {
   BufferedImage empty = new BufferedImage(1, 1, BufferedImage.TYPE_INT_ARGB);
   ImageIO.write(empty, "PNG", outPng);
   System.out.printf("EXPORT %s 0 0 20 20%n", key);
   return;
  }
  if (outPng.exists()) outPng.delete();
  if (!found.renameTo(outPng)) {
   BufferedImage img = ImageIO.read(found);
   ImageIO.write(img, "PNG", outPng);
  }
  System.out.printf("EXPORT %s %d %d %d %d%n", key, rect.Xmin, rect.Ymin, rect.Xmax, rect.Ymax);
 }

 static void extendTo(SWF swf, int sid, int targetFrames) throws Exception {
  DefineSpriteTag ext = (DefineSpriteTag)swf.getCharacter(sid);
  int count = 0;
  for (Tag t : ext.getTags()) if (t instanceof ShowFrameTag) count++;
  while (count < targetFrames) { ext.addTag(new ShowFrameTag(swf)); count++; }
  ext.setFrameCount(count); ext.resetTimeline(); ext.setModified(true);
 }
 public static void main(String[] args) throws Exception {
  File swfFile = new File(args[0]);
  File outDir = new File(args[1]);
  File specFile = new File(args[2]);
  outDir.mkdirs();
  List<String> lines = java.nio.file.Files.readAllLines(specFile.toPath(), java.nio.charset.StandardCharsets.UTF_8);
  SWF baseSwf = new SWF(new FileInputStream(swfFile), false);
  for (String line : lines) {
   line = line.trim();
   if (line.isEmpty() || line.startsWith("#")) continue;
   String[] parts = line.split("\\|");
   String kind = parts[0];
   String key = parts[1];
   File outPng = new File(outDir, key + ".png");
   if (kind.equals("STAGE3549")) {
    // STAGE3549|key|frame3549|shopFrameOr0|omit3549Csv|omitShopCsv
    SWF swf = new SWF(new FileInputStream(swfFile), false);
    int f3549 = Integer.parseInt(parts[2]);
    int shopF = Integer.parseInt(parts[3]);
    Set<Integer> omit3549 = new HashSet<>();
    if (parts.length > 4 && !parts[4].isEmpty()) for (String s : parts[4].split(",")) omit3549.add(Integer.parseInt(s));
    Set<Integer> omitShop = new HashSet<>();
    if (parts.length > 5 && !parts[5].isEmpty()) for (String s : parts[5].split(",")) omitShop.add(Integer.parseInt(s));
    if (shopF > 0) {
     selectPage(swf, 3548, shopF);
     if (!omitShop.isEmpty()) omitIds(swf, 3548, omitShop, true);
    }
    selectPage(swf, 3549, f3549);
    if (!omit3549.isEmpty()) omitIds(swf, 3549, omit3549, true);
    // Wrap 3549 at its exact Root Frame 1 placement (-1779, 5428 twips) clipped to 550x400 stage!
    DefineSpriteTag rootWrap = new DefineSpriteTag(swf);
    rootWrap.setCharacterId(swf.getNextCharacterId());
    // Place an invisible 550x400 bounding rect isn't needed: export 3549 and crop at exact (-1779, 5428) in Python!
    PlaceObject2Tag p = new PlaceObject2Tag(swf);
    p.characterId = 3549;
    p.placeFlagHasCharacter = true;
    p.depth = 1;
    p.matrix = new MATRIX();
    p.matrix.translateX = -1779;
    p.matrix.translateY = 5428;
    p.placeFlagHasMatrix = true;
    rootWrap.addTag(p);
    rootWrap.addTag(new ShowFrameTag(swf));
    rootWrap.setFrameCount(1);
    swf.addTag(rootWrap);
    swf.updateCharacters();
    exportSingleFrame(swf, rootWrap.getCharacterId(), 1, outPng, key);
   } else if (kind.equals("SPRITE")) {
    // SPRITE|key|spriteId|frame|omitCsv|omitEditText(0/1)
    int sid = Integer.parseInt(parts[2]);
    int fr = Integer.parseInt(parts[3]);
    String omitCsv = parts.length > 4 ? parts[4] : "";
    boolean omitET = parts.length > 5 && parts[5].equals("1");
    SWF swf = (omitCsv.isEmpty() && !omitET) ? baseSwf : new SWF(new FileInputStream(swfFile), false);
    if (!omitCsv.isEmpty() || omitET) {
     Set<Integer> omit = new HashSet<>();
     if (!omitCsv.isEmpty()) for (String s : omitCsv.split(",")) omit.add(Integer.parseInt(s));
     selectPage(swf, sid, fr);
     omitIds(swf, sid, omit, omitET);
     exportSingleFrame(swf, sid, 1, outPng, key);
    } else {
     exportSingleFrame(swf, sid, fr, outPng, key);
    }
   } else if (kind.equals("BUTTON")) {
    // BUTTON|key|buttonId|state(0=up,1=over,2=down)
    int bid = Integer.parseInt(parts[2]);
    int st = Integer.parseInt(parts[3]);
    DefineSpriteTag wrap = wrapButtonState(baseSwf, bid, st);
    exportSingleFrame(baseSwf, wrap.getCharacterId(), 1, outPng, key);
   }
  }
 }
}
'''

# Avatar 6 ("스핏압 = 6") selector page map for CRT5 Launcher + visible wing
CRT5_AV6_SELECTORS = {
    3572: 7, 3588: 8, 3597: 7, 3610: 7, 3620: 8, 3641: 7,
    3650: 7, 3659: 7, 3674: 13, 3678: 13, 3688: 7, 3694: 5, 3703: 7,
    6572: 1,
}


def build_ui_specs() -> list[tuple[str, str, bool]]:
    """Returns list of (spec_line, key, crop_to_stage_550x400)."""
    specs: list[tuple[str, str, bool]] = []

    # 1. Title screen 3549 f1 (omit interactive buttons 1562, 1598, 1603, 1634)
    specs.append(("STAGE3549|act08_title_bg|1|0|1562,1598,1603,1634|", "act08_title_bg", True))
    # 2. Lobby 3549 f3 (omit all interactive buttons, character cards, crowns, modals, gold edittext)
    lobby_omit = "1651,1656,1660,1664,1668,1672,1706,1731,1754,1759,1803,1858,1914,1925,1930,1935,1940,1944,1984,2043,2046,2728,2879,2895,2998,3000"
    specs.append((f"STAGE3549|act08_lobby_bg|3|0|{lobby_omit}|", "act08_lobby_bg", True))
    # 3. Shop 3549 f4 + 3548 frames 1..10 (omit dynamic gold 2046, popup 3098, craft 3351, pots 3418/3453, preview 3494, 3000)
    shop_omit = "3098,3351,3418,3453,3494"
    for page in range(1, 11):
        specs.append((f"STAGE3549|act08_shop_page_{page}|4|{page}|1664,2046,3021,3000|{shop_omit}", f"act08_shop_page_{page}", True))

    # 4. Shop popup 3098 frames 2..7
    for fr in range(2, 8):
        specs.append((f"SPRITE|act08_shop_popup_{fr}|3098|{fr}|1947,3092|0", f"act08_shop_popup_{fr}", False))
    # 5. Craft blueprint panels 3351 frames 2,5,8,11
    for idx, fr in enumerate([2, 5, 8, 11], start=1):
        specs.append((f"SPRITE|act08_craft_{idx}|3351|{fr}|1947|0", f"act08_craft_{idx}", False))
    # 6. Avatar hover previews 3494 frames 2..13
    for fr in range(2, 14):
        specs.append((f"SPRITE|act08_avatar_preview_{fr}|3494|{fr}||0", f"act08_avatar_preview_{fr}", False))

    # 7. Cheat Console 1634 frames 2..6 (omit backdrop ddd 1606 and EditTexts 1626/1629)
    for fr in range(2, 7):
        specs.append((f"SPRITE|act08_cheat_f{fr}|1634|{fr}|1606,1616,1625,1628,1631,1633|1", f"act08_cheat_f{fr}", False))

    # 8. Difficulty modal 2043 (f2 normal panel, f5 special panel, vertical char names 2007 f1..6)
    specs.append(("SPRITE|act08_diff_normal|2043|2|1947,1991,1994,1997,2000,2007,2014,2016,2017,2019|0", "act08_diff_normal", False))
    specs.append(("SPRITE|act08_diff_special|2043|5|1947,1991,2007,2027,2041,2042|0", "act08_diff_special", False))
    for i in range(6):
        specs.append((f"SPRITE|act08_diff_char_{i}|2007|{i+1}||0", f"act08_diff_char_{i}", False))

    # 9. Wardrobe 2879 f2 (omit backdrop 1947, close 2732, all item/avatar slots 2737..2878)
    wardrobe_omit = "1947,2732,2737,2740,2743,2746,2749,2752,2755,2758,2761,2764,2767,2770,2771,2773,2777,2779,2781,2807,2829,2850,2871,2878"
    specs.append((f"SPRITE|act08_wardrobe_bg|2879|2|{wardrobe_omit}|0", "act08_wardrobe_bg", False))
    specs.append(("SPRITE|act08_wardrobe_jar_choice|2878|3|1947,2873,2874,2875,2876,2877|0", "act08_wardrobe_jar_choice", False))

    # 10. Quests 2998 frames 2..5 (omit backdrop, dynamic status 2906, claim overlays, edittext)
    quests_omit = "1947,2898,2902,2906,2927,2930,2931,2941,2944,2949,2954,2962,2964,2976,2983,2986,2925"
    for fr in range(2, 6):
        specs.append((f"SPRITE|act08_quests_f{fr}|2998|{fr}|{quests_omit}|1", f"act08_quests_f{fr}", False))
    specs.append(("SPRITE|act08_quest_status_1|2906|1||0", "act08_quest_status_1", False))
    specs.append(("SPRITE|act08_quest_status_2|2906|2||0", "act08_quest_status_2", False))

    # 11. Save/Load Dialog 2895 frames 2..5
    specs.append(("SPRITE|act08_save_f2|2895|2|2882,2885|0", "act08_save_f2", False))
    specs.append(("SPRITE|act08_save_f3|2895|3||0", "act08_save_f3", False))
    specs.append(("SPRITE|act08_save_f4|2895|4||0", "act08_save_f4", False))
    specs.append(("SPRITE|act08_save_f5|2895|5|2894,2885|0", "act08_save_f5", False))

    # 12. Lobby Options Menu 1984 f2
    specs.append(("SPRITE|act08_lobby_menu|1984|2|1947,1954,1974,1981,1983|0", "act08_lobby_menu", False))

    # 13. Title & Lobby & Difficulty interactive buttons (up/over/down)
    btn_specs = [
        ("btn_title_start", 1562),
        ("btn_title_xiaozhiche", 1597),
        ("btn_title_author1", 1585),
        ("btn_title_author2", 1589),
        ("btn_lobby_save", 1660),
        ("btn_lobby_load", 1656),
        ("btn_lobby_warehouse", 1664),
        ("btn_lobby_wardrobe", 1672),
        ("btn_lobby_shop", 1668),
        ("btn_lobby_quests", 1651),
        ("btn_lobby_options", 1944),
        ("btn_lobby_back", 1759),
        ("btn_shop_back", 3021),
        ("btn_card_crt0", 1858),
        ("btn_card_crt1", 1803),
        ("btn_card_crt2", 1914),
        ("btn_card_crt3", 1754),
        ("btn_card_crt4", 1730),
        ("btn_card_crt4_lock", 1709),
        ("btn_card_crt5", 1705),
        ("btn_card_crt5_lock", 1681),
        ("btn_diff_expert", 2000),
        ("btn_diff_master", 1994),
        ("btn_diff_king", 1997),
        ("btn_diff_slayer", 2017),
        ("btn_diff_beast", 2019),
        ("btn_diff_training", 2027),
        ("btn_diff_tower", 2033),
        ("btn_diff_next", 2014),
        ("btn_diff_prev", 2042),
        ("btn_diff_close", 1991),
        ("btn_cheat_next", 1616),
        ("btn_cheat_ok", 1625),
        ("btn_quest_claim", 2922),
        ("btn_dialog_ok", 2882),
        ("btn_dialog_cancel", 2885),
    ]
    for prefix, bid in btn_specs:
        for st_idx, st_name in [(0, "up"), (1, "over"), (2, "down")]:
            k = f"act08_{prefix}_{st_name}"
            specs.append((f"BUTTON|{k}|{bid}|{st_idx}", k, False))

    # Master crown & title music toggle
    specs.append(("SPRITE|act08_master_crown|1919|1||0", "act08_master_crown", False))
    specs.append(("SPRITE|act08_music_on|1603|1||0", "act08_music_on", False))
    specs.append(("SPRITE|act08_music_off|1603|2||0", "act08_music_off", False))

    # 14. Item & Avatar icons (frame 2 of every Warehouse / Wardrobe slot sprite!)
    extra_cat = json.loads((PROJECT / "data" / "extra_systems_catalog.json").read_text(encoding="utf-8"))
    seen_icons: set[int] = set()
    for fam in extra_cat["weapons"].values():
        for it in fam:
            sid = int(it["icon_sprite"])
            if sid not in seen_icons:
                seen_icons.add(sid)
                specs.append((f"SPRITE|act08_icon_{sid}|{sid}|2||0", f"act08_icon_{sid}", False))
    for group in ("necklaces", "bracelets", "rings", "avatars"):
        for it in extra_cat[group]:
            sid = int(it["icon_sprite"])
            if sid not in seen_icons:
                seen_icons.add(sid)
                specs.append((f"SPRITE|act08_icon_{sid}|{sid}|2||0", f"act08_icon_{sid}", False))

    # 15. Wardrobe equipped character preview portraits (2807, 2871, 2829, 2850 frames 1..6)
    for fam_idx, sid in [(0, 2807), (1, 2871), (2, 2829), (3, 2850)]:
        for fr in range(1, 7):
            k = f"act08_wardrobe_eq_crt{fam_idx}_{fr}"
            specs.append((f"SPRITE|{k}|{sid}|{fr}||0", k, False))

    # 16. Miracle Vision glowing yellow eye (6572 f2) and universal Wing (3575 f1 & f3)
    specs.append(("SPRITE|act08_crt5_mibi_eye|6572|2||0", "act08_crt5_mibi_eye", False))
    specs.append(("SPRITE|act08_wing_f1|3575|1||0", "act08_wing_f1", False))
    specs.append(("SPRITE|act08_wing_f3|3575|3||0", "act08_wing_f3", False))

    return specs


def import_ui_assets() -> None:
    shared.verify_catalog()
    if shared.sha256(shared.SWF) != shared.EXPECTED_SWF_SHA256:
        raise ValueError("Original SWF hash mismatch")
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    before = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    previous = before.copy()
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]

    specs = build_ui_specs()
    ACT08_UI_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="leba_act08_ui_") as tmp:
        tmp_path = Path(tmp)
        java_src = tmp_path / "Act08Renderer.java"
        spec_file = tmp_path / "specs.txt"
        raw_out = tmp_path / "out"
        java_src.write_text(ACT08_RENDERER_JAVA, encoding="utf-8")
        spec_file.write_text("\n".join(row[0] for row in specs) + "\n", encoding="utf-8")
        proc = subprocess.run(
            ["java", "-Xmx3g", "-Djava.awt.headless=true",
             "-cp", str(shared.FFDEC / "ffdec.jar") + os.pathsep + str(shared.FFDEC / "lib/*"),
             str(java_src), str(shared.SWF), str(raw_out), str(spec_file)],
            check=False, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        if proc.returncode != 0:
            sys.stderr.write("JAVA STDOUT:\n" + proc.stdout + "\nJAVA STDERR:\n" + proc.stderr + "\n")
            raise RuntimeError(f"Act08Renderer failed with code {proc.returncode}")
        bounds_map: dict[str, list[int]] = {}
        for line in proc.stdout.splitlines():
            if line.startswith("EXPORT "):
                p = line.split()
                bounds_map[p[1]] = [int(p[2]), int(p[3]), int(p[4]), int(p[5])]

        outputs = {r["path"]: r for r in catalog["outputs"]}
        imported_count = 0
        for _line, key, crop_stage in specs:
            src_png = raw_out / f"{key}.png"
            b = bounds_map[key]
            with Image.open(src_png) as img:
                rgba = img.convert("RGBA")
                rgba.load()
            out_path = ACT08_UI_DIR / f"{key}.png"
            if crop_stage:
                # Stage origin (0,0) inside exported bitmap is at (-b[0]/20, -b[1]/20)
                ox = int(round(-b[0] / 20.0))
                oy = int(round(-b[1] / 20.0))
                canvas = Image.new("RGBA", (550, 400), (255, 255, 255, 255))
                canvas.paste(rgba, (-ox, -oy), rgba)
                canvas.save(out_path, compress_level=9)
                rec = shared.output_record(out_path)
                catalog["textures"][key] = {
                    "path": "res://" + out_path.relative_to(PROJECT).as_posix(),
                    "region": [0, 0, 550, 400],
                    "pivot": [0.0, 0.0],
                    "source_bounds_twips": b,
                    "conversion": "FFDec in-memory original stage render cropped to exact 550x400 stage",
                    "output": rec,
                }
            else:
                bbox = rgba.getchannel("A").getbbox()
                if bbox is None:
                    # Keep 1x1 transparent placeholder if a button state is genuinely empty in SWF
                    cropped = Image.new("RGBA", (1, 1), (0, 0, 0, 0))
                    pivot = [0.0, 0.0]
                    region = [0, 0, 1, 1]
                else:
                    cropped = rgba.crop(bbox)
                    pivot = [round(-b[0] / 20.0 - bbox[0], 6), round(-b[1] / 20.0 - bbox[1], 6)]
                    region = [0, 0, bbox[2] - bbox[0], bbox[3] - bbox[1]]
                cropped.save(out_path, compress_level=9)
                rec = shared.output_record(out_path)
                catalog["textures"][key] = {
                    "path": "res://" + out_path.relative_to(PROJECT).as_posix(),
                    "region": region,
                    "pivot": pivot,
                    "source_bounds_twips": b,
                    "conversion": "FFDec in-memory original UI/icon render; exact bounds and alpha crop",
                    "output": rec,
                }
            outputs[rec["path"]] = rec
            imported_count += 1

    catalog["outputs"] = list(outputs.values())
    shared.act05_publish(catalog, provenance)
    # Verify NO unrelated prior output changed
    new_paths = {catalog["textures"][k]["output"]["path"] for _, k, _ in specs}
    changed = [p for p, h in before.items() if p not in new_paths and shared.sha256(PROJECT / p) != h]
    if changed:
        raise ValueError(f"ACT08 UI import changed unrelated outputs: {changed}")
    print(json.dumps({"act08_ui_textures_imported": imported_count, "prior_outputs_preserved": len(before)}))


def import_crt5_avatar6_animations() -> None:
    """Import CRT5 4th-gen Avatar (스핏압=6) + Wings (wing=1) action animations (crt5_av6_*)."""
    shared.verify_catalog()
    plan = json.loads((PROJECT / "data/act07_crt5_import.json").read_text(encoding="utf-8"))
    all_normal = plan["ACT07_ANIMATIONS"]
    main_keys = [
        k for k in all_normal
        if k.startswith("crt5_") and (
            all_normal[k][4] in (6732, 6577)
            or k in ("crt5_d_fire_h", "crt5_d_fire_diag", "crt5_jump_rise", "crt5_jump_air")
        )
    ]
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    before = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    previous = before.copy()
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]
    shared.PARENT_SCALES.update({k.replace("crt5_", "crt5_av6_", 1): v for k, v in plan.get("parent_scales", {}).items() if k in main_keys})

    # Setup snippet runs AFTER import_runtime_assets' default page-1 loop, so we can re-read SWF?
    # Wait: PLAYER_RENDERER runs source_setup AFTER the FROZEN_SELECTORS loop! Let's double check!
    # Wait - if FROZEN_SELECTORS already truncated 3572..3694 to frame 1, selectPage(3588, 8) would fail unless we use our own Av6Renderer!
    # Let's render cleanly via a dedicated small Java runner that selects Avatar6 pages directly on a fresh SWF!
    av6_java = r'''
import java.io.*;
import java.util.*;
import com.jpexs.decompiler.flash.SWF;
import com.jpexs.decompiler.flash.tags.*;
import com.jpexs.decompiler.flash.tags.base.*;
import com.jpexs.decompiler.flash.types.RECT;
import com.jpexs.decompiler.flash.exporters.FrameExporter;
import com.jpexs.decompiler.flash.exporters.settings.SpriteExportSettings;
import com.jpexs.decompiler.flash.exporters.modes.SpriteExportMode;

class Crt5Av6Renderer {
 static void selectPage(SWF swf, int id, int selected) throws Exception {
  DefineSpriteTag s = (DefineSpriteTag)swf.getCharacter(id);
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
  DefineSpriteTag sprite = (DefineSpriteTag)swf.getCharacter(parent);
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
 static void holdStop(SWF swf, int sid, int stopFrame, int padTo) throws Exception {
  DefineSpriteTag hold = (DefineSpriteTag)swf.getCharacter(sid);
  int count = 0; boolean after = false;
  for (Tag t : hold.getTags().toArrayList()) {
   if (after) hold.removeTag(t);
   else if (t instanceof ShowFrameTag) { count++; if (count == stopFrame) after = true; }
  }
  while (count < padTo) { hold.addTag(new ShowFrameTag(swf)); count++; }
  hold.setFrameCount(count); hold.resetTimeline(); hold.setModified(true);
 }
 static void hideInstance(SWF swf, int sid, String instName) throws Exception {
  DefineSpriteTag s = (DefineSpriteTag)swf.getCharacter(sid);
  for (Tag t : s.getTags().toArrayList()) {
   if (t instanceof PlaceObjectTypeTag && instName.equals(((PlaceObjectTypeTag)t).getInstanceName())) s.removeTag(t);
  }
  s.resetTimeline(); s.setModified(true);
 }
 static void extendTo(SWF swf, int sid, int targetFrames) throws Exception {
  DefineSpriteTag ext = (DefineSpriteTag)swf.getCharacter(sid);
  int count = 0;
  for (Tag t : ext.getTags()) if (t instanceof ShowFrameTag) count++;
  while (count < targetFrames) { ext.addTag(new ShowFrameTag(swf)); count++; }
  ext.setFrameCount(count); ext.resetTimeline(); ext.setModified(true);
 }
 public static void main(String[] args) throws Exception {
  SWF swf = new SWF(new FileInputStream(args[0]), false);
  File outRoot = new File(args[1]);
  // 1. Freeze 3575 wing to f1 (normal wing) for 3588, and hide 전펙 (only for crt0 master)
  selectPage(swf, 3575, 1);
  // 2. Select exact 스핏압=6 pages on all 13 shared body/limb sprites (and keep wing visible on 3588 & 3620!)
  int[][] av6 = {
   {3572,7},{3588,8},{3597,7},{3610,7},{3620,8},{3641,7},
   {3650,7},{3659,7},{3674,13},{3678,13},{3688,7},{3694,5},{3703,7},{6572,1}
  };
  for (int[] pair : av6) selectPage(swf, pair[0], pair[1]);
  hideInstance(swf, 3588, "전펙");
  // Keep independent overlays removed just like normal CRT5
  omitChildren(swf, 6610, new int[]{6609});
  omitChildren(swf, 6666, new int[]{6661});
  omitChildren(swf, 6691, new int[]{6687, 6689});
  omitChildren(swf, 6729, new int[]{6716});
  int[][] holds = {
   {6590,13},{297,1},{298,8},{302,1},{787,1},{1269,1},
   {331,15},{341,8},{369,10},{412,5},{428,13},{585,7},
   {1102,21},{1186,10},{1189,9},{1191,21},{1182,20},{1322,20},
   {6700,4},{6711,19},{6716,13},{6722,21},{6728,21},
   {1062,5},{1067,15},{1069,21},{6661,14}
  };
  for (int[] h : holds) holdStop(swf, h[0], h[1], 180);
  swf.clearAllCache();
  for (int i = 2; i < args.length; i++) {
   String[] pieces = args[i].split(":");
   int sid = Integer.parseInt(pieces[0]);
   if (pieces.length >= 4) {
    selectPage(swf, sid, Integer.parseInt(pieces[2]));
    extendTo(swf, sid, Integer.parseInt(pieces[3]));
    swf.clearAllCache();
   }
   List<Integer> frames = new ArrayList<>();
   for (String f : pieces[1].split(",")) frames.add(Integer.parseInt(f) - 1);
   DefineSpriteTag spr = (DefineSpriteTag)swf.getCharacter(sid);
   spr.resetTimeline();
   RECT r = spr.getRectWithStrokes(), b = spr.getTimeline().getDisplayRectWithFilters();
   System.out.printf("BOUNDS %d %d %d %d %d %d %d %d %d%n", sid, r.Xmin, r.Ymin, r.Xmax, r.Ymax, b.Xmin, b.Ymin, b.Xmax, b.Ymax);
   File sub = new File(outRoot, "s_" + sid + (pieces.length >= 4 ? "_p" + pieces[2] : ""));
   sub.mkdirs();
   new FrameExporter().exportSpriteFrames(null, sub.getAbsolutePath(), swf, sid, frames, 1,
     new SpriteExportSettings(SpriteExportMode.PNG, 1.0, 1), null);
  }
 }
}
'''
    for offset in range(0, len(main_keys), 7):
        batch = main_keys[offset : offset + 7]
        with tempfile.TemporaryDirectory(prefix="leba_act08_av6_") as tmp:
            tmp_path = Path(tmp)
            java_src = tmp_path / "Crt5Av6Renderer.java"
            java_src.write_text(av6_java, encoding="utf-8")
            out_dir = tmp_path / "frames"
            cli_args = [
                f"{int(all_normal[k][0])}:{','.join(str(f) for f in all_normal[k][1])}"
                for k in batch
            ]
            proc = subprocess.run(
                ["java", "-Xmx3g", "-Djava.awt.headless=true",
                 "-cp", str(shared.FFDEC / "ffdec.jar") + os.pathsep + str(shared.FFDEC / "lib/*"),
                 str(java_src), str(shared.SWF), str(out_dir), *cli_args],
                check=False, capture_output=True, text=True, encoding="utf-8", errors="replace",
            )
            if proc.returncode != 0:
                sys.stderr.write("JAVA STDOUT:\n" + proc.stdout + "\nJAVA STDERR:\n" + proc.stderr + "\n")
                raise RuntimeError(f"Crt5Av6Renderer failed with code {proc.returncode}")
            bounds: dict[int, dict] = {}
            for line in proc.stdout.splitlines():
                if line.startswith("BOUNDS "):
                    v = list(map(int, line.split()[1:]))
                    bounds[v[0]] = {"stroke_twips": v[1:5], "filter_twips": v[5:9]}
            for k in batch:
                av6_key = k.replace("crt5_", "crt5_av6_", 1)
                spec = tuple(all_normal[k])
                sid = int(spec[0])
                shared.ANIMATIONS[av6_key] = spec
                shared.FRAME_TRIM_KEYS.add(av6_key)
                rfolder = next(p for p in (out_dir / f"s_{sid}").iterdir() if p.is_dir())
                empty = all(Image.open(rfolder / f"{f}.png").convert("RGBA").getchannel("A").getbbox() is None for f in spec[1])
                catalog["animations"][av6_key] = shared.build_animation(av6_key, spec, bounds, previous, provenance, rfolder, allow_empty=empty)
                catalog["animations"][av6_key]["render_profile"] = "act08_crt5_avatar6_wing"
        shared.act05_publish(catalog, provenance)
        print(json.dumps({"crt5_av6_batch": [k.replace("crt5_", "crt5_av6_", 1) for k in batch]}), flush=True)

    reviewed = {catalog["animations"][k.replace("crt5_", "crt5_av6_", 1)]["output"]["path"] for k in main_keys}
    changed = [p for p, h in before.items() if p not in reviewed and shared.sha256(PROJECT / p) != h]
    if changed:
        raise ValueError(f"CRT5 Avatar6 import changed unrelated outputs: {changed}")


def import_crt5_avatar6_gatling_only() -> None:
    """Fast-import only crt5_av6_d_fire_h and crt5_av6_d_fire_diag (sprite 6609 pages 1 & 2)."""
    shared.verify_catalog()
    all_ext = {
        "crt5_d_fire_h": {"source_id": 6609, "frames": list(range(1, 13)), "select_page": 1, "loop": True},
        "crt5_d_fire_diag": {"source_id": 6609, "frames": list(range(1, 13)), "select_page": 2, "loop": True},
    }
    catalog = json.loads(shared.CATALOG.read_text(encoding="utf-8"))
    before = {r["path"]: r["sha256"] for r in catalog["outputs"]}
    previous = before.copy()
    provenance = [shared.source_record(shared.SWF), shared.source_record(shared.SOURCES / "structure/game.xml")]
    # Reuse the same Java renderer code from import_crt5_avatar6_animations
    src_text = Path(__file__).read_text(encoding="utf-8")
    av6_java = src_text.split("av6_java = r'''", 1)[1].split("'''", 1)[0]
    reviewed: set[str] = set()
    for base_key in ("crt5_d_fire_h", "crt5_d_fire_diag"):
        cfg = all_ext[base_key]
        sid = int(cfg["source_id"])
        frames = list(cfg["frames"])
        page = int(cfg["select_page"])
        av6_key = base_key.replace("crt5_", "crt5_av6_", 1)
        spec = (sid, frames, bool(cfg.get("loop", False)), [0.0, 0.0], None, None)
        shared.ANIMATIONS[av6_key] = spec
        shared.FRAME_TRIM_KEYS.add(av6_key)
        with tempfile.TemporaryDirectory(prefix="leba_act08_av6_gat_") as tmp:
            tmp_path = Path(tmp)
            java_src = tmp_path / "Crt5Av6Renderer.java"
            java_src.write_text(av6_java, encoding="utf-8")
            out_dir = tmp_path / "frames"
            arg = f"{sid}:{','.join(str(f) for f in frames)}:{page}:{len(frames)}"
            proc = subprocess.run(
                ["java", "-Xmx3g", "-Djava.awt.headless=true",
                 "-cp", str(shared.FFDEC / "ffdec.jar") + os.pathsep + str(shared.FFDEC / "lib/*"),
                 str(java_src), str(shared.SWF), str(out_dir), arg],
                check=False, capture_output=True, text=True, encoding="utf-8", errors="replace",
            )
            if proc.returncode != 0:
                sys.stderr.write(proc.stdout + "\n" + proc.stderr + "\n")
                raise RuntimeError(f"Crt5Av6Renderer gatling failed: {proc.returncode}")
            bounds: dict[int, dict] = {}
            for line in proc.stdout.splitlines():
                if line.startswith("BOUNDS "):
                    v = list(map(int, line.split()[1:]))
                    bounds[v[0]] = {"stroke_twips": v[1:5], "filter_twips": v[5:9]}
            rfolder = next(p for p in (out_dir / f"s_{sid}_p{page}").iterdir() if p.is_dir())
            source_map = {f: page for f in frames}
            catalog["animations"][av6_key] = shared.build_animation(av6_key, spec, bounds, previous, provenance, rfolder, source_frame_map=source_map, allow_empty=False)
            catalog["animations"][av6_key]["render_profile"] = "act08_crt5_avatar6_wing"
            reviewed.add(catalog["animations"][av6_key]["output"]["path"])
        shared.act05_publish(catalog, provenance)
        print(json.dumps({"crt5_av6_gatling": av6_key}), flush=True)
    changed = [p for p, h in before.items() if p not in reviewed and shared.sha256(PROJECT / p) != h]
    if changed:
        raise ValueError(f"CRT5 Avatar6 gatling changed unrelated outputs: {changed}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ui", action="store_true")
    parser.add_argument("--crt5-av6", action="store_true")
    parser.add_argument("--crt5-av6-gatling", action="store_true")
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()
    if args.all or args.ui:
        import_ui_assets()
    if args.all or args.crt5_av6:
        import_crt5_avatar6_animations()
        import_crt5_avatar6_gatling_only()
    elif args.crt5_av6_gatling:
        import_crt5_avatar6_gatling_only()
    if not (args.all or args.ui or args.crt5_av6 or args.crt5_av6_gatling):
        parser.error("Select --ui, --crt5-av6, --crt5-av6-gatling, or --all")


if __name__ == "__main__":
    main()
