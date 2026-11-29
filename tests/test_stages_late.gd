extends SceneTree
## Comprehensive verification suite for Stage 7-10, 14+ Enemies/Bosses, 3 Endings, 5 BGM & 15 SFX.
## Run:
##   Godot_v4.6.3-stable_mono_win64_console.exe --headless --audio-driver Dummy --path godot_wt_stages_late --script res://tests/test_stages_late.gd

var _passed := 0
var _failed := 0
var _errors: Array[String] = []
var _triggered_bgm: Dictionary = {}
var _triggered_sfx: Dictionary = {}

const BATTLE_STAGES := [
	"root_34", "root_37",
	"root_43", "root_45", "root_47",
	"root_52", "root_54", "root_56", "root_58", "root_60", "root_62", "root_64",
	"root_70",
]
const CLEAR_AND_ENDING_STAGES := ["root_35", "root_38", "root_39", "root_65", "root_71"]
const ALL_ENEMIES := [
	"enemy_8326", "enemy_8435", "enemy_8444", "enemy_8565", "enemy_8624",
	"enemy_8721", "enemy_8760", "enemy_8890", "enemy_8967", "enemy_9036",
	"enemy_9158", "enemy_9260", "enemy_9271", "enemy_9276", "enemy_9474", "enemy_9526",
]
const ALL_BGMS := ["8678.mp3", "9041.mp3", "9285.mp3", "9413.mp3", "9599.mp3"]
const ALL_SFX := [
	"8366.mp3", "8367.mp3", "8383.mp3", "8694.mp3", "8708.mp3",
	"8799.mp3", "8802.mp3", "8805.mp3", "8806.mp3", "8808.mp3",
	"8830.mp3", "8842.mp3", "9175.mp3", "9176.mp3", "9440.mp3",
]


func _initialize() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)
		push_error("[FAIL] " + msg)


func _record_audio_stream(stream: AudioStream, is_bgm: bool) -> void:
	if stream == null:
		return
	var fname := stream.resource_path.get_file()
	if fname.is_empty():
		return
	if is_bgm:
		_triggered_bgm[fname] = true
	else:
		_triggered_sfx[fname] = true


func _run_all() -> void:
	_test_audio_resources()
	_test_battle_stages()
	_test_clear_and_ending_scenes()
	_test_enemy_definitions_and_scenes()
	_test_stage7_fred_and_swamp()
	_test_stage8_dual_boss_and_choice()
	_test_stage9_gate1_agent_t_and_zombies()
	_test_stage9_gate2_turret_crane_agent_g()
	_test_stage9_gate3_monks_and_order_puzzle()
	_test_stage9_gate4_rooms_and_hazards()
	_test_stage9_boss_agent_r_3part()
	_test_stage10_boss_kiri_and_3endings()
	_test_patch_manifest()
	_test_showcase_multiframe_animation()
	_test_100pct_audio_triggered()

	print(JSON.stringify({
		"suite": "test_stages_late",
		"passed": _passed,
		"failed": _failed,
		"bgm_triggered": _triggered_bgm.size(),
		"sfx_triggered": _triggered_sfx.size(),
		"errors": _errors,
	}))
	quit(0 if _failed == 0 else 1)


func _test_audio_resources() -> void:
	for f: String in ALL_BGMS:
		var s := ResourceLoader.load("res://assets/audio/stages_late/" + f) as AudioStream
		_check(s != null, "BGM load failed: " + f)
	for f: String in ALL_SFX:
		var s := ResourceLoader.load("res://assets/audio/stages_late/" + f) as AudioStream
		_check(s != null, "SFX load failed: " + f)


func _test_battle_stages() -> void:
	for sid: String in BATTLE_STAGES:
		var def := ResourceLoader.load("res://content/stages/%s.tres" % sid)
		_check(def != null, "Missing stage def: " + sid)
		var packed := ResourceLoader.load("res://scenes/stages/%s.tscn" % sid) as PackedScene
		_check(packed != null, "Missing stage scene: " + sid)
		if packed == null:
			continue
		var holder := Node2D.new()
		var inst := packed.instantiate()
		_check(inst != null, "Failed to instantiate stage: " + sid)
		holder.add_child(inst)
		var rt: Dictionary = inst.call("to_runtime")
		_check(rt.get("bounds", []).size() == 2, "Invalid bounds in " + sid)
		_check(float(rt.get("floor_y", 0.0)) > 300.0, "Invalid floor_y in " + sid)
		_check(rt.get("enemy_positions", []).size() >= 1, "No enemy spawns in " + sid)
		holder.free()


