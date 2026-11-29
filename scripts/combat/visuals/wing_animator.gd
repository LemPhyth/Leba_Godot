class_name WingAnimator
extends Sprite2D
## 25 Hz 3-frame wing animation component driving act08_wing_f1/f2/f3.png.
## Resolves the orphan act08_wing_f3.png asset and supports both real-time _process()
## playback and deterministic 25 Hz step_tick() integration with Battle.

const SourceClock = preload("res://scripts/core/source_clock.gd")

const WING_FRAME_PATHS: PackedStringArray = [
	"res://assets/ui/act08/act08_wing_f1.png",
	"res://assets/ui/act08/act08_wing_f2.png",
	"res://assets/ui/act08/act08_wing_f3.png",
]
const FRAME_ORDER: PackedInt32Array = [0, 1, 2]

@export var ticks_per_frame: int = 4
@export var playing: bool = true
@export var use_process_clock: bool = true
@export var anchor_offset: Vector2 = Vector2(-12.0, -54.0)
@export var wing_scale_factor: float = 0.75

var _frames: Array[Texture2D] = []
var _clock := SourceClock.new()
var _tick_accum: int = 0
var _order_index: int = 0
var _frame_index: int = 0


func _ready() -> void:
	centered = true
	z_index = -1
	if _frames.is_empty():
		configure()


func configure(custom_frames: Array[Texture2D] = []) -> bool:
	_frames.clear()
	if not custom_frames.is_empty():
		for tex: Texture2D in custom_frames:
			if tex != null:
				_frames.append(tex)
	else:
		for path: String in WING_FRAME_PATHS:
			if ResourceLoader.exists(path):
				var tex := ResourceLoader.load(path) as Texture2D
				if tex != null:
					_frames.append(tex)
	_tick_accum = 0
	_order_index = 0
	_frame_index = 0
	_clock.reset()
	_apply_current_texture()
	return _frames.size() == WING_FRAME_PATHS.size()


func reset() -> void:
	_tick_accum = 0
	_order_index = 0
	_frame_index = 0
	_clock.reset()
	_apply_current_texture()


func _process(delta: float) -> void:
	if not use_process_clock or not playing or not visible:
		return
	var ticks := _clock.consume(delta)
	if ticks > 0:
		step_tick(ticks)


func step_tick(ticks: int = 1) -> int:
	if _frames.is_empty():
		configure()
	if _frames.is_empty() or not playing or ticks <= 0:
		return _frame_index
	var hold := maxi(1, ticks_per_frame)
	_tick_accum += ticks
	var steps := _tick_accum / hold
	if steps > 0:
		_tick_accum = _tick_accum % hold
		_order_index = (_order_index + steps) % FRAME_ORDER.size()
		_frame_index = clampi(int(FRAME_ORDER[_order_index]), 0, _frames.size() - 1)
		_apply_current_texture()
	return _frame_index


func set_frame_index(index: int) -> void:
	if _frames.is_empty():
		configure()
	if _frames.is_empty():
		return
	_frame_index = posmod(index, _frames.size())
	var pos := FRAME_ORDER.find(_frame_index)
	if pos >= 0:
		_order_index = pos
	_apply_current_texture()


func get_frame_index() -> int:
	return _frame_index


func get_frame_count() -> int:
	return _frames.size()


func get_frame_path() -> String:
	if _frame_index >= 0 and _frame_index < WING_FRAME_PATHS.size():
		return WING_FRAME_PATHS[_frame_index]
	return ""


func sync_to_actor(actor: Node2D, bonuses: Dictionary) -> void:
	if not is_instance_valid(actor):
		visible = false
		return
	if _frames.is_empty():
		configure()
	var crt := int(actor.definition.get("source_crt", -1)) if actor.definition is Dictionary else -1
	var show_wing := bool(bonuses.get("wing", false))
	var using_crt5_av6 := crt == 5 and int(bonuses.get("visual_avatar_id", 1)) == 6
	if not show_wing or using_crt5_av6:
		visible = false
		return
	var vscale: Vector2 = actor.visual_scale if actor.get("visual_scale") is Vector2 else Vector2.ONE
	var facing_dir: int = int(actor.facing) if actor.get("facing") != null else 1
	position = Vector2(anchor_offset.x * facing_dir, anchor_offset.y) * vscale
	scale = Vector2(vscale.x * facing_dir * wing_scale_factor, vscale.y * wing_scale_factor)
	visible = is_instance_valid(actor.visual) and actor.visual.visible


func _apply_current_texture() -> void:
	if _frame_index >= 0 and _frame_index < _frames.size():
		texture = _frames[_frame_index]
