extends SceneTree
## Comprehensive unit & integration test suite for:
##   1. 4 Companions Summon System (1..4, cooldowns, MP, variants, hitboxes, 4 SFX)
##   2. All 36 Weapons (crt_0..3 w1..w9) + All 24 Ornaments (n1..n8, b1..b8, r1..r8) + weaponmaster + secretweapon + crt_3 w3 3_gugu.mp3
##   3. Settlement Rules (Boss drops, difficulty 2->3->4, unlock_crt4/5, tower_unlocked, companions, awaken/daily quests, 진엔딩, Tower 20F)

var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("[FAIL] " + msg)


func _assert_approx(a: float, b: float, eps: float, msg: String) -> void:
	_assert(absf(a - b) <= eps, "%s (got=%s expected=%s)" % [msg, str(a), str(b)])


func _make_profile() -> Dictionary:
	var p := {
		"selection": {"character_id": "crt_0", "difficulty_id": "king"},
		"progress": {"gold": 0, "clear_cubes": 200, "pama_stones": 0, "difficulty_level": 2, "tower_clears": 0},
		"inventory": {"haring": 0, "unlock_crt4": 0, "unlock_crt5": 0},
		"equipment": {
			"weapons": {"crt_0": 0, "crt_1": 0, "crt_2": 0, "crt_3": 0},
			"necklaces": {"crt_0": 0, "crt_1": 0, "crt_2": 0, "crt_3": 0},
			"bracelets": {"crt_0": 0, "crt_1": 0, "crt_2": 0, "crt_3": 0},
			"rings": {"crt_0": 0, "crt_1": 0, "crt_2": 0, "crt_3": 0},
			"avatars": {"crt_0": 1, "crt_1": 1, "crt_2": 1, "crt_3": 1},
		},
		"quests": {},
		"cheats": {},
	}
	SettlementRules.ensure_profile_fields(p)
	return p


func _run() -> void:
	_test_audio_preloads()
	_test_companions_system()
	_test_companion_hud()
	_test_all_36_weapons()
	_test_all_24_ornaments()
	_test_secret_weapon_and_prefabs()
	_test_settlement_rules()

	print(JSON.stringify({
		"suite": "test_companions_equip",
		"checks": _checks,
		"failures": _failures.size(),
		"failed_details": _failures,
	}))
	quit(0 if _failures.is_empty() else 1)


func _test_audio_preloads() -> void:
	# Verify all 5 assigned original SFX load as valid AudioStream resources
	for alias: String in ["sfx_crt3_gugu", "sfx_comp_garder_7514", "sfx_comp_garder_7523", "sfx_comp_garder_7548", "sfx_comp_garder_7553"]:
		var st: AudioStream = CompanionEffectNode.SFX_STREAMS.get(alias) as AudioStream
		_assert(st != null, "Missing SFX preload for %s" % alias)
	_assert(EquipmentEffectEngine.SFX_CRT3_GUGU != null, "EquipmentEffectEngine.SFX_CRT3_GUGU must be valid AudioStream")


