class_name EquipmentEffectEngine
extends RefCounted
## Full 1:1 combat effect engine covering all 36 weapons (crt_0..3 w1..w9),
## all 24 ornaments (n1..n8, b1..b8, r1..r8), weaponmaster, and secretweapon.
## Pure decoupled module for single-point integration into battle.gd.

const SFX_CRT3_GUGU := preload("res://assets/audio/companions/3_gugu.mp3")

const EFFECT_PREFABS := {
	"gaebolg_punch": "res://scenes/effects/crt5/gaebolg_punch.tscn",
	"ice_needle": "res://scenes/effects/companions/fx_ice_needle.tscn",
	"explosion": "res://scenes/effects/companions/fx_explosion.tscn",
	"fire_blast": "res://scenes/effects/companions/fx_fire_blast.tscn",
	"light_flame": "res://scenes/effects/companions/fx_light_flame.tscn",
	"tombstone": "res://scenes/effects/companions/fx_tombstone.tscn",
	"dark_thunderbolt": "res://scenes/effects/companions/fx_dark_thunderbolt.tscn",
	"lava": "res://scenes/effects/companions/fx_lava.tscn",
	"earthquake_wave": "res://scenes/effects/companions/fx_earthquake_wave.tscn",
	"lightning": "res://scenes/effects/companions/fx_lightning.tscn",
	"fury_burst": "res://scenes/effects/companions/fx_fury_burst.tscn",
	"demon_clone": "res://scenes/effects/companions/fx_demon_clone.tscn",
	"kalla_aura": "res://scenes/effects/companions/fx_kalla_aura.tscn",
	"sword_wave_gugu": "res://scenes/effects/companions/fx_sword_wave_gugu.tscn",
	"secret_weapon_overlay": "res://scenes/effects/companions/fx_secret_weapon_overlay.tscn",
}

const DGUN_MAX_STACKS := 44

var family := "crt_0"
var character_id := "crt_0"
var weapon_id := 0
var necklace_id := 0
var bracelet_id := 0
var ring_id := 0
var avatar_id := 1
var weaponmaster := false
var secretweapon := false
var zero_cooldown := false

var profile_ref: Dictionary = {}
var bonuses_ref: Dictionary = {}

# Runtime dynamic combat state
var dgun_stacks := 0 # crt_0 w4 kill-stack damage bonus (0..44)
var gaebolg_active := false # Prevents overlapping _root.게이볼그 spawns
var gunhawk_active := false # Prevents overlapping _root.건호크 spawns
var dark_thunderbolt_active := false # Prevents overlapping _root.다크썬더볼트 spawns
var kalla_aura_active := false # r8 DefineSprite_4524 f2 active flag

var _rng_fn: Callable = Callable()


func set_rng(fn: Callable) -> void:
	_rng_fn = fn


func _roll() -> float:
	if _rng_fn.is_valid():
		return float(_rng_fn.call())
	return randf()


func _has_w(fam: String, slot: int) -> bool:
	if family != fam:
		return false
	return weaponmaster or weapon_id == slot


func configure(bonuses: Dictionary, profile: Dictionary = {}) -> void:
	bonuses_ref = bonuses.duplicate(true)
	profile_ref = profile
	family = str(bonuses.get("family", "crt_0"))
	character_id = str(bonuses.get("character_id", family))
	weapon_id = int(bonuses.get("weapon_id", 0))
	necklace_id = int(bonuses.get("necklace_id", 0))
	bracelet_id = int(bonuses.get("bracelet_id", 0))
	ring_id = int(bonuses.get("ring_id", 0))
	avatar_id = int(bonuses.get("avatar_id", 1))
	var ch: Dictionary = profile.get("cheats", {})
	weaponmaster = bool(bonuses.get("weaponmaster", ch.get("weaponmaster", false)))
	secretweapon = bool(bonuses.get("secretweapon", ch.get("secretweapon", false)))
	zero_cooldown = bool(bonuses.get("zero_cooldown", ch.get("thereisnospoon", false)))

	dgun_stacks = 0
	gaebolg_active = false
	gunhawk_active = false
	dark_thunderbolt_active = false
	kalla_aura_active = (ring_id == 8)


func set_weapon_id(new_weapon_id: int) -> void:
	weapon_id = new_weapon_id
	bonuses_ref["weapon_id"] = new_weapon_id


func is_secret_weapon_active() -> bool:
	return bool(get_secret_weapon_override().get("active", false))


