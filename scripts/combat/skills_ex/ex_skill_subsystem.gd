class_name ExSkillSubsystem
extends Node
## Unified decoupled subsystem for all 16 HUD EX / 2nd-Awakening / Weapon-EX / Master-EX skills
## plus crt_3 w3 Sword Wave Draw and all 66 assigned original SWF sounds.
##
## Thin integration contract (zero changes required to battle.gd during parallel construction):
##   - bind(battle_ref, actor_ref)
##   - try_handle_input(battle_ref, actor_ref, cmd) -> bool
##   - step_tick(cmd) -> void
##   - on_action_event(actor_ref, event) -> bool
##   - on_player_hit_enemy(target) -> void
##   - is_actor_invincible() -> bool
##   - get_hud_slots() -> Array[Dictionary]

const Visual = preload("res://scripts/combat/source_sprite.gd")
const DANGER_AURA_ANIM := preload("res://generated/animations/ex_skills/ex_crt0_danger_aura.tres")
const DANGER_STRIKE_SCENE_PATH := "res://scenes/effects/ex_skills/crt0_danger_strike.tscn"
const HUD_ICONS_ANIM := preload("res://generated/animations/ex_skills/ex_hud_icons.tres")

signal skill_cast(skill_id: String, crt: int)
signal skill_rejected(skill_id: String, reason: String)
signal effect_spawned(effect_node: Node)

var battle: Node
var actor: Node2D
var sfx_router: CombatSfxRouter = CombatSfxRouter.new()

var _cooldowns: Dictionary = {}
var _awaken2_held: Dictionary = {}  # skill_id -> true while 2nd awakening effect is active
var _active_cast: ExSkillEffectNode = null
var _world_effects: Array[ExSkillEffectNode] = []
var _cutins: Array[ExCutinOverlay] = []

# Persistent per-class EX states
var flying_c4_throw_count := 0
var flying_c4_attached: Dictionary = {}  # enemy.identifier -> {"target": Node2D, "count": int, "blinking": bool}
var danger_close_ticks := 0
var _danger_aura_visual: Node2D = null
var _igi_array: ExIgiEffect = null

# Deterministic RNG support for tests
var _rng := RandomNumberGenerator.new()
var _forced_randf := -1.0


func _init() -> void:
	_rng.seed = 20261129


func bind(battle_ref: Node, actor_ref: Node2D = null) -> void:
	battle = battle_ref
	actor = actor_ref if actor_ref != null else (battle_ref.player if battle_ref != null else null)


func get_sfx_router() -> CombatSfxRouter:
	return sfx_router


func set_rng_seed(seed_val: int) -> void:
	_rng.seed = seed_val
	_forced_randf = -1.0


func set_forced_randf(val: float) -> void:
	_forced_randf = val


func next_randf() -> float:
	if _forced_randf >= 0.0:
		return _forced_randf
	return _rng.randf()


func is_casting() -> bool:
	return is_instance_valid(_active_cast) and not _active_cast.is_finished()


func is_actor_invincible() -> bool:
	if is_instance_valid(_active_cast) and not _active_cast.is_finished() and _active_cast.is_invincible_now():
		return true
	for fx: ExSkillEffectNode in _world_effects:
		if is_instance_valid(fx) and not fx.is_finished() and fx.is_invincible_now():
			return true
	return false


func get_cooldown(skill_id: String) -> int:
	return int(_cooldowns.get(skill_id, 0))


func start_cooldown(skill_id: String) -> void:
	var spec := ExSkillCatalog.get_skill(skill_id)
	if spec.is_empty():
		return
	if _is_zero_cd_cheat():
		_cooldowns[skill_id] = 0
		return
	_cooldowns[skill_id] = int(spec.cooldown_frames)


func release_awaken2_cooldown_hold(skill_id: String) -> void:
	_awaken2_held.erase(skill_id)
	start_cooldown(skill_id)


func apply_zero_cooldown() -> void:
	for k: String in _cooldowns.keys():
		_cooldowns[k] = 0
	_awaken2_held.clear()


