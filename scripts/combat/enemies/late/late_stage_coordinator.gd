class_name LateStageCoordinator
extends Node
## Stage-wide mechanic & hook coordinator for Stage 7 ~ Stage 10 (root_34..root_71).
## Provides thin, deterministic hooks for battle.gd / main.gd integration (declared in patch_stages_late.json)
## and standalone execution in tests & real-GL showcases.

signal stage_audio_requested(kind: String, alias: String, stream: AudioStream)
signal stage_mechanic_event(event_name: String, payload: Dictionary)
signal stage_clear_ready(stage_id: String, next_stage: String, payload: Dictionary)
signal player_hazard_damage(amount: float, reason: String)

const BGM_STAGE9_GATES13 := preload("res://assets/audio/stages_late/8678.mp3")
const BGM_STAGE9_GATE4 := preload("res://assets/audio/stages_late/9041.mp3")
const BGM_STAGE9_BOSS_R := preload("res://assets/audio/stages_late/9285.mp3")
const BGM_STAGE10_BOSS := preload("res://assets/audio/stages_late/9413.mp3")
const BGM_STAGE10_ENDING := preload("res://assets/audio/stages_late/9599.mp3")

const SFX_CRANE := preload("res://assets/audio/stages_late/8694.mp3")
const SFX_STAGE10_QUAKE := preload("res://assets/audio/stages_late/9440.mp3")

const STAGE_BGM_MAP := {
	"root_43": {"alias": "stage9_gates13", "stream": BGM_STAGE9_GATES13},
	"root_45": {"alias": "stage9_gates13", "stream": BGM_STAGE9_GATES13},
	"root_47": {"alias": "stage9_gates13", "stream": BGM_STAGE9_GATES13},
	"root_52": {"alias": "stage9_gates13", "stream": BGM_STAGE9_GATES13},
	"root_54": {"alias": "stage9_gate4", "stream": BGM_STAGE9_GATE4},
	"root_56": {"alias": "stage9_gate4", "stream": BGM_STAGE9_GATE4},
	"root_58": {"alias": "stage9_gate4", "stream": BGM_STAGE9_GATE4},
	"root_60": {"alias": "stage9_gate4", "stream": BGM_STAGE9_GATE4},
	"root_62": {"alias": "stage9_gate4", "stream": BGM_STAGE9_GATE4},
	"root_64": {"alias": "stage9_boss_r", "stream": BGM_STAGE9_BOSS_R},
	"root_70": {"alias": "stage10_boss_pop", "stream": BGM_STAGE10_BOSS},
	"root_71": {"alias": "stage10_ending", "stream": BGM_STAGE10_ENDING},
}

var stage_id := ""
var tick := 0
var map_frame := 1
var true_ending_progress := 0  # _root.진엔딩: 0, 1, 2
var ending_type := 0           # _root.엔딩종류: 0=Tragic, 1=Normal, 2=Hidden
var mage_companion_choice := 0 # _root.법사변수: 0=Esther (root_39 / 8435), 1=Leona (root_38 / 8444)
var stage7_tuna_speed_bonus := 0

# Stage 7 Swamp + Blache state (8280 / 8395)
var swamp_active := false
var blache_timer := 0
var darkness_ticks := 0

# Stage 8 Pumpkins state (1395 x3 at x=56.7, 258.0, 445.45)
const PUMPKIN_POSITIONS := [56.7, 258.0, 445.45]
var active_pumpkins := {1: 0, 2: 0, 3: 0}

# Stage 9 Gate 1 Wave state (root_43)
var gate1_zombies_killed := 0
var gate1_agent_t_spawned := false

# Stage 9 Gate 2 Crane + Nuclear Core state (root_45: 8698 / 8728)
var crane_tick := 0
var nuclear_core_frame := 1
var gate2_cleared := false

# Stage 9 Gate 3 Order Puzzle state (root_47: 8910)
# mode 3: simultaneous; mode 4: 1 -> 3 -> 2; mode 5: 3 -> 1 -> 2
var gate3_order_mode := 4
var gate3_kill_history: Array[int] = []

# Stage 9 Gate 4 Room 3 Collapse state (root_56: 9132)
var collapse_started := false
var collapse_frame := 1

# Stage 9 Gate 4 Room 6 Wind + Escape state (root_62: 9153 / 9161 / 9158)
var wind_active := false
var escape_gate_open := false

# Stage 10 Final Showdown state (root_70: 9458 / 9474 / 9526 / 9457 / 9566)
var kiri_alive := true
var stage10_boss_defeated := false
var magic_sword_active := false
var stage10_intro_done := false

