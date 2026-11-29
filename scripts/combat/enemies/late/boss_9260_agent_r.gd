class_name Boss9260AgentRController
extends LateEnemyController
## Stage 9 Boss - R 特工终极兵器 3-Part Multi-Phase Boss (9260 Main Mech + 9271 Drone + 9276 Core).
## Exact SWF mechanics (frame_64 / DefineSprite_9260 / 9252 724f / 9259 32f / 9271 / 9276):
## - Shared HP 6500 synced between main mech 9260 and hittable core 9276 (fixed at 424, 354);
##   auxiliary drone 9271 has HP 100 and moves in from offscreen.
## - Phase 1 (>65% HP): random stomp (f2..75), cannon (f76..155), sweep (f156..223), mega laser (f224..313).
## - Phase 2 (<=65% HP): shifts at f314..365 (SFX 9175 f344), activates 9259 missiles every 200f, p2 combos (f366..510).
## - Phase 3 (<=30% HP): shifts at f511..551, accelerates 9259 missiles every 100f, grab f594 -> f620 SFX 9175 -> f621 -1000 HP!
## - SFX 9175 at f21/251/344/620/684, SFX 9176 at f85, SFX 8708 missile pods at f277/282/287/292.
## - Death f641..724: f706 awards 1000/1100/1200/1300/1500 gold; f724 triggers clear dialogue 9284 f5 -> root_65!

const SFX_HEAVY := preload("res://assets/audio/stages_late/9175.mp3")
const SFX_CANNON := preload("res://assets/audio/stages_late/9176.mp3")
const SFX_MISSILE := preload("res://assets/audio/stages_late/8708.mp3")

var phase := 1
var drone_hp := 100.0
var drone_alive := true
var core_hp := 6500.0
var missile_barrage_timer := 0
var _p1_index := 0
var _p2_index := 0


func _init() -> void:
	enemy_id = "enemy_9260"
	source_id = 9260
	display_name = "R 特工终极兵器"
	max_hp = 6500.0
	move_speed = 0.0
	source_facing = -1
	contact_damage = 8.0
	knockdown_damage = 18.0
	knockback_px = 26.0
	timer_cycle_ticks = 200
	reward_by_nan = {0: 1000, 1: 1100, 2: 1200, 3: 1300, 4: 1500}
	audio_streams = {
		"agent_r_heavy": SFX_HEAVY,
		"agent_r_cannon": SFX_CANNON,
		"missile_launch": SFX_MISSILE,
	}


func reset_runtime(nan: int = 0) -> void:
	super.reset_runtime(nan)
	phase = 1
	core_hp = hp
	drone_hp = 100.0 * float(DIFFICULTY_HP_MULT.get(difficulty_nan, 1.0))
	drone_alive = true
	missile_barrage_timer = 0
	_p1_index = 0
	_p2_index = 0
	superarmor = true


func apply_core_damage(amount: float, damage_info: Dictionary = {}) -> Dictionary:
	var res := apply_damage(amount, damage_info)
	core_hp = hp
	return res


func apply_drone_damage(amount: float) -> Dictionary:
	if not drone_alive or amount <= 0.0:
		return {"applied": 0.0, "drone_hp": drone_hp, "drone_alive": drone_alive}
	drone_hp = maxf(0.0, drone_hp - amount)
	if drone_hp <= 0.0:
		drone_alive = false
		emit_stage_event("agent_r_drone_destroyed", {"source_id": 9271})
	return {"applied": amount, "drone_hp": drone_hp, "drone_alive": drone_alive}


func _on_damaged(_actual: float, _damage_info: Dictionary) -> void:
	core_hp = hp


func _on_death(damage_info: Dictionary) -> void:
	core_hp = 0.0
	alive = false
	enter_state("dead", 641)
	emit_stage_event("agent_r_death_start", {"frame": 641})
	died.emit(enemy_id, get_reward_gold(), damage_info)


func _get_dead_frame() -> int:
	return 641


