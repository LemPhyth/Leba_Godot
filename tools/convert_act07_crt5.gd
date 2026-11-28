extends SceneTree
## Explicit, additive first conversion for CRT5 (Launcher / 枪炮师).
## Generates standalone scene-authored effect prefabs under scenes/effects/crt5/,
## native actor scene scenes/actors/crt5.tscn (with Overlays, Marker2D SpawnPoints,
## and Crt5Controller node), and authored .tres resources under content/.
## Never modifies existing crt_0..crt_4 resources.

const Convert = preload("res://tools/content_conversion.gd")
const Component = preload("res://scripts/content/component_definition.gd")
const SourceSpriteScript = preload("res://scripts/combat/source_sprite.gd")
const ActionPreviewScript = preload("res://scripts/content/action_preview.gd")
const CombatantScript = preload("res://scripts/combat/combatant.gd")
const SourceEffectScript = preload("res://scripts/combat/effects/source_effect_node.gd")
const TrackedProjectileScript = preload("res://scripts/combat/effects/tracked_projectile_effect.gd")
const QuantumBombScript = preload("res://scripts/combat/effects/quantum_bomb_effect.gd")
const ExtruderOrbScript = preload("res://scripts/combat/effects/extruder_orb_effect.gd")
const SatelliteBeamScript = preload("res://scripts/combat/effects/satellite_beam_effect.gd")
const SteyrStickyScript = preload("res://scripts/combat/effects/steyr_sticky_effect.gd")
const Crt5ControllerScript = preload("res://scripts/combat/adapters/crt5_controller.gd")

const RULES_PATH := "res://data/act07_crt5_rules.json"
const PLAN_PATH := "res://data/act07_crt5_import.json"

var helper := Convert.new()
var assets: Dictionary
var rules: Dictionary
var plan: Dictionary
var actions: Dictionary = {}
var sounds_by_source: Dictionary = {}
var sounds_by_alias: Dictionary = {}
var animation_resources: Dictionary = {}
var effect_scenes: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if "--convert-crt5" not in OS.get_cmdline_user_args():
		push_error("CRT5 conversion requires explicit --convert-crt5; no files written")
		quit(2)
		return
	assets = _read_json("res://data/asset_catalog.json")
	rules = _read_json(RULES_PATH)
	plan = _read_json(PLAN_PATH)
	if not _preflight():
		quit(1)
		return
	_prepare_sounds()
	for key: String in assets.animations:
		if key.begins_with("crt5_") or key == "hud_crt5_cutin":
			animation_resources[key] = helper.animation(key, assets)
	for id: String in rules.actions:
		_build_action(id, rules.actions[id])
	_build_effect_prefabs()
	var visuals := _build_visuals_component()
	var actor_packed := _build_actor_scene()

	var character := Convert.Character.new()
	character.identifier = "crt_5"
	character.title = "角色编号 5"
	character.source_crt = 5
	character.move_per_tick = float(rules.movement.static_normal_total)
	character.actor_scene = actor_packed
	character.components = [visuals]
	for id: String in actions:
		character.actions.append(actions[id])
	character.extra = {
		"source_profile": rules.default_profile.duplicate(true),
		"source_equipment_character_id": "crt_3",
		"body_geometry_key": "act07_crt5_body",
		"movement_parent_start": 178,
		"movement_parent_end": 178,
		"death_settlement_frame": 25,
		"hit_fx_animation": "player_hit_fx",
		"crt5_overlays": rules.overlays.duplicate(true),
		"crt5_gaebolg_placements": rules.world_effects.gaebolg_punch.root_placements.duplicate(true),
		"skill_slot_actions": {
			"a": "skill_a", "s": "skill_s", "d": "skill_d", "f": "skill_f",
			"g": "skill_g", "h": "skill_h", "q": "skill_q", "w": "skill_w",
			"e": "skill_e", "r": "skill_r", "t": "skill_t", "y": "skill_y",
			"v": "skill_v", "z": "skill_z", "space": "skill_space",
		},
	}
	character.source = "Original CRT5 Launcher: 6732 parents 178..209, 4391 page 6, 2728 page 7 (shared CRT3 jewelry family); scene-first prefabs in scenes/effects/crt5/ and scenes/actors/crt5.tscn."
	helper.save_new(character, "res://content/characters/crt_5.tres")
	print("ACT07_CRT5_CONVERT actions=", actions.size(), " prefabs=", effect_scenes.size(), " animations=", animation_resources.size(), " sounds=", sounds_by_alias.size())
	quit(0)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing CRT5 conversion input: " + path)
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Dictionary:
		push_error("Invalid CRT5 conversion JSON: " + path)
		return {}
	return value


