extends SceneTree
## Dedicated verification suite for @worker-avatars-ui:
## - crt_0..crt_4 full avatars (av2..av6) & Jar Head lossless swap/restore
## - WingAnimator 25Hz 3-frame cycle (act08_wing_f1/f2/f3.png)
## - Title UI polish (no white square, no SaveMessage/Logo overlap)
## - Lobby BG.jpg mounting & 3 UI SFX (3063/3277/3282) playback via GameUI + AudioDirector
## - Intermission unified warehouse (real pama_stones, 36 weapons + 24 ornaments, live stats, pure intents)
## - Difficulty TowerMode dynamic enable + select_difficulty("tower") / start_tower(true) + char unlock sync
## - AudioDirector SWF SOUNDINFO (InPoint, OutPoint cutoff, LoopCount, Envelope, syncNoMultiple, syncStop)

const ContentDB = preload("res://scripts/core/content_db.gd")
const Progression = preload("res://scripts/core/progression.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const AvatarSwapper = preload("res://scripts/combat/visuals/avatar_swapper.gd")
const WingAnimator = preload("res://scripts/combat/visuals/wing_animator.gd")
const AudioDirector = preload("res://scripts/services/audio_director.gd")
const GameUIScene = preload("res://scenes/ui/game_ui.tscn")
const ShowcaseScene = preload("res://scenes/combat/avatars_wing_showcase.tscn")

var _checks: Array[Dictionary] = []
var _intents: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(name: String, cond: bool, detail: String = "") -> void:
	_checks.append({"name": name, "passed": cond, "detail": detail})
	if not cond:
		push_error("[FAIL] %s %s" % [name, detail])


func _on_intent(action: String, value: Variant) -> void:
	_intents.append({"action": action, "value": value})


func _has_intent(action: String, expected: Variant = "__ANY__") -> bool:
	for row: Dictionary in _intents:
		if str(row.action) != action:
			continue
		if typeof(expected) == TYPE_STRING and str(expected) == "__ANY__":
			return true
		if row.value == expected:
			return true
	return false


func _run() -> void:
	var db := ContentDB.new()
	_check("content_db loads cleanly", db.load_all())

	await _test_avatars_and_jar_head(db)
	_test_wing_animator(db)
	await _test_showcase_scene()
	await _test_title_lobby_tower_and_sfx(db)
	await _test_unified_warehouse(db)
	await _test_audio_sound_info()

	var failures := _checks.filter(func(r: Dictionary) -> bool: return not bool(r.passed)).size()
	print("AVATARS_UI_TESTS_RESULT " + JSON.stringify({"checks": _checks.size(), "failures": failures}))
	if failures > 0:
		for r: Dictionary in _checks:
			if not bool(r.passed):
				print("  FAIL: %s (%s)" % [r.name, r.detail])
	quit(0 if failures == 0 else 1)


func _test_avatars_and_jar_head(db: ContentDB) -> void:
	var patch_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/patches/patch_avatars_ui.json"))
	var patch_anims: Dictionary = patch_data.get("animations", {})
	var total_loaded := 0
	for anim_key: String in patch_anims:
		var data := AvatarSwapper.load_avatar_animation(anim_key, db.assets)
		if not data.is_empty() and not data.get("frames", []).is_empty() and data.get("texture", null) != null:
			total_loaded += 1
	_check("all 200 crt_0..4 avatar animations in patch_avatars_ui.json load from .tres",
		total_loaded == 200, "got=%d / %d" % [total_loaded, patch_anims.size()])

	for crt_idx in range(5):
		var cid := "crt_%d" % crt_idx
		var actor := Combatant.new()
		root.add_child(actor)
		actor.configure(cid, "player", db.characters[cid], db.assets)
		actor.set_action("idle")
		var base_idle := str(actor.definition.actions.idle.animation)

		var swapper := AvatarSwapper.new()
		actor.add_child(swapper)
		swapper.bind(actor, db.assets)

		for slot in [2, 3, 4, 5, 6]:
			var prefix := "crt%d_av%d_" % [crt_idx, slot]
			var slot_count := 0
			for anim_key: String in patch_anims:
				if anim_key.begins_with(prefix):
					var data := AvatarSwapper.load_avatar_animation(anim_key, db.assets)
					if not data.is_empty() and data.get("texture", null) != null:
						slot_count += 1
			_check("%s av%d all 8 core animations load from .tres" % [cid, slot], slot_count == 8, "got=%d" % slot_count)

			var applied := swapper.refresh_equipment_visuals({"avatar_id": slot, "visual_avatar_id": slot})
			var want_idle := "crt%d_av%d_idle" % [crt_idx, slot]
			_check("%s av%d runtime swap applies cleanly" % [cid, slot],
				applied and swapper.current_avatar_id() == slot and swapper.get_swapped_action_count() >= 5 and str(actor.definition.actions.idle.animation) == want_idle)

		# Jar head check
		var jar_ok := swapper.apply_jar_head()
		var expected_jar := 3 if crt_idx == 0 else 5
		_check("%s apply_jar_head resolves slot %d" % [cid, expected_jar],
			jar_ok and swapper.is_jar_head() and swapper.current_avatar_id() == expected_jar)

		# Lossless restore check
		var restored := swapper.restore_default()
		_check("%s restore_default restores original base animation losslessly" % cid,
			restored and swapper.current_avatar_id() == 1 and not swapper.is_jar_head() and str(actor.definition.actions.idle.animation) == base_idle)

		actor.queue_free()
	await process_frame


func _test_wing_animator(db: ContentDB) -> void:
	var wing := WingAnimator.new()
	wing.use_process_clock = false
	wing.ticks_per_frame = 3
	root.add_child(wing)
	_check("WingAnimator loads all 3 wing frames (including orphan act08_wing_f3.png)", wing.configure() and wing.get_frame_count() == 3)
	var seen_paths: Array[String] = []
	var seen_textures: Array[Texture2D] = []
	for step_i in range(4):
		seen_paths.append(wing.get_frame_path())
		seen_textures.append(wing.texture)
		wing.step_tick(3)
	_check("WingAnimator cycles f1 -> f2 -> f3 -> f1 at 25Hz",
		seen_paths[0].ends_with("act08_wing_f1.png")
		and seen_paths[1].ends_with("act08_wing_f2.png")
		and seen_paths[2].ends_with("act08_wing_f3.png")
		and seen_paths[3].ends_with("act08_wing_f1.png")
		and seen_textures[0] != null and seen_textures[1] != null and seen_textures[2] != null
		and seen_textures[0] != seen_textures[1] and seen_textures[1] != seen_textures[2])

	# Verify _process clock mode advances cleanly at 25Hz
	wing.reset()
	wing.use_process_clock = true
	wing._process(0.12) # 3 ticks @ 25Hz
	_check("WingAnimator _process 25Hz SourceClock advances to f2 after 0.12s", wing.get_frame_index() == 1)

	# Verify sync_to_actor visibility rules
	var actor := Combatant.new()
	root.add_child(actor)
	actor.configure("crt_2", "player", db.characters["crt_2"], db.assets)
	actor.set_action("idle")
	wing.sync_to_actor(actor, {"wing": true, "visual_avatar_id": 6})
	_check("WingAnimator visible when wing cheat enabled on crt_2", wing.visible)
	wing.sync_to_actor(actor, {"wing": false, "visual_avatar_id": 6})
	_check("WingAnimator hidden when wing cheat disabled", not wing.visible)
	actor.queue_free()
	wing.queue_free()


func _test_showcase_scene() -> void:
	var showcase := ShowcaseScene.instantiate()
	root.add_child(showcase)
	await process_frame
	_check("avatars_wing_showcase spawns 10 actors and 5 live wing animators",
		showcase._actors.size() == 10 and showcase._wings.size() == 5 and showcase._swappers.size() == 10)
	var before_idx: int = showcase._wings[0].get_frame_index()
	showcase._process(0.10) # > 2 ticks -> advances wing frame
	_check("avatars_wing_showcase advances wings in real time", showcase._wings[0].get_frame_index() != before_idx)
	showcase.queue_free()
	await process_frame


func _test_title_lobby_tower_and_sfx(db: ContentDB) -> void:
	var prog := Progression.new()
	var profile := {
		"progress": {"gold": 5000, "clear_cubes": 200, "pama_stones": 15, "difficulty_level": 2, "tower_clears": 0},
		"settings": {"volume": 0.8, "auto_save": false, "auto_quality": false},
		"selection": {"character_id": "crt_0", "difficulty_id": "expert"},
		"inventory": {},
		"equipment": {},
		"quests": {},
		"cheats": {},
	}
	prog.normalize(profile)

	var audio := AudioDirector.new()
	root.add_child(audio)
	audio.configure(db.assets.audio)
	audio.set_volume(0.0)

	var ui := GameUIScene.instantiate()
	root.add_child(ui)
	ui.configure(db.assets)
	ui.set_audio_director(audio)
	ui.intent.connect(_on_intent)

	# 1. Title UI polish
	ui.show_title(profile, "已读取存档。", false)
	await process_frame
	var title_page: Control = ui._pages.get_node("title")
	var music_btn := title_page.get_node("MusicToggle") as Button
	var gold_lbl := title_page.get_node("Gold") as Label
	var save_lbl := title_page.get_node("SaveMessage") as Label
	var start_btn := title_page.get_node("Start") as Button
	var normal_sb := music_btn.get_theme_stylebox("normal")
	_check("Title MusicToggle uses flat styled button (no white placeholder texture)",
		music_btn.visible and not (normal_sb is StyleBoxTexture) and music_btn.text == "♪ 音乐")
	ui.show_title(profile, "已读取存档。", true)
	_check("Title MusicToggle updates text when muted", music_btn.text == "♪ 静音")
	var dnf_logo_rect := Rect2(165.0, 355.0, 266.0, 45.0)
	_check("Title SaveMessage does not overlap DNF logo or Start button",
		not save_lbl.get_rect().intersects(dnf_logo_rect) and not save_lbl.get_rect().intersects(start_btn.get_rect()))
	_check("Title MusicToggle does not overlap Gold label", not music_btn.get_rect().intersects(gold_lbl.get_rect()))

	# 2. Lobby BG.jpg verification across lobby_menu, characters, difficulty
	for page_name: String in ["lobby_menu", "characters", "difficulty"]:
		var pg: Control = ui._pages.get_node(page_name)
		var clip := pg.get_node_or_null("ExternalBgClip") as Control
		var bg := pg.get_node_or_null("ExternalBgClip/ExternalLobbyBG") as TextureRect
		var ok := clip != null and bg != null and bg.texture != null and bg.texture.resource_path == "res://assets/ui/act08/lobby_bg.jpg"
		var stage_pos := (clip.position + bg.position) if (clip != null and bg != null) else Vector2.ZERO
		_check("%s mounts lobby_bg.jpg at Flash (1.3, -0.05) below y=42 bar" % page_name,
			ok and clip.clip_contents and is_equal_approx(clip.position.y, 42.0) and stage_pos.distance_to(Vector2(1.3, -0.05)) < 0.1)

	# 3. Character unlock sync (Story vs Training)
	ui.show_characters(db.characters, "crt_0", profile)
	_check("Story lobby locks crt_4 and crt_5 initially",
		ui.get_button("Character_crt_4").disabled and ui.get_button("Character_crt_5").disabled)
	ui.show_training_characters(db.characters, "crt_0", profile)
	_check("Training lobby keeps crt_4 and crt_5 clickable with synced locked story hint",
		not ui.get_button("Character_crt_4").disabled and not ui.get_button("Character_crt_5").disabled
		and "未解锁" in ui.get_button("Character_crt_4").tooltip_text)

	profile.inventory["unlock_crt4"] = 1
	profile.inventory["unlock_crt5"] = 1
	ui.show_characters(db.characters, "crt_4", profile)
	_check("Story lobby unlocks crt_4 and crt_5 when inventory flags set",
		not ui.get_button("Character_crt_4").disabled and not ui.get_button("Character_crt_5").disabled)
	ui.show_training_characters(db.characters, "crt_4", profile)
	_check("Training lobby tooltip syncs unlocked story status",
		"故事已解锁" in ui.get_button("Character_crt_4").tooltip_text and "故事已解锁" in ui.get_button("Character_crt_5").tooltip_text)

	# Also verify cheat unlock consistency
	var cheat_profile := profile.duplicate(true)
	cheat_profile.inventory["unlock_crt4"] = 0
	cheat_profile.inventory["unlock_crt5"] = 0
	cheat_profile.cheats["xiaozhiche_active"] = true
	ui.show_characters(db.characters, "crt_5", cheat_profile)
	_check("Story lobby respects xiaozhiche cheat unlock consistently",
		not ui.get_button("Character_crt_4").disabled and not ui.get_button("Character_crt_5").disabled)

	# 4. Difficulty TowerMode dynamic enable & intents
	ui.show_difficulty(db.difficulties, profile, true)
	var tower_btn: BaseButton = ui.get_button("TowerMode")
	_check("TowerMode disabled when tower_unlocked is false", tower_btn != null and tower_btn.disabled)

	var tower_profile := profile.duplicate(true)
	tower_profile["tower_unlocked"] = true
	ui.show_difficulty(db.difficulties, tower_profile, true)
	tower_btn = ui.get_button("TowerMode")
	_check("TowerMode enabled when profile.tower_unlocked == true", tower_btn != null and not tower_btn.disabled)
	_intents.clear()
	tower_btn.pressed.emit()
	_check("TowerMode emits select_difficulty('tower') and start_tower(true)",
		_has_intent("select_difficulty", "tower") and _has_intent("start_tower", true))

	var patap_profile := profile.duplicate(true)
	patap_profile.progress["patap"] = 2
	ui.show_difficulty(db.difficulties, patap_profile, true)
	_check("TowerMode enabled when progress.patap > 1", not ui.get_button("TowerMode").disabled)

	# 5. 3 UI SFX playback via GameUI + AudioDirector
	ui.ui_sfx_history.clear()
	ui.show_shop(profile, "crt_0", "", 8, 0, "craft_crt0", "")
	var craft_btn: BaseButton = ui.get_button("CraftConfirm")
	_check("CraftConfirm button reachable", craft_btn != null)
	if craft_btn != null:
		craft_btn.pressed.emit()
	_check("CraftConfirm plays ui_craft_hammer (3063.mp3)", "ui_craft_hammer" in ui.ui_sfx_history)

	ui.ui_sfx_history.clear()
	ui.show_shop(profile, "crt_0", "合成成功：武器", 8, 5, "", "")
	_check("Craft success popup plays ui_result_fanfare (3277.mp3)", "ui_result_fanfare" in ui.ui_sfx_history)

	ui.ui_sfx_history.clear()
	ui.show_shop(profile, "crt_0", "", 7, 0, "", "开罐获得：史诗戒指！")
	_check("Pot result modal plays ui_pot_reveal (3282.mp3) with SWF SOUNDINFO",
		"ui_pot_reveal" in ui.ui_sfx_history and audio.active_sound_info_count() >= 1)

	ui.ui_sfx_history.clear()
	ui.show_intermission({"title": "中转", "next_stage": "root_15"}, {"earned_gold": 100, "source_ticks": 50})
	_check("Intermission triggers ui_result_fanfare (3277.mp3)", "ui_result_fanfare" in ui.ui_sfx_history)

	ui.ui_sfx_history.clear()
	ui.show_result("victory", {"earned_gold": 200, "source_ticks": 100}, {"title": "测试关卡", "next_stage": ""})
	_check("Victory settlement triggers ui_result_fanfare (3277.mp3)", "ui_result_fanfare" in ui.ui_sfx_history)

	ui.ui_sfx_history.clear()
	ui.show_quests(profile, 4, "日常任务奖励已领取！")
	_check("Quest reward claim triggers ui_result_fanfare (3277.mp3)", "ui_result_fanfare" in ui.ui_sfx_history)

	ui.queue_free()
	audio.queue_free()
	await process_frame


func _test_unified_warehouse(db: ContentDB) -> void:
	var prog := Progression.new()
	var profile := {
		"progress": {"gold": 88888, "clear_cubes": 350, "pama_stones": 42, "difficulty_level": 4, "tower_clears": 1},
		"settings": {"volume": 0.8, "auto_save": false, "auto_quality": false},
		"selection": {"character_id": "crt_0", "difficulty_id": "expert"},
		"inventory": {},
		"equipment": {},
		"quests": {},
		"cheats": {},
	}
	prog.normalize(profile)
	# Give owned weapon + necklace + bracelet + ring + equipped items
	profile.inventory["w_crt0_1"] = 1
	profile.inventory["n_1"] = 1
	profile.inventory["b_8"] = 1
	profile.inventory["haring"] = 1
	profile.equipment.weapons["crt_0"] = 2
	profile.equipment.bracelets["crt_0"] = 8 # +20 HP + no_knockback
	profile.equipment.rings["crt_0"] = 1     # +10 HP + +1 speed
	profile.equipment.avatars["crt_0"] = 6   # +3 speed + +5 flat damage

	var ui := GameUIScene.instantiate()
	root.add_child(ui)
	ui.configure(db.assets)
	ui.intent.connect(_on_intent)

	# Verify all warehouse_2..8 scenes load UnifiedWarehousePanel
	var pages_node: Node = ui.source_menu.get_node_or_null("Pages")
	var all_wh_have_unified := pages_node != null
	if pages_node != null:
		for pg_i in range(2, 9):
			var wh_node: Node = pages_node.get_node_or_null("warehouse_%d" % pg_i)
			if wh_node == null or wh_node.get_node_or_null("UnifiedWarehousePanel") == null:
				all_wh_have_unified = false
	_check("all warehouse_2..8 scenes include UnifiedWarehousePanel", all_wh_have_unified)

	var snapshot := {"storage_page": 2, "character_id": "crt_0", "profile": profile.duplicate(true)}
	var snapshot_copy := snapshot.duplicate(true)
	ui.show_source_overlay("storage", snapshot, "root_41")
	await process_frame

	# Real pama_stones display (no hardcoded "0")
	_check("SourceMenu displays real pama_stones=42 (no hardcoded 0)",
		ui.source_menu.storage_fields.pama_stones.text == "42" and "42" in ui.source_menu.storage_fields.pama_stones.tooltip_text)

	# Infinite currency formatting
	var inf_snap := snapshot.duplicate(true)
	inf_snap.profile.cheats["infinite_currency"] = true
	ui.show_source_overlay("storage", inf_snap, "root_41")
	_check("SourceMenu formats pama_stones/gold/clear_cubes as ∞ under infinite_currency",
		ui.source_menu.storage_fields.pama_stones.text == "∞"
		and ui.source_menu.storage_fields.gold.text == "∞"
		and ui.source_menu.storage_fields.clear_cubes.text == "∞")

	# Restore normal snapshot and verify full 36 weapons + 24 ornaments + live stats + unidirectional intents
	ui.show_source_overlay("storage", snapshot, "root_41")
	await process_frame
	var total_weapons := 0
	var total_ornaments := 0
	for t in range(2, 6):
		total_weapons += ui.source_menu.get_unified_items(t).size()
	for t in range(6, 9):
		total_ornaments += ui.source_menu.get_unified_items(t).size()
	_check("Unified warehouse covers all 36 weapons and 24 ornaments",
		total_weapons == 36 and total_ornaments == 24, "w=%d o=%d" % [total_weapons, total_ornaments])

	var stats_body: Label = ui.source_menu._active_page.get_node("UnifiedWarehousePanel/LeftWing/StatsBody")
	_check("Unified warehouse renders live character combat bonuses (HP +30, 防击退, 固伤 +5)",
		"HP +30" in stats_body.text and "固伤 +5" in stats_body.text and "防击退" in stats_body.text)

	# Test weapon equip intent without mutating profile
	_intents.clear()
	var w_btn: Button = ui.source_menu.unified_buttons.get("uslot_0")
	_check("Owned weapon USlot_0 is clickable", w_btn != null and not w_btn.disabled)
	if w_btn != null:
		w_btn.pressed.emit()
	_check("Clicking weapon emits storage_equip_item without mutating supplied profile",
		_has_intent("storage_equip_item") and snapshot == snapshot_copy)

	# Test switching to Necklace tab (6), clicking owned necklace, choosing crt_2
	_intents.clear()
	var tab6: Button = ui.source_menu.unified_buttons.get("unified_tab_6")
	tab6.pressed.emit()
	_check("Clicking UnifiedTab_6 switches category and emits storage_unified_tab(6)",
		ui.source_menu.unified_tab == 6 and _has_intent("storage_unified_tab", 6))
	var n_btn: Button = ui.source_menu.unified_buttons.get("uslot_0")
	_check("Owned necklace USlot_0 is enabled on tab 6", n_btn != null and not n_btn.disabled)
	n_btn.pressed.emit()
	_check("Clicking ornament opens choice popup and emits storage_ornament_choose",
		_has_intent("storage_ornament_choose") and ui.source_menu.unified_buttons.has("uchoose_crt_2"))
	ui.source_menu.unified_buttons["uchoose_crt_2"].pressed.emit()
	var equip_payload: Dictionary = _intents[-1].value
	_check("Choosing ornament character emits storage_equip_item for necklaces/crt_2 without profile mutation",
		_intents[-1].action == "storage_equip_item" and equip_payload.get("category") == "necklaces"
		and equip_payload.get("family") == "crt_2" and snapshot == snapshot_copy)

	# Test unequip & open_full_warehouse intents
	ui.source_menu.set_unified_tab(7) # Bracelets (crt_0 has slot 8 equipped)
	_intents.clear()
	var eq0: Button = ui.source_menu.unified_buttons.get("uequip_crt_0")
	_check("Equipped bracelet slot UEquip_crt_0 is enabled", eq0 != null and not eq0.disabled)
	eq0.pressed.emit()
	_check("Clicking UEquip_crt_0 emits storage_unequip_item for bracelets/crt_0",
		_has_intent("storage_unequip_item", {"category": "bracelets", "family": "crt_0"}))

	_intents.clear()
	ui.source_menu.unified_buttons["open_full_warehouse"].pressed.emit()
	_check("Clicking OpenFullWarehouseBtn emits open_full_warehouse('intermission')",
		_has_intent("open_full_warehouse", "intermission") and snapshot == snapshot_copy)

	ui.queue_free()
	await process_frame


func _test_audio_sound_info() -> void:
	var audio := AudioDirector.new()
	root.add_child(audio)
	audio.set_volume(1.0)

	# Create a clean synthetic 3.0s WAV stream for deterministic InPoint/OutPoint/Loop/Envelope tests
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 44100
	wav.stereo = false
	var pcm := PackedByteArray()
	pcm.resize(44100 * 3)
	wav.data = pcm

	# 1. Parse + Envelope interpolation check
	var raw_info := {
		"hasInPoint": "true",
		"inPoint": "22050",     # 0.50s
		"hasOutPoint": "true",
		"outPoint": "44100",    # 1.00s -> segment duration = 0.50s
		"hasLoops": "true",
		"loopCount": "2",
		"hasEnvelope": "true",
		"envelopeRecords": [
			{"pos44": 0, "leftLevel": 32768, "rightLevel": 32768},
			{"pos44": 22050, "leftLevel": 16384, "rightLevel": 16384},
			{"pos44": 44100, "leftLevel": 8192, "rightLevel": 8192},
		],
	}
	var parsed := AudioDirector.parse_sound_info(raw_info)
	_check("AudioDirector.parse_sound_info parses InPoint/OutPoint/LoopCount/Envelope accurately",
		bool(parsed.has_in_point) and is_equal_approx(float(parsed.in_seconds), 0.5)
		and bool(parsed.has_out_point) and is_equal_approx(float(parsed.out_seconds), 1.0)
		and int(parsed.loop_count) == 2
		and (parsed.envelope as Array).size() == 3)

	var gain_start := AudioDirector.evaluate_envelope(parsed.envelope, 0.0)
	var gain_mid := AudioDirector.evaluate_envelope(parsed.envelope, 0.25) # halfway 0..22050 -> 0.75
	var gain_half := AudioDirector.evaluate_envelope(parsed.envelope, 0.5) # 22050 -> 0.50
	var gain_end := AudioDirector.evaluate_envelope(parsed.envelope, 1.0)  # 44100 -> 0.25
	_check("AudioDirector.evaluate_envelope interpolates linear SWF envelope levels",
		is_equal_approx(gain_start, 1.0) and absf(gain_mid - 0.75) < 0.01
		and absf(gain_half - 0.5) < 0.01 and absf(gain_end - 0.25) < 0.01)

	# 2. OutPoint cutoff & LoopCount runtime stepping
	var ok_play := audio.play_stream_with_sound_info(wav, raw_info, "test_loop_clip")
	_check("play_stream_with_sound_info starts voice and registers active SOUNDINFO state",
		ok_play and audio.active_sound_info_count() == 1)
	var st0 := audio.get_voice_state(0)
	_check("SOUNDINFO starts with loop_count==2, remaining_loops==1, in_seconds==0.5",
		bool(st0.get("active", false)) and int(st0.get("loop_count", 0)) == 2
		and int(st0.get("remaining_loops", -1)) == 1 and is_equal_approx(float(st0.get("in_seconds", 0.0)), 0.5))

	# Step 0.30s -> still in loop 1, envelope attenuated below 1.0
	audio.step_sound_info(0.30)
	var st1 := audio.get_voice_state(0)
	_check("Envelope attenuates linear gain during playback",
		bool(st1.get("active", false)) and float(st1.get("env_gain", 1.0)) < 0.8 and int(st1.get("remaining_loops", -1)) == 1)

	# Step another 0.25s (total 0.55s >= 0.50s segment) -> triggers loop #2 restart!
	audio.step_sound_info(0.25)
	var st2 := audio.get_voice_state(0)
	_check("OutPoint + LoopCount triggers loop #2 restart (remaining_loops == 0, loops_completed == 1)",
		bool(st2.get("active", false)) and int(st2.get("remaining_loops", -1)) == 0 and int(st2.get("loops_completed", 0)) == 1)

	# Step 0.55s -> exhausts loop #2 and stops playback cleanly!
	audio.step_sound_info(0.55)
	var st3 := audio.get_voice_state(0)
	_check("OutPoint stops voice cleanly after LoopCount exhausted",
		not bool(st3.get("active", true)) and bool(st3.get("truncated_by_out_point", false)) and audio.active_sound_info_count() == 0)

	# 3. syncNoMultiple & syncStop
	var ok1 := audio.play_stream_with_sound_info(wav, {"syncNoMultiple": true, "hasOutPoint": true, "outPoint": 88200}, "unique_alias")
	var ok2 := audio.play_stream_with_sound_info(wav, {"syncNoMultiple": true, "hasOutPoint": true, "outPoint": 88200}, "unique_alias")
	_check("syncNoMultiple prevents duplicate concurrent voice for same alias",
		ok1 and ok2 and audio.active_sound_info_count() == 1)

	var ok_stop := audio.play_stream_with_sound_info(wav, {"syncStop": true}, "unique_alias")
	_check("syncStop stops active voice for matching alias",
		ok_stop and audio.active_sound_info_count() == 0)

	# 4. Real imported 3 UI MP3 streams play cleanly via play_stream_with_sound_info
	var ui_sfx_loaded := true
	for mp3_path: String in [
		"res://assets/audio/ui_extra/ui_3063.mp3",
		"res://assets/audio/ui_extra/ui_3277.mp3",
		"res://assets/audio/ui_extra/ui_3282.mp3",
	]:
		var s := load(mp3_path) as AudioStream
		if s == null:
			ui_sfx_loaded = false
		else:
			if not audio.play_stream_with_sound_info(s, {"hasOutPoint": true, "outPoint": 79488}, mp3_path.get_file()):
				ui_sfx_loaded = false
	_check("All 3 imported UI MP3 SFX load and play through AudioDirector SOUNDINFO", ui_sfx_loaded)

	audio.queue_free()
	await process_frame
