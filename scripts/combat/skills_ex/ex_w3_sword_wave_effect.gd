class_name ExW3SwordWaveEffect
extends ExSkillEffectNode
## crt_3 Weapon EX (w3 剑气拔刀斩): 6124 f59..89 -> spawns 1267 (R) / 1311 (L) sword wave at f71.
## Reuses existing generated/animations/crt3_sword_wave_{right,left}.tres.

const WAVE_R_ANIM := preload("res://generated/animations/crt3_sword_wave_right.tres")
const WAVE_L_ANIM := preload("res://generated/animations/crt3_sword_wave_left.tres")
const WAVE_SCENE_PATH := "res://scenes/effects/ex_skills/crt3_w3_wave_proj.tscn"

var mode := "cast"
var _wave_spawned := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_wave_spawned = false
	if mode == "wave":
		var is_left := bool(extra_state.get("left_variant", facing < 0))
		source_id = 1311 if is_left else 1267
		start_frame = 1
		duration_frames = 18
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		flip_with_facing = false
		invincible_all = false
		route_sprite_audio = false
		if _visual != null:
			var sa := WAVE_L_ANIM if is_left else WAVE_R_ANIM
			_visual.configure(sa.to_runtime())
			_visual.set_source_frame(1)
		var rect := Rect2(-158.0, -79.84, 214.75, 139.41) if is_left else Rect2(-56.74, -79.84, 214.75, 139.41)
		hit_windows = [{
			"from": 1, "until": 18, "rects": [rect],
			"damage": 19.0, "gravity": -5.0, "once_per_window": true,
		}]
	else:
		source_id = 6124
		start_frame = 59
		duration_frames = 31
		current_frame = 59
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = false
		hit_windows = [{
			"from": 68, "until": 72, "rects": [Rect2(-50.0, -110.0, 200.0, 140.0)],
			"damage": 35.0, "gravity": -6.0, "once_per_window": true,
		}]


func _on_pre_frame(frame_num: int) -> void:
	if mode == "cast" and frame_num == 71 and not _wave_spawned and subsystem != null:
		_wave_spawned = true
		var scene := ResourceLoader.load(WAVE_SCENE_PATH) as PackedScene
		if scene != null:
			subsystem.spawn_world_effect(scene, owner_actor.position, facing, {
				"mode": "wave",
				"left_variant": facing < 0,
			})
	elif mode == "wave":
		position.x += 12.0 * float(facing)
