class_name CompanionEffectNode
extends SourceEffectNode
## Standalone 25Hz companion & equipment effect prefab node.
## Loads SourceAnimation .tres and AudioStream files directly so this module
## requires zero edits to data/asset_catalog.json or battle.gd.

signal audio_triggered(alias: String, stream_path: String, offset_sec: float)
signal screen_darken_requested(active: bool)
signal player_heal_requested(amount: float)
signal enemy_hit_applied(enemy_id: String, damage: float, gravity: float, push_dx: float, tag: String)

const SFX_STREAMS := {
	"sfx_crt3_gugu": preload("res://assets/audio/companions/3_gugu.mp3"),
	"sfx_comp_garder_7514": preload("res://assets/audio/companions/7514.mp3"),
	"sfx_comp_garder_7523": preload("res://assets/audio/companions/7523.mp3"),
	"sfx_comp_garder_7548": preload("res://assets/audio/companions/7548.mp3"),
	"sfx_comp_garder_7553": preload("res://assets/audio/companions/7553.mp3"),
}

@export_group("Direct Standalone Assets")
@export var direct_animation: Resource
@export var chained_animations: Array[Resource] = []
@export var darken_frames := PackedInt32Array()
@export var heal_player_frame := 0
@export var heal_player_amount := 0.0
@export var heal_requires_grounded := true
@export var fred_storm_mode := false
@export var fred_hold_frame := 18
@export var fred_storm_duration := 148
@export var storm_visual_path := NodePath("StormVisual")

var _storm_visual: Node2D
var _storm_active := false
var _storm_frame := 0
var _storm_phase_index := -1
var _last_darken := false
var _standalone_mode := false
var _audio_events_log: Array[Dictionary] = []
var _hit_events_log: Array[Dictionary] = []


func _ready() -> void:
	_visual = get_node_or_null(visual_path) as Node2D
	_storm_visual = get_node_or_null(storm_visual_path) as Node2D
	if _visual != null and direct_animation != null and _visual.definition.is_empty():
		_visual.configure(direct_animation.to_runtime())
		_set_visual_frame(start_frame)
	if _storm_visual != null:
		_storm_visual.visible = false


func configure_standalone(dir: int = 1, extra: Dictionary = {}) -> void:
	battle = null
	owner_actor = null
	_standalone_mode = true
	facing = -1 if dir < 0 else 1
	extra_state = extra.duplicate(true)
	current_frame = start_frame
	finished = false
	_storm_active = false
	_storm_frame = 0
	_storm_phase_index = -1
	_last_darken = false
	_window_hits.clear()
	_audio_events_log.clear()
	_hit_events_log.clear()
	_visual = get_node_or_null(visual_path) as Node2D
	_storm_visual = get_node_or_null(storm_visual_path) as Node2D
	_apply_transform()
	_configure_visual()
	if _storm_visual != null:
		_storm_visual.visible = false
	_on_configured()


func _configure_visual() -> void:
	if _visual == null:
		return
	if direct_animation != null:
		_visual.configure(direct_animation.to_runtime())
		_set_visual_frame(current_frame)
		return
	super._configure_visual()


func get_audio_events_log() -> Array[Dictionary]:
	return _audio_events_log.duplicate(true)


func get_hit_events_log() -> Array[Dictionary]:
	return _hit_events_log.duplicate(true)


func step_tick() -> void:
	if _standalone_mode or battle == null:
		step_tick_standalone([], {}, null)
		return
	if finished:
		return
	_step_common(battle.enemies, _player_dict_from_battle(), battle.audio)


func step_tick_standalone(enemies: Array = [], player_state: Dictionary = {}, audio_node: Node = null) -> void:
	if finished:
		return
	_step_common(enemies, player_state, audio_node)


func _player_dict_from_battle() -> Dictionary:
	if battle == null or not is_instance_valid(owner_actor):
		return {}
	return {
		"actor": owner_actor,
		"grounded": not bool(owner_actor.get("airborne")),
		"position": owner_actor.position,
	}


