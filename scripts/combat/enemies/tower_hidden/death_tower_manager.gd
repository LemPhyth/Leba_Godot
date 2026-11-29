extends RefCounted
## Death Tower (20 floors: root_73..root_92 -> root_93) and Hidden Stages / True Ending rules manager.
## 1:1 restoration of Flash SWF frame_50, frame_66, frame_68, frame_73..97, DefineSprite_9884/9885,
## DefineButton2_9880, DefineSprite_9614/9588/9587, and _global.car().

const Progression = preload("res://scripts/core/progression.gd")

const TOWER_FLOOR_COUNT := 20
const TOWER_FIRST_ROOT_FRAME := 73
const TOWER_CLEAR_STAGE := "root_93"
const TOWER_BGM_ID := "bgm_9638"
const TOWER_BGM_PATH := "res://assets/audio/tower_hidden/9638.mp3"
const HIDDEN_CONTROL_BGM_ID := "bgm_9411"
const HIDDEN_CONTROL_BGM_PATH := "res://assets/audio/tower_hidden/9411.mp3"

const TOWER_NAN := 6
const TOWER_ENEMY_HP_MULTIPLIER := 1.0
const TOWER_BASE_HP := 200.0
const TOWER_BASE_MP := 200.0
const TOWER_NORMAL_HP_GAIN := 30.0
const TOWER_BIG_HP_GAIN := 50.0
const TOWER_MP_GAIN := 50.0
## Floors 10 (F82), 15 (F87), 19 (F91), 20 (F92) recover +50 HP / +50 MP per original AS2.
const BIG_RECOVER_FLOORS := [10, 15, 19, 20]

## Exact 25 Conqueror's Pot outcomes from DefineSprite_9884 frames 3..27.
const CONQUEROR_POT_REWARDS := {
	3: {"frame": 3, "kind": "cubes", "amount": 1000, "name": "无色小晶块 1000个", "tier": "normal"},
	4: {"frame": 4, "kind": "cubes", "amount": 500, "name": "无色小晶块 500个", "tier": "normal"},
	5: {"frame": 5, "kind": "pama", "amount": 5, "name": "泰拉石 5个", "tier": "normal"},
	6: {"frame": 6, "kind": "pama", "amount": 10, "name": "泰拉石 10个", "tier": "normal"},
	7: {"frame": 7, "kind": "pama", "amount": 15, "name": "泰拉石 15个", "tier": "normal"},
	8: {"frame": 8, "kind": "gold", "amount": 10000, "name": "10000 金币", "tier": "normal"},
	9: {"frame": 9, "kind": "gold", "amount": 20000, "name": "20000 金币", "tier": "normal"},
	10: {"frame": 10, "kind": "gold", "amount": 13000, "name": "13000 金币", "tier": "normal"},
	11: {"frame": 11, "kind": "weapon", "family": "crt_0", "slot": 7, "flag": "w_crt0_7", "name": "大空手枪", "tier": "normal"},
	12: {"frame": 12, "kind": "weapon", "family": "crt_1", "slot": 6, "flag": "w_crt1_6", "name": "米特自旋", "tier": "normal"},
	13: {"frame": 13, "kind": "weapon", "family": "crt_2", "slot": 6, "flag": "w_crt2_6", "name": "格罗姆的遗物", "tier": "normal"},
	14: {"frame": 14, "kind": "weapon", "family": "crt_3", "slot": 7, "flag": "w_crt3_7", "name": "韦德罗斯之剑", "tier": "normal"},
	15: {"frame": 15, "kind": "ornament", "group": "necklaces", "slot": 5, "flag": "n_5", "name": "狙击瞄准镜", "tier": "normal"},
	16: {"frame": 16, "kind": "ornament", "group": "rings", "slot": 4, "flag": "r_4", "name": "黑形之戒 - 血", "tier": "normal"},
	17: {"frame": 17, "kind": "ornament", "group": "bracelets", "slot": 2, "flag": "b_2", "name": "弗雷德的面具", "tier": "rare"},
	18: {"frame": 18, "kind": "ornament", "group": "necklaces", "slot": 3, "flag": "n_3", "name": "血腥之眼", "tier": "rare"},
	19: {"frame": 19, "kind": "weapon", "family": "crt_0", "slot": 8, "flag": "w_crt0_8", "name": "梅斯特的改造手枪RE", "tier": "rare"},
	20: {"frame": 20, "kind": "weapon", "family": "crt_1", "slot": 8, "flag": "w_crt1_8", "name": "复仇左轮 改", "tier": "rare"},
	21: {"frame": 21, "kind": "weapon", "family": "crt_2", "slot": 9, "flag": "w_crt2_9", "name": "火狐 改", "tier": "rare"},
	22: {"frame": 22, "kind": "avatar", "slot": 3, "flag": "av_jarhead", "name": "罐子头", "tier": "rare"},
	23: {"frame": 23, "kind": "ornament", "group": "bracelets", "slot": 8, "flag": "b_8", "name": "绝对领域", "tier": "rare"},
	24: {"frame": 24, "kind": "ornament", "group": "rings", "slot": 8, "flag": "r_8", "name": "瘟疫之戒", "tier": "rare"},
	25: {"frame": 25, "kind": "weapon", "family": "crt_0", "slot": 5, "flag": "w_crt0_5", "name": "普洛斯彼罗", "tier": "epic"},
	26: {"frame": 26, "kind": "weapon", "family": "crt_1", "slot": 5, "flag": "w_crt1_5", "name": "毁灭", "tier": "epic"},
	27: {"frame": 27, "kind": "weapon", "family": "crt_3", "slot": 8, "flag": "w_crt3_8", "name": "主神阿修罗", "tier": "epic"},
}