var audio_log: Array[Dictionary] = []
var mechanic_log: Array[Dictionary] = []


func setup_stage(target_stage_id: String, options: Dictionary = {}) -> Dictionary:
	stage_id = target_stage_id
	tick = 0
	map_frame = 1
	true_ending_progress = int(options.get("true_ending_progress", true_ending_progress))
	ending_type = int(options.get("ending_type", 0))
	swamp_active = false
	blache_timer = 0
	darkness_ticks = 0
	active_pumpkins = {1: 0, 2: 0, 3: 0}
	gate1_zombies_killed = 0
	gate1_agent_t_spawned = false
	crane_tick = 0
	nuclear_core_frame = 1
	gate2_cleared = false
	gate3_order_mode = int(options.get("gate3_order_mode", 4))
	gate3_kill_history.clear()
	collapse_started = false
	collapse_frame = 1
	wind_active = false
	escape_gate_open = false
	kiri_alive = true
	stage10_boss_defeated = false
	magic_sword_active = false
	stage10_intro_done = false
	audio_log.clear()
	mechanic_log.clear()

	if STAGE_BGM_MAP.has(stage_id):
		var bgm: Dictionary = STAGE_BGM_MAP[stage_id]
		_emit_audio("bgm", str(bgm.alias), bgm.stream as AudioStream)

	return {"stage_id": stage_id, "bgm_alias": str(STAGE_BGM_MAP.get(stage_id, {}).get("alias", ""))}


func _emit_audio(kind: String, alias: String, stream: AudioStream) -> void:
	audio_log.append({"kind": kind, "alias": alias, "tick": tick, "has_stream": stream != null})
	stage_audio_requested.emit(kind, alias, stream)


func _emit_mechanic(event_name: String, payload: Dictionary = {}) -> void:
	var row := payload.duplicate(true)
	row["stage_id"] = stage_id
	row["tick"] = tick
	mechanic_log.append({"event": event_name, "payload": row})
	stage_mechanic_event.emit(event_name, row)


func handle_enemy_event(event_name: String, payload: Dictionary) -> void:
	match event_name:
		"summon_swamp":
			swamp_active = true
			_emit_mechanic("swamp_summoned", payload)
		"clear_swamp_and_blache":
			swamp_active = false
			blache_timer = 0
			_emit_mechanic("swamp_cleared", payload)
		"map_darkness":
			darkness_ticks = int(payload.get("duration_ticks", 90))
			_emit_mechanic("darkness_started", payload)
		"trigger_pumpkins":
			for idx: int in payload.get("indices", []):
				active_pumpkins[idx] = 49
			_emit_mechanic("pumpkins_triggered", payload)
		"nuclear_core_nuke":
			nuclear_core_frame = 29
			player_hazard_damage.emit(500.0, "agent_g_counter_nuke")
			_emit_mechanic("nuclear_core_exploded", payload)
		"nuclear_core_clear":
			nuclear_core_frame = 32
			gate2_cleared = true
			_emit_mechanic("gate2_cleared_by_core", payload)
			stage_clear_ready.emit("root_45", "root_47", {"dialogue_id": 8775, "target_frame": 7})
		"gate3_clone_killed":
			var slot := int(payload.get("clone_slot", 1))
			_evaluate_gate3_kill(slot)
		"prison_warning_blast":
			player_hazard_damage.emit(float(payload.get("damage", 200.0)), "prison_warning_8967")
			_emit_mechanic("prison_warning_hit", payload)
		"mech_overload_blast":
			player_hazard_damage.emit(float(payload.get("damage", 500.0)), "mech_9036_overload")
			_emit_mechanic("mech_overload_hit", payload)
		"agent_r_grab_crush":
			player_hazard_damage.emit(float(payload.get("damage", 1000.0)), "agent_r_grab")
			_emit_mechanic("agent_r_grab_hit", payload)
		"agent_r_clear_dialogue":
			stage_clear_ready.emit("root_64", "root_65", payload)
		"kiri_killed_normal_ending":
			kiri_alive = false
			if ending_type < 2:
				ending_type = 1
			_emit_mechanic("ending_flag_updated", {"ending_type": ending_type})
		"boss9526_defeated":
			stage10_boss_defeated = true
			_emit_mechanic("stage10_boss_down", payload)
		"stage10_magic_sword_descent":
			magic_sword_active = true
			kiri_alive = false
			_emit_mechanic("magic_sword_hidden_route", {"next_stage": "root_95", "sprite_id": 9457, "car_target_frame": 95})
			stage_clear_ready.emit("root_70", "root_95", {"true_ending_route": true, "sprite_id": 9457, "car_target_frame": 95})
		"stage10_sky_fadeout":
			var final_ending := resolve_ending_type()
			_emit_mechanic("stage10_fadeout_to_ending", {"ending_type": final_ending})
			stage_clear_ready.emit("root_70", "root_71", {"ending_type": final_ending})
		_:
			_emit_mechanic(event_name, payload)


