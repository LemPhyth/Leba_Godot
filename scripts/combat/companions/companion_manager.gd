class_name CompanionManager
extends Node2D
## Standalone 4-companion summon system (1=Asura, 2=Garder, 3=Esther/Leona, 4=Hidden Fred).
## Zero coupling to battle.gd or asset_catalog.json; @integrator hooks via
## configure(), handle_input(), try_summon(), step_tick(), and snapshot().

signal companion_summoned(slot: int, variant: String, mp_spent: float, instance: Node2D)
signal mp_insufficient(slot: int, required_mp: float, available_mp: float)
signal state_changed(snapshot: Dictionary)

const MP_COST_NORMAL := 5.0
const MP_COST_HIDDEN := 0.0
const COOLDOWN_ASURA := 800 # DefineSprite_7578: 800 frames @ 25Hz = 32.0s
const COOLDOWN_GARDER := 785 # DefineSprite_8139: 785 frames @ 25Hz = 31.4s
const STAGE_ORIGIN_NORMAL := Vector2(60.8, 334.6) # Root f96 동료 (8391)
const STAGE_Y_HIDDEN := 326.4 # Root f96 히든동료 (10028)

const PREFAB_PATHS := {
	"asura_normal": "res://scenes/effects/companions/asura_normal.tscn",
	"asura_enhanced": "res://scenes/effects/companions/asura_enhanced.tscn",
	"garder_normal": "res://scenes/effects/companions/garder_normal.tscn",
	"garder_slash": "res://scenes/effects/companions/garder_slash.tscn",
	"esther": "res://scenes/effects/companions/esther.tscn",
	"leona": "res://scenes/effects/companions/leona.tscn",
	"hidden_fred": "res://scenes/effects/companions/hidden_fred.tscn",
}

var unlocked := {
	1: false, # Asura (Stage 2 CLEAR F10)
	2: false, # Farmer Garder (Stage 5 CLEAR F25)
	3: false, # Esther / Leona (Stage 8 CLEAR F38/39)
	4: false, # Hidden Companion Fred (Crashed Ship)
}

var sura_mode := 0 # 0=normal (8391 f2..54), 1=enhanced (8391 f110..162)
var slash_mode := 0 # 0=normal (8391 f55..109), 1=route1 (f110..162), 2=slash (f352..414)
var mage_mode := 0 # 0=Esther (8391 f163..237), 1=Leona (8391 f238..351)
var zero_cooldown := false # cheat: thereisnospoon

var cooldown_ticks := {1: 0, 2: 0}
var stage_used := {3: false, 4: false} # 8631 & 10032 lock at f2/f4 per stage unless thereisnospoon

var active_normal: CompanionEffectNode
var active_hidden: CompanionEffectNode
var battle_ref: Node
var owner_actor: Node2D
var _prefab_cache: Dictionary = {}


func configure(profile: Dictionary = {}, stage_context: Dictionary = {}, battle_node: Node = null, actor_node: Node2D = null) -> void:
	battle_ref = battle_node
	owner_actor = actor_node
	var prog: Dictionary = profile.get("progress", {})
	var comps: Dictionary = prog.get("companions", {})
	var modes: Dictionary = prog.get("companion_modes", {})
	var cheats: Dictionary = profile.get("cheats", {})

	unlocked[1] = bool(stage_context.get("unlock_asura", comps.get("asura", false)))
	unlocked[2] = bool(stage_context.get("unlock_garder", comps.get("garder", false)))
	unlocked[3] = bool(stage_context.get("unlock_mage", comps.get("mage", false)))
	unlocked[4] = bool(stage_context.get("unlock_hidden", comps.get("hidden", false)))

	sura_mode = int(stage_context.get("sura_mode", modes.get("sura_mode", 0)))
	slash_mode = int(stage_context.get("slash_mode", modes.get("slash_mode", 0)))
	mage_mode = int(stage_context.get("mage_mode", modes.get("mage_mode", 0)))
	zero_cooldown = bool(stage_context.get("zero_cooldown", cheats.get("thereisnospoon", false)))

	reset_stage_cooldowns()
	state_changed.emit(snapshot())


