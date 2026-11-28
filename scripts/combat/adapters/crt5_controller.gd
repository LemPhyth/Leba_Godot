class_name Crt5Controller
extends CharacterController
## Scene-node controller for CRT5 (Launcher / 枪炮师).
##
## Authoring layout inside res://scenes/actors/crt5.tscn:
## - AuthorOffset/Visual: main 6732 action body sprite
## - AuthorOffset/Overlays/*: BuffTimer (6581), GatlingMuzzle (6609), JumpRise (6687),
##   JumpAir (6689), FlameDust (1446), LaserChargeFx (6661), ExtruderChargeFx (6716)
## - AuthorOffset/SpawnPoints/*: Marker2D spawn anchors editable in the 2D viewport
## - Controller (this script): Inspector-tunable parameters & PackedScene effect prefabs

const Actor = preload("res://scripts/combat/combatant.gd")
const EffectNode = preload("res://scripts/combat/effects/source_effect_node.gd")

@export_group("Buff & Cooldown Tuning")
@export var buff_total_frames := 566
@export var buff_active_start := 9
@export var buff_late_start := 554
@export var buff_marker2_normal := 8.0
@export var buff_marker2_late := 15.0
@export var gatling_marker2_bonus := 5.0
@export var y_slot_total_frames := 291
@export var space_slot_total_frames := 155
@export var concentrated_fire_cd_overrides := {
	"skill_f": 81,
	"skill_g": 136,
	"skill_h": 269,
	"skill_w": 136,
	"skill_e": 440,
	"skill_t": 446,
}

@export_group("Action Physics Tuning")
@export var flame_walk_speed := 2.0
@export var ice_walk_speed := 3.0
@export var gatling_period_normal := 4
@export var gatling_period_buffed := 3
@export var gatling_push_horizontal := 1.0
@export var gatling_push_diagonal := 5.0
@export var air_move_speed := 4.0
@export var air_recoil_speed := 3.0
@export var air_glide_forward := 6.0
@export var air_glide_backward := -28.0
@export var air_cannon_damage := 30.0
@export var air_cannon_gravity := -15.0
@export var knockdown_drift := 1.5
@export var t_suction_speed := 6.0
@export var t_suction_offset_x := 170.0
@export var gaebolg_stage_position := Vector2(-332.75, 88.75)

@export_group("Effect Prefabs")
@export var cannonball_scene: PackedScene
@export var steyr_rocket_scene: PackedScene
@export var steyr_sticky_scene: PackedScene
@export var gatling_bullet_scene: PackedScene
@export var gatling_bullet_diag_scene: PackedScene
@export var flame_end_scene: PackedScene
@export var ice_end_scene: PackedScene
@export var fire_hit_fx_scene: PackedScene
@export var laser_normal_scene: PackedScene
@export var laser_charged_scene: PackedScene
@export var laser_dust_scene: PackedScene
@export var stinger_far_scene: PackedScene
@export var stinger_near_scene: PackedScene
@export var quantum_bomb_scene: PackedScene
@export var extruder_orb_scene: PackedScene
@export var satellite_caller_scene: PackedScene
@export var satellite_beam_scene: PackedScene
@export var gaebolg_punch_scene: PackedScene
@export var slide_dust_right_scene: PackedScene
@export var slide_dust_left_scene: PackedScene
@export var awakening_cutin_scene: PackedScene

var buff_frame := 1
var buff_active := false
var concentrated_fire := 0
var y_slot_frame := 1
var y_slot_playing := true
var space_slot_frame := 1
var space_slot_playing := true

var _active_effects: Array[EffectNode] = []
var _gatling_age := 0
var _gatling_bullet_timer := 0
var _gatling_diagonal := false
var _h_dust_frame := 1
var _laser_charge_age := 0
var _extruder_charge_age := 0
var _jump_air_frame := 1
var _jump_glide_mode := 1 # 1=none, 2=forward (+6), 3=backward (-28)
var _jump_air_hit: Dictionary = {}
var _v_grab_parent_offset := Vector2(-4.1, 3.0)
var _overlay_data: Dictionary = {}
var _buff_sparse_map: Dictionary = {}
var _cutin_node: Node2D
var _cutin_frame := 162
var _cutin_born := -1
var _last_actor_state := "idle"
var _using_av6 := false


func _on_bound() -> void:
	special_slot_key = "y"
	special_slot_action = "skill_y"
	special_slot_total_frames = y_slot_total_frames
	special_slot_init_parents = PackedInt32Array([178])
	buff_frame = 1
	buff_active = false
	concentrated_fire = 0
	y_slot_frame = 1
	y_slot_playing = true
	space_slot_frame = 1
	space_slot_playing = true
	_last_actor_state = actor.state
	if not actor.state_changed.is_connected(_on_actor_state_changed):
		actor.state_changed.connect(_on_actor_state_changed)
	_reset_action_locals()
	_overlay_data = actor.definition.get("crt5_overlays", {})
	_buff_sparse_map = _overlay_data.get("buff_timer", {}).get("sparse_map", {})
	_configure_scene_overlays()
	hide_all_overlays()
	_using_av6 = false
	if battle != null:
		refresh_equipment_visuals(battle.combat_bonuses)


