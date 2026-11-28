class_name SourceEffectNode
extends Node2D
## Base scene-authored world effect prefab (25Hz source clock).
## Attach to standalone .tscn prefabs under scenes/effects/<character>/ so
## designers can adjust offsets, animations, hitboxes, shakes and audio in Inspector.

const Visual = preload("res://scripts/combat/source_sprite.gd")

@export_group("Source Metadata")
@export var effect_kind := ""
@export var source_id := 0
@export var start_frame := 1
@export var duration_frames := 1
@export var loop_visual := false
@export var flip_with_facing := true
@export var scale_multiplier := Vector2.ONE

@export_group("Visual & Audio")
@export var visual_path := NodePath("Visual")
@export var animation_key := ""
## Each entry: {"frame": int, "sound": String, "offset": float}
@export var audio_cues: Array[Dictionary] = []
## Maps source_frame (int or String) -> Vector2 screen shake offset.
@export var shake_offsets: Dictionary = {}

@export_group("Combat Tuning")
## Each entry: {"from": int, "until": int, "rects": Array[Rect2], "damage": float, "gravity": float, "gacc_delta": float, "marker_seek": int, "once_per_window": bool, "tick_interval": int, "shock": bool, "freeze": bool, "fire_fx": bool, "buff_stun_chance": float, "allow_super": bool}
@export var hit_windows: Array[Dictionary] = []
@export var push_frames := PackedInt32Array()
@export var push_speed := 0.0
@export var push_away_from_owner := false
@export var actor_return_frame := 0
@export var actor_return_action := "idle"

var battle: Node
var owner_actor: Node2D
var facing := 1
var current_frame := 1
var finished := false
var extra_state: Dictionary = {}
var _visual: Node2D
var _window_hits: Dictionary = {}
var _fire_fx_scene: PackedScene
var _buff_active := false

func configure(battle_node: Node, actor_node: Node2D, dir: int, extra: Dictionary = {}) -> void:
	battle = battle_node
	owner_actor = actor_node
	facing = -1 if dir < 0 else 1
	extra_state = extra.duplicate(true)
	_buff_active = bool(extra.get("buff_active", false))
	_fire_fx_scene = extra.get("fire_fx_scene") as PackedScene
	current_frame = start_frame
	finished = false
	_window_hits.clear()
	_visual = get_node_or_null(visual_path) as Node2D
	_apply_transform()
	_configure_visual()
	_on_configured()

func _apply_transform() -> void:
	var sx := scale_multiplier.x * (float(facing) if flip_with_facing else 1.0)
	scale = Vector2(sx, scale_multiplier.y)

func _configure_visual() -> void:
	if _visual == null or battle == null:
		return
	if not animation_key.is_empty() and battle.database.assets.animations.has(animation_key):
		_visual.configure(battle.database.assets.animations[animation_key])
		_set_visual_frame(current_frame)

func _set_visual_frame(frame_num: int) -> void:
	if _visual == null or _visual.definition.is_empty():
		return
	var frames: Array = _visual.definition.get("frames", [])
	if frames.is_empty():
		return
	for item: Dictionary in frames:
		if int(item.source_frame) == frame_num:
			_visual.set_source_frame(frame_num)
			return
	if loop_visual:
		var mapped: int = int(frames[(maxi(frame_num - 1, 0)) % frames.size()].source_frame)
		_visual.set_source_frame(mapped)

func _on_configured() -> void:
	pass

func is_finished() -> bool:
	return finished

func step_tick() -> void:
	if finished or battle == null:
		return
	_set_visual_frame(current_frame)
	_play_audio_for_frame(current_frame)
	_apply_shake_for_frame(current_frame)
	_check_hit_windows(current_frame)
	_apply_push_for_frame(current_frame)
	if actor_return_frame > 0 and current_frame == actor_return_frame and is_instance_valid(owner_actor) and owner_actor.hp > 0:
		owner_actor.set_action(actor_return_action)
	if _advance_frame():
		finished = true

func _advance_frame() -> bool:
	current_frame += 1
	return current_frame > start_frame + duration_frames - 1

func _play_audio_for_frame(frame_num: int) -> void:
	for cue: Dictionary in audio_cues:
		if int(cue.get("frame", -1)) == frame_num:
			var alias := str(cue.get("sound", ""))
			if not alias.is_empty():
				battle.audio.play_sfx(alias, float(cue.get("offset", 0.0)))

func _boxes_overlap(boxes: Array[Rect2], target_rect: Rect2) -> bool:
	for b: Rect2 in boxes:
		if battle.overlaps(b, target_rect):
			return true
	return false

