extends Node
## Non-positional music and a bounded SFX pool with SWF SOUNDINFO support.
## Settings remain caller-owned. Preserves all existing public signatures & contracts.

signal error_reported(message: String)
signal music_changed(track_id: String)
## Emitted only after a real pool voice has accepted the production request.
signal sound_played(alias: String, stream: AudioStream, from_seconds: float, voice: AudioStreamPlayer)

const SFX_CAPACITY: int = 8
const SWF_SAMPLE_RATE: float = 44100.0
const SWF_ENVELOPE_MAX: float = 32768.0

var last_error: String = ""
var _catalog: Dictionary = {"music": {}, "sfx": {}}
var _streams: Dictionary = {}
var _music: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _voice_states: Array[Dictionary] = []
var _voice_cursor: int = 0
var _volume: float = 0.65
var _music_muted: bool = false
var _current_music: String = ""
var _loop_restarts: int = 0
var _playback_refs: Array[WeakRef] = []
var _draining: bool = false


func _ready() -> void:
	_ensure_players()


func _exit_tree() -> void:
	# Release Node-owned playback references when its scene leaves the tree.
	# AudioServer retires stopped playbacks asynchronously on its mixer thread.
	stop_all()


func _process(delta: float) -> void:
	if _voice_states.is_empty():
		return
	step_sound_info(delta)


