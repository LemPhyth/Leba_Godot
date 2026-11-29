class_name LateShowcaseStage
extends Node2D
## Standalone real-GL showcase wrapper for probe_screenshot.gd verification.
## Instantiates an authored Stage 7-10 scene (root_37, root_64, root_70, etc.) as a child node
## so stage_layout.gd does NOT redirect to main.tscn, and drives authentic 25Hz multi-frame playback
## across bosses, enemies, and stage FX prefabs so consecutive captured frames visibly animate.

@export var stage_scene: PackedScene
@export var stage_label := ""
@export var showcase_map_frame := -1
@export var hide_hud := false
@export var show_fx_frames: Dictionary = {}       # node_name -> start source_frame
@export var fx_position_overrides: Dictionary = {} # node_name -> [x, y]
@export var actor_animations: Dictionary = {}     # EnemySpawns child name -> SourceAnimation res:// path

var stage_instance: Node2D
var _animated_actors: Array[Dictionary] = []
var _animated_fx: Array[Node2D] = []
var _tick_accum := 0.0
var _frame_step_count := 0


func _ready() -> void:
	if stage_scene == null:
		return
	stage_instance = stage_scene.instantiate() as Node2D
	if stage_instance == null:
		return
	add_child(stage_instance)

	if showcase_map_frame > 0:
		var map_node := stage_instance.get_node_or_null("Map")
		if map_node != null and map_node.has_method("set_source_frame"):
			map_node.call("set_source_frame", showcase_map_frame)

	if hide_hud:
		var hud := stage_instance.get_node_or_null("HUD")
		if hud != null:
			hud.visible = false

	# Configure animated FX prefabs (25Hz loop playback + optional non-occluding placement override)
	for fx_name: String in show_fx_frames.keys():
		var fx := stage_instance.get_node_or_null(fx_name) as Node2D
		if fx == null:
			continue
		fx.visible = true
		if fx_position_overrides.has(fx_name):
			var p: Array = fx_position_overrides[fx_name]
			if p.size() >= 2:
				fx.position = Vector2(float(p[0]), float(p[1]))
		fx.set("loop", true)
		if fx.has_method("play_effect"):
			fx.call("play_effect", int(show_fx_frames[fx_name]))
		_animated_fx.append(fx)

	# Bind multi-frame combat SourceAnimation sequences on showcased enemies/bosses
	var spawns := stage_instance.get_node_or_null("EnemySpawns")
	if spawns != null:
		for spawn_name: String in actor_animations.keys():
			var marker := spawns.get_node_or_null(spawn_name)
			if marker == null:
				continue
			var visual := marker.get_node_or_null("Actor/AuthorOffset/Visual")
			if visual == null:
				continue
			var anim_res := ResourceLoader.load(str(actor_animations[spawn_name]))
			if anim_res == null:
				continue
			visual.set("source_animation", anim_res)
			var rt: Dictionary = anim_res.call("to_runtime")
			var seq: Array[int] = []
			for row: Dictionary in rt.get("frames", []):
				seq.append(int(row.get("source_frame", 1)))
			if not seq.is_empty():
				visual.call("set_source_frame", seq[0])
				_animated_actors.append({"visual": visual, "frames": seq, "index": 0})


func _process(delta: float) -> void:
	# Advance on real 25Hz Flash cadence (and guarantee >=1 tick per rendered frame during fast GL captures)
	_tick_accum += maxf(delta, 1.0 / 25.0)
	var step := 1.0 / 25.0
	while _tick_accum >= step:
		_tick_accum -= step
		_frame_step_count += 1
		for entry: Dictionary in _animated_actors:
			var frames: Array = entry["frames"]
			if frames.size() <= 1:
				continue
			var next_idx: int = (int(entry["index"]) + 1) % frames.size()
			entry["index"] = next_idx
			var visual: Node = entry["visual"]
			if is_instance_valid(visual):
				visual.call("set_source_frame", int(frames[next_idx]))
		for fx: Node2D in _animated_fx:
			if is_instance_valid(fx) and fx.has_method("step_one_frame"):
				fx.call("step_one_frame")