func _apply_shake_for_frame(frame_num: int) -> void:
	var key := str(frame_num)
	if shake_offsets.has(key):
		var v: Variant = shake_offsets[key]
		if v is Vector2:
			battle.position = v
		elif v is Array and v.size() >= 2:
			battle.position = Vector2(float(v[0]), float(v[1]))
	elif shake_offsets.has(frame_num):
		var v2: Variant = shake_offsets[frame_num]
		if v2 is Vector2:
			battle.position = v2

func _world_rects(local_rects: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var tx := Transform2D(Vector2(scale.x, 0.0), Vector2(0.0, scale.y), position)
	for raw: Variant in local_rects:
		var r: Rect2
		if raw is Rect2:
			r = raw
		elif raw is Array and raw.size() >= 4:
			r = Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))
		else:
			continue
		var corners := [
			tx * r.position,
			tx * Vector2(r.end.x, r.position.y),
			tx * Vector2(r.position.x, r.end.y),
			tx * r.end,
		]
		var lo: Vector2 = corners[0]
		var hi: Vector2 = corners[0]
		for pt: Vector2 in corners:
			lo = Vector2(minf(lo.x, pt.x), minf(lo.y, pt.y))
			hi = Vector2(maxf(hi.x, pt.x), maxf(hi.y, pt.y))
		out.append(Rect2(lo, hi - lo))
	return out

func _check_hit_windows(frame_num: int) -> void:
	for wi in range(hit_windows.size()):
		var win: Dictionary = hit_windows[wi]
		var f0 := int(win.get("from", 1))
		var f1 := int(win.get("until", f0))
		if frame_num < f0 or frame_num > f1:
			continue
		var interval := int(win.get("tick_interval", 1))
		if interval > 1 and (frame_num - f0) % interval != 0:
			continue
		var boxes := _world_rects(win.get("rects", []))
		if boxes.is_empty():
			continue
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		var once_win := bool(win.get("once_per_window", true))
		var win_key := str(wi)
		if not _window_hits.has(win_key):
			_window_hits[win_key] = {}
		var hit_map: Dictionary = _window_hits[win_key]
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0:
				continue
			if once_win and hit_map.has(enemy.identifier):
				continue
			var enemy_rect: Rect2 = enemy.hurt_rect()
			if not _boxes_overlap(boxes, enemy_rect):
				continue
			if once_win:
				hit_map[enemy.identifier] = true
			_apply_hit_to_enemy(enemy, win)

func _apply_hit_to_enemy(enemy: Node2D, win: Dictionary) -> void:
	var dmg := float(win.get("damage", 0.0))
	var grav := float(win.get("gravity", -5.0))
	var marker_seek := int(win.get("marker_seek", 2))
	var tag := effect_kind if not effect_kind.is_empty() else "crt5_effect"
	if enemy.frozen:
		battle.frozen_hit(enemy, 2)
		if dmg > 0.0:
			battle.deal_damage(owner_actor, enemy, dmg, tag, false)
	elif bool(win.get("freeze", false)):
		battle.freeze_target(enemy)
		if dmg > 0.0:
			battle.deal_damage(owner_actor, enemy, dmg, tag, false)
	else:
		battle.lift_target(owner_actor, enemy, grav, tag, marker_seek > 0)
		if dmg > 0.0:
			battle.deal_damage(owner_actor, enemy, dmg, tag, false)
	if bool(win.get("shock", false)):
		battle.set_enemy_status(enemy, "shock")
	var stun_chance := float(win.get("buff_stun_chance", 0.0))
	if _buff_active and stun_chance > 0.0 and randf() < stun_chance:
		battle.set_enemy_status(enemy, "stun")
	if bool(win.get("fire_fx", false)) and _fire_fx_scene != null and is_instance_valid(owner_actor) and owner_actor.controller != null:
		owner_actor.controller.spawn_tracked_effect(_fire_fx_scene, enemy.position, 1)

func _apply_push_for_frame(frame_num: int) -> void:
	if push_frames.size() < 2 or is_zero_approx(push_speed):
		return
	if frame_num < push_frames[0] or frame_num > push_frames[1]:
		return
	var ref_x: float = owner_actor.position.x if (push_away_from_owner and is_instance_valid(owner_actor)) else position.x
	for enemy: Node2D in battle.enemies:
		if enemy.hp <= 0 or not enemy.airborne:
			continue
		if push_away_from_owner or effect_kind == "gaebolg_punch":
			var dir := 1.0 if enemy.position.x >= ref_x else -1.0
			battle.shift_actor_x(enemy, push_speed * dir)
		else:
			battle.shift_actor_x(enemy, push_speed * float(facing))
