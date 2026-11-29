extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9753: Young Gade / Sky Knight (年轻的加德 / 天空骑士) on Death Tower 10F root_82 (HP 5000).
## Original AS2 (DefineSprite_9740, 9753, 9733):
## - 6 cooldown skills, sky-grab (`grab` f50..115: grab hitbox f56..57 -> slam f82 -8 HP),
##   multi-stomp quake (`skill1` f116..174), charge (`skill2` f235..302), field summon (`skill3` f303..330),
##   heavy slam (`skill4` f357..403).
## - Defeating Floor 10 unlocks `awaken_1_2..awaken_4_2 = 1`.

const GRAB_SLAM_FRAME := 82
const GRAB_SLAM_DAMAGE := 8.0
var _grab_hit_serial := -1


func _on_bound() -> void:
	source_enemy_id = 9753
	boss_name = "年轻的加德"
	chase_speed = 4.5
	melee_range = 105.0
	ranged_range = 280.0
	cooldown_defs = {
		"cd1": 130,
		"cd2": 180,
		"cd3": 220,
		"cd4": 260,
		"cd5": 290,
		"cd6": 330,
	}
	super_armor_actions = ["attack", "grab", "skill1", "skill2", "skill3", "skill4"]
	_grab_hit_serial = -1


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if actor.state == "grab" and actor.source_frame == GRAB_SLAM_FRAME and _grab_hit_serial != actor.action_serial:
		_grab_hit_serial = actor.action_serial
		if is_instance_valid(player) and absf(player.position.x - actor.position.x) <= melee_range + 40.0:
			player.receive_damage(GRAB_SLAM_DAMAGE, true)
		_emit_boss_event("sky_grab_slam", {"damage": GRAB_SLAM_DAMAGE, "tick": tick})

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "frame": actor.source_frame}

	var dist := absf(player.position.x - actor.position.x)
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("grab")
		return {"action": "grab", "cooldown": "cd1"}
	if dist <= melee_range + 35.0 and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("skill1")
		return {"action": "skill1", "cooldown": "cd2"}
	if dist <= ranged_range and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		actor.set_action("skill2")
		return {"action": "skill2", "cooldown": "cd3"}
	if dist <= ranged_range and is_cooldown_ready("cd4"):
		start_cooldown("cd4")
		actor.set_action("skill3")
		return {"action": "skill3", "cooldown": "cd4"}
	if dist <= melee_range + 20.0 and is_cooldown_ready("cd5"):
		start_cooldown("cd5")
		actor.set_action("skill4")
		return {"action": "skill4", "cooldown": "cd5"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)


func _on_death_triggered() -> void:
	_emit_boss_event("tower_floor10_awaken_unlock", {"quests": ["awaken_1_2", "awaken_2_2", "awaken_3_2", "awaken_4_2"]})
	super._on_death_triggered()
