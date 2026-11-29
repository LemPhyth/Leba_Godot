class_name Boss8435EstherController
extends LateEnemyController
## Stage 8 Dual Boss 1 - 天照的埃斯特 (DefineSprite_8435 / inner 8432, timer 8447 600f).
## Exact SWF mechanics:
## - HP 850, rewards 400/450/500/550/650, knockback 15, dmg 3/2.
## - SFX 8366 at f35/62/89/116 (esther_cast), SFX 8367 at f54/81/108/135 (esther_drop).
## - Summons Pumpkin hazards 1395: f55->pumpkin 1, f82->pumpkin 2, f109->pumpkin 3, f136->all 3 pumpkins.

const SFX_CAST := preload("res://assets/audio/stages_late/8366.mp3")
const SFX_DROP := preload("res://assets/audio/stages_late/8367.mp3")

var _pumpkin_cycle := 0


func _init() -> void:
	enemy_id = "enemy_8435"
	source_id = 8435
	display_name = "天照的埃斯特"
	max_hp = 850.0
	move_speed = 2.0
	source_facing = -1
	contact_damage = 3.0
	knockdown_damage = 2.0
	knockback_px = 15.0
	timer_cycle_ticks = 600
	reward_by_nan = {0: 400, 1: 450, 2: 500, 3: 550, 4: 650}
	audio_streams = {
		"esther_cast": SFX_CAST,
		"esther_drop": SFX_DROP,
	}


func _get_hit_start_frame() -> int:
	return 170


func _get_frozen_frame() -> int:
	return 176


func _get_dead_frame() -> int:
	return 177


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 450.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(175, 170 + state_tick - 1)
		if state_tick >= 6:
			enter_state("idle", 1)
		return 0.0

	if state == "attack":
		source_frame = 5 + state_tick - 1
		superarmor = source_frame >= 10 and source_frame <= 28
		if source_frame == 11:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 33:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state in ["pumpkin1", "pumpkin2", "pumpkin3", "pumpkin_all"]:
		var start_f := 34
		var end_f := 60
		var cast_f := 35
		var drop_f := 54
		var trig_f := 55
		var targets := [1]
		if state == "pumpkin2":
			start_f = 61; end_f = 87; cast_f = 62; drop_f = 81; trig_f = 82; targets = [2]
		elif state == "pumpkin3":
			start_f = 88; end_f = 114; cast_f = 89; drop_f = 108; trig_f = 109; targets = [3]
		elif state == "pumpkin_all":
			start_f = 115; end_f = 141; cast_f = 116; drop_f = 135; trig_f = 136; targets = [1, 2, 3]
		superarmor = true
		source_frame = start_f + state_tick - 1
		if source_frame == cast_f:
			trigger_sfx("esther_cast")
		elif source_frame == drop_f:
			trigger_sfx("esther_drop")
		elif source_frame == trig_f:
			emit_stage_event("trigger_pumpkins", {"indices": targets})
		if source_frame >= end_f:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "special":
		source_frame = 142 + state_tick - 1
		if source_frame == 148:
			emit_stage_event("enemy_hitbox", {"kind": "ranged_hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 169:
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	if timer_tick in [150, 300, 450, 600]:
		_pumpkin_cycle = (_pumpkin_cycle % 4) + 1
		match _pumpkin_cycle:
			1: enter_state("pumpkin1", 34)
			2: enter_state("pumpkin2", 61)
			3: enter_state("pumpkin3", 88)
			_: enter_state("pumpkin_all", 115)
		return 0.0

	if dist <= 75.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 50
		enter_state("attack", 5)
		return 0.0
	if dist >= 130.0 and dist <= 280.0 and int(cooldowns.get("special", 0)) <= 0:
		cooldowns["special"] = 90
		enter_state("special", 142)
		return 0.0
	if dist > 75.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
