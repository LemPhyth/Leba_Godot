class_name Boss8565AgentTController
extends LateEnemyController
## Stage 9 Gate 1 Boss - 特工 T (DefineSprite_8565 / inner 8556, cooldowns 8558 135f & 8559 164f, timer 8640 667f).
## Exact SWF mechanics:
## - HP 1600, spawns after Wave 1 (4 zombies 8624) in root_43.
## - Revive/Heal skill (f240..291): f256/262/282/288 heals/revives fallen 8624 zombies!
## - 4-wave ranged barrage (f164..239) with knockdowns f175/194/213/232 and screen shakes.

func _init() -> void:
	enemy_id = "enemy_8565"
	source_id = 8565
	display_name = "特工 T"
	max_hp = 1600.0
	move_speed = 2.4
	source_facing = -1
	contact_damage = 4.0
	knockdown_damage = 10.0
	knockback_px = 18.0
	timer_cycle_ticks = 667
	reward_by_nan = {0: 600, 1: 700, 2: 800, 3: 900, 4: 1100}


func _get_hit_start_frame() -> int:
	return 292


func _get_frozen_frame() -> int:
	return 301


func _get_dead_frame() -> int:
	return 302


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 450.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(300, 292 + state_tick - 1)
		if state_tick >= 9:
			enter_state("idle", 1)
		return 0.0

	if state == "attack":
		source_frame = 5 + state_tick - 1
		superarmor = true
		if source_frame in [6, 8, 18]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		elif source_frame == 31:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 45:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "combo":
		source_frame = 46 + state_tick - 1
		superarmor = true
		if source_frame in [48, 143]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage * 1.25, "knockback": knockback_px})
		if source_frame >= 162:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "barrage":
		source_frame = 164 + state_tick - 1
		superarmor = true
		if source_frame in [164, 183, 202, 221]:
			emit_stage_event("enemy_hitbox", {"kind": "ranged_hit", "damage": contact_damage, "knockback": 14.0})
		elif source_frame in [175, 194, 213, 232]:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 5.0})
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 239:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "revive":
		source_frame = 240 + state_tick - 1
		superarmor = true
		if source_frame in [256, 262, 282, 288]:
			emit_stage_event("revive_zombies", {"heal_amount": 350.0, "revive_ratio": 0.5, "frame": source_frame})
		if source_frame in [251, 277]:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 5.0})
		if source_frame >= 291:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	var fallen_zombies := int(context.get("fallen_zombies", 0))
	if (fallen_zombies > 0 or timer_tick == 667) and int(cooldowns.get("revive", 0)) <= 0:
		cooldowns["revive"] = 164
		enter_state("revive", 240)
		return 0.0
	if dist >= 160.0 and int(cooldowns.get("barrage", 0)) <= 0:
		cooldowns["barrage"] = 135
		enter_state("barrage", 164)
		return 0.0
	if dist <= 95.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 50
		enter_state("attack" if (total_ticks % 2 == 0) else "combo", 5 if (total_ticks % 2 == 0) else 46)
		return 0.0
	if dist > 85.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