## Rare-item pity flags counted in DefineSprite_9884/frame_2 divisor:
## rand /= 1 + 마레(w_crt0_8) + 리레(w_crt1_8) + 파레(w_crt2_9) + 항모(av_jarhead) + 퍼실(b_8) + 질반(r_8)
const POT_PITY_FLAGS := ["w_crt0_8", "w_crt1_8", "w_crt2_9", "av_jarhead", "b_8", "r_8"]

const FLOOR_SPECIAL_RULES := {
	5: {"boss": "enemy_9690", "dialogue": "root_77_open", "note": "5层 Boss 杜兰（低血量狂暴）"},
	8: {"dialogue": "root_80_open", "note": "8层 利维登斯双子战"},
	10: {"boss": "enemy_9753", "dialogue": "root_82_open", "awaken_quest_clear": true, "note": "10层 天空骑士 年轻的加德（通关解锁全员觉醒任务2）"},
	13: {"totem_hazard": "fx_8793_totem", "note": "13层 图腾陷阱阵"},
	15: {"nuclear_hazard": "fx_8728_nuke", "dialogue": "root_87_open", "nuke_player_damage": 500.0, "nuke_enemy_damage": 1000.0, "nuke_trigger_frame": 29, "nuke_clear_frame": 40, "note": "15层 核爆倒计时生存层"},
	16: {"boss": "enemy_9336", "note": "16层 千人大将 图奥 复仇战"},
	18: {"boss": "enemy_9398", "note": "18层 天空下方双 Boss"},
	19: {"boss": "enemy_9690", "note": "19层 杜兰精锐混编"},
	20: {"boss": "enemy_9838", "dialogue": "root_92_open", "note": "20层 塔顶 Boss 泰德 雷（HP 8000，量子/尼尔/斯泰尔/卫星射线）"},
}

var active := false
var current_floor := 0
var max_hp := TOWER_BASE_HP
var max_mp := TOWER_BASE_MP
var carried_hp := TOWER_BASE_HP
var carried_mp := TOWER_BASE_MP
var allow_retry := false
var allow_potions := false
var started_msec := 0
var elapsed_msec := 0
var _progression := Progression.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


static func stage_id_for_floor(floor_number: int) -> String:
	if floor_number < 1 or floor_number > TOWER_FLOOR_COUNT:
		return ""
	return "root_%d" % (TOWER_FIRST_ROOT_FRAME + floor_number - 1)


