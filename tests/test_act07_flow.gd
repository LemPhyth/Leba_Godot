extends SceneTree
## ACT07 Training Mode end-to-end flow for CRT5 + HUD6 + Warehouse7 + future-character extensibility check.
const MainScene = preload("res://scenes/main.tscn")
const Save = preload("res://scripts/services/save_store.gd")
const ControllerBase = preload("res://scripts/combat/character_controller.gd")
const CombatantScript = preload("res://scripts/combat/combatant.gd")
const SourceSpriteScript = preload("res://scripts/combat/source_sprite.gd")

var app: Node
var viewport: SubViewport
var checks: Array[Dictionary] = []
var formal_exists := false
var formal_hash := ""
var author_hashes: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func _button(id: String) -> BaseButton:
	return app.ui.get_button(id)


func _click(button: BaseButton) -> bool:
	if not is_instance_valid(button) or button.disabled:
		_check("native GUI requested enabled button", false, str(button))
		return false
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	viewport.push_input(motion, true)
	await process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		viewport.push_input(event, true)
		await process_frame
	return true


func _manual_battle() -> Node2D:
	var battle: Node2D = app.battle
	battle.set_physics_process(false)
	battle.manual_clock = true
	return battle


func _tick(battle: Node2D, code: Key = KEY_NONE) -> void:
	if code != KEY_NONE:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = true
		# Route through viewport so Main._unhandled_input and Battle._unhandled_input both see it!
		viewport.push_input(ev, true)
	var cmds: Dictionary = battle.take_commands()
	battle.advance_real_time(0.04)
	battle.step(cmds)
	if code != KEY_NONE:
		var ev_up := InputEventKey.new()
		ev_up.keycode = code
		ev_up.physical_keycode = code
		ev_up.pressed = false
		viewport.push_input(ev_up, true)
	app._process(0.04)


func _author_snapshot(folder: String) -> void:
	for filename: String in DirAccess.get_files_at(folder):
		if filename.ends_with(".tres") or filename.ends_with(".tscn"):
			var p := folder.path_join(filename)
			author_hashes[p] = FileAccess.get_sha256(p)
	for child: String in DirAccess.get_directories_at(folder):
		_author_snapshot(folder.path_join(child))