func _step_behavior(_context: Dictionary) -> float:
	superarmor = true
	var ratio := get_hp_ratio()

	# Continue death explosion sequence even after alive == false? Handled via step_death_sequence() or below.
	if state == "dead":
		source_frame = mini(724, 641 + state_tick - 1)
		if source_frame == 684:
			trigger_sfx("agent_r_heavy")
		elif source_frame == 706:
			emit_stage_event("agent_r_reward", {"gold": get_reward_gold()})
		elif source_frame == 724:
			emit_stage_event("agent_r_clear_dialogue", {"dialogue_id": 9284, "target_frame": 5})
		return 0.0

	# Phase 2/3 missile barrage cadence (9259): 200f in phase 2, 100f in phase 3
	if phase >= 2:
		missile_barrage_timer += 1
		var cadence := 100 if phase >= 3 else 200
		if missile_barrage_timer >= cadence:
			missile_barrage_timer = 0
			trigger_sfx("missile_launch", 2400.0 / 44100.0)
			emit_stage_event("agent_r_missile_barrage", {"phase": phase, "sprite_id": 9259})

	# Check phase transitions (65% -> Phase 2, 30% -> Phase 3)
	if phase == 1 and ratio <= 0.65 and state not in ["p2_shift", "p3_shift"]:
		phase = 2
		enter_state("p2_shift", 314)
		emit_stage_event("agent_r_phase_changed", {"phase": 2, "hp_ratio": ratio})
		return 0.0
	if phase == 2 and ratio <= 0.30 and state != "p3_shift":
		phase = 3
		enter_state("p3_shift", 511)
		emit_stage_event("agent_r_phase_changed", {"phase": 3, "hp_ratio": ratio})
		return 0.0

	match state:
		"p1_stomp":
			source_frame = 2 + state_tick - 1
			if source_frame == 21:
				trigger_sfx("agent_r_heavy")
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": knockback_px})
			elif source_frame in [58, 61]:
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": contact_damage, "knockback": 20.0})
			if source_frame >= 75:
				enter_state("idle", 1)
		"p1_cannon":
			source_frame = 76 + state_tick - 1
			if source_frame == 85:
				trigger_sfx("agent_r_cannon")
			if source_frame in [109, 113, 117, 121, 127, 131, 136]:
				emit_stage_event("enemy_hitbox", {"kind": "cannon_hit", "damage": contact_damage, "knockback": 14.0})
			if source_frame >= 155:
				enter_state("idle", 1)
		"p1_sweep":
			source_frame = 156 + state_tick - 1
			if source_frame == 185:
				emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage * 1.2, "knockback": 20.0})
			if source_frame >= 223:
				enter_state("idle", 1)
		"p1_laser":
			source_frame = 224 + state_tick - 1
			if source_frame == 251:
				trigger_sfx("agent_r_heavy")
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 30.0})
			elif source_frame == 253:
				emit_stage_event("screen_shake", {"dx": 10.0, "dy": 0.0})
			elif source_frame in [277, 282, 287, 292]:
				trigger_sfx("missile_launch", 2400.0 / 44100.0)
				emit_stage_event("agent_r_clone_missile", {"frame": source_frame})
			if source_frame >= 313:
				enter_state("idle", 1)
		"p2_shift":
			source_frame = 314 + state_tick - 1
			if source_frame in [314, 320, 327, 335]:
				emit_stage_event("screen_shake", {"dx": 0.0, "dy": 3.0})
			elif source_frame == 344:
				trigger_sfx("agent_r_heavy")
				emit_stage_event("screen_shake", {"dx": 10.0, "dy": 0.0})
			if source_frame >= 365:
				enter_state("idle", 365)
		"p2_attack":
			source_frame = 366 + state_tick - 1
			if source_frame in [382, 437]:
				emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 28.0})
			if source_frame >= 510:
				enter_state("idle", 365)
		"p3_shift":
			source_frame = 511 + state_tick - 1
			if source_frame in [511, 517, 524, 532]:
				emit_stage_event("screen_shake", {"dx": 0.0, "dy": 3.0})
			if source_frame >= 551:
				enter_state("idle", 551)
		"p3_grab":
			source_frame = 552 + state_tick - 1
			if source_frame == 594:
				emit_stage_event("agent_r_grab_lock", {"frame": 594})
			elif source_frame == 620:
				trigger_sfx("agent_r_heavy")
			elif source_frame == 621:
				emit_stage_event("agent_r_grab_crush", {"damage": 1000.0})
			if source_frame >= 640:
				enter_state("idle", 551)
		_:
			# Select next attack by current phase
			if state_tick >= 18:
				if phase == 1:
					var p1_states := ["p1_stomp", "p1_cannon", "p1_sweep", "p1_laser"]
					var p1_starts := [2, 76, 156, 224]
					var chosen := _p1_index % 4
					_p1_index += 1
					enter_state(p1_states[chosen], p1_starts[chosen])
				elif phase == 2:
					_p2_index += 1
					enter_state("p2_attack", 366)
				else:
					enter_state("p3_grab", 552)
	return 0.0


func step_ai(context: Dictionary) -> Dictionary:
	# Allow death explosion sequence (f641..724) to keep advancing after hp reaches 0!
	if not alive and state == "dead" and source_frame < 724:
		total_ticks += 1
		state_tick += 1
		_step_behavior(context)
		return _build_step_result(0.0)
	return super.step_ai(context)
