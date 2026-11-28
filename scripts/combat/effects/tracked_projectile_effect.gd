class_name TrackedProjectileEffect
extends SourceEffectNode
## Scene-authored projectile prefab following original XML frame tracks.
## Powers cannonball.tscn, steyr_rocket.tscn, gatling_bullet.tscn, gatling_bullet_diag.tscn.

@export_group("Projectile Track")
## Mode: "gatling", "steyr", or "cannonball"
@export var projectile_mode := "gatling"
## Frame -> [a, b, c, d, tx, ty] local track from XML.
@export var track_matrices: Dictionary = {}
@export var secondary_track_matrices: Dictionary = {}
@export var projectile_rects: Array[Rect2] = []
@export var contact_gravity := -2.5
@export var contact_damage := 0.0
@export var stop_on_contact := true

@export_group("Cannonball Sub-Nodes")
@export var charge_frames := 10
@export var blast_frames := 10
@export var blast_damage := 65.0
@export var blast_gravity := -11.0
@export var blast_rects: Array[Rect2] = []
@export var charge_visual_path := NodePath("ChargeVisual")
@export var shot_visual_path := NodePath("ShotVisual")
@export var blast_visual_path := NodePath("BlastVisual")
@export var blast_audio_alias := "crt5_source_298_sound_1"
@export var blast_audio_offset := 1900.0 / 44100.0

var _charge_visual: Node2D
var _shot_visual: Node2D
var _blast_visual: Node2D
var _phase := "flight" # "charge" | "flight" | "blast"
var _charged_route := true
var _blast_age := 0
var _blast_pos := Vector2.ZERO
var _blast_hit: Dictionary = {}
var _sticky_scene: PackedScene
var _contacted := false

func _on_configured() -> void:
	_sticky_scene = extra_state.get("sticky_scene") as PackedScene
	_contacted = false
	_blast_hit.clear()
	_blast_age = 0
	if projectile_mode == "cannonball":
		_phase = "charge"
		_charged_route = true
		_charge_visual = get_node_or_null(charge_visual_path) as Node2D
		_shot_visual = get_node_or_null(shot_visual_path) as Node2D
		_blast_visual = get_node_or_null(blast_visual_path) as Node2D
		if _charge_visual != null and battle.database.assets.animations.has("crt5_cannonball_charge"):
			_charge_visual.configure(battle.database.assets.animations["crt5_cannonball_charge"])
			_charge_visual.visible = true
		if _shot_visual != null and battle.database.assets.animations.has("crt5_cannonball_shot"):
			_shot_visual.configure(battle.database.assets.animations["crt5_cannonball_shot"])
			_shot_visual.visible = false
		if _blast_visual != null and battle.database.assets.animations.has("crt5_cannonball_blast"):
			_blast_visual.configure(battle.database.assets.animations["crt5_cannonball_blast"])
			_blast_visual.visible = false
	else:
		_phase = "flight"

func step_tick() -> void:
	if finished or battle == null:
		return
	if projectile_mode == "cannonball":
		_step_cannonball()
		return
	_set_visual_frame(current_frame)
	_play_audio_for_frame(current_frame)
	var m: Array = track_matrices.get(str(current_frame), [])
	if not m.is_empty() and not _contacted:
		var boxes := _track_world_rects(m, projectile_rects)
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0:
				continue
			if not _boxes_overlap(boxes, enemy.hurt_rect()):
				continue
			_contacted = true
			if projectile_mode == "steyr":
				if _sticky_scene != null and is_instance_valid(owner_actor) and owner_actor.controller != null:
					owner_actor.controller.attach_steyr_sticky(_sticky_scene, enemy)
			else:
				if enemy.frozen:
					battle.frozen_hit(enemy, 2)
					if contact_damage > 0.0:
						battle.deal_damage(owner_actor, enemy, contact_damage, effect_kind, false)
				else:
					battle.lift_target(owner_actor, enemy, contact_gravity, effect_kind, true)
					if contact_damage > 0.0:
						battle.deal_damage(owner_actor, enemy, contact_damage, effect_kind, false)
			if stop_on_contact:
				finished = true
				return
	if _advance_frame():
		finished = true

