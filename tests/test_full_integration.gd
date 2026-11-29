extends SceneTree
## End-to-end integration test verifying all 6 merged swarm tracks inside real Main & Battle.
## Isolated user:// save path, deterministic 25 Hz stepping, zero mutation of formal saves.

const MainScene := preload("res://scenes/main.tscn")
const SaveStore := preload("res://scripts/services/save_store.gd")
const Progression := preload("res://scripts/core/progression.gd")
const TowerManager := preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")

var checks: Array[Dictionary] = []
var viewport: SubViewport
var app: Node


func _check(label: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"label": label, "passed": ok, "detail": detail})
	print("[%s] %s%s" % ["PASS" if ok else "FAIL", label, "" if ok or detail == null else " -> " + str(detail)])


func _manual_battle() -> Node2D:
	var b: Node2D = app.battle
	b.manual_clock = true
	b.set_physics_process(false)
	return b


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile_path := "user://full_integration/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	viewport = SubViewport.new()
	viewport.size = Vector2i(550, 400)
	viewport.disable_3d = true
	viewport.handle_input_locally = true
	root.add_child(viewport)
	app = MainScene.instantiate()
	viewport.add_child(app)
	app.set_process(false)
	app.saves = SaveStore.new(profile_path)
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.show_title()
	await process_frame

	# 1. Full ContentDB load & asset catalog completeness
	_check("ContentDB loads all 6 tracks with 0 issues",
		app.startup_ok and app.database.issues.is_empty(),
		app.database.issues)
	_check("ContentDB registers 6 characters, >=37 enemies, 64 stages & 64 stage scenes",
		app.database.characters.size() == 6
		and app.database.enemies.size() >= 37
		and app.database.stages.size() == 64
		and app.database.stage_scenes.size() == 64,
		{"chars": app.database.characters.size(), "enemies": app.database.enemies.size(), "stages": app.database.stages.size(), "scenes": app.database.stage_scenes.size()})
	_check("Asset catalog contains all 13 original BGMs and lobby BG.jpg",
		app.database.assets.audio.music.size() == 13 and app.database.assets.textures.has("act08_lobby_external_bg"),
		{"music": app.database.assets.audio.music.size(), "has_bg": app.database.assets.textures.has("act08_lobby_external_bg")})

	# 2. Mid-mainline & Late-mainline live stage entry + stepping (Stage 3, 6, 7, 8, 10)
	app.session.select_mode("story")
	app.session.select_character("crt_0")
	app.session.select_difficulty("expert")

	app.enter_battle("root_12")
	var b := _manual_battle()
	for _i in range(6):
		b.step({})
	_check("Stage 3 (root_12) enters live Battle with MidEnemySubsystem & steps cleanly",
		app.screen == "battle" and b.mid_subsystem != null and b.enemies.size() >= 1 and not b.ended,
		{"enemies": b.enemies.size(), "mid": b.mid_subsystem != null})

	app.enter_battle("root_31")
	b = _manual_battle()
	for _i in range(6):
		b.step({})
	_check("Stage 6 Boss (root_31) spawns MidEnemyController and steps cleanly",
		b.mid_subsystem != null and b.enemies.size() >= 1 and b.mid_subsystem.controllers.size() >= 1,
		{"controllers": b.mid_subsystem.controllers.size() if b.mid_subsystem != null else 0})

	app.enter_battle("root_34")
	b = _manual_battle()
	for _i in range(4):
		b.step({})
	var has_cross_8132: bool = b.enemies.any(func(e: Node2D) -> bool: return int(e.definition.get("source_id", 0)) == 8132)
	_check("Stage 7 (root_34) attaches LateStageCoordinator and spawns cross-track enemy_8132",
		is_instance_valid(b.late_coordinator) and has_cross_8132,
		{"coord": is_instance_valid(b.late_coordinator), "enemies": b.enemies.size(), "has_8132": has_cross_8132})

	app.enter_battle("root_37")
	b = _manual_battle()
	for _i in range(4):
		b.step({})
	_check("Stage 8 (root_37) attaches LateStageCoordinator and LateEnemyControllers",
		is_instance_valid(b.late_coordinator) and b._late_controllers.size() >= 2,
		{"late_ctrls": b._late_controllers.size()})

	app.enter_battle("root_70")
	b = _manual_battle()
	for _i in range(5):
		b.step({})
	_check("Stage 10 (root_70) attaches LateStageCoordinator and advances map intro",
		is_instance_valid(b.late_coordinator) and b.late_coordinator.map_frame > 1 and b.enemies.size() >= 2,
		{"map_frame": b.late_coordinator.map_frame if is_instance_valid(b.late_coordinator) else -1, "enemies": b.enemies.size()})

	# 3. Death Tower flow: lock guard -> Xiaozhiche unlock -> 1F -> 2F HP/MP carryover -> defeat->title -> 20F & F93 branching
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	_check("Locked profile blocks start_tower_run()", not app.start_tower_run())
	app.progression.apply_xiaozhiche(app.session.profile)
	_check("Xiaozhiche unlocks Death Tower", app.progression.is_tower_unlocked(app.session.profile))
	app.session.select_character("crt_0")
	_check("start_tower_run enters root_73 (Death Tower 1F) with TowerHiddenEncounterDriver",
		app.start_tower_run() and app.selected_stage == "root_73" and app.tower_manager.active and is_instance_valid(app.battle.tower_driver),
		{"stage": app.selected_stage, "active": app.tower_manager.active})
	b = _manual_battle()
	var base_f1_hp: float = float(app.database.stages.root_73.get("enemy_hps", [300.0])[0])
	_check("Death Tower uses 1.0x enemy HP multiplier (nan=6)",
		is_equal_approx(float(b.enemies[0].definition.max_hp), base_f1_hp),
		{"actual": b.enemies[0].definition.max_hp, "expected": base_f1_hp})
	# Simulate clearing 1F with 120 HP / 80 MP -> 2F should carry over 150 HP / 130 MP (+30 HP / +50 MP)
	b.player.hp = 120.0
	b.player.mp = 80.0
	b._end("victory")
	app._on_intent("continue", null)
	_check("Death Tower 1F victory advances to 2F (root_74) with +30 HP / +50 MP carryover",
		app.selected_stage == "root_74"
		and is_equal_approx(app.battle.player.hp, 150.0)
		and is_equal_approx(app.battle.player.mp, 130.0),
		{"stage": app.selected_stage, "hp": app.battle.player.hp if is_instance_valid(app.battle) else -1.0, "mp": app.battle.player.mp if is_instance_valid(app.battle) else -1.0})
	# Defeat in Death Tower returns directly to title (no retry)
	app.battle._end("defeat")
	_check("Death Tower defeat returns directly to title without retry",
		app.screen == "title" and not app.tower_manager.active,
		{"screen": app.screen, "tower_active": app.tower_manager.active})

	# Death Tower 20F (root_92) & F93 branching (normal pot vs true_ending_stage>0 -> root_94)
	app.enter_battle("root_92")
	b = _manual_battle()
	for _i in range(4):
		b.step({})
	_check("Death Tower 20F (root_92) loads Boss enemy_9838 with HP 8000",
		b.enemies.size() >= 1 and is_equal_approx(float(b.enemies[0].definition.max_hp), 8000.0) and is_instance_valid(b.tower_driver),
		{"hp": b.enemies[0].definition.max_hp if not b.enemies.is_empty() else 0.0})
	app.session.profile.progress.true_ending_stage = 0
	var clears_before := int(app.session.profile.progress.get("tower_clears", 0))
	app._open_special_stage("root_93")
	_check("F93 with true_ending_stage==0 opens Conqueror's Pot clear scene",
		app.screen == "special_stage" and app.selected_stage == "root_93" and is_instance_valid(app.active_special_scene))
	var pot_reward: Dictionary = app.active_special_scene.open_conqueror_pot(0.5, 0)
	app.active_special_scene.confirm_settlement()
	_check("F93 Conqueror's Pot settles reward and increments tower_clears -> returns to title",
		not pot_reward.is_empty() and int(app.session.profile.progress.tower_clears) == clears_before + 1 and app.screen == "title",
		{"clears": app.session.profile.progress.tower_clears, "screen": app.screen})

	app.session.profile.progress.true_ending_stage = 1
	app._open_special_stage("root_93")
	_check("F93 with true_ending_stage>0 routes directly into Control Room (root_94)",
		app.screen == "battle" and app.selected_stage == "root_94" and is_instance_valid(app.battle.tower_driver),
		{"screen": app.screen, "stage": app.selected_stage})

	# 4. Hidden stages (root_50, root_66, root_68) & car() -> root_95 -> root_96 -> root_97 True Ending
	for hs: String in ["root_50", "root_66", "root_68"]:
		app.enter_battle(hs)
		b = _manual_battle()
		b.step({})
		_check("Hidden stage %s mounts live Battle + TowerHiddenEncounterDriver" % hs,
			app.screen == "battle" and is_instance_valid(b.tower_driver) and b.enemies.size() >= 1)

	_check("car() password triggers root_95 Airship Crash cutscene",
		app.trigger_car_password("car()") and app.screen == "special_stage" and app.selected_stage == "root_95")
	app.active_special_scene.finish_cutscene()
	if app.screen == "dialogue":
		app._dialogue_next(true)
	_check("root_95 cutscene advances automatically into Crashed Ship (root_96) with Hidden Companion slot 4",
		app.screen == "battle" and app.selected_stage == "root_96" and is_instance_valid(app.battle.companion_manager) and bool(app.battle.companion_manager.unlocked[4]))
	# Test root_96 victory settlement & root_97 True Ending unlocking CRT5
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.select_character("crt_0")
	app.session.select_difficulty("king")
	app.enter_battle("root_96")
	b = _manual_battle()
	b._end("victory")
	_check("root_96 victory sets met_magic_sword=1 & ending_type=2",
		int(app.session.profile.progress.met_magic_sword) == 1 and int(app.session.profile.progress.ending_type) == 2)
	app._open_special_stage("root_97")
	app.active_special_scene.set_phase(2)
	app.active_special_scene._on_next_pressed()
	var reloaded: Dictionary = app.saves.load_profile()
	_check("root_97 True Ending unlocks crt_5, tower_unlocked, difficulty_level=4 & round-trips SaveStore",
		int(app.session.profile.inventory.unlock_crt5) == 1
		and app.progression.is_tower_unlocked(app.session.profile)
		and int(app.session.profile.progress.difficulty_level) == 4
		and reloaded.ok and reloaded.profile == app.session.profile,
		{"crt5": app.session.profile.inventory.unlock_crt5, "reloaded_ok": reloaded.ok})

	# 5. Live Battle: 4-Class EX / 2nd Awakening / Weapon-EX / Master-EX + Invincibility + HUD slots
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.progression.apply_xiaozhiche(app.session.profile)
	app.session.profile.cheats.whosyourdaddy = false
	app.session.profile.cheats.thereisnospoon = false
	app.session.profile.cheats.weaponmaster = true
	app.session.profile.quests.awaken_1_2 = 2
	app.session.profile.quests.awaken_2_2 = 2
	app.session.profile.quests.awaken_3_2 = 2
	app.session.profile.quests.awaken_4_2 = 2
	app.session.profile.inventory["skill_flying_c4"] = 1
	app.session.profile.inventory["skill_scud_ex"] = 1
	app.session.profile.inventory["skill_outrage_ex"] = 1
	app.session.profile.inventory["skill_phantom_ex"] = 1
	app.session.select_difficulty("expert")

	var ex_casts_ok := true
	var ex_details := {}
	for cid: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		app.session.select_character(cid)
		app.enter_battle("root_2")
		b = _manual_battle()
		b.player.mp = 200.0
		var slots: Array = b.ex_skills.get_hud_slots()
		b.step({"skill_b": true})
		var b_cast: bool = b.ex_skills.is_casting() or int(b.ex_skills.flying_c4_throw_count) > 0 or not b.ex_skills._world_effects.is_empty()
		for _t in range(4):
			b.step({})
		b.ex_skills.clear()
		b.player.mp = 200.0
		b.step({"skill_space": true})
		var sp_cast: bool = b.ex_skills.is_casting() or not b.ex_skills._world_effects.is_empty()
		var inv_tested := true
		if b.ex_skills.is_actor_invincible():
			var hp_pre: float = float(b.player.hp)
			var hit_blocked: bool = not b.deal_damage(b.enemies[0], b.player, 50.0, "test_invincible")
			inv_tested = hit_blocked and is_equal_approx(float(b.player.hp), hp_pre)
		ex_details[cid] = {"slots": slots.size(), "b": b_cast, "space": sp_cast, "inv": inv_tested, "hud_vis": b._ex_hud_root.visible}
		ex_casts_ok = ex_casts_ok and slots.size() >= 4 and b_cast and sp_cast and inv_tested and b._ex_hud_root.visible
	_check("All 4 classes (crt_0..3) cast EX & 2nd Awakening in live Battle with HUD & invincibility",
		ex_casts_ok, ex_details)

	# 6. Live Battle: 4 Companions (keys 1..4) + CompanionHud
	app.session.select_character("crt_0")
	app.session.profile.progress.companions = {"asura": true, "garder": true, "mage": true, "hidden": true}
	app.session.profile.progress.companion_modes = {"sura_mode": 1, "slash_mode": 2, "mage_mode": 0}
	app.enter_battle("root_2")
	b = _manual_battle()
	b.player.mp = 100.0
	var mp0: float = float(b.player.mp)
	b.step({"companion_1": true})
	var c1_ok: bool = is_instance_valid(b.companion_manager.active_normal) and is_equal_approx(float(b.player.mp), mp0 - 5.0 + 0.05)
	var mp1: float = float(b.player.mp)
	b.step({"companion_4": true})
	var c4_ok: bool = is_instance_valid(b.companion_manager.active_hidden) and is_equal_approx(float(b.player.mp), mp1 + 0.05)
	var hud_slots_vis: bool = (b.companion_hud.get_node("Slot1") as Control).visible and (b.companion_hud.get_node("Slot4") as Control).visible
	_check("CompanionManager & CompanionHud summon slot 1 (-5 MP) and independent slot 4 (0 MP) simultaneously",
		c1_ok and c4_ok and hud_slots_vis,
		{"c1": c1_ok, "c4": c4_ok, "hud": hud_slots_vis, "mp": b.player.mp})

	# 7. Live Battle: crt_3 Bug Fix (real-time weapon_id==3 sword wave + Pigeon avatar_id==4 3_gugu.mp3) + EquipmentEffectEngine + secretweapon
	var played_aliases: Array[String] = []
	app.audio.sound_played.connect(func(alias: String, _s: AudioStream, _t: float, _v: AudioStreamPlayer) -> void:
		played_aliases.append(alias)
	)
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.profile.inventory["w_crt3_3"] = 1
	app.progression.equip_weapon(app.session.profile, "crt_3", 3)
	app.session.profile.equipment.avatars["crt_3"] = 4 # Pigeon avatar
	app.session.profile.cheats.secretweapon = true
	app.session.select_character("crt_3")
	app.enter_battle("root_2")
	b = _manual_battle()
	var wave_cond_live: bool = b._crt3_wave_condition()
	b._crt3_spawn_wave("draw")
	var wave_spawned: bool = b._crt3_objects.any(func(it: Dictionary) -> bool: return bool(it.get("sword_wave", false)))
	b._crt3_slash(b.enemies[0], "horizontal")
	var gugu_played: bool = "sfx_crt3_gugu" in played_aliases
	var secret_ov_ok: bool = bool(b.equip_engine.is_secret_weapon_active()) and is_instance_valid(b._secret_weapon_overlay)
	_check("crt_3 live weapon_id==3 triggers sword wave (fixing hardcoded bug) & Pigeon av4 plays 3_gugu.mp3",
		wave_cond_live and wave_spawned and gugu_played and secret_ov_ok,
		{"cond": wave_cond_live, "wave": wave_spawned, "gugu": gugu_played, "played": played_aliases, "secret": secret_ov_ok})

	# EquipmentEffectEngine proc (crt_2 w1 100% explosion + r8 Kalla aura)
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.profile.inventory["w_crt2_1"] = 1
	app.session.profile.inventory["r_8"] = 1
	app.progression.equip_weapon(app.session.profile, "crt_2", 1)
	app.progression.equip_ornament(app.session.profile, "rings", 8, "crt_2")
	app.session.select_character("crt_2")
	app.enter_battle("root_2")
	b = _manual_battle()
	b.enemies[0].position = b.player.position + Vector2(20.0, 0.0)
	b.deal_damage(b.player, b.enemies[0], 10.0, "test_crt2_w1")
	var proc_spawned: bool = b._equip_effects.size() >= 1
	var hp_pre_kalla: float = float(b.enemies[0].hp)
	b.step({})
	var kalla_ticked: bool = float(b.enemies[0].hp) < hp_pre_kalla
	_check("EquipmentEffectEngine procs crt_2 w1 explosion on hit and r8 Kalla aura on tick",
		proc_spawned and kalla_ticked,
		{"spawns": b._equip_effects.size(), "hp_before": hp_pre_kalla, "hp_after": b.enemies[0].hp})

	# 8. Live Battle: AvatarSwapper (crt_0..4) + 3-frame WingAnimator
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.profile.equipment.avatars["crt_0"] = 3 # Jar Head
	app.session.profile.cheats.wing = true
	app.session.select_character("crt_0")
	app.enter_battle("root_2")
	b = _manual_battle()
	var av_swapped: bool = is_instance_valid(b.avatar_swapper) and int(b.avatar_swapper._active_avatar_id) == 3 and not b.avatar_swapper._swapped_actions.is_empty()
	var wing_frames_seen: Array[int] = []
	if is_instance_valid(b._wing_overlay) and b._wing_overlay.has_method("get_frame_index"):
		wing_frames_seen.append(int(b._wing_overlay.get_frame_index()))
		for _t in range(14):
			b.step({})
			var fi := int(b._wing_overlay.get_frame_index())
			if fi not in wing_frames_seen:
				wing_frames_seen.append(fi)
	_check("AvatarSwapper swaps crt_0 Jar Head & WingAnimator cycles all 3 frames (0,1,2) at 25Hz",
		av_swapped and wing_frames_seen.has(0) and wing_frames_seen.has(1) and wing_frames_seen.has(2),
		{"av_swapped": av_swapped, "wing_frames": wing_frames_seen})

	# 9. Intermission unified warehouse equip write-back to profile & live Battle
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.profile.inventory["n_1"] = 1 # +20 HP necklace
	app.session.select_character("crt_0")
	app.enter_battle("root_2")
	b = _manual_battle()
	var hp_before_eq := float(b.player.definition.max_hp)
	app._on_intent("storage_equip_item", {"category": "necklaces", "family": "crt_0", "slot": 1})
	var hp_after_eq := float(b.player.definition.max_hp)
	_check("Unified warehouse storage_equip_item writes back profile and updates live Battle max_hp (+20)",
		int(app.session.profile.equipment.necklaces.crt_0) == 1 and is_equal_approx(hp_after_eq, hp_before_eq + 20.0),
		{"before": hp_before_eq, "after": hp_after_eq})

	# 10. Stage 10 victory branching (root_71 normal vs root_95 true ending) & AudioDirector SOUNDINFO
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.select_character("crt_0")
	app.session.select_difficulty("king")
	app.enter_battle("root_70")
	b = _manual_battle()
	b.late_coordinator.kiri_alive = false
	b._end("victory")
	_check("Stage 10 King victory unlocks Slayer (difficulty_level=4), Death Tower & routes to root_71",
		int(app.session.profile.progress.difficulty_level) == 4
		and app.progression.is_tower_unlocked(app.session.profile)
		and app._resolve_next_stage_id() == "root_71",
		{"diff": app.session.profile.progress.difficulty_level, "next": app._resolve_next_stage_id()})
	app.session.profile.progress.true_ending_stage = 2
	_check("Stage 10 with true_ending_stage==2 branches to root_95 True Ending",
		app._resolve_next_stage_id() == "root_95")

	app._open_special_stage("root_71")
	_check("root_71 opens Root71EndingController settlement cleanly",
		app.screen == "special_stage" and app.active_special_scene is Root71EndingController)

	# AudioDirector SOUNDINFO playback smoke test
	var si_ok: bool = app.audio.play_sfx("ui_craft_hammer", 0.0, {"sound_info": {"out_point": 8000, "loop_count": 1, "envelope": [{"pos44": 0, "left": 32768, "right": 32768}]}})
	_check("AudioDirector consumes SWF SOUNDINFO (OutPoint/LoopCount/Envelope) without error", si_ok)

	# Cleanup
	app._dispose_battle()
	await app.audio.stop_and_drain(1.0)
	viewport.queue_free()
	await process_frame

	var passed := checks.filter(func(r: Dictionary) -> bool: return bool(r.passed)).size()
	var failed := checks.size() - passed
	print("=== FULL INTEGRATION SUMMARY: %d/%d passed (%d failed) ===" % [passed, checks.size(), failed])
	quit(0 if failed == 0 else 1)
