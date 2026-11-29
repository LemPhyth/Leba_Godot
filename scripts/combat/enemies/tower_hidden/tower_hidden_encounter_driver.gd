extends Node
## Live encounter driver for Tower & Hidden Stages.
## Attached onto a Battle instance (by tower_hidden_stage_layout standalone runner or
## @integrator's battle_hooks) to drive:
## 1. Mixed-type multi-enemy roster spawning (`stage.enemy_types` / `stage.enemy_hps`)
## 2. 25 Hz stepping of all 8 exclusive enemy/boss AI controllers (`EnemyAIController`)
## 3. Effect prefab spawning (`scenes/effects/tower_hidden/*.tscn`)
## 4. Stage hazards (F85 13F totem 8793, F87 15F nuclear countdown 8728, F96 map darken `암전`)
## 5. Audio triggering for 9411.mp3 / 9638.mp3 BGM and 9320/9327/9328 SFX.

const TowerManager = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")
const FX_TOTEM_SCENE := "res://scenes/effects/tower_hidden/fx_8793_totem.tscn"
const FX_NUKE_SCENE := "res://scenes/effects/tower_hidden/fx_8728_nuke.tscn"

var battle: Node2D
var tower_manager := TowerManager.new()
var controllers: Array[Node] = []
var spawned_effects: Array[Node2D] = []
var _last_tick := -1
var _darken_overlay: ColorRect
var _stage_banner: Label
var _nuke_spawned := false


func attach(owner_battle: Node2D) -> void:
	battle = owner_battle
	name = "TowerHiddenEncounterDriver"
	if get_parent() != battle:
		battle.add_child(self)
	_upgrade_mixed_enemy_roster()
	_bind_controllers()
	_setup_stage_hazards()
	_setup_stage_visuals()


func _upgrade_mixed_enemy_roster() -> void:
	if not is_instance_valid(battle):
		return
	var stage: Dictionary = battle.stage
	var types: Array = stage.get("enemy_types", [])
	var hps: Array = stage.get("enemy_hps", [])
	if types.is_empty():
		return
	var db: RefCounted = battle.database
	var diff_mult := 1.0
	if int(stage.get("tower_floor", 0)) <= 0 and not battle.is_training():
		diff_mult = float(db.difficulties.get(battle.session.run.difficulty_id, {}).get("enemy_hp_multiplier", 1.0))

	# Replace any slot whose spawned enemy doesn't match the authored per-slot enemy_type or HP
	for idx in range(mini(types.size(), battle.enemies.size())):
		var desired_type := str(types[idx])
		var desired_hp := float(hps[idx]) * diff_mult if idx < hps.size() else float(stage.get("enemy_hp", 500.0)) * diff_mult
		var existing: Node2D = battle.enemies[idx]
		var existing_sid := int(existing.definition.get("source_id", 0)) if is_instance_valid(existing) else 0
		var desired_def: Dictionary = db.enemy_definition(desired_type)
		if desired_def.is_empty():
			continue
		var desired_sid := int(desired_def.get("source_id", 0))
		if desired_sid == existing_sid and desired_type == str(stage.get("enemy_type", "")):
			existing.definition.max_hp = desired_hp
			existing.hp = desired_hp
			existing.queue_redraw()
			continue
		# Rebuild actor cleanly with the slot's exact enemy definition & scene
		desired_def.max_hp = desired_hp
		var pos: Vector2 = existing.position
		var scl: Vector2 = existing.visual_scale
		var z_val: int = existing.z_index
		if is_instance_valid(existing):
			existing.queue_free()
		var replacement: Node2D = battle._make_actor("enemy_%d" % idx, "enemy", desired_def, pos, scl)
		replacement.ground_y = float(stage.floor_y)
		if desired_sid != 9307 and not battle.is_training():
			replacement.position.y = replacement.ground_y
		replacement.z_index = z_val
		if desired_sid != 9307 and is_instance_valid(battle.player):
			replacement.set_facing(-1 if replacement.position.x > battle.player.position.x else 1)
		else:
			replacement.set_facing(1)
		battle.enemies[idx] = replacement


func _bind_controllers() -> void:
	controllers.clear()
	if not is_instance_valid(battle):
		return
	for enemy: Node2D in battle.enemies:
		if not is_instance_valid(enemy):
			continue
		var ctrl := enemy.get_node_or_null("Controller")
		if ctrl == null or ctrl is MidEnemyController or ctrl is LateEnemyController:
			continue
		if ctrl.has_method("bind"):
			ctrl.bind(enemy, battle)
			if ctrl.has_signal("effect_requested") and not ctrl.effect_requested.is_connected(_on_effect_requested):
				ctrl.effect_requested.connect(_on_effect_requested)
			if ctrl.has_signal("boss_event") and not ctrl.boss_event.is_connected(_on_boss_event):
				ctrl.boss_event.connect(_on_boss_event)
			controllers.append(ctrl)


