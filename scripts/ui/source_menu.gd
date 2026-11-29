extends Control
## Persistent author pages. No layout writes, profile mutation or Battle ownership.
signal intent(action: String, value: Variant)
const SourceClock = preload("res://scripts/core/source_clock.gd")
const Progression = preload("res://scripts/core/progression.gd")
const ACT08_DIR := "res://assets/ui/act08/"
const QUALITY_NOTICE := "原作 Flash 矢量画质尚未映射为 Godot 设置，此选项当前不可用。"
const CHAR_TITLES := {
	"crt_0": "弹药专家",
	"crt_1": "漫游枪手",
	"crt_2": "狂战士",
	"crt_3": "剑魂",
	"crt_4": "鬼泣",
	"crt_5": "枪炮师",
}
@export_group("Author state textures")
@export var volume_textures: Array[Texture2D] = [] # 0,25,50,75,100.
@export var auto_save_textures: Array[Texture2D] = [] # unchecked, checked.
@export var auto_quality_textures: Array[Texture2D] = []
@export var checkbox_frame_offsets: Array[Vector2] = []
var catalog: Dictionary
var geometry: Dictionary
var state: Dictionary = {}
var stage_id := ""
var buttons: Dictionary = {}
var unified_buttons: Dictionary = {}
var current_page := 1
var unified_tab := 2
var panel_root: Node2D
var panel_sprite: Sprite2D
var volume_sprite: Sprite2D
var checkbox_sprites: Dictionary = {}
var storage_fields: Dictionary = {}
var ready_ok := false
var errors: Array[String] = []
var dropdown_frame := 1
var _drawn_dropdown_frame := 1
var _dropdown_active := false
var _clock := SourceClock.new()
var _progression := Progression.new()
var _icon_cache: Dictionary = {}
var _pending_ornament: Dictionary = {}
var _active_page: Control
var _pages: Control

func configure(assets: Dictionary, _theme: Theme, source_stage: String) -> bool:
	catalog = assets
	geometry = catalog.get("source_geometry",{}).get("source_ui",{})
	stage_id = source_stage
	_pages = get_node_or_null("Pages")
	errors.clear()
	ready_ok = _pages != null and not geometry.is_empty()
	if volume_textures.size() != 5 or auto_save_textures.size() != 2 or auto_quality_textures.size() != 2 or checkbox_frame_offsets.size() != 2:
		_fail("source_menu.tscn: settings state textures/offsets are incomplete; inspect Author state textures.")
		ready_ok = false
	if not ready_ok:
		_fail("SourceMenu requires scenes/ui/source_menu.tscn and source_ui metadata.")
		return false
	_bind_actions(_pages)
	_reset_owned()
	visible = false
	return true

func _bind_actions(node: Node) -> void:
	if node is BaseButton:
		var handler := _pressed.bind(node)
		if not node.pressed.is_connected(handler):node.pressed.connect(handler)
	for child: Node in node.get_children():_bind_actions(child)

func _reset_owned() -> void:
	# Author nodes keep their identity, transforms, resources and native hit areas.
	if _pages != null:
		for child: CanvasItem in _pages.get_children():child.visible = false
	var error := get_node_or_null("Error")
	if error != null:error.visible = false
	buttons.clear()
	unified_buttons.clear()
	checkbox_sprites.clear()
	storage_fields.clear()
	_pending_ornament.clear()
	panel_root = null
	panel_sprite = null
	volume_sprite = null
	_active_page = null
	_dropdown_active = false
	_drawn_dropdown_frame = 1
	_clock.reset()
	set_process(false)

func _activate(id: String) -> bool:
	if not ready_ok:
		_show_error()
		return false
	_active_page = _pages.get_node_or_null(id) if _pages != null else null
	if _active_page == null:
		_fail("缺少作者菜单场景："+id)
		_show_error()
		return false
	visible = true
	_active_page.visible = true
	_collect(_active_page)
	return true

func _collect(node: Node) -> void:
	if node.has_meta("panel_root"):panel_root = node
	if node.has_meta("panel_sprite"):panel_sprite = node
	if node.has_meta("volume_sprite"):volume_sprite = node
	if node.has_meta("checkbox_key"):checkbox_sprites[str(node.get_meta("checkbox_key"))] = node
	if node.has_meta("storage_field"):storage_fields[str(node.get_meta("storage_field"))] = node
	if node.has_meta("button_key") and node.is_visible_in_tree():buttons[str(node.get_meta("button_key"))] = node
	if node.has_meta("unified_key") and node.is_visible_in_tree():unified_buttons[str(node.get_meta("unified_key"))] = node
	for child: Node in node.get_children():_collect(child)

