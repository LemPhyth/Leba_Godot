extends Node2D
## Standalone real-GL 550x400 showcase for visual audit of all 4 classes' EX, 2nd Awakening,
## Weapon EX, Master EX, cut-ins, and HUD icons via probe_screenshot.gd.
## Displays 8 distinct compositions across frames 1..32 (capture at frames 4,8,12,16,20,24,28,32).

const Visual = preload("res://scripts/combat/source_sprite.gd")
const HUD_ICONS := preload("res://generated/animations/ex_skills/ex_hud_icons.tres")

const SLIDES := [
	{
		"title": "CRT0 弹药专家 EX & 武器解放 (飞翔C4 / M-61地雷 / 危险逼近)",
		"crt": 0,
		"cutin": "",
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt0_flying_c4.tres", "frame": 22, "pos": Vector2(125, 315), "scale": Vector2(0.85, 0.85)},
			{"tres": "res://generated/animations/ex_skills/ex_crt0_m61_mine_r.tres", "frame": 31, "pos": Vector2(245, 315), "scale": Vector2(0.8, 0.8)},
			{"tres": "res://generated/animations/ex_skills/ex_crt0_danger_strike.tres", "frame": 16, "pos": Vector2(415, 325), "scale": Vector2(0.55, 0.55)},
			{"tres": "res://generated/animations/ex_skills/ex_crt0_danger_aura.tres", "frame": 12, "pos": Vector2(125, 315), "scale": Vector2(0.85, 0.85)},
		],
		"icons": [4092, 4110, 4088, 4103],
	},
	{
		"title": "CRT0 弹药专家 二觉 · 超新星核爆 (4668 + 1305 + 6835 Cut-in)",
		"crt": 0,
		"cutin": "catalog:hud_y_cutin",
		"cutin_frame": 16,
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt0_supernova_cast.tres", "frame": 39, "pos": Vector2(110, 315), "scale": Vector2(0.8, 0.8)},
			{"tres": "res://generated/animations/ex_skills/ex_crt0_supernova_p1.tres", "frame": 60, "pos": Vector2(280, 305), "scale": Vector2(0.55, 0.55)},
		],
		"icons": [4092, 4110, 4088, 4103],
	},
	{
		"title": "CRT1 漫游枪手 EX & 武器解放 (极限多重爆头 / EX浮空截击 / 疾风骤雨)",
		"crt": 1,
		"cutin": "",
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt1_ultimate_hs.tres", "frame": 69, "pos": Vector2(130, 320), "scale": Vector2(0.62, 0.62)},
			{"tres": "res://generated/animations/ex_skills/ex_crt1_ex_air_raid.tres", "frame": 48, "pos": Vector2(300, 330), "scale": Vector2(0.58, 0.58)},
			{"tres": "res://generated/animations/ex_skills/ex_crt1_fast_draw.tres", "frame": 38, "pos": Vector2(430, 315), "scale": Vector2(0.72, 0.72)},
			{"tres": "res://generated/animations/ex_skills/ex_crt1_fast_bullet.tres", "frame": 4, "pos": Vector2(360, 270), "scale": Vector2(0.5, 0.5)},
		],
		"icons": [4151, 4172, 4155, 4165],
	},
	{
		"title": "CRT1 漫游枪手 二觉 · 第七翼动 (5073 + 6835 Cut-in)",
		"crt": 1,
		"cutin": "res://generated/animations/hud_crt1_t_cutin.tres",
		"cutin_frame": 46,
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt1_seventh_flow_p2.tres", "frame": 93, "pos": Vector2(275, 305), "scale": Vector2(0.52, 0.52)},
		],
		"icons": [4151, 4172, 4155, 4165],
	},
	{
		"title": "CRT2 狂战士 EX & 武器解放 (血气爆发 / EX灭魂之手 / 血爆)",
		"crt": 2,
		"cutin": "",
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt2_burst_fury_p1.tres", "frame": 115, "pos": Vector2(125, 320), "scale": Vector2(0.55, 0.55)},
			{"tres": "res://generated/animations/ex_skills/ex_crt2_ex_soul_capture.tres", "frame": 74, "pos": Vector2(280, 320), "scale": Vector2(0.55, 0.55)},
			{"tres": "res://generated/animations/ex_skills/ex_crt2_blood_boom_fx.tres", "frame": 5, "pos": Vector2(430, 310), "scale": Vector2(0.52, 0.52)},
			{"tres": "res://generated/animations/ex_skills/ex_crt2_burst_fury_end.tres", "frame": 8, "pos": Vector2(125, 290), "scale": Vector2(0.55, 0.55)},
		],
		"icons": [4209, 4227, 4213, 4221],
	},
	{
		"title": "CRT2 狂战士 二觉 · 血魔弑天 Lv3 (6007 + 6835 Cut-in)",
		"crt": 2,
		"cutin": "res://generated/animations/hud_crt2_r_cutin.tres",
		"cutin_frame": 78,
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt2_blood_riven_lv3_b.tres", "frame": 241, "pos": Vector2(275, 315), "scale": Vector2(0.32, 0.32)},
		],
		"icons": [4209, 4227, 4213, 4221],
	},
	{
		"title": "CRT3 剑魂 EX & 武器解放 (极·拔刀斩 / 破军斩龙击 / 心剑)",
		"crt": 3,
		"cutin": "",
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt3_extreme_draw.tres", "frame": 68, "pos": Vector2(105, 315), "scale": Vector2(0.65, 0.65)},
			{"tres": "res://generated/animations/ex_skills/ex_crt3_extreme_wave_r.tres", "frame": 36, "pos": Vector2(215, 305), "scale": Vector2(0.62, 0.62)},
			{"tres": "res://generated/animations/ex_skills/ex_crt3_charge_burst.tres", "frame": 40, "pos": Vector2(335, 315), "scale": Vector2(0.58, 0.58)},
			{"tres": "res://generated/animations/ex_skills/ex_crt3_heart_charge_fx.tres", "frame": 17, "pos": Vector2(455, 290), "scale": Vector2(0.75, 0.75)},
		],
		"icons": [4276, 4288, 4272, 4283],
	},
	{
		"title": "CRT3 剑魂 二觉 · 极神剑术·万剑归宗 (5789 + 1131 + 534 + 6835 Cut-in)",
		"crt": 3,
		"cutin": "res://generated/animations/hud_crt3_e_cutin.tres",
		"cutin_frame": 110,
		"sprites": [
			{"tres": "res://generated/animations/ex_skills/ex_crt3_igi_array.tres", "frame": 34, "pos": Vector2(130, 315), "scale": Vector2(0.55, 0.55)},
			{"tres": "res://generated/animations/ex_skills/ex_crt3_igi_cast.tres", "frame": 52, "pos": Vector2(130, 315), "scale": Vector2(0.7, 0.7)},
			{"tres": "res://generated/animations/ex_skills/ex_crt3_igi_hold_p4.tres", "frame": 163, "pos": Vector2(330, 290), "scale": Vector2(0.38, 0.38)},
		],
		"icons": [4276, 4288, 4272, 4283],
	},
]

