class_name SettlementRules
extends RefCounted
## Pure settlement engine for Boss drops, difficulty/character/tower/companion unlocks,
## awaken/daily quest triggers, true-ending progression (진엔딩), and Tower 20F rewards.
## 1:1 faithful to Flash DefineSprite_2983, DefineSprite_7099, DefineSprite_9613/9614,
## DefineSprite_9757, DefineSprite_9884, and all stage CLEAR/enemy death scripts.

const DIFFICULTY_TO_NAN := {
	"normal": 0,
	"expert": 0,
	"master": 1,
	"king": 2,
	"slayer": 3,
	"beast": 4,
}

const STAGE_ALIASES := {
	"stage_1": "root_6",
	"stage_2": "root_9",
	"stage_2_clear": "root_10",
	"stage_3": "root_16",
	"stage_4": "root_19",
	"stage_5": "root_24",
	"stage_5_clear": "root_25",
	"stage_6": "root_31",
	"stage_7": "root_34",
	"stage_8": "root_37",
	"stage_8_clear": "root_38",
	"stage_9": "root_64",
	"stage_10": "root_70",
	"hidden_house": "root_50",
	"goblin_kingdom": "root_66",
	"under_sky": "root_68",
	"tower_10": "root_83",
	"tower_20": "root_93",
	"control_room": "root_94",
	"crashed_ship": "root_96",
	"ending": "root_97",
}