func refresh_equipment_visuals(bonuses: Dictionary) -> void:
	if not is_instance_valid(actor) or battle == null or battle.database == null:
		return
	var anims: Dictionary = battle.database.assets.animations
	var want_av6 := int(bonuses.get("visual_avatar_id", 1)) == 6
	if want_av6 != _using_av6:
		for act_key: String in actor.definition.actions:
			var act: Dictionary = actor.definition.actions[act_key]
			var anim_name := str(act.get("animation", ""))
			if want_av6 and anim_name.begins_with("crt5_") and not anim_name.begins_with("crt5_av6_"):
				var av6_name := "crt5_av6_" + anim_name.trim_prefix("crt5_")
				if anims.has(av6_name):
					act["animation"] = av6_name
			elif not want_av6 and anim_name.begins_with("crt5_av6_"):
				var norm_name := "crt5_" + anim_name.trim_prefix("crt5_av6_")
				if anims.has(norm_name):
					act["animation"] = norm_name
		_using_av6 = want_av6
		var cur_act: Dictionary = actor.definition.actions.get(actor.state, {})
		var cur_anim := str(cur_act.get("animation", ""))
		if not cur_anim.is_empty() and anims.has(cur_anim):
			actor.visual.configure(anims[cur_anim])
			actor.visual.set_source_frame(actor.source_frame)
		var ov_prefix := "crt5_av6_" if _using_av6 else "crt5_"
		var ov_map := {"GatlingMuzzle": "d_fire_h", "JumpRise": "jump_rise", "JumpAir": "jump_air"}
		for ov_name: String in ov_map:
			var ov := get_overlay(ov_name)
			var k := ov_prefix + str(ov_map[ov_name])
			if ov != null and anims.has(k):
				ov.configure(anims[k])
	var wing_ov := get_overlay("WingOverlay") as Sprite2D
	if wing_ov != null:
		wing_ov.visible = bool(bonuses.get("wing", false)) and not _using_av6 and actor.visual.visible
	_update_mibi_eye()


func apply_zero_cooldown() -> void:
	y_slot_frame = y_slot_total_frames
	y_slot_playing = true
	space_slot_frame = space_slot_total_frames
	space_slot_playing = true
	if is_instance_valid(actor):
		actor.cooldowns["skill_y"] = 0
		actor.cooldowns["skill_space"] = 0


func _update_mibi_eye() -> void:
	var eye := get_overlay("MiracleVisionEye") as Sprite2D
	if eye == null or not is_instance_valid(actor):
		return
	var show_eye: bool = buff_active and actor.visual.visible and not (actor.state in ["jump", "hit", "knockdown", "fallen", "dead", "skill_d"])
	eye.visible = show_eye


func _on_actor_state_changed(_changed_actor: Node2D) -> void:
	if actor.state != _last_actor_state:
		var prev := _last_actor_state
		_last_actor_state = actor.state
		_on_state_changed(prev, actor.state)


func _reset_action_locals() -> void:
	_gatling_age = 0
	_gatling_bullet_timer = 0
	_gatling_diagonal = false
	_h_dust_frame = 1
	_laser_charge_age = 0
	_extruder_charge_age = 0
	_jump_air_frame = 1
	_jump_glide_mode = 1
	_jump_air_hit.clear()


func _configure_scene_overlays() -> void:
	var anims: Dictionary = battle.database.assets.animations
	var pairs := {
		"BuffTimer": "crt5_buff_timer",
		"GatlingMuzzle": "crt5_d_fire_h",
		"JumpRise": "crt5_jump_rise",
		"JumpAir": "crt5_jump_air",
		"FlameDust": "crt5_h_dust",
		"LaserChargeFx": "crt5_laser_charge",
		"ExtruderChargeFx": "crt5_extruder_charge",
	}
	for node_name: String in pairs:
		var ov := get_overlay(node_name)
		var anim_key: String = pairs[node_name]
		if ov != null and anims.has(anim_key):
			ov.configure(anims[anim_key])
			ov.visible = false


func _sync_overlays_transform() -> void:
	if _overlays_node != null and is_instance_valid(actor) and is_instance_valid(actor.visual):
		_overlays_node.scale = actor.visual.scale


func is_slot_cooldown_managed(action_id: String) -> bool:
	return action_id in ["skill_y", "skill_space"]


func advance_skill_bar(rebuilt: bool, init_pending: bool, can_init: bool) -> bool:
	var initialized := false
	if rebuilt:
		y_slot_frame = 1
		y_slot_playing = true
		space_slot_frame = 1
		space_slot_playing = true
	else:
		if y_slot_playing:
			y_slot_frame = mini(y_slot_total_frames, y_slot_frame + 1)
		if space_slot_playing and space_slot_frame >= 2:
			space_slot_frame = mini(space_slot_total_frames, space_slot_frame + 1)
		if space_slot_frame == 1 and actor.parent_frame == 178:
			space_slot_frame = 2
			space_slot_playing = true
		if init_pending and can_init and actor.parent_frame == 178:
			actor.cooldowns.clear()
			y_slot_frame = 2
			y_slot_playing = true
			space_slot_frame = 2
			space_slot_playing = true
			initialized = true
	actor.cooldowns["skill_y"] = maxi(0, y_slot_total_frames - y_slot_frame)
	actor.cooldowns["skill_space"] = maxi(0, space_slot_total_frames - space_slot_frame)
	return initialized


func get_special_slot_frame(slot_key: String) -> int:
	if slot_key == "y":
		return y_slot_frame
	if slot_key == "space":
		return space_slot_frame
	return -1


func is_skill_slot_ready(slot_key: String, _action_id: String, base_ready: bool) -> bool:
	if slot_key == "y":
		return y_slot_frame == y_slot_total_frames and y_slot_playing and not battle.bar_initialization_pending
	if slot_key == "space":
		return space_slot_frame == space_slot_total_frames and space_slot_playing
	return base_ready