func _step_cannonball() -> void:
	_play_audio_for_frame(current_frame)
	if _phase == "charge":
		if _charge_visual != null:
			_charge_visual.visible = true
			_charge_visual.set_source_frame(clampi(current_frame, 1, charge_frames))
		if not battle.is_held("held_a"):
			_charged_route = false
			_phase = "flight"
			current_frame = 26
			if _charge_visual != null:
				_charge_visual.visible = false
			if _shot_visual != null:
				_shot_visual.visible = true
			_step_cannonball_flight()
			return
		current_frame += 1
		if current_frame > charge_frames:
			_charged_route = true
			_phase = "flight"
			current_frame = 11
			if _charge_visual != null:
				_charge_visual.visible = false
			if _shot_visual != null:
				_shot_visual.visible = true
		return
	if _phase == "flight":
		_step_cannonball_flight()
		return
	# Blast phase (301 f1..10)
	_blast_age += 1
	if _blast_visual != null:
		_blast_visual.visible = true
		_blast_visual.position = _blast_pos
		_blast_visual.set_source_frame(clampi(_blast_age, 1, blast_frames))
	if _blast_age == 2 and not blast_audio_alias.is_empty():
		battle.audio.play_sfx(blast_audio_alias, blast_audio_offset)
	if _blast_age >= 1 and _blast_age <= 3:
		var m := [1.0, 0.0, 0.0, 1.0, _blast_pos.x, _blast_pos.y]
		var boxes := _track_world_rects(m, blast_rects)
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0 or _blast_hit.has(enemy.identifier):
				continue
			if _boxes_overlap(boxes, enemy.hurt_rect()):
				_blast_hit[enemy.identifier] = true
				if enemy.frozen:
					battle.frozen_hit(enemy, 2)
					battle.deal_damage(owner_actor, enemy, blast_damage, "crt5_cannonball", false)
				else:
					battle.lift_target(owner_actor, enemy, blast_gravity, "crt5_cannonball", true)
					battle.deal_damage(owner_actor, enemy, blast_damage, "crt5_cannonball", false)
	if _blast_age >= blast_frames:
		finished = true

func _step_cannonball_flight() -> void:
	var table: Dictionary = track_matrices if _charged_route else secondary_track_matrices
	var end_f := 24 if _charged_route else 34
	var m: Array = table.get(str(current_frame), [])
	if m.is_empty():
		_enter_blast(_blast_pos)
		return
	_blast_pos = Vector2(float(m[4]), float(m[5]))
	if _shot_visual != null:
		_shot_visual.visible = true
		_shot_visual.position = _blast_pos
	var boxes := _track_world_rects(m, projectile_rects)
	for b: Rect2 in boxes:
		battle.add_active_box(b)
	for enemy: Node2D in battle.enemies:
		if enemy.hp <= 0:
			continue
		if _boxes_overlap(boxes, enemy.hurt_rect()):
			if not enemy.frozen:
				battle.lift_target(owner_actor, enemy, contact_gravity, "crt5_cannonball_shot", false)
			_enter_blast(_blast_pos)
			return
	current_frame += 1
	if current_frame > end_f:
		_enter_blast(_blast_pos)

func _enter_blast(local_pos: Vector2) -> void:
	_phase = "blast"
	_blast_pos = local_pos
	_blast_age = 0
	if _shot_visual != null:
		_shot_visual.visible = false
	if _blast_visual != null:
		_blast_visual.visible = true
		_blast_visual.position = _blast_pos

func _track_world_rects(m: Array, rects: Array[Rect2]) -> Array[Rect2]:
	var local_tx := Transform2D(Vector2(float(m[0]), float(m[1])), Vector2(float(m[2]), float(m[3])), Vector2(float(m[4]), float(m[5])))
	var world_tx := Transform2D(Vector2(scale.x, 0.0), Vector2(0.0, scale.y), position) * local_tx
	var out: Array[Rect2] = []
	for r: Rect2 in rects:
		var corners := [
			world_tx * r.position,
			world_tx * Vector2(r.end.x, r.position.y),
			world_tx * Vector2(r.position.x, r.end.y),
			world_tx * r.end,
		]
		var lo: Vector2 = corners[0]
		var hi: Vector2 = corners[0]
		for pt: Vector2 in corners:
			lo = Vector2(minf(lo.x, pt.x), minf(lo.y, pt.y))
			hi = Vector2(maxf(hi.x, pt.x), maxf(hi.y, pt.y))
		out.append(Rect2(lo, hi - lo))
	return out
