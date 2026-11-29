class_name Hazard8967WarningController
extends LateEnemyController
## Stage 9 Gate 4 Room 1 & 2 - 监狱警戒激光 (DefineSprite_8967 / child 경고 8966, 23f).
## Exact SWF mechanics:
## - Embedded security warning alarm inside map 8967.
## - When armed/triggered, counts 23 frames and executes `_root.hp -= 200` on frame 23!

@export var blast_damage := 200.0
@export var cycle_interval_ticks := 180


func _init() -> void:
	enemy_id = "enemy_8967"
	source_id = 8967
	display_name = "监狱警戒机关"
	max_hp = 9999.0
	move_speed = 0.0
	source_facing = -1
	contact_damage = 200.0
	knockdown_damage = 200.0
	timer_cycle_ticks = 180
	reward_by_nan = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0}


func trigger_warning() -> void:
	if state != "blast":
		enter_state("blast", 2)


func _step_behavior(context: Dictionary) -> float:
	if state == "blast":
		source_frame = 2 + state_tick - 1
		if source_frame == 23:
			emit_stage_event("prison_warning_blast", {"damage": blast_damage})
			enter_state("idle", 1)
		return 0.0

	if bool(context.get("alarm_triggered", false)) or timer_tick == cycle_interval_ticks:
		enter_state("blast", 2)
		return 0.0
	enter_state("idle", 1)
	return 0.0