static func floor_for_stage_id(stage_id: String) -> int:
	if not stage_id.begins_with("root_"):
		return 0
	var num_str := stage_id.trim_prefix("root_")
	if not num_str.is_valid_int():
		return 0
	var root_frame := int(num_str)
	if root_frame >= TOWER_FIRST_ROOT_FRAME and root_frame <= TOWER_FIRST_ROOT_FRAME + TOWER_FLOOR_COUNT - 1:
		return root_frame - TOWER_FIRST_ROOT_FRAME + 1
	return 0


static func all_tower_stage_ids() -> Array[String]:
	var out: Array[String] = []
	for floor_idx in range(1, TOWER_FLOOR_COUNT + 1):
		out.append(stage_id_for_floor(floor_idx))
	return out


func ensure_profile_fields(profile: Dictionary) -> void:
	_progression.normalize(profile)
	var prog: Dictionary = profile.progress
	if not prog.has("tower_unlocked"):
		prog["tower_unlocked"] = false
	if not prog.has("tower_highest_floor"):
		prog["tower_highest_floor"] = 0
	if not prog.has("true_ending_stage"):
		prog["true_ending_stage"] = 0
	if not prog.has("ending_type"):
		prog["ending_type"] = 0
	if not prog.has("met_magic_sword"):
		prog["met_magic_sword"] = 0
	if not prog.has("slash_upgrade"):
		prog["slash_upgrade"] = 0


func begin_tower_run(profile: Dictionary, character_id: String, bonus_hp := 0.0, bonus_mp := 0.0) -> Dictionary:
	ensure_profile_fields(profile)
	# Original frame_73/DoAction.as resets _root.진엔딩 = 0 on tower entry so 20F clear goes to F93 Pot.
	profile.progress.true_ending_stage = 0
	var bonuses := _progression.combat_bonuses(profile, character_id)
	var hp_add := bonus_hp if bonus_hp > 0.0 else float(bonuses.get("hp_bonus", 0.0))
	var mp_add := bonus_mp if bonus_mp > 0.0 else float(bonuses.get("mp_bonus", 0.0))
	active = true
	current_floor = 1
	max_hp = maxf(TOWER_BASE_HP, TOWER_BASE_HP + hp_add)
	max_mp = maxf(TOWER_BASE_MP, TOWER_BASE_MP + mp_add)
	carried_hp = max_hp
	carried_mp = max_mp
	allow_retry = false
	allow_potions = false
	started_msec = Time.get_ticks_msec()
	elapsed_msec = 0
	return {
		"active": active,
		"floor": 1,
		"stage_id": stage_id_for_floor(1),
		"nan": TOWER_NAN,
		"enemy_hp_multiplier": TOWER_ENEMY_HP_MULTIPLIER,
		"hp": carried_hp,
		"mp": carried_mp,
		"max_hp": max_hp,
		"max_mp": max_mp,
		"allow_retry": allow_retry,
		"allow_potions": allow_potions,
		"bgm": TOWER_BGM_ID,
		"bgm_path": TOWER_BGM_PATH,
	}


func apply_floor_entry(floor_number: int) -> Dictionary:
	var clamped_floor := clampi(floor_number, 1, TOWER_FLOOR_COUNT)
	current_floor = clamped_floor
	var hp_gain := 0.0
	var mp_gain := 0.0
	if clamped_floor == 1:
		carried_hp = max_hp
		carried_mp = max_mp
	else:
		hp_gain = TOWER_BIG_HP_GAIN if clamped_floor in BIG_RECOVER_FLOORS else TOWER_NORMAL_HP_GAIN
		mp_gain = TOWER_MP_GAIN
		carried_hp = clampf(carried_hp + hp_gain, 1.0, max_hp)
		carried_mp = clampf(carried_mp + mp_gain, 0.0, max_mp)
	return {
		"floor": clamped_floor,
		"stage_id": stage_id_for_floor(clamped_floor),
		"hp": carried_hp,
		"mp": carried_mp,
		"max_hp": max_hp,
		"max_mp": max_mp,
		"hp_gain": hp_gain,
		"mp_gain": mp_gain,
		"nan": TOWER_NAN,
		"enemy_hp_multiplier": TOWER_ENEMY_HP_MULTIPLIER,
		"allow_retry": false,
		"allow_potions": false,
		"bgm": TOWER_BGM_ID,
		"special": FLOOR_SPECIAL_RULES.get(clamped_floor, {}),
	}


