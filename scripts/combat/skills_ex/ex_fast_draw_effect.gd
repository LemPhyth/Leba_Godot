class_name ExFastDrawEffect
extends ExSkillEffectNode
## crt_1 Master EX: Fast Draw (4165 / 4917 f18..65 + 4900 gunfire + 589 rapid spread bullets).
## Invincible; exact 6 SWF sounds (4877@20, 4893@23, 4896@25, 4899@27, 4633@38/46/54/62, 4916@53).

const BULLET_SCENE_PATH := "res://scenes/effects/ex_skills/crt1_fast_bullet.tscn"

var mode := "cast"


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	if mode == "bullet":
		source_id = 589
		start_frame = 1
		duration_frames = 11
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		route_sprite_audio = false
		hit_windows = [{
			"from": 1, "until": 8,
			"rects": [Rect2(0.0, -24.0, 440.0, 48.0)],
			"damage": 7.0, "gravity": -2.5, "once_per_window": true,
		}]
	else:
		source_id = 4917
		start_frame = 18
		duration_frames = 48
		current_frame = 18
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true
		hit_windows.clear()


func _on_pre_frame(frame_num: int) -> void:
	if mode != "cast" or subsystem == null:
		return
	# Rapid spread bullets during active firing frames (f23..62 every 2 ticks)
	if frame_num >= 23 and frame_num <= 62 and (frame_num % 2 == 1):
		var scene := ResourceLoader.load(BULLET_SCENE_PATH) as PackedScene
		if scene != null:
			var roll := int(floor(subsystem.next_randf() * 3.0)) % 3
			var spread_y := -52.0 + float(roll) * 6.0
			var spawn_pos := owner_actor.position + Vector2(28.0 * float(facing), spread_y)
			subsystem.spawn_world_effect(scene, spawn_pos, facing, {"mode": "bullet"})
