extends SceneTree
## Real GL visual capture across ALL 6 playable characters (crt_0..crt_5) in Training Mode.
## Run with: --audio-driver Dummy --rendering-method gl_compatibility --path . --script tests/render_act07_all_roster.gd -- --test-mode --mute-audio
const MainScene = preload("res://scenes/main.tscn")
const Save = preload("res://scripts/services/save_store.gd")

var app: Node
var out_dir := "res://artifacts/leba_act07_crt5/roster_visual_audit"
var captures: Array[Dictionary] = []
var audio_errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _start_char(cid: String) -> Node2D:
	app._dispose_battle()
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.session.profile.progress.clear_cubes = 200
	app._start_training(cid)
	var b: Node2D = app.battle
	b.set_physics_process(false)
	b.manual_clock = true
	b.enemies[0].hp = 50000.0
	b.enemies[0].definition.max_hp = 50000.0
	b.step({})
	b.step({})
	return b


func _step(b: Node2D, ticks: int, cmd: Dictionary = {}) -> void:
	for _i in range(ticks):
		b.advance_real_time(0.04)
		b.step(cmd)


func _key(k: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"key_events": [{k: true}]}
	d.merge(extra, true)
	return d


func _snap(b: Node2D, tag: String) -> void:
	if is_instance_valid(b):
		app.ui.update_hud(b.snapshot(), false)
		app.ui.set_world_offset(b.position)
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var img: Image = root.get_texture().get_image()
	var path := out_dir.path_join(tag + ".png")
	assert(img != null and img.save_png(path) == OK, "Failed to save " + path)
	var info := {"tag": tag, "path": path}
	if is_instance_valid(b):
		info["state"] = b.player.state
		info["frame"] = b.player.source_frame
		info["pos"] = [b.player.position.x, b.player.position.y]
		info["enemy_pos"] = [b.enemies[0].position.x, b.enemies[0].position.y]
		info["enemy_air"] = b.enemies[0].airborne
		info["enemy_frozen"] = b.enemies[0].frozen
		info["enemy_hp"] = b.enemies[0].hp
	captures.append(info)


