extends Node
## Test harness (not part of the game). Measures damage dealt by every weapon/passive evo variant of one character
## against high-HP goblins. Output: one JSON line per (variant, scenario) prefixed "DPS " on stdout.
## Run:  godot --headless --path . --fixed-fps 60 res://tests/dps_test.tscn -- --char=ninja --dur=12 --slot=both --out=dps_ninja.jsonl
## Args: --char=ninja --dur=15 --stats=0|2 --slot=weapon|passive|both --out=/path/file.jsonl
## Scenarios: single (one target), swarm_still (player stands in a pack), swarm_move (player circles in the pack).
## Notes: melee weapons read near zero in "single" because the target sits at a fixed distance, so compare the swarm
##        scenarios. Percent-HP evos hit the 4000x HP dummies for almost nothing; exclude them from comparisons.
##        Summarise the output with tools/dps_report.py.
var _char := "ninja"
var _dur := 15.0
var _stats := 0
var _slot := "both"
var _out := ""
var _lines: Array[String] = []
var _w: World
var _frames_total := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--char="): _char = s.substr(7)
		elif s.begins_with("--dur="): _dur = float(s.substr(6))
		elif s.begins_with("--stats="): _stats = int(s.substr(8))
		elif s.begins_with("--slot="): _slot = s.substr(7)
		elif s.begins_with("--out="): _out = s.substr(6)
	seed(7)
	await get_tree().process_frame
	var combos: Array = []
	if _slot == "weapon" or _slot == "both":
		for wb in 2:
			for e1 in 2:
				for e2 in 2:
					combos.append({"slot": "weapon", "wb": wb, "we1": e1, "we2": e2, "pb": 0, "pe1": 0, "pe2": 0})
	if _slot == "passive" or _slot == "both":
		for pb in 2:
			for e1 in 2:
				for e2 in 2:
					combos.append({"slot": "passive", "wb": 0, "we1": 0, "we2": 0, "pb": pb, "pe1": e1, "pe2": e2})
	for c in combos:
		for sc in ["single", "swarm_still", "swarm_move"]:
			var r: Dictionary = await _run(c, sc)
			_lines.append(JSON.stringify(r))
			print("DPS ", JSON.stringify(r))
	if _out != "":
		var f := FileAccess.open(_out, FileAccess.WRITE)
		if f != null:
			for l in _lines:
				f.store_line(l)
			f.close()
	get_tree().quit(0)


func _run(c: Dictionary, scenario: String) -> Dictionary:
	_w = World.new()
	add_child(_w)
	_w.start(_char)
	_w.enemies.director_paused = true
	_w.set_no_gems(true)
	_w.set_no_levels(true)
	_w.set_no_treasures(true)
	Game.godmode = true
	var pl: Player = _w.player
	_w._dev_max_ability(pl.weapon, int(c["wb"]), int(c["we1"]), int(c["we2"]))
	_w._dev_max_ability(pl.passive, int(c["pb"]), int(c["pe1"]), int(c["pe2"]))
	_w.run_time = 600.0
	if _stats >= 2:
		for up_id in ["might", "haste", "reach"]:
			var up: UpgradeDef = DB.upgrades[up_id]
			for i in up.max_level:
				pl.apply_choice({"type": "stat", "id": up_id})
	pl.hp = pl.max_hp
	var gob: EnemyDef = DB.enemies["goblin"]
	var spawned: Array = []
	if scenario == "single":
		var e = _w.enemies.spawn(gob, pl.global_position + Vector2(70, 0), 4000.0, 1.0)
		if e != null:
			e.speed = 0.0
			spawned.append(e)
	else:
		for i in 80:
			var ang := randf() * TAU
			var e = _w.enemies.spawn(gob, pl.global_position + Vector2.from_angle(ang) * randf_range(130.0, 340.0), 4000.0, 1.0)
			if e != null:
				spawned.append(e)
	var warm := int(2.0 * 60.0)
	var meas := int(_dur * 60.0)
	var ang_m := 0.0
	for f in warm:
		ang_m = _step(scenario, ang_m)
		await get_tree().process_frame
	var hp0 := _sum_hp(spawned)
	for f in meas:
		ang_m = _step(scenario, ang_m)
		await get_tree().process_frame
	var hp1 := _sum_hp(spawned)
	var wevo: Array = pl.weapon.evo_ids.duplicate()
	var pevo: Array = pl.passive.evo_ids.duplicate()
	var alive := 0
	for e in spawned:
		if e.alive:
			alive += 1
	var res := {
		"char": _char, "slot": c["slot"], "wb": c["wb"], "we1": c["we1"], "we2": c["we2"], "pb": c["pb"], "pe1": c["pe1"], "pe2": c["pe2"],
		"wevo": wevo, "pevo": pevo, "scn": scenario, "stats": _stats,
		"dps": snappedf((hp0 - hp1) / _dur, 0.1), "alive": alive, "n": spawned.size()
	}
	_w.queue_free()
	_w = null
	await get_tree().process_frame
	await get_tree().process_frame
	return res


func _step(scenario: String, ang: float) -> float:
	if scenario == "swarm_move":
		ang += 0.8 / 60.0
		_w.touch_controls.move_vector = Vector2.from_angle(ang)
	else:
		_w.touch_controls.move_vector = Vector2.ZERO
	return ang


func _sum_hp(list: Array) -> float:
	var s := 0.0
	for e in list:
		s += float(e.hp)
	return s
