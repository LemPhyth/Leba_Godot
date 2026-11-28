extends SceneTree
## ACT07 CRT5 Launcher actions, scene-first authoring structure, overlays, buff and input tests.
const Database = preload("res://scripts/core/content_db.gd")
const Session = preload("res://scripts/core/game_session.gd")
const Save = preload("res://scripts/services/save_store.gd")
const Audio = preload("res://scripts/services/audio_director.gd")
const Battle = preload("res://scripts/combat/battle.gd")

var db := Database.new()
var audio: Node
var checks: Array[Dictionary] = []
var audio_errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func _make_battle() -> Node2D:
	var session := Session.new()
	session.profile = Save.new("user://act07_actions_unused.json").default_profile()
	session.select_mode("training")
	session.select_character("crt_5")
	session.profile.progress.clear_cubes = 200
	var b := Battle.new()
	b.manual_clock = true
	b.set_physics_process(false)
	root.add_child(b)
	b.setup(db, session, audio, "root_41")
	b.enemies[0].hp = 50000.0
	b.enemies[0].definition.max_hp = 50000.0
	b.step({})
	b.step({})
	return b


func _close(b: Node2D) -> void:
	if is_instance_valid(b):
		b.get_parent().remove_child(b)
		b.free()


func _key(key: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"key_events": [{key: true}]}
	d.merge(extra, true)
	return d


