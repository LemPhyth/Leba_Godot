extends Node2D
## Root Frame 95: Xiaozhiche / car() Airship Crash Cutscene (晓之车联动入口 / 飞船坠毁过场).
## 1:1 restoration of _global.car() -> frame_95 (DefineSprite_9977, 73f, f53 advances to root_96).

signal cutscene_finished(next_stage: String)

const Visual = preload("res://scripts/combat/source_sprite.gd")
const CUTSCENE_ANIM := preload("res://generated/animations/tower_hidden/cutscene_9977.tres")
const ADVANCE_SOURCE_FRAME := 53
const TICK_SECONDS := 1.0 / 25.0

@export var rules: Resource

var visual: Node2D
var _sequence: Array[int] = []
var _index := 0
var _elapsed := 0.0
var finished := false


func _ready() -> void:
	visual = get_node_or_null("Visual")
	if visual == null:
		visual = Visual.new()
		visual.name = "Visual"
		add_child(visual)
	var data: Dictionary = CUTSCENE_ANIM.to_runtime()
	visual.configure(data)
	_sequence.clear()
	for row: Dictionary in data.get("frames", []):
		_sequence.append(int(row.get("source_frame", 1)))
	if not _sequence.is_empty():
		visual.set_source_frame(_sequence[0])
	var skip_btn := get_node_or_null("SkipButton") as Button
	if skip_btn != null and not skip_btn.pressed.is_connected(finish_cutscene):
		skip_btn.pressed.connect(finish_cutscene)


func _process(delta: float) -> void:
	if finished or _sequence.is_empty():
		return
	_elapsed += delta
	while _elapsed >= TICK_SECONDS and not finished:
		_elapsed -= TICK_SECONDS
		step_tick()


func step_tick() -> int:
	if finished or _sequence.is_empty():
		return ADVANCE_SOURCE_FRAME
	var sf := _sequence[_index]
	if is_instance_valid(visual):
		visual.set_source_frame(sf)
	_index += 1
	if sf >= ADVANCE_SOURCE_FRAME or _index >= _sequence.size():
		finish_cutscene()
	return sf


func finish_cutscene() -> void:
	if finished:
		return
	finished = true
	cutscene_finished.emit("root_96")


func to_runtime() -> Dictionary:
	return rules.to_runtime() if rules != null else {"identifier": "root_95", "title": "飞船坠毁（晓之车联动）", "source_root_frame": 95, "next_stage": "root_96", "non_combat": true}
