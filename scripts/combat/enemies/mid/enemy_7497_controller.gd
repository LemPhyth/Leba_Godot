extends MidEnemyController
class_name Enemy7497Controller
## Stage 3 Swordsman (7497) controller.
## - root_12: 3x HP 380, speed 3, timers 7572/7573/7574 trigger evade (F66) at 50/90/120.
## - root_14: 2x HP 450, crazy speed 9! Enemy 2 (spawn_index == 1) plays attachSound("10")
##   [7_10.mp3] at F10 and attachSound("40") [8_40.mp3] at F40.

const SFX_CRAZY_10: AudioStream = preload("res://assets/audio/stages_mid/7_10.mp3")
const SFX_CRAZY_40: AudioStream = preload("res://assets/audio/stages_mid/8_40.mp3")


func _init() -> void:
	enemy_id = "enemy_7497"
	source_id = 7497
	evade_push_speed = 6.0


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	# Source: frame_14/PlaceObject3_7497_355/enterFrame_2.as
	var crazy_sfx := bool(stage_config.get("crazy_swordsman_sfx", false)) and spawn_index == 1
	if not crazy_sfx:
		return
	if state_name == "attack" and frame == 10:
		sfx_requested.emit(actor, SFX_CRAZY_10, "enemy7497_crazy_10", 0.0)
	elif state_name == "ranged" and frame == 40:
		sfx_requested.emit(actor, SFX_CRAZY_40, "enemy7497_crazy_40", 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if _overlaps_player("proximity_rect", player, false):
		actor.set_action("attack")
		return true
	if _overlaps_player("ranged_rect", player, false):
		actor.set_action("ranged")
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
