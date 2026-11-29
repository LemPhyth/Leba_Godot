class_name ExIgiEffect
extends ExSkillEffectNode
## crt_3 2nd Awakening: 极神剑术·万剑归宗 (4288 / 6155 + 5789 + 1131 + 3988 + 534).
## 2-Phase Ultimate:
##   "cast": 6155 f20..67 (invincible, cut-in 6835@98 at f21, sounds 6150/6153/6154, spawns 5789 array at f36)
##   "array": 5789 f2..58 (holds f33..37; passive sword triggers via subsystem; Phase 2 Space advances f39..58,
##            sound 5788@42 + shake f42..48, spawns 534 holding finisher at f47)
##   "sword": 1131 f1..70 (passive piercing sword, 8 dmg grav -6, triggers 3988 hit FX + 3987 sound)
##   "hit_fx": 3988 f1..7 (hit spark + sound 3987@2)
##   "holding": 534 f1..218 (locks target, dark screen, 17 rapid slashes + 4 heavy + cross-screen 50 + final 100,
##              sounds 438/489/500/522, releases 2nd awakening CD hold on f218)

const ARRAY_PATH := "res://scenes/effects/ex_skills/crt3_igi_array.tscn"
const SWORD_PATH := "res://scenes/effects/ex_skills/crt3_igi_sword.tscn"
const HIT_FX_PATH := "res://scenes/effects/ex_skills/crt3_igi_hit.tscn"
const HOLD_PATH := "res://scenes/effects/ex_skills/crt3_igi_holding.tscn"

var mode := "cast"
var _cutin_spawned := false
var _array_spawned := false
var _phase2_triggered := false
var _holding_spawned := false
var _locked_target: Node2D = null
var _array_life_ticks := 0
const ARRAY_MAX_HOLD_TICKS := 600


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_cutin_spawned = false
	_array_spawned = false
	_phase2_triggered = false
	_holding_spawned = false
	_locked_target = extra_state.get("locked_target") as Node2D
	_array_life_ticks = 0
	hit_windows.clear()
	shake_offsets.clear()

	if mode == "cast":
		source_id = 6155
		start_frame = 20
		duration_frames = 48
		current_frame = 20
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true
	elif mode == "array":
		source_id = 5789
		start_frame = 2
		duration_frames = 57
		current_frame = 2
		attach_to_actor = true
		hide_actor_visual = false
		invincible_all = false
		for f in range(42, 49):
			shake_offsets[str(f)] = Vector2(4.0 if (f % 2 == 0) else -4.0, 2.0 if (f % 2 == 0) else -2.0)
		shake_offsets["49"] = Vector2.ZERO
	elif mode == "sword":
		source_id = 1131
		start_frame = 1
		duration_frames = 70
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		route_sprite_audio = false
		hit_windows = [{
			"from": 6, "until": 42,
			"rects": [Rect2(-65.0, -90.0, 130.0, 130.0)],
			"damage": 8.0, "gravity": -6.0, "once_per_window": true,
			"trigger_hit_procs": false,
		}]
	elif mode == "hit_fx":
		source_id = 3988
		start_frame = 1
		duration_frames = 7
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		invincible_all = false
		route_sprite_audio = true
	elif mode == "holding":
		source_id = 534
		start_frame = 1
		duration_frames = 218
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		flip_with_facing = false
		invincible_all = true
		dark_screen_windows = [{"from": 18, "until": 205, "alpha": 0.56}]
		_setup_holding_windows()


