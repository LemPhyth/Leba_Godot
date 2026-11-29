extends RefCounted
class_name MidEnemySubsystem
## Decoupled Stage 3-6 (Mid-Mainline) subsystem facade.
## Integrates cleanly with Battle via thin hooks (see data/patches/patch_stages_mid.json),
## and also runs standalone inside tests/test_stages_mid.gd & GL preview scenes.

const PATCH_PATH := "res://data/patches/patch_stages_mid.json"
const DIFFICULTY_MULTIPLIERS := {
	"expert": 1.0,  # nan=0
	"master": 1.5,  # nan=1
	"king": 2.0,    # nan=2
	"slayer": 3.0,  # nan=3 (source DefineSprite_6968 F1: 3x, not 2.5x)
	"beast": 1.0,   # nan=4: replaced by max(1, moretb)
}

var host: Node
var stage_rules: Dictionary = {}
var controllers: Array[MidEnemyController] = []
var gimmicks: Dictionary = {} # gimmick_id -> StageGimmickNode
var active_shake := Vector2.ZERO
var last_speech: Dictionary = {}
var recorded_events: Array[Dictionary] = []
var _audio_service: Object


## Computes exact source DefineSprite_6968 HP multiplier (nan=0..4).
static func evaluate_difficulty_multiplier(difficulty_id: String, moretb: int = 1) -> float:
	if difficulty_id == "beast":
		return float(maxi(1, moretb))
	return float(DIFFICULTY_MULTIPLIERS.get(difficulty_id, 1.0))


## Computes exact source DefineSprite_6968 extra player hurt damage (1 + nan).
static func evaluate_difficulty_hurt_bonus(difficulty_nan: int) -> float:
	return float(1 + maxi(0, difficulty_nan))


## Loads data/patches/patch_stages_mid.json and merges its entries into a ContentDB
## instance in memory (used by standalone tests/previews without modifying controlled files).
static func apply_patch_to_database(database: RefCounted, patch_path: String = PATCH_PATH) -> Dictionary:
	if database == null or not FileAccess.file_exists(patch_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(patch_path))
	if not (parsed is Dictionary):
		return {}
	var patch: Dictionary = parsed

	# 1. Merge asset_catalog_patch (textures, animations, audio, source_geometry)
	var acp: Dictionary = patch.get("asset_catalog_patch", {})
	if acp.has("textures"):
		for k: String in acp.textures:
			database.assets.textures[k] = acp.textures[k]
	if acp.has("animations"):
		for k: String in acp.animations:
			var anim_entry: Dictionary = acp.animations[k]
			var tres_path := str(anim_entry.get("animation_tres", ""))
			if not tres_path.is_empty() and ResourceLoader.exists(tres_path):
				var res := ResourceLoader.load(tres_path)
				if res != null and res.has_method("to_runtime"):
					var rt: Dictionary = res.to_runtime()
					rt["fps"] = int(anim_entry.get("fps", 25))
					rt["loop"] = bool(anim_entry.get("loop", false))
					database.assets.animations[k] = rt
					continue
			database.assets.animations[k] = anim_entry.duplicate(true)
	if acp.has("audio"):
		var audio_patch: Dictionary = acp.audio
		if audio_patch.has("music"):
			for k: String in audio_patch.music:
				database.assets.audio.music[k] = audio_patch.music[k]
		if audio_patch.has("sfx"):
			for k: String in audio_patch.sfx:
				database.assets.audio.sfx[k] = audio_patch.sfx[k]
	if acp.has("source_geometry"):
		var sg_patch: Dictionary = acp.source_geometry
		if sg_patch.has("air_hit_markers"):
			if not database.assets.source_geometry.has("air_hit_markers"):
				database.assets.source_geometry["air_hit_markers"] = {}
			for k: String in sg_patch.air_hit_markers:
				database.assets.source_geometry.air_hit_markers[k] = sg_patch.air_hit_markers[k]

	# 2. Merge content_index_patch (stages & enemies)
	var cip: Dictionary = patch.get("content_index_patch", {})
	for st_entry: Variant in cip.get("stages", []):
		if not (st_entry is Dictionary):
			continue
		var sid := str(st_entry.get("id", ""))
		var rules_path := str(st_entry.get("rules", ""))
		var scene_path := str(st_entry.get("scene", ""))
		if not rules_path.is_empty() and ResourceLoader.exists(rules_path):
			var rules_res := ResourceLoader.load(rules_path)
			if rules_res != null and rules_res.has_method("to_runtime"):
				var row: Dictionary = rules_res.to_runtime()
				if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
					var packed := ResourceLoader.load(scene_path) as PackedScene
					if packed != null:
						row["stage_scene"] = packed
						var inst := packed.instantiate()
						if inst != null and inst.has_method("to_runtime"):
							row = inst.to_runtime()
							row["stage_scene"] = packed
						if inst != null:
							inst.free()
				database.stages[sid] = row
				if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
					database.stage_scenes[sid] = ResourceLoader.load(scene_path)
	for en_entry: Variant in cip.get("enemies", []):
		if not (en_entry is Dictionary):
			continue
		var eid := str(en_entry.get("id", ""))
		var res_path := str(en_entry.get("resource", ""))
		if not res_path.is_empty() and ResourceLoader.exists(res_path):
			var eres := ResourceLoader.load(res_path)
			if eres != null and eres.has_method("apply_to"):
				database.enemies[eid] = eres.apply_to(database.enemies.get(eid, {}), database.assets)
			elif eres != null and eres.has_method("to_runtime"):
				database.enemies[eid] = eres.to_runtime()

	# 3. Merge flow_patch (dialogues & intermissions)
	var fp: Dictionary = patch.get("flow_patch", {})
	if fp.has("dialogues"):
		for dk: String in fp.dialogues:
			database.dialogues[dk] = fp.dialogues[dk]
	if fp.has("intermissions"):
		for ik: String in fp.intermissions:
			database.intermissions[ik] = fp.intermissions[ik]

	return patch


