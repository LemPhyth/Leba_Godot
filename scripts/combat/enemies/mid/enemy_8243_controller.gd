extends MidEnemyController
class_name Enemy8243Controller
## Stage 6 Boss: Sky Guardian Lividens (8243, inner 8231) in root_31.
## 1:1 AS2:
## - HP 1100, speed 5, hurt_dmg 4, kd_dmg 4.
## - 3-range triggers: melee (F5), mid-range guard (F36..100), ranged_dash (F197..222 -> chains into counter F113).
## - Guard super armor (F36..99): if hit while guarding -> immediately counters with counter (F101..196)!
## - Counter pull-in (F103..108, 8200): pulls player +-20px/tick toward Lividens.
## - Ranged dash (F197..210): chases player at speed 8.
## - Timer 8245 (355t): triggers timer_special (F223..238) at tick 300.
## - Periodic knockdown aura 8241/8233 every 83 ticks.
## - Shake Y at F186..188.
## - Combo shockwave at combo 10, 15, 20, 25, 30.
## - SFX: 8217.mp3 at F171; 8309.mp3 at F230 timer_special burst.

const RECT_PULL_8200 := Rect2(-165.56, -91.8, 146.81, 95.71)
const AURA_PERIOD_TICKS := 83

var aura_timer := 0
var aura_active_ticks := 0


func _init() -> void:
	enemy_id = "enemy_8243"
	source_id = 8243
	super_armor_frames = PackedInt32Array(range(36, 100))
	combo_shockwave_thresholds = PackedInt32Array([10, 15, 20, 25, 30])
	evade_push_speed = 0.0


func bind(battle_host: Node, combatant: Node2D, index: int = 0, stage_rules: Dictionary = {}) -> void:
	super.bind(battle_host, combatant, index, stage_rules)
	aura_timer = 0
	aura_active_ticks = 0


func on_damage_received(amount: float, combo_count: int = 0) -> bool:
	var suppressed := super.on_damage_received(amount, combo_count)
	# Source enterFrame_61/62: during guard (슈퍼아머 F36..99) taking a hit triggers counter F101!
	if actor != null and actor.hp > 0.0 and actor.state == "guard" and is_super_armored():
		actor.set_action("counter")
		return true
	return suppressed


func _step_custom_tick(player: Node2D, bounds: Array, _source_tick: int) -> void:
	if player == null or not is_instance_valid(player) or actor.airborne:
		return
	var f := int(actor.source_frame)
	# Periodic 83-tick knockdown aura (DefineSprite_8241 -> 8233)
	aura_timer += 1
	if aura_timer >= AURA_PERIOD_TICKS:
		aura_timer = 0
		aura_active_ticks = 8
		hazard_triggered.emit(actor, "aura_8233", {"x": actor.position.x + 2.25, "y": actor.position.y - 62.3})
	if aura_active_ticks > 0:
		aura_active_ticks -= 1
	# Source enterFrame_8: face player during F1, F2, or counter F142
	if actor.state == "counter" and f == 142:
		_face_player(player)
	# Source frame_103..108 (8200): pull player +-20px toward Lividens
	if actor.state == "counter" and f >= 103 and f <= 108 and _overlaps_box(RECT_PULL_8200, player, true):
		if player.position.x <= actor.position.x:
			_shift_player_x(player, 20.0, bounds)
		else:
			_shift_player_x(player, -20.0, bounds)
	# Source enterFrame_60: ranged_dash chase speed 8 during F197..210
	if actor.state == "ranged_dash" and f >= 197 and f <= 210:
		var dx := 8.0 if player.position.x > actor.position.x else (-8.0 if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)


func _on_enter_source_frame(state_name: String, frame: int, _player: Node2D, _bounds: Array, _source_tick: int) -> void:
	if state_name == "counter":
		if frame == 186:
			emit_shake(0.0, 5.0)
		elif frame == 187:
			emit_shake(0.0, -5.0)
		elif frame == 188:
			emit_shake(0.0, 0.0)
	elif state_name == "ranged_dash" and frame == 222:
		# Source frame_222/DoAction.as: gotoAndPlay(113) (chains into counter F113)
		actor.set_action("counter")
		actor.seek_action_frame(113)


func step_ai_decision(player: Node2D, bounds: Array) -> bool:
	if actor.airborne or actor.state not in ["idle", "move", "recover"]:
		return false
	_face_player(player)
	if _overlaps_player("proximity_rect", player, false):
		actor.set_action("melee")
		return true
	if _overlaps_player("mid_rect", player, false):
		actor.set_action("guard")
		return true
	if _overlaps_player("ranged_rect", player, false):
		actor.set_action("ranged_dash")
		return true
	if _overlaps_player("move_rect", player, false):
		var spd := get_move_speed()
		var dx := spd if player.position.x > actor.position.x else (-spd if player.position.x < actor.position.x else 0.0)
		_shift_x(dx, bounds)
		if actor.state != "move":
			actor.set_action("move")
		return true
	if actor.state == "move":
		actor.set_action("recover")
		return true
	return false