func show_menu(page: int, snapshot: Dictionary) -> void:
	_reset_owned()
	state = snapshot.duplicate(true)
	current_page = page
	if page == 1:
		visible = false
		return
	var id: String = {2:"menu_keys",3:"menu_actions",6:"menu_settings"}.get(page,"")
	if not _activate(id):return
	if page == 6:_update_settings()

func show_failure(snapshot: Dictionary) -> void:
	_reset_owned()
	state = snapshot.duplicate(true)
	current_page = 2
	_activate("menu_failure")

func show_storage(snapshot: Dictionary) -> void:
	_reset_owned()
	state = snapshot.duplicate(true)
	current_page = int(state.get("storage_page",2))
	if not _activate("warehouse_"+str(current_page)):return
	if state.has("unified_tab"):
		unified_tab = clampi(int(state.get("unified_tab", 2)), 2, 8)
	elif current_page == 8:
		unified_tab = 8
	elif current_page >= 2 and current_page <= 5:
		unified_tab = current_page
	else:
		unified_tab = 5
	var profile: Dictionary = state.get("profile",{})
	var progress: Dictionary = profile.get("progress",{})
	var is_inf := _progression.is_infinite_currency(profile)
	for key: String in storage_fields:
		if key == "pama_stones":
			if progress.has("pama_stones") or is_inf:
				var pama_text := "∞" if is_inf else str(int(progress.get("pama_stones", 0)))
				storage_fields[key].text = pama_text
				storage_fields[key].tooltip_text = "泰拉石 / 破魔石（当前持有：%s）" % pama_text
			else:
				storage_fields[key].text = "0"
				storage_fields[key].tooltip_text = "装备材料尚未接入，当前显示默认0。"
		elif key in ["gold", "clear_cubes"] and is_inf:
			storage_fields[key].text = "∞"
		else:
			storage_fields[key].text = str(progress.get(key,"—"))
	if current_page == 8:
		var owned := int(profile.get("inventory",{}).get("haring",0)) == 1
		panel_root.get_node("OwnedRing").visible = owned
		panel_root.get_node("RingChoice").visible = owned and bool(state.get("ring_popup",false))
		var rings: Dictionary = profile.get("equipment",{}).get("rings",{})
		for id: String in ["crt_0","crt_1","crt_2","crt_3"]:
			var group := panel_root.get_node("Equipment"+id)
			var value := int(rings.get(id,0))
			group.visible = value != 0
			var equipped := group.find_child("ring_unequip_"+id,true,false) as BaseButton
			equipped.visible = value == 1
			equipped.disabled = value != 1
			equipped.tooltip_text = "此槽装备编号%d尚未接入，原记录保留。" % value if value not in [0,1] else "卸下此戒指；清除原四角色记录，生命增益在重入后更新。"
			var unknown := group.find_child("ring_unknown_"+id,true,false) as BaseButton
			if unknown != null:
				unknown.visible = value not in [0,1]
				unknown.tooltip_text = "此槽装备编号%d尚未接入，未修改原记录。" % value
			var choose: BaseButton = panel_root.find_child("ring_equip_crt"+id.right(1),true,false)
			choose.disabled = value not in [0,1]
			choose.tooltip_text = "此角色槽位已有未接入装备，暂不可替换。" if choose.disabled else "装备HP +10戒指；重新进入场景生效。"
	_refresh_unified_warehouse()
	buttons.clear()
	unified_buttons.clear()
	_collect(_active_page)


func set_unified_tab(tab: int) -> void:
	unified_tab = clampi(tab, 2, 8)
	_pending_ornament.clear()
	if _active_page != null:
		_refresh_unified_warehouse()
		buttons.clear()
		unified_buttons.clear()
		_collect(_active_page)


func get_unified_items(tab: int = -1) -> Array:
	var target_tab := unified_tab if tab < 0 else clampi(tab, 2, 8)
	var cat := Progression.catalog()
	if target_tab <= 5:
		return cat.get("weapons", {}).get("crt_%d" % (target_tab - 2), [])
	var orn_kind: String = str(["necklaces", "bracelets", "rings"][target_tab - 6])
	return cat.get(orn_kind, [])