func _preflight() -> bool:
	var failures: Array[String] = []
	if assets.is_empty() or rules.is_empty() or plan.is_empty():
		return false
	for key: String in ["actions", "overlays", "world_effects", "source_audio", "body", "movement", "default_profile"]:
		if not rules.has(key):
			failures.append("Rules field missing: " + key)
	if not assets.source_geometry.has("act07_crt5_body"):
		failures.append("Catalog missing source_geometry.act07_crt5_body")
	if not assets.source_geometry.has("battle_hud_crt5"):
		failures.append("Catalog missing source_geometry.battle_hud_crt5")
	for anim_dict: Dictionary in [plan.get("ACT07_ANIMATIONS", {}), plan.get("extended_animations", {})]:
		for key: String in anim_dict:
			if not assets.animations.has(key):
				failures.append("Catalog animation missing: " + key)
				continue
			var tex_path: String = str(assets.animations[key].texture)
			if not ResourceLoader.exists(tex_path) or not load(tex_path) is Texture2D:
				failures.append("Animation texture not imported: " + tex_path)
	for sid: String in rules.source_audio:
		for ev: Dictionary in rules.source_audio[sid]:
			var alias := str(ev.alias)
			if not assets.audio.sfx.has(alias) or not assets.audio_events.has(alias):
				failures.append("Sound alias missing: " + alias)
				continue
			var spath := str(assets.audio.sfx[alias])
			if not ResourceLoader.exists(spath) or not load(spath) is AudioStream:
				failures.append("Sound not imported as AudioStream: " + spath + " (" + alias + ")")
	for issue: String in failures:
		push_error(issue)
	return failures.is_empty()


func _prepare_sounds() -> void:
	for sid: String in rules.source_audio:
		var rows: Array = []
		for src: Dictionary in rules.source_audio[sid]:
			var alias := str(src.alias)
			var value: Dictionary = assets.audio_events[alias].duplicate(true)
			value.merge({
				"kind": "sound",
				"frame": int(src.source_frame),
				"sound": alias,
				"offset": float(value.get("in_point_samples_44100", 0)) / 44100.0,
				"audio_stream": load(str(assets.audio.sfx[alias])),
				"source_id": int(src.instance_clock),
			}, true)
			rows.append(value)
			sounds_by_alias[alias] = value
		sounds_by_source[sid] = rows


func _audio_cues_for(sid_key: String) -> Array[Dictionary]:
	var cues: Array[Dictionary] = []
	for row: Dictionary in sounds_by_source.get(sid_key, []):
		cues.append({
			"frame": int(row.frame),
			"sound": str(row.sound),
			"offset": float(row.offset),
		})
	return cues


func _rect_array(raw_list: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for raw: Variant in raw_list:
		if raw is Array and raw.size() >= 4:
			out.append(Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3])))
	return out


func _shake_dict(raw_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in raw_map:
		var v: Array = raw_map[k]
		out[k] = Vector2(float(v[0]), float(v[1]))
	return out


func _matrix(values: Array) -> Transform2D:
	return Transform2D(Vector2(float(values[0]), float(values[1])), Vector2(float(values[2]), float(values[3])), Vector2(float(values[4]), float(values[5])))


func _build_action(id: String, source: Dictionary) -> void:
	var row := source.duplicate(true)
	var seq: Array = []
	for f: Variant in row.sequence:
		seq.append(int(f))
	row.sequence = seq
	row.source = "Original 6732 parent %d / sprite %d; %s.actions.%s" % [int(row.source_parent), int(row.source_id), RULES_PATH, id]
	row.events = []
	for ev: Dictionary in source.get("events", []):
		var copy := ev.duplicate(true)
		copy.frame = int(copy.frame)
		row.events.append(copy)
	# Direct sprite StartSounds
	for sound: Dictionary in sounds_by_source.get(str(int(row.source_id)), []):
		if int(sound.frame) not in seq:
			continue
		var copy := sound.duplicate(true)
		copy.erase("audio_stream")
		row.events.append(copy)
	# Nested bust / spray sounds authored directly onto the ActionDefinition
	for nested: Dictionary in source.get("nested_audio", []):
		var alias := str(nested.alias)
		if not sounds_by_alias.has(alias):
			continue
		var src_sound: Dictionary = sounds_by_alias[alias]
		var copy := src_sound.duplicate(true)
		copy.erase("audio_stream")
		copy.frame = int(nested.source_frame)
		row.events.append(copy)
	row.erase("nested_audio")
	row.windows = _build_windows(source)
	actions[id] = helper.action(id, row, assets, "res://content/actions/crt5/" + id + ".tres")


func _build_windows(action: Dictionary) -> Array:
	var result: Array = []
	var parent_tx := _matrix(action.parent_matrix)
	var seq := PackedInt32Array(action.sequence)
	for spec: Dictionary in action.get("windows", []):
		var rule: Dictionary = spec.default_rule
		for f: int in range(int(spec.from), int(spec.until) + 1):
			if not seq.has(f):
				continue
			var rects: Array = []
			for raw: Array in spec.get("local_rects_by_source_frame", {}).get(str(f), spec.get("local_rects", [])):
				rects.append(parent_tx * Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3])))
			result.append({
				"from": f,
				"until": f,
				"kind": str(spec.kind),
				"local_rects": rects,
				"damage": float(rule.get("damage", 0.0)),
				"gravity": float(rule.get("gravity", -5.0)),
				"once_per_action": bool(rule.get("once_per_window", false)),
				"source_helper": int(spec.helper_source_id),
				"source_depth": int(spec.source_depth),
				"source_frame": f,
				"source_birth_frame": int(spec.from),
				"source_rule": rule.duplicate(true),
			})
	return result


