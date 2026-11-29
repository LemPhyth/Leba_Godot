extends MidEnemyController
class_name Enemy7960Controller
## Stage 5 Boss: Farmer Garder (7960, inner 7948) in root_24.
## 1:1 AS2:
## - HP 900, speed 4.5, hurt_dmg 3, kd_dmg 5.
## - 6 cooldowns: cd1=270 (grab_throw F50), cd2=300, cd3=91 (melee1 F5),
##   cd4=365 (frenzy_slam F116), cd5=425 (cyclone_cut F234), cd6=2 (summon F303).
## - ion1/ion2 random timer every 30 ticks (random(8)):
##   0 -> evade F356 (retreat 4px/t); 5 & cd4 -> frenzy_slam; 6 & cd5 -> cyclone_cut; 7 & cd6 -> summon.
## - Super armor: F7..18, F116..174, F238..302.
## - Grab (잡기) F56..57 -> throw slam at F82 (-8 HP + shake Y + 7923/7926 SFX).
## - Summon at F316 wakes Hyunmoo (8045) + activates Hyunmoo circle (7913).
## - Chases player at speed 3 during cyclone_cut (F247..302) and melee2 (F336..355).
## - Combo shockwave at combo 10, 15, 20, 25, 30.

const RECT_GRAB := Rect2(-140.6, -75.89, 126.51, 87.95)
const SLAM_SHAKE_FRAMES := [24, 82, 119, 127, 135, 143, 156]


func _init() -> void:
	enemy_id = "enemy_7960"
	source_id = 7960
	var sa := PackedInt32Array()
	for f in range(7, 19):
		sa.append(f)
	for f in range(116, 175):
		sa.append(f)
	for f in range(238, 304):
		sa.append(f)
	super_armor_frames = sa
	combo_shockwave_thresholds = PackedInt32Array([10, 15, 20, 25, 30])
	evade_push_speed = 4.0


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	super._step_custom_tick(player, bounds, _source_tick)
	if player == null or not is_instance_valid(player) or actor.airborne:
		return
	var f := int(actor.source_frame)
	# Chase at speed 3 during cyclone_cut (F247+) and melee2 (F336+)
	if (actor.state == "cyclone_cut" and f >= 247) or (actor.state == "melee2" and f >= 336):
		var dx := 3.0 if player.position.x > actor.position.x else (-3.0 if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)
	# Grab check at F56..57
	if actor.state == "grab_throw" and f >= 56 and f <= 57 and _overlaps_box(RECT_GRAB, player, true):
		actor.seek_action_frame(61)
		player_status_triggered.emit(actor, "grabbed", {"duration_ticks": 22})
	# ion1/ion2 random AI
	ion_timer += 1
	if ion_timer >= 30:
		ion_timer = 0
		ion_value = _rng.randi_range(0, 7)
	if actor.state in ["idle", "move", "recover", "evade"]:
		if ion_value == 0:
			if actor.state != "evade":
				actor.set_action("evade")
		elif ion_value == 5 and is_cooldown_ready("cd4"):
			actor.set_action("frenzy_slam")
			set_cooldown("cd4", 365)
			speech_triggered.emit(actor, "克镇 农民狂乱锤击!!", 58)
		elif ion_value == 6 and is_cooldown_ready("cd5"):
			actor.set_action("cyclone_cut")
			set_cooldown("cd5", 425)
			speech_triggered.emit(actor, "克镇 农民回旋切割!!", 68)
		elif ion_value == 7 and is_cooldown_ready("cd6"):
			actor.set_action("summon")
			set_cooldown("cd6", 200)


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "summon" and frame == 316:
		# Source frame_316/DoAction.as: _root.적2.gotoAndPlay(2); _root.현무장판.gotoAndPlay(2);
		summon_triggered.emit(actor, "hyunmoo_8045", {"x": actor.position.x, "y": actor.position.y})
		hazard_triggered.emit(actor, "hyunmoo_7913", {"x": actor.position.x, "y": 353.35})
	elif state_name == "grab_throw" and frame == 82:
		# Source frame_82/DoAction.as: _root._y += 5; _root.hp -= 8;
		player_status_triggered.emit(actor, "direct_damage", {"damage": 8.0, "frame": 82, "reason": "garder_grab_throw"})
	if frame in SLAM_SHAKE_FRAMES:
		var amp := 5.0 if frame in [24, 82] else 3.0
		emit_shake(0.0, amp)
	elif (frame - 1) in SLAM_SHAKE_FRAMES:
		var amp := -5.0 if (frame - 1) in [24, 82] else -3.0
		emit_shake(0.0, amp)
	elif (frame - 2) in SLAM_SHAKE_FRAMES:
		emit_shake(0.0, 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if is_cooldown_ready("cd3") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee1")
		set_cooldown("cd3", 91)
		return true
	if _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee2")
		return true
	if is_cooldown_ready("cd1") and _overlaps_player("ranged_rect", player, false):
		actor.set_action("grab_throw")
		set_cooldown("cd1", 270)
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