## Complete Flash enemy/boss drop table (exact probabilities & inventory flags).
## Formula: nan < 4 -> base + nan * step; nan == 4 -> base + moretb * step
## (Exception: root_96 boss 10008 -> 0.002 + nan*0.002 if nan<4 else 0.022 + moretb*0.002).
const DROP_TABLE := {
	"root_6": [
		{"enemy": "7176", "flag": "w_crt1_1", "group": "weapons", "family": "crt_1", "slot": 1, "base": 0.11, "step": 0.01},
		{"enemy": "7176", "flag": "haring", "group": "rings", "family": "all", "slot": 1, "base": 0.008, "step": 0.001},
	],
	"root_9": [
		{"enemy": "7437", "flag": "w_crt0_6", "group": "weapons", "family": "crt_0", "slot": 6, "base": 0.05, "step": 0.01},
		{"enemy": "7437", "flag": "w_crt1_7", "group": "weapons", "family": "crt_1", "slot": 7, "base": 0.05, "step": 0.01},
	],
	"root_12": [
		{"enemy": "7497", "flag": "b_1", "group": "bracelets", "family": "all", "slot": 1, "base": 0.04, "step": 0.01},
	],
	"root_14": [
		{"enemy": "7497", "flag": "w_crt0_1", "group": "weapons", "family": "crt_0", "slot": 1, "base": 0.04, "step": 0.01},
	],
	"root_16": [
		{"enemy": "7657", "flag": "w_crt2_3", "group": "weapons", "family": "crt_2", "slot": 3, "base": 0.02, "step": 0.01},
		{"enemy": "7657", "flag": "w_crt2_7", "group": "weapons", "family": "crt_2", "slot": 7, "base": 0.04, "step": 0.01},
		{"enemy": "7657", "flag": "r_3", "group": "rings", "family": "all", "slot": 3, "base": 0.04, "step": 0.01},
	],
	"root_19": [
		{"enemy": "7782", "flag": "w_crt0_2", "group": "weapons", "family": "crt_0", "slot": 2, "base": 0.06, "step": 0.01},
		{"enemy": "7782", "flag": "n_1", "group": "necklaces", "family": "all", "slot": 1, "base": 0.07, "step": 0.01},
		{"enemy": "7782", "flag": "w_crt3_6", "group": "weapons", "family": "crt_3", "slot": 6, "base": 0.03, "step": 0.01},
	],
	"root_22": [
		{"enemy": "7887", "flag": "w_crt2_6", "group": "weapons", "family": "crt_2", "slot": 6, "base": 0.02, "step": 0.01},
		{"enemy": "7887", "flag": "w_crt3_7", "group": "weapons", "family": "crt_3", "slot": 7, "base": 0.02, "step": 0.01},
	],
	"root_24": [
		{"enemy": "7960", "flag": "w_crt2_2", "group": "weapons", "family": "crt_2", "slot": 2, "base": 0.03, "step": 0.01},
		{"enemy": "7960", "flag": "w_crt3_1", "group": "weapons", "family": "crt_3", "slot": 1, "base": 0.03, "step": 0.01},
		{"enemy": "7960", "flag": "w_crt1_9", "group": "weapons", "family": "crt_1", "slot": 9, "base": 0.01, "step": 0.005},
	],
	"root_27": [
		{"enemy": "8132", "flag": "w_crt1_6", "group": "weapons", "family": "crt_1", "slot": 6, "base": 0.02, "step": 0.01},
	],
	"root_29": [
		{"enemy": "8132", "flag": "w_crt1_6", "group": "weapons", "family": "crt_1", "slot": 6, "base": 0.02, "step": 0.01},
		{"enemy": "8160", "flag": "w_crt1_3", "group": "weapons", "family": "crt_1", "slot": 3, "base": 0.02, "step": 0.01},
		{"enemy": "8160", "flag": "w_crt3_5", "group": "weapons", "family": "crt_3", "slot": 5, "base": 0.02, "step": 0.01},
		{"enemy": "8160", "flag": "b_5", "group": "bracelets", "family": "all", "slot": 5, "base": 0.02, "step": 0.01},
	],
	"root_31": [
		{"enemy": "8243", "flag": "w_crt1_2", "group": "weapons", "family": "crt_1", "slot": 2, "base": 0.03, "step": 0.01},
		{"enemy": "8243", "flag": "w_crt3_2", "group": "weapons", "family": "crt_3", "slot": 2, "base": 0.03, "step": 0.01},
		{"enemy": "8243", "flag": "w_crt2_8", "group": "weapons", "family": "crt_2", "slot": 8, "base": 0.01, "step": 0.005},
	],
	"root_34": [
		{"enemy": "8326", "flag": "w_crt0_3", "group": "weapons", "family": "crt_0", "slot": 3, "base": 0.01, "step": 0.001},
		{"enemy": "8326", "flag": "b_2", "group": "bracelets", "family": "all", "slot": 2, "base": 0.02, "step": 0.01},
	],
	"root_37": [
		{"enemy": "8435", "flag": "w_crt2_1", "group": "weapons", "family": "crt_2", "slot": 1, "base": 0.02, "step": 0.01},
		{"enemy": "8444", "flag": "n_3", "group": "necklaces", "family": "all", "slot": 3, "base": 0.02, "step": 0.01},
	],
	"root_43": [
		{"enemy": "8565", "flag": "r_4", "group": "rings", "family": "all", "slot": 4, "base": 0.03, "step": 0.01},
	],
	"root_45": [
		{"enemy": "8721", "flag": "w_crt0_7", "group": "weapons", "family": "crt_0", "slot": 7, "base": 0.04, "step": 0.01},
		{"enemy": "8721", "flag": "r_5", "group": "rings", "family": "all", "slot": 5, "base": 0.03, "step": 0.01},
	],
	"root_47": [
		{"enemy": "8890", "flag": "n_6", "group": "necklaces", "family": "all", "slot": 6, "base": 0.02, "step": 0.01},
	],
	"root_50": [
		{"enemy": "7887", "flag": "b_7", "group": "bracelets", "family": "all", "slot": 7, "base": 0.01, "step": 0.01},
	],
	"root_58": [
		{"enemy": "9036", "flag": "n_5", "group": "necklaces", "family": "all", "slot": 5, "base": 0.02, "step": 0.01},
	],
	"root_60": [
		{"enemy": "9036", "flag": "b_4", "group": "bracelets", "family": "all", "slot": 4, "base": 0.02, "step": 0.01},
	],
	"root_64": [
		{"enemy": "9260", "flag": "w_crt0_9", "group": "weapons", "family": "crt_0", "slot": 9, "base": 0.01, "step": 0.01},
	],
	"root_66": [
		{"enemy": "7176", "flag": "w_crt1_1", "group": "weapons", "family": "crt_1", "slot": 1, "base": 0.11, "step": 0.01},
		{"enemy": "7176", "flag": "haring", "group": "rings", "family": "all", "slot": 1, "base": 0.08, "step": 0.01},
		{"enemy": "9336", "flag": "n_2", "group": "necklaces", "family": "all", "slot": 2, "base": 0.02, "step": 0.01},
	],
	"root_68": [
		{"enemy": "9398", "flag": "b_6", "group": "bracelets", "family": "all", "slot": 6, "base": 0.01, "step": 0.01},
	],
	"root_70": [
		{"enemy": "9526", "flag": "w_crt3_3", "group": "weapons", "family": "crt_3", "slot": 3, "base": 0.013, "step": 0.002},
	],
	"root_94": [
		{"enemy": "9962", "flag": "r_6", "group": "rings", "family": "all", "slot": 6, "base": 0.016, "step": 0.002},
	],
	"root_96": [
		{"enemy": "10008", "flag": "w_crt2_5", "group": "weapons", "family": "crt_2", "slot": 5, "base": 0.002, "step": 0.002, "final_ship_boss": true},
	],
}