func attach_stage(battle_host: Node, stage_node: Node, rules: Dictionary, enemies: Array, audio_service: Object = null) -> void:
	host = battle_host
	stage_rules = rules.duplicate(true)
	_audio_service = audio_service
	controllers.clear()
	gimmicks.clear()
	recorded_events.clear()
	active_shake = Vector2.ZERO

	# Discover StageGimmickNode instances inside stage_node
	if stage_node != null:
		_collect_gimmicks(stage_node)

	# Bind MidEnemyController on each enemy actor
	var garder_actor: Node2D = null
	var hyunmoo_ctrl: Enemy8045Controller = null
	for idx in range(enemies.size()):
		var enemy: Node2D = enemies[idx]
		if enemy == null or not is_instance_valid(enemy):
			continue
		var ctrl := enemy.get_node_or_null("Controller") as MidEnemyController
		if ctrl == null:
			continue
		ctrl.bind(host, enemy, idx, stage_rules)
		_connect_controller(ctrl)
		controllers.append(ctrl)
		if ctrl is Enemy7960Controller:
			garder_actor = enemy
		elif ctrl is Enemy8045Controller:
			hyunmoo_ctrl = ctrl as Enemy8045Controller

	# Wire Stage 5 Garder <-> Hyunmoo + Hyunmoo Zone (7913)
	if hyunmoo_ctrl != null:
		hyunmoo_ctrl.master_actor = garder_actor
		if bool(stage_rules.get("hyunmoo_starts_dormant", true)):
			hyunmoo_ctrl.return_dormant()
		if gimmicks.has("hyunmoo_7913"):
			gimmicks["hyunmoo_7913"].follow_target = hyunmoo_ctrl.actor

	# Wire Stage 3 Boss 7657 -> Hazard Zone 7616
	if gimmicks.has("hazard_7616") and not enemies.is_empty():
		gimmicks["hazard_7616"].follow_target = enemies[0]

	# Wire Stage 6 Boss 8243 -> Periodic Aura 8233
	if gimmicks.has("aura_8233") and not enemies.is_empty():
		gimmicks["aura_8233"].follow_target = enemies[0]


func _collect_gimmicks(node: Node) -> void:
	if node is StageGimmickNode:
		var g := node as StageGimmickNode
		if not g.gimmick_id.is_empty():
			gimmicks[g.gimmick_id] = g
			if not g.gimmick_event.is_connected(_on_gimmick_event):
				g.gimmick_event.connect(_on_gimmick_event)
	for child: Node in node.get_children():
		_collect_gimmicks(child)


