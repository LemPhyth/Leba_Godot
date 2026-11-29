class_name ExSkillCatalog
extends RefCounted
## 1:1 original SWF catalog of all 16 HUD-slotted EX / 2nd-Awakening / Weapon-EX / Master-EX skills
## plus crt_3 w3 Sword Wave Draw (6124 f59..89 + 1267/1311).

const HUD_ICONS_TRES := "res://generated/animations/ex_skills/ex_hud_icons.tres"

const CUTIN_ANIMATIONS := {
	0: "",  # Resolved via battle.database.assets.animations["hud_y_cutin"] (ACT02 catalog)
	1: "res://generated/animations/hud_crt1_t_cutin.tres",
	2: "res://generated/animations/hud_crt2_r_cutin.tres",
	3: "res://generated/animations/hud_crt3_e_cutin.tres",
}

const SKILLS := {
	# ================= CRT 0 (弹药专家 Spitfire) =================
	"crt0_flying_c4": {
		"id": "crt0_flying_c4", "crt": 0, "category": "ex",
		"input": "skill_b", "hud_sprite_id": 4092, "source_sprite_id": 4777,
		"display_name": "飞翔 C4",
		"inventory_flag": "sk_flying_c4", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 0, "detonate_cube_cost": 2,
		"cooldown_frames": 620, "max_charges": 5,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic5", "basic6"],
		"invincible_all": false,
		"prefab": "res://scenes/effects/ex_skills/crt0_flying_c4.tscn",
	},
	"crt0_supernova": {
		"id": "crt0_supernova", "crt": 0, "category": "awaken2",
		"input": "skill_space", "hud_sprite_id": 4110, "source_sprite_id": 4668,
		"display_name": "超新星核爆",
		"inventory_flag": "sk_awaken2_crt0", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 30.0, "hp_cost": 0.0, "cube_cost": 10,
		"cooldown_frames": 402, "awaken2_hold_cd": true,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic5", "basic6"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt0_supernova.tscn",
	},
	"crt0_m61_mine": {
		"id": "crt0_m61_mine", "crt": 0, "category": "weapon_ex",
		"input": "skill_ex_shift", "hud_sprite_id": 4088, "source_sprite_id": 6010,
		"display_name": "M-61 地雷解放",
		"inventory_flag": "", "weapon_slot": 3, "master_flag": "",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 0,
		"cooldown_frames": 301,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic5", "basic6"],
		"invincible_all": false,
		"prefab": "res://scenes/effects/ex_skills/crt0_m61_mine.tscn",
	},
	"crt0_danger_close": {
		"id": "crt0_danger_close", "crt": 0, "category": "master_ex",
		"input": "skill_ex_ctrl", "hud_sprite_id": 4103, "source_sprite_id": 6010,
		"display_name": "危险逼近",
		"inventory_flag": "", "weapon_slot": 0, "master_flag": "master_crt0",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 3,
		"cooldown_frames": 800,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic5", "basic6"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt0_danger_close.tscn",
	},

	# ================= CRT 1 (漫游枪手 Ranger) =================
	"crt1_ultimate_multi_hs": {
		"id": "crt1_ultimate_multi_hs", "crt": 1, "category": "ex",
		"input": "skill_b", "hud_sprite_id": 4151, "source_sprite_id": 5114,
		"display_name": "极限多重爆头",
		"inventory_flag": "sk_ultimate_multi_hs", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 2,
		"cooldown_frames": 701,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic4", "basic5", "skill", "skill_a", "skill_d"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt1_ultimate_multi_hs.tscn",
	},
	"crt1_seventh_flow": {
		"id": "crt1_seventh_flow", "crt": 1, "category": "awaken2",
		"input": "skill_space", "hud_sprite_id": 4172, "source_sprite_id": 5073,
		"display_name": "第七翼动",
		"inventory_flag": "sk_awaken2_crt1", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 30.0, "hp_cost": 0.0, "cube_cost": 10,
		"cooldown_frames": 402, "awaken2_hold_cd": true,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic4", "basic5", "skill", "skill_a", "skill_d"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt1_seventh_flow.tscn",
	},
	"crt1_ex_air_raid": {
		"id": "crt1_ex_air_raid", "crt": 1, "category": "weapon_ex",
		"input": "skill_ex_shift", "hud_sprite_id": 4155, "source_sprite_id": 4954,
		"display_name": "EX 浮空截击",
		"inventory_flag": "", "weapon_slot": 3, "master_flag": "",
		"mp_cost": 4.0, "hp_cost": 0.0, "cube_cost": 0,
		"cooldown_frames": 188,
		"allowed_states": ["skill", "skill_d", "d_follow"],
		"requires_d_state_strict": true,
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt1_ex_air_raid.tscn",
	},
	"crt1_fast_draw": {
		"id": "crt1_fast_draw", "crt": 1, "category": "master_ex",
		"input": "skill_ex_ctrl", "hud_sprite_id": 4165, "source_sprite_id": 4917,
		"display_name": "疾风骤雨",
		"inventory_flag": "", "weapon_slot": 0, "master_flag": "master_crt1",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 3,
		"cooldown_frames": 800,
		"allowed_states": ["idle", "move", "basic", "basic2", "basic3", "basic4", "basic5", "skill", "skill_a", "skill_d"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt1_fast_draw.tscn",
	},

	# ================= CRT 2 (狂战士 Berserker) =================
	"crt2_burst_fury": {
		"id": "crt2_burst_fury", "crt": 2, "category": "ex",
		"input": "skill_b", "hud_sprite_id": 4209, "source_sprite_id": 5361,
		"display_name": "血气爆发",
		"inventory_flag": "sk_burst_fury", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 2,
		"cooldown_frames": 550,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3", "basic4"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt2_burst_fury.tscn",
	},
	"crt2_blood_riven": {
		"id": "crt2_blood_riven", "crt": 2, "category": "awaken2",
		"input": "skill_space", "hud_sprite_id": 4227, "source_sprite_id": 6007,
		"display_name": "血魔弑天",
		"inventory_flag": "sk_awaken2_crt2", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 30.0, "hp_cost": 0.0, "cube_cost": 10,
		"cooldown_frames": 405, "awaken2_hold_cd": true,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3", "basic4"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt2_blood_riven.tscn",
	},
	"crt2_ex_soul_capture": {
		"id": "crt2_ex_soul_capture", "crt": 2, "category": "weapon_ex",
		"input": "skill_ex_shift", "hud_sprite_id": 4213, "source_sprite_id": 5313,
		"display_name": "EX 灭魂之手",
		"inventory_flag": "", "weapon_slot": 3, "master_flag": "",
		"mp_cost": 4.0, "hp_cost": 0.0, "cube_cost": 1,
		"cooldown_frames": 375,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3", "basic4"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt2_ex_soul_capture.tscn",
	},
	"crt2_blood_boom": {
		"id": "crt2_blood_boom", "crt": 2, "category": "master_ex",
		"input": "skill_ex_ctrl", "hud_sprite_id": 4221, "source_sprite_id": 5361,
		"display_name": "血爆",
		"inventory_flag": "", "weapon_slot": 0, "master_flag": "master_crt2",
		"mp_cost": 0.0, "hp_cost": 8.0, "cube_cost": 3,
		"cooldown_frames": 800,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3", "basic4"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt2_blood_boom.tscn",
	},

	# ================= CRT 3 (剑魂 Blade Master) =================
	"crt3_extreme_draw": {
		"id": "crt3_extreme_draw", "crt": 3, "category": "ex",
		"input": "skill_b", "hud_sprite_id": 4276, "source_sprite_id": 6333,
		"display_name": "极·拔刀斩",
		"inventory_flag": "sk_extreme_draw", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 6.0, "hp_cost": 0.0, "cube_cost": 2,
		"cooldown_frames": 559,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3"],
		"invincible_all": false,
		"invincible_frames": [16, 24],
		"prefab": "res://scenes/effects/ex_skills/crt3_extreme_draw.tscn",
	},
	"crt3_igi": {
		"id": "crt3_igi", "crt": 3, "category": "awaken2",
		"input": "skill_space", "hud_sprite_id": 4288, "source_sprite_id": 6155,
		"display_name": "极神剑术·万剑归宗",
		"inventory_flag": "sk_awaken2_crt3", "weapon_slot": 0, "master_flag": "",
		"mp_cost": 20.0, "hp_cost": 0.0, "cube_cost": 10,
		"phase2_mp_cost": 20.0,
		"cooldown_frames": 402, "awaken2_hold_cd": true,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt3_igi.tscn",
	},
	"crt3_charge_burst": {
		"id": "crt3_charge_burst", "crt": 3, "category": "weapon_ex",
		"input": "skill_ex_shift", "hud_sprite_id": 4272, "source_sprite_id": 6328,
		"display_name": "破军斩龙击",
		"inventory_flag": "", "weapon_slot": 5, "master_flag": "",
		"mp_cost": 5.0, "hp_cost": 0.0, "cube_cost": 0,
		"cooldown_frames": 405,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt3_charge_burst.tscn",
	},
	"crt3_w3_sword_wave": {
		"id": "crt3_w3_sword_wave", "crt": 3, "category": "weapon_ex",
		"input": "skill_ex_shift", "hud_sprite_id": 4272, "source_sprite_id": 6124,
		"display_name": "剑气拔刀斩",
		"inventory_flag": "", "weapon_slot": 3, "master_flag": "",
		"mp_cost": 5.0, "hp_cost": 0.0, "cube_cost": 0,
		"cooldown_frames": 180,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3"],
		"invincible_all": false,
		"prefab": "res://scenes/effects/ex_skills/crt3_w3_sword_wave.tscn",
	},
	"crt3_heart_slayer": {
		"id": "crt3_heart_slayer", "crt": 3, "category": "master_ex",
		"input": "skill_ex_ctrl", "hud_sprite_id": 4283, "source_sprite_id": 6124,
		"display_name": "心剑",
		"inventory_flag": "", "weapon_slot": 0, "master_flag": "master_crt3",
		"mp_cost": 7.0, "hp_cost": 0.0, "cube_cost": 3,
		"cooldown_frames": 800,
		"allowed_states": ["idle", "move", "basic", "basic1", "basic2", "basic3"],
		"invincible_all": true,
		"prefab": "res://scenes/effects/ex_skills/crt3_heart_slayer.tscn",
	},
}

const HUD_SLOT_ORDER := {
	0: ["crt0_flying_c4", "crt0_supernova", "crt0_m61_mine", "crt0_danger_close"],
	1: ["crt1_ultimate_multi_hs", "crt1_seventh_flow", "crt1_ex_air_raid", "crt1_fast_draw"],
	2: ["crt2_burst_fury", "crt2_blood_riven", "crt2_ex_soul_capture", "crt2_blood_boom"],
	3: ["crt3_extreme_draw", "crt3_igi", "crt3_charge_burst", "crt3_heart_slayer"],
}


static func get_skill(skill_id: String) -> Dictionary:
	return SKILLS.get(skill_id, {})


static func get_skills_for_crt(crt: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: String in HUD_SLOT_ORDER.get(crt, []):
		out.append(SKILLS[sid])
	return out


static func find_skill_for_input(crt: int, input_key: String, profile: Dictionary) -> Dictionary:
	# Special dual-weapon handling for crt_3 skill_ex_shift:
	# w5 (终极强袭, equipped OR warehouse w_crt3_5==1 OR weaponmaster) -> Charge Burst (4272);
	# w3 (剑气拔刀, equipped OR warehouse w_crt3_3==1) -> Sword Wave Draw (6124 f59..89).
	if crt == 3 and input_key == "skill_ex_shift":
		var inv: Dictionary = profile.get("inventory", {})
		var wid := int(profile.get("equipment", {}).get("weapons", {}).get("crt_3", 0))
		var wm := bool(profile.get("cheats", {}).get("weaponmaster", false))
		if wid == 5 or int(inv.get("w_crt3_5", 0)) >= 1 or wm:
			return SKILLS["crt3_charge_burst"]
		if wid == 3 or int(inv.get("w_crt3_3", 0)) >= 1:
			return SKILLS["crt3_w3_sword_wave"]
		return SKILLS["crt3_charge_burst"]
	if crt == 3 and input_key == "skill_w3_wave":
		return SKILLS["crt3_w3_sword_wave"]
	for sid: String in HUD_SLOT_ORDER.get(crt, []):
		var spec: Dictionary = SKILLS[sid]
		if str(spec.input) == input_key:
			return spec
	return {}


static func is_unlocked(spec: Dictionary, profile: Dictionary) -> bool:
	if spec.is_empty():
		return false
	var inv: Dictionary = profile.get("inventory", {})
	var inv_flag := str(spec.get("inventory_flag", ""))
	if not inv_flag.is_empty():
		return int(inv.get(inv_flag, 0)) >= 1
	var master_flag := str(spec.get("master_flag", ""))
	if not master_flag.is_empty():
		return int(inv.get(master_flag, 0)) >= 1
	var req_weapon := int(spec.get("weapon_slot", 0))
	if req_weapon > 0:
		if bool(profile.get("cheats", {}).get("weaponmaster", false)):
			return true
		var crt_idx := int(spec.crt)
		var fam := "crt_%d" % crt_idx
		var equipped := int(profile.get("equipment", {}).get("weapons", {}).get(fam, 0))
		if equipped == req_weapon:
			return true
		# Original AS2 (4088/4155/4213/4272 frame_1): unlocked when equipped OR owned in warehouse
		var inv_weapon_flag := "w_crt%d_%d" % [crt_idx, req_weapon]
		return int(inv.get(inv_weapon_flag, 0)) >= 1
	return true
