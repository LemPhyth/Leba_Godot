class_name ExExtremeDrawEffect
extends ExSkillEffectNode
## crt_3 EX skill: Extreme Draw (4276 / 6333 f1..79 + 1160/1325 sword wave).
## Exact hurt body 6334: vulnerable f1..15, INVINCIBLE f16..24, vulnerable f25..79!
## 3 Charge Levels (hold skill_b):
##   Release f7..13 -> Lv1 f35..49 -> wave f1..11 (130 dmg)
##   Release f14..29 -> Lv2 f50..64 -> wave f12..29 (170 dmg)
##   Hold to f30 -> Lv3 f65..79 -> wave f30..61 (235 dmg)

const WAVE_R_PATH := "res://scenes/effects/ex_skills/crt3_extreme_wave_r.tscn"
const WAVE_L_PATH := "res://scenes/effects/ex_skills/crt3_extreme_wave_l.tscn"

var mode := "cast"
var charge_level := 0
var _branch_end_frame := 79
var _wave_spawned := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	charge_level = int(extra_state.get("charge_level", 0))
	_wave_spawned = false
	if mode == "wave":
		var is_left := bool(extra_state.get("left_variant", facing < 0))
		source_id = 1325 if is_left else 1160
		attach_to_actor = false
		hide_actor_visual = false
		flip_with_facing = false  # 1325 is already left-facing in SWF
		invincible_all = false
		route_sprite_audio = false
		var lv := maxi(1, charge_level)
		var dmg := 130.0 if lv == 1 else (170.0 if lv == 2 else 235.0)
		if lv == 1:
			start_frame = 1; duration_frames = 11
		elif lv == 2:
			start_frame = 12; duration_frames = 18
		else:
			start_frame = 30; duration_frames = 32
		current_frame = start_frame
		var wave_rect := Rect2(-193.14, -61.98, 254.79, 131.65) if is_left else Rect2(-61.65, -61.98, 254.79, 131.65)
		hit_windows = [{
			"from": start_frame, "until": start_frame + duration_frames - 1,
			"rects": [wave_rect], "damage": dmg, "gravity": -7.0, "once_per_window": true,
		}]
	else:
		source_id = 6333
		start_frame = 1
		duration_frames = 79
		current_frame = 1
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = false
		invincible_from = 16
		invincible_until = 24
		charge_level = 0
		_branch_end_frame = 79
		hit_windows.clear()


func _on_pre_frame(frame_num: int) -> void:
	if mode != "cast":
		return
	var holding := bool(current_cmd.get("held_skill_b", false)) or bool(current_cmd.get("skill_b", false))
	if charge_level == 0:
		if frame_num >= 7 and frame_num <= 13 and not holding:
			charge_level = 1
			_branch_end_frame = 49
			current_frame = 35
		elif frame_num >= 14 and frame_num <= 29 and not holding:
			charge_level = 2
			_branch_end_frame = 64
			current_frame = 50
		elif frame_num >= 30:
			charge_level = 3
			_branch_end_frame = 79
			current_frame = 65
	var spawn_frame := 38 if charge_level == 1 else (53 if charge_level == 2 else 68)
	if charge_level > 0 and current_frame == spawn_frame and not _wave_spawned and subsystem != null:
		_wave_spawned = true
		var path := WAVE_L_PATH if facing < 0 else WAVE_R_PATH
		var scene := ResourceLoader.load(path) as PackedScene
		if scene != null:
			subsystem.spawn_world_effect(scene, owner_actor.position, facing, {
				"mode": "wave",
				"charge_level": charge_level,
				"left_variant": facing < 0,
			})


func _on_post_frame(frame_num: int) -> void:
	if mode == "cast" and charge_level > 0 and frame_num == _branch_end_frame:
		finished = true
