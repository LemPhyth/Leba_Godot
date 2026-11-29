class_name Boss9526LauncherController
extends LateEnemyController
## Stage 10 Final Boss - 大枪 (DefineSprite_9526 / inner 9509 536f, death 9486 50f).
## Exact SWF mechanics (frame_70):
## - HP 3000, pp1 = hpm * 0.5 (mid-battle speech trigger), rewards 1000/1100/1300/1500/1800.
## - 6 cooldown skills + Satellite cooldown (9516/9033/9034/9518/9520/9522/9524):
##   * melee kick (f20..50), 9-hit gatling (f51..122), dash combo (f123..163),
##   * Quantum Bomb 1381 (f164..180, spawns at f175), Stinger barrage (f181..230),
##   * Extruder laser (f231..340, f272/282/311), Steyr 9529 (f341..378, spawns at f350),
##   * Satellite Beam 9540 (f379..535, spawns at f382, triggers SFX 9175 at f23/f34 & friendly-fire check on 9474 Kiri).
## - Death 9486 (50f): at f50 checks true_ending_progress == 2:
##   * == 2 -> triggers Magic Sword 9457 (kills Kiri -9500 at f124, Hidden Ending branch!)
##   * != 2 -> triggers Sky 9452 -> Fadeout 9566 -> root_71 (Normal/Tragic Ending).

const SFX_SATELLITE := preload("res://assets/audio/stages_late/9175.mp3")

var half_hp_triggered := false
var death_branch_emitted := false
var _skill_cycle := 0


func _init() -> void:
	enemy_id = "enemy_9526"
	source_id = 9526
	display_name = "终极枪炮师（大枪）"
	max_hp = 3000.0
	move_speed = 2.6
	source_facing = -1
	contact_damage = 2.0
	knockdown_damage = 10.0
	knockback_px = 18.0
	timer_cycle_ticks = 300
	reward_by_nan = {0: 1000, 1: 1100, 2: 1300, 3: 1500, 4: 1800}
	audio_streams = {
		"agent_r_heavy": SFX_SATELLITE,
	}


func reset_runtime(nan: int = 0) -> void:
	super.reset_runtime(nan)
	half_hp_triggered = false
	death_branch_emitted = false
	_skill_cycle = 0


func _get_hit_start_frame() -> int:
	return 6


func _get_frozen_frame() -> int:
	return 17


func _get_dead_frame() -> int:
	return 1


func _on_damaged(_actual: float, _damage_info: Dictionary) -> void:
	if not half_hp_triggered and hp <= get_scaled_max_hp() * 0.5:
		half_hp_triggered = true
		emit_stage_event("boss9526_half_hp_speech", {"hp_ratio": get_hp_ratio()})


func _on_death(damage_info: Dictionary) -> void:
	alive = false
	superarmor = false
	death_branch_emitted = false
	enter_state("dead", 1)
	emit_stage_event("boss9526_defeated", {"gold": get_reward_gold()})
	died.emit(enemy_id, get_reward_gold(), damage_info)


