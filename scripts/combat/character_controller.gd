class_name CharacterController
extends Node
## Base scene-node controller for playable characters.
##
## Add a subclass script to a `Controller` child node inside a character's `.tscn`
## scene (alongside `AuthorOffset/Visual`, `AuthorOffset/Overlays`, and
## `AuthorOffset/SpawnPoints`) so future characters can be authored and tuned
## directly in the Godot editor without adding per-character branches to Battle.

@export_group("Scene References")
@export var overlays_path: NodePath = NodePath("../AuthorOffset/Overlays")
@export var spawn_points_path: NodePath = NodePath("../AuthorOffset/SpawnPoints")

@export_group("Action & Skill Bar Defaults")
@export var special_slot_key := ""
@export var special_slot_action := ""
@export var special_slot_total_frames := 0
@export var special_slot_init_parents: PackedInt32Array = PackedInt32Array()
@export var body_geometry_key := ""
@export var use_actor_hurt_half_width := true
@export var hurt_fx_states: PackedStringArray = PackedStringArray(["hit"])

var battle: Node2D
var actor: Node2D
var special_slot_frame := 1
var special_slot_playing := true

var _overlays_node: Node2D
var _spawn_points_node: Node2D


func bind(battle_ref: Node2D, actor_ref: Node2D) -> void:
	battle = battle_ref
	actor = actor_ref
	special_slot_frame = 1
	special_slot_playing = true
	_overlays_node = get_node_or_null(overlays_path) as Node2D
	_spawn_points_node = get_node_or_null(spawn_points_path) as Node2D
	_on_bound()


func _on_bound() -> void:
	pass


func get_overlay(node_name: String) -> Node2D:
	if _overlays_node == null:
		return null
	return _overlays_node.get_node_or_null(node_name) as Node2D


func hide_all_overlays() -> void:
	if _overlays_node == null:
		return
	for child: Node in _overlays_node.get_children():
		if child is CanvasItem:
			child.visible = false


func get_spawn_offset(marker_name: String, fallback := Vector2.ZERO) -> Vector2:
	if _spawn_points_node != null:
		var marker := _spawn_points_node.get_node_or_null(marker_name) as Node2D
		if marker != null:
			return marker.position
	return fallback


func get_spawn_world_position(marker_name: String, fallback_offset := Vector2.ZERO) -> Vector2:
	var offset := get_spawn_offset(marker_name, fallback_offset)
	return actor.position + Vector2(offset.x * actor.facing, offset.y)


func spawn_effect_scene(scene: PackedScene, world_pos: Vector2, facing_dir := 1, depth := -1, attached_parent: Node = null) -> Node2D:
	if scene == null:
		push_error("CharacterController: effect PackedScene is null")
		return null
	var instance := scene.instantiate() as Node2D
	if instance == null:
		push_error("CharacterController: effect scene root must inherit Node2D")
		return null
	var parent: Node = attached_parent if attached_parent != null else battle.dynamic_layer_parent(depth)
	parent.add_child(instance)
	instance.position = world_pos
	instance.scale.x = absf(instance.scale.x) * (-1.0 if facing_dir < 0 else 1.0)
	if depth >= 0:
		instance.z_index = clampi(depth, -4096, 4096)
		instance.set_meta("source_depth", depth)
	return instance


func is_slot_cooldown_managed(action_id: String) -> bool:
	return not special_slot_action.is_empty() and action_id == special_slot_action


func advance_skill_bar(rebuilt: bool, init_pending: bool, can_init: bool) -> bool:
	if special_slot_action.is_empty() or special_slot_total_frames <= 0:
		return false
	var initialized := false
	if rebuilt:
		special_slot_frame = 1
		special_slot_playing = true
	else:
		if special_slot_playing:
			special_slot_frame = mini(special_slot_total_frames, special_slot_frame + 1)
		if init_pending and can_init and (special_slot_init_parents.is_empty() or special_slot_init_parents.has(actor.parent_frame)):
			actor.cooldowns.clear()
			special_slot_frame = 2
			special_slot_playing = true
			initialized = true
	actor.cooldowns[special_slot_action] = special_slot_total_frames - special_slot_frame
	return initialized


func get_special_slot_frame(slot_key: String) -> int:
	if not special_slot_key.is_empty() and slot_key == special_slot_key:
		return special_slot_frame
	return -1


func is_skill_slot_ready(_slot_key: String, _action_id: String, base_ready: bool) -> bool:
	return base_ready


func handles_ground_input() -> bool:
	return false


func handle_ground_input(_input: Dictionary) -> void:
	pass


func handle_action_input(_input: Dictionary) -> bool:
	return false


func can_try_skill(_key: String) -> bool:
	return true


func on_action_started(_key: String, _action: Dictionary) -> void:
	pass


func on_source_parent_enter(_previous_parent: int, _next_parent: int) -> void:
	pass


func on_action_event(_source_actor: Node2D, _event: Dictionary) -> bool:
	return false


func should_suppress_sound(_source_actor: Node2D, _event: Dictionary) -> bool:
	return false


func advance_after_actor(_previous_action: String) -> void:
	pass


func handles_air_action() -> bool:
	return true


func advance_air_action() -> void:
	pass


func handles_grab() -> bool:
	return true


func marker_bonus(_target: Node2D, _frame: int) -> float:
	return 0.0


func advance_real_time(_delta: float) -> bool:
	return false


func clear() -> void:
	hide_all_overlays()


func snapshot_extra() -> Dictionary:
	return {}


func resolve_body_rect(_kind: String) -> Variant:
	return null