func can_try_skill(key: String) -> bool:
	if key == "skill_y":
		return y_slot_frame == y_slot_total_frames and y_slot_playing and not battle.bar_initialization_pending
	if key == "skill_space":
		return space_slot_frame == space_slot_total_frames and space_slot_playing
	return true


func handle_action_input(input: Dictionary) -> bool:
	# Gatling C-cancel (6610 keyDown: Key.isDown(67) -> gotoAndPlay(178))
	if actor.state == "skill_d" and bool(input.get("jump", false)):
		actor.set_action("idle")
		battle.record_event("crt5_d_cancel", {"source_frame": actor.source_frame})
		return true

	var serial: int = actor.action_serial

	# Move + Z -> Slide kick (6595, free MP/CD just like original 6576 keyDown)
	if actor.state == "move" and bool(input.get("skill_z", false)):
		if battle.start_authored_action("move_z"):
			battle.record_event("z_started", {"entry": "movement", "mp": actor.mp})
			return true

	# HUD skill bar order (4391 page 6)
	var skill_map := [
		["skill_space", "skill_space"],
		["skill_y", "skill_y"],
		["skill_t", "skill_t"],
		["skill_r", "skill_r"],
		["skill_e", "skill_e"],
		["skill_w", "skill_w"],
		["skill_q", "skill_q"],
		["load_h", "skill_h"],
		["load_g", "skill_g"],
		["load_f", "skill_f"],
		["skill", "skill_d"],
		["skill_s", "skill_s"],
		["skill_a", "skill_a"],
		["skill_v", "skill_v"],
		["skill_z", "skill_z"],
	]
	for pair: Array in skill_map:
		if bool(input.get(pair[0], false)):
			if battle.try_skill(pair[1]):
				return true

	battle.dispatch_custom_inputs(input)
	if actor.action_serial != serial:
		return true

	# Actor native keys: X basic / combo, C jump, Down backstep
	if bool(input.get("attack", false)):
		var cur: Dictionary = actor.definition.actions[actor.state]
		if actor.state in ["idle", "move"]:
			if battle.start_authored_action("basic"):
				battle.record_event("basic_started", {})
				return true
		elif cur.has("combo_next") and actor.source_frame >= int(cur.combo_from) and actor.source_frame <= int(cur.get("combo_until", 999)):
			if battle.start_authored_action(str(cur.combo_next)):
				battle.record_event("combo_started", {"action": actor.state})
				return true
	if bool(input.get("jump", false)) and actor.state in ["idle", "move"]:
		if battle.start_authored_action("jump"):
			battle.record_event("jump_started", {})
			return true
	if bool(input.get("down", false)) and actor.state in ["idle", "move", "basic", "basic2"]:
		if battle.start_authored_action("backstep"):
			battle.record_event("down_started", {})
			return true
	return true


func on_action_started(key: String, action: Dictionary) -> void:
	if concentrated_fire > 0 and concentrated_fire_cd_overrides.has(key):
		var cd_key := str(action.get("cooldown_key", key))
		actor.cooldowns[cd_key] = int(concentrated_fire_cd_overrides[key])
	if key == "skill_y":
		y_slot_frame = 2
		y_slot_playing = false
		actor.cooldowns["skill_y"] = y_slot_total_frames - 2
	elif key == "skill_space":
		# Original 4349 f155: gotoAndStop(3) -> single-use per encounter until Restore/retry
		space_slot_frame = 3
		space_slot_playing = false
		actor.cooldowns["skill_space"] = space_slot_total_frames - 3


