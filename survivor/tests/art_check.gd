extends Node
## Test harness (not part of the game): checks the December art drop inside a live World - the Fun-Guy sheet,
## Asmodeus, the Ghost / Cinder Wraith / Shadow Skull / Tentacle Horror, and the explosion + frost strips.
## Modes (one per run, --mode=NAME):
##   foes    the player (Fun-Guy) with every new enemy and Asmodeus lined up         -> foes.png   (needs a renderer)
##   tell    wraith and shadow skull held at several points of their attack frames   -> tell.png   (needs a renderer)
##   fx      the explosion (6 phases) and frost (8 phases) strips drawn in the world  -> fx.png     (needs a renderer)
##   census  headless: runs Act II and Act III forward and counts which defs spawn    (prints CENSUS lines)
##   blast   headless: dynamite + keg chest weapons, counts explosion sprites fired    (prints a BLAST line)
##   sheet   a character strip (--sheet=bard --idle=0,1 --run=0,2,6) sliced like Player does, plus cycles -> sheet_<id>.png
##           (prints SHEET lines per cell either way; the picture needs a renderer)
## Renderer modes on Linux without a display: wrap in `xvfb-run -a -s "-screen 0 1280x720x24"` and add
## `--rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1280x720`.
## Run:  godot --path . --resolution 1280x720 res://tests/art_check.tscn -- --mode=foes --out=C:/temp/shots
##       godot --headless --path . --fixed-fps 60 res://tests/art_check.tscn -- --mode=census
var mode := "foes"
var sheet_id := "bard"
var idle_arg := ""
var run_arg := ""
var out_dir := ProjectSettings.globalize_path("user://shots")
var w: World


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("SAVED ", name, " ", img.get_size())


func _new_world(char_id: String, quiet: bool) -> void:
	w = World.new()
	add_child(w)
	w.start(char_id)
	w.player.mods["max_hp"] = {"add": 1.0e7, "mul": 1.0}
	w.player.refresh()
	w.player.hp = w.player.max_hp
	if quiet:
		w.enemies.director_paused = true
		w.player.weapon.t = 999.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--mode="): mode = s.substr(7)
		elif s.begins_with("--out="): out_dir = s.substr(6)
		elif s.begins_with("--sheet="): sheet_id = s.substr(8)
		elif s.begins_with("--idle="): idle_arg = s.substr(7)
		elif s.begins_with("--run="): run_arg = s.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	seed(7)
	await _frames(2)
	match mode:
		"foes":
			await _foes()
		"tell":
			await _tell()
		"fx":
			await _fx()
		"census":
			await _census()
		"blast":
			await _blast()
		"net":
			await _net()
		"nodes":
			await _nodes()
		"jack":
			await _jack()
		"witch":
			await _witch()
		"witchsim":
			await _witchsim()
		"sheet":
			await _sheet()
	get_tree().quit(0)


func _foes() -> void:
	_new_world("fun_guy", true)
	var pp: Vector2 = w.player.global_position
	# the camera shows 640x360 world px (Game.ZOOM = 2), so keep everything inside +-300 x +-160
	var row := ["ghost", "wraith", "shadow_skull", "tentacle_monster"]
	for i in row.size():
		w.enemies.spawn(DB.enemies[row[i]], pp + Vector2(-240.0 + 160.0 * float(i), -85.0), 1.0, 1.0)
	await _frames(4)
	await _save("foes")
	w.enemies.wipe_quiet()
	w.enemies.spawn(DB.enemies["bone_broker"], pp + Vector2(130.0, 105.0), 1.0, 1.0)
	await _frames(4)
	await _save("boss")


func _tell() -> void:
	_new_world("fun_guy", true)
	var pp: Vector2 = w.player.global_position
	# charger: (state, state_t) -> wind-up start, roar, dash start, dash end
	var skull := [[1, 0.40], [1, 0.15], [2, 0.35], [2, 0.05]]
	for i in skull.size():
		var e = w.enemies.spawn(DB.enemies["shadow_skull"], pp + Vector2(-240.0 + 160.0 * float(i), -95.0), 1.0, 1.0)
		e.state = int(skull[i][0])
		e.state_t = float(skull[i][1])
		e.speed = 0.0
	# ranged: shoot_t counts down; the last 0.45s before a shot plays the casting frames
	var wr := [0.9, 0.40, 0.20, 0.05]
	for i in wr.size():
		var e = w.enemies.spawn(DB.enemies["wraith"], pp + Vector2(-240.0 + 160.0 * float(i), 100.0), 1.0, 1.0)
		e.shoot_t = float(wr[i])
		e.speed = 0.0
	await _frames(2)
	await _save("tell")


