extends Node
## Test harness (not part of the game): the Bard and Druid kits, steered with real move input.
## Modes (--mode=NAME):
##   base   headless: basic attack, Groove on and off the beat, spirit switching, attack facing, decoy safety
##   evos   headless: one scenario per evolution option; prints "EVO <id> OK|FAIL <detail>"
##   shots  one screenshot per option (needs a renderer), --out=DIR
## Filters: --who=bard|druid  --only=<option id>
## Run:  godot --headless --path . --fixed-fps 60 res://tests/bard_druid_check.tscn -- --mode=evos

## option -> [slot, branch, tier1 pick, tier2 pick, steering, enemy count, enemy hp mult, stat that must rise, minimum, seconds, screenshot delay]
const CASES := {
	"bard": {
		"crescendo": ["weapon", 0, 0, 0, "still", 10, 3000.0, "best_bounce", 1.5, 6.0, 0.1],
		"call_and_response": ["weapon", 0, 1, 0, "still", 8, 3000.0, "catches", 2, 10.0, 0.5],
		"earworm": ["weapon", 0, 0, 0, "still", 10, 3000.0, "worm_ticks", 3, 8.0, 0.1],
		"feedback": ["weapon", 0, 0, 1, "still", 10, 3000.0, "feedback", 2, 10.0, 0.08],
		"drum_roll": ["weapon", 1, 0, 0, "still", 12, 3000.0, "bursts", 6, 5.0, 0.12],
		"standing_wave": ["weapon", 1, 1, 0, "shots", 10, 3000.0, "blocked", 1, 10.0, 0.2],
		"showstopper": ["weapon", 1, 0, 0, "still", 14, 3000.0, "stops", 1, 12.0, 0.12],
		"encore": ["weapon", 1, 0, 1, "still", 60, 0.05, "encores", 1, 12.0, 0.1],
		"pirouette": ["passive", 0, 0, 0, "beat", 8, 3000.0, "dodges", 3, 9.0, 0.08],
		"double_time": ["passive", 0, 1, 0, "beat", 8, 3000.0, "steps", 9, 9.0, 0.05],
		"mosh_pit": ["passive", 0, 1, 0, "beat", 14, 3000.0, "mosh", 1, 18.0, 1.0],
		"grand_finale": ["passive", 0, 0, 1, "finale", 14, 3000.0, "finale", 1, 14.0, 0.1],
		"pied_piper": ["passive", 1, 0, 0, "beat", 10, 3000.0, "blocked", 1, 16.0, 0.3],
		"tip_jar": ["passive", 1, 1, 0, "beat", 16, 3000.0, "tips", 1, 16.0, 0.0],
		"flash_mob": ["passive", 1, 0, 0, "beat", 20, 3000.0, "spread", 2, 16.0, 0.4],
		"dance_off": ["passive", 1, 0, 1, "beat", 8, 3000.0, "duels", 1, 16.0, 0.05],
	},
	"druid": {
		"impaler": ["weapon", 0, 0, 0, "still", 8, 3000.0, "pins", 2, 8.0, 0.12],
		"heartwood": ["weapon", 0, 1, 0, "still", 8, 3000.0, "returns", 2, 8.0, 0.02],
		"ancient_oak": ["weapon", 0, 0, 0, "still", 10, 3000.0, "blocked", 5, 16.0, 0.8],
		"splinterstorm": ["weapon", 0, 0, 1, "still", 8, 3000.0, "stub_blasts", 2, 14.0, 0.06],
		"thicket": ["weapon", 1, 0, 0, "still", 12, 3000.0, "hedge_hits", 5, 8.0, 0.6],
		"amber_tomb": ["weapon", 1, 1, 0, "still", 40, 0.05, "shatters", 2, 12.0, 0.03],
		"world_root": ["weapon", 1, 0, 0, "still", 14, 3000.0, "world", 1, 16.0, 0.35],
		"strangler_fig": ["weapon", 1, 0, 1, "still", 14, 3000.0, "dragged", 6, 8.0, 0.12],
		"alpha": ["passive", 0, 0, 0, "weave", 8, 3000.0, "marks", 2, 10.0, 0.0],
		"stag_charge": ["passive", 0, 1, 0, "run", 10, 3000.0, "charges", 1, 9.0, 0.25],
		"full_moon": ["passive", 0, 0, 0, "weave", 10, 3000.0, "moons", 1, 14.0, 1.0],
		"hunting_party": ["passive", 0, 0, 1, "stopgo", 10, 3000.0, "party_bites", 3, 12.0, 0.1],
		"hibernate": ["passive", 1, 0, 0, "still", 8, 3000.0, "blocked", 1, 10.0, 0.05],
		"bear_swat": ["passive", 1, 1, 0, "still", 10, 3000.0, "swats", 2, 10.0, 0.05],
		"grove_guardian": ["passive", 1, 0, 0, "stopgo", 12, 3000.0, "lured", 5, 14.0, 1.2],
		"antler_crown": ["passive", 1, 0, 1, "stopgo_shots", 10, 3000.0, "cleared", 1, 14.0, 0.05],
	},
}
var mode := "evos"
var who_only := ""
var only := ""
var snap := ""
var out_dir := ProjectSettings.globalize_path("user://shots")
var w: World
var fails := 0
var steer_t := 0.0
var steer_dir := Vector2.RIGHT
var turned_on := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--mode="): mode = s.substr(7)
		elif s.begins_with("--who="): who_only = s.substr(6)
		elif s.begins_with("--only="): only = s.substr(7)
		elif s.begins_with("--snap="): snap = s.substr(7)
		elif s.begins_with("--out="): out_dir = s.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	seed(5)
	await _frames(2)
	if mode == "base":
		await _base()
	else:
		for who in CASES:
			if who_only != "" and who != who_only:
				continue
			for id in CASES[who]:
				if only == "" or only == id:
					await _case(who, id, CASES[who][id])
	print("DONE mode=%s fails=%d" % [mode, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, name: String, detail: String) -> void:
	if not ok:
		fails += 1
	print("%s %s  %s" % ["OK  " if ok else "FAIL", name, detail])


func _world(who: String) -> void:
	_release()
	if w != null:
		w.queue_free()
		await _frames(2)
	w = World.new()
	add_child(w)
	w.start(who)
	w.player.mods["max_hp"] = {"add": 1.0e7, "mul": 1.0}
	w.player.refresh()
	w.player.hp = w.player.max_hp
	w.enemies.director_paused = true
	w.no_gems = true
	w.no_levels = true
	if w.act_banner != null:
		w.act_banner.visible = false
	if w.hud != null:
		w.hud.announce_label.visible = false
	steer_t = 0.0
	steer_dir = Vector2.RIGHT
	turned_on = -1


func _spawn(n: int, hp: float, r0: float = 60.0, r1: float = 170.0, dmg: float = 0.0) -> Array:
	var out: Array = []
	for i in n:
		var a: float = TAU * float(i) / float(n) + randf() * 0.4
		var e = w.enemies.spawn(DB.enemies["goblin"], w.player.global_position + Vector2.from_angle(a) * randf_range(r0, r1), hp, dmg)
		if e != null:
			out.append(e)
	return out


## ---- steering: presses the real movement actions ----------------------------------------------------------
func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)