func get_secret_weapon_override() -> Dictionary:
	if not secretweapon:
		return {"active": false}
	# Original AS2: ONLY crt_2 (DefineSprite_3800 f11, 5191/5201 f3) and crt_3 (DefineSprite_152 f11).
	# Gunners (crt_0, crt_1) and crt_4/crt_5 have no secretweapon override.
	if character_id == "crt_2":
		return {
			"active": true,
			"family": family,
			"sprite_id": 3800,
			"source_frame": 11,
			"frenzy_override_frame": 3,
			"visual_key": "equip_secret_weapon_crt2",
			"prefab": EFFECT_PREFABS["secret_weapon_overlay"],
			"damage_bonus": 0.0,
		}
	if character_id == "crt_3":
		return {
			"active": true,
			"family": family,
			"sprite_id": 152,
			"source_frame": 11,
			"visual_key": "equip_secret_weapon_crt3",
			"prefab": EFFECT_PREFABS["secret_weapon_overlay"],
			"damage_bonus": 0.0,
		}
	return {"active": false}


func get_passive_stats() -> Dictionary:
	var hp_bonus := 0.0
	var mp_bonus := 0.0
	var move_speed := 0.0
	var fire_stat := 0
	var fire_explosion_bonus := 0.0
	var bleed_tick_bonus := 0.0
	var bleed_mult := 1.0
	var penetration_passper := 55 # Flash default passper
	var no_knockback := false
	var hp_drain_per_tick := 0.0
	var unlocked_skills: Array[String] = []
	var slash_sfx_override := ""
	var skill_range_mult := 1.0
	var ice_conversion := false
	var shotgun_basic := false
	var pad_bullet := false
	var air_shot_auto := false
	var shock_duration := 50

	# Necklaces n1..n8
	match necklace_id:
		1:
			hp_bonus += 20.0
		2:
			move_speed += 5.0
		4:
			fire_stat += 35
			fire_explosion_bonus += 8.0
		7:
			hp_drain_per_tick = 0.01

	# Bracelets b1..b8
	match bracelet_id:
		1:
			hp_bonus += 15.0
		2:
			bleed_tick_bonus += 8.0
		3:
			fire_stat += 20
			fire_explosion_bonus += 5.0
		7:
			hp_bonus += 40.0
			move_speed -= 3.5
		8:
			hp_bonus += 20.0
			no_knockback = true

	# Rings r1..r8
	match ring_id:
		1:
			hp_bonus += 10.0
			move_speed += 1.0
		7:
			hp_bonus -= 50.0
			mp_bonus += 100.0
			move_speed += 5.0
		8:
			mp_bonus += 30.0

	# Weapon passives across crt_0..crt_3 (all 36 weapons)
	if _has_w("crt_0", 3):
		unlocked_skills.append("m61_mine")
		skill_range_mult = 1.30
		fire_stat += 15
		fire_explosion_bonus += 15.0
	if _has_w("crt_0", 4):
		penetration_passper = 85 # -30% pen
	if _has_w("crt_0", 5):
		ice_conversion = true
	if _has_w("crt_0", 6):
		penetration_passper = 1 # +100% pen
	if _has_w("crt_0", 7):
		air_shot_auto = true
	if _has_w("crt_0", 9):
		shotgun_basic = true

	if _has_w("crt_1", 2) or _has_w("crt_1", 8):
		bleed_tick_bonus += 8.0
	if _has_w("crt_1", 3):
		unlocked_skills.append("ex_air_raid")
	if _has_w("crt_1", 5):
		pad_bullet = true
	if _has_w("crt_1", 9):
		penetration_passper = 25 # +60% pen

	if _has_w("crt_2", 3):
		unlocked_skills.append("ex_gore_grasp")
		bleed_mult = 1.50
	if _has_w("crt_2", 5):
		slash_sfx_override = "katana"
	if _has_w("crt_2", 9):
		fire_stat += 12
		fire_explosion_bonus += 5.0

	if _has_w("crt_3", 2):
		shock_duration = 150
		slash_sfx_override = "greatsword"
	if _has_w("crt_3", 3):
		slash_sfx_override = "lightsaber"
	if character_id == "crt_3" and avatar_id == 4:
		# Original DefineSprite_1481/1489/1496: if (_root.crt == 3 && _root.웨펀압 == 4) attachSound("구구")
		slash_sfx_override = "sfx_crt3_gugu"
	if _has_w("crt_3", 5):
		move_speed += 3.0
		unlocked_skills.append("ex_weapon")

	return {
		"family": family,
		"weapon_id": weapon_id,
		"necklace_id": necklace_id,
		"bracelet_id": bracelet_id,
		"ring_id": ring_id,
		"weaponmaster": weaponmaster,
		"secretweapon": secretweapon,
		"hp_bonus": hp_bonus,
		"mp_bonus": mp_bonus,
		"move_speed": move_speed,
		"fire_stat": fire_stat,
		"fire_explosion_bonus": fire_explosion_bonus,
		"bleed_tick_bonus": bleed_tick_bonus,
		"bleed_mult": bleed_mult,
		"penetration_passper": penetration_passper,
		"no_knockback": no_knockback,
		"hp_drain_per_tick": hp_drain_per_tick,
		"unlocked_skills": unlocked_skills,
		"slash_sfx_override": slash_sfx_override,
		"skill_range_mult": skill_range_mult,
		"ice_conversion": ice_conversion,
		"shotgun_basic": shotgun_basic,
		"pad_bullet": pad_bullet,
		"air_shot_auto": air_shot_auto,
		"shock_duration": shock_duration,
		"kalla_aura_enabled": ring_id == 8,
		"dgun_stacks": dgun_stacks,
		"secret_weapon_override": get_secret_weapon_override(),
	}