func on_player_death() -> void:
	# Original Flash f17 resets 2nd awakening gauges back to initial cooldown state
	for sid: String in ExSkillCatalog.SKILLS.keys():
		var spec: Dictionary = ExSkillCatalog.SKILLS[sid]
		if str(spec.category) == "awaken2":
			_awaken2_held.erase(sid)
			_cooldowns[sid] = int(spec.cooldown_frames)
	if is_instance_valid(_active_cast):
		_active_cast.force_finish()
		_active_cast.queue_free()
		_active_cast = null
	danger_close_ticks = 0
	if is_instance_valid(_danger_aura_visual):
		_danger_aura_visual.visible = false


func _profile() -> Dictionary:
	if battle == null or battle.session == null:
		return {}
	return battle.session.profile


func _is_infinite_currency() -> bool:
	return bool(_profile().get("cheats", {}).get("infinite_currency", false))


func _is_zero_cd_cheat() -> bool:
	return bool(_profile().get("cheats", {}).get("thereisnospoon", false))


func _can_afford_cubes(cost: int) -> bool:
	if cost <= 0 or _is_infinite_currency():
		return true
	return int(_profile().get("progress", {}).get("clear_cubes", 0)) >= cost


func _spend_cubes(cost: int) -> void:
	if cost <= 0 or _is_infinite_currency():
		return
	var prog: Dictionary = _profile().get("progress", {})
	prog["clear_cubes"] = maxi(0, int(prog.get("clear_cubes", 0)) - cost)


func _current_crt(actor_ref: Node2D) -> int:
	if actor_ref == null or not actor_ref.definition.has("source_crt"):
		return -1
	return int(actor_ref.definition.source_crt)


func _check_allowed_state(spec: Dictionary, actor_ref: Node2D) -> bool:
	if actor_ref == null or actor_ref.hp <= 0 or actor_ref.state == "dead":
		return false
	var allowed: Array = spec.get("allowed_states", [])
	return allowed.is_empty() or (actor_ref.state in allowed)


func try_handle_input(battle_ref: Node, actor_ref: Node2D, cmd: Dictionary) -> bool:
	bind(battle_ref, actor_ref)
	if battle == null or actor == null or actor.hp <= 0:
		return false
	var crt := _current_crt(actor)
	if crt < 0 or crt > 3:
		return false

	# If an EX skill cast is already active, allow only M-61 manual detonate or Igi Phase 2
	if is_casting():
		return false

	# Check crt_3 Igi Phase 2 trigger first when pressing skill_space while sword array is active
	if crt == 3 and bool(cmd.get("skill_space", false)) and is_instance_valid(_igi_array) and _igi_array.is_phase2_ready():
		var p2_mp := float(ExSkillCatalog.SKILLS["crt3_igi"].get("phase2_mp_cost", 20.0))
		if actor.mp < p2_mp:
			skill_rejected.emit("crt3_igi", "insufficient_mp_phase2")
			return false
		var target := _find_living_enemy()
		actor.mp = maxf(0.0, actor.mp - p2_mp)
		_igi_array.trigger_phase2(target)
		skill_cast.emit("crt3_igi_phase2", crt)
		return true

	# Check crt_0 M-61 manual detonation if mine is armed and Shift pressed
	if crt == 0 and bool(cmd.get("skill_ex_shift", false)):
		for fx: ExSkillEffectNode in _world_effects:
			if fx is ExM61MineEffect and fx.mode == "mine" and not fx._triggered and fx.current_frame == 23:
				fx.trigger_detonate()
				return true

	# Priority order matching original Flash HUD slots
	for input_key: String in ["skill_space", "skill_b", "skill_ex_ctrl", "skill_ex_shift", "skill_w3_wave"]:
		if not bool(cmd.get(input_key, false)):
			continue
		var spec := ExSkillCatalog.find_skill_for_input(crt, input_key, _profile())
		if spec.is_empty():
			continue
		return _try_cast_skill(spec, cmd)
	return false


