class_name ExSeventhFlowEffect
extends ExSkillEffectNode
## crt_1 2nd Awakening: Seventh Flow (4172 / 5073 f28..109).
## Invincible; cut-in 6835@f34 at f30; steerable left/right (15 px/tick) during 4960 windows;
## 7 sweep bursts (26 dmg) + f77..82 (55 dmg) + f92..94 finisher (230 dmg) + all 11 SWF sounds.

var _cutin_spawned := false


func _on_configured() -> void:
	source_id = 5073
	start_frame = 28
	duration_frames = 82
	current_frame = 28
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	_cutin_spawned = false
	hit_windows.clear()
	shake_offsets.clear()
	dark_screen_windows = [{"from": 88, "until": 98, "alpha": 0.58}]

	var sweep_rect := Rect2(-318.0, -450.0, 636.0, 560.0)
	var sweep_windows := [
		[44, 46], [49, 51], [53, 56], [60, 61], [63, 64], [66, 69], [71, 74],
	]
	for pair: Array in sweep_windows:
		hit_windows.append({
			"from": int(pair[0]), "until": int(pair[1]), "rects": [sweep_rect],
			"damage": 26.0, "gravity": -5.0, "once_per_window": true,
		})
	hit_windows.append({
		"from": 77, "until": 82, "rects": [sweep_rect],
		"damage": 55.0, "gravity": -6.0, "once_per_window": true,
	})
	hit_windows.append({
		"from": 92, "until": 94, "rects": [sweep_rect],
		"damage": 230.0, "gravity": -8.0, "once_per_window": true,
	})
	for f in [29, 30, 31, 77, 78, 79, 92, 93, 94]:
		shake_offsets[str(f)] = Vector2(5.0 if (f % 2 == 0) else -5.0, 3.0 if (f % 2 == 0) else -3.0)
	for f in [32, 80, 95]:
		shake_offsets[str(f)] = Vector2.ZERO


func _is_steer_window(frame_num: int) -> bool:
	return (frame_num >= 34 and frame_num <= 41) \
		or (frame_num >= 45 and frame_num <= 47) \
		or (frame_num >= 52 and frame_num <= 53) \
		or (frame_num >= 58 and frame_num <= 60)


func _on_pre_frame(frame_num: int) -> void:
	if frame_num == 30 and not _cutin_spawned and subsystem != null:
		_cutin_spawned = true
		subsystem.spawn_cutin(1)
	if _is_steer_window(frame_num) and battle != null:
		if bool(current_cmd.get("right", false)) or battle.is_held("right"):
			battle.move_player(15.0)
			owner_actor.set_facing(1)
			facing = 1
		elif bool(current_cmd.get("left", false)) or battle.is_held("left"):
			battle.move_player(-15.0)
			owner_actor.set_facing(-1)
			facing = -1
	if frame_num == 109 and subsystem != null:
		subsystem.release_awaken2_cooldown_hold("crt1_seventh_flow")
