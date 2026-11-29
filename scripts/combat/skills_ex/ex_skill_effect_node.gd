class_name ExSkillEffectNode
extends SourceEffectNode
## Decoupled EX / 2nd-Awakening / Weapon-EX / Master-EX effect node.
## Extends SourceEffectNode without modifying data/asset_catalog.json:
## - Reads standalone SourceAnimation .tres preloaded on Visual or phase_animations
## - Routes exact SWF StartSound frame triggers via CombatSfxRouter
## - Supports multi-phase animations, dark-screen cinematic overlay, stun/shock/freeze,
##   suction/push, invincibility frame queries, and actor-attached animation handoff.

@export_group("EX Skill Runtime")
@export var skill_id := ""
@export var attach_to_actor := false
@export var hide_actor_visual := false
@export var invincible_all := false
@export var invincible_from := 0
@export var invincible_until := 0
## Multi-phase SourceAnimation .tres resources (each defines a contiguous source_frame slice).
@export var phase_animations: Array[Resource] = []
## Each entry: {"from": int, "until": int, "alpha": float}
@export var dark_screen_windows: Array[Dictionary] = []
## Each entry: {"from": int, "until": int, "speed": float, "airborne_only": bool}
@export var suction_windows: Array[Dictionary] = []
## Direct sound triggers: {"frame": int, "sound_id": int, "in_point": int}
@export var sfx_cues: Array[Dictionary] = []
@export var route_sprite_audio := true

var subsystem: Node
var sfx_router: CombatSfxRouter
var current_cmd: Dictionary = {}
var _dark_rect: ColorRect
var _active_phase_index := -1
var _phase_runtime_defs: Array[Dictionary] = []
var _last_dispatched_frame := -99999
var _hit_counts: Dictionary = {}


func configure_ex(
	subsystem_ref: Node,
	battle_node: Node,
	actor_node: Node2D,
	dir: int,
	extra: Dictionary = {}
) -> void:
	subsystem = subsystem_ref
	if subsystem != null and subsystem.has_method("get_sfx_router"):
		sfx_router = subsystem.get_sfx_router()
	configure(battle_node, actor_node, dir, extra)
	_apply_transform()
	if hide_actor_visual and is_instance_valid(owner_actor) and is_instance_valid(owner_actor.visual):
		owner_actor.visual.visible = false
	_ensure_dark_overlay()
	if _phase_runtime_defs.size() > 0:
		_select_phase_for_frame(current_frame)
	_set_visual_frame(current_frame)


func _configure_visual() -> void:
	_phase_runtime_defs.clear()
	_active_phase_index = -1
	for res: Resource in phase_animations:
		if res != null and res.has_method("to_runtime"):
			_phase_runtime_defs.append(res.to_runtime())
	if _visual != null:
		if _phase_runtime_defs.size() > 0:
			_select_phase_for_frame(current_frame)
		elif _visual.definition.is_empty() and _visual.get("source_animation") != null:
			var sa: Resource = _visual.get("source_animation")
			if sa.has_method("to_runtime"):
				_visual.configure(sa.to_runtime())
		elif not animation_key.is_empty() and battle != null and battle.database.assets.animations.has(animation_key):
			_visual.configure(battle.database.assets.animations[animation_key])
		_set_visual_frame(current_frame)
	if hide_actor_visual and is_instance_valid(owner_actor) and is_instance_valid(owner_actor.visual):
		owner_actor.visual.visible = false
	_ensure_dark_overlay()


func _ensure_dark_overlay() -> void:
	if dark_screen_windows.is_empty():
		return
	if is_instance_valid(_dark_rect):
		return
	_dark_rect = ColorRect.new()
	_dark_rect.name = "ExDarkOverlay"
	_dark_rect.color = Color(0.0, 0.0, 0.0, 0.55)
	_dark_rect.position = Vector2(-60.0, -60.0)
	_dark_rect.size = Vector2(670.0, 520.0)
	_dark_rect.visible = false
	_dark_rect.z_index = -2
	if battle != null:
		battle.add_child(_dark_rect)
	else:
		add_child(_dark_rect)


func _select_phase_for_frame(frame_num: int) -> void:
	if _visual == null or _phase_runtime_defs.is_empty():
		return
	for i in range(_phase_runtime_defs.size()):
		var def: Dictionary = _phase_runtime_defs[i]
		var frames: Array = def.get("frames", [])
		if frames.is_empty():
			continue
		var lo := int(frames[0].source_frame)
		var hi := int(frames[frames.size() - 1].source_frame)
		if frame_num >= lo and frame_num <= hi:
			if _active_phase_index != i:
				_active_phase_index = i
				_visual.configure(def)
			return


func _set_visual_frame(frame_num: int) -> void:
	if _phase_runtime_defs.size() > 0:
		_select_phase_for_frame(frame_num)
	super._set_visual_frame(frame_num)


