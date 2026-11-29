class_name Root71EndingController
extends Node2D
## Stage 10 Three Endings, Credits Roll & Stage 10 Clear Settlement (DefineSprite_9614).
## 1:1 authentic restoration:
## - Phase 0 (all_clear): ALL STAGE CLEAR banner (9569) over black curtain.
## - Phase 1 (ending_card): DefineSprite_9588 frame 1 (悲剧结局) / 2 (普通结局) / 3 (隐藏结局).
## - Phase 2 (credits): Rolling credits 9598 + BGM 9599.mp3 + Skip button.
## - Phase 3 (clear_settlement): Stage 10 Clear panel (9614 f273) + Pama Stones (9607 f1/2/3)
##   + Slayer & Tower of Death Unlock Notice (9613 f2) + Awakening Quest / Daily 4 settlement.

signal ending_finished(settlement: Dictionary)

const BGM_ENDING := preload("res://assets/audio/stages_late/9599.mp3")
const ANIM_ALL_CLEAR := preload("res://generated/animations/stages_late/ending_all_clear_9569.tres")
const ANIM_CARDS := preload("res://generated/animations/stages_late/ending_cards_9588.tres")
const ANIM_CREDITS := preload("res://generated/animations/stages_late/ending_credits_9598.tres")
const ANIM_CLEAR_PANEL := preload("res://generated/animations/stages_late/ending_clear_panel_9614.tres")
const ANIM_PAMA := preload("res://generated/animations/stages_late/ending_pama_9607.tres")
const ANIM_UNLOCK := preload("res://generated/animations/stages_late/ending_unlock_9613.tres")

@export var rules: Resource
@export_enum("Tragic:0", "Normal:1", "Hidden:2") var ending_type := 1
@export var difficulty_nan := 2
@export var character_crt := 0
@export var start_phase := "clear_settlement"  # "all_clear", "ending_card", "credits", "clear_settlement"

var current_phase := "ending_card"
var settlement: Dictionary = {}
var credits_scroll_y := 420.0

@onready var bgm_player: AudioStreamPlayer = get_node_or_null("BgmPlayer")
@onready var all_clear_sprite: Node2D = get_node_or_null("AllClearBanner")
@onready var ending_card_sprite: Node2D = get_node_or_null("EndingCard")
@onready var credits_sprite: Node2D = get_node_or_null("CreditsRoll")
@onready var clear_panel_sprite: Node2D = get_node_or_null("ClearPanel")
@onready var pama_sprite: Node2D = get_node_or_null("PamaBadge")
@onready var unlock_sprite: Node2D = get_node_or_null("UnlockNotice")
@onready var summary_label: Label = get_node_or_null("CanvasLayer/Overlay/SummaryLabel")
@onready var ending_badge_label: Label = get_node_or_null("CanvasLayer/Overlay/EndingBadge")


func _ready() -> void:
	_apply_cli_overrides()
	configure_ending({
		"ending_type": ending_type,
		"difficulty_nan": difficulty_nan,
		"crt": character_crt,
		"avatar_id": 1,
		"weapon_id": 0,
		"necklace_id": 0,
		"bracelet_id": 0,
		"ring_id": 0,
	}, start_phase)


func _apply_cli_overrides() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--ending="):
			ending_type = clampi(int(arg.trim_prefix("--ending=")), 0, 2)
		elif arg.begins_with("--phase="):
			start_phase = arg.trim_prefix("--phase=")
		elif arg.begins_with("--nan="):
			difficulty_nan = clampi(int(arg.trim_prefix("--nan=")), 0, 4)


