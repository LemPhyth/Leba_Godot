extends CanvasLayer
## Permanent native pages display caller-owned values and emit intentions.
signal intent(action: String, value: Variant)

const HUD_SCENE = preload("res://scenes/ui/source_hud.tscn")
const Progression = preload("res://scripts/core/progression.gd")
const ACT08_DIR := "res://assets/ui/act08/"
const SRC_UI_DIR := "res://assets/ui/"
const UI_SFX_PATHS := {
	"ui_craft_hammer": "res://assets/audio/ui_extra/ui_3063.mp3",
	"ui_result_fanfare": "res://assets/audio/ui_extra/ui_3277.mp3",
	"ui_pot_reveal": "res://assets/audio/ui_extra/ui_3282.mp3",
}
const UI_SFX_SOUND_INFO := {
	"ui_craft_hammer": {
		"hasInPoint": false,
		"hasOutPoint": false,
		"hasLoops": false,
		"hasEnvelope": false,
		"syncNoMultiple": false,
		"syncStop": false,
	},
	"ui_result_fanfare": {
		"hasInPoint": false,
		"hasOutPoint": true,
		"outPoint": 79488,
		"hasLoops": false,
		"hasEnvelope": true,
		"envelopeRecords": [
			{"pos44": 0, "leftLevel": 17122, "rightLevel": 17417},
		],
	},
	"ui_pot_reveal": {
		"hasInPoint": false,
		"hasOutPoint": true,
		"outPoint": 79488,
		"hasLoops": false,
		"hasEnvelope": true,
		"envelopeRecords": [
			{"pos44": 0, "leftLevel": 17076, "rightLevel": 17384},
		],
	},
}

var _progression := Progression.new()
var source_hud: Node2D
var source_menu: Control
var root: Control
var catalog: Dictionary
var theme_resource: Theme
var _pages: Control
var _active: Control
var _offset: Control
var _fps_overlay: Control
var _battle: Node2D
var _debug: Label
var _toast: Label
var _lab_hint: Label
var _toast_time := 0.0
var _lab_enabled := false
var _tex_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}
var _audio_director: Node
var last_ui_sfx_played := ""
var ui_sfx_history: Array[String] = []
var _last_pot_result_seen := ""
var _last_shop_msg_seen := ""
var _last_quest_feedback_seen := ""


func configure(assets: Dictionary) -> void:
	catalog = assets
	root = get_node_or_null("UI")
	if root == null:
		push_error("GameUI requires scenes/ui/game_ui.tscn; script-only construction has no author pages.")
		return
	_offset = root.get_node("RuntimeTransitionOffset")
	_pages = _offset.get_node("Pages")
	_fps_overlay = _offset.get_node_or_null("FpsOverlay")
	theme_resource = root.theme
	source_menu = _offset.get_node("SourceMenu")
	if not source_menu.intent.is_connected(_forward):
		source_menu.intent.connect(_forward)
	for page: Control in _pages.get_children():
		_bind(page, page.name)
	clear()


func set_audio_director(audio: Node) -> void:
	_audio_director = audio


func _resolve_audio_director() -> Node:
	if is_instance_valid(_audio_director):
		return _audio_director
	var parent_node := get_parent()
	if parent_node != null:
		var candidate: Variant = parent_node.get("audio")
		if candidate is Node and is_instance_valid(candidate):
			return candidate as Node
	return null


func _load_ui_sfx(alias: String) -> AudioStream:
	if _sfx_cache.has(alias):
		return _sfx_cache[alias] as AudioStream
	var path: String = str(catalog.get("audio", {}).get("sfx", {}).get(alias, UI_SFX_PATHS.get(alias, "")))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream != null:
		_sfx_cache[alias] = stream
	return stream


func play_ui_sfx(alias: String, sound_info_override: Dictionary = {}) -> bool:
	var stream := _load_ui_sfx(alias)
	if stream == null:
		return false
	var info: Dictionary = sound_info_override if not sound_info_override.is_empty() else UI_SFX_SOUND_INFO.get(alias, {})
	last_ui_sfx_played = alias
	ui_sfx_history.append(alias)
	var audio := _resolve_audio_director()
	if audio != null:
		if audio.has_method("play_stream_with_sound_info"):
			audio.call("play_stream_with_sound_info", stream, info, alias)
		elif audio.has_method("play_stream"):
			audio.call("play_stream", stream)
	return true


func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex := load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


func _act08_tex(name: String) -> Texture2D:
	return _load_tex(ACT08_DIR + name + ".png")


