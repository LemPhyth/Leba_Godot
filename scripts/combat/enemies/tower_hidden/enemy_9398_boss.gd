extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9398: Sky Castle Underground Boss (天空下方 Boss) on root_68 (HP 2800) & Tower 18F root_90 (HP 5600/5200).
## Original AS2 (DefineSprite_9392, 9398, 9391):
## - Melee attack (f20..43), CD1=200 skill1 (f64..118), ion2==5 roar/quake special (f119..166),
##   CD2=255 ranged (f167..220), CD3=270 dont_move gimmick (f221..330).
## - Gimmick: during dont_move frames 265..330 ("不要按任何键!"), ANY player key press triggers
##   instant-kill punish (f331..345, _root.hp -= 100000)!
## - Death (9391 f3): sets true_ending_stage = 1 (_root.진엔딩 = 1), drops b_6 (패팔).

const DONT_MOVE_START_FRAME := 265
const DONT_MOVE_END_FRAME := 330
const PUNISH_INSTANT_KILL_DAMAGE := 100000.0

var dont_move_window_active := false
var punish_triggered := false


func _on_bound() -> void:
	source_enemy_id = 9398
	boss_name = "天空下方守卫"
	chase_speed = 3.0
	melee_range = 105.0
	ranged_range = 310.0
	drop_flag = "b_6"
	cooldown_defs = {
		"cd1": 200,
		"cd2": 255,
		"cd3": 270,
	}
	super_armor_actions = ["attack", "skill1", "special", "dont_move", "punish"]
	dont_move_window_active = false
	punish_triggered = false


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	# Check "Don't press any key!" gimmick (DefineSprite_9392 f265..330)
	if actor.state == "dont_move":
		dont_move_window_active = actor.source_frame >= DONT_MOVE_START_FRAME and actor.source_frame <= DONT_MOVE_END_FRAME
		if dont_move_window_active and not punish_triggered:
			var any_key := bool(context.get("any_key_pressed", false))
			if any_key:
				punish_triggered = true
				dont_move_window_active = false
				if actor.definition.actions.has("punish"):
					actor.set_action("punish")
				if is_instance_valid(player):
					player.receive_damage(PUNISH_INSTANT_KILL_DAMAGE, true)
				_emit_boss_event("dont_move_punish", {"damage": PUNISH_INSTANT_KILL_DAMAGE, "tick": tick})
				return {"action": "punish", "damage": PUNISH_INSTANT_KILL_DAMAGE}
		return {"action": "dont_move", "window_active": dont_move_window_active, "frame": actor.source_frame}
	else:
		dont_move_window_active = false

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "frame": actor.source_frame}

	var dist := absf(player.position.x - actor.position.x)
	if ion2 == 5:
		actor.set_action("special")
		_emit_boss_event("speech_bubble", {"text": "大地颤抖吧！", "tick": tick})
		return {"action": "special"}
	if dist <= ranged_range and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		punish_triggered = false
		actor.set_action("dont_move")
		_emit_boss_event("speech_bubble", {"text": "不要按任何键！", "tick": tick})
		return {"action": "dont_move", "cooldown": "cd3"}
	if dist <= ranged_range and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("ranged")
		return {"action": "ranged", "cooldown": "cd2"}
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("skill1")
		return {"action": "skill1", "cooldown": "cd1"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)


func _on_death_triggered() -> void:
	_emit_boss_event("true_ending_progress", {"true_ending_stage": 1, "slash_upgrade": 1})
	super._on_death_triggered()