func _load_act08_icon(sprite_id: int) -> Texture2D:
	if sprite_id <= 0:
		return null
	var path := "%sact08_icon_%d.png" % [ACT08_DIR, sprite_id]
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	var tex := load(path) as Texture2D if ResourceLoader.exists(path) else null
	_icon_cache[path] = tex
	return tex


func _lookup_item_name(category: String, family: String, slot_id: int) -> String:
	if slot_id <= 0:
		return "无"
	var cat := Progression.catalog()
	var rows: Array = cat.get("weapons", {}).get(family, []) if category == "weapons" else cat.get(category, [])
	for row: Dictionary in rows:
		if int(row.get("slot", -1)) == slot_id:
			return str(row.get("name", "槽#%d" % slot_id))
	return "槽#%d" % slot_id


func _short_label(text: String, max_chars: int = 8) -> String:
	if text.length() <= max_chars:
		return text
	return text.left(max_chars - 1) + "…"


func _refresh_unified_warehouse() -> void:
	if _active_page == null:
		return
	var panel := _active_page.get_node_or_null("UnifiedWarehousePanel") as Control
	if panel == null:
		return
	var profile: Dictionary = state.get("profile", {})
	var char_id := str(state.get("character_id", profile.get("selection", {}).get("character_id", "crt_0")))
	if char_id.is_empty():
		char_id = "crt_0"
	var bonuses := _progression.combat_bonuses(profile.duplicate(true), char_id)
	var fam := str(bonuses.get("family", _progression.equipment_family(char_id)))

	var left_wing := panel.get_node_or_null("LeftWing") as Control
	if left_wing != null:
		var char_lbl := left_wing.get_node_or_null("CharNameLabel") as Label
		if char_lbl != null:
			char_lbl.text = "%s (%s)" % [str(CHAR_TITLES.get(char_id, char_id)), char_id]
		var stats_lbl := left_wing.get_node_or_null("StatsBody") as Label
		if stats_lbl != null:
			var w_name := _lookup_item_name("weapons", fam, int(bonuses.get("weapon_id", 0)))
			var n_name := _lookup_item_name("necklaces", fam, int(bonuses.get("necklace_id", 0)))
			var b_name := _lookup_item_name("bracelets", fam, int(bonuses.get("bracelet_id", 0)))
			var r_name := _lookup_item_name("rings", fam, int(bonuses.get("ring_id", 0)))
			var extras: PackedStringArray = []
			if bool(bonuses.get("no_knockback", false)):
				extras.append("防击退")
			if bool(bonuses.get("wing", false)):
				extras.append("天空之翼")
			if float(bonuses.get("hp_drain_per_tick", 0.0)) > 0.0:
				extras.append("流血")
			var av_slot := int(bonuses.get("avatar_id", 1))
			var lines: PackedStringArray = [
				"HP %+.0f | MP %+.0f" % [float(bonuses.get("hp_bonus", 0.0)), float(bonuses.get("mp_bonus", 0.0))],
				"移速 %+.1f | 固伤 %+.0f" % [float(bonuses.get("move_speed", 0.0)), float(bonuses.get("flat_hit_damage", 0.0))],
				"武器: %s" % _short_label(w_name, 8),
				"项链: %s" % _short_label(n_name, 8),
				"手镯: %s" % _short_label(b_name, 8),
				"戒指: %s" % _short_label(r_name, 8),
				"时装: %s" % ("默认" if av_slot <= 1 else "槽位#%d" % av_slot),
			]
			if not extras.is_empty():
				lines.append("特效: " + "/".join(extras))
			stats_lbl.text = "\n".join(lines)
		for tab_i in range(2, 9):
			var tbtn := left_wing.get_node_or_null("UnifiedTab_%d" % tab_i) as Button
			if tbtn != null:
				tbtn.modulate = Color(1.0, 0.92, 0.5, 1.0) if tab_i == unified_tab else Color(0.86, 0.88, 0.95, 1.0)

	var is_weapon := unified_tab <= 5
	var weapon_fam := "crt_%d" % (unified_tab - 2) if is_weapon else ""
	var orn_kind: String = str(["necklaces", "bracelets", "rings"][unified_tab - 6]) if not is_weapon else ""
	var cat_key := "weapons" if is_weapon else orn_kind
	var items := get_unified_items(unified_tab)
	var inv: Dictionary = profile.get("inventory", {})
	var eq: Dictionary = profile.get("equipment", {})
	var grid := panel.get_node_or_null("ItemGridOverlay") as Control
	var hide_grid_for_native_popup := (current_page == 8 and bool(state.get("ring_popup", false)))
	if grid != null:
		grid.visible = not hide_grid_for_native_popup
		if grid.visible:
			for i in range(9):
				var sbtn := grid.get_node_or_null("USlot_%d" % i) as Button
				if sbtn == null:
					continue
				if i >= items.size():
					sbtn.visible = false
					continue
				# On native warehouse_8 Rings view, let Flash OwnedRing handle slot 0 (haring) directly when owned.
				if current_page == 8 and unified_tab == 8 and i == 0 and int(inv.get("haring", 0)) == 1:
					sbtn.visible = false
					continue
				sbtn.visible = true
				var it: Dictionary = items[i]
				var flag := str(it.get("flag", ""))
				var slot_id := int(it.get("slot", 0))
				var owned := int(inv.get(flag, 0)) == 1
				var equipped := false
				if is_weapon:
					equipped = int(eq.get("weapons", {}).get(weapon_fam, 0)) == slot_id
				else:
					for fam_k: String in Progression.SUPPORTED_CHARACTERS:
						if int(eq.get(orn_kind, {}).get(fam_k, 0)) == slot_id:
							equipped = true
				var ic := sbtn.get_node_or_null("Icon") as TextureRect
				if ic != null:
					ic.texture = _load_act08_icon(int(it.get("icon_sprite", 0)))
					ic.modulate = Color.WHITE if (owned or equipped) else Color(0.35, 0.35, 0.4, 0.55)
				var nl := sbtn.get_node_or_null("NameLabel") as Label
				if nl != null:
					nl.text = str(it.get("name", ""))
				var sl := sbtn.get_node_or_null("StateLabel") as Label
				if sl != null:
					if equipped and not owned:
						sl.text = "已装备"
						sl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
					elif equipped and owned:
						sl.text = "已装备"
						sl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
					elif owned:
						sl.text = "点击装备"
						sl.add_theme_color_override("font_color", Color(0.65, 0.95, 0.65))
					else:
						sl.text = "未持有"
						sl.add_theme_color_override("font_color", Color(0.58, 0.58, 0.64))
				sbtn.disabled = not owned
				sbtn.tooltip_text = "%s\n%s" % [str(it.get("name", "")), str(it.get("desc", ""))]

	var right_wing := panel.get_node_or_null("RightWing") as Control
	if right_wing != null:
		var cat_dict := Progression.catalog()
		for fi in range(4):
			var fam_id := "crt_%d" % fi
			var eq_btn := right_wing.get_node_or_null("UEquip_" + fam_id) as Button
			if eq_btn == null:
				continue
			var eq_slot := int(eq.get(cat_key, {}).get(fam_id, 0))
			var eq_item: Dictionary = {}
			if eq_slot > 0:
				var lookup: Array = cat_dict.get("weapons", {}).get(fam_id, []) if is_weapon else cat_dict.get(orn_kind, [])
				for row: Dictionary in lookup:
					if int(row.get("slot", -1)) == eq_slot:
						eq_item = row
						break
			var eic := eq_btn.get_node_or_null("Icon") as TextureRect
			var enm := eq_btn.get_node_or_null("EqName") as Label
			if eq_item.is_empty():
				if eic != null:
					eic.texture = null
				if enm != null:
					enm.text = "无"
				eq_btn.disabled = true
				eq_btn.tooltip_text = "未装备"
			else:
				if eic != null:
					eic.texture = _load_act08_icon(int(eq_item.get("icon_sprite", 0)))
				if enm != null:
					enm.text = str(eq_item.get("name", ""))
				eq_btn.disabled = false
				eq_btn.tooltip_text = "点击卸下：%s\n%s" % [str(eq_item.get("name", "")), str(eq_item.get("desc", ""))]

		var choice_box := right_wing.get_node_or_null("OrnamentChoiceBox") as Control
		if choice_box != null:
			choice_box.visible = not _pending_ornament.is_empty()
			if choice_box.visible:
				var pend_item: Dictionary = _pending_ornament.get("item", {})
				var clbl := choice_box.get_node_or_null("ChoiceLabel") as Label
				if clbl != null:
					clbl.text = "装备：%s" % str(pend_item.get("name", "饰品"))
				var crt0_only := bool(pend_item.get("crt0_only", false))
				var crt1_only := bool(pend_item.get("crt1_only", false))
				for fi in range(4):
					var cbtn := choice_box.get_node_or_null("UChoose_crt_%d" % fi) as Button
					if cbtn != null:
						cbtn.disabled = (crt0_only and fi != 0) or (crt1_only and fi != 1)
		var st_lbl := right_wing.get_node_or_null("StatusLabel") as Label
		if st_lbl != null:
			st_lbl.text = str(state.get("status", ""))


