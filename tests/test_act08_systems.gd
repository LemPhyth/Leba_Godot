extends SceneTree
## ACT08 Extra Systems Backend Suite:
## Verifies all 36 weapons, 24 ornaments, 17 avatars, 8 skills, 4 blueprint crafts,
## Gold & Mystery Pots, Full Warehouse, Wardrobe + Jar Head, Quests + Return Equip,
## and extended SaveStore round-trip with zero NaN/Infinity.
const Progression = preload("res://scripts/core/progression.gd")
const SaveStore = preload("res://scripts/services/save_store.gd")

var checks: Array[Dictionary] = []
var prog := Progression.new()


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + (" " + str(detail) if str(detail) != "" else ""))


func _fresh(gold := 0, pama := 0, cubes := 200) -> Dictionary:
	var p: Dictionary = SaveStore.new().default_profile()
	prog.normalize(p)
	p.progress["gold"] = gold
	p.progress["pama_stones"] = pama
	p.progress["clear_cubes"] = cubes
	return p


func _run() -> void:
	var cat: Dictionary = Progression.catalog()
	var weapon_total := 0
	for fam: String in ["crt_0", "crt_1", "crt_2", "crt_3"]:
		weapon_total += (cat.get("weapons", {}).get(fam, []) as Array).size()
	_check("catalog has all 36 weapons, 24 ornaments, 17 avatars, 8 skills, 4 crafts, 8 quests, 12 cheats",
		weapon_total == 36
		and (cat.get("necklaces", []) as Array).size() == 8
		and (cat.get("bracelets", []) as Array).size() == 8
		and (cat.get("rings", []) as Array).size() == 8
		and (cat.get("avatars", []) as Array).size() == 17
		and (cat.get("skills", []) as Array).size() == 8
		and (cat.get("crafts", []) as Array).size() == 4
		and (cat.get("quests", []) as Array).size() == 8
		and (cat.get("cheat_codes", []) as Array).size() == 12,
		{"weapons": weapon_total})

	# 1. Shop Buy / Sell (weapons, ornaments, cubes, pama stone, avatars, skills)
	var p := _fresh(14999, 0, 200)
	var r := prog.buy_item(p, "weapon", 1, "crt_0")
	_check("weapon buy rejects insufficient gold with popup f2", not r.ok and int(r.popup_frame) == 2 and int(p.inventory.get("w_crt0_1", 0)) == 0)
	p.progress.gold = 20000
	r = prog.buy_item(p, "weapon", 1, "crt_0")
	_check("weapon buy succeeds and spends exact 15000G (popup f5)", r.ok and int(r.popup_frame) == 5 and int(p.progress.gold) == 5000 and int(p.inventory.w_crt0_1) == 1)
	r = prog.buy_item(p, "weapon", 1, "crt_0")
	_check("duplicate weapon buy rejected with popup f3", not r.ok and int(r.popup_frame) == 3)
	r = prog.sell_item(p, "weapon", 1, "crt_0")
	_check("weapon sell refunds exact 1/5 (3000G, popup f6)", r.ok and int(r.popup_frame) == 6 and int(p.progress.gold) == 8000 and int(p.inventory.w_crt0_1) == 0)
	r = prog.sell_item(p, "weapon", 1, "crt_0")
	_check("selling unowned weapon rejected with popup f4", not r.ok and int(r.popup_frame) == 4)

	# Ornaments buy & sell
	p = _fresh(20000)
	_check("buy necklace n_1 (6000G)", prog.buy_item(p, "necklaces", 1).ok and int(p.progress.gold) == 14000 and int(p.inventory.n_1) == 1)
	_check("buy bracelet b_1 (4000G)", prog.buy_item(p, "bracelets", 1).ok and int(p.progress.gold) == 10000 and int(p.inventory.b_1) == 1)
	_check("buy ring haring (3000G)", prog.buy_item(p, "rings", 1).ok and int(p.progress.gold) == 7000 and int(p.inventory.haring) == 1)
	_check("sell necklace/bracelet/ring refunds 1/5",
		prog.sell_item(p, "necklaces", 1).ok and prog.sell_item(p, "bracelets", 1).ok and prog.sell_item(p, "rings", 1).ok
		and int(p.progress.gold) == 7000 + 1200 + 800 + 600)

	# Cubes & Pama Stones
	p = _fresh(2500, 2, 100)
	_check("buy cubes x10 (200G)", prog.buy_item(p, "cubes_10", 1).ok and int(p.progress.gold) == 2300 and int(p.progress.clear_cubes) == 110)
	_check("buy cubes x100 (2000G)", prog.buy_item(p, "cubes_100", 1).ok and int(p.progress.gold) == 300 and int(p.progress.clear_cubes) == 210)
	_check("sell pama stone (+1500G)", prog.sell_item(p, "pama_stone", 1).ok and int(p.progress.pama_stones) == 1 and int(p.progress.gold) == 1800)
	prog.sell_item(p, "pama_stone", 1)
	_check("sell pama stone at 0 rejected", not prog.sell_item(p, "pama_stone", 1).ok)

	# Avatars & Skills (with 2nd Awakening gate)
	p = _fresh(200000, 20, 200)
	_check("buy shop avatar av_crt0_2 (60000G)", prog.buy_item(p, "avatar", "av_crt0_2").ok and int(p.inventory.av_crt0_2) == 1 and int(p.progress.gold) == 140000)
	_check("duplicate avatar buy rejected", not prog.buy_item(p, "avatar", "av_crt0_2").ok)
	_check("buy EX skill flying_c4 (25000G + 5 pama)", prog.buy_item(p, "skill", "flying_c4").ok and int(p.inventory.sk_flying_c4) == 1 and int(p.progress.gold) == 115000 and int(p.progress.pama_stones) == 15)
	r = prog.buy_item(p, "skill", "awaken2_crt0")
	_check("2nd Awakening skill blocked without master badge (popup f7)", not r.ok and int(r.popup_frame) == 7)
	p.inventory.master_crt0 = 1
	r = prog.buy_item(p, "skill", "awaken2_crt0")
	_check("2nd Awakening skill succeeds with master badge (50000G + 12 pama)", r.ok and int(p.inventory.sk_awaken2_crt0) == 1 and int(p.progress.gold) == 65000 and int(p.progress.pama_stones) == 3)

	# 2. All 4 Craft Blueprints (missing mats, 90% success, 10% fail -> +50 cubes)
	p = _fresh(70000, 15, 200)
	_check("craft rejects missing materials", not prog.craft_weapon(p, "craft_death_auto", 0.5).ok)
	for mat: String in ["w_crt0_3", "w_crt1_6", "w_crt2_2", "w_crt3_1"]:
		p.inventory[mat] = 1
	r = prog.craft_weapon(p, "craft_death_auto", 0.5)
	_check("craft succeeds under 0.9 roll, consumes mats/gold/pama and grants w_crt0_4",
		r.ok and bool(r.success) and int(p.inventory.w_crt0_4) == 1 and int(p.inventory.w_crt0_3) == 0
		and int(p.progress.gold) == 5000 and int(p.progress.pama_stones) == 5)
	# Failure path (roll >= 0.9 -> +50 cubes)
	p = _fresh(70000, 15, 200)
	for mat: String in ["w_crt1_3", "w_crt3_2", "w_crt0_1", "w_crt2_1"]:
		p.inventory[mat] = 1
	r = prog.craft_weapon(p, "craft_sunset", 0.95)
	_check("craft fail at roll 0.95 awards +50 cubes and does not grant weapon",
		r.ok and not bool(r.success) and int(p.inventory.get("w_crt1_4", 0)) == 0 and int(p.progress.clear_cubes) == 250)

	# 3. Gold Pot & Mystery Pot deterministic roll tables
	p = _fresh(2000)
	_check("gold pot rejects < 2500G", not prog.open_gold_pot(p, 0.001).ok)
	p = _fresh(25000)
	_check("gold pot jackpot 0.001 awards 80000G", int(prog.open_gold_pot(p, 0.001).reward_gold) == 80000 and int(p.progress.gold) == 25000 - 2500 + 80000)
	_check("gold pot 0.008 awards 50000G", int(prog.open_gold_pot(p, 0.008).reward_gold) == 50000)
	_check("gold pot 0.015 awards 20000G", int(prog.open_gold_pot(p, 0.015).reward_gold) == 20000)
	_check("gold pot 0.055 awards 3000G", int(prog.open_gold_pot(p, 0.055).reward_gold) == 3000)
	p = _fresh(50000, 0, 200)
	_check("mystery pot 0.001 grants Jar Head", prog.open_mystery_pot(p, 0.001).ok and int(p.inventory.get("av_jarhead", 0)) == 1)
	_check("mystery pot 0.005 grants w_crt2_9", prog.open_mystery_pot(p, 0.005).ok and int(p.inventory.get("w_crt2_9", 0)) == 1)
	_check("mystery pot 0.0065 grants w_crt1_8", prog.open_mystery_pot(p, 0.0065).ok and int(p.inventory.get("w_crt1_8", 0)) == 1)
	_check("mystery pot 0.0075 grants w_crt0_8", prog.open_mystery_pot(p, 0.0075).ok and int(p.inventory.get("w_crt0_8", 0)) == 1)
	_check("mystery pot 0.015 grants +10 pama", prog.open_mystery_pot(p, 0.015).ok and int(p.progress.pama_stones) == 10)
	_check("mystery pot 0.045 grants +1000 cubes", prog.open_mystery_pot(p, 0.045).ok and int(p.progress.clear_cubes) == 1200)

	# 4. Full Warehouse (weapons + ornaments + class locks + crt_5 -> crt_3 family)
	p = _fresh()
	p.inventory["w_crt0_1"] = 1
	p.inventory["w_crt0_5"] = 1
	_check("warehouse equips w_crt0_1", prog.equip_weapon(p, "crt_0", 1).ok and int(p.equipment.weapons.crt_0) == 1 and int(p.inventory.w_crt0_1) == 0)
	_check("warehouse swaps to w_crt0_5 and returns w_crt0_1", prog.equip_weapon(p, "crt_0", 5).ok and int(p.equipment.weapons.crt_0) == 5 and int(p.inventory.w_crt0_1) == 1 and int(p.inventory.w_crt0_5) == 0)
	_check("warehouse unequips weapon back to inventory", prog.unequip_weapon(p, "crt_0").ok and int(p.equipment.weapons.crt_0) == 0 and int(p.inventory.w_crt0_5) == 1)
	p.inventory["n_5"] = 1
	p.inventory["r_3"] = 1
	p.inventory["b_8"] = 1
	_check("crt0-only necklace n_5 rejects crt_1 and accepts crt_0", not prog.equip_ornament(p, "necklaces", 5, "crt_1").ok and prog.equip_ornament(p, "necklaces", 5, "crt_0").ok)
	_check("crt1-only ring r_3 rejects crt_0 and accepts crt_1", not prog.equip_ornament(p, "rings", 3, "crt_0").ok and prog.equip_ornament(p, "rings", 3, "crt_1").ok)
	_check("equip bracelet b_8 on crt_5 writes crt_3 shared family", prog.equip_ornament(p, "bracelets", 8, "crt_5").ok and int(p.equipment.bracelets.crt_3) == 8)
	_check("unequip bracelet b_8 clears crt_3 and keeps owned flag", prog.unequip_ornament(p, "bracelets", "crt_5").ok and int(p.equipment.bracelets.crt_3) == 0 and int(p.inventory.b_8) == 1)

	# 5. Wardrobe + Jar Head
	p = _fresh()
	p.inventory["av_crt0_2"] = 1
	p.inventory["av_crt0_6"] = 1
	p.inventory["av_jarhead"] = 1
	_check("wardrobe equips av_crt0_2", prog.equip_avatar(p, "av_crt0_2").ok and int(p.equipment.avatars.crt_0) == 2 and int(p.inventory.av_crt0_2) == 0)
	_check("wardrobe swaps to av_crt0_6 and returns av_crt0_2", prog.equip_avatar(p, "av_crt0_6").ok and int(p.equipment.avatars.crt_0) == 6 and int(p.inventory.av_crt0_2) == 1)
	_check("wardrobe equips Jar Head onto crt_0 (slot 3) and crt_3 (slot 5)",
		prog.equip_avatar(p, "av_jarhead", "crt_0").ok and int(p.equipment.avatars.crt_0) == 3
		and prog.equip_avatar(p, "av_jarhead", "crt_3").ok and int(p.equipment.avatars.crt_3) == 5)
	_check("wardrobe unequips crt_0 restores default 1 and returns Jar Head flag",
		prog.unequip_avatar(p, "crt_0").ok and int(p.equipment.avatars.crt_0) == 1 and int(p.inventory.av_jarhead) == 1)

	# 6. Quests + Return Equip
	p = _fresh(0, 210, 200)
	p.progress.tower_clears = 30
	prog.refresh_quests(p)
	_check("refresh_quests auto-completes daily_1 (200 pama) and daily_2 (30 tower)", int(p.quests.daily_1) == 1 and int(p.quests.daily_2) == 1)
	_check("claim daily_1 spends 200 pama and grants Crazy Necklace n_7", prog.claim_quest(p, "daily_1").ok and int(p.progress.pama_stones) == 10 and int(p.inventory.n_7) == 1 and int(p.quests.daily_1) == 2)
	prog.equip_ornament(p, "necklaces", 7, "crt_2")
	_check("return_quest_equip clears equipped n_7 back to inventory", prog.return_quest_equip(p, "necklaces", 7).ok and int(p.equipment.necklaces.crt_2) == 0 and int(p.inventory.n_7) == 1)
	p.quests.awaken_1_1 = 1
	p.quests.awaken_1_2 = 1
	_check("claim awaken_crt0 grants master_crt0 badge", prog.claim_quest(p, "awaken_crt0").ok and int(p.inventory.master_crt0) == 1)
	p.quests.daily_4 = 1
	_check("claim repeatable daily_4 grants av_crt0_6 and resets state to 0", prog.claim_quest(p, "daily_4").ok and int(p.inventory.av_crt0_6) == 1 and int(p.quests.daily_4) == 0)

	# 7. Extended Save/Load Round-Trip (with Xiaozhiche infinite_currency, zero NaN in JSON)
	var save_p := _fresh(12345, 77, 555)
	prog.apply_xiaozhiche(save_p)
	var save_path := "user://act08_systems_tests/run_%d_%d/profile.json" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	var store := SaveStore.new(save_path)
	_check("extended Xiaozhiche profile saves cleanly", store.save_profile(save_p) == OK, store.last_message)
	var raw_json := FileAccess.get_file_as_string(save_path)
	_check("saved JSON parses cleanly with zero NaN/Infinity tokens", JSON.parse_string(raw_json) is Dictionary and not raw_json.contains("NaN") and not raw_json.contains("Infinity"))
	var reloaded: Dictionary = SaveStore.new(save_path).load_profile()
	_check("fresh SaveStore round-trips all extended fields identically", reloaded.ok and reloaded.profile == save_p, reloaded.message)

	var failures := checks.filter(func(row: Dictionary) -> bool: return not row.passed).size()
	var report_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if report_dir.is_empty():
		report_dir = "res://artifacts/leba_act08_systems/tests"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	var f := FileAccess.open(report_dir.path_join("act08_systems.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "act08_systems", "checks": checks, "failures": failures}, "\t") + "\n")
		f.close()
	print("ACT08_SYSTEMS_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
