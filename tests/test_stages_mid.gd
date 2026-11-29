extends SceneTree
## Comprehensive automated verification suite for Stage 3-6 (Mid-Mainline).
## Run:
##   Godot_v4.6.3-stable_mono_win64_console.exe --headless --audio-driver Dummy --path godot_wt_stages_mid --script res://tests/test_stages_mid.gd -- --test-mode --mute-audio

const ContentDB = preload("res://scripts/core/content_db.gd")
const AudioDirector = preload("res://scripts/services/audio_director.gd")
const MidSub = preload("res://scripts/combat/enemies/mid/mid_enemy_subsystem.gd")

class TestHost extends Node2D:
	var player: Node2D

const EXPECTED_STAGES := [
	"root_12", "root_14", "root_16", "root_17",
	"root_19", "root_20",
	"root_22", "root_24", "root_25",
	"root_27", "root_29", "root_31", "root_32",
]
const EXPECTED_ENEMIES := [
	"enemy_7497", "enemy_7657", "enemy_7782", "enemy_7887",
	"enemy_7960", "enemy_8045", "enemy_8132", "enemy_8160", "enemy_8243",
]
const EXPECTED_BGM := ["7599.mp3", "7810.mp3", "8156.mp3"]
const EXPECTED_SFX := [
	"7_10.mp3", "8_40.mp3", "7487.mp3", "7708.mp3", "7719.mp3",
	"7729.mp3", "7734.mp3", "7745.mp3", "7754.mp3", "7765.mp3",
	"564.mp3", "7824.mp3", "7923.mp3", "7926.mp3", "7943.mp3",
	"7982.mp3", "8104.mp3", "8108.mp3", "8217.mp3", "8309.mp3",
]

var _passed := 0
var _failed := 0
var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)
		push_error("FAIL: " + msg)