func record_floor_clear(profile: Dictionary, floor_number: int, remaining_hp: float, remaining_mp: float, character_id := "") -> Dictionary:
	ensure_profile_fields(profile)
	var clamped_floor := clampi(floor_number, 1, TOWER_FLOOR_COUNT)
	carried_hp = clampf(remaining_hp, 1.0, max_hp)
	carried_mp = clampf(remaining_mp, 0.0, max_mp)
	profile.progress.tower_highest_floor = maxi(int(profile.progress.get("tower_highest_floor", 0)), clamped_floor)
	var cid := character_id if not character_id.is_empty() else str(profile.get("selection", {}).get("character_id", "crt_0"))
	var unlocked_awaken_2 := false
	var unlocked_quest_key := ""
	# Original DefineSprite_9757/frame_3 & frame_83/DoAction.as:
	# Sets awaken_{crt+1}_2 = 1 strictly for the active base character (crt_0..crt_3).
	if clamped_floor == 10 and cid in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		var crt_idx := int(cid.trim_prefix("crt_"))
		var qk := "awaken_%d_2" % (crt_idx + 1)
		if int(profile.quests.get(qk, 0)) == 0:
			profile.quests[qk] = 1
			unlocked_awaken_2 = true
			unlocked_quest_key = qk
	var next_stage := ""
	if clamped_floor < TOWER_FLOOR_COUNT:
		next_stage = stage_id_for_floor(clamped_floor + 1)
	else:
		elapsed_msec = maxi(0, Time.get_ticks_msec() - started_msec)
		next_stage = resolve_f93_entry(profile)
	return {
		"cleared_floor": clamped_floor,
		"carried_hp": carried_hp,
		"carried_mp": carried_mp,
		"unlocked_awaken_2": unlocked_awaken_2,
		"unlocked_quest_key": unlocked_quest_key,
		"next_stage": next_stage,
		"is_tower_finished": clamped_floor == TOWER_FLOOR_COUNT,
	}


func on_tower_defeat() -> Dictionary:
	# Original DefineSprite_6917 f5: if (_root.nan == 6) _root.gotoAndStop(1); (no retry allowed)
	var failed_floor := current_floor
	active = false
	current_floor = 0
	return {
		"failed_floor": failed_floor,
		"allow_retry": false,
		"next_screen": "title",
		"message": "死亡之塔挑战失败（禁止原地复活），已返回主界面。",
	}


func format_clear_time(msec := -1) -> String:
	var total_ms := elapsed_msec if msec < 0 else msec
	var total_cs := int(total_ms / 10)
	var cs := total_cs % 100
	var total_sec := int(total_cs / 100)
	var sec := total_sec % 60
	var mins := int(total_sec / 60)
	return "%02d分 %02d秒 %02d" % [mins, sec, cs]


## Exact F93 entry routing from frame_93/DoAction.as:
## if (_root.진엔딩 > 0) nextFrame(); -> root_94 (Control Room), else stay on root_93 (Tower Clear).
func resolve_f93_entry(profile: Dictionary) -> String:
	ensure_profile_fields(profile)
	if int(profile.progress.get("true_ending_stage", 0)) > 0:
		return "root_94"
	return TOWER_CLEAR_STAGE


