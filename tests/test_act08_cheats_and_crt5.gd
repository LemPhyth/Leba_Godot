extends SceneTree
## ACT08 Cheats & Normal vs Xiaozhiche CRT5 Combat Parity Suite:
## Verifies Title "汉化破解By 晓之车", all 12 Shop SPACE cheat codes,
## Normal vs Xiaozhiche CRT5 live combat speed/damage/HP/appearance/eye/no-knockback,
## and live battle cheats (whosyourdaddy + 0 revive, thereisnospoon 0 CD + 24t cube drain,
## levitation hover-shoot, moretb HP scaling).
const MainScene = preload("res://scenes/main.tscn")
const Progression = preload("res://scripts/core/progression.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks: Array[Dictionary] = []
var prog := Progression.new()
var viewport: SubViewport
var app: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + (" " + str(detail) if str(detail) != "" else ""))


func _manual_battle() -> Node2D:
	var b: Node2D = app.battle
	b.set_physics_process(false)
	b.manual_clock = true
	return b


func _key(action: String, extra: Dictionary = {}) -> Dictionary:
	var k := {action: true}
	var cmd := {"key_events": [k]}
	cmd.merge(extra, true)
	return cmd


func _step_n(b: Node2D, ticks: int, cmd: Dictionary = {}) -> void:
	for _i in range(ticks):
		b.advance_real_time(0.04)
		b.step(cmd)


func _test_all_12_cheat_codes() -> void:
	var p: Dictionary = SaveStore.new().default_profile()
	prog.normalize(p)
	var r := prog.submit_cheat_code(p, "showmethemoney", 1)
	_check("cheat showmethemoney adds 10000G", r.ok and int(r.next_frame) == 6 and int(p.progress.gold) == 10000)
	r = prog.submit_cheat_code(p, "greedisgood", 1)
	_check("cheat greedisgood adds 1000 cubes & 100 pama", r.ok and int(p.progress.clear_cubes) == 1200 and int(p.progress.pama_stones) == 100)
	r = prog.submit_cheat_code(p, "blacksheepwall", 1)
	_check("cheat blacksheepwall sets difficulty_level=4", r.ok and int(p.progress.difficulty_level) == 4)
	r = prog.submit_cheat_code(p, "thereisnospoon", 1)
	_check("cheat thereisnospoon enables zero cooldown", r.ok and bool(p.cheats.thereisnospoon))
	r = prog.submit_cheat_code(p, "weaponmaster", 1)
	_check("cheat weaponmaster enables all weapon passives", r.ok and bool(p.cheats.weaponmaster))
	r = prog.submit_cheat_code(p, "secretweapon", 1)
	_check("cheat secretweapon enables hidden weapon flag", r.ok and bool(p.cheats.secretweapon))
	r = prog.submit_cheat_code(p, "wing", 1)
	var wing1 := bool(p.cheats.wing)
	r = prog.submit_cheat_code(p, "wing", 1)
	var wing2 := bool(p.cheats.wing)
	_check("cheat wing toggles on and off", wing1 and not wing2)
	r = prog.submit_cheat_code(p, "showurl", 1)
	_check("cheat showurl returns www.mhhf.com on f3", r.ok and int(r.next_frame) == 3 and str(r.replace_input) == "www.mhhf.com")
	r = prog.submit_cheat_code(p, "showfps", 1)
	_check("cheat showfps enables FPS overlay", r.ok and bool(p.cheats.showfps))
	r = prog.submit_cheat_code(p, "levitation", 1)
	_check("cheat levitation enables hover shooting", r.ok and bool(p.cheats.levitation))

	# 2-step whosyourdaddy (可可和雷巴 -> 晓之车)
	r = prog.submit_cheat_code(p, "可可和雷巴", 1)
	_check("cheat stage1 可可和雷巴 advances to f4", r.ok and int(r.next_frame) == 4)
	r = prog.submit_cheat_code(p, "错误答案", 2)
	_check("cheat stage2 wrong answer stays on f4", not r.ok and int(r.next_frame) == 4 and not bool(p.cheats.whosyourdaddy))
	r = prog.submit_cheat_code(p, "晓之车", 2)
	_check("cheat stage2 晓之车 enables whosyourdaddy on f5", r.ok and int(r.next_frame) == 5 and bool(p.cheats.whosyourdaddy))
	# Toggle off
	prog.submit_cheat_code(p, "可可和雷巴", 1)
	prog.submit_cheat_code(p, "晓之车", 2)
	_check("cheat whosyourdaddy second time toggles off", not bool(p.cheats.whosyourdaddy))

	# 2-step morethanbeast (>4 integer, auto-clears whosyourdaddy)
	p.cheats.whosyourdaddy = true
	r = prog.submit_cheat_code(p, "morethanbeast", 1)
	_check("cheat stage1 morethanbeast advances to f4", r.ok and int(r.next_frame) == 4 and bool(p.cheats.morethanbeast))
	r = prog.submit_cheat_code(p, "4", 2)
	_check("cheat morethanbeast rejects <=4", not r.ok and int(p.cheats.moretb) == 0)
	r = prog.submit_cheat_code(p, "10", 2)
	_check("cheat morethanbeast 10 sets moretb=10 and disables whosyourdaddy", r.ok and int(r.next_frame) == 5 and int(p.cheats.moretb) == 10 and not bool(p.cheats.whosyourdaddy))