static func _truthy(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return float(value) != 0.0
	if value is String:
		var low := (value as String).strip_edges().to_lower()
		return low == "true" or low == "1"
	return false


static func parse_sound_info(sound_info: Dictionary) -> Dictionary:
	if sound_info.is_empty():
		return {
			"has_in_point": false,
			"in_seconds": 0.0,
			"has_out_point": false,
			"out_seconds": -1.0,
			"loop_count": 1,
			"envelope": [],
			"sync_no_multiple": false,
			"sync_stop": false,
		}
	var src: Dictionary = sound_info
	var nested: Variant = sound_info.get("source_sound_info", null)
	var raw_info: Dictionary = nested if nested is Dictionary else {}

	var has_in := false
	var in_samples := 0.0
	if src.has("in_point_samples_44100") and float(src["in_point_samples_44100"]) > 0.0:
		has_in = true
		in_samples = float(src["in_point_samples_44100"])
	elif src.has("InPoint") or src.has("inPoint"):
		var flag_ok := (not src.has("hasInPoint")) or _truthy(src.get("hasInPoint"))
		if flag_ok:
			in_samples = float(src.get("InPoint", src.get("inPoint", 0.0)))
			has_in = in_samples > 0.0
	elif not raw_info.is_empty() and (_truthy(raw_info.get("hasInPoint", false)) or raw_info.has("inPoint") or raw_info.has("InPoint")):
		var flag_ok := (not raw_info.has("hasInPoint")) or _truthy(raw_info.get("hasInPoint"))
		if flag_ok:
			in_samples = float(raw_info.get("InPoint", raw_info.get("inPoint", 0.0)))
			has_in = in_samples > 0.0
	var in_seconds := maxf(0.0, in_samples / SWF_SAMPLE_RATE) if has_in else 0.0
	if src.has("in_seconds"):
		in_seconds = maxf(0.0, float(src["in_seconds"]))
		has_in = in_seconds > 0.0

	var has_out := false
	var out_samples := -1.0
	if src.has("out_point_samples_44100") and float(src["out_point_samples_44100"]) > 0.0:
		has_out = true
		out_samples = float(src["out_point_samples_44100"])
	elif src.has("OutPoint") or src.has("outPoint"):
		var flag_ok := (not src.has("hasOutPoint")) or _truthy(src.get("hasOutPoint"))
		if flag_ok:
			out_samples = float(src.get("OutPoint", src.get("outPoint", -1.0)))
			has_out = out_samples > 0.0
	elif not raw_info.is_empty() and (_truthy(raw_info.get("hasOutPoint", false)) or raw_info.has("outPoint") or raw_info.has("OutPoint")):
		var flag_ok := (not raw_info.has("hasOutPoint")) or _truthy(raw_info.get("hasOutPoint"))
		if flag_ok:
			out_samples = float(raw_info.get("OutPoint", raw_info.get("outPoint", -1.0)))
			has_out = out_samples > 0.0
	var out_seconds := (out_samples / SWF_SAMPLE_RATE) if has_out else -1.0
	if src.has("out_seconds") and float(src["out_seconds"]) > 0.0:
		out_seconds = float(src["out_seconds"])
		has_out = true

	var loop_count := 1
	if src.has("loop_count"):
		loop_count = maxi(1, int(src["loop_count"]))
	elif src.has("LoopCount") or src.has("loopCount"):
		var flag_ok := (not src.has("hasLoops")) or _truthy(src.get("hasLoops"))
		if flag_ok:
			loop_count = maxi(1, int(src.get("LoopCount", src.get("loopCount", 1))))
	elif not raw_info.is_empty() and (_truthy(raw_info.get("hasLoops", false)) or raw_info.has("loopCount") or raw_info.has("LoopCount")):
		var flag_ok := (not raw_info.has("hasLoops")) or _truthy(raw_info.get("hasLoops"))
		if flag_ok:
			loop_count = maxi(1, int(raw_info.get("LoopCount", raw_info.get("loopCount", 1))))

	var raw_env: Variant = null
	for k: String in ["envelope", "Envelope", "envelopes", "envelopeRecords"]:
		if src.has(k) and src[k] is Array and not (src[k] as Array).is_empty():
			raw_env = src[k]
			break
	if raw_env == null and not raw_info.is_empty():
		for k: String in ["envelope", "Envelope", "envelopes", "envelopeRecords"]:
			if raw_info.has(k) and raw_info[k] is Array and not (raw_info[k] as Array).is_empty():
				raw_env = raw_info[k]
				break
	var envelope: Array[Dictionary] = []
	if raw_env is Array:
		for item: Variant in (raw_env as Array):
			if not (item is Dictionary):
				continue
			var rec := item as Dictionary
			var sample_pos := float(rec.get("pos44", rec.get("sample", rec.get("Pos44", 0.0))))
			var t_sec := float(rec["time"]) if rec.has("time") else maxf(0.0, sample_pos / SWF_SAMPLE_RATE)
			var left_lvl := float(rec.get("leftLevel", rec.get("left", rec.get("LeftLevel", SWF_ENVELOPE_MAX))))
			var right_lvl := float(rec.get("rightLevel", rec.get("right", rec.get("RightLevel", left_lvl))))
			var left_norm := clampf(left_lvl / SWF_ENVELOPE_MAX, 0.0, 1.0) if left_lvl > 1.0 or not rec.has("gain") else clampf(left_lvl, 0.0, 1.0)
			var right_norm := clampf(right_lvl / SWF_ENVELOPE_MAX, 0.0, 1.0) if right_lvl > 1.0 or not rec.has("gain") else clampf(right_lvl, 0.0, 1.0)
			var gain := clampf(float(rec["gain"]), 0.0, 1.0) if rec.has("gain") else clampf((left_norm + right_norm) * 0.5, 0.0, 1.0)
			envelope.append({
				"time": maxf(0.0, t_sec),
				"gain": gain,
				"left": left_norm,
				"right": right_norm,
			})
		envelope.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.time) < float(b.time))

	var sync_no_multiple := _truthy(src.get("syncNoMultiple", src.get("sync_no_multiple", raw_info.get("syncNoMultiple", false))))
	var sync_stop := _truthy(src.get("syncStop", src.get("sync_stop", raw_info.get("syncStop", false))))
	return {
		"has_in_point": has_in,
		"in_seconds": in_seconds,
		"has_out_point": has_out,
		"out_seconds": out_seconds,
		"loop_count": loop_count,
		"envelope": envelope,
		"sync_no_multiple": sync_no_multiple,
		"sync_stop": sync_stop,
	}


