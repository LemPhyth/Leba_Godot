extends Node2D
## Root Frame 93: Death Tower CLEAR & Conqueror's Pot (死亡之塔 CLEAR / 征服者袖珍罐).
## 1:1 restoration of DefineSprite_9885, DefineSprite_9884 (25 outcomes), and DefineButton2_9880.
## Note: Per frame_93/DoAction.as, if `true_ending_stage > 0` (`_root.진엔딩 > 0`), routing advances to root_94!

signal settled(result: Dictionary)

const TowerManager = preload("res://scripts/combat/enemies/tower_hidden/death_tower_manager.gd")
const CLEAR_BG_TEX := preload("res://assets/atlases/tower_hidden/ui_9885_clear.png")
const POT_CLOSED_TEX := preload("res://assets/atlases/tower_hidden/ui_9884_pot_closed.png")
const POT_OPEN_TEX := preload("res://assets/atlases/tower_hidden/ui_9884_pot_open.png")

@export var rules: Resource

var manager := TowerManager.new()
var profile: Dictionary = {}
var character_id := "crt_0"
var pot_opened := false
var last_reward: Dictionary = {}
var settlement_result: Dictionary = {}

var _pot_sprite: Sprite2D
var _time_label: Label
var _reward_label: Label
var _status_label: Label
var _open_button: Button
var _confirm_button: Button


func _ready() -> void:
	_pot_sprite = get_node_or_null("PotSprite")
	_time_label = get_node_or_null("ClearTimeLabel")
	_reward_label = get_node_or_null("RewardLabel")
	_status_label = get_node_or_null("StatusLabel")
	_open_button = get_node_or_null("OpenPotButton")
	_confirm_button = get_node_or_null("ConfirmButton")
	var bg := get_node_or_null("Background") as Sprite2D
	if bg != null and bg.texture == null:
		bg.texture = CLEAR_BG_TEX
	if _pot_sprite != null and _pot_sprite.texture == null:
		_pot_sprite.texture = POT_CLOSED_TEX
	if _open_button != null and not _open_button.pressed.is_connected(_on_open_pot_pressed):
		_open_button.pressed.connect(_on_open_pot_pressed)
	if _confirm_button != null and not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)
	if profile.is_empty():
		profile = {
			"progress": {"gold": 0, "clear_cubes": 200, "pama_stones": 0, "tower_clears": 0, "difficulty_level": 2},
			"selection": {"character_id": character_id, "difficulty_id": "expert"},
			"equipment": {},
			"inventory": {},
			"quests": {},
			"cheats": {},
			"settings": {},
		}
	configure(profile, character_id, 0)


func configure(target_profile: Dictionary, char_id: String, clear_msec := 0) -> void:
	profile = target_profile
	character_id = char_id
	manager.ensure_profile_fields(profile)
	pot_opened = false
	last_reward = {}
	if _pot_sprite != null:
		_pot_sprite.texture = POT_CLOSED_TEX
	if _time_label != null:
		_time_label.text = manager.format_clear_time(clear_msec)
	if _reward_label != null:
		_reward_label.text = "点击下方按钮开启征服者袖珍罐（25种稀有奖励）"
	if _status_label != null:
		var naked := manager.is_naked_tower_clear(profile, character_id)
		var clears := int(profile.progress.get("tower_clears", 0))
		_status_label.text = "累计通塔：%d / 30 次 | 当前配置：%s" % [clears, "符合裸装条件" if naked else "未符合裸装条件"]
	if _open_button != null:
		_open_button.disabled = false
	if _confirm_button != null:
		_confirm_button.disabled = false


func open_conqueror_pot(rng_value := -1.0, normal_pick := -1) -> Dictionary:
	if pot_opened:
		return last_reward
	pot_opened = true
	last_reward = manager.roll_conqueror_pot(profile, character_id, rng_value, normal_pick)
	manager.apply_conqueror_pot_reward(profile, last_reward)
	if _pot_sprite != null:
		_pot_sprite.texture = POT_OPEN_TEX
	if _reward_label != null:
		_reward_label.text = "从征服者袖珍罐中获得：%s！" % str(last_reward.get("name", ""))
	if _open_button != null:
		_open_button.disabled = true
	return last_reward


func confirm_settlement() -> Dictionary:
	if not pot_opened:
		open_conqueror_pot()
	settlement_result = manager.complete_tower_clear(profile, character_id)
	if _status_label != null:
		_status_label.text = "已累计通塔 %d 次%s" % [
			int(settlement_result.tower_clears),
			"（解锁裸装通塔任务!）" if bool(settlement_result.daily_3_triggered) else "",
		]
	settled.emit(settlement_result)
	return settlement_result


func _on_open_pot_pressed() -> void:
	open_conqueror_pot()


func _on_confirm_pressed() -> void:
	confirm_settlement()


func to_runtime() -> Dictionary:
	return rules.to_runtime() if rules != null else {"identifier": "root_93", "title": "死亡之塔 CLEAR", "source_root_frame": 93, "non_combat": true}