func _test_clear_and_ending_scenes() -> void:
	for sid: String in CLEAR_AND_ENDING_STAGES:
		var def := ResourceLoader.load("res://content/stages/%s.tres" % sid)
		_check(def != null, "Missing clear/ending def: " + sid)
		var packed := ResourceLoader.load("res://scenes/stages/%s.tscn" % sid) as PackedScene
		_check(packed != null, "Missing clear/ending scene: " + sid)
		if packed == null:
			continue
		var inst := packed.instantiate()
		_check(inst != null, "Failed instantiate: " + sid)
		if sid == "root_35":
			var p: Dictionary = inst.call("get_clear_payload")
			_check(int(p.get("stage7_tuna_speed_bonus", 0)) == 1, "root_35 tuna speed bonus")
		elif sid == "root_38":
			var p: Dictionary = inst.call("get_clear_payload")
			_check(int(p.get("mage_companion_choice", -1)) == 1, "root_38 Leona choice == 1 (법사변수=1)")
			var portrait_anim: Resource = inst.get("portrait_animation")
			_check(portrait_anim != null and str(portrait_anim.get("identifier")) == "enemy8444_idle", "root_38 portrait is Leona (8444)")
		elif sid == "root_39":
			var p: Dictionary = inst.call("get_clear_payload")
			_check(int(p.get("mage_companion_choice", -1)) == 0, "root_39 Esther choice == 0 (법사변수=0)")
			var portrait_anim: Resource = inst.get("portrait_animation")
			_check(portrait_anim != null and str(portrait_anim.get("identifier")) == "enemy8435_idle", "root_39 portrait is Esther (8435)")
		elif sid == "root_65":
			var p: Dictionary = inst.call("get_clear_payload")
			_check(str(p.get("next_stage", "")) == "root_70", "root_65 next_stage == root_70")
		elif sid == "root_71":
			root.add_child(inst)
			for e_type: int in [0, 1, 2]:
				var s: Dictionary = inst.call("configure_ending", {"ending_type": e_type, "difficulty_nan": 3, "crt": 0, "avatar_id": 1, "weapon_id": 0, "necklace_id": 0, "bracelet_id": 0, "ring_id": 0}, "clear_settlement")
				_check(int(s.get("ending_type", -1)) == e_type, "root_71 ending_type %d" % e_type)
			var sum_lbl := inst.get_node_or_null("CanvasLayer/Overlay/SummaryLabel") as Label
			_check(sum_lbl != null and sum_lbl.text.contains("觉醒任务一阶段") and not sum_lbl.text.contains("awaken_"), "root_71 SummaryLabel localized Chinese with no internal key")
			var bgm_node := inst.get_node_or_null("BgmPlayer") as AudioStreamPlayer
			_check(bgm_node != null and bgm_node.stream != null, "root_71 BGM 9599 mounted")
			if bgm_node != null:
				_record_audio_stream(bgm_node.stream, true)
			root.remove_child(inst)
		inst.free()


func _test_enemy_definitions_and_scenes() -> void:
	for eid: String in ALL_ENEMIES:
		var def := ResourceLoader.load("res://content/enemies/%s.tres" % eid)
		_check(def != null, "Missing enemy def: " + eid)
		var sc := ResourceLoader.load("res://scenes/actors/%s.tscn" % eid) as PackedScene
		_check(sc != null, "Missing enemy scene: " + eid)
		if sc != null:
			var inst := sc.instantiate()
			_check(inst != null, "Failed instantiate enemy: " + eid)
			_check(inst.get_node_or_null("Controller") != null, "Missing Controller on " + eid)
			inst.free()
		if def != null:
			var actions: Array = def.get("actions")
			_check(actions.size() >= 1, "Empty actions on " + eid)
			for act: Resource in actions:
				var anim: Resource = act.get("animation")
				_check(anim != null, "Missing SourceAnimation on %s/%s" % [eid, str(act.get("identifier"))])