## Exact naked-clear check from DefineButton2_9880 (Tower Clear confirm button).
func is_naked_tower_clear(profile: Dictionary, character_id: String) -> bool:
	ensure_profile_fields(profile)
	if character_id in ["crt_4", "crt_5"]:
		return true
	if character_id not in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		return false
	var eq: Dictionary = profile.equipment
	var avatar_slot := int(eq.avatars.get(character_id, 1))
	var weapon_slot := int(eq.weapons.get(character_id, 0))
	var neck_slot := int(eq.necklaces.get(character_id, 0))
	var brace_slot := int(eq.bracelets.get(character_id, 0))
	var ring_slot := int(eq.rings.get(character_id, 0))
	return avatar_slot == 1 and weapon_slot == 0 and neck_slot == 0 and brace_slot == 0 and ring_slot == 0


func count_pot_pity_items(profile: Dictionary) -> int:
	ensure_profile_fields(profile)
	var count := 0
	for flag: String in POT_PITY_FLAGS:
		if int(profile.inventory.get(flag, 0)) > 0:
			count += 1
	return count


## Exact Conqueror's Pot roll from DefineSprite_9884/frame_2/PlaceObject2_3373_16.
## Passing rng_value in [0.0, 1.0) and normal_pick in [0, 13] allows deterministic testing.
func roll_conqueror_pot(profile: Dictionary, character_id: String, rng_value := -1.0, normal_pick := -1) -> Dictionary:
	ensure_profile_fields(profile)
	var raw_rand := rng_value if rng_value >= 0.0 else _rng.randf()
	var divisor := float(1 + count_pot_pity_items(profile))
	var rand := raw_rand / divisor
	var frame_id := 3
	if rand < 0.01:
		match character_id:
			"crt_0":
				frame_id = 25
			"crt_1":
				frame_id = 26
			"crt_3":
				frame_id = 27
			_:
				var epic_idx := (normal_pick % 3) if normal_pick >= 0 else _rng.randi_range(0, 2)
				frame_id = 25 + epic_idx
	elif rand < 0.02:
		frame_id = 22
	elif rand < 0.03:
		frame_id = 24
	elif rand < 0.04:
		frame_id = 23
	elif rand < 0.05:
		frame_id = 21
	elif rand < 0.06:
		frame_id = 20
	elif rand < 0.07:
		frame_id = 19
	elif rand < 0.08:
		frame_id = 18
	elif rand < 0.09:
		frame_id = 17
	else:
		var pick := clampi(normal_pick, 0, 13) if normal_pick >= 0 else _rng.randi_range(0, 13)
		frame_id = 3 + pick
	var reward: Dictionary = CONQUEROR_POT_REWARDS[frame_id].duplicate(true)
	reward["effective_roll"] = rand
	reward["pity_divisor"] = divisor
	return reward


func apply_conqueror_pot_reward(profile: Dictionary, reward: Dictionary) -> Dictionary:
	ensure_profile_fields(profile)
	var kind := str(reward.get("kind", ""))
	var granted := true
	match kind:
		"cubes":
			if not _progression.is_infinite_currency(profile):
				profile.progress.clear_cubes = mini(999999, int(profile.progress.clear_cubes) + int(reward.get("amount", 0)))
		"pama":
			if not _progression.is_infinite_currency(profile):
				profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + int(reward.get("amount", 0)))
		"gold":
			if not _progression.is_infinite_currency(profile):
				profile.progress.gold = int(profile.progress.gold) + int(reward.get("amount", 0))
		"weapon":
			var fam := str(reward.get("family", ""))
			var slot := int(reward.get("slot", 0))
			var flag := str(reward.get("flag", ""))
			if int(profile.equipment.weapons.get(fam, 0)) != slot:
				profile.inventory[flag] = 1
			else:
				granted = false
		"ornament":
			var grp := str(reward.get("group", ""))
			var slot := int(reward.get("slot", 0))
			var flag := str(reward.get("flag", ""))
			var equipped_anywhere := false
			for fam: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
				if int(profile.equipment[grp].get(fam, 0)) == slot:
					equipped_anywhere = true
					break
			if not equipped_anywhere:
				profile.inventory[flag] = 1
			else:
				granted = false
		"avatar":
			var flag := str(reward.get("flag", ""))
			var equipped_jar := (
				int(profile.equipment.avatars.get("crt_0", 1)) == 3
				or int(profile.equipment.avatars.get("crt_1", 1)) == 5
				or int(profile.equipment.avatars.get("crt_2", 1)) == 5
				or int(profile.equipment.avatars.get("crt_3", 1)) == 5
			)
			if not equipped_jar:
				profile.inventory[flag] = 1
			else:
				granted = false
	_progression.refresh_quests(profile)
	return {"ok": true, "granted": granted, "reward": reward}