func modify_cooldown(skill_id: String, base_frames: int, context: Dictionary = {}) -> int:
	if zero_cooldown:
		return 0
	var frames := base_frames

	# crt_0 w6: Fire Bullet (4070) 0 CD
	if _has_w("crt_0", 6) and skill_id in ["fire_bullet", "ammo_fire", "skill_a"]:
		return 0
	# crt_0 w8: Freeze Grenade (4083) starts at f220/330 (~1/3 CD)
	if _has_w("crt_0", 8) and skill_id in ["freeze_grenade", "grenade_g", "skill_g"]:
		frames = maxi(1, int(round(float(frames) * 0.33)))
	# crt_1 w6: Windmill (4125) -99% CD (starts at f108/109)
	if _has_w("crt_1", 6) and skill_id in ["windmill", "skill_d"]:
		frames = maxi(1, int(round(float(frames) * 0.01)))
	# crt_1 w9: Revenger (4142) near 0 CD (starts at f264)
	if _has_w("crt_1", 9) and skill_id in ["revenger", "skill_r_counter"]:
		return 0
	# crt_2 w2: Fury / Outrage (4189) -99% CD (starts at f375)
	if _has_w("crt_2", 2) and skill_id in ["fury", "outrage", "skill_e", "skill_r"]:
		frames = maxi(1, int(round(float(frames) * 0.01)))
	# crt_2 w7: Cross Slash (4176) 0 CD
	if _has_w("crt_2", 7) and skill_id in ["cross_slash", "skill_s"]:
		return 0
	# crt_2 w8: Outrage/Blood skill reduced CD (4193 f450)
	if _has_w("crt_2", 8) and skill_id in ["outrage_break", "blood_skill", "skill_t"]:
		frames = maxi(1, int(round(float(frames) * 0.60)))
	# b4 (crt_0): Neil Sniper cast time -70% (f7->f12 skip)
	if family == "crt_0" and bracelet_id == 4 and skill_id in ["sniper_cast", "neil_sniper_cast"]:
		frames = maxi(1, int(round(float(frames) * 0.30)))

	# Optional context override guard
	if bool(context.get("force_zero", false)):
		return 0
	return frames