func _setup_stage_hazards() -> void:
	if not is_instance_valid(battle):
		return
	var floor_num := int(battle.stage.get("tower_floor", 0))
	if floor_num == 13:
		_spawn_effect(FX_TOTEM_SCENE, Vector2(275.0, float(battle.stage.get("floor_y", 362.1))), 1, {"hazard": "tower_13f_totem"})
	elif floor_num == 15 and not _nuke_spawned:
		_nuke_spawned = true
		_spawn_effect(FX_NUKE_SCENE, Vector2(275.0, float(battle.stage.get("floor_y", 362.1))), 1, {"hazard": "tower_15f_nuke"})


func _setup_stage_visuals() -> void:
	if not is_instance_valid(battle):
		return
	# Screen-darken overlay for Magic Sword Hyperion (root_96 암전)
	_darken_overlay = ColorRect.new()
	_darken_overlay.name = "HyperionDarkenOverlay"
	_darken_overlay.color = Color(0.05, 0.0, 0.12, 0.0)
	_darken_overlay.position = Vector2.ZERO
	_darken_overlay.size = Vector2(550.0, 400.0)
	_darken_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_darken_overlay.z_index = 2500
	battle.add_child(_darken_overlay)


func _process(_delta: float) -> void:
	if not is_instance_valid(battle) or battle.ended or battle.paused:
		return
	if battle.session == null or battle.session.run.is_empty():
		return
	var cur_tick := int(battle.session.run.get("source_ticks", 0))
	if cur_tick == _last_tick:
		return
	_last_tick = cur_tick
	step_all_controllers(cur_tick)


func step_all_controllers(tick: int, extra_context: Dictionary = {}) -> void:
	if not is_instance_valid(battle):
		return
	var ctx := {
		"combo": battle.combo,
		"enemies": battle.enemies,
		"any_key_pressed": not battle._presses.is_empty(),
	}
	ctx.merge(extra_context, true)
	for ctrl: Node in controllers:
		if is_instance_valid(ctrl) and ctrl.has_method("step_tick"):
			ctrl.step_tick(battle, battle.player, tick, ctx)


func _on_effect_requested(scene_path: String, world_pos: Vector2, facing_dir: int, payload: Dictionary) -> void:
	_spawn_effect(scene_path, world_pos, facing_dir, payload)


func _spawn_effect(scene_path: String, world_pos: Vector2, facing_dir: int, _payload: Dictionary) -> Node2D:
	if not is_instance_valid(battle) or not ResourceLoader.exists(scene_path):
		return null
	var packed: PackedScene = ResourceLoader.load(scene_path) as PackedScene
	if packed == null:
		return null
	var node: Node2D = packed.instantiate() as Node2D
	if node == null:
		return null
	node.position = world_pos
	node.scale.x = -absf(node.scale.x) if facing_dir < 0 else absf(node.scale.x)
	node.z_index = 1200
	if "audio_director" in node:
		node.audio_director = battle.audio
	battle.add_child(node)
	spawned_effects.append(node)
	return node


func _on_boss_event(kind: String, payload: Dictionary) -> void:
	if not is_instance_valid(battle):
		return
	if kind == "map_darken" and is_instance_valid(_darken_overlay):
		var on := bool(payload.get("active", false))
		_darken_overlay.color = Color(0.05, 0.0, 0.12, 0.42 if on else 0.0)
	elif kind == "true_ending_progress":
		var stage_val := int(payload.get("true_ending_stage", 0))
		if stage_val > 0 and battle.session != null:
			tower_manager.ensure_profile_fields(battle.session.profile)
			battle.session.profile.progress.true_ending_stage = maxi(int(battle.session.profile.progress.true_ending_stage), stage_val)
	elif kind == "true_ending_unlocked" and battle.session != null:
		tower_manager.ensure_profile_fields(battle.session.profile)
		battle.session.profile.progress.met_magic_sword = 1
		battle.session.profile.progress.ending_type = 2
	elif kind == "tower_floor10_awaken_unlock" and battle.session != null:
		tower_manager.ensure_profile_fields(battle.session.profile)
		var cid := str(battle.session.run.get("character_id", battle.session.profile.selection.get("character_id", "crt_0")))
		if cid in ["crt_0", "crt_1", "crt_2", "crt_3"]:
			var qk := "awaken_%d_2" % (int(cid.trim_prefix("crt_")) + 1)
			if int(battle.session.profile.quests.get(qk, 0)) == 0:
				battle.session.profile.quests[qk] = 1