func _test_stage7_fred_and_swamp() -> void:
	var coord := LateStageCoordinator.new()
	var fred := Boss8326FredController.new()
	fred.reset_runtime(0)
	coord.setup_stage("root_34")
	var box := {"blache_hits": 0, "swamp_cleared": false}
	fred.stage_event.connect(func(ev: String, p: Dictionary) -> void:
		coord.handle_enemy_event(ev, p)
		if ev == "clear_swamp_and_blache":
			box["swamp_cleared"] = true
	)
	coord.player_hazard_damage.connect(func(_dmg: float, reason: String) -> void:
		if reason == "blache_8395":
			box["blache_hits"] = int(box["blache_hits"]) + 1
	)
	# Drive Fred directly into swamp summon (f186..225 -> f211 triggers swamp)
	fred.enter_state("swamp", 186)
	for _i: int in range(30):
		fred.step_ai({"player_x": 100.0, "enemy_x": 410.0})
	_check(coord.swamp_active, "Fred f211 summons swamp 8280")
	for _i: int in range(52):
		coord.step_tick({"player_x": 320.0, "player_in_swamp": true})
	_check(int(box["blache_hits"]) >= 1, "Swamp accumulates 50 ticks -> triggers Blache 8395")
	# Darkness at f70
	fred.enter_state("darkness", 65)
	for _i: int in range(10):
		fred.step_ai({"player_x": 100.0, "enemy_x": 200.0})
	_check(coord.darkness_ticks > 0, "Fred f70 triggers map darkness")
	# Kill Fred -> clears swamp & Blache
	fred.apply_damage(5000.0)
	_check(not fred.alive and bool(box["swamp_cleared"]) and not coord.swamp_active, "Fred death clears swamp & Blache")
	_check(coord.apply_stage7_tuna_reward().get("stage7_tuna_speed_bonus", 0) == 1, "Stage 7 Tuna reward speed +1")
	fred.free()
	coord.free()


func _test_stage8_dual_boss_and_choice() -> void:
	var coord := LateStageCoordinator.new()
	coord.setup_stage("root_37")
	var esther := Boss8435EstherController.new()
	var leona := Boss8444LeonaController.new()
	esther.reset_runtime(0)
	leona.reset_runtime(0)
	esther.sfx_requested.connect(func(_a: String, s: AudioStream, _o: float) -> void: _record_audio_stream(s, false))
	leona.sfx_requested.connect(func(_a: String, s: AudioStream, _o: float) -> void: _record_audio_stream(s, false))
	esther.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))

	# Esther pumpkin_all triggers 8366 (f116), 8367 (f135), and all 3 pumpkins (f136)
	esther.enter_state("pumpkin_all", 115)
	for _i: int in range(28):
		esther.step_ai({"player_x": 260.0, "enemy_x": 500.0})
	_check(int(coord.active_pumpkins[1]) > 0 and int(coord.active_pumpkins[2]) > 0 and int(coord.active_pumpkins[3]) > 0, "Esther triggers all 3 pumpkins 1395")

	# Leona flame barrage triggers 8383 (f44)
	leona.enter_state("flame", 32)
	for _i: int in range(20):
		leona.step_ai({"player_x": 260.0, "enemy_x": 20.0})
	_check(_triggered_sfx.has("8366.mp3") and _triggered_sfx.has("8367.mp3") and _triggered_sfx.has("8383.mp3"), "Stage 8 dual boss SFX 8366/8367/8383 triggered")

	# Dual companion recruitment branch (SWF: root_38=Leona/법사변수=1, root_39=Esther/법사변수=0)
	var pick_esther := coord.select_stage8_companion(true)
	var pick_leona := coord.select_stage8_companion(false)
	_check(pick_esther.clear_stage == "root_39" and int(pick_esther.mage_companion_choice) == 0 and int(pick_esther.companion_source_id) == 8435, "Stage 8 Esther branch -> root_39 (법사변수=0)")
	_check(pick_leona.clear_stage == "root_38" and int(pick_leona.mage_companion_choice) == 1 and int(pick_leona.companion_source_id) == 8444, "Stage 8 Leona branch -> root_38 (법사변수=1)")
	esther.free()
	leona.free()
	coord.free()


