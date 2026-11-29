class_name AvatarSwapper
extends Node
## Runtime lossless avatar & Jar Head visual swapper for crt_0..crt_4.
## Mirrors Crt5Controller.refresh_equipment_visuals(bonuses: Dictionary) so Battle
## can drive all characters uniformly without mutating base character definitions.

const AVATAR_ANIM_DIR := "res://generated/animations/avatars/"
const SUPPORTED_CRTS := [0, 1, 2, 3, 4]
const JAR_HEAD_SLOTS := {
	0: 3,
	1: 5,
	2: 5,
	3: 5,
	4: 5,
}
const CRT0_LEGACY_MAP := {
	"player_idle": "idle",
	"player_move": "move",
	"player_basic": "basic",
	"player_skill": "skill",
	"player_hit": "hit",
}

static var _tres_cache: Dictionary = {}

var actor: Node2D
var assets: Dictionary = {}
var _crt_index: int = -1
var _active_avatar_id: int = 1
var _base_animations: Dictionary = {}
var _swapped_actions: PackedStringArray = PackedStringArray()


static func jar_head_slot_for(crt_index: int) -> int:
	return int(JAR_HEAD_SLOTS.get(crt_index, 5))


static func is_jar_head_slot(crt_index: int, avatar_slot: int) -> bool:
	return avatar_slot == jar_head_slot_for(crt_index)


static func base_suffix_for(crt_index: int, base_anim: String) -> String:
	if base_anim.is_empty():
		return ""
	if crt_index == 0 and CRT0_LEGACY_MAP.has(base_anim):
		return str(CRT0_LEGACY_MAP[base_anim])
	var prefix := "crt%d_" % crt_index
	if base_anim.begins_with(prefix):
		return base_anim.trim_prefix(prefix)
	return ""


static func resolve_avatar_anim_key(crt_index: int, base_anim: String, avatar_slot: int) -> String:
	if avatar_slot <= 1:
		return base_anim
	var suffix := base_suffix_for(crt_index, base_anim)
	if suffix.is_empty():
		return ""
	return "crt%d_av%d_%s" % [crt_index, avatar_slot, suffix]


static func load_avatar_animation(anim_key: String, assets_catalog: Dictionary = {}) -> Dictionary:
	if anim_key.is_empty():
		return {}
	var anims: Variant = assets_catalog.get("animations", null)
	if anims is Dictionary and (anims as Dictionary).has(anim_key):
		return (anims as Dictionary)[anim_key] as Dictionary
	if _tres_cache.has(anim_key):
		return _tres_cache[anim_key] as Dictionary
	var tres_path := AVATAR_ANIM_DIR + anim_key + ".tres"
	if not ResourceLoader.exists(tres_path):
		return {}
	var res := ResourceLoader.load(tres_path)
	if res == null or not res.has_method("to_runtime"):
		return {}
	var runtime_dict: Dictionary = res.to_runtime()
	if runtime_dict.get("frames", []).is_empty():
		return {}
	_tres_cache[anim_key] = runtime_dict
	return runtime_dict


static func clear_cache() -> void:
	_tres_cache.clear()


func bind(actor_node: Node2D, assets_catalog: Dictionary = {}) -> void:
	actor = actor_node
	assets = assets_catalog if not assets_catalog.is_empty() else (actor.assets if is_instance_valid(actor) and actor.assets is Dictionary else {})
	_active_avatar_id = 1
	_base_animations.clear()
	_swapped_actions = PackedStringArray()
	_crt_index = -1
	if not is_instance_valid(actor) or not (actor.definition is Dictionary):
		return
	_crt_index = int(actor.definition.get("source_crt", -1))
	var actions: Variant = actor.definition.get("actions", {})
	if actions is Dictionary:
		for act_key: String in actions:
			var act: Variant = actions[act_key]
			if act is Dictionary:
				_base_animations[act_key] = str(act.get("animation", ""))


func refresh_equipment_visuals(bonuses: Dictionary) -> bool:
	var want_slot := int(bonuses.get("visual_avatar_id", bonuses.get("avatar_id", 1)))
	return apply_avatar(want_slot)


func apply_avatar(avatar_slot: int) -> bool:
	if not is_instance_valid(actor) or _crt_index not in SUPPORTED_CRTS:
		return false
	var target_slot := clampi(avatar_slot, 1, 6)
	var actions: Variant = actor.definition.get("actions", {})
	if not (actions is Dictionary):
		return false
	if _base_animations.is_empty():
		for act_key: String in actions:
			if actions[act_key] is Dictionary:
				_base_animations[act_key] = str(actions[act_key].get("animation", ""))

	var actor_anims: Variant = actor.assets.get("animations", null) if actor.assets is Dictionary else null
	var cat_anims: Variant = assets.get("animations", null) if assets is Dictionary else null
	var swapped: PackedStringArray = PackedStringArray()

	for act_key: String in _base_animations:
		if not actions.has(act_key) or not (actions[act_key] is Dictionary):
			continue
		var act: Dictionary = actions[act_key]
		var base_anim: String = str(_base_animations[act_key])
		if target_slot <= 1:
			act["animation"] = base_anim
			continue
		var av_key := resolve_avatar_anim_key(_crt_index, base_anim, target_slot)
		var av_data := load_avatar_animation(av_key, assets)
		if not av_data.is_empty():
			if actor_anims is Dictionary and not (actor_anims as Dictionary).has(av_key):
				(actor_anims as Dictionary)[av_key] = av_data
			if cat_anims is Dictionary and not (cat_anims as Dictionary).has(av_key):
				(cat_anims as Dictionary)[av_key] = av_data
			act["animation"] = av_key
			swapped.append(act_key)
		else:
			# Fallback losslessly to original base animation for actions without avatar overrides.
			act["animation"] = base_anim

	_active_avatar_id = target_slot
	_swapped_actions = swapped
	_refresh_active_visual()
	return target_slot == 1 or not swapped.is_empty()


func apply_jar_head() -> bool:
	if _crt_index not in SUPPORTED_CRTS:
		return false
	return apply_avatar(jar_head_slot_for(_crt_index))


func restore_default() -> bool:
	return apply_avatar(1)


func current_avatar_id() -> int:
	return _active_avatar_id


func is_jar_head() -> bool:
	return _crt_index in SUPPORTED_CRTS and is_jar_head_slot(_crt_index, _active_avatar_id)


func get_swapped_actions() -> PackedStringArray:
	return _swapped_actions


func get_swapped_action_count() -> int:
	return _swapped_actions.size()


func _refresh_active_visual() -> void:
	if not is_instance_valid(actor) or not is_instance_valid(actor.visual):
		return
	var cur_act: Variant = actor.definition.get("actions", {}).get(actor.state, null)
	if not (cur_act is Dictionary):
		return
	var cur_anim_key := str((cur_act as Dictionary).get("animation", ""))
	if cur_anim_key.is_empty():
		return
	var anim_data: Dictionary = {}
	if actor.assets is Dictionary and actor.assets.get("animations", {}) is Dictionary:
		anim_data = actor.assets.animations.get(cur_anim_key, {})
	if anim_data.is_empty():
		anim_data = load_avatar_animation(cur_anim_key, assets)
	if anim_data.is_empty():
		return
	var prev_frame: int = actor.source_frame
	actor.visual.configure(anim_data)
	var has_prev := false
	for fr: Dictionary in anim_data.get("frames", []):
		if int(fr.get("source_frame", -1)) == prev_frame:
			has_prev = true
			break
	if has_prev:
		actor.visual.set_source_frame(prev_frame)
