class_name Enemy9036HeavyMechController
extends LateEnemyController
## Stage 9 Gate 4 Rooms 2/4/5 - 重型机械警卫 (DefineSprite_9036 / inner 9031, cooldowns 8573/9033/9034).
## Exact SWF mechanics:
## - HP 700 (root_54) or HP 900 (root_58/root_60).
## - Melee slam (f5..44, superarmor f11, knockdown f30).
## - Gatling (f45..96, superarmor f57, hits f57/69/81).
## - Laser barrage (f97..184, superarmor f115, multi-hit f121..151).
## - Overload blast (f186..249, f216 deals -500 HP!).
## - High-speed charge (f259..295, knockdowns f277/286).

func _init() -> void:
	enemy_id = "enemy_9036"
	source_id = 9036
	display_name = "重型机械警卫"
	max_hp = 900.0
	move_speed = 2.0
	source_facing = -1
	contact_damage = 4.5
	knockdown_damage = 10.0
	knockback_px = 18.0
	timer_cycle_ticks = 420
	reward_by_nan = {0: 450, 1: 500, 2: 550, 3: 650, 4: 800}


func _get_hit_start_frame() -> int:
	return 250


func _get_frozen_frame() -> int:
	return 257


func _get_dead_frame() -> int:
	return 258


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 430.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(256, 250 + state_tick - 1)
		if state_tick >= 7:
			enter_state("idle", 1)
		return 0.0

	if state == "melee":
		source_frame = 5 + state_tick - 1
		superarmor = source_frame >= 11 and source_frame <= 38
		if source_frame == 30:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 44:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "gatling":
		source_frame = 45 + state_tick - 1
		superarmor = source_frame >= 57 and source_frame <= 88
		if source_frame in [57, 69, 81]:
			emit_stage_event("enemy_hitbox", {"kind": "ranged_hit", "damage": contact_damage, "knockback": 12.0})
		if source_frame >= 96:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "laser":
		source_frame = 97 + state_tick - 1
		superarmor = source_frame >= 115 and source_frame <= 165
		if source_frame in [121, 125, 129, 133, 139, 145, 151]:
			emit_stage_event("enemy_hitbox", {"kind": "laser_hit", "damage": contact_damage, "knockback": 10.0})
		if source_frame >= 184:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "overload":
		superarmor = true
		source_frame = 186 + state_tick - 1
		if source_frame == 216:
			emit_stage_event("mech_overload_blast", {"damage": 500.0})
		if source_frame >= 249:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "charge":
		superarmor = true
		source_frame = 259 + state_tick - 1
		if source_frame in [277, 286]:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 24.0})
		if source_frame >= 295:
			superarmor = false
			enter_state("idle", 1)
			return 0.0
		return dir * 5.0 if source_frame >= 270 else 0.0

	facing = int(dir)
	if timer_tick == 420 and int(cooldowns.get("overload", 0)) <= 0:
		cooldowns["overload"] = 360
		enter_state("overload", 186)
		return 0.0
	if dist >= 180.0 and int(cooldowns.get("laser", 0)) <= 0:
		cooldowns["laser"] = 180
		enter_state("laser", 97)
		return 0.0
	if dist >= 110.0 and dist < 240.0 and int(cooldowns.get("gatling", 0)) <= 0:
		cooldowns["gatling"] = 120
		enter_state("gatling", 45)
		return 0.0
	if dist <= 90.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 60
		enter_state("melee", 5)
		return 0.0
	if timer_tick == 210:
		enter_state("charge", 259)
		return 0.0
	if dist > 85.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