func _handle_unified_pressed(ukey: String, _button: BaseButton) -> void:
	if ukey == "open_full_warehouse":
		intent.emit("open_full_warehouse", "intermission")
		return
	if ukey.begins_with("unified_tab_"):
		var tab_idx := clampi(int(ukey.trim_prefix("unified_tab_")), 2, 8)
		set_unified_tab(tab_idx)
		intent.emit("storage_unified_tab", tab_idx)
		return
	if ukey.begins_with("uslot_"):
		var slot_idx := int(ukey.trim_prefix("uslot_"))
		var items := get_unified_items(unified_tab)
		if slot_idx < 0 or slot_idx >= items.size():
			return
		var it: Dictionary = items[slot_idx]
		if unified_tab <= 5:
			var fam := "crt_%d" % (unified_tab - 2)
			intent.emit("storage_equip_item", {
				"category": "weapons",
				"family": fam,
				"slot": int(it.get("slot", 0)),
				"item_id": str(it.get("id", "")),
				"flag": str(it.get("flag", "")),
				"name": str(it.get("name", "")),
			})
		else:
			var orn_kind: String = str(["necklaces", "bracelets", "rings"][unified_tab - 6])
			_pending_ornament = {"category": orn_kind, "item": it}
			_refresh_unified_warehouse()
			buttons.clear()
			unified_buttons.clear()
			_collect(_active_page)
			intent.emit("storage_ornament_choose", {
				"category": orn_kind,
				"slot": int(it.get("slot", 0)),
				"item_id": str(it.get("id", "")),
			})
		return
	if ukey.begins_with("uchoose_crt_"):
		var target_fam := ukey.trim_prefix("uchoose_")
		if not _pending_ornament.is_empty():
			var orn_kind := str(_pending_ornament.get("category", "rings"))
			var it: Dictionary = _pending_ornament.get("item", {})
			_pending_ornament.clear()
			_refresh_unified_warehouse()
			buttons.clear()
			unified_buttons.clear()
			_collect(_active_page)
			intent.emit("storage_equip_item", {
				"category": orn_kind,
				"family": target_fam,
				"slot": int(it.get("slot", 0)),
				"item_id": str(it.get("id", "")),
				"flag": str(it.get("flag", "")),
				"name": str(it.get("name", "")),
			})
		return
	if ukey == "uchoose_cancel":
		_pending_ornament.clear()
		_refresh_unified_warehouse()
		buttons.clear()
		unified_buttons.clear()
		_collect(_active_page)
		intent.emit("storage_ornament_cancel", null)
		return
	if ukey.begins_with("uequip_"):
		var target_fam := ukey.trim_prefix("uequip_")
		var cat_key := "weapons" if unified_tab <= 5 else str(["necklaces", "bracelets", "rings"][unified_tab - 6])
		intent.emit("storage_unequip_item", {
			"category": cat_key,
			"family": target_fam,
		})
		return

