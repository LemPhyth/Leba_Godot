class_name Hazard9158DebrisController
extends LateEnemyController
## Stage 9 Gate 4 Room 6 - 坠落残骸机关 (DefineSprite_9158, 63f looping hazard).
## Exact SWF mechanics:
## - Starts at map 9153 f86 and loops f2..f63 until map 9153 reaches f305.
## - Drops 3 staggered boulders (9156) at frames 25, 33, 40 with knockdown hitboxes.

var active_hazard := false


func _init() -> void:
	enemy_id = "enemy_9158"
	source_id = 9158
	display_name = "坠落残骸"
	max_hp = 9999.0
	move_speed = 0.0
	source_facing = -1
	contact_damage = 12.0
	knockdown_damage = 15.0
	knockback_px = 20.0
	reward_by_nan = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0}


func set_hazard_active(enabled: bool) -> void:
	active_hazard = enabled
	if enabled and state != "fall":
		enter_state("fall", 2)
	elif not enabled:
		enter_state("idle", 1)


func _step_behavior(context: Dictionary) -> float:
	var map_frame := int(context.get("map_frame", 1))
	if map_frame >= 305:
		set_hazard_active(false)
		return 0.0
	if map_frame >= 86 and not active_hazard:
		set_hazard_active(true)
	if not active_hazard:
		enter_state("idle", 1)
		return 0.0

	source_frame = 2 + ((state_tick - 1) % 62)
	if source_frame in [25, 33, 40]:
		emit_stage_event("debris_drop", {"frame": source_frame, "damage": knockdown_damage, "knockback": knockback_px})
	return 0.0
