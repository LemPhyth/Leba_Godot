extends RefCounted
## In-memory patch applier for `data/patches/patch_tower_hidden.json`.
## Enables standalone scene playback (`probe_screenshot.gd`, F6) and unit tests
## (`test_tower_hidden.gd`) without modifying any of the 5 shared controlled files.

const PATCH_PATH := "res://data/patches/patch_tower_hidden.json"

## Cross-track enemy IDs referenced on Death Tower floors & root_50 whose full
## definitions live on parallel worker branches until @integrator merges them.
## Used strictly for pre-integration standalone testing; never overrides real enemies.
const TEST_CROSS_TRACK_FALLBACK_TITLES := {
	"enemy_7497": "哥布林投掷手（7497）",
	"enemy_7657": "哥布林狂战士（7657）",
	"enemy_7782": "暗黑骑士（7782）",
	"enemy_7887": "变异怪（7887）",
	"enemy_8045": "自爆机械（8045）",
	"enemy_8132": "天空守卫（8132）",
	"enemy_8160": "驱魔师（8160）",
	"enemy_8243": "剑圣精英（8243）",
	"enemy_8326": "冰霜法师（8326）",
	"enemy_8444": "机械师（8444）",
	"enemy_8698": "火箭兵（8698）",
	"enemy_8760": "炮台兵（8760）",
	"enemy_8890": "图腾守卫（8890）",
	"enemy_9036": "重装枪手（9036）",
	"enemy_9260": "精英剑士（9260）",
	"enemy_9276": "暗影刺客（9276）",
}


static func load_patch() -> Dictionary:
	if not FileAccess.file_exists(PATCH_PATH):
		push_error("缺少补丁清单：" + PATCH_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATCH_PATH))
	return parsed if parsed is Dictionary else {}