func _setup_holding_windows() -> void:
	var hold_rect := Rect2(-220.0, -260.0, 440.0, 340.0)
	# 17 rapid slashes f36..117 (every 5 ticks): 5 + 1.8 DoT = 6.8 dmg each
	for i in range(17):
		var f := 36 + i * 5
		hit_windows.append({
			"from": f, "until": f + 1, "rects": [hold_rect],
			"damage": 6.8, "gravity": -3.0, "once_per_window": true,
			"trigger_hit_procs": false,
		})
	# 4 heavy slashes f136..150 (15/15/10/10)
	var heavy := [[136, 15.0], [140, 15.0], [145, 10.0], [149, 10.0]]
	for row: Array in heavy:
		hit_windows.append({
			"from": int(row[0]), "until": int(row[0]) + 1, "rects": [hold_rect],
			"damage": float(row[1]), "gravity": -5.0, "once_per_window": true,
			"trigger_hit_procs": false,
		})
	# Cross-screen slash f162..165 (50 dmg, grav -7)
	hit_windows.append({
		"from": 162, "until": 165,
		"rects": [Rect2(-503.5, -131.98, 1001.76, 154.4)],
		"damage": 50.0, "gravity": -7.0, "once_per_window": true,
		"trigger_hit_procs": false,
	})
	# Final explosion f194..197 (100 dmg, grav -12, push +15)
	hit_windows.append({
		"from": 194, "until": 197,
		"rects": [Rect2(-503.5, -240.0, 1001.76, 360.0)],
		"damage": 100.0, "gravity": -12.0, "push_x": 15.0, "once_per_window": true,
		"trigger_hit_procs": false,
	})
	for f in [162, 163, 194, 195, 196, 197]:
		shake_offsets[str(f)] = Vector2(7.0 if (f % 2 == 0) else -7.0, 5.0 if (f % 2 == 0) else -5.0)
	shake_offsets["164"] = Vector2.ZERO
	shake_offsets["198"] = Vector2.ZERO


func is_phase2_ready() -> bool:
	return mode == "array" and not _phase2_triggered and current_frame >= 33 and current_frame <= 38


func trigger_phase2(target: Node2D = null) -> bool:
	if not is_phase2_ready():
		return false
	_phase2_triggered = true
	_locked_target = target
	current_frame = 39
	return true


func spawn_passive_sword(target: Node2D) -> void:
	if mode != "array" or _phase2_triggered or subsystem == null or not is_instance_valid(target):
		return
	if sfx_router != null and battle != null and battle.audio != null:
		sfx_router.play_for_sprite_frame(battle.audio, 5774, 3)  # 5767.mp3
	var scene := ResourceLoader.load(SWORD_PATH) as PackedScene
	if scene != null:
		subsystem.spawn_world_effect(scene, target.position, facing, {"mode": "sword"})


func _apply_hit_to_enemy(enemy: Node2D, win: Dictionary) -> void:
	super._apply_hit_to_enemy(enemy, win)
	if mode == "sword" and subsystem != null:
		var fx_scene := ResourceLoader.load(HIT_FX_PATH) as PackedScene
		if fx_scene != null:
			subsystem.spawn_world_effect(fx_scene, enemy.position, facing, {"mode": "hit_fx"})


func _on_pre_frame(frame_num: int) -> void:
	if mode == "cast":
		if frame_num == 21 and not _cutin_spawned and subsystem != null:
			_cutin_spawned = true
			subsystem.spawn_cutin(3)
		elif frame_num == 36 and not _array_spawned and subsystem != null:
			_array_spawned = true
			var scene := ResourceLoader.load(ARRAY_PATH) as PackedScene
			if scene != null:
				var arr: ExSkillEffectNode = subsystem.spawn_world_effect(scene, owner_actor.position, facing, {"mode": "array"})
				subsystem.register_igi_array(arr)
	elif mode == "array":
		if not _phase2_triggered and frame_num >= 33:
			_array_life_ticks += 1
			if _array_life_ticks >= ARRAY_MAX_HOLD_TICKS:
				finished = true
				if subsystem != null:
					subsystem.release_awaken2_cooldown_hold("crt3_igi")
		elif _phase2_triggered and frame_num == 47 and not _holding_spawned and subsystem != null:
			_holding_spawned = true
			var hold_pos := owner_actor.position + Vector2(90.0 * float(facing), 0.0)
			if is_instance_valid(_locked_target) and _locked_target.hp > 0:
				hold_pos = _locked_target.position
			var scene := ResourceLoader.load(HOLD_PATH) as PackedScene
			if scene != null:
				subsystem.spawn_world_effect(scene, hold_pos, facing, {
					"mode": "holding",
					"locked_target": _locked_target,
				})
	elif mode == "holding":
		if is_instance_valid(_locked_target) and _locked_target.hp > 0 and frame_num >= 10 and frame_num <= 192:
			_locked_target.position.x = position.x
			_locked_target.vertical_speed = 0.0
		if frame_num == 218 and subsystem != null:
			subsystem.release_awaken2_cooldown_hold("crt3_igi")


func _advance_frame() -> bool:
	if mode == "array" and not _phase2_triggered:
		if current_frame >= 37:
			current_frame = 33
			return false
	return super._advance_frame()
