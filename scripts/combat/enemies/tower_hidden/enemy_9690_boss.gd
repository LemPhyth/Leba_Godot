extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9690: Duran (杜兰) on Death Tower 5F root_77 (HP 3800) & 19F root_91 (HP 4800).
## Original AS2 (DefineSprite_9684, 9690, 9668):
## - High mobility (chase 7.0, dash 12.0), 7 cooldown skills (cd1..cd7).
## - Enrages below 1500 HP unlocking `skill6` (f193..222) and increased aggression.

const ENRAGE_HP_THRESHOLD := 1500.0
var enraged := false


func _on_bound() -> void:
	source_enemy_id = 9690
	boss_name = "杜兰"
	chase_speed = 7.0
	melee_range = 100.0
	ranged_range = 250.0
	cooldown_defs = {
		"cd1": 110,
		"cd2": 145,
		"cd3": 190,
		"cd4": 225,
		"cd5": 260,
		"cd6": 260,
		"cd7": 110,
	}
	super_armor_actions = ["skill2", "skill3", "skill5", "skill6"]
	enraged = false


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if not enraged and actor.hp > 0.0 and actor.hp < ENRAGE_HP_THRESHOLD:
		enraged = true
		chase_speed = 12.0
		_emit_boss_event("enrage", {"hp": actor.hp, "threshold": ENRAGE_HP_THRESHOLD, "tick": tick})

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "enraged": enraged}

	var dist := absf(player.position.x - actor.position.x)
	if enraged and dist <= ranged_range and is_cooldown_ready("cd6"):
		start_cooldown("cd6")
		actor.set_action("skill6")
		return {"action": "skill6", "enraged": true}
	if dist <= ranged_range and is_cooldown_ready("cd5"):
		start_cooldown("cd5")
		actor.set_action("skill5")
		return {"action": "skill5"}
	if dist <= ranged_range and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		actor.set_action("skill3")
		return {"action": "skill3"}
	if dist <= melee_range and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("skill2")
		return {"action": "skill2"}
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("skill1")
		return {"action": "skill1"}
	if dist <= melee_range and is_cooldown_ready("cd4"):
		start_cooldown("cd4")
		actor.set_action("skill4")
		return {"action": "skill4"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)