func modify_damage(base_damage: float, context: Dictionary = {}) -> float:
	var dmg := base_damage
	var skill_id := str(context.get("skill_id", "basic"))
	var is_shot := bool(context.get("is_shot", false))
	var is_air := bool(context.get("air_attack", false))
	var enemy_frozen := bool(context.get("enemy_frozen", false))
	var enemy_bleeding := bool(context.get("enemy_bleeding", false))
	var enemy_shocked := bool(context.get("enemy_shocked", false))
	var silver_bullet := bool(context.get("silver_bullet", false))
	var is_fire_skill := bool(context.get("is_fire_skill", false))
	var combo := int(context.get("combo", 0))

	# Ornament flat & conditional damage (n5, n6, n7, n8, b5, b6, r2, r3, r6, r7, n4/b3 fire)
	if necklace_id == 7:
		dmg += 20.0
	elif necklace_id == 8:
		dmg += 10.0
	if necklace_id == 6 and enemy_shocked:
		dmg += 3.0
	if family == "crt_0" and necklace_id == 5 and skill_id in ["sniper", "neil_sniper"]:
		dmg += 20.0 # Original 40 -> 60 (+50% in AS2)

	if bracelet_id == 6:
		dmg += 5.0
	if bracelet_id == 5 and is_air:
		dmg += 7.0 if family in ["crt_0", "crt_1"] else 10.0

	if ring_id == 2 and enemy_bleeding:
		dmg += 5.0
	if family == "crt_1" and ring_id == 3:
		if skill_id == "mach_kick":
			dmg += 50.0
		elif skill_id in ["windmill", "windmill_follow", "air_raid"]:
			dmg += 35.0
	if ring_id == 6:
		dmg += 5.0
	elif ring_id == 7:
		dmg += 12.0

	# Fire elemental bonus (n4 +8, b3 +5, crt_0 w3 +15/+30 napalm, crt_2 w9 +5)
	if is_fire_skill:
		if necklace_id == 4:
			dmg += 8.0
		if bracelet_id == 3:
			dmg += 5.0
		if _has_w("crt_0", 3):
			dmg += 30.0 if skill_id == "napalm" else 15.0
		if _has_w("crt_2", 9):
			dmg += 5.0

	# crt_0 weapons damage modifiers
	if _has_w("crt_0", 4):
		dmg += float(mini(dgun_stacks, DGUN_MAX_STACKS))
	if _has_w("crt_0", 5):
		dmg += 8.0
		if enemy_frozen:
			dmg += 80.0
	if _has_w("crt_0", 6):
		dmg += 4.0
		if silver_bullet:
			dmg += 10.0
	if _has_w("crt_0", 9):
		if skill_id in ["sniper", "neil_sniper"]:
			dmg = maxf(dmg * 6.0, 300.0) # 1 shot dealing 300 dmg (600%+)
		elif skill_id == "basic":
			dmg += 35.0
		elif skill_id == "c4":
			dmg += 70.0
		elif skill_id in ["grenade", "grenade_h", "grenade_f", "grenade_g"]:
			dmg += 100.0
		elif skill_id in ["m61_mine", "napalm"]:
			dmg += 80.0
		elif skill_id != "basic":
			dmg *= 1.70

	# crt_1 weapons damage modifiers
	if _has_w("crt_1", 4):
		dmg += 8.0 if is_shot else 6.0
		var crit_chance := 0.05 if is_shot else 0.03
		if _roll() < crit_chance:
			dmg += 220.0
	if _has_w("crt_1", 5):
		dmg += 11.0 if is_shot else 8.0
		if _roll() < 0.001:
			dmg += 999999.0
	if _has_w("crt_1", 9) and is_shot:
		dmg += 4.0

	# crt_2 weapons damage modifiers
	if _has_w("crt_2", 4):
		dmg += 20.0
	if _has_w("crt_2", 5):
		dmg += 14.0
	if _has_w("crt_2", 7) and enemy_bleeding:
		dmg += 5.0
	if _has_w("crt_2", 8) and skill_id in ["mountainous_wheel", "outrage_break", "fury", "blood_skill"]:
		dmg += 8.0

	# crt_3 weapons damage modifiers
	if _has_w("crt_3", 2):
		dmg += 5.0
		if skill_id == "draw_sword":
			dmg += 110.0
	if _has_w("crt_3", 4):
		dmg += 8.0
	if _has_w("crt_3", 6):
		dmg += 3.0 + float(maxi(0, combo))
	if _has_w("crt_3", 8):
		dmg += 14.0

	return dmg


func on_attack(context: Dictionary = {}) -> Dictionary:
	var spawns: Array[Dictionary] = []
	var audio_cues: Array[Dictionary] = []
	var flags: Dictionary = {}
	var attack_id := str(context.get("attack_id", "basic"))
	var pos: Vector2 = context.get("position", Vector2.ZERO)
	var facing := -1 if int(context.get("facing", 1)) < 0 else 1

	# crt_0 w7: Air Shot auto-trigger when fire/silver ammo active
	if _has_w("crt_0", 7) and bool(context.get("air_attack", false)) and (bool(context.get("fire_bullet", false)) or bool(context.get("silver_bullet", false))):
		flags["air_shot_triggered"] = true
	# crt_0 w9: Basic becomes shotgun
	if _has_w("crt_0", 9) and attack_id == "basic":
		flags["shotgun_mode"] = true
	# crt_1 w5: Pad bullet override
	if _has_w("crt_1", 5):
		flags["projectile_override"] = "pad_bullet"
	# crt_1 w9: Faster shot frames
	if _has_w("crt_1", 9):
		flags["fast_shot_frames"] = true

	# Original DefineSprite_1481/1489/1496: 3_구구.mp3 plays ONLY when crt_3 wears Pigeon avatar (웨펀압 == 4)
	var play_gugu := (character_id == "crt_3" and avatar_id == 4)
	if play_gugu:
		audio_cues.append({
			"sound": "sfx_crt3_gugu",
			"stream": SFX_CRT3_GUGU,
			"stream_path": SFX_CRT3_GUGU.resource_path,
		})

	# crt_3 w3: Real-time weapon_id == 3 spawns sword wave (lightsaber slash cue unless Pigeon avatar overrides)
	if _has_w("crt_3", 3):
		flags["sword_wave_enabled"] = true
		if not play_gugu:
			audio_cues.append({"sound": "lightsaber"})
		if attack_id in ["draw_sword", "backstep_cutter", "illusion_sword_dance", "slash_wave"]:
			spawns.append({
				"effect_id": "sword_wave_gugu",
				"prefab": EFFECT_PREFABS["sword_wave_gugu"],
				"position": pos + Vector2(36.0 * float(facing), -16.0),
				"facing": facing,
				"extra": {"play_gugu": play_gugu},
			})

	# crt_3 w4: Light Flame on basic attacks & backstep cutter
	if _has_w("crt_3", 4) and attack_id in ["basic", "backstep_cutter"]:
		spawns.append({
			"effect_id": "light_flame",
			"prefab": EFFECT_PREFABS["light_flame"],
			"position": pos + Vector2(45.0 * float(facing), -20.0),
			"facing": facing,
		})

	# crt_3 w8: Demon Clone on attacks
	if _has_w("crt_3", 8):
		spawns.append({
			"effect_id": "demon_clone",
			"prefab": EFFECT_PREFABS["demon_clone"],
			"position": pos + Vector2(40.0 * float(facing), 0.0),
			"facing": facing,
		})

	# secretweapon visual consumption (crt_2 & crt_3 only)
	var sw_override := get_secret_weapon_override()
	if bool(sw_override.get("active", false)):
		flags["secret_weapon"] = sw_override

	return {"spawns": spawns, "audio_cues": audio_cues, "flags": flags}