func _try_cast_skill(spec: Dictionary, _cmd: Dictionary) -> bool:
	var sid := str(spec.id)
	var crt := int(spec.crt)
	if not ExSkillCatalog.is_unlocked(spec, _profile()):
		skill_rejected.emit(sid, "locked")
		return false
	if not _check_allowed_state(spec, actor):
		skill_rejected.emit(sid, "invalid_state")
		return false
	if bool(_awaken2_held.get(sid, false)) and not _is_zero_cd_cheat():
		skill_rejected.emit(sid, "awaken2_active")
		return false
	if get_cooldown(sid) > 0 and not _is_zero_cd_cheat():
		skill_rejected.emit(sid, "cooldown")
		return false

	# Special dual-mode handling for crt_0 Flying C4 (throw up to 5 charges, then detonate)
	if sid == "crt0_flying_c4":
		return _try_cast_flying_c4(spec)

	var mp_cost := float(spec.get("mp_cost", 0.0))
	var hp_cost := float(spec.get("hp_cost", 0.0))
	var cube_cost := int(spec.get("cube_cost", 0))
	if actor.mp < mp_cost:
		skill_rejected.emit(sid, "insufficient_mp")
		return false
	if hp_cost > 0.0 and actor.hp <= hp_cost:
		skill_rejected.emit(sid, "insufficient_hp")
		return false
	if not _can_afford_cubes(cube_cost):
		skill_rejected.emit(sid, "insufficient_cubes")
		return false

	# Spend resources
	if mp_cost > 0.0:
		actor.mp = maxf(0.0, actor.mp - mp_cost)
	if hp_cost > 0.0:
		actor.hp = maxf(1.0, actor.hp - hp_cost)
	_spend_cubes(cube_cost)

	# Cooldown management (2nd awakening holds CD until effect completes unless zero-CD cheat)
	if bool(spec.get("awaken2_hold_cd", false)) and not _is_zero_cd_cheat():
		_awaken2_held[sid] = true
		_cooldowns[sid] = int(spec.cooldown_frames)
	else:
		start_cooldown(sid)

	var scene := ResourceLoader.load(str(spec.prefab)) as PackedScene
	if scene == null:
		skill_rejected.emit(sid, "missing_prefab")
		return false
	var fx := scene.instantiate() as ExSkillEffectNode
	if fx == null:
		skill_rejected.emit(sid, "invalid_prefab")
		return false
	fx.skill_id = sid
	battle.dynamic_layer_parent(0).add_child(fx)
	fx.position = actor.position
	fx.z_index = actor.z_index + 2
	fx.configure_ex(self, battle, actor, actor.facing, {"mode": "cast"})
	_active_cast = fx
	battle.record_event("ex_skill_cast", {"skill_id": sid, "crt": crt, "category": spec.category})
	skill_cast.emit(sid, crt)
	effect_spawned.emit(fx)
	return true


func _try_cast_flying_c4(spec: Dictionary) -> bool:
	# Original AS2 (DefineSprite_4092/frame_2 keyDown):
	# - Both throw (c42 < 5) and detonate (c42 == 5) require actor.mp >= 7.
	# - Throw phase spends 0 MP and 0 cubes.
	# - Detonate phase spends 7 MP + 2 cubes and starts 620f cooldown.
	var sid := "crt0_flying_c4"
	var max_charges := int(spec.get("max_charges", 5))
	var mode := "detonate" if flying_c4_throw_count >= max_charges else "throw"
	var mp_cost := float(spec.mp_cost)
	var cube_cost := int(spec.detonate_cube_cost) if mode == "detonate" else 0
	if actor.mp < mp_cost:
		skill_rejected.emit(sid, "insufficient_mp")
		return false
	if not _can_afford_cubes(cube_cost):
		skill_rejected.emit(sid, "insufficient_cubes")
		return false
	if mode == "detonate":
		actor.mp = maxf(0.0, actor.mp - mp_cost)
		_spend_cubes(cube_cost)
		start_cooldown(sid)
		if not has_attached_flying_c4():
			flying_c4_throw_count = 0
			battle.record_event("ex_skill_cast", {"skill_id": sid, "mode": "detonate_empty", "charges": 0})
			skill_cast.emit(sid, 0)
			return true

	var scene := ResourceLoader.load(str(spec.prefab)) as PackedScene
	if scene == null:
		return false
	var fx := scene.instantiate() as ExSkillEffectNode
	fx.skill_id = sid
	battle.dynamic_layer_parent(0).add_child(fx)
	fx.position = actor.position
	fx.z_index = actor.z_index + 2
	fx.configure_ex(self, battle, actor, actor.facing, {"mode": mode})
	_active_cast = fx
	battle.record_event("ex_skill_cast", {"skill_id": sid, "mode": mode, "charges": flying_c4_throw_count})
	skill_cast.emit(sid, 0)
	effect_spawned.emit(fx)
	return true