func _press(d: Vector2) -> void:
	_release()
	if d.x < -0.3: Input.action_press("move_left")
	if d.x > 0.3: Input.action_press("move_right")
	if d.y < -0.3: Input.action_press("move_up")
	if d.y > 0.3: Input.action_press("move_down")


func _steer(how: String, delta: float) -> void:
	steer_t += delta
	var k: int = int(steer_t)
	match how:
		"beat", "finale":      # turn a quarter exactly when the ring lands
			var fw = w.player.passive
			if how == "finale" and fw.groove >= fw.max_groove():
				_release()
				return
			if fw.beat_t < 0.05 and turned_on != 1:
				turned_on = 1
				steer_dir = steer_dir.orthogonal()
			elif fw.beat_t > fw.period() * 0.4:
				turned_on = 0
			_press(steer_dir)
		"offbeat":
			var f2 = w.player.passive
			if absf(f2.beat_t - f2.period() * 0.5) < 0.05 and turned_on != 1:
				turned_on = 1
				steer_dir = steer_dir.orthogonal()
			elif f2.beat_t < 0.2:
				turned_on = 0
			_press(steer_dir)
		"run":
			_press(Vector2.RIGHT)
		"weave":
			_press([Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][int(steer_t / 0.45) % 4])
		"stopgo", "stopgo_shots":
			if k % 3 == 0:
				_release()
			else:
				_press([Vector2.RIGHT, Vector2.LEFT][int(steer_t / 3.0) % 2])
		_:
			_release()