static func ensure_profile_fields(profile: Dictionary) -> void:
	if not profile.has("progress") or not (profile.progress is Dictionary):
		profile["progress"] = {}
	var p: Dictionary = profile.progress
	if not p.has("gold"): p["gold"] = 0
	if not p.has("clear_cubes"): p["clear_cubes"] = 200
	if not p.has("pama_stones"): p["pama_stones"] = 0
	if not p.has("difficulty_level"): p["difficulty_level"] = 2
	if not p.has("tower_clears"): p["tower_clears"] = 0
	if not p.has("tower_unlocked"): p["tower_unlocked"] = false
	if not p.has("true_ending_stage"): p["true_ending_stage"] = 0 # 진엔딩 (0 -> 1 -> 2)
	if not p.has("ending_type"): p["ending_type"] = 0 # 엔딩종류 (1 normal, 2 true)
	if not p.has("companions") or not (p.companions is Dictionary):
		p["companions"] = {"asura": false, "garder": false, "mage": false, "hidden": false}
	if not p.has("companion_modes") or not (p.companion_modes is Dictionary):
		p["companion_modes"] = {"sura_mode": 0, "slash_mode": 0, "mage_mode": 0}

	if not profile.has("inventory") or not (profile.inventory is Dictionary):
		profile["inventory"] = {}
	for key: String in ["haring", "unlock_crt4", "unlock_crt5"]:
		if not profile.inventory.has(key):
			profile.inventory[key] = 0

	if not profile.has("quests") or not (profile.quests is Dictionary):
		profile["quests"] = {}
	for qk: String in [
		"awaken_1_1", "awaken_1_2", "awaken_2_1", "awaken_2_2",
		"awaken_3_1", "awaken_3_2", "awaken_4_1", "awaken_4_2",
		"daily_1", "daily_2", "daily_3", "daily_4",
	]:
		if not profile.quests.has(qk):
			profile.quests[qk] = 0

	if not profile.has("equipment") or not (profile.equipment is Dictionary):
		profile["equipment"] = {}
	for grp: String in ["weapons", "necklaces", "bracelets", "rings", "avatars"]:
		if not profile.equipment.has(grp) or not (profile.equipment[grp] is Dictionary):
			profile.equipment[grp] = {}
		for fam: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
			if not profile.equipment[grp].has(fam):
				profile.equipment[grp][fam] = 1 if grp == "avatars" else 0

	if not profile.has("cheats") or not (profile.cheats is Dictionary):
		profile["cheats"] = {}


static func resolve_difficulty_nan(profile: Dictionary, context: Dictionary) -> int:
	if context.has("difficulty"):
		var raw: Variant = context.get("difficulty")
		if raw is int or raw is float:
			return clampi(int(raw), 0, 4)
		var s := str(raw).to_lower()
		if DIFFICULTY_TO_NAN.has(s):
			return int(DIFFICULTY_TO_NAN[s])
	if context.has("nan"):
		return clampi(int(context.get("nan", 0)), 0, 4)
	var sel_id := str(profile.get("selection", {}).get("difficulty_id", "expert")).to_lower()
	return int(DIFFICULTY_TO_NAN.get(sel_id, 0))


static func compute_drop_chance(base_prob: float, step_prob: float, difficulty_nan: int, moretb: int = 0, is_final_ship_boss: bool = false) -> float:
	if is_final_ship_boss:
		if difficulty_nan < 4:
			return 0.002 + float(difficulty_nan) * 0.002
		return 0.022 + float(maxi(0, moretb)) * 0.002
	if difficulty_nan < 4:
		return base_prob + float(difficulty_nan) * step_prob
	return base_prob + float(maxi(0, moretb)) * step_prob


