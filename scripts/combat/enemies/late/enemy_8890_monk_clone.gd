class_name Enemy8890MonkCloneController
extends LateEnemyController
## Stage 9 Gate 3 - 特工 R 分身 / 蓝拳分身 (DefineSprite_8890 / inner 8888, timers 8915/8916/8918).
## Exact SWF mechanics:
## - HP 900, 3 clones (적/적2/적3) with totems 8793 and kill-order puzzle 8910.
## - Consumes ALL 7 dedicated SFX at exact inner 8888 frames:
##   8799 (f12 totem), 8802 (f21/139/176 jab), 8805 (f30/148/171 hook), 8806 (f36 upper),
##   8808 (f49 combo), 8830 (f96 hurricane), 8842 (f125 ground slam).

const SFX_TOTEM := preload("res://assets/audio/stages_late/8799.mp3")
const SFX_JAB := preload("res://assets/audio/stages_late/8802.mp3")
const SFX_HOOK := preload("res://assets/audio/stages_late/8805.mp3")
const SFX_UPPER := preload("res://assets/audio/stages_late/8806.mp3")
const SFX_COMBO := preload("res://assets/audio/stages_late/8808.mp3")
const SFX_HURRICANE := preload("res://assets/audio/stages_late/8830.mp3")
const SFX_SLAM := preload("res://assets/audio/stages_late/8842.mp3")

@export var clone_slot := 1  # 1=적, 2=적2, 3=적3


func _init() -> void:
	enemy_id = "enemy_8890"
	source_id = 8890
	display_name = "特工 R 分身"
	max_hp = 900.0
	move_speed = 2.8
	source_facing = -1
	contact_damage = 3.5
	knockdown_damage = 9.0
	knockback_px = 16.0
	timer_cycle_ticks = 300
	reward_by_nan = {0: 350, 1: 400, 2: 450, 3: 500, 4: 600}
	audio_streams = {
		"monk_totem": SFX_TOTEM,
		"monk_jab": SFX_JAB,
		"monk_hook": SFX_HOOK,
		"monk_upper": SFX_UPPER,
		"monk_combo": SFX_COMBO,
		"monk_hurricane": SFX_HURRICANE,
		"monk_slam": SFX_SLAM,
	}


func _get_hit_start_frame() -> int:
	return 155


func _get_frozen_frame() -> int:
	return 162


func _get_dead_frame() -> int:
	return 163


func _on_death(damage_info: Dictionary) -> void:
	emit_stage_event("gate3_clone_killed", {"clone_slot": clone_slot})
	super._on_death(damage_info)


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 420.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(161, 155 + state_tick - 1)
		if state_tick >= 7:
			enter_state("idle", 1)
		return 0.0

	if state == "totem":
		source_frame = 5 + state_tick - 1
		if source_frame == 12:
			trigger_sfx("monk_totem")
			emit_stage_event("plant_totem", {"clone_slot": clone_slot, "x": ex})
		elif source_frame == 13:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 2.0})
		if source_frame >= 20:
			enter_state("idle", 1)
		return 0.0

	if state == "combo":
		source_frame = 21 + state_tick - 1
		if source_frame == 21:
			trigger_sfx("monk_jab", 1400.0 / 44100.0)
		elif source_frame == 30:
			trigger_sfx("monk_hook", 200.0 / 44100.0)
		elif source_frame == 36:
			trigger_sfx("monk_upper")
		elif source_frame == 49:
			trigger_sfx("monk_combo")
		if source_frame in [23, 30, 37, 51, 58, 64]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 80:
			enter_state("idle", 1)
		return 0.0

	if state == "hurricane":
		superarmor = true
		source_frame = 81 + state_tick - 1
		if source_frame == 96:
			trigger_sfx("monk_hurricane")
			emit_stage_event("screen_shake", {"dx": 4.0, "dy": 0.0})
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage * 1.4, "knockback": 20.0})
		if source_frame >= 110:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "slam":
		superarmor = true
		source_frame = 111 + state_tick - 1
		if source_frame == 125:
			trigger_sfx("monk_slam")
		elif source_frame == 126:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 2.0})
		elif source_frame == 128:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 138:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "rush":
		source_frame = 139 + state_tick - 1
		if source_frame == 139:
			trigger_sfx("monk_jab", 1400.0 / 44100.0)
		elif source_frame == 148:
			trigger_sfx("monk_hook", 200.0 / 44100.0)
		if source_frame in [141, 148]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": 12.0})
		if source_frame >= 154:
			enter_state("idle", 1)
		return 0.0

	if state == "pull":
		superarmor = true
		source_frame = 166 + state_tick - 1
		if source_frame == 171:
			trigger_sfx("monk_hook", 200.0 / 44100.0)
		elif source_frame == 176:
			trigger_sfx("monk_jab", 1400.0 / 44100.0)
			emit_stage_event("pull_player", {"target_x": ex + dir * 32.0})
		if source_frame in [171, 176, 196]:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": 8.0})
		elif source_frame in [224, 230]:
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 245:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	if timer_tick == 60:
		enter_state("totem", 5)
		return 0.0
	if timer_tick == 120:
		enter_state("hurricane", 81)
		return 0.0
	if timer_tick == 180:
		enter_state("slam", 111)
		return 0.0
	if timer_tick == 240:
		enter_state("pull", 166)
		return 0.0
	if dist <= 70.0 and int(cooldowns.get("combo", 0)) <= 0:
		cooldowns["combo"] = 60
		enter_state("combo" if (total_ticks % 2 == 0) else "rush", 21 if (total_ticks % 2 == 0) else 139)
		return 0.0
	if dist > 65.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