func _shoot_at_player() -> void:
	var a: float = randf() * TAU
	var from: Vector2 = w.player.global_position + Vector2.from_angle(a) * 190.0
	w.projectiles.spawn_hostile(from, -Vector2.from_angle(a) * 110.0, 0.0, false)


func _case(who: String, id: String, c: Array) -> void:
	await _world(who)
	var ab: Ability = w.player.weapon if c[0] == "weapon" else w.player.passive
	w.dev_set_kit(c[0], 16, c[1], c[2], c[3])
	if c[0] == "passive" and id != "alpha" and id != "tip_jar" and id != "flash_mob":
		w.player.weapon.reload_t = 9999.0       # a quiet weapon keeps the scenario about the passive
	if not ab.has_evo(id):
		_check(false, id, "not picked, has %s" % str(ab.evo_ids))
		return
	if "moon_t" in ab:
		ab.moon_t = 2.0
	var hurts: bool = id == "hibernate"
	var foes := _spawn(int(c[5]), float(c[6]), 50.0, 150.0, 0.1 if hurts else 0.0)
	if id == "dance_off" or id == "hunting_party":
		w.enemies.spawn(DB.enemies["goblin_brute"], w.player.global_position + Vector2(120, 0), 500.0, 0.0)
	var t := 0.0
	var shot_at := -1.0
	var dt := 1.0 / 60.0
	var respawn := 0.0
	while t < float(c[9]):
		_steer(c[4], dt)
		await _frames(1)
		t += dt
		if String(c[4]).ends_with("shots") and int(t * 60.0) % 12 == 0:
			_shoot_at_player()
		if id == "pied_piper" and not ab.dancers.is_empty() and int(t * 60.0) % 30 == 0:
			w.player.take_damage(5.0)
		if id == "ancient_oak" and not ab.oaks.is_empty() and int(t * 60.0) % 60 == 0:      # send some straight at the tree
			for k in 3:
				var oak: Vector2 = ab.oaks[0]["pos"]
				w.enemies.active[k].pos = oak + (oak - w.player.global_position).normalized().rotated(0.3 * float(k - 1)) * 60.0
		if id == "hibernate":
			w.player.hp = minf(w.player.hp, w.player.max_hp * 0.6)
		if not hurts:
			for e in w.enemies.active:      # even a 0-damage touch counts as a hit and would break the dance
				e.contact_cd = 9.0
		respawn += dt
		if respawn > 1.0 and (id == "ancient_oak" or id == "splinterstorm"):      # keep them walking in from outside
			for k in 3:
				w.enemies.active[randi() % w.enemies.active.size()].pos = w.player.global_position + Vector2.from_angle(randf() * TAU) * 230.0
		if respawn > 1.0:
			respawn = 0.0
			if w.enemies.active.size() < int(c[5]):
				_spawn(int(c[5]) - w.enemies.active.size(), float(c[6]), 50.0, 150.0)
			for e in w.enemies.active.duplicate():      # the arena moves with the player
				if e.pos.distance_to(w.player.global_position) > 300.0:
					e.pos = w.player.global_position + Vector2.from_angle(randf() * TAU) * 130.0
		if (id == "tip_jar" or id == "flash_mob") and not ab.dancers.is_empty() and float(ab.dancers[0]["age"]) > 0.4:
			var e2 = ab.dancers[0]["e"]
			if id == "tip_jar":
				e2.pos = w.player.global_position + w.player.last_dir * 60.0
			w.enemies.damage(e2, 1.0e9)
		var due: bool = float(ab.stats[c[7]]) >= float(c[8])
		if snap != "" and mode == "shots":      # --snap=<stat>:<delay> takes the picture off another counter
			due = float(ab.stats[snap.get_slice(":", 0)]) >= 1.0
		if due and shot_at < 0.0:
			shot_at = t + (float(snap.get_slice(":", 1)) if snap != "" else float(c[10]))
			if mode != "shots":
				break
		if shot_at >= 0.0 and t >= shot_at:
			break
	var got: float = float(ab.stats[c[7]])
	if mode == "shots":
		await _save("%s_%s" % [who, id])
	_check(got >= float(c[8]), id, "%s=%s after %.1fs  all=%s" % [c[7], str(ab.stats[c[7]]), t, str(ab.stats)])


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])


