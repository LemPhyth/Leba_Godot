extends Node2D
## Root Frame 97: True Ending Showcase, Credits & Settlement (真结局演出与结算).
## 1:1 restoration of DefineSprite_9614 (f50 ALL STAGE CLEAR, f140 ending card + 9588 + 9587 unlock CRT5,
## f272 credits + skip 9591, f273 settlement + return 9603).

signal ending_finished(result: Dictionary)

const TowerManager = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")
const TEX_CLEAR := preload("res://assets/atlases/tower_hidden/ending_9614_clear.png")
const TEX_CARD := preload("res://assets/atlases/tower_hidden/ending_9614_card.png")
const TEX_SETTLE := preload("res://assets/atlases/tower_hidden/ending_9614_settle.png")
const TEX_HIDDEN_TITLE := preload("res://assets/atlases/tower_hidden/ending_9588_hidden.png")
const TEX_UNLOCK_CRT5 := preload("res://assets/atlases/tower_hidden/ending_9587_unlock.png")

@export var rules: Resource

## Phases: 0 = ALL STAGE CLEAR (f50), 1 = True Ending Showcase + CRT5 Unlock (f140), 2 = Settlement (f273)
@export_range(0, 2, 1) var initial_phase := 1

var manager := TowerManager.new()
var profile: Dictionary = {}
var character_id := "crt_0"
var difficulty_id := "king"
var ending_type := 2
var phase := 1
var settlement_result: Dictionary = {}

var _bg_sprite: Sprite2D
var _hidden_badge: Sprite2D
var _unlock_badge: Sprite2D
var _title_label: Label
var _summary_label: Label
var _next_button: Button


func _ready() -> void:
	_bg_sprite = get_node_or_null("Background")
	_hidden_badge = get_node_or_null("HiddenEndingBadge")
	_unlock_badge = get_node_or_null("UnlockCrt5Badge")
	_title_label = get_node_or_null("EndingTitleLabel")
	_summary_label = get_node_or_null("SummaryLabel")
	_next_button = get_node_or_null("NextButton")
	if _next_button != null and not _next_button.pressed.is_connected(_on_next_pressed):
		_next_button.pressed.connect(_on_next_pressed)
	if profile.is_empty():
		profile = {
			"progress": {"gold": 0, "clear_cubes": 200, "pama_stones": 0, "tower_clears": 0, "difficulty_level": 2, "true_ending_stage": 2, "ending_type": 2},
			"selection": {"character_id": character_id, "difficulty_id": difficulty_id},
			"equipment": {},
			"inventory": {},
			"quests": {},
			"cheats": {},
			"settings": {},
		}
	configure(profile, character_id, difficulty_id, ending_type, initial_phase)


func configure(target_profile: Dictionary, char_id: String, diff_id: String, end_type := 2, start_phase := 1) -> void:
	profile = target_profile
	character_id = char_id
	difficulty_id = diff_id
	ending_type = end_type
	manager.ensure_profile_fields(profile)
	set_phase(start_phase)


func set_phase(next_phase: int) -> void:
	phase = clampi(next_phase, 0, 2)
	match phase:
		0:
			if _bg_sprite != null:
				_bg_sprite.texture = TEX_CLEAR
			if _hidden_badge != null:
				_hidden_badge.visible = false
			if _unlock_badge != null:
				_unlock_badge.visible = false
			if _title_label != null:
				_title_label.text = "ALL STAGE CLEAR"
			if _summary_label != null:
				_summary_label.text = "击败魔剑 亥伯龙神 —— 正在进入真结局"
			if _next_button != null:
				_next_button.text = "查看真结局"
		1:
			if _bg_sprite != null:
				_bg_sprite.texture = TEX_CARD
			if _hidden_badge != null:
				_hidden_badge.texture = TEX_HIDDEN_TITLE
				_hidden_badge.visible = (ending_type == 2)
			if _unlock_badge != null:
				_unlock_badge.texture = TEX_UNLOCK_CRT5
				_unlock_badge.visible = (ending_type == 2)
			if _title_label != null:
				_title_label.text = "隐藏结局 - 发现了魔剑的秘密" if ending_type == 2 else "全关卡通关"
			if _summary_label != null:
				_summary_label.text = "隐藏角色 '大枪' (CRT5) 解锁！死亡之塔已开放！" if ending_type == 2 else "死亡之塔已开放！"
			if _next_button != null:
				_next_button.text = "结算奖励"
		2:
			if settlement_result.is_empty():
				settlement_result = manager.settle_true_ending(profile, character_id, difficulty_id, ending_type)
			if _bg_sprite != null:
				_bg_sprite.texture = TEX_SETTLE
			if _hidden_badge != null:
				_hidden_badge.visible = false
			if _unlock_badge != null:
				_unlock_badge.visible = (ending_type == 2)
			if _title_label != null:
				_title_label.text = "真结局通关结算"
			if _summary_label != null:
				_summary_label.text = "泰拉石 +%d | 死亡之塔：已解锁 | 最高难度：%d%s" % [
					int(settlement_result.get("pama_gain", 2)),
					int(settlement_result.get("difficulty_level", 4)),
					" | 大枪已解锁" if bool(settlement_result.get("unlocked_crt5", false)) else "",
				]
			if _next_button != null:
				_next_button.text = "返回标题"


func _on_next_pressed() -> void:
	if phase < 2:
		set_phase(phase + 1)
	else:
		ending_finished.emit(settlement_result)


func to_runtime() -> Dictionary:
	return rules.to_runtime() if rules != null else {"identifier": "root_97", "title": "真结局演出与结算", "source_root_frame": 97, "non_combat": true}
