extends Node2D
class_name StageClearScreen
## Authored Stage 3-6 CLEAR intermission scene (root_17, root_20, root_25, root_32).
## Renders the exact Stage CLEAR banner, clear time, reward notes, badge portrait(s),
## and Retry / Continue / Warehouse actions matching res/scripts/frame_{17,20,25,32}.

signal retry_requested(target_stage: String, reset_asura_var: bool)
signal continue_requested(next_stage: String)
signal warehouse_requested

@export var rules: Resource
@export var stage_clear_title := "STAGE3 CLEAR"
@export_multiline var reward_note := "- HP, MP增加 10"
@export var retry_stage := "root_12"
@export var continue_stage := "root_19"
@export var reset_asura_skill_on_retry := false
@export var unlock_companion_id := ""
@export var reward_hp_bonus := 0
@export var reward_mp_bonus := 0
@export var reward_speed_bonus := 0.0
@export var asura_weapon_upgrade := false


func _ready() -> void:
	var title_lbl := get_node_or_null("Canvas/TitleLabel") as Label
	if title_lbl != null:
		title_lbl.text = stage_clear_title
	var note_lbl := get_node_or_null("Canvas/RewardNoteLabel") as Label
	if note_lbl != null:
		note_lbl.text = reward_note
	var retry_btn := get_node_or_null("Canvas/RetryButton") as Button
	if retry_btn != null and not retry_btn.pressed.is_connected(_on_retry):
		retry_btn.pressed.connect(_on_retry)
	var next_btn := get_node_or_null("Canvas/ContinueButton") as Button
	if next_btn != null and not next_btn.pressed.is_connected(_on_continue):
		next_btn.pressed.connect(_on_continue)
	var wh_btn := get_node_or_null("Canvas/WarehouseButton") as Button
	if wh_btn != null and not wh_btn.pressed.is_connected(_on_warehouse):
		wh_btn.pressed.connect(_on_warehouse)


func set_clear_time(text_value: String) -> void:
	var time_lbl := get_node_or_null("Canvas/ClearTimeLabel") as Label
	if time_lbl != null:
		time_lbl.text = text_value


func to_runtime() -> Dictionary:
	var row: Dictionary = rules.to_runtime() if rules != null and rules.has_method("to_runtime") else {}
	row["clear_screen"] = true
	row["stage_clear_title"] = stage_clear_title
	row["reward_note"] = reward_note
	row["retry_stage"] = retry_stage
	row["continue_stage"] = continue_stage
	row["reset_asura_skill_on_retry"] = reset_asura_skill_on_retry
	row["unlock_companion_id"] = unlock_companion_id
	row["reward_hp_bonus"] = reward_hp_bonus
	row["reward_mp_bonus"] = reward_mp_bonus
	row["reward_speed_bonus"] = reward_speed_bonus
	row["asura_weapon_upgrade"] = asura_weapon_upgrade
	return row


func _on_retry() -> void:
	retry_requested.emit(retry_stage, reset_asura_skill_on_retry)


func _on_continue() -> void:
	continue_requested.emit(continue_stage)


func _on_warehouse() -> void:
	warehouse_requested.emit()