static func is_naked_loadout(profile: Dictionary, character_id: String, allow_crt4_crt5: bool = false) -> bool:
	ensure_profile_fields(profile)
	if character_id in ["crt_4", "crt_5"]:
		return allow_crt4_crt5
	if character_id not in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		return false
	var eq: Dictionary = profile.equipment
	return (
		int(eq.avatars.get(character_id, 1)) == 1
		and int(eq.weapons.get(character_id, 0)) == 0
		and int(eq.necklaces.get(character_id, 0)) == 0
		and int(eq.bracelets.get(character_id, 0)) == 0
		and int(eq.rings.get(character_id, 0)) == 0
	)


static func _is_item_equipped(profile: Dictionary, group: String, family: String, slot: int) -> bool:
	var eq: Dictionary = profile.get("equipment", {})
	var gdict: Dictionary = eq.get(group, {})
	if family == "all":
		for fam: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
			if int(gdict.get(fam, 0)) == slot:
				return true
		return false
	return int(gdict.get(family, 0)) == slot


static func _is_jarhead_equipped(profile: Dictionary) -> bool:
	# Original DefineSprite_9884/frame_22:
	# if(!(_root.스핏압 == 3 || _root.렌저압 == 5 || _root.버석압 == 5 || _root.웨펀압 == 5)) { _root.항모 = 1; }
	var avatars: Dictionary = profile.get("equipment", {}).get("avatars", {})
	return (
		int(avatars.get("crt_0", 1)) == 3
		or int(avatars.get("crt_1", 1)) == 5
		or int(avatars.get("crt_2", 1)) == 5
		or int(avatars.get("crt_3", 1)) == 5
	)


static func _next_roll(context: Dictionary, roll_cursor: Array[int]) -> float:
	if context.has("rolls") and context.rolls is Array:
		var arr: Array = context.rolls
		if roll_cursor[0] < arr.size():
			var v := float(arr[roll_cursor[0]])
			roll_cursor[0] += 1
			return v
	if context.has("rng_fn") and context.rng_fn is Callable and (context.rng_fn as Callable).is_valid():
		return float((context.rng_fn as Callable).call())
	return randf()


static func _canonical_stage(stage_id: String) -> String:
	var key := stage_id.strip_edges().to_lower()
	return str(STAGE_ALIASES.get(key, key))


static func roll_enemy_drops(profile: Dictionary, stage_id: String, enemy_id: String = "", context: Dictionary = {}) -> Array[Dictionary]:
	ensure_profile_fields(profile)
	var canon := _canonical_stage(stage_id)
	var entries: Array = DROP_TABLE.get(canon, [])
	if entries.is_empty():
		return []
	var nan := resolve_difficulty_nan(profile, context)
	var moretb := int(context.get("moretb", profile.get("cheats", {}).get("moretb", 0)))
	var auto_claim := bool(context.get("claim", true))
	var cursor: Array[int] = [0]
	var dropped: Array[Dictionary] = []

	for row: Dictionary in entries:
		if not enemy_id.is_empty() and str(row.get("enemy", "")) != enemy_id:
			continue
		var flag := str(row.flag)
		# Original Flash checks inventory ownership before showing 아이템창
		if int(profile.inventory.get(flag, 0)) == 1:
			continue
		var chance := compute_drop_chance(
			float(row.base),
			float(row.step),
			nan,
			moretb,
			bool(row.get("final_ship_boss", false))
		)
		var r := _next_roll(context, cursor)
		if r < chance:
			var already_equipped := _is_item_equipped(profile, str(row.group), str(row.family), int(row.slot))
			var entry_res := {
				"flag": flag,
				"enemy": str(row.enemy),
				"chance": chance,
				"roll": r,
				"already_equipped": already_equipped,
				"claimed": false,
				"decline_cubes": 0,
			}
			if auto_claim and not already_equipped:
				profile.inventory[flag] = 1
				entry_res["claimed"] = true
			elif not auto_claim:
				# Original DefineSprite_7099 decline: clear_cubes += 10 + nan * 10
				var cubes := 10 + nan * 10
				profile.progress.clear_cubes = int(profile.progress.clear_cubes) + cubes
				entry_res["decline_cubes"] = cubes
			dropped.append(entry_res)
	return dropped


static func refresh_passive_quests(profile: Dictionary) -> Array[String]:
	ensure_profile_fields(profile)
	var triggered: Array[String] = []
	if int(profile.quests.daily_1) == 0 and int(profile.progress.pama_stones) >= 200:
		profile.quests.daily_1 = 1
		triggered.append("daily_1")
	if int(profile.quests.daily_2) == 0 and int(profile.progress.tower_clears) >= 30:
		profile.quests.daily_2 = 1
		triggered.append("daily_2")
	return triggered