func _step_common(enemies: Array, player_state: Dictionary, audio_node: Node) -> void:
	if fred_storm_mode and _storm_active:
		_step_fred_storm(enemies, audio_node)
		return

	_set_visual_frame(current_frame)
	_play_audio_direct(current_frame, audio_node)
	_update_darken_state(current_frame)
	_check_companion_hit_windows(current_frame, enemies)
	_check_heal_player(current_frame, player_state)

	if fred_storm_mode and current_frame == fred_hold_frame and _storm_frame == 0:
		_storm_active = true
		_storm_frame = 1
		if _storm_visual != null:
			_storm_visual.visible = true
		_sync_fred_storm_visual(_storm_frame)
		return

	if _advance_frame():
		if _last_darken:
			_last_darken = false
			screen_darken_requested.emit(false)
		finished = true


const FRED_STORM_HIT_TABLE := {
	# Original DefineSprite_10025 exact AS2 hit frames, damage sums, and gravity:
	23: {"damage": 130.0, "gravity": -15.0, "gacc_delta": 0.1}, # 30 + 100
	48: {"damage": 27.0, "gravity": -5.0, "gacc_delta": 0.1}, # 10 + 17
	57: {"damage": 10.0, "gravity": -5.0, "gacc_delta": 0.1},
	64: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	70: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	75: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	79: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	82: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	84: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	86: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	88: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	90: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	92: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	94: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	96: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	98: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	100: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	102: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	104: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	106: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	108: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	110: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	112: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	114: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1},
	116: {"damage": 10.0, "gravity": -4.0, "gacc_delta": 0.1, "darken": true},
	128: {"damage": 70.0, "gravity": -12.0, "gacc_delta": 0.1}, # 40 + 30
}

func _step_fred_storm(enemies: Array, _audio_node: Node) -> void:
	_sync_fred_storm_visual(_storm_frame)
	# Original DefineSprite_10028/frame_18: if (_root.적.공중.타격._currentframe == 2) _root.적.hp -= 3;
	_apply_fred_hitstun_f2_bonus(enemies)

	# Original DefineSprite_10025 exact 26-frame blade storm damage table (total 457 dmg)
	if FRED_STORM_HIT_TABLE.has(_storm_frame):
		var spec: Dictionary = FRED_STORM_HIT_TABLE[_storm_frame]
		if bool(spec.get("darken", false)) and not _last_darken:
			_last_darken = true
			screen_darken_requested.emit(true)
		var storm_rect := Rect2(-240.0, -240.0, 480.0, 280.0)
		var boxes := _world_rects([storm_rect])
		var win := {
			"damage": float(spec.damage),
			"gravity": float(spec.gravity),
			"gacc_delta": float(spec.get("gacc_delta", 0.1)),
			"push_px": 0.0,
			"shatter_freeze": true,
		}
		_apply_boxes_to_enemies(boxes, enemies, win, "fred_storm_%d" % _storm_frame, true)

	_storm_frame += 1
	if _storm_frame > fred_storm_duration:
		_storm_active = false
		if _last_darken:
			_last_darken = false
			screen_darken_requested.emit(false)
		if _storm_visual != null:
			_storm_visual.visible = false
		current_frame = fred_hold_frame + 1


func _apply_fred_hitstun_f2_bonus(enemies: Array) -> void:
	for target: Variant in enemies:
		if target is Dictionary:
			var ed := target as Dictionary
			if float(ed.get("hp", 0.0)) <= 0.0:
				continue
			if int(ed.get("hit_marker_frame", 0)) == 2:
				ed["hp"] = maxf(0.0, float(ed.hp) - 3.0)
				_hit_events_log.append({
					"frame": _storm_frame,
					"enemy_id": str(ed.get("id", ed.get("identifier", ""))),
					"damage": 3.0,
					"gravity": 0.0,
					"push_dx": 0.0,
					"tag": "fred_hitstun_f2",
				})
		elif battle != null and target is Node2D:
			var en := target as Node2D
			if float(en.get("hp")) <= 0.0:
				continue
			if int(en.get("hit_marker_frame")) == 2 and battle.has_method("deal_damage"):
				battle.deal_damage(owner_actor, en, 3.0, "fred_hitstun_f2", false)


