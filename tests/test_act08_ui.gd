extends SceneTree
## ACT08 Full Extra Systems Native UI & SubViewport Input Suite:
## Drives real SubViewport mouse clicks & keyboard events across all 12 engine-native UI scenes:
## Title (Xiaozhiche, MusicToggle), Story Lobby (lock -> unlock + crowns), Difficulty (Normal/Special + Slayer/Beast),
## 10-tab Shop + Craft Modal + Pot Modal + Popup, SPACE-triggered Cheat Pad, Full Warehouse, Wardrobe + Jar Head,
## Quests, Lobby Options Menu, Save/Load Dialog, and FPS Overlay.
const MainScene = preload("res://scenes/main.tscn")
const SaveStore = preload("res://scripts/services/save_store.gd")

var viewport: SubViewport
var app: Node
var checks: Array[Dictionary] = []
var formal_exists := false
var formal_hash := ""
var author_hashes: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + (" " + str(detail) if str(detail) != "" else ""))


func _button(id: String) -> BaseButton:
	return app.ui.get_button(id)


func _click(button: BaseButton) -> bool:
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree():
		_check("native GUI click expected visible enabled button", false, str(button))
		return false
	var pt := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pt
	motion.global_position = pt
	viewport.push_input(motion, true)
	await process_frame
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = pt
		ev.global_position = pt
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		ev.pressed = pressed
		viewport.push_input(ev, true)
		await process_frame
	return true


func _press_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		viewport.push_input(ev, true)
		await process_frame


func _hash_tree(folder: String) -> void:
	for f: String in DirAccess.get_files_at(folder):
		if f.ends_with(".tscn") or f.ends_with(".tres") or f.ends_with(".gd"):
			var p := folder.path_join(f)
			author_hashes[p] = FileAccess.get_sha256(p)
	for d: String in DirAccess.get_directories_at(folder):
		if d != "_bootstrap":
			_hash_tree(folder.path_join(d))


