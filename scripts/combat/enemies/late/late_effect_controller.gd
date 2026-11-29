class_name LateEffectController
extends Node2D
## Lightweight playback node for Stage 7-10 hazards & boss FX prefabs under scenes/effects/stages_late/.
## Consumes a SourceAnimation resource on child SourceSprite and optionally plays an attached AudioStream at trigger frames.

@export var effect_id := ""
@export var source_id := 0
@export var source_animation: Resource
@export var loop := false
@export var autoplay := false
@export var start_frame := 1
@export var trigger_sfx_frame := -1
@export var trigger_sfx_stream: AudioStream

var current_frame_index := 0
var playing := false
var _frame_sequence: Array[int] = []
var _tick_accum := 0.0

@onready var visual: Node2D = get_node_or_null("Visual")
@onready var sfx_player: AudioStreamPlayer = get_node_or_null("SfxPlayer")


func _ready() -> void:
	if visual != null and source_animation != null:
		visual.set("source_animation", source_animation)
		var rt: Dictionary = source_animation.call("to_runtime")
		_frame_sequence.clear()
		for row: Dictionary in rt.get("frames", []):
			_frame_sequence.append(int(row.get("source_frame", 1)))
		if not _frame_sequence.is_empty():
			show_source_frame(start_frame)
	if autoplay:
		play_effect()


func play_effect(from_source_frame: int = -1) -> void:
	playing = true
	if from_source_frame >= 0:
		show_source_frame(from_source_frame)
	elif not _frame_sequence.is_empty():
		current_frame_index = 0
		_apply_current_frame()


func stop_effect() -> void:
	playing = false


func show_source_frame(target_frame: int) -> void:
	if _frame_sequence.is_empty():
		return
	var best_idx := 0
	for i: int in range(_frame_sequence.size()):
		if _frame_sequence[i] <= target_frame:
			best_idx = i
	current_frame_index = best_idx
	_apply_current_frame()


func _apply_current_frame() -> void:
	if visual == null or _frame_sequence.is_empty():
		return
	var sf := _frame_sequence[current_frame_index]
	visual.call("set_source_frame", sf)
	if trigger_sfx_frame > 0 and sf == trigger_sfx_frame and trigger_sfx_stream != null and sfx_player != null:
		var muted := "--mute-audio" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless"
		if not muted:
			sfx_player.stream = trigger_sfx_stream
			sfx_player.play()


func _exit_tree() -> void:
	if sfx_player != null:
		sfx_player.stop()
		sfx_player.stream = null


func step_one_frame() -> void:
	if not playing or _frame_sequence.size() <= 1:
		return
	current_frame_index += 1
	if current_frame_index >= _frame_sequence.size():
		if loop:
			current_frame_index = 0
		else:
			current_frame_index = _frame_sequence.size() - 1
			playing = false
			return
	_apply_current_frame()


func _process(delta: float) -> void:
	if not playing or _frame_sequence.size() <= 1:
		return
	_tick_accum += delta
	var step := 1.0 / 25.0
	while _tick_accum >= step:
		_tick_accum -= step
		step_one_frame()
		if not playing:
			break
