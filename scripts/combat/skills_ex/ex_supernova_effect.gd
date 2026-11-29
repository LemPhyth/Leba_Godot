class_name ExSupernovaEffect
extends ExSkillEffectNode
## crt_0 2nd Awakening: Supernova cast (4668 f18..54) + world detonation (1305 f1..144).
## Mode "cast": plays 4668 f18..54, triggers cut-in 6835@f2 at f20, sounds 4658+4659@f26 & 4667@f41,
## spawns world 1305 at f39. Mode "world": 18 hit windows + continuous shake + sounds 1286/1297/1300 + f143 CD unlock.

const WORLD_SCENE_PATH := "res://scenes/effects/ex_skills/crt0_supernova_world.tscn"

var mode := "cast"
var _spawned_world := false
var _cutin_spawned := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_spawned_world = false
	_cutin_spawned = false
	if mode == "world":
		source_id = 1305
		start_frame = 1
		duration_frames = 144
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		_setup_world_windows()
	else:
		source_id = 4668
		start_frame = 18
		duration_frames = 37
		current_frame = 18
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true


func _setup_world_windows() -> void:
	hit_windows.clear()
	shake_offsets.clear()
	# f10..11 initial core shockwave: 100 dmg, grav -9
	hit_windows.append({
		"from": 10, "until": 11,
		"rects": [Rect2(-21.4, -73.48, 416.76, 143.26)],
		"damage": 100.0, "gravity": -9.0, "once_per_window": true,
	})
	# 16 pulsing plasma hits f27..28, f31..32, ..., f87..88: 25 dmg each, grav -4
	for f in range(27, 88, 4):
		hit_windows.append({
			"from": f, "until": f + 1,
			"rects": [Rect2(-19.78, -244.06, 418.39, 322.25)],
			"damage": 25.0, "gravity": -4.0, "once_per_window": true,
		})
	# f91..92 finale blast: 100 dmg, grav -4
	hit_windows.append({
		"from": 91, "until": 92,
		"rects": [Rect2(-19.78, -244.06, 418.39, 322.25)],
		"damage": 100.0, "gravity": -4.0, "once_per_window": true,
	})
	# Continuous shakes f10..89 + reset at f90
	for f in range(10, 90):
		var sx := 4.0 if (f % 2 == 0) else -4.0
		var sy := 3.0 if (f % 3 == 0) else -3.0
		shake_offsets[str(f)] = Vector2(sx, sy)
	shake_offsets["90"] = Vector2.ZERO


func _on_pre_frame(frame_num: int) -> void:
	if mode == "cast":
		if frame_num == 20 and not _cutin_spawned and subsystem != null:
			_cutin_spawned = true
			subsystem.spawn_cutin(0)
		elif frame_num == 39 and not _spawned_world and subsystem != null:
			_spawned_world = true
			var world_scene := ResourceLoader.load(WORLD_SCENE_PATH) as PackedScene
			if world_scene != null:
				subsystem.spawn_world_effect(world_scene, owner_actor.position, facing, {"mode": "world"})
	elif mode == "world":
		if frame_num == 143 and subsystem != null:
			subsystem.release_awaken2_cooldown_hold("crt0_supernova")
