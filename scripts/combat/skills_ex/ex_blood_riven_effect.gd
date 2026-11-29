class_name ExBloodRivenEffect
extends ExSkillEffectNode
## crt_2 2nd Awakening: Blood Riven (4227 / 6007 f56..260).
## Invincible; cut-in 6835@f66 at f58; 3 charge levels controlled by holding skill_space:
##   Release f73..83 -> Lv1 (f111..160, 235 dmg finisher)
##   Release f84..97 -> Lv2 (f161..210, 300 dmg finisher)
##   Hold to f98..110 -> Lv3 (f211..260, 395 dmg finisher)

var charge_level := 0
var _cutin_spawned := false
var _branch_end_frame := 260


func _on_configured() -> void:
	source_id = 6007
	start_frame = 56
	duration_frames = 205
	current_frame = 56
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	charge_level = 0
	_cutin_spawned = false
	_branch_end_frame = 260
	hit_windows.clear()
	shake_offsets.clear()
	dark_screen_windows = [
		{"from": 140, "until": 152, "alpha": 0.58},
		{"from": 190, "until": 202, "alpha": 0.62},
		{"from": 240, "until": 252, "alpha": 0.68},
	]

	var charge_rect := Rect2(-180.0, -240.0, 360.0, 290.0)
	for f in [68, 76, 84, 92]:
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [charge_rect],
			"damage": 15.0, "gravity": -4.0, "once_per_window": true,
		})
	for f in [100, 108]:
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [charge_rect],
			"damage": 30.0, "gravity": -5.0, "once_per_window": true,
		})

	var finish_rect := Rect2(-260.0, -320.0, 560.0, 390.0)
	# Lv1 (f111..160), Lv2 (f161..210), Lv3 (f211..260)
	var branches := [
		{"base": 111, "finisher_dmg": 235.0},
		{"base": 161, "finisher_dmg": 300.0},
		{"base": 211, "finisher_dmg": 395.0},
	]
	for br: Dictionary in branches:
		var b := int(br.base)
		for off in [18, 22, 26]:  # f129/133/137, f179/183/187, f229/233/237
			hit_windows.append({
				"from": b + off, "until": b + off + 1, "rects": [finish_rect],
				"damage": 30.0, "gravity": -6.0, "once_per_window": true,
			})
		hit_windows.append({
			"from": b + 30, "until": b + 33, "rects": [finish_rect],
			"damage": float(br.finisher_dmg), "gravity": -10.0, "stun": true, "once_per_window": true,
		})
		for s in range(b + 30, b + 36):
			shake_offsets[str(s)] = Vector2(7.0 if (s % 2 == 0) else -7.0, 4.0 if (s % 2 == 0) else -4.0)
		shake_offsets[str(b + 36)] = Vector2.ZERO


func _on_pre_frame(frame_num: int) -> void:
	if frame_num == 58 and not _cutin_spawned and subsystem != null:
		_cutin_spawned = true
		subsystem.spawn_cutin(2)
	var holding := bool(current_cmd.get("held_skill_space", false)) or bool(current_cmd.get("skill_space", false))
	if charge_level == 0:
		if frame_num >= 73 and frame_num <= 83 and not holding:
			charge_level = 1
			_branch_end_frame = 160
			current_frame = 111
		elif frame_num >= 84 and frame_num <= 97 and not holding:
			charge_level = 2
			_branch_end_frame = 210
			current_frame = 161
		elif frame_num >= 110:
			charge_level = 3
			_branch_end_frame = 260
			current_frame = 211


func _on_post_frame(frame_num: int) -> void:
	if frame_num == _branch_end_frame:
		if subsystem != null:
			subsystem.release_awaken2_cooldown_hold("crt2_blood_riven")
		finished = true
