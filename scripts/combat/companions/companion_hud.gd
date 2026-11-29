class_name CompanionHud
extends Control
## Independent 4-slot companion cooldown HUD (keys 1..4).
## Uses original Flash icon crops (7576, 8137, 8631 f1/f3, 10032 f1) and live cooldown sweeps.

const TEX_ASURA := preload("res://assets/atlases/companions/comp_icon_asura.png")
const TEX_GARDER := preload("res://assets/atlases/companions/comp_icon_garder.png")
const TEX_ESTHER := preload("res://assets/atlases/companions/comp_icon_esther.png")
const TEX_LEONA := preload("res://assets/atlases/companions/comp_icon_leona.png")
const TEX_FRED := preload("res://assets/atlases/companions/comp_icon_fred.png")

@export var show_locked_dimmed := false

var _slot_nodes: Dictionary = {}


func _ready() -> void:
	_slot_nodes = {
		1: get_node_or_null("Slot1"),
		2: get_node_or_null("Slot2"),
		3: get_node_or_null("Slot3"),
		4: get_node_or_null("Slot4"),
	}
	_apply_default_textures()


func _apply_default_textures() -> void:
	_set_slot_texture(1, TEX_ASURA)
	_set_slot_texture(2, TEX_GARDER)
	_set_slot_texture(3, TEX_ESTHER)
	_set_slot_texture(4, TEX_FRED)


func _set_slot_texture(slot: int, tex: Texture2D) -> void:
	var root: Control = _slot_nodes.get(slot) as Control
	if root == null:
		return
	var icon := root.get_node_or_null("Icon") as TextureRect
	if icon != null:
		icon.texture = tex


func sync_from_manager(snap: Dictionary) -> void:
	var slots: Dictionary = snap.get("slots", {})
	var mage_mode := int(snap.get("mage_mode", 0))
	_set_slot_texture(3, TEX_LEONA if mage_mode == 1 else TEX_ESTHER)

	for slot in [1, 2, 3, 4]:
		var root: Control = _slot_nodes.get(slot) as Control
		if root == null:
			continue
		var info: Dictionary = slots.get(slot, slots.get(str(slot), {}))
		var is_unlocked := bool(info.get("unlocked", false))
		root.visible = is_unlocked or show_locked_dimmed
		root.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_unlocked else Color(0.45, 0.45, 0.45, 0.65)

		var ratio := clampf(float(info.get("cooldown_ratio", 0.0)), 0.0, 1.0)
		var mask := root.get_node_or_null("CooldownMask") as ColorRect
		if mask != null:
			var full_h := root.size.y if root.size.y > 0.0 else 27.0
			mask.visible = ratio > 0.001
			mask.position.y = full_h * (1.0 - ratio)
			mask.size.y = full_h * ratio

		var cd_label := root.get_node_or_null("CooldownLabel") as Label
		if cd_label != null:
			var rem_ticks := int(info.get("cooldown_ticks", 0))
			if rem_ticks > 0:
				cd_label.text = "%d" % int(ceil(float(rem_ticks) / 25.0))
				cd_label.visible = true
			elif bool(info.get("used_this_stage", false)) and ratio > 0.5:
				cd_label.text = "X"
				cd_label.visible = true
			else:
				cd_label.text = ""
				cd_label.visible = false