func on_skill_cast(context: Dictionary = {}) -> Dictionary:
	var skill_id := str(context.get("skill_id", ""))
	var pos: Vector2 = context.get("position", Vector2.ZERO)
	var facing := -1 if int(context.get("facing", 1)) < 0 else 1
	var enemies: Array = context.get("enemies", [])
	var spawns: Array[Dictionary] = []
	var audio_cues: Array[Dictionary] = []
	var mods: Dictionary = {}

	# crt_0 w2: Neil Sniper +4 shots (5 -> 9)
	if _has_w("crt_0", 2) and skill_id in ["sniper", "neil_sniper"]:
		mods["sniper_ammo"] = 9
	# crt_0 w9: Neil Sniper 1 shot 600%+ dmg (overrides w2 if w9 equipped alone)
	if family == "crt_0" and weapon_id == 9 and skill_id in ["sniper", "neil_sniper"]:
		mods["sniper_ammo"] = 1
		mods["sniper_damage"] = 300.0
	# crt_0 w3: M-61 mine unlocked & +30% range
	if _has_w("crt_0", 3) and skill_id in ["grenade", "grenade_h", "grenade_f", "grenade_g", "fire_floor", "napalm", "m61_mine"]:
		mods["range_mult"] = 1.30
	# crt_0 w5: Ice conversion + extra freeze grenade
	if _has_w("crt_0", 5) and skill_id in ["grenade_g", "freeze_grenade", "fire_floor"]:
		mods["ice_conversion"] = true
		mods["extra_freeze_grenade"] = 1
	# crt_0 w7: Air Shot on skill cast
	if _has_w("crt_0", 7) and skill_id in ["air_shot", "jump_attack"]:
		mods["air_shot_auto"] = true

	# crt_1 w1: Wild Shot +5 shots
	if _has_w("crt_1", 1) and skill_id in ["wild_shot", "skill_e"]:
		mods["wild_shot_extra_hits"] = 5
	# crt_1 w3: EX Air Raid / Mach Kick / Windmill enhanced
	if _has_w("crt_1", 3) and skill_id in ["mach_kick", "windmill", "ex_air_raid"]:
		mods["enhanced_martial"] = true
	# crt_1 w7: Wild Shot triggers Fire Bullet
	if _has_w("crt_1", 7) and skill_id in ["wild_shot", "skill_e"]:
		mods["trigger_fire_bullet"] = true
	# r3 + crt_1 w6: Windmill cancel
	if family == "crt_1" and ring_id == 3 and _has_w("crt_1", 6) and skill_id == "windmill":
		mods["windmill_cancel"] = true

	# crt_2 w3: Fury spawns dual Real Fury at x +- 80; larger Mountainous Wheel & Outrage Break
	if _has_w("crt_2", 3):
		if skill_id in ["fury", "skill_e"]:
			spawns.append({"effect_id": "fury_burst", "prefab": EFFECT_PREFABS["fury_burst"], "position": pos + Vector2(-80.0, 0.0), "facing": facing, "variant": "real_fury"})
			spawns.append({"effect_id": "fury_burst", "prefab": EFFECT_PREFABS["fury_burst"], "position": pos + Vector2(80.0, 0.0), "facing": facing, "variant": "real_fury"})
		elif skill_id in ["mountainous_wheel", "outrage_break"]:
			mods["range_mult"] = 1.35
	# crt_2 w6: Mountainous Wheel & Outrage Break spawn Earthquake Shockwave
	if _has_w("crt_2", 6) and skill_id in ["mountainous_wheel", "outrage_break"]:
		spawns.append({
			"effect_id": "earthquake_wave",
			"prefab": EFFECT_PREFABS["earthquake_wave"],
			"position": pos + Vector2(60.0 * float(facing), 0.0),
			"facing": facing,
		})
	# crt_2 w8: Fury 30% spawns secondary Fury on every living enemy
	if _has_w("crt_2", 8) and skill_id in ["fury", "skill_e"]:
		if _roll() < 0.30:
			mods["secondary_fury_triggered"] = true
			if enemies.is_empty():
				spawns.append({"effect_id": "fury_burst", "prefab": EFFECT_PREFABS["fury_burst"], "position": pos + Vector2(90.0 * float(facing), 0.0), "facing": facing})
			else:
				for e: Variant in enemies:
					var epos := pos
					if e is Dictionary:
						if float(e.get("hp", 1.0)) <= 0.0:
							continue
						epos = e.get("position", Vector2(float(e.get("x", pos.x)), float(e.get("y", pos.y))))
					elif e is Node2D:
						if float(e.get("hp")) <= 0.0:
							continue
						epos = e.position
					spawns.append({"effect_id": "fury_burst", "prefab": EFFECT_PREFABS["fury_burst"], "position": epos, "facing": facing})

	# crt_3 w1: Raging Dragon Slash +3 dashes (3 -> 6)
	if _has_w("crt_3", 1) and skill_id in ["raging_dragon", "skill_e"]:
		mods["raging_dragon_hits"] = 6
	# crt_3 w2: Charge Crash shockwave
	if _has_w("crt_3", 2) and skill_id in ["charge_crash", "skill_d"]:
		spawns.append({
			"effect_id": "earthquake_wave",
			"prefab": EFFECT_PREFABS["earthquake_wave"],
			"position": pos + Vector2(50.0 * float(facing), 0.0),
			"facing": facing,
		})
	# crt_3 w3: Real-time sword wave on Draw Sword / Backstep Cutter / Illusion Sword Dance
	# (3_구구.mp3 plays ONLY when avatar_id == 4 Pigeon avatar; otherwise lightsaber sound)
	if _has_w("crt_3", 3) and skill_id in ["draw_sword", "backstep_cutter", "illusion_sword_dance"]:
		var wave_count := 4 if skill_id == "illusion_sword_dance" else 1
		var play_gugu := (character_id == "crt_3" and avatar_id == 4)
		mods["sword_wave_count"] = wave_count
		if play_gugu:
			audio_cues.append({
				"sound": "sfx_crt3_gugu",
				"stream": SFX_CRT3_GUGU,
				"stream_path": SFX_CRT3_GUGU.resource_path,
			})
		else:
			audio_cues.append({"sound": "lightsaber"})
		for i in range(wave_count):
			spawns.append({
				"effect_id": "sword_wave_gugu",
				"prefab": EFFECT_PREFABS["sword_wave_gugu"],
				"position": pos + Vector2((40.0 + 25.0 * float(i)) * float(facing), -16.0),
				"facing": facing,
				"extra": {"play_gugu": play_gugu},
			})
	# crt_3 w5: Charge Crash drag & Triple Slash/RDS enhanced
	if _has_w("crt_3", 5) and skill_id in ["charge_crash", "triple_slash", "raging_dragon"]:
		mods["charge_drag"] = (skill_id == "charge_crash")
		mods["enhanced_sword_skill"] = true
	# crt_3 w8: Triple Slash/RDS hits 3->5, Illusion Sword Dance subhits 1->2
	if _has_w("crt_3", 8):
		if skill_id in ["triple_slash", "raging_dragon"]:
			mods["extra_hits"] = 5
		elif skill_id == "illusion_sword_dance":
			mods["illusion_subhits"] = 2

	return {"spawns": spawns, "audio_cues": audio_cues, "mods": mods}