func _style_tex(tex: Texture2D, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = tint
	return sb


func _apply_art_button_style(btn: Button, prefix: String) -> void:
	if btn == null:
		return
	var up := _act08_tex(prefix + "_up")
	var over := _act08_tex(prefix + "_over")
	var down := _act08_tex(prefix + "_down")
	if up != null:
		btn.add_theme_stylebox_override("normal", _style_tex(up))
		btn.add_theme_stylebox_override("disabled", _style_tex(up, Color(0.85, 0.85, 0.85, 1.0)))
	if over != null:
		btn.add_theme_stylebox_override("hover", _style_tex(over))
	elif up != null:
		btn.add_theme_stylebox_override("hover", _style_tex(up, Color(1.12, 1.12, 1.12, 1.0)))
	if down != null:
		btn.add_theme_stylebox_override("pressed", _style_tex(down))
	elif up != null:
		btn.add_theme_stylebox_override("pressed", _style_tex(up, Color(0.85, 0.85, 0.85, 1.0)))


func _apply_single_tex_button(btn: Button, tex: Texture2D) -> void:
	if btn == null or tex == null:
		return
	btn.add_theme_stylebox_override("normal", _style_tex(tex))
	btn.add_theme_stylebox_override("hover", _style_tex(tex, Color(1.12, 1.12, 1.12, 1.0)))
	btn.add_theme_stylebox_override("pressed", _style_tex(tex, Color(0.85, 0.85, 0.85, 1.0)))


func _forward(action: String, value: Variant) -> void:
	intent.emit(action, value)


func _bind(node: Node, page: String) -> void:
	if node is BaseButton:
		var id := str(node.name)
		var handler := _pressed.bind(page, id)
		if not node.pressed.is_connected(handler):
			node.pressed.connect(handler)
		if page == "shop" and id.begins_with("AvHover__"):
			var frame_idx := int(id.trim_prefix("AvHover__"))
			var enter_cb := _on_avatar_hover.bind(frame_idx, true)
			var exit_cb := _on_avatar_hover.bind(frame_idx, false)
			if not node.mouse_entered.is_connected(enter_cb):
				node.mouse_entered.connect(enter_cb)
			if not node.mouse_exited.is_connected(exit_cb):
				node.mouse_exited.connect(exit_cb)
	if node is HSlider:
		var handler := _volume_changed
		if not node.value_changed.is_connected(handler):
			node.value_changed.connect(handler)
	if node is LineEdit and page == "cheat_pad" and node.name == "CodeInput":
		var submit_cb := _on_cheat_text_submitted
		if not node.text_submitted.is_connected(submit_cb):
			node.text_submitted.connect(submit_cb)
	for child: Node in node.get_children():
		_bind(child, page)


func _volume_changed(value: float) -> void:
	intent.emit("volume", value)


func _on_cheat_text_submitted(submitted_text: String) -> void:
	intent.emit("cheat_submit", submitted_text)


func _on_avatar_hover(preview_frame: int, entered: bool) -> void:
	var shop_page := _pages.get_node_or_null("shop")
	if shop_page == null or not shop_page.visible:
		return
	var preview := shop_page.get_node_or_null("TabControls/Page_9/AvatarPreview") as TextureRect
	if preview == null:
		return
	if entered:
		var tex := _act08_tex("act08_avatar_preview_%d" % preview_frame)
		if tex != null:
			preview.texture = tex
			preview.size = tex.get_size()
			preview.visible = true
	else:
		preview.visible = false


func _pressed(page: String, id: String) -> void:
	var button := _pages.get_node(page).find_child(id, true, false) as BaseButton
	if button == null or button.disabled:
		return
	if id.begins_with("Character_"):
		intent.emit("select_training_character" if page == "training_characters" else "select_character", id.trim_prefix("Character_"))
		return
	if id.begins_with("Difficulty_"):
		intent.emit("select_difficulty", id.trim_prefix("Difficulty_"))
		return
	if id.begins_with("Mode_"):
		intent.emit("select_mode", id.trim_prefix("Mode_"))
		return
	if page == "intermission":
		intent.emit({"Continue": "intermission_continue", "Inventory": "intermission_storage", "Retry": "retry_first", "Menu": "title"}[id], null)
		return
	if page == "title":
		match id:
			"Xiaozhiche":
				intent.emit("xiaozhiche", null)
				return
			"MusicToggle":
				intent.emit("toggle_music", null)
				return
			"Author1":
				intent.emit("author_link", "qudwns518")
				return
			"Author2":
				intent.emit("author_link", "mister1315")
				return
	if page == "characters":
		match id:
			"SaveGame":
				intent.emit("open_save_dialog", null)
				return
			"LoadGame":
				intent.emit("open_load_dialog", null)
				return
			"Warehouse":
				intent.emit("open_full_warehouse", "characters")
				return
			"Wardrobe":
				intent.emit("open_wardrobe", null)
				return
			"Quests":
				intent.emit("open_quests", null)
				return
			"LobbyOptions":
				intent.emit("open_lobby_menu", null)
				return
	if page == "difficulty":
		match id:
			"DiffNext":
				intent.emit("difficulty_page", true)
				return
			"DiffPrev":
				intent.emit("difficulty_page", false)
				return
			"TrainingMode":
				intent.emit("difficulty_training", null)
				return
			"TowerMode":
				intent.emit("select_difficulty", "tower")
				intent.emit("start_tower", true)
				return
	if page == "shop":
		if id in ["Buy", "Equip", "Unequip", "Sell"]:
			intent.emit("shop_action", id.to_lower())
			return
		if id == "Warehouse":
			intent.emit("open_full_warehouse", "shop")
			return
		if id.begins_with("Tab_"):
			intent.emit("shop_tab", int(id.trim_prefix("Tab_")))
			return
		if id.begins_with("ShopBuy__"):
			intent.emit("shop_buy", id.trim_prefix("ShopBuy__"))
			return
		if id.begins_with("ShopSell__"):
			intent.emit("shop_sell", id.trim_prefix("ShopSell__"))
			return
		if id.begins_with("ShopCraft__"):
			intent.emit("shop_craft_open", id.trim_prefix("ShopCraft__"))
			return
		if id.begins_with("ShopPot__"):
			play_ui_sfx("ui_craft_hammer")
			intent.emit("shop_pot", id.trim_prefix("ShopPot__"))
			return
		match id:
			"CraftConfirm":
				play_ui_sfx("ui_craft_hammer")
				intent.emit("shop_craft_confirm", null)
				return
			"CraftCancel":
				intent.emit("shop_craft_cancel", null)
				return
			"PotOk":
				intent.emit("shop_pot_ok", null)
				return
			"PopupOk":
				intent.emit("shop_popup_ok", null)
				return
	if page == "cheat_pad":
		match id:
			"NextButton":
				intent.emit("cheat_next", null)
				return
			"ConfirmButton":
				var le := _pages.get_node("cheat_pad").get_node_or_null("CodeInput") as LineEdit
				intent.emit("cheat_submit", le.text if le != null else "")
				return
			"CloseButton":
				intent.emit("cheat_close", null)
				return
	if page == "full_warehouse":
		if id.begins_with("WhTab_"):
			intent.emit("wh_tab", int(id.trim_prefix("WhTab_")))
			return
		if id.begins_with("WhSlot_"):
			intent.emit("wh_slot", int(id.trim_prefix("WhSlot_")))
			return
		if id.begins_with("WhEquip_"):
			intent.emit("wh_unequip", id.trim_prefix("WhEquip_"))
			return
		if id.begins_with("Choose_"):
			intent.emit("wh_choose_char", id.trim_prefix("Choose_"))
			return
		if id == "ChooseCancel":
			intent.emit("wh_choose_cancel", null)
			return
		if id == "Close":
			intent.emit("wh_close", null)
			return
	if page == "wardrobe":
		if id.begins_with("AvSlot_"):
			intent.emit("wardrobe_slot", int(id.trim_prefix("AvSlot_")))
			return
		if id.begins_with("EqAv_"):
			intent.emit("wardrobe_unequip", id.trim_prefix("EqAv_"))
			return
		if id.begins_with("Jar_crt_"):
			intent.emit("wardrobe_jar_choose", id.trim_prefix("Jar_"))
			return
		if id == "JarCancel":
			intent.emit("wardrobe_jar_cancel", null)
			return
		if id == "Close":
			intent.emit("wardrobe_close", null)
			return
	if page == "quests":
		match id:
			"TabAwaken":
				intent.emit("quest_page", 2)
				return
			"TabNormal":
				intent.emit("quest_page", 4)
				return
			"PagePrev":
				intent.emit("quest_page_flip", -1)
				return
			"PageNext":
				intent.emit("quest_page_flip", 1)
				return
			"ClaimTop":
				intent.emit("quest_claim", "top")
				return
			"ClaimBot":
				intent.emit("quest_claim", "bot")
				return
			"ReturnTop":
				intent.emit("quest_return", "top")
				return
			"ReturnBot":
				intent.emit("quest_return", "bot")
				return
			"Close":
				intent.emit("quest_close", null)
				return
	if page == "save_dialog":
		match id:
			"DialogConfirm":
				intent.emit("save_dialog_confirm", null)
				return
			"DialogCancel", "DoneOk":
				intent.emit("save_dialog_cancel", null)
				return
	if page == "lobby_menu":
		if id.begins_with("Vol_"):
			intent.emit("volume", float(int(id.trim_prefix("Vol_"))) / 100.0)
			return
		if id == "AutoSaveBtn":
			intent.emit("lobby_toggle_autosave", null)
			return
		if id == "Close":
			intent.emit("lobby_menu_close", null)
			return

	var action: String = {
		"Start": "adventure",
		"Training": "training",
		"Store": "shop",
		"Begin": "begin",
		"EnterBattle": "enter",
		"DialogueNext": "dialogue_next",
		"DialogueSkip": "dialogue_skip",
		"Pause": "game_menu",
		"TrainingRestore": "training_restore",
		"TrainingStorage": "training_storage",
		"Resume": "resume",
		"Retry": "retry",
		"Continue": "continue",
		"Menu": "leave",
	}.get(id, "")
	if id == "Back":
		action = "title" if page in ["characters", "training_characters", "modes"] else "characters"
	if page == "training_characters" and id == "Begin":
		action = "begin_training"
	if not action.is_empty():
		intent.emit(action, null)


func clear() -> void:
	if _pages == null:
		return
	for page: Control in _pages.get_children():
		page.visible = false
	_active = null
	if is_instance_valid(source_hud):
		source_hud.visible = false
	close_source_overlay()
	if _offset != null:
		_offset.position = Vector2.ZERO
	_toast_time = 0.0
	_lab_enabled = false


func _show(id: String) -> Control:
	clear()
	_active = _pages.get_node(id)
	_active.visible = true
	return _active


func get_button(id: String) -> BaseButton:
	if is_instance_valid(source_menu) and source_menu.visible and source_menu.buttons.has(id):
		return source_menu.buttons[id]
	for page: Control in _pages.get_children():
		if not page.visible:
			continue
		var found := page.find_child(id, true, false) as BaseButton
		if found != null and found.is_visible_in_tree():
			return found
	return null


func set_world_offset(value: Vector2) -> void:
	if _offset != null:
		_offset.position = value


func update_fps_overlay(show_fps: bool, fps: int) -> void:
	if _fps_overlay == null:
		return
	_fps_overlay.visible = show_fps
	if show_fps:
		var lbl := _fps_overlay.get_node_or_null("FpsLabel") as Label
		if lbl != null:
			lbl.text = "FPS: %d" % fps


func show_title(profile: Dictionary, save_message: String, music_muted: bool = false) -> void:
	var page := _show("title")
	page.get_node("Gold").text = "金币 %s" % _progression.format_currency(profile, "gold")
	page.get_node("SaveMessage").text = save_message
	var music_btn := page.get_node_or_null("MusicToggle") as Button
	if music_btn != null:
		music_btn.text = "♪ 静音" if music_muted else "♪ 音乐"
		music_btn.tooltip_text = "点击开启标题音乐" if music_muted else "点击关闭标题音乐"
		music_btn.add_theme_color_override("font_color", Color(0.65, 0.66, 0.72, 0.92) if music_muted else Color(1.0, 0.94, 0.72, 1.0))


func show_modes(modes: Dictionary, profile: Dictionary) -> void:
	var page := _show("modes")
	for id: String in modes:
		var button := page.get_node_or_null("Mode_" + id) as Button
		if button == null:
			continue
		button.text = str(modes[id].title)
		button.disabled = not bool(modes[id].enabled)
		button.tooltip_text = str(modes[id].get("reason", modes[id].get("source", "")))
	page.get_node("Volume").set_value_no_signal(float(profile.settings.volume))


func is_character_unlocked_for_story(profile: Dictionary, character_id: String) -> bool:
	if profile.is_empty():
		return true
	if _progression.is_character_unlocked_for_story(profile, character_id):
		return true
	if bool(profile.get("cheats", {}).get("xiaozhiche_active", false)):
		return true
	if character_id == "crt_4" and bool(profile.get("unlock_crt4", false)):
		return true
	if character_id == "crt_5" and bool(profile.get("unlock_crt5", false)):
		return true
	return false


func is_tower_unlocked(profile: Dictionary, difficulties: Dictionary = {}) -> bool:
	var progress: Dictionary = profile.get("progress", {})
	var inventory: Dictionary = profile.get("inventory", {})
	var cheats: Dictionary = profile.get("cheats", {})
	if bool(profile.get("tower_unlocked", false)) or bool(progress.get("tower_unlocked", false)):
		return true
	if int(progress.get("patap", 0)) > 1 or int(inventory.get("tower_unlocked", 0)) >= 1:
		return true
	if bool(cheats.get("tower_unlocked", false)):
		return true
	var tower_cfg: Dictionary = difficulties.get("tower", {})
	if bool(tower_cfg.get("enabled", false)):
		var req := int(tower_cfg.get("required_level", 0))
		if req <= _progression.max_unlocked_difficulty_level(profile) or bool(cheats.get("xiaozhiche_active", false)):
			return true
	return false


func _characters(id: String, characters: Dictionary, selected: String, profile: Dictionary = {}) -> void:
	var page := _show(id)
	var is_story := id == "characters"
	var extra_index := 0
	for key: String in characters:
		var button := page.get_node_or_null("Character_" + key) as Button
		if button == null:
			# Support future custom characters beyond the six original buttons in the scene.
			button = Button.new()
			button.name = "Character_" + key
			var col := extra_index % 2
			var row := extra_index / 2
			button.position = Vector2(55.0 + col * 225.0, 248.0 + row * 48.0)
			button.size = Vector2(215.0, 42.0)
			page.add_child(button)
			_bind(button, id)
			extra_index += 1
		var data: Dictionary = characters[key]
		var story_unlocked := is_character_unlocked_for_story(profile, key)
		var unlocked := story_unlocked if is_story else true
		button.text = str(data.title) + ("  ✓" if key == selected else "")
		button.disabled = not (bool(data.enabled) and unlocked)
		if is_story and key in ["crt_4", "crt_5"]:
			if key == "crt_4":
				_apply_art_button_style(button, "act08_btn_card_crt4" if unlocked else "act08_btn_card_crt4_lock")
				button.position = Vector2(47.50 - 52.8, 352.90 - 54.0) if unlocked else Vector2(47.50 - 50.6, 352.90 - 47.9)
				button.size = Vector2(98, 88) if unlocked else Vector2(97, 86)
			else:
				_apply_art_button_style(button, "act08_btn_card_crt5" if unlocked else "act08_btn_card_crt5_lock")
				button.position = Vector2(504.15 - 53.2, 353.90 - 54.0) if unlocked else Vector2(504.15 - 47.5, 353.90 - 46.2)
				button.size = Vector2(97, 87) if unlocked else Vector2(94, 83)
			button.tooltip_text = str(data.title) if unlocked else (str(data.title) + "（未解锁；可在标题点击「汉化破解By 晓之车」或输入秘籍解锁）")
		elif not is_story and key in ["crt_4", "crt_5"] and not profile.is_empty():
			button.tooltip_text = str(data.title) + ("（练习立即可选 · 故事已解锁）" if story_unlocked else "（练习立即可选 · 故事模式未解锁）")
		else:
			button.tooltip_text = str(data.get("reason", "选择后进入练习。" if id == "training_characters" else "选择此角色，继续选择难度。"))
	if is_story:
		var gold_lbl := page.get_node_or_null("Gold") as Label
		if gold_lbl != null and not profile.is_empty():
			gold_lbl.text = "%s G" % _progression.format_currency(profile, "gold")
		for idx in range(4):
			var crown := page.get_node_or_null("Master_crt_%d" % idx) as TextureRect
			if crown != null:
				crown.visible = not profile.is_empty() and _progression.has_master_badge(profile, "crt_%d" % idx)
	var begin_btn := page.get_node_or_null("Begin") as Control
	if begin_btn != null:
		begin_btn.visible = false
	var store_btn := page.get_node_or_null("Store") as Control
	if store_btn != null:
		store_btn.visible = id != "training_characters"


func show_characters(characters: Dictionary, selected: String, profile: Dictionary = {}) -> void:
	_characters("characters", characters, selected, profile)


func show_training_characters(characters: Dictionary, selected: String, profile: Dictionary = {}) -> void:
	_characters("training_characters", characters, selected, profile)


func show_difficulty(difficulties: Dictionary, profile: Dictionary, special_page: bool = false) -> void:
	var page := _show("difficulty")
	var selected := str(profile.get("selection", {}).get("difficulty_id", "expert"))
	var char_id := str(profile.get("selection", {}).get("character_id", "crt_0"))
	var char_idx := clampi(int(char_id.trim_prefix("crt_")), 0, 5)
	var max_diff := _progression.max_unlocked_difficulty_level(profile)
	var panel_art := page.get_node_or_null("PanelArt") as TextureRect
	if panel_art != null:
		panel_art.texture = _act08_tex("act08_diff_special" if special_page else "act08_diff_normal")
	var name_art := page.get_node_or_null("CharNameArt") as TextureRect
	if name_art != null:
		var ntex := _act08_tex("act08_diff_char_%d" % char_idx)
		if ntex != null:
			name_art.texture = ntex
			name_art.size = ntex.get_size()
	var normal_group := page.get_node_or_null("NormalGroup") as Control
	var special_group := page.get_node_or_null("SpecialGroup") as Control
	if normal_group != null:
		normal_group.visible = not special_page
	if special_group != null:
		special_group.visible = special_page
	for id: String in ["expert", "master", "king", "slayer", "beast"]:
		var data: Dictionary = difficulties.get(id, {})
		var button := page.find_child("Difficulty_" + id, true, false) as Button
		if button == null:
			continue
		var req_level := int(data.get("required_level", 0))
		var unlocked := req_level <= max_diff
		button.text = str(data.get("title", id.capitalize())) + ("  ✓" if id == selected else "")
		button.visible = unlocked or id in ["expert", "master", "king"]
		button.disabled = not (bool(data.get("enabled", false)) and unlocked)
		button.tooltip_text = str(data.get("reason", "选择后进入冒险。")) if unlocked else "尚未解锁此难度（通关高难度或输入秘籍 blacksheepwall 解锁）"
	var tower_btn := page.find_child("TowerMode", true, false) as Button
	if tower_btn != null:
		var tower_open := is_tower_unlocked(profile, difficulties)
		tower_btn.disabled = not tower_open
		tower_btn.tooltip_text = "进入死亡之塔（20 层挑战 · nan=6）" if tower_open else "死亡之塔尚未解锁（解锁塔权限后开放）"
	var vol := page.get_node_or_null("Volume") as HSlider
	if vol != null:
		vol.set_value_no_signal(float(profile.get("settings", {}).get("volume", 0.8)))


func show_shop(profile: Dictionary, character_id: String, message: String = "", tab: int = 1, popup_frame: int = 0, craft_id: String = "", pot_result: String = "") -> void:
	var page := _show("shop")
	var clamped_tab := clampi(tab, 1, 10)
	var page_art := page.get_node_or_null("PageArt") as TextureRect
	if page_art != null:
		page_art.texture = _act08_tex("act08_shop_page_%d" % clamped_tab)
	var tab_controls := page.get_node_or_null("TabControls")
	if tab_controls != null:
		for i in range(1, 11):
			var pg := tab_controls.get_node_or_null("Page_%d" % i) as Control
			if pg != null:
				pg.visible = (i == clamped_tab)
		var av_preview := tab_controls.get_node_or_null("Page_9/AvatarPreview") as TextureRect
		if av_preview != null:
			av_preview.visible = false

	page.get_node("Gold").text = "%s G" % _progression.format_currency(profile, "gold")
	page.get_node("ShopMessage").text = message

	# Craft Blueprint Modal
	var craft_modal := page.get_node_or_null("CraftModal") as Control
	if craft_modal != null:
		craft_modal.visible = not craft_id.is_empty()
		if craft_modal.visible:
			var craft_idx := 1
			var crafts: Array = Progression.catalog().get("crafts", [])
			var recipe: Dictionary = {}
			for idx in range(crafts.size()):
				if str(crafts[idx].get("id", "")) == craft_id:
					craft_idx = idx + 1
					recipe = crafts[idx]
					break
			var cart := craft_modal.get_node_or_null("CraftArt") as TextureRect
			if cart != null:
				cart.texture = _act08_tex("act08_craft_%d" % craft_idx)
			var cstatus := craft_modal.get_node_or_null("CraftStatus") as Label
			if cstatus != null:
				var mats_ok := true
				for mat: String in recipe.get("materials", []):
					if int(profile.get("inventory", {}).get(mat, 0)) != 1:
						mats_ok = false
				var inf := _progression.is_infinite_currency(profile)
				var gold_ok := inf or int(profile.get("progress", {}).get("gold", 0)) >= int(recipe.get("gold", 65000))
				var pama_ok := inf or int(profile.get("progress", {}).get("pama_stones", 0)) >= int(recipe.get("pama", 10))
				cstatus.text = "材料齐全，可尝试合成 (90%)" if (mats_ok and gold_ok and pama_ok) else "材料、金币(65000G)或泰拉石(10)不足"

	# Pot Result Modal
	var pot_modal := page.get_node_or_null("PotModal") as Control
	if pot_modal != null:
		pot_modal.visible = not pot_result.is_empty()
		if pot_modal.visible:
			var plbl := pot_modal.get_node_or_null("PotBox/PotResult") as Label
			if plbl != null:
				plbl.text = pot_result
			if pot_result != _last_pot_result_seen:
				play_ui_sfx("ui_pot_reveal")
	_last_pot_result_seen = pot_result

	# Shop Popup (3098 f2..f7)
	var popup := page.get_node_or_null("ShopPopup") as Control
	if popup != null:
		popup.visible = popup_frame >= 2 and popup_frame <= 7 and craft_id.is_empty() and pot_result.is_empty()
		if popup.visible:
			var part := popup.get_node_or_null("PopupArt") as TextureRect
			if part != null:
				part.texture = _act08_tex("act08_shop_popup_%d" % popup_frame)
			var pmsg := popup.get_node_or_null("PopupMessage") as Label
			if pmsg != null:
				pmsg.text = message
			if popup_frame == 5 and (message.contains("合成") or message.contains("锻造")) and message != _last_shop_msg_seen:
				play_ui_sfx("ui_result_fanfare")
	_last_shop_msg_seen = message if popup_frame == 5 else ""

	# Keep legacy compatibility hidden controls updated for any prior test lookups
	var gold := int(profile.get("progress", {}).get("gold", 0))
	var owned := int(profile.get("inventory", {}).get("haring", 0)) == 1
	var rings: Dictionary = profile.get("equipment", {}).get("rings", {})
	var equipped := int(rings.get(_progression.equipment_family(character_id), 0)) == 1
	var any_equipped := false
	for id: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		any_equipped = any_equipped or int(rings.get(id, 0)) == 1
	var inv_lbl := page.get_node_or_null("Inventory") as Label
	if inv_lbl != null:
		inv_lbl.text = "库存：%s    当前角色 %s：%s" % ["持有" if owned else "未持有", character_id.trim_prefix("crt_"), "已装备" if equipped else "未装备"]
	var buy_stub := page.get_node_or_null("Buy") as Button
	if buy_stub != null:
		buy_stub.disabled = owned or (not _progression.is_infinite_currency(profile) and gold < 3000)
	var eq_stub := page.get_node_or_null("Equip") as Button
	if eq_stub != null:
		eq_stub.disabled = not owned or equipped
	var uneq_stub := page.get_node_or_null("Unequip") as Button
	if uneq_stub != null:
		uneq_stub.disabled = not any_equipped
	var sell_stub := page.get_node_or_null("Sell") as Button
	if sell_stub != null:
		sell_stub.disabled = not owned


func show_cheat_pad(frame_num: int, prompt: String = "", default_input: String = "", feedback: String = "") -> void:
	var page := _show("cheat_pad")
	var clamped := clampi(frame_num, 2, 6)
	var spr := page.get_node_or_null("PanelArt") as Sprite2D
	if spr != null:
		spr.texture = _act08_tex("act08_cheat_f%d" % clamped)
	var le := page.get_node_or_null("CodeInput") as LineEdit
	var ok_btn := page.get_node_or_null("ConfirmButton") as Button
	var next_btn := page.get_node_or_null("NextButton") as Button
	var prompt_lbl := page.get_node_or_null("ExtraPrompt") as Label
	var fb_lbl := page.get_node_or_null("FeedbackLabel") as Label
	var needs_input := clamped in [3, 4]
	if le != null:
		le.visible = needs_input
		le.position = Vector2(214, 162) if clamped == 3 else Vector2(214, 172)
		if needs_input:
			le.text = default_input
			le.grab_focus()
			le.caret_column = le.text.length()
	if ok_btn != null:
		ok_btn.visible = needs_input
		ok_btn.position = Vector2(310, 158) if clamped == 3 else Vector2(310, 168)
	if next_btn != null:
		next_btn.visible = not needs_input
	if prompt_lbl != null:
		# act08_cheat_f4.png already contains the default Chinese localization question;
		# only show ExtraPrompt overlay for alternate stage-2 prompts (e.g. morethanbeast).
		prompt_lbl.visible = clamped == 4 and not prompt.is_empty() and not prompt.contains("汉化")
		prompt_lbl.text = prompt
	if fb_lbl != null:
		fb_lbl.text = feedback


func show_full_warehouse(profile: Dictionary, page_num: int = 2, status: String = "", pending_ornament: Dictionary = {}) -> void:
	var page := _show("full_warehouse")
	var panel := page.get_node("WarehousePanel")
	var clamped := clampi(page_num, 2, 8)
	var cat := Progression.catalog()
	var is_weapon := clamped <= 5
	var weapon_fam := "crt_%d" % (clamped - 2) if is_weapon else ""
	var orn_kind: String = str(["necklaces", "bracelets", "rings"][clamped - 6]) if not is_weapon else ""
	var items: Array = cat.get("weapons", {}).get(weapon_fam, []) if is_weapon else cat.get(orn_kind, [])

	for tab_i in range(2, 9):
		var tb := panel.get_node_or_null("WhTab_%d" % tab_i) as Button
		if tb != null:
			tb.modulate = Color(1.0, 0.92, 0.55, 1.0) if tab_i == clamped else Color(0.85, 0.85, 0.9, 1.0)

	var grid := panel.get_node("ItemGrid")
	var inv: Dictionary = profile.get("inventory", {})
	var eq: Dictionary = profile.get("equipment", {})
	for i in range(9):
		var slot_btn := grid.get_node("WhSlot_%d" % i) as Button
		if i >= items.size():
			slot_btn.visible = false
			continue
		slot_btn.visible = true
		var it: Dictionary = items[i]
		var flag := str(it.get("flag", ""))
		var slot_id := int(it.get("slot", 0))
		var owned := int(inv.get(flag, 0)) == 1
		var equipped := false
		if is_weapon:
			equipped = int(eq.get("weapons", {}).get(weapon_fam, 0)) == slot_id
		else:
			for fam: String in Progression.SUPPORTED_CHARACTERS:
				if int(eq.get(orn_kind, {}).get(fam, 0)) == slot_id:
					equipped = true
		var ic := slot_btn.get_node("Icon") as TextureRect
		ic.texture = _act08_tex("act08_icon_%d" % int(it.get("icon_sprite", 0)))
		ic.modulate = Color.WHITE if (owned or equipped) else Color(0.32, 0.32, 0.36, 0.5)
		slot_btn.get_node("NameLabel").text = str(it.get("name", ""))
		var st_lbl := slot_btn.get_node("StateLabel") as Label
		if equipped and not owned:
			st_lbl.text = "已装备"
			st_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
		elif equipped and owned:
			st_lbl.text = "已装备 (可复用)"
			st_lbl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
		elif owned:
			st_lbl.text = "点击装备"
			st_lbl.add_theme_color_override("font_color", Color(0.65, 0.95, 0.65))
		else:
			st_lbl.text = "未持有"
			st_lbl.add_theme_color_override("font_color", Color(0.58, 0.58, 0.64))
		slot_btn.disabled = not owned
		slot_btn.tooltip_text = "%s\n%s" % [str(it.get("name", "")), str(it.get("desc", ""))]

	# Bottom 4 equipped slots
	for fam_idx in range(4):
		var fam := "crt_%d" % fam_idx
		var eq_btn := panel.get_node("WhEquip_" + fam) as Button
		var eq_slot := int(eq.get("weapons" if is_weapon else orn_kind, {}).get(fam, 0))
		var eq_item: Dictionary = {}
		if eq_slot > 0:
			var lookup: Array = cat.get("weapons", {}).get(fam, []) if is_weapon else cat.get(orn_kind, [])
			for row: Dictionary in lookup:
				if int(row.get("slot", -1)) == eq_slot:
					eq_item = row
					break
		var eic := eq_btn.get_node("Icon") as TextureRect
		var enm := eq_btn.get_node("EqName") as Label
		if eq_item.is_empty():
			eic.texture = null
			enm.text = "无"
			eq_btn.disabled = true
			eq_btn.tooltip_text = "未装备"
		else:
			eic.texture = _act08_tex("act08_icon_%d" % int(eq_item.get("icon_sprite", 0)))
			enm.text = str(eq_item.get("name", ""))
			eq_btn.disabled = false
			eq_btn.tooltip_text = "点击卸下：%s\n%s" % [str(eq_item.get("name", "")), str(eq_item.get("desc", ""))]

	panel.get_node("GoldLabel").text = "金币: %s" % _progression.format_currency(profile, "gold")
	panel.get_node("CubesLabel").text = "无色: %s" % _progression.format_currency(profile, "clear_cubes")
	panel.get_node("PamaLabel").text = "泰拉石: %s" % _progression.format_currency(profile, "pama_stones")
	panel.get_node("StatusLabel").text = status

	var choice := page.get_node("CharChoiceModal") as Control
	choice.visible = not pending_ornament.is_empty()
	if choice.visible:
		var cbox := choice.get_node("ChoiceBox")
		cbox.get_node("ChoiceTitle").text = "选择装备「%s」的角色组" % str(pending_ornament.get("name", "饰品"))
		var crt0_only := bool(pending_ornament.get("crt0_only", false))
		var crt1_only := bool(pending_ornament.get("crt1_only", false))
		for fi in range(4):
			var cbtn := cbox.get_node("Choose_crt_%d" % fi) as Button
			cbtn.disabled = (crt0_only and fi != 0) or (crt1_only and fi != 1)


func show_wardrobe(profile: Dictionary, status: String = "", jar_modal: bool = false) -> void:
	var page := _show("wardrobe")
	var av_list: Array = Progression.catalog().get("avatars", [])
	var inv: Dictionary = profile.get("inventory", {})
	var eq_av: Dictionary = profile.get("equipment", {}).get("avatars", {})
	for i in range(av_list.size()):
		var btn := page.get_node_or_null("AvSlot_%d" % i) as Button
		if btn == null:
			continue
		var av: Dictionary = av_list[i]
		var owned := int(inv.get(str(av.get("flag", "")), 0)) == 1
		var ic := btn.get_node("Icon") as TextureRect
		ic.texture = _act08_tex("act08_icon_%d" % int(av.get("icon_sprite", 0)))
		ic.modulate = Color.WHITE if owned else Color(0.3, 0.3, 0.35, 0.48)
		btn.disabled = not owned
		btn.tooltip_text = "%s (%s)\n%s" % [str(av.get("name", "")), "点击穿戴" if owned else "未持有/已穿戴", str(av.get("desc", ""))]
	for idx in range(4):
		var fam := "crt_%d" % idx
		var slot := clampi(int(eq_av.get(fam, 1)), 1, 6)
		var eq_btn := page.get_node("EqAv_" + fam) as Button
		var pic := eq_btn.get_node("Portrait") as TextureRect
		pic.texture = _act08_tex("act08_wardrobe_eq_crt%d_%d" % [idx, slot])
		eq_btn.disabled = slot <= 1
	page.get_node("StatusLabel").text = status
	page.get_node("JarChoiceModal").visible = jar_modal


func show_quests(profile: Dictionary, page_num: int = 2, feedback: String = "") -> void:
	var page := _show("quests")
	var clamped := clampi(page_num, 2, 5)
	page.get_node("PanelArt").texture = _act08_tex("act08_quests_f%d" % clamped)
	var q: Dictionary = profile.get("quests", {})
	var st1 := _act08_tex("act08_quest_status_1")
	var st2 := _act08_tex("act08_quest_status_2")
	var s_top1 := page.get_node("Status_Top1") as TextureRect
	var s_top2 := page.get_node("Status_Top2") as TextureRect
	var s_bot1 := page.get_node("Status_Bot1") as TextureRect
	var s_bot2 := page.get_node("Status_Bot2") as TextureRect
	var pama_lbl := page.get_node("PamaCountLabel") as Label
	var tower_lbl := page.get_node("TowerCountLabel") as Label
	var ret_top := page.get_node("ReturnTop") as Button
	var ret_bot := page.get_node("ReturnBot") as Button

	if clamped == 2:
		s_top1.visible = true
		s_top2.visible = true
		s_bot1.visible = true
		s_bot2.visible = true
		s_top1.texture = st2 if int(q.get("awaken_1_1", 0)) >= 1 else st1
		s_top2.texture = st2 if int(q.get("awaken_1_2", 0)) >= 1 else st1
		s_bot1.texture = st2 if int(q.get("awaken_2_1", 0)) >= 1 else st1
		s_bot2.texture = st2 if int(q.get("awaken_2_2", 0)) >= 1 else st1
		pama_lbl.visible = false
		tower_lbl.visible = false
		ret_top.visible = false
		ret_bot.visible = false
	elif clamped == 3:
		s_top1.visible = true
		s_top2.visible = true
		s_bot1.visible = true
		s_bot2.visible = true
		s_top1.texture = st2 if int(q.get("awaken_3_1", 0)) >= 1 else st1
		s_top2.texture = st2 if int(q.get("awaken_3_2", 0)) >= 1 else st1
		s_bot1.texture = st2 if int(q.get("awaken_4_1", 0)) >= 1 else st1
		s_bot2.texture = st2 if int(q.get("awaken_4_2", 0)) >= 1 else st1
		pama_lbl.visible = false
		tower_lbl.visible = false
		ret_top.visible = false
		ret_bot.visible = false
	elif clamped == 4:
		s_top1.visible = true
		s_top2.visible = false
		s_bot1.visible = true
		s_bot2.visible = false
		s_top1.texture = st2 if int(q.get("daily_1", 0)) >= 1 else st1
		s_bot1.texture = st2 if int(q.get("daily_2", 0)) >= 1 else st1
		pama_lbl.visible = true
		tower_lbl.visible = true
		pama_lbl.text = _progression.format_currency(profile, "pama_stones")
		tower_lbl.text = str(int(profile.get("progress", {}).get("tower_clears", 0)))
		ret_top.visible = true
		ret_bot.visible = true
	else:
		s_top1.visible = true
		s_top2.visible = false
		s_bot1.visible = true
		s_bot2.visible = false
		s_top1.texture = st2 if int(q.get("daily_3", 0)) >= 1 else st1
		s_bot1.texture = st2 if int(q.get("daily_4", 0)) >= 1 else st1
		pama_lbl.visible = false
		tower_lbl.visible = false
		ret_top.visible = true
		ret_bot.visible = false
	page.get_node("FeedbackLabel").text = feedback
	if not feedback.is_empty() and feedback != _last_quest_feedback_seen and (feedback.contains("领取") or feedback.contains("完成") or feedback.contains("觉醒") or feedback.contains("解锁")):
		play_ui_sfx("ui_result_fanfare")
	_last_quest_feedback_seen = feedback


func show_save_dialog(mode_frame: int) -> void:
	var page := _show("save_dialog")
	var clamped := clampi(mode_frame, 2, 5)
	page.get_node("PanelArt").texture = _act08_tex("act08_save_f%d" % clamped)
	var is_confirm := clamped in [2, 5]
	page.get_node("DialogConfirm").visible = is_confirm
	page.get_node("DialogCancel").visible = is_confirm
	page.get_node("DoneOk").visible = not is_confirm


func show_lobby_menu(profile: Dictionary) -> void:
	var page := _show("lobby_menu")
	var vol := clampf(float(profile.get("settings", {}).get("volume", 0.8)), 0.0, 1.0)
	var pct := int(round(vol * 4.0)) * 25
	page.get_node("VolumeSprite").texture = _load_tex(SRC_UI_DIR + "source_volume_%d.png" % pct)
	var auto_on := bool(profile.get("settings", {}).get("auto_save", false))
	var auto_btn := page.get_node("AutoSaveBtn") as Button
	_apply_single_tex_button(auto_btn, _load_tex(SRC_UI_DIR + ("source_checkbox_on.png" if auto_on else "source_checkbox_off.png")))


func show_intro(stage: Dictionary) -> void:
	var page := _show("intro")
	page.get_node("Title").text = str(stage.title)
	page.get_node("Details").text = "敌人：%d\n\n← → 移动  ·  X 普通攻击 / 连段\n技能按键与可用状态见战斗界面。\nEsc 打开工程暂停。" % int(stage.get("enemy_count", 1))


func show_dialogue(dialogue: Dictionary, page_index: int) -> void:
	var page := _show("dialogue")
	var frames: Array = dialogue.get("frames", [])
	var frame: Dictionary = frames[clampi(page_index, 0, frames.size() - 1)] if not frames.is_empty() else {}
	var speaker := ""
	var lines: PackedStringArray = []
	for entry: Dictionary in frame.get("texts", []):
		var text := str(entry.get("text", ""))
		if text.begins_with("- "):
			speaker = text.trim_prefix("- ")
		elif not text.is_empty():
			lines.append(text)
	page.get_node("DialogueSpeaker").text = speaker
	page.get_node("DialogueText").text = "\n".join(lines) if not frames.is_empty() else "对话资料尚未接入"
	page.get_node("PageNumber").text = "%d / %d" % [clampi(page_index + 1, 1, maxi(frames.size(), 1)), frames.size()]
	page.get_node("DialogueNext").text = "下一句" if page_index < frames.size() - 1 else "继续"
	page.get_node("DialogueSkip").disabled = not dialogue.has("space_target")


func show_intermission(data: Dictionary, run: Dictionary) -> void:
	var page := _show("intermission")
	play_ui_sfx("ui_result_fanfare")
	page.get_node("Title").text = str(data.get("title", "阶段中转"))
	page.get_node("Subtitle").text = str(data.get("subtitle", "本阶段结束"))
	page.get_node("Stats").text = "本场金币 +%d  ·  本场用时 %.2f 秒" % [int(run.get("earned_gold", 0)), float(run.get("source_ticks", 0)) / 25.0]
	var has_next := not str(data.get("next_stage", "")).is_empty()
	page.get_node("Continue").disabled = not has_next
	page.get_node("Continue").text = "进入下一关" if has_next else "后续流程 · 尚未恢复"
	page.get_node("Inventory").disabled = not bool(data.get("allow_inventory", true))
	page.get_node("Inventory").text = "查看仓库 / 整备"
	page.get_node("Retry").disabled = not bool(data.get("allow_retry", true))
	page.get_node("Description").text = str(data.get("description", "可继续下一场，或打开仓库整备。" if has_next else "后续原流程尚未恢复。此处是中转节点，不是原作结局。"))


func show_transition(ticks: int) -> void:
	var page := _show("transition")
	page.get_node("Timing").text = "过场时序 %.2f 秒" % (maxi(ticks, 0) / 25.0)


func show_hud(stage: Dictionary, battle: Node2D = null) -> void:
	var page := _show("battle_controls")
	page.get_node("Training").visible = bool(stage.get("training", false))
	_toast = page.get_node("Toast")
	_debug = page.get_node("Debug")
	_lab_hint = page.get_node("LabHint")
	_lab_hint.visible = false
	_debug.visible = false
	_toast.text = ""
	if battle == null:
		return
	if not is_instance_valid(source_hud) or _battle != battle:
		_battle = battle
		var authored: Variant = battle.get("authored_hud")
		if is_instance_valid(authored):
			source_hud = authored
		elif battle.has_meta("active_source_hud") and is_instance_valid(battle.get_meta("active_source_hud")):
			source_hud = battle.get_meta("active_source_hud")
		else:
			source_hud = HUD_SCENE.instantiate()
			source_hud.use_stage_depths = true
		if source_hud.get_parent() == null:
			battle.add_child(source_hud)
		battle.set_meta("active_source_hud", source_hud)
	source_hud.configure(catalog, theme_resource, int(battle.player.definition.source_crt), stage.get("source_depths", {}))
	source_hud.visible = true


func update_hud(snapshot: Dictionary, debug_visible: bool) -> void:
	if not is_instance_valid(source_hud):
		return
	source_hud.update_state(snapshot)
	if _debug == null:
		return
	_debug.visible = debug_visible
	_debug.text = "25Hz tick%d | 父%d / 子%d / 空中%d / 身体%d\n原点(%.2f,%.2f) 朝向%d | 弹%d | 毫秒%.0f Z%s" % [
		snapshot.ticks, snapshot.parent_frame, snapshot.source_frame, snapshot.air_action_frame,
		snapshot.body_frame, snapshot.position[0], snapshot.position[1], snapshot.facing,
		snapshot.projectiles, snapshot.real_time_ms, str(snapshot.z_interval_active)
	]


func toast(message: String) -> void:
	if is_instance_valid(_toast):
		_toast.text = message
		_toast_time = 2.0


func show_lab_hint() -> void:
	_lab_enabled = true
	if is_instance_valid(_lab_hint):
		_lab_hint.visible = true


func show_training_storage(profile: Dictionary, character_id: String) -> void:
	# Original 2728 weapon pages are 2+crt; the caller owns character selection.
	var page := 2 + int(character_id.trim_prefix("crt_"))
	show_source_overlay("storage", {"profile": profile, "storage_page": page}, "root_41")


func close_source_overlay() -> void:
	if is_instance_valid(source_menu):
		source_menu._reset_owned()
		source_menu.visible = false


func show_source_overlay(kind: String, snapshot: Dictionary, stage_id: String, page := 2) -> void:
	source_menu.configure(catalog, theme_resource, stage_id)
	match kind:
		"dropdown":
			source_menu.show_dropdown(snapshot)
		"failure":
			source_menu.show_failure(snapshot)
		"storage":
			source_menu.show_storage(snapshot)
		_:
			source_menu.show_menu(page, snapshot)


func _process(delta: float) -> void:
	if is_instance_valid(_lab_hint):
		_lab_hint.visible = _lab_enabled and _toast_time <= 0.0
	if _toast_time > 0:
		_toast_time -= delta
		if _toast_time <= 0 and is_instance_valid(_toast):
			_toast.text = ""


func show_pause() -> void:
	_pages.get_node("pause").visible = true


func show_result(outcome: String, run: Dictionary, stage: Dictionary) -> void:
	var page := _show("result")
	if outcome == "victory":
		play_ui_sfx("ui_result_fanfare")
	page.get_node("Title").text = "本场完成" if outcome == "victory" else "角色倒下了"
	page.get_node("Stats").text = "%s\n本场获得金币：%d\n用时 %.2f 秒（源时间轴）" % [stage.title, int(run.earned_gold), float(run.source_ticks) / 25.0]
	page.get_node("Retry").visible = outcome != "victory"
	page.get_node("Continue").visible = outcome == "victory"
	var has_next := not str(stage.get("next_stage", "")).is_empty()
	page.get_node("Continue").disabled = not has_next
	page.get_node("Description").text = "原作结束对话后进入下一场。\nSpace 或点击继续。" if has_next else "本场结束，后续流程尚未恢复。"


func show_error(messages: Array) -> void:
	var page := _show("error")
	page.get_node("Details").text = "\n".join(messages)
