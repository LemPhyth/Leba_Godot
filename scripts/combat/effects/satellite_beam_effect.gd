class_name SatelliteBeamEffect
extends SourceEffectNode
## Scene-authored Satellite Beam (1070 + 1054 + 1062 + 1067 + 1069) prefab.
## Composes AimVisual, BeamLoop, ImpactFlash, SparkLeft/Right/Center and FadeOut child nodes.

@export_group("Satellite Beam Tuning")
@export var aim_frames := 21
@export var aim_speed := 13.0
@export var beam_duration_ticks := 245
@export var track_speed := 10.0
@export var beam_damage := 40.0
@export var beam_gravity := -3.0
@export var beam_hit_rects_a: Array[Rect2] = []
@export var beam_hit_rects_b: Array[Rect2] = []
@export var scorch_scene: PackedScene
@export var end_frames := 21

@export_group("Child Visual Paths")
@export var aim_visual_path := NodePath("AimVisual")
@export var beam_loop_path := NodePath("BeamLoop")
@export var impact_flash_path := NodePath("ImpactFlash")
@export var spark_paths: Array[NodePath] = [NodePath("SparkLeft"), NodePath("SparkRight"), NodePath("SparkCenter")]
@export var fade_out_path := NodePath("FadeOut")

var _phase := "aim" # "aim" | "beam" | "fade"
var _aim_frame := 1
var _beam_timer := 0
var _beam_loop_frame := 1
var _flash_frame := 1
var _spark_frame := 1
var _fade_frame := 1
var _cycle_hits: Dictionary = {}

var _aim_v: Node2D
var _beam_v: Node2D
var _flash_v: Node2D
var _sparks: Array[Node2D] = []
var _fade_v: Node2D

func _on_configured() -> void:
	_phase = "aim"
	_aim_frame = 1
	_beam_timer = 0
	_beam_loop_frame = 1
	_flash_frame = 1
	_spark_frame = 1
	_fade_frame = 1
	_cycle_hits.clear()
	_aim_v = get_node_or_null(aim_visual_path) as Node2D
	_beam_v = get_node_or_null(beam_loop_path) as Node2D
	_flash_v = get_node_or_null(impact_flash_path) as Node2D
	_fade_v = get_node_or_null(fade_out_path) as Node2D
	_sparks.clear()
	for p: NodePath in spark_paths:
		var node := get_node_or_null(p) as Node2D
		if node != null:
			_sparks.append(node)
	var anims: Dictionary = battle.database.assets.animations
	if _aim_v != null and anims.has("crt5_y_aim"):
		_aim_v.configure(anims["crt5_y_aim"])
		_aim_v.visible = true
	if _beam_v != null and anims.has("crt5_y_beam"):
		_beam_v.configure(anims["crt5_y_beam"])
		_beam_v.visible = false
	if _flash_v != null and anims.has("crt5_y_flash"):
		_flash_v.configure(anims["crt5_y_flash"])
		_flash_v.visible = false
	for sp: Node2D in _sparks:
		if anims.has("crt5_y_spark"):
			sp.configure(anims["crt5_y_spark"])
		sp.visible = false
	if _fade_v != null and anims.has("crt5_y_end"):
		_fade_v.configure(anims["crt5_y_end"])
		_fade_v.visible = false

func step_tick() -> void:
	if finished or battle == null:
		return
	if _phase == "aim":
		if _aim_frame == 1:
			battle.audio.play_sfx("crt5_source_1070_sound_1")
		if battle.is_held("right"):
			position.x = clampf(position.x + aim_speed, 0.0, 550.0)
		if battle.is_held("left"):
			position.x = clampf(position.x - aim_speed, 0.0, 550.0)
		if _aim_v != null:
			_aim_v.set_source_frame(clampi(_aim_frame, 1, aim_frames))
		_aim_frame += 1
		if _aim_frame > aim_frames:
			_enter_beam_phase()
		return
	if _phase == "beam":
		if not is_instance_valid(owner_actor) or owner_actor.hp <= 0 or owner_actor.state == "dead":
			_enter_fade_phase()
			return
		_beam_timer += 1
		_step_beam_visuals_and_damage()
		if _beam_timer >= beam_duration_ticks:
			_enter_fade_phase()
		return
	# Fade-out phase (1069 f1..21)
	if _fade_v != null:
		_fade_v.visible = true
		_fade_v.set_source_frame(clampi(_fade_frame, 1, end_frames))
	_fade_frame += 1
	if _fade_frame > end_frames:
		finished = true

