class_name Enemy8721TurretController
extends LateEnemyController
## Stage 9 Gate 2 - 导弹炮塔 (DefineSprite_8721 / inner 8719, timer 8762 699f).
## Exact SWF mechanics:
## - HP 65, stationary turret.
## - Salvo 1 (f2..74): launches 4 missile pods (미살/미살투/미살쓰리/미살포 at f2/18/36/51), each plays SFX 8708 (missile_launch)!
## - Salvo 2 (f76..159): homing pods 8714 at f83/102/121.
## - Laser sweep (f160..225): knockdown sweep f160.

const SFX_MISSILE := preload("res://assets/audio/stages_late/8708.mp3")


func _init() -> void:
	enemy_id = "enemy_8721"
	source_id = 8721
	display_name = "导弹炮塔"
	max_hp = 65.0
	move_speed = 0.0
	source_facing = -1
	contact_damage = 4.0
	knockdown_damage = 10.0
	knockback_px = 18.0
	timer_cycle_ticks = 699
	reward_by_nan = {0: 200, 1: 250, 2: 300, 3: 350, 4: 450}
	audio_streams = {
		"missile_launch": SFX_MISSILE,
	}


func _get_dead_frame() -> int:
	return 226


func _step_behavior(_context: Dictionary) -> float:
	if state == "salvo1":
		source_frame = 2 + state_tick - 1
		if source_frame in [2, 18, 36, 51]:
			trigger_sfx("missile_launch", 2400.0 / 44100.0)
			emit_stage_event("turret_missile_pod", {"pod_frame": source_frame, "damage": contact_damage})
		if source_frame >= 74:
			enter_state("idle", 1)
		return 0.0

	if state == "salvo2":
		source_frame = 76 + state_tick - 1
		if source_frame in [83, 102, 121]:
			emit_stage_event("turret_homing_missile", {"frame": source_frame, "damage": contact_damage})
		if source_frame >= 159:
			enter_state("idle", 1)
		return 0.0

	if state == "sweep":
		source_frame = 160 + state_tick - 1
		if source_frame == 160:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 24.0})
		if source_frame >= 225:
			enter_state("idle", 1)
		return 0.0

	if timer_tick == 120:
		enter_state("salvo1", 2)
	elif timer_tick == 360:
		enter_state("salvo2", 76)
	elif timer_tick == 600:
		enter_state("sweep", 160)
	else:
		enter_state("idle", 1)
	return 0.0
