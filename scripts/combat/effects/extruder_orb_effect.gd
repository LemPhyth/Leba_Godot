class_name ExtruderOrbEffect
extends SourceEffectNode
## Scene-authored Extruder Orb (430) prefab.
## Charges f1..30 (instant to f30 when buff active), releases into 3 damage tiers,
## flies forward grabbing enemies, and explodes at f56 / f98 / f140.

@export_group("Extruder Tuning")
@export var charge_stop_frame := 30
@export var charge_timeout_ticks := 70
@export var flight_speed := 10.0
@export var grab_rects: Array[Rect2] = []
@export var anchor_offset := Vector2(3.5, 9.95)
@export var tier1_damage := 300.0
@export var tier2_damage := 380.0
@export var tier3_damage := 460.0
@export var tier_hit_rects: Dictionary = {}

var _charging := true
var _hold_timer := 0
var _branch := ""
var _flight_end := 55
var _branch_end := 72
var _blast_start := 56
var _blast_damage := 300.0
var _grabbed: Array[Node2D] = []
var _blasted: Dictionary = {}

func _on_configured() -> void:
	_charging = true
	_hold_timer = 0
	_branch = ""
	_grabbed.clear()
	_blasted.clear()
	current_frame = 1

func step_tick() -> void:
	if finished or battle == null:
		return
	if _charging:
		_set_visual_frame(current_frame)
		_play_audio_for_frame(current_frame)
		if current_frame == 2 and _buff_active:
			current_frame = charge_stop_frame
		if current_frame >= charge_stop_frame:
			_hold_timer += 1
			if not battle.is_held("held_t") or _hold_timer >= charge_timeout_ticks:
				_release_branch(3)
			return
		if not battle.is_held("held_t"):
			if current_frame <= 10:
				_release_branch(1)
			elif current_frame <= 21:
				_release_branch(2)
			else:
				_release_branch(3)
			return
		current_frame += 1
		return

	_set_visual_frame(current_frame)
	_play_audio_for_frame(current_frame)
	if current_frame <= _flight_end:
		position.x = clampf(position.x + flight_speed * float(facing), 0.0, 550.0)
		var gboxes := _world_rects(grab_rects)
		for b: Rect2 in gboxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0 or enemy in _grabbed:
				continue
			if _boxes_overlap(gboxes, enemy.hurt_rect()):
				_grabbed.append(enemy)
		for enemy: Node2D in _grabbed:
			if not is_instance_valid(enemy) or enemy.hp <= 0:
				continue
			enemy.airborne = true
			enemy.vertical_speed = minf(enemy.vertical_speed - 1.1, -1.1)
			enemy.gravity_acceleration += 0.1
			enemy.position.x = clampf(position.x + anchor_offset.x, 0.0, 550.0)
			enemy.position.y = position.y - 50.0 + anchor_offset.y
	elif current_frame >= _blast_start and current_frame <= _blast_start + 2:
		var rects: Array = tier_hit_rects.get(_branch, [])
		var boxes := _world_rects(rects)
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0 or _blasted.has(enemy.identifier):
				continue
			if _boxes_overlap(boxes, enemy.hurt_rect()):
				_blasted[enemy.identifier] = true
				if enemy.frozen:
					battle.frozen_hit(enemy, 2)
					battle.deal_damage(owner_actor, enemy, _blast_damage, "crt5_extruder", false)
				else:
					battle.lift_target(owner_actor, enemy, -6.0, "crt5_extruder", true)
					battle.deal_damage(owner_actor, enemy, _blast_damage, "crt5_extruder", false)
		_grabbed.clear()
	current_frame += 1
	if current_frame > _branch_end:
		_grabbed.clear()
		finished = true

func _release_branch(tier: int) -> void:
	_charging = false
	match tier:
		1:
			_branch = "tier1"
			current_frame = 31
			_flight_end = 55
			_blast_start = 56
			_branch_end = 72
			_blast_damage = tier1_damage
		2:
			_branch = "tier2"
			current_frame = 73
			_flight_end = 97
			_blast_start = 98
			_branch_end = 114
			_blast_damage = tier2_damage
		_:
			_branch = "tier3"
			current_frame = 115
			_flight_end = 139
			_blast_start = 140
			_branch_end = 156
			_blast_damage = tier3_damage
	if is_instance_valid(owner_actor) and owner_actor.state == "skill_t" and owner_actor.source_frame == 39:
		owner_actor.seek_action_frame(75 if _buff_active else 40)