func step_tick(context: Dictionary) -> Dictionary:
	tick += 1
	var player_x := float(context.get("player_x", 100.0))
	var out := {"stage_id": stage_id, "tick": tick, "player_dx_override": 0.0, "player_x_clamp": null}

	if darkness_ticks > 0:
		darkness_ticks -= 1

	match stage_id:
		"root_34":
			if swamp_active and bool(context.get("player_in_swamp", true)):
				blache_timer += 1
				if blache_timer >= 50:
					blache_timer = 0
					player_hazard_damage.emit(25.0, "blache_8395")
					_emit_mechanic("blache_triggered", {"sprite_id": 8395})
		"root_37":
			for idx: int in [1, 2, 3]:
				var rem := int(active_pumpkins.get(idx, 0))
				if rem > 0:
					var f := 50 - rem
					if f in [37, 41] and absf(player_x - float(PUMPKIN_POSITIONS[idx - 1])) <= 72.0:
						player_hazard_damage.emit(8.0 if f == 41 else 4.0, "pumpkin_1395_%d" % idx)
					active_pumpkins[idx] = rem - 1
		"root_45":
			crane_tick = (crane_tick % 120) + 1
			if crane_tick in [5, 20]:
				_emit_audio("sfx", "crane_revive", SFX_CRANE)
				_emit_mechanic("crane_revive_zombies", {"crane_frame": crane_tick, "sprite_id": 8698})
		"root_56":
			if bool(context.get("device_activated", false)) and not collapse_started:
				collapse_started = true
				collapse_frame = 35 if true_ending_progress > 0 else 2
				_emit_mechanic("room_collapse_started", {"start_frame": collapse_frame})
			if collapse_started and collapse_frame < 110:
				collapse_frame += 1
				map_frame = collapse_frame
				if collapse_frame >= 76:
					if player_x > 300.0:
						player_hazard_damage.emit(99999.0, "room_collapse_crushed")
						_emit_mechanic("room_collapse_kill", {"player_x": player_x})
					else:
						out["player_x_clamp"] = 270.0
				if collapse_frame == 110:
					_emit_mechanic("room_collapse_survived", {"dialogue_id": 9139})
					stage_clear_ready.emit("root_56", "root_58", {"dialogue_id": 9139})
		"root_62":
			map_frame = mini(305, map_frame + 1)
			if map_frame == 72:
				wind_active = true
				_emit_mechanic("wind_started", {"sprite_id": 9161, "push_dx": 4.0})
			if map_frame == 86:
				_emit_mechanic("debris_started", {"sprite_id": 9158})
			if map_frame == 304:
				escape_gate_open = true
				_emit_mechanic("escape_gate_opened", {"required_x": 565.0})
			if wind_active:
				out["player_dx_override"] = 4.0
			if player_x >= 565.0:
				if escape_gate_open:
					stage_clear_ready.emit("root_62", "root_64", {"escaped": true})
				else:
					player_hazard_damage.emit(1000.0, "escape_too_early")
					_emit_mechanic("escape_early_kill", {"map_frame": map_frame})
		"root_70":
			if not stage10_intro_done:
				map_frame = mini(185, map_frame + 1)
				if map_frame == 42:
					_emit_audio("sfx", "stage10_quake", SFX_STAGE10_QUAKE)
					_emit_mechanic("stage10_map_quake", {"frame": 42})
				elif map_frame == 76:
					_emit_mechanic("stage10_kiri_rubble", {"frame": 76})
				elif map_frame == 82:
					_emit_mechanic("stage10_boss_rubble", {"frame": 82})
				elif map_frame == 94:
					_emit_mechanic("stage10_intro_heal", {"heal_hp": 100.0})
				elif map_frame == 185:
					stage10_intro_done = true
					_emit_mechanic("stage10_intro_complete", {"dialogue_id": 9563, "target_frame": 13})
	out["map_frame"] = map_frame
	return out


func notify_gate1_zombie_killed() -> void:
	gate1_zombies_killed += 1
	if gate1_zombies_killed >= 4 and not gate1_agent_t_spawned:
		gate1_agent_t_spawned = true
		_emit_mechanic("spawn_agent_t", {"enemy_id": "enemy_8565", "dialogue_frame": 15})


