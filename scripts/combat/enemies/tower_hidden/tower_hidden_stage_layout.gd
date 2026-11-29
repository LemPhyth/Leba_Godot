extends "res://scripts/content/stage_layout.gd"
## StageLayout subclass for Tower & Hidden Stages (root_50, root_66, root_68, root_73..92, root_94, root_96).
## Extends standard StageLayout with per-spawn mixed enemy metadata (`enemy_types`, `enemy_hps`, `enemy_names`)
## and a self-contained standalone runner that patches `Main` in-memory from `data/patches/patch_tower_hidden.json`
## so F6 and `probe_screenshot.gd` execute real `Main` + `Battle` before track integration.

const RuntimePatcher = preload("res://scripts/combat/enemies/tower_hidden/tower_hidden_runtime_patcher.gd")
const EncounterDriver = preload("res://scripts/combat/enemies/tower_hidden/tower_hidden_encounter_driver.gd")


func to_runtime() -> Dictionary:
	var row: Dictionary = super.to_runtime()
	var enemy_types: Array[String] = []
	var enemy_hps: Array[float] = []
	var enemy_names: Array[String] = []
	var spawns := get_node_or_null("EnemySpawns")
	if spawns != null:
		for enemy_marker: Node in spawns.get_children():
			var etype := str(enemy_marker.get_meta("enemy_type", rules.enemy_type))
			var ehp := float(enemy_marker.get_meta("enemy_hp", rules.enemy_hp))
			var ename := str(enemy_marker.get_meta("enemy_name", enemy_marker.name))
			enemy_types.append(etype)
			enemy_hps.append(ehp)
			enemy_names.append(ename)
	if not enemy_types.is_empty():
		row["enemy_types"] = enemy_types
		row["enemy_hps"] = enemy_hps
		row["enemy_names"] = enemy_names
	return row


func _run_standalone() -> void:
	var stage_id: String = str(rules.get("identifier")) if rules != null else str(name)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.start_stage_override = stage_id
	main.start_character_override = preview_character
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	# If this stage is not yet merged into content/index.tres, patch Main's ContentDB & AudioDirector in-memory
	# and re-enter the stage cleanly using the exact production Battle flow.
	if not main.database.stages.has(stage_id):
		RuntimePatcher.apply_to_database(main.database, main.audio, true)
		if main.has_method("enter_battle"):
			main.enter_battle(stage_id)
	# Attach the TowerHiddenEncounterDriver only if Battle did not already attach one.
	if is_instance_valid(main.battle) and main.battle.get("tower_driver") == null:
		var driver := EncounterDriver.new()
		driver.attach(main.battle)
	queue_free()