func _run() -> void:
	if "--test-mode" not in OS.get_cmdline_user_args():
		push_error("Requires isolated --test-mode")
		quit(2)
		return
	formal_exists = FileAccess.file_exists("user://profile.json")
	if formal_exists:
		formal_hash = FileAccess.get_sha256("user://profile.json")
	_author_snapshot("res://content")
	_author_snapshot("res://scenes")

	viewport = SubViewport.new()
	viewport.size = Vector2i(550, 400)
	viewport.disable_3d = true
	root.add_child(viewport)
	app = MainScene.instantiate()
	viewport.add_child(app)
	app.set_process(false)
	app.saves = Save.new("user://act07_flow/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()])
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.show_title()
	await process_frame

	_check("Main starts with all 6 characters enabled", app.startup_ok and [0, 1, 2, 3, 4, 5].all(func(i: int) -> bool: return bool(app.database.characters["crt_%d" % i].enabled)))

	# 1. Select Training -> verify all 6 characters selectable -> enter CRT5 Training Mode
	if await _click(_button("Training")):
		var all_six := [0, 1, 2, 3, 4, 5].all(func(i: int) -> bool:
			var btn := _button("Character_crt_%d" % i)
			return is_instance_valid(btn) and not btn.disabled
		)
		_check("Training menu enables all 6 original characters crt_0..crt_5", all_six)
		if await _click(_button("Character_crt_5")):
			var battle := _manual_battle()
			_check("CRT5 enters Training Mode at source 130 HP / 130 MP", app.screen == "battle" and battle.is_training() and int(battle.player.definition.source_crt) == 5 and is_equal_approx(battle.player.hp, 130.0) and is_equal_approx(battle.player.mp, 130.0))

			# 2. HUD page 6 (Characters/CRT5) with Cooldown_space & Cooldown_y
			app._process(0.0)
			var hud: Node2D = app.ui.source_hud
			var page5 := hud.get_node_or_null("Characters/CRT5")
			_check("HUD switches to Characters/CRT5 with 13 cooldown polygons including space & y", is_instance_valid(page5) and page5.visible and hud.skill_masks.has("space") and hud.skill_masks.has("y") and hud.skill_masks.size() == 13, hud.skill_masks.keys())

			# 3. Verify real KEY_SPACE through SubViewport triggers skill_space (NOT swallowed by Main.continue_flow!)
			for _i in range(157):
				_tick(battle)
			_check("SPACE slot reaches ready frame 155", battle.controller.space_slot_frame == 155 and bool(battle.snapshot().skill_slots.space.ready))
			_tick(battle, KEY_SPACE)
			_check("real KEY_SPACE input triggers skill_space in battle", battle.player.state == "skill_space" and not battle.controller.space_slot_playing, {"state": battle.player.state, "crt5": battle.snapshot().crt5})
			for _i in range(60):
				_tick(battle)

			# 4. Training Restore resets HP/MP to 200 and re-enables SPACE & Y slots
			if await _click(_button("TrainingRestore")):
				_check("TrainingRestore sets 200 HP/MP and rebuilds bar 7", is_equal_approx(battle.player.hp, 200.0) and is_equal_approx(battle.player.mp, 200.0) and battle.skill_bar_frame == 7)
				for _i in range(3):
					_tick(battle)
				_check("Restore re-enables space_slot_playing and y_slot_playing", battle.controller.space_slot_playing and battle.controller.y_slot_playing)

			# 5. Warehouse page 7 <-> Rings page 8 + shared CRT3 ring HP+10 bonus
			app.session.profile.inventory.haring = 1
			app.session.profile.equipment.rings.crt_5 = 1 # legacy slot should not stack
			if await _click(_button("TrainingStorage")):
				var menu: Control = app.ui.source_menu
				var page7 := menu.get_node_or_null("Pages/warehouse_7")
				_check("CRT5 opens real warehouse_7 page", app.screen == "training_storage" and app.storage_page == 7 and is_instance_valid(page7) and page7.is_visible_in_tree() and menu.errors.is_empty(), menu.errors)
				if await _click(menu.buttons.get("warehouse_crt5_rings")):
					_check("warehouse_crt5_rings opens rings page 8", app.storage_page == 8 and menu.current_page == 8)
					if await _click(menu.buttons.get("ring_owned")):
						if await _click(menu.buttons.get("ring_equip_crt3")):
							_check("equipping CRT3 ring grants +10 HP bonus to CRT5 without stacking legacy crt_5", is_equal_approx(app.progression.max_hp_bonus(app.session.profile, "crt_5"), 10.0))
					if await _click(menu.buttons.get("warehouse_weapons")):
						_check("warehouse_weapons returns to CRT5 page 7", app.storage_page == 7 and page7.is_visible_in_tree())
					await _click(menu.buttons.get("warehouse_close"))

			# 6. Retry confirms shared ring grants 140 HP on CRT5
			battle.deal_damage(battle.player, battle.player, battle.player.hp, "failure lifecycle fixture", false)
			for _i in range(35):
				if app.screen == "result":
					break
				_tick(battle)
			if app.screen == "result" and await _click(app.ui.source_menu.buttons.get("failure_retry")):
				var retry := _manual_battle()
				_check("CRT5 retry applies shared ring +10 HP (140 HP / 130 MP)", is_equal_approx(retry.player.hp, 140.0) and is_equal_approx(retry.player.mp, 130.0), retry.snapshot())

	# 7. Future-character extensibility check: add synthetic 7th character (crt_6) without editing battle.gd
	app._dispose_battle()
	var custom_root := Node2D.new()
	custom_root.name = "Actor"
	custom_root.set_script(CombatantScript)
	var c_off := Node2D.new()
	c_off.name = "AuthorOffset"
	custom_root.add_child(c_off)
	c_off.owner = custom_root
	var c_vis := Node2D.new()
	c_vis.name = "Visual"
	c_vis.set_script(SourceSpriteScript)
	c_off.add_child(c_vis)
	c_vis.owner = custom_root
	var c_ctrl := ControllerBase.new()
	c_ctrl.name = "Controller"
	c_ctrl.body_geometry_key = "act07_crt5_body"
	custom_root.add_child(c_ctrl)
	c_ctrl.owner = custom_root
	var custom_scene := PackedScene.new()
	custom_scene.pack(custom_root)
	custom_root.free()

	var custom_def: Dictionary = app.database.characters.crt_5.duplicate(true)
	custom_def.title = "扩展测试角色 6"
	custom_def.source_crt = 6
	custom_def.actor_scene = custom_scene
	app.database.characters["crt_6"] = custom_def
	app._start_training("crt_6")
	var custom_battle := _manual_battle()
	app._process(0.0)
	_check("extensible CharacterController interface runs a 7th character (source_crt=6) with HUD fallback without editing battle.gd", is_instance_valid(custom_battle) and custom_battle.controller != null and int(custom_battle.player.definition.source_crt) == 6 and is_instance_valid(app.ui.source_hud) and app.ui.source_hud.visible)
	custom_battle.step({"right": true, "axis": 1.0})
	_check("synthetic 7th character moves and updates cleanly", custom_battle.player.state == "move" and custom_battle.player.hurt_rect().has_area())
	app.database.characters.erase("crt_6")

	_check("formal profile bytes unchanged", FileAccess.file_exists("user://profile.json") == formal_exists and (not formal_exists or FileAccess.get_sha256("user://profile.json") == formal_hash))
	var author_ok := true
	for p: String in author_hashes:
		author_ok = author_ok and FileAccess.get_sha256(p) == author_hashes[p]
	_check("runtime preserves all content and scene author bytes", author_ok)

	app._dispose_battle()
	var drained: bool = await app.audio.stop_and_drain(1.0)
	_check("audio references drain cleanly", drained)
	viewport.queue_free()
	await process_frame

	var failures: int = checks.filter(func(r: Dictionary) -> bool: return not r.passed).size()
	var out_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if out_dir.is_empty():
		out_dir = "res://artifacts/leba_act07_crt5/flow"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir.path_join("act07_flow.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "ACT07 CRT5 Training flow and extensibility", "checks": checks, "failures": failures}, "\t") + "\n")
		f.close()
	print("ACT07_FLOW_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