static func evaluate_envelope(envelope: Array, elapsed_seconds: float) -> float:
	if envelope.is_empty():
		return 1.0
	var t := maxf(0.0, elapsed_seconds)
	var first: Dictionary = envelope[0]
	if envelope.size() == 1 or t <= float(first.time):
		return clampf(float(first.gain), 0.0, 1.0)
	var last: Dictionary = envelope[envelope.size() - 1]
	if t >= float(last.time):
		return clampf(float(last.gain), 0.0, 1.0)
	for i in range(envelope.size() - 1):
		var a: Dictionary = envelope[i]
		var b: Dictionary = envelope[i + 1]
		var ta := float(a.time)
		var tb := float(b.time)
		if t >= ta and t <= tb:
			if tb <= ta:
				return clampf(float(b.gain), 0.0, 1.0)
			var w := clampf((t - ta) / (tb - ta), 0.0, 1.0)
			return clampf(lerpf(float(a.gain), float(b.gain), w), 0.0, 1.0)
	return clampf(float(last.gain), 0.0, 1.0)


func configure(catalog: Dictionary) -> bool:
	var next_streams: Dictionary = {}
	for group: String in ["music", "sfx"]:
		if typeof(catalog.get(group)) != TYPE_DICTIONARY:
			return _report_error("音频目录缺少对象：" + group)
		for identifier: Variant in catalog[group]:
			var path: Variant = catalog[group][identifier]
			if typeof(identifier) != TYPE_STRING or str(identifier).is_empty() or typeof(path) != TYPE_STRING or not str(path).begins_with("res://"):
				return _report_error("音频条目必须有标识和工程内路径：%s/%s" % [group, str(identifier)])
			if not ResourceLoader.exists(path, "AudioStream"):
				return _report_error("缺少音频资源 %s/%s：%s" % [group, identifier, path])
			var stream: AudioStream = ResourceLoader.load(path, "AudioStream") as AudioStream
			if stream == null:
				return _report_error("无法加载音频资源 %s/%s：%s" % [group, identifier, path])
			# One non-looping copy per catalogue entry, not per play() request.
			# AudioStream is reusable; each player creates its own playback state.
			next_streams[group + "/" + identifier] = _without_native_loop(stream)
	stop_all()
	_catalog = catalog.duplicate(true)
	_streams = next_streams
	last_error = ""
	_ensure_players()
	return true


func set_volume(value: float) -> void:
	if not is_finite(value):
		_report_error("音量必须是有限数值。")
		return
	_volume = clampf(value, 0.0, 1.0)
	if is_instance_valid(_music):
		_music.volume_linear = 0.0 if _music_muted else _volume
	for i in range(_voices.size()):
		var gain := float(_voice_states[i].env_gain) if i < _voice_states.size() and bool(_voice_states[i].active) else 1.0
		_voices[i].volume_linear = clampf(_volume * gain, 0.0, 1.0)


func set_music_muted(muted: bool) -> void:
	_music_muted = muted
	if is_instance_valid(_music):
		_music.volume_linear = 0.0 if _music_muted else _volume


func is_music_muted() -> bool:
	return _music_muted


func play_music(track_id: String) -> bool:
	if _draining:
		return _report_error("正在等待音频停止，不能启动新音乐。")
	if not _streams.has("music/" + track_id):
		return _report_error("音乐未登记：" + track_id)
	if not is_inside_tree():
		return _report_error("AudioDirector 尚未进入场景树，不能播放音乐。")
	_ensure_players()
	if _current_music == track_id and _music.playing:
		return true
	_music.stop()
	_current_music = track_id
	_loop_restarts = 0
	_music.stream = _streams["music/" + track_id]
	_music.play()
	_remember_playback(_music)
	last_error = ""
	music_changed.emit(track_id)
	return true


func play_sfx(sound_id: String, from_seconds: float = 0.0, sound_info: Dictionary = {}) -> bool:
	if _draining:
		return _report_error("正在等待音频停止，不能启动新音效。")
	if not _streams.has("sfx/" + sound_id):
		return _report_error("音效未登记：" + sound_id)
	var source: AudioStream = _streams["sfx/" + sound_id]
	var parsed := parse_sound_info(sound_info)
	if bool(parsed.sync_stop):
		_stop_matching_voices(sound_id, source)
		last_error = ""
		return true
	var start_sec := from_seconds
	if not sound_info.is_empty() and is_zero_approx(from_seconds) and bool(parsed.has_in_point):
		start_sec = float(parsed.in_seconds)
	var duration: float = source.get_length()
	if not is_finite(start_sec) or start_sec < 0.0:
		return _report_error("音效播放起点必须是有限非负秒数：" + sound_id)
	if not is_finite(duration) or duration <= 0.0 or start_sec >= duration:
		return _report_error("音效播放起点必须小于有效时长：%s，起点=%s，时长=%s" % [sound_id, str(start_sec), str(duration)])
	if not is_inside_tree():
		return _report_error("AudioDirector 尚未进入场景树，不能播放音效。")
	_ensure_players()
	if bool(parsed.sync_no_multiple) and _is_sound_playing(sound_id, source):
		last_error = ""
		return true
	var voice_idx: int = _acquire_voice_index()
	_start_voice_with_info(voice_idx, source, start_sec, sound_id, parsed, duration)
	last_error = ""
	return true


