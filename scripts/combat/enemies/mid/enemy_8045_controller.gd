extends MidEnemyController
class_name Enemy8045Controller
## Stage 5 Boss Companion: Black Dog Hyunmoo (8045) in root_24.
## 1:1 AS2:
## - Starts dormant (F1) tracking Garder's X coordinate.
## - Summoned by Garder (7960) F316 -> enters active idle/move/pounce cycle.
## - Move speed 2; Pounce (F6..33, cd=316t, sound 7982 at F23, chase speed 10 F22..33,
##   knockback +-12 F22..33, attack hit F27..33).
## - If player touches Hyunmoo at F31..33 -> jumps to bite_pin (F34..138),
##   pinning player._x = hyunmoo._x from F35..126!

var summoned := false
var master_actor: Node2D
const RECT_BITE_CATCH := Rect2(-55.6, -89.05, 120.81, 113.06)


func _init() -> void:
	enemy_id = "enemy_8045"
	source_id = 8045
	evade_push_speed = 0.0


func wake_from_summon(master: Node2D) -> void:
	master_actor = master
	summoned = true
	if actor != null:
		# Source frame_24 PlaceObject2_8045_2972 enterFrame.as: F1 resets hp=150, hpm=150
		actor.hp = float(actor.definition.get("max_hp", 150.0))
		actor.visible = true
		if master != null and is_instance_valid(master):
			actor.position.x = master.position.x
		actor.set_action("idle")


func return_dormant() -> void:
	summoned = false
	if actor != null:
		actor.hp = float(actor.definition.get("max_hp", 150.0))
		actor.set_action("dormant")
		actor.visible = false


func step_tick(player: Node2D, bounds: Array, source_tick: int) -> void:
	# Source frame_24 PlaceObject2_8045_2972 enterFrame_12.as:
	# if(this.hp <= 0) { this.체력.gotoAndStop(2); this.gotoAndStop(1); _root.현무장판.gotoAndStop(1); }
	if actor != null and is_instance_valid(actor) and summoned and actor.hp <= 0.0:
		return_dormant()
		hazard_triggered.emit(actor, "hyunmoo_7913_reset", {})
		return
	super.step_tick(player, bounds, source_tick)


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	if actor == null:
		return
	if not summoned or actor.state == "dormant":
		if master_actor != null and is_instance_valid(master_actor):
			actor.position.x = master_actor.position.x
		return
	if player == null or not is_instance_valid(player):
		return
	var f := int(actor.source_frame)
	# Source frame_22..33: leap chase speed 10 toward player
	if actor.state == "pounce" and f >= 22 and f <= 33:
		var dx := 10.0 if player.position.x > actor.position.x else (-10.0 if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)
	# Source frame_31..33: catch player into bite_pin (F34)
	if actor.state == "pounce" and f >= 31 and f <= 33 and _overlaps_box(RECT_BITE_CATCH, player, false):
		actor.set_action("bite_pin")
		actor.position.x = player.position.x
		player_status_triggered.emit(actor, "pinned", {"duration_ticks": 92, "pin_x": actor.position.x})
		return
	# Source frame_35..126: pin player X to Hyunmoo X
	if actor.state == "bite_pin" and f >= 35 and f <= 126:
		player.position.x = actor.position.x
		player_status_triggered.emit(actor, "pinned_tick", {"pin_x": actor.position.x})


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if not summoned or actor.state == "dormant":
		return true
	if actor.state not in ["idle", "move"]:
		return false
	_face_player(player)
	if is_cooldown_ready("pounce") and _overlaps_player("proximity_rect", player, false):
		actor.set_action("pounce")
		set_cooldown("pounce", 316)
		return true
	if _overlaps_player("move_rect", player, false):
		var spd := get_move_speed()
		var dx := spd if player.position.x > actor.position.x else (-spd if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)
		if actor.state != "move":
			actor.set_action("move")
		return true
	if actor.state == "move":
		actor.set_action("idle")
		return true
	return false
