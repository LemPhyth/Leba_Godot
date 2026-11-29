extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 10008: Magic Sword Hyperion (魔剑 亥伯龙神) on Crashed Ship root_96 (HP 5500).
## Original AS2 (DefineSprite_9999, 10008, 10001, 9998, 9989):
## - `counter_aura` (f161..213): activates `마검시간` (`rea = 1`) for 100 ticks at f213!
##   While `rea == 1`, if hit by a launcher/super-armor-breaking attack, reflects `-1000 HP` onto player!
## - `skill2` (f75..96) & `skill3` (f97..149): darkens the map (`암전`), unleashes Hyperion dark waves (`fx_9989_hyperion_wave`).
## - Tombstone rain / 44-combo counter spawns dark waves/tombstones.
## - Death (9998): sets `ending_type = 2`, advances to True Ending `root_97`.

const COUNTER_REFLECT_DURATION_TICKS := 100
const COUNTER_REFLECT_DAMAGE := 1000.0
const HYPERION_WAVE_SCENE_PATH := "res://scenes/effects/tower_hidden/fx_9989_hyperion_wave.tscn"

var rea_active := false
var rea_ticks_remaining := 0
var map_darkened := false
var _counter_triggered_serial := -1
var _wave_serial := -1


func _on_bound() -> void:
	source_enemy_id = 10008
	boss_name = "魔剑 亥伯龙神"
	chase_speed = 5.5
	melee_range = 115.0
	ranged_range = 340.0
	drop_flag = "w_crt2_5"
	combo_break_thresholds = PackedInt32Array([15, 20, 25, 30, 44])
	cooldown_defs = {
		"cd1": 120,
		"cd2": 180,
		"cd3": 240,
		"cd_counter": 360,
	}
	super_armor_actions = ["attack", "skill1", "skill2", "skill3", "counter_aura"]
	rea_active = false
	rea_ticks_remaining = 0
	map_darkened = false
	_counter_triggered_serial = -1
	_wave_serial = -1


func activate_counter_reflect() -> void:
	rea_active = true
	rea_ticks_remaining = COUNTER_REFLECT_DURATION_TICKS
	_emit_boss_event("counter_reflect_start", {"rea": 1, "duration_ticks": COUNTER_REFLECT_DURATION_TICKS})


func _on_after_hit(_damage: float, is_launcher: bool, super_armor: bool, attacker: Node2D) -> Dictionary:
	# Original AS2: while _root.rea == 1, launching / super-armor-hitting Hyperion reflects -1000 HP!
	if rea_active and (is_launcher or super_armor):
		if is_instance_valid(attacker):
			attacker.receive_damage(COUNTER_REFLECT_DAMAGE, true)
		_emit_boss_event("counter_reflect_hit", {"reflected_damage": COUNTER_REFLECT_DAMAGE, "rea": 1})
		return {"reflected": COUNTER_REFLECT_DAMAGE, "rea_triggered": true}
	return {}


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if rea_active:
		rea_ticks_remaining -= 1
		if rea_ticks_remaining <= 0:
			rea_active = false
			rea_ticks_remaining = 0
			_emit_boss_event("counter_reflect_end", {"rea": 0, "tick": tick})

	if actor.state == "counter_aura":
		if actor.source_frame == 162 and not map_darkened:
			map_darkened = true
			_emit_boss_event("map_darken", {"active": true, "tick": tick})
		if actor.source_frame >= 213 and _counter_triggered_serial != actor.action_serial:
			_counter_triggered_serial = actor.action_serial
			activate_counter_reflect()
	elif actor.state in ["skill2", "skill3"]:
		if actor.source_frame in [76, 98]:
			map_darkened = true
			_emit_boss_event("map_darken", {"active": true, "tick": tick})
		if actor.source_frame in [86, 117] and _wave_serial != actor.action_serial:
			_wave_serial = actor.action_serial
			_request_effect(HYPERION_WAVE_SCENE_PATH, actor.position + Vector2(actor.facing * 60.0, -36.0), actor.facing, {"damage": 25.0})
	elif map_darkened and actor.state == "idle":
		map_darkened = false
		_emit_boss_event("map_darken", {"active": false, "tick": tick})

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "rea": 1 if rea_active else 0, "map_darkened": map_darkened}

	var dist := absf(player.position.x - actor.position.x)
	if is_cooldown_ready("cd_counter") and not rea_active:
		start_cooldown("cd_counter")
		actor.set_action("counter_aura")
		return {"action": "counter_aura", "cooldown": "cd_counter"}
	if dist <= ranged_range and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		actor.set_action("skill3")
		return {"action": "skill3", "cooldown": "cd3"}
	if dist <= ranged_range and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("skill2")
		return {"action": "skill2", "cooldown": "cd2"}
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("skill1")
		return {"action": "skill1", "cooldown": "cd1"}
	if dist <= melee_range:
		actor.set_action("attack")
		return {"action": "attack"}
	return super._decide_and_step(player, tick, context)


func _on_combo_threshold(combo_value: int, player: Node2D, tick: int) -> void:
	super._on_combo_threshold(combo_value, player, tick)
	var px := player.position.x if is_instance_valid(player) else actor.position.x
	_request_effect(HYPERION_WAVE_SCENE_PATH, Vector2(px, actor.ground_y - 30.0), actor.facing, {"combo_trigger": combo_value, "damage": 22.0})


func _on_death_triggered() -> void:
	rea_active = false
	map_darkened = false
	_emit_boss_event("true_ending_unlocked", {"ending_type": 2, "met_magic_sword": 1})
	super._on_death_triggered()