func on_action_event(source_actor: Node2D, event: Dictionary) -> bool:
	if source_actor != actor:
		return false
	var kind := str(event.get("kind", ""))
	if not kind.begins_with("crt5_"):
		return false
	match kind:
		"crt5_hit", "crt5_z_launch", "crt5_heavy_melee", "crt5_flame_hit", "crt5_ice_hit", "crt5_v_hit":
			_handle_melee_window(kind, event)
		"crt5_v_grab":
			_handle_v_grab(event)
		"crt5_slide_dust":
			var dust_scene := slide_dust_right_scene if actor.facing > 0 else slide_dust_left_scene
			spawn_tracked_effect(dust_scene, get_spawn_world_position("SlideDustOrigin"), 1)
		"crt5_spawn_steyr":
			spawn_tracked_effect(steyr_rocket_scene, get_spawn_world_position("SteyrOrigin"), actor.facing, {"sticky_scene": steyr_sticky_scene})
		"crt5_start_buff":
			buff_frame = 2
			_update_buff_visual()
			battle.record_event("crt5_buff_started", {"buff_frame": buff_frame})
		"crt5_spawn_cannonball":
			spawn_tracked_effect(cannonball_scene, get_spawn_world_position("CannonballOrigin"), actor.facing)
		"crt5_shake":
			battle.position = Vector2(float(event.get("dx", 0.0)), float(event.get("dy", 0.0)))
		"crt5_spawn_laser_charged":
			spawn_tracked_effect(laser_charged_scene, get_spawn_world_position("LaserChargedOrigin", Vector2(-100.0, 0.0)), actor.facing, {"buff_active": buff_active})
		"crt5_spawn_laser_normal":
			spawn_tracked_effect(laser_normal_scene, get_spawn_world_position("Muzzle"), actor.facing, {"buff_active": buff_active})
		"crt5_spawn_laser_dust":
			spawn_tracked_effect(laser_dust_scene, get_spawn_world_position("Muzzle"), actor.facing)
		"crt5_spawn_stinger_far":
			var base := get_spawn_world_position("Muzzle")
			spawn_tracked_effect(stinger_far_scene, base + Vector2(0.0, 10.0 * actor.facing), actor.facing)
			if buff_active:
				spawn_tracked_effect(stinger_far_scene, base + Vector2(0.0, -10.0 * actor.facing), actor.facing)
		"crt5_spawn_stinger_near":
			var base := get_spawn_world_position("Muzzle")
			spawn_tracked_effect(stinger_near_scene, base, actor.facing)
			if buff_active:
				spawn_tracked_effect(stinger_far_scene, base, actor.facing)
		"crt5_spawn_quantum":
			spawn_tracked_effect(quantum_bomb_scene, get_spawn_world_position("QuantumPrimary", Vector2(100.0, 0.0)), actor.facing, {"is_primary": true})
			if buff_active:
				spawn_tracked_effect(quantum_bomb_scene, get_spawn_world_position("QuantumTwin", Vector2(250.0, 0.0)), actor.facing, {"is_primary": false})
		"crt5_spawn_extruder":
			spawn_tracked_effect(extruder_orb_scene, get_spawn_world_position("ExtruderOrigin", Vector2(170.0, 30.0)), actor.facing, {"buff_active": buff_active})
		"crt5_spawn_satellite":
			if satellite_caller_scene != null:
				var caller := spawn_tracked_effect(satellite_caller_scene, actor.position, 1)
				if caller != null:
					caller.modulate.a = 0.0
			spawn_tracked_effect(satellite_beam_scene, get_spawn_world_position("SatelliteOrigin", Vector2(150.0, 0.0)), 1)
		"crt5_cutin":
			_start_awakening_cutin(int(event.get("source_frame", 162)))
		"crt5_start_gaebolg":
			_spawn_gaebolg()
		"crt5_spawn_flame_end":
			spawn_tracked_effect(flame_end_scene, get_spawn_world_position("FlameEndOrigin"), actor.facing, {"fire_fx_scene": fire_hit_fx_scene})
		"crt5_spawn_ice_end":
			spawn_tracked_effect(ice_end_scene, get_spawn_world_position("FlameEndOrigin"), actor.facing)
		"crt5_clear_buffs":
			buff_frame = 1
			buff_active = false
			concentrated_fire = 0
			var bt := get_overlay("BuffTimer")
			if bt != null:
				bt.visible = false
			_update_mibi_eye()
		_:
			return false
	return true


func _handle_melee_window(kind: String, event: Dictionary) -> void:
	var rule: Dictionary = event.get("source_rule", {})
	var interval := int(rule.get("tick_interval", 1))
	var birth := int(event.get("source_birth_frame", int(event.get("from", 1))))
	if interval > 1 and (actor.source_frame - birth) % interval != 0:
		return
	var local_rects: Array = event.get("local_rects", [])
	if local_rects.is_empty():
		return
	var boxes: Array[Rect2] = []
	for rect: Rect2 in local_rects:
		var b: Rect2 = actor.transform_rect(rect)
		boxes.append(b)
		battle.add_active_box(b)

	# Heavy melee also runs a separate 1181 airborne push script on the same frames
	if kind == "crt5_heavy_melee":
		var push_x := float(rule.get("push_x", 0.0))
		var push_away := float(rule.get("push_away", 0.0))
		if push_x != 0.0:
			for enemy: Node2D in battle.enemies:
				if enemy.hp > 0 and enemy.airborne:
					battle.shift_actor_x(enemy, push_x * actor.facing)
		elif push_away != 0.0:
			battle.push_air_enemies(push_away)

	if kind == "crt5_z_launch" and bool(rule.get("flying_interval", false)):
		battle.restart_z_interval()

	var once_win := bool(rule.get("once_per_window", false))
	var win_tag := "%s_%d" % [kind, birth]
	var gravity := float(rule.get("gravity", -5.0))
	var damage := float(rule.get("damage", 0.0))
	var frozen_dmg := float(rule.get("frozen_damage", damage))
	var marker_seek := int(rule.get("marker_seek", 0))
	var spawn_fire := bool(rule.get("spawn_fire_fx", false))
	var do_freeze := bool(rule.get("freeze", false))
	var has_gacc_set := rule.has("gacc_set")

	for enemy: Node2D in battle.enemies:
		if enemy.hp <= 0:
			continue
		var hit_key := "%s_%s" % [win_tag, enemy.identifier]
		if once_win and not actor.claim_target(hit_key):
			continue
		var hit := false
		for b: Rect2 in boxes:
			if battle.overlaps(b, enemy.hurt_rect()):
				hit = true
				break
		if not hit:
			continue
		if enemy.frozen:
			battle.frozen_hit(enemy, 2)
			if frozen_dmg > 0.0:
				battle.deal_damage(actor, enemy, frozen_dmg, kind, false)
		elif do_freeze:
			battle.freeze_target(enemy)
			if damage > 0.0:
				battle.deal_damage(actor, enemy, damage, kind, false)
		else:
			battle.lift_target(actor, enemy, gravity, kind, marker_seek > 0)
			if has_gacc_set:
				enemy.gravity_acceleration = float(rule.get("gacc_set", 0.1))
			if damage > 0.0:
				battle.deal_damage(actor, enemy, damage, kind, false)
		if spawn_fire and fire_hit_fx_scene != null:
			spawn_tracked_effect(fire_hit_fx_scene, enemy.position, 1)


