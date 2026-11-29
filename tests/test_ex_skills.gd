extends SceneTree
## Headless end-to-end verification for all 17 EX / 2nd-Awakening / Weapon-EX / Master-EX skills
## and 100% consumption of all 66 assigned original SWF sounds.

const MainScene = preload("res://scenes/main.tscn")
const SaveStore = preload("res://scripts/services/save_store.gd")

var _failures: Array[String] = []
var _played_sound_ids: Dictionary = {}
var _app: Node = null
var _subsystem: ExSkillSubsystem = null
var _temp_save := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("[FAIL] " + msg)


func _on_sound_played(alias: String, stream: AudioStream, _from_sec: float, _voice: AudioStreamPlayer) -> void:
	if stream != null and alias.begins_with("ex_sfx_"):
		var sid := int(alias.trim_prefix("ex_sfx_"))
		_played_sound_ids[sid] = int(_played_sound_ids.get(sid, 0)) + 1


func _setup_battle_for_class(crt_idx: int) -> Node:
	var cid := "crt_%d" % crt_idx
	_app.action_lab = false
	_app.session.profile = _app.saves.default_profile()
	_app.progression.normalize(_app.session.profile)
	_app.session.select_difficulty("expert")
	_app.session.profile.progress.clear_cubes = 500
	_app.session.profile.cheats.infinite_currency = false
	_app.session.profile.cheats.thereisnospoon = false
	_app.session.profile.cheats.weaponmaster = false
	_app._on_intent("select_training_character", cid)
	var battle: Node = _app.battle
	battle.set_physics_process(false)
	battle.manual_clock = true
	battle.step({})
	battle.player.position.x = 200.0
	battle.player.set_facing(1)
	battle.player.hp = 100.0
	battle.player.mp = 100.0
	if not battle.enemies.is_empty():
		var e: Node2D = battle.enemies[0]
		e.hp = 5000.0
		e.definition["max_hp"] = 5000.0
		e.position = Vector2(270.0, e.ground_y)
	_subsystem.clear()
	_subsystem.bind(battle, battle.player)
	_subsystem.set_rng_seed(1337)
	return battle


func _step_n(battle: Node, ticks: int, cmd: Dictionary = {}) -> void:
	for _i in range(ticks):
		_subsystem.step_tick(cmd)
		battle.step({})


func _reset_actor_and_enemy(battle: Node, enemy_x := 270.0) -> Node2D:
	battle.player.hp = 100.0
	battle.player.mp = 100.0
	battle.player.position.x = 200.0
	battle.player.set_facing(1)
	battle.player.set_action("idle")
	var e: Node2D = battle.enemies[0]
	e.hp = 5000.0
	e.airborne = false
	e.frozen = false
	e.vertical_speed = 0.0
	e.position = Vector2(enemy_x, e.ground_y)
	return e