func _run() -> void:
	var loaded := db.load_all()
	_check("database loads with CRT5 enabled", loaded and db.characters.has("crt_5") and bool(db.characters.crt_5.enabled), db.issues)
	audio = Audio.new()
	root.add_child(audio)
	audio.error_reported.connect(func(msg: String) -> void: audio_errors.append(msg))
	_check("audio director configures with CRT5 SFX", audio.configure(db.assets.audio), audio.last_error)

	# 1. Verify scene-first authoring hierarchy in res://scenes/actors/crt5.tscn
	var actor_scene := load("res://scenes/actors/crt5.tscn") as PackedScene
	_check("crt5.tscn exists and loads", actor_scene != null)
	if actor_scene != null:
		var preview := actor_scene.instantiate()
		var ov := preview.get_node_or_null("AuthorOffset/Overlays")
		var sp := preview.get_node_or_null("AuthorOffset/SpawnPoints")
		var ctrl := preview.get_node_or_null("Controller")
		var expected_overlays := ["BuffTimer", "GatlingMuzzle", "JumpRise", "JumpAir", "FlameDust", "LaserChargeFx", "ExtruderChargeFx"]
		var expected_spawns := ["Muzzle", "CannonballOrigin", "SteyrOrigin", "LaserChargedOrigin", "QuantumPrimary", "QuantumTwin", "ExtruderOrigin", "SatelliteOrigin", "FlameEndOrigin", "SlideDustOrigin"]
		_check("crt5.tscn has all 7 authorable Overlay SourceSprite nodes", ov != null and expected_overlays.all(func(n: String) -> bool: return ov.has_node(n)))
		_check("crt5.tscn has all 10 authorable Marker2D SpawnPoints", sp != null and expected_spawns.all(func(n: String) -> bool: return sp.get_node_or_null(n) is Marker2D))
		_check("crt5.tscn has Crt5Controller with all 21 PackedScene prefabs", ctrl != null and ctrl.cannonball_scene != null and ctrl.steyr_rocket_scene != null and ctrl.steyr_sticky_scene != null and ctrl.gatling_bullet_scene != null and ctrl.gatling_bullet_diag_scene != null and ctrl.flame_end_scene != null and ctrl.ice_end_scene != null and ctrl.fire_hit_fx_scene != null and ctrl.laser_normal_scene != null and ctrl.laser_charged_scene != null and ctrl.laser_dust_scene != null and ctrl.stinger_far_scene != null and ctrl.stinger_near_scene != null and ctrl.quantum_bomb_scene != null and ctrl.extruder_orb_scene != null and ctrl.satellite_caller_scene != null and ctrl.satellite_beam_scene != null and ctrl.gaebolg_punch_scene != null and ctrl.slide_dust_right_scene != null and ctrl.slide_dust_left_scene != null and ctrl.awakening_cutin_scene != null)
		preview.free()

	# 2. All 26 actions registered
	var expected_actions := ["idle", "move", "basic", "basic2", "skill_z", "move_z", "skill_f", "skill_s", "skill_d", "skill_g", "skill_h", "skill_w", "skill_q", "skill_v", "backstep", "skill_a", "hit", "knockdown", "fallen", "dead", "skill_e", "skill_r", "jump", "skill_t", "skill_y", "skill_space"]
	_check("all 26 CRT5 actions exist", expected_actions.all(func(a: String) -> bool: return db.characters.crt_5.actions.has(a)), db.characters.crt_5.actions.size())

	# 3. Movement speed (8.5/tick) and basic -> basic2 combo
	var b := _make_battle()
	var x0: float = b.player.position.x
	b.step({"right": true, "axis": 1.0})
	_check("CRT5 moves 8.5px per tick", is_equal_approx(b.player.position.x - x0, 8.5), b.player.position.x - x0)
	_check("CRT5 idle/move hurt_rect is non-empty (6407 stops at frame 1)", b.player.hurt_rect().has_area(), b.player.hurt_rect())
	b.step(_key("attack"))
	_check("X starts basic (6591)", b.player.state == "basic" and b.player.parent_frame == 182, b.player.state)
	for _i in range(18):
		b.step({})
	b.step(_key("attack"))
	_check("X on basic f18..27 combos into basic2 (6592)", b.player.state == "basic2" and b.player.parent_frame == 183, b.player.state)
	_close(b)

	# 4. Z launcher + z_interval + move_z slide + backstep i-frames
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 55.0
	b.step(_key("skill_z"))
	_check("Z starts skill_z (6594)", b.player.state == "skill_z")
	var z_lifted := false
	for _i in range(14):
		b.step({})
		if b.enemies[0].airborne:
			z_lifted = true
	_check("skill_z launches enemy and starts z_interval", z_lifted and b._z_interval_active)
	b.step({"right": true, "axis": 1.0})
	b.step(_key("skill_z", {"right": true, "axis": 1.0}))
	_check("move + Z starts move_z slide (6595)", b.player.state == "move_z")
	var spawned_dust := false
	for _i in range(24):
		b.step({})
		if "slide_dust_right" in b.snapshot().crt5.effect_kinds:
			spawned_dust = true
	_check("move_z spawns slide dust on f11 and returns idle", spawned_dust and b.player.state == "idle")
	b.step(_key("down"))
	_check("Down starts backstep (6672) with i-frames on f1..9", b.player.state == "backstep" and not b.player.hurt_rect().has_area())
	for _i in range(13):
		b.step({})
	_check("backstep returns to idle with solid hurt_rect", b.player.state == "idle" and b.player.hurt_rect().has_area())
	_close(b)

	# 5. Inspector-editable Marker2D SpawnPoint actually moves spawned effect
	b = _make_battle()
	var custom_marker := b.player.get_node("AuthorOffset/SpawnPoints/QuantumPrimary") as Marker2D
	custom_marker.position = Vector2(180.0, -12.0)
	var px: float = b.player.position.x
	var py: float = b.player.position.y
	b.step(_key("skill_r", {"held_r": true}))
	for _i in range(4):
		b.step({"held_r": true})
	var q_eff: Node2D = null
	for eff in b.controller._active_effects:
		if eff.effect_kind == "quantum_bomb":
			q_eff = eff
	_check("editing Marker2D SpawnPoints/QuantumPrimary moves spawned prefab", q_eff != null and q_eff.position.is_equal_approx(Vector2(px + 180.0, py - 12.0)), q_eff.position if q_eff != null else Vector2.ZERO)
	_close(b)

	# 6. Skill D Gatling: overlay + diagonal switch + C-cancel + marker bonus +5
	b = _make_battle()
	b.step(_key("skill"))
	_check("D starts skill_d (6610)", b.player.state == "skill_d")
	for _i in range(7):
		b.step({})
	var gm: Node2D = b.controller.get_overlay("GatlingMuzzle")
	_check("Gatling f7 hides base Visual and shows GatlingMuzzle overlay", not b.player.visual.visible and gm != null and gm.visible)
	_check("Gatling active grants +5 marker_bonus", is_equal_approx(b.controller.marker_bonus(b.enemies[0], 10), 5.0))
	b.step({"up": true})
	_check("holding UP switches Gatling to diagonal", bool(b.snapshot().crt5.gatling_diagonal))
	b.step(_key("jump"))
	_check("C cancels Gatling back to idle and restores Visual", b.player.state == "idle" and b.player.visual.visible and not gm.visible)
	_close(b)

	# 7. Q Miracle Vision buff: timer + marker bonus (+8 / +15) + concentrated_fire CD cuts
	b = _make_battle()
	b.step(_key("skill_q"))
	for _i in range(25):
		b.step({})
	var snap: Dictionary = b.snapshot().crt5
	_check("Q activates Miracle Vision buff & concentrated_fire", bool(snap.buff_active) and int(snap.concentrated_fire) == 1 and b.controller.get_overlay("BuffTimer").visible, snap)
	_check("Miracle Vision grants +8 marker_bonus before f554", is_equal_approx(b.controller.marker_bonus(b.enemies[0], 1), 8.0))
	b.controller.buff_frame = 556
	_check("Miracle Vision grants +15 marker_bonus on f554..566", is_equal_approx(b.controller.marker_bonus(b.enemies[0], 1), 15.0))
	b.controller.buff_frame = 20
	b.step(_key("load_f"))
	_check("concentrated_fire reduces skill_f CD to 81", int(b.player.cooldowns.get("load_f", 0)) == 81, b.player.cooldowns)
	_close(b)

	# 8. G/H hold vs early release, H walk + FlameDust overlay, W normal vs charged vs buff instant-charge
	b = _make_battle()
	b.step(_key("load_g", {"held_g": true}))
	for _i in range(11):
		b.step({"held_g": true})
	b.step({}) # release G at f12..15 -> flame_end + idle
	_check("G early release spawns flame_end and returns idle", b.player.state == "idle" and "flame_end" in b.snapshot().crt5.effect_kinds, b.snapshot().crt5)
	b.step(_key("load_h", {"held_h": true}))
	for _i in range(17):
		b.step({"held_h": true})
	var hx0: float = b.player.position.x
	b.step({"held_h": true, "right": true})
	var dust: Node2D = b.controller.get_overlay("FlameDust")
	_check("H allows walking ±3 during spray and displays FlameDust overlay", is_equal_approx(b.player.position.x - hx0, 3.0) and dust != null and dust.visible)
	b.step({}) # release H during f16..80 -> idle
	_check("H release returns idle and hides FlameDust", b.player.state == "idle" and not dust.visible)
	_close(b)

	# W Laser: early release -> f68 normal, hold -> f25 charge + LaserChargeFx -> release -> f26 charged
	b = _make_battle()
	b.step(_key("skill_w"))
	for _i in range(12):
		b.step({})
	_check("W early release branches to f68 normal laser", b.player.state == "skill_w" and b.player.source_frame >= 68, b.player.source_frame)
	_close(b)

	b = _make_battle()
	b.step(_key("skill_w", {"held_w": true}))
	for _i in range(26):
		b.step({"held_w": true})
	var lc: Node2D = b.controller.get_overlay("LaserChargeFx")
	_check("W hold stops at f25 and shows LaserChargeFx", b.player.state == "skill_w" and b.player.source_frame == 25 and lc != null and lc.visible)
	b.step({})
	_check("W release from f25 fires charged laser", b.player.source_frame >= 26 and "laser_charged" in b.snapshot().crt5.effect_kinds, b.snapshot().crt5)
	_close(b)

	# 9. V BBQ grab whiff (f14) vs grab hit (f15..71)
	b = _make_battle()
	b.enemies[0].position.x = 500.0
	b.step(_key("skill_v"))
	for _i in range(16):
		b.step({})
	_check("V whiff returns idle on f14 without setting zab", b.player.state == "idle" and b.zab.is_empty())
	_close(b)

	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 50.0
	var hp_before: float = b.enemies[0].hp
	b.step(_key("skill_v"))
	var grabbed := false
	var saw_pren := false
	for _i in range(80):
		b.step({})
		if not b.zab.is_empty():
			grabbed = true
		if b.pren == 2:
			saw_pren = true
	_check("V grab latches target, sets pren=2, deals damage, and cleanly releases", grabbed and saw_pren and b.zab.is_empty() and b.pren == 0 and b.enemies[0].hp < hp_before and b.player.state == "idle", {"hp_delta": hp_before - b.enemies[0].hp, "state": b.player.state})
	_close(b)

	# 10. Jump overlays + air cannon + forward/backward glide
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 40.0
	var air_hp0: float = b.enemies[0].hp
	b.step(_key("jump"))
	var saw_rise := false
	var saw_air := false
	for i in range(36):
		var cmd := {"held_attack": i >= 15 and i <= 22, "left": i >= 16 and i <= 20}
		b.step(cmd)
		if b.controller.get_overlay("JumpRise").visible:
			saw_rise = true
		if b.controller.get_overlay("JumpAir").visible:
			saw_air = true
	_check("Jump displays JumpRise and JumpAir overlays and air cannon hits", saw_rise and saw_air and b.enemies[0].hp < air_hp0 and b.player.state == "idle", {"hp_delta": air_hp0 - b.enemies[0].hp})
	_close(b)

	_check("zero audio errors across all CRT5 action tests", audio_errors.is_empty(), audio_errors)
	await audio.stop_and_drain(0.5)
	audio.queue_free()
	await process_frame
	await process_frame

	var failures: int = checks.filter(func(r: Dictionary) -> bool: return not r.passed).size()
	var out_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if out_dir.is_empty():
		out_dir = "res://artifacts/leba_act07_crt5/actions"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir.path_join("act07_crt5_actions.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "ACT07 CRT5 actions and scene authoring", "checks": checks, "failures": failures}, "\t") + "\n")
		f.close()
	print("ACT07_CRT5_ACTIONS_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