func _handle_v_grab(event: Dictionary) -> void:
	if not battle.zab.is_empty():
		return
	var local_rects: Array = event.get("local_rects", [])
	for rect: Rect2 in local_rects:
		var box: Rect2 = actor.transform_rect(rect)
		battle.add_active_box(box)
		for enemy: Node2D in battle.enemies:
			if enemy.hp > 0 and not enemy.frozen and battle.overlaps(box, enemy.hurt_rect()):
				battle.zab = enemy.identifier
				actor.seek_action_frame(15)
				battle.record_event("crt5_v_grabbed", {"target": enemy.identifier})
				return


func advance_after_actor(_previous_action: String) -> void:
	_sync_overlays_transform()
	if _last_actor_state != actor.state:
		var prev := _last_actor_state
		_last_actor_state = actor.state
		_on_state_changed(prev, actor.state)

	# 1. Data-driven source displacements (move_z, skill_f, skill_w, backstep)
	var action_data: Dictionary = actor.definition.actions.get(actor.state, {})
	for row: Dictionary in action_data.get("source_displacement", []):
		if actor.source_frame >= int(row.from) and actor.source_frame <= int(row.until):
			var dx := float(row.dx_per_tick)
			if bool(row.get("facing_relative", true)):
				dx *= actor.facing
			battle.move_player(dx)

	# 2. Action-specific source state machines
	match actor.state:
		"skill_z":
			_step_skill_z()
		"move_z":
			if actor.source_frame == 2 and buff_active:
				actor.seek_action_frame(7)
		"backstep":
			if actor.source_frame == 12:
				battle.move_player(actor.action_child_x * actor.facing)
		"skill_d":
			_step_skill_d()
		"skill_g":
			_step_skill_g()
		"skill_h":
			_step_skill_h()
		"skill_w":
			_step_skill_w()
		"skill_a":
			if actor.source_frame >= 7 and actor.source_frame <= 17 and not battle.is_held("held_a"):
				actor.seek_action_frame(18)
		"skill_e":
			_step_skill_e()
		"skill_v":
			_step_skill_v()
		"skill_t":
			_step_skill_t()
		"knockdown":
			for enemy: Node2D in battle.enemies:
				if actor.position.x >= enemy.position.x:
					battle.move_player(knockdown_drift)
				if actor.position.x <= enemy.position.x:
					battle.move_player(-knockdown_drift)

	# 3. Advance Miracle Vision / Concentrated Fire buff timer (6581: f1..566)
	_step_buff_timer()
	_update_mibi_eye()
	var wing_ov := get_overlay("WingOverlay") as Sprite2D
	if wing_ov != null and battle != null:
		wing_ov.visible = bool(battle.combat_bonuses.get("wing", false)) and not _using_av6 and actor.visual.visible

	# 4. Step all active scene-authored world effects and awaken cut-in
	_step_active_effects()
	_step_awakening_cutin()


func _on_state_changed(prev: String, next: String) -> void:
	if prev == "skill_d":
		actor.visual.visible = true
		var gm := get_overlay("GatlingMuzzle")
		if gm != null:
			gm.visible = false
	if prev == "skill_h":
		var dust := get_overlay("FlameDust")
		if dust != null:
			dust.visible = false
	if prev == "skill_w":
		var lc := get_overlay("LaserChargeFx")
		if lc != null:
			lc.visible = false
	if prev == "skill_t":
		var ec := get_overlay("ExtruderChargeFx")
		if ec != null:
			ec.visible = false
	if prev == "skill_v":
		battle.zab = ""
		battle.pren = 0
	if prev == "jump":
		actor.visual.visible = true
		var jr := get_overlay("JumpRise")
		var ja := get_overlay("JumpAir")
		if jr != null:
			jr.visible = false
		if ja != null:
			ja.visible = false
	_reset_action_locals()
	if next == "skill_z":
		actor.action_child_x = -3.0


func _step_skill_z() -> void:
	actor.action_child_x = Actor.twips(actor.action_child_x + (10.0 - actor.action_child_x) / 2.0)
	actor.visual.position.x = (actor.action_child_x + 3.0) * actor.visual_scale.x * actor.facing
	if actor.source_frame == 14:
		battle.move_player(actor.action_child_x * actor.facing)


func _step_skill_d() -> void:
	var f: int = actor.source_frame
	if f == 4 and battle.is_held("up"):
		actor.seek_action_frame(7)
		f = actor.source_frame
	var gm := get_overlay("GatlingMuzzle")
	if f >= 7 and f <= 64:
		actor.visual.visible = false
		var diag: bool = battle.is_held("up")
		if gm != null:
			var prefix := "crt5_av6_" if _using_av6 else "crt5_"
			var anim_key := prefix + ("d_fire_diag" if diag else "d_fire_h")
			if not battle.database.assets.animations.has(anim_key):
				anim_key = "crt5_d_fire_diag" if diag else "crt5_d_fire_h"
			if diag != _gatling_diagonal or not gm.visible:
				if battle.database.assets.animations.has(anim_key):
					gm.configure(battle.database.assets.animations[anim_key])
			gm.visible = true
			gm.set_source_frame((_gatling_age % 12) + 1)
		_gatling_diagonal = diag
		_gatling_age += 1
		# Bullet firing cadence (t++ > bullet where bullet=2 buffed / 3 normal -> period 3 / 4)
		var period := gatling_period_buffed if concentrated_fire > 0 else gatling_period_normal
		_gatling_bullet_timer += 1
		if _gatling_bullet_timer >= period:
			_gatling_bullet_timer = 0
			var bullet_scene := gatling_bullet_diag_scene if diag else gatling_bullet_scene
			var spread_y := float(randi_range(0, 2) * 6)
			spawn_tracked_effect(bullet_scene, get_spawn_world_position("Muzzle") + Vector2(0.0, spread_y), actor.facing)
		# Airborne push while firing
		battle.push_air_enemies(gatling_push_diagonal if diag else gatling_push_horizontal)
	else:
		actor.visual.visible = true
		if gm != null:
			gm.visible = false