func _make_visual_child(parent: Node, owner: Node, label: String, anim_key: String) -> Node2D:
	var vis := Node2D.new()
	vis.set_script(SourceSpriteScript)
	helper.add(parent, vis, owner, label)
	if animation_resources.has(anim_key):
		vis.source_animation = animation_resources[anim_key]
	return vis


func _pack_effect(root: Node2D, key: String) -> PackedScene:
	var path := "res://scenes/effects/crt5/" + key + ".tscn"
	var packed := helper.pack_new(root, path)
	effect_scenes[key] = packed
	return packed


func _build_effect_prefabs() -> void:
	var we: Dictionary = rules.world_effects

	# 1. Cannonball (303 + 297 + 301)
	var cb := Node2D.new()
	cb.name = "Cannonball"
	cb.set_script(TrackedProjectileScript)
	cb.effect_kind = "cannonball"
	cb.source_id = 303
	cb.projectile_mode = "cannonball"
	cb.charge_frames = int(we.cannonball.charge_frames)
	cb.track_matrices = we.cannonball.charged_track.duplicate(true)
	cb.secondary_track_matrices = we.cannonball.uncharged_track.duplicate(true)
	cb.projectile_rects = _rect_array(we.cannonball.shot_rect)
	cb.blast_rects = _rect_array(we.cannonball.blast_rects)
	cb.blast_damage = float(we.cannonball.blast_damage)
	cb.blast_gravity = float(we.cannonball.blast_gravity)
	cb.contact_gravity = float(we.cannonball.contact_gravity)
	cb.audio_cues = _audio_cues_for("303")
	_make_visual_child(cb, cb, "ChargeVisual", "crt5_cannonball_charge")
	var cb_shot := _make_visual_child(cb, cb, "ShotVisual", "crt5_cannonball_shot")
	cb_shot.visible = false
	var cb_blast := _make_visual_child(cb, cb, "BlastVisual", "crt5_cannonball_blast")
	cb_blast.visible = false
	_pack_effect(cb, "cannonball")

	# 2. Steyr Rocket (788)
	var sr := Node2D.new()
	sr.name = "SteyrRocket"
	sr.set_script(TrackedProjectileScript)
	sr.effect_kind = "steyr_rocket"
	sr.source_id = 788
	sr.duration_frames = int(we.steyr_rocket.duration)
	sr.animation_key = "crt5_steyr_rocket"
	sr.projectile_mode = "steyr"
	sr.track_matrices = we.steyr_rocket.track.duplicate(true)
	sr.projectile_rects = _rect_array(we.steyr_rocket.hit_rects)
	_make_visual_child(sr, sr, "Visual", "crt5_steyr_rocket")
	_pack_effect(sr, "steyr_rocket")

	# 3. Steyr Sticky Bomb (4021 f66..96 + 3x 428)
	var ss := Node2D.new()
	ss.name = "SteyrSticky"
	ss.set_script(SteyrStickyScript)
	ss.effect_kind = "steyr_sticky"
	ss.source_id = 4021
	ss.start_frame = int(we.steyr_sticky.start_frame)
	ss.duration_frames = int(we.steyr_sticky.end_frame) - int(we.steyr_sticky.start_frame) + 1
	ss.flip_with_facing = false
	ss.initial_damage = float(we.steyr_sticky.initial_damage)
	ss.initial_gravity = float(we.steyr_sticky.initial_gravity)
	ss.initial_push = float(we.steyr_sticky.initial_push)
	ss.blast_frame = int(we.steyr_sticky.blast_frame)
	ss.blast_damage = float(we.steyr_sticky.blast_damage)
	ss.blast_gravity = float(we.steyr_sticky.blast_gravity)
	ss.blast_rects = _rect_array(we.steyr_sticky.blast_rects)
	ss.audio_cues = _audio_cues_for("4021_sticky")
	var bursts: Array = we.steyr_sticky.visual_bursts
	for i in range(bursts.size()):
		var b := _make_visual_child(ss, ss, "Burst%d" % (i + 1), "crt5_steyr_sticky")
		b.position = Vector2(float(bursts[i].offset[0]), float(bursts[i].offset[1]))
		b.visible = false
	_pack_effect(ss, "steyr_sticky")

	# 4 & 5. Gatling bullets (1270 horizontal, 1324 diagonal)
	for pair: Array in [["gatling_bullet", "GatlingBullet", "crt5_gatling_bullet"], ["gatling_bullet_diag", "GatlingBulletDiag", "crt5_gatling_bullet_diag"]]:
		var cfg: Dictionary = we[pair[0]]
		var gb := Node2D.new()
		gb.name = pair[1]
		gb.set_script(TrackedProjectileScript)
		gb.effect_kind = pair[0]
		gb.source_id = int(cfg.source_id)
		gb.duration_frames = int(cfg.duration)
		gb.animation_key = pair[2]
		gb.projectile_mode = "gatling"
		gb.track_matrices = cfg.track.duplicate(true)
		gb.projectile_rects = _rect_array(cfg.hit_rects)
		gb.contact_gravity = float(cfg.gravity)
		_make_visual_child(gb, gb, "Visual", pair[2])
		_pack_effect(gb, pair[0])

	# 6. Flame End (175)
	var fe := Node2D.new()
	fe.name = "FlameEnd"
	fe.set_script(SourceEffectScript)
	fe.effect_kind = "flame_end"
	fe.source_id = 175
	fe.duration_frames = int(we.flame_end.duration)
	fe.animation_key = "crt5_flame_end"
	var fe_wins: Array[Dictionary] = [{
		"from": 1, "until": int(we.flame_end.duration),
		"rects": _rect_array(we.flame_end.hit_rects),
		"damage": float(we.flame_end.damage),
		"gravity": float(we.flame_end.gravity),
		"marker_seek": 2,
		"once_per_window": false,
		"tick_interval": 4,
		"fire_fx": true,
	}]
	fe.hit_windows = fe_wins
	_make_visual_child(fe, fe, "Visual", "crt5_flame_end")
	_pack_effect(fe, "flame_end")

	# 7. Ice End (176)
	var ie := Node2D.new()
	ie.name = "IceEnd"
	ie.set_script(SourceEffectScript)
	ie.effect_kind = "ice_end"
	ie.source_id = 176
	ie.duration_frames = int(we.ice_end.duration)
	ie.animation_key = "crt5_ice_end"
	var ie_wins: Array[Dictionary] = [{
		"from": 1, "until": int(we.ice_end.duration),
		"rects": _rect_array(we.ice_end.hit_rects),
		"damage": float(we.ice_end.damage),
		"gravity": float(we.ice_end.gravity),
		"marker_seek": 2,
		"once_per_window": false,
		"tick_interval": 4,
		"freeze": true,
	}]
	ie.hit_windows = ie_wins
	_make_visual_child(ie, ie, "Visual", "crt5_ice_end")
	_pack_effect(ie, "ice_end")

	# 8. Fire Hit FX (586 + nested 585 audio)
	var fh := Node2D.new()
	fh.name = "FireHitFx"
	fh.set_script(SourceEffectScript)
	fh.effect_kind = "fire_hit_fx"
	fh.source_id = 586
	fh.duration_frames = int(we.fire_hit_fx.duration)
	fh.flip_with_facing = false
	fh.animation_key = "crt5_fire_hit_fx"
	fh.audio_cues = _audio_cues_for("585")
	_make_visual_child(fh, fh, "Visual", "crt5_fire_hit_fx")
	_pack_effect(fh, "fire_hit_fx")

	# 9 & 10. Normal Laser (1192) & Charged Laser (1323)
	for pair: Array in [["laser_normal", "LaserNormal", "crt5_laser_normal"], ["laser_charged", "LaserCharged", "crt5_laser_charged"]]:
		var cfg: Dictionary = we[pair[0]]
		var lz := Node2D.new()
		lz.name = pair[1]
		lz.set_script(SourceEffectScript)
		lz.effect_kind = pair[0]
		lz.source_id = int(cfg.source_id)
		lz.duration_frames = int(cfg.duration)
		lz.scale_multiplier = Vector2(float(cfg.scale[0]), float(cfg.scale[1]))
		lz.animation_key = pair[2]
		var lz_wins: Array[Dictionary] = [{
			"from": int(cfg.hit_frames[0]), "until": int(cfg.hit_frames[1]),
			"rects": _rect_array(cfg.hit_rects),
			"damage": float(cfg.damage),
			"gravity": float(cfg.gravity),
			"marker_seek": 2,
			"once_per_window": true,
			"shock": bool(cfg.shock),
			"buff_stun_chance": float(cfg.buff_stun_chance),
		}]
		lz.hit_windows = lz_wins
		lz.push_frames = PackedInt32Array([int(cfg.push_frames[0]), int(cfg.push_frames[1])])
		lz.push_speed = float(cfg.push_speed)
		lz.push_away_from_owner = true
		if cfg.has("shakes"):
			lz.shake_offsets = _shake_dict(cfg.shakes)
		_make_visual_child(lz, lz, "Visual", pair[2])
		_pack_effect(lz, pair[0])

	# 11. Laser Dust (982)
	var ld := Node2D.new()
	ld.name = "LaserDust"
	ld.set_script(SourceEffectScript)
	ld.effect_kind = "laser_dust"
	ld.source_id = 982
	ld.duration_frames = int(we.laser_dust.duration)
	ld.animation_key = "crt5_laser_dust"
	_make_visual_child(ld, ld, "Visual", "crt5_laser_dust")
	_pack_effect(ld, "laser_dust")

	# 12 & 13. Stinger Far (372) & Stinger Near (800)
	for pair: Array in [["stinger_far", "StingerFar", "crt5_stinger_far", "372"], ["stinger_near", "StingerNear", "crt5_stinger_near", "800"]]:
		var cfg: Dictionary = we[pair[0]]
		var st := Node2D.new()
		st.name = pair[1]
		st.set_script(SourceEffectScript)
		st.effect_kind = pair[0]
		st.source_id = int(cfg.source_id)
		st.duration_frames = int(cfg.duration)
		st.animation_key = pair[2]
		var wins: Array[Dictionary] = [{
			"from": int(cfg.mid_hit_frames[0]), "until": int(cfg.mid_hit_frames[1]),
			"rects": _rect_array(cfg.mid_hit_rects),
			"damage": float(cfg.mid_damage),
			"gravity": float(cfg.mid_gravity),
			"marker_seek": 2,
			"once_per_window": true,
		}]
		for bf: Variant in cfg.blast_frames:
			wins.append({
				"from": int(bf), "until": int(bf) + 1,
				"rects": _rect_array(cfg.blast_rects),
				"damage": float(cfg.blast_damage),
				"gravity": float(cfg.blast_gravity),
				"marker_seek": 2,
				"once_per_window": true,
			})
		st.hit_windows = wins
		st.shake_offsets = _shake_dict(cfg.shakes)
		st.audio_cues = _audio_cues_for(pair[3])
		_make_visual_child(st, st, "Visual", pair[2])
		_pack_effect(st, pair[0])

	# 14. Quantum Bomb (1104)
	var qb_cfg: Dictionary = we.quantum_bomb
	var qb := Node2D.new()
	qb.name = "QuantumBomb"
	qb.set_script(QuantumBombScript)
	qb.effect_kind = "quantum_bomb"
	qb.source_id = 1104
	qb.duration_frames = int(qb_cfg.duration)
	qb.animation_key = "crt5_quantum_bomb"
	qb.aim_speed = float(qb_cfg.aim_speed)
	qb.aim_timeout_ticks = int(qb_cfg.aim_timeout)
	var qb_wins: Array[Dictionary] = [
		{
			"from": int(qb_cfg.drop_hit_frames[0]), "until": int(qb_cfg.drop_hit_frames[1]),
			"rects": _rect_array(qb_cfg.drop_hit_rects),
			"damage": float(qb_cfg.drop_damage),
			"gravity": float(qb_cfg.drop_gravity),
			"marker_seek": 2,
			"once_per_window": true,
		},
		{
			"from": int(qb_cfg.blast_frames[0]), "until": int(qb_cfg.blast_frames[1]),
			"rects": _rect_array(qb_cfg.blast_rects),
			"damage": float(qb_cfg.blast_damage),
			"gravity": float(qb_cfg.blast_gravity),
			"marker_seek": 2,
			"once_per_window": true,
			"shock": bool(qb_cfg.shock),
		},
	]
	qb.hit_windows = qb_wins
	qb.shake_offsets = _shake_dict(qb_cfg.shakes)
	qb.audio_cues = _audio_cues_for("1104")
	var screen_mat: Material = load("res://shaders/flash_screen_blend.tres")
	var add_mat: Material = load("res://shaders/flash_add_blend.tres")
	_make_visual_child(qb, qb, "Visual", "crt5_quantum_bomb")
	var qb_crater := _make_visual_child(qb, qb, "GroundCrater", "crt5_quantum_crater")
	qb_crater.position = Vector2(-36.1, -8.0)
	qb_crater.visible = false
	var qb_dome := _make_visual_child(qb, qb, "BlastDome", "crt5_quantum_dome")
	qb_dome.position = Vector2(11.05, 22.4)
	qb_dome.scale = Vector2(0.8769226, 0.8769226)
	qb_dome.material = screen_mat
	qb_dome.visible = false
	var qb_puddle := _make_visual_child(qb, qb, "GroundPuddle", "crt5_quantum_puddle")
	qb_puddle.position = Vector2(7.05, 42.35)
	qb_puddle.scale = Vector2(0.44747925, 0.38853455)
	qb_puddle.material = add_mat
	qb_puddle.visible = false
	var qb_cloud := _make_visual_child(qb, qb, "BlastCloud", "crt5_quantum_cloud")
	qb_cloud.position = Vector2(-1.25, 15.9)
	qb_cloud.scale = Vector2(1.2789764, 1.2789764)
	qb_cloud.material = screen_mat
	qb_cloud.visible = false
	_pack_effect(qb, "quantum_bomb")

	# 15. Extruder Orb (430)
	var ex_cfg: Dictionary = we.extruder_orb
	var ex := Node2D.new()
	ex.name = "ExtruderOrb"
	ex.set_script(ExtruderOrbScript)
	ex.effect_kind = "extruder_orb"
	ex.source_id = 430
	ex.duration_frames = 156
	ex.scale_multiplier = Vector2(float(ex_cfg.scale[0]), float(ex_cfg.scale[1]))
	ex.animation_key = "crt5_extruder_orb"
	ex.charge_stop_frame = int(ex_cfg.charge_stop_frame)
	ex.charge_timeout_ticks = int(ex_cfg.charge_timeout)
	ex.flight_speed = float(ex_cfg.flight_speed)
	ex.grab_rects = _rect_array(ex_cfg.grab_rects)
	ex.anchor_offset = Vector2(float(ex_cfg.anchor_offset[0]), float(ex_cfg.anchor_offset[1]))
	ex.tier1_damage = float(ex_cfg.branches.tier1.damage)
	ex.tier2_damage = float(ex_cfg.branches.tier2.damage)
	ex.tier3_damage = float(ex_cfg.branches.tier3.damage)
	ex.tier_hit_rects = {
		"tier1": _rect_array(ex_cfg.hit_rects.tier1),
		"tier2": _rect_array(ex_cfg.hit_rects.tier2),
		"tier3": _rect_array(ex_cfg.hit_rects.tier3),
	}
	ex.audio_cues = _audio_cues_for("430")
	_make_visual_child(ex, ex, "Visual", "crt5_extruder_orb")
	_pack_effect(ex, "extruder_orb")

	# 16. Satellite Scorch (801)
	var sc := Node2D.new()
	sc.name = "SatelliteScorch"
	sc.set_script(SourceEffectScript)
	sc.effect_kind = "satellite_scorch"
	sc.source_id = 801
	sc.duration_frames = int(we.satellite_scorch.duration)
	sc.flip_with_facing = false
	sc.animation_key = "crt5_y_scorch"
	_make_visual_child(sc, sc, "Visual", "crt5_y_scorch")
	var scorch_packed := _pack_effect(sc, "satellite_scorch")

	# 17. Satellite Caller (1074 - audio carrier)
	var caller := Node2D.new()
	caller.name = "SatelliteCaller"
	caller.set_script(SourceEffectScript)
	caller.effect_kind = "satellite_caller"
	caller.source_id = 1074
	caller.duration_frames = 21
	caller.flip_with_facing = false
	caller.animation_key = "crt5_y_caller"
	caller.audio_cues = _audio_cues_for("1074")
	_make_visual_child(caller, caller, "Visual", "crt5_y_caller")
	_pack_effect(caller, "satellite_caller")

	# 18. Satellite Beam (1070 + 1054 + 1062 + 3x 1067 + 1069)
	var sb_cfg: Dictionary = we.satellite_beam
	var sb := Node2D.new()
	sb.name = "SatelliteBeam"
	sb.set_script(SatelliteBeamScript)
	sb.effect_kind = "satellite_beam"
	sb.source_id = 1070
	sb.flip_with_facing = false
	sb.aim_frames = int(sb_cfg.aim_frames)
	sb.aim_speed = float(sb_cfg.aim_speed)
	sb.beam_duration_ticks = int(sb_cfg.beam_duration)
	sb.track_speed = float(sb_cfg.track_speed)
	sb.beam_damage = float(sb_cfg.beam_damage)
	sb.beam_gravity = float(sb_cfg.beam_gravity)
	sb.beam_hit_rects_a = _rect_array(sb_cfg.beam_hit_rects_a)
	sb.beam_hit_rects_b = _rect_array(sb_cfg.beam_hit_rects_b)
	sb.scorch_scene = scorch_packed
	sb.end_frames = int(sb_cfg.end_frames)
	_make_visual_child(sb, sb, "AimVisual", "crt5_y_aim")
	var beam_v := _make_visual_child(sb, sb, "BeamLoop", "crt5_y_beam")
	beam_v.position = Vector2(float(sb_cfg.beam_offset[0]), float(sb_cfg.beam_offset[1]))
	beam_v.visible = false
	var flash_v := _make_visual_child(sb, sb, "ImpactFlash", "crt5_y_flash")
	flash_v.transform = _matrix(sb_cfg.flash_matrix)
	flash_v.visible = false
	var spark_names := ["SparkLeft", "SparkRight", "SparkCenter"]
	for i in range(mini(spark_names.size(), sb_cfg.sparks.size())):
		var sp_v := _make_visual_child(sb, sb, spark_names[i], "crt5_y_spark")
		sp_v.transform = _matrix(sb_cfg.sparks[i])
		sp_v.visible = false
	var fade_v := _make_visual_child(sb, sb, "FadeOut", "crt5_y_end")
	fade_v.position = Vector2(float(sb_cfg.end_offset[0]), float(sb_cfg.end_offset[1]))
	fade_v.visible = false
	_pack_effect(sb, "satellite_beam")

	# 19. Gaebolg Punch (4517)
	var gp_cfg: Dictionary = we.gaebolg_punch
	var gp := Node2D.new()
	gp.name = "GaebolgPunch"
	gp.set_script(SourceEffectScript)
	gp.effect_kind = "gaebolg_punch"
	gp.source_id = 4517
	gp.start_frame = int(gp_cfg.start_frame)
	gp.duration_frames = int(gp_cfg.end_frame) - int(gp_cfg.start_frame) + 1
	gp.flip_with_facing = false
	gp.animation_key = "crt5_gaebolg_punch"
	gp.actor_return_frame = int(gp_cfg.return_actor_frame)
	gp.actor_return_action = "idle"
	gp.push_frames = PackedInt32Array([int(gp_cfg.push_frames[0]), int(gp_cfg.push_frames[1])])
	gp.push_speed = float(gp_cfg.push_speed)
	var gp_wins: Array[Dictionary] = []
	for f: int in range(int(gp_cfg.hit_frames[0]), int(gp_cfg.hit_frames[1]) + 1):
		var frame_rects: Array = gp_cfg.hit_rects.get(str(f), [])
		if frame_rects.is_empty():
			continue
		gp_wins.append({
			"from": f, "until": f,
			"rects": _rect_array(frame_rects),
			"damage": float(gp_cfg.damage),
			"gravity": float(gp_cfg.gravity),
			"marker_seek": 2,
			"once_per_window": true,
		})
	gp.hit_windows = gp_wins
	gp.audio_cues = _audio_cues_for("4517")
	_make_visual_child(gp, gp, "Visual", "crt5_gaebolg_punch")
	_pack_effect(gp, "gaebolg_punch")

	# 20 & 21. Slide Dust Right (1023) & Left (593)
	for pair: Array in [["slide_dust_right", "SlideDustRight", "crt5_slide_dust_right", 1023], ["slide_dust_left", "SlideDustLeft", "crt5_slide_dust_left", 593]]:
		var sd := Node2D.new()
		sd.name = pair[1]
		sd.set_script(SourceEffectScript)
		sd.effect_kind = pair[0]
		sd.source_id = int(pair[3])
		sd.duration_frames = int(we[pair[0]].duration)
		sd.flip_with_facing = false
		sd.animation_key = pair[2]
		_make_visual_child(sd, sd, "Visual", pair[2])
		_pack_effect(sd, pair[0])

	# 22. Awakening Cut-in (6835 f162..193)
	var ci := Node2D.new()
	ci.name = "AwakeningCutin"
	_make_visual_child(ci, ci, "Visual", "hud_crt5_cutin")
	_pack_effect(ci, "awakening_cutin")