func has_attached_flying_c4() -> bool:
	for entry: Dictionary in flying_c4_attached.values():
		var target: Node2D = entry.get("target") as Node2D
		if is_instance_valid(target) and target.hp > 0 and int(entry.get("count", 0)) > 0:
			return true
	return false


func try_spend_flying_c4_detonate_cost() -> bool:
	if actor == null:
		return false
	var spec := ExSkillCatalog.SKILLS["crt0_flying_c4"]
	var mp_cost := float(spec.mp_cost)
	var cube_cost := int(spec.detonate_cube_cost)
	if actor.mp < mp_cost or not _can_afford_cubes(cube_cost):
		return false
	actor.mp = maxf(0.0, actor.mp - mp_cost)
	_spend_cubes(cube_cost)
	return true


func add_flying_c4_throw_count(delta: int) -> void:
	flying_c4_throw_count = clampi(flying_c4_throw_count + delta, 0, 5)


func attach_flying_c4_to_enemy(target: Node2D) -> void:
	if target == null:
		return
	var entry: Dictionary = flying_c4_attached.get(target.identifier, {"target": target, "count": 0, "blinking": false})
	entry["target"] = target
	entry["count"] = mini(5, int(entry.count) + 1)
	flying_c4_attached[target.identifier] = entry


func blink_flying_c4_charges() -> void:
	for entry: Dictionary in flying_c4_attached.values():
		entry["blinking"] = true


func detonate_all_flying_c4(attacker: Node2D) -> void:
	if battle != null:
		for entry: Dictionary in flying_c4_attached.values():
			var target: Node2D = entry.get("target") as Node2D
			var cnt := int(entry.get("count", 0))
			if is_instance_valid(target) and target.hp > 0 and cnt > 0:
				battle.lift_target(attacker, target, -8.0, "crt0_flying_c4_detonate", true)
				battle.deal_damage(attacker, target, 65.0 * float(cnt), "crt0_flying_c4_detonate", false)
		if battle.database != null and battle.database.assets.audio.sfx.has("c4_blast"):
			battle.play_source_audio("c4_blast", 2)
	flying_c4_attached.clear()
	flying_c4_throw_count = 0


func activate_danger_close_buff(ticks: int = 513) -> void:
	danger_close_ticks = maxi(danger_close_ticks, ticks)
	if battle != null and is_instance_valid(actor):
		if not is_instance_valid(_danger_aura_visual):
			_danger_aura_visual = Visual.new()
			_danger_aura_visual.name = "DangerCloseAura"
			actor.visual_parent().add_child(_danger_aura_visual)
			_danger_aura_visual.configure(DANGER_AURA_ANIM.to_runtime())
		_danger_aura_visual.visible = true


func register_igi_array(arr: ExSkillEffectNode) -> void:
	if is_instance_valid(_igi_array) and _igi_array != arr:
		_igi_array.force_finish()
		_igi_array.queue_free()
	_igi_array = arr as ExIgiEffect


