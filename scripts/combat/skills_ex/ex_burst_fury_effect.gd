class_name ExBurstFuryEffect
extends ExSkillEffectNode
## crt_2 EX skill: Burst Fury (4209 / 5361 f82..213 + 1078 end explosion).
## Invincible; hold B in f105..204 for up to 20 eruption ticks (30 dmg, suction 0.8/tick, self HP -0.1/tick).
## Release B in f122..204 -> jumps to f205 and spawns 1078 end explosion at f206.

const END_FX_PATH := "res://scenes/effects/ex_skills/crt2_burst_fury_end.tscn"

var mode := "cast"
var _end_spawned := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_end_spawned = false
	if mode == "end_fx":
		source_id = 1078
		start_frame = 1
		duration_frames = 20
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		route_sprite_audio = false
		hit_windows = [{
			"from": 1, "until": 4,
			"rects": [Rect2(-150.0, -240.0, 300.0, 280.0)],
			"damage": 45.0, "gravity": -8.0, "once_per_window": true,
		}]
		return

	source_id = 5361
	start_frame = 82
	duration_frames = 132
	current_frame = 82
	attach_to_actor = true
	hide_actor_visual = true
	invincible_all = true
	hit_windows.clear()
	shake_offsets.clear()
	suction_windows = [{"from": 105, "until": 204, "speed": 0.8, "airborne_only": true}]

	var erupt_rect := Rect2(-169.36, -268.75, 342.13, 347.9)
	hit_windows.append({
		"from": 83, "until": 85, "rects": [erupt_rect],
		"damage": 40.0, "gravity": -12.0, "once_per_window": true,
	})
	for f in range(105, 205, 5):
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [erupt_rect],
			"damage": 30.0, "gravity": -4.0, "once_per_window": true,
		})
	for f in range(83, 89):
		shake_offsets[str(f)] = Vector2(5.0 if (f % 2 == 0) else -5.0, 3.0 if (f % 2 == 0) else -3.0)
	shake_offsets["89"] = Vector2.ZERO


func _on_pre_frame(frame_num: int) -> void:
	if mode != "cast":
		return
	if frame_num >= 105 and frame_num <= 204:
		if is_instance_valid(owner_actor) and owner_actor.hp > 1.0:
			owner_actor.hp = maxf(1.0, owner_actor.hp - 0.1)
	if frame_num >= 122 and frame_num <= 204:
		var holding_b := bool(current_cmd.get("held_skill_b", false)) or bool(current_cmd.get("skill_b", false))
		if not holding_b:
			current_frame = 205
	if current_frame == 206 and not _end_spawned and subsystem != null:
		_end_spawned = true
		var scene := ResourceLoader.load(END_FX_PATH) as PackedScene
		if scene != null:
			subsystem.spawn_world_effect(scene, owner_actor.position, facing, {"mode": "end_fx"})
