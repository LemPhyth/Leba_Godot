extends Node
class_name MidEnemyController
## Base 1:1 AS2 enemy AI & gimmick controller for Stage 3-6 (Mid-Mainline) enemies.
## Attached as the `Controller` child of `scenes/actors/enemy_<id>.tscn`.

signal camera_shake_requested(offset: Vector2)
signal speech_triggered(enemy: Node2D, text: String, duration_ticks: int)
signal hazard_triggered(enemy: Node2D, hazard_id: String, payload: Dictionary)
signal summon_triggered(enemy: Node2D, summon_id: String, payload: Dictionary)
signal player_status_triggered(enemy: Node2D, kind: String, payload: Dictionary)
signal drop_rolled(enemy: Node2D, drop_info: Dictionary)
signal sfx_requested(enemy: Node2D, stream: AudioStream, alias: String, offset: float)

@export var enemy_id := ""
@export var source_id := 0
@export var super_armor_frames: PackedInt32Array = PackedInt32Array()
@export var combo_shockwave_thresholds: PackedInt32Array = PackedInt32Array()
@export var evade_push_speed := 6.0

var actor: Node2D
var host: Node
var spawn_index := 0
var stage_config: Dictionary = {}

# Cooldowns & timers (all driven at 25 Hz SourceClock ticks)
var skill_cooldowns: Dictionary = {} # key -> remaining ticks
var timer_cycle := 0
var timer_events: Array = [] # [{tick, action}]
var timer_elapsed := 0
var timer_running := true

var ion_timer := 0
var ion_value := -1
var shake_ticks := 0
var shake_offset := Vector2.ZERO
var _last_frame_handled := -1
var _last_action_serial := -1
var _drops_evaluated := false
var _rng := RandomNumberGenerator.new()


func bind(battle_host: Node, combatant: Node2D, index: int = 0, stage_rules: Dictionary = {}) -> void:
	host = battle_host
	actor = combatant
	spawn_index = index
	stage_config = stage_rules.duplicate(true)
	_rng.seed = hash("%s:%d:%d" % [enemy_id, source_id, index])
	skill_cooldowns.clear()
	timer_elapsed = 0
	timer_running = true
	ion_timer = 0
	ion_value = -1
	_last_frame_handled = -1
	_last_action_serial = -1
	_drops_evaluated = false
	_configure_from_definition()


func _configure_from_definition() -> void:
	if actor == null or actor.definition == null:
		return
	var def: Dictionary = actor.definition
	if def.has("super_armor_frames"):
		var packed := PackedInt32Array()
		for f: Variant in def.super_armor_frames:
			packed.append(int(f))
		super_armor_frames = packed
	if def.has("combo_shockwave_thresholds"):
		var ct := PackedInt32Array()
		for v: Variant in def.combo_shockwave_thresholds:
			ct.append(int(v))
		combo_shockwave_thresholds = ct
	# Per-spawn timer override from stage_config takes precedence over definition timer
	var timer_cfg: Dictionary = {}
	var per_spawn: Array = stage_config.get("enemy_timers", [])
	if spawn_index >= 0 and spawn_index < per_spawn.size() and per_spawn[spawn_index] is Dictionary:
		timer_cfg = per_spawn[spawn_index]
	elif def.has("timer") and def.timer is Dictionary:
		timer_cfg = def.timer
	if not timer_cfg.is_empty():
		timer_cycle = int(timer_cfg.get("cycle_ticks", 0))
		timer_events = timer_cfg.get("events", []).duplicate(true)
		timer_running = true
	else:
		timer_cycle = 0
		timer_events = []
		timer_running = false


func is_super_armored() -> bool:
	if actor == null or actor.hp <= 0.0 or actor.airborne or actor.frozen:
		return false
	return int(actor.source_frame) in super_armor_frames


func set_cooldown(key: String, ticks: int) -> void:
	skill_cooldowns[key] = maxi(0, ticks)


func is_cooldown_ready(key: String) -> bool:
	return int(skill_cooldowns.get(key, 0)) <= 0


func _tick_cooldowns() -> void:
	for key: String in skill_cooldowns.keys():
		var rem := int(skill_cooldowns[key])
		if rem > 0:
			skill_cooldowns[key] = rem - 1


func step_tick(player: Node2D, bounds: Array, source_tick: int) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	_tick_cooldowns()
	if actor.hp <= 0.0:
		timer_running = false
		_check_death_drops()
		return
	if actor.frozen:
		return
	_step_random_timer(player)
	_step_custom_tick(player, bounds, source_tick)
	_step_frame_scripts(player, bounds, source_tick)