func play_sound_info(sound_id: String, sound_info: Dictionary) -> bool:
	var parsed := parse_sound_info(sound_info)
	return play_sfx(sound_id, float(parsed.in_seconds), sound_info)


func stop_all() -> void:
	_current_music = ""
	_loop_restarts = 0
	if is_instance_valid(_music):
		_music.stop()
		_music.stream = null
	for i in range(_voices.size()):
		_clear_voice_state(i)
		_voices[i].stop()
		_voices[i].stream = null
		_voices[i].volume_linear = _volume


func play_stream(stream: AudioStream, from_seconds: float = 0.0, source_alias: String = "", sound_info: Dictionary = {}) -> bool:
	if _draining:
		return _report_error("正在等待音频停止，不能启动新音效。")
	if stream == null:
		return _report_error("作者动作音效或播放起点无效。")
	var parsed := parse_sound_info(sound_info)
	if bool(parsed.sync_stop):
		_stop_matching_voices(source_alias, stream)
		last_error = ""
		return true
	var start_sec := from_seconds
	if not sound_info.is_empty() and is_zero_approx(from_seconds) and bool(parsed.has_in_point):
		start_sec = float(parsed.in_seconds)
	var duration := stream.get_length()
	if not is_finite(start_sec) or start_sec < 0.0 or not is_finite(duration) or duration <= 0.0 or start_sec >= duration:
		return _report_error("作者动作音效或播放起点无效。")
	if not is_inside_tree():
		return _report_error("音频尚未进入场景树。")
	_ensure_players()
	if bool(parsed.sync_no_multiple) and _is_sound_playing(source_alias, stream):
		last_error = ""
		return true
	var voice_idx: int = _acquire_voice_index()
	_start_voice_with_info(voice_idx, stream, start_sec, source_alias, parsed, duration)
	last_error = ""
	return true


func play_stream_with_sound_info(stream: AudioStream, sound_info: Dictionary, source_alias: String = "") -> bool:
	var parsed := parse_sound_info(sound_info)
	return play_stream(stream, float(parsed.in_seconds), source_alias, sound_info)