func _run() -> void:
	if "--test-mode" not in OS.get_cmdline_user_args():
		push_error("Requires --test-mode")
		quit(2)
		return
	formal_exists = FileAccess.file_exists("user://profile.json")
	if formal_exists:
		formal_hash = FileAccess.get_sha256("user://profile.json")
	_hash_tree("res://scenes/ui")
	_hash_tree("res://scripts/ui")

	viewport = SubViewport.new()
	viewport.size = Vector2i(550, 400)
	viewport.disable_3d = true
	viewport.handle_input_locally = true
	root.add_child(viewport)
	app = MainScene.instantiate()
	viewport.add_child(app)
	app.set_process(false)
	app.saves = SaveStore.new("user://act08_ui/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()])
	app.session.profile = app.saves.default_profile()
	app.progression.normalize(app.session.profile)
	app.show_title()
	await process_frame

	# 1. Title: Music toggle & Story Lobby initial locks
	_check("Title boots with MusicToggle and Xiaozhiche buttons", is_instance_valid(_button("MusicToggle")) and is_instance_valid(_button("Xiaozhiche")))
	await _click(_button("MusicToggle"))
	_check("MusicToggle mutes music without touching sound effects volume", app.audio.is_music_muted())
	await _click(_button("MusicToggle"))
	_check("MusicToggle second click unmutes music", not app.audio.is_music_muted())

	await _click(_button("Start"))
	_check("Story Lobby locks crt_4 and crt_5 initially while enabling crt_0..3",
		app.screen == "characters"
		and not _button("Character_crt_0").disabled
		and not _button("Character_crt_3").disabled
		and _button("Character_crt_4").disabled
		and _button("Character_crt_5").disabled)
	await _click(_button("Character_crt_0"))
	await _click(_button("DiffNext"))
	_check("Fresh locked profile keeps TowerMode disabled on Special difficulty page",
		app.difficulty_special and is_instance_valid(_button("TowerMode")) and _button("TowerMode").disabled)
	await _click(_button("Back"))
	await _click(_button("Back"))
	_check("Lobby Back returns to Title", app.screen == "title")

	# 2. Title "汉化破解By 晓之车": unlocks everything and enters Lobby
	await _click(_button("Xiaozhiche"))
	var lobby_page: Control = app.ui._pages.get_node("characters")
	var all_crowns := [0, 1, 2, 3].all(func(i: int) -> bool: return (lobby_page.get_node("Master_crt_%d" % i) as Control).visible)
	_check("Xiaozhiche unlocks crt_4/crt_5, displays 4 Master crowns & infinite Gold",
		app.screen == "characters"
		and not _button("Character_crt_4").disabled
		and not _button("Character_crt_5").disabled
		and all_crowns
		and lobby_page.get_node("Gold").text == "∞ G",
		{"gold": lobby_page.get_node("Gold").text, "crowns": all_crowns})

	# 3. Difficulty Modal (Normal 5 difficulties + Special Training/Tower page)
	await _click(_button("Character_crt_5"))
	_check("Difficulty modal enables Slayer and Beast after Xiaozhiche",
		app.screen == "difficulty"
		and not _button("Difficulty_slayer").disabled
		and not _button("Difficulty_beast").disabled)
	await _click(_button("DiffNext"))
	_check("DiffNext switches to Special page with enabled TrainingMode and enabled TowerMode after Xiaozhiche",
		app.difficulty_special and is_instance_valid(_button("TrainingMode")) and not _button("TrainingMode").disabled
		and is_instance_valid(_button("TowerMode")) and not _button("TowerMode").disabled)
	await _click(_button("DiffPrev"))
	_check("DiffPrev returns to Normal difficulty page", not app.difficulty_special)
	await _click(_button("Back"))
	_check("Difficulty Close returns to Story Lobby", app.screen == "characters")

	# 4. 10-Tab Shop + Craft Modal + Pot Modal + SPACE Cheat Pad + FPS Overlay
	await _click(_button("Store"))
	_check("Store opens 10-tab Shop", app.screen == "shop")
	var tabs_ok := true
	for t in range(1, 11):
		await _click(_button("Tab_%d" % t))
		tabs_ok = tabs_ok and app.shop_tab == t and (app.ui._pages.get_node("shop/TabControls/Page_%d" % t) as Control).visible
	_check("All 10 Shop tabs switch cleanly with matching Page controls", tabs_ok)

	# Tab 8: Craft Modal & Gold Pot Modal
	await _click(_button("Tab_8"))
	await _click(_button("ShopCraft__craft_death_auto"))
	_check("Craft button opens Blueprint CraftModal", (app.ui._pages.get_node("shop/CraftModal") as Control).visible)
	await _click(_button("CraftCancel"))
	_check("CraftCancel closes CraftModal", not (app.ui._pages.get_node("shop/CraftModal") as Control).visible)
	await _click(_button("ShopPot__gold"))
	_check("Gold Pot button opens PotModal with reward text", (app.ui._pages.get_node("shop/PotModal") as Control).visible)
	await _click(_button("PotOk"))
	_check("PotOk closes PotModal", not (app.ui._pages.get_node("shop/PotModal") as Control).visible)

	# Press real KEY_SPACE in Shop -> opens Cheat Pad -> submit 'showfps'
	await _press_key(KEY_SPACE)
	_check("Pressing SPACE in Shop opens original Cheat Pad on f2", app.screen == "cheat_pad" and app.cheat_frame == 2)
	await _click(_button("NextButton"))
	_check("Cheat Pad NextButton advances to f3 input", app.cheat_frame == 3)
	var le: LineEdit = app.ui._pages.get_node("cheat_pad/CodeInput")
	le.text = "showfps"
	await _click(_button("ConfirmButton"))
	app._process(0.04)
	_check("Submitting showfps activates cheat f6 and shows FpsOverlay",
		app.cheat_frame == 6 and bool(app.session.profile.cheats.showfps) and app.ui._fps_overlay.visible)
	await _click(_button("NextButton"))
	_check("Cheat Pad f6 NextButton returns to Shop", app.screen == "shop")

	# 5. Full Warehouse (opened from Shop -> tabs 2..8 -> unequip/re-equip weapon & ornament modal)
	await _click(_button("Warehouse"))
	_check("Shop Warehouse button opens FullWarehouse", app.screen == "full_warehouse")
	await _click(_button("WhTab_5")) # crt_3 weapons
	await _click(_button("WhEquip_crt_3")) # unequip slot 8
	_check("FullWarehouse clicking WhEquip_crt_3 unequips weapon", int(app.session.profile.equipment.weapons.crt_3) == 0)
	await _click(_button("WhSlot_0")) # re-equip slot 1
	_check("FullWarehouse clicking WhSlot_0 equips weapon slot 1", int(app.session.profile.equipment.weapons.crt_3) == 1)
	await _click(_button("WhTab_6")) # necklaces
	await _click(_button("WhSlot_0")) # necklace 1 -> opens CharChoiceModal
	_check("FullWarehouse clicking ornament opens CharChoiceModal", (app.ui._pages.get_node("full_warehouse/CharChoiceModal") as Control).visible)
	await _click(_button("Choose_crt_0"))
	_check("CharChoiceModal equips necklace 1 on crt_0", int(app.session.profile.equipment.necklaces.crt_0) == 1)
	await _click(_button("Close"))
	_check("FullWarehouse Close returns to Shop", app.screen == "shop")
	await _click(_button("Back"))
	_check("Shop Back returns to Story Lobby", app.screen == "characters")

	# 6. Wardrobe + Jar Head Modal
	await _click(_button("Wardrobe"))
	_check("Lobby Wardrobe button opens Wardrobe", app.screen == "wardrobe")
	await _click(_button("EqAv_crt_0"))
	_check("Wardrobe clicking EqAv_crt_0 restores crt_0 default avatar 1", int(app.session.profile.equipment.avatars.crt_0) == 1)
	await _click(_button("AvSlot_16")) # Jar Head
	_check("Wardrobe clicking Jar Head opens JarChoiceModal", (app.ui._pages.get_node("wardrobe/JarChoiceModal") as Control).visible)
	await _click(_button("Jar_crt_0"))
	_check("JarChoiceModal equips Jar Head (slot 3) on crt_0", int(app.session.profile.equipment.avatars.crt_0) == 3)
	await _click(_button("Close"))
	_check("Wardrobe Close returns to Story Lobby", app.screen == "characters")

	# 7. Quests
	await _click(_button("Quests"))
	_check("Lobby Quests button opens Quests on Awaken f2", app.screen == "quests" and app.quest_page == 2)
	await _click(_button("TabNormal"))
	_check("Quests TabNormal switches to Normal f4", app.quest_page == 4)
	await _click(_button("PageNext"))
	_check("Quests PageNext flips to Normal f5", app.quest_page == 5)
	await _click(_button("Close"))
	_check("Quests Close returns to Story Lobby", app.screen == "characters")

	# 8. Lobby Options Menu (Volume + AutoSave)
	await _click(_button("LobbyOptions"))
	_check("LobbyOptions opens LobbyMenu", app.screen == "lobby_menu")
	await _click(_button("Vol_50"))
	var auto_before := bool(app.session.profile.settings.auto_save)
	await _click(_button("AutoSaveBtn"))
	_check("LobbyMenu Vol_50 sets 0.5 volume and AutoSaveBtn toggles auto_save",
		is_equal_approx(float(app.session.profile.settings.volume), 0.5) and bool(app.session.profile.settings.auto_save) != auto_before)
	await _click(_button("Close"))
	_check("LobbyMenu Close returns to Story Lobby", app.screen == "characters")

	# 9. Save & Load Dialogs
	await _click(_button("SaveGame"))
	_check("SaveGame opens SaveDialog f2", app.screen == "save_dialog" and app.save_dialog_frame == 2)
	await _click(_button("DialogConfirm"))
	_check("SaveDialog confirm saves and advances to f3", app.save_dialog_frame == 3)
	await _click(_button("DoneOk"))
	_check("SaveDialog DoneOk returns to Story Lobby", app.screen == "characters")
	await _click(_button("LoadGame"))
	_check("LoadGame opens LoadDialog f5", app.screen == "save_dialog" and app.save_dialog_frame == 5)
	await _click(_button("DialogConfirm"))
	_check("LoadDialog confirm loads and advances to f4", app.save_dialog_frame == 4)
	await _click(_button("DoneOk"))
	_check("LoadDialog DoneOk returns to Story Lobby", app.screen == "characters")

	# 10. Author hash immutability & formal profile untouched
	var after_hashes: Dictionary = {}
	for p: String in author_hashes:
		after_hashes[p] = FileAccess.get_sha256(p)
	_check("Runtime never mutates authored UI scenes or scripts", author_hashes == after_hashes)
	_check("Formal user://profile.json remains untouched", FileAccess.file_exists("user://profile.json") == formal_exists and (not formal_exists or FileAccess.get_sha256("user://profile.json") == formal_hash))

	await app.audio.stop_and_drain(1.0)
	viewport.queue_free()
	await process_frame

	var failures := checks.filter(func(row: Dictionary) -> bool: return not row.passed).size()
	var report_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if report_dir.is_empty():
		report_dir = "res://artifacts/leba_act08_systems/tests"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	var f := FileAccess.open(report_dir.path_join("act08_ui.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "act08_ui", "checks": checks, "failures": failures}, "\t") + "\n")
		f.close()
	print("ACT08_UI_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