## Exact confirm button settlement from DefineButton2_9880 (root_93).
func complete_tower_clear(profile: Dictionary, character_id: String) -> Dictionary:
	ensure_profile_fields(profile)
	active = false
	current_floor = 0
	profile.progress.tower_clears = int(profile.progress.get("tower_clears", 0)) + 1
	var naked := is_naked_tower_clear(profile, character_id)
	var triggered_naked_quest := false
	if naked and int(profile.quests.get("daily_3", 0)) == 0:
		profile.quests.daily_3 = 1
		triggered_naked_quest = true
	_progression.refresh_quests(profile)
	var triggered_30_quest := int(profile.quests.get("daily_2", 0)) == 1
	return {
		"tower_clears": int(profile.progress.tower_clears),
		"naked_clear": naked,
		"daily_3_triggered": triggered_naked_quest,
		"daily_2_ready": triggered_30_quest,
		"next_screen": "title",
	}


## ============================================================================
## Hidden Stages (F50, F66, F68, F94, F95, F96) & True Ending (F97)
## ============================================================================

## Exact _global.car() password/Xiaozhiche trigger -> enters Control Room / Airship Crash cutscene (F95).
static func car_password_trigger(command_text := "car") -> Dictionary:
	var cleaned := command_text.strip_edges().to_lower()
	if cleaned in ["car", "car()", "_global.car", "_global.car()"]:
		return {
			"accepted": true,
			"stage_id": "root_95",
			"next_stage": "root_96",
			"control_room_stage": "root_94",
			"source": "res/scripts/frame_1/DoAction.as:_global.car -> _root.gotoAndStop(95)",
		}
	return {"accepted": false, "stage_id": ""}


static func nan_from_difficulty(difficulty_id: String) -> int:
	match difficulty_id:
		"expert":
			return 0
		"master":
			return 1
		"king":
			return 2
		"slayer":
			return 3
		"beast":
			return 4
		"tower":
			return 6
		_:
			return 0


## Exact per-stage Boss drop formulas from original SWF AS2:
## - root_66 (9336 -> n_2 왕가):   nan<4: 0.02 + nan*0.01;     nan==4: 0.02 + moretb*0.01
## - root_68 (9398 -> b_6 패팔):   nan<4: 0.01 + nan*0.01;     nan==4: 0.01 + moretb*0.01
## - root_94 (9962 -> r_6 패반):   nan<4: 0.016 + nan*0.002;   nan==4: 0.016 + moretb*0.002
## - root_96 (10008 -> w_crt2_5):  nan<4: 0.002 + nan*0.002;   nan==4: 0.022 + moretb*0.002
const HIDDEN_BOSS_DROPS := {
	"root_66": {"flag": "n_2", "kind": "ornament", "group": "necklaces", "slot": 2, "base": 0.02, "step": 0.01, "beast_base": 0.02, "beast_step": 0.01},
	"root_68": {"flag": "b_6", "kind": "ornament", "group": "bracelets", "slot": 6, "base": 0.01, "step": 0.01, "beast_base": 0.01, "beast_step": 0.01},
	"root_94": {"flag": "r_6", "kind": "ornament", "group": "rings", "slot": 6, "base": 0.016, "step": 0.002, "beast_base": 0.016, "beast_step": 0.002},
	"root_96": {"flag": "w_crt2_5", "kind": "weapon", "family": "crt_2", "slot": 5, "base": 0.002, "step": 0.002, "beast_base": 0.022, "beast_step": 0.002},
}