func _test_stage9_gate1_agent_t_and_zombies() -> void:
	var coord := LateStageCoordinator.new()
	coord.stage_audio_requested.connect(func(k: String, _a: String, s: AudioStream) -> void: _record_audio_stream(s, k == "bgm"))
	coord.setup_stage("root_43")
	for _i: int in range(4):
		coord.notify_gate1_zombie_killed()
	_check(coord.gate1_agent_t_spawned, "Gate 1 spawns Agent T after 4 zombies")

	var agent_t := Boss8565AgentTController.new()
	agent_t.reset_runtime(0)
	var box := {"revived": 0, "exploded": false}
	agent_t.stage_event.connect(func(ev: String, _p: Dictionary) -> void:
		if ev == "revive_zombies":
			box["revived"] = int(box["revived"]) + 1
	)
	agent_t.enter_state("revive", 240)
	for _i: int in range(52):
		agent_t.step_ai({"player_x": 100.0, "enemy_x": 480.0, "fallen_zombies": 2})
	_check(int(box["revived"]) == 4, "Agent T emits 4 zombie revive/heal pulses (f256/262/282/288)")

	# Zombie self-destruct
	var zombie := Enemy8624ZombieController.new()
	zombie.reset_runtime(0)
	zombie.stage_event.connect(func(ev: String, p: Dictionary) -> void:
		if ev == "enemy_hitbox" and str(p.get("kind", "")) == "self_destruct":
			box["exploded"] = true
	)
	zombie.apply_damage(600.0)
	for _i: int in range(40):
		zombie.step_ai({"player_x": 300.0, "enemy_x": 340.0})
	_check(bool(box["exploded"]) and not zombie.alive, "Zombie 8624 self-destructs at low HP")
	agent_t.free()
	zombie.free()
	coord.free()


func _test_stage9_gate2_turret_crane_agent_g() -> void:
	var coord := LateStageCoordinator.new()
	coord.stage_audio_requested.connect(func(k: String, _a: String, s: AudioStream) -> void: _record_audio_stream(s, k == "bgm"))
	coord.setup_stage("root_45")
	# Crane 8698 triggers SFX 8694 at tick 5
	for _i: int in range(8):
		coord.step_tick({"player_x": 120.0})
	_check(_triggered_sfx.has("8694.mp3"), "Gate 2 Crane triggers SFX 8694")

	# Turret 8721 salvo1 triggers SFX 8708
	var turret := Enemy8721TurretController.new()
	turret.reset_runtime(0)
	turret.sfx_requested.connect(func(_a: String, s: AudioStream, _o: float) -> void: _record_audio_stream(s, false))
	turret.enter_state("salvo1", 2)
	for _i: int in range(55):
		turret.step_ai({"player_x": 120.0, "enemy_x": 280.0})
	_check(_triggered_sfx.has("8708.mp3"), "Gate 2 Turret 8721 triggers SFX 8708")

	# Agent G 8760 counter-shield -> Nuclear Core nuke vs death clear
	var agent_g := Boss8760AgentGController.new()
	agent_g.reset_runtime(0)
	var box := {"nuke_dmg": 0.0}
	coord.player_hazard_damage.connect(func(d: float, r: String) -> void:
		if r == "agent_g_counter_nuke":
			box["nuke_dmg"] = d
	)
	agent_g.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))
	# shield_frame == 1 blocks crt 0
	var blocked := agent_g.apply_damage(50.0, {"check_counter_shield": true, "attacker_crt": 0})
	_check(float(blocked.applied) == 0.0 and float(box["nuke_dmg"]) == 500.0, "Agent G counter-shield triggers Nuclear Core -500 nuke")
	# Allowed class kills Agent G -> clears room via core f32
	agent_g.apply_damage(999.0, {"check_counter_shield": true, "attacker_crt": 1})
	_check(not agent_g.alive and coord.gate2_cleared, "Agent G death triggers Nuclear Core f32 clear")
	turret.free()
	agent_g.free()
	coord.free()