func _test_companions_system() -> void:
	var mgr := CompanionManager.new()
	root.add_child(mgr)
	var prof := _make_profile()
	mgr.configure(prof, {})

	# Locked rejection
	var locked := mgr.try_summon(1, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(not bool(locked.ok) and str(locked.reason) == "locked", "Slot 1 should fail when locked")

	# Unlock all 4 companions
	prof.progress.companions = {"asura": true, "garder": true, "mage": true, "hidden": true}
	mgr.configure(prof, {})

	# Insufficient MP (<5) fails for slots 1..3, succeeds for slot 4 (0 MP!)
	var low_mp := mgr.try_summon(1, {"position": Vector2(180, 334), "facing": 1}, 4.0)
	_assert(not bool(low_mp.ok) and str(low_mp.reason) == "mp_insufficient", "Slot 1 needs 5 MP")
	var fred_zero_mp := mgr.try_summon(4, {"position": Vector2(180, 334), "facing": 1}, 0.0)
	_assert(bool(fred_zero_mp.ok) and float(fred_zero_mp.mp_spent) == 0.0, "Slot 4 Hidden Fred costs 0 MP")
	var fred_inst: CompanionEffectNode = fred_zero_mp.instance
	_assert_approx(fred_inst.position.x, 380.0, 0.1, "Hidden Fred spawns at player.x + 200 * facing")

	# Step Fred through entry -> 148f storm -> exit and verify exact DefineSprite_10025 frame table:
	# f23(130) + f48(27) + f57..116 (23*10=230) + f128(70) = 457 dmg, plus 10028 f18 hitstun-f2 (+3 only when hit_marker_frame==2)
	var fred_enemy := {"id": "e_fred", "hp": 1000.0, "x": 380.0, "y": 326.0, "hit_marker_frame": 0, "rect": Rect2(340, 240, 80, 100)}
	var fred_hit_frames: Dictionary = {}
	fred_inst.enemy_hit_applied.connect(func(_eid: String, dmg: float, _g: float, _p: float, _tag: String) -> void:
		fred_hit_frames[fred_inst._storm_frame] = float(fred_hit_frames.get(fred_inst._storm_frame, 0.0)) + dmg
	)
	for _i in range(180):
		mgr.step_tick([fred_enemy], {"grounded": true})
	_assert_approx(float(fred_hit_frames.get(23, 0.0)), 130.0, 0.01, "Fred 10025 f23 deals 30+100=130 dmg")
	_assert_approx(float(fred_hit_frames.get(48, 0.0)), 27.0, 0.01, "Fred 10025 f48 deals 10+17=27 dmg")
	_assert_approx(float(fred_hit_frames.get(57, 0.0)), 10.0, 0.01, "Fred 10025 f57 accelerating slash deals 10 dmg")
	_assert_approx(float(fred_hit_frames.get(116, 0.0)), 10.0, 0.01, "Fred 10025 f116 final rapid slash deals 10 dmg")
	_assert_approx(float(fred_hit_frames.get(128, 0.0)), 70.0, 0.01, "Fred 10025 f128 finisher deals 40+30=70 dmg")
	_assert(fred_hit_frames.size() == 26, "Fred 10025 triggers exact 26 hit frames (got %d)" % fred_hit_frames.size())
	_assert_approx(float(fred_enemy.hp), 1000.0 - 457.0, 0.01, "Fred 10025 total exact damage without hitstun-f2 is 457 (got hp=%s)" % str(fred_enemy.hp))
	_assert(not bool(mgr.snapshot().hidden_busy), "Hidden Fred finishes and clears hidden_busy")

	# Verify 10028 f18 hp-=3 triggers ONLY when enemy hit_marker_frame == 2
	var fred_probe := (ResourceLoader.load("res://scenes/effects/companions/hidden_fred.tscn") as PackedScene).instantiate() as CompanionEffectNode
	root.add_child(fred_probe)
	fred_probe.configure_standalone(1)
	var e_f2 := {"id": "e_f2", "hp": 100.0, "x": 9999.0, "y": 9999.0, "hit_marker_frame": 2, "rect": Rect2(9900, 9900, 50, 50)}
	var e_f1 := {"id": "e_f1", "hp": 100.0, "x": 9999.0, "y": 9999.0, "hit_marker_frame": 1, "rect": Rect2(9900, 9900, 50, 50)}
	fred_probe.current_frame = 18
	fred_probe.step_tick_standalone([e_f2, e_f1]) # enters storm
	fred_probe.step_tick_standalone([e_f2, e_f1]) # storm f1 (non-hit frame, checks hit_marker_frame==2 only)
	_assert_approx(float(e_f2.hp), 97.0, 0.01, "10028 f18 deals -3 dmg when enemy hit_marker_frame==2")
	_assert_approx(float(e_f1.hp), 100.0, 0.01, "10028 f18 deals 0 dmg when enemy hit_marker_frame!=2")
	fred_probe.queue_free()

	# Once per stage unless thereisnospoon
	var fred_again := mgr.try_summon(4, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(not bool(fred_again.ok) and str(fred_again.reason) == "already_used_this_stage", "Fred is once per stage without cheat")

	# 1. Asura Normal: darken + freeze shatter + damage + 800f cooldown + shared _root.동료 lock
	var asura_res := mgr.handle_input({"companion_1": true}, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(asura_res.ok) and str(asura_res.variant) == "asura_normal" and float(asura_res.mp_spent) == 5.0, "Slot 1 summons asura_normal for 5 MP")
	# Shared lock prevents slot 2 while slot 1 active
	var busy_res := mgr.try_summon(2, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(not bool(busy_res.ok) and str(busy_res.reason) == "stage_busy", "Slots 1..3 share _root.동료 stage lock")
	var asura_enemy := {"id": "e_asura", "hp": 200.0, "x": 200.0, "y": 334.0, "frozen": true, "rect": Rect2(180, 220, 60, 110)}
	for _i in range(60):
		mgr.step_tick([asura_enemy], {})
	_assert(bool(asura_enemy.get("freeze_shattered", false)), "Asura normal shatters frozen target")
	_assert_approx(float(asura_enemy.hp), 140.0, 0.1, "Asura normal f18(25)+f27(35) deals 60 total dmg")
	_assert(int(mgr.snapshot().slots[1].cooldown_ticks) > 700, "Asura has 800f cooldown")

	# 1b. Asura Enhanced (sura_mode = 1)
	mgr.configure(prof, {"sura_mode": 1, "zero_cooldown": true})
	var asura_enh := mgr.try_summon(1, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(asura_enh.ok) and str(asura_enh.variant) == "asura_enhanced", "sura_mode=1 selects asura_enhanced")
	var enh_enemy := {"id": "e_enh", "hp": 200.0, "x": 180.0, "y": 334.0, "rect": Rect2(150, 240, 80, 100)}
	for _i in range(60):
		mgr.step_tick([enh_enemy], {})
	_assert_approx(float(enh_enemy.hp), 120.0, 0.1, "Asura enhanced 4x20 = 80 dmg")

	# 2a. Garder Normal: 7514.mp3 (f58) + 7523.mp3 (f94, offset 0.08617s) + push +30px + 785f CD
	mgr.configure(prof, {"slash_mode": 0, "zero_cooldown": false})
	var garder_n := mgr.try_summon(2, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(garder_n.ok) and str(garder_n.variant) == "garder_normal", "Slot 2 normal summons garder_normal")
	var gn_node: CompanionEffectNode = garder_n.instance
	var gn_enemy := {"id": "e_gn", "hp": 300.0, "x": 120.0, "y": 334.0, "rect": Rect2(100, 240, 60, 100)}
	var gn_audio_seen: Array[Dictionary] = []
	gn_node.audio_triggered.connect(func(a: String, sp: String, off: float) -> void: gn_audio_seen.append({"sound": a, "path": sp, "offset": off}))
	for _i in range(60):
		mgr.step_tick([gn_enemy], {})
	_assert(gn_audio_seen.size() == 2, "Garder normal triggers 2 audio cues (7514 & 7523)")
	_assert(str(gn_audio_seen[0].sound) == "sfx_comp_garder_7514" and str(gn_audio_seen[0].path).ends_with("7514.mp3"), "Garder normal plays 7514.mp3")
	_assert(str(gn_audio_seen[1].sound) == "sfx_comp_garder_7523" and absf(float(gn_audio_seen[1].offset) - 0.08617) < 0.001, "Garder normal plays 7523.mp3 with 0.08617s inPoint offset")
	_assert(float(gn_enemy.hp) < 300.0 and float(gn_enemy.x) > 120.0, "Garder normal damages and pushes enemy")
	_assert(int(mgr.snapshot().slots[2].cooldown_ticks) > 700, "Garder has 785f cooldown")

	# 2b. Garder Slash (slash_mode = 2): 7x 7548.mp3 + 7553.mp3 + 7523.mp3 + finisher 90 dmg
	mgr.configure(prof, {"slash_mode": 2, "zero_cooldown": true})
	var garder_s := mgr.try_summon(2, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(garder_s.ok) and str(garder_s.variant) == "garder_slash", "slash_mode=2 summons garder_slash")
	var gs_node: CompanionEffectNode = garder_s.instance
	var gs_audio: Dictionary = {}
	gs_node.audio_triggered.connect(func(a: String, _sp: String, _off: float) -> void: gs_audio[a] = int(gs_audio.get(a, 0)) + 1)
	var gs_enemy := {"id": "e_gs", "hp": 500.0, "x": 180.0, "y": 334.0, "rect": Rect2(140, 240, 80, 100)}
	for _i in range(70):
		mgr.step_tick([gs_enemy], {})
	_assert(int(gs_audio.get("sfx_comp_garder_7548", 0)) == 7, "Garder slash triggers 7548.mp3 7 times")
	_assert(int(gs_audio.get("sfx_comp_garder_7553", 0)) == 1, "Garder slash triggers 7553.mp3 once")
	_assert(int(gs_audio.get("sfx_comp_garder_7523", 0)) == 1, "Garder slash triggers 7523.mp3 once")
	_assert_approx(float(gs_enemy.hp), 195.0, 0.1, "Garder slash 6*30+35+90 = 305 total dmg")

	# 3a. Esther (mage_mode = 0): 50 + 150 + 200 = 400 dmg
	mgr.configure(prof, {"mage_mode": 0, "zero_cooldown": true})
	var est_res := mgr.try_summon(3, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(est_res.ok) and str(est_res.variant) == "esther", "mage_mode=0 summons esther")
	var est_enemy := {"id": "e_est", "hp": 500.0, "x": 280.0, "y": 334.0, "rect": Rect2(240, 230, 80, 110)}
	for _i in range(80):
		mgr.step_tick([est_enemy], {})
	_assert_approx(float(est_enemy.hp), 100.0, 0.1, "Esther deals 50+150+200 = 400 dmg")

	# 3b. Leona (mage_mode = 1): heals grounded player HP +10 at f340
	mgr.configure(prof, {"mage_mode": 1, "zero_cooldown": true})
	var leo_res := mgr.try_summon(3, {"position": Vector2(180, 334), "facing": 1}, 50.0)
	_assert(bool(leo_res.ok) and str(leo_res.variant) == "leona", "mage_mode=1 summons leona")
	var leo_player := {"hp": 70.0, "max_hp": 100.0, "grounded": true}
	var leo_enemy := {"id": "e_leo", "hp": 300.0, "x": 200.0, "y": 334.0, "rect": Rect2(160, 250, 80, 100)}
	for _i in range(120):
		mgr.step_tick([leo_enemy], leo_player)
	_assert_approx(float(leo_player.hp), 80.0, 0.1, "Leona heals grounded player +10 HP at f340")
	_assert(float(leo_enemy.hp) < 200.0, "Leona deals multi-hit + finisher damage")

	mgr.queue_free()


func _test_companion_hud() -> void:
	var packed := ResourceLoader.load("res://scenes/ui/companion_hud.tscn") as PackedScene
	_assert(packed != null, "companion_hud.tscn loads cleanly")
	var hud := packed.instantiate() as CompanionHud
	root.add_child(hud)
	hud.sync_from_manager({
		"mage_mode": 1,
		"slots": {
			1: {"unlocked": true, "cooldown_ticks": 400, "cooldown_ratio": 0.5},
			2: {"unlocked": false, "cooldown_ticks": 0, "cooldown_ratio": 0.0},
			3: {"unlocked": true, "cooldown_ticks": 0, "cooldown_ratio": 0.0, "used_this_stage": false},
			4: {"unlocked": true, "cooldown_ticks": 0, "cooldown_ratio": 1.0, "used_this_stage": true},
		},
	})
	_assert(hud.get_node("Slot1").visible, "Unlocked Slot1 visible")
	_assert(not hud.get_node("Slot2").visible, "Locked Slot2 hidden")
	_assert((hud.get_node("Slot3/Icon") as TextureRect).texture == CompanionHud.TEX_LEONA, "Slot3 switches icon to Leona when mage_mode=1")
	_assert(hud.get_node("Slot1/CooldownMask").visible, "Slot1 cooldown mask active at 50%")
	_assert(hud.get_node("Slot4/CooldownLabel").text == "X", "Slot4 shows X when used_this_stage")
	hud.queue_free()


func _eng(fam: String, w: int = 0, n: int = 0, b: int = 0, r: int = 0, extra_cheats: Dictionary = {}) -> EquipmentEffectEngine:
	var e := EquipmentEffectEngine.new()
	var prof := _make_profile()
	for k: String in extra_cheats:
		prof.cheats[k] = extra_cheats[k]
	e.configure({"family": fam, "weapon_id": w, "necklace_id": n, "bracelet_id": b, "ring_id": r}, prof)
	return e


func _has_spawn(res: Dictionary, eid: String) -> bool:
	for s: Dictionary in res.get("spawns", []):
		if str(s.get("effect_id", "")) == eid:
			return true
	return false


func _has_status(res: Dictionary, st: String) -> bool:
	for s: Dictionary in res.get("statuses", []):
		if str(s.get("status", "")) == st:
			return true
	return false


func _test_all_36_weapons() -> void:
	var roll_hit := func() -> float: return 0.0001
	var roll_miss := func() -> float: return 0.99

	# === CRT_0 (w1..w9) ===
	var e := _eng("crt_0", 1); e.set_rng(roll_hit)
	_assert(_has_spawn(e.on_hit_enemy({}), "gaebolg_punch"), "crt_0 w1 1% spawns gaebolg_punch")
	e.gaebolg_active = false; e.set_rng(roll_miss)
	_assert(not _has_spawn(e.on_hit_enemy({}), "gaebolg_punch"), "crt_0 w1 miss does not spawn")

	e = _eng("crt_0", 2)
	_assert(int(e.on_skill_cast({"skill_id": "sniper"}).mods.get("sniper_ammo", 0)) == 9, "crt_0 w2 Neil Sniper +4 (9 shots)")

	e = _eng("crt_0", 3)
	var ps := e.get_passive_stats()
	_assert("m61_mine" in ps.unlocked_skills and absf(float(ps.skill_range_mult) - 1.30) < 0.01 and int(ps.fire_stat) == 15, "crt_0 w3 unlocks m61_mine, +30% range, +15 fire")
	_assert_approx(e.modify_damage(10.0, {"is_fire_skill": true}), 25.0, 0.01, "crt_0 w3 fire explosion +15")

	e = _eng("crt_0", 4)
	_assert(int(e.get_passive_stats().penetration_passper) == 85, "crt_0 w4 passper=85")
	for _k in range(50):
		e.on_kill()
	_assert(e.dgun_stacks == 44, "crt_0 w4 kill stack caps at 44")
	_assert_approx(e.modify_damage(10.0, {}), 54.0, 0.01, "crt_0 w4 adds +44 dmg")

	e = _eng("crt_0", 5); e.set_rng(roll_hit)
	_assert_approx(e.modify_damage(10.0, {"enemy_frozen": true}), 98.0, 0.01, "crt_0 w5 +8 flat +80 frozen shatter")
	_assert(_has_spawn(e.on_hit_enemy({}), "ice_needle"), "crt_0 w5 10% spawns ice_needle")
	_assert(bool(e.get_passive_stats().ice_conversion), "crt_0 w5 enables ice_conversion")

	e = _eng("crt_0", 6)
	_assert(int(e.get_passive_stats().penetration_passper) == 1, "crt_0 w6 passper=1 (+100% pen)")
	_assert_approx(e.modify_damage(10.0, {"silver_bullet": true}), 24.0, 0.01, "crt_0 w6 +4 flat +10 silver")
	_assert(e.modify_cooldown("fire_bullet", 200) == 0, "crt_0 w6 fire_bullet 0 CD")

	e = _eng("crt_0", 7)
	_assert(bool(e.on_attack({"air_attack": true, "fire_bullet": true}).flags.get("air_shot_triggered", false)), "crt_0 w7 air shot auto-trigger")

	e = _eng("crt_0", 8); e.set_rng(func() -> float: return 0.025)
	_assert(_has_spawn(e.on_hit_enemy({}), "gaebolg_punch"), "crt_0 w8 3% spawns gaebolg_punch at 0.025")
	_assert(e.modify_cooldown("freeze_grenade", 300) < 120, "crt_0 w8 reduces freeze_grenade CD")

	e = _eng("crt_0", 9)
	_assert(bool(e.on_attack({"attack_id": "basic"}).flags.get("shotgun_mode", false)), "crt_0 w9 shotgun basic")
	_assert_approx(e.modify_damage(40.0, {"skill_id": "sniper"}), 300.0, 0.01, "crt_0 w9 Neil Sniper 300 dmg (600%+)")
	_assert(int(e.on_skill_cast({"skill_id": "sniper"}).mods.get("sniper_ammo", 0)) == 1, "crt_0 w9 Neil Sniper 1 shot")
	_assert_approx(e.modify_damage(100.0, {"skill_id": "other_skill"}), 170.0, 0.01, "crt_0 w9 +70% skill scaling")

	# === CRT_1 (w1..w9) ===
	e = _eng("crt_1", 1)
	_assert(int(e.on_skill_cast({"skill_id": "wild_shot"}).mods.get("wild_shot_extra_hits", 0)) == 5, "crt_1 w1 Wild Shot +5")

	e = _eng("crt_1", 2); e.set_rng(roll_hit)
	_assert(_has_status(e.on_hit_enemy({}), "bleed"), "crt_1 w2 5% bleed")
	_assert(_has_spawn(e.on_player_hurt({}), "gunhawk"), "crt_1 w2 5% on hurt spawns gunhawk")

	e = _eng("crt_1", 3)
	_assert("ex_air_raid" in e.get_passive_stats().unlocked_skills, "crt_1 w3 unlocks ex_air_raid")
	_assert(bool(e.on_skill_cast({"skill_id": "mach_kick"}).mods.get("enhanced_martial", false)), "crt_1 w3 enhances mach_kick")

	e = _eng("crt_1", 4); e.set_rng(roll_hit)
	_assert_approx(e.modify_damage(10.0, {"is_shot": true}), 238.0, 0.01, "crt_1 w4 shot +8 +220 crit")
	e.set_rng(roll_miss)
	_assert_approx(e.modify_damage(10.0, {"is_shot": false}), 16.0, 0.01, "crt_1 w4 non-crit +6")

	e = _eng("crt_1", 5); e.set_rng(roll_hit)
	_assert(e.modify_damage(10.0, {"is_shot": true}) > 999999.0, "crt_1 w5 0.1% instant kill +999999")
	_assert(str(e.on_attack({}).flags.get("projectile_override", "")) == "pad_bullet", "crt_1 w5 fires pad_bullet")

	e = _eng("crt_1", 6)
	_assert(e.modify_cooldown("windmill", 100) == 1, "crt_1 w6 Windmill -99% CD")

	e = _eng("crt_1", 7)
	_assert(bool(e.on_skill_cast({"skill_id": "wild_shot"}).mods.get("trigger_fire_bullet", false)), "crt_1 w7 Wild Shot triggers fire bullet")

	e = _eng("crt_1", 8); e.set_rng(roll_hit)
	var h8 := e.on_player_hurt({})
	_assert(_has_spawn(h8, "gunhawk") and absf(float(h8.restore_mp) - 5.0) < 0.01, "crt_1 w8 hurt 5% gunhawk + 30% +5 MP")

	e = _eng("crt_1", 9)
	_assert(int(e.get_passive_stats().penetration_passper) == 25, "crt_1 w9 passper=25 (+60% pen)")
	_assert(e.modify_cooldown("revenger", 264) == 0, "crt_1 w9 Revenger 0 CD")

	# === CRT_2 (w1..w9) ===
	e = _eng("crt_2", 1)
	_assert(_has_spawn(e.on_hit_enemy({}), "explosion"), "crt_2 w1 100% explosion")

	e = _eng("crt_2", 2)
	_assert(e.modify_cooldown("fury", 375) <= 4, "crt_2 w2 Fury -99% CD")

	e = _eng("crt_2", 3)
	_assert("ex_gore_grasp" in e.get_passive_stats().unlocked_skills and absf(float(e.get_passive_stats().bleed_mult) - 1.5) < 0.01, "crt_2 w3 unlocks EX + bleed +50%")
	_assert(e.on_skill_cast({"skill_id": "fury"}).spawns.size() == 2, "crt_2 w3 Fury spawns dual real_fury")

	e = _eng("crt_2", 4)
	_assert_approx(e.modify_damage(10.0, {}), 30.0, 0.01, "crt_2 w4 +20 flat dmg")

	e = _eng("crt_2", 5); e.set_rng(roll_hit)
	_assert_approx(e.modify_damage(10.0, {}), 24.0, 0.01, "crt_2 w5 +14 flat dmg")
	_assert(_has_spawn(e.on_hit_enemy({}), "tombstone"), "crt_2 w5 44% tombstone")
	_assert(_has_spawn(e.on_player_hurt({}), "dark_thunderbolt"), "crt_2 w5 44% on hurt dark_thunderbolt")

	e = _eng("crt_2", 6)
	_assert(_has_spawn(e.on_skill_cast({"skill_id": "mountainous_wheel"}), "earthquake_wave"), "crt_2 w6 spawns earthquake_wave")

	e = _eng("crt_2", 7)
	_assert(e.modify_cooldown("cross_slash", 100) == 0, "crt_2 w7 Cross Slash 0 CD")
	_assert_approx(e.modify_damage(10.0, {"enemy_bleeding": true}), 15.0, 0.01, "crt_2 w7 +5 vs bleeding")

	e = _eng("crt_2", 8); e.set_rng(roll_hit)
	var h28 := e.on_hit_enemy({"enemy_bleeding": true})
	_assert(absf(float(h28.heal_hp) - 2.0) < 0.01 and absf(float(h28.heal_mp) - 2.0) < 0.01, "crt_2 w8 8% vs bleeding heals HP+2 MP+2")
	_assert(_has_spawn(e.on_skill_cast({"skill_id": "fury", "enemies": [{"hp": 50, "x": 200, "y": 300}]}), "fury_burst"), "crt_2 w8 30% secondary fury")

	e = _eng("crt_2", 9); e.set_rng(roll_hit)
	var h29 := e.on_hit_enemy({})
	_assert(_has_spawn(h29, "explosion") and _has_spawn(h29, "lava"), "crt_2 w9 100% explosion + 8% lava")
	_assert(int(e.get_passive_stats().fire_stat) == 12, "crt_2 w9 fire +12")

	# === CRT_3 (w1..w9) ===
	e = _eng("crt_3", 1)
	_assert(int(e.on_skill_cast({"skill_id": "raging_dragon"}).mods.get("raging_dragon_hits", 0)) == 6, "crt_3 w1 RDS +3 (6 dashes)")

	e = _eng("crt_3", 2); e.set_rng(roll_hit)
	_assert(_has_status(e.on_hit_enemy({}), "shock") and int(e.get_passive_stats().shock_duration) == 150, "crt_3 w2 8% shock extended 150t")
	var pull_e := {"id": "e_sh", "hp": 50.0, "x": 300.0, "shocked": true}
	e.step_tick({"player_position": Vector2(100, 300), "enemies": [pull_e]})
	_assert_approx(float(pull_e.x), 298.0, 0.01, "crt_3 w2 pulls shocked enemy -2px/tick")

	# crt_3 w3: real-time set_weapon_id(3) sword wave WITHOUT Pigeon avatar plays lightsaber (NOT 3_gugu.mp3!)
	e = _eng("crt_3", 0)
	_assert(not _has_spawn(e.on_skill_cast({"skill_id": "draw_sword"}), "sword_wave_gugu"), "crt_3 w0 does not emit sword wave")
	e.set_weapon_id(3)
	var w3_cast := e.on_skill_cast({"skill_id": "draw_sword"})
	_assert(_has_spawn(w3_cast, "sword_wave_gugu"), "crt_3 w3 real-time weapon_id=3 spawns sword_wave_gugu")
	_assert(w3_cast.audio_cues.size() == 1 and str(w3_cast.audio_cues[0].sound) == "lightsaber", "crt_3 w3 with default avatar uses lightsaber cue, NOT 3_gugu.mp3")
	var w3_atk := e.on_attack({"attack_id": "basic"})
	_assert(w3_atk.audio_cues.size() == 1 and str(w3_atk.audio_cues[0].sound) == "lightsaber", "crt_3 w3 default avatar basic does NOT play 3_gugu.mp3")

	# 3_gugu.mp3 triggers ONLY when crt_3 wears Pigeon avatar (avatar_id == 4), regardless of weapon!
	var e_pigeon := EquipmentEffectEngine.new()
	e_pigeon.configure({"family": "crt_3", "character_id": "crt_3", "weapon_id": 0, "avatar_id": 4}, _make_profile())
	var pig_atk := e_pigeon.on_attack({"attack_id": "basic"})
	_assert(pig_atk.audio_cues.size() == 1 and str(pig_atk.audio_cues[0].sound) == "sfx_crt3_gugu", "crt_3 avatar_id==4 (Pigeon) triggers 3_gugu.mp3 even without w3")
	var e_other_av4 := EquipmentEffectEngine.new()
	e_other_av4.configure({"family": "crt_0", "character_id": "crt_0", "weapon_id": 0, "avatar_id": 4}, _make_profile())
	_assert(e_other_av4.on_attack({"attack_id": "basic"}).audio_cues.is_empty(), "Non-crt_3 with avatar_id==4 does NOT trigger 3_gugu.mp3")

	e = _eng("crt_3", 4); e.set_rng(roll_hit)
	_assert_approx(e.modify_damage(10.0, {}), 18.0, 0.01, "crt_3 w4 +8 flat dmg")
	_assert(_has_spawn(e.on_hit_enemy({}), "explosion"), "crt_3 w4 10% explosion")
	_assert(_has_spawn(e.on_attack({"attack_id": "basic"}), "light_flame"), "crt_3 w4 basic spawns light_flame")

	e = _eng("crt_3", 5)
	_assert(absf(float(e.get_passive_stats().move_speed) - 3.0) < 0.01 and "ex_weapon" in e.get_passive_stats().unlocked_skills, "crt_3 w5 speed+3 & ex_weapon")
	_assert(bool(e.on_skill_cast({"skill_id": "charge_crash"}).mods.get("charge_drag", false)), "crt_3 w5 charge_crash drag")

	e = _eng("crt_3", 6)
	_assert_approx(e.modify_damage(10.0, {"combo": 12}), 25.0, 0.01, "crt_3 w6 +3 + combo")

	e = _eng("crt_3", 7); e.set_rng(roll_hit)
	var h37 := e.on_hit_enemy({"enemy_shocked": true})
	_assert(_has_status(h37, "shock") and _has_status(h37, "stun") and _has_spawn(h37, "lightning"), "crt_3 w7 shock+stun & 20% lightning vs shocked")

	e = _eng("crt_3", 8)
	_assert_approx(e.modify_damage(10.0, {}), 24.0, 0.01, "crt_3 w8 +14 flat dmg")
	_assert(_has_spawn(e.on_attack({}), "demon_clone"), "crt_3 w8 spawns demon_clone")

	e = _eng("crt_3", 9); e.set_rng(roll_hit)
	var h39 := e.on_hit_enemy({})
	_assert(_has_spawn(h39, "explosion") and _has_spawn(h39, "light_flame") and _has_spawn(h39, "fire_blast"), "crt_3 w9 15% explosion + 15% light_flame + 10% fire_blast")

	# weaponmaster activates all weapons simultaneously
	var wm := _eng("crt_2", 0, 0, 0, 0, {"weaponmaster": true})
	wm.set_rng(roll_hit)
	_assert(_has_spawn(wm.on_hit_enemy({}), "tombstone") and _has_spawn(wm.on_hit_enemy({}), "lava"), "weaponmaster activates all family weapons")


func _test_all_24_ornaments() -> void:
	var roll_hit := func() -> float: return 0.0001
	# Necklaces n1..n8
	_assert_approx(float(_eng("crt_0", 0, 1).get_passive_stats().hp_bonus), 20.0, 0.01, "n1 HP+20")
	_assert_approx(float(_eng("crt_0", 0, 2).get_passive_stats().move_speed), 5.0, 0.01, "n2 speed+5")
	var en3 := _eng("crt_0", 0, 3); en3.set_rng(roll_hit)
	var rn3 := en3.on_hit_enemy({})
	_assert(_has_status(rn3, "bleed") and _has_spawn(rn3, "fury_burst"), "n3 4% bleed + 1% fury_burst")
	_assert_approx(_eng("crt_0", 0, 4).modify_damage(10.0, {"is_fire_skill": true}), 18.0, 0.01, "n4 fire +8")
	_assert_approx(_eng("crt_0", 0, 5).modify_damage(40.0, {"skill_id": "sniper"}), 60.0, 0.01, "n5 Neil Sniper +20 (40->60)")
	var en6 := _eng("crt_0", 0, 6); en6.set_rng(roll_hit)
	_assert(_has_status(en6.on_hit_enemy({}), "shock") and absf(en6.modify_damage(10.0, {"enemy_shocked": true}) - 13.0) < 0.01, "n6 3% shock +3 dmg vs shocked")
	var en7 := _eng("crt_0", 0, 7)
	_assert_approx(float(en7.step_tick({"player_hp": 100.0}).hp_drain), 0.01, 0.0001, "n7 drains 0.01 HP/tick")
	_assert_approx(en7.modify_damage(10.0, {}), 30.0, 0.01, "n7 +20 dmg")
	_assert_approx(_eng("crt_0", 0, 8).modify_damage(10.0, {}), 20.0, 0.01, "n8 +10 dmg")

	# Bracelets b1..b8
	_assert_approx(float(_eng("crt_0", 0, 0, 1).get_passive_stats().hp_bonus), 15.0, 0.01, "b1 HP+15")
	_assert_approx(float(_eng("crt_0", 0, 0, 2).get_passive_stats().bleed_tick_bonus), 8.0, 0.01, "b2 bleed +8")
	_assert_approx(_eng("crt_0", 0, 0, 3).modify_damage(10.0, {"is_fire_skill": true}), 15.0, 0.01, "b3 fire +5")
	_assert(_eng("crt_0", 0, 0, 4).modify_cooldown("sniper_cast", 100) == 30, "b4 Neil Sniper cast -70%")
	_assert_approx(_eng("crt_0", 0, 0, 5).modify_damage(10.0, {"air_attack": true}), 17.0, 0.01, "b5 air attack +7 (crt_0)")
	_assert_approx(_eng("crt_2", 0, 0, 5).modify_damage(10.0, {"air_attack": true}), 20.0, 0.01, "b5 air attack +10 (crt_2)")
	_assert_approx(_eng("crt_0", 0, 0, 6).modify_damage(10.0, {}), 15.0, 0.01, "b6 +5 dmg")
	var eb7 := _eng("crt_0", 0, 0, 7).get_passive_stats()
	_assert_approx(float(eb7.hp_bonus), 40.0, 0.01, "b7 HP+40")
	_assert_approx(float(eb7.move_speed), -3.5, 0.01, "b7 speed-3.5")
	var eb8 := _eng("crt_0", 0, 0, 8)
	_assert(bool(eb8.get_passive_stats().no_knockback) and bool(eb8.on_player_hurt({}).no_knockback), "b8 HP+20 & no_knockback")

	# Rings r1..r8
	var er1 := _eng("crt_0", 0, 0, 0, 1).get_passive_stats()
	_assert_approx(float(er1.hp_bonus), 10.0, 0.01, "r1 HP+10")
	_assert_approx(float(er1.move_speed), 1.0, 0.01, "r1 speed+1")
	_assert_approx(_eng("crt_0", 0, 0, 0, 2).modify_damage(10.0, {"enemy_bleeding": true}), 15.0, 0.01, "r2 +5 vs bleeding")
	_assert_approx(_eng("crt_1", 0, 0, 0, 3).modify_damage(10.0, {"skill_id": "mach_kick"}), 60.0, 0.01, "r3 Ranger mach_kick +50")
	var er4 := _eng("crt_0", 0, 0, 0, 4); er4.set_rng(roll_hit)
	var res_r4 := er4.on_hit_enemy({"enemy_bleeding": true})
	_assert_approx(float(res_r4.bonus_damage), 100.0, 0.01, "r4 2% vs bleeding +100 dmg")
	_assert(int(res_r4.cubes_consumed) == 1 and int(er4.profile_ref.progress.clear_cubes) == 199, "r4 consumes 1 clear cube")
	var er5 := _eng("crt_0", 0, 0, 0, 5); er5.set_rng(roll_hit)
	var res_r5 := er5.on_hit_enemy({"enemy_shocked": true})
	_assert_approx(float(res_r5.bonus_damage), 100.0, 0.01, "r5 2% vs shocked +100 dmg")
	_assert(int(res_r5.cubes_consumed) == 1, "r5 consumes 1 clear cube")
	_assert_approx(_eng("crt_0", 0, 0, 0, 6).modify_damage(10.0, {}), 15.0, 0.01, "r6 +5 dmg")
	var er7 := _eng("crt_0", 0, 0, 0, 7)
	var ps7 := er7.get_passive_stats()
	_assert_approx(float(ps7.hp_bonus), -50.0, 0.01, "r7 HP-50")
	_assert_approx(float(ps7.mp_bonus), 100.0, 0.01, "r7 MP+100")
	_assert_approx(er7.modify_damage(10.0, {}), 22.0, 0.01, "r7 +12 dmg")
	var er8 := _eng("crt_0", 0, 0, 0, 8)
	_assert_approx(float(er8.get_passive_stats().mp_bonus), 30.0, 0.01, "r8 MP+30")
	var k_enemy := {"id": "ek", "hp": 50.0, "x": 110.0, "y": 300.0}
	var kt := er8.step_tick({"player_position": Vector2(100, 300), "player_hp": 100.0, "enemies": [k_enemy]})
	_assert(bool(kt.kalla_aura_active) and kt.kalla_hits.size() == 1 and int(k_enemy.kalla_stacks) == 1, "r8 Kalla aura damages nearby enemy & increments stacks")
	var kt_dead := er8.step_tick({"player_position": Vector2(100, 300), "player_hp": 0.0, "enemies": [k_enemy]})
	_assert(not bool(kt_dead.kalla_aura_active), "r8 Kalla aura deactivates when player hp<=0")


func _test_secret_weapon_and_prefabs() -> void:
	# secretweapon applies ONLY to crt_2 (3800 f11) and crt_3 (152 f11); Gunners (crt_0, crt_1) and crt_4/5 stay inactive!
	var sw3 := _eng("crt_3", 0, 0, 0, 0, {"secretweapon": true})
	var ov3 := sw3.get_secret_weapon_override()
	_assert(bool(ov3.active) and int(ov3.sprite_id) == 152 and int(ov3.source_frame) == 11, "secretweapon crt_3 uses 152 f11")
	_assert(sw3.is_secret_weapon_active(), "is_secret_weapon_active true for crt_3")

	var sw2 := _eng("crt_2", 0, 0, 0, 0, {"secretweapon": true})
	var ov2 := sw2.get_secret_weapon_override()
	_assert(bool(ov2.active) and int(ov2.sprite_id) == 3800 and int(ov2.source_frame) == 11, "secretweapon crt_2 uses 3800 f11")
	_assert(sw2.is_secret_weapon_active(), "is_secret_weapon_active true for crt_2")

	for excluded_cid: String in ["crt_0", "crt_1", "crt_4", "crt_5"]:
		var sw_ex := EquipmentEffectEngine.new()
		var fam := "crt_3" if excluded_cid in ["crt_4", "crt_5"] else excluded_cid
		var p_ex := _make_profile()
		p_ex.cheats.secretweapon = true
		sw_ex.configure({"family": fam, "character_id": excluded_cid}, p_ex)
		_assert(not bool(sw_ex.get_secret_weapon_override().get("active", false)), "secretweapon must NOT apply to %s" % excluded_cid)
		_assert(not sw_ex.is_secret_weapon_active(), "is_secret_weapon_active false for %s" % excluded_cid)
		_assert(not sw_ex.on_attack({}).flags.has("secret_weapon"), "on_attack omits secret_weapon flag for %s" % excluded_cid)

	# Instantiate & step every single equipment effect prefab + verify fx_sword_wave_gugu plays 3_gugu.mp3 ONLY when play_gugu==true
	var gugu_played_on := [false]
	var gugu_played_off := [false]
	for effect_id: String in EquipmentEffectEngine.EFFECT_PREFABS:
		var extra := {"play_gugu": true} if effect_id == "sword_wave_gugu" else {}
		var inst := sw3.spawn_effect_prefab(effect_id, root, Vector2(100, 200), 1, extra)
		_assert(inst != null, "Prefab %s instantiates cleanly" % effect_id)
		if effect_id == "sword_wave_gugu" and inst is CompanionEffectNode:
			(inst as CompanionEffectNode).audio_triggered.connect(func(a: String, sp: String, _off: float) -> void:
				if a == "sfx_crt3_gugu" and sp.ends_with("3_gugu.mp3"):
					gugu_played_on[0] = true
			)
		if inst is CompanionEffectNode:
			(inst as CompanionEffectNode).step_tick_standalone()
		inst.queue_free()
	_assert(gugu_played_on[0], "fx_sword_wave_gugu triggers real 3_gugu.mp3 AudioStream when play_gugu==true (crt_3 Pigeon avatar)")

	var inst_no_gugu := sw3.spawn_effect_prefab("sword_wave_gugu", root, Vector2(100, 200), 1, {"play_gugu": false}) as CompanionEffectNode
	inst_no_gugu.audio_triggered.connect(func(a: String, _sp: String, _off: float) -> void:
		if a == "sfx_crt3_gugu":
			gugu_played_off[0] = true
	)
	inst_no_gugu.step_tick_standalone()
	inst_no_gugu.queue_free()
	_assert(not gugu_played_off[0], "fx_sword_wave_gugu does NOT trigger 3_gugu.mp3 when play_gugu==false (non-Pigeon crt_3 w3)")


func _test_settlement_rules() -> void:
	# 1. Drop probability formula parity
	_assert_approx(SettlementRules.compute_drop_chance(0.05, 0.01, 2, 0, false), 0.07, 0.0001, "Standard drop prob nan=2")
	_assert_approx(SettlementRules.compute_drop_chance(0.05, 0.01, 4, 10, false), 0.15, 0.0001, "Beast drop prob moretb=10")
	_assert_approx(SettlementRules.compute_drop_chance(0.002, 0.002, 3, 0, true), 0.008, 0.0001, "Final ship boss nan=3")
	_assert_approx(SettlementRules.compute_drop_chance(0.002, 0.002, 4, 10, true), 0.042, 0.0001, "Final ship boss nan=4 moretb=10")

	# 2. Companion joins, character unlocks, 진엔딩 progression, Boss drops
	var prof := _make_profile()
	var s2 := SettlementRules.apply_stage_victory(prof, "root_9", {"difficulty": "king", "rolls": [0.001, 0.001]})
	_assert(bool(prof.progress.companions.asura), "Stage 2 unlocks Asura")
	_assert(int(prof.inventory.get("w_crt0_6", 0)) == 1 and int(prof.inventory.get("w_crt1_7", 0)) == 1, "Stage 2 Boss drops claimed")
	_assert(s2.drops.size() == 2, "Stage 2 reported 2 boss drops")

	# Decline drop -> clear cube compensation (10 + nan*10)
	var cubes_before := int(prof.progress.clear_cubes)
	var dec := SettlementRules.roll_enemy_drops(prof, "root_70", "9526", {"difficulty": "slayer", "claim": false, "rolls": [0.0001]})
	_assert(dec.size() == 1 and int(dec[0].decline_cubes) == 40 and int(prof.progress.clear_cubes) == cubes_before + 40, "Decline drop grants 10+nan*10 cubes")

	SettlementRules.apply_stage_victory(prof, "root_24", {"roll_drops": false})
	_assert(bool(prof.progress.companions.garder), "Stage 5 unlocks Garder")
	SettlementRules.apply_stage_victory(prof, "root_38", {"mage_choice": 1, "roll_drops": false})
	_assert(bool(prof.progress.companions.mage) and int(prof.progress.companion_modes.mage_mode) == 1, "Stage 8 unlocks Mage (Leona)")
	SettlementRules.apply_stage_victory(prof, "root_50", {"roll_drops": false})
	_assert(int(prof.inventory.unlock_crt4) == 1, "root_50 unlocks crt_4 Soul Bringer")
	SettlementRules.apply_stage_victory(prof, "root_68", {"roll_drops": false})
	_assert(int(prof.progress.true_ending_stage) == 1, "root_68 advances 진엔딩=1")
	SettlementRules.apply_stage_victory(prof, "root_94", {"roll_drops": false})
	_assert(int(prof.progress.true_ending_stage) == 2, "root_94 advances 진엔딩=2")

	# Progressive difficulty 2 -> 3 -> 4 + Tower unlock + Awaken 1_1 + Naked Slayer daily_4
	var p2 := _make_profile()
	var v10_king := SettlementRules.apply_stage_victory(p2, "root_70", {"character_id": "crt_0", "difficulty": "king", "progressive_difficulty": true, "roll_drops": false})
	_assert(int(p2.progress.difficulty_level) == 3, "Progressive King clear advances difficulty 2->3")
	_assert(int(v10_king.pama_reward) == 2 and int(p2.progress.pama_stones) == 2, "King clear grants +2 pama")
	_assert(int(p2.quests.awaken_1_1) == 1, "King clear sets awaken_1_1=1")

	var v10_slayer := SettlementRules.apply_stage_victory(p2, "root_70", {"character_id": "crt_0", "difficulty": "slayer", "progressive_difficulty": true, "roll_drops": false})
	_assert(int(p2.progress.difficulty_level) == 4 and bool(p2.progress.tower_unlocked), "Slayer clear advances difficulty 3->4 and unlocks tower")
	_assert(int(v10_slayer.pama_reward) == 3 and int(p2.quests.daily_4) == 1, "Naked Slayer clear sets daily_4=1 & grants +3 pama")

	# True Ending branch on root_70 + unlock_crt5 & hidden companion Fred on root_96
	p2.progress.true_ending_stage = 2
	var v70_true := SettlementRules.apply_stage_victory(p2, "root_70", {"difficulty": "beast", "roll_drops": false})
	_assert(bool(v70_true.branch_to_true_ending) and int(v70_true.pama_reward) == 4, "진엔딩==2 triggers true ending branch & Beast grants +4 pama")
	SettlementRules.apply_stage_victory(p2, "root_96", {"difficulty": "beast", "roll_drops": false})
	_assert(int(p2.inventory.unlock_crt5) == 1 and bool(p2.progress.companions.hidden), "root_96 unlocks crt_5 Launcher & Hidden Fred")

	# Tower 10F awaken_1_2..4_2 & Tower 20F naked daily_3 + 30 clears daily_2 + rare roll table
	for ci in range(4):
		var cid := "crt_%d" % ci
		SettlementRules.apply_stage_victory(p2, "root_83", {"character_id": cid, "roll_drops": false})
		_assert(int(p2.quests["awaken_%d_2" % (ci + 1)]) == 1, "Tower 10F sets awaken_%d_2=1" % (ci + 1))

	var t_res := SettlementRules.apply_tower_clear(p2, {"character_id": "crt_0", "rolls": [0.005]})
	_assert(int(t_res.tower_clears) == 1 and int(p2.quests.daily_3) == 1, "Tower clear increments tower_clears & sets daily_3 for naked crt_0")
	_assert(int(t_res.reward.frame) == 25 and int(p2.inventory.get("w_crt0_5", 0)) == 1, "Tower roll <0.01 for crt_0 grants frame 25 (w_crt0_5)")

	# 30 tower clears triggers daily_2, 200 pama triggers daily_1
	p2.progress.tower_clears = 29
	p2.progress.pama_stones = 195
	var t30 := SettlementRules.apply_tower_clear(p2, {"character_id": "crt_4", "rolls": [0.5, 0.2]}) # frame 5 -> +5 pama => 200
	_assert(int(t30.tower_clears) == 30 and int(p2.quests.daily_2) == 1, "30th tower clear triggers daily_2")
	_assert(int(p2.quests.daily_1) == 1, "Reaching 200 pama triggers daily_1")

	# Jar Head (av_jarhead, frame 22) per-family dedup: crt_0 slot 3 vs crt_1..3 slot 5!
	# Case A: crt_0 wearing MJ (slot 5) MUST still receive av_jarhead
	var pj_mj := _make_profile()
	pj_mj.equipment.avatars.crt_0 = 5
	var r_mj := SettlementRules.apply_tower_clear(pj_mj, {"character_id": "crt_0", "rolls": [0.015]})
	_assert(int(r_mj.reward.frame) == 22 and bool(r_mj.reward.granted) and int(pj_mj.inventory.get("av_jarhead", 0)) == 1, "crt_0 wearing MJ (slot 5) still receives av_jarhead")

	# Case B: crt_0 wearing Jar Head (slot 3) MUST NOT duplicate av_jarhead
	var pj_c0 := _make_profile()
	pj_c0.equipment.avatars.crt_0 = 3
	var r_c0 := SettlementRules.apply_tower_clear(pj_c0, {"character_id": "crt_0", "rolls": [0.015]})
	_assert(int(r_c0.reward.frame) == 22 and not bool(r_c0.reward.granted) and int(pj_c0.inventory.get("av_jarhead", 0)) == 0, "crt_0 wearing Jar Head (slot 3) skips duplicate av_jarhead")

	# Case C: crt_1 wearing Jar Head (slot 5) MUST NOT duplicate av_jarhead
	var pj_c1 := _make_profile()
	pj_c1.equipment.avatars.crt_1 = 5
	var r_c1 := SettlementRules.apply_tower_clear(pj_c1, {"character_id": "crt_1", "rolls": [0.015]})
	_assert(int(r_c1.reward.frame) == 22 and not bool(r_c1.reward.granted) and int(pj_c1.inventory.get("av_jarhead", 0)) == 0, "crt_1 wearing Jar Head (slot 5) skips duplicate av_jarhead")