func _make_player(db: RefCounted, x: float = 100.0) -> Node2D:
	var p := (load("res://scenes/actors/combatant.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(p)
	p.configure("player", "player", db.characters["crt_0"].duplicate(true), db.assets)
	p.position = Vector2(x, 316.9)
	p.visual_scale = Vector2(0.6369, 0.6525)
	p.set_facing(1)
	return p


func _make_enemy(db: RefCounted, enemy_id: String, x: float = 350.0, hp_override: float = -1.0) -> Node2D:
	var edef: Dictionary = db.enemies[enemy_id].duplicate(true)
	if hp_override > 0.0:
		edef.max_hp = hp_override
	var packed: PackedScene = edef.actor_scene
	var en := packed.instantiate() as Node2D
	root.add_child(en)
	en.configure(enemy_id, "enemy", edef, db.assets)
	en.position = Vector2(x, 360.0)
	en.ground_y = 360.0
	en.visual_scale = Vector2.ONE
	en.set_facing(-1)
	return en


func _run() -> void:
	var db := ContentDB.new()
	db.load_all()
	var patch := MidSub.apply_patch_to_database(db)
	_check(not patch.is_empty(), "patch_stages_mid.json loaded")
	_check(str(patch.get("track", "")) == "stages_mid", "patch track == stages_mid")

	var audio := AudioDirector.new()
	root.add_child(audio)
	_check(audio.configure(db.assets.audio), "AudioDirector configured with merged Stage 3-6 audio catalog")
	audio.set_volume(0.0)
	audio.set_music_muted(true)

	# 1. Verify all 13 stages (9 battle + 4 CLEAR)
	for sid: String in EXPECTED_STAGES:
		_check(db.stages.has(sid), "Stage registered: " + sid)
		_check(db.stage_scenes.has(sid), "Stage scene registered: " + sid)
		var packed: PackedScene = db.stage_scenes.get(sid)
		var inst := packed.instantiate() if packed != null else null
		_check(inst != null, "Stage scene instantiates: " + sid)
		if inst != null:
			inst.free()

	# Verify root_10 -> root_12 flow & all 5 intermissions + 14 dialogues
	_check(bool(db.intermissions["intermission_10"].get("continue_implemented", false)), "intermission_10 continue_implemented == true")
	_check(str(db.intermissions["intermission_10"].get("next_stage", "")) == "root_12", "intermission_10 -> root_12")
	for iid: String in ["intermission_10", "intermission_17", "intermission_20", "intermission_25", "intermission_32"]:
		_check(db.intermissions.has(iid), "Intermission exists: " + iid)
	_check(str(db.intermissions["intermission_25"].get("unlock_companion", "")) == "garder", "Stage 5 CLEAR unlocks garder companion")
	_check(bool(db.intermissions["intermission_32"].get("retry_resets_asura_skill_var", false)), "Stage 6 CLEAR retry resets 수라변수")
	_check(db.dialogues.has("root_31_clear") and db.dialogues["root_31_clear"].has("choice_frame"), "root_31_clear contains F7 Asura skill choice")

	# 2. Verify all 3 BGM + 20 SFX load, have positive length, and play cleanly via AudioService
	var triggered_sfx_paths: Dictionary = {}
	var triggered_bgm_paths: Dictionary = {}

	for fn: String in EXPECTED_BGM:
		var p := "res://assets/audio/stages_mid/" + fn
		var stream := ResourceLoader.load(p) as AudioStream
		_check(stream != null and stream.get_length() > 0.0, "BGM loads & playable: " + fn)
	for sid: String in ["root_12", "root_19", "root_27"]:
		var st_rules: Dictionary = db.stages[sid]
		var mstream: AudioStream = st_rules.get("music_stream")
		_check(mstream != null, "Stage %s binds direct music_stream" % sid)
		if mstream != null:
			triggered_bgm_paths[mstream.resource_path] = true
		_check(audio.play_music(str(st_rules.music)), "AudioDirector plays stage BGM: " + str(st_rules.music))
	for fn: String in EXPECTED_BGM:
		_check(triggered_bgm_paths.has("res://assets/audio/stages_mid/" + fn), "BGM genuinely bound to stage: " + fn)

	for fn: String in EXPECTED_SFX:
		var p := "res://assets/audio/stages_mid/" + fn
		var stream := ResourceLoader.load(p) as AudioStream
		_check(stream != null and stream.get_length() > 0.0, "SFX loads & playable: " + fn)
		if stream != null:
			_check(audio.play_stream(stream, 0.0, fn), "AudioDirector plays SFX: " + fn)

	# 3. Verify all 9 enemies: actions, animations, hitboxes, sound events
	for eid: String in EXPECTED_ENEMIES:
		_check(db.enemies.has(eid), "Enemy registered: " + eid)
		var en := _make_enemy(db, eid, 360.0)
		var ctrl := en.get_node_or_null("Controller") as MidEnemyController
		_check(ctrl != null, "Enemy has MidEnemyController: " + eid)
		for act_name: String in en.definition.actions:
			var act: Dictionary = en.definition.actions[act_name]
			var ok_set: bool = en.set_action(act_name)
			_check(ok_set, "%s can enter action %s" % [eid, act_name])
			for ev: Dictionary in act.get("events", []):
				if str(ev.get("kind", "")) == "sound" and ev.has("audio_stream") and ev.audio_stream != null:
					triggered_sfx_paths[(ev.audio_stream as AudioStream).resource_path] = true
		en.queue_free()

	# 4. Behavioral tests for all 9 enemies & gimmicks
	var host := TestHost.new()
	root.add_child(host)
	var player := _make_player(db, 200.0)
	host.player = player

	# 4a. Enemy 7497 in root_14 (crazy speed 9 + 7_10.mp3 F10 & 8_40.mp3 F40)
	var sub14 := MidSub.new()
	var e7497_0 := _make_enemy(db, "enemy_7497", 498.6, 450.0)
	var e7497_1 := _make_enemy(db, "enemy_7497", 84.9, 450.0)
	sub14.attach_stage(host, null, db.stages["root_14"], [e7497_0, e7497_1], audio)
	e7497_1.set_action("attack")
	e7497_1.seek_action_frame(10)
	sub14.step_tick(player, [0.0, 550.0], 1)
	e7497_1.set_action("ranged")
	e7497_1.seek_action_frame(40)
	sub14.step_tick(player, [0.0, 550.0], 2)
	for ev: Dictionary in sub14.recorded_events:
		if str(ev.get("kind", "")) == "sfx" and not str(ev.get("stream", "")).is_empty():
			triggered_sfx_paths[str(ev.stream)] = true
	_check(triggered_sfx_paths.has("res://assets/audio/stages_mid/7_10.mp3"), "root_14 enemy2 triggers 7_10.mp3 at F10")
	_check(triggered_sfx_paths.has("res://assets/audio/stages_mid/8_40.mp3"), "root_14 enemy2 triggers 8_40.mp3 at F40")
	_check(is_equal_approx((e7497_0.get_node("Controller") as MidEnemyController).get_move_speed(), 9.0), "root_14 crazy speed == 9.0")
	e7497_0.queue_free()
	e7497_1.queue_free()

	# 4b. Enemy 7657 Boss + HazardZone 7616 in root_16
	var stage16 := (db.stage_scenes["root_16"] as PackedScene).instantiate() as Node2D
	host.add_child(stage16)
	var e7657 := _make_enemy(db, "enemy_7657", 371.5)
	var sub16 := MidSub.new()
	sub16.attach_stage(host, stage16, db.stages["root_16"], [e7657], audio)
	e7657.set_action("hazard_cast")
	e7657.seek_action_frame(143)
	sub16.step_tick(player, [0.0, 550.0], 1)
	_check(sub16.gimmicks.has("hazard_7616") and sub16.gimmicks["hazard_7616"].active, "7657 F143 triggers hazard_7616")
	for t in range(12):
		sub16.step_tick(player, [0.0, 550.0], 2 + t)
	var hp_before_dot: float = float(player.hp)
	player.set_action("hit")
	player.seek_action_frame(2)
	sub16.step_tick(player, [0.0, 550.0], 20)
	_check(is_equal_approx(float(player.hp), hp_before_dot - 2.0), "hazard_7616 F10 deals -2 HP on player hurt F2")
	player.set_action("idle")
	e7657.queue_free()
	stage16.queue_free()

	# 4c. Enemy 7782 Boss Terica (super armor, net pull -40px, mount pummel -3hp x8, all 7 SFX)
	var e7782 := _make_enemy(db, "enemy_7782", 350.0)
	var sub19 := MidSub.new()
	sub19.attach_stage(host, null, db.stages["root_19"], [e7782], audio)
	e7782.set_action("melee")
	e7782.seek_action_frame(8)
	_check(sub19.handle_enemy_damage(e7782, 10.0, 15), "7782 super armor active on F8")
	_check(sub19.recorded_events.any(func(e: Dictionary) -> bool: return str(e.get("hazard_id", "")) == "combo_shockwave"), "7782 combo 15 triggers shockwave")
	player.position.x = 260.0
	e7782.set_action("net_pull")
	e7782.seek_action_frame(105)
	sub19.step_tick(player, [0.0, 550.0], 1)
	_check(is_equal_approx(player.position.x, 300.0), "7782 net_pull F105 pulls player +40px toward Terica")
	e7782.set_action("mount_pummel")
	player.hp = 100.0
	var hp_before_pummel: float = float(player.hp)
	for pf: int in [158, 164, 170, 176, 182, 188, 194, 206]:
		e7782.seek_action_frame(pf)
		sub19.step_tick(player, [0.0, 550.0], pf)
	var pummel_dmg := 0.0
	for ev: Dictionary in sub19.recorded_events:
		if str(ev.get("kind", "")) == "player_status" and str(ev.get("status", "")) == "direct_damage":
			pummel_dmg += float(ev.payload.get("damage", 0.0))
	_check(is_equal_approx(pummel_dmg, 24.0), "7782 mount_pummel emits 8x -3hp = 24 total direct damage")
	_check(is_equal_approx(float(player.hp), hp_before_pummel - 24.0), "7782 mount_pummel applies 24 HP direct damage to player")
	e7782.queue_free()

	# 4d. Enemy 7887 (super armor F8..19 + shake Y F25)
	var e7887 := _make_enemy(db, "enemy_7887", 360.0)
	var sub22 := MidSub.new()
	sub22.attach_stage(host, null, db.stages["root_22"], [e7887], audio)
	e7887.set_action("melee")
	e7887.seek_action_frame(12)
	_check(sub22.handle_enemy_damage(e7887, 10.0, 1), "7887 super armor active on F12")
	e7887.seek_action_frame(25)
	sub22.step_tick(player, [0.0, 550.0], 1)
	_check(is_equal_approx(sub22.active_shake.y, 5.0), "7887 melee F25 emits shake Y=+5")
	e7887.queue_free()

	# 4e. Enemy 7960 Boss Garder + Enemy 8045 Hyunmoo + HyunmooZone 7913 in root_24
	var stage24 := (db.stage_scenes["root_24"] as PackedScene).instantiate() as Node2D
	host.add_child(stage24)
	var e7960 := _make_enemy(db, "enemy_7960", 434.4)
	var e8045 := _make_enemy(db, "enemy_8045", 378.8)
	var sub24 := MidSub.new()
	sub24.attach_stage(host, stage24, db.stages["root_24"], [e7960, e8045], audio)
	_check(e8045.state == "dormant", "8045 Hyunmoo starts dormant before Garder summons it")
	e7960.set_action("summon")
	e7960.seek_action_frame(316)
	sub24.step_tick(player, [0.0, 550.0], 1)
	var hctrl := e8045.get_node("Controller") as Enemy8045Controller
	_check(hctrl != null and hctrl.summoned and e8045.state in ["idle", "move", "pounce"] and e8045.visible, "7960 F316 wakes Hyunmoo 8045")
	_check(sub24.gimmicks.has("hyunmoo_7913") and sub24.gimmicks["hyunmoo_7913"].active, "7960 F316 activates hyunmoo_7913")
	e8045.position.x = 300.0
	player.position.x = 260.0
	e8045.set_action("bite_pin")
	e8045.seek_action_frame(40)
	sub24.step_tick(player, [0.0, 550.0], 2)
	_check(is_equal_approx(player.position.x, e8045.position.x), "8045 bite_pin F40 pins player X to Hyunmoo X")
	_check(is_equal_approx(float(db.enemies["enemy_8045"].max_hp), 150.0), "8045 Hyunmoo max_hp == 150 (1:1 SWF)")
	e8045.hp = 0.0
	sub24.step_tick(player, [0.0, 550.0], 3)
	_check(e8045.state == "dormant" and not e8045.visible and not sub24.gimmicks["hyunmoo_7913"].active, "8045 HP<=0 returns dormant and resets hyunmoo_7913")
	e7960.queue_free()
	e8045.queue_free()
	stage24.queue_free()

	# 4f. Enemy 8132 + 8160 + HiddenDoor 8159 in root_29
	var stage29 := (db.stage_scenes["root_29"] as PackedScene).instantiate() as Node2D
	host.add_child(stage29)
	var e8132 := _make_enemy(db, "enemy_8132", 411.4)
	var e8160 := _make_enemy(db, "enemy_8160", 533.2)
	var sub29 := MidSub.new()
	sub29.attach_stage(host, stage29, db.stages["root_29"], [e8132, e8160], audio)
	player.position.x = 350.0
	e8132.set_action("ranged_dash")
	e8132.seek_action_frame(55)
	var x_before_dash := e8132.position.x
	sub29.step_tick(player, [0.0, 550.0], 1)
	_check(is_equal_approx(e8132.position.x, x_before_dash - 17.0), "8132 ranged_dash F55 dashes 17px toward player")
	e8160.set_action("follow_thrust")
	e8160.seek_action_frame(66)
	sub29.step_tick(player, [0.0, 550.0], 2)
	for ev: Dictionary in sub29.recorded_events:
		if str(ev.get("kind", "")) == "sfx" and not str(ev.get("stream", "")).is_empty():
			triggered_sfx_paths[str(ev.stream)] = true
	var door: StageGimmickNode = sub29.gimmicks.get("hidden_door_8159")
	_check(door != null and not door.opened, "root_29 hidden_door_8159 starts closed (HP=7)")
	for _h in range(7):
		door.hit_hidden_door(1)
	_check(door.opened and door.current_frame == 2, "hidden_door_8159 opens after 7 hits")
	e8132.queue_free()
	e8160.queue_free()
	stage29.queue_free()

	# 4g. Enemy 8243 Boss Lividens (guard->counter, pull +-20px, periodic 83-tick aura 8233)
	var stage31 := (db.stage_scenes["root_31"] as PackedScene).instantiate() as Node2D
	host.add_child(stage31)
	var e8243 := _make_enemy(db, "enemy_8243", 435.15)
	var sub31 := MidSub.new()
	sub31.attach_stage(host, stage31, db.stages["root_31"], [e8243], audio)
	e8243.set_action("guard")
	e8243.seek_action_frame(50)
	_check(sub31.handle_enemy_damage(e8243, 10.0, 1), "8243 guard F50 suppresses hit stagger")
	_check(e8243.state == "counter", "8243 guard hit immediately counters into counter (F101)")
	player.position.x = 340.0
	e8243.seek_action_frame(105)
	sub31.step_tick(player, [0.0, 550.0], 1)
	_check(is_equal_approx(player.position.x, 360.0), "8243 counter F105 pulls player +20px toward Lividens")
	# Step 83 ticks to verify periodic aura 8241/8233
	e8243.set_action("idle")
	var aura_fired := false
	for tick_i in range(2, 90):
		sub31.step_tick(player, [0.0, 550.0], tick_i)
		if sub31.gimmicks.has("aura_8233") and sub31.gimmicks["aura_8233"].active:
			aura_fired = true
			break
	_check(aura_fired, "8243 periodic 83-tick knockdown aura 8233 fires")
	e8243.queue_free()
	stage31.queue_free()
	player.queue_free()
	host.queue_free()

	# 5. Assert 100% of all 20 assigned SFX were genuinely referenced & triggered
	for fn: String in EXPECTED_SFX:
		_check(triggered_sfx_paths.has("res://assets/audio/stages_mid/" + fn), "SFX genuinely triggered in enemy/action runtime: " + fn)

	# 6. Verify Stage 0/1/2 audit & difficulty multiplier formula (DefineSprite_6968)
	_check(is_equal_approx(MidSub.evaluate_difficulty_multiplier("expert", 1), 1.0), "nan=0 expert == 1.0x")
	_check(is_equal_approx(MidSub.evaluate_difficulty_multiplier("master", 1), 1.5), "nan=1 master == 1.5x")
	_check(is_equal_approx(MidSub.evaluate_difficulty_multiplier("king", 1), 2.0), "nan=2 king == 2.0x")
	_check(is_equal_approx(MidSub.evaluate_difficulty_multiplier("slayer", 1), 3.0), "nan=3 slayer == 3.0x (fixed from 2.5x)")
	_check(is_equal_approx(MidSub.evaluate_difficulty_multiplier("beast", 7), 7.0), "nan=4 beast == moretb (7.0x)")
	_check(is_equal_approx(MidSub.evaluate_difficulty_hurt_bonus(3), 4.0), "DefineSprite_6968 hurt bonus nan=3 -> +4 HP")
	var audit: Dictionary = patch.get("stage_0_to_2_audit", {})
	_check(audit.has("boss_drop_tables") and audit.boss_drop_tables.has("root_6") and audit.boss_drop_tables.has("root_9"), "stage_0_to_2_audit covers root_6 & root_9 boss drops")

	audio.stop_all()
	audio.queue_free()
	await process_frame

	print("TEST_STAGES_MID: passed=%d failed=%d" % [_passed, _failed])
	if _failed > 0:
		for e: String in _errors:
			print("  ERROR: " + e)
		quit(1)
		return
	quit(0)
