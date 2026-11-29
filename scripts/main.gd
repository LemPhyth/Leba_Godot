extends Node
const Database = preload("res://scripts/core/content_db.gd")
const Session = preload("res://scripts/core/game_session.gd")
const Save = preload("res://scripts/services/save_store.gd")
const Audio = preload("res://scripts/services/audio_director.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const Interface = preload("res://scripts/ui/game_ui.gd")
const Progression = preload("res://scripts/core/progression.gd")
const Clock = preload("res://scripts/core/source_clock.gd")
const TowerManager = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")
const SPECIAL_STAGES := [
	"root_17", "root_20", "root_25", "root_32",
	"root_35", "root_38", "root_39", "root_65",
	"root_71", "root_93", "root_95", "root_97",
]

@export var content_registry: Resource
var database := Database.new()
var session := Session.new()
var saves: RefCounted
var audio: Node
var ui: CanvasLayer
var battle: Node2D
var screen := "boot"
var selected_stage := "root_2"
var save_message := ""
var test_mode := false
var startup_ok := false
var progression := Progression.new()
var dialogue_id := ""
var dialogue_index := 0
var flow_clock := Clock.new()
var transition_ticks := 0
var action_lab := false
var lab_stage := "root_2"
var storage_page := 2
var ring_popup := false
var menu_page := 2
var _autosave_clock := Clock.new()
var _autosave_ticks := 0
var _last_saved_profile := ""
var _native_trace_directory := ""
var _native_trace_index := 0
var start_stage_override := ""
var start_character_override := ""
var world: Node2D
var intermission_id := ""
var flow_events: Array[Dictionary] = []
var _focus_paused_overlay := false

# ACT08 Extra Systems UI states
var difficulty_special := false
var shop_tab := 1
var shop_popup_frame := 0
var shop_craft_id := ""
var shop_pot_result := ""
var shop_message := ""
var cheat_frame := 2
var cheat_prompt := ""
var cheat_default_input := ""
var cheat_feedback := ""
var cheat_return_screen := "shop"
var full_warehouse_page := 2
var full_warehouse_return := "characters"
var full_warehouse_status := ""
var pending_ornament: Dictionary = {}
var wardrobe_status := ""
var wardrobe_jar_modal := false
var quest_page := 2
var quest_feedback := ""
var save_dialog_frame := 2
var tower_manager := TowerManager.new()
var active_special_scene: Node = null
var storage_unified_tab := 2
var storage_status := ""
var last_settlement: Dictionary = {}
var _tower_next_stage := ""
var _special_return_stage := ""


func _ready() -> void:
	get_tree().auto_accept_quit = false
	test_mode = "--test-mode" in OS.get_cmdline_user_args() or OS.get_environment("LEBA_TEST_MODE") == "1"
	action_lab = "--action-lab" in OS.get_cmdline_user_args()
	if action_lab or "--mute-audio" in OS.get_cmdline_user_args() or OS.get_environment("LEBA_SILENT_TEST") == "1":
		# Diagnostic flag never alters the user's saved volume preference.
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	saves = Save.new("user://ticket01_ui_test/profile.json" if test_mode else "user://profile.json")
	if test_mode and OS.get_environment("LEBA_TEST_PROFILE").begins_with("user://"):
		saves = Save.new(OS.get_environment("LEBA_TEST_PROFILE"))
	if test_mode:
		for argument: String in OS.get_cmdline_user_args():
			if argument.begins_with("--test-profile=user://"):
				saves = Save.new(argument.trim_prefix("--test-profile="))
			if argument.begins_with("--trace-directory=res://artifacts/"):
				_native_trace_directory = argument.trim_prefix("--trace-directory=")
	_bind_inputs()
	var assets_ok := database.load_all(content_registry)
	world = get_node_or_null("World")
	if world == null:
		world = Node2D.new()
		world.name = "World"
		add_child(world)
	ui = get_node_or_null("Interface")
	if ui == null:
		ui = load("res://scenes/ui/game_ui.tscn").instantiate()
		add_child(ui)
	ui.configure(database.assets)
	ui.intent.connect(_on_intent)
	if not assets_ok:
		screen = "error"
		ui.show_error(database.issues)
		push_error("启动失败：" + "; ".join(database.issues))
		return
	audio = Audio.new()
	add_child(audio)
	audio.error_reported.connect(_audio_error)
	if not audio.configure(database.assets.audio):
		screen = "error"
		ui.show_error([audio.last_error])
		return
	if ui.has_method("set_audio_director"):
		ui.set_audio_director(audio)
	var loaded: Dictionary = saves.load_profile()
	session.profile = loaded.profile
	if action_lab:
		session.profile = saves.default_profile()
	progression.normalize(session.profile)
	save_message = loaded.message
	if not database.characters.has(str(session.profile.selection.character_id)) or not database.characters[session.profile.selection.character_id].enabled:
		session.select_character("crt_0")
	var saved_mode := str(session.profile.selection.mode_id)
	if not database.modes.has(saved_mode) or not database.modes[saved_mode].enabled or (saved_mode == "tower" and not progression.is_tower_unlocked(session.profile)):
		session.select_mode("story")
	var difficulty: String = str(session.profile.selection.difficulty_id)
	if not database.difficulties.has(difficulty) or not database.difficulties[difficulty].enabled:
		session.select_difficulty("expert")
	audio.set_volume(float(session.profile.settings.volume))
	startup_ok = true
	if not start_stage_override.is_empty():
		if database.characters.has(start_character_override):
			session.select_character(start_character_override)
		if start_stage_override in SPECIAL_STAGES:
			_open_special_stage(start_stage_override)
		elif database.stages.has(start_stage_override):
			enter_battle(start_stage_override)
		else:
			show_title()
		return
	if action_lab:
		for argument: String in OS.get_cmdline_user_args():
			if argument.begins_with("--lab-stage=") and database.stages.has(argument.get_slice("=", 1)):
				lab_stage = argument.get_slice("=", 1)
			if argument.begins_with("--lab-difficulty=") and database.difficulties.has(argument.get_slice("=", 1)):
				var id := argument.get_slice("=", 1)
				if database.difficulties[id].enabled:
					session.select_difficulty(id)
		open_action_lab("crt_0")
		return
	if "--training" in OS.get_cmdline_user_args():
		_start_training()
		return
	show_title()
	if "--debug-battle" in OS.get_cmdline_user_args():
		enter_battle("root_2")
		battle.toggle_debug()


func _bind_inputs() -> void:
	var keys := {
		"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "attack": KEY_X, "skill": KEY_D,
		"skill_s": KEY_S, "jump": KEY_C, "down": KEY_DOWN, "skill_z": KEY_Z,
		"pause": KEY_ESCAPE, "debug_overlay": KEY_F3, "continue_flow": KEY_SPACE,
	}
	keys.merge({
		"skill_a": KEY_A, "skill_w": KEY_W, "load_f": KEY_F, "load_g": KEY_G, "load_h": KEY_H,
		"skill_q": KEY_Q, "skill_t": KEY_T, "skill_e": KEY_E, "skill_r": KEY_R,
		"skill_y": KEY_Y, "skill_v": KEY_V, "skill_space": KEY_SPACE, "aim_up": KEY_UP,
		"skill_b": KEY_B, "skill_ex_shift": KEY_SHIFT, "skill_ex_ctrl": KEY_CTRL,
		"companion_1": KEY_1, "companion_2": KEY_2, "companion_3": KEY_3, "companion_4": KEY_4,
	})
	for id: String in keys:
		if not InputMap.has_action(id):
			InputMap.add_action(id)
			var event := InputEventKey.new()
			event.physical_keycode = keys[id]
			InputMap.action_add_event(id, event)
			# Virtual/accessibility keyboards can provide a logical key with a different scan code.
			var logical := InputEventKey.new()
			logical.keycode = keys[id]
			InputMap.action_add_event(id, logical)


func show_title() -> void:
	_dispose_battle()
	session.abandon()
	screen = "title"
	audio.play_music("title")
	ui.show_title(session.profile, save_message, audio.is_music_muted())


func show_modes() -> void:
	show_difficulty()


func show_difficulty() -> void:
	screen = "difficulty"
	ui.show_difficulty(database.difficulties, session.profile, difficulty_special)


func show_characters() -> void:
	_dispose_battle()
	difficulty_special = false
	screen = "characters"
	audio.play_music("title")
	ui.show_characters(database.characters, str(session.profile.selection.character_id), session.profile)


func _show_shop(message := "") -> void:
	screen = "shop"
	shop_message = message
	ui.show_shop(session.profile, str(session.profile.selection.character_id), shop_message, shop_tab, shop_popup_frame, shop_craft_id, shop_pot_result)


func _show_cheat_pad() -> void:
	screen = "cheat_pad"
	ui.show_cheat_pad(cheat_frame, cheat_prompt, cheat_default_input, cheat_feedback)


func _show_full_warehouse() -> void:
	screen = "full_warehouse"
	ui.show_full_warehouse(session.profile, full_warehouse_page, full_warehouse_status, pending_ornament)


func _show_wardrobe() -> void:
	screen = "wardrobe"
	ui.show_wardrobe(session.profile, wardrobe_status, wardrobe_jar_modal)


func _show_quests() -> void:
	progression.refresh_quests(session.profile)
	screen = "quests"
	ui.show_quests(session.profile, quest_page, quest_feedback)


func _show_save_dialog() -> void:
	screen = "save_dialog"
	ui.show_save_dialog(save_dialog_frame)


func _show_lobby_menu() -> void:
	screen = "lobby_menu"
	ui.show_lobby_menu(session.profile)


func _shop_action(operation: String) -> void:
	var result: Dictionary = progression.transact(session.profile, operation, str(session.profile.selection.character_id))
	if result.ok:
		save_progress()
	if screen == "training_storage":
		ui.show_training_storage(session.profile, str(session.profile.selection.character_id))
	else:
		_show_shop(str(result.message))


func show_intro(stage_id: String) -> void:
	if not database.stages.has(stage_id):
		ui.toast("场景尚未接入：" + stage_id)
		return
	_dispose_battle()
	selected_stage = stage_id
	screen = "intro"
	ui.show_intro(database.stages[stage_id])


func enter_battle(stage_id: String) -> void:
	if stage_id in SPECIAL_STAGES:
		_open_special_stage(stage_id)
		return
	if not database.stages.has(stage_id):
		return
	var tower_floor := TowerManager.floor_for_stage_id(stage_id)
	if tower_floor > 0:
		session.select_mode("tower")
		session.select_difficulty("tower")
		if not tower_manager.active:
			tower_manager.begin_tower_run(session.profile, str(session.profile.selection.character_id))
	_dispose_battle()
	selected_stage = stage_id
	battle = Battle.new()
	battle.name = "Encounter"
	world.add_child(battle)
	battle.setup(database, session, audio, stage_id)
	if tower_floor > 0 and is_instance_valid(battle.player):
		var floor_entry: Dictionary = tower_manager.apply_floor_entry(tower_floor)
		battle.player.definition.max_hp = float(floor_entry.max_hp)
		battle.player.definition.max_mp = float(floor_entry.max_mp)
		battle.player.hp = float(floor_entry.hp)
		battle.player.mp = float(floor_entry.mp)
		battle.session.run["tower_floor"] = tower_floor
	battle.trace_enabled = action_lab or "--trace-actions" in OS.get_cmdline_user_args()
	battle.finished.connect(_on_finished)
	battle.feedback.connect(ui.toast)
	battle.persistence_requested.connect(save_progress)
	screen = "battle"
	ui.show_hud(database.stages[stage_id], battle)


func start_tower_run() -> bool:
	if not progression.is_tower_unlocked(session.profile):
		ui.toast("死亡之塔尚未解锁（通关 Stage 10 或使用晓之车解锁）")
		return false
	if screen == "battle" and selected_stage == "root_73" and tower_manager.active:
		return true
	session.select_mode("tower")
	session.select_difficulty("tower")
	tower_manager.begin_tower_run(session.profile, str(session.profile.selection.character_id))
	_tower_next_stage = ""
	save_progress()
	enter_battle("root_73")
	_start_opening_dialogue()
	return true


func trigger_car_password(command_text := "car") -> bool:
	var res: Dictionary = TowerManager.car_password_trigger(command_text)
	if not bool(res.get("accepted", false)):
		return false
	_open_special_stage(str(res.get("stage_id", "root_95")))
	return true


func _start_training(character_id := "crt_0") -> void:
	session.select_mode("training")
	session.select_character(character_id)
	enter_battle("root_41")


func _dispose_special_scene() -> void:
	if is_instance_valid(active_special_scene):
		var parent := active_special_scene.get_parent()
		if parent != null:
			parent.remove_child(active_special_scene)
		active_special_scene.queue_free()
	active_special_scene = null
	if is_instance_valid(ui):
		ui.visible = true


func _dispose_battle() -> void:
	_focus_paused_overlay = false
	_dispose_special_scene()
	if is_instance_valid(battle):
		_export_native_trace()
		battle.set_paused(true)
		battle.get_parent().remove_child(battle)
		battle.queue_free()
		battle = null
	if is_instance_valid(audio):
		audio.stop_all()


func _export_native_trace() -> void:
	if _native_trace_directory.is_empty() or not is_instance_valid(battle):
		return
	var path := _native_trace_directory.path_join("battle_%02d.json" % _native_trace_index)
	var code: Error = battle.export_trace(path)
	if code != OK:
		push_error("窗口验收轨迹导出失败：" + path)
	_native_trace_index += 1


func save_progress() -> void:
	if action_lab:
		return
	var code: Error = saves.save_profile(session.profile)
	if code == OK:
		_last_saved_profile = JSON.stringify(session.profile)
	save_message = "进度已保存" if code == OK else "保存失败：" + saves.last_message
	if code != OK and is_instance_valid(ui):
		ui.toast(save_message)


func open_action_lab(character_id: String, stage_id := "") -> void:
	# Reuse the real actors/input/combat clock, isolate only persistent progress.
	session.select_character(character_id)
	if not stage_id.is_empty() and database.stages.has(stage_id):
		lab_stage = stage_id
	enter_battle(lab_stage)
	battle.toggle_debug()
	ui.show_lab_hint()


func _parse_shop_tag(tag: String) -> Dictionary:
	# Format: weapon_crt_0_1 / necklaces_all_4 / cubes_10_all_1 / pama_stone_all_1 / avatar_av_crt0_2 / skill_flying_c4
	if tag.begins_with("avatar_"):
		return {"category": "avatar", "item_key": tag.trim_prefix("avatar_"), "family": ""}
	if tag.begins_with("skill_"):
		return {"category": "skill", "item_key": tag.trim_prefix("skill_"), "family": ""}
	if tag.begins_with("cubes_100_"):
		return {"category": "cubes_100", "item_key": 1, "family": ""}
	if tag.begins_with("cubes_10_"):
		return {"category": "cubes_10", "item_key": 1, "family": ""}
	if tag.begins_with("pama_stone_"):
		return {"category": "pama_stone", "item_key": 1, "family": ""}
	if tag.begins_with("weapon_"):
		var rest := tag.trim_prefix("weapon_")
		var parts := rest.split("_")
		if parts.size() >= 3:
			return {"category": "weapon", "family": parts[0] + "_" + parts[1], "item_key": int(parts[2])}
	for cat_name: String in ["necklaces", "bracelets", "rings"]:
		if tag.begins_with(cat_name + "_"):
			var parts := tag.split("_")
			if parts.size() >= 3:
				return {"category": cat_name, "family": "", "item_key": int(parts[2])}
	return {}


func _quest_id_for(page_num: int, slot: String) -> String:
	match [page_num, slot]:
		[2, "top"]: return "awaken_crt0"
		[2, "bot"]: return "awaken_crt1"
		[3, "top"]: return "awaken_crt2"
		[3, "bot"]: return "awaken_crt3"
		[4, "top"]: return "daily_1"
		[4, "bot"]: return "daily_2"
		[5, "top"]: return "daily_3"
		[5, "bot"]: return "daily_4"
	return ""


func _on_intent(action: String, value: Variant) -> void:
	if screen == "closing":
		return
	match action:
		"xiaozhiche":
			var res: Dictionary = progression.apply_xiaozhiche(session.profile)
			save_message = str(res.message)
			session.select_mode("story")
			show_characters()
		"toggle_music":
			if is_instance_valid(audio):
				audio.set_music_muted(not audio.is_music_muted())
				if screen == "title":
					ui.show_title(session.profile, save_message, audio.is_music_muted())
		"author_link":
			save_message = "原作作者页面：%s" % str(value)
			if screen == "title":
				ui.show_title(session.profile, save_message, audio.is_music_muted())
		"adventure":
			session.select_mode("story")
			show_characters()
		"training":
			screen = "training_characters"
			ui.show_training_characters(database.characters, str(session.profile.selection.character_id))
		"select_training_character":
			if database.characters.has(str(value)) and database.characters[value].enabled:
				_start_training(str(value))
		"begin_training":
			_start_training(str(session.profile.selection.character_id))
		"training_restore":
			if is_instance_valid(battle):
				battle.restore_training()
		"training_storage":
			if screen == "battle" and battle.is_training():
				screen = "training_storage"
				storage_page = 2 + int(database.characters[str(session.run.character_id)].source_crt)
				ring_popup = false
				_refresh_storage()
		"training_storage_close":
			_close_original_overlay()
		"storage_close":
			_close_original_overlay()
		"storage_page":
			if screen in ["training_storage", "intermission_storage"]:
				storage_page = int(value)
				ring_popup = false
				_refresh_storage()
		"storage_ring_choose":
			if screen in ["training_storage", "intermission_storage"]:
				ring_popup = bool(value)
				_refresh_storage()
		"storage_action":
			if screen in ["training_storage", "intermission_storage"] and value is Dictionary:
				var result: Dictionary = progression.transact(session.profile, str(value.operation), str(value.character_id))
				if result.ok:
					save_progress()
					if is_instance_valid(battle):
						battle.refresh_combat_bonuses(true)
				else:
					ui.toast(str(result.message))
				ring_popup = false
				_refresh_storage()
		"storage_unified_tab":
			if screen in ["training_storage", "intermission_storage"]:
				storage_unified_tab = clampi(int(value), 2, 8)
				storage_status = ""
				_refresh_storage()
		"storage_equip_item":
			if value is Dictionary:
				var cat := str(value.get("category", ""))
				var fam := str(value.get("family", str(session.profile.selection.character_id)))
				var slot_id := int(value.get("slot", 0))
				var res: Dictionary = progression.equip_weapon(session.profile, fam, slot_id) if cat == "weapons" else progression.equip_ornament(session.profile, cat, slot_id, fam)
				storage_status = str(res.get("message", ""))
				if bool(res.get("ok", false)):
					save_progress()
					if is_instance_valid(battle):
						battle.refresh_combat_bonuses(true)
				else:
					ui.toast(storage_status)
				if screen in ["training_storage", "intermission_storage"]:
					_refresh_storage()
		"storage_unequip_item":
			if value is Dictionary:
				var cat := str(value.get("category", ""))
				var fam := str(value.get("family", str(session.profile.selection.character_id)))
				var res: Dictionary = progression.unequip_weapon(session.profile, fam) if cat == "weapons" else progression.unequip_ornament(session.profile, cat, fam)
				storage_status = str(res.get("message", ""))
				if bool(res.get("ok", false)):
					save_progress()
					if is_instance_valid(battle):
						battle.refresh_combat_bonuses(true)
				else:
					ui.toast(storage_status)
				if screen in ["training_storage", "intermission_storage"]:
					_refresh_storage()
		"game_menu":
			if screen == "battle":
				screen = "game_menu"
				ui.show_source_overlay("dropdown", _menu_snapshot(), selected_stage)
		"menu_page":
			if screen == "game_menu":
				menu_page = int(value)
				ui.show_source_overlay("menu", _menu_snapshot(), selected_stage, menu_page)
		"source_leave":
			save_progress()
			show_title()
		"auto_save":
			session.profile.settings.auto_save = bool(value)
			save_progress()
			_refresh_settings()
		"title":
			show_title()
		"modes":
			show_modes()
		"select_mode":
			var mid := str(value)
			if mid == "tower" and not progression.is_tower_unlocked(session.profile):
				return
			if database.modes.has(mid) and database.modes[mid].enabled:
				session.select_mode(mid)
				save_progress()
				show_characters()
		"characters":
			show_characters()
		"select_character":
			var cid := str(value)
			if database.characters.has(cid) and database.characters[cid].enabled and progression.is_character_unlocked_for_story(session.profile, cid):
				session.select_character(cid)
				save_progress()
				difficulty_special = false
				show_difficulty()
		"begin":
			difficulty_special = false
			show_difficulty()
		"difficulty_page":
			difficulty_special = bool(value)
			show_difficulty()
		"difficulty_training":
			_start_training(str(session.profile.selection.character_id))
		"select_difficulty":
			var did := str(value)
			if did == "tower":
				start_tower_run()
				return
			if database.difficulties.has(did) and database.difficulties[did].enabled:
				var req := int(database.difficulties[did].get("required_level", 0))
				if req <= progression.max_unlocked_difficulty_level(session.profile):
					session.select_difficulty(did)
					save_progress()
					show_intro("root_2")
		"start_tower":
			start_tower_run()
		"car_password":
			trigger_car_password(str(value) if value != null else "car")
		"enter":
			enter_battle(selected_stage)
			_start_opening_dialogue()
		"shop":
			shop_popup_frame = 0
			shop_craft_id = ""
			shop_pot_result = ""
			_show_shop()
		"shop_tab":
			shop_tab = clampi(int(value), 1, 10)
			shop_popup_frame = 0
			shop_craft_id = ""
			shop_pot_result = ""
			_show_shop()
		"shop_buy":
			var spec := _parse_shop_tag(str(value))
			if not spec.is_empty():
				var res: Dictionary = progression.buy_item(session.profile, str(spec.category), spec.item_key, str(spec.family))
				shop_popup_frame = int(res.get("popup_frame", 5 if res.ok else 4))
				if res.ok:
					save_progress()
				_show_shop(str(res.message))
		"shop_sell":
			var spec := _parse_shop_tag(str(value))
			if not spec.is_empty():
				var res: Dictionary = progression.sell_item(session.profile, str(spec.category), spec.item_key, str(spec.family))
				shop_popup_frame = int(res.get("popup_frame", 6 if res.ok else 4))
				if res.ok:
					save_progress()
				_show_shop(str(res.message))
		"shop_craft_open":
			shop_craft_id = str(value)
			shop_popup_frame = 0
			shop_pot_result = ""
			_show_shop()
		"shop_craft_confirm":
			if not shop_craft_id.is_empty():
				var res: Dictionary = progression.craft_weapon(session.profile, shop_craft_id)
				shop_craft_id = ""
				if res.ok:
					save_progress()
					shop_pot_result = str(res.message)
					shop_popup_frame = 0
				else:
					shop_popup_frame = 2
				_show_shop(str(res.message))
		"shop_craft_cancel":
			shop_craft_id = ""
			_show_shop()
		"shop_pot":
			var kind := str(value)
			var res: Dictionary = progression.open_gold_pot(session.profile) if kind == "gold" else progression.open_mystery_pot(session.profile)
			if res.ok:
				save_progress()
				shop_pot_result = str(res.message)
				shop_popup_frame = 0
			else:
				shop_pot_result = ""
				shop_popup_frame = int(res.get("popup_frame", 2))
			_show_shop(str(res.message))
		"shop_pot_ok":
			shop_pot_result = ""
			_show_shop()
		"shop_popup_ok":
			shop_popup_frame = 0
			_show_shop()
		"shop_action":
			_shop_action(str(value))
		"open_cheat_pad":
			cheat_return_screen = screen
			cheat_frame = 2
			cheat_prompt = ""
			cheat_default_input = ""
			cheat_feedback = ""
			_show_cheat_pad()
		"cheat_next":
			if cheat_frame == 2:
				cheat_frame = 3
				cheat_default_input = ""
				cheat_feedback = ""
				_show_cheat_pad()
			else:
				if cheat_return_screen == "shop":
					_show_shop(cheat_feedback)
				else:
					show_characters()
		"cheat_submit":
			var stage_num := 1 if cheat_frame == 3 else 2
			var res: Dictionary = progression.submit_cheat_code(session.profile, str(value), stage_num)
			cheat_frame = int(res.get("next_frame", cheat_frame))
			cheat_prompt = str(res.get("prompt", ""))
			cheat_default_input = str(res.get("replace_input", res.get("default_input", "")))
			cheat_feedback = str(res.get("message", ""))
			if res.ok:
				save_progress()
			var jump_stage := str(res.get("jump_stage", ""))
			if not jump_stage.is_empty():
				_open_special_stage(jump_stage)
				return
			_show_cheat_pad()
		"cheat_close":
			if cheat_return_screen == "shop":
				_show_shop(cheat_feedback)
			else:
				show_characters()
		"open_full_warehouse":
			full_warehouse_return = str(value) if value is String and not str(value).is_empty() else "characters"
			var sel_crt := clampi(int(str(session.profile.selection.character_id).trim_prefix("crt_")), 0, 3)
			full_warehouse_page = 2 + sel_crt
			full_warehouse_status = ""
			pending_ornament = {}
			_show_full_warehouse()
		"wh_tab":
			full_warehouse_page = clampi(int(value), 2, 8)
			full_warehouse_status = ""
			pending_ornament = {}
			_show_full_warehouse()
		"wh_slot":
			var idx := int(value)
			var cat := Progression.catalog()
			if full_warehouse_page <= 5:
				var fam := "crt_%d" % (full_warehouse_page - 2)
				var items: Array = cat.get("weapons", {}).get(fam, [])
				if idx >= 0 and idx < items.size():
					var res: Dictionary = progression.equip_weapon(session.profile, fam, int(items[idx].slot))
					full_warehouse_status = str(res.message)
					if res.ok:
						save_progress()
						if is_instance_valid(battle):
							battle.refresh_combat_bonuses(true)
					_show_full_warehouse()
			else:
				var orn_kind: String = ["necklaces", "bracelets", "rings"][full_warehouse_page - 6]
				var items: Array = cat.get(orn_kind, [])
				if idx >= 0 and idx < items.size():
					pending_ornament = items[idx].duplicate(true)
					pending_ornament["kind"] = orn_kind
					_show_full_warehouse()
		"wh_choose_char":
			if not pending_ornament.is_empty():
				var res: Dictionary = progression.equip_ornament(session.profile, str(pending_ornament.kind), int(pending_ornament.slot), str(value))
				full_warehouse_status = str(res.message)
				pending_ornament = {}
				if res.ok:
					save_progress()
					if is_instance_valid(battle):
						battle.refresh_combat_bonuses(true)
				_show_full_warehouse()
		"wh_choose_cancel":
			pending_ornament = {}
			_show_full_warehouse()
		"wh_unequip":
			var fam := str(value)
			var res: Dictionary
			if full_warehouse_page <= 5:
				res = progression.unequip_weapon(session.profile, fam)
			else:
				var orn_kind: String = ["necklaces", "bracelets", "rings"][full_warehouse_page - 6]
				res = progression.unequip_ornament(session.profile, orn_kind, fam)
			full_warehouse_status = str(res.message)
			if res.ok:
				save_progress()
				if is_instance_valid(battle):
					battle.refresh_combat_bonuses(true)
			_show_full_warehouse()
		"wh_close":
			pending_ornament = {}
			if full_warehouse_return == "shop":
				_show_shop()
			elif full_warehouse_return == "intermission":
				if not _special_return_stage.is_empty():
					var back_stage := _special_return_stage
					_special_return_stage = ""
					_open_special_stage(back_stage)
				elif database.intermissions.has(intermission_id):
					screen = "intermission"
					ui.show_intermission(database.intermissions[intermission_id], session.run)
				else:
					show_characters()
			elif full_warehouse_return == "battle" and is_instance_valid(battle):
				battle.refresh_combat_bonuses(true)
				screen = "battle"
				ui.show_hud(database.stages[selected_stage], battle)
			else:
				show_characters()
		"open_wardrobe":
			wardrobe_status = ""
			wardrobe_jar_modal = false
			_show_wardrobe()
		"wardrobe_slot":
			var idx := int(value)
			var av_list: Array = Progression.catalog().get("avatars", [])
			if idx >= 0 and idx < av_list.size():
				var av: Dictionary = av_list[idx]
				if str(av.family) == "all":
					wardrobe_jar_modal = true
					_show_wardrobe()
				else:
					var res: Dictionary = progression.equip_avatar(session.profile, str(av.id))
					wardrobe_status = str(res.message)
					if res.ok:
						save_progress()
					_show_wardrobe()
		"wardrobe_jar_choose":
			wardrobe_jar_modal = false
			var res: Dictionary = progression.equip_avatar(session.profile, "av_jarhead", str(value))
			wardrobe_status = str(res.message)
			if res.ok:
				save_progress()
			_show_wardrobe()
		"wardrobe_jar_cancel":
			wardrobe_jar_modal = false
			_show_wardrobe()
		"wardrobe_unequip":
			var res: Dictionary = progression.unequip_avatar(session.profile, str(value))
			wardrobe_status = str(res.message)
			if res.ok:
				save_progress()
			_show_wardrobe()
		"wardrobe_close":
			wardrobe_jar_modal = false
			show_characters()
		"open_quests":
			quest_page = 2
			quest_feedback = ""
			_show_quests()
		"quest_page":
			quest_page = clampi(int(value), 2, 5)
			quest_feedback = ""
			_show_quests()
		"quest_page_flip":
			if quest_page in [2, 3]:
				quest_page = 3 if quest_page == 2 else 2
			else:
				quest_page = 5 if quest_page == 4 else 4
			quest_feedback = ""
			_show_quests()
		"quest_claim":
			var qid := _quest_id_for(quest_page, str(value))
			if not qid.is_empty():
				var res: Dictionary = progression.claim_quest(session.profile, qid)
				quest_feedback = str(res.message)
				if res.ok:
					save_progress()
				_show_quests()
		"quest_return":
			var slot_pos := str(value)
			var kind := ""
			var item_slot := 0
			if quest_page == 4 and slot_pos == "top":
				kind = "necklaces"
				item_slot = 7
			elif quest_page == 4 and slot_pos == "bot":
				kind = "necklaces"
				item_slot = 8
			elif quest_page == 5 and slot_pos == "top":
				kind = "rings"
				item_slot = 7
			if not kind.is_empty():
				var res: Dictionary = progression.return_quest_equip(session.profile, kind, item_slot)
				quest_feedback = str(res.message)
				if res.ok:
					save_progress()
				_show_quests()
		"quest_close":
			show_characters()
		"open_save_dialog":
			save_dialog_frame = 2
			_show_save_dialog()
		"open_load_dialog":
			save_dialog_frame = 5
			_show_save_dialog()
		"save_dialog_confirm":
			if save_dialog_frame == 2:
				save_progress()
				save_dialog_frame = 3
				_show_save_dialog()
			elif save_dialog_frame == 5:
				var loaded: Dictionary = saves.load_profile()
				if loaded.ok:
					session.profile = loaded.profile
					progression.normalize(session.profile)
					audio.set_volume(float(session.profile.settings.volume))
				save_dialog_frame = 4
				_show_save_dialog()
		"save_dialog_cancel":
			show_characters()
		"open_lobby_menu":
			_show_lobby_menu()
		"lobby_toggle_autosave":
			session.profile.settings.auto_save = not bool(session.profile.settings.get("auto_save", false))
			save_progress()
			_show_lobby_menu()
		"lobby_menu_close":
			show_characters()
		"dialogue_next":
			_dialogue_next(false)
		"dialogue_skip":
			_dialogue_next(true)
		"retry_first":
			var target := str(database.intermissions.get(intermission_id, {}).get("retry_stage", "root_2"))
			_flow_cleanup(int(database.intermissions.get(intermission_id, {}).get("source_retry_cleanup_frame", 0)))
			enter_battle(target)
			_start_opening_dialogue()
		"intermission_continue":
			if screen != "intermission":
				return
			var data: Dictionary = database.intermissions[intermission_id]
			var target := str(data.get("next_stage", ""))
			if not database.stages.has(target):
				ui.toast(str(data.get("description", "后续原流程尚未恢复")))
				return
			_flow_cleanup(int(data.get("source_continue_cleanup_frame", 0)))
			enter_battle(target)
			_start_opening_dialogue()
		"intermission_storage":
			if screen != "intermission":
				return
			screen = "intermission_storage"
			storage_page = 2 + int(database.characters[session.profile.selection.character_id].source_crt)
			ring_popup = false
			_refresh_storage()
		"pause":
			pause_battle()
		"resume":
			if screen in ["game_menu", "training_storage"]:
				_close_original_overlay()
			else:
				resume_battle()
		"leave":
			save_progress()
			session.abandon()
			show_characters()
		"retry":
			if action_lab:
				open_action_lab(str(session.profile.selection.character_id), selected_stage)
			else:
				enter_battle(selected_stage)
		"continue":
			if screen == "result" and session.run.get("outcome") == "victory":
				var tower_floor := TowerManager.floor_for_stage_id(selected_stage)
				if tower_floor > 0 and not _tower_next_stage.is_empty():
					var nxt := _tower_next_stage
					_tower_next_stage = ""
					_next_stage(nxt)
				elif database.dialogues.has(selected_stage + "_clear"):
					_start_dialogue(selected_stage + "_clear")
				else:
					_next_stage(_resolve_next_stage_id())
		"volume":
			session.profile.settings.volume = clampf(float(value), 0, 1)
			audio.set_volume(session.profile.settings.volume)
			save_progress()
			_refresh_settings()


func _menu_snapshot() -> Dictionary:
	var cid := str(session.run.get("character_id", session.profile.selection.character_id))
	return {
		"profile": session.profile,
		"settings": session.profile.settings,
		"storage_page": storage_page,
		"ring_popup": ring_popup,
		"character_id": cid,
		"unified_tab": storage_unified_tab,
		"status": storage_status,
	}


func _refresh_storage() -> void:
	ui.show_source_overlay("storage", _menu_snapshot(), selected_stage)


func _refresh_settings() -> void:
	if screen == "game_menu":
		ui.show_source_overlay("menu", _menu_snapshot(), selected_stage, menu_page)
	elif screen == "lobby_menu":
		ui.show_lobby_menu(session.profile)


func _close_original_overlay() -> void:
	if screen not in ["game_menu", "training_storage", "intermission_storage"]:
		return
	ui.close_source_overlay()
	screen = "intermission" if screen == "intermission_storage" else "battle"


func _flow_cleanup(source_frame: int) -> void:
	if source_frame > 0:
		flow_events.append({"source_root_frame": source_frame, "kind": "cleanup", "from": intermission_id})
	_dispose_battle()


func _start_opening_dialogue() -> void:
	var id := str(database.stages[selected_stage].get("open_dialogue", ""))
	if not id.is_empty():
		_start_dialogue(id)


func pause_battle() -> void:
	if screen != "battle":
		return
	battle.set_paused(true)
	screen = "pause"
	ui.show_pause()


func resume_battle() -> void:
	if screen != "pause":
		return
	battle.set_paused(false)
	screen = "battle"
	ui.show_hud(database.stages[selected_stage], battle)
	if action_lab:
		ui.show_lab_hint()


func _on_finished(outcome: String) -> void:
	var tower_floor := TowerManager.floor_for_stage_id(selected_stage)
	if tower_floor > 0:
		if outcome == "defeat":
			var def_res: Dictionary = tower_manager.on_tower_defeat()
			_tower_next_stage = ""
			save_progress()
			show_title()
			ui.toast(str(def_res.get("message", "死亡之塔挑战失败，已返回主界面。")))
			return
		var cid := str(session.run.get("character_id", session.profile.selection.character_id))
		var rem_hp: float = float(battle.player.hp) if is_instance_valid(battle) and is_instance_valid(battle.player) else 1.0
		var rem_mp: float = float(battle.player.mp) if is_instance_valid(battle) and is_instance_valid(battle.player) else 0.0
		var floor_res: Dictionary = tower_manager.record_floor_clear(session.profile, tower_floor, rem_hp, rem_mp, cid)
		session.profile.progress["tower_max_floor"] = int(session.profile.progress.get("tower_highest_floor", tower_floor))
		_tower_next_stage = str(floor_res.get("next_stage", ""))
		save_progress()
	elif outcome == "victory" and not (is_instance_valid(battle) and battle.is_training()):
		var settle_ctx := {
			"character_id": str(session.run.get("character_id", session.profile.selection.character_id)),
			"difficulty": str(session.run.get("difficulty_id", session.profile.selection.difficulty_id)),
		}
		if is_instance_valid(battle) and battle.get("late_coordinator") != null and selected_stage == "root_70":
			settle_ctx["ending_type"] = battle.late_coordinator.resolve_ending_type()
		last_settlement = progression.settle_stage_victory(session.profile, selected_stage, settle_ctx)
		save_progress()
	screen = "result"
	if outcome == "defeat":
		ui.show_source_overlay("failure", _menu_snapshot(), selected_stage)
	else:
		ui.show_result(outcome, session.run, database.stages[selected_stage])


func _start_dialogue(id: String) -> void:
	if not database.dialogues.has(id):
		ui.toast("对话尚未接入：" + id)
		return
	dialogue_id = id
	dialogue_index = 0
	flow_clock.reset()
	if is_instance_valid(battle):
		battle.set_paused(true)
	screen = "dialogue"
	ui.show_dialogue(database.dialogues[id], dialogue_index)


func _dialogue_next(skip := false) -> void:
	if screen != "dialogue":
		return
	dialogue_index += 1
	var dialogue: Dictionary = database.dialogues[dialogue_id]
	if not skip and dialogue_index < dialogue.frames.size():
		ui.show_dialogue(dialogue, dialogue_index)
		return
	if dialogue_id.ends_with("_open"):
		battle.set_paused(false)
		screen = "battle"
		ui.show_hud(database.stages[selected_stage], battle)
	elif dialogue_id == "root_6_clear":
		screen = "transition"
		transition_ticks = int(dialogue.outro.frames)
		flow_clock.reset()
		ui.show_transition(transition_ticks)
	else:
		_next_stage(_resolve_next_stage_id())


func _resolve_next_stage_id() -> String:
	if selected_stage == "root_70":
		return tower_manager.resolve_stage10_branch(session.profile)
	var stage_def: Dictionary = database.stages.get(selected_stage, {})
	return str(stage_def.get("next_stage", ""))


func _next_stage(id: String) -> void:
	var target := id
	# Original SWF hidden-stage cleanup frame aliases
	match target:
		"root_1":
			show_title()
			return
		"root_3":
			target = "root_4"
		"root_23":
			target = "root_24"
		"root_30":
			target = "root_31"
		"root_63":
			target = "root_64"
	if target.is_empty():
		show_title()
		return
	if target == "root_93":
		target = tower_manager.resolve_f93_entry(session.profile)
	if target in SPECIAL_STAGES:
		_open_special_stage(target)
		return
	var key := "intermission_" + target.trim_prefix("root_")
	if database.intermissions.has(key) and target in ["root_7", "root_10"]:
		_dispose_battle()
		intermission_id = key
		screen = "intermission"
		flow_events.append({"source_root_frame": int(database.intermissions[key].get("source_root_frame", 7)), "kind": "intermission"})
		ui.show_intermission(database.intermissions[key], session.run)
		return
	if TowerManager.floor_for_stage_id(target) > 0:
		enter_battle(target)
		_start_opening_dialogue()
		return
	if database.intermissions.has(key):
		_dispose_battle()
		intermission_id = key
		screen = "intermission"
		flow_events.append({"source_root_frame": int(database.intermissions[key].get("source_root_frame", 7)), "kind": "intermission"})
		ui.show_intermission(database.intermissions[key], session.run)
	else:
		show_intro(target)


func _open_special_stage(stage_id: String) -> void:
	var target := stage_id
	if target == "root_93":
		target = tower_manager.resolve_f93_entry(session.profile)
		if target != "root_93":
			enter_battle(target)
			return
	if not database.stage_scenes.has(target):
		show_title()
		return
	_dispose_battle()
	selected_stage = target
	screen = "special_stage"
	ui.visible = false
	var packed: PackedScene = database.stage_scenes[target]
	var inst: Node = packed.instantiate()
	world.add_child(inst)
	active_special_scene = inst
	var stage_def: Dictionary = database.stages.get(target, {})
	var bgm_key := str(stage_def.get("music", ""))
	if not bgm_key.is_empty() and database.assets.audio.music.has(bgm_key):
		audio.play_music(bgm_key)
	var cid := str(session.run.get("character_id", session.profile.selection.character_id))
	var did := str(session.run.get("difficulty_id", session.profile.selection.difficulty_id))
	# 1. Mid-mainline CLEAR screens (root_17, root_20, root_25, root_32)
	if inst is StageClearScreen:
		var clr := inst as StageClearScreen
		var prog: Dictionary = session.profile.progress
		if clr.reward_hp_bonus > 0:
			prog["stage_hp_bonus"] = maxi(int(prog.get("stage_hp_bonus", 0)), clr.reward_hp_bonus)
		if clr.reward_mp_bonus > 0:
			prog["stage_mp_bonus"] = maxi(int(prog.get("stage_mp_bonus", 0)), clr.reward_mp_bonus)
		if clr.reward_speed_bonus > 0.0:
			prog["stage_speed_bonus"] = maxf(float(prog.get("stage_speed_bonus", 0.0)), clr.reward_speed_bonus)
		if clr.asura_weapon_upgrade:
			prog["asura_weapon_choice"] = 1
			prog.companion_modes["sura_mode"] = 1
		if not clr.unlock_companion_id.is_empty():
			prog.companions[clr.unlock_companion_id] = true
			if clr.unlock_companion_id not in prog.companions_unlocked:
				prog.companions_unlocked.append(clr.unlock_companion_id)
		save_progress()
		clr.retry_requested.connect(func(retry_id: String, reset_asura: bool) -> void:
			if reset_asura:
				session.profile.progress["asura_weapon_choice"] = 0
				session.profile.progress.companion_modes["sura_mode"] = 0
			ui.visible = true
			enter_battle(retry_id)
			_start_opening_dialogue()
		)
		clr.continue_requested.connect(func(next_id: String) -> void:
			ui.visible = true
			enter_battle(next_id)
			_start_opening_dialogue()
		)
		clr.warehouse_requested.connect(func() -> void:
			_special_return_stage = target
			_dispose_special_scene()
			ui.visible = true
			_on_intent("open_full_warehouse", "intermission")
		)
	# 2. Late CLEAR screens (root_35, root_38, root_39, root_65)
	elif inst is LateClearScreenController:
		var lclr := inst as LateClearScreenController
		var payload := lclr.get_clear_payload()
		if payload.has("stage7_tuna_speed_bonus"):
			session.profile.progress["stage7_tuna_speed_bonus"] = maxi(int(session.profile.progress.get("stage7_tuna_speed_bonus", 0)), int(payload.stage7_tuna_speed_bonus))
		if payload.has("mage_companion_choice"):
			var mc := clampi(int(payload.mage_companion_choice), 0, 1)
			session.profile.progress["mage_companion_choice"] = mc
			session.profile.progress.companion_modes["mage_mode"] = mc
			session.profile.progress.companions["mage"] = true
			if "mage" not in session.profile.progress.companions_unlocked:
				session.profile.progress.companions_unlocked.append("mage")
		save_progress()
		lclr.continue_requested.connect(func(next_id: String, _p: Dictionary) -> void:
			ui.visible = true
			enter_battle(next_id)
			_start_opening_dialogue()
		)
		lclr.retry_requested.connect(func(retry_id: String) -> void:
			ui.visible = true
			enter_battle(retry_id)
			_start_opening_dialogue()
		)
	# 3. Stage 10 Three Endings (root_71)
	elif inst is Root71EndingController:
		var end71 := inst as Root71EndingController
		var bonuses := progression.combat_bonuses(session.profile, cid)
		var end_profile := {
			"ending_type": int(session.profile.progress.get("ending_type", 1)),
			"difficulty_nan": TowerManager.nan_from_difficulty(did),
			"crt": int(database.characters.get(cid, {}).get("source_crt", 0)),
			"avatar_id": int(bonuses.get("avatar_id", 1)),
			"weapon_id": int(bonuses.get("weapon_id", 0)),
			"necklace_id": int(bonuses.get("necklace_id", 0)),
			"bracelet_id": int(bonuses.get("bracelet_id", 0)),
			"ring_id": int(bonuses.get("ring_id", 0)),
			"difficulty_level": int(session.profile.progress.get("difficulty_level", 2)),
			"tower_unlocked": 2 if progression.is_tower_unlocked(session.profile) else 0,
		}
		end71.configure_ending(end_profile, "clear_settlement")
		end71.ending_finished.connect(func(_settlement: Dictionary) -> void:
			save_progress()
			ui.visible = true
			show_title()
		)
	# 4. Death Tower CLEAR & Conqueror's Pot (root_93)
	elif target == "root_93" and inst.has_method("configure"):
		inst.configure(session.profile, cid, tower_manager.elapsed_msec)
		if inst.has_signal("settled"):
			inst.settled.connect(func(_res: Dictionary) -> void:
				session.profile.progress["tower_highest_floor"] = maxi(int(session.profile.progress.get("tower_highest_floor", 0)), 20)
				session.profile.progress["tower_max_floor"] = int(session.profile.progress.tower_highest_floor)
				progression.refresh_quests(session.profile)
				save_progress()
				ui.visible = true
				show_title()
			)
	# 5. Airship Crash Cutscene (root_95 -> root_96)
	elif target == "root_95" and inst.has_signal("cutscene_finished"):
		inst.cutscene_finished.connect(func(next_id: String) -> void:
			ui.visible = true
			enter_battle(next_id)
			_start_opening_dialogue()
		)
	# 6. True Ending Showcase & Settlement (root_97)
	elif target == "root_97" and inst.has_method("configure"):
		inst.configure(session.profile, cid, did, int(session.profile.progress.get("ending_type", 2)), 1)
		if inst.has_signal("ending_finished"):
			inst.ending_finished.connect(func(_res: Dictionary) -> void:
				progression.normalize(session.profile)
				progression.refresh_quests(session.profile)
				save_progress()
				ui.visible = true
				show_title()
			)


func _process(delta: float) -> void:
	if startup_ok and is_instance_valid(ui):
		var show_fps := bool(session.profile.get("cheats", {}).get("showfps", false))
		ui.update_fps_overlay(show_fps, int(Engine.get_frames_per_second()))
	if startup_ok and bool(session.profile.settings.get("auto_save", false)) and screen != "closing":
		_autosave_ticks += _autosave_clock.consume(delta)
		if _autosave_ticks >= 10:
			_autosave_ticks %= 10
			# Source 3833 saves persistent fields, never the encounter. Avoid an
			# identical disk replacement while keeping its 10-source-tick cadence.
			if JSON.stringify(session.profile) != _last_saved_profile:
				save_progress()
	if screen in ["battle", "pause", "game_menu", "training_storage", "result"] and is_instance_valid(battle):
		ui.update_hud(battle.snapshot(), battle.debug_draw)
		ui.set_world_offset(battle.position)
	elif screen in ["dialogue", "transition"]:
		var ticks := flow_clock.consume(delta)
		if is_instance_valid(battle):
			battle.player.mp = minf(float(battle.player.definition.max_mp), battle.player.mp + 0.05 * ticks)
		if screen == "transition":
			transition_ticks -= ticks
			if transition_ticks <= 0:
				_next_stage("root_7")


func _unhandled_input(event: InputEvent) -> void:
	if screen == "closing" or event.is_echo():
		return
	if event is InputEventKey and event.pressed:
		var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
		# Original Shop SPACE opens Cheat Console (DefineSprite_1634)
		if screen == "shop" and key == KEY_SPACE and shop_popup_frame == 0 and shop_craft_id.is_empty() and shop_pot_result.is_empty():
			_on_intent("open_cheat_pad", null)
			get_viewport().set_input_as_handled()
			return
		# Original Battle/Defeat '0' revives when whosyourdaddy cheat is active
		if screen in ["battle", "result"] and key in [KEY_0, KEY_KP_0] and is_instance_valid(battle):
			if battle.try_god_revive():
				if screen == "result":
					ui.close_source_overlay()
					screen = "battle"
					ui.show_hud(database.stages[selected_stage], battle)
				get_viewport().set_input_as_handled()
				return
		if screen == "result" and session.run.get("outcome") == "defeat":
			if key in [KEY_SPACE, KEY_BACKSPACE]:
				_on_intent("retry" if key == KEY_SPACE else "source_leave", null)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("pause"):
		if screen == "battle":
			pause_battle()
		elif screen == "pause":
			resume_battle()
		elif screen == "intro":
			show_characters()
		elif screen in ["difficulty", "shop", "wardrobe", "quests", "save_dialog", "lobby_menu"]:
			show_characters()
		elif screen == "cheat_pad":
			_on_intent("cheat_close", null)
		elif screen == "full_warehouse":
			_on_intent("wh_close", null)
		elif screen in ["characters", "training_characters", "intermission"]:
			show_title()
		elif screen in ["training_storage", "intermission_storage"]:
			_on_intent("storage_close", null)
		elif screen == "game_menu":
			_close_original_overlay()
		elif screen in ["dialogue", "transition"]:
			show_characters()
		elif screen == "special_stage":
			show_title()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_overlay") and is_instance_valid(battle):
		battle.toggle_debug()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("continue_flow") and screen in ["result", "dialogue", "intro", "intermission", "special_stage"]:
		if screen == "result":
			_on_intent("continue", null)
		elif screen == "dialogue":
			_dialogue_next(true)
		elif screen == "intro":
			_on_intent("enter", null)
		elif screen == "intermission":
			_on_intent("intermission_continue", null)
		elif screen == "special_stage" and is_instance_valid(active_special_scene):
			if active_special_scene is StageClearScreen:
				active_special_scene.continue_requested.emit(active_special_scene.continue_stage)
			elif active_special_scene is LateClearScreenController:
				active_special_scene.trigger_continue()
			elif active_special_scene is Root71EndingController:
				active_special_scene.skip_to_clear_settlement()
			elif active_special_scene.has_method("finish_cutscene"):
				active_special_scene.finish_cutscene()
			elif active_special_scene.has_method("confirm_settlement"):
				active_special_scene.confirm_settlement()
			elif active_special_scene.has_method("_on_next_pressed"):
				active_special_scene._on_next_pressed()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if screen == "closing":
		return
	# OS chords such as Alt+F4 must not also reset the lab while shutdown drains audio.
	if action_lab and event is InputEventKey and event.pressed and not event.echo and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed:
		match event.keycode:
			KEY_F1:
				open_action_lab("crt_0")
			KEY_F2:
				open_action_lab("crt_1")
			KEY_F4:
				open_action_lab(str(session.profile.selection.character_id))
			KEY_F5:
				if is_instance_valid(battle):
					battle.manual_clock = not battle.manual_clock
					battle.clock.reset()
			KEY_F6:
				if is_instance_valid(battle) and battle.manual_clock:
					battle.advance_real_time(0.04)
					battle.step(battle.take_commands())
			KEY_F7:
				var ids := ["root_2", "root_4", "root_6"]
				open_action_lab(str(session.profile.selection.character_id), ids[(ids.find(lab_stage) + 1) % ids.size()])
			KEY_F8:
				if is_instance_valid(battle):
					var path := "user://action_lab/trace_%d_%d.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
					var code: Error = battle.export_trace(path)
					ui.toast("轨迹已导出：" + path.get_file() if code == OK else "导出失败：%d" % code)
			KEY_F9:
				var ids := ["expert", "master", "king"]
				session.select_difficulty(ids[(ids.find(str(session.profile.selection.difficulty_id)) + 1) % ids.size()])
				open_action_lab(str(session.profile.selection.character_id))
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if "--trace-input" in OS.get_cmdline_user_args() and event is InputEventKey:
		print("INPUT ", event.as_text(), " key=", event.keycode, " physical=", event.physical_keycode, " pressed=", event.pressed, " echo=", event.echo)


func _audio_error(message: String) -> void:
	if is_instance_valid(ui):
		ui.toast(message)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "battle" and not test_mode:
		pause_battle()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen in ["game_menu", "training_storage"] and not test_mode and is_instance_valid(battle) and not battle.paused:
		_focus_paused_overlay = true
		battle.set_paused(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _focus_paused_overlay:
		_focus_paused_overlay = false
		if is_instance_valid(battle) and screen in ["game_menu", "training_storage", "battle"]:
			battle.set_paused(false)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and screen != "closing":
		_shutdown()


func _shutdown() -> void:
	screen = "closing"
	_export_native_trace()
	if is_instance_valid(battle):
		battle.set_paused(true)
	if startup_ok:
		save_progress()
	if is_instance_valid(audio):
		await audio.stop_and_drain()
	get_tree().quit()


func _exit_tree() -> void:
	if is_instance_valid(audio):
		audio.stop_all()