func compute_hidden_boss_drop_chance(stage_id: String, difficulty_id: String, moretb := 0) -> float:
	if not HIDDEN_BOSS_DROPS.has(stage_id):
		return 0.0
	var cfg: Dictionary = HIDDEN_BOSS_DROPS[stage_id]
	var nan := nan_from_difficulty(difficulty_id)
	if nan == 4:
		return float(cfg.beast_base) + float(moretb) * float(cfg.beast_step)
	return float(cfg.base) + float(nan) * float(cfg.step)


func _already_owns_drop(profile: Dictionary, cfg: Dictionary) -> bool:
	var flag := str(cfg.flag)
	if int(profile.inventory.get(flag, 0)) > 0:
		return true
	var kind := str(cfg.get("kind", ""))
	if kind == "weapon":
		return int(profile.equipment.weapons.get(str(cfg.family), 0)) == int(cfg.slot)
	if kind == "ornament":
		var grp := str(cfg.group)
		var slot := int(cfg.slot)
		for fam: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
			if int(profile.equipment[grp].get(fam, 0)) == slot:
				return true
	return false


func _check_hidden_stage_drop(profile: Dictionary, stage_id: String, difficulty_id: String, rng_value: float) -> String:
	if not HIDDEN_BOSS_DROPS.has(stage_id):
		return ""
	var cfg: Dictionary = HIDDEN_BOSS_DROPS[stage_id]
	if _already_owns_drop(profile, cfg):
		return ""
	var moretb := int(profile.get("cheats", {}).get("moretb", 0))
	var chance := compute_hidden_boss_drop_chance(stage_id, difficulty_id, moretb)
	if rng_value < chance:
		var flag := str(cfg.flag)
		profile.inventory[flag] = 1
		return flag
	return ""


func apply_hidden_stage_clear(profile: Dictionary, stage_id: String, difficulty_id := "expert", rng_value := -1.0) -> Dictionary:
	ensure_profile_fields(profile)
	var roll := rng_value if rng_value >= 0.0 else _rng.randf()
	var result := {"stage_id": stage_id, "next_stage": "", "drops": [], "unlocks": [], "true_ending_stage": int(profile.progress.true_ending_stage)}
	match stage_id:
		"root_50":
			# Strange House: unlocks CRT4 Soul Bringer (_root.소울브링어 = 1), returns to root_23.
			profile.inventory["unlock_crt4"] = 1
			result.unlocks.append("unlock_crt4")
			result.next_stage = "root_23"
		"root_66":
			# Goblin Kingdom: Boss 9336 drops n_2 (왕가, 0.02 + nan*0.01), returns to root_3.
			var drop66 := _check_hidden_stage_drop(profile, "root_66", difficulty_id, roll)
			if not drop66.is_empty():
				result.drops.append(drop66)
			result.next_stage = "root_3"
		"root_68":
			# Below Sky Castle: Boss 9398 death sets 진엔딩 = 1, dialogue f10 sets 참격 = 1, drops b_6 (패팔, 0.01 + nan*0.01), returns to root_30.
			profile.progress.true_ending_stage = maxi(int(profile.progress.true_ending_stage), 1)
			profile.progress.slash_upgrade = 1
			result.true_ending_stage = int(profile.progress.true_ending_stage)
			result.unlocks.append("true_ending_stage_1")
			result.unlocks.append("slash_upgrade")
			var drop68 := _check_hidden_stage_drop(profile, "root_68", difficulty_id, roll)
			if not drop68.is_empty():
				result.drops.append(drop68)
			result.next_stage = "root_30"
		"root_94":
			# Control Room: Boss 9962 Fred death sets 진엔딩 = 2, drops r_6 (패반, 0.016 + nan*0.002), returns to root_63.
			profile.progress.true_ending_stage = maxi(int(profile.progress.true_ending_stage), 2)
			result.true_ending_stage = int(profile.progress.true_ending_stage)
			result.unlocks.append("true_ending_stage_2")
			var drop94 := _check_hidden_stage_drop(profile, "root_94", difficulty_id, roll)
			if not drop94.is_empty():
				result.drops.append(drop94)
			result.next_stage = "root_63"
		"root_95":
			# Xiaozhiche crash cutscene -> Crashed Ship root_96.
			result.next_stage = "root_96"
		"root_96":
			# Crashed Ship: Boss 10008 Hyperion drops w_crt2_5 (0.002 + nan*0.002 / beast 0.022 + moretb*0.002),
			# sets met_magic_sword = 1, ending_type = 2 -> root_97 True Ending.
			profile.progress.met_magic_sword = 1
			profile.progress.ending_type = 2
			result.unlocks.append("ending_type_2")
			var drop96 := _check_hidden_stage_drop(profile, "root_96", difficulty_id, roll)
			if not drop96.is_empty():
				result.drops.append(drop96)
			result.next_stage = "root_97"
	return result