func _update_settings() -> void:
	var settings: Dictionary = state.get("settings",{})
	var percent := float(settings.get("volume",0.8))*100.0
	var displayed := 100
	for value: int in [0,25,50,75]:
		if percent == value:displayed = value
	if volume_textures.size() == 5:volume_sprite.texture = volume_textures[displayed/25]
	for value: int in [0,25,50,75,100]:buttons["volume_"+str(value)].tooltip_text = "设为%d%%（当前%s%%）" % [value,str(snappedf(percent,0.01))]
	for key: String in checkbox_sprites:
		var checked := bool(settings.get(key,false))
		var textures: Array[Texture2D] = auto_save_textures if key == "auto_save" else auto_quality_textures
		if textures.size() == 2:checkbox_sprites[key].texture = textures[1 if checked else 0]
		if checkbox_frame_offsets.size() == 2:checkbox_sprites[key].offset = checkbox_frame_offsets[1 if checked else 0]
		buttons[key].set_meta("source_checked",checked)
		buttons[key].tooltip_text = ("关闭自动保存" if checked else "开启自动保存") if key == "auto_save" else QUALITY_NOTICE

func show_dropdown(snapshot: Dictionary) -> void:
	_reset_owned()
	state = snapshot.duplicate(true)
	current_page = 1
	_dropdown_active = true
	dropdown_frame = 2
	_draw_dropdown()
	set_process(true)

