extends MidEnemyController
class_name Enemy8132Controller
## Stage 6 Sky Soldier (8132, inner 8130) in root_27 & root_29.
## 1:1 AS2:
## - HP 500, speed 3, hurt_dmg 3 (root_27) / 2 (root_29), kd_dmg 3.
## - Super armor: F5..17, F42..52.
## - Timers 8140/8141/8142 trigger evade (F108) at ticks 70/105/150.
## - High-speed lance dash (speed 17) during F53..60 (ranged_dash) and F73..85 (follow_thrust).
## - SFX: 8104.mp3 (walk F3), 8108.mp3 (melee F7 & follow_thrust F66).


func _init() -> void:
	enemy_id = "enemy_8132"
	source_id = 8132
	var sa := PackedInt32Array()
	for f in range(5, 18):
		sa.append(f)
	for f in range(42, 53):
		sa.append(f)
	super_armor_frames = sa
	evade_push_speed = 6.0


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	super._step_custom_tick(player, bounds, _source_tick)
	if player == null or not is_instance_valid(player) or actor.airborne:
		return
	var f := int(actor.source_frame)
	# Source enterFrame_55 + frame_60: dash speed 17 during 이동 frames (53..60, 73..85)
	if (actor.state == "ranged_dash" and f >= 53 and f <= 60) or (actor.state == "follow_thrust" and f >= 73 and f <= 85):
		var dx := 17.0 if player.position.x > actor.position.x else (-17.0 if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee")
		return true
	if _overlaps_player("ranged_rect", player, false):
		actor.set_action("ranged_dash")
		return true
	if _overlaps_player("move_rect", player, false):
		var spd := get_move_speed()
		var dx := spd if player.position.x > actor.position.x else (-spd if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)
		if actor.state != "move":
			actor.set_action("move")
		return true
	if actor.state == "move":
		actor.set_action("recover")
		return true
	return false