func _build_visuals_component() -> Resource:
	var visuals := Component.new()
	visuals.identifier = "visuals"
	visuals.parameters = {
		"sounds": sounds_by_alias.duplicate(true),
		"source_audio": sounds_by_source.duplicate(true),
		"movement": rules.movement.duplicate(true),
		"overlays": rules.overlays.duplicate(true),
	}
	for key: String in animation_resources:
		visuals.animations.append(animation_resources[key])
	visuals.source = "CRT5 Launcher visuals, sounds and overlay references; " + RULES_PATH
	return helper.save_new(visuals, "res://content/components/crt5/visuals.tres")


func _build_actor_scene() -> PackedScene:
	var root := Node2D.new()
	root.name = "Actor"
	root.set_script(CombatantScript)

	var offset: Node2D = helper.add(root, Node2D.new(), root, "AuthorOffset")
	var visual: Node2D = helper.add(offset, Node2D.new(), root, "Visual")
	visual.set_script(SourceSpriteScript)
	visual.source_animation = actions.idle.animation

	var preview: Node2D = helper.add(offset, Node2D.new(), root, "ActionPreview")
	preview.set_script(ActionPreviewScript)
	preview.action = actions.idle

	# Author-editable Overlays hierarchy (all in 6732 local coordinates)
	var overlays: Node2D = helper.add(offset, Node2D.new(), root, "Overlays")
	var ov: Dictionary = rules.overlays

	var buff_v := _make_visual_child(overlays, root, "BuffTimer", "crt5_buff_timer")
	buff_v.transform = _matrix(ov.buff_timer.parent_matrix)
	buff_v.visible = false

	var gat_pm := _matrix(rules.actions.skill_d.parent_matrix) * _matrix(ov.gatling.local_matrix)
	var gat_v := _make_visual_child(overlays, root, "GatlingMuzzle", "crt5_d_fire_h")
	gat_v.transform = gat_pm
	gat_v.visible = false

	var jr_v := _make_visual_child(overlays, root, "JumpRise", "crt5_jump_rise")
	jr_v.visible = false

	var ja_v := _make_visual_child(overlays, root, "JumpAir", "crt5_jump_air")
	ja_v.visible = false

	var dust_v := _make_visual_child(overlays, root, "FlameDust", "crt5_h_dust")
	dust_v.transform = _matrix(ov.h_dust.parent_matrix)
	dust_v.visible = false

	var lc_pm := _matrix(rules.actions.skill_w.parent_matrix) * _matrix(ov.laser_charge.local_matrix)
	var lc_v := _make_visual_child(overlays, root, "LaserChargeFx", "crt5_laser_charge")
	lc_v.transform = lc_pm
	lc_v.visible = false

	var ec_pm := _matrix(rules.actions.skill_t.parent_matrix) * _matrix(ov.extruder_charge.local_matrix)
	var ec_v := _make_visual_child(overlays, root, "ExtruderChargeFx", "crt5_extruder_charge")
	ec_v.transform = ec_pm
	ec_v.visible = false

	# Author-editable Marker2D SpawnPoints (world-stage offset when facing right)
	var spawns: Node2D = helper.add(offset, Node2D.new(), root, "SpawnPoints")
	var markers := {
		"Muzzle": Vector2.ZERO,
		"CannonballOrigin": Vector2.ZERO,
		"SteyrOrigin": Vector2.ZERO,
		"LaserChargedOrigin": Vector2(-100.0, 0.0),
		"QuantumPrimary": Vector2(100.0, 0.0),
		"QuantumTwin": Vector2(250.0, 0.0),
		"ExtruderOrigin": Vector2(170.0, 30.0),
		"SatelliteOrigin": Vector2(150.0, 0.0),
		"FlameEndOrigin": Vector2.ZERO,
		"SlideDustOrigin": Vector2.ZERO,
	}
	for mname: String in markers:
		var marker := Marker2D.new()
		marker.position = markers[mname]
		helper.add(spawns, marker, root, mname)

	# Native CharacterController child node wired to all 21 effect PackedScenes
	var ctrl := Node.new()
	ctrl.set_script(Crt5ControllerScript)
	helper.add(root, ctrl, root, "Controller")
	ctrl.body_geometry_key = "act07_crt5_body"
	ctrl.use_actor_hurt_half_width = true
	ctrl.hurt_fx_states = PackedStringArray(["hit", "knockdown"])
	ctrl.cannonball_scene = effect_scenes.cannonball
	ctrl.steyr_rocket_scene = effect_scenes.steyr_rocket
	ctrl.steyr_sticky_scene = effect_scenes.steyr_sticky
	ctrl.gatling_bullet_scene = effect_scenes.gatling_bullet
	ctrl.gatling_bullet_diag_scene = effect_scenes.gatling_bullet_diag
	ctrl.flame_end_scene = effect_scenes.flame_end
	ctrl.ice_end_scene = effect_scenes.ice_end
	ctrl.fire_hit_fx_scene = effect_scenes.fire_hit_fx
	ctrl.laser_normal_scene = effect_scenes.laser_normal
	ctrl.laser_charged_scene = effect_scenes.laser_charged
	ctrl.laser_dust_scene = effect_scenes.laser_dust
	ctrl.stinger_far_scene = effect_scenes.stinger_far
	ctrl.stinger_near_scene = effect_scenes.stinger_near
	ctrl.quantum_bomb_scene = effect_scenes.quantum_bomb
	ctrl.extruder_orb_scene = effect_scenes.extruder_orb
	ctrl.satellite_caller_scene = effect_scenes.satellite_caller
	ctrl.satellite_beam_scene = effect_scenes.satellite_beam
	ctrl.gaebolg_punch_scene = effect_scenes.gaebolg_punch
	ctrl.slide_dust_right_scene = effect_scenes.slide_dust_right
	ctrl.slide_dust_left_scene = effect_scenes.slide_dust_left
	ctrl.awakening_cutin_scene = effect_scenes.awakening_cutin

	return helper.pack_new(root, "res://scenes/actors/crt5.tscn")