func _run() -> void:
	_temp_save = "user://test_ex_skills/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	_app = MainScene.instantiate()
	root.add_child(_app)
	await process_frame
	_app.saves = SaveStore.new(_temp_save)

	_app.audio.sound_played.connect(_on_sound_played)
	_subsystem = ExSkillSubsystem.new()
	_subsystem.name = "ExSkillSubsystem"
	_app.add_child(_subsystem)

	# 1. Verify all 66 assigned MP3 files exist & load as valid AudioStream
	var router := _subsystem.get_sfx_router()
	var all_ids := router.get_all_sound_ids()
	_check(all_ids.size() == 66, "Expected 66 assigned sounds in CombatSfxRouter, got %d" % all_ids.size())
	for sid: int in all_ids:
		var st := router.get_stream(sid)
		_check(st != null and st.get_length() > 0.0, "Sound %d failed to load or has 0 length" % sid)

	# 2. Verify all 4 classes
	_test_crt0()
	_test_crt1()
	_test_crt2()
	_test_crt3()

	# 3. Verify remaining 11 base/status/HUD audited audio triggers via on_action_event()
	var battle := _setup_battle_for_class(0)
	for ev_key: String in CombatSfxRouter.BASE_COMBAT_EVENTS.keys():
		var ok := _subsystem.on_action_event(battle.player, {"ex_sfx_event": ev_key})
		_check(ok, "Base combat SFX event failed: %s" % ev_key)

	# 4. Assert 100% (66/66) sound playback coverage via real AudioDirector.sound_played
	var missing_sfx: Array[int] = []
	for sid: int in all_ids:
		if int(_played_sound_ids.get(sid, 0)) <= 0:
			missing_sfx.append(sid)
	_check(missing_sfx.is_empty(), "Missing real playback for %d/66 sounds: %s" % [missing_sfx.size(), str(missing_sfx)])

	# 5. Clean teardown & audio drain
	_subsystem.clear()
	_app._dispose_battle()
	var drained: bool = await _app.audio.stop_and_drain(1.0)
	_check(drained, "AudioDirector failed to drain cleanly")
	_app.queue_free()
	await process_frame
	if FileAccess.file_exists(ProjectSettings.globalize_path(_temp_save)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_temp_save))

	if _failures.is_empty():
		print("PASS test_ex_skills: 17/17 skills verified, 66/66 assigned original sounds triggered via AudioDirector.")
		quit(0)
	else:
		print("FAIL test_ex_skills (%d failures): %s" % [_failures.size(), str(_failures)])
		quit(1)


