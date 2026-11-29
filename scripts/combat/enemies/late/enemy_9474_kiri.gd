class_name Enemy9474KiriController
extends LateEnemyController
## Stage 10 Auxiliary - 凯丽/奸商 (DefineSprite_9474 / inner 9473 3f, rubble 9470 12f).
## Exact SWF mechanics (frame_70):
## - HP 500, fixed at (270, 366), superarmor 9469.
## - Map 9458 f76 triggers rubble 9470.
## - Satellite beam 9540 f21 can also damage Kiri (friendly fire!).
## - Killing Kiri enters 9473 f3 -> sets _root.엔딩종류 = 1 (Normal Ending: "奸商和BOSS都死了")!
## - Leaving Kiri alive keeps _root.엔딩종류 = 0 (Tragic Ending: "没能杀死奸商").

var rubble_triggered := false


func _init() -> void:
	enemy_id = "enemy_9474"
	source_id = 9474
	display_name = "凯丽（奸商）"
	max_hp = 500.0
	move_speed = 0.0
	source_facing = -1
	contact_damage = 0.0
	knockdown_damage = 0.0
	reward_by_nan = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0}


func reset_runtime(nan: int = 0) -> void:
	super.reset_runtime(nan)
	superarmor = true
	rubble_triggered = false
	source_frame = 2


func trigger_rubble() -> void:
	rubble_triggered = true
	emit_stage_event("kiri_rubble", {"sprite_id": 9470})


func _get_dead_frame() -> int:
	return 3


func _on_death(damage_info: Dictionary) -> void:
	source_frame = 3
	emit_stage_event("kiri_killed_normal_ending", {"ending_type": 1})
	super._on_death(damage_info)


func _step_behavior(_context: Dictionary) -> float:
	superarmor = true
	source_frame = 2 if alive else 3
	return 0.0
