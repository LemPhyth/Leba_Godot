class_name LateClearScreenController
extends Node2D
## Controller for Stage 7-9 CLEAR & companion recruitment scenes:
## - root_35: Stage 7 Ruins CLEAR ("食用了金枪鱼, 移动速度 + 1.")
## - root_38: Stage 8 CLEAR (天照的埃斯特入队, mage_companion_choice = 1)
## - root_39: Stage 8 CLEAR (火焰的利昂娜入队, mage_companion_choice = 0)
## - root_65: Stage 9 CLEAR (R 特工终极兵器击破 -> Stage 10 root_70)

signal continue_requested(next_stage: String, payload: Dictionary)
signal retry_requested(retry_stage: String)

@export var rules: Resource
@export var stage_id := "root_35"
@export var title_text := "STAGE CLEAR"
@export_multiline var reward_text := ""
@export var next_stage := "root_37"
@export var retry_stage := "root_34"
@export var companion_choice := -1  # 1 = Esther, 0 = Leona, -1 = N/A
@export var speed_bonus := 0
@export var backdrop_animation: Resource
@export var portrait_animation: Resource

@onready var backdrop_sprite: Node2D = get_node_or_null("Backdrop")
@onready var portrait_sprite: Node2D = get_node_or_null("Portrait")
@onready var title_label: Label = get_node_or_null("CanvasLayer/Panel/VBox/Title")
@onready var body_label: Label = get_node_or_null("CanvasLayer/Panel/VBox/Body")


func _ready() -> void:
	if backdrop_sprite != null and backdrop_animation != null:
		backdrop_sprite.set("source_animation", backdrop_animation)
	if portrait_sprite != null and portrait_animation != null:
		portrait_sprite.set("source_animation", portrait_animation)
	if title_label != null:
		title_label.text = title_text
	if body_label != null:
		body_label.text = reward_text


func get_clear_payload() -> Dictionary:
	var data := {
		"stage_id": stage_id,
		"next_stage": next_stage,
		"retry_stage": retry_stage,
		"reward_text": reward_text,
	}
	if companion_choice >= 0:
		data["mage_companion_choice"] = companion_choice
	if speed_bonus > 0:
		data["stage7_tuna_speed_bonus"] = speed_bonus
	return data


func trigger_continue() -> void:
	continue_requested.emit(next_stage, get_clear_payload())


func trigger_retry() -> void:
	retry_requested.emit(retry_stage)


func to_runtime() -> Dictionary:
	var row: Dictionary = rules.to_runtime() if rules != null and rules.has_method("to_runtime") else {}
	row["identifier"] = stage_id
	row["clear_screen"] = true
	row["stage_clear_title"] = title_text
	row["reward_note"] = reward_text
	row["next_stage"] = next_stage
	row["continue_stage"] = next_stage
	row["retry_stage"] = retry_stage
	row["companion_choice"] = companion_choice
	row["speed_bonus"] = speed_bonus
	return row
