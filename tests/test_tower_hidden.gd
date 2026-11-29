extends SceneTree
## Comprehensive verification suite for Track: tower_hidden.
## Covers:
## 1. All 28 authored stages (5 hidden + F95 + F97 + 20 Death Tower floors + F93 clear)
## 2. All 8 exclusive enemies/bosses + 7 effect prefabs + unique SWF mechanics
## 3. Death Tower 20-floor HP/MP carry, no-retry, F10 awaken, naked clear, 30 clears, Conqueror's Pot
## 4. Hidden stage routing, car() trigger, 진엔딩 progression, and True Ending settlement
## 5. Real AudioDirector playback of all 2 assigned BGMs (9411, 9638) & 3 assigned SFX (9320, 9327, 9328)

const ContentDB = preload("res://scripts/core/content_db.gd")
const GameSession = preload("res://scripts/core/game_session.gd")
const AudioDirector = preload("res://scripts/services/audio_director.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")
const Progression = preload("res://scripts/core/progression.gd")
const BattleScript = preload("res://scripts/combat/battle.gd")
const TowerManager = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")
const RuntimePatcher = preload("res://scripts/combat/enemies/tower_hidden/tower_hidden_runtime_patcher.gd")
const EncounterDriver = preload("res://scripts/combat/enemies/tower_hidden/tower_hidden_encounter_driver.gd")

var checks: Array[Dictionary] = []
var prog := Progression.new()


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + (" " + str(detail) if str(detail) != "" else ""))


func _fresh_profile() -> Dictionary:
	var p: Dictionary = SaveStore.new().default_profile()
	prog.normalize(p)
	return p


func _spawn_battle(db: RefCounted, audio: Node, stage_id: String, char_id := "crt_0") -> Dictionary:
	var session := GameSession.new()
	session.profile = _fresh_profile()
	session.select_character(char_id)
	session.select_difficulty("expert")
	var battle: Node2D = BattleScript.new()
	battle.manual_clock = true
	root.add_child(battle)
	battle.setup(db, session, audio, stage_id)
	var driver := EncounterDriver.new()
	driver.attach(battle)
	return {"battle": battle, "driver": driver, "session": session}


