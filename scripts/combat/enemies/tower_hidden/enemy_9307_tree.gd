extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9307: Goblin Kingdom Tree (哥布林之树) on root_66.
## Original AS2 (frame_66/PlaceObject3_9307 & DefineSprite_9306):
## - Fixed position (24, 324), scale (-0.7953, 0.99696), HP 500, constant Super Armor (20 dmg/hit).
## - When HP <= 0, switches to falling tree (DefineSprite_9306, 35 frames).
## - At frame 12 (DefineSprite_9305), crushes Boss 9336 (千人大将 图奥) for instant lethal damage!

const FIXED_POS := Vector2(24.0, 324.0)
const CRUSH_FRAME := 12
const CRUSH_DAMAGE := 99999.0

var fall_started := false
var fall_frame := 0
var crush_triggered := false


func _on_bound() -> void:
	source_enemy_id = 9307
	boss_name = "哥布林之树"
	chase_speed = 0.0
	super_armor_damage = 20.0
	super_armor_actions = ["idle"]
	combo_break_thresholds = PackedInt32Array()
	fall_started = false
	fall_frame = 0
	crush_triggered = false
	if is_instance_valid(actor):
		actor.position = FIXED_POS


func _decide_and_step(_player: Node2D, _tick: int, _context: Dictionary) -> Dictionary:
	# Always pinned to original SWF coordinates (24, 324)
	if is_instance_valid(actor):
		actor.position = FIXED_POS
	return {"action": "tree_idle"}


func _on_death_triggered() -> void:
	super._on_death_triggered()
	fall_started = true
	fall_frame = 1
	if is_instance_valid(actor) and actor.definition.actions.has("dead"):
		actor.set_action("dead")
	_emit_boss_event("tree_fall_started", {"pos": [FIXED_POS.x, FIXED_POS.y]})


func _step_dead_tick(_player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	if is_instance_valid(actor):
		actor.position = FIXED_POS
	if fall_started and not crush_triggered:
		fall_frame = actor.source_frame if (is_instance_valid(actor) and actor.state == "dead") else (fall_frame + 1)
		if fall_frame >= CRUSH_FRAME:
			crush_triggered = true
			var crushed_ids: Array[int] = []
			var targets: Array = context.get("enemies", battle.enemies if is_instance_valid(battle) else [])
			for target: Variant in targets:
				if not is_instance_valid(target) or target == actor or target.hp <= 0.0:
					continue
				if int(target.definition.get("source_id", 0)) == 9336:
					target.receive_damage(CRUSH_DAMAGE, false)
					crushed_ids.append(9336)
			_emit_boss_event("tree_crush_boss", {"frame": fall_frame, "tick": tick, "crushed_ids": crushed_ids, "damage": CRUSH_DAMAGE})
			return {"action": "tree_crush", "crushed_ids": crushed_ids}
	return {"action": "tree_falling", "fall_frame": fall_frame}
