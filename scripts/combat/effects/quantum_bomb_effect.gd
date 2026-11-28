class_name QuantumBombEffect
extends SourceEffectNode
## Scene-authored Quantum Bomb (1104) prefab.
## Phase 1: holds at frame 1 while player holds R (aim left/right ±13, timeout 60f).
## Phase 2: resumes actor 6686 f6 and drops/detonates across frames 2..89 using
## separate native layered SourceSprite children (so Flash blendMode=4 SCREEN dome/cloud
## and blendMode=8 ADD ground puddle render with real Godot ShaderMaterial / CanvasItemMaterial).

@export_group("Quantum Bomb Tuning")
@export var aim_speed := 13.0
@export var aim_timeout_ticks := 60
@export var is_primary := true

@export_group("Layered Visual Paths")
@export var crater_path := NodePath("GroundCrater")
@export var dome_path := NodePath("BlastDome")
@export var puddle_path := NodePath("GroundPuddle")
@export var cloud_path := NodePath("BlastCloud")

var _aiming := true
var _aim_timer := 0
var _crater_v: Node2D
var _dome_v: Node2D
var _puddle_v: Node2D
var _cloud_v: Node2D


func _on_configured() -> void:
	_aiming = true
	_aim_timer = 0
	is_primary = bool(extra_state.get("is_primary", true))
	_crater_v = get_node_or_null(crater_path) as Node2D
	_dome_v = get_node_or_null(dome_path) as Node2D
	_puddle_v = get_node_or_null(puddle_path) as Node2D
	_cloud_v = get_node_or_null(cloud_path) as Node2D
	var anims: Dictionary = battle.database.assets.animations
	if _crater_v != null and anims.has("crt5_quantum_crater"):
		_crater_v.configure(anims["crt5_quantum_crater"])
	if _dome_v != null and anims.has("crt5_quantum_dome"):
		_dome_v.configure(anims["crt5_quantum_dome"])
	if _puddle_v != null and anims.has("crt5_quantum_puddle"):
		_puddle_v.configure(anims["crt5_quantum_puddle"])
	if _cloud_v != null and anims.has("crt5_quantum_cloud"):
		_cloud_v.configure(anims["crt5_quantum_cloud"])
	_sync_layers(1)


func step_tick() -> void:
	if finished or battle == null:
		return
	if _aiming:
		_sync_layers(1)
		if battle.is_held("right"):
			position.x = clampf(position.x + aim_speed, 0.0, 550.0)
		if battle.is_held("left"):
			position.x = clampf(position.x - aim_speed, 0.0, 550.0)
		_aim_timer += 1
		if not battle.is_held("held_r") or _aim_timer >= aim_timeout_ticks:
			_aiming = false
			current_frame = 2
			if is_primary and is_instance_valid(owner_actor) and owner_actor.state == "skill_r" and owner_actor.source_frame == 5:
				owner_actor.seek_action_frame(6)
		return
	var active_f := current_frame
	super.step_tick()
	if not finished:
		_sync_layers(active_f)


func _sync_layers(f: int) -> void:
	var vis := get_node_or_null(visual_path) as Node2D
	if vis != null:
		vis.visible = f <= 31
		if vis.visible:
			vis.set_source_frame(f)
	if _crater_v != null:
		_crater_v.visible = f >= 32 and f <= 45
		if _crater_v.visible:
			_crater_v.set_source_frame(1)
			# Flash 1104 f39..45 white-flash colorTransform on 1087
			var glow := clampf(float(f - 38) / 7.0, 0.0, 1.0)
			_crater_v.modulate = Color(1.0 + glow * 2.0, 1.0 + glow * 2.0, 1.0 + glow * 2.0, 1.0)
	if _dome_v != null:
		_dome_v.visible = f >= 32 and f <= 45
		if _dome_v.visible:
			_dome_v.set_source_frame(clampi(f - 31, 1, 13))
	if _puddle_v != null:
		_puddle_v.visible = f >= 46 and f <= 88
		if _puddle_v.visible:
			_puddle_v.set_source_frame(1)
			# Flash 1104 f69..88 alphaMultTerm fade 243/256..0/256
			var alpha := 1.0 if f < 69 else clampf(float(88 - f) / 20.0, 0.0, 1.0)
			_puddle_v.modulate = Color(1.0, 1.0, 1.0, alpha)
	if _cloud_v != null:
		# Flash 1102 has stop() on frame 21 and stays on depth 3 across f46..71
		_cloud_v.visible = f >= 46 and f <= 71
		if _cloud_v.visible:
			_cloud_v.set_source_frame(clampi(f - 45, 1, 21))