func _test_stage9_gate3_monks_and_order_puzzle() -> void:
	var coord := LateStageCoordinator.new()
	coord.setup_stage("root_47", {"gate3_order_mode": 4})  # expected 1 -> 3 -> 2
	var box := {"penalty": 0.0}
	coord.player_hazard_damage.connect(func(d: float, r: String) -> void:
		if r == "gate3_wrong_kill_order":
			box["penalty"] = d
	)
	var monk := Enemy8890MonkCloneController.new()
	monk.reset_runtime(0)
	monk.sfx_requested.connect(func(_a: String, s: AudioStream, _o: float) -> void: _record_audio_stream(s, false))
	monk.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))

	# Exercise all 6 SFX-bearing states to verify all 7 SFX: 8799, 8802, 8805, 8806, 8808, 8830, 8842
	for pair: Array in [["totem", 5, 16], ["combo", 21, 60], ["hurricane", 81, 30], ["slam", 111, 28], ["rush", 139, 16], ["pull", 166, 20]]:
		monk.enter_state(str(pair[0]), int(pair[1]))
		for _t: int in range(int(pair[2])):
			monk.step_ai({"player_x": 160.0, "enemy_x": 200.0})
	for sfx_f: String in ["8799.mp3", "8802.mp3", "8805.mp3", "8806.mp3", "8808.mp3", "8830.mp3", "8842.mp3"]:
		_check(_triggered_sfx.has(sfx_f), "Monk 8890 triggered SFX " + sfx_f)

	# Wrong kill order (kill slot 2 first when mode 4 expects 1 -> 3 -> 2) -> -300 HP penalty
	monk.clone_slot = 2
	monk.apply_damage(9999.0)
	_check(float(box["penalty"]) == 300.0, "Gate 3 wrong kill order deals -300 HP penalty")
	monk.free()
	coord.free()


func _test_stage9_gate4_rooms_and_hazards() -> void:
	var coord := LateStageCoordinator.new()
	coord.stage_audio_requested.connect(func(k: String, _a: String, s: AudioStream) -> void: _record_audio_stream(s, k == "bgm"))
	var box := {"warn_dmg": 0.0, "overload_hit": false, "crushed": false, "debris_drops": 0}

	# Room 1 (root_52): Escort zombie walks +3 & Warning 8967 blasts -200
	coord.setup_stage("root_52")
	var escort := Enemy8624ZombieController.new()
	escort.escort_mode = true
	escort.reset_runtime(0)
	var step_walk := escort.step_ai({"player_x": 200.0, "enemy_x": 270.0, "exit_x": 500.0})
	var step_wait := escort.step_ai({"player_x": 20.0, "enemy_x": 270.0, "exit_x": 500.0})
	_check(float(step_walk.move_dx) == 3.0 and float(step_wait.move_dx) == 0.0, "root_52 escort zombie walk/wait logic")

	var warn := Hazard8967WarningController.new()
	warn.reset_runtime(0)
	warn.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))
	coord.player_hazard_damage.connect(func(d: float, r: String) -> void:
		if r == "prison_warning_8967":
			box["warn_dmg"] = d
		elif r == "room_collapse_crushed":
			box["crushed"] = true
	)
	warn.trigger_warning()
	for _i: int in range(25):
		warn.step_ai({})
	_check(float(box["warn_dmg"]) == 200.0, "8967 Prison Warning deals -200 HP on f23")

	# Room 2 (root_54): BGM 9041.mp3 + Heavy Mech 9036 overload -500 HP
	coord.setup_stage("root_54")
	_check(_triggered_bgm.has("9041.mp3"), "Stage 9 Gate 4 triggers BGM 9041.mp3")
	var mech := Enemy9036HeavyMechController.new()
	mech.reset_runtime(0)
	mech.stage_event.connect(func(ev: String, _p: Dictionary) -> void:
		if ev == "mech_overload_blast":
			box["overload_hit"] = true
	)
	mech.enter_state("overload", 186)
	for _i: int in range(40):
		mech.step_ai({"player_x": 100.0, "enemy_x": 450.0})
	_check(bool(box["overload_hit"]), "Heavy Mech 9036 overload blast fires at f216")

	# Room 3 (root_56): Collapsing room kills x>300 after f76 & clamps x<=270
	coord.setup_stage("root_56")
	coord.step_tick({"player_x": 120.0, "device_activated": true})
	var clamp_seen := false
	for _i: int in range(80):
		var r := coord.step_tick({"player_x": 120.0})
		if r.get("player_x_clamp") != null and float(r.get("player_x_clamp")) == 270.0:
			clamp_seen = true
	coord.step_tick({"player_x": 350.0})
	_check(clamp_seen and bool(box["crushed"]), "root_56 collapse clamps safe player <=270 and crushes x>300")

	# Room 6 (root_62): Wind +4/tick at f72, Debris 9158 at f86..304, escape gate at f304
	coord.setup_stage("root_62")
	var debris := Hazard9158DebrisController.new()
	debris.reset_runtime(0)
	debris.stage_event.connect(func(ev: String, _p: Dictionary) -> void:
		if ev == "debris_drop":
			box["debris_drops"] = int(box["debris_drops"]) + 1
	)
	var wind_push := 0.0
	for _i: int in range(304):
		var res := coord.step_tick({"player_x": 200.0})
		if float(res.player_dx_override) > 0.0:
			wind_push = float(res.player_dx_override)
		debris.step_ai({"map_frame": int(res.map_frame)})
	_check(wind_push == 4.0 and int(box["debris_drops"]) >= 3 and coord.escape_gate_open, "root_62 wind +4, debris 9158 drops, and escape gate f304")
	escort.free()
	warn.free()
	mech.free()
	debris.free()
	coord.free()


