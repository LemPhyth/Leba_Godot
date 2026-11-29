class_name ExBloodBoomEffect
extends ExSkillEffectNode
## crt_2 Master EX: Blood Boom (4221 / 5361 f215..257 cast -> 860 f1..44 detonation).
## Costs 3 cubes + 8 HP (NOT MP). Cast plays 5344@217, 5352@219, 5353@241, 5354@243;
## spawns 860 at f247 (f2 sound 859, shake f1..7, f1..3 187 dmg grav -8).

const BLAST_SCENE_PATH := "res://scenes/effects/ex_skills/crt2_blood_boom_fx.tscn"

var mode := "cast"
var _blast_spawned := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_blast_spawned = false
	if mode == "blast":
		source_id = 860
		start_frame = 1
		duration_frames = 44
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		hit_windows = [{
			"from": 1, "until": 3,
			"rects": [Rect2(-184.02, -186.37, 386.74, 256.5)],
			"damage": 187.0, "gravity": -8.0, "once_per_window": true,
		}]
		shake_offsets.clear()
		for f in range(1, 8):
			shake_offsets[str(f)] = Vector2(6.0 if (f % 2 == 0) else -6.0, 4.0 if (f % 2 == 0) else -4.0)
		shake_offsets["8"] = Vector2.ZERO
	else:
		source_id = 5361
		start_frame = 215
		duration_frames = 43
		current_frame = 215
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true
		hit_windows.clear()


func _on_pre_frame(frame_num: int) -> void:
	if mode == "cast" and frame_num == 247 and not _blast_spawned and subsystem != null:
		_blast_spawned = true
		var scene := ResourceLoader.load(BLAST_SCENE_PATH) as PackedScene
		if scene != null:
			subsystem.spawn_world_effect(scene, owner_actor.position, facing, {"mode": "blast"})
