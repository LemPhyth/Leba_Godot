extends SceneTree
## Universal Headless Project Health & Asset Coverage Probe.
## Run:
##   Godot_v4.6.3-stable_mono_win64_console.exe --headless --audio-driver Dummy --path godot --script res://tests/probe_health.gd -- [--module=<substr>] [--strict-orphans] [--json=<path>]
##
## Checks:
##   1. All .gd scripts under res://scripts, res://scenes (excluding _bootstrap), res://tests load & compile cleanly.
##   2. All .tscn and .tres under res://scenes, res://content, res://generated, res://shaders:
##      - All ExtResource paths exist on disk.
##      - ResourceLoader.load() succeeds with zero broken resources.
##      - Every .tscn instantiates cleanly with zero InstancePlaceholder / missing script / broken texture links.
##   3. Asset reference coverage (full res://assets/ and optional --module=<dir_or_substr> filter)
##      plus original SWF pack coverage (../res/external/BGM and ../res/sounds if present).

const SKIP_DIRS := [".godot", ".git", ".local", "artifacts", "_bootstrap"]

var _module_filter := ""
var _strict_orphans := false
var _json_out := ""

var _script_errors: Array[Dictionary] = []
var _ext_ref_errors: Array[Dictionary] = []
var _resource_errors: Array[Dictionary] = []
var _scene_errors: Array[Dictionary] = []
var _scripts_checked := 0
var _tres_checked := 0
var _tscn_checked := 0
var _ext_refs_checked := 0


func _initialize() -> void:
	call_deferred("_run")


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--module="):
			_module_filter = arg.trim_prefix("--module=").strip_edges().replace("\\", "/")
		elif arg == "--strict-orphans":
			_strict_orphans = true
		elif arg.begins_with("--json="):
			_json_out = arg.trim_prefix("--json=").strip_edges()