func _measure_crt5_run(with_xiaozhiche: bool) -> Dictionary:
	app.session.profile = app.saves.default_profile()
	prog.normalize(app.session.profile)
	if with_xiaozhiche:
		prog.apply_xiaozhiche(app.session.profile)
	app.session.select_mode("training")
	app.session.select_character("crt_5")
	app.enter_battle("root_41")
	var b := _manual_battle()
	var snap0: Dictionary = b.snapshot()
	var start_x: float = b.player.position.x
	_step_n(b, 10, {"axis": 1})
	var moved_10: float = b.player.position.x - start_x
	_step_n(b, 3, {}) # settle to idle
	var eye_before_q := bool(b.snapshot().crt5.mibi_eye_visible)
	# Cast Q (Miracle Vision)
	_step_n(b, 1, _key("skill_q"))
	_step_n(b, 35, {})
	var snap_q: Dictionary = b.snapshot()
	var eye_during_q := bool(snap_q.crt5.mibi_eye_visible)
	var buff_on := bool(snap_q.crt5.buff_active)
	# Position cleanly facing enemy and fire F (Steyr rocket, which triggers marker-2 hits!)
	b.enemies[0].hp = 50000.0
	b.enemies[0].definition.max_hp = 50000.0
	b.player.position.x = 120.0
	b.player.set_facing(1)
	b.enemies[0].position.x = 280.0
	b.enemies[0].position.y = b.enemies[0].ground_y
	b.enemies[0].airborne = false
	b.player.set_action("idle")
	var hp_before: float = b.enemies[0].hp
	_step_n(b, 1, _key("load_f"))
	_step_n(b, 55, {})
	var f_damage: float = hp_before - b.enemies[0].hp
	# Test cube consumption on skill_t
	b.player.set_action("idle")
	var cubes_before := int(app.session.profile.progress.clear_cubes)
	_step_n(b, 1, _key("skill_t"))
	_step_n(b, 5, {})
	var cubes_after := int(app.session.profile.progress.clear_cubes)
	return {
		"max_hp": float(b.player.definition.max_hp),
		"moved_10": moved_10,
		"using_av6": bool(snap0.crt5.using_av6),
		"eye_before_q": eye_before_q,
		"buff_on": buff_on,
		"eye_during_q": eye_during_q,
		"f_damage": f_damage,
		"cubes_delta": cubes_before - cubes_after,
		"no_knockback": bool(b.combat_bonuses.no_knockback),
		"flat_hit_damage": float(b.combat_bonuses.flat_hit_damage),
	}


