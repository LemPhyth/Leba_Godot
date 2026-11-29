extends Node2D
## Standalone Real-GL Preview Harness for Stage 3-6 (Mid-Mainline).
## Loads ContentDB + merges data/patches/patch_stages_mid.json in memory without
## touching any controlled file, then instantiates the real authored stage scene,
## real player Combatant, real enemy_<id>.tscn actors, and MidEnemySubsystem.
##
## CLI args (after --):
##   --mid-stage=root_16      Stage ID (root_12..root_32)
##   --mid-action=combo       Optional forced action on Enemy0 to showcase attack frames
##   --mid-wake-hyunmoo       Optional flag to wake Hyunmoo (8045) & 7913 in root_24

const ContentDB = preload("res://scripts/core/content_db.gd")
const MidSub = preload("res://scripts/combat/enemies/mid/mid_enemy_subsystem.gd")
const Clock = preload("res://scripts/core/source_clock.gd")

var _stage_id := "root_16"
var _forced_action := ""
var _wake_hyunmoo := false
var _trigger_hazard := false
var _db: RefCounted
var _sub: MidEnemySubsystem
var _stage_node: Node2D
var player: Node2D
var _enemies: Array[Node2D] = []
var _clock := Clock.new()
var _ticks := 0
var _bounds: Array = [0.0, 550.0]


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mid-stage="):
			_stage_id = arg.trim_prefix("--mid-stage=").strip_edges()
		elif arg.begins_with("--mid-action="):
			_forced_action = arg.trim_prefix("--mid-action=").strip_edges()
		elif arg == "--mid-wake-hyunmoo":
			_wake_hyunmoo = true
		elif arg == "--mid-trigger-hazard":
			_trigger_hazard = true

	_db = ContentDB.new()
	_db.load_all()
	MidSub.apply_patch_to_database(_db)

	var packed: PackedScene = _db.stage_scenes.get(_stage_id)
	if packed == null:
		push_error("StagesMidPreview: unknown stage " + _stage_id)
		return
	var stage_rules: Dictionary = _db.stages.get(_stage_id, {})

	# Instantiate stage scene directly as child (preventing stage_layout standalone redirect)
	_stage_node = packed.instantiate() as Node2D
	add_child(_stage_node)

	# CLEAR intermission scenes render directly without Battle actors
	if bool(stage_rules.get("clear_screen", false)):
		if _stage_node.has_method("set_clear_time"):
			_stage_node.set_clear_time("01分 23秒 45")
		return

	# Configure SourceHUD to display CRT0 cleanly (mirroring Battle)
	var hud := _stage_node.get_node_or_null("HUD")
	if hud != null and hud.has_method("configure"):
		hud.configure(_db.assets, null, 0, stage_rules.get("source_depths", {}))

	_bounds = stage_rules.get("bounds", [0.0, 550.0])
	var floor_y := float(stage_rules.get("floor_y", 360.15))

	# Reparent & configure real Player actor in world coordinates (1:1 with battle.gd._make_actor)
	var pspawn := _stage_node.get_node_or_null("PlayerSpawn") as Node2D
	if pspawn != null:
		player = pspawn.get_node_or_null("Actor") as Node2D
		if player != null:
			pspawn.remove_child(player)
			add_child(player)
			var pchar: Dictionary = _db.characters["crt_0"].duplicate(true)
			pchar.max_hp = float(stage_rules.get("player_max_hp", 100.0))
			pchar.max_mp = float(stage_rules.get("player_max_mp", 100.0))
			player.configure("player", "player", pchar, _db.assets)
			player.position = pspawn.position
			player.visual_scale = pspawn.scale
			player.z_index = pspawn.z_index
			player.set_facing(1)

	# Reparent & configure all real Enemy actors in world coordinates (1:1 with battle.gd._make_actor)
	var espawns := _stage_node.get_node_or_null("EnemySpawns")
	var etypes: Array = stage_rules.get("enemy_types", [])
	var ehps: Array = stage_rules.get("enemy_hps", [])
	if espawns != null:
		for idx in range(espawns.get_child_count()):
			var marker := espawns.get_child(idx) as Node2D
			var actor := marker.get_node_or_null("Actor") as Node2D
			if actor == null:
				continue
			marker.remove_child(actor)
			add_child(actor)
			var eid := str(etypes[idx]) if idx < etypes.size() else str(stage_rules.get("enemy_type", "enemy_7497"))
			var edef: Dictionary = _db.enemies.get(eid, {}).duplicate(true)
			if edef.is_empty():
				continue
			if idx < ehps.size():
				edef.max_hp = float(ehps[idx])
			actor.configure("enemy_%d" % idx, "enemy", edef, _db.assets)
			actor.position = marker.position
			actor.ground_y = floor_y
			actor.visual_scale = marker.scale
			actor.z_index = marker.z_index
			var face_dir := -1 if (player == null or actor.position.x >= player.position.x) else 1
			actor.set_facing(face_dir)
			_enemies.append(actor)

	# Attach MidEnemySubsystem
	_sub = MidSub.new()
	_sub.attach_stage(self, _stage_node, stage_rules, _enemies, null)

	if _wake_hyunmoo:
		for ctrl: MidEnemyController in _sub.controllers:
			if ctrl is Enemy8045Controller and not _enemies.is_empty():
				(ctrl as Enemy8045Controller).wake_from_summon(_enemies[0])
		if _sub.gimmicks.has("hyunmoo_7913"):
			_sub.gimmicks["hyunmoo_7913"].trigger(_enemies[-1] if _enemies.size() > 1 else null)

	if _trigger_hazard and _sub.gimmicks.has("hazard_7616"):
		_sub.gimmicks["hazard_7616"].trigger(_enemies[0] if not _enemies.is_empty() else null)

	if not _forced_action.is_empty() and not _enemies.is_empty():
		if _enemies[0].definition.actions.has(_forced_action):
			_enemies[0].set_action(_forced_action)
	elif not _enemies.is_empty():
		# Start visible movement/combat motion so multi-frame screenshots clearly show live animation
		if _enemies[0].definition.actions.has("move"):
			_enemies[0].set_action("move")


func _physics_process(delta: float) -> void:
	if _sub == null or player == null:
		return
	var steps := _clock.consume(delta)
	for _i in range(steps):
		_ticks += 1
		player.advance_tick()
		for en: Node2D in _enemies:
			if is_instance_valid(en):
				en.advance_tick()
		_sub.step_tick(player, _bounds, _ticks)
		position = _sub.active_shake