func _test_stage9_boss_agent_r_3part() -> void:
	var coord := LateStageCoordinator.new()
	coord.stage_audio_requested.connect(func(k: String, _a: String, s: AudioStream) -> void: _record_audio_stream(s, k == "bgm"))
	coord.setup_stage("root_64")
	_check(_triggered_bgm.has("9285.mp3"), "Stage 9 Boss triggers BGM 9285.mp3")

	var boss := Boss9260AgentRController.new()
	boss.reset_runtime(0)
	boss.sfx_requested.connect(func(_a: String, s: AudioStream, _o: float) -> void: _record_audio_stream(s, false))
	var box := {"clear_fired": false}
	boss.stage_event.connect(func(ev: String, p: Dictionary) -> void:
		coord.handle_enemy_event(ev, p)
		if ev == "agent_r_clear_dialogue":
			box["clear_fired"] = true
	)
	# Phase 1 stomp (9175) & cannon (9176)
	boss.enter_state("p1_stomp", 2)
	for _i: int in range(25):
		boss.step_ai({})
	boss.enter_state("p1_cannon", 76)
	for _i: int in range(15):
		boss.step_ai({})
	_check(_triggered_sfx.has("9175.mp3") and _triggered_sfx.has("9176.mp3"), "Agent R triggers SFX 9175 & 9176")

	# Core HP sync -> Phase 2 (<=65%) -> Phase 3 (<=30%) -> Drone destroy -> Death f724
	boss.apply_core_damage(2500.0)
	boss.step_ai({})
	_check(boss.phase == 2 and is_equal_approx(boss.core_hp, boss.hp), "Agent R transitions to Phase 2 at <=65% HP with synced core")
	boss.apply_core_damage(2200.0)
	boss.step_ai({})
	_check(boss.phase == 3, "Agent R transitions to Phase 3 at <=30% HP")
	boss.apply_drone_damage(150.0)
	_check(not boss.drone_alive, "Agent R auxiliary drone 9271 destructible")
	boss.apply_core_damage(9999.0)
	for _i: int in range(90):
		boss.step_ai({})
	_check(not boss.alive and bool(box["clear_fired"]), "Agent R death reaches f724 clear dialogue 9284")
	boss.free()
	coord.free()


