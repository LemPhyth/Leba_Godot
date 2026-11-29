class_name ExM61MineEffect
extends ExSkillEffectNode
## crt_0 Weapon EX (w3 音爆 / weaponmaster): M-61 Mine Liberation (4088 / 6010 f11..20 -> 283/268 f1..63).
## Mine arms at f23 up to 230 ticks; detonates on proximity, manual Shift/B trigger, or timeout,
## dealing 2-stage explosion (75/80 dmg then 105/120 dmg + stun).

const MINE_R_SCENE_PATH := "res://scenes/effects/ex_skills/crt0_m61_mine_world_r.tscn"
const MINE_L_SCENE_PATH := "res://scenes/effects/ex_skills/crt0_m61_mine_world_l.tscn"
const WAIT_LIMIT_TICKS := 230

var mode := "cast"
var is_left_variant := false
var _spawned_mine := false
var _armed_ticks := 0
var _triggered := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "cast"))
	is_left_variant = bool(extra_state.get("left_variant", facing < 0))
	_spawned_mine = false
	_armed_ticks = 0
	_triggered = false
	if mode == "mine":
		source_id = 268 if is_left_variant else 283
		start_frame = 1
		duration_frames = 63
		current_frame = 1
		attach_to_actor = false
		hide_actor_visual = false
		flip_with_facing = false  # 268 already mirrors left in SWF
		invincible_all = false
		_setup_mine_windows()
	else:
		source_id = 6010
		start_frame = 11
		duration_frames = 10
		current_frame = 11
		attach_to_actor = true
		hide_actor_visual = true
		invincible_all = false


func _setup_mine_windows() -> void:
	hit_windows.clear()
	var dmg1 := 80.0 if is_left_variant else 75.0
	var dmg2 := 120.0 if is_left_variant else 105.0
	var blast_rect := Rect2(-112.0, -90.0, 150.0, 140.0) if is_left_variant else Rect2(-38.0, -90.0, 150.0, 140.0)
	hit_windows.append({
		"from": 30, "until": 32,
		"rects": [blast_rect],
		"damage": dmg1, "gravity": -8.0, "once_per_window": true,
	})
	hit_windows.append({
		"from": 45, "until": 47,
		"rects": [blast_rect],
		"damage": dmg2, "gravity": -8.0, "stun": true, "once_per_window": true,
	})


func _proximity_rect() -> Rect2:
	if is_left_variant:
		return Rect2(-87.78, 7.65, 62.26, 44.0)
	return Rect2(22.62, 7.65, 62.26, 44.0)


func trigger_detonate() -> void:
	if mode == "mine" and not _triggered:
		_triggered = true
		if current_frame <= 23:
			current_frame = 24


func _on_pre_frame(frame_num: int) -> void:
	if mode == "cast":
		if frame_num == 15 and not _spawned_mine and subsystem != null:
			_spawned_mine = true
			var path := MINE_L_SCENE_PATH if facing < 0 else MINE_R_SCENE_PATH
			var scene := ResourceLoader.load(path) as PackedScene
			if scene != null:
				subsystem.spawn_world_effect(scene, owner_actor.position, facing, {
					"mode": "mine",
					"left_variant": facing < 0,
				})
	elif mode == "mine" and frame_num == 23 and not _triggered:
		_armed_ticks += 1
		var manual := bool(current_cmd.get("skill_ex_shift", false)) or (is_left_variant and bool(current_cmd.get("skill_b", false)))
		var overlap := false
		var prox := _world_rects([_proximity_rect()])
		for enemy: Node2D in battle.enemies:
			if enemy.hp > 0 and _boxes_overlap(prox, enemy.hurt_rect()):
				overlap = true
				break
		if manual or overlap or _armed_ticks >= WAIT_LIMIT_TICKS:
			_triggered = true
			current_frame = 24


func _advance_frame() -> bool:
	if mode == "mine" and current_frame == 23 and not _triggered:
		return false  # Hold armed frame 23 until triggered or timeout
	return super._advance_frame()
