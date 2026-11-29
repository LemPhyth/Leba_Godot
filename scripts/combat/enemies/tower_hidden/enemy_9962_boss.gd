extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9962: Fred (弗雷德) on Control Room root_94 (HP 2900).
## Original AS2 (DefineSprite_9955, 9962, 9927):
## - 8 cooldown skills (sword combos, shockwave slams, aerial slashes, burst finishers).
## - Death (DefineSprite_9927 f3): sets true_ending_stage = 2 (_root.진엔딩 = 2), drops r_6 (패반).


func _on_bound() -> void:
	source_enemy_id = 9962
	boss_name = "弗雷德"
	chase_speed = 6.0
	melee_range = 105.0
	ranged_range = 290.0
	drop_flag = "r_6"
	cooldown_defs = {
		"cd1": 110,
		"cd2": 150,
		"cd3": 195,
		"cd4": 230,
		"cd5": 260,
		"cd6": 290,
		"cd7": 330,
		"cd8": 370,
	}
	super_armor_actions = ["skill2", "skill3", "skill5", "skill6", "skill7", "skill8"]


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "frame": actor.source_frame}

	var dist := absf(player.position.x - actor.position.x)
	if dist <= ranged_range and is_cooldown_ready("cd8"):
		start_cooldown("cd8")
		actor.set_action("skill8")
		return {"action": "skill8", "cooldown": "cd8"}
	if dist <= ranged_range and is_cooldown_ready("cd7"):
		start_cooldown("cd7")
		actor.set_action("skill7")
		return {"action": "skill7", "cooldown": "cd7"}
	if dist <= ranged_range and is_cooldown_ready("cd6"):
		start_cooldown("cd6")
		actor.set_action("skill6")
		return {"action": "skill6", "cooldown": "cd6"}
	if dist <= ranged_range and is_cooldown_ready("cd5"):
		start_cooldown("cd5")
		actor.set_action("skill5")
		return {"action": "skill5", "cooldown": "cd5"}
	if dist <= melee_range + 30.0 and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		actor.set_action("skill3")
		return {"action": "skill3", "cooldown": "cd3"}
	if dist <= melee_range and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("skill2")
		return {"action": "skill2", "cooldown": "cd2"}
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("skill1")
		return {"action": "skill1", "cooldown": "cd1"}
	if dist <= melee_range and is_cooldown_ready("cd4"):
		start_cooldown("cd4")
		actor.set_action("skill4")
		return {"action": "skill4", "cooldown": "cd4"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)


func _on_death_triggered() -> void:
	_emit_boss_event("true_ending_progress", {"true_ending_stage": 2})
	super._on_death_triggered()