func _test_crt0() -> void:
	var battle := _setup_battle_for_class(0)
	var e := _reset_actor_and_enemy(battle, 275.0)

	# Locked gate test
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt0 Flying C4 should reject when locked")
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt0 Supernova should reject when locked")
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt0 M-61 Mine should reject without w3")
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt0 Danger Close should reject without master_crt0")

	# HUD slots reflect locked state
	var slots := _subsystem.get_hud_slots()
	_check(slots.size() == 4, "crt0 should expose 4 HUD EX slots")
	_check(not bool(slots[0].unlocked), "crt0 Flying C4 slot should report locked initially")

	# Unlock all crt_0 EX skills
	battle.session.profile.inventory["sk_flying_c4"] = 1
	battle.session.profile.inventory["sk_awaken2_crt0"] = 1
	battle.session.profile.inventory["master_crt0"] = 1
	battle.session.profile.equipment.weapons["crt_0"] = 3
	battle.refresh_combat_bonuses(false)

	# --- 1) Flying C4: exact AS2 MP rule (check >=7, spend 0 MP on throw, spend 7 MP + 2 cubes ONLY on detonate) ---
	battle.player.mp = 6.9
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt0 Flying C4 throw should reject when MP < 7")
	battle.player.mp = 100.0
	var hp0: float = float(e.hp)
	var mp0: float = float(battle.player.mp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt0 Flying C4 throw 1 should cast")
	_check(not _subsystem.is_actor_invincible(), "crt0 Flying C4 throw should be interruptible")
	_check(is_equal_approx(float(battle.player.mp), mp0), "crt0 Flying C4 throw 1 must NOT spend MP (AS2 4092/frame_2)")
	_step_n(battle, 12, {})
	_check(_subsystem.flying_c4_throw_count == 1, "crt0 Flying C4 should record 1 throw charge")
	_check(float(e.hp) < hp0, "crt0 Flying C4 throw should deal hit damage")
	# Throw 2 holding skill_b -> throw spends 0 MP, then f27 hold-B detonate spends exact 7 MP + 2 cubes once
	battle.player.mp = 100.0
	var cubes_before := int(battle.session.profile.progress.clear_cubes)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt0 Flying C4 throw 2 should cast")
	_check(is_equal_approx(float(battle.player.mp), 100.0), "crt0 Flying C4 throw 2 must NOT spend MP before detonate")
	_step_n(battle, 12, {"held_skill_b": true})
	_check(_subsystem.is_actor_invincible(), "crt0 Flying C4 detonate phase (4779) should be invincible")
	# Exact 7 MP deducted once at f27 (+ tiny passive regen <= 1.0 over 12 ticks, so MP in [92.9, 94.5], never ~86!)
	_check(float(battle.player.mp) >= 92.5 and float(battle.player.mp) <= 95.0, "crt0 Flying C4 detonate should deduct 7 MP only once (got %.2f)" % float(battle.player.mp))
	var hp_pre_det: float = float(e.hp)
	_step_n(battle, 25, {})
	_check(float(e.hp) < hp_pre_det, "crt0 Flying C4 detonate should deal explosion damage")
	_check(_subsystem.flying_c4_throw_count == 0, "crt0 Flying C4 charges should clear after detonation")
	_check(int(battle.session.profile.progress.clear_cubes) == cubes_before - 2, "crt0 Flying C4 detonate should spend 2 cubes")
	_check(_subsystem.get_cooldown("crt0_flying_c4") > 550, "crt0 Flying C4 should enter 620f cooldown")

	# --- 2) M-61 Mine Liberation: unlocked by warehouse ownership (w_crt0_3==1) even when unequipped! ---
	battle.session.profile.equipment.weapons["crt_0"] = 1  # Equip different weapon
	battle.session.profile.inventory["w_crt0_3"] = 1       # Owned in warehouse (AS2 4088: 소닉 == 1)
	battle.refresh_combat_bonuses(false)
	_check(ExSkillCatalog.is_unlocked(ExSkillCatalog.SKILLS["crt0_m61_mine"], battle.session.profile), "crt0 M-61 Mine should unlock from warehouse w_crt0_3 even when unequipped")
	e = _reset_actor_and_enemy(battle, 248.0)
	var hp_m: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt0 M-61 Mine should cast via warehouse w_crt0_3")
	_step_n(battle, 85, {})
	_check(float(e.hp) <= hp_m - 150.0, "crt0 M-61 Mine 2-stage blast should deal >=150 total damage")
	_check(_subsystem.get_cooldown("crt0_m61_mine") > 200, "crt0 M-61 Mine should start 301f cooldown")

	# --- 3) Danger Close (master_crt0) ---
	e = _reset_actor_and_enemy(battle, 270.0)
	_subsystem.set_forced_randf(0.1)  # Guarantee 40% proc
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt0 Danger Close should cast")
	_check(_subsystem.is_actor_invincible(), "crt0 Danger Close cast should be invincible")
	_step_n(battle, 25, {})
	_check(_subsystem.danger_close_ticks > 450, "crt0 Danger Close should activate 513f aura buff")
	var hp_dc: float = float(e.hp)
	_subsystem.on_player_hit_enemy(e)
	_step_n(battle, 60, {})
	_check(float(e.hp) <= hp_dc - 55.0, "crt0 Danger Close artillery strike (1142) should deal blast + DoT damage")
	_subsystem.set_forced_randf(-1.0)

	# --- 4) Supernova (2nd Awakening) ---
	e = _reset_actor_and_enemy(battle, 280.0)
	var hp_sn: float = float(e.hp)
	var cubes_sn := int(battle.session.profile.progress.clear_cubes)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt0 Supernova should cast")
	_check(_subsystem.is_actor_invincible(), "crt0 Supernova cast should be invincible")
	_check(int(battle.session.profile.progress.clear_cubes) == cubes_sn - 10, "crt0 Supernova should cost 10 cubes")
	_step_n(battle, 195, {})
	_check(float(e.hp) <= hp_sn - 400.0, "crt0 Supernova multi-pulse barrage should deal heavy damage")
	_check(not bool(_subsystem.snapshot().awaken2_held.get("crt0_supernova", false)), "crt0 Supernova should release CD hold on f143")


func _test_crt1() -> void:
	var battle := _setup_battle_for_class(1)
	var e := _reset_actor_and_enemy(battle, 280.0)
	battle.session.profile.inventory["sk_ultimate_multi_hs"] = 1
	battle.session.profile.inventory["sk_awaken2_crt1"] = 1
	battle.session.profile.inventory["master_crt1"] = 1
	battle.session.profile.equipment.weapons["crt_1"] = 3
	battle.refresh_combat_bonuses(false)

	# --- 1) Ultimate Multi Headshot ---
	var hp0: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt1 Ultimate Multi HS should cast")
	_check(_subsystem.is_actor_invincible(), "crt1 Ultimate Multi HS should be invincible")
	_step_n(battle, 86, {})
	_check(float(e.hp) <= hp0 - 200.0, "crt1 Ultimate Multi HS should deal multi-volley + 110 finisher damage")

	# --- 2) EX Air Raid (w3): strict skill_d / d_follow cancel rule (AS2 4155: _currentframe == 46) + warehouse w_crt1_3 unlock ---
	battle.session.profile.equipment.weapons["crt_1"] = 0
	battle.session.profile.inventory["w_crt1_3"] = 1
	battle.refresh_combat_bonuses(false)
	e = _reset_actor_and_enemy(battle, 240.0)
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt1 EX Air Raid MUST reject from ground idle (AS2 4155)")
	battle.player.set_action("move")
	_check(not _subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt1 EX Air Raid MUST reject from ground move (AS2 4155)")
	_check(battle.player.set_action("skill"), "crt1 D Air Raid action ('skill', source_parent=46) should activate")
	_check(int(battle.player.parent_frame) == 46, "crt1 D Air Raid action must correspond to original frame 46")
	var hp_ar: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt1 EX Air Raid should cast from skill (f46) via warehouse w_crt1_3")
	_step_n(battle, 45, {})
	_check(float(e.hp) <= hp_ar - 150.0, "crt1 EX Air Raid should deal rising kick + blast damage")

	# --- 3) Fast Draw (master_crt1) ---
	e = _reset_actor_and_enemy(battle, 310.0)
	var hp_fd: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt1 Fast Draw should cast")
	_step_n(battle, 65, {})
	_check(float(e.hp) < hp_fd, "crt1 Fast Draw bullets should hit enemy")

	# --- 4) Seventh Flow (2nd Awakening) + steering ---
	e = _reset_actor_and_enemy(battle, 280.0)
	var hp_sf: float = float(e.hp)
	var start_x: float = float(battle.player.position.x)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt1 Seventh Flow should cast")
	_step_n(battle, 15, {"right": true})
	_check(float(battle.player.position.x) > start_x, "crt1 Seventh Flow should allow left/right steering during 4960 windows")
	_step_n(battle, 75, {})
	_check(float(e.hp) <= hp_sf - 350.0, "crt1 Seventh Flow should deal 7 sweeps + 55 + 230 finisher")


func _test_crt2() -> void:
	var battle := _setup_battle_for_class(2)
	var e := _reset_actor_and_enemy(battle, 250.0)
	battle.session.profile.inventory["sk_burst_fury"] = 1
	battle.session.profile.inventory["sk_awaken2_crt2"] = 1
	battle.session.profile.inventory["master_crt2"] = 1
	battle.session.profile.equipment.weapons["crt_2"] = 3
	battle.refresh_combat_bonuses(false)

	# --- 1) Burst Fury (hold B then release early -> 1078 end blast) ---
	var hp0: float = float(e.hp)
	var player_hp0: float = float(battle.player.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt2 Burst Fury should cast")
	_step_n(battle, 50, {"held_skill_b": true})
	_check(float(battle.player.hp) < player_hp0, "crt2 Burst Fury should drain self HP during eruption")
	_step_n(battle, 35, {"held_skill_b": false})
	_check(float(e.hp) <= hp0 - 150.0, "crt2 Burst Fury + 1078 end blast should deal multi-hit damage")

	# --- 2) EX Soul Capture (w3): unlocked by warehouse w_crt2_3 even when unequipped ---
	battle.session.profile.equipment.weapons["crt_2"] = 0
	battle.session.profile.inventory["w_crt2_3"] = 1
	battle.refresh_combat_bonuses(false)
	e = _reset_actor_and_enemy(battle, 250.0)
	battle.player.hp = 60.0
	var hp_sc: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt2 EX Soul Capture should cast via warehouse w_crt2_3")
	_step_n(battle, 56, {})
	_check(float(battle.player.hp) >= 71.0, "crt2 EX Soul Capture should heal +12 HP total (4x3)")
	_check(float(e.hp) <= hp_sc - 120.0, "crt2 EX Soul Capture should deal grab + slam damage")

	# --- 3) Blood Boom (master_crt2, costs HP NOT MP!) ---
	e = _reset_actor_and_enemy(battle, 250.0)
	battle.player.hp = 80.0
	battle.player.mp = 0.0  # Verify 0 MP still works!
	var hp_bb: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt2 Blood Boom should cast with 0 MP using 8 HP")
	_check(is_equal_approx(float(battle.player.hp), 72.0), "crt2 Blood Boom should deduct 8 HP")
	_step_n(battle, 92, {})
	_check(float(e.hp) <= hp_bb - 180.0, "crt2 Blood Boom (860) should deal 187 blast damage")

	# --- 4) Blood Riven (2nd Awakening): test Lv1 vs Lv3 scaling ---
	battle.session.profile.cheats.thereisnospoon = true
	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_br1: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt2 Blood Riven Lv1 should cast")
	_step_n(battle, 20, {"held_skill_space": true})
	_step_n(battle, 60, {"held_skill_space": false})
	var dmg_lv1: float = hp_br1 - float(e.hp)

	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_br3: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt2 Blood Riven Lv3 should cast")
	_step_n(battle, 120, {"held_skill_space": true})
	var dmg_lv3: float = hp_br3 - float(e.hp)
	_check(dmg_lv1 >= 250.0 and dmg_lv3 > dmg_lv1 + 100.0, "crt2 Blood Riven Lv3 (%.1f) should outscale Lv1 (%.1f)" % [dmg_lv3, dmg_lv1])


func _test_crt3() -> void:
	var battle := _setup_battle_for_class(3)
	var e := _reset_actor_and_enemy(battle, 260.0)
	battle.session.profile.inventory["sk_extreme_draw"] = 1
	battle.session.profile.inventory["sk_awaken2_crt3"] = 1
	battle.session.profile.inventory["master_crt3"] = 1
	battle.session.profile.cheats.thereisnospoon = true
	battle.refresh_combat_bonuses(false)

	# --- 1) Extreme Draw: exact 6334 invincibility window (f16..24 ONLY) + Lv1 vs Lv3 ---
	var hp_ed1: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt3 Extreme Draw Lv1 should cast")
	_check(not _subsystem.is_actor_invincible(), "crt3 Extreme Draw f1..15 should be vulnerable")
	_step_n(battle, 10, {"held_skill_b": false})  # Release at f7 -> Lv1
	_step_n(battle, 40, {})
	var dmg_ed1: float = hp_ed1 - float(e.hp)
	_check(dmg_ed1 >= 120.0, "crt3 Extreme Draw Lv1 should deal ~130 dmg, got %.1f" % dmg_ed1)

	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_ed3: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_b": true}), "crt3 Extreme Draw Lv3 should cast")
	_step_n(battle, 16, {"held_skill_b": true})
	_check(_subsystem.is_actor_invincible(), "crt3 Extreme Draw should be INVINCIBLE during f16..24 (6334)")
	_step_n(battle, 10, {"held_skill_b": true})
	_check(not _subsystem.is_actor_invincible(), "crt3 Extreme Draw should be vulnerable again after f24")
	_step_n(battle, 60, {"held_skill_b": true})
	var dmg_ed3: float = hp_ed3 - float(e.hp)
	_check(dmg_ed3 > dmg_ed1 + 80.0, "crt3 Extreme Draw Lv3 (%.1f) should outscale Lv1 (%.1f)" % [dmg_ed3, dmg_ed1])

	# --- 2) Charge Burst (w5): warehouse w_crt3_5 unlocks & takes priority even while w3 is equipped! ---
	battle.session.profile.equipment.weapons["crt_3"] = 3
	battle.session.profile.inventory["w_crt3_5"] = 1
	_check(ExSkillCatalog.find_skill_for_input(3, "skill_ex_shift", battle.session.profile).id == "crt3_charge_burst", "crt3 warehouse w_crt3_5 must prioritize Charge Burst")
	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_cb: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt3 Charge Burst should cast via warehouse w_crt3_5")
	_step_n(battle, 60, {})
	_check(float(e.hp) <= hp_cb - 80.0, "crt3 Charge Burst should deal multi-dash damage")

	# --- 3) w3 Sword Wave Draw (6124 f59..89 + 1267 wave) ---
	battle.session.profile.inventory["w_crt3_5"] = 0
	battle.session.profile.equipment.weapons["crt_3"] = 3
	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_sw: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_shift": true}), "crt3 w3 Sword Wave Draw should cast with w3")
	_step_n(battle, 50, {})
	_check(float(e.hp) < hp_sw, "crt3 w3 Sword Wave Draw + 1267 wave should hit enemy")

	# --- 4) Heart Slayer (master_crt3): uncharged (sounds 6087+6122) & charged (spawns 3984 + 3980 sounds) ---
	e = _reset_actor_and_enemy(battle, 260.0)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt3 Heart Slayer uncharged should cast")
	_step_n(battle, 45, {"held_skill_ex_ctrl": false})
	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_hs: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_ex_ctrl": true}), "crt3 Heart Slayer charged should cast")
	_step_n(battle, 85, {"held_skill_ex_ctrl": true})
	_check(float(e.hp) <= hp_hs - 150.0, "crt3 Heart Slayer charged + 3984 8-hit follow-up should deal heavy damage")

	# --- 5) Igi 万剑归宗 (2-Phase 2nd Awakening + passive piercing sword + 534 holding finisher) ---
	battle.session.profile.cheats.thereisnospoon = false
	_subsystem.apply_zero_cooldown()
	e = _reset_actor_and_enemy(battle, 260.0)
	var hp_ig: float = float(e.hp)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt3 Igi Phase 1 should cast")
	_step_n(battle, 55, {})
	_check(bool(_subsystem.snapshot().igi_phase2_ready), "crt3 Igi sword array (5789) should be ready for Phase 2")
	# Trigger passive piercing sword (1131 + 5767 + 3988 + 3987)
	_subsystem.on_player_hit_enemy(e)
	_step_n(battle, 25, {})
	# Trigger Phase 2 finisher (5788 + 534 holding + 438/489/500/522)
	_check(_subsystem.try_handle_input(battle, battle.player, {"skill_space": true}), "crt3 Igi Phase 2 should trigger")
	_step_n(battle, 240, {})
	_check(float(e.hp) <= hp_ig - 280.0, "crt3 Igi Phase 2 (534) should deal full multi-slash + finale damage")
	_check(_subsystem.get_cooldown("crt3_igi") > 300, "crt3 Igi should enter 402f CD after Phase 2 finishes")
	# Verify on_player_death resets 2nd awakening cooldown cleanly
	_subsystem.on_player_death()
	_check(_subsystem.get_cooldown("crt3_igi") == 402, "on_player_death should reset 2nd awakening CD to full 402f")
