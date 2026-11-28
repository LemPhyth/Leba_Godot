extends SceneTree
## Builds ALL ACT08 engine-native editable Godot .tscn UI scenes using imported original Flash assets.
## Run via: godot --headless --path godot --script res://tools/build_act08_ui.gd

const THEME_PATH := "res://scenes/ui/default_theme.tres"
const ACT08_DIR := "res://assets/ui/act08/"
const SRC_UI_DIR := "res://assets/ui/"

var _theme: Theme
var _extra_catalog: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_theme = load(THEME_PATH)
	_extra_catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/extra_systems_catalog.json"))
	_build_title()
	_build_characters()
	_build_training_characters()
	_build_difficulty()
	_build_shop()
	_build_cheat_pad()
	_build_full_warehouse()
	_build_wardrobe()
	_build_quests()
	_build_save_dialog()
	_build_lobby_menu()
	_build_fps_overlay()
	_update_game_ui_scene()
	print("ACT08_UI_SCENES_BUILT OK")
	quit(0)


func _tex(rel_path: String) -> Texture2D:
	return load(rel_path) as Texture2D


func _act08_tex(name: String) -> Texture2D:
	return _tex(ACT08_DIR + name + ".png")


func _set_owners(node: Node, owner: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner
		if child.scene_file_path.is_empty():
			_set_owners(child, owner)


func _save_scene(root: Node, path: String) -> void:
	_set_owners(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("Failed to pack %s: %d" % [path, err])
		return
	err = ResourceSaver.save(packed, path)
	if err != OK:
		push_error("Failed to save %s: %d" % [path, err])
	root.free()


func _make_root(node_name: String) -> Control:
	var root := Control.new()
	root.name = node_name
	root.layout_mode = 3
	root.anchors_preset = Control.PRESET_FULL_RECT
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	return root


func _add_tex_rect(parent: Node, node_name: String, tex: Texture2D, pos: Vector2, size := Vector2.ZERO) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.position = pos
	tr.texture = tex
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size != Vector2.ZERO:
		tr.size = size
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
	elif tex != null:
		tr.size = tex.get_size()
	parent.add_child(tr)
	return tr


func _add_dim(parent: Node, alpha := 0.45) -> ColorRect:
	var cr := ColorRect.new()
	cr.name = "Dim"
	cr.position = Vector2.ZERO
	cr.size = Vector2(550, 400)
	cr.color = Color(0.0, 0.0, 0.0, alpha)
	cr.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(cr)
	return cr


func _style_tex(tex: Texture2D, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = tint
	return sb


func _style_flat(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_top = bw
	sb.border_width_right = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb


func _add_art_button(parent: Node, node_name: String, pos: Vector2, size: Vector2, prefix: String, tooltip := "") -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.position = pos
	btn.size = size
	btn.tooltip_text = tooltip
	btn.focus_mode = Control.FOCUS_NONE
	var up := _act08_tex(prefix + "_up")
	var over := _act08_tex(prefix + "_over")
	var down := _act08_tex(prefix + "_down")
	if up != null:
		btn.add_theme_stylebox_override("normal", _style_tex(up))
		btn.add_theme_stylebox_override("disabled", _style_tex(up, Color(0.55, 0.55, 0.55, 0.85)))
	if over != null:
		btn.add_theme_stylebox_override("hover", _style_tex(over))
	elif up != null:
		btn.add_theme_stylebox_override("hover", _style_tex(up, Color(1.12, 1.12, 1.12, 1.0)))
	if down != null:
		btn.add_theme_stylebox_override("pressed", _style_tex(down))
	elif up != null:
		btn.add_theme_stylebox_override("pressed", _style_tex(up, Color(0.85, 0.85, 0.85, 1.0)))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# Keep button text transparent so Flash artwork labels are never covered by default text
	for col: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
		btn.add_theme_color_override(col, Color(1, 1, 1, 0))
	parent.add_child(btn)
	return btn


func _add_hit_button(parent: Node, node_name: String, pos: Vector2, size: Vector2, tooltip := "", text := "") -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.position = pos
	btn.size = size
	btn.tooltip_text = tooltip
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _style_flat(Color(0, 0, 0, 0)))
	btn.add_theme_stylebox_override("hover", _style_flat(Color(1.0, 0.92, 0.35, 0.22), Color(1.0, 0.9, 0.35, 0.7), 1))
	btn.add_theme_stylebox_override("pressed", _style_flat(Color(1.0, 0.82, 0.2, 0.38), Color(1.0, 0.85, 0.2, 0.9), 1))
	btn.add_theme_stylebox_override("disabled", _style_flat(Color(0.15, 0.15, 0.15, 0.45)))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_size_override("font_size", 11)
	parent.add_child(btn)
	return btn


func _add_dark_button(parent: Node, node_name: String, pos: Vector2, size: Vector2, text: String, tooltip := "") -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.position = pos
	btn.size = size
	btn.text = text
	btn.tooltip_text = tooltip
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _style_flat(Color(0.16, 0.17, 0.22, 0.94), Color(0.55, 0.56, 0.65, 1.0), 1, 3))
	btn.add_theme_stylebox_override("hover", _style_flat(Color(0.25, 0.27, 0.34, 0.98), Color(0.95, 0.82, 0.35, 1.0), 1, 3))
	btn.add_theme_stylebox_override("pressed", _style_flat(Color(0.1, 0.11, 0.15, 0.98), Color(1.0, 0.85, 0.2, 1.0), 1, 3))
	btn.add_theme_stylebox_override("disabled", _style_flat(Color(0.12, 0.12, 0.14, 0.65), Color(0.3, 0.3, 0.35, 0.65), 1, 3))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(btn)
	return btn


func _add_label(parent: Node, node_name: String, pos: Vector2, size: Vector2, text: String, font_size := 12, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.position = pos
	lbl.size = size
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl


func _build_title() -> void:
	var root := _make_root("Title")
	_add_tex_rect(root, "Background", _act08_tex("act08_title_bg"), Vector2.ZERO, Vector2(550, 400))
	# Original Flash 3549 f1 interactive buttons at exact stage coordinates
	_add_art_button(root, "Author1", Vector2(7.0, 21.75), Vector2(115, 44), "act08_btn_title_author1", "原作作者主页 (qudwns518)")
	_add_art_button(root, "Xiaozhiche", Vector2(239.4, 20.5), Vector2(77, 45), "act08_btn_title_xiaozhiche", "汉化破解By 晓之车：全解锁角色/难度/装备/时装/翅膀/无限资源")
	_add_art_button(root, "Author2", Vector2(425.4, 21.75), Vector2(121, 43), "act08_btn_title_author2", "插画作者主页 (mister1315)")
	_add_art_button(root, "Start", Vector2(213.45, 263.5), Vector2(145, 62), "act08_btn_title_start", "开始游戏，进入角色大厅")
	# Music toggle (DefineSprite_1603)
	var music_btn := Button.new()
	music_btn.name = "MusicToggle"
	music_btn.position = Vector2(12, 368)
	music_btn.size = Vector2(22, 22)
	music_btn.tooltip_text = "切换标题音乐"
	music_btn.focus_mode = Control.FOCUS_NONE
	music_btn.add_theme_stylebox_override("normal", _style_tex(_act08_tex("act08_music_on")))
	music_btn.add_theme_stylebox_override("hover", _style_tex(_act08_tex("act08_music_on"), Color(1.15, 1.15, 1.15, 1)))
	music_btn.add_theme_stylebox_override("pressed", _style_tex(_act08_tex("act08_music_on"), Color(0.8, 0.8, 0.8, 1)))
	music_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	root.add_child(music_btn)
	# Compact Training quick-entry button (keeps existing test_act03_ui/act07_flow/act06_crt4_world direct Training path!)
	_add_dark_button(root, "Training", Vector2(448, 366), Vector2(92, 26), "练习模式", "直接进入练习模式（全 6 角色立即可选）")
	_add_label(root, "Gold", Vector2(42, 370), Vector2(115, 20), "金币 0", 11, Color(0.95, 0.92, 0.78, 0.9))
	_add_label(root, "SaveMessage", Vector2(158, 370), Vector2(280, 20), "", 10, Color(0.82, 0.82, 0.86, 0.85))
	_save_scene(root, "res://scenes/ui/title.tscn")


func _add_lobby_character_cards(root: Control, all_unlocked_default: bool) -> void:
	# Exact Flash 3549 f3 bottom 6 character cards: crt_4, crt_0, crt_1, crt_2, crt_3, crt_5
	var c4_prefix := "act08_btn_card_crt4" if all_unlocked_default else "act08_btn_card_crt4_lock"
	var c5_prefix := "act08_btn_card_crt5" if all_unlocked_default else "act08_btn_card_crt5_lock"
	var c4_pos := Vector2(47.50 - 52.8, 352.90 - 54.0) if all_unlocked_default else Vector2(47.50 - 50.6, 352.90 - 47.9)
	var c4_sz := Vector2(98, 88) if all_unlocked_default else Vector2(97, 86)
	var c5_pos := Vector2(504.15 - 53.2, 353.90 - 54.0) if all_unlocked_default else Vector2(504.15 - 47.5, 353.90 - 46.2)
	var c5_sz := Vector2(97, 87) if all_unlocked_default else Vector2(94, 83)
	_add_art_button(root, "Character_crt_4", c4_pos, c4_sz, c4_prefix, "鬼泣")
	_add_art_button(root, "Character_crt_0", Vector2(94.30, 306.45), Vector2(89, 81), "act08_btn_card_crt0", "弹药专家")
	_add_art_button(root, "Character_crt_1", Vector2(185.35, 306.30), Vector2(89, 81), "act08_btn_card_crt1", "漫游枪手")
	_add_art_button(root, "Character_crt_2", Vector2(276.60, 306.30), Vector2(92, 79), "act08_btn_card_crt2", "狂战士")
	_add_art_button(root, "Character_crt_3", Vector2(367.80, 305.95), Vector2(89, 80), "act08_btn_card_crt3", "剑魂")
	_add_art_button(root, "Character_crt_5", c5_pos, c5_sz, c5_prefix, "枪炮师")


func _build_characters() -> void:
	var root := _make_root("Characters")
	_add_tex_rect(root, "Background", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	# Top original Flash Lobby buttons
	_add_art_button(root, "SaveGame", Vector2(207.55, 4.65), Vector2(73, 27), "act08_btn_lobby_save", "保存游戏数据")
	_add_art_button(root, "LoadGame", Vector2(278.70, 4.65), Vector2(73, 27), "act08_btn_lobby_load", "读取游戏数据")
	_add_art_button(root, "Warehouse", Vector2(207.50, 30.65), Vector2(73, 27), "act08_btn_lobby_warehouse", "打开仓库")
	_add_art_button(root, "Wardrobe", Vector2(278.65, 30.65), Vector2(73, 27), "act08_btn_lobby_wardrobe", "时装背包")
	_add_art_button(root, "Store", Vector2(207.55, 56.65), Vector2(73, 27), "act08_btn_lobby_shop", "进入商城")
	_add_art_button(root, "Quests", Vector2(278.65, 56.65), Vector2(73, 27), "act08_btn_lobby_quests", "查看任务")
	_add_art_button(root, "LobbyOptions", Vector2(353.10, 59.15), Vector2(26, 25), "act08_btn_lobby_options", "大厅选项")
	_add_art_button(root, "Back", Vector2(462.00, 45.00), Vector2(92, 33), "act08_btn_lobby_back", "返回标题")
	# Top-right Gold display on dark bar
	_add_label(root, "Gold", Vector2(388, 7), Vector2(146, 24), "0 G", 13, Color(1.0, 0.92, 0.45, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	# Bottom 6 weapon character cards
	_add_lobby_character_cards(root, false)
	# 4 Golden 2nd-Awakening 'M' crowns above crt_0..crt_3
	var crown_tex := _act08_tex("act08_master_crown")
	var crown_positions := [
		["Master_crt_0", Vector2(110.95, 291.05)],
		["Master_crt_1", Vector2(201.90, 291.05)],
		["Master_crt_2", Vector2(292.90, 291.05)],
		["Master_crt_3", Vector2(383.30, 291.05)],
	]
	for pair: Array in crown_positions:
		var cr := _add_tex_rect(root, str(pair[0]), crown_tex, pair[1], Vector2(58, 30))
		cr.visible = false
	# Hidden compatibility stub for legacy Begin lookup
	var begin_btn := _add_dark_button(root, "Begin", Vector2(462, 82), Vector2(78, 22), "选择难度")
	begin_btn.visible = false
	_save_scene(root, "res://scenes/ui/characters.tscn")


func _build_training_characters() -> void:
	var root := _make_root("TrainingCharacters")
	_add_tex_rect(root, "Background", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	var banner := Panel.new()
	banner.name = "TrainingBanner"
	banner.position = Vector2(168, 12)
	banner.size = Vector2(280, 32)
	banner.add_theme_stylebox_override("panel", _style_flat(Color(0.1, 0.12, 0.16, 0.9), Color(0.95, 0.78, 0.25, 0.9), 1, 4))
	root.add_child(banner)
	_add_label(banner, "BannerText", Vector2(6, 2), Vector2(268, 28), "练习模式 · 选择任意角色立即入场", 13, Color(1.0, 0.92, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	_add_art_button(root, "Back", Vector2(462.00, 45.00), Vector2(92, 33), "act08_btn_lobby_back", "返回标题")
	_add_lobby_character_cards(root, true)
	var store_stub := _add_dark_button(root, "Store", Vector2(10, 370), Vector2(60, 20), "商店")
	store_stub.visible = false
	var begin_stub := _add_dark_button(root, "Begin", Vector2(80, 370), Vector2(60, 20), "进入")
	begin_stub.visible = false
	_save_scene(root, "res://scenes/ui/training_characters.tscn")


func _build_difficulty() -> void:
	var root := _make_root("Difficulty")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.45)
	_add_tex_rect(root, "PanelArt", _act08_tex("act08_diff_normal"), Vector2(127.65, 35.50), Vector2(284, 268))
	_add_tex_rect(root, "CharNameArt", _act08_tex("act08_diff_char_0"), Vector2(134.7, 56.8))
	var normal_group := Control.new()
	normal_group.name = "NormalGroup"
	normal_group.size = Vector2(550, 400)
	normal_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(normal_group)
	_add_art_button(normal_group, "Difficulty_expert", Vector2(201.05, 112.60), Vector2(166, 36), "act08_btn_diff_expert", "Expert (1.0x HP)")
	_add_art_button(normal_group, "Difficulty_master", Vector2(201.05, 147.60), Vector2(166, 36), "act08_btn_diff_master", "Master (1.5x HP)")
	_add_art_button(normal_group, "Difficulty_king", Vector2(201.05, 182.55), Vector2(166, 37), "act08_btn_diff_king", "King (2.0x HP)")
	_add_art_button(normal_group, "Difficulty_slayer", Vector2(201.05, 217.55), Vector2(166, 37), "act08_btn_diff_slayer", "Slayer (2.5x HP)")
	_add_art_button(normal_group, "Difficulty_beast", Vector2(201.05, 252.00), Vector2(166, 36), "act08_btn_diff_beast", "Beast (3.0x HP)")
	_add_art_button(normal_group, "DiffNext", Vector2(416.50, 175.85), Vector2(18, 22), "act08_btn_diff_next", "切换特殊关卡（练习模式 / 死亡之塔）")
	var special_group := Control.new()
	special_group.name = "SpecialGroup"
	special_group.size = Vector2(550, 400)
	special_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	special_group.visible = false
	root.add_child(special_group)
	_add_art_button(special_group, "TrainingMode", Vector2(212.15, 109.75), Vector2(140, 87), "act08_btn_diff_training", "进入练习模式")
	var tower_btn := _add_art_button(special_group, "TowerMode", Vector2(212.15, 205.25), Vector2(140, 87), "act08_btn_diff_tower", "死亡之塔未纳入本轮范围")
	tower_btn.disabled = true
	_add_art_button(special_group, "DiffPrev", Vector2(127.70, 175.85), Vector2(18, 22), "act08_btn_diff_prev", "返回难度选择")
	_add_art_button(root, "Back", Vector2(388.00, 38.50), Vector2(21, 21), "act08_btn_diff_close", "关闭并返回大厅")
	# Hidden compatibility HSlider for existing show_difficulty volume sync
	var vol := HSlider.new()
	vol.name = "Volume"
	vol.position = Vector2(160, 360)
	vol.size = Vector2(230, 18)
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = 0.8
	vol.visible = false
	root.add_child(vol)
	_save_scene(root, "res://scenes/ui/difficulty.tscn")


func _build_shop() -> void:
	var root := _make_root("Shop")
	_add_tex_rect(root, "PageArt", _act08_tex("act08_shop_page_1"), Vector2.ZERO, Vector2(550, 400))
	# Top bar: Warehouse, Gold, Back
	_add_art_button(root, "Warehouse", Vector2(204.0, 6.5), Vector2(73, 27), "act08_btn_lobby_warehouse", "打开仓库")
	_add_label(root, "Gold", Vector2(285, 7), Vector2(75, 24), "0 G", 12, Color(1.0, 0.92, 0.45), HORIZONTAL_ALIGNMENT_RIGHT)
	_add_art_button(root, "Back", Vector2(444.0, 5.0), Vector2(92, 33), "act08_btn_shop_back", "返回大厅")
	# Left rail 10 category tabs (exact Flash Y positions)
	var tab_ys := [61.5, 90.5, 119.5, 148.5, 188.0, 216.5, 246.0, 288.0, 317.0, 346.0]
	var tab_tips := ["弹药专家武器", "漫游枪手武器", "狂战士武器", "剑魂武器", "项链", "手镯", "戒指", "其他道具", "时装", "技能"]
	for i in range(10):
		_add_hit_button(root, "Tab_%d" % (i + 1), Vector2(24, tab_ys[i]), Vector2(122, 25), tab_tips[i])

	var tab_controls := Control.new()
	tab_controls.name = "TabControls"
	tab_controls.size = Vector2(550, 400)
	tab_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tab_controls)

	# Standard 4-slot Buy/Sell layout for Tabs 1..7
	var slot_buy_pos := [Vector2(240, 105), Vector2(240, 192), Vector2(362, 105), Vector2(484, 106)]
	var slot_sell_pos := [Vector2(240, 128), Vector2(240, 215), Vector2(362, 128), Vector2(484, 129)]
	var tab_specs := [
		[1, "weapon", "crt_0", [1, 2, 6, 3]],
		[2, "weapon", "crt_1", [1, 2, 6, 3]],
		[3, "weapon", "crt_2", [2, 1, 6, 3]],
		[4, "weapon", "crt_3", [1, 9, 2, 5]],
		[5, "necklaces", "", [1, 4, 6, 3]],
		[6, "bracelets", "", [1, 3, 5, 2]],
		[7, "rings", "", [1, 2, 5]],
	]
	for spec: Array in tab_specs:
		var page_num: int = spec[0]
		var cat_name: String = spec[1]
		var fam_name: String = spec[2]
		var slots: Array = spec[3]
		var pg := Control.new()
		pg.name = "Page_%d" % page_num
		pg.size = Vector2(550, 400)
		pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pg.visible = page_num == 1
		tab_controls.add_child(pg)
		for idx in range(slots.size()):
			var sl: int = slots[idx]
			var tag := "%s_%s_%d" % [cat_name, fam_name if not fam_name.is_empty() else "all", sl]
			_add_hit_button(pg, "ShopBuy__" + tag, slot_buy_pos[idx], Vector2(46, 21), "购买")
			_add_hit_button(pg, "ShopSell__" + tag, slot_sell_pos[idx], Vector2(46, 21), "出售")

	# Tab 8: Crafts (4), Cubes (x10, x100), Mystery Pot, Gold Pot, Sell Pama Stone
	var pg8 := Control.new()
	pg8.name = "Page_8"
	pg8.size = Vector2(550, 400)
	pg8.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pg8.visible = false
	tab_controls.add_child(pg8)
	_add_hit_button(pg8, "ShopCraft__craft_death_auto", Vector2(240, 105), Vector2(46, 21), "合成：死亡自动手枪 设计图")
	_add_hit_button(pg8, "ShopCraft__craft_sunset", Vector2(240, 192), Vector2(46, 21), "合成：夕阳骑士 设计图")
	_add_hit_button(pg8, "ShopCraft__craft_muyeong", Vector2(239, 279), Vector2(46, 21), "合成：无影剑 艾雷诺 设计图")
	_add_hit_button(pg8, "ShopCraft__craft_flame_sword", Vector2(362, 105), Vector2(46, 21), "合成：光炎剑 烈日裁决 设计图")
	_add_hit_button(pg8, "ShopBuy__cubes_10_all_1", Vector2(362, 192), Vector2(46, 21), "购买 无色小晶块 ×10 (200 G)")
	_add_hit_button(pg8, "ShopBuy__cubes_100_all_1", Vector2(362, 279), Vector2(46, 21), "购买 无色小晶块 ×100 (2000 G)")
	_add_hit_button(pg8, "ShopPot__mystery", Vector2(484, 106), Vector2(46, 21), "开启 神秘袖珍罐 (2500 G)")
	_add_hit_button(pg8, "ShopPot__gold", Vector2(484, 192), Vector2(46, 21), "开启 黄金袖珍罐 (2500 G)")
	_add_hit_button(pg8, "ShopSell__pama_stone_all_1", Vector2(484, 304), Vector2(46, 21), "出售 泰拉石 ×1 (+1500 G)")

	# Tab 9: 12 Avatars (3 cols x 4 rows) + hover preview zones
	var pg9 := Control.new()
	pg9.name = "Page_9"
	pg9.size = Vector2(550, 400)
	pg9.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pg9.visible = false
	tab_controls.add_child(pg9)
	# Exact column-major mapping matching Flash DefineSprite_3548 frame 9 buttons 3457..3472
	var av_layout := [
		["av_crt0_2", Vector2(241, 105), Vector2(170, 104), 2],
		["av_crt1_2", Vector2(241, 171), Vector2(170, 170), 3],
		["av_crt2_2", Vector2(240, 240), Vector2(170, 240), 4],
		["av_crt3_2", Vector2(240, 311), Vector2(170, 311), 5],
		["av_crt0_4", Vector2(364, 105), Vector2(294, 104), 6],
		["av_crt1_3", Vector2(364, 171), Vector2(294, 170), 8],
		["av_crt2_3", Vector2(363, 240), Vector2(294, 240), 10],
		["av_crt3_4", Vector2(363, 311), Vector2(294, 311), 13],
		["av_crt0_5", Vector2(490, 105), Vector2(420, 104), 7],
		["av_crt1_4", Vector2(490, 171), Vector2(420, 170), 9],
		["av_crt2_4", Vector2(489, 240), Vector2(420, 240), 11],
		["av_crt3_3", Vector2(489, 311), Vector2(420, 311), 12],
	]
	for entry: Array in av_layout:
		var av_id: String = entry[0]
		_add_hit_button(pg9, "ShopBuy__avatar_" + av_id, entry[1], Vector2(46, 21), "购买时装 (60000 G)")
		var hover_zone := _add_hit_button(pg9, "AvHover__%d" % int(entry[3]), entry[2], Vector2(64, 46), "悬停预览时装")
		hover_zone.mouse_filter = Control.MOUSE_FILTER_PASS
	var av_preview := _add_tex_rect(pg9, "AvatarPreview", _act08_tex("act08_avatar_preview_2"), Vector2(160, 75))
	av_preview.visible = false

	# Tab 10: 4 EX skills + 4 2nd Awakening skills
	var pg10 := Control.new()
	pg10.name = "Page_10"
	pg10.size = Vector2(550, 400)
	pg10.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pg10.visible = false
	tab_controls.add_child(pg10)
	var skill_layout := [
		["flying_c4", Vector2(240, 105), "购买 C4远程炸弹 (弹药EX, 25000G + 5泰拉石)"],
		["ultimate_multi_hs", Vector2(240, 192), "购买 极限多重爆头 (漫游EX, 25000G + 5泰拉石)"],
		["burst_fury", Vector2(239, 279), "购买 血气爆发 (狂战EX, 25000G + 5泰拉石)"],
		["extreme_draw", Vector2(362, 105), "购买 破空拔刀斩 (剑魂EX, 25000G + 5泰拉石)"],
		["awaken2_crt0", Vector2(363, 192), "购买 超新星核爆 (弹药2觉, 50000G + 12泰拉石，需2觉)"],
		["awaken2_crt1", Vector2(362, 279), "购买 第七翼动 (漫游2觉, 50000G + 12泰拉石，需2觉)"],
		["awaken2_crt2", Vector2(487, 105), "购买 血魔弑天 (狂战2觉, 50000G + 12泰拉石，需2觉)"],
		["awaken2_crt3", Vector2(487, 191), "购买 极神剑术万剑归宗 (剑魂2觉, 50000G + 12泰拉石，需2觉)"],
	]
	for entry: Array in skill_layout:
		_add_hit_button(pg10, "ShopBuy__skill_" + str(entry[0]), entry[1], Vector2(46, 21), str(entry[2]))

	# Craft Blueprint Modal (3351)
	var craft_modal := Control.new()
	craft_modal.name = "CraftModal"
	craft_modal.size = Vector2(550, 400)
	craft_modal.visible = false
	root.add_child(craft_modal)
	_add_dim(craft_modal, 0.5)
	_add_tex_rect(craft_modal, "CraftArt", _act08_tex("act08_craft_1"), Vector2(122, 24), Vector2(305, 350))
	_add_dark_button(craft_modal, "CraftConfirm", Vector2(182, 326), Vector2(88, 28), "确认合成")
	_add_dark_button(craft_modal, "CraftCancel", Vector2(286, 326), Vector2(88, 28), "取消")
	_add_label(craft_modal, "CraftStatus", Vector2(138, 294), Vector2(274, 24), "", 12, Color(1.0, 0.9, 0.45), HORIZONTAL_ALIGNMENT_CENTER)

	# Pot Result Modal (3418 / 3453)
	var pot_modal := Control.new()
	pot_modal.name = "PotModal"
	pot_modal.size = Vector2(550, 400)
	pot_modal.visible = false
	root.add_child(pot_modal)
	_add_dim(pot_modal, 0.5)
	var pot_box := Panel.new()
	pot_box.name = "PotBox"
	pot_box.position = Vector2(130, 128)
	pot_box.size = Vector2(290, 144)
	pot_box.add_theme_stylebox_override("panel", _style_flat(Color(0.11, 0.11, 0.14, 0.96), Color(0.95, 0.78, 0.25, 1.0), 2, 6))
	pot_modal.add_child(pot_box)
	_add_label(pot_box, "PotTitle", Vector2(12, 14), Vector2(266, 26), "袖珍罐开启结果", 15, Color(1.0, 0.88, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	_add_label(pot_box, "PotResult", Vector2(12, 50), Vector2(266, 44), "", 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_add_dark_button(pot_box, "PotOk", Vector2(101, 102), Vector2(88, 28), "确认")

	# Shop Popup (3098 f2..f7)
	var popup := Control.new()
	popup.name = "ShopPopup"
	popup.size = Vector2(550, 400)
	popup.visible = false
	root.add_child(popup)
	_add_dim(popup, 0.4)
	_add_tex_rect(popup, "PopupArt", _act08_tex("act08_shop_popup_5"), Vector2(134, 44), Vector2(283, 322))
	_add_label(popup, "PopupMessage", Vector2(148, 250), Vector2(254, 24), "", 11, Color(1.0, 0.94, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	_add_dark_button(popup, "PopupOk", Vector2(236, 200), Vector2(78, 28), "确认")

	_add_label(root, "CheatHint", Vector2(18, 380), Vector2(140, 18), "按 Space 打开秘籍台", 10, Color(0.25, 0.25, 0.3))
	_add_label(root, "ShopMessage", Vector2(166, 380), Vector2(370, 18), "", 11, Color(0.15, 0.15, 0.18), HORIZONTAL_ALIGNMENT_RIGHT)
	# Hidden legacy compatibility nodes
	for stub_name: String in ["Buy", "Equip", "Unequip", "Sell"]:
		var b := _add_dark_button(root, stub_name, Vector2(-200, -200), Vector2(10, 10), stub_name)
		b.visible = false
	var inv_stub := _add_label(root, "Inventory", Vector2(-200, -200), Vector2(10, 10), "")
	inv_stub.visible = false
	_save_scene(root, "res://scenes/ui/shop.tscn")


func _build_cheat_pad() -> void:
	var root := _make_root("CheatPad")
	_add_dim(root, 0.48)
	# Exact Flash 1634 placement: stage (624.95, 209.0), pivot (782.0, 156.8) -> top-left (-157.05, 52.2)
	var spr := Sprite2D.new()
	spr.name = "PanelArt"
	spr.position = Vector2(624.95, 209.0)
	spr.texture = _act08_tex("act08_cheat_f2")
	spr.centered = false
	spr.offset = Vector2(-782.0, -156.8)
	root.add_child(spr)
	# Editable LineEdit aligned directly over Flash 1626/1629 input box
	var le := LineEdit.new()
	le.name = "CodeInput"
	le.position = Vector2(214, 162)
	le.size = Vector2(94, 24)
	le.placeholder_text = "输入秘籍..."
	le.add_theme_font_size_override("font_size", 12)
	le.add_theme_color_override("font_color", Color.BLACK)
	le.add_theme_color_override("caret_color", Color.BLACK)
	le.add_theme_stylebox_override("normal", _style_flat(Color.WHITE, Color(0.2, 0.2, 0.2), 1, 1))
	le.add_theme_stylebox_override("focus", _style_flat(Color.WHITE, Color(0.1, 0.45, 0.9), 1, 1))
	le.visible = false
	root.add_child(le)
	_add_art_button(root, "NextButton", Vector2(362.0, 306.65), Vector2(55, 16), "act08_btn_cheat_next", "下一步 / 关闭")
	var ok_btn := _add_art_button(root, "ConfirmButton", Vector2(310.0, 158.0), Vector2(42, 32), "act08_btn_cheat_ok", "确认提交秘籍")
	ok_btn.visible = false
	var prompt_lbl := _add_label(root, "ExtraPrompt", Vector2(142, 114), Vector2(278, 38), "", 12, Color(0.08, 0.08, 0.1))
	prompt_lbl.add_theme_stylebox_override("normal", _style_flat(Color.WHITE))
	prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_lbl.visible = false
	var fb := _add_label(root, "FeedbackLabel", Vector2(154, 240), Vector2(266, 56), "", 11, Color(0.1, 0.2, 0.48))
	fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_dark_button(root, "CloseButton", Vector2(384, 58), Vector2(48, 22), "关闭", "关闭秘籍台 (Esc)")
	_save_scene(root, "res://scenes/ui/cheat_pad.tscn")


func _build_full_warehouse() -> void:
	var root := _make_root("FullWarehouse")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.5)
	var panel := Panel.new()
	panel.name = "WarehousePanel"
	panel.position = Vector2(36, 16)
	panel.size = Vector2(478, 368)
	panel.add_theme_stylebox_override("panel", _style_flat(Color(0.14, 0.14, 0.17, 0.97), Color(0.55, 0.56, 0.62, 1.0), 2, 4))
	root.add_child(panel)
	_add_label(panel, "HeaderTitle", Vector2(14, 8), Vector2(220, 24), "全装备仓库（武器 / 饰品）", 14, Color(1.0, 0.92, 0.5))
	_add_art_button(panel, "Close", Vector2(448, 8), Vector2(21, 21), "act08_btn_diff_close", "关闭仓库")
	# 7 Category Tabs matching Flash 2728 pages 2..8
	var tab_names := ["弹药武器", "漫游武器", "狂战武器", "剑魂武器", "项链", "手镯", "戒指"]
	for i in range(7):
		_add_dark_button(panel, "WhTab_%d" % (i + 2), Vector2(10 + i * 65, 36), Vector2(62, 24), tab_names[i])
	# 9 Item Slots (3x3 grid)
	var grid := Control.new()
	grid.name = "ItemGrid"
	grid.position = Vector2(12, 68)
	grid.size = Vector2(454, 178)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(grid)
	for i in range(9):
		var col := i % 3
		var row := i / 3
		var slot_btn := _add_dark_button(grid, "WhSlot_%d" % i, Vector2(col * 152, row * 59), Vector2(146, 54), "")
		var ic := TextureRect.new()
		ic.name = "Icon"
		ic.position = Vector2(6, 7)
		ic.size = Vector2(40, 40)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(ic)
		var nm := _add_label(slot_btn, "NameLabel", Vector2(50, 5), Vector2(92, 24), "", 10, Color.WHITE)
		nm.clip_text = true
		_add_label(slot_btn, "StateLabel", Vector2(50, 29), Vector2(92, 20), "", 10, Color(0.8, 0.92, 0.55))

	# Bottom 4 Character Equipped Slots (click to unequip!)
	_add_label(panel, "EqHeader", Vector2(14, 248), Vector2(260, 18), "当前装备栏（点击已装备项可卸下）：", 11, Color(0.85, 0.85, 0.9))
	var fam_labels := ["弹药(0)", "漫游(1)", "狂战(2)", "剑魂/鬼泣/大枪(3+)"]
	for i in range(4):
		var eq_btn := _add_dark_button(panel, "WhEquip_crt_%d" % i, Vector2(12 + i * 114, 268), Vector2(110, 56), "")
		_add_label(eq_btn, "FamLabel", Vector2(4, 2), Vector2(102, 16), fam_labels[i], 9, Color(0.95, 0.85, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
		var eic := TextureRect.new()
		eic.name = "Icon"
		eic.position = Vector2(6, 20)
		eic.size = Vector2(30, 30)
		eic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		eic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		eic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		eq_btn.add_child(eic)
		var enm := _add_label(eq_btn, "EqName", Vector2(38, 22), Vector2(68, 28), "无", 9, Color.WHITE)
		enm.clip_text = true

	# Footer currencies + message
	_add_label(panel, "GoldLabel", Vector2(14, 332), Vector2(115, 24), "金币: 0", 11, Color(1.0, 0.9, 0.4))
	_add_label(panel, "CubesLabel", Vector2(132, 332), Vector2(105, 24), "无色: 200", 11, Color(0.75, 0.9, 1.0))
	_add_label(panel, "PamaLabel", Vector2(240, 332), Vector2(95, 24), "泰拉石: 0", 11, Color(0.88, 0.72, 1.0))
	_add_label(panel, "StatusLabel", Vector2(338, 332), Vector2(132, 24), "", 10, Color(0.7, 1.0, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)

	# Ornament target character choice modal
	var choice := Control.new()
	choice.name = "CharChoiceModal"
	choice.size = Vector2(550, 400)
	choice.visible = false
	root.add_child(choice)
	_add_dim(choice, 0.45)
	var cbox := Panel.new()
	cbox.name = "ChoiceBox"
	cbox.position = Vector2(125, 118)
	cbox.size = Vector2(300, 152)
	cbox.add_theme_stylebox_override("panel", _style_flat(Color(0.12, 0.12, 0.16, 0.98), Color(0.95, 0.8, 0.3, 1.0), 2, 6))
	choice.add_child(cbox)
	_add_label(cbox, "ChoiceTitle", Vector2(10, 10), Vector2(280, 24), "选择装备该饰品的角色组", 13, Color(1.0, 0.9, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_add_dark_button(cbox, "Choose_crt_0", Vector2(18, 44), Vector2(126, 28), "弹药专家 (crt_0)")
	_add_dark_button(cbox, "Choose_crt_1", Vector2(156, 44), Vector2(126, 28), "漫游枪手 (crt_1)")
	_add_dark_button(cbox, "Choose_crt_2", Vector2(18, 80), Vector2(126, 28), "狂战士 (crt_2)")
	_add_dark_button(cbox, "Choose_crt_3", Vector2(156, 80), Vector2(126, 28), "剑魂/鬼泣/大枪")
	_add_dark_button(cbox, "ChooseCancel", Vector2(105, 116), Vector2(90, 24), "取消")
	_save_scene(root, "res://scenes/ui/full_warehouse.tscn")


func _build_wardrobe() -> void:
	var root := _make_root("Wardrobe")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.15)
	_add_tex_rect(root, "PanelArt", _act08_tex("act08_wardrobe_bg"), Vector2(123.15, 19.75), Vector2(312, 361))
	_add_art_button(root, "Close", Vector2(412.5, 21.5), Vector2(21, 21), "act08_btn_diff_close", "关闭时装背包")
	# 16 class avatars in exact Flash 4x4 grid + Jar Head (AvSlot_16) on the left of the panel
	var av_list: Array = _extra_catalog.get("avatars", [])
	for i in range(av_list.size()):
		var btn: Button
		if i < 16:
			var col := i % 4
			var row := i / 4
			btn = _add_hit_button(root, "AvSlot_%d" % i, Vector2(130 + col * 73, 52 + row * 48), Vector2(68, 44))
		else:
			btn = _add_hit_button(root, "AvSlot_%d" % i, Vector2(22, 148), Vector2(56, 52))
		var ic := TextureRect.new()
		ic.name = "Icon"
		ic.position = Vector2(2, 2)
		ic.size = btn.size - Vector2(4, 4)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(ic)
	# 4 Equipped character avatar preview buttons on the lower 2x2 quadrants (click to unequip!)
	var eq_positions := [
		["EqAv_crt_0", Vector2(194, 258), "弹药/大枪(外观) 点击卸下"],
		["EqAv_crt_1", Vector2(194, 318), "漫游枪手 点击卸下"],
		["EqAv_crt_2", Vector2(354, 258), "狂战士 点击卸下"],
		["EqAv_crt_3", Vector2(354, 318), "剑魂/鬼泣/大枪(属性) 点击卸下"],
	]
	for idx in range(4):
		var row: Array = eq_positions[idx]
		var eq_btn := _add_hit_button(root, str(row[0]), row[1], Vector2(58, 52), str(row[2]))
		var pic := TextureRect.new()
		pic.name = "Portrait"
		pic.position = Vector2(4, 2)
		pic.size = Vector2(50, 48)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.texture = _act08_tex("act08_wardrobe_eq_crt%d_1" % idx)
		eq_btn.add_child(pic)
	_add_label(root, "StatusLabel", Vector2(126, 382), Vector2(306, 16), "", 10, Color(1.0, 0.94, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	# Jar Head character selector modal (2878)
	var jar := Control.new()
	jar.name = "JarChoiceModal"
	jar.size = Vector2(550, 400)
	jar.visible = false
	root.add_child(jar)
	_add_dim(jar, 0.45)
	_add_tex_rect(jar, "JarArt", _act08_tex("act08_wardrobe_jar_choice"), Vector2(138, 98), Vector2(283, 150))
	_add_dark_button(jar, "Jar_crt_0", Vector2(154, 152), Vector2(58, 30), "弹药")
	_add_dark_button(jar, "Jar_crt_1", Vector2(218, 152), Vector2(58, 30), "漫游")
	_add_dark_button(jar, "Jar_crt_2", Vector2(282, 152), Vector2(58, 30), "狂战")
	_add_dark_button(jar, "Jar_crt_3", Vector2(346, 152), Vector2(58, 30), "剑魂")
	_add_dark_button(jar, "JarCancel", Vector2(236, 204), Vector2(86, 24), "取消")
	_save_scene(root, "res://scenes/ui/wardrobe.tscn")


func _build_quests() -> void:
	var root := _make_root("Quests")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.15)
	_add_tex_rect(root, "PanelArt", _act08_tex("act08_quests_f2"), Vector2(121.65, 20.90), Vector2(309, 357))
	_add_art_button(root, "Close", Vector2(409.5, 22.0), Vector2(21, 21), "act08_btn_diff_close", "关闭任务")
	_add_hit_button(root, "TabAwaken", Vector2(146, 62), Vector2(128, 26), "觉醒任务")
	_add_hit_button(root, "TabNormal", Vector2(275, 62), Vector2(128, 26), "普通任务")
	_add_hit_button(root, "PagePrev", Vector2(246, 350), Vector2(24, 24), "上一页")
	_add_hit_button(root, "PageNext", Vector2(298, 350), Vector2(24, 24), "下一页")
	# Status badges (进行中 / 完成)
	var st1 := _act08_tex("act08_quest_status_1")
	_add_tex_rect(root, "Status_Top1", st1, Vector2(364, 140))
	_add_tex_rect(root, "Status_Top2", st1, Vector2(364, 160))
	_add_tex_rect(root, "Status_Bot1", st1, Vector2(363, 264))
	_add_tex_rect(root, "Status_Bot2", st1, Vector2(363, 284))
	# Dynamic Pama / Tower counts on f4 (aligned immediately left of '/200' and '/30')
	var pama_lbl := _add_label(root, "PamaCountLabel", Vector2(280, 134), Vector2(46, 20), "0", 12, Color(0.15, 0.15, 0.18), HORIZONTAL_ALIGNMENT_RIGHT)
	pama_lbl.visible = false
	var tower_lbl := _add_label(root, "TowerCountLabel", Vector2(284, 256), Vector2(46, 20), "0", 12, Color(0.15, 0.15, 0.18), HORIZONTAL_ALIGNMENT_RIGHT)
	tower_lbl.visible = false
	# Claim buttons
	_add_art_button(root, "ClaimTop", Vector2(335.75, 183.05), Vector2(71, 28), "act08_btn_quest_claim", "领取上方任务奖励")
	_add_art_button(root, "ClaimBot", Vector2(334.75, 306.05), Vector2(71, 28), "act08_btn_quest_claim", "领取下方任务奖励")
	# Equipment return buttons over reward icons on f4/f5
	_add_hit_button(root, "ReturnTop", Vector2(154, 178), Vector2(44, 34), "将已装备的该任务饰品放回仓库")
	_add_hit_button(root, "ReturnBot", Vector2(154, 302), Vector2(44, 34), "将已装备的该任务饰品放回仓库")
	_add_label(root, "FeedbackLabel", Vector2(124, 378), Vector2(304, 20), "", 11, Color(1.0, 0.92, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_save_scene(root, "res://scenes/ui/quests.tscn")


func _build_save_dialog() -> void:
	var root := _make_root("SaveDialog")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.15)
	_add_tex_rect(root, "PanelArt", _act08_tex("act08_save_f2"), Vector2(143.65, 102.0), Vector2(282, 151))
	_add_art_button(root, "DialogConfirm", Vector2(214.45, 220.25), Vector2(34, 19), "act08_btn_dialog_ok", "确定")
	_add_art_button(root, "DialogCancel", Vector2(312.20, 220.25), Vector2(34, 19), "act08_btn_dialog_cancel", "取消")
	var done_ok := _add_dark_button(root, "DoneOk", Vector2(236, 212), Vector2(78, 26), "确认")
	done_ok.visible = false
	_save_scene(root, "res://scenes/ui/save_dialog.tscn")


func _build_lobby_menu() -> void:
	var root := _make_root("LobbyMenu")
	_add_tex_rect(root, "Backdrop", _act08_tex("act08_lobby_bg"), Vector2.ZERO, Vector2(550, 400))
	_add_dim(root, 0.15)
	_add_tex_rect(root, "PanelArt", _act08_tex("act08_lobby_menu"), Vector2(132.6, 60.5), Vector2(291, 236))
	_add_art_button(root, "Close", Vector2(400.0, 63.0), Vector2(21, 21), "act08_btn_diff_close", "关闭选项")
	# Volume graphic aligned cleanly to Flash '调节音量' row
	_add_tex_rect(root, "VolumeSprite", _tex(SRC_UI_DIR + "source_volume_100.png"), Vector2(244, 122))
	var vols := [0, 25, 50, 75, 100]
	for i in range(5):
		_add_hit_button(root, "Vol_%d" % vols[i], Vector2(242 + i * 28, 120), Vector2(26, 26), "设置音量 %d%%" % vols[i])
	# Auto-save checkbox aligned cleanly to Flash '自动保存' row
	var auto_btn := Button.new()
	auto_btn.name = "AutoSaveBtn"
	auto_btn.position = Vector2(224, 224)
	auto_btn.size = Vector2(24, 24)
	auto_btn.tooltip_text = "切换自动保存"
	auto_btn.focus_mode = Control.FOCUS_NONE
	auto_btn.add_theme_stylebox_override("normal", _style_tex(_tex(SRC_UI_DIR + "source_checkbox_off.png")))
	auto_btn.add_theme_stylebox_override("hover", _style_tex(_tex(SRC_UI_DIR + "source_checkbox_off.png"), Color(1.15, 1.15, 1.15, 1)))
	auto_btn.add_theme_stylebox_override("pressed", _style_tex(_tex(SRC_UI_DIR + "source_checkbox_off.png")))
	auto_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	root.add_child(auto_btn)
	_save_scene(root, "res://scenes/ui/lobby_menu.tscn")


func _build_fps_overlay() -> void:
	var root := _make_root("FpsOverlay")
	var lbl := _add_label(root, "FpsLabel", Vector2(6, 4), Vector2(110, 20), "FPS: 25", 13, Color(1.0, 0.96, 0.25, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 3)
	_save_scene(root, "res://scenes/ui/fps_overlay.tscn")


func _update_game_ui_scene() -> void:
	var game_ui_scene := load("res://scenes/ui/game_ui.tscn") as PackedScene
	var root := game_ui_scene.instantiate()
	var ui_script := load("res://scripts/ui/game_ui.gd")
	if ui_script != null:
		root.set_script(ui_script)
	var pages := root.get_node("UI/RuntimeTransitionOffset/Pages")
	var new_pages := [
		["cheat_pad", "res://scenes/ui/cheat_pad.tscn"],
		["full_warehouse", "res://scenes/ui/full_warehouse.tscn"],
		["wardrobe", "res://scenes/ui/wardrobe.tscn"],
		["quests", "res://scenes/ui/quests.tscn"],
		["save_dialog", "res://scenes/ui/save_dialog.tscn"],
		["lobby_menu", "res://scenes/ui/lobby_menu.tscn"],
	]
	for pair: Array in new_pages:
		var pname: String = pair[0]
		var ppath: String = pair[1]
		var existing := pages.get_node_or_null(pname)
		if existing != null:
			pages.remove_child(existing)
			existing.free()
		var inst := (load(ppath) as PackedScene).instantiate()
		inst.name = pname
		inst.visible = false
		pages.add_child(inst)
		inst.owner = root
	# Add FpsOverlay directly under UI/RuntimeTransitionOffset above Pages & SourceMenu
	var rto := root.get_node("UI/RuntimeTransitionOffset")
	var old_fps := rto.get_node_or_null("FpsOverlay")
	if old_fps != null:
		rto.remove_child(old_fps)
		old_fps.free()
	var fps_inst := (load("res://scenes/ui/fps_overlay.tscn") as PackedScene).instantiate()
	fps_inst.name = "FpsOverlay"
	fps_inst.visible = false
	rto.add_child(fps_inst)
	fps_inst.owner = root

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("Failed to pack game_ui.tscn: %d" % err)
	else:
		ResourceSaver.save(packed, "res://scenes/ui/game_ui.tscn")
	root.free()