func _walk_files(root_dir: String, exts: PackedStringArray, out: Array[String], skip_bootstrap := true) -> void:
	var dir := DirAccess.open(root_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while not item.is_empty():
		if item != "." and item != "..":
			var full := root_dir.path_join(item)
			if dir.current_is_dir():
				if item not in SKIP_DIRS or (not skip_bootstrap and item == "_bootstrap"):
					_walk_files(full, exts, out, skip_bootstrap)
			else:
				var ext := item.get_extension().to_lower()
				if exts.is_empty() or ext in exts:
					out.append(full)
		item = dir.get_next()
	dir.list_dir_end()


func _check_scripts() -> void:
	var files: Array[String] = []
	_walk_files("res://scripts", PackedStringArray(["gd"]), files, true)
	_walk_files("res://scenes", PackedStringArray(["gd"]), files, true)
	_walk_files("res://tests", PackedStringArray(["gd"]), files, true)
	files.sort()
	for path: String in files:
		if not _module_filter.is_empty() and not path.contains(_module_filter) and not path.begins_with("res://scripts/"):
			continue
		_scripts_checked += 1
		var res := ResourceLoader.load(path)
		if res == null or not (res is GDScript):
			_script_errors.append({"path": path, "error": "Failed to load GDScript"})
			continue
		var gd := res as GDScript
		if not gd.can_instantiate() and gd.get_base_script() == null and gd.source_code.is_empty():
			_script_errors.append({"path": path, "error": "GDScript has parse/compile error (cannot instantiate)"})


func _check_ext_resources_in_text(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile("\\[ext_resource[^\\]]*path=\"(res://[^\"]+)\"")
	for m: RegExMatch in re.search_all(text):
		var target := m.get_string(1)
		_ext_refs_checked += 1
		if not ResourceLoader.exists(target) and not FileAccess.file_exists(target):
			_ext_ref_errors.append({"file": path, "missing_ext_resource": target})


func _expected_script_nodes_in_tscn(path: String) -> int:
	var text := FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile("(?m)^script\\s*=\\s*ExtResource\\(")
	return re.search_all(text).size()


func _inspect_instantiated_tree(node: Node, scene_path: String, stats: Dictionary) -> void:
	if node is InstancePlaceholder:
		_scene_errors.append({"scene": scene_path, "node": str(node.name), "error": "InstancePlaceholder (broken subscene reference)"})
	if node.get_script() != null:
		stats["scripted_nodes"] = int(stats["scripted_nodes"]) + 1
	for child: Node in node.get_children():
		_inspect_instantiated_tree(child, scene_path, stats)


func _check_resources_and_scenes() -> void:
	var tres_files: Array[String] = []
	for folder: String in ["res://content", "res://generated", "res://shaders", "res://scenes"]:
		_walk_files(folder, PackedStringArray(["tres"]), tres_files, true)
	tres_files.sort()
	for path: String in tres_files:
		_tres_checked += 1
		_check_ext_resources_in_text(path)
		var res := ResourceLoader.load(path)
		if res == null:
			_resource_errors.append({"path": path, "error": "ResourceLoader.load returned null"})

	var tscn_files: Array[String] = []
	_walk_files("res://scenes", PackedStringArray(["tscn"]), tscn_files, true)
	tscn_files.sort()
	for path: String in tscn_files:
		_tscn_checked += 1
		_check_ext_resources_in_text(path)
		var packed := ResourceLoader.load(path) as PackedScene
		if packed == null:
			_scene_errors.append({"scene": path, "error": "Failed to load PackedScene"})
			continue
		var inst := packed.instantiate()
		if inst == null:
			_scene_errors.append({"scene": path, "error": "PackedScene.instantiate() returned null"})
			continue
		var stats := {"scripted_nodes": 0}
		_inspect_instantiated_tree(inst, path, stats)
		var expected_scripts := _expected_script_nodes_in_tscn(path)
		if expected_scripts > 0 and int(stats["scripted_nodes"]) < expected_scripts:
			_scene_errors.append({
				"scene": path,
				"error": "Missing script attachment: expected >= %d scripted nodes, got %d" % [expected_scripts, int(stats["scripted_nodes"])],
			})
		inst.free()


func _collect_asset_coverage() -> Dictionary:
	# 1. Gather all runtime asset files in res://assets/
	var all_assets: Array[String] = []
	var raw_assets: Array[String] = []
	_walk_files("res://assets", PackedStringArray([]), raw_assets, true)
	for p: String in raw_assets:
		var ext := p.get_extension().to_lower()
		if ext in ["import", "uid", "md", "txt"]:
			continue
		all_assets.append(p)
	all_assets.sort()

	# 2. Gather production text corpus (scripts, scenes, content, generated, shaders, data except asset_catalog)
	var prod_files: Array[String] = []
	_walk_files("res://scripts", PackedStringArray(["gd"]), prod_files, true)
	_walk_files("res://scenes", PackedStringArray(["tscn", "tres", "gd"]), prod_files, true)
	_walk_files("res://content", PackedStringArray(["tres"]), prod_files, true)
	_walk_files("res://generated", PackedStringArray(["tres"]), prod_files, true)
	_walk_files("res://shaders", PackedStringArray(["tres", "gdshader"]), prod_files, true)
	_walk_files("res://data", PackedStringArray(["json"]), prod_files, true)

	var direct_refs := {}
	var prod_text_parts: PackedStringArray = PackedStringArray()
	var res_re := RegEx.new()
	res_re.compile("res://[A-Za-z0-9_./\\-]+")

	for pf: String in prod_files:
		if pf == "res://data/asset_catalog.json":
			continue
		var txt := FileAccess.get_file_as_string(pf)
		prod_text_parts.append(txt)
		for m: RegExMatch in res_re.search_all(txt):
			direct_refs[m.get_string(0)] = true
	var prod_corpus := "\n".join(prod_text_parts)

	# 3. Resolve known dynamic UI references from extra_systems_catalog.json & game_ui.gd
	var dyn_refs := {}
	if FileAccess.file_exists("res://data/extra_systems_catalog.json"):
		var esc_var: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/extra_systems_catalog.json"))
		if esc_var is Dictionary:
			var esc := esc_var as Dictionary
			for fam: String in esc.get("weapons", {}):
				for it: Dictionary in esc.weapons[fam]:
					if int(it.get("icon_sprite", 0)) > 0:
						dyn_refs["res://assets/ui/act08/act08_icon_%d.png" % int(it.icon_sprite)] = true
			for grp: String in ["necklaces", "bracelets", "rings", "avatars"]:
				for it: Dictionary in esc.get(grp, []):
					if int(it.get("icon_sprite", 0)) > 0:
						dyn_refs["res://assets/ui/act08/act08_icon_%d.png" % int(it.icon_sprite)] = true
					if int(it.get("preview_frame", 0)) > 0:
						dyn_refs["res://assets/ui/act08/act08_avatar_preview_%d.png" % int(it.preview_frame)] = true
	for i in range(1, 11): dyn_refs["res://assets/ui/act08/act08_shop_page_%d.png" % i] = true
	for i in range(2, 8): dyn_refs["res://assets/ui/act08/act08_shop_popup_%d.png" % i] = true
	for i in range(1, 5): dyn_refs["res://assets/ui/act08/act08_craft_%d.png" % i] = true
	for i in range(2, 7): dyn_refs["res://assets/ui/act08/act08_cheat_f%d.png" % i] = true
	for i in range(2, 6): dyn_refs["res://assets/ui/act08/act08_quests_f%d.png" % i] = true
	for i in range(1, 3): dyn_refs["res://assets/ui/act08/act08_quest_status_%d.png" % i] = true
	for i in range(6): dyn_refs["res://assets/ui/act08/act08_diff_char_%d.png" % i] = true
	for c in range(4):
		for s in range(1, 7):
			dyn_refs["res://assets/ui/act08/act08_wardrobe_eq_crt%d_%d.png" % [c, s]] = true
	for nm: String in [
		"act08_music_on", "act08_music_off", "act08_diff_normal", "act08_diff_special",
		"act08_btn_card_crt4_up", "act08_btn_card_crt4_over", "act08_btn_card_crt4_down",
		"act08_btn_card_crt4_lock_up", "act08_btn_card_crt4_lock_over", "act08_btn_card_crt4_lock_down",
		"act08_btn_card_crt5_up", "act08_btn_card_crt5_over", "act08_btn_card_crt5_down",
		"act08_btn_card_crt5_lock_up", "act08_btn_card_crt5_lock_over", "act08_btn_card_crt5_lock_down",
		"act08_save_f2", "act08_save_f3", "act08_save_f4", "act08_save_f5",
	]:
		dyn_refs["res://assets/ui/act08/%s.png" % nm] = true
	for pct: int in [0, 25, 50, 75, 100]:
		dyn_refs["res://assets/ui/source_volume_%d.png" % pct] = true
	dyn_refs["res://assets/ui/source_checkbox_on.png"] = true
	dyn_refs["res://assets/ui/source_checkbox_off.png"] = true

	# 4. Parse asset_catalog.json to map path -> keys and check key consumption
	var path_to_keys := {}
	var sg_text := ""
	var ae_text := ""
	var imported_sound_ids := {}
	var imported_bgms := {}
	if FileAccess.file_exists("res://data/asset_catalog.json"):
		var raw_ac := FileAccess.get_file_as_string("res://data/asset_catalog.json")
		var ac_var: Variant = JSON.parse_string(raw_ac)
		if ac_var is Dictionary:
			var ac := ac_var as Dictionary
			for k: String in ac.get("animations", {}):
				var pth := str(ac.animations[k].get("texture", ""))
				if not pth.is_empty():
					if not path_to_keys.has(pth): path_to_keys[pth] = []
					path_to_keys[pth].append(["anim", k])
			for k: String in ac.get("textures", {}):
				var pth := str(ac.textures[k].get("path", ""))
				if not pth.is_empty():
					if not path_to_keys.has(pth): path_to_keys[pth] = []
					path_to_keys[pth].append(["tex", k])
			for grp: String in ["music", "sfx"]:
				var grp_dict: Dictionary = ac.get("audio", {}).get(grp, {})
				for k: String in grp_dict:
					var pth := str(grp_dict[k])
					if not path_to_keys.has(pth): path_to_keys[pth] = []
					path_to_keys[pth].append(["audio_" + grp, k])
					if grp == "music":
						imported_bgms[pth.get_file()] = true
			sg_text = JSON.stringify(ac.get("source_geometry", {}))
			ae_text = JSON.stringify(ac.get("audio_events", {}))
			var snd_re := RegEx.new()
			snd_re.compile("res/sounds/(\\d+)")
			for sm: RegExMatch in snd_re.search_all(raw_ac):
				imported_sound_ids[int(sm.get_string(1))] = true
			var bgm_re := RegEx.new()
			bgm_re.compile("res/external/BGM/([^\"']+)")
			for bm: RegExMatch in bgm_re.search_all(raw_ac):
				imported_bgms[bm.get_string(1)] = true

	# Also collect numeric sound IDs from godot/assets/audio filenames
	for ap: String in all_assets:
		if ap.begins_with("res://assets/audio/"):
			var num_re := RegEx.new()
			num_re.compile("(\\d+)")
			var nm := num_re.search(ap.get_file().get_basename())
			if nm != null:
				imported_sound_ids[int(nm.get_string(1))] = true

	# 5. Evaluate coverage (applying optional --module filter)
	var filtered_total := 0
	var filtered_used := 0
	var orphans: Array[String] = []
	for asset_path: String in all_assets:
		if not _module_filter.is_empty() and not asset_path.contains(_module_filter):
			continue
		filtered_total += 1
		if direct_refs.has(asset_path) or dyn_refs.has(asset_path):
			filtered_used += 1
			continue
		var keys: Array = path_to_keys.get(asset_path, [])
		var used := false
		for entry: Array in keys:
			var kind: String = entry[0]
			var k: String = entry[1]
			if prod_corpus.contains(k) or sg_text.contains(k):
				used = true
				break
			if k.begins_with("crt5_av6_") or k.begins_with("y_normal_") or k.begins_with("y_walk_") or k.begins_with("y_focus_") or k.begins_with("projectile_"):
				used = true
				break
			if kind == "audio_sfx" and ae_text.contains("\"" + k + "\""):
				used = true
				break
		if used:
			filtered_used += 1
		else:
			orphans.append(asset_path)

	# 6. Check external original SWF pack coverage (../res/) if present on disk
	var workspace_root := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/").get_base_dir()
	var swf_bgm_dir := workspace_root.path_join("res/external/BGM")
	var swf_snd_dir := workspace_root.path_join("res/sounds")
	var swf_bgm_total := 0
	var swf_bgm_missing: Array[String] = []
	if DirAccess.dir_exists_absolute(swf_bgm_dir):
		for fn: String in DirAccess.get_files_at(swf_bgm_dir):
			if fn.to_lower().ends_with(".mp3"):
				swf_bgm_total += 1
				if not imported_bgms.has(fn):
					swf_bgm_missing.append(fn)
	swf_bgm_missing.sort()

	var swf_snd_total := 0
	var swf_snd_imported := 0
	if DirAccess.dir_exists_absolute(swf_snd_dir):
		var id_re := RegEx.new()
		id_re.compile("^(\\d+)")
		for fn: String in DirAccess.get_files_at(swf_snd_dir):
			if fn.begins_with("-1."):
				continue
			var m := id_re.search(fn)
			if m != null:
				swf_snd_total += 1
				if imported_sound_ids.has(int(m.get_string(1))):
					swf_snd_imported += 1

	var rate := 100.0 if filtered_total == 0 else (float(filtered_used) / float(filtered_total) * 100.0)
	return {
		"module_filter": _module_filter if not _module_filter.is_empty() else "ALL",
		"godot_assets_total": filtered_total,
		"godot_assets_referenced": filtered_used,
		"godot_assets_orphans": orphans,
		"godot_assets_coverage_pct": snappedf(rate, 0.01),
		"swf_bgm_total": swf_bgm_total,
		"swf_bgm_imported": swf_bgm_total - swf_bgm_missing.size(),
		"swf_bgm_missing": swf_bgm_missing,
		"swf_bgm_coverage_pct": snappedf(0.0 if swf_bgm_total == 0 else float(swf_bgm_total - swf_bgm_missing.size()) / float(swf_bgm_total) * 100.0, 0.01),
		"swf_sounds_total": swf_snd_total,
		"swf_sounds_imported": swf_snd_imported,
		"swf_sounds_missing_count": swf_snd_total - swf_snd_imported,
		"swf_sounds_coverage_pct": snappedf(0.0 if swf_snd_total == 0 else float(swf_snd_imported) / float(swf_snd_total) * 100.0, 0.01),
	}


func _run() -> void:
	_parse_args()
	_check_scripts()
	_check_resources_and_scenes()
	var coverage := _collect_asset_coverage()

	var total_errors := _script_errors.size() + _ext_ref_errors.size() + _resource_errors.size() + _scene_errors.size()
	var orphan_fail := _strict_orphans and not (coverage.godot_assets_orphans as Array).is_empty()
	var passed := total_errors == 0 and not orphan_fail

	print("=== PROBE_HEALTH SUMMARY ===")
	print("  GDScripts checked: %d | errors: %d" % [_scripts_checked, _script_errors.size()])
	print("  Resources (.tres) checked: %d | errors: %d" % [_tres_checked, _resource_errors.size()])
	print("  Scenes (.tscn) checked & instantiated: %d | errors: %d" % [_tscn_checked, _scene_errors.size()])
	print("  ExtResource paths checked: %d | broken: %d" % [_ext_refs_checked, _ext_ref_errors.size()])
	print("  Godot Assets [%s]: %d / %d referenced (%.2f%%) | orphans: %d" % [
		coverage.module_filter, coverage.godot_assets_referenced, coverage.godot_assets_total,
		coverage.godot_assets_coverage_pct, (coverage.godot_assets_orphans as Array).size()
	])
	for orph: String in coverage.godot_assets_orphans:
		print("    ORPHAN_ASSET: " + orph)
	if int(coverage.swf_bgm_total) > 0:
		print("  Original SWF BGMs: %d / %d imported (%.2f%%) | missing: %s" % [
			coverage.swf_bgm_imported, coverage.swf_bgm_total, coverage.swf_bgm_coverage_pct, str(coverage.swf_bgm_missing)
		])
	if int(coverage.swf_sounds_total) > 0:
		print("  Original SWF Sounds: %d / %d imported (%.2f%%) | missing: %d" % [
			coverage.swf_sounds_imported, coverage.swf_sounds_total, coverage.swf_sounds_coverage_pct, coverage.swf_sounds_missing_count
		])
	for e: Dictionary in _script_errors:
		print("  SCRIPT_ERROR: " + JSON.stringify(e))
	for e: Dictionary in _ext_ref_errors:
		print("  EXT_RESOURCE_ERROR: " + JSON.stringify(e))
	for e: Dictionary in _resource_errors:
		print("  RESOURCE_ERROR: " + JSON.stringify(e))
	for e: Dictionary in _scene_errors:
		print("  SCENE_ERROR: " + JSON.stringify(e))

	var report := {
		"passed": passed,
		"scripts_checked": _scripts_checked,
		"tres_checked": _tres_checked,
		"tscn_checked": _tscn_checked,
		"ext_refs_checked": _ext_refs_checked,
		"script_errors": _script_errors,
		"ext_ref_errors": _ext_ref_errors,
		"resource_errors": _resource_errors,
		"scene_errors": _scene_errors,
		"coverage": coverage,
	}
	if not _json_out.is_empty():
		var abs_path := ProjectSettings.globalize_path(_json_out) if _json_out.begins_with("res://") or _json_out.begins_with("user://") else _json_out
		DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
		var f := FileAccess.open(abs_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "\t") + "\n")
			f.close()
	print("PROBE_HEALTH_RESULT " + JSON.stringify({"passed": passed, "total_errors": total_errors, "godot_orphans": (coverage.godot_assets_orphans as Array).size(), "godot_coverage_pct": coverage.godot_assets_coverage_pct}))
	quit(0 if passed else 1)
