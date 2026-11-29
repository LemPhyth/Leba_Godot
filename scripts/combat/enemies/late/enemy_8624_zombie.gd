class_name Enemy8624ZombieController
extends LateEnemyController
## Stage 9 Cyber Zombie (DefineSprite_8624 / inner 8620).
## Appears in root_43 (x4), root_45 (revivable), root_52 (special escort AI!), root_54.
## Exact SWF mechanics:
## - HP 700, claw (f5..40, superarmor f5, hit f22), slam (f41..76, superarmor f41, knockdown f58).
## - Self-destruct (f155..178): f171 deals 40 dmg + screen shake, f178 dies!
## - Escort mode (root_52): walks right +3/tick (frames 151..154), waits if player >200px behind, shoves player if close.

@export var escort_mode := false
@export var self_destruct_hp_ratio := 0.22

var escort_reached_exit := false


func _init() -> void:
	enemy_id = "enemy_8624"
	source_id = 8624
	display_name = "机械丧尸"
	max_hp = 700.0
	move_speed = 2.0
	source_facing = -1
	contact_damage = 3.0
	knockdown_damage = 6.0
	knockback_px = 14.0
	timer_cycle_ticks = 300
	reward_by_nan = {0: 250, 1: 300, 2: 350, 3: 400, 4: 500}


func _get_hit_start_frame() -> int:
	return 77


func _get_frozen_frame() -> int:
	return 83


func _get_dead_frame() -> int:
	return 84


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 350.0))
	var dist := absf(px - ex)
	var dir := 1.0 if px >= ex else -1.0

	if escort_mode:
		facing = 1
		var exit_x := float(context.get("exit_x", 500.0))
		if ex >= exit_x:
			escort_reached_exit = true
			enter_state("idle", 151)
			emit_stage_event("escort_arrived", {"x": ex})
			return 0.0
		if ex - px > 200.0:
			enter_state("idle", 151)
			return 0.0
		if absf(px - ex) < 35.0:
			emit_stage_event("escort_shove_player", {"dx": 6.0})
		enter_state("escort", 151 + (total_ticks % 4))
		return 3.0

	if state == "hit":
		source_frame = mini(82, 77 + state_tick - 1)
		if state_tick >= 6:
			enter_state("idle", 1)
		return 0.0

	if state == "explode":
		superarmor = true
		source_frame = 155 + state_tick - 1
		if source_frame == 171:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 3.0})
			emit_stage_event("enemy_hitbox", {"kind": "self_destruct", "damage": 40.0, "knockback": 28.0})
		if source_frame >= 178:
			alive = false
			superarmor = false
			enter_state("dead", 178)
			died.emit(enemy_id, get_reward_gold(), {"self_destruct": true})
		return 0.0

	if state == "attack":
		source_frame = 5 + state_tick - 1
		superarmor = source_frame >= 5 and source_frame <= 28
		if source_frame == 22:
			emit_stage_event("enemy_hitbox", {"kind": "hit", "damage": contact_damage, "knockback": knockback_px})
		if source_frame >= 40:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	if state == "slam":
		source_frame = 41 + state_tick - 1
		superarmor = source_frame >= 41 and source_frame <= 64
		if source_frame == 58:
			emit_stage_event("screen_shake", {"dx": 0.0, "dy": 3.0})
			emit_stage_event("enemy_hitbox", {"kind": "knockdown", "damage": knockdown_damage, "knockback": 20.0})
		if source_frame >= 76:
			superarmor = false
			enter_state("idle", 1)
		return 0.0

	facing = int(dir)
	if get_hp_ratio() <= self_destruct_hp_ratio and dist <= 90.0:
		enter_state("explode", 155)
		return 0.0
	if dist <= 65.0 and int(cooldowns.get("melee", 0)) <= 0:
		cooldowns["melee"] = 50
		if timer_tick % 2 == 0:
			enter_state("attack", 5)
		else:
			enter_state("slam", 41)
		return 0.0
	if dist > 60.0:
		enter_state("move", 1 + (total_ticks % 4))
		return dir * move_speed
	enter_state("idle", 1)
	return 0.0