var _frame_counter := 0
var _active_slide := -1
var _stage_container: Node2D
var _hud_container: Node2D
var _title_label: Label


func _ready() -> void:
	_stage_container = get_node("StageSprites") as Node2D
	_hud_container = get_node("HudIcons") as Node2D
	_title_label = get_node("TitleBanner/Label") as Label
	_show_slide(0)


func _process(_delta: float) -> void:
	var slide_idx := clampi(_frame_counter / 4, 0, SLIDES.size() - 1)
	if slide_idx != _active_slide:
		_show_slide(slide_idx)
	_frame_counter += 1


func _show_slide(idx: int) -> void:
	_active_slide = idx
	for child: Node in _stage_container.get_children():
		child.queue_free()
	for child: Node in _hud_container.get_children():
		child.queue_free()

	var slide: Dictionary = SLIDES[idx]
	_title_label.text = str(slide.title)

	# Optional awakening cut-in background portrait at exact 6917 root placement (742.15, 284.6)
	var cutin_path := str(slide.get("cutin", ""))
	if not cutin_path.is_empty():
		var cdef: Dictionary = {}
		if ResourceLoader.exists(cutin_path):
			var csa := ResourceLoader.load(cutin_path)
			if csa != null and csa.has_method("to_runtime"):
				cdef = csa.to_runtime()
		elif cutin_path == "catalog:hud_y_cutin" and FileAccess.file_exists("res://data/asset_catalog.json"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/asset_catalog.json"))
			if parsed is Dictionary and (parsed as Dictionary).get("animations", {}).has("hud_y_cutin"):
				cdef = (parsed as Dictionary).animations["hud_y_cutin"]
		if not cdef.is_empty():
			var cs := Visual.new()
			_stage_container.add_child(cs)
			cs.configure(cdef)
			cs.set_source_frame(int(slide.get("cutin_frame", cdef.frames[0].source_frame)))
			cs.position = Vector2(742.15, 284.6)
			cs.scale = Vector2.ONE
			cs.modulate = Color(1.0, 1.0, 1.0, 0.88)
			cs.z_index = 2

	# Skill sprites at stage coordinates
	var z := 6
	for item: Dictionary in slide.sprites:
		var path := str(item.tres)
		if not ResourceLoader.exists(path):
			continue
		var sa := ResourceLoader.load(path)
		if sa == null or not sa.has_method("to_runtime"):
			continue
		var sp := Visual.new()
		_stage_container.add_child(sp)
		sp.configure(sa.to_runtime())
		var target_f := int(item.frame)
		sp.set_source_frame(target_f)
		sp.position = item.pos as Vector2
		sp.scale = item.scale as Vector2
		sp.z_index = z
		z += 1

	# 4 HUD skill icons along bottom-right bar
	if HUD_ICONS != null:
		var hdef: Dictionary = HUD_ICONS.to_runtime()
		var icons: Array = slide.icons
		for i in range(icons.size()):
			var ic := Visual.new()
			_hud_container.add_child(ic)
			ic.configure(hdef)
			ic.set_source_frame(int(icons[i]))
			ic.position = Vector2(390.0 + float(i) * 40.0, 376.0)
			ic.z_index = 50