func _enter_beam_phase() -> void:
	_phase = "beam"
	_beam_timer = 0
	_beam_loop_frame = 1
	_flash_frame = 1
	_spark_frame = 1
	_cycle_hits.clear()
	if _aim_v != null:
		_aim_v.visible = false
	if _beam_v != null:
		_beam_v.visible = true
	if _flash_v != null:
		_flash_v.visible = true
	for sp: Node2D in _sparks:
		sp.visible = true
	battle.audio.play_sfx("crt5_source_1070_sound_2")
	battle.audio.play_sfx("crt5_source_1062_sound_1")

func _enter_fade_phase() -> void:
	_phase = "fade"
	_fade_frame = 1
	battle.position = Vector2.ZERO
	if _beam_v != null:
		_beam_v.visible = false
	if _flash_v != null:
		_flash_v.visible = false
	for sp: Node2D in _sparks:
		sp.visible = false
	if _fade_v != null:
		_fade_v.visible = true
	if is_instance_valid(owner_actor) and owner_actor.controller != null and owner_actor.controller.has_method("on_satellite_beam_finished"):
		owner_actor.controller.on_satellite_beam_finished()

func _step_beam_visuals_and_damage() -> void:
	# Visuals
	if _beam_v != null:
		_beam_v.set_source_frame(_beam_loop_frame)
	if _flash_v != null:
		_flash_v.visible = _flash_frame <= 5
		if _flash_v.visible:
			_flash_v.set_source_frame(_flash_frame)
			match _flash_frame:
				1: battle.position = Vector2(0.0, 6.0)
				2: battle.position = Vector2(0.0, 8.0)
				3: battle.position = Vector2(0.0, 0.0)
				4: battle.position = Vector2(0.0, -2.0)
				5: battle.position = Vector2.ZERO
		_flash_frame = mini(_flash_frame + 1, 6)
	for sp: Node2D in _sparks:
		sp.visible = _spark_frame <= 15
		if sp.visible:
			sp.set_source_frame(_spark_frame)
	_spark_frame = mini(_spark_frame + 1, 16)

	# Audio on 1054 frames 4 & 16
	if _beam_loop_frame == 4:
		battle.audio.play_sfx("crt5_source_1054_sound_1", 1600.0 / 44100.0)
	elif _beam_loop_frame == 16:
		battle.audio.play_sfx("crt5_source_1054_sound_2", 1600.0 / 44100.0)

	# Scorch trail on 1054 frames 5, 15, 24
	if _beam_loop_frame in [5, 15, 24] and scorch_scene != null and is_instance_valid(owner_actor) and owner_actor.controller != null:
		owner_actor.controller.spawn_tracked_effect(scorch_scene, position, 1)

	# Auto-track first living enemy in order (original 적..적5)
	for enemy: Node2D in battle.enemies:
		if enemy.hp > 0:
			if position.x > enemy.position.x:
				position.x -= track_speed
			elif position.x < enemy.position.x:
				position.x += track_speed
			break

	# Hit windows on 1054: [1..3], [9..11], [17..19]
	var win_idx := -1
	var local_rects: Array[Rect2] = []
	if _beam_loop_frame >= 1 and _beam_loop_frame <= 3:
		win_idx = 0
		local_rects = beam_hit_rects_a
	elif _beam_loop_frame >= 9 and _beam_loop_frame <= 11:
		win_idx = 1
		local_rects = beam_hit_rects_b
	elif _beam_loop_frame >= 17 and _beam_loop_frame <= 19:
		win_idx = 2
		local_rects = beam_hit_rects_b
	if win_idx >= 0 and not local_rects.is_empty():
		var cycle_key := "%d_%d" % [_beam_timer / 24, win_idx]
		if not _cycle_hits.has(cycle_key):
			_cycle_hits[cycle_key] = {}
		var hit_map: Dictionary = _cycle_hits[cycle_key]
		var boxes := _world_rects(local_rects)
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0 or hit_map.has(enemy.identifier):
				continue
			if _boxes_overlap(boxes, enemy.hurt_rect()):
				hit_map[enemy.identifier] = true
				if enemy.frozen:
					battle.frozen_hit(enemy, 2)
					battle.deal_damage(owner_actor, enemy, beam_damage, "crt5_satellite_beam", false)
				else:
					battle.lift_target(owner_actor, enemy, beam_gravity, "crt5_satellite_beam", true)
					battle.deal_damage(owner_actor, enemy, beam_damage, "crt5_satellite_beam", false)
				battle.set_enemy_status(enemy, "shock")

	_beam_loop_frame += 1
	if _beam_loop_frame > 24:
		_beam_loop_frame = 1