func spawn_world_effect(scene: PackedScene, world_pos: Vector2, dir: int, extra: Dictionary = {}) -> ExSkillEffectNode:
	if battle == null or scene == null:
		return null
	var fx := scene.instantiate() as ExSkillEffectNode
	if fx == null:
		return null
	battle.dynamic_layer_parent(0).add_child(fx)
	fx.position = world_pos
	fx.z_index = (actor.z_index + 3) if is_instance_valid(actor) else 50
	fx.configure_ex(self, battle, actor, dir, extra)
	_world_effects.append(fx)
	effect_spawned.emit(fx)
	return fx


func spawn_cutin(crt: int) -> ExCutinOverlay:
	if battle == null:
		return null
	var overlay := ExCutinOverlay.new()
	overlay.name = "ExCutin_%d" % crt
	battle.add_child(overlay)
	if overlay.configure_cutin(crt, battle):
		_cutins.append(overlay)
		return overlay
	overlay.queue_free()
	return null


func on_player_hit_enemy(target: Node2D) -> void:
	if battle == null or target == null or target.hp <= 0:
		return
	# crt_0 Danger Close (4556 active): 40% chance spawns 1142 artillery strike at (target.x, 365)
	if danger_close_ticks > 0:
		if next_randf() < 0.40:
			var scene := ResourceLoader.load(DANGER_STRIKE_SCENE_PATH) as PackedScene
			if scene != null:
				spawn_world_effect(scene, Vector2(target.position.x, 365.0), 1, {"mode": "strike"})
	# crt_3 Igi (5789 array active): spawns 1131 piercing sword on player hit
	if is_instance_valid(_igi_array) and _igi_array.is_phase2_ready():
		_igi_array.spawn_passive_sword(target)


func on_action_event(actor_ref: Node2D, event: Dictionary) -> bool:
	if battle == null or battle.audio == null:
		return false
	var ev_key := str(event.get("ex_sfx_event", event.get("sfx_event", "")))
	if not ev_key.is_empty():
		return not sfx_router.play_base_combat_event(battle.audio, ev_key).is_empty()
	var sprite_id := int(event.get("sprite_id", 0))
	var frame := int(event.get("source_frame", event.get("frame", 0)))
	if sprite_id > 0 and frame > 0:
		return not sfx_router.play_for_sprite_frame(battle.audio, sprite_id, frame).is_empty()
	# Also support automatic crt_3 w3 sword wave hook on Draw Sword (6124 f2)
	if actor_ref != null and str(event.get("type", "")) == "crt3_draw_sword_start":
		var wid := int(_profile().get("equipment", {}).get("weapons", {}).get("crt_3", 0))
		if wid == 3 or bool(_profile().get("cheats", {}).get("weaponmaster", false)):
			return _try_cast_skill(ExSkillCatalog.SKILLS["crt3_w3_sword_wave"], {})
	return false


func step_tick(cmd: Dictionary = {}) -> void:
	# 1. Tick cooldowns (except 2nd awakenings currently held active)
	if _is_zero_cd_cheat():
		apply_zero_cooldown()
	else:
		for sid: String in _cooldowns.keys():
			if bool(_awaken2_held.get(sid, false)):
				continue
			if int(_cooldowns[sid]) > 0:
				_cooldowns[sid] = int(_cooldowns[sid]) - 1

	# 2. Tick Danger Close aura (4556)
	if danger_close_ticks > 0:
		danger_close_ticks -= 1
		if is_instance_valid(_danger_aura_visual):
			var aura_frames := [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]
			var sf: int = aura_frames[(513 - danger_close_ticks) % aura_frames.size()]
			_danger_aura_visual.set_source_frame(sf)
			_danger_aura_visual.visible = danger_close_ticks > 0
	elif is_instance_valid(_danger_aura_visual):
		_danger_aura_visual.visible = false

	# 3. Step active cast
	if is_instance_valid(_active_cast):
		_active_cast.step_with_input(cmd)
		if _active_cast.is_finished():
			_active_cast.queue_free()
			_active_cast = null

	# 4. Step world effects
	for i in range(_world_effects.size() - 1, -1, -1):
		var fx := _world_effects[i]
		if not is_instance_valid(fx):
			_world_effects.remove_at(i)
			continue
		fx.step_with_input(cmd)
		if fx.is_finished():
			if fx == _igi_array:
				_igi_array = null
			fx.queue_free()
			_world_effects.remove_at(i)

	# 5. Step cut-ins
	for i in range(_cutins.size() - 1, -1, -1):
		var ci := _cutins[i]
		if not is_instance_valid(ci):
			_cutins.remove_at(i)
			continue
		ci.step_tick()
		if ci.finished:
			ci.queue_free()
			_cutins.remove_at(i)


