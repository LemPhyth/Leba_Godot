class_name SteyrStickyEffect
extends SourceEffectNode
## Scene-authored Steyr AMR Sticky Bomb (4021 f66..96 + 3x 428 bursts) prefab.
## Follows the stuck enemy: initial hit at f66 (50 dmg + push), big blast at f83 (160 dmg).

@export_group("Steyr Sticky Tuning")
@export var initial_damage := 50.0
@export var initial_gravity := -4.0
@export var initial_push := 8.0
@export var blast_frame := 83
@export var blast_damage := 160.0
@export var blast_gravity := -6.0
@export var blast_rects: Array[Rect2] = []
@export var burst_frames := PackedInt32Array([83, 87, 91])
@export var burst_paths: Array[NodePath] = [NodePath("Burst1"), NodePath("Burst2"), NodePath("Burst3")]

var target_enemy: Node2D
var _bursts: Array[Node2D] = []
var _blast_hit: Dictionary = {}

func _on_configured() -> void:
	target_enemy = extra_state.get("target_enemy") as Node2D
	_blast_hit.clear()
	_bursts.clear()
	var anims: Dictionary = battle.database.assets.animations
	for p: NodePath in burst_paths:
		var node := get_node_or_null(p) as Node2D
		if node != null:
			if anims.has("crt5_steyr_sticky"):
				node.configure(anims["crt5_steyr_sticky"])
			node.visible = false
			_bursts.append(node)

func step_tick() -> void:
	if finished or battle == null:
		return
	if is_instance_valid(target_enemy):
		position = target_enemy.position
	_play_audio_for_frame(current_frame)
	# Frame 66: initial stick damage
	if current_frame == start_frame and is_instance_valid(target_enemy) and target_enemy.hp > 0:
		if target_enemy.frozen:
			battle.frozen_hit(target_enemy, 2)
			battle.deal_damage(owner_actor, target_enemy, initial_damage, "crt5_steyr_stick", false)
		else:
			battle.lift_target(owner_actor, target_enemy, initial_gravity, "crt5_steyr_stick", true)
			battle.deal_damage(owner_actor, target_enemy, initial_damage, "crt5_steyr_stick", false)
	# Frames 66..81: airborne push away from player
	if current_frame >= 66 and current_frame <= 81 and is_instance_valid(target_enemy) and target_enemy.airborne and is_instance_valid(owner_actor):
		var dir := 1.0 if target_enemy.position.x >= owner_actor.position.x else -1.0
		battle.shift_actor_x(target_enemy, initial_push * dir)
	# Frame 83..85: big sticky explosion (160 dmg)
	if current_frame >= blast_frame and current_frame <= blast_frame + 2:
		var boxes := _world_rects(blast_rects)
		for b: Rect2 in boxes:
			battle.add_active_box(b)
		for enemy: Node2D in battle.enemies:
			if enemy.hp <= 0 or _blast_hit.has(enemy.identifier):
				continue
			if _boxes_overlap(boxes, enemy.hurt_rect()):
				_blast_hit[enemy.identifier] = true
				if enemy.frozen:
					battle.frozen_hit(enemy, 2)
					battle.deal_damage(owner_actor, enemy, blast_damage, "crt5_steyr_blast", false)
				else:
					battle.lift_target(owner_actor, enemy, blast_gravity, "crt5_steyr_blast", true)
					battle.deal_damage(owner_actor, enemy, blast_damage, "crt5_steyr_blast", false)
	# 3x 428 explosion burst visuals & shakes (428 f1:+10, f2:-10, f3:0)
	for i in range(mini(_bursts.size(), burst_frames.size())):
		var bf: int = burst_frames[i]
		var age := current_frame - bf + 1
		var vis := _bursts[i]
		vis.visible = age >= 1 and age <= 13
		if vis.visible:
			vis.set_source_frame(clampi(age, 1, 14))
			if age == 1:
				battle.position = Vector2(10.0, 0.0)
			elif age == 2:
				battle.position = Vector2(-10.0, 0.0)
			elif age == 3:
				battle.position = Vector2.ZERO
	if _advance_frame():
		battle.position = Vector2.ZERO
		finished = true
