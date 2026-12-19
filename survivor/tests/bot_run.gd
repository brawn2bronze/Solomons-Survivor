extends Node
## Test harness (not part of the game). Plays a full run with a scripted bot and logs pacing:
## kills, level, damage taken, boss kill times, act-clear times, population, level-up picks.
## Run:  godot --headless --path . --fixed-fps 60 res://tests/bot_run.tscn -- --char=paladin --mode=circle --immortal=1 --until=1700 --out=run.jsonl
## Args: --char=ninja --mode=still|kite|circle --seed=1 --until=1350 --wb=0 --pb=0 --we1=0 --we2=0 --pe1=0 --pe2=0
##       --policy=power|random --immortal=0|1 --out=/path/file.jsonl
## Notes: circle (orbit at ~130 px) is the mode to compare builds with; kite flees and starves melee characters.
##        immortal=1 adds 1e7 max HP so the full run is measured instead of the bot's death.
##        wb/pb pick the weapon/passive branch; we1/we2/pe1/pe2 pick the level 8 / level 16 evo option (0 or 1).
##        Wrap in `timeout`: a full 22:30 run takes about 8 minutes of wall time.
var w: World
var char_id := "ninja"
var mode := "still"
var seed_val := 1
var until := 1350.0
var wb := 0
var pb := 0
var we1 := 0
var we2 := 0
var pe1 := 0
var pe2 := 0
var policy := "power"
var immortal := false
var frames := 0
var boss_frames := 0
var poly_err_note := ""
var out_path := ""
var done := false
var next_log := 30.0
var hits := 0
var hp_lost := 0.0
var prev_hp := 0.0
var boss_start: Dictionary = {}
var boss_end: Dictionary = {}
var act_clear_t: Array = []
var max_alive := 0
var wall0 := 0
var picks: Array = []
var lines: Array[String] = []
var _drift := 0.0
const STAT_PRIO := ["might", "haste", "reach", "vitality", "swiftness", "recovery", "plating", "fortune", "magnet"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--char="): char_id = s.substr(7)
		elif s.begins_with("--mode="): mode = s.substr(7)
		elif s.begins_with("--seed="): seed_val = int(s.substr(7))
		elif s.begins_with("--until="): until = float(s.substr(8))
		elif s.begins_with("--wb="): wb = int(s.substr(5))
		elif s.begins_with("--pb="): pb = int(s.substr(5))
		elif s.begins_with("--we1="): we1 = int(s.substr(6))
		elif s.begins_with("--we2="): we2 = int(s.substr(6))
		elif s.begins_with("--pe1="): pe1 = int(s.substr(6))
		elif s.begins_with("--pe2="): pe2 = int(s.substr(6))
		elif s.begins_with("--policy="): policy = s.substr(9)
		elif s.begins_with("--immortal="): immortal = s.substr(11) == "1"
		elif s.begins_with("--out="): out_path = s.substr(6)
	seed(seed_val)
	wall0 = Time.get_ticks_msec()
	await get_tree().process_frame
	w = World.new()
	add_child(w)
	w.start(char_id)
	if immortal:
		w.player.mods["max_hp"] = {"add": 1.0e7, "mul": 1.0}
		w.player.refresh()
		w.player.hp = w.player.max_hp
	prev_hp = w.player.hp
	w.acts.boss_spawned.connect(func(d) -> void: boss_start[String(d.id)] = snappedf(w.run_time, 0.1))
	w.acts.boss_defeated.connect(func(d) -> void: boss_end[String(d.id)] = {"t": snappedf(w.run_time, 0.1), "hp": snappedf(w.player.hp / w.player.max_hp, 0.01)})


func _process(_delta: float) -> void:
	if w == null or done:
		return
	var pl: Player = w.player
	frames += 1
	if w.acts.clock_held:
		boss_frames += 1
		if boss_frames > 14400:
			_finish("boss_stall")
			return
	else:
		boss_frames = 0
	if frames > 60 * 1700:
		_finish("frame_cap")
		return
	# --- picker handling
	if w.levelup.visible and w.levelup._armed:
		_pick_card()
	if w.act_clear.visible and w.act_clear._armed:
		act_clear_t.append(snappedf(w.run_time, 0.1))
		if w.acts.next_is_playable():
			w._on_clear_descend()
		else:
			_finish("victory")
			return
	# --- movement
	if mode == "kite":
		w.touch_controls.move_vector = _kite_vec(pl)
	elif mode == "circle":
		# a human running laps: constant-radius circle (~130px), enemies trail behind
		var spd: float = maxf(pl.stat("move_speed"), 40.0)
		_drift += (spd / 130.0) / 60.0
		var jitter := sin(float(frames) / 60.0 * 0.25) * 0.35
		w.touch_controls.move_vector = Vector2.from_angle(_drift + jitter)
	else:
		w.touch_controls.move_vector = Vector2.ZERO
	# --- stats
	if pl.hp < prev_hp:
		hits += 1
		hp_lost += prev_hp - pl.hp
	prev_hp = pl.hp
	max_alive = maxi(max_alive, w.enemies.alive_count())
	if w.run_time >= next_log:
		next_log += 30.0
		_log_row()
	if pl.dead:
		_finish("dead")
		return
	if w.run_time >= until and w.pickers_done():
		_finish("timeout")


func _kite_vec(pl: Player) -> Vector2:
	# Engaged-but-evasive: flee when 3+ enemies are inside 100px, otherwise close on the nearest enemy
	# to ~70px and strafe around it, so melee kits actually fight.
	var flee := Vector2.ZERO
	var close := 0
	var nearest_d := 1.0e9
	var nearest_dir := Vector2.ZERO
	for e in w.enemies.active:
		var d: Vector2 = pl.global_position - e.pos
		var dist := d.length()
		if dist < 100.0:
			close += 1
		if dist < 260.0 and dist > 0.1:
			flee += d / dist * pow(1.0 - dist / 260.0, 2.0)
		if dist < nearest_d:
			nearest_d = dist
			nearest_dir = -d / maxf(dist, 0.1)
	_drift += 0.016
	var tang := Vector2.from_angle(_drift * 0.9)
	if close >= 3 and flee.length() > 0.01:
		return (flee.normalized() + tang * 0.35).normalized()
	var gem_d := 1.0e9
	var gem_dir := Vector2.ZERO
	for g in w.gems.live:
		var gd: Vector2 = g.pos - pl.global_position
		var gl := gd.length()
		if gl < gem_d:
			gem_d = gl
			gem_dir = gd / maxf(gl, 0.1)
	if gem_d < 240.0 and close < 3:
		return gem_dir
	if nearest_d > 1.0e8:
		return tang
	if nearest_d > 90.0:
		return nearest_dir
	return nearest_dir.rotated(PI * 0.5) * 0.6


func _pick_card() -> void:
	var ch: Array = w.levelup._choices
	if ch.is_empty():
		return
	var idx := 0
	var best := -1.0
	for i in ch.size():
		var c: Dictionary = ch[i]
		var sc := _score(c)
		if sc > best:
			best = sc
			idx = i
	var cc: Dictionary = ch[idx]
	picks.append("%.0f:%s:%s:%s" % [w.run_time, String(cc.get("type", "")), String(cc.get("id", "")), String(cc.get("title", ""))])
	w.levelup._pick(idx)


func _score(c: Dictionary) -> float:
	var t := String(c.get("type", ""))
	if bool(c.get("evolution", false)):
		var tier := int(c.get("tier", 0))
		var kind := String(c.get("evo_kind", "weapon"))
		if tier == 0:
			var want: int = wb if kind == "weapon" else pb
			return 100.0 if int(c.get("branch", 0)) == want else 90.0
		var ei := int(c.get("evo", 0))
		var wantE: int
		if kind == "weapon":
			wantE = we1 if tier == 1 else we2
		else:
			wantE = pe1 if tier == 1 else pe2
		return 100.0 if ei == wantE else 90.0
	if policy == "random":
		return randf()
	match t:
		"weapon": return 60.0 + randf()
		"passive": return 55.0 + randf()
		"stat":
			var k := STAT_PRIO.find(String(c.get("id", "")))
			return 40.0 - float(k) + randf() * 0.1
		"chest": return 30.0 + randf()
		"heal": return 1.0
	return 0.0


func _log_row() -> void:
	var pl: Player = w.player
	var row := {
		"t": snappedf(w.run_time, 1.0), "lv": pl.level, "hp": snappedf(pl.hp, 1.0), "mhp": snappedf(pl.max_hp, 1.0), "boss": w.enemies.boss_alive(),
		"kills": pl.kills, "alive": w.enemies.alive_count(), "wl": pl.weapon.level, "pl": pl.passive.level,
		"hits": hits, "hp_lost": snappedf(hp_lost, 1.0), "chest": pl.chest_weapons.size(),
		"stats": pl.upgrade_levels.duplicate(), "act": w.acts.idx,
		"wall": snappedf(float(Time.get_ticks_msec() - wall0) / 1000.0, 0.1)
	}
	lines.append(JSON.stringify(row))
	print("ROW ", JSON.stringify(row))


func _finish(reason: String) -> void:
	done = true
	var pl: Player = w.player
	var res := {
		"char": char_id, "mode": mode, "seed": seed_val, "policy": policy, "reason": reason,
		"t": snappedf(w.run_time, 0.1), "lv": pl.level, "kills": pl.kills, "hits": hits, "hp_lost": snappedf(hp_lost, 1.0),
		"max_alive": max_alive, "boss_start": boss_start, "boss_end": boss_end, "act_clear": act_clear_t,
		"wl": pl.weapon.level, "pl": pl.passive.level, "wevo": pl.weapon.evo_ids, "pevo": pl.passive.evo_ids,
		"wbranch": pl.weapon.branch, "pbranch": pl.passive.branch, "stats": pl.upgrade_levels.duplicate(),
		"chests": pl.chest_weapons.size(), "wall": snappedf(float(Time.get_ticks_msec() - wall0) / 1000.0, 0.1),
		"picks_n": picks.size()
	}
	lines.append("RESULT " + JSON.stringify(res))
	print("RESULT ", JSON.stringify(res))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			for l in lines:
				f.store_line(l)
			f.store_line("PICKS " + JSON.stringify(picks))
			f.close()
	get_tree().quit(0)
