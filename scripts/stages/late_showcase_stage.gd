class_name LateShowcaseStage
extends Node2D
## Standalone real-GL showcase wrapper for probe_screenshot.gd verification.
## Instantiates an authored Stage 7-10 scene (root_37, root_64, root_70, etc.) as a child node
## so stage_layout.gd does NOT redirect to main.tscn (whose content/index.tres is locked in parallel tracks).

@export var stage_scene: PackedScene
@export var stage_label := ""
@export var showcase_map_frame := -1
@export var hide_hud := false
@export var show_fx_frames: Dictionary = {}  # node_name -> source_frame

var stage_instance: Node2D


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

	for fx_name: String in show_fx_frames.keys():
		var fx := stage_instance.get_node_or_null(fx_name)
		if fx != null and fx.has_method("show_source_frame"):
			fx.visible = true
			fx.call("show_source_frame", int(show_fx_frames[fx_name]))