static func apply_stage_victory(profile: Dictionary, stage_id: String, context: Dictionary = {}) -> Dictionary:
	ensure_profile_fields(profile)
	var canon := _canonical_stage(stage_id)
	var char_id := str(context.get("character_id", profile.get("selection", {}).get("character_id", "crt_0")))
	var nan := resolve_difficulty_nan(profile, context)
	var inf_currency := bool(profile.get("cheats", {}).get("infinite_currency", false))

	var unlocks: Array[String] = []
	var quests_triggered: Array[String] = []
	var pama_reward := 0
	var branch_to_true_ending := false

	# 1. Companion joins & narrative mode switches
	if canon in ["root_9", "root_10"]:
		if not bool(profile.progress.companions.asura):
			profile.progress.companions.asura = true
			unlocks.append("companion_asura")
	elif canon in ["root_24", "root_25"]:
		if not bool(profile.progress.companions.garder):
			profile.progress.companions.garder = true
			unlocks.append("companion_garder")
	elif canon == "root_31":
		if bool(context.get("sura_enhanced", false)):
			profile.progress.companion_modes.sura_mode = 1
			unlocks.append("companion_asura_enhanced")
	elif canon == "root_34":
		var new_slash := int(context.get("slash_mode", 2))
		profile.progress.companion_modes.slash_mode = new_slash
		unlocks.append("companion_garder_slash_%d" % new_slash)
	elif canon in ["root_37", "root_38", "root_39"]:
		if not bool(profile.progress.companions.mage):
			profile.progress.companions.mage = true
			unlocks.append("companion_mage")
		if context.has("mage_choice"):
			profile.progress.companion_modes.mage_mode = int(context.get("mage_choice", 0))
	elif canon == "root_96":
		if not bool(profile.progress.companions.hidden):
			profile.progress.companions.hidden = true
			unlocks.append("companion_hidden_fred")

	# 2. Hidden character unlocks & True Ending counter (진엔딩)
	if canon == "root_50":
		if int(profile.inventory.unlock_crt4) == 0:
			profile.inventory.unlock_crt4 = 1
			unlocks.append("unlock_crt4")
	if canon == "root_68":
		profile.progress.true_ending_stage = maxi(int(profile.progress.true_ending_stage), 1)
		unlocks.append("true_ending_stage_1")
	if canon == "root_94":
		profile.progress.true_ending_stage = maxi(int(profile.progress.true_ending_stage), 2)
		unlocks.append("true_ending_stage_2")

	# 3. Tower Floor 10 Awaken Part 2 (frame_83 / DefineSprite_9757 f3)
	if canon == "root_83":
		var aw2 := _awaken_key(char_id, 2)
		if not aw2.is_empty() and int(profile.quests.get(aw2, 0)) == 0:
			profile.quests[aw2] = 1
			quests_triggered.append(aw2)

	# 4. Stage 10 / Crashed Ship / Ending settlement (DefineSprite_9613 + DefineSprite_9614 + 9587)
	if canon == "root_70":
		branch_to_true_ending = int(profile.progress.true_ending_stage) >= 2
		if not branch_to_true_ending:
			profile.progress.ending_type = 1
	if canon == "root_96":
		profile.progress.ending_type = 2
	if canon in ["root_96", "root_97"] and int(profile.progress.ending_type) == 2:
		if int(profile.inventory.unlock_crt5) == 0:
			profile.inventory.unlock_crt5 = 1
			unlocks.append("unlock_crt5")

	if canon in ["root_70", "root_96", "root_97"]:
		# Pama Stones (DefineSprite_9614 f273)
		pama_reward = 2 if nan <= 2 else (3 if nan == 3 else 4)
		if not inf_currency:
			profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + pama_reward)

		# Difficulty Unlock & Tower Unlock (DefineSprite_9613 f2 + optional progressive 2->3->4)
		var cur_diff := int(profile.progress.difficulty_level)
		if bool(context.get("progressive_difficulty", false)):
			if nan == 2 and cur_diff < 3:
				profile.progress.difficulty_level = 3
				unlocks.append("difficulty_level_3")
			elif nan >= 3 and cur_diff < 4:
				profile.progress.difficulty_level = 4
				unlocks.append("difficulty_level_4")
		elif nan in [2, 3, 4]:
			if cur_diff < 4:
				profile.progress.difficulty_level = 4
				unlocks.append("difficulty_level_4")
		if int(profile.progress.difficulty_level) >= 4 and not bool(profile.progress.tower_unlocked):
			profile.progress.tower_unlocked = true
			unlocks.append("tower_unlocked")

		# Awaken Part 1 (nan == 2 or nan == 3, crt_0..3)
		if nan in [2, 3]:
			var aw1 := _awaken_key(char_id, 1)
			if not aw1.is_empty() and int(profile.quests.get(aw1, 0)) == 0:
				profile.quests[aw1] = 1
				quests_triggered.append(aw1)

		# Daily 4: Naked Slayer Clear (nan == 3, crt_0..3)
		if nan == 3 and int(profile.quests.daily_4) == 0 and is_naked_loadout(profile, char_id, false):
			var d4_val := _char_index(char_id) + 1
			if d4_val >= 1 and d4_val <= 4:
				profile.quests.daily_4 = d4_val
				quests_triggered.append("daily_4")

	# 5. Boss/Enemy drops
	var drops: Array[Dictionary] = []
	if bool(context.get("roll_drops", true)):
		drops = roll_enemy_drops(profile, canon, str(context.get("enemy_id", "")), context)

	quests_triggered.append_array(refresh_passive_quests(profile))
	return {
		"stage_id": canon,
		"difficulty_nan": nan,
		"pama_reward": pama_reward,
		"unlocks": unlocks,
		"quests_triggered": quests_triggered,
		"drops": drops,
		"branch_to_true_ending": branch_to_true_ending,
	}


