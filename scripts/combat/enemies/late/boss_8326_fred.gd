class_name Boss8326FredController
extends LateEnemyController
## Stage 7 Boss - 废墟守护者弗雷德 (DefineSprite_8326 / inner 8317, timer 8394 700f).
## Exact SWF mechanics:
## - HP 1100, rewards 600/650/700/750/850, drops Sonic/Pre.
## - Timer 8394 (700f): f101/320/500 -> ranged barrage (115); f700 -> swamp summon (186).
## - Inner 8317 f70 triggers map darkness (_root.맵.암전), f211 triggers swamp 8280.
## - Death f232 clears swamp 8280 & Blache 8395.

func _init() -> void:
	enemy_id = "enemy_8326"
	source_id = 8326
	display_name = "废墟守护者弗雷德"
	max_hp = 1100.0
	move_speed = 2.5
	source_facing = -1
	contact_damage = 3.0
	knockdown_damage = 8.0
	knockback_px = 18.0
	timer_cycle_ticks = 700
	reward_by_nan = {0: 600, 1: 650, 2: 700, 3: 750, 4: 850}


func _get_hit_start_frame() -> int:
	return 226


func _get_frozen_frame() -> int:
	return 231


func _get_dead_frame() -> int:
	return 232


func _on_death(damage_info: Dictionary) -> void:
	emit_stage_event("clear_swamp_and_blache", {"swamp_id": 8280, "blache_id": 8395})
	super._on_death(damage_info)


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 420.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(230, 226 + state_tick - 1)
		if state_tick >= 5:
			enter_state("idle", 1)
		return 0.0

	if state == "attack":
		superarmor = true
		source_frame = 5 + state_tick - 1
		if source_frame in [9, 46, 49]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		elif source_frame in [16, 28]:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": knockback_px})
		if source_frame >= 64:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "darkness":
		superarmor = true
		source_frame = 65 + state_tick - 1
		if source_frame == 70:
			emit_stage_event("map_darkness", {"duration_ticks": 90})
		elif source_frame == 101:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 24.0})
		if source_frame >= 114:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "ranged":
		superarmor = true
		source_frame = 115 + state_tick - 1
		if source_frame in [121, 126, 130, 134, 138, 142, 145, 149, 153]:
			emit_stage_event("enemy_hitbox", {"kind": "ranged_hit", "damage": contact_damage, "knockback": 10.0})
		if source_frame >= 185:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "swamp":
		superarmor = true
		source_frame = 186 + state_tick - 1
		if source_frame == 211:
			emit_stage_event("summon_swamp", {"swamp_id": 8280})
		if source_frame >= 225:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	# Idle/move transitions driven by authentic timer 8394 & distance triggers
	facing = int(dir)
	if timer_tick == 700:
		enter_state("swamp", 186)
		return 0.0
	if timer_tick in [101, 320, 500]:
		enter_state("ranged", 115)
		return 0.0
	if dist <= 85.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 55
		enter_state("attack", 5)
		return 0.0
	if dist <= 180.0 and int(cooldowns.get("darkness", 0)) <= 0:
		cooldowns["darkness"] = 220
		enter_state("darkness", 65)
		return 0.0
	if dist > 80.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
