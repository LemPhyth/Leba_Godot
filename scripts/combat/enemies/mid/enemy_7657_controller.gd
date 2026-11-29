extends MidEnemyController
class_name Enemy7657Controller
## Stage 3 Boss: Achilles (7657, inner 7646) in root_16.
## 1:1 AS2:
## - HP 600, speed 5, hurt_dmg 4, kd_dmg 5, scale 1.198x.
## - 5 cooldowns: cd1=180 (slash_grab F48), cd2=267 (ranged F75), cd3=600 (burst F96),
##   cd4=550 (hazard_cast F136 -> triggers 장판1 7616 at F143!), cd5=120 (combo F5).
## - ion1/ion2 random timer every 30 ticks (random(8)):
##   ion2 == 0 -> evade F159 (retreat speed 6); ion2 == 5 & cd4 ready -> hazard_cast F136.
## - Screen shakes: Y at F86..88; X at F97..102.


func _init() -> void:
	enemy_id = "enemy_7657"
	source_id = 7657
	evade_push_speed = 6.0


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	if player == null or not is_instance_valid(player) or actor.airborne:
		return
	# Source: frame_16/PlaceObject3_7657_467/enterFrame_6.as (ion1/ion2)
	ion_timer += 1
	if ion_timer >= 30:
		ion_timer = 0
		ion_value = _rng.randi_range(0, 7)
	if actor.state in ["idle", "move", "recover", "evade"]:
		if ion_value == 0:
			if actor.state != "evade":
				actor.set_action("evade")
			var dir := -1.0 if player.position.x > actor.position.x else 1.0
			_shift_x(dir * evade_push_speed, bounds)
		elif ion_value == 5 and is_cooldown_ready("cd4"):
			actor.set_action("hazard_cast")
			set_cooldown("cd4", 550)


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "hazard_cast" and frame == 143:
		# Source enterFrame_12: _root.장판1.gotoAndPlay(2); this.말풍선.gotoAndPlay(76);
		hazard_triggered.emit(actor, "hazard_7616", {"x": actor.position.x, "y": 344.45})
		speech_triggered.emit(actor, "那把剑相当有可疑", 65)
	elif state_name == "ranged":
		if frame == 86:
			emit_shake(0.0, 5.0)
		elif frame == 87:
			emit_shake(0.0, -5.0)
		elif frame == 88:
			emit_shake(0.0, 0.0)
	elif state_name == "burst":
		if frame == 97 or frame == 100:
			emit_shake(5.0, 0.0)
		elif frame == 98 or frame == 101:
			emit_shake(-5.0, 0.0)
		elif frame == 99 or frame == 102:
			emit_shake(0.0, 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	# Source trigger priority: cd1(48), cd2(75), cd3(96), cd5(5)
	if is_cooldown_ready("cd1") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("slash_grab")
		set_cooldown("cd1", 180)
		return true
	if is_cooldown_ready("cd2") and _overlaps_player("ranged_rect", player, false):
		actor.set_action("ranged")
		set_cooldown("cd2", 267)
		return true
	if is_cooldown_ready("cd3") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("burst")
		set_cooldown("cd3", 600)
		return true
	if is_cooldown_ready("cd5") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("combo")
		set_cooldown("cd5", 120)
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