static func apply_tower_clear(profile: Dictionary, context: Dictionary = {}) -> Dictionary:
	ensure_profile_fields(profile)
	var char_id := str(context.get("character_id", profile.get("selection", {}).get("character_id", "crt_0")))
	var inf_currency := bool(profile.get("cheats", {}).get("infinite_currency", false))
	var quests_triggered: Array[String] = []

	# Increment tower_clears (DefineButton2_9880: _root.패탑정복 += 1)
	profile.progress.tower_clears = int(profile.progress.tower_clears) + 1

	# Optional Floor 10 Awaken Part 2 sync if full tower clear ran in one call
	if bool(context.get("include_floor_10", false)):
		var aw2 := _awaken_key(char_id, 2)
		if not aw2.is_empty() and int(profile.quests.get(aw2, 0)) == 0:
			profile.quests[aw2] = 1
			quests_triggered.append(aw2)

	# Daily 3: Naked Tower Clear (crt_0..3 naked OR crt_4/crt_5)
	if int(profile.quests.daily_3) == 0 and is_naked_loadout(profile, char_id, true):
		profile.quests.daily_3 = 1
		quests_triggered.append("daily_3")

	# Tower 20F Reward Pot (DefineSprite_9884)
	var cursor: Array[int] = [0]
	var inv: Dictionary = profile.inventory
	var divisor := (
		1
		+ int(inv.get("w_crt0_8", 0))
		+ int(inv.get("w_crt1_8", 0))
		+ int(inv.get("w_crt2_9", 0))
		+ int(inv.get("av_jarhead", 0))
		+ int(inv.get("b_8", 0))
		+ int(inv.get("r_8", 0))
	)
	var raw_roll := _next_roll(context, cursor)
	var scaled_roll := raw_roll / float(maxi(1, divisor))
	var reward := _resolve_tower_reward(profile, char_id, scaled_roll, context, cursor, inf_currency)

	quests_triggered.append_array(refresh_passive_quests(profile))
	return {
		"tower_clears": int(profile.progress.tower_clears),
		"quests_triggered": quests_triggered,
		"divisor": divisor,
		"raw_roll": raw_roll,
		"scaled_roll": scaled_roll,
		"reward": reward,
	}