func _fx() -> void:
	_new_world("fun_guy", true)
	var pp: Vector2 = w.player.global_position
	for i in 6:
		w.fx.explosion(pp + Vector2(-262.0 + 105.0 * float(i), -80.0), 40.0)
	for i in 8:
		w.fx.frost(pp + Vector2(-280.0 + 80.0 * float(i), 90.0), 32.0)
	# park every pool entry mid-way through its frame i so one screenshot shows the whole strip
	for i in 6:
		var f: Dictionary = w.fx._sprfx[i]
		f["t"] = (float(i) + 0.1) / 6.0 * float(f["life"])
	for i in 8:
		var g: Dictionary = w.fx._sprfx[6 + i]
		g["t"] = (float(i) + 0.1) / 8.0 * float(g["life"])
	await _frames(1)
	await _save("fx")


## Jack with his Candy Trail: five candy tiles dropped in a row as the player is walked along (jack.png; only the newest
## four stay, the passive caps at 4), then the same tiles with poison on, like the Hexed Sweets branch (jack_poison.png).
## The HUD slot shows the passive icon. Needs a renderer.
func _jack() -> void:
	_new_world("jack", true)
	var start: Vector2 = w.player.global_position
	for i in 5:
		w.player.global_position = start + Vector2(-110.0 + 55.0 * float(i), 0.0)
		w.player.passive._drop()
	w.player.global_position = start + Vector2(0.0, 70.0)
	await _frames(20)
	await _save("jack")
	# Hexed Sweets: the real flag comes from the passive's poison_dps, which the turd update loop re-reads every tick
	w.player.passive.p["poison_dps"] = 6.0
	await _frames(20)
	await _save("jack_poison")


## Three Broom Witches caught mid-behavior (witch.png): hovering (circling), winding up (flashing, faces the player) and
## mid-charge (purple trail). Positions and states are forced and the witches are frozen with speed 0. Needs a renderer.
func _witch() -> void:
	_new_world("fun_guy", true)
	var pp: Vector2 = w.player.global_position
	var spots := [[Vector2(-190.0, -80.0), 0], [Vector2(190.0, -80.0), 1], [Vector2(150.0, 90.0), 2]]
	for s in spots:
		var e = w.enemies.spawn(DB.enemies["witch"], pp + (s[0] as Vector2), 1.0, 1.0)
		e.state = int(s[1])
		e.state_t = 0.3
		e.dash_dir = ((pp - e.pos).normalized())
		e.speed = 0.0
	await _frames(6)
	await _save("witch")


## Headless: a Broom Witch against a stationary immortal player for 30 game-seconds. Prints how far out she hovers, how
## many charges she makes, how long they last and whether they pass through the player (WITCH lines).
func _witchsim() -> void:
	_new_world("paladin", true)
	var pp: Vector2 = w.player.global_position
	var e = w.enemies.spawn(DB.enemies["witch"], pp + Vector2(260.0, 0.0), 1.0, 1.0)
	var prev_state := 0
	var charges := 0
	var hover_d: Array = []
	var charge_t := 0.0
	var charge_min := 9999.0
	var charge_len: Array = []
	var charge_start := Vector2.ZERO
	var hp0: float = w.player.hp
	var t_total := 0.0
	var order: Array = []
	for n in 1800:
		await get_tree().process_frame
		if not e.alive:
			print("WITCH died early")
			break
		t_total += get_process_delta_time()
		var dd: float = e.pos.distance_to(pp)
		if e.state == 0 and t_total > 3.0:
			hover_d.append(dd)
		if e.state == 2:
			charge_min = minf(charge_min, dd)
		if e.state != prev_state:
			order.append(e.state)
			if e.state == 2:
				charges += 1
				charge_start = e.pos
				charge_t = t_total
			if prev_state == 2:
				charge_len.append(snappedf(e.pos.distance_to(charge_start), 1.0))
			prev_state = e.state
	var lo := 9999.0
	var hi := 0.0
	var sum := 0.0
	for v in hover_d:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
		sum += float(v)
	print("WITCH sim_seconds=", snappedf(t_total, 0.1), " charges=", charges, " hits_taken=", snappedf((hp0 - w.player.hp) / 13.0, 0.1))
	print("WITCH hover_dist min=", snappedf(lo, 1.0), " mean=", snappedf(sum / maxf(1.0, float(hover_d.size())), 1.0), " max=", snappedf(hi, 1.0))
	print("WITCH closest_during_charge=", snappedf(charge_min, 1.0), " charge_run_lengths=", charge_len)
	print("WITCH state_order=", order)