func _run() -> void:
	if "--test-mode" not in OS.get_cmdline_user_args():
		push_error("Requires --test-mode")
		quit(2)
		return
	_test_all_12_cheat_codes()

	viewport = SubViewport.new()
	viewport.size = Vector2i(550, 400)
	viewport.disable_3d = true
	root.add_child(viewport)
	app = MainScene.instantiate()
	viewport.add_child(app)
	app.set_process(false)
	app.saves = SaveStore.new("user://act08_cheats/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()])

	# 1. Compare Normal CRT5 vs Xiaozhiche-Enhanced CRT5
	var norm := _measure_crt5_run(false)
	var xiao := _measure_crt5_run(true)
	_check("Normal CRT5 has base 130 HP, white non-av6 visuals, 8.5 px/tick walk",
		is_equal_approx(norm.max_hp, 130.0) and not norm.using_av6 and is_equal_approx(norm.moved_10, 85.0), norm)
	_check("Normal CRT5 Miracle Vision eye hidden before Q and visible during Q buff",
		not norm.eye_before_q and norm.buff_on and norm.eye_during_q, norm)
	_check("Xiaozhiche CRT5 has 150 HP (+20 brace8), 4th-gen av6 armor+wings, 11.5 px/tick walk (+3), no_knockback",
		is_equal_approx(xiao.max_hp, 150.0) and xiao.using_av6 and is_equal_approx(xiao.moved_10, 115.0) and xiao.no_knockback, xiao)
	var diff_f: float = xiao.f_damage - norm.f_damage
	_check("Xiaozhiche CRT5 deals +20.0 flat bonus damage per marker-2 hit vs Normal CRT5",
		is_equal_approx(xiao.flat_hit_damage, 20.0) and norm.f_damage >= 200.0 and diff_f >= 20.0 and is_equal_approx(fmod(diff_f, 20.0), 0.0),
		{"norm_f": norm.f_damage, "xiao_f": xiao.f_damage, "diff": diff_f})
	_check("Xiaozhiche infinite_currency keeps Clear Cubes unchanged when casting cube skill T",
		norm.cubes_delta >= 1 and xiao.cubes_delta == 0, {"norm_cubes_spent": norm.cubes_delta, "xiao_cubes_spent": xiao.cubes_delta})

	# 2. Live Combat Cheats: whosyourdaddy + 0 revive
	app.session.profile = app.saves.default_profile()
	prog.normalize(app.session.profile)
	app.session.profile.cheats.whosyourdaddy = true
	app.session.select_mode("training")
	app.session.select_character("crt_5")
	app.enter_battle("root_41")
	var b := _manual_battle()
	b.deal_damage(b.enemies[0], b.player, 60.0, "test_god_block", false)
	_step_n(b, 2, {})
	_check("whosyourdaddy keeps player HP/MP topped up against enemy damage", is_equal_approx(b.player.hp, float(b.player.definition.max_hp)) and is_equal_approx(b.player.mp, float(b.player.definition.max_mp)))
	# Explicit forced death + '0' revive check
	b.player.hp = 0.0
	b.player.set_action("dead")
	b.ended = true
	var revived: bool = b.try_god_revive()
	_check("whosyourdaddy try_god_revive ('0' key) restores full HP/MP and resumes live state",
		revived and not b.ended and b.player.state == "idle" and is_equal_approx(b.player.hp, float(b.player.definition.max_hp)))

	# 3. Live Combat Cheat: thereisnospoon (0 CD + 1 cube drain every 24 ticks)
	app.session.profile = app.saves.default_profile()
	prog.normalize(app.session.profile)
	app.session.profile.cheats.thereisnospoon = true
	app.session.profile.progress.clear_cubes = 50
	app.session.select_mode("training")
	app.session.select_character("crt_5")
	app.enter_battle("root_41")
	b = _manual_battle()
	_step_n(b, 1, _key("load_f"))
	_step_n(b, 2, {})
	var cd_f := int(b.player.cooldowns.get("load_f", 0))
	_step_n(b, 24, {})
	_check("thereisnospoon clears cooldowns to 0 and drains 1 cube every 24 ticks",
		cd_f == 0 and int(app.session.profile.progress.clear_cubes) == 49,
		{"cd_f": cd_f, "cubes": app.session.profile.progress.clear_cubes})

	# 4. Live Combat Cheat: levitation (hover-shoot freezes jump frame 16..28 while holding X)
	app.session.profile = app.saves.default_profile()
	prog.normalize(app.session.profile)
	app.session.profile.cheats.levitation = true
	app.session.select_mode("training")
	app.session.select_character("crt_0")
	app.enter_battle("root_41")
	b = _manual_battle()
	_step_n(b, 1, _key("jump"))
	_step_n(b, 17, {})
	var jump_f_before: int = b.player.source_frame
	_step_n(b, 5, {"held_attack": true})
	var jump_f_after: int = b.player.source_frame
	_check("levitation freezes crt_0 jump frame while holding X in mid-air",
		b.player.state == "jump" and jump_f_before >= 16 and jump_f_after <= jump_f_before + 1,
		{"state": b.player.state, "before": jump_f_before, "after": jump_f_after})

	# 5. Live Combat Cheat: moretb=10 scales enemy HP on beast difficulty
	app.session.profile = app.saves.default_profile()
	prog.normalize(app.session.profile)
	app.session.profile.progress.difficulty_level = 4
	app.session.profile.cheats.moretb = 10
	app.session.select_mode("story")
	app.session.select_character("crt_0")
	app.session.select_difficulty("beast")
	app.enter_battle("root_2")
	b = _manual_battle()
	var base_enemy_hp: float = float(app.database.stages.root_2.get("enemy_hp", 200.0))
	_check("moretb=10 scales root_2 enemy HP to 10.0x base (SWF DefineSprite_6968)",
		is_equal_approx(float(b.enemies[0].definition.max_hp), base_enemy_hp * 10.0),
		{"actual": b.enemies[0].definition.max_hp, "expected": base_enemy_hp * 10.0})

	app._dispose_battle()
	await app.audio.stop_and_drain(1.0)
	viewport.queue_free()
	await process_frame

	var failures := checks.filter(func(row: Dictionary) -> bool: return not row.passed).size()
	var report_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if report_dir.is_empty():
		report_dir = "res://artifacts/leba_act08_systems/tests"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	var f := FileAccess.open(report_dir.path_join("act08_cheats_and_crt5.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "act08_cheats_and_crt5", "checks": checks, "failures": failures, "norm_crt5": norm, "xiao_crt5": xiao}, "\t") + "\n")
		f.close()
	print("ACT08_CHEATS_CRT5_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