func _test_stage10_boss_kiri_and_3endings() -> void:
	var coord := LateStageCoordinator.new()
	coord.stage_audio_requested.connect(func(k: String, _a: String, s: AudioStream) -> void: _record_audio_stream(s, k == "bgm"))
	coord.setup_stage("root_70")
	_check(_triggered_bgm.has("9413.mp3"), "Stage 10 Boss triggers BGM 9413.mp3")
	for _i: int in range(190):
		coord.step_tick({"player_x": 80.0})
	_check(_triggered_sfx.has("9440.mp3") and coord.stage10_intro_done, "Stage 10 map 9458 triggers SFX 9440 at f42 & finishes intro")

	# Ending 0 (Tragic): Kiri alive, Boss killed, true_ending_progress == 0 -> root_71
	var kiri := Enemy9474KiriController.new()
	var pop := Boss9526LauncherController.new()
	var route_box := {"last_next": "", "last_payload": {}}
	coord.stage_clear_ready.connect(func(_cur: String, nxt: String, pl: Dictionary) -> void:
		route_box["last_next"] = nxt
		route_box["last_payload"] = pl
	)
	kiri.reset_runtime(0)
	pop.reset_runtime(0)
	kiri.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))
	pop.stage_event.connect(func(ev: String, p: Dictionary) -> void: coord.handle_enemy_event(ev, p))
	pop.apply_damage(1600.0)
	_check(pop.half_hp_triggered, "Boss 9526 triggers half-HP speech")
	pop.apply_damage(2000.0)
	for _i: int in range(55):
		pop.step_ai({"true_ending_progress": 0})
	_check(coord.resolve_ending_type() == 0 and str(route_box["last_next"]) == "root_71", "Stage 10 Ending 0 (Tragic) -> root_71 when Kiri survives")

	# Ending 1 (Normal): Kiri killed -> root_71
	kiri.apply_damage(600.0)
	_check(not kiri.alive and coord.resolve_ending_type() == 1, "Stage 10 Ending 1 (Normal) when Kiri is killed")

	# True Ending Route (진엔딩 == 2): Magic Sword 9457 f201 car() -> jumps to root_95 (NOT skipping root_95/root_96!)
	coord.setup_stage("root_70", {"true_ending_progress": 2})
	pop.reset_runtime(0)
	pop.apply_damage(9999.0)
	for _i: int in range(55):
		pop.step_ai({"true_ending_progress": 2})
	_check(coord.magic_sword_active and str(route_box["last_next"]) == "root_95" and coord.resolve_ending_type() == 2, "Stage 10 진엔딩==2 Magic Sword 9457 jumps to root_95 (car())")

	# Settlement verification (Pama stones, Slayer & Tower unlock, Awakening, Daily 4)
	var s_king := LateStageCoordinator.compute_stage10_settlement({"difficulty_nan": 2, "crt": 0, "ending_type": 1})
	_check(int(s_king.pama_gain) == 2 and bool(s_king.unlock_slayer) and bool(s_king.unlock_tower_of_death) and str(s_king.awakening_quest_unlocked) == "awaken_1_1", "Stage 10 King settlement unlocks Slayer+Tower+Awakening+2 Pama")
	var s_slayer_naked := LateStageCoordinator.compute_stage10_settlement({"difficulty_nan": 3, "crt": 2, "ending_type": 2, "avatar_id": 1, "weapon_id": 0, "necklace_id": 0, "bracelet_id": 0, "ring_id": 0})
	_check(int(s_slayer_naked.pama_gain) == 3 and int(s_slayer_naked.daily_quest_4_completed) == 3 and str(s_slayer_naked.ending_title) == "隐藏结局", "Stage 10 Slayer naked clear awards 3 Pama + Daily 4 + Hidden Ending")
	var s_beast := LateStageCoordinator.compute_stage10_settlement({"difficulty_nan": 4, "crt": 1, "ending_type": 0})
	_check(int(s_beast.pama_gain) == 4 and str(s_beast.ending_title) == "悲剧结局", "Stage 10 Beast clear awards 4 Pama + Tragic Ending")

	kiri.free()
	pop.free()
	coord.free()


func _test_patch_manifest() -> void:
	var txt := FileAccess.get_file_as_string("res://data/patches/patch_stages_late.json")
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "patch_stages_late.json valid JSON")
	if not (parsed is Dictionary):
		return
	var d := parsed as Dictionary
	for req_key: String in ["track", "asset_catalog_patch", "content_index_patch", "flow_patch", "battle_hooks", "main_hooks", "save_fields"]:
		_check(d.has(req_key), "patch_stages_late.json missing key: " + req_key)
	_check(str(d.get("track", "")) == "stages_late", "patch track == stages_late")
	var dlgs: Dictionary = d.get("flow_patch", {}).get("dialogues", {})
	_check(dlgs.size() == 11, "patch contains all 11 Stage 7-10 dialogues (got %d)" % dlgs.size())


func _test_showcase_multiframe_animation() -> void:
	for sc_path: String in [
		"res://scenes/effects/stages_late/showcase_stage8.tscn",
		"res://scenes/effects/stages_late/showcase_stage9_boss.tscn",
		"res://scenes/effects/stages_late/showcase_stage10_boss.tscn",
	]:
		var packed := ResourceLoader.load(sc_path) as PackedScene
		_check(packed != null, "Load showcase scene: " + sc_path)
		if packed == null:
			continue
		var inst := packed.instantiate()
		root.add_child(inst)
		inst.call("_process", 0.04)
		inst.call("_process", 0.04)
		inst.call("_process", 0.04)
		_check(int(inst.get("_frame_step_count")) >= 3, "Showcase advances multi-frame animation: " + sc_path)
		root.remove_child(inst)
		inst.free()


func _test_100pct_audio_triggered() -> void:
	for f: String in ALL_BGMS:
		_check(_triggered_bgm.has(f), "BGM not triggered in test suite: " + f)
	for f: String in ALL_SFX:
		_check(_triggered_sfx.has(f), "SFX not triggered in test suite: " + f)
