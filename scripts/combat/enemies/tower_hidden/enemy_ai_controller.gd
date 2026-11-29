extends Node
## Base 25 Hz AI controller for Tower & Hidden Stage exclusive enemies/bosses.
## Attached as the `Controller` child node on `scenes/actors/enemy_<id>.tscn`.
## Restores original Flash SWF ion1/ion2 30-tick decision loop, per-skill cooldowns,
## super-armor hit handling, anti-combo counter triggers, screen shake, and audio cues.

signal boss_event(kind: String, payload: Dictionary)
signal effect_requested(effect_scene_path: String, world_pos: Vector2, facing: int, payload: Dictionary)

@export var source_enemy_id := 0
@export var boss_name := ""
@export var chase_speed := 3.0
@export var melee_range := 95.0
@export var ranged_range := 260.0
@export var super_armor_damage := 20.0
@export var player_hurt_damage := 3.0
@export var player_knockdown_damage := 15.0
@export var combo_break_thresholds := PackedInt32Array([15, 20, 25, 30])
@export var drop_flag := ""

var actor: Node2D
var battle: Node2D
var cooldown_defs: Dictionary = {}
var cooldown_remaining: Dictionary = {}
var super_armor_actions: Array[String] = []
var ion1 := 0
var ion2 := 0
var _last_combo_triggered := 0
var _death_notified := false
var _rng := RandomNumberGenerator.new()
var events_log: Array[Dictionary] = []


func _init() -> void:
	_rng.seed = 930701


func bind(owner_actor: Node2D, owner_battle: Node2D = null) -> void:
	actor = owner_actor
	battle = owner_battle
	cooldown_remaining.clear()
	for slot: String in cooldown_defs:
		cooldown_remaining[slot] = 0
	ion1 = 0
	ion2 = 0
	_last_combo_triggered = 0
	_death_notified = false
	_on_bound()


func _on_bound() -> void:
	pass


func set_deterministic_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func is_cooldown_ready(slot: String) -> bool:
	return int(cooldown_remaining.get(slot, 0)) <= 0


func start_cooldown(slot: String) -> void:
	cooldown_remaining[slot] = int(cooldown_defs.get(slot, 120))


func tick_cooldowns() -> void:
	for slot: String in cooldown_remaining.keys():
		var rem := int(cooldown_remaining[slot])
		if rem > 0:
			cooldown_remaining[slot] = rem - 1


func has_super_armor() -> bool:
	if not is_instance_valid(actor):
		return false
	return actor.state in super_armor_actions


## Handles an incoming attack hit on this enemy, respecting SWF super-armor rules.
func on_hit_received(damage: float, is_launcher := false, attacker: Node2D = null) -> Dictionary:
	if not is_instance_valid(actor) or actor.hp <= 0.0:
		return {"applied": false, "damage": 0.0, "super_armor": false}
	var sa := has_super_armor()
	var final_damage := super_armor_damage if (sa and super_armor_damage > 0.0 and damage <= 0.0) else damage
	var reaction := not sa
	actor.receive_damage(final_damage, reaction)
	var res := {"applied": true, "damage": final_damage, "super_armor": sa, "reflected": 0.0}
	var hook := _on_after_hit(final_damage, is_launcher, sa, attacker)
	res.merge(hook, true)
	if actor.hp <= 0.0:
		_trigger_death_once()
	return res


func _on_after_hit(_damage: float, _is_launcher: bool, _super_armor: bool, _attacker: Node2D) -> Dictionary:
	return {}


