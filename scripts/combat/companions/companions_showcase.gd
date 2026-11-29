extends Node2D
## Standalone visual verification showcase for the 4 companions, CompanionHud,
## and representative equipment combat effects (550x400 stage layout).

@onready var companion_hud: CompanionHud = $CompanionHud

@onready var asura_node: CompanionEffectNode = $Companions/AsuraNormal
@onready var garder_node: CompanionEffectNode = $Companions/GarderSlash
@onready var esther_node: CompanionEffectNode = $Companions/Esther
@onready var fred_node: CompanionEffectNode = $Companions/HiddenFred

@onready var fx_gaebolg: SourceEffectNode = $Effects/GaebolgPunch
@onready var fx_tombstone: CompanionEffectNode = $Effects/FxTombstone
@onready var fx_lightning: CompanionEffectNode = $Effects/FxLightning
@onready var fx_kalla: CompanionEffectNode = $Effects/FxKallaAura
@onready var fx_sword_wave: CompanionEffectNode = $Effects/FxSwordWaveGugu
@onready var fx_lava: CompanionEffectNode = $Effects/FxLava
@onready var fx_ice_needle: CompanionEffectNode = $Effects/FxIceNeedle
@onready var fx_secret: CompanionEffectNode = $Effects/FxSecretWeaponOverlay

var _tick := 0


func _ready() -> void:
	# Configure all showcase prefabs in standalone mode and seek to expressive action frames
	_init_node(asura_node, 14) # Approaching crimson pillar attack (f18 at tick 4)
	_init_node(garder_node, 355) # Active flaming slashes (f358 at tick 3)
	_init_node(esther_node, 215) # Giant flaming pumpkin meteor (f220 at tick 5)
	_init_fred_showcase()

	# Equipment effects: seek near peak impact frames so every frame shows vivid visuals
	_init_gaebolg_showcase()
	_init_node(fx_tombstone, 4)
	_init_node(fx_lightning, 2)
	_init_node(fx_kalla, 1)
	_init_node(fx_sword_wave, 1)
	_init_node(fx_lava, 1)
	_init_node(fx_ice_needle, 5)
	_init_node(fx_secret, 11)

	_sync_hud_demo(0)


func _init_node(node: CompanionEffectNode, start_at: int) -> void:
	if node == null:
		return
	node.configure_standalone(1)
	node.current_frame = start_at
	node.step_tick_standalone()


func _init_fred_showcase() -> void:
	if fred_node == null:
		return
	fred_node.configure_standalone(1)
	fred_node.current_frame = 9 # Standing with secret blade; enters blade storm at tick 9->18
	fred_node.step_tick_standalone()


func _init_gaebolg_showcase() -> void:
	if fx_gaebolg == null:
		return
	var vis := fx_gaebolg.get_node_or_null("Visual")
	if vis != null and vis.has_method("set_source_frame"):
		vis.set_source_frame(28)


func _sync_hud_demo(step_count: int) -> void:
	if companion_hud == null:
		return
	var cd1 := maxi(0, 560 - step_count * 12)
	var cd2 := maxi(0, 320 - step_count * 10)
	companion_hud.sync_from_manager({
		"mage_mode": 0 if step_count < 20 else 1,
		"slots": {
			1: {"unlocked": true, "cooldown_ticks": cd1, "cooldown_ratio": float(cd1) / 800.0},
			2: {"unlocked": true, "cooldown_ticks": cd2, "cooldown_ratio": float(cd2) / 785.0},
			3: {"unlocked": true, "cooldown_ticks": 0, "cooldown_ratio": 0.0, "used_this_stage": false},
			4: {"unlocked": true, "cooldown_ticks": 0, "cooldown_ratio": 0.0, "used_this_stage": false},
		},
	})


func _process(_delta: float) -> void:
	_tick += 1
	_advance_looping(asura_node, 14, 38)
	_advance_looping(garder_node, 355, 405)
	_advance_looping(esther_node, 212, 234)
	_advance_fred()

	if fx_gaebolg != null:
		var vis := fx_gaebolg.get_node_or_null("Visual")
		if vis != null and vis.has_method("set_source_frame"):
			vis.set_source_frame(26 + (_tick % 24))

	_advance_looping(fx_tombstone, 1, 20)
	_advance_looping(fx_lightning, 1, 13)
	_advance_looping(fx_kalla, 1, 9)
	if fx_kalla != null:
		var kf := fx_kalla.get_node_or_null("KallaFlame")
		if kf != null and kf.has_method("set_source_frame") and not kf.definition.is_empty():
			var frames: Array = kf.definition.get("frames", [])
			if not frames.is_empty():
				kf.set_source_frame(int(frames[_tick % frames.size()].source_frame))
	_advance_looping(fx_sword_wave, 1, 12)
	_advance_looping(fx_lava, 1, 13)
	_advance_looping(fx_ice_needle, 1, 22)
	_sync_hud_demo(_tick)


func _advance_looping(node: CompanionEffectNode, lo: int, hi: int) -> void:
	if node == null:
		return
	if node.finished or node.current_frame > hi:
		node.finished = false
		node.current_frame = lo
	node.step_tick_standalone()


func _advance_fred() -> void:
	if fred_node == null:
		return
	if _tick == 16:
		# Jump directly into Fred's iconic blade storm peak for mid-frame showcase verification
		fred_node.current_frame = 18
		fred_node.step_tick_standalone()
		fred_node._storm_frame = 96
		fred_node.step_tick_standalone()
		return
	if fred_node.finished:
		fred_node.configure_standalone(1)
		fred_node.current_frame = 9
	fred_node.step_tick_standalone()
