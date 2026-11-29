extends SceneTree
## Universal Real-GL Simulated Input + Keyframe Auto-Screenshot Probe.
##
## IMPORTANT: Do NOT pass --headless (dummy renderer produces blank/black images).
## Run on Windows with real GL Compatibility renderer & Dummy audio:
##   Godot_v4.6.3-stable_mono_win64_console.exe --rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 550x400 --path godot --script res://tests/probe_screenshot.gd -- --test-mode --mute-audio [options]
##
## CLI Options (after --):
##   --scene=res://scenes/main.tscn      Target scene to launch (default: res://scenes/main.tscn)
##   --out=res://artifacts/screenshots   Output directory (res:// or absolute OS path)
##   --prefix=frame                      PNG filename prefix (produces <prefix>_f<NNNN>.png)
##   --frames=5,20,40                    Comma-separated 1-based frame numbers to capture PNGs
##   --max-frames=60                     Auto-exit safety ceiling (auto-derived if omitted)
##   --inputs=<spec;spec;...>            Semicolon-separated timed input events:
##       f<N>:key:<KEY_NAME>[:hold=<T>]        Inject InputEventKey (e.g. f10:key:X:hold=4, f15:key:RIGHT:hold=12)
##       f<N>:action:<ACTION_NAME>[:hold=<T>]  Inject InputEventAction (e.g. f10:action:attack:hold=2)
##       f<N>:click:<X>,<Y>                    Left-click viewport coordinates (550x400 logical space)
##       f<N>:button:<NODE_NAME>               Locate visible BaseButton by name and click its center
##       f<N>:intent:<ACTION>[=<VAL>]          Trigger Main._on_intent(action, val) directly if Main scene
##   --plan=<json_path>                  Optional JSON file with {"scene","frames","inputs","prefix"}
##   --allow-black                       Skip non-black visual sanity check (default: fail if pure black)

const SaveStore = preload("res://scripts/services/save_store.gd")

const KEY_MAP := {
	"LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN,
	"X": KEY_X, "C": KEY_C, "Z": KEY_Z, "A": KEY_A, "S": KEY_S, "D": KEY_D,
	"F": KEY_F, "G": KEY_G, "H": KEY_H, "Q": KEY_Q, "W": KEY_W, "E": KEY_E,
	"R": KEY_R, "T": KEY_T, "Y": KEY_Y, "V": KEY_V, "B": KEY_B,
	"SPACE": KEY_SPACE, "ESC": KEY_ESCAPE, "ESCAPE": KEY_ESCAPE, "ENTER": KEY_ENTER,
	"SHIFT": KEY_SHIFT, "CTRL": KEY_CTRL, "F3": KEY_F3,
	"0": KEY_0, "1": KEY_1, "2": KEY_2, "3": KEY_3, "4": KEY_4, "5": KEY_5, "6": KEY_6,
}

var _scene_path := "res://scenes/main.tscn"
var _out_dir := "res://artifacts/probe_screenshots"
var _prefix := "shot"
var _capture_frames: Array[int] = [6]
var _max_frames := 0
var _events: Array[Dictionary] = []
var _allow_black := false
var _active_holds: Array[Dictionary] = []
var _scene_node: Node = null
var _results: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _parse_input_spec(raw: String) -> Array[Dictionary]:
	var parsed: Array[Dictionary] = []
	for token: String in raw.split(";", false):
		var parts := token.strip_edges().split(":")
		if parts.size() < 3 or not parts[0].begins_with("f"):
			continue
		var fnum := int(parts[0].trim_prefix("f"))
		var kind := parts[1].to_lower()
		var target := parts[2]
		var hold := 1
		for extra_i in range(3, parts.size()):
			if parts[extra_i].begins_with("hold="):
				hold = maxi(1, int(parts[extra_i].trim_prefix("hold=")))
		parsed.append({"frame": fnum, "kind": kind, "target": target, "hold": hold})
	return parsed