func _run(how: String, secs: float) -> void:
	for i in int(secs * 60.0):
		_steer(how, 1.0 / 60.0)
		await _frames(1)


## ---- the kits before any branch ------------------------------------------------------------------------------
func _base() -> void:
	await _world("bard")
	var foes := _spawn(1, 3000.0, 100.0, 101.0)
	foes[0].speed = 0.0
	foes[0].pos = w.player.global_position + Vector2(-110, 0)
	var row := -1
	for i in 240:
		_press(Vector2.RIGHT if i > 20 else Vector2.ZERO)      # walking right, target on the left
		await _frames(1)
		if w.player.dir_sprite.attacking() and row < 0:
			row = w.player.dir_sprite.row
	_check(foes[0].hp < foes[0].max_hp, "bard hits", "damage dealt %.0f" % (foes[0].max_hp - foes[0].hp))
	_check(row == 6, "bard faces target", "attack row %d (6 = west) while walking east" % row)
	var fw = w.player.passive
	await _world("bard")
	fw = w.player.passive
	await _run("beat", 6.5)
	_check(fw.groove == 4, "groove on the beat", "groove %d steps %d" % [fw.groove, int(fw.stats["steps"])])
	var cd: float = w.player.stat("cooldown")
	_check(cd < 0.85, "groove speeds attacks", "cooldown x%.2f" % cd)
	w.player.invuln = 0.0
	w.player.take_damage(5.0)
	_check(fw.groove == 3, "hit costs one stack", "groove %d" % fw.groove)
	await _world("bard")
	fw = w.player.passive
	await _run("offbeat", 8.0)
	_check(fw.groove == 0, "off the beat gives nothing", "groove %d steps %d" % [fw.groove, int(fw.stats["steps"])])

	await _world("druid")
	foes = _spawn(1, 3000.0, 100.0, 101.0)
	foes[0].speed = 0.0
	await _run("still", 3.0)
	_check(foes[0].hp < foes[0].max_hp, "druid hits", "damage dealt %.0f" % (foes[0].max_hp - foes[0].hp))
	var ws = w.player.passive
	_check(ws.form == 2, "standing still calls the Bear", "form %d" % ws.form)
	w.player.invuln = 0.0
	var hp0: float = w.player.hp
	w.player.take_damage(101.0)
	_check(absf(hp0 - w.player.hp - 65.0) < 1.5, "bear armor", "100 after defense -> %.0f" % (hp0 - w.player.hp))
	await _run("run", 2.0)
	_check(ws.form == 3, "running calls the Stag", "form %d speed %.0f" % [ws.form, w.player.stat("move_speed")])
	_spawn(8, 3000.0, 40.0, 80.0)
	await _run("weave", 2.5)
	_check(ws.form == 1 and int(ws.stats["bites"]) > 0, "weaving near enemies calls the Wolf", "form %d bites %d" % [ws.form, int(ws.stats["bites"])])
	# a lured enemy standing on the player must not hurt him
	await _world("druid")
	foes = _spawn(1, 3000.0, 5.0, 6.0, 50.0)
	var took := 0
	w.player.hurt.connect(func() -> void: took += 1)
	for i in 60:
		w.enemies.mark(foes[0], "taunt", 0.3, "t", {"pos": w.player.global_position + Vector2(200, 0)})
		foes[0].pos = w.player.global_position + Vector2(4, 0)
		await _frames(1)
	_check(took == 0, "a lured enemy cannot bite", "hits %d" % took)
