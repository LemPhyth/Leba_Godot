class_name ExCutinOverlay
extends Node2D
## Reusable 2nd-Awakening cut-in overlay using existing generated/animations/hud_*_cutin.tres (DefineSprite_6835).
## Renders at original 550x400 stage coordinates without modifying battle.gd or asset_catalog.json.

const Visual = preload("res://scripts/combat/source_sprite.gd")

var _visual: Node2D
var _sequence: Array[int] = []
var _index := 0
var finished := false


func configure_cutin(crt: int, battle_ref: Node = null) -> bool:
	var runtime_def: Dictionary = {}
	var path: String = str(ExSkillCatalog.CUTIN_ANIMATIONS.get(crt, ""))
	if not path.is_empty() and ResourceLoader.exists(path):
		var sa := ResourceLoader.load(path)
		if sa != null and sa.has_method("to_runtime"):
			runtime_def = sa.to_runtime()
	elif crt == 0 and battle_ref != null and battle_ref.database != null and battle_ref.database.assets.animations.has("hud_y_cutin"):
		runtime_def = battle_ref.database.assets.animations["hud_y_cutin"]
	if runtime_def.is_empty():
		finished = true
		return false
	var frames: Array = runtime_def.get("frames", [])
	if frames.is_empty():
		finished = true
		return false
	_sequence.clear()
	for fd: Dictionary in frames:
		_sequence.append(int(fd.source_frame))
	_visual = Visual.new()
	_visual.name = "CutinSprite"
	add_child(_visual)
	_visual.configure(runtime_def)
	# Original 6835 sits in HUD container 6917 at root placement (742.15, 284.6)
	# matching baked parent_offset_px [-771.15, 16.6] across all 4 classes (crt_0..3).
	position = Vector2(742.15, 284.6)
	z_index = 2500
	_index = 0
	finished = false
	_visual.set_source_frame(_sequence[0])
	return true


func step_tick() -> void:
	if finished or _visual == null:
		return
	_index += 1
	if _index >= _sequence.size():
		finished = true
		visible = false
		return
	_visual.set_source_frame(_sequence[_index])