func _step_skill_g() -> void:
	var f: int = actor.source_frame
	if f >= 12 and f <= 15:
		if not battle.is_held("held_g"):
			var end_fx := spawn_tracked_effect(flame_end_scene, actor.position + Vector2(-50.0, -5.0), actor.facing, {"fire_fx_scene": fire_hit_fx_scene})
			if end_fx != null:
				end_fx.scale = Vector2(1.5 * actor.facing, 1.5)
			actor.set_action("idle")
			return
	elif f >= 16 and f <= 80:
		if not battle.is_held("held_g"):
			actor.set_action("idle")
			return
		if buff_active:
			if battle.is_held("right"):
				battle.move_player(flame_walk_speed)
			if battle.is_held("left"):
				battle.move_player(-flame_walk_speed)


func _step_skill_h() -> void:
	var f: int = actor.source_frame
	var dust := get_overlay("FlameDust")
	if f >= 12 and f <= 15:
		if dust != null:
			dust.visible = false
		if not battle.is_held("held_h"):
			spawn_tracked_effect(ice_end_scene, get_spawn_world_position("FlameEndOrigin"), actor.facing)
			actor.set_action("idle")
			return
	elif f >= 16 and f <= 80:
		if not battle.is_held("held_h"):
			if dust != null:
				dust.visible = false
			actor.set_action("idle")
			return
		var walking := false
		if battle.is_held("right"):
			battle.move_player(ice_walk_speed)
			walking = true
		if battle.is_held("left"):
			battle.move_player(-ice_walk_speed)
			walking = true
		if dust != null:
			dust.visible = walking
			if walking:
				dust.set_source_frame(_h_dust_frame)
				_h_dust_frame = (_h_dust_frame % 14) + 1
	elif dust != null:
		dust.visible = false


func _step_skill_w() -> void:
	var f: int = actor.source_frame
	var lc := get_overlay("LaserChargeFx")
	if f == 12 and buff_active:
		actor.seek_action_frame(25)
		f = actor.source_frame
	if f >= 11 and f <= 24:
		if not battle.is_held("held_w") and not buff_active:
			actor.seek_action_frame(68)
			return
	if f == 25:
		_laser_charge_age += 1
		if lc != null:
			lc.visible = true
			lc.set_source_frame(mini(_laser_charge_age, 14))
		if not battle.is_held("held_w"):
			if lc != null:
				lc.visible = false
			actor.seek_action_frame(26)
			return
	else:
		if lc != null:
			lc.visible = false
		if f == 67:
			actor.set_action("idle")


func _step_skill_e() -> void:
	var f: int = actor.source_frame
	if f >= 11 and f <= 13 and not battle.is_held("held_e"):
		actor.seek_action_frame(22)
		return
	if f == 21:
		actor.set_action("idle")


func _step_skill_v() -> void:
	var f: int = actor.source_frame
	if f == 14:
		battle.move_player(_v_grab_parent_offset.x * actor.facing)
		actor.set_action("idle")
		return
	if f >= 15 and f < 70:
		battle.pren = 2
	if f >= 68:
		battle.zab = ""
	if f >= 70:
		battle.pren = 0
	if f == 71:
		battle.zab = ""
		actor.set_action("idle")
		return
	if f >= 15 and f <= 67 and not battle.zab.is_empty():
		var track: Dictionary = _overlay_data.get("v_anchor", {}).get("track", {})
		var m: Array = track.get(str(f), [])
		if m.size() >= 6:
			for enemy: Node2D in battle.enemies:
				if enemy.identifier != battle.zab or enemy.hp <= 0:
					continue
				if not enemy.airborne:
					battle.lift_target(actor, enemy, enemy.vertical_speed - 2.0, "crt5_v_anchor", false)
				else:
					enemy.vertical_speed -= 2.0
					enemy.gravity_acceleration += 0.1
				enemy.position.x = Actor.twips(Actor.source_coordinate(actor.position.x) + (_v_grab_parent_offset.x + float(m[4])) * actor.facing)
				enemy.position.y = Actor.twips(Actor.source_coordinate(actor.position.y) + _v_grab_parent_offset.y + float(m[5]))


func _step_skill_t() -> void:
	var f: int = actor.source_frame
	var ec := get_overlay("ExtruderChargeFx")
	if f == 39:
		_extruder_charge_age += 1
		if ec != null:
			ec.visible = true
			ec.set_source_frame(mini(_extruder_charge_age, 13))
		# 4509 suction pull toward actor.x + 170 * facing
		var suction_rects: Array = _overlay_data.get("t_suction", {}).get("local_rects", [])
		var action_pm: Array = actor.definition.actions.skill_t.get("parent_matrix", [1, 0, 0, 1, 0, 0])
		var parent_tx: Transform2D = battle.to_matrix(action_pm)
		var target_x: float = actor.position.x + t_suction_offset_x * actor.facing
		for raw: Array in suction_rects:
			var box: Rect2 = actor.transform_rect(parent_tx * Rect2(raw[0], raw[1], raw[2], raw[3]))
			battle.add_active_box(box)
			for enemy: Node2D in battle.enemies:
				if enemy.hp <= 0:
					continue
				if battle.overlaps(box, enemy.hurt_rect()):
					if target_x > enemy.position.x:
						battle.shift_actor_x(enemy, t_suction_speed)
					elif target_x < enemy.position.x:
						battle.shift_actor_x(enemy, -t_suction_speed)
	else:
		if ec != null:
			ec.visible = false
		if f == 40 and concentrated_fire > 0:
			actor.seek_action_frame(75)
		elif f == 75:
			actor.set_action("idle")


