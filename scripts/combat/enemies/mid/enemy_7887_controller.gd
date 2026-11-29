extends MidEnemyController
class_name Enemy7887Controller
## Stage 5 Exorcist Mob ("女朋友有男", 7887, inner 7877) in root_22.
## 1:1 AS2:
## - 3x HP 550, speed 3, hurt_dmg 1, kd_dmg 2.
## - Cooldown1=109t -> melee (F5..50, super armor F8..19, kd F21..23, hit F25..27 + shake Y).
## - Cooldown2=183t -> ranged (F59..110, hit F83..87).


func _init() -> void:
	enemy_id = "enemy_7887"
	source_id = 7887
	super_armor_frames = PackedInt32Array(range(8, 20))
	evade_push_speed = 0.0


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "melee":
		if frame == 25:
			emit_shake(0.0, 5.0)
		elif frame == 26:
			emit_shake(0.0, -5.0)
		elif frame == 27:
			emit_shake(0.0, 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if is_cooldown_ready("cd1") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee")
		set_cooldown("cd1", 109)
		return true
	if is_cooldown_ready("cd2") and _overlaps_player("ranged_rect", player, false):
		actor.set_action("ranged")
		set_cooldown("cd2", 183)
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
