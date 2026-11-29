extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9838: Ted Ray (泰德 雷) on Death Tower 20F root_92 (HP 8000).
## Original AS2 (DefineSprite_9830, 9838, 9783, 1381, 9843, 9529):
## - Full Launcher-style arsenal:
##   - `steyr`     (f51..91)   -> spawns Steyr AMR (fx_9529_steyr)
##   - `quantum`   (f92..108)  -> spawns Quantum Bomb (fx_1381_quantum) at f103
##   - `gatling`   (f109..146) -> Gatling / Flamethrower barrage
##   - `laser`     (f147..191) -> Charged Laser barrage
##   - `neil`      (f192..197) -> spawns Ray Neil sniper (fx_9843_neil, 3 sniper shots) at f193
##   - `satellite` (f198..279) -> unlocked below 5000 HP (Satellite Beam awakening!)

const SATELLITE_HP_THRESHOLD := 5000.0
const QUANTUM_SCENE_PATH := "res://scenes/effects/tower_hidden/fx_1381_quantum.tscn"
const NEIL_SCENE_PATH := "res://scenes/effects/tower_hidden/fx_9843_neil.tscn"
const STEYR_SCENE_PATH := "res://scenes/effects/tower_hidden/fx_9529_steyr.tscn"

var satellite_unlocked := false
var neil_shots_remaining := 0
var _spawned_serials: Dictionary = {}


func _on_bound() -> void:
	source_enemy_id = 9838
	boss_name = "泰德 雷"
	chase_speed = 3.5
	melee_range = 100.0
	ranged_range = 420.0
	cooldown_defs = {
		"cd_steyr": 140,
		"cd_quantum": 220,
		"cd_gatling": 160,
		"cd_laser": 240,
		"cd_neil": 320,
		"cd_satellite": 400,
	}
	super_armor_actions = ["steyr", "quantum", "gatling", "laser", "neil", "satellite"]
	satellite_unlocked = false
	neil_shots_remaining = 0
	_spawned_serials.clear()


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if not satellite_unlocked and actor.hp > 0.0 and actor.hp < SATELLITE_HP_THRESHOLD:
		satellite_unlocked = true
		_emit_boss_event("satellite_phase_unlocked", {"hp": actor.hp, "threshold": SATELLITE_HP_THRESHOLD, "tick": tick})

	# Exact SWF frame triggers for helper effects (1381 Quantum, 9843 Ray Neil, 9529 Steyr)
	var target_x: float = player.position.x if is_instance_valid(player) else (actor.position.x + float(actor.facing) * 120.0)
	if actor.state == "quantum" and actor.source_frame >= 103 and _once("quantum"):
		_request_effect(QUANTUM_SCENE_PATH, Vector2(target_x, actor.ground_y), actor.facing, {"damage": 24.0, "variant": _rng.randi_range(0, 1)})
	elif actor.state == "neil" and actor.source_frame >= 193 and _once("neil"):
		neil_shots_remaining = 3
		_request_effect(NEIL_SCENE_PATH, Vector2(target_x, actor.ground_y - 40.0), actor.facing, {"damage": 20.0, "shots": 3})
	elif actor.state == "steyr" and actor.source_frame >= 60 and _once("steyr"):
		_request_effect(STEYR_SCENE_PATH, actor.position + Vector2(actor.facing * 45.0, -45.0), actor.facing, {"damage": 18.0})
	elif actor.state == "satellite" and actor.source_frame == 247 and _once("satellite"):
		_emit_boss_event("satellite_beam_impact", {"target_x": target_x, "damage": 35.0, "tick": tick})

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "frame": actor.source_frame, "satellite_unlocked": satellite_unlocked}

	var dist := absf(player.position.x - actor.position.x)
	if satellite_unlocked and is_cooldown_ready("cd_satellite"):
		start_cooldown("cd_satellite")
		actor.set_action("satellite")
		return {"action": "satellite", "cooldown": "cd_satellite"}
	if dist <= ranged_range and is_cooldown_ready("cd_neil"):
		start_cooldown("cd_neil")
		actor.set_action("neil")
		return {"action": "neil", "cooldown": "cd_neil"}
	if dist <= ranged_range and is_cooldown_ready("cd_quantum"):
		start_cooldown("cd_quantum")
		actor.set_action("quantum")
		return {"action": "quantum", "cooldown": "cd_quantum"}
	if dist <= ranged_range and is_cooldown_ready("cd_laser"):
		start_cooldown("cd_laser")
		actor.set_action("laser")
		return {"action": "laser", "cooldown": "cd_laser"}
	if dist <= ranged_range * 0.75 and is_cooldown_ready("cd_gatling"):
		start_cooldown("cd_gatling")
		actor.set_action("gatling")
		return {"action": "gatling", "cooldown": "cd_gatling"}
	if dist <= ranged_range and is_cooldown_ready("cd_steyr"):
		start_cooldown("cd_steyr")
		actor.set_action("steyr")
		return {"action": "steyr", "cooldown": "cd_steyr"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)


func _once(tag: String) -> bool:
	var key := "%s_%d" % [tag, actor.action_serial]
	if _spawned_serials.has(key):
		return false
	_spawned_serials[key] = true
	return true