func get_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var crt := _current_crt(actor)
	if crt < 0 or crt > 3:
		return slots
	var prof := _profile()
	var icon_frames: Array = HUD_ICONS_ANIM.frames if HUD_ICONS_ANIM != null else []
	for spec: Dictionary in ExSkillCatalog.get_skills_for_crt(crt):
		var sid := str(spec.id)
		var hud_id := int(spec.hud_sprite_id)
		var unlocked := ExSkillCatalog.is_unlocked(spec, prof)
		var cd_rem := get_cooldown(sid)
		var cd_tot := int(spec.cooldown_frames)
		var region := [0, 0, 32, 32]
		for fd: Dictionary in icon_frames:
			if int(fd.source_frame) == hud_id:
				region = fd.region
				break
		slots.append({
			"id": sid,
			"display_name": str(spec.display_name),
			"category": str(spec.category),
			"input": str(spec.input),
			"hud_sprite_id": hud_id,
			"unlocked": unlocked,
			"ready": unlocked and cd_rem == 0 and not bool(_awaken2_held.get(sid, false)),
			"cooldown_remaining": cd_rem,
			"cooldown_total": cd_tot,
			"icon_tres": ExSkillCatalog.HUD_ICONS_TRES,
			"icon_region": region,
			"charges": flying_c4_throw_count if sid == "crt0_flying_c4" else 0,
			"phase2_ready": (sid == "crt3_igi" and is_instance_valid(_igi_array) and _igi_array.is_phase2_ready()),
		})
	return slots


func _find_living_enemy() -> Node2D:
	if battle == null:
		return null
	var best: Node2D = null
	var best_dist := INF
	for enemy: Node2D in battle.enemies:
		if not is_instance_valid(enemy) or enemy.hp <= 0:
			continue
		var d := absf(enemy.position.x - actor.position.x)
		if d < best_dist:
			best_dist = d
			best = enemy
	return best


func snapshot() -> Dictionary:
	return {
		"casting": is_casting(),
		"active_skill": _active_cast.skill_id if is_instance_valid(_active_cast) else "",
		"active_frame": _active_cast.current_frame if is_instance_valid(_active_cast) else 0,
		"invincible": is_actor_invincible(),
		"world_effect_count": _world_effects.size(),
		"cutin_count": _cutins.size(),
		"cooldowns": _cooldowns.duplicate(),
		"awaken2_held": _awaken2_held.duplicate(),
		"flying_c4_throw_count": flying_c4_throw_count,
		"danger_close_ticks": danger_close_ticks,
		"igi_phase2_ready": is_instance_valid(_igi_array) and _igi_array.is_phase2_ready(),
	}


func clear() -> void:
	if is_instance_valid(_active_cast):
		_active_cast.force_finish()
		_active_cast.queue_free()
		_active_cast = null
	for fx: ExSkillEffectNode in _world_effects:
		if is_instance_valid(fx):
			fx.force_finish()
			fx.queue_free()
	_world_effects.clear()
	for ci: ExCutinOverlay in _cutins:
		if is_instance_valid(ci):
			ci.queue_free()
	_cutins.clear()
	if is_instance_valid(_danger_aura_visual):
		_danger_aura_visual.queue_free()
		_danger_aura_visual = null
	_igi_array = null
	_cooldowns.clear()
	_awaken2_held.clear()
	flying_c4_throw_count = 0
	flying_c4_attached.clear()
	danger_close_ticks = 0
