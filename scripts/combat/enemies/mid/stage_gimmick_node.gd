extends Node2D
class_name StageGimmickNode
## Drives Stage 3-6 interactive world gimmicks/hazards at 25 Hz SourceClock ticks.
## Supports:
##  - flying_sword_7600 (root_14 flying greatsword prop)
##  - hazard_7616 (root_16 Boss 7657 ground zone: -2 HP on player hurt/air)
##  - hyunmoo_7913 (root_24 Boss 7960/8045 summon circle, tracks Hyunmoo X)
##  - hidden_door_8159 (root_29 7-HP destructible hidden entrance door)
##  - aura_8233 (root_31 Boss 8243 periodic knockdown aura)

signal gimmick_event(gimmick_id: String, payload: Dictionary)

@export var gimmick_id := ""
@export var total_frames := 10
@export var start_active := false
@export var hold_last_frame := true
@export var max_hp := 7

var active := false
var current_frame := 1
var hp := 7
var opened := false
var follow_target: Node2D
var _visual: Node2D


func _ready() -> void:
	hp = max_hp
	_visual = get_node_or_null("Visual")
	if start_active:
		trigger()
	else:
		_apply_frame(1)


func trigger(target: Node2D = null) -> void:
	if target != null:
		follow_target = target
	active = true
	current_frame = 2 if total_frames >= 2 else 1
	visible = true
	_apply_frame(current_frame)
	gimmick_event.emit(gimmick_id, {"action": "triggered", "frame": current_frame})


func reset_dormant() -> void:
	active = false
	current_frame = 1
	_apply_frame(1)


func hit_hidden_door(damage: int = 1) -> bool:
	if gimmick_id != "hidden_door_8159" or opened:
		return false
	hp = maxi(0, hp - damage)
	gimmick_event.emit(gimmick_id, {"action": "damaged", "hp": hp})
	if hp <= 0:
		opened = true
		active = true
		current_frame = 2
		_apply_frame(2)
		gimmick_event.emit(gimmick_id, {"action": "opened", "hidden_route": "hidden_sky_below"})
		return true
	return false


func step_tick(player: Node2D = null) -> Dictionary:
	var result: Dictionary = {}
	if gimmick_id == "hazard_7616":
		if current_frame == 1 and follow_target != null and is_instance_valid(follow_target):
			position.x = follow_target.position.x
		if active and current_frame < total_frames:
			current_frame += 1
			_apply_frame(current_frame)
		if current_frame >= total_frames and player != null and is_instance_valid(player):
			# Source DefineSprite_7616 F10: -2 HP on player hurt F2 or air F3
			if (player.state == "hit" and int(player.source_frame) == 2) or (player.state == "knockdown" and int(player.source_frame) == 3):
				result["direct_damage"] = 2.0
				result["reason"] = "hazard_7616_dot"
	elif gimmick_id == "hyunmoo_7913":
		if follow_target != null and is_instance_valid(follow_target):
			position.x = follow_target.position.x
		if active and current_frame < total_frames:
			current_frame += 1
			_apply_frame(current_frame)
	elif gimmick_id == "flying_sword_7600":
		if active and current_frame < total_frames:
			current_frame += 1
			_apply_frame(current_frame)
	elif gimmick_id == "aura_8233":
		if follow_target != null and is_instance_valid(follow_target):
			position = follow_target.position + Vector2(2.25, -62.3)
		if active:
			if current_frame < total_frames:
				current_frame += 1
				_apply_frame(current_frame)
				if current_frame in [2, 3, 4]:
					result["knockdown_radius"] = 120.0
			else:
				active = false
				current_frame = 1
				_apply_frame(1)
				visible = false
	return result


func _apply_frame(frame_num: int) -> void:
	if _visual != null and _visual.has_method("set_source_frame"):
		_visual.set_source_frame(clampi(frame_num, 1, maxi(1, total_frames)))