func advance_air_action() -> void:
	var jr := get_overlay("JumpRise")
	var ja := get_overlay("JumpAir")
	if actor.state != "jump":
		if jr != null:
			jr.visible = false
		if ja != null:
			ja.visible = false
		return

	var f: int = actor.source_frame
	var jump_data: Dictionary = _overlay_data.get("jump", {})
	var parent_tx: Transform2D = battle.to_matrix(jump_data.get("parent_matrix", [1, 0, 0, 1, 0, 0]))

	# Air movement while not firing air cannon (6691 f4..33)
	if f >= 4 and _jump_air_frame == 1:
		if battle.is_held("right"):
			battle.move_player(air_move_speed)
			actor.set_facing(1)
		if battle.is_held("left"):
			battle.move_player(-air_move_speed)
			actor.set_facing(-1)
		_sync_overlays_transform()

	var rise_track: Dictionary = jump_data.get("rise_track", {})
	var air_track: Dictionary = jump_data.get("air_track", {})
	if rise_track.has(str(f)):
		if jr != null:
			var m: Array = rise_track[str(f)]
			var composed: Transform2D = parent_tx * battle.to_matrix(m)
			jr.position = composed.origin
			jr.visible = true
			jr.set_source_frame(1)
		if ja != null:
			ja.visible = false
		_jump_air_frame = 1
		_jump_glide_mode = 1
		_jump_air_hit.clear()
	elif air_track.has(str(f)):
		if jr != null:
			jr.visible = false
		var m: Array = air_track[str(f)]
		var composed: Transform2D = parent_tx * battle.to_matrix(m)
		if _jump_air_frame == 1 and battle.is_held("held_attack"):
			_jump_air_frame = 2
			_jump_air_hit.clear()
		elif _jump_air_frame >= 2 and _jump_air_frame < 7:
			_jump_air_frame += 1
		if ja != null:
			ja.position = composed.origin
			ja.visible = true
			ja.set_source_frame(clampi(_jump_air_frame, 1, 7))
		actor.air_action_frame = _jump_air_frame

		# Cannon fire physics & hitbox on 6689 f2..7
		if _jump_air_frame >= 2 and _jump_air_frame <= 7:
			battle.move_player(-air_recoil_speed * actor.facing)
			if _jump_glide_mode == 1:
				if actor.facing == 1:
					if battle.is_held("right"):
						_jump_glide_mode = 2
					elif battle.is_held("left"):
						_jump_glide_mode = 3
				else:
					if battle.is_held("left"):
						_jump_glide_mode = 2
					elif battle.is_held("right"):
						_jump_glide_mode = 3
			if _jump_glide_mode == 2:
				battle.move_player(air_glide_forward * actor.facing)
			elif _jump_glide_mode == 3:
				battle.move_player(air_glide_backward * actor.facing)
			if _jump_air_frame == 4:
				battle.audio.play_sfx("crt5_source_6590_sound_1", 13300.0 / 44100.0)
			var air_boxes: Array = jump_data.get("air_cannon_hitbox", {}).get(str(_jump_air_frame), [])
			for raw: Array in air_boxes:
				var box: Rect2 = actor.transform_rect(composed * Rect2(raw[0], raw[1], raw[2], raw[3]))
				battle.add_active_box(box)
				for enemy: Node2D in battle.enemies:
					if enemy.hp <= 0 or _jump_air_hit.has(enemy.identifier):
						continue
					if battle.overlaps(box, enemy.hurt_rect()):
						_jump_air_hit[enemy.identifier] = true
						if enemy.frozen:
							battle.frozen_hit(enemy, 2)
							battle.deal_damage(actor, enemy, air_cannon_damage, "crt5_air_cannon", false)
						else:
							battle.lift_target(actor, enemy, air_cannon_gravity, "crt5_air_cannon", false)
							battle.deal_damage(actor, enemy, air_cannon_damage, "crt5_air_cannon", false)
	else:
		if jr != null:
			jr.visible = false
		if ja != null:
			ja.visible = false


func _step_buff_timer() -> void:
	if buff_frame <= 1:
		return
	if buff_frame == buff_active_start:
		buff_active = true
		concentrated_fire = 1
	_update_buff_visual()
	if buff_frame == 12:
		battle.audio.play_sfx("crt5_source_6581_sound_1")
	buff_frame += 1
	if buff_frame > buff_total_frames:
		buff_frame = 1
		buff_active = false
		concentrated_fire = 0
		var bt := get_overlay("BuffTimer")
		if bt != null:
			bt.visible = false


func _update_buff_visual() -> void:
	var bt := get_overlay("BuffTimer")
	if bt != null:
		bt.visible = buff_frame > 1
		if bt.visible:
			var sample := int(_buff_sparse_map.get(str(buff_frame), 1))
			bt.set_source_frame(sample)
	_update_mibi_eye()