func on_hit_enemy(context: Dictionary = {}) -> Dictionary:
	var enemy_pos: Vector2 = context.get("enemy_position", Vector2.ZERO)
	var facing := -1 if int(context.get("facing", 1)) < 0 else 1
	var enemy_bleeding := bool(context.get("enemy_bleeding", false))
	var enemy_shocked := bool(context.get("enemy_shocked", false))
	var air_marker := bool(context.get("air_marker", false))

	var spawns: Array[Dictionary] = []
	var statuses: Array[Dictionary] = []
	var bonus_damage := 0.0
	var heal_hp := 0.0
	var heal_mp := 0.0
	var cubes_consumed := 0

	# crt_0 w1 (1%) & crt_0 w8 (3%): Gaebolg Punch
	if _has_w("crt_0", 1) or _has_w("crt_0", 8):
		var g_chance := 0.03 if _has_w("crt_0", 8) else 0.01
		if not gaebolg_active and _roll() < g_chance:
			gaebolg_active = true
			spawns.append({
				"effect_id": "gaebolg_punch",
				"prefab": EFFECT_PREFABS["gaebolg_punch"],
				"position": Vector2(0.0, enemy_pos.y),
				"facing": 1,
			})

	# crt_0 w5: 10% Ice Needle
	if _has_w("crt_0", 5) and _roll() < 0.10:
		spawns.append({
			"effect_id": "ice_needle",
			"prefab": EFFECT_PREFABS["ice_needle"],
			"position": enemy_pos,
			"facing": facing,
		})

	# crt_1 w2 / w8: 5% (normal) / 10% (air marker) Bleed
	if _has_w("crt_1", 2) or _has_w("crt_1", 8):
		var b_chance := 0.10 if air_marker else 0.05
		if _roll() < b_chance:
			statuses.append({"status": "bleed", "tick_bonus": 8.0})

	# crt_2 w1 / w9: 100% Explosion
	if _has_w("crt_2", 1) or _has_w("crt_2", 9):
		spawns.append({
			"effect_id": "explosion",
			"prefab": EFFECT_PREFABS["explosion"],
			"position": enemy_pos,
			"facing": facing,
		})
	# crt_2 w9: 8% Lava
	if _has_w("crt_2", 9) and _roll() < 0.08:
		spawns.append({
			"effect_id": "lava",
			"prefab": EFFECT_PREFABS["lava"],
			"position": enemy_pos,
			"facing": facing,
		})
	# crt_2 w5: 44% Tombstone
	if _has_w("crt_2", 5) and _roll() < 0.44:
		spawns.append({
			"effect_id": "tombstone",
			"prefab": EFFECT_PREFABS["tombstone"],
			"position": enemy_pos,
			"facing": facing,
		})
	# crt_2 w8: 8% on hitting bleeding enemy -> HP +2 & MP +2
	if _has_w("crt_2", 8) and enemy_bleeding and _roll() < 0.08:
		heal_hp += 2.0
		heal_mp += 2.0

	# crt_3 w2: 8% Shock (extended 150 ticks)
	if _has_w("crt_3", 2) and _roll() < 0.08:
		statuses.append({"status": "shock", "duration": 150})
	# crt_3 w4: 10% Explosion
	if _has_w("crt_3", 4) and _roll() < 0.10:
		spawns.append({
			"effect_id": "explosion",
			"prefab": EFFECT_PREFABS["explosion"],
			"position": enemy_pos,
			"facing": facing,
		})
	# crt_3 w7: 4% Shock+Stun; 20% vs shocked -> Lightning
	if _has_w("crt_3", 7):
		if _roll() < 0.04:
			statuses.append({"status": "shock", "duration": 50})
			statuses.append({"status": "stun", "duration": 40})
		if enemy_shocked and _roll() < 0.20:
			spawns.append({
				"effect_id": "lightning",
				"prefab": EFFECT_PREFABS["lightning"],
				"position": enemy_pos,
				"facing": facing,
			})
	# crt_3 w9: 15% Explosion, 15% Light Flame, 10% Fire Blast
	if _has_w("crt_3", 9):
		if _roll() < 0.15:
			spawns.append({"effect_id": "explosion", "prefab": EFFECT_PREFABS["explosion"], "position": enemy_pos, "facing": facing})
		if _roll() < 0.15:
			spawns.append({"effect_id": "light_flame", "prefab": EFFECT_PREFABS["light_flame"], "position": enemy_pos, "facing": facing})
		if _roll() < 0.10:
			spawns.append({"effect_id": "fire_blast", "prefab": EFFECT_PREFABS["fire_blast"], "position": enemy_pos, "facing": facing})

	# Ornaments on-hit triggers: n3, n6, r4, r5
	if necklace_id == 3:
		if _roll() < 0.04:
			statuses.append({"status": "bleed"})
		if _roll() < 0.01:
			spawns.append({"effect_id": "fury_burst", "prefab": EFFECT_PREFABS["fury_burst"], "position": enemy_pos, "facing": facing})
	if necklace_id == 6 and _roll() < 0.03:
		statuses.append({"status": "shock", "duration": 50})

	var avail_cubes := int(context.get("clear_cubes", profile_ref.get("progress", {}).get("clear_cubes", 0)))
	var inf_currency := bool(profile_ref.get("cheats", {}).get("infinite_currency", false))
	# r4: 2% vs bleeding consume 1 clear cube -> +100 dmg
	if ring_id == 4 and enemy_bleeding and (inf_currency or avail_cubes >= 1) and _roll() < 0.02:
		bonus_damage += 100.0
		if not inf_currency:
			cubes_consumed += 1
			avail_cubes -= 1
	# r5: 2% vs shocked consume 1 clear cube -> +100 dmg
	if ring_id == 5 and enemy_shocked and (inf_currency or avail_cubes >= 1) and _roll() < 0.02:
		bonus_damage += 100.0
		if not inf_currency:
			cubes_consumed += 1
			avail_cubes -= 1

	if cubes_consumed > 0 and profile_ref.get("progress") is Dictionary:
		profile_ref.progress["clear_cubes"] = maxi(0, int(profile_ref.progress.get("clear_cubes", 0)) - cubes_consumed)

	return {
		"spawns": spawns,
		"statuses": statuses,
		"bonus_damage": bonus_damage,
		"heal_hp": heal_hp,
		"heal_mp": heal_mp,
		"cubes_consumed": cubes_consumed,
	}


