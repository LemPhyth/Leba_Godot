class_name ExHeartSlayerEffect
extends ExSkillEffectNode
## crt_3 Master EX: Heart Slayer 心剑 (4283 / 6124 f148..228 + 3984 f1..40 charged follow-up).
## Invincible; f149 sound 6087; 2 Charge Levels (hold skill_ex_ctrl):
##   Release f154..160 -> Uncharged f203..228 (sounds 6087@203, 6122@204, 6 dmg + shock + suction)
##   Hold past f161 -> Charged f177..202 (sound 6122@178, 8 dmg + shock + suction + spawns 3984 on hit enemies)
##   3984 follow-up: 7 hits f8/11/14/17/20/23/26 (20 dmg each + sound 3980) + f29..31 (35 dmg).

const CHARGE_FX_PATH := "res://scenes/effects/ex_skills/crt3_heart_charge_fx.tscn"

var mode := "cast"
var charged := false
var _branch_decided := false
var _branch_end_frame := 228


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	charged = false
	_branch_decided = false
	_branch_end_frame = 228
	hit_windows.clear()

	if mode == "charge_fx":
		source_id = 3984
		start_frame = 1
		duration_frames = 40
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		route_sprite_audio = true
		var fx_rect := Rect2(-140.0, -140.0, 280.0, 200.0)
		for f in [8, 11, 14, 17, 20, 23, 26]:
			hit_windows.append({
				"from": f, "until": f + 1, "rects": [fx_rect],
				"damage": 20.0, "gravity": -4.0, "once_per_window": true,
				"trigger_hit_procs": false,
			})
		hit_windows.append({
			"from": 29, "until": 31, "rects": [fx_rect],
			"damage": 35.0, "gravity": -7.0, "once_per_window": true,
			"trigger_hit_procs": false,
		})
	else:
		source_id = 6124
		start_frame = 148
		duration_frames = 81
		current_frame = 148
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true
		suction_windows = [{"from": 177, "until": 225, "speed": 0.8, "airborne_only": true}]
		var slash_rect := Rect2(-80.0, -160.0, 340.0, 200.0)
		# Charged branch f177..202
		hit_windows.append({
			"from": 178, "until": 184, "rects": [slash_rect],
			"damage": 8.0, "gravity": -5.0, "shock": true, "once_per_window": true,
		})
		# Uncharged branch f203..228
		hit_windows.append({
			"from": 204, "until": 210, "rects": [slash_rect],
			"damage": 6.0, "gravity": -5.0, "shock": true, "once_per_window": true,
		})


func _on_pre_frame(frame_num: int) -> void:
	if mode != "cast":
		return
	var holding := bool(current_cmd.get("held_skill_ex_ctrl", false)) or bool(current_cmd.get("skill_ex_ctrl", false))
	if not _branch_decided:
		if frame_num >= 154 and frame_num <= 160 and not holding:
			_branch_decided = true
			charged = false
			_branch_end_frame = 228
			current_frame = 203
		elif frame_num >= 161:
			_branch_decided = true
			charged = true
			_branch_end_frame = 202
			current_frame = 177


func _apply_hit_to_enemy(enemy: Node2D, win: Dictionary) -> void:
	super._apply_hit_to_enemy(enemy, win)
	if mode == "cast" and charged and subsystem != null:
		var scene := ResourceLoader.load(CHARGE_FX_PATH) as PackedScene
		if scene != null:
			subsystem.spawn_world_effect(scene, enemy.position, facing, {"mode": "charge_fx"})


func _on_post_frame(frame_num: int) -> void:
	if mode == "cast" and _branch_decided and frame_num == _branch_end_frame:
		finished = true
