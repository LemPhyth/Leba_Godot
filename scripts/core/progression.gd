extends RefCounted
## Source-backed progression, shop, craft, pots, warehouse, wardrobe, quests, and cheat engine.
## Preserves all prior LEIBA-02 ring transaction contracts while implementing full extra systems.
const BUY_PRICE := 3000
const SELL_PRICE := 600
const RING_ID := 1
const SUPPORTED_CHARACTERS := ["crt_0", "crt_1", "crt_2", "crt_3"]
const MAX_SAFE_INT := 9007199254740991.0
const CATALOG_PATH := "res://data/extra_systems_catalog.json"
const TowerManagerScript = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")

static var _cached_catalog: Dictionary = {}


static func catalog() -> Dictionary:
	if _cached_catalog.is_empty() and FileAccess.file_exists(CATALOG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
		if parsed is Dictionary:
			_cached_catalog = parsed
	return _cached_catalog


func equipment_family(character_id: String) -> String:
	# Original 3835 crt>=3 reads weaponmaster jewelry/avatar slots; CRT4 & CRT5 share crt_3.
	if character_id in ["crt_4", "crt_5"]:
		return "crt_3"
	if character_id.begins_with("crt_"):
		var idx := character_id.trim_prefix("crt_")
		if idx.is_valid_int() and int(idx) >= 3:
			return "crt_3"
	return character_id


func normalize(profile: Dictionary) -> void:
	if profile.get("settings") is Dictionary:
		for key: String in ["auto_save", "auto_quality"]:
			if not profile.settings.has(key):
				profile.settings[key] = false
	if profile.get("progress") is Dictionary:
		var prog: Dictionary = profile.progress
		if not prog.has("clear_cubes"):
			prog["clear_cubes"] = 200
		if not prog.has("pama_stones"):
			prog["pama_stones"] = 0
		if not prog.has("difficulty_level"):
			prog["difficulty_level"] = 2
		if not prog.has("tower_clears"):
			prog["tower_clears"] = 0
		if not prog.has("tower_unlocked"):
			prog["tower_unlocked"] = bool(profile.get("tower_unlocked", false)) or int(prog.get("patap", 0)) >= 2
		if not prog.has("patap"):
			prog["patap"] = 2 if bool(prog.get("tower_unlocked", false)) else 0
		elif int(prog.get("patap", 0)) >= 2:
			prog["tower_unlocked"] = true
		var hi_floor := maxi(int(prog.get("tower_highest_floor", 0)), int(prog.get("tower_max_floor", 0)))
		prog["tower_highest_floor"] = hi_floor
		prog["tower_max_floor"] = hi_floor
		var te_stage := maxi(int(prog.get("true_ending_stage", 0)), int(prog.get("true_ending_progress", 0)))
		prog["true_ending_stage"] = te_stage
		prog["true_ending_progress"] = te_stage
		if not prog.has("ending_type"):
			prog["ending_type"] = 0
		if not prog.has("ending_seen_flags") or not (prog.ending_seen_flags is Array):
			prog["ending_seen_flags"] = []
		if not prog.has("cleared_characters") or not (prog.cleared_characters is Array):
			prog["cleared_characters"] = []
		if not prog.has("companions") or not (prog.companions is Dictionary):
			prog["companions"] = {"asura": false, "garder": false, "mage": false, "hidden": false}
		else:
			for ck: String in ["asura", "garder", "mage", "hidden"]:
				if not prog.companions.has(ck):
					prog.companions[ck] = false
		if not prog.has("companions_unlocked") or not (prog.companions_unlocked is Array):
			prog["companions_unlocked"] = []
		for ck: String in ["asura", "garder", "mage", "hidden"]:
			if bool(prog.companions.get(ck, false)) and ck not in prog.companions_unlocked:
				prog.companions_unlocked.append(ck)
			elif ck in prog.companions_unlocked:
				prog.companions[ck] = true
		if not prog.has("companion_modes") or not (prog.companion_modes is Dictionary):
			prog["companion_modes"] = {"sura_mode": 0, "slash_mode": 0, "mage_mode": 0}
		else:
			for mk: String in ["sura_mode", "slash_mode", "mage_mode"]:
				if not prog.companion_modes.has(mk):
					prog.companion_modes[mk] = 0
		var mage_choice := int(prog.get("mage_companion_choice", prog.companion_modes.get("mage_mode", 0)))
		prog["mage_companion_choice"] = clampi(mage_choice, 0, 1)
		prog.companion_modes["mage_mode"] = prog["mage_companion_choice"]
		var asura_choice := maxi(int(prog.get("asura_weapon_choice", 0)), int(prog.companion_modes.get("sura_mode", 0)))
		prog["asura_weapon_choice"] = asura_choice
		prog.companion_modes["sura_mode"] = asura_choice
		var slash_up := maxi(int(prog.get("slash_upgrade", 0)), int(prog.companion_modes.get("slash_mode", 0)))
		prog["slash_upgrade"] = slash_up
		if slash_up > 0 and int(prog.companion_modes.get("slash_mode", 0)) == 0:
			prog.companion_modes["slash_mode"] = 2
		if not prog.has("stage7_tuna_speed_bonus"):
			prog["stage7_tuna_speed_bonus"] = 0
		if not prog.has("met_magic_sword"):
			prog["met_magic_sword"] = 0
		if not prog.has("stage_hp_bonus"):
			prog["stage_hp_bonus"] = 0
		if not prog.has("stage_mp_bonus"):
			prog["stage_mp_bonus"] = 0
		if not prog.has("stage_speed_bonus"):
			prog["stage_speed_bonus"] = 0.0
	if profile.get("selection") is Dictionary and not profile.selection.has("difficulty_id"):
		profile.selection["difficulty_id"] = "expert"
	if not profile.has("inventory"):
		profile["inventory"] = {}
	if profile.inventory is Dictionary:
		if not profile.inventory.has("haring"):
			profile.inventory["haring"] = 0
		for key: String in ["unlock_crt4", "unlock_crt5", "master_crt0", "master_crt1", "master_crt2", "master_crt3"]:
			if not profile.inventory.has(key):
				profile.inventory[key] = 0
	if profile.get("equipment") is Dictionary:
		for group: String in ["weapons", "necklaces", "bracelets"]:
			if not profile.equipment.has(group):
				profile.equipment[group] = {}
			if profile.equipment[group] is Dictionary:
				for fam: String in SUPPORTED_CHARACTERS:
					if not profile.equipment[group].has(fam):
						profile.equipment[group][fam] = 0
		if not profile.equipment.has("rings"):
			profile.equipment["rings"] = {}
		if profile.equipment.rings is Dictionary:
			for index in range(6):
				var identifier := "crt_%d" % index
				if not profile.equipment.rings.has(identifier):
					profile.equipment.rings[identifier] = 0
		if not profile.equipment.has("avatars"):
			profile.equipment["avatars"] = {}
		if profile.equipment.avatars is Dictionary:
			for fam: String in SUPPORTED_CHARACTERS:
				if not profile.equipment.avatars.has(fam):
					profile.equipment.avatars[fam] = 1
	if not profile.has("quests") or not profile.quests is Dictionary:
		profile["quests"] = {}
	for qk: String in ["awaken_1_1", "awaken_1_2", "awaken_2_1", "awaken_2_2", "awaken_3_1", "awaken_3_2", "awaken_4_1", "awaken_4_2", "daily_1", "daily_2", "daily_3", "daily_4"]:
		if not profile.quests.has(qk):
			profile.quests[qk] = 0
	if not profile.has("cheats") or not profile.cheats is Dictionary:
		profile["cheats"] = {}
	var cheat_defaults := {
		"xiaozhiche_active": false,
		"infinite_currency": false,
		"wing": false,
		"whosyourdaddy": false,
		"thereisnospoon": false,
		"weaponmaster": false,
		"secretweapon": false,
		"showfps": false,
		"levitation": false,
		"morethanbeast": false,
		"moretb": 0,
	}
	for ck: String in cheat_defaults:
		if not profile.cheats.has(ck):
			profile.cheats[ck] = cheat_defaults[ck]


func is_infinite_currency(profile: Dictionary) -> bool:
	return bool(profile.get("cheats", {}).get("infinite_currency", false))


func is_character_unlocked_for_story(profile: Dictionary, character_id: String) -> bool:
	if character_id == "crt_4":
		return int(profile.get("inventory", {}).get("unlock_crt4", 0)) == 1
	if character_id == "crt_5":
		return int(profile.get("inventory", {}).get("unlock_crt5", 0)) == 1
	return true


func has_master_badge(profile: Dictionary, character_id: String) -> bool:
	var key := "master_" + character_id.replace("_", "")
	return int(profile.get("inventory", {}).get(key, 0)) == 1


func max_unlocked_difficulty_level(profile: Dictionary) -> int:
	return clampi(int(profile.get("progress", {}).get("difficulty_level", 2)), 2, 4)


func is_tower_unlocked(profile: Dictionary) -> bool:
	var prog: Dictionary = profile.get("progress", {})
	var inv: Dictionary = profile.get("inventory", {})
	var ch: Dictionary = profile.get("cheats", {})
	if bool(profile.get("tower_unlocked", false)) or bool(prog.get("tower_unlocked", false)):
		return true
	if int(prog.get("patap", 0)) >= 2 or int(inv.get("tower_unlocked", 0)) >= 1:
		return true
	if bool(ch.get("tower_unlocked", false)) or bool(ch.get("xiaozhiche_active", false)):
		return true
	return false


func settle_stage_victory(profile: Dictionary, stage_id: String, context: Dictionary = {}) -> Dictionary:
	normalize(profile)
	var cid := str(context.get("character_id", profile.get("selection", {}).get("character_id", "crt_0")))
	var ctx := context.duplicate(true)
	ctx["character_id"] = cid
	var res := SettlementRules.apply_stage_victory(profile, stage_id, ctx)
	var prog: Dictionary = profile.progress
	# Sync aliased fields across all 6 tracks
	var te := maxi(int(prog.get("true_ending_stage", 0)), int(prog.get("true_ending_progress", 0)))
	prog["true_ending_stage"] = te
	prog["true_ending_progress"] = te
	if stage_id in ["root_68"]:
		prog["slash_upgrade"] = 1
		prog.companion_modes["slash_mode"] = 2
	if stage_id in ["root_96"]:
		prog["met_magic_sword"] = 1
		prog["ending_type"] = 2
	if stage_id in ["root_70", "root_71", "root_96", "root_97"]:
		if cid not in prog.cleared_characters:
			prog.cleared_characters.append(cid)
		var et := int(prog.get("ending_type", 0))
		if et not in prog.ending_seen_flags:
			prog.ending_seen_flags.append(et)
	if bool(prog.get("tower_unlocked", false)):
		prog["patap"] = maxi(int(prog.get("patap", 0)), 2)
	if ctx.has("mage_choice"):
		prog["mage_companion_choice"] = clampi(int(ctx.get("mage_choice", 0)), 0, 1)
		prog.companion_modes["mage_mode"] = prog["mage_companion_choice"]
	if bool(ctx.get("sura_enhanced", false)):
		prog["asura_weapon_choice"] = 1
		prog.companion_modes["sura_mode"] = 1
	for ck: String in ["asura", "garder", "mage", "hidden"]:
		if bool(prog.companions.get(ck, false)) and ck not in prog.companions_unlocked:
			prog.companions_unlocked.append(ck)
	refresh_quests(profile)
	return res


func settle_tower_clear(profile: Dictionary, character_id: String, context: Dictionary = {}) -> Dictionary:
	normalize(profile)
	var ctx := context.duplicate(true)
	ctx["character_id"] = character_id
	var res := SettlementRules.apply_tower_clear(profile, ctx)
	profile.progress["tower_highest_floor"] = maxi(int(profile.progress.get("tower_highest_floor", 0)), 20)
	profile.progress["tower_max_floor"] = int(profile.progress["tower_highest_floor"])
	refresh_quests(profile)
	return res


func format_currency(profile: Dictionary, field: String) -> String:
	if is_infinite_currency(profile):
		return "∞"
	return str(int(profile.get("progress", {}).get(field, 0)))


func _has_gold(profile: Dictionary, cost: int) -> bool:
	return is_infinite_currency(profile) or int(profile.progress.gold) >= cost


func _spend_gold(profile: Dictionary, cost: int) -> void:
	if not is_infinite_currency(profile):
		profile.progress.gold = maxi(0, int(profile.progress.gold) - cost)


func _add_gold(profile: Dictionary, amount: int) -> bool:
	if is_infinite_currency(profile):
		return true
	if float(profile.progress.gold) > MAX_SAFE_INT - amount:
		return false
	profile.progress.gold = int(profile.progress.gold) + amount
	return true


func _has_pama(profile: Dictionary, cost: int) -> bool:
	return is_infinite_currency(profile) or int(profile.progress.get("pama_stones", 0)) >= cost


func _spend_pama(profile: Dictionary, cost: int) -> void:
	if not is_infinite_currency(profile):
		profile.progress.pama_stones = maxi(0, int(profile.progress.get("pama_stones", 0)) - cost)


func _add_pama(profile: Dictionary, amount: int) -> void:
	if not is_infinite_currency(profile):
		profile.progress.pama_stones = mini(999999, int(profile.progress.get("pama_stones", 0)) + amount)


func _add_cubes(profile: Dictionary, amount: int) -> void:
	if not is_infinite_currency(profile):
		profile.progress.clear_cubes = mini(999999, int(profile.progress.get("clear_cubes", 0)) + amount)


## Legacy LEIBA-02 exact ring 1 (haring) transaction contract (preserved verbatim for regression compatibility).
func transact(profile: Dictionary, operation: String, character_id: String) -> Dictionary:
	character_id = equipment_family(character_id)
	var problem := _validate(profile)
	if not problem.is_empty():
		return _result(false, problem)
	if operation in ["equip", "unequip"] and character_id not in SUPPORTED_CHARACTERS:
		return _result(false, "该角色的戒指装备规则尚未接入。")
	var rings: Dictionary = profile.equipment.rings
	match operation:
		"buy":
			for id: String in SUPPORTED_CHARACTERS:
				if int(rings[id]) == RING_ID:
					return _result(false, "已有角色装备这枚戒指。")
			if int(profile.inventory.haring) != 0:
				return _result(false, "已经持有这枚戒指。")
			if not _has_gold(profile, BUY_PRICE):
				return _result(false, "金币不足，需要 3000 G。")
			_spend_gold(profile, BUY_PRICE)
			profile.inventory.haring = 1
			return _result(true, "购买成功：HP +10 戒指。")
		"equip":
			if int(profile.inventory.haring) != 1:
				return _result(false, "尚未持有这枚戒指。")
			if int(rings[character_id]) not in [0, RING_ID]:
				return _result(false, "该槽位已有本轮尚未接入的装备，未覆盖。")
			rings[character_id] = RING_ID
			return _result(true, "已装备；下一场初始 HP / 上限增加 10。")
		"unequip":
			if int(rings[character_id]) != RING_ID:
				return _result(false, "当前角色未装备这枚戒指。")
			for id: String in SUPPORTED_CHARACTERS:
				if int(rings[id]) == RING_ID:
					rings[id] = 0
			profile.inventory.haring = 1
			return _result(true, "已卸下这枚戒指的角色装备记录。")
		"sell":
			if int(profile.inventory.haring) != 1:
				return _result(false, "没有可出售的这枚戒指。")
			if not _add_gold(profile, SELL_PRICE):
				return _result(false, "金币超过本工程存档可安全表示的范围，未修改。")
			profile.inventory.haring = 0
			return _result(true, "出售成功，获得 600 G。")
		_:
			return _result(false, "未知的装备操作：" + operation)


## Legacy ring-1 HP bonus check (kept exact for test_progression.gd).
func max_hp_bonus(profile: Dictionary, character_id: String) -> float:
	character_id = equipment_family(character_id)
	if character_id not in SUPPORTED_CHARACTERS:
		return 0.0
	var equipment: Variant = profile.get("equipment", {})
	if not equipment is Dictionary or not equipment.get("rings", {}) is Dictionary:
		return 0.0
	var item: Variant = equipment.get("rings", {}).get(character_id, 0)
	return 10.0 if _nonnegative_integer(item) and int(item) == RING_ID else 0.0


## Full Shop Buy / Sell (weapons, necklaces, bracelets, rings, avatars, skills, cubes, pama stones).
## Returns {ok, message, popup_frame} where popup_frame matches Flash DefineSprite_3098 (2..7).
func buy_item(profile: Dictionary, category: String, item_key: Variant, family := "") -> Dictionary:
	normalize(profile)
	var cat := catalog()
	match category:
		"weapon":
			if not cat.get("weapons", {}).has(family):
				return _shop_result(false, "未知职业武器分类。", 4)
			var item := _find_by_slot(cat.weapons[family], int(item_key))
			if item.is_empty() or int(item.get("buy", 0)) <= 0:
				return _shop_result(false, "该武器不可直接购买。", 4)
			if int(profile.equipment.weapons.get(family, 0)) == int(item.slot) or int(profile.inventory.get(str(item.flag), 0)) == 1:
				return _shop_result(false, "已经拥有这个道具了。", 3)
			if not _has_gold(profile, int(item.buy)):
				return _shop_result(false, "金币不足。", 2)
			_spend_gold(profile, int(item.buy))
			profile.inventory[str(item.flag)] = 1
			return _shop_result(true, "购买成功：" + str(item.name), 5)
		"necklaces", "bracelets", "rings":
			var item := _find_by_slot(cat.get(category, []), int(item_key))
			if item.is_empty() or int(item.get("buy", 0)) <= 0:
				return _shop_result(false, "该饰品不可直接购买。", 4)
			for fam: String in SUPPORTED_CHARACTERS:
				if int(profile.equipment[category].get(fam, 0)) == int(item.slot):
					return _shop_result(false, "已经拥有这个道具了。", 3)
			if int(profile.inventory.get(str(item.flag), 0)) == 1:
				return _shop_result(false, "已经拥有这个道具了。", 3)
			if not _has_gold(profile, int(item.buy)):
				return _shop_result(false, "金币不足。", 2)
			_spend_gold(profile, int(item.buy))
			profile.inventory[str(item.flag)] = 1
			return _shop_result(true, "购买成功：" + str(item.name), 5)
		"avatar":
			var item := _find_by_id(cat.get("avatars", []), str(item_key))
			if item.is_empty() or int(item.get("buy", 0)) <= 0:
				return _shop_result(false, "该时装不可直接购买。", 4)
			var fam := str(item.family)
			if int(profile.equipment.avatars.get(fam, 1)) == int(item.slot) or int(profile.inventory.get(str(item.flag), 0)) == 1:
				return _shop_result(false, "已经拥有这个道具了。", 3)
			if not _has_gold(profile, int(item.buy)):
				return _shop_result(false, "金币不足。", 2)
			_spend_gold(profile, int(item.buy))
			profile.inventory[str(item.flag)] = 1
			return _shop_result(true, "购买成功：" + str(item.name), 5)
		"skill":
			var item := _find_by_id(cat.get("skills", []), str(item_key))
			if item.is_empty():
				return _shop_result(false, "未知技能。", 4)
			if int(profile.inventory.get(str(item.flag), 0)) == 1:
				return _shop_result(false, "已经拥有这个道具了。", 3)
			var req_master := str(item.get("requires_master", ""))
			if not req_master.is_empty() and int(profile.inventory.get(req_master, 0)) != 1:
				return _shop_result(false, "2觉以后可以购买。", 7)
			if not _has_pama(profile, int(item.pama)) or not _has_gold(profile, int(item.gold)):
				return _shop_result(false, "金币或泰拉石不足。", 2)
			_spend_gold(profile, int(item.gold))
			_spend_pama(profile, int(item.pama))
			profile.inventory[str(item.flag)] = 1
			return _shop_result(true, "购买成功：" + str(item.name), 5)
		"cubes_10":
			if not _has_gold(profile, 200):
				return _shop_result(false, "金币不足。", 2)
			_spend_gold(profile, 200)
			_add_cubes(profile, 10)
			return _shop_result(true, "购买成功：无色小晶块 ×10。", 5)
		"cubes_100":
			if not _has_gold(profile, 2000):
				return _shop_result(false, "金币不足。", 2)
			_spend_gold(profile, 2000)
			_add_cubes(profile, 100)
			return _shop_result(true, "购买成功：无色小晶块 ×100。", 5)
		_:
			return _shop_result(false, "未知商品类别。", 4)


func sell_item(profile: Dictionary, category: String, item_key: Variant, family := "") -> Dictionary:
	normalize(profile)
	var cat := catalog()
	match category:
		"weapon":
			var item := _find_by_slot(cat.get("weapons", {}).get(family, []), int(item_key))
			if item.is_empty() or int(item.get("sell", 0)) <= 0:
				return _shop_result(false, "该物品不可出售。", 4)
			if int(profile.inventory.get(str(item.flag), 0)) != 1:
				return _shop_result(false, "未获得该物品, 或该物品尚未卸下。", 4)
			if not _add_gold(profile, int(item.sell)):
				return _shop_result(false, "金币超出范围。", 4)
			profile.inventory[str(item.flag)] = 0
			return _shop_result(true, "出售成功，获得 %d G。" % int(item.sell), 6)
		"necklaces", "bracelets", "rings":
			var item := _find_by_slot(cat.get(category, []), int(item_key))
			if item.is_empty() or int(item.get("sell", 0)) <= 0:
				return _shop_result(false, "该饰品不可出售。", 4)
			if int(profile.inventory.get(str(item.flag), 0)) != 1:
				return _shop_result(false, "未获得该物品, 或该物品尚未卸下。", 4)
			if not _add_gold(profile, int(item.sell)):
				return _shop_result(false, "金币超出范围。", 4)
			profile.inventory[str(item.flag)] = 0
			return _shop_result(true, "出售成功，获得 %d G。" % int(item.sell), 6)
		"pama_stone":
			if not is_infinite_currency(profile) and int(profile.progress.get("pama_stones", 0)) <= 0:
				return _shop_result(false, "没有可出售的泰拉石。", 4)
			_spend_pama(profile, 1)
			_add_gold(profile, 1500)
			return _shop_result(true, "出售成功，获得 1500 G。", 6)
		_:
			return _shop_result(false, "未知出售类别。", 4)


## Craft blueprint (DefineSprite_3351): 4 legendary weapons, 90% success, consumes 4 materials + 65000G + 10 Pama Stones.
func craft_weapon(profile: Dictionary, craft_id: String, rng_roll := -1.0) -> Dictionary:
	normalize(profile)
	var recipe := _find_by_id(catalog().get("crafts", []), craft_id)
	if recipe.is_empty():
		return _result(false, "未知合成设计图。")
	for mat: String in recipe.materials:
		if int(profile.inventory.get(mat, 0)) != 1:
			return _result(false, "材料不足。")
	if not _has_gold(profile, int(recipe.gold)) or not _has_pama(profile, int(recipe.pama)):
		return _result(false, "金币或泰拉石不足。")
	for mat: String in recipe.materials:
		profile.inventory[mat] = 0
	_spend_gold(profile, int(recipe.gold))
	_spend_pama(profile, int(recipe.pama))
	var roll := randf() if rng_roll < 0.0 else rng_roll
	if roll < float(recipe.get("success_rate", 0.9)):
		profile.inventory[str(recipe.result_flag)] = 1
		return {"ok": true, "success": true, "message": str(recipe.name).replace("设计图", "").strip_edges() + "合成完毕!"}
	_add_cubes(profile, int(recipe.get("fail_cubes", 50)))
	return {"ok": true, "success": false, "message": str(recipe.name).replace("设计图", "").strip_edges() + "合成失败! 获得 50 无色小晶块。"}


## Gold Pot (DefineSprite_3418): exact Flash roll table (costs 2500 G).
func open_gold_pot(profile: Dictionary, rng_roll := -1.0) -> Dictionary:
	normalize(profile)
	if not _has_gold(profile, 2500):
		return _shop_result(false, "金币不足。", 2)
	_spend_gold(profile, 2500)
	var roll := randf() if rng_roll < 0.0 else rng_roll
	var reward := 2500
	# Exact Flash DefineSprite_3418 f2 thresholds (highest check first matches original cascade!).
	if roll < 0.007:
		reward = 80000
	elif roll < 0.01:
		reward = 50000
	elif roll < 0.02:
		reward = 20000
	elif roll < 0.03:
		reward = 10000
	elif roll < 0.04:
		reward = 5000
	elif roll < 0.05:
		reward = 4000
	elif roll < 0.06:
		reward = 3000
	else:
		var common := [2700, 2500, 2000, 500, 100]
		reward = common[int(floor(clampf(roll, 0.0, 0.9999) * common.size())) % common.size()]
	_add_gold(profile, reward)
	return {"ok": true, "reward_gold": reward, "message": "黄金袖珍罐获得 %d 金币!" % reward}


## Mystery Pot (DefineSprite_3453): exact Flash roll table (costs 2500 G).
func open_mystery_pot(profile: Dictionary, rng_roll := -1.0) -> Dictionary:
	normalize(profile)
	if not _has_gold(profile, 2500):
		return _shop_result(false, "金币不足。", 2)
	_spend_gold(profile, 2500)
	var roll := randf() if rng_roll < 0.0 else rng_roll
	if roll < 0.004:
		var jar_equipped := int(profile.equipment.avatars.crt_0) == 3 or int(profile.equipment.avatars.crt_1) == 5 or int(profile.equipment.avatars.crt_2) == 5 or int(profile.equipment.avatars.crt_3) == 5
		if not jar_equipped:
			profile.inventory["av_jarhead"] = 1
		return {"ok": true, "reward": "罐子头", "message": "神秘袖珍罐获得 罐子头!"}
	elif roll < 0.006:
		if int(profile.equipment.weapons.crt_2) != 9:
			profile.inventory["w_crt2_9"] = 1
		return {"ok": true, "reward": "火狐 改", "message": "神秘袖珍罐获得 火狐 改!"}
	elif roll < 0.007:
		if int(profile.equipment.weapons.crt_1) != 8:
			profile.inventory["w_crt1_8"] = 1
		return {"ok": true, "reward": "复仇左轮 改", "message": "神秘袖珍罐获得 复仇左轮 改!"}
	elif roll < 0.008:
		if int(profile.equipment.weapons.crt_0) != 8:
			profile.inventory["w_crt0_8"] = 1
		return {"ok": true, "reward": "梅斯特的改造手枪RE", "message": "神秘袖珍罐获得 梅斯特的改造手枪RE!"}
	elif roll < 0.02:
		_add_pama(profile, 10)
		return {"ok": true, "reward": "泰拉石 ×10", "message": "神秘袖珍罐获得 泰拉石 ×10!"}
	elif roll < 0.03:
		_add_pama(profile, 5)
		return {"ok": true, "reward": "泰拉石 ×5", "message": "神秘袖珍罐获得 泰拉石 ×5!"}
	elif roll < 0.04:
		_add_pama(profile, 3)
		return {"ok": true, "reward": "泰拉石 ×3", "message": "神秘袖珍罐获得 泰拉石 ×3!"}
	elif roll < 0.05:
		_add_cubes(profile, 1000)
		return {"ok": true, "reward": "无色小晶块 ×1000", "message": "神秘袖珍罐获得 无色小晶块 ×1000!"}
	elif roll < 0.06:
		_add_cubes(profile, 500)
		return {"ok": true, "reward": "无色小晶块 ×500", "message": "神秘袖珍罐获得 无色小晶块 ×500!"}
	elif roll < 0.08:
		_add_pama(profile, 2)
		return {"ok": true, "reward": "泰拉石 ×2", "message": "神秘袖珍罐获得 泰拉石 ×2!"}
	elif roll < 0.16:
		_add_pama(profile, 1)
		return {"ok": true, "reward": "泰拉石 ×1", "message": "神秘袖珍罐获得 泰拉石 ×1!"}
	elif int(floor(roll * 100.0)) % 2 == 0:
		_add_cubes(profile, 50)
		return {"ok": true, "reward": "无色小晶块 ×50", "message": "神秘袖珍罐获得 无色小晶块 ×50!"}
	else:
		_add_cubes(profile, 100)
		return {"ok": true, "reward": "无色小晶块 ×100", "message": "神秘袖珍罐获得 无色小晶块 ×100!"}


## Warehouse Equip / Unequip for ALL 36 weapons and ALL 24 ornaments (necklaces/bracelets/rings).
func equip_weapon(profile: Dictionary, family: String, slot: int) -> Dictionary:
	normalize(profile)
	if family not in SUPPORTED_CHARACTERS:
		return _result(false, "未知武器职业。")
	var list: Array = catalog().get("weapons", {}).get(family, [])
	var item := _find_by_slot(list, slot)
	if item.is_empty():
		return _result(false, "未知武器编号。")
	var flag := str(item.flag)
	if int(profile.inventory.get(flag, 0)) != 1:
		return _result(false, "尚未持有该武器。")
	var prev_slot := int(profile.equipment.weapons.get(family, 0))
	if prev_slot > 0:
		var prev_item := _find_by_slot(list, prev_slot)
		if not prev_item.is_empty():
			profile.inventory[str(prev_item.flag)] = 1
	profile.inventory[flag] = 0
	profile.equipment.weapons[family] = slot
	return _result(true, "已装备武器：" + str(item.name))


func unequip_weapon(profile: Dictionary, family: String) -> Dictionary:
	normalize(profile)
	if family not in SUPPORTED_CHARACTERS:
		return _result(false, "未知武器职业。")
	var prev_slot := int(profile.equipment.weapons.get(family, 0))
	if prev_slot <= 0:
		return _result(false, "当前未装备武器。")
	var prev_item := _find_by_slot(catalog().get("weapons", {}).get(family, []), prev_slot)
	if not prev_item.is_empty():
		profile.inventory[str(prev_item.flag)] = 1
	profile.equipment.weapons[family] = 0
	return _result(true, "已卸下武器。")


func equip_ornament(profile: Dictionary, kind: String, slot: int, target_family: String) -> Dictionary:
	normalize(profile)
	target_family = equipment_family(target_family)
	if kind not in ["necklaces", "bracelets", "rings"] or target_family not in SUPPORTED_CHARACTERS:
		return _result(false, "无效饰品槽位。")
	var item := _find_by_slot(catalog().get(kind, []), slot)
	if item.is_empty():
		return _result(false, "未知饰品编号。")
	if int(profile.inventory.get(str(item.flag), 0)) != 1:
		return _result(false, "尚未持有该饰品。")
	if bool(item.get("crt0_only", false)) and target_family != "crt_0":
		return _result(false, "该饰品仅限弹药专家装备。")
	if bool(item.get("crt1_only", false)) and target_family != "crt_1":
		return _result(false, "该饰品仅限漫游枪手装备。")
	profile.equipment[kind][target_family] = slot
	return _result(true, "已装备饰品：" + str(item.name))


func unequip_ornament(profile: Dictionary, kind: String, target_family: String) -> Dictionary:
	normalize(profile)
	target_family = equipment_family(target_family)
	if kind not in ["necklaces", "bracelets", "rings"] or target_family not in SUPPORTED_CHARACTERS:
		return _result(false, "无效饰品槽位。")
	var prev_slot := int(profile.equipment[kind].get(target_family, 0))
	if prev_slot <= 0:
		return _result(false, "当前未装备该类饰品。")
	var item := _find_by_slot(catalog().get(kind, []), prev_slot)
	# Match Flash 2308/2253 semantics: clearing an ornament restores its owned flag and clears matching slots.
	for fam: String in SUPPORTED_CHARACTERS:
		if int(profile.equipment[kind].get(fam, 0)) == prev_slot:
			profile.equipment[kind][fam] = 0
	if not item.is_empty():
		profile.inventory[str(item.flag)] = 1
	return _result(true, "已卸下饰品。")


## Wardrobe Equip / Unequip (DefineSprite_2879 & 2878).
func equip_avatar(profile: Dictionary, avatar_id: String, target_family := "") -> Dictionary:
	normalize(profile)
	var item := _find_by_id(catalog().get("avatars", []), avatar_id)
	if item.is_empty():
		return _result(false, "未知时装。")
	if int(profile.inventory.get(str(item.flag), 0)) != 1:
		return _result(false, "尚未持有该时装。")
	var fam := str(item.family)
	var slot := int(item.slot)
	if fam == "all":
		fam = equipment_family(target_family if not target_family.is_empty() else "crt_0")
		if fam not in SUPPORTED_CHARACTERS:
			return _result(false, "请选择要穿戴的角色。")
		slot = int(item.slot_by_family.get(fam, 3))
	# Return previously equipped avatar of that family back to inventory (exact Flash 2737..2781 logic)
	var prev_slot := int(profile.equipment.avatars.get(fam, 1))
	if prev_slot > 1:
		var prev_flag := _avatar_flag_for_slot(fam, prev_slot)
		if not prev_flag.is_empty():
			profile.inventory[prev_flag] = 1
	profile.equipment.avatars[fam] = slot
	if fam == str(item.family):
		profile.inventory[str(item.flag)] = 0
	return _result(true, "已穿戴时装：" + str(item.name))


func unequip_avatar(profile: Dictionary, family: String) -> Dictionary:
	normalize(profile)
	family = equipment_family(family)
	if family not in SUPPORTED_CHARACTERS:
		return _result(false, "未知角色。")
	var prev_slot := int(profile.equipment.avatars.get(family, 1))
	if prev_slot <= 1:
		return _result(false, "当前穿戴的是默认时装。")
	var prev_flag := _avatar_flag_for_slot(family, prev_slot)
	if not prev_flag.is_empty():
		profile.inventory[prev_flag] = 1
	profile.equipment.avatars[family] = 1
	return _result(true, "已恢复默认时装。")


## Quests (DefineSprite_2998): auto-refresh, claim reward, and return equipped quest items.
func refresh_quests(profile: Dictionary) -> void:
	normalize(profile)
	if int(profile.quests.daily_1) == 0 and (is_infinite_currency(profile) or int(profile.progress.pama_stones) >= 200):
		profile.quests.daily_1 = 1
	if int(profile.quests.daily_2) == 0 and int(profile.progress.tower_clears) >= 30:
		profile.quests.daily_2 = 1


func claim_quest(profile: Dictionary, quest_id: String) -> Dictionary:
	refresh_quests(profile)
	var q := _find_by_id(catalog().get("quests", []), quest_id)
	if q.is_empty():
		return _result(false, "未知任务。")
	if quest_id == "daily_4":
		var state := int(profile.quests.get("daily_4", 0))
		if state in [1, 2, 3, 4]:
			var fam: String = str(SUPPORTED_CHARACTERS[state - 1])
			if int(profile.equipment.avatars.get(fam, 1)) != 6:
				profile.inventory["av_%s_6" % fam.replace("_", "")] = 1
			profile.quests.daily_4 = 0
			return _result(true, "已领取 2觉时装 奖励!")
		return _result(false, "尚未满足任务奖励的领取条件。")
	var conds: Array = q.get("cond_keys", [])
	for ck: String in conds:
		var val := int(profile.quests.get(ck, 0))
		if val == 2:
			return _result(false, "该任务奖励已领取。")
		if val != 1:
			return _result(false, "尚未满足任务奖励的领取条件。")
	var cost_pama := int(q.get("cost_pama", 0))
	if cost_pama > 0:
		if not _has_pama(profile, cost_pama):
			return _result(false, "泰拉石不足 200 个。")
		_spend_pama(profile, cost_pama)
	profile.inventory[str(q.reward_flag)] = 1
	profile.quests[str(conds[0])] = 2
	return _result(true, "任务完成! " + str(q.reward_text))


func return_quest_equip(profile: Dictionary, kind: String, slot: int) -> Dictionary:
	normalize(profile)
	if kind not in ["necklaces", "rings"]:
		return _result(false, "无效装备类别。")
	var changed := false
	for fam: String in SUPPORTED_CHARACTERS:
		if int(profile.equipment[kind].get(fam, 0)) == slot:
			profile.equipment[kind][fam] = 0
			changed = true
	if not changed:
		return _result(false, "当前没有角色装备该任务饰品。")
	var item := _find_by_slot(catalog().get(kind, []), slot)
	if not item.is_empty():
		profile.inventory[str(item.flag)] = 1
	return _result(true, "已将任务饰品放回仓库。")


## Exact Title Button "汉化破解By 晓之车" (DefineButton2_1597).
func apply_xiaozhiche(profile: Dictionary) -> Dictionary:
	normalize(profile)
	var cat := catalog()
	profile.cheats.xiaozhiche_active = true
	profile.cheats.infinite_currency = true
	profile.cheats.wing = true
	profile.settings.auto_save = false
	profile.progress.difficulty_level = 4
	profile.progress.tower_clears = maxi(1, int(profile.progress.tower_clears))
	profile.progress.tower_unlocked = true
	profile.progress.patap = 2
	# Unlock characters & master badges
	for key: String in ["unlock_crt4", "unlock_crt5", "master_crt0", "master_crt1", "master_crt2", "master_crt3"]:
		profile.inventory[key] = 1
	# Unlock all weapons, ornaments, avatars, skills
	for fam: String in cat.get("weapons", {}):
		for it: Dictionary in cat.weapons[fam]:
			profile.inventory[str(it.flag)] = 1
	for group: String in ["necklaces", "bracelets", "rings", "avatars", "skills"]:
		for it: Dictionary in cat.get(group, []):
			profile.inventory[str(it.flag)] = 1
	# Complete quest flags (1 = ready)
	for qk: String in profile.quests:
		profile.quests[qk] = 1
	# Equip exact DefineButton2_1597 loadouts!
	profile.equipment.weapons = {"crt_0": 5, "crt_1": 5, "crt_2": 5, "crt_3": 8}
	for fam: String in SUPPORTED_CHARACTERS:
		profile.equipment.necklaces[fam] = 8
		profile.equipment.bracelets[fam] = 8
		profile.equipment.rings[fam] = 6
		profile.equipment.avatars[fam] = 6
	return _result(true, "已激活「汉化破解By 晓之车」：全角色/全难度/全装备/全时装/翅膀/无限资源已解锁，枪炮师获得4代时装与满配强化！")


## Exact Shop SPACE Cheat Console (DefineSprite_1634, DefineButton2_1625 & 1628).
func submit_cheat_code(profile: Dictionary, raw_code: String, stage: int = 1) -> Dictionary:
	normalize(profile)
	var code := raw_code.strip_edges()
	if stage == 1:
		match code:
			"可可和雷巴":
				profile.cheats.morethanbeast = false
				return {"ok": true, "next_frame": 4, "prompt": "2. 此版本的汉化是由谁制作的?", "default_input": "晓之车", "message": "第一题正确，请回答第二题。"}
			"showmethemoney":
				_add_gold(profile, 10000)
				return {"ok": true, "next_frame": 6, "message": "金币 +10000!"}
			"greedisgood":
				_add_cubes(profile, 1000)
				_add_pama(profile, 100)
				return {"ok": true, "next_frame": 6, "message": "无色小晶块 +1000，泰拉石 +100!"}
			"blacksheepwall":
				profile.progress.difficulty_level = 4
				return {"ok": true, "next_frame": 6, "message": "已解锁全部难度 (Slayer / Beast)!"}
			"thereisnospoon":
				profile.cheats.thereisnospoon = true
				return {"ok": true, "next_frame": 6, "message": "技能无冷却模式已开启 (thereisnospoon)!"}
			"morethanbeast":
				profile.cheats.morethanbeast = true
				return {"ok": true, "next_frame": 4, "prompt": "2. 请输入难度倍率 (>4 的整数):", "default_input": "输入>4的数字", "message": "请输入大于 4 的数字。"}
			"weaponmaster":
				profile.cheats.weaponmaster = true
				return {"ok": true, "next_frame": 6, "message": "武器大师模式已开启 (全部武器被动生效)!"}
			"secretweapon":
				profile.cheats.secretweapon = true
				return {"ok": true, "next_frame": 6, "message": "隐藏武器外观已开启 (secretweapon)!"}
			"wing":
				profile.cheats.wing = not bool(profile.cheats.wing)
				return {"ok": true, "next_frame": 6, "message": "翅膀外观已%s!" % ("开启" if profile.cheats.wing else "关闭")}
			"showurl":
				return {"ok": true, "next_frame": 3, "replace_input": "www.mhhf.com", "message": "www.mhhf.com"}
			"showfps":
				profile.cheats.showfps = true
				return {"ok": true, "next_frame": 6, "message": "FPS 帧率显示已开启!"}
			"levitation":
				profile.cheats.levitation = true
				return {"ok": true, "next_frame": 6, "message": "浮空射击模式已开启 (levitation)!"}
			"car", "car()", "_global.car", "_global.car()":
				var trig: Dictionary = TowerManagerScript.car_password_trigger(code)
				if bool(trig.get("accepted", false)):
					return {"ok": true, "next_frame": 6, "jump_stage": str(trig.stage_id), "message": "晓之车密码激活：进入坠落飞船过场 (root_95)!"}
				return {"ok": false, "next_frame": 3, "replace_input": "", "message": "未知秘籍代码。"}
			_:
				return {"ok": false, "next_frame": 3, "replace_input": "", "message": "未知秘籍代码。"}
	else:
		# Stage 2 (DefineButton2_1628)
		if bool(profile.cheats.get("morethanbeast", false)):
			if code.is_valid_int() and int(code) > 4:
				profile.cheats.whosyourdaddy = false
				profile.cheats.moretb = int(code)
				profile.cheats.morethanbeast = false
				return {"ok": true, "next_frame": 5, "message": "超越野兽倍率 moretb = %d 已生效 (已自动关闭无敌)!" % int(code)}
			return {"ok": false, "next_frame": 4, "message": "请输入大于 4 的整数。"}
		if code == "晓之车":
			if not bool(profile.cheats.whosyourdaddy) and int(profile.cheats.moretb) < 10:
				profile.cheats.whosyourdaddy = true
				return {"ok": true, "next_frame": 5, "message": "无敌/无限蓝模式 (whosyourdaddy) 已开启! 战斗中按 0 可复活。"}
			else:
				profile.cheats.whosyourdaddy = false
				return {"ok": true, "next_frame": 5, "message": "无敌模式已关闭。"}
		return {"ok": false, "next_frame": 4, "message": "回答错误。"}


## Full combat stat & passive snapshot derived from profile + character_id.
## Exact source parity with SWF frame_1/3833, frame_1/3835, frame_12/4398, and frame_1/3845.
func combat_bonuses(profile: Dictionary, character_id: String) -> Dictionary:
	normalize(profile)
	var fam := equipment_family(character_id)
	var eq: Dictionary = profile.get("equipment", {})
	var ch: Dictionary = profile.get("cheats", {})
	var weapon_id := int(eq.get("weapons", {}).get(fam, 0))
	var neck_id := int(eq.get("necklaces", {}).get(fam, 0))
	var brace_id := int(eq.get("bracelets", {}).get(fam, 0))
	var ring_id := int(eq.get("rings", {}).get(fam, 0))
	var avatar_id := int(eq.get("avatars", {}).get(fam, 1))
	# CRT5 shares CRT0 body sprites (3572..3703 -> 스핏압) for visual appearance,
	# while reading CRT3 (웨펀압/목걸이/팔찌/반지) for combat stats (3833/3835 crt>=3)!
	var visual_avatar_id := int(eq.get("avatars", {}).get("crt_0", 1)) if character_id == "crt_5" else avatar_id

	var hp_bonus := 0.0
	var mp_bonus := 0.0
	if neck_id == 1:
		hp_bonus += 20.0
	if brace_id == 1:
		hp_bonus += 15.0
	elif brace_id == 7:
		hp_bonus += 40.0
	elif brace_id == 8:
		hp_bonus += 20.0
	if ring_id == 1:
		hp_bonus += 10.0
	elif ring_id == 7:
		hp_bonus -= 50.0
		mp_bonus += 100.0
	elif ring_id == 8:
		mp_bonus += 30.0

	var move_speed := 0.0
	if avatar_id > 1:
		move_speed += 2.0
		var rare_bonus := (avatar_id == 3 or avatar_id == 6) if fam == "crt_0" else (avatar_id == 5 or avatar_id == 6)
		if rare_bonus:
			move_speed += 1.0
	if neck_id == 2 or ring_id == 7:
		move_speed += 5.0
	if ring_id == 1:
		move_speed += 1.0
	if brace_id == 7:
		move_speed -= 3.5

	var flat_hit_damage := 0.0
	if avatar_id > 1:
		flat_hit_damage += 5.0 # 3833 _2
	if neck_id == 7:
		flat_hit_damage += 20.0 # 3835 _7
	elif neck_id == 8:
		flat_hit_damage += 10.0 # 3835 _8
	if brace_id == 6:
		flat_hit_damage += 5.0 # 3835 _10
	if ring_id == 6:
		flat_hit_damage += 5.0 # 3835 _16
	elif ring_id == 7:
		flat_hit_damage += 12.0 # 3835 _17

	var prog: Dictionary = profile.get("progress", {})
	hp_bonus += float(prog.get("stage_hp_bonus", 0))
	mp_bonus += float(prog.get("stage_mp_bonus", 0))
	move_speed += float(prog.get("stage_speed_bonus", 0.0)) + float(prog.get("stage7_tuna_speed_bonus", 0))

	return {
		"character_id": character_id,
		"family": fam,
		"weapon_id": weapon_id,
		"necklace_id": neck_id,
		"bracelet_id": brace_id,
		"ring_id": ring_id,
		"avatar_id": avatar_id,
		"visual_avatar_id": visual_avatar_id,
		"hp_bonus": hp_bonus,
		"mp_bonus": mp_bonus,
		"move_speed": move_speed,
		"flat_hit_damage": flat_hit_damage,
		"no_knockback": brace_id == 8,
		"hp_drain_per_tick": 0.01 if neck_id == 7 else 0.0,
		"wing": bool(ch.get("wing", false)),
		"god_mode": bool(ch.get("whosyourdaddy", false)),
		"zero_cooldown": bool(ch.get("thereisnospoon", false)),
		"weaponmaster": bool(ch.get("weaponmaster", false)),
		"secretweapon": bool(ch.get("secretweapon", false)),
		"showfps": bool(ch.get("showfps", false)),
		"levitation": bool(ch.get("levitation", false)),
		"infinite_currency": bool(ch.get("infinite_currency", false)),
		"moretb": int(ch.get("moretb", 0)),
	}


func _avatar_flag_for_slot(family: String, slot: int) -> String:
	for it: Dictionary in catalog().get("avatars", []):
		if str(it.family) == family and int(it.slot) == slot:
			return str(it.flag)
		if str(it.family) == "all" and int(it.slot_by_family.get(family, -1)) == slot:
			return str(it.flag)
	return ""


func _find_by_slot(items: Array, slot: int) -> Dictionary:
	for it: Dictionary in items:
		if int(it.get("slot", -1)) == slot:
			return it
	return {}


func _find_by_id(items: Array, id: String) -> Dictionary:
	for it: Dictionary in items:
		if str(it.get("id", "")) == id:
			return it
	return {}


func _validate(profile: Dictionary) -> String:
	if not profile.get("progress") is Dictionary or not _nonnegative_integer(profile.progress.get("gold")):
		return "金币数据无效，未修改进度。"
	if not profile.get("inventory") is Dictionary or not _nonnegative_integer(profile.inventory.get("haring")):
		return "戒指库存数据无效，未修改进度。"
	if int(profile.inventory.haring) not in [0, 1]:
		return "戒指库存标记必须为 0 或 1。"
	if not profile.get("equipment") is Dictionary or not profile.equipment.get("rings") is Dictionary:
		return "戒指装备数据无效，未修改进度。"
	for id: String in SUPPORTED_CHARACTERS:
		if not _nonnegative_integer(profile.equipment.rings.get(id)):
			return "角色装备槽无效：" + id
	return ""


func _nonnegative_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0 and float(value) == floor(float(value)) and float(value) <= MAX_SAFE_INT


func _result(ok: bool, message: String) -> Dictionary:
	return {"ok": ok, "message": message}


func _shop_result(ok: bool, message: String, popup_frame: int) -> Dictionary:
	return {"ok": ok, "message": message, "popup_frame": popup_frame}