func _sync_fred_storm_visual(frame_num: int) -> void:
	if _storm_visual == null or chained_animations.is_empty():
		return
	# Find which chained animation contains frame_num
	for idx in range(chained_animations.size()):
		var res: Resource = chained_animations[idx]
		if res == null:
			continue
		var runtime: Dictionary = res.to_runtime()
		var frames: Array = runtime.get("frames", [])
		if frames.is_empty():
			continue
		var lo := int(frames[0].source_frame)
		var hi := int(frames[frames.size() - 1].source_frame)
		if frame_num >= lo and frame_num <= hi:
			if _storm_phase_index != idx:
				_storm_phase_index = idx
				_storm_visual.configure(runtime)
			_storm_visual.set_source_frame(frame_num)
			return


func _update_darken_state(frame_num: int) -> void:
	if darken_frames.is_empty():
		return
	var should_darken := frame_num in darken_frames
	if should_darken != _last_darken:
		_last_darken = should_darken
		screen_darken_requested.emit(should_darken)


func _check_heal_player(frame_num: int, player_state: Dictionary) -> void:
	if heal_player_frame <= 0 or frame_num != heal_player_frame or heal_player_amount <= 0.0:
		return
	var grounded := bool(player_state.get("grounded", true))
	if heal_requires_grounded and not grounded:
		return
	if player_state.has("hp") and player_state.has("max_hp"):
		player_state["hp"] = minf(float(player_state["max_hp"]), float(player_state["hp"]) + heal_player_amount)
	elif battle != null and is_instance_valid(owner_actor):
		var cur_hp := float(owner_actor.get("hp"))
		var max_hp := float(owner_actor.get("max_hp"))
		if max_hp > 0.0:
			owner_actor.set("hp", minf(max_hp, cur_hp + heal_player_amount))
	player_heal_requested.emit(heal_player_amount)


func _play_audio_direct(frame_num: int, audio_node: Node) -> void:
	for cue: Dictionary in audio_cues:
		if int(cue.get("frame", -1)) != frame_num:
			continue
		var req_flag := str(cue.get("require_extra_flag", ""))
		if not req_flag.is_empty() and not bool(extra_state.get(req_flag, false)):
			continue
		var alias := str(cue.get("sound", ""))
		var offset := float(cue.get("offset", 0.0))
		if alias.is_empty():
			continue
		var stream: AudioStream = SFX_STREAMS.get(alias) as AudioStream
		var stream_path := stream.resource_path if stream != null else ""
		_audio_events_log.append({
			"frame": frame_num,
			"sound": alias,
			"stream_path": stream_path,
			"offset": offset,
		})
		if audio_node != null:
			if stream != null and audio_node.has_method("play_stream"):
				audio_node.play_stream(stream, offset, alias)
			elif audio_node.has_method("play_sfx"):
				audio_node.play_sfx(alias, offset)
		audio_triggered.emit(alias, stream_path, offset)


func _check_companion_hit_windows(frame_num: int, enemies: Array) -> void:
	for wi in range(hit_windows.size()):
		var win: Dictionary = hit_windows[wi]
		var f0 := int(win.get("from", 1))
		var f1 := int(win.get("until", f0))
		if frame_num < f0 or frame_num > f1:
			continue
		var interval := int(win.get("tick_interval", 1))
		if interval > 1 and (frame_num - f0) % interval != 0:
			continue
		var boxes := _world_rects(win.get("rects", []))
		if boxes.is_empty():
			continue
		if battle != null and battle.has_method("add_active_box"):
			for b: Rect2 in boxes:
				battle.add_active_box(b)
		var once_win := bool(win.get("once_per_window", true))
		_apply_boxes_to_enemies(boxes, enemies, win, str(wi), once_win)


