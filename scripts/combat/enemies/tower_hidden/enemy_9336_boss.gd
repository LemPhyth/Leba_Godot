extends "res://scripts/combat/enemies/tower_hidden/enemy_ai_controller.gd"
## Enemy 9336: Chief Tuoh (千人大将 图奥) on root_66 (HP 1900) and Tower 16F root_88 (HP 4800).
## Original AS2 (DefineSprite_9330, 9336, 9321, 9329):
## - CD1 (150f): `attack` (9330 f19..83) -> triggers SFX 9320.mp3 at f19, super armor f29..83
## - CD2 (255f): `melee`  (9330 f85..140) -> triggers SFX 9327.mp3 at f86, screen shake f112..117, knockdown f112..130
## - CD3 (270f): `ranged` (9330 f141..215) -> spawns wave 9329 at f174 triggering SFX 9328.mp3
## - Death (9321 f1..11): triggers SFX 9320.mp3 at f5 with inPoint=1900 (0.04308s), drops n_2 (왕가)
## - Anti-combo (15/20/25/30): lightning defense counter ("번개방어")

const SFX_9320_PATH := "res://assets/audio/tower_hidden/9320.mp3"
const SFX_9327_PATH := "res://assets/audio/tower_hidden/9327.mp3"
const SFX_9328_PATH := "res://assets/audio/tower_hidden/9328.mp3"
const WAVE_SCENE_PATH := "res://scenes/effects/tower_hidden/fx_9329_wave.tscn"
const DEATH_9320_INPOINT_SEC := 1900.0 / 44100.0

var _wave_spawned_serial := -1
var _sfx_fired_keys: Dictionary = {}


func _on_bound() -> void:
	source_enemy_id = 9336
	boss_name = "千人大将 图奥"
	chase_speed = 3.0
	melee_range = 105.0
	ranged_range = 290.0
	player_hurt_damage = 3.0
	player_knockdown_damage = 15.0
	drop_flag = "n_2"
	cooldown_defs = {
		"cd1": 150,
		"cd2": 255,
		"cd3": 270,
	}
	super_armor_actions = ["attack", "melee"]
	_wave_spawned_serial = -1
	_sfx_fired_keys.clear()


func _decide_and_step(player: Node2D, tick: int, context: Dictionary) -> Dictionary:
	# Handle mid-action authentic SWF frame triggers (SFX 9320/9327/9328 & wave 9329 & shake)
	if actor.state == "attack" and actor.source_frame == 19:
		_fire_once("attack_9320", func() -> void:
			_play_audio_stream(SFX_9320_PATH, "sfx_9320", 0.0)
		)
	elif actor.state == "melee":
		if actor.source_frame == 86:
			_fire_once("melee_9327", func() -> void:
				_play_audio_stream(SFX_9327_PATH, "sfx_9327", 0.0)
			)
		elif actor.source_frame >= 112 and actor.source_frame <= 117:
			_emit_boss_event("screen_shake", {"axis": "y", "frame": actor.source_frame})
	elif actor.state == "ranged" and actor.source_frame >= 174 and _wave_spawned_serial != actor.action_serial:
		_wave_spawned_serial = actor.action_serial
		_play_audio_stream(SFX_9328_PATH, "sfx_9328", 0.0)
		_request_effect(WAVE_SCENE_PATH, actor.position + Vector2(actor.facing * 52.0, -30.0), actor.facing, {"damage": 15.0, "sfx": "sfx_9328"})

	if not is_instance_valid(player) or actor.state not in ["idle", "move"]:
		return {"action": actor.state, "frame": actor.source_frame}

	var dist := absf(player.position.x - actor.position.x)
	if dist <= melee_range and is_cooldown_ready("cd2"):
		start_cooldown("cd2")
		actor.set_action("melee")
		_play_audio_stream(SFX_9327_PATH, "sfx_9327", 0.0)
		return {"action": "melee", "cooldown": "cd2"}
	if dist <= melee_range and is_cooldown_ready("cd1"):
		start_cooldown("cd1")
		actor.set_action("attack")
		_play_audio_stream(SFX_9320_PATH, "sfx_9320", 0.0)
		return {"action": "attack", "cooldown": "cd1"}
	if dist <= ranged_range and is_cooldown_ready("cd3"):
		start_cooldown("cd3")
		actor.set_action("ranged")
		return {"action": "ranged", "cooldown": "cd3"}
	return super._decide_and_step(player, tick, context)


func _on_combo_threshold(combo_value: int, player: Node2D, tick: int) -> void:
	super._on_combo_threshold(combo_value, player, tick)
	_emit_boss_event("lightning_defense", {"combo": combo_value, "pos_x": actor.position.x, "tick": tick})


func _on_death_triggered() -> void:
	_play_audio_stream(SFX_9320_PATH, "sfx_9320_death", DEATH_9320_INPOINT_SEC)
	super._on_death_triggered()


func _fire_once(tag: String, fn: Callable) -> void:
	var key := "%s_%d" % [tag, actor.action_serial]
	if _sfx_fired_keys.has(key):
		return
	_sfx_fired_keys[key] = true
	fn.call()