func _step_behavior(context: Dictionary) -> float:
	if state == "dead":
		source_frame = mini(50, state_tick)
		if source_frame >= 50 and not death_branch_emitted:
			death_branch_emitted = true
			var true_ending := int(context.get("true_ending_progress", 0))
			if true_ending == 2:
				emit_stage_event("stage10_magic_sword_descent", {"sprite_id": 9457, "next_stage": "root_95", "car_target_frame": 95})
			else:
				emit_stage_event("stage10_sky_fadeout", {"sprite_id": 9452, "fadeout_id": 9566})
		return 0.0

	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 450.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(16, 6 + state_tick - 1)
		if state_tick >= 11:
			enter_state("idle", 1)
		return 0.0

	match state:
		"kick":
			source_frame = 20 + state_tick - 1
			superarmor = source_frame >= 23 and source_frame <= 42
			if source_frame in [24, 38]:
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
			if source_frame >= 50:
				superarmor = false
				enter_state("idle", 1)
			return 0.0
		"gatling":
			source_frame = 51 + state_tick - 1
			superarmor = source_frame >= 57 and source_frame <= 118
			if source_frame in [74, 78, 82, 87, 94, 101, 107, 112, 118]:
				emit_stage_event("enemy_hitbox", {"kind": "gatling_hit", "damage": contact_damage, "knockback": 10.0})
			if source_frame >= 122:
				superarmor = false
				enter_state("idle", 1)
			return 0.0
		"dash":
			source_frame = 123 + state_tick - 1
			superarmor = source_frame >= 141
			if source_frame in [127, 156]:
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 20.0})
			elif source_frame in [141, 147]:
				emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage * 2.0, "knockback": 12.0})
			if source_frame >= 163:
				superarmor = false
				enter_state("idle", 1)
				return 0.0
			return dir * 6.0 if source_frame >= 127 and source_frame <= 152 else 0.0
		"quantum":
			source_frame = 164 + state_tick - 1
			if source_frame == 175:
				emit_stage_event("spawn_quantum_bomb", {"sprite_id": 1381, "target_x": px})
			if source_frame >= 180:
				enter_state("idle", 1)
			return 0.0
		"stinger":
			source_frame = 181 + state_tick - 1
			superarmor = source_frame >= 198
			if source_frame in [206, 220]:
				emit_stage_event("spawn_stinger_missile", {"frame": source_frame, "damage": 8.0})
			if source_frame >= 230:
				superarmor = false
				enter_state("idle", 1)
			return 0.0
		"laser":
			source_frame = 231 + state_tick - 1
			superarmor = source_frame >= 285
			if source_frame == 272:
				emit_stage_event("enemy_hitbox", {"kind": "laser_hit", "damage": 12.0, "knockback": 16.0})
			elif source_frame in [237, 282, 311]:
				emit_stage_event("screen_shake", {"dx": 0.0, "dy": 5.0})
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage * 1.5, "knockback": 26.0})
			if source_frame >= 340:
				superarmor = false
				enter_state("idle", 1)
			return 0.0
		"steyr":
			source_frame = 341 + state_tick - 1
			if source_frame == 345:
				emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage * 2.0, "knockback": 14.0})
			elif source_frame == 350:
				emit_stage_event("spawn_steyr_shot", {"sprite_id": 9529, "target_x": px})
			if source_frame >= 378:
				enter_state("idle", 1)
			return 0.0
		"satellite":
			superarmor = true
			source_frame = 379 + state_tick - 1
			if source_frame == 382:
				emit_stage_event("spawn_satellite_beam", {"sprite_id": 9540, "target_x": px, "can_hit_kiri": true})
			elif source_frame in [405, 416]:
				trigger_sfx("agent_r_heavy")
			if source_frame >= 535:
				superarmor = false
				enter_state("idle", 1)
			return 0.0

	facing = int(dir)
	if int(cooldowns.get("satellite", 0)) <= 0 and (half_hp_triggered or total_ticks >= 250):
		cooldowns["satellite"] = 360
		enter_state("satellite", 379)
		return 0.0
	if int(cooldowns.get("quantum", 0)) <= 0 and dist >= 120.0:
		cooldowns["quantum"] = 180
		enter_state("quantum", 164)
		return 0.0
	if int(cooldowns.get("laser", 0)) <= 0 and dist >= 150.0:
		cooldowns["laser"] = 200
		enter_state("laser", 231)
		return 0.0
	if int(cooldowns.get("steyr", 0)) <= 0 and dist >= 100.0:
		cooldowns["steyr"] = 140
		enter_state("steyr", 341)
		return 0.0
	if int(cooldowns.get("stinger", 0)) <= 0 and dist >= 140.0:
		cooldowns["stinger"] = 170
		enter_state("stinger", 181)
		return 0.0
	if dist <= 85.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 55
		_skill_cycle = (_skill_cycle + 1) % 3
		if _skill_cycle == 0:
			enter_state("kick", 20)
		elif _skill_cycle == 1:
			enter_state("gatling", 51)
		else:
			enter_state("dash", 123)
		return 0.0
	if dist > 80.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0


func step_ai(context: Dictionary) -> Dictionary:
	if not alive and state == "dead" and source_frame < 50:
		total_ticks += 1
		state_tick += 1
		_step_behavior(context)
		return _build_step_result(0.0)
	return super.step_ai(context)