## Stage 10 boss clear branch (DefineSprite_9457/f201 & DefineSprite_9486/f50 -> DefineSprite_9566/f100):
## When 진엔딩 >= 2, triggers car() -> root_95 -> root_96 -> root_97 True Ending.
## Otherwise routes to normal Stage 10 clear / ending root_71.
func resolve_stage10_branch(profile: Dictionary) -> String:
	ensure_profile_fields(profile)
	if int(profile.progress.get("true_ending_stage", 0)) >= 2:
		return "root_95"
	return "root_71"


## Exact True Ending settlement from DefineSprite_9614/frame_140 & frame_273 + DefineSprite_9613/frame_2 + DefineSprite_9588/9587.
func settle_true_ending(profile: Dictionary, character_id: String, difficulty_id: String, ending_type := -1) -> Dictionary:
	ensure_profile_fields(profile)
	var eff_ending := ending_type if ending_type >= 0 else int(profile.progress.get("ending_type", 2))
	var nan := nan_from_difficulty(difficulty_id)
	var pama_gain := 2
	if nan == 3:
		pama_gain = 3
	elif nan >= 4:
		pama_gain = 4
	if not _progression.is_infinite_currency(profile):
		profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + pama_gain)
	var unlocked_crt5 := false
	if eff_ending == 2:
		profile.inventory["unlock_crt5"] = 1
		unlocked_crt5 = true
	# Original DefineSprite_9613/frame_2/DoAction.as (triggered unconditionally alongside f273):
	# _root.난이도변수 = 4; _root.패탑 = 2;
	profile.progress.tower_unlocked = true
	profile.progress.difficulty_level = maxi(int(profile.progress.get("difficulty_level", 2)), 4)
	# Original DefineSprite_9614/frame_273/DoAction.as:
	# Sets awaken_{crt+1}_1 = 1 strictly for the active base character (crt_0..crt_3) when nan in [2, 3].
	var unlocked_awaken_1 := ""
	if nan in [2, 3] and character_id in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		var crt_idx := int(character_id.trim_prefix("crt_"))
		var qk := "awaken_%d_1" % (crt_idx + 1)
		if int(profile.quests.get(qk, 0)) == 0:
			profile.quests[qk] = 1
			unlocked_awaken_1 = qk
	var triggered_daily4 := false
	if nan == 3 and int(profile.quests.get("daily_4", 0)) == 0 and character_id in ["crt_0", "crt_1", "crt_2", "crt_3"] and is_naked_tower_clear(profile, character_id):
		var crt_idx := int(character_id.trim_prefix("crt_"))
		profile.quests.daily_4 = crt_idx + 1
		triggered_daily4 = true
	_progression.refresh_quests(profile)
	return {
		"ending_type": eff_ending,
		"ending_title": "隐藏结局 - 发现了魔剑的秘密" if eff_ending == 2 else "全关卡通关",
		"unlocked_crt5": unlocked_crt5,
		"unlock_banner": "隐藏角色 '大枪' 解锁！" if unlocked_crt5 else "",
		"pama_gain": pama_gain,
		"tower_unlocked": true,
		"difficulty_level": int(profile.progress.difficulty_level),
		"unlocked_awaken_1": unlocked_awaken_1,
		"daily_4_triggered": triggered_daily4,
		"next_screen": "title",
	}
