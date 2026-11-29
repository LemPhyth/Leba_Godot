class_name ExAirRaidEffect
extends ExSkillEffectNode
## crt_1 Weapon EX (w3 阿尔卑斯 / weaponmaster): EX Air Raid / Instant Kick (4155 / 4954 f32..70).
## Invincible; dark screen f32..36; 3 rising kicks (50 dmg grav -12) + 3 midair blasts (70 dmg grav -2) + f56..69 air control.

func _on_configured() -> void:
	source_id = 4954
	start_frame = 32
	duration_frames = 39
	current_frame = 32
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	hit_windows.clear()
	dark_screen_windows = [{"from": 32, "until": 36, "alpha": 0.48}]

	var kick_rect := Rect2(-80.0, -160.0, 210.0, 175.0)
	for f in [32, 36, 40]:
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [kick_rect],
			"damage": 50.0, "gravity": -12.0, "once_per_window": true,
		})
	var blast_rect := Rect2(-220.06, -529.18, 420.52, 429.53)
	for f in [44, 48, 52]:
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [blast_rect],
			"damage": 70.0, "gravity": -2.0, "once_per_window": true,
		})


func _on_pre_frame(frame_num: int) -> void:
	if frame_num >= 56 and frame_num <= 69 and battle != null:
		if bool(current_cmd.get("right", false)) or battle.is_held("right"):
			battle.move_player(6.0)
		elif bool(current_cmd.get("left", false)) or battle.is_held("left"):
			battle.move_player(-6.0)
