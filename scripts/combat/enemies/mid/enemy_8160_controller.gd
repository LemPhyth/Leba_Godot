extends Enemy8132Controller
class_name Enemy8160Controller
## Stage 6 Elite Sky Soldier ("적5", 8160, shared inner 8130) in root_29.
## 1:1 AS2 differences from 8132:
## - HP 800, move speed 1.8, scale (1.1941, 1.1681).
## - Melee trigger jumps directly to ranged_dash (F41)!
## - Timer 8161 (115t) triggers melee (F5) at tick 115!
## - Uses assigned Stage 6/7 heavy lance cue 8309.mp3 on elite strike.
## - Drops: 알피 (w_crt1_3), 울티 (w_crt3_5), 창공 (b_5).

const SFX_ELITE_STRIKE: AudioStream = preload("res://assets/audio/stages_mid/8309.mp3")


func _init() -> void:
	super._init()
	enemy_id = "enemy_8160"
	source_id = 8160


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "follow_thrust" and frame == 66:
		sfx_requested.emit(actor, SFX_ELITE_STRIKE, "enemy8160_elite_strike", 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	# Source root_29/PlaceObject3_8160_43/enterFrame_8: 근거리 -> gotoAndPlay(41)
	if _overlaps_player("proximity_rect", player, false):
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
