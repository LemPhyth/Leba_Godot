class_name ExFlyingC4Effect
extends ExSkillEffectNode
## crt_0 EX skill: Flying C4 (4092 / 4777 f17..27 throw + 4779 f1..21 detonate).
## Supports up to 5 stacked C4 throws; hold B at f27 or cast at 5 charges to detonate all charges.

const THROW_RECT := Rect2(45.0, -12.0, 260.0, 56.0)

var mode := "throw"
var _attached_this_throw: Dictionary = {}
var _charge_incremented := false


func _on_configured() -> void:
	mode = str(extra_state.get("mode", "throw"))
	_attached_this_throw.clear()
	_charge_incremented = false
	attach_to_actor = true
	hide_actor_visual = true
	if mode == "detonate":
		_enter_detonate_mode()
	else:
		source_id = 4777
		start_frame = 17
		duration_frames = 11
		current_frame = 17
		invincible_all = false


func _enter_detonate_mode() -> void:
	mode = "detonate"
	source_id = 4779
	start_frame = 1
	duration_frames = 21
	current_frame = 1
	invincible_all = true
	_last_dispatched_frame = -99999
	if _visual != null and battle != null and battle.database != null and battle.database.assets.animations.has("crt0_detonate"):
		_visual.configure(battle.database.assets.animations["crt0_detonate"])
		_visual.set_source_frame(1)


func _on_pre_frame(frame_num: int) -> void:
	if mode == "throw":
		if frame_num == 20 and not _charge_incremented and subsystem != null:
			_charge_incremented = true
			subsystem.add_flying_c4_throw_count(1)
		if frame_num >= 20 and frame_num <= 26:
			var boxes := _world_rects([THROW_RECT])
			for b: Rect2 in boxes:
				battle.add_active_box(b)
			for enemy: Node2D in battle.enemies:
				if enemy.hp <= 0 or _attached_this_throw.has(enemy.identifier):
					continue
				if _boxes_overlap(boxes, enemy.hurt_rect()):
					_attached_this_throw[enemy.identifier] = true
					_apply_hit_to_enemy(enemy, {"damage": 30.0, "gravity": -4.0, "marker_seek": 2})
					if subsystem != null:
						subsystem.attach_flying_c4_to_enemy(enemy)
	elif mode == "detonate":
		if frame_num == 5 and subsystem != null:
			subsystem.blink_flying_c4_charges()
		elif frame_num == 12 and subsystem != null:
			subsystem.detonate_all_flying_c4(owner_actor)


func _on_post_frame(frame_num: int) -> void:
	if mode == "throw" and frame_num == 27:
		if bool(current_cmd.get("held_skill_b", false)) and subsystem != null and subsystem.has_attached_flying_c4():
			if subsystem.try_spend_flying_c4_detonate_cost():
				subsystem.start_cooldown("crt0_flying_c4")
				_enter_detonate_mode()
				current_frame = 0  # _advance_frame increments to 1