func _parse_args() -> void:
	var plan_path := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--plan="):
			plan_path = arg.trim_prefix("--plan=").strip_edges()
	if not plan_path.is_empty():
		var abs_plan := ProjectSettings.globalize_path(plan_path) if plan_path.begins_with("res://") else plan_path
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_plan))
		if parsed is Dictionary:
			var p := parsed as Dictionary
			if p.has("scene"): _scene_path = str(p.scene)
			if p.has("out"): _out_dir = str(p.out)
			if p.has("prefix"): _prefix = str(p.prefix)
			if p.has("frames") and p.frames is Array:
				_capture_frames.clear()
				for f: Variant in p.frames:
					_capture_frames.append(int(f))
			if p.has("inputs") and p.inputs is Array:
				for ev: Variant in p.inputs:
					if ev is Dictionary:
						_events.append(ev as Dictionary)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			_scene_path = arg.trim_prefix("--scene=").strip_edges()
		elif arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=").strip_edges()
		elif arg.begins_with("--prefix="):
			_prefix = arg.trim_prefix("--prefix=").strip_edges()
		elif arg.begins_with("--frames="):
			_capture_frames.clear()
			for s: String in arg.trim_prefix("--frames=").split(",", false):
				_capture_frames.append(maxi(1, int(s.strip_edges())))
		elif arg.begins_with("--max-frames="):
			_max_frames = int(arg.trim_prefix("--max-frames="))
		elif arg.begins_with("--inputs="):
			_events.append_array(_parse_input_spec(arg.trim_prefix("--inputs=")))
		elif arg == "--allow-black":
			_allow_black = true
	if _capture_frames.is_empty():
		_capture_frames = [6]
	var highest := 6
	for f: int in _capture_frames:
		highest = maxi(highest, f)
	for ev: Dictionary in _events:
		highest = maxi(highest, int(ev.get("frame", 1)) + int(ev.get("hold", 1)) + 1)
	if _max_frames <= 0:
		_max_frames = highest + 2


func _resolve_out_dir() -> String:
	if _out_dir.begins_with("res://") or _out_dir.begins_with("user://"):
		return ProjectSettings.globalize_path(_out_dir)
	return _out_dir


func _push_key(key_name: String, pressed: bool) -> void:
	var upper := key_name.to_upper()
	var code: int = int(KEY_MAP.get(upper, OS.find_keycode_from_string(upper)))
	if code == 0:
		push_warning("probe_screenshot: unknown key " + key_name)
		return
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _push_action(action_name: String, pressed: bool) -> void:
	if not InputMap.has_action(action_name):
		push_warning("probe_screenshot: unknown action " + action_name)
		return
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _find_visible_button(node: Node, btn_name: String) -> BaseButton:
	if node is BaseButton and str(node.name) == btn_name and (node as BaseButton).is_visible_in_tree():
		return node as BaseButton
	for child: Node in node.get_children():
		var found := _find_visible_button(child, btn_name)
		if found != null:
			return found
	return null


