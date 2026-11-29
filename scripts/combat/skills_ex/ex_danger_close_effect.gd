class_name ExDangerCloseEffect
extends ExSkillEffectNode
## crt_0 Master EX: Danger Close (4103 / 6010 f31..49 cast -> 4556 513f buff -> 1142 artillery strike).
## Mode "cast": invincible 6010 f31..49 (f34 jumps to f39 if w5/weaponmaster, f39 sound 6009, f42 activates 4556).
## Mode "strike": 1142 f1..57 at (enemy.x, 365): f15 sound 1141 + shake f15..21 + 55 dmg grav -6 + 4 fire DoTs.

var mode := "cast"
var _buff_activated := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	_buff_activated = false
	if mode == "strike":
		source_id = 1142
		start_frame = 1
		duration_frames = 57
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		flip_with_facing = false
		invincible_all = false
		_setup_strike_windows()
	else:
		source_id = 6010
		start_frame = 31
		duration_frames = 19
		current_frame = 31
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = true


func _setup_strike_windows() -> void:
	hit_windows.clear()
	shake_offsets.clear()
	var main_rect := Rect2(-92.26, -136.91, 197.52, 200.82)
	hit_windows.append({
		"from": 15, "until": 17,
		"rects": [main_rect],
		"damage": 55.0, "gravity": -6.0, "once_per_window": true,
		"trigger_hit_procs": false,
	})
	for f in [25, 33, 41, 47]:
		hit_windows.append({
			"from": f, "until": f + 1,
			"rects": [Rect2(-85.0, -35.0, 170.0, 65.0)],
			"damage": 3.0, "gravity": -2.5, "once_per_window": true,
			"trigger_hit_procs": false,
		})
	for f in range(15, 22):
		shake_offsets[str(f)] = Vector2(3.0 if (f % 2 == 0) else -3.0, 2.0 if (f % 2 == 0) else -2.0)
	shake_offsets["22"] = Vector2.ZERO


func _on_pre_frame(frame_num: int) -> void:
	if mode != "cast":
		return
	if frame_num == 34 and battle != null:
		var wid := int(battle.combat_bonuses.get("weapon_id", 0))
		var wm := bool(battle.combat_bonuses.get("weaponmaster", false))
		if wid == 5 or wm:
			current_frame = 39
	if current_frame == 42 and not _buff_activated and subsystem != null:
		_buff_activated = true
		subsystem.activate_danger_close_buff(513)