func marker_bonus(_target: Node2D, _frame: int) -> float:
	var bonus := 0.0
	if buff_frame >= 2 and buff_frame < buff_late_start:
		bonus += buff_marker2_normal
	elif buff_frame >= buff_late_start and buff_frame <= buff_total_frames:
		bonus += buff_marker2_late
	if actor.state == "skill_d" and actor.source_frame >= 7 and actor.source_frame <= 64:
		bonus += gatling_marker2_bonus
	return bonus


func spawn_tracked_effect(scene: PackedScene, world_pos: Vector2, dir := 1, extra: Dictionary = {}, depth := -1) -> EffectNode:
	if scene == null:
		push_error("Crt5Controller: missing effect PackedScene")
		return null
	var d: int = depth if depth >= 0 else int(battle.next_root_depth())
	var inst := spawn_effect_scene(scene, world_pos, dir, d) as EffectNode
	if inst == null:
		return null
	inst.configure(battle, actor, dir, extra)
	_active_effects.append(inst)
	return inst


func attach_steyr_sticky(scene: PackedScene, enemy: Node2D) -> void:
	if scene == null or not is_instance_valid(enemy):
		return
	var sticky := spawn_tracked_effect(scene, enemy.position, 1, {"target_enemy": enemy})
	if sticky != null:
		sticky.scale = enemy.visual_scale


func on_satellite_beam_finished() -> void:
	y_slot_frame = 2
	y_slot_playing = true
	actor.cooldowns["skill_y"] = y_slot_total_frames - 2


func _spawn_gaebolg() -> void:
	if gaebolg_punch_scene == null:
		return
	var stage_key := str(int(battle.stage.get("source_root_frame", 41)))
	var placements: Dictionary = actor.definition.get("crt5_gaebolg_placements", {})
	var pos := gaebolg_stage_position
	var depth := 551
	if placements.has(stage_key) and not placements[stage_key].is_empty():
		var row: Dictionary = placements[stage_key][0]
		pos = Vector2(float(row.matrix[4]), float(row.matrix[5]))
		depth = int(row.depth)
	# Gaebolg lives on the stage root layer (depth 551), matching original 4517
	var inst := gaebolg_punch_scene.instantiate() as EffectNode
	if inst == null:
		return
	battle.add_child(inst)
	inst.position = pos
	inst.z_index = clampi(depth, -4096, 4096)
	inst.configure(battle, actor, 1, {})
	_active_effects.append(inst)


func _start_awakening_cutin(start_f: int) -> void:
	if is_instance_valid(_cutin_node):
		_cutin_node.queue_free()
		_cutin_node = null
	if awakening_cutin_scene == null:
		return
	var node := awakening_cutin_scene.instantiate() as Node2D
	if node == null:
		return
	battle.add_child(node)
	var stage_key := str(int(battle.stage.get("source_root_frame", 41)))
	var cutin_geo: Dictionary = battle.database.assets.source_geometry.get("skill_cutin", {})
	var rows: Array = cutin_geo.get("root_placements_by_source_frame", {}).get(stage_key, [])
	if not rows.is_empty():
		var row: Dictionary = rows[0]
		node.position = Vector2(float(row.matrix[4]), float(row.matrix[5]))
		node.z_index = clampi(int(row.depth), -4096, 4096)
	var vis := node.get_node_or_null("Visual") as Node2D
	if vis != null and battle.database.assets.animations.has("hud_crt5_cutin"):
		vis.configure(battle.database.assets.animations["hud_crt5_cutin"])
		vis.set_source_frame(start_f)
	_cutin_node = node
	_cutin_frame = start_f
	_cutin_born = int(battle.session.run.source_ticks)


func _step_awakening_cutin() -> void:
	if not is_instance_valid(_cutin_node):
		return
	if _cutin_born == int(battle.session.run.source_ticks):
		return
	_cutin_frame += 1
	if _cutin_frame > 193:
		_cutin_node.queue_free()
		_cutin_node = null
		return
	var vis := _cutin_node.get_node_or_null("Visual") as Node2D
	if vis != null:
		vis.set_source_frame(_cutin_frame)


func _step_active_effects() -> void:
	for i in range(_active_effects.size() - 1, -1, -1):
		var eff: EffectNode = _active_effects[i]
		if not is_instance_valid(eff):
			_active_effects.remove_at(i)
			continue
		eff.step_tick()
		if eff.is_finished():
			eff.queue_free()
			_active_effects.remove_at(i)


func clear() -> void:
	super.clear()
	for eff: EffectNode in _active_effects:
		if is_instance_valid(eff):
			eff.queue_free()
	_active_effects.clear()
	if is_instance_valid(_cutin_node):
		_cutin_node.queue_free()
	_cutin_node = null
	buff_frame = 1
	buff_active = false
	concentrated_fire = 0
	if is_instance_valid(actor) and is_instance_valid(actor.visual):
		actor.visual.visible = true
	_reset_action_locals()


func snapshot_extra() -> Dictionary:
	return {
		"crt5": {
			"buff_frame": buff_frame,
			"buff_active": buff_active,
			"concentrated_fire": concentrated_fire,
			"y_slot_frame": y_slot_frame,
			"y_slot_playing": y_slot_playing,
			"space_slot_frame": space_slot_frame,
			"space_slot_playing": space_slot_playing,
			"active_effects": _active_effects.size(),
			"effect_kinds": _active_effects.map(func(e: EffectNode) -> String: return e.effect_kind),
			"gatling_diagonal": _gatling_diagonal,
			"using_av6": _using_av6,
			"mibi_eye_visible": (get_overlay("MiracleVisionEye") != null and get_overlay("MiracleVisionEye").visible),
		}
	}