func on_player_hurt(context: Dictionary = {}) -> Dictionary:
	var player_pos: Vector2 = context.get("player_position", Vector2.ZERO)
	var facing := -1 if int(context.get("facing", 1)) < 0 else 1
	var spawns: Array[Dictionary] = []
	var restore_mp := 0.0
	var no_knockback := (bracelet_id == 8)

	# crt_1 w2 / w8: 5% spawn Gunhawk on hurt
	if (_has_w("crt_1", 2) or _has_w("crt_1", 8)) and not gunhawk_active and _roll() < 0.05:
		gunhawk_active = true
		spawns.append({
			"effect_id": "gunhawk",
			"animation": "res://generated/animations/crt1_gunhawk1.tres",
			"position": player_pos,
			"facing": facing,
		})
	# crt_1 w8: 30% restore +5 MP on hurt
	if _has_w("crt_1", 8) and _roll() < 0.30:
		restore_mp += 5.0
	# crt_2 w5: 44% spawn Dark Thunderbolt on hurt (if not already active)
	if _has_w("crt_2", 5) and not dark_thunderbolt_active and _roll() < 0.44:
		dark_thunderbolt_active = true
		spawns.append({
			"effect_id": "dark_thunderbolt",
			"prefab": EFFECT_PREFABS["dark_thunderbolt"],
			"position": player_pos,
			"facing": facing,
		})

	return {
		"spawns": spawns,
		"restore_mp": restore_mp,
		"no_knockback": no_knockback,
	}