func _apply_boxes_to_enemies(boxes: Array[Rect2], enemies: Array, win: Dictionary, win_key: String, once_win: bool) -> void:
	if not _window_hits.has(win_key):
		_window_hits[win_key] = {}
	var hit_map: Dictionary = _window_hits[win_key]
	for target: Variant in enemies:
		var enemy_id := ""
		var enemy_hp := 0.0
		var enemy_rect := Rect2()
		var is_dict := target is Dictionary
		if is_dict:
			var ed := target as Dictionary
			enemy_id = str(ed.get("id", ed.get("identifier", "")))
			enemy_hp = float(ed.get("hp", 0.0))
			var raw_rect: Variant = ed.get("rect", Rect2())
			enemy_rect = raw_rect if raw_rect is Rect2 else Rect2(float(ed.get("x", 0.0)) - 25.0, float(ed.get("y", 0.0)) - 80.0, 50.0, 80.0)
		elif target is Node2D:
			var en := target as Node2D
			enemy_id = str(en.get("identifier"))
			enemy_hp = float(en.get("hp"))
			enemy_rect = en.hurt_rect() if en.has_method("hurt_rect") else Rect2(en.position - Vector2(25.0, 80.0), Vector2(50.0, 80.0))
		else:
			continue

		if enemy_hp <= 0.0:
			continue
		if once_win and hit_map.has(enemy_id):
			continue
		if not _any_box_overlaps(boxes, enemy_rect):
			continue
		if once_win:
			hit_map[enemy_id] = true

		var dmg := float(win.get("damage", 0.0))
		var grav := float(win.get("gravity", 0.0))
		var push_px := float(win.get("push_px", 0.0)) * float(facing)
		var tag := effect_kind if not effect_kind.is_empty() else "companion_effect"
		if is_dict:
			var ed := target as Dictionary
			if bool(ed.get("frozen", false)) and bool(win.get("shatter_freeze", false)):
				ed["frozen"] = false
				ed["freeze_shattered"] = true
			if dmg > 0.0:
				ed["hp"] = maxf(0.0, float(ed.get("hp", 0.0)) - dmg)
			if not is_zero_approx(grav):
				ed["gravity"] = grav
				ed["airborne"] = true
			if not is_zero_approx(push_px):
				ed["x"] = float(ed.get("x", 0.0)) + push_px
				if ed.has("rect") and ed["rect"] is Rect2:
					var r: Rect2 = ed["rect"]
					ed["rect"] = Rect2(r.position + Vector2(push_px, 0.0), r.size)
		elif battle != null and target is Node2D:
			var en := target as Node2D
			if bool(en.get("frozen")) and bool(win.get("shatter_freeze", false)) and battle.has_method("frozen_hit"):
				battle.frozen_hit(en, int(win.get("freeze_seek", 5)))
			elif not is_zero_approx(grav) and battle.has_method("lift_target"):
				battle.lift_target(owner_actor, en, grav, tag, true)
			if dmg > 0.0 and battle.has_method("deal_damage"):
				battle.deal_damage(owner_actor, en, dmg, tag, false)
			if not is_zero_approx(push_px) and battle.has_method("shift_actor_x"):
				battle.shift_actor_x(en, push_px)

		_hit_events_log.append({
			"frame": _storm_frame if _storm_active else current_frame,
			"enemy_id": enemy_id,
			"damage": dmg,
			"gravity": grav,
			"push_dx": push_px,
			"tag": tag,
		})
		enemy_hit_applied.emit(enemy_id, dmg, grav, push_px, tag)


func _any_box_overlaps(boxes: Array[Rect2], target_rect: Rect2) -> bool:
	for b: Rect2 in boxes:
		if b.intersects(target_rect):
			return true
	return false