func configure_ending(profile: Dictionary, phase: String = "ending_card") -> Dictionary:
	ending_type = clampi(int(profile.get("ending_type", ending_type)), 0, 2)
	difficulty_nan = clampi(int(profile.get("difficulty_nan", difficulty_nan)), 0, 4)
	character_crt = clampi(int(profile.get("crt", character_crt)), 0, 5)
	settlement = LateStageCoordinator.compute_stage10_settlement(profile, ending_type)

	if all_clear_sprite != null:
		all_clear_sprite.set("source_animation", ANIM_ALL_CLEAR)
		all_clear_sprite.call("set_source_frame", 1)
	if ending_card_sprite != null:
		ending_card_sprite.set("source_animation", ANIM_CARDS)
		ending_card_sprite.call("set_source_frame", ending_type + 1)
	if credits_sprite != null:
		credits_sprite.set("source_animation", ANIM_CREDITS)
		credits_sprite.call("set_source_frame", 1)
	if clear_panel_sprite != null:
		clear_panel_sprite.set("source_animation", ANIM_CLEAR_PANEL)
		clear_panel_sprite.call("set_source_frame", 273)
	if pama_sprite != null:
		pama_sprite.set("source_animation", ANIM_PAMA)
		pama_sprite.call("set_source_frame", int(settlement.get("pama_display_frame", 1)))
	if unlock_sprite != null:
		unlock_sprite.set("source_animation", ANIM_UNLOCK)
		unlock_sprite.call("set_source_frame", 2)

	if bgm_player != null:
		bgm_player.stream = BGM_ENDING
		var muted := "--mute-audio" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless"
		if not muted and not bgm_player.playing:
			bgm_player.play()

	set_phase(phase)
	return settlement


func _exit_tree() -> void:
	if bgm_player != null:
		bgm_player.stop()
		bgm_player.stream = null


func set_phase(phase: String) -> void:
	current_phase = phase
	var show_all_clear := phase in ["all_clear", "ending_card"]
	var show_card := phase == "ending_card"
	var show_credits := phase == "credits"
	var show_clear := phase == "clear_settlement"

	if all_clear_sprite != null:
		all_clear_sprite.visible = show_all_clear
		all_clear_sprite.position = Vector2(275.0, 170.0)
	if ending_card_sprite != null:
		ending_card_sprite.visible = show_card
	if credits_sprite != null:
		credits_sprite.visible = show_credits
		if show_credits:
			credits_scroll_y = 420.0
			credits_sprite.position.y = credits_scroll_y
	if clear_panel_sprite != null:
		clear_panel_sprite.visible = show_clear
	if pama_sprite != null:
		pama_sprite.visible = show_clear
	if unlock_sprite != null:
		unlock_sprite.visible = show_clear and bool(settlement.get("unlock_slayer", false))

	if ending_badge_label != null:
		ending_badge_label.visible = show_clear
		ending_badge_label.text = "%s — %s" % [str(settlement.get("ending_title", "")), str(settlement.get("ending_subtitle", ""))]
	if summary_label != null:
		summary_label.visible = show_clear
		var parts: PackedStringArray = PackedStringArray()
		parts.append("泰拉石+%d" % int(settlement.get("pama_gain", 2)))
		if bool(settlement.get("unlock_slayer", false)) and bool(settlement.get("unlock_tower_of_death", false)):
			parts.append("解锁Slayer/死亡之塔")
		elif bool(settlement.get("unlock_slayer", false)):
			parts.append("解锁Slayer")
		var aw := str(settlement.get("awakening_quest_unlocked", ""))
		if not aw.is_empty():
			parts.append("觉醒任务一阶段")
		var dq4 := int(settlement.get("daily_quest_4_completed", 0))
		if dq4 > 0:
			parts.append("每日任务4达成")
		summary_label.text = " | ".join(parts)


func skip_to_clear_settlement() -> void:
	set_phase("clear_settlement")
	ending_finished.emit(settlement)


func _process(delta: float) -> void:
	if current_phase == "credits" and credits_sprite != null:
		credits_scroll_y -= 48.0 * delta
		credits_sprite.position.y = credits_scroll_y
		if credits_scroll_y < -2300.0:
			skip_to_clear_settlement()


func to_runtime() -> Dictionary:
	var row: Dictionary = rules.to_runtime() if rules != null and rules.has_method("to_runtime") else {"identifier": "root_71", "title": "Stage 10 - 三大结局与通关结算", "source_root_frame": 71}
	row["ending_screen"] = true
	row["non_combat"] = true
	return row