## Static Hyphal Net node decals at fixed ages (nodes.png): pop-in at 0.05s / 0.10s, full size at 0.3s, then the end-of-life
## fade at 5.0s / 5.5s / 5.9s of a 6s life. Needs a renderer.
func _nodes() -> void:
	_new_world("fun_guy", true)
	var pp: Vector2 = w.player.global_position
	var ages := [0.05, 0.10, 0.30, 5.0, 5.5, 5.9]
	for i in ages.size():
		w.add_decal({"kind": "node", "pos": pp + Vector2(-250.0 + 100.0 * float(i), -60.0), "t": float(ages[i]), "dead": false, "r": 46.0, "life": 6.0})
	await _frames(3)
	await _save("nodes")


## Fun-Guy's Hyphal Net: lets the weapon drop its fruiting nodes among tough goblins (net.png), then opens the
## evolution pick so the ability icon shows on a card (netcard.png). Needs a renderer.
func _net() -> void:
	_new_world("fun_guy", false)
	w.enemies.director_paused = true
	var pp: Vector2 = w.player.global_position
	# stationary goblins spread around the player, so the nodes land apart from him and from each other
	for i in 7:
		var gob = w.enemies.spawn(DB.enemies["goblin"], pp + Vector2.from_angle(0.4 + float(i) * 0.9) * (95.0 + 18.0 * float(i % 3)), 1.0, 1.0)
		gob.speed = 0.0
	var n := 0
	while n < 900 and (w.player.weapon.nodes.size() < 3 or n < 90):
		await get_tree().process_frame
		n += 1
	await _frames(15)
	print("NET nodes=", w.player.weapon.nodes.size(), " frames=", n)
	for k in 3:   # three parked spores (zero velocity), only so the spore drawing can be looked at
		w.player.weapon.spores.append({"pos": pp + Vector2(30.0 + 22.0 * float(k), -40.0 + 10.0 * float(k)), "vel": Vector2.ZERO, "left": 9999.0})
	await _frames(2)
	await _save("net")
	w.player.weapon.spores.clear()
	var late := 0
	while late < 900:   # wait until the oldest node is close to expiring, to look at the end-of-life fade
		await get_tree().process_frame
		late += 1
		var oldest := 0.0
		for nd in w.player.weapon.nodes:
			oldest = maxf(oldest, float(nd["age"]))
		if oldest >= 5.4:
			break
	var ages: Array = []
	for nd in w.player.weapon.nodes:
		ages.append(snappedf(float(nd["age"]), 0.01))
	print("NET late node ages=", ages)
	await _save("net_late")
	w.enemies.wipe_quiet()
	w.dev_set_kit("weapon", 7, 0, 0, 0)
	w.player.weapon.level_up()
	w._queue_owed()
	w._open_owed()
	await _frames(40)
	await _save("netcard")


## Gives the player the dynamite and keg chest weapons, surrounds him with tough goblins and counts how many times the
## pooled explosion sprite fires over 10 game-seconds (headless is fine). Expect roughly one per blast plus aftershocks.
func _blast() -> void:
	_new_world("fun_guy", true)
	w.player.apply_chest_weapon("pickup_dynamite")
	w.player.apply_chest_weapon("pickup_keg")
	var pp: Vector2 = w.player.global_position
	for i in 8:
		w.enemies.spawn(DB.enemies["goblin"], pp + Vector2.from_angle(float(i) * 0.785) * 110.0, 400.0, 1.0)
	var was_active := {}
	var starts := 0
	for n in 600:
		await get_tree().process_frame
		for i in w.fx._sprfx.size():
			var f: Dictionary = w.fx._sprfx[i]
			var on: bool = float(f["t"]) < float(f["life"])
			if on and not was_active.get(i, false):
				starts += 1
			was_active[i] = on
	print("BLAST explosion_sprites_started=", starts, " enemies_alive=", w.enemies.alive_count())