func _click_point(pt: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pt
	motion.global_position = pt
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var btn := InputEventMouseButton.new()
		btn.position = pt
		btn.global_position = pt
		btn.button_index = MOUSE_BUTTON_LEFT
		btn.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		btn.pressed = pressed
		root.push_input(btn, true)


func _trigger_event(ev: Dictionary, current_frame: int) -> void:
	var kind := str(ev.get("kind", "")).to_lower()
	var target := str(ev.get("target", ""))
	var hold := maxi(1, int(ev.get("hold", 1)))
	match kind:
		"key":
			_push_key(target, true)
			_active_holds.append({"release_frame": current_frame + hold, "kind": "key", "target": target})
		"action":
			_push_action(target, true)
			_active_holds.append({"release_frame": current_frame + hold, "kind": "action", "target": target})
		"click":
			var xy := target.split(",")
			if xy.size() >= 2:
				_click_point(Vector2(float(xy[0]), float(xy[1])))
		"button":
			var b: BaseButton = null
			if _scene_node != null and _scene_node.get("ui") != null and _scene_node.ui.has_method("get_button"):
				b = _scene_node.ui.get_button(target)
			if b == null:
				b = _find_visible_button(root, target)
			if b != null:
				_click_point(b.get_global_rect().get_center())
			else:
				push_warning("probe_screenshot: button not found or not visible: " + target)
		"intent":
			if _scene_node != null and _scene_node.has_method("_on_intent"):
				if target.contains("="):
					var idx := target.find("=")
					var act := target.substr(0, idx)
					var raw_val := target.substr(idx + 1)
					var val: Variant = int(raw_val) if raw_val.is_valid_int() else (true if raw_val == "true" else (false if raw_val == "false" else raw_val))
					_scene_node._on_intent(act, val)
				else:
					_scene_node._on_intent(target, null)


func _release_holds(current_frame: int) -> void:
	var keep: Array[Dictionary] = []
	for h: Dictionary in _active_holds:
		if int(h.release_frame) <= current_frame:
			if h.kind == "key":
				_push_key(str(h.target), false)
			elif h.kind == "action":
				_push_action(str(h.target), false)
		else:
			keep.append(h)
	_active_holds = keep


func _analyze_image(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return {"width": w, "height": h, "non_black_ratio": 0.0, "mean_luma": 0.0, "is_blank": true}
	var step_x := maxi(1, w / 55)
	var step_y := maxi(1, h / 40)
	var samples := 0
	var non_black := 0
	var sum_luma := 0.0
	var min_luma := 1.0
	var max_luma := 0.0
	for y in range(0, h, step_y):
		for x in range(0, w, step_x):
			var c := img.get_pixel(x, y)
			var luma := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			samples += 1
			sum_luma += luma
			min_luma = minf(min_luma, luma)
			max_luma = maxf(max_luma, luma)
			if luma > 0.015:
				non_black += 1
	var ratio := float(non_black) / float(maxi(1, samples))
	var mean := sum_luma / float(maxi(1, samples))
	var is_blank := (non_black == 0) or (max_luma - min_luma < 0.005)
	return {
		"width": w,
		"height": h,
		"non_black_ratio": snappedf(ratio, 0.0001),
		"mean_luma": snappedf(mean, 0.0001),
		"luma_span": snappedf(max_luma - min_luma, 0.0001),
		"is_blank": is_blank,
	}


func _capture(frame_num: int, abs_out_dir: String) -> Dictionary:
	RenderingServer.force_draw(false)
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	var filename := "%s_f%04d.png" % [_prefix, frame_num]
	var abs_file := abs_out_dir.path_join(filename)
	if img == null or img.is_empty():
		return {"frame": frame_num, "path": abs_file, "ok": false, "error": "Viewport image is null/empty (did you accidentally pass --headless?)"}
	var err := img.save_png(abs_file)
	var stats := _analyze_image(img)
	var ok := (err == OK) and (_allow_black or not bool(stats.is_blank))
	return {
		"frame": frame_num,
		"path": abs_file,
		"ok": ok,
		"save_error": err,
		"stats": stats,
	}


func _run() -> void:
	_parse_args()
	if DisplayServer.get_name() == "headless":
		push_error("probe_screenshot: running under headless dummy renderer; omit --headless and use --rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 550x400")
		quit(2)
		return

	var abs_out := _resolve_out_dir()
	DirAccess.make_dir_recursive_absolute(abs_out)

	var packed := ResourceLoader.load(_scene_path) as PackedScene
	if packed == null:
		push_error("probe_screenshot: failed to load scene: " + _scene_path)
		quit(2)
		return

	_scene_node = packed.instantiate()
	root.add_child(_scene_node)
	current_scene = _scene_node
	if _scene_node.get("saves") != null:
		_scene_node.saves = SaveStore.new("user://probe_screenshot/profile.json")

	# Wait 2 frames for initial scene ready/layout/stage standalone handoff
	await process_frame
	await process_frame
	if is_instance_valid(current_scene):
		_scene_node = current_scene

	var all_ok := true
	for frame_num in range(1, _max_frames + 1):
		_release_holds(frame_num)
		for ev: Dictionary in _events:
			if int(ev.get("frame", -1)) == frame_num:
				_trigger_event(ev, frame_num)
		await process_frame
		if is_instance_valid(current_scene) and current_scene != _scene_node:
			_scene_node = current_scene
		if frame_num in _capture_frames:
			var rec := _capture(frame_num, abs_out)
			_results.append(rec)
			print("SCREENSHOT_CAPTURED " + JSON.stringify(rec))
			if not bool(rec.ok):
				all_ok = false

	_release_holds(_max_frames + 1000)

	# Clean audio & battle teardown to avoid hanging shutdown
	if is_instance_valid(_scene_node):
		if _scene_node.has_method("_dispose_battle"):
			_scene_node._dispose_battle()
		var audio_node: Variant = _scene_node.get("audio")
		if is_instance_valid(audio_node) and audio_node.has_method("stop_and_drain"):
			await audio_node.stop_and_drain(1.0)

	var manifest_path := abs_out.path_join(_prefix + "_manifest.json")
	var mf := FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify({
			"scene": _scene_path,
			"display_driver": DisplayServer.get_name(),
			"renderer": RenderingServer.get_video_adapter_name(),
			"passed": all_ok,
			"captures": _results,
		}, "\t") + "\n")
		mf.close()

	print("PROBE_SCREENSHOT_RESULT " + JSON.stringify({"passed": all_ok, "captures": _results.size(), "out_dir": abs_out}))
	quit(0 if all_ok else 1)
