class_name ExSoulCaptureEffect
extends ExSkillEffectNode
## crt_2 Weapon EX (w3 熔解破坏者 / weaponmaster): EX Soul Capture (4213 / 5313 f41..92).
## Invincible; grabs living enemy at f44..47, anchors at player.x + 50*facing (f56..61),
## heals player +3 HP at f58/62/66/70, sound 5304@58(in=11200), hits 2x20 + 3x30 slam + shake f78..81.

var _grabbed_enemy: Node2D = null


func _on_configured() -> void:
	source_id = 5313
	start_frame = 41
	duration_frames = 52
	current_frame = 41
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	_grabbed_enemy = null
	hit_windows.clear()
	shake_offsets.clear()

	var hit_rect := Rect2(-25.23, -111.65, 185.54, 147.21)
	hit_windows.append({
		"from": 66, "until": 69, "rects": [hit_rect],
		"damage": 20.0, "gravity": -4.0, "once_per_window": true,
	})
	hit_windows.append({
		"from": 74, "until": 77, "rects": [hit_rect],
		"damage": 20.0, "gravity": -4.0, "once_per_window": true,
	})
	for f in [78, 82, 85]:
		hit_windows.append({
			"from": f, "until": f + 2, "rects": [hit_rect],
			"damage": 30.0, "gravity": -9.0, "once_per_window": true,
		})
	for f in range(78, 82):
		shake_offsets[str(f)] = Vector2(4.0 if (f % 2 == 0) else -4.0, 3.0 if (f % 2 == 0) else -3.0)
	shake_offsets["82"] = Vector2.ZERO


func _on_pre_frame(frame_num: int) -> void:
	if frame_num >= 44 and frame_num <= 47 and _grabbed_enemy == null:
		var grab_boxes := _world_rects([Rect2(-25.23, -111.65, 185.54, 147.21)])
		for b: Rect2 in grab_boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp > 0 and _boxes_overlap(grab_boxes, enemy.hurt_rect()):
				_grabbed_enemy = enemy
				break
	if frame_num >= 56 and frame_num <= 61 and is_instance_valid(_grabbed_enemy) and _grabbed_enemy.hp > 0:
		_grabbed_enemy.position.x = clampf(owner_actor.position.x + 50.0 * float(facing), 20.0, 530.0)
	if frame_num in [58, 62, 66, 70] and is_instance_valid(owner_actor) and owner_actor.hp > 0:
		var max_hp := float(owner_actor.definition.get("max_hp", 100.0))
		owner_actor.hp = minf(max_hp, owner_actor.hp + 3.0)