func step_sound_info(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	for i in range(_voices.size()):
		if i >= _voice_states.size():
			continue
		var st: Dictionary = _voice_states[i]
		if not bool(st.active):
			continue
		var voice: AudioStreamPlayer = _voices[i]
		if not is_instance_valid(voice):
			_clear_voice_state(i)
			continue
		st["elapsed_segment"] = float(st.elapsed_segment) + delta
		st["elapsed_total"] = float(st.elapsed_total) + delta
		var env: Array = st.envelope
		if not env.is_empty():
			var gain := evaluate_envelope(env, float(st.elapsed_total))
			st["env_gain"] = gain
			voice.volume_linear = clampf(_volume * gain, 0.0, 1.0)
		var out_sec := float(st.out_seconds)
		if out_sec > 0.0:
			var play_pos := voice.get_playback_position() if voice.playing else -1.0
			var est_pos := float(st.in_seconds) + float(st.elapsed_segment)
			var seg_pos := maxf(est_pos, play_pos) if play_pos >= float(st.in_seconds) else est_pos
			if seg_pos >= out_sec:
				if int(st.remaining_loops) > 0:
					_restart_voice_loop(i)
				else:
					st["truncated_by_out_point"] = true
					_finish_voice(i, true)
				continue
		if not voice.playing:
			if int(st.remaining_loops) > 0:
				_restart_voice_loop(i)
			else:
				_finish_voice(i, false)


func get_voice_state(voice_index: int) -> Dictionary:
	if voice_index < 0 or voice_index >= _voice_states.size():
		return {}
	return _voice_states[voice_index].duplicate(true)


func active_sound_info_count() -> int:
	var count := 0
	for st: Dictionary in _voice_states:
		if bool(st.get("active", false)):
			count += 1
	return count


func _start_voice_with_info(voice_idx: int, source: AudioStream, start_sec: float, alias: String, parsed: Dictionary, duration: float) -> void:
	var target: AudioStreamPlayer = _voices[voice_idx]
	_clear_voice_state(voice_idx)
	target.stop()
	target.stream = source

	var out_sec := float(parsed.out_seconds)
	if out_sec > 0.0:
		if out_sec <= start_sec:
			out_sec = -1.0
		elif out_sec > duration:
			out_sec = duration
	var loop_count := maxi(1, int(parsed.loop_count))
	var env: Array = (parsed.envelope as Array).duplicate(true)
	var initial_gain := evaluate_envelope(env, 0.0)
	target.volume_linear = clampf(_volume * initial_gain, 0.0, 1.0)

	var needs_tracking := out_sec > 0.0 or loop_count > 1 or not env.is_empty() or bool(parsed.sync_no_multiple)
	_voice_states[voice_idx] = {
		"active": true,
		"tracked_sound_info": needs_tracking,
		"sound_id": alias,
		"stream": source,
		"in_seconds": start_sec,
		"out_seconds": out_sec,
		"loop_count": loop_count,
		"remaining_loops": loop_count - 1,
		"loops_completed": 0,
		"envelope": env,
		"elapsed_total": 0.0,
		"elapsed_segment": 0.0,
		"env_gain": initial_gain,
		"truncated_by_out_point": false,
	}
	target.play(start_sec)
	_remember_playback(target)
	sound_played.emit(alias, source, start_sec, target)


func _restart_voice_loop(voice_idx: int) -> void:
	var st: Dictionary = _voice_states[voice_idx]
	var voice: AudioStreamPlayer = _voices[voice_idx]
	if not is_instance_valid(voice) or not is_inside_tree():
		_clear_voice_state(voice_idx)
		return
	st["remaining_loops"] = maxi(0, int(st.remaining_loops) - 1)
	st["loops_completed"] = int(st.loops_completed) + 1
	st["elapsed_segment"] = 0.0
	var env: Array = st.envelope
	if not env.is_empty():
		var gain := evaluate_envelope(env, float(st.elapsed_total))
		st["env_gain"] = gain
		voice.volume_linear = clampf(_volume * gain, 0.0, 1.0)
	voice.stop()
	voice.play(float(st.in_seconds))
	_remember_playback(voice)


func _finish_voice(voice_idx: int, stop_player: bool) -> void:
	var voice: AudioStreamPlayer = _voices[voice_idx]
	if stop_player and is_instance_valid(voice):
		voice.stop()
	_voice_states[voice_idx]["active"] = false
	_voice_states[voice_idx]["remaining_loops"] = 0
	_voice_states[voice_idx]["env_gain"] = 1.0
	if is_instance_valid(voice):
		voice.volume_linear = _volume


func _on_voice_finished(voice_idx: int) -> void:
	if voice_idx < 0 or voice_idx >= _voice_states.size():
		return
	var st: Dictionary = _voice_states[voice_idx]
	if not bool(st.get("active", false)):
		return
	if int(st.get("remaining_loops", 0)) > 0:
		_restart_voice_loop(voice_idx)
	else:
		_finish_voice(voice_idx, false)


func _is_sound_playing(alias: String, source: AudioStream) -> bool:
	for i in range(_voices.size()):
		if not _voices[i].playing:
			continue
		if i < _voice_states.size() and bool(_voice_states[i].active):
			if not alias.is_empty() and str(_voice_states[i].sound_id) == alias:
				return true
		if _voices[i].stream == source:
			return true
	return false


func _stop_matching_voices(alias: String, source: AudioStream) -> void:
	for i in range(_voices.size()):
		var matches := _voices[i].stream == source
		if not matches and i < _voice_states.size() and not alias.is_empty():
			matches = str(_voice_states[i].sound_id) == alias
		if matches:
			_clear_voice_state(i)
			_voices[i].stop()
			_voices[i].stream = null
			_voices[i].volume_linear = _volume


func _acquire_voice() -> AudioStreamPlayer:
	return _voices[_acquire_voice_index()]


func _acquire_voice_index() -> int:
	for i in range(_voices.size()):
		var active_loop := i < _voice_states.size() and bool(_voice_states[i].active) and int(_voice_states[i].remaining_loops) > 0
		if not _voices[i].playing and not active_loop:
			return i
	var idx: int = _voice_cursor
	_voice_cursor = (_voice_cursor + 1) % SFX_CAPACITY
	return idx


func _blank_voice_state() -> Dictionary:
	return {
		"active": false,
		"tracked_sound_info": false,
		"sound_id": "",
		"stream": null,
		"in_seconds": 0.0,
		"out_seconds": -1.0,
		"loop_count": 1,
		"remaining_loops": 0,
		"loops_completed": 0,
		"envelope": [],
		"elapsed_total": 0.0,
		"elapsed_segment": 0.0,
		"env_gain": 1.0,
		"truncated_by_out_point": false,
	}


func _clear_voice_state(index: int) -> void:
	if index >= 0 and index < _voice_states.size():
		_voice_states[index] = _blank_voice_state()


func stop_and_drain(timeout_seconds: float = 1.0) -> bool:
	# stop() only queues native playback retirement. Await the actual WeakRef
	# release before process shutdown, instead of assuming a fixed sleep is enough.
	if not is_finite(timeout_seconds) or timeout_seconds < 0.0:
		return _report_error("音频停止等待时间必须是有限非负秒数。")
	if _draining:
		return _report_error("音频停止等待已在进行。")
	_draining = true
	stop_all()
	var deadline: int = Time.get_ticks_msec() + int(ceil(timeout_seconds * 1000.0))
	while _pending_playback_count() > 0:
		if not is_inside_tree() or Time.get_ticks_msec() >= deadline:
			_draining = false
			return _report_error("音频服务器未在等待时间内释放 %d 个播放对象。" % _pending_playback_count())
		await get_tree().process_frame
	_draining = false
	_playback_refs.clear()
	return true


func snapshot() -> Dictionary:
	var active: int = 0
	for voice: AudioStreamPlayer in _voices:
		if voice.playing:
			active += 1
	return {
		"music_id": _current_music,
		"music_path": _catalog["music"].get(_current_music, ""),
		"music_playing": is_instance_valid(_music) and _music.playing,
		"music_position": _music.get_playback_position() if is_instance_valid(_music) else 0.0,
		"loop_restarts": _loop_restarts,
		"volume": _volume,
		"sfx_active": active,
		"sfx_capacity": SFX_CAPACITY,
		"pending_playbacks": _pending_playback_count(),
		"draining": _draining,
		"last_error": last_error,
	}


func _ensure_players() -> void:
	if is_instance_valid(_music):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.volume_linear = 0.0 if _music_muted else _volume
	_music.finished.connect(_on_music_finished)
	add_child(_music)
	_voices.clear()
	_voice_states.clear()
	for index: int in SFX_CAPACITY:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.name = "Sfx%d" % index
		voice.volume_linear = _volume
		voice.finished.connect(_on_voice_finished.bind(index))
		add_child(voice)
		_voices.append(voice)
		_voice_states.append(_blank_voice_state())


func _on_music_finished() -> void:
	if not _current_music.is_empty() and is_instance_valid(_music) and is_inside_tree():
		_loop_restarts += 1
		_music.play()
		_remember_playback(_music)


func _remember_playback(player: AudioStreamPlayer) -> void:
	_playback_refs = _playback_refs.filter(func(item: WeakRef) -> bool: return item.get_ref() != null)
	if player.has_stream_playback():
		_playback_refs.append(weakref(player.get_stream_playback()))


func _pending_playback_count() -> int:
	var count: int = 0
	for reference: WeakRef in _playback_refs:
		if reference.get_ref() != null:
			count += 1
	return count


func _without_native_loop(source: AudioStream) -> AudioStream:
	# Avoid mutating shared imported resources or allowing an SFX to loop.
	var stream: AudioStream = source.duplicate() as AudioStream
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = false
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _report_error(message: String) -> bool:
	last_error = message
	error_reported.emit(message)
	push_warning(message)
	return false
