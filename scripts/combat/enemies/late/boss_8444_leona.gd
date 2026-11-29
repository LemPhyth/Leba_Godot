class_name Boss8444LeonaController
extends LateEnemyController
## Stage 8 Dual Boss 2 - 火焰的利昂娜 (DefineSprite_8444 / inner 8442, timer 8449 190f).
## Exact SWF mechanics:
## - HP 850, rewards 400/450/500/550/650, dmg 0.4/1.5.
## - Timer 8449 (190f): f150 -> flame barrage (frame 32..147, superarmor f32, SFX 8383 at f44, 7-hit barrage f44..115, knockdown f126).

const SFX_FLAME := preload("res://assets/audio/stages_late/8383.mp3")


func _init() -> void:
	enemy_id = "enemy_8444"
	source_id = 8444
	display_name = "火焰的利昂娜"
	max_hp = 850.0
	move_speed = 2.2
	source_facing = -1
	contact_damage = 0.4
	knockdown_damage = 1.5
	knockback_px = 12.0
	timer_cycle_ticks = 190
	reward_by_nan = {0: 400, 1: 450, 2: 500, 3: 550, 4: 650}
	audio_streams = {
		"leona_flame": SFX_FLAME,
	}


func _get_hit_start_frame() -> int:
	return 148


func _get_frozen_frame() -> int:
	return 154


func _get_dead_frame() -> int:
	return 155


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 400.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(153, 148 + state_tick - 1)
		if state_tick >= 6:
			enter_state("idle", 1)
		return 0.0

	if state == "attack":
		source_frame = 5 + state_tick - 1
		if source_frame == 10:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 31:
			enter_state("idle", 1)
		return 0.0

	if state == "flame":
		superarmor = true
		source_frame = 32 + state_tick - 1
		if source_frame == 44:
			trigger_sfx("leona_flame")
		if source_frame in [44, 58, 72, 84, 96, 106, 115]:
			emit_stage_event("enemy_hitbox", {"kind": "flame_hit", "damage": contact_damage, "knockback": 8.0})
		elif source_frame == 126:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 18.0})
		if source_frame >= 147:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	if timer_tick == 150:
		enter_state("flame", 32)
		return 0.0
	if dist <= 90.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 45
		enter_state("attack", 5)
		return 0.0
	if dist > 80.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