## Step one 25 Hz source tick. Called by encounter driver or unit tests.
func step_tick(owner_battle: Node2D, player: Node2D, tick: int, context: Dictionary = {}) -> Dictionary:
	if owner_battle != null:
		battle = owner_battle
	if not is_instance_valid(actor):
		return {"action": "none"}
	if actor.hp <= 0.0:
		_trigger_death_once()
		return _step_dead_tick(player, tick, context)
	if actor.frozen:
		return {"action": "frozen"}
	tick_cooldowns()
	if not actor.airborne:
		ion1 += 1
		if ion1 >= 30:
			ion1 = 0
			ion2 = _rng.randi_range(0, 7)
	# Combo break counter check (15/20/25/30 combo shockwave / lightning)
	var cur_combo := int(context.get("combo", battle.combo if is_instance_valid(battle) else 0))
	if cur_combo > 0 and cur_combo != _last_combo_triggered and cur_combo in combo_break_thresholds:
		_last_combo_triggered = cur_combo
		_on_combo_threshold(cur_combo, player, tick)
	elif cur_combo == 0:
		_last_combo_triggered = 0
	# Update facing when idle/moving
	if is_instance_valid(player) and actor.state in ["idle", "move"]:
		actor.set_facing(1 if player.position.x >= actor.position.x else -1)
	var decision := _decide_and_step(player, tick, context)
	# Keep enemy inside stage bounds [0..550]
	var min_x := 10.0
	var max_x := 540.0
	if is_instance_valid(battle) and battle.stage.has("bounds"):
		min_x = float(battle.stage.bounds[0]) + 10.0
		max_x = float(battle.stage.bounds[1]) - 10.0
	actor.position.x = clampf(actor.position.x, min_x, max_x)
	return decision


func _decide_and_step(player: Node2D, _tick: int, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(player):
		return {"action": actor.state}
	if actor.state in ["idle", "move"]:
		var dx := player.position.x - actor.position.x
		var dist := absf(dx)
		if ion2 == 0 and dist < 180.0:
			# Original AS2 ion2 == 0 backstep/kite
			var dir := -1.0 if dx >= 0.0 else 1.0
			actor.position.x += dir * chase_speed
			if actor.state != "move":
				actor.set_action("move")
			return {"action": "kite", "dx": dir * chase_speed}
		if dist > melee_range * 0.8:
			var dir := 1.0 if dx >= 0.0 else -1.0
			actor.position.x += dir * chase_speed
			if actor.state != "move":
				actor.set_action("move")
			return {"action": "chase", "dx": dir * chase_speed}
	return {"action": actor.state}


func _step_dead_tick(_player: Node2D, _tick: int, _context: Dictionary) -> Dictionary:
	return {"action": "dead"}


func _on_combo_threshold(combo_value: int, player: Node2D, tick: int) -> void:
	_emit_boss_event("combo_counter", {"combo": combo_value, "tick": tick, "player_x": player.position.x if is_instance_valid(player) else 0.0})


func _trigger_death_once() -> void:
	if _death_notified:
		return
	_death_notified = true
	_on_death_triggered()


func _on_death_triggered() -> void:
	_emit_boss_event("boss_dead", {"enemy_id": source_enemy_id, "drop_flag": drop_flag})


func _play_audio_stream(stream_path: String, alias: String, from_seconds := 0.0) -> bool:
	_emit_boss_event("play_sfx", {"alias": alias, "path": stream_path, "from_seconds": from_seconds})
	if is_instance_valid(battle) and is_instance_valid(battle.audio):
		if battle.audio.has_method("play_sfx") and battle.audio.play_sfx(alias, from_seconds):
			return true
		if ResourceLoader.exists(stream_path, "AudioStream"):
			var stream: AudioStream = ResourceLoader.load(stream_path, "AudioStream") as AudioStream
			if stream != null and battle.audio.has_method("play_stream"):
				return battle.audio.play_stream(stream, from_seconds, alias)
	return false


func _request_effect(scene_path: String, world_pos: Vector2, facing_dir := -1, payload: Dictionary = {}) -> void:
	effect_requested.emit(scene_path, world_pos, facing_dir, payload)
	_emit_boss_event("spawn_effect", {"scene": scene_path, "pos": [world_pos.x, world_pos.y], "facing": facing_dir, "payload": payload})


func _emit_boss_event(kind: String, payload: Dictionary) -> void:
	var row := {"kind": kind, "enemy_id": source_enemy_id}
	row.merge(payload, true)
	events_log.append(row)
	boss_event.emit(kind, row)
