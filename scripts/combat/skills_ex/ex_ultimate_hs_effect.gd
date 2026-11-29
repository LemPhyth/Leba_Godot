class_name ExUltimateHsEffect
extends ExSkillEffectNode
## crt_1 EX skill: Ultimate Multi Headshot (4151 / 5114 f24..105).
## Invincible; launch f30..31 -> 45 dmg f40..41 -> 5 rapid volleys f49..69 (15 dmg) -> dark screen 110 dmg + push f86..88.

func _on_configured() -> void:
	source_id = 5114
	start_frame = 24
	duration_frames = 82
	current_frame = 24
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	hit_windows.clear()
	shake_offsets.clear()
	dark_screen_windows = [{"from": 84, "until": 93, "alpha": 0.52}]

	var launch_rect := Rect2(-30.0, -140.0, 220.0, 160.0)
	var volley_rect := Rect2(-32.19, -429.3, 602.78, 539.59)
	hit_windows.append({
		"from": 30, "until": 31, "rects": [launch_rect],
		"damage": 15.0, "gravity": -8.0, "once_per_window": true,
	})
	hit_windows.append({
		"from": 40, "until": 41, "rects": [volley_rect],
		"damage": 45.0, "gravity": -8.0, "once_per_window": true,
	})
	for f in [49, 54, 59, 64, 69]:
		hit_windows.append({
			"from": f, "until": f + 2, "rects": [volley_rect],
			"damage": 15.0, "gravity": -5.0, "once_per_window": true,
		})
		shake_offsets[str(f)] = Vector2(3.0, -2.0)
		shake_offsets[str(f + 1)] = Vector2(-3.0, 2.0)
		shake_offsets[str(f + 2)] = Vector2.ZERO
	hit_windows.append({
		"from": 86, "until": 88, "rects": [volley_rect],
		"damage": 110.0, "gravity": -5.0, "push_x": 7.0, "once_per_window": true,
	})
	shake_offsets["30"] = Vector2(3.0, -3.0)
	shake_offsets["31"] = Vector2.ZERO
	shake_offsets["86"] = Vector2(6.0, -4.0)
	shake_offsets["87"] = Vector2(-6.0, 4.0)
	shake_offsets["88"] = Vector2.ZERO