static func apply_to_database(db: RefCounted, audio: Node = null, enable_test_cross_track_fallback := false) -> Dictionary:
	var patch := load_patch()
	if patch.is_empty():
		return {"ok": false, "error": "patch_empty"}
	var asset_patch: Dictionary = patch.get("asset_catalog_patch", {})
	# 1. Merge textures
	if not db.assets.has("textures"):
		db.assets["textures"] = {}
	for key: String in asset_patch.get("textures", {}):
		db.assets.textures[key] = asset_patch.textures[key].duplicate(true)
	# 2. Merge animations (load SourceAnimation .tres when present)
	if not db.assets.has("animations"):
		db.assets["animations"] = {}
	for key: String in asset_patch.get("animations", {}):
		var anim_row: Dictionary = asset_patch.animations[key].duplicate(true)
		var tres_path := str(anim_row.get("tres", ""))
		if not tres_path.is_empty() and ResourceLoader.exists(tres_path):
			var res: Resource = ResourceLoader.load(tres_path)
			if res != null and res.has_method("to_runtime"):
				var runtime_anim: Dictionary = res.to_runtime()
				anim_row.merge(runtime_anim, true)
		db.assets.animations[key] = anim_row
	# 3. Merge audio
	if not db.assets.has("audio"):
		db.assets["audio"] = {"music": {}, "sfx": {}}
	for group: String in ["music", "sfx"]:
		if not db.assets.audio.has(group):
			db.assets.audio[group] = {}
		for alias: String in asset_patch.get("audio", {}).get(group, {}):
			db.assets.audio[group][alias] = str(asset_patch.audio[group][alias])
	if not db.assets.has("audio_events"):
		db.assets["audio_events"] = {}
	for alias: String in asset_patch.get("audio_events", {}):
		db.assets.audio_events[alias] = asset_patch.audio_events[alias].duplicate(true)
	# 4. Merge source_geometry (air_hit_markers, battle_hud.enemy_bars, enemy_status.frozen)
	if not db.assets.has("source_geometry"):
		db.assets["source_geometry"] = {}
	var sg: Dictionary = db.assets.source_geometry
	var sg_patch: Dictionary = asset_patch.get("source_geometry", {})
	if sg_patch.has("air_hit_markers"):
		if not sg.has("air_hit_markers"):
			sg["air_hit_markers"] = {}
		for eid: String in sg_patch.air_hit_markers:
			sg.air_hit_markers[eid] = sg_patch.air_hit_markers[eid].duplicate(true)
	if sg_patch.has("battle_hud"):
		if not sg.has("battle_hud"):
			sg["battle_hud"] = {"enemy_bars": {}}
		if not sg.battle_hud.has("enemy_bars"):
			sg.battle_hud["enemy_bars"] = {}
		for eid: String in sg_patch.battle_hud.get("enemy_bars", {}):
			sg.battle_hud.enemy_bars[eid] = sg_patch.battle_hud.enemy_bars[eid].duplicate(true)
	if sg_patch.has("enemy_status"):
		if not sg.has("enemy_status"):
			sg["enemy_status"] = {"frozen": {}}
		if not sg.enemy_status.has("frozen"):
			sg.enemy_status["frozen"] = {}
		for eid: String in sg_patch.enemy_status.get("frozen", {}):
			sg.enemy_status.frozen[eid] = sg_patch.enemy_status.frozen[eid].duplicate(true)

	# 5. Load enemy definitions listed in content_index_patch
	var index_patch: Dictionary = patch.get("content_index_patch", {})
	var enemies_loaded := 0
	for enemy_path: Variant in index_patch.get("enemy_definitions", []):
		var path := str(enemy_path)
		if ResourceLoader.exists(path):
			var def_res: Resource = ResourceLoader.load(path)
			if def_res != null and def_res.has_method("apply_to"):
				var eid := str(def_res.identifier)
				db.enemies[eid] = def_res.apply_to({}, db.assets)
				enemies_loaded += 1

	# 6. Load stage scenes & rules listed in content_index_patch
	var stages_loaded := 0
	for stage_id: String in index_patch.get("stage_scenes", {}):
		var scene_path := str(index_patch.stage_scenes[stage_id])
		if ResourceLoader.exists(scene_path):
			var packed: PackedScene = ResourceLoader.load(scene_path) as PackedScene
			if packed != null:
				db.stage_scenes[stage_id] = packed
				var rules_path := "res://content/stages/%s.tres" % stage_id
				if ResourceLoader.exists(rules_path):
					var rules_res: Resource = ResourceLoader.load(rules_path)
					if rules_res != null and rules_res.has_method("to_runtime"):
						db.stages[stage_id] = rules_res.to_runtime()
						stages_loaded += 1
				else:
					var inst: Node = packed.instantiate()
					if inst != null and inst.has_method("to_runtime"):
						db.stages[stage_id] = inst.to_runtime()
						stages_loaded += 1
					if inst != null:
						inst.free()

	# 7. Merge dialogues from flow_patch
	var flow_patch: Dictionary = patch.get("flow_patch", {})
	for dlg_id: String in flow_patch.get("dialogues", {}):
		db.dialogues[dlg_id] = flow_patch.dialogues[dlg_id].duplicate(true)

	# 8. Optional test-only fallback for cross-track enemy IDs not yet merged into this branch
	var fallbacks_registered := 0
	if enable_test_cross_track_fallback:
		fallbacks_registered = register_test_cross_track_fallbacks(db)

	# 9. Reconfigure AudioDirector if provided so bgm_9411/bgm_9638 & sfx_9320/9327/9328 play natively
	if is_instance_valid(audio) and audio.has_method("configure"):
		audio.configure(db.assets.audio)

	return {
		"ok": true,
		"enemies_loaded": enemies_loaded,
		"stages_loaded": stages_loaded,
		"fallbacks_registered": fallbacks_registered,
	}


## Strictly test-only fallback for cross-track enemy IDs that belong to parallel branches.
## Never overrides an enemy that already exists in `db.enemies`.
static func register_test_cross_track_fallbacks(db: RefCounted) -> int:
	var template: Dictionary = db.enemies.get("goblin_7437", db.enemies.get("goblin_4030", {}))
	if template.is_empty():
		return 0
	var count := 0
	for enemy_id: String in TEST_CROSS_TRACK_FALLBACK_TITLES:
		if db.enemies.has(enemy_id):
			continue
		var row: Dictionary = template.duplicate(true)
		row["title"] = TEST_CROSS_TRACK_FALLBACK_TITLES[enemy_id]
		row["test_only_cross_track_fallback"] = true
		db.enemies[enemy_id] = row
		count += 1
	return count