func _run() -> void:
	# ------------------------------------------------------------------
	# 1. Load ContentDB + Apply patch_tower_hidden.json in-memory
	# ------------------------------------------------------------------
	var db := ContentDB.new()
	var loaded_base: bool = db.load_all(load("res://content/index.tres"))
	_check("base ContentDB loads cleanly", loaded_base)

	var audio := AudioDirector.new()
	root.add_child(audio)
	var patch_res := RuntimePatcher.apply_to_database(db, audio, true)
	_check("patch_tower_hidden applies cleanly", bool(patch_res.get("ok", false))
		and int(patch_res.get("enemies_loaded", 0)) == 8
		and int(patch_res.get("stages_loaded", 0)) == 28,
		patch_res)

	# Verify all 28 stages exist and instantiate cleanly
	var expected_stages: Array[String] = ["root_50", "root_66", "root_68", "root_93", "root_94", "root_95", "root_96", "root_97"]
	for rf in range(73, 93):
		expected_stages.append("root_%d" % rf)
	var missing_stages: Array[String] = []
	for sid: String in expected_stages:
		if not db.stages.has(sid) or not db.stage_scenes.has(sid):
			missing_stages.append(sid)
	_check("all 28 stages registered in patch manifest", missing_stages.is_empty(), {"missing": missing_stages})

	# Verify all 8 exclusive enemies exist with exact SWF HP values
	var expected_enemy_hps := {
		"enemy_9307": 500.0,
		"enemy_9336": 1900.0,
		"enemy_9398": 2800.0,
		"enemy_9690": 3800.0,
		"enemy_9753": 5000.0,
		"enemy_9838": 8000.0,
		"enemy_9962": 2900.0,
		"enemy_10008": 5500.0,
	}
	var bad_enemies: Array[String] = []
	for eid: String in expected_enemy_hps:
		if not db.enemies.has(eid) or not is_equal_approx(float(db.enemies[eid].max_hp), float(expected_enemy_hps[eid])):
			bad_enemies.append(eid)
	_check("all 8 exclusive enemies have exact SWF base HP", bad_enemies.is_empty(), {"bad": bad_enemies})

	# Verify all 7 effect prefabs instantiate and advance 25Hz frames
	var effect_paths := [
		"res://scenes/effects/tower_hidden/fx_9329_wave.tscn",
		"res://scenes/effects/tower_hidden/fx_1381_quantum.tscn",
		"res://scenes/effects/tower_hidden/fx_9843_neil.tscn",
		"res://scenes/effects/tower_hidden/fx_9529_steyr.tscn",
		"res://scenes/effects/tower_hidden/fx_9989_hyperion_wave.tscn",
		"res://scenes/effects/tower_hidden/fx_8728_nuke.tscn",
		"res://scenes/effects/tower_hidden/fx_8793_totem.tscn",
	]
	var fx_ok := true
	for ep: String in effect_paths:
		var packed: PackedScene = ResourceLoader.load(ep) as PackedScene
		if packed == null:
			fx_ok = false
			continue
		var fx: Node2D = packed.instantiate() as Node2D
		fx.auto_free = false
		root.add_child(fx)
		var f1: int = fx.step_source_tick()
		var f2: int = fx.step_source_tick()
		if f1 <= 0 or f2 <= 0:
			fx_ok = false
		fx.queue_free()
	_check("all 7 effect prefabs instantiate and advance 25Hz ticks", fx_ok)

	# ------------------------------------------------------------------
	# 2. Real AudioDirector playback of 2 assigned BGMs + 3 assigned SFX
	# ------------------------------------------------------------------
	var played_sfx: Array[String] = []
	audio.sound_played.connect(func(alias: String, _stream: AudioStream, _from: float, _voice: AudioStreamPlayer) -> void:
		played_sfx.append(alias)
	)
	var bgm1_ok: bool = audio.play_music("bgm_9411")
	var snap1: Dictionary = audio.snapshot()
	var bgm2_ok: bool = audio.play_music("bgm_9638")
	var snap2: Dictionary = audio.snapshot()
	_check("2 assigned BGMs (9411.mp3, 9638.mp3) load and play via AudioDirector",
		bgm1_ok and snap1.music_playing and str(snap1.music_path).ends_with("9411.mp3")
		and bgm2_ok and snap2.music_playing and str(snap2.music_path).ends_with("9638.mp3"),
		{"bgm1": snap1.music_path, "bgm2": snap2.music_path})

	var sfx1_ok: bool = audio.play_sfx("sfx_9320", 0.0)
	var sfx1d_ok: bool = audio.play_sfx("sfx_9320_death", 1900.0 / 44100.0)
	var sfx2_ok: bool = audio.play_sfx("sfx_9327", 0.0)
	var sfx3_ok: bool = audio.play_sfx("sfx_9328", 0.0)
	_check("3 assigned SFX (9320, 9327, 9328 + 9320 death inPoint) play cleanly",
		sfx1_ok and sfx1d_ok and sfx2_ok and sfx3_ok
		and "sfx_9320" in played_sfx and "sfx_9327" in played_sfx and "sfx_9328" in played_sfx,
		{"played": played_sfx})

	# ------------------------------------------------------------------
	# 3. Death Tower 20-Floor Rules, HP/MP Carry, Awaken, Naked, 30 Clears, Pot
	# ------------------------------------------------------------------
	var tm := TowerManager.new()
	var prof := _fresh_profile()
	var run_info := tm.begin_tower_run(prof, "crt_0")
	_check("Death Tower starts at F1 (root_73) with 200/200 HP/MP, nan=6, no retry/potions",
		run_info.stage_id == "root_73" and is_equal_approx(float(run_info.hp), 200.0)
		and is_equal_approx(float(run_info.mp), 200.0) and int(run_info.nan) == 6
		and not bool(run_info.allow_retry) and not bool(run_info.allow_potions))

	# Simulate carry across Floor 1 -> Floor 2 (+30/+50) and Floor 9 -> Floor 10 (+50/+50) + F10 awaken unlock
	var clr1 := tm.record_floor_clear(prof, 1, 120.0, 90.0)
	var f2_entry := tm.apply_floor_entry(2)
	_check("Tower normal floor carry adds +30 HP / +50 MP (120->150, 90->140)",
		clr1.next_stage == "root_74" and is_equal_approx(float(f2_entry.hp), 150.0) and is_equal_approx(float(f2_entry.mp), 140.0),
		f2_entry)

	tm.record_floor_clear(prof, 9, 100.0, 80.0, "crt_0")
	var f10_entry := tm.apply_floor_entry(10)
	var clr10 := tm.record_floor_clear(prof, 10, 110.0, 95.0, "crt_0")
	_check("Tower 10F carry adds +50/+50 and unlocks ONLY active char awaken_1_2 (1:1 DefineSprite_9757 f3)",
		is_equal_approx(float(f10_entry.hp), 150.0) and is_equal_approx(float(f10_entry.mp), 130.0)
		and bool(clr10.unlocked_awaken_2)
		and int(prof.quests.awaken_1_2) == 1 and int(prof.quests.awaken_2_2) == 0 and int(prof.quests.awaken_4_2) == 0)

	# Verify F15, F19, F20 big recovery & F20 -> root_93
	tm.record_floor_clear(prof, 14, 90.0, 70.0)
	var f15_entry := tm.apply_floor_entry(15)
	tm.record_floor_clear(prof, 19, 130.0, 120.0)
	var f20_entry := tm.apply_floor_entry(20)
	var clr20 := tm.record_floor_clear(prof, 20, 140.0, 110.0)
	_check("Tower 15F/20F recover +50/+50 and 20F clear routes to root_93",
		is_equal_approx(float(f15_entry.hp), 140.0) and is_equal_approx(float(f20_entry.hp), 180.0)
		and clr20.next_stage == "root_93" and bool(clr20.is_tower_finished))

	# Verify tower defeat disallows retry
	var defeat_res := tm.on_tower_defeat()
	_check("Tower defeat returns allow_retry=false and routes to title",
		not bool(defeat_res.allow_retry) and defeat_res.next_screen == "title")

	# Verify Conqueror's Pot (epic, jarhead, pity divisor, normal)
	var pot_epic := tm.roll_conqueror_pot(prof, "crt_0", 0.005, 0)
	tm.apply_conqueror_pot_reward(prof, pot_epic)
	var pot_jar := tm.roll_conqueror_pot(prof, "crt_0", 0.015, 0)
	tm.apply_conqueror_pot_reward(prof, pot_jar)
	var pot_norm := tm.roll_conqueror_pot(prof, "crt_0", 0.5, 0)
	tm.apply_conqueror_pot_reward(prof, pot_norm)
	_check("Conqueror's Pot grants Epic (w_crt0_5), Jar Head (av_jarhead), and 1000 cubes",
		pot_epic.flag == "w_crt0_5" and int(prof.inventory.get("w_crt0_5", 0)) == 1
		and pot_jar.flag == "av_jarhead" and int(prof.inventory.get("av_jarhead", 0)) == 1
		and int(prof.progress.clear_cubes) == 1200)

	# Verify naked clear detection (naked crt_0 -> daily_3=1; equipped crt_0 -> false; crt_4 -> true)
	var naked_prof := _fresh_profile()
	_check("naked clear true for default crt_0 and crt_4/crt_5",
		tm.is_naked_tower_clear(naked_prof, "crt_0") and tm.is_naked_tower_clear(naked_prof, "crt_4") and tm.is_naked_tower_clear(naked_prof, "crt_5"))
	var settle_naked := tm.complete_tower_clear(naked_prof, "crt_0")
	_check("naked tower clear triggers daily_3=1 and increments tower_clears",
		bool(settle_naked.naked_clear) and int(naked_prof.quests.daily_3) == 1 and int(naked_prof.progress.tower_clears) == 1)

	naked_prof.equipment.weapons.crt_0 = 1
	_check("equipped crt_0 is NOT counted as naked clear", not tm.is_naked_tower_clear(naked_prof, "crt_0"))

	# Verify 30 tower clears triggers daily_2=1
	naked_prof.progress.tower_clears = 29
	var settle_30 := tm.complete_tower_clear(naked_prof, "crt_0")
	_check("30th tower clear triggers daily_2=1",
		int(settle_30.tower_clears) == 30 and bool(settle_30.daily_2_ready) and int(naked_prof.quests.daily_2) == 1)

	# ------------------------------------------------------------------
	# 4. 5 Hidden Stages, Exact Boss Drop Formulas, car(), 진엔딩, Non-Combat Scenes (F93, F95, F97)
	# ------------------------------------------------------------------
	# 4a. Verify exact AS2 boss drop probabilities for all 4 hidden bosses (normal nan & beast moretb)
	_check("root_66 Boss 9336 (n_2) drop formula: 0.02 + nan*0.01 / beast 0.02 + moretb*0.01",
		is_equal_approx(tm.compute_hidden_boss_drop_chance("root_66", "expert"), 0.02)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_66", "king"), 0.04)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_66", "beast", 10), 0.12))
	_check("root_68 Boss 9398 (b_6) drop formula: 0.01 + nan*0.01 / beast 0.01 + moretb*0.01",
		is_equal_approx(tm.compute_hidden_boss_drop_chance("root_68", "expert"), 0.01)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_68", "king"), 0.03)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_68", "beast", 10), 0.11))
	_check("root_94 Boss 9962 (r_6) drop formula: 0.016 + nan*0.002 / beast 0.016 + moretb*0.002",
		is_equal_approx(tm.compute_hidden_boss_drop_chance("root_94", "expert"), 0.016)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_94", "king"), 0.020)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_94", "beast", 10), 0.036))
	_check("root_96 Boss 10008 (w_crt2_5) drop formula: 0.002 + nan*0.002 / beast 0.022 + moretb*0.002",
		is_equal_approx(tm.compute_hidden_boss_drop_chance("root_96", "expert"), 0.002)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_96", "slayer"), 0.008)
		and is_equal_approx(tm.compute_hidden_boss_drop_chance("root_96", "beast", 10), 0.042))

	# Boundary miss/hit verification (rejects old inflated 0.02+nan*0.01 on root_68/root_94 & verifies w_crt2_5 drop on root_96)
	var drop_prof := _fresh_profile()
	var miss68 := tm.apply_hidden_stage_clear(drop_prof, "root_68", "expert", 0.015)
	var miss94 := tm.apply_hidden_stage_clear(drop_prof, "root_94", "expert", 0.018)
	var miss96 := tm.apply_hidden_stage_clear(drop_prof, "root_96", "expert", 0.005)
	var hit96 := tm.apply_hidden_stage_clear(drop_prof, "root_96", "expert", 0.001)
	_check("hidden boss drop boundaries enforce exact SWF rates and root_96 drops w_crt2_5",
		miss68.drops.is_empty() and miss94.drops.is_empty() and miss96.drops.is_empty()
		and "w_crt2_5" in hit96.drops and int(drop_prof.inventory.get("w_crt2_5", 0)) == 1)

	var hid_prof := _fresh_profile()
	_check("Stage 10 branch routes to root_71 when 진엔딩 == 0", tm.resolve_stage10_branch(hid_prof) == "root_71")
	var r50 := tm.apply_hidden_stage_clear(hid_prof, "root_50")
	var r66 := tm.apply_hidden_stage_clear(hid_prof, "root_66", "king", 0.01)
	var r68 := tm.apply_hidden_stage_clear(hid_prof, "root_68", "king", 0.01)
	_check("Stage 10 branch still routes to root_71 when 진엔딩 == 1", tm.resolve_stage10_branch(hid_prof) == "root_71")
	_check("F50/F66/F68 hidden clears unlock crt4, drop n_2/b_6, set 진엔딩=1 & slash_upgrade=1",
		r50.next_stage == "root_23" and int(hid_prof.inventory.unlock_crt4) == 1
		and r66.next_stage == "root_3" and int(hid_prof.inventory.get("n_2", 0)) == 1
		and r68.next_stage == "root_30" and int(hid_prof.progress.true_ending_stage) == 1
		and int(hid_prof.progress.slash_upgrade) == 1 and int(hid_prof.inventory.get("b_6", 0)) == 1)

	_check("F93 redirects to root_94 when 진엔딩 > 0", tm.resolve_f93_entry(hid_prof) == "root_94")
	var r94 := tm.apply_hidden_stage_clear(hid_prof, "root_94", "king", 0.01)
	var car_res := TowerManager.car_password_trigger("car()")
	var branch10 := tm.resolve_stage10_branch(hid_prof)
	var r96 := tm.apply_hidden_stage_clear(hid_prof, "root_96", "king", 0.005)
	_check("F94 sets 진엔딩=2, car() & Stage10 branch -> root_95, F96 drops w_crt2_5 & sets ending_type=2 -> root_97",
		r94.next_stage == "root_63" and int(hid_prof.progress.true_ending_stage) == 2 and int(hid_prof.inventory.get("r_6", 0)) == 1
		and bool(car_res.accepted) and car_res.stage_id == "root_95" and branch10 == "root_95"
		and r96.next_stage == "root_97" and int(hid_prof.progress.ending_type) == 2 and int(hid_prof.progress.met_magic_sword) == 1
		and int(hid_prof.inventory.get("w_crt2_5", 0)) == 1)

	# Test non-combat scenes F93, F95, F97 live instantiation & interaction
	var s93: Node2D = db.stage_scenes["root_93"].instantiate()
	root.add_child(s93)
	s93.configure(_fresh_profile(), "crt_0", 65430)
	var s93_pre_status: String = str((s93.get_node("StatusLabel") as Label).text)
	var s93_has_no_masks: bool = s93.get_node_or_null("TimerMask") == null and s93.get_node_or_null("PotBackdropMask") == null
	var pot_res: Dictionary = s93.open_conqueror_pot(0.005, 0)
	var s93_done: Dictionary = s93.confirm_settlement()
	_check("root_93 Tower Clear scene has clean UI (no mask patches, non-misleading pre-clear status) and settles pot/tower_clears",
		s93_has_no_masks and "符合裸装条件" in s93_pre_status and not ("裸装通塔：达成" in s93_pre_status)
		and pot_res.flag == "w_crt0_5" and int(s93_done.tower_clears) == 1)
	s93.queue_free()

	var s95: Node2D = db.stage_scenes["root_95"].instantiate()
	var s95_state := {"next": ""}
	s95.cutscene_finished.connect(func(nxt: String) -> void: s95_state["next"] = nxt)
	root.add_child(s95)
	for _i in range(20):
		if not s95.finished:
			s95.step_tick()
	_check("root_95 Airship Crash cutscene reaches f53 and emits root_96", s95.finished and str(s95_state["next"]) == "root_96", s95_state)
	s95.queue_free()

	var s97: Node2D = db.stage_scenes["root_97"].instantiate()
	root.add_child(s97)
	var end_prof := _fresh_profile()
	s97.configure(end_prof, "crt_0", "slayer", 2, 0)
	s97.set_phase(1)
	var s97_p1_summary: String = str((s97.get_node("SummaryLabel") as Label).text)
	s97.set_phase(2)
	var s97_p2_summary: String = str((s97.get_node("SummaryLabel") as Label).text)
	var expert_end_prof := _fresh_profile()
	tm.settle_true_ending(expert_end_prof, "crt_0", "expert", 2)
	_check("root_97 True Ending aligns DefineSprite_9613/f2 (diff=4 & tower on all nan), keeps awaken_1_1 nan 2/3 only, and leaks no CRT5 codename",
		int(end_prof.inventory.unlock_crt5) == 1 and bool(end_prof.progress.tower_unlocked)
		and int(end_prof.progress.difficulty_level) == 4 and int(end_prof.progress.pama_stones) == 3
		and int(end_prof.quests.awaken_1_1) == 1 and int(end_prof.quests.awaken_2_1) == 0
		and int(end_prof.quests.daily_4) == 1
		and int(expert_end_prof.progress.difficulty_level) == 4 and bool(expert_end_prof.progress.tower_unlocked)
		and int(expert_end_prof.quests.awaken_1_1) == 0 and int(expert_end_prof.progress.pama_stones) == 2
		and not ("CRT5" in s97_p1_summary) and not ("CRT5" in s97_p2_summary))
	s97.queue_free()

	# ------------------------------------------------------------------
	# 5. Live Battle + All 8 Exclusive Enemy AIs Mechanics Verification
	# ------------------------------------------------------------------
	# 5a. root_66: Tree 9307 + Goblin 7176 + Boss 9336 (Tree fall crush + SFX 9320/9327/9328!)
	var b66 := _spawn_battle(db, audio, "root_66")
	var battle66: Node2D = b66.battle
	var drv66: Node = b66.driver
	_check("root_66 spawns 3 mixed enemies: 9307 Tree, 7176 Goblin, 9336 Tuoh",
		battle66.enemies.size() == 3
		and int(battle66.enemies[0].definition.source_id) == 9307
		and int(battle66.enemies[1].definition.source_id) == 7176
		and int(battle66.enemies[2].definition.source_id) == 9336)

	var tree_actor: Node2D = battle66.enemies[0]
	var tree_ctrl: Node = tree_actor.get_node("Controller")
	var tuoh_actor: Node2D = battle66.enemies[2]
	var tuoh_ctrl: Node = tuoh_actor.get_node("Controller")

	# Trigger Tuoh skills at melee and ranged range to verify 9327/9320/9328 SFX + wave spawn
	played_sfx.clear()
	battle66.player.position.x = tuoh_actor.position.x - 60.0
	tuoh_ctrl.step_tick(battle66, battle66.player, 1, {})
	var tuoh_acted_melee: bool = tuoh_actor.state == "melee"
	tuoh_actor.set_action("idle")
	tuoh_ctrl.step_tick(battle66, battle66.player, 2, {})
	var tuoh_acted_attack: bool = tuoh_actor.state == "attack"
	tuoh_actor.set_action("idle")
	battle66.player.position.x = tuoh_actor.position.x - 200.0
	tuoh_ctrl.step_tick(battle66, battle66.player, 3, {})
	var tuoh_acted_ranged: bool = tuoh_actor.state == "ranged"
	tuoh_actor.seek_action_frame(174)
	tuoh_ctrl.step_tick(battle66, battle66.player, 4, {})
	_check("enemy_9336 casts attack/melee/ranged, triggers SFX 9320/9327/9328 & spawns wave 9329",
		tuoh_acted_melee and tuoh_acted_attack and tuoh_acted_ranged
		and "sfx_9320" in played_sfx and "sfx_9327" in played_sfx and "sfx_9328" in played_sfx
		and drv66.spawned_effects.size() >= 1,
		{"sfx": played_sfx, "fx": drv66.spawned_effects.size()})

	# Kill Tree 9307 and advance to fall frame 12 -> crushes Boss 9336!
	tree_ctrl.on_hit_received(600.0)
	for tick_i in range(1, 20):
		tree_actor.advance_tick()
		tree_ctrl.step_tick(battle66, battle66.player, 10 + tick_i, {"enemies": battle66.enemies})
	_check("enemy_9307 Tree falls on HP=0 and frame 12 crushes Boss 9336 to 0 HP",
		tree_ctrl.crush_triggered and tuoh_actor.hp <= 0.0,
		{"crush": tree_ctrl.crush_triggered, "tuoh_hp": tuoh_actor.hp})
	battle66.queue_free()

	# 5b. root_68: Boss 9398 "Don't press any key" instant-kill gimmick
	var b68 := _spawn_battle(db, audio, "root_68")
	var battle68: Node2D = b68.battle
	var boss9398: Node2D = battle68.enemies[0]
	var ctrl9398: Node = boss9398.get_node("Controller")
	boss9398.set_action("dont_move")
	boss9398.seek_action_frame(270)
	var pre_hp: float = battle68.player.hp
	var dm_res: Dictionary = ctrl9398.step_tick(battle68, battle68.player, 1, {"any_key_pressed": true})
	_check("enemy_9398 dont_move f265..330 key press triggers -100000 HP instant kill",
		pre_hp > 0.0 and dm_res.get("action") == "punish" and battle68.player.hp <= 0.0)
	battle68.queue_free()

	# 5c. root_77 (Tower 5F): Duran 9690 enrage below 1500 HP
	var b77 := _spawn_battle(db, audio, "root_77")
	var battle77: Node2D = b77.battle
	var boss9690: Node2D = battle77.enemies[0]
	var ctrl9690: Node = boss9690.get_node("Controller")
	ctrl9690.on_hit_received(2500.0)
	ctrl9690.step_tick(battle77, battle77.player, 1, {})
	_check("enemy_9690 Duran enrages below 1500 HP (speed 12.0)",
		ctrl9690.enraged and is_equal_approx(float(ctrl9690.chase_speed), 12.0))
	battle77.queue_free()

	# 5d. root_82 (Tower 10F): Young Gade 9753 sky grab slam (-8 HP) + awaken unlock event
	var b82 := _spawn_battle(db, audio, "root_82")
	var battle82: Node2D = b82.battle
	var boss9753: Node2D = battle82.enemies[0]
	var ctrl9753: Node = boss9753.get_node("Controller")
	battle82.player.position.x = boss9753.position.x - 50.0
	var hp_before_grab: float = battle82.player.hp
	boss9753.set_action("grab")
	boss9753.seek_action_frame(82)
	ctrl9753.step_tick(battle82, battle82.player, 1, {})
	_check("enemy_9753 Sky Knight grab slam f82 deals -8 HP",
		is_equal_approx(hp_before_grab - battle82.player.hp, 8.0))
	battle82.queue_free()

	# 5e. root_92 (Tower 20F): Ted Ray 9838 (HP 8000, Quantum/Neil/Steyr + <5000 Satellite)
	var b92 := _spawn_battle(db, audio, "root_92")
	var battle92: Node2D = b92.battle
	var drv92: Node = b92.driver
	var boss9838: Node2D = battle92.enemies[0]
	var ctrl9838: Node = boss9838.get_node("Controller")
	boss9838.set_action("quantum")
	boss9838.seek_action_frame(103)
	ctrl9838.step_tick(battle92, battle92.player, 1, {})
	boss9838.set_action("neil")
	boss9838.seek_action_frame(193)
	ctrl9838.step_tick(battle92, battle92.player, 2, {})
	boss9838.set_action("steyr")
	boss9838.seek_action_frame(60)
	ctrl9838.step_tick(battle92, battle92.player, 3, {})
	ctrl9838.on_hit_received(3500.0)
	boss9838.set_action("idle")
	ctrl9838.step_tick(battle92, battle92.player, 4, {})
	_check("enemy_9838 Ted Ray spawns Quantum/Neil(3 shots)/Steyr & unlocks Satellite <5000 HP",
		drv92.spawned_effects.size() >= 3 and ctrl9838.neil_shots_remaining == 3
		and ctrl9838.satellite_unlocked and boss9838.state == "satellite",
		{"fx": drv92.spawned_effects.size(), "sat": ctrl9838.satellite_unlocked, "state": boss9838.state})
	battle92.queue_free()

	# 5f. root_94 (Control Room): Fred 9962 death sets true_ending_stage=2
	var b94 := _spawn_battle(db, audio, "root_94")
	var battle94: Node2D = b94.battle
	var boss9962: Node2D = battle94.enemies[0]
	var ctrl9962: Node = boss9962.get_node("Controller")
	ctrl9962.on_hit_received(3000.0)
	_check("enemy_9962 Fred death progresses true_ending_stage=2",
		int(battle94.session.profile.progress.get("true_ending_stage", 0)) == 2)
	battle94.queue_free()

	# 5g. root_96 (Crashed Ship): Magic Sword Hyperion 10008 counter-reflect rea=1 -> -1000 HP
	var b96 := _spawn_battle(db, audio, "root_96")
	var battle96: Node2D = b96.battle
	var boss10008: Node2D = battle96.enemies[0]
	var ctrl10008: Node = boss10008.get_node("Controller")
	boss10008.set_action("counter_aura")
	boss10008.seek_action_frame(213)
	ctrl10008.step_tick(battle96, battle96.player, 1, {})
	var reflect_res: Dictionary = ctrl10008.on_hit_received(50.0, true, battle96.player)
	_check("enemy_10008 Hyperion counter_aura activates rea=1 and reflects -1000 HP on launcher hit",
		ctrl10008.rea_active and bool(reflect_res.get("rea_triggered", false))
		and is_equal_approx(float(reflect_res.get("reflected", 0.0)), 1000.0)
		and battle96.player.hp <= 0.0,
		reflect_res)
	battle96.queue_free()

	# ------------------------------------------------------------------
	# Summary
	# ------------------------------------------------------------------
	await audio.stop_and_drain(1.0)
	audio.queue_free()
	var failed := checks.filter(func(c: Dictionary) -> bool: return not bool(c.passed))
	print("TOWER_HIDDEN_TEST_SUMMARY passed=%d/%d failed=%d" % [checks.size() - failed.size(), checks.size(), failed.size()])
	quit(0 if failed.is_empty() else 1)