func reset_stage_cooldowns() -> void:
	cooldown_ticks[1] = 0
	cooldown_ticks[2] = 0
	stage_used[3] = false
	stage_used[4] = false
	_clear_active_nodes()
	state_changed.emit(snapshot())


func _clear_active_nodes() -> void:
	if is_instance_valid(active_normal):
		active_normal.queue_free()
	active_normal = null
	if is_instance_valid(active_hidden):
		active_hidden.queue_free()
	active_hidden = null


func is_slot_ready(slot: int) -> bool:
	if not bool(unlocked.get(slot, false)):
		return false
	if slot in [1, 2, 3]:
		if is_instance_valid(active_normal) and not active_normal.is_finished():
			return false
	if slot == 4:
		if is_instance_valid(active_hidden) and not active_hidden.is_finished():
			return false
	if zero_cooldown:
		return true
	if slot in [1, 2]:
		return int(cooldown_ticks.get(slot, 0)) <= 0
	return not bool(stage_used.get(slot, false))


func resolve_variant(slot: int) -> String:
	match slot:
		1:
			return "asura_enhanced" if sura_mode == 1 else "asura_normal"
		2:
			if slash_mode == 2:
				return "garder_slash"
			elif slash_mode == 1:
				return "asura_enhanced"
			return "garder_normal"
		3:
			return "leona" if mage_mode == 1 else "esther"
		4:
			return "hidden_fred"
	return ""


func handle_input(commands: Dictionary, player_state: Dictionary, mp_available: float) -> Dictionary:
	for slot in [1, 2, 3, 4]:
		var action_key := "companion_%d" % slot
		if bool(commands.get(action_key, false)):
			var res := try_summon(slot, player_state, mp_available)
			if bool(res.get("ok", false)) or str(res.get("reason", "")) == "mp_insufficient":
				return res
	return {"ok": false, "reason": "no_input"}


func try_summon(slot: int, player_state: Dictionary, mp_available: float) -> Dictionary:
	if not bool(unlocked.get(slot, false)):
		return {"ok": false, "reason": "locked", "slot": slot}

	# Shared _root.동료 gate for slots 1..3; independent _root.히든동료 gate for slot 4
	if slot in [1, 2, 3]:
		if is_instance_valid(active_normal) and not active_normal.is_finished():
			return {"ok": false, "reason": "stage_busy", "slot": slot}
	elif slot == 4:
		if is_instance_valid(active_hidden) and not active_hidden.is_finished():
			return {"ok": false, "reason": "hidden_busy", "slot": slot}
	else:
		return {"ok": false, "reason": "invalid_slot", "slot": slot}

	if not zero_cooldown:
		if slot in [1, 2] and int(cooldown_ticks.get(slot, 0)) > 0:
			return {"ok": false, "reason": "cooldown", "slot": slot, "remaining_ticks": int(cooldown_ticks[slot])}
		if slot in [3, 4] and bool(stage_used.get(slot, false)):
			return {"ok": false, "reason": "already_used_this_stage", "slot": slot}

	var mp_cost := MP_COST_HIDDEN if slot == 4 else MP_COST_NORMAL
	if mp_available < mp_cost:
		mp_insufficient.emit(slot, mp_cost, mp_available)
		return {"ok": false, "reason": "mp_insufficient", "slot": slot, "required_mp": mp_cost, "available_mp": mp_available}

	var variant := resolve_variant(slot)
	var packed := _load_prefab(variant)
	if packed == null:
		return {"ok": false, "reason": "missing_prefab", "variant": variant}

	var inst := packed.instantiate() as CompanionEffectNode
	if inst == null:
		return {"ok": false, "reason": "invalid_prefab", "variant": variant}

	var facing := -1 if int(player_state.get("facing", 1)) < 0 else 1
	var player_pos: Vector2 = player_state.get("position", Vector2(180.0, 334.6))
	if slot == 4:
		# Original 10028 f2: this._x = _root.일._x + 200 * _root.bug1
		inst.position = Vector2(player_pos.x + 200.0 * float(facing), float(player_state.get("hidden_y", STAGE_Y_HIDDEN)))
	else:
		inst.position = player_state.get("companion_origin", STAGE_ORIGIN_NORMAL)

	add_child(inst)
	if battle_ref != null:
		inst.configure(battle_ref, owner_actor, facing, {"slot": slot, "variant": variant})
	else:
		inst.configure_standalone(facing, {"slot": slot, "variant": variant})

	if slot == 4:
		active_hidden = inst
	else:
		active_normal = inst

	if not zero_cooldown:
		if slot == 1:
			cooldown_ticks[1] = COOLDOWN_ASURA
		elif slot == 2:
			cooldown_ticks[2] = COOLDOWN_GARDER
		elif slot == 3:
			stage_used[3] = true
		elif slot == 4:
			stage_used[4] = true

	companion_summoned.emit(slot, variant, mp_cost, inst)
	state_changed.emit(snapshot())
	return {
		"ok": true,
		"slot": slot,
		"variant": variant,
		"mp_spent": mp_cost,
		"mp_remaining": mp_available - mp_cost,
		"instance": inst,
	}