func on_kill(_context: Dictionary = {}) -> Dictionary:
	var stacks_before := dgun_stacks
	if _has_w("crt_0", 4):
		dgun_stacks = mini(DGUN_MAX_STACKS, dgun_stacks + 1)
	return {
		"dgun_stacks": dgun_stacks,
		"dgun_gained": dgun_stacks - stacks_before,
	}


func step_tick(context: Dictionary = {}) -> Dictionary:
	var player_pos: Vector2 = context.get("player_position", Vector2.ZERO)
	var player_hp := float(context.get("player_hp", 100.0))
	var enemies: Array = context.get("enemies", [])
	var hp_drain := 0.0
	var pulled_enemies: Array[Dictionary] = []
	var kalla_hits: Array[Dictionary] = []

	# n7: HP drain -0.01/tick (while alive)
	if necklace_id == 7 and player_hp > 0.0:
		hp_drain = 0.01

	# crt_3 w2: Pull shocked enemies toward player +-2 px/tick
	if _has_w("crt_3", 2):
		for e: Variant in enemies:
			if e is Dictionary:
				if float(e.get("hp", 0.0)) <= 0.0 or not bool(e.get("shocked", false)):
					continue
				var ex := float(e.get("x", 0.0))
				var dx := 2.0 if ex < player_pos.x else (-2.0 if ex > player_pos.x else 0.0)
				if not is_zero_approx(dx):
					e["x"] = ex + dx
					pulled_enemies.append({"id": str(e.get("id", "")), "dx": dx})

	# r8: Kalla Black Flame aura (DefineSprite_4524 f2 -> 4523)
	if ring_id == 8:
		if player_hp <= 0.0:
			kalla_aura_active = false
		else:
			kalla_aura_active = true
			for e: Variant in enemies:
				if e is Dictionary:
					if float(e.get("hp", 0.0)) <= 0.0:
						continue
					var ex := float(e.get("x", 9999.0))
					var ey := float(e.get("y", player_pos.y))
					if absf(ex - player_pos.x) <= 55.0 and absf(ey - player_pos.y) <= 45.0:
						var stacks := int(e.get("kalla_stacks", 0)) + 1
						e["kalla_stacks"] = stacks
						e["hp"] = maxf(0.0, float(e.get("hp", 0.0)) - 2.0)
						kalla_hits.append({"id": str(e.get("id", "")), "kalla_stacks": stacks, "damage": 2.0})
	else:
		kalla_aura_active = false

	return {
		"hp_drain": hp_drain,
		"pulled_enemies": pulled_enemies,
		"kalla_aura_active": kalla_aura_active,
		"kalla_hits": kalla_hits,
	}


func spawn_effect_prefab(effect_id: String, parent_node: Node, pos: Vector2, facing: int = 1, extra: Dictionary = {}) -> Node2D:
	var path := str(EFFECT_PREFABS.get(effect_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node2D
	if inst == null:
		return null
	inst.position = pos
	if parent_node != null:
		parent_node.add_child(inst)
	if inst.has_method("configure_standalone"):
		inst.configure_standalone(facing, extra)
	return inst