func _run() -> void:
	var env_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if not env_dir.is_empty():
		out_dir = env_dir
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	app = MainScene.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.saves = Save.new("user://act07_visual_audit/profile.json")
	app.audio.error_reported.connect(func(msg: String) -> void: audio_errors.append(msg))
	await process_frame

	# === CRT 0 (Spitfire) ===
	var b := _start_char("crt_0")
	await _snap(b, "crt0_01_idle_hud")
	b.enemies[0].position.x = b.player.position.x + 120.0
	_step(b, 1, _key("attack"))
	_step(b, 9)
	await _snap(b, "crt0_02_basic_shot")
	b = _start_char("crt_0")
	b.enemies[0].position.x = b.player.position.x + 90.0
	_step(b, 1, _key("load_h"))
	_step(b, 16)
	_step(b, 1, _key("load_h"))
	_step(b, 18)
	await _snap(b, "crt0_03_freeze_grenade")
	b = _start_char("crt_0")
	b.enemies[0].position.x = b.player.position.x + 110.0
	_step(b, 1, _key("skill_r"))
	_step(b, 28)
	await _snap(b, "crt0_04_napalm_floor")
	b = _start_char("crt_0")
	b._y_slot_frame = 533
	b.player.cooldowns["skill_y"] = 0
	_step(b, 1, _key("skill_y"))
	_step(b, 12)
	await _snap(b, "crt0_05_y_cutin")

	# === CRT 1 (Ranger) ===
	b = _start_char("crt_1")
	await _snap(b, "crt1_01_idle_hud")
	b.enemies[0].position.x = b.player.position.x + 100.0
	_step(b, 1, _key("skill"))
	_step(b, 12)
	await _snap(b, "crt1_02_skill_d")
	b = _start_char("crt_1")
	b.enemies[0].position.x = b.player.position.x + 110.0
	_step(b, 1, _key("skill_r"))
	_step(b, 10)
	await _snap(b, "crt1_03_gunhawk")
	b = _start_char("crt_1")
	b.crt1.t_slot_frame = 405
	b.player.cooldowns["skill_t"] = 0
	_step(b, 1, _key("skill_t"))
	_step(b, 18)
	await _snap(b, "crt1_04_scud_cutin")

	# === CRT 2 (Berserker) ===
	b = _start_char("crt_2")
	await _snap(b, "crt2_01_idle_hud")
	b.enemies[0].position.x = b.player.position.x + 80.0
	_step(b, 1, _key("skill_q"))
	_step(b, 25)
	_step(b, 1, _key("attack"))
	_step(b, 8)
	await _snap(b, "crt2_02_frenzy_slash")
	b = _start_char("crt_2")
	b.enemies[0].position.x = b.player.position.x + 90.0
	_step(b, 1, _key("load_f"))
	_step(b, 16)
	await _snap(b, "crt2_03_outrage_break")
	b = _start_char("crt_2")
	b.crt2.r_slot_frame = 430
	b.player.cooldowns["skill_r"] = 0
	_step(b, 1, _key("skill_r"))
	_step(b, 16)
	await _snap(b, "crt2_04_extreme_cutin")

	# === CRT 3 (Weapon Master) ===
	b = _start_char("crt_3")
	await _snap(b, "crt3_01_idle_hud")
	b.enemies[0].position.x = b.player.position.x + 90.0
	_step(b, 1, _key("skill"))
	_step(b, 15)
	await _snap(b, "crt3_02_draw_sword")
	b = _start_char("crt_3")
	b.enemies[0].position.x = b.player.position.x + 80.0
	_step(b, 1, _key("skill_w"))
	_step(b, 16)
	await _snap(b, "crt3_03_illusion_dance")
	b = _start_char("crt_3")
	b.crt3.e_slot_frame = 442
	b.player.cooldowns["skill_e"] = 0
	_step(b, 1, _key("skill_e"))
	_step(b, 14)
	await _snap(b, "crt3_04_awakening_e")

	# === CRT 4 (Soul Bender) ===
	b = _start_char("crt_4")
	await _snap(b, "crt4_01_idle_hud")
	b.enemies[0].position.x = b.player.position.x + 90.0
	_step(b, 1, _key("load_g"))
	_step(b, 20)
	await _snap(b, "crt4_02_saya_freeze_field")
	b = _start_char("crt_4")
	b.enemies[0].position.x = b.player.position.x + 110.0
	_step(b, 1, _key("skill_t"))
	_step(b, 25)
	_step(b, 1, _key("attack"))
	_step(b, 6)
	await _snap(b, "crt4_03_kalla_flame")
	b = _start_char("crt_4")
	b.crt4.y_slot_frame = 291
	b.player.cooldowns["skill_y"] = 0
	_step(b, 1, _key("skill_y"))
	_step(b, 12)
	await _snap(b, "crt4_04_blache_cutin")

	# === CRT 5 (Launcher - Full Deep Inspection) ===
	b = _start_char("crt_5")
	await _snap(b, "crt5_01_idle_hud6")
	# Basic & Basic2
	b.enemies[0].position.x = b.player.position.x + 70.0
	_step(b, 1, _key("attack"))
	_step(b, 12)
	await _snap(b, "crt5_02_basic_hit")
	# Gatling horizontal + diagonal
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 150.0
	_step(b, 1, _key("skill"))
	_step(b, 16)
	await _snap(b, "crt5_03_gatling_horiz")
	_step(b, 12, {"up": true})
	await _snap(b, "crt5_04_gatling_diag")
	# Steyr rocket & sticky explosion
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 210.0
	_step(b, 1, _key("load_f"))
	_step(b, 12)
	await _snap(b, "crt5_05_steyr_rocket")
	_step(b, 22)
	await _snap(b, "crt5_06_steyr_sticky_blast")
	# Flamethrower + fire_hit_fx
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 110.0
	_step(b, 1, _key("load_g", {"held_g": true}))
	_step(b, 22, {"held_g": true})
	await _snap(b, "crt5_07_flamethrower")
	# Ice thrower + FlameDust + enemy frozen
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 110.0
	_step(b, 1, _key("load_h", {"held_h": true}))
	_step(b, 22, {"held_h": true, "right": true})
	await _snap(b, "crt5_08_icethrower_freeze")
	# Miracle Vision buff + Charged Laser
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 200.0
	_step(b, 1, _key("skill_q"))
	_step(b, 22)
	_step(b, 1, _key("skill_w", {"held_w": true}))
	_step(b, 16, {"held_w": true})
	await _snap(b, "crt5_09_laser_charge_buff")
	_step(b, 4)
	await _snap(b, "crt5_10_laser_charged_beam")
	# Cannonball
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 160.0
	_step(b, 1, _key("skill_a", {"held_a": true}))
	_step(b, 20, {"held_a": true})
	await _snap(b, "crt5_11_cannonball_blast")
	# Stinger far
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 310.0
	_step(b, 1, _key("skill_e", {"held_e": true}))
	_step(b, 16, {"held_e": true})
	_step(b, 38)
	await _snap(b, "crt5_12_stinger_blast")
	# Quantum Bomb aim + dome (f37) + blast cloud (f50)
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 140.0
	_step(b, 1, _key("skill_r", {"held_r": true}))
	_step(b, 8, {"held_r": true, "right": true})
	await _snap(b, "crt5_13_quantum_aim")
	_step(b, 35)
	await _snap(b, "crt5_14a_quantum_dome")
	_step(b, 12)
	await _snap(b, "crt5_14_quantum_blast")
	# V BBQ grab
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 50.0
	_step(b, 1, _key("skill_v"))
	_step(b, 34)
	await _snap(b, "crt5_15_bbq_grab")
	# T Extruder charge + orb flight + blast
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 210.0
	_step(b, 1, _key("skill_t", {"held_t": true}))
	_step(b, 44, {"held_t": true})
	await _snap(b, "crt5_16_extruder_charge")
	_step(b, 30, {"held_t": true})
	_step(b, 12)
	await _snap(b, "crt5_17_extruder_flight")
	_step(b, 16)
	await _snap(b, "crt5_18_extruder_blast")
	# Y Satellite Beam cutin + tracking beam
	b = _start_char("crt_5")
	b.controller.y_slot_frame = 291
	b.controller.y_slot_playing = true
	b.player.cooldowns["skill_y"] = 0
	b.enemies[0].position.x = b.player.position.x + 150.0
	_step(b, 1, _key("skill_y"))
	_step(b, 10)
	await _snap(b, "crt5_19_satellite_cutin_aim")
	_step(b, 22)
	await _snap(b, "crt5_20_satellite_beam")
	# SPACE Gaebolg Punch
	b = _start_char("crt_5")
	b.controller.space_slot_frame = 155
	b.controller.space_slot_playing = true
	b.player.cooldowns["skill_space"] = 0
	b.enemies[0].position.x = 260.0
	_step(b, 1, _key("skill_space"))
	_step(b, 34)
	await _snap(b, "crt5_21_gaebolg_punch")
	# Jump Air Cannon
	b = _start_char("crt_5")
	b.enemies[0].position.x = b.player.position.x + 50.0
	_step(b, 1, _key("jump"))
	_step(b, 18, {"held_attack": true})
	await _snap(b, "crt5_22_jump_air_cannon")
	# Player hit fx
	b = _start_char("crt_5")
	b.player.request_hurt()
	_step(b, 3)
	await _snap(b, "crt5_23_player_hit")
	# Facing left check (Gatling + Laser facing left!)
	b = _start_char("crt_5")
	b.player.position.x = 380.0
	b.player.set_facing(-1)
	b.enemies[0].position.x = 180.0
	_step(b, 1, _key("skill_w"))
	_step(b, 15)
	await _snap(b, "crt5_24_facing_left_laser")
	# Facing left BBQ grab & Gatling
	b = _start_char("crt_5")
	b.player.position.x = 380.0
	b.player.set_facing(-1)
	b.enemies[0].position.x = 330.0
	_step(b, 1, _key("skill_v"))
	_step(b, 34)
	await _snap(b, "crt5_25_facing_left_bbq")
	b = _start_char("crt_5")
	b.player.position.x = 380.0
	b.player.set_facing(-1)
	b.enemies[0].position.x = 220.0
	_step(b, 1, _key("skill", {"held_d": true}))
	_step(b, 18, {"held_d": true})
	await _snap(b, "crt5_26_facing_left_gatling")
	# Warehouse 7 & Training Character Select UI
	b = _start_char("crt_5")
	app._on_intent("training_storage", null)
	await process_frame
	await process_frame
	var wh_img := root.get_texture().get_image()
	wh_img.save_png(out_dir.path_join("crt5_27_warehouse7.png"))
	captures.append({"name": "crt5_27_warehouse7", "screen": app.screen})
	app._dispose_battle()
	app._on_intent("training", null)
	await process_frame
	await process_frame
	var sel_img := root.get_texture().get_image()
	sel_img.save_png(out_dir.path_join("crt5_28_training_select.png"))
	captures.append({"name": "crt5_28_training_select", "screen": app.screen})

	app._dispose_battle()
	await app.audio.stop_and_drain(0.5)
	var f := FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"captures": captures, "audio_errors": audio_errors}, "\t") + "\n")
		f.close()
	print("ROSTER_VISUAL_AUDIT_DONE count=", captures.size(), " audio_errors=", audio_errors.size())
	quit(0 if audio_errors.is_empty() else 1)