func step_tick(enemies: Array = [], player_state: Dictionary = {}, audio_node: Node = null) -> void:
	var changed := false
	for slot in [1, 2]:
		var rem := int(cooldown_ticks.get(slot, 0))
		if rem > 0:
			cooldown_ticks[slot] = rem - 1
			changed = true

	if is_instance_valid(active_normal):
		if battle_ref != null:
			active_normal.step_tick()
		else:
			active_normal.step_tick_standalone(enemies, player_state, audio_node)
		if active_normal.is_finished():
			active_normal.queue_free()
			active_normal = null
			changed = true

	if is_instance_valid(active_hidden):
		if battle_ref != null:
			active_hidden.step_tick()
		else:
			active_hidden.step_tick_standalone(enemies, player_state, audio_node)
		if active_hidden.is_finished():
			active_hidden.queue_free()
			active_hidden = null
			changed = true

	if changed:
		state_changed.emit(snapshot())


func snapshot() -> Dictionary:
	return {
		"unlocked": unlocked.duplicate(),
		"sura_mode": sura_mode,
		"slash_mode": slash_mode,
		"mage_mode": mage_mode,
		"zero_cooldown": zero_cooldown,
		"slots": {
			1: {
				"id": "asura",
				"unlocked": bool(unlocked[1]),
				"ready": is_slot_ready(1),
				"cooldown_ticks": int(cooldown_ticks[1]),
				"max_cooldown_ticks": COOLDOWN_ASURA,
				"cooldown_ratio": float(cooldown_ticks[1]) / float(COOLDOWN_ASURA),
				"variant": resolve_variant(1),
			},
			2: {
				"id": "garder",
				"unlocked": bool(unlocked[2]),
				"ready": is_slot_ready(2),
				"cooldown_ticks": int(cooldown_ticks[2]),
				"max_cooldown_ticks": COOLDOWN_GARDER,
				"cooldown_ratio": float(cooldown_ticks[2]) / float(COOLDOWN_GARDER),
				"variant": resolve_variant(2),
			},
			3: {
				"id": "leona" if mage_mode == 1 else "esther",
				"unlocked": bool(unlocked[3]),
				"ready": is_slot_ready(3),
				"used_this_stage": bool(stage_used[3]),
				"cooldown_ratio": 1.0 if (bool(stage_used[3]) and not zero_cooldown) else 0.0,
				"variant": resolve_variant(3),
			},
			4: {
				"id": "hidden_fred",
				"unlocked": bool(unlocked[4]),
				"ready": is_slot_ready(4),
				"used_this_stage": bool(stage_used[4]),
				"cooldown_ratio": 1.0 if (bool(stage_used[4]) and not zero_cooldown) else 0.0,
				"variant": resolve_variant(4),
			},
		},
		"normal_busy": is_instance_valid(active_normal) and not active_normal.is_finished(),
		"hidden_busy": is_instance_valid(active_hidden) and not active_hidden.is_finished(),
	}


func _load_prefab(variant: String) -> PackedScene:
	if _prefab_cache.has(variant):
		return _prefab_cache[variant] as PackedScene
	var path := str(PREFAB_PATHS.get(variant, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path) as PackedScene
	if packed != null:
		_prefab_cache[variant] = packed
	return packed
