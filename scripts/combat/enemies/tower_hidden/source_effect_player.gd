extends Node2D
## 25 Hz playback controller for Tower & Hidden Stage effect prefabs
## (tree fall 9306, Tuoh wave 9329, Ray Neil 9843, Steyr 9529, Quantum 1381,
## Hyperion wave 9989, Tower 13F totem 8793, Tower 15F nuclear hazard 8728).

signal frame_reached(source_frame: int)
signal finished

const Visual = preload("res://scripts/combat/source_sprite.gd")
const TICK_SECONDS := 1.0 / 25.0

@export var animation_resource: Resource
@export var loop := false
@export var auto_free := true
@export var sfx_stream: AudioStream
@export var sfx_trigger_frame := 0
@export var sfx_alias := ""
@export var active_hit_from := 0
@export var active_hit_until := 0
@export var damage := 0.0
@export var hazard_note := ""

var current_index := 0
var current_source_frame := 1
var elapsed := 0.0
var is_finished := false
var _sequence: Array[int] = []
var _sfx_fired := false
var _visual: Node2D
var audio_director: Node


func _ready() -> void:
	_visual = get_node_or_null("Visual")
	if _visual == null:
		_visual = Visual.new()
		_visual.name = "Visual"
		add_child(_visual)
	if animation_resource != null:
		var data: Dictionary = animation_resource.to_runtime()
		_visual.configure(data)
		_sequence.clear()
		for item: Dictionary in data.get("frames", []):
			_sequence.append(int(item.get("source_frame", 1)))
		if not _sequence.is_empty():
			current_source_frame = _sequence[0]
			_visual.set_source_frame(current_source_frame)


func _process(delta: float) -> void:
	if is_finished or _sequence.is_empty():
		return
	elapsed += delta
	while elapsed >= TICK_SECONDS and not is_finished:
		elapsed -= TICK_SECONDS
		step_source_tick()


func step_source_tick() -> int:
	if is_finished or _sequence.is_empty():
		return current_source_frame
	current_source_frame = _sequence[current_index]
	if is_instance_valid(_visual):
		_visual.set_source_frame(current_source_frame)
	if sfx_trigger_frame > 0 and current_source_frame == sfx_trigger_frame and not _sfx_fired:
		_sfx_fired = true
		if is_instance_valid(audio_director) and sfx_stream != null and audio_director.has_method("play_stream"):
			audio_director.play_stream(sfx_stream, 0.0, sfx_alias)
	frame_reached.emit(current_source_frame)
	current_index += 1
	if current_index >= _sequence.size():
		if loop:
			current_index = 0
		else:
			is_finished = true
			finished.emit()
			if auto_free and is_inside_tree():
				queue_free()
	return current_source_frame


func is_hit_active() -> bool:
	return active_hit_from > 0 and current_source_frame >= active_hit_from and current_source_frame <= active_hit_until
