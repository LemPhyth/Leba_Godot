extends MidEnemyController
class_name Enemy7782Controller
## Stage 4 Boss: Kid King Terica (7782, inner 7772) in root_19.
## 1:1 AS2:
## - HP 700, speed 4.5, hurt_dmg 5, kd_dmg 4.
## - Timer 7786 (240t) triggers net_pull (F90) at tick 220.
## - Super armor F5..13.
## - Grab box (잡기) F42..44 -> transitions to grab_slam (F50).
## - Net (천라) F95..102 -> binds player; Pull (끌어) F103..109 -> pulls player +-40px/tick.
## - Mount catch (마운트) F136..140 -> transitions to mount_pummel (F142).
## - mount_pummel deals -3 HP + screen shake at F158, 164, 170, 176, 182, 188, 194, 206.
## - Combo shockwave at combo 15, 20, 25, 30.

const RECT_GRAB := Rect2(-92.21, -57.15, 89.73, 48.51)
const RECT_NET := Rect2(-288.0, -113.72, 319.43, 121.64)
const RECT_MOUNT := Rect2(-27.97, -64.0, 50.64, 60.0)
const PUMMEL_FRAMES := [158, 164, 170, 176, 182, 188, 194, 206]


func _init() -> void:
	enemy_id = "enemy_7782"
	source_id = 7782
	super_armor_frames = PackedInt32Array(range(5, 14))
	combo_shockwave_thresholds = PackedInt32Array([15, 20, 25, 30])
	evade_push_speed = 6.0


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	super._step_custom_tick(player, bounds, _source_tick)
	if player == null or not is_instance_valid(player) or actor.airborne:
		return
	var f := int(actor.source_frame)
	# Source enterFrame_10: face player at F1, F30, F136
	if (actor.state == "melee" and f == 30) or (actor.state == "net_pull" and f == 136):
		_face_player(player)
	# Source enterFrame_61: 잡기 F42..44 -> F50
	if actor.state == "melee" and f >= 42 and f <= 44 and _overlaps_box(RECT_GRAB, player, true):
		actor.set_action("grab_slam")
		player_status_triggered.emit(actor, "grabbed", {"duration_ticks": 30})
		return
	# Source enterFrame_62: 천라 F95..102 -> net bind
	if actor.state == "net_pull" and f >= 95 and f <= 102 and _overlaps_box(RECT_NET, player, true):
		player_status_triggered.emit(actor, "netted", {"duration_ticks": 16})
	# Source enterFrame_64: 끌어 F103..109 -> pull +-40px toward Terica
	if actor.state == "net_pull" and f >= 103 and f <= 109 and _overlaps_box(RECT_NET, player, true):
		if player.position.x > actor.position.x:
			_shift_player_x(player, -40.0, bounds)
		elif player.position.x < actor.position.x:
			_shift_player_x(player, 40.0, bounds)
	# Source enterFrame_63: 마운트 F136..140 -> F142 mount_pummel
	if actor.state == "net_pull" and f >= 136 and f <= 140 and _overlaps_box(RECT_MOUNT, player, true):
		actor.set_action("mount_pummel")
		speech_triggered.emit(actor, "伏虎霸王拳!", 50)
		player_status_triggered.emit(actor, "mounted", {"duration_ticks": 76})


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "net_pull":
		if frame == 90:
			speech_triggered.emit(actor, "过来吧", 30)
		elif frame in [124, 128]:
			emit_shake(0.0, 3.0)
		elif frame in [125, 129]:
			emit_shake(0.0, -3.0)
		elif frame in [126, 130]:
			emit_shake(0.0, 0.0)
	elif state_name == "grab_slam":
		if frame == 66:
			emit_shake(0.0, 5.0)
		elif frame == 67:
			emit_shake(0.0, -5.0)
		elif frame == 68:
			emit_shake(0.0, 0.0)
	elif state_name == "mount_pummel":
		if frame in PUMMEL_FRAMES:
			var amp := 3.0 if frame in [158, 206] else 1.5
			emit_shake(0.0, amp)
			player_status_triggered.emit(actor, "direct_damage", {"damage": 3.0, "frame": frame, "reason": "terica_mount_pummel"})
		elif (frame - 1) in PUMMEL_FRAMES:
			var amp := -3.0 if (frame - 1) in [158, 206] else -1.5
			emit_shake(0.0, amp)
		elif (frame - 2) in PUMMEL_FRAMES:
			emit_shake(0.0, 0.0)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee")
		return true
	if _overlaps_player("ranged_rect", player, true):
		actor.set_action("net_pull")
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