func _connect_controller(ctrl: MidEnemyController) -> void:
	if not ctrl.camera_shake_requested.is_connected(_on_camera_shake):
		ctrl.camera_shake_requested.connect(_on_camera_shake)
	if not ctrl.speech_triggered.is_connected(_on_speech):
		ctrl.speech_triggered.connect(_on_speech)
	if not ctrl.hazard_triggered.is_connected(_on_hazard):
		ctrl.hazard_triggered.connect(_on_hazard)
	if not ctrl.summon_triggered.is_connected(_on_summon):
		ctrl.summon_triggered.connect(_on_summon)
	if not ctrl.player_status_triggered.is_connected(_on_player_status):
		ctrl.player_status_triggered.connect(_on_player_status)
	if not ctrl.drop_rolled.is_connected(_on_drop):
		ctrl.drop_rolled.connect(_on_drop)
	if not ctrl.sfx_requested.is_connected(_on_sfx):
		ctrl.sfx_requested.connect(_on_sfx)


func step_tick(player: Node2D, bounds: Array, source_tick: int) -> void:
	for ctrl: MidEnemyController in controllers:
		if ctrl != null and is_instance_valid(ctrl) and is_instance_valid(ctrl.actor):
			ctrl.step_ai_decision(player, bounds)
			ctrl.step_tick(player, bounds, source_tick)
	for g_id: String in gimmicks:
		var g: StageGimmickNode = gimmicks[g_id]
		if is_instance_valid(g):
			var res := g.step_tick(player)
			if res.has("direct_damage") and player != null and is_instance_valid(player):
				_apply_direct_player_damage(player, float(res.direct_damage), str(res.get("reason", g_id)))


func handle_enemy_damage(enemy: Node2D, amount: float, combo_count: int = 0) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var ctrl := enemy.get_node_or_null("Controller") as MidEnemyController
	if ctrl == null:
		return false
	return ctrl.on_damage_received(amount, combo_count)


func _apply_direct_player_damage(player: Node2D, amount: float, reason: String) -> void:
	if player == null or not is_instance_valid(player) or amount <= 0.0:
		return
	player.hp = maxf(0.0, player.hp - amount)
	recorded_events.append({"kind": "direct_damage", "damage": amount, "reason": reason, "player_hp": player.hp})


func _on_camera_shake(offset: Vector2) -> void:
	active_shake = offset
	recorded_events.append({"kind": "shake", "offset": [offset.x, offset.y]})


func _on_speech(enemy: Node2D, text: String, duration: int) -> void:
	last_speech = {"enemy": enemy.identifier if enemy != null else "", "text": text, "duration": duration}
	recorded_events.append({"kind": "speech", "enemy": last_speech.enemy, "text": text})


func _on_hazard(enemy: Node2D, hazard_id: String, payload: Dictionary) -> void:
	recorded_events.append({"kind": "hazard", "enemy": enemy.identifier if enemy != null else "", "hazard_id": hazard_id, "payload": payload})
	if hazard_id == "hyunmoo_7913_reset":
		if gimmicks.has("hyunmoo_7913"):
			gimmicks["hyunmoo_7913"].reset_dormant()
		return
	if gimmicks.has(hazard_id):
		gimmicks[hazard_id].trigger(enemy)


func _on_summon(enemy: Node2D, summon_id: String, payload: Dictionary) -> void:
	recorded_events.append({"kind": "summon", "enemy": enemy.identifier if enemy != null else "", "summon_id": summon_id, "payload": payload})
	if summon_id == "hyunmoo_8045":
		for ctrl: MidEnemyController in controllers:
			if ctrl is Enemy8045Controller:
				(ctrl as Enemy8045Controller).wake_from_summon(enemy)


func _on_player_status(enemy: Node2D, kind: String, payload: Dictionary) -> void:
	recorded_events.append({"kind": "player_status", "enemy": enemy.identifier if enemy != null else "", "status": kind, "payload": payload})
	if kind == "direct_damage" and host != null and host.get("player") != null:
		_apply_direct_player_damage(host.get("player") as Node2D, float(payload.get("damage", 0.0)), str(payload.get("reason", "mid_enemy")))


func _on_drop(enemy: Node2D, drop_info: Dictionary) -> void:
	recorded_events.append({"kind": "drop", "enemy": enemy.identifier if enemy != null else "", "drop": drop_info})


func _on_sfx(_enemy: Node2D, stream: AudioStream, alias: String, offset: float) -> void:
	recorded_events.append({"kind": "sfx", "alias": alias, "stream": stream.resource_path if stream != null else "", "offset": offset})
	if _audio_service != null and stream != null and _audio_service.has_method("play_stream"):
		_audio_service.play_stream(stream, offset, alias)


func _on_gimmick_event(gimmick_id: String, payload: Dictionary) -> void:
	recorded_events.append({"kind": "gimmick", "gimmick_id": gimmick_id, "payload": payload})
