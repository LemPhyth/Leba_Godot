class_name LateEnemyController
extends Node
## Base deterministic 25Hz Flash-tick controller for Stage 7-10 enemies, hazards and bosses.
## Decoupled from battle.gd so it can run via battle_hooks, standalone showcase scenes, or unit tests.

signal sfx_requested(alias: String, stream: AudioStream, offset_sec: float)
signal stage_event(event_name: String, payload: Dictionary)
signal state_changed(old_state: String, new_state: String)
signal died(enemy_id: String, reward_gold: int, payload: Dictionary)

@export var enemy_id := ""
@export var source_id := 0
@export var display_name := ""
@export var max_hp := 500.0
@export var move_speed := 2.0
@export var source_facing := -1
@export var contact_damage := 2.0
@export var knockdown_damage := 5.0
@export var knockback_px := 15.0
@export var timer_cycle_ticks := 0
@export var reward_by_nan := {0: 400, 1: 450, 2: 500, 3: 550, 4: 650}
@export var audio_streams: Dictionary = {}

var hp := 500.0
var facing := -1
var state := "idle"
var state_tick := 0
var source_frame := 1
var total_ticks := 0
var timer_tick := 0
var superarmor := false
var frozen_ticks := 0
var alive := true
var difficulty_nan := 0
var cooldowns: Dictionary = {}
var emitted_sfx_log: Array[Dictionary] = []
var emitted_events_log: Array[Dictionary] = []

const DIFFICULTY_HP_MULT := {0: 1.0, 1: 1.25, 2: 1.5, 3: 2.0, 4: 2.5}


func _ready() -> void:
	reset_runtime(difficulty_nan)


func reset_runtime(nan: int = 0) -> void:
	difficulty_nan = clampi(nan, 0, 4)
	var mult := float(DIFFICULTY_HP_MULT.get(difficulty_nan, 1.0))
	hp = max_hp * mult
	facing = source_facing
	state = "idle"
	state_tick = 0
	source_frame = 1
	total_ticks = 0
	timer_tick = 0
	superarmor = false
	frozen_ticks = 0
	alive = true
	cooldowns.clear()
	emitted_sfx_log.clear()
	emitted_events_log.clear()


func get_scaled_max_hp() -> float:
	return max_hp * float(DIFFICULTY_HP_MULT.get(difficulty_nan, 1.0))


func get_hp_ratio() -> float:
	var m := get_scaled_max_hp()
	return clampf(hp / m, 0.0, 1.0) if m > 0.0 else 0.0


func get_reward_gold() -> int:
	return int(reward_by_nan.get(difficulty_nan, reward_by_nan.get(0, 400)))


func enter_state(new_state: String, start_frame: int = 1) -> void:
	var prev := state
	state = new_state
	state_tick = 0
	source_frame = start_frame
	if prev != new_state:
		state_changed.emit(prev, new_state)


func trigger_sfx(alias: String, offset_sec: float = 0.0) -> void:
	var stream: AudioStream = audio_streams.get(alias, null) as AudioStream
	var entry := {
		"alias": alias,
		"tick": total_ticks,
		"source_frame": source_frame,
		"offset_sec": offset_sec,
		"has_stream": stream != null,
	}
	emitted_sfx_log.append(entry)
	sfx_requested.emit(alias, stream, offset_sec)


func emit_stage_event(event_name: String, payload: Dictionary = {}) -> void:
	var data := payload.duplicate(true)
	data["enemy_id"] = enemy_id
	data["source_id"] = source_id
	data["tick"] = total_ticks
	emitted_events_log.append({"event": event_name, "payload": data})
	stage_event.emit(event_name, data)


func apply_damage(amount: float, damage_info: Dictionary = {}) -> Dictionary:
	if not alive or amount <= 0.0:
		return {"applied": 0.0, "hp": hp, "killed": false, "interrupted": false}
	var actual := _filter_damage(amount, damage_info)
	if actual <= 0.0:
		return {"applied": 0.0, "hp": hp, "killed": false, "interrupted": false}
	hp = maxf(0.0, hp - actual)
	var interrupted := false
	if hp <= 0.0:
		alive = false
		_on_death(damage_info)
		return {"applied": actual, "hp": 0.0, "killed": true, "interrupted": true}
	if not superarmor and state in ["idle", "move"]:
		enter_state("hit", _get_hit_start_frame())
		interrupted = true
	_on_damaged(actual, damage_info)
	return {"applied": actual, "hp": hp, "killed": false, "interrupted": interrupted}


func apply_heal(amount: float) -> void:
	if amount <= 0.0:
		return
	hp = minf(get_scaled_max_hp(), hp + amount)


func revive_with_ratio(ratio: float = 0.5) -> void:
	alive = true
	hp = maxf(1.0, get_scaled_max_hp() * clampf(ratio, 0.1, 1.0))
	enter_state("idle", 1)


func apply_freeze(ticks: int = 120) -> void:
	if not alive:
		return
	frozen_ticks = maxi(frozen_ticks, ticks)
	enter_state("frozen", _get_frozen_frame())


func step_ai(context: Dictionary) -> Dictionary:
	total_ticks += 1
	for k: String in cooldowns.keys():
		if int(cooldowns[k]) > 0:
			cooldowns[k] = int(cooldowns[k]) - 1
	if not alive:
		return _build_step_result(0.0)
	if frozen_ticks > 0:
		frozen_ticks -= 1
		if frozen_ticks == 0:
			enter_state("idle", 1)
		return _build_step_result(0.0)
	if timer_cycle_ticks > 0:
		timer_tick = (timer_tick % timer_cycle_ticks) + 1
	state_tick += 1
	var move_dx := _step_behavior(context)
	return _build_step_result(move_dx)


func _filter_damage(amount: float, _damage_info: Dictionary) -> float:
	return amount


func _on_damaged(_actual: float, _damage_info: Dictionary) -> void:
	pass


func _on_death(damage_info: Dictionary) -> void:
	superarmor = false
	enter_state("dead", _get_dead_frame())
	var reward := get_reward_gold()
	died.emit(enemy_id, reward, damage_info)


func _get_hit_start_frame() -> int:
	return 1


func _get_frozen_frame() -> int:
	return 1


func _get_dead_frame() -> int:
	return 1


func _step_behavior(context: Dictionary) -> float:
	var px := float(context.get("player_x", 100.0))
	var ex := float(context.get("enemy_x", 400.0))
	var dx := px - ex
	facing = 1 if dx >= 0.0 else -1
	if state == "hit" and state_tick >= 6:
		enter_state("idle", 1)
	if state in ["idle", "move"] and absf(dx) > 65.0:
		enter_state("move", 1 + (total_ticks % 4))
		return signf(dx) * move_speed
	return 0.0


func _build_step_result(move_dx: float) -> Dictionary:
	return {
		"enemy_id": enemy_id,
		"state": state,
		"source_frame": source_frame,
		"facing": facing,
		"move_dx": move_dx,
		"hp": hp,
		"max_hp": get_scaled_max_hp(),
		"alive": alive,
		"superarmor": superarmor,
		"timer_tick": timer_tick,
	}
