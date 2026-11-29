class_name Boss8760AgentGController
extends LateEnemyController
## Stage 9 Gate 2 Boss - 特工 G (DefineSprite_8760 / inner 8752, shield 8755).
## Exact SWF mechanics:
## - HP 250, inner 8752 scaleX = -1.0.
## - Counter-shield 전환 (DefineSprite_8755) cycles 4 frames (1..4) every 150 ticks!
##   Hitting Agent G while attacker_class_index matches the forbidden counter-shield frame triggers
##   Nuclear Core 8728 f18 explosion (-500 player HP, -1000 enemies, +200 heal to Agent G)!
## - Killing Agent G enters inner f51 -> triggers Nuclear Core 8728 f32 room clear!

@export var shield_cycle_ticks := 150
var shield_frame := 1
var shield_tick := 0


func _init() -> void:
	enemy_id = "enemy_8760"
	source_id = 8760
	display_name = "特工 G"
	max_hp = 250.0
	move_speed = 2.6
	source_facing = 1
	contact_damage = 3.5
	knockdown_damage = 8.0
	knockback_px = 16.0
	timer_cycle_ticks = 300
	reward_by_nan = {0: 650, 1: 750, 2: 850, 3: 950, 4: 1150}


func reset_runtime(nan: int = 0) -> void:
	super.reset_runtime(nan)
	shield_frame = 1
	shield_tick = 0


func _get_hit_start_frame() -> int:
	return 43


func _get_dead_frame() -> int:
	return 51


func is_counter_triggered(attacker_crt: int) -> bool:
	# 8755 frames 1..4 guard against specific attack/class modes (1->crt0, 2->crt1, 3->crt2, 4->crt3/4/5)
	var mapped := clampi(attacker_crt + 1, 1, 4)
	return mapped == shield_frame


func _filter_damage(amount: float, damage_info: Dictionary) -> float:
	if bool(damage_info.get("check_counter_shield", false)):
		var attacker_crt := int(damage_info.get("attacker_crt", -1))
		if attacker_crt >= 0 and is_counter_triggered(attacker_crt):
			apply_heal(200.0)
			emit_stage_event("nuclear_core_nuke", {
				"shield_frame": shield_frame,
				"attacker_crt": attacker_crt,
				"player_damage": 500.0,
				"enemy_damage": 1000.0,
				"agent_g_heal": 200.0,
			})
			return 0.0
	return amount


func _on_death(damage_info: Dictionary) -> void:
	emit_stage_event("nuclear_core_clear", {"target_frame": 32})
	super._on_death(damage_info)


func _step_behavior(context: Dictionary) -> float:
	shield_tick += 1
	if shield_tick >= shield_cycle_ticks:
		shield_tick = 0
		shield_frame = (shield_frame % 4) + 1
		emit_stage_event("agent_g_shield_changed", {"shield_frame": shield_frame})

	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 440.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if state == "hit":
		source_frame = mini(50, 43 + state_tick - 1)
		if state_tick >= 8:
			enter_state("idle", 1)
		return 0.0

	if state == "attack":
		source_frame = 5 + state_tick - 1
		if source_frame == 17:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 19:
			enter_state("idle", 1)
		return 0.0

	if state == "counter":
		source_frame = 21 + state_tick - 1
		superarmor = true
		if source_frame == 24:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		elif source_frame == 35:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 3.0})
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 22.0})
		if source_frame >= 42:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	if dist <= 75.0 and int(cooldowns.get("attack", 0)) <= 0:
		cooldowns["attack"] = 45
		enter_state("attack" if (shield_frame % 2 == 1) else "counter", 5 if (shield_frame % 2 == 1) else 21)
		return 0.0
	if dist > 70.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
