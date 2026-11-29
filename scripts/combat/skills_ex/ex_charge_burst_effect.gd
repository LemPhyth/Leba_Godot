class_name ExChargeBurstEffect
extends ExSkillEffectNode
## crt_3 Weapon EX (w5 终极强袭 / weaponmaster): Charge Burst 破军斩龙击 (4272 / 6328 f1..54).
## Invincible; 3-part dash/turn/dash/uppercut flipping facing at f17 and f27:
##   f1..8: 40 dmg grav -12 + stun; f17..26: 45 dmg grav -7 dragging airborne enemies; f38..43: 60 dmg grav -11 + push +7.

var _flipped_17 := false
var _flipped_27 := false


func _on_configured() -> void:
	source_id = 6328
	start_frame = 1
	duration_frames = 54
	current_frame = 1
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	_flipped_17 = false
	_flipped_27 = false
	hit_windows.clear()

	var dash_rect := Rect2(-40.0, -140.0, 210.0, 160.0)
	hit_windows.append({
		"from": 1, "until": 8, "rects": [dash_rect],
		"damage": 40.0, "gravity": -12.0, "stun": true, "once_per_window": true,
	})
	hit_windows.append({
		"from": 17, "until": 26, "rects": [dash_rect],
		"damage": 45.0, "gravity": -7.0, "once_per_window": true,
	})
	hit_windows.append({
		"from": 38, "until": 43, "rects": [Rect2(-50.0, -190.0, 230.0, 210.0)],
		"damage": 60.0, "gravity": -11.0, "push_x": 7.0, "once_per_window": true,
	})


func _on_pre_frame(frame_num: int) -> void:
	if frame_num == 17 and not _flipped_17:
		_flipped_17 = true
		facing = -facing
		if is_instance_valid(owner_actor):
			owner_actor.set_facing(facing)
		_apply_transform()
	elif frame_num == 27 and not _flipped_27:
		_flipped_27 = true
		facing = -facing
		if is_instance_valid(owner_actor):
			owner_actor.set_facing(facing)
		_apply_transform()

	if battle != null:
		if (frame_num >= 1 and frame_num <= 9) or (frame_num >= 17 and frame_num <= 25) or (frame_num >= 38 and frame_num <= 46):
			var dx := 9.0 * float(facing)
			battle.move_player(dx)
			if frame_num >= 17 and frame_num <= 26:
				for enemy: Node2D in battle.enemies:
					if enemy.hp > 0 and enemy.airborne:
						battle.shift_actor_x(enemy, dx * 0.75)