func is_invincible_now() -> bool:
	if finished:
		return false
	if invincible_all:
		return true
	if invincible_from > 0 and invincible_until >= invincible_from:
		return current_frame >= invincible_from and current_frame <= invincible_until
	return false


func step_with_input(cmd: Dictionary = {}) -> void:
	current_cmd = cmd
	if finished or battle == null:
		return
	if attach_to_actor and is_instance_valid(owner_actor):
		position = owner_actor.position
		_apply_transform()
	_on_pre_frame(current_frame)
	if finished:
		_cleanup_runtime_nodes()
		return
	_set_visual_frame(current_frame)
	_update_dark_overlay(current_frame)
	if _last_dispatched_frame != current_frame:
		_last_dispatched_frame = current_frame
		_play_ex_audio_for_frame(current_frame)
	_apply_shake_for_frame(current_frame)
	_apply_suction_for_frame(current_frame)
	_check_hit_windows(current_frame)
	_apply_push_for_frame(current_frame)
	_on_post_frame(current_frame)
	if not finished and _advance_frame():
		finished = true
	if finished:
		_cleanup_runtime_nodes()


func _apply_transform() -> void:
	var base_scale: Vector2 = owner_actor.visual_scale if (attach_to_actor and is_instance_valid(owner_actor)) else Vector2.ONE
	var sx: float = base_scale.x * scale_multiplier.x * (float(facing) if flip_with_facing else 1.0)
	var sy: float = base_scale.y * scale_multiplier.y
	scale = Vector2(sx, sy)


func _on_pre_frame(_frame_num: int) -> void:
	pass


func _on_post_frame(_frame_num: int) -> void:
	pass


func _play_ex_audio_for_frame(frame_num: int) -> void:
	_play_audio_for_frame(frame_num)
	if sfx_router == null or battle == null or battle.audio == null:
		return
	if route_sprite_audio and source_id > 0:
		sfx_router.play_for_sprite_frame(battle.audio, source_id, frame_num)
	for cue: Dictionary in sfx_cues:
		if int(cue.get("frame", -1)) == frame_num:
			sfx_router.play_sound_id(battle.audio, int(cue.sound_id), int(cue.get("in_point", -1)))


func _update_dark_overlay(frame_num: int) -> void:
	if not is_instance_valid(_dark_rect):
		return
	var active := false
	var alpha := 0.55
	for win: Dictionary in dark_screen_windows:
		if frame_num >= int(win.get("from", 0)) and frame_num <= int(win.get("until", 0)):
			active = true
			alpha = float(win.get("alpha", 0.55))
			break
	_dark_rect.visible = active
	_dark_rect.color.a = alpha


func _apply_suction_for_frame(frame_num: int) -> void:
	if suction_windows.is_empty() or battle == null:
		return
	for win: Dictionary in suction_windows:
		if frame_num < int(win.get("from", 0)) or frame_num > int(win.get("until", 0)):
			continue
		var spd := float(win.get("speed", 0.8))
		var air_only := bool(win.get("airborne_only", true))
		var center_x: float = position.x
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0:
				continue
			if air_only and not enemy.airborne:
				continue
			var dx := center_x - enemy.position.x
			if absf(dx) > 0.5:
				battle.shift_actor_x(enemy, signf(dx) * minf(spd, absf(dx)))


func _apply_hit_to_enemy(enemy: Node2D, win: Dictionary) -> void:
	var mr_limit := int(win.get("mr_limit", 0))
	if mr_limit > 0:
		var count := int(_hit_counts.get(enemy.identifier, 0))
		if count >= mr_limit:
			return
		_hit_counts[enemy.identifier] = count + 1
	var dmg := float(win.get("damage", 0.0))
	var grav := float(win.get("gravity", -5.0))
	var marker_seek := int(win.get("marker_seek", 2))
	var tag := skill_id if not skill_id.is_empty() else (effect_kind if not effect_kind.is_empty() else "ex_skill")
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
	if bool(win.get("stun", false)):
		battle.set_enemy_status(enemy, "stun")
	var push_dx := float(win.get("push_x", 0.0))
	if not is_zero_approx(push_dx):
		battle.shift_actor_x(enemy, push_dx * float(facing))
	if subsystem != null and subsystem.has_method("on_player_hit_enemy") and bool(win.get("trigger_hit_procs", true)):
		subsystem.on_player_hit_enemy(enemy)


func _cleanup_runtime_nodes() -> void:
	if hide_actor_visual and is_instance_valid(owner_actor) and is_instance_valid(owner_actor.visual):
		owner_actor.visual.visible = true
	if battle != null:
		battle.position = Vector2.ZERO
	if is_instance_valid(_dark_rect):
		_dark_rect.queue_free()
		_dark_rect = null


func _exit_tree() -> void:
	_cleanup_runtime_nodes()


func force_finish() -> void:
	finished = true
	_cleanup_runtime_nodes()
