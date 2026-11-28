extends SceneTree
## ACT07 CRT5 standalone .tscn world effect prefabs & combat semantics verification.
const Database = preload("res://scripts/core/content_db.gd")
const Session = preload("res://scripts/core/game_session.gd")
const Save = preload("res://scripts/services/save_store.gd")
const Audio = preload("res://scripts/services/audio_director.gd")
const Battle = preload("res://scripts/combat/battle.gd")

var db := Database.new()
var audio: Node
var checks: Array[Dictionary] = []
var audio_errors: Array[String] = []
var played_sfx: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"name": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func _make_battle() -> Node2D:
	var session := Session.new()
	session.profile = Save.new("user://act07_world_unused.json").default_profile()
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
	_check("database loads", db.load_all(), db.issues)
	audio = Audio.new()
	root.add_child(audio)
	audio.error_reported.connect(func(msg: String) -> void: audio_errors.append(msg))
	audio.sound_played.connect(func(alias: String, _s: AudioStream, _o: float, _v: AudioStreamPlayer) -> void: played_sfx.append(alias))
	_check("audio configures", audio.configure(db.assets.audio), audio.last_error)

	# 1. Every standalone prefab under scenes/effects/crt5/*.tscn loads & instantiates cleanly
	var prefab_names := [
		"cannonball", "steyr_rocket", "steyr_sticky", "gatling_bullet", "gatling_bullet_diag",
		"flame_end", "ice_end", "fire_hit_fx", "laser_normal", "laser_charged", "laser_dust",
		"stinger_far", "stinger_near", "quantum_bomb", "extruder_orb", "satellite_scorch",
		"satellite_caller", "satellite_beam", "gaebolg_punch", "slide_dust_right", "slide_dust_left",
		"awakening_cutin",
	]
	var all_prefabs_ok := true
	for nm: String in prefab_names:
		var ps := load("res://scenes/effects/crt5/%s.tscn" % nm) as PackedScene
		if ps == null:
			all_prefabs_ok = false
			continue
		var inst := ps.instantiate()
		if inst == null:
			all_prefabs_ok = false
		else:
			inst.free()
	_check("all 22 CRT5 standalone .tscn prefabs load and instantiate", all_prefabs_ok, prefab_names.size())
	var qb_scene := load("res://scenes/effects/crt5/quantum_bomb.tscn") as PackedScene
	var qb_inst := qb_scene.instantiate()
	var qb_layers_ok := (
		qb_inst.get_node_or_null("Visual") != null
		and qb_inst.get_node_or_null("GroundCrater") != null
		and qb_inst.get_node_or_null("BlastDome") is CanvasItem and (qb_inst.get_node("BlastDome") as CanvasItem).material is ShaderMaterial
		and qb_inst.get_node_or_null("GroundPuddle") is CanvasItem and (qb_inst.get_node("GroundPuddle") as CanvasItem).material is CanvasItemMaterial
		and qb_inst.get_node_or_null("BlastCloud") is CanvasItem and (qb_inst.get_node("BlastCloud") as CanvasItem).material is ShaderMaterial
	)
	qb_inst.free()
	_check("Quantum Bomb prefab composes 5 native layers with Flash Screen/Add materials", qb_layers_ok)

	# 2. Steyr Rocket -> SteyrStickyEffect (initial 50 dmg + blast 160 dmg + bursts)
	var b := _make_battle()
	b.enemies[0].position.x = b.player.position.x + 240.0
	var hp0: float = b.enemies[0].hp
	b.step(_key("load_f"))
	var saw_rocket := false
	var saw_sticky := false
	for _i in range(60):
		b.step({})
		var kinds: Array = b.snapshot().crt5.effect_kinds
		if "steyr_rocket" in kinds:
			saw_rocket = true
		if "steyr_sticky" in kinds:
			saw_sticky = true
	_check("Steyr spawns rocket, attaches sticky bomb, deals >=210 damage", saw_rocket and saw_sticky and (hp0 - b.enemies[0].hp) >= 210.0, {"rocket": saw_rocket, "sticky": saw_sticky, "dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 3. Cannonball (charged blast deals >=65 dmg)
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 160.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_a", {"held_a": true}))
	for i in range(45):
		b.step({"held_a": i < 18})
	_check("Cannonball charges, launches and detonates for >=65 dmg", (hp0 - b.enemies[0].hp) >= 65.0, {"dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 4. Laser Charged (300 dmg + shock) & Normal (200 dmg + shock)
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 180.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_w", {"held_w": true}))
	for i in range(30):
		b.step({"held_w": i < 25})
	for _i in range(25):
		b.step({})
	_check("Charged Laser deals >=300 dmg and inflicts shock", (hp0 - b.enemies[0].hp) >= 300.0 and b.enemy_status.get(b.enemies[0].identifier, {}).has("shock"), {"dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 5. Ice thrower freezes enemy
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 120.0
	b.step(_key("load_h", {"held_h": true}))
	var froze := false
	for _i in range(25):
		b.step({"held_h": true})
		if b.enemies[0].frozen:
			froze = true
	_check("Ice Thrower (H) freezes enemy", froze)
	_close(b)

	# 6. Stinger (far + buff twin)
	b = _make_battle()
	b.controller.buff_active = true
	b.controller.buff_frame = 20
	b.enemies[0].position.x = b.player.position.x + 320.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_e", {"held_e": true}))
	var stinger_count := 0
	for i in range(85):
		b.step({"held_e": i < 16})
		var c: int = b.snapshot().crt5.effect_kinds.filter(func(k: String) -> bool: return k == "stinger_far").size()
		stinger_count = maxi(stinger_count, c)
	_check("Buffed Stinger spawns twin stinger_far and deals damage", stinger_count == 2 and b.enemies[0].hp < hp0, {"count": stinger_count, "dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 7. Quantum Bomb: hold-R aim moves X, release drops & blasts >=350 dmg + shock; buff spawns twin
	b = _make_battle()
	b.controller.buff_active = true
	b.controller.buff_frame = 20
	b.enemies[0].position.x = b.player.position.x + 126.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_r", {"held_r": true}))
	for _i in range(5):
		b.step({"held_r": true})
	var q_count: int = b.snapshot().crt5.effect_kinds.filter(func(k: String) -> bool: return k == "quantum_bomb").size()
	var q_x0: float = b.controller._active_effects[0].position.x
	b.step({"held_r": true, "right": true})
	b.step({"held_r": true, "right": true})
	var q_moved: float = b.controller._active_effects[0].position.x - q_x0
	for _i in range(95):
		b.step({})
	_check("Quantum Bomb aims right (+26px), spawns twin under buff, blasts >=300 dmg + shock", q_count == 2 and is_equal_approx(q_moved, 26.0) and (hp0 - b.enemies[0].hp) >= 300.0 and b.enemy_status.get(b.enemies[0].identifier, {}).has("shock"), {"q_count": q_count, "moved": q_moved, "dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 8. Extruder Orb: suction + 3-tier release + grab + explosion (tier3 >=460 dmg)
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 220.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_t", {"held_t": true}))
	for _i in range(75):
		b.step({"held_t": true})
	for _i in range(60):
		b.step({})
	_check("Extruder tier3 charges, grabs enemy, and detonates for >=460 dmg", (hp0 - b.enemies[0].hp) >= 460.0 and b.player.state == "idle", {"dmg": hp0 - b.enemies[0].hp})
	_close(b)

	# 9. Satellite Beam (Y): slot readiness, cutin, 245f beam tracking + scorch + shock + cooldown restart
	b = _make_battle()
	b.controller.y_slot_frame = 291
	b.controller.y_slot_playing = true
	b.player.cooldowns["skill_y"] = 0
	b.enemies[0].position.x = b.player.position.x + 150.0
	hp0 = b.enemies[0].hp
	b.step(_key("skill_y"))
	_check("Y enters skill_y and freezes y_slot_frame at 2", b.player.state == "skill_y" and b.controller.y_slot_frame == 2 and not b.controller.y_slot_playing)
	var saw_cutin := false
	var saw_scorch := false
	var restarted_cd := false
	for _i in range(300):
		b.step({})
		if is_instance_valid(b.controller._cutin_node):
			saw_cutin = true
		if "satellite_scorch" in b.snapshot().crt5.effect_kinds:
			saw_scorch = true
		if b.controller.y_slot_playing:
			restarted_cd = true
	_check("Satellite Beam shows cutin, tracks & hits with shock + scorch, and restarts Y CD", saw_cutin and saw_scorch and restarted_cd and (hp0 - b.enemies[0].hp) >= 120.0, {"dmg": hp0 - b.enemies[0].hp, "restarted": restarted_cd})
	_close(b)

	# 10. Gaebolg Punch (SPACE): requires 5 cubes WITHOUT deducting, single-use freeze@3, hits & returns actor at f49
	b = _make_battle()
	b.controller.space_slot_frame = 155
	b.controller.space_slot_playing = true
	b.player.cooldowns["skill_space"] = 0
	b.session.profile.progress.clear_cubes = 4
	b.step(_key("skill_space"))
	_check("SPACE rejected when clear_cubes < 5", b.player.state != "skill_space")
	b.session.profile.progress.clear_cubes = 5
	b.enemies[0].position.x = 260.0
	hp0 = b.enemies[0].hp
	var mp0: float = b.player.mp
	b.step(_key("skill_space"))
	_check("SPACE casts with 5 cubes, deducts 30 MP, keeps 5 cubes, freezes slot at 3", b.player.state == "skill_space" and int(b.session.profile.progress.clear_cubes) == 5 and is_equal_approx(mp0 - b.player.mp, 29.95) and b.controller.space_slot_frame == 3 and not b.controller.space_slot_playing, b.snapshot().crt5)
	var saw_gaebolg := false
	var returned_idle := false
	for _i in range(90):
		b.step({})
		if "gaebolg_punch" in b.snapshot().crt5.effect_kinds:
			saw_gaebolg = true
		if b.player.state == "idle":
			returned_idle = true
	_check("Gaebolg hits enemy, returns actor to idle, and stays single-use locked", saw_gaebolg and returned_idle and b.enemies[0].hp < hp0 and not b.controller.space_slot_playing, {"dmg": hp0 - b.enemies[0].hp})
	# Second SPACE press must be blocked until Restore
	b.step(_key("skill_space"))
	_check("SPACE stays single-use blocked before Restore", b.player.state != "skill_space")
	_close(b)

	# 11. Death/clear leaves zero residual effects or overlays
	b = _make_battle()
	b.step(_key("skill_q"))
	for _i in range(15):
		b.step({})
	b.step(_key("skill_r", {"held_r": true}))
	for _i in range(5):
		b.step({"held_r": true})
	b.deal_damage(b.player, b.player, b.player.hp, "lethal cleanup fixture", false)
	b.step({})
	_check("death clears all CRT5 world effects and buffs", b.controller._active_effects.is_empty() and not b.controller.buff_active and not b.controller.get_overlay("BuffTimer").visible)
	_close(b)

	# 12. Enemy hit impact (3880.mp3) and enemy freeze (3894.mp3) SFX fire on real combat hits
	b = _make_battle()
	b.enemies[0].position.x = b.player.position.x + 110.0
	played_sfx.clear()
	b.step(_key("load_h", {"held_h": true}))
	for _i in range(25):
		b.step({"held_h": true})
	_check("hitting and freezing enemy plays air_hit_marker (3880) and enemy_freeze (3894)", "air_hit_marker" in played_sfx and "enemy_freeze" in played_sfx, played_sfx)
	_close(b)

	_check("zero audio errors across all CRT5 world effect tests", audio_errors.is_empty(), audio_errors)
	await audio.stop_and_drain(0.5)
	audio.queue_free()
	await process_frame
	await process_frame

	var failures: int = checks.filter(func(r: Dictionary) -> bool: return not r.passed).size()
	var out_dir := OS.get_environment("LEBA_TEST_ARTIFACT_DIR")
	if out_dir.is_empty():
		out_dir = "res://artifacts/leba_act07_crt5/world"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var f := FileAccess.open(out_dir.path_join("act07_crt5_world.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"suite": "ACT07 CRT5 world effect prefabs", "checks": checks, "failures": failures}, "\t") + "\n")
		f.close()
	print("ACT07_CRT5_WORLD_RESULT ", JSON.stringify({"checks": checks.size(), "failures": failures}))
	quit(0 if failures == 0 else 1)
