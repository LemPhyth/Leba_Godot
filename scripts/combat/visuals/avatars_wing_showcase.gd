extends Node2D
## Live visual showcase of crt_0..crt_4 full avatars (av6 Sky Set + Jar Head)
## and 25 Hz 3-frame WingAnimator (act08_wing_f1/f2/f3.png) using real Combatant + AvatarSwapper.

const ContentDB = preload("res://scripts/core/content_db.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const AvatarSwapper = preload("res://scripts/combat/visuals/avatar_swapper.gd")
const WingAnimator = preload("res://scripts/combat/visuals/wing_animator.gd")
const SourceClock = preload("res://scripts/core/source_clock.gd")

const CHAR_SPECS := [
	{"id": "crt_0", "label": "弹药专家", "sky_slot": 6, "jar_label": "罐子头(av3)"},
	{"id": "crt_1", "label": "漫游枪手", "sky_slot": 6, "jar_label": "罐子头(av5)"},
	{"id": "crt_2", "label": "狂战士", "sky_slot": 6, "jar_label": "罐子头(av5)"},
	{"id": "crt_3", "label": "剑魂", "sky_slot": 6, "jar_label": "罐子头(av5)"},
	{"id": "crt_4", "label": "鬼泣", "sky_slot": 6, "jar_label": "罐子头(av5)"},
]
const COL_XS := [58.0, 166.0, 274.0, 382.0, 490.0]

var _db := ContentDB.new()
var _clock := SourceClock.new()
var _actors: Array[Node2D] = []
var _swappers: Array[AvatarSwapper] = []
var _wings: Array[WingAnimator] = []
var _ticks: int = 0

@onready var _status_label: Label = $Overlay/StatusLabel
@onready var _stage_root: Node2D = $Actors


func _ready() -> void:
	if not _db.load_all():
		if _status_label != null:
			_status_label.text = "ContentDB load failed"
		return
	var assets := _db.assets
	var chars := _db.characters

	# Top row: crt_0..crt_4 in av6 4th-gen Sky Set + live 3-frame WingAnimator
	for i in range(CHAR_SPECS.size()):
		var spec: Dictionary = CHAR_SPECS[i]
		var cid := str(spec.id)
		var pos := Vector2(COL_XS[i], 130.0)
		var actor := _spawn_actor(cid, chars[cid], assets, pos)
		var swapper := AvatarSwapper.new()
		actor.add_child(swapper)
		swapper.bind(actor, assets)
		swapper.refresh_equipment_visuals({"avatar_id": int(spec.sky_slot), "visual_avatar_id": int(spec.sky_slot)})
		_swappers.append(swapper)

		var wing := WingAnimator.new()
		wing.use_process_clock = false
		wing.ticks_per_frame = 2
		wing.wing_scale_factor = 0.82
		wing.anchor_offset = Vector2(-4.0, -4.0)
		actor.visual_parent().add_child(wing)
		wing.configure()
		wing.sync_to_actor(actor, {"wing": true, "visual_avatar_id": int(spec.sky_slot)})
		_wings.append(wing)
		_add_caption("%s\n4代天空(av6)+翅膀" % str(spec.label), Vector2(pos.x - 52.0, 184.0))

	# Bottom row: crt_0..crt_4 in Jar Head (crt_0=av3, crt_1..crt_4=av5)
	for i in range(CHAR_SPECS.size()):
		var spec: Dictionary = CHAR_SPECS[i]
		var cid := str(spec.id)
		var pos := Vector2(COL_XS[i], 298.0)
		var actor := _spawn_actor(cid, chars[cid], assets, pos)
		var swapper := AvatarSwapper.new()
		actor.add_child(swapper)
		swapper.bind(actor, assets)
		swapper.apply_jar_head()
		_swappers.append(swapper)
		_add_caption("%s\n%s" % [str(spec.label), str(spec.jar_label)], Vector2(pos.x - 52.0, 353.0))

	_update_status()


func _spawn_actor(char_id: String, char_def: Dictionary, assets: Dictionary, pos: Vector2) -> Node2D:
	var actor := Combatant.new()
	actor.name = "Showcase_%s_%d" % [char_id, _actors.size()]
	actor.position = pos
	actor.scale = Vector2(0.66, 0.66)
	_stage_root.add_child(actor)
	actor.configure(char_id, "player", char_def, assets)
	actor.facing = 1
	actor.ground_y = pos.y
	actor.set_action("idle")
	actor.visual.set_source_frame(1)
	_actors.append(actor)
	return actor


func _add_caption(caption: String, pos: Vector2) -> void:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = Vector2(104.0, 32.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.86, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.95))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.text = caption
	$Overlay.add_child(lbl)


func _process(delta: float) -> void:
	var ticks := _clock.consume(delta)
	if ticks <= 0:
		return
	for _t in range(ticks):
		_ticks += 1
		for wing: WingAnimator in _wings:
			wing.step_tick(1)
		for actor: Node2D in _actors:
			actor.advance_tick()
	_update_status()


func _update_status() -> void:
	if _status_label == null or _wings.is_empty():
		return
	var w := _wings[0]
	_status_label.text = "翅膀 3 帧 25Hz 循环：%s (%d/%d)  |  tick=%d" % [
		w.get_frame_path().get_file(),
		w.get_frame_index() + 1,
		w.get_frame_count(),
		_ticks,
	]