static func _resolve_tower_reward(profile: Dictionary, char_id: String, scaled_roll: float, context: Dictionary, cursor: Array[int], inf_currency: bool) -> Dictionary:
	# Ascending threshold ladder matching DefineSprite_9884 frames 25..27, 22, 24, 23, 21, 20, 19, 18, 17, 3..16
	var frame := 3
	if scaled_roll < 0.01:
		match char_id:
			"crt_0": frame = 25
			"crt_1": frame = 26
			"crt_3": frame = 27
			_:
				var sub := int(floor(_next_roll(context, cursor) * 3.0)) % 3
				frame = 25 + sub
	elif scaled_roll < 0.02:
		frame = 22
	elif scaled_roll < 0.03:
		frame = 24
	elif scaled_roll < 0.04:
		frame = 23
	elif scaled_roll < 0.05:
		frame = 21
	elif scaled_roll < 0.06:
		frame = 20
	elif scaled_roll < 0.07:
		frame = 19
	elif scaled_roll < 0.08:
		frame = 18
	elif scaled_roll < 0.09:
		frame = 17
	else:
		var idx := int(floor(_next_roll(context, cursor) * 14.0)) % 14
		frame = 3 + idx

	var res := {"frame": frame, "kind": "", "amount": 0, "flag": ""}
	match frame:
		3:
			res.kind = "clear_cubes"; res.amount = 1000
			if not inf_currency: profile.progress.clear_cubes = int(profile.progress.clear_cubes) + 1000
		4:
			res.kind = "clear_cubes"; res.amount = 500
			if not inf_currency: profile.progress.clear_cubes = int(profile.progress.clear_cubes) + 500
		5:
			res.kind = "pama_stones"; res.amount = 5
			if not inf_currency: profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + 5)
		6:
			res.kind = "pama_stones"; res.amount = 10
			if not inf_currency: profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + 10)
		7:
			res.kind = "pama_stones"; res.amount = 15
			if not inf_currency: profile.progress.pama_stones = mini(999999, int(profile.progress.pama_stones) + 15)
		8:
			res.kind = "gold"; res.amount = 10000
			if not inf_currency: profile.progress.gold = int(profile.progress.gold) + 10000
		9:
			res.kind = "gold"; res.amount = 20000
			if not inf_currency: profile.progress.gold = int(profile.progress.gold) + 20000
		10:
			res.kind = "gold"; res.amount = 13000
			if not inf_currency: profile.progress.gold = int(profile.progress.gold) + 13000
		11: _grant_tower_item(profile, res, "w_crt0_7", "weapons", "crt_0", 7)
		12: _grant_tower_item(profile, res, "w_crt1_6", "weapons", "crt_1", 6)
		13: _grant_tower_item(profile, res, "w_crt2_6", "weapons", "crt_2", 6)
		14: _grant_tower_item(profile, res, "w_crt3_7", "weapons", "crt_3", 7)
		15: _grant_tower_item(profile, res, "n_5", "necklaces", "all", 5)
		16: _grant_tower_item(profile, res, "r_4", "rings", "all", 4)
		17: _grant_tower_item(profile, res, "b_2", "bracelets", "all", 2)
		18: _grant_tower_item(profile, res, "n_3", "necklaces", "all", 3)
		19: _grant_tower_item(profile, res, "w_crt0_8", "weapons", "crt_0", 8)
		20: _grant_tower_item(profile, res, "w_crt1_8", "weapons", "crt_1", 8)
		21: _grant_tower_item(profile, res, "w_crt2_9", "weapons", "crt_2", 9)
		22:
			res.kind = "item"
			res.flag = "av_jarhead"
			if not _is_jarhead_equipped(profile):
				profile.inventory["av_jarhead"] = 1
				res["granted"] = true
			else:
				res["granted"] = false
		23: _grant_tower_item(profile, res, "b_8", "bracelets", "all", 8)
		24: _grant_tower_item(profile, res, "r_8", "rings", "all", 8)
		25: _grant_tower_item(profile, res, "w_crt0_5", "weapons", "crt_0", 5)
		26: _grant_tower_item(profile, res, "w_crt1_5", "weapons", "crt_1", 5)
		27: _grant_tower_item(profile, res, "w_crt3_8", "weapons", "crt_3", 8)
	return res


static func _grant_tower_item(profile: Dictionary, res: Dictionary, flag: String, group: String, family: String, slot: int) -> void:
	res.kind = "item"
	res.flag = flag
	if not _is_item_equipped(profile, group, family, slot):
		profile.inventory[flag] = 1
		res["granted"] = true
	else:
		res["granted"] = false


static func _char_index(character_id: String) -> int:
	if character_id.begins_with("crt_"):
		var s := character_id.trim_prefix("crt_")
		if s.is_valid_int():
			return int(s)
	return -1


static func _awaken_key(character_id: String, part: int) -> String:
	var idx := _char_index(character_id)
	if idx < 0 or idx > 3:
		return ""
	return "awaken_%d_%d" % [idx + 1, part]