func _evaluate_gate3_kill(slot: int) -> void:
	gate3_kill_history.append(slot)
	if gate3_order_mode == 3:
		# Simultaneous kill mode
		if gate3_kill_history.size() == 3:
			stage_clear_ready.emit("root_47", "root_52", {"order_mode": 3})
		return
	var expected: PackedInt32Array = PackedInt32Array([1, 3, 2]) if gate3_order_mode == 4 else PackedInt32Array([3, 1, 2])
	var idx := gate3_kill_history.size() - 1
	if idx < expected.size() and slot != expected[idx]:
		player_hazard_damage.emit(300.0, "gate3_wrong_kill_order")
		_emit_mechanic("gate3_order_penalty", {"expected": expected[idx], "actual": slot, "damage": 300.0})
	elif gate3_kill_history.size() == 3:
		stage_clear_ready.emit("root_47", "root_52", {"order_mode": gate3_order_mode})


func select_stage8_companion(choose_esther: bool) -> Dictionary:
	## Original SWF (frame_37/38/39 + DefineSprite_8631):
	## - root_38 (DefineSprite_8476 + DefineButton2_8474): 火焰的利昂娜 (8444), sets _root.법사변수 = 1 -> gotoAndPlay(42)
	## - root_39 (DefineSprite_8481 + DefineButton2_8479): 天照的埃斯特 (8435), keeps _root.법사변수 = 0 -> gotoAndPlay(42)
	mage_companion_choice = 0 if choose_esther else 1
	var next_clear := "root_39" if choose_esther else "root_38"
	return {
		"mage_companion_choice": mage_companion_choice,
		"companion_name": "天照的埃斯特" if choose_esther else "火焰的利昂娜",
		"companion_source_id": 8435 if choose_esther else 8444,
		"clear_stage": next_clear,
		"next_battle": "root_43",
	}


func apply_stage7_tuna_reward() -> Dictionary:
	stage7_tuna_speed_bonus = 1
	return {"stage7_tuna_speed_bonus": 1, "message": "食用了金枪鱼, 移动速度 + 1."}


func resolve_ending_type() -> int:
	if true_ending_progress >= 2 or ending_type == 2:
		return 2
	if not kiri_alive or ending_type == 1:
		return 1
	return 0


static func compute_stage10_settlement(profile: Dictionary, ending_override: int = -1) -> Dictionary:
	## Pure 1:1 port of DefineSprite_9614/frame_273/DoAction.as + DefineSprite_9613/frame_2/DoAction.as!
	var nan := int(profile.get("difficulty_nan", profile.get("nan", 0)))
	var crt := int(profile.get("crt", 0))
	var ending := ending_override if ending_override >= 0 else int(profile.get("ending_type", 0))
	var pama_gain := 2
	if nan == 3:
		pama_gain = 3
	elif nan >= 4:
		pama_gain = 4

	var unlocks := {
		"ending_type": ending,
		"ending_title": "隐藏结局" if ending == 2 else ("普通结局" if ending == 1 else "悲剧结局"),
		"ending_subtitle": "发现了魔剑的秘密" if ending == 2 else ("奸商和BOSS都死了" if ending == 1 else "没能杀死奸商"),
		"pama_gain": pama_gain,
		"pama_display_frame": 1 if pama_gain == 2 else (2 if pama_gain == 3 else 3),
		"unlock_slayer": (nan == 2 or nan == 3),
		"unlock_tower_of_death": (nan == 2 or nan == 3),
		"difficulty_level_new": 4 if (nan == 2 or nan == 3) else int(profile.get("difficulty_level", 0)),
		"tower_unlocked_new": 2 if (nan == 2 or nan == 3) else int(profile.get("tower_unlocked", 0)),
		"awakening_quest_unlocked": "",
		"daily_quest_4_completed": 0,
	}

	if (nan == 2 or nan == 3) and crt >= 0 and crt <= 3:
		unlocks["awakening_quest_unlocked"] = "awaken_%d_1" % (crt + 1)

	if nan == 3 and crt >= 0 and crt <= 3:
		var is_default_avatar := int(profile.get("avatar_id", 1)) == 1
		var is_naked := (
			int(profile.get("weapon_id", 0)) == 0
			and int(profile.get("necklace_id", 0)) == 0
			and int(profile.get("bracelet_id", 0)) == 0
			and int(profile.get("ring_id", 0)) == 0
		)
		if is_default_avatar and is_naked:
			unlocks["daily_quest_4_completed"] = crt + 1

	return unlocks