func _draw_dropdown() -> void:
	if dropdown_frame == 7 and _drawn_dropdown_frame == 6 and _active_page != null:
		buttons.dropdown_top.disabled = false
		buttons.dropdown_top.tooltip_text = "收起菜单"
		_drawn_dropdown_frame = 7
		return
	if _active_page != null:_active_page.visible = false
	buttons.clear()
	# Source6 and stopped7 retain the same native button instances and held press.
	var page := 6 if dropdown_frame == 7 else dropdown_frame
	if not _activate("dropdown_"+str(page)):return
	_drawn_dropdown_frame = dropdown_frame
	buttons.dropdown_top.disabled = dropdown_frame not in [1,7]
	buttons.dropdown_top.tooltip_text = "收起菜单" if dropdown_frame == 7 else "展开菜单"

func _pressed(button: BaseButton) -> void:
	if button.disabled:return
	if button.has_meta("unified_key"):
		_handle_unified_pressed(str(button.get_meta("unified_key", "")), button)
		return
	var key := str(button.get_meta("button_key",""))
	if "intent_action" in button and not str(button.get("intent_action")).is_empty():
		var payload: Variant = button.get("intent_payload")
		intent.emit(str(button.get("intent_action")), payload.get("value") if payload is Dictionary else null)
		return
	if key == "dropdown_top":
		if dropdown_frame == 7:dropdown_frame = 8
		elif dropdown_frame == 1:dropdown_frame = 2
		else:return
		_clock.reset()
		_draw_dropdown()
		return
	if key.begins_with("volume_"):
		intent.emit("volume",float(key.trim_prefix("volume_"))/100.0)
	elif key == "auto_save":intent.emit("auto_save",not bool(state.get("settings",{}).get("auto_save",false)))
	elif key.begins_with("dropdown_"):intent.emit("menu_page",{"dropdown_settings":6,"dropdown_actions":3,"dropdown_keys":2}[key])
	elif key == "warehouse_close":intent.emit("storage_close",null)
	elif key in ["warehouse_weapons","warehouse_rings","warehouse_crt1_rings","warehouse_crt2_rings","warehouse_crt3_rings","warehouse_crt4_rings","warehouse_crt5_rings"]:
		var character := str(state.get("profile",{}).get("selection",{}).get("character_id","crt_0"))
		var crt_num := character.trim_prefix("crt_")
		var weapon_page := clampi(2 + (int(crt_num) if crt_num.is_valid_int() else 0), 2, 7)
		intent.emit("storage_page",weapon_page if key == "warehouse_weapons" else 8)
	elif key in ["ring_owned","ring_cancel"]:intent.emit("storage_ring_choose",key == "ring_owned")
	elif key.begins_with("ring_equip_crt"):intent.emit("storage_action",{"operation":"equip","character_id":"crt_"+key.right(1)})
	elif key.begins_with("ring_unequip_crt_"):intent.emit("storage_action",{"operation":"unequip","character_id":"crt_"+key.right(1)})
	elif key.ends_with("retry"):intent.emit("retry",null)
	elif key.ends_with("return"):intent.emit("source_leave",null)
	elif key == "close":intent.emit("resume",null)

func _process(delta: float) -> void:
	if not _dropdown_active:return
	for tick in range(_clock.consume(delta)):
		if dropdown_frame in [1,7]:continue
		dropdown_frame += 1
		if dropdown_frame >= 13:
			dropdown_frame = 1
			_dropdown_active = false
			set_process(false)
			visible = false
			intent.emit("resume",null)
			break
		_draw_dropdown()

func _fail(message: String) -> void:
	errors.append(message)
	push_error(message)

func _show_error() -> void:
	var label := get_node_or_null("Error") as Label
	if label == null:return
	label.text = "菜单资源无法显示：\n"+"\n".join(errors)
	label.visible = true
	visible = true