## A character strip (res://art/characters/<--sheet>.png) sliced the way Player does it (hframes = width / 64): every cell,
## then the --idle and --run cycles in playing order, feet line marked. Prints per-cell lowest pixel row and whether the
## art touches the cell edge (SHEET lines, headless-safe). The picture needs a renderer.
func _sheet() -> void:
	var tex: Texture2D = load("res://art/characters/%s.png" % sheet_id)
	var n := int(tex.get_width() / 64)
	print("SHEET ", sheet_id, " cells=", n, " size=", tex.get_size())
	var img := tex.get_image()
	for c in n:
		var low := -1
		var edge := false
		for y in 64:
			for x in 64:
				if img.get_pixel(c * 64 + x, y).a > 0.0:
					low = y
					if x == 0 or x == 63 or y == 0 or y == 63:
						edge = true
		print("SHEET cell ", c, " lowest_row=", low, " edge_contact=", edge)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.09, 0.15)
	bg.size = Vector2(1280.0, 720.0)
	add_child(bg)
	var cells: Array = []
	for c in n:
		cells.append(c)
	var y := 8.0
	y = _sheet_row(tex, n, cells, y, "all cells (sliced by hframes)")
	y = _sheet_row(tex, n, _ints(idle_arg), y, "idle cycle")
	y = _sheet_row(tex, n, _ints(run_arg), y, "run cycle")
	await _frames(4)
	await _save("sheet_" + sheet_id)


func _ints(s: String) -> Array:
	var out: Array = []
	for p in s.split(","):
		if p != "":
			out.append(int(p))
	return out


## One labelled row of sprite cells at 2x (9 per line); returns the y below it.
func _sheet_row(tex: Texture2D, n: int, list: Array, y: float, label: String) -> float:
	if list.is_empty():
		return y
	var l := Label.new()
	l.text = label
	l.position = Vector2(12.0, y)
	add_child(l)
	y += 22.0
	for k in list.size():
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.hframes = n
		sp.frame = int(list[k])
		sp.centered = false
		sp.scale = Vector2(2.0, 2.0)
		sp.position = Vector2(12.0 + 128.0 * float(k % 9), y + 128.0 * floorf(float(k) / 9.0))
		add_child(sp)
		var ground := ColorRect.new()
		ground.color = Color(0.45, 0.4, 0.6)
		ground.size = Vector2(128.0, 1.0)
		ground.position = sp.position + Vector2(0.0, 124.0)
		add_child(ground)
	return y + 128.0 * ceilf(float(list.size()) / 9.0) + 6.0


## Which enemy defs actually spawn in Acts II and III, how many of each, and when the first one showed up.
func _census() -> void:
	_new_world("paladin", false)
	w.dev_max_build(0, 0, 0, 0, 0, 0)
	var seen: Dictionary = {}
	var first: Dictionary = {}
	var max_alive := 0
	for act_i in [1, 2]:
		w.acts.begin_act(act_i)
		var stop: float = float(DB.acts[act_i + 1].clock_start) - 10.0 if act_i + 1 < DB.acts.size() else 1340.0
		var n := 0
		while w.run_time < stop:
			await get_tree().process_frame
			n += 1
			if w.levelup.visible and w.levelup._armed and w.levelup._choices.size() > 0:
				w.levelup._pick(0)   # a pending level-up pauses the sim, so take the first card
			if n > 60 * 480:   # safety cap: ~8 game-minutes per act even if a boss holds the clock
				break
			if n % 6 != 0:
				continue
			max_alive = maxi(max_alive, w.enemies.alive_count())
			for e in w.enemies.active:
				var id: String = String(e.def.id)
				if not seen.has(id):
					seen[id] = {}
					first[id] = snappedf(w.run_time, 1.0)
				seen[id][e.uid] = true
		print("CENSUS_ACT ", act_i, " reached t=", snappedf(w.run_time, 1.0), " level=", w.player.level, " kills=", w.player.kills)
	var ids: Array = seen.keys()
	ids.sort()
	for id in ids:
		print("CENSUS ", id, " spawned=", seen[id].size(), " first_seen_t=", first[id])
	print("CENSUS max_alive=", max_alive)
