extends SceneTree
## ACT08 GL Compatibility Video Recorder:
## Records exact 550x400 @ 25 FPS raw RGB24 frame streams matching the two Ruffle
## original SWF reference tours (orig_ui_tour.mp4 & orig_crt5_compare.mp4):
##   1. godot_ui_tour.rgb (626 frames)
##   2. godot_crt5_compare.rgb (601 frames: Normal white-eye CRT5 vs Xiaozhiche 4th-gen armor+wings CRT5)
## Run with: godot --rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 550x400 --path godot --script res://tests/record_act08_videos.gd -- --test-mode
const MainScene = preload("res://scenes/main.tscn")
const SaveStore = preload("res://scripts/services/save_store.gd")

const OUT_DIR := "res://artifacts/leba_act08_systems/comparisons"
var app: Node


func _initialize() -> void:
	call_deferred("_run")


func _grab_rgb(file: FileAccess) -> void:
	await process_frame
	RenderingServer.force_draw(false)
	var img: Image = root.get_texture().get_image()
	if img == null or img.is_empty():
		return
	if img.get_width() != 550 or img.get_height() != 400:
		img.resize(550, 400, Image.INTERPOLATE_BILINEAR)
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	file.store_buffer(img.get_data())


func _key(action: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"key_events": [{action: true}]}
	d.merge(extra, true)
	return d


func _record_ui_tour() -> void:
	var raw_path := ProjectSettings.globalize_path(OUT_DIR.path_join("godot_ui_tour.rgb"))
	var file := FileAccess.open(raw_path, FileAccess.WRITE)
	assert(file != null, "Cannot write " + raw_path)

	# Fresh profile on Title
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.show_title()

	for t in range(1, 627):
		match t:
			25:
				app._on_intent("adventure", null) # Story Lobby BEFORE Xiaozhiche (crt_4 & crt_5 locked)
			55:
				app._on_intent("xiaozhiche", null) # Title Xiaozhiche -> unlocks all 6 + 4 crowns + ∞ G
			85:
				app._on_intent("select_character", "crt_5") # Difficulty modal Normal (all 5 unlocked)
			110:
				app._on_intent("difficulty_page", true) # Difficulty modal Special (Training + Tower)
			135:
				app._on_intent("characters", null)
				app._on_intent("shop", null) # Shop Tab 1
			165:
				app._on_intent("shop_tab", 5) # Shop Tab 5 Necklaces
			190:
				app._on_intent("shop_tab", 8) # Shop Tab 8 Crafts / Cubes / Pots
			215:
				app._on_intent("shop_tab", 9) # Shop Tab 9 Avatars
			240:
				app._on_intent("shop_tab", 10) # Shop Tab 10 EX & 2nd Awaken Skills
			265:
				app._on_intent("open_cheat_pad", null) # Cheat Pad f2
			290:
				app._on_intent("cheat_next", null) # Cheat Pad f3 input
			315:
				app._on_intent("cheat_submit", "可可和雷巴") # Cheat Pad f4 stage 2
			340:
				app._on_intent("cheat_submit", "晓之车") # Cheat Pad f5 activated
			365:
				app._on_intent("cheat_close", null)
				app._on_intent("open_full_warehouse", "characters")
				app._on_intent("wh_tab", 2) # Full Warehouse crt_0 weapons
			395:
				app._on_intent("wh_tab", 6) # Full Warehouse Necklaces
			420:
				app._on_intent("wh_tab", 8) # Full Warehouse Rings
			445:
				app._on_intent("wh_close", null)
				app._on_intent("open_wardrobe", null) # Wardrobe (4th-gen avatars equipped)
			475:
				app._on_intent("wardrobe_close", null)
				app._on_intent("open_quests", null) # Quests Awaken f2
			505:
				app._on_intent("quest_page", 4) # Quests Normal f4
			530:
				app._on_intent("quest_close", null)
				app._on_intent("open_lobby_menu", null) # Lobby Options Menu
			555:
				app._on_intent("lobby_menu_close", null)
				app._on_intent("open_save_dialog", null) # Save Dialog f2
		app._process(0.04)
		await _grab_rgb(file)
	file.close()
	print("RECORDED_UI_TOUR_FRAMES=626")


func _record_crt5_compare() -> void:
	var raw_path := ProjectSettings.globalize_path(OUT_DIR.path_join("godot_crt5_compare.rgb"))
	var file := FileAccess.open(raw_path, FileAccess.WRITE)
	assert(file != null, "Cannot write " + raw_path)

	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.show_title()

	var battle: Node2D = null
	var stats := {}
	for t in range(1, 602):
		if t == 15:
			# PART 1: ORIGINAL NORMAL CRT5 (white body, white eye, no avatar/wing/jewelry)
			app.session.profile = app.saves.default_profile()
			app.progression.normalize(app.session.profile)
			app.session.select_mode("training")
			app.session.select_character("crt_5")
			app.enter_battle("root_41")
			battle = app.battle
			battle.set_physics_process(false)
			battle.manual_clock = true
			battle.enemies[0].hp = 100000.0
			battle.enemies[0].definition.max_hp = 100000.0
			stats["norm_start_hp"] = battle.player.definition.max_hp
			stats["norm_start_x"] = battle.player.position.x
		elif t == 280:
			# PART 2: XIAOZHICHE-ENHANCED CRT5 (4th-gen General armor + wings + full jewelry)
			app.session.profile = app.saves.default_profile()
			app.progression.normalize(app.session.profile)
			app.progression.apply_xiaozhiche(app.session.profile)
			app.session.select_mode("training")
			app.session.select_character("crt_5")
			app.enter_battle("root_41")
			battle = app.battle
			battle.set_physics_process(false)
			battle.manual_clock = true
			battle.enemies[0].hp = 100000.0
			battle.enemies[0].definition.max_hp = 100000.0
			stats["xiao_start_hp"] = battle.player.definition.max_hp
			stats["xiao_start_x"] = battle.player.position.x

		if is_instance_valid(battle):
			var cmd: Dictionary = {}
			if (t >= 45 and t < 60) or (t >= 315 and t < 330):
				cmd = {"axis": 1.0, "right": true}
			elif t == 70 or t == 340:
				cmd = _key("attack")
			elif t == 105 or t == 375:
				cmd = _key("skill_q")
			elif t == 135 or t == 405:
				cmd = _key("skill") # D Gatling
			elif t == 195 or t == 465:
				cmd = _key("load_g", {"held_g": true}) # G Flame
			elif (t > 195 and t < 255) or (t > 465 and t < 525):
				cmd = {"held_g": true}
			battle.advance_real_time(0.04)
			battle.step(cmd)
			if t == 59:
				stats["norm_walk_end_x"] = battle.player.position.x
			elif t == 270:
				stats["norm_end_dmg"] = 100000.0 - battle.enemies[0].hp
			elif t == 329:
				stats["xiao_walk_end_x"] = battle.player.position.x
			elif t == 540:
				stats["xiao_end_dmg"] = 100000.0 - battle.enemies[0].hp
		app._process(0.04)
		await _grab_rgb(file)
	file.close()
	print("RECORDED_CRT5_COMPARE_FRAMES=601 STATS=", JSON.stringify(stats))


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	app = MainScene.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.saves = SaveStore.new("user://act08_video_rec/profile.json")
	await process_frame
	print("GL_ROOT_SIZE=", root.size, " TEX_SIZE=", root.get_texture().get_size())
	await _record_ui_tour()
	await _record_crt5_compare()
	app._dispose_battle()
	await app.audio.stop_and_drain(1.0)
	quit(0)