func _step_random_timer(_player: Node2D) -> void:
	if not timer_running or timer_cycle <= 0 or timer_events.is_empty():
		return
	timer_elapsed += 1
	for ev: Dictionary in timer_events:
		if timer_elapsed == int(ev.get("tick", -1)) and not actor.airborne and not actor.frozen:
			var target_action := str(ev.get("action", ""))
			if not target_action.is_empty() and actor.definition.actions.has(target_action):
				actor.set_action(target_action)
	if timer_elapsed >= timer_cycle:
		timer_elapsed = 0


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	if player == null or not is_instance_valid(player):
		return
	# Evade retreat movement (source: currentframe == evade_frame -> move away from player by evade_push_speed)
	if actor.state == "evade" and evade_push_speed > 0.0:
		var push_dir := -1.0 if player.position.x >= actor.position.x else 1.0
		_shift_x(push_dir * evade_push_speed, bounds)


func _step_frame_scripts(player: Node2D, bounds: Array, source_tick: int) -> void:
	if actor.action_serial == _last_action_serial and actor.source_frame == _last_frame_handled:
		return
	_last_action_serial = actor.action_serial
	_last_frame_handled = actor.source_frame
	_on_enter_source_frame(actor.state, actor.source_frame, player, bounds, source_tick)


func _on_enter_source_frame(_state_name: String, _frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	pass


## Called when the enemy takes damage. Returns true if hit stagger should be suppressed (super armor / counter).
func on_damage_received(_amount: float, combo_count: int = 0) -> bool:
	if combo_count > 0 and combo_count in combo_shockwave_thresholds:
		hazard_triggered.emit(actor, "combo_shockwave", {"x": actor.position.x, "y": actor.position.y, "combo": combo_count})
	if is_super_armored():
		return true
	return false


## Called by subsystem when enemy wants to pick an action during idle/move/recover.
## Returns true if controller handled AI selection/movement this tick.
func step_ai_decision(_player: Node2D, _bounds: Array) -> bool:
	return false


func _shift_x(dx: float, bounds: Array) -> void:
	if actor == null:
		return
	var lo := float(bounds[0]) if bounds.size() >= 2 else 0.0
	var hi := float(bounds[1]) if bounds.size() >= 2 else 550.0
	actor.position.x = clampf(actor.position.x + dx, lo, hi)


func _shift_player_x(player: Node2D, dx: float, bounds: Array) -> void:
	if player == null:
		return
	var lo := float(bounds[0]) if bounds.size() >= 2 else 0.0
	var hi := float(bounds[1]) if bounds.size() >= 2 else 550.0
	player.position.x = clampf(player.position.x + dx, lo, hi)


func _def_rect(key: String) -> Rect2:
	var r: Array = actor.definition.get(key, [])
	if r.size() != 4:
		return Rect2()
	return actor.transform_rect(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))


func _overlaps_player(local_rect_key: String, player: Node2D, use_hurt_body := false) -> bool:
	var box := _def_rect(local_rect_key)
	if box.size == Vector2.ZERO:
		return false
	var target_box: Rect2 = player.hurt_rect() if use_hurt_body else player.gravity_rect()
	return box.intersects(target_box)


func _overlaps_box(local_rect: Rect2, player: Node2D, use_hurt_body := true) -> bool:
	var box: Rect2 = actor.transform_rect(local_rect)
	var target_box: Rect2 = player.hurt_rect() if use_hurt_body else player.gravity_rect()
	return box.intersects(target_box)


func _face_player(player: Node2D) -> void:
	var dx := player.position.x - actor.position.x
	if absf(dx) > 1.0:
		actor.set_facing(1 if dx > 0.0 else -1)


func _check_death_drops() -> void:
	if _drops_evaluated or actor == null:
		return
	if actor.state == "dead" and actor.source_frame >= 3:
		_drops_evaluated = true
		evaluate_drops()


func evaluate_drops(difficulty_nan: int = 0, moretb: int = 0, owned_flags: Dictionary = {}) -> Array[Dictionary]:
	var dropped: Array[Dictionary] = []
	var table: Array = stage_config.get("drops", actor.definition.get("drops", [])) if actor != null else []
	for row: Variant in table:
		if not (row is Dictionary):
			continue
		var flag := str(row.get("flag", ""))
		if not flag.is_empty() and bool(owned_flags.get(flag, false)):
			continue
		var base_rate := float(row.get("base_rate", 0.0))
		var step_rate := float(row.get("nan_step", 0.01))
		var mult := float(moretb) if difficulty_nan >= 4 else float(difficulty_nan)
		var threshold := base_rate + mult * step_rate
		var roll := _rng.randf()
		if roll < threshold:
			var row_dict: Dictionary = row
			var result: Dictionary = row_dict.duplicate(true)
			result["rolled"] = roll
			result["threshold"] = threshold
			dropped.append(result)
			drop_rolled.emit(actor, result)
	return dropped


func emit_shake(dx: float, dy: float) -> void:
	shake_offset = Vector2(dx, dy)
	camera_shake_requested.emit(shake_offset)


func get_move_speed() -> float:
	var per_spawn: Array = stage_config.get("enemy_move_speeds", [])
	if spawn_index >= 0 and spawn_index < per_spawn.size():
		return float(per_spawn[spawn_index])
	return float(actor.definition.get("move_per_tick", 3.0))
