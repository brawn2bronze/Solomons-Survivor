class_name DruidKit
extends RefCounted
## The Druid: Rootquake (weapon, behavior "rootquake") and Wild Shape (passive, behavior "wild_shape").
## Every evolution is implemented inline with has_evo / evo_param. Numbers live in the .tres files.

const LEAF := Color(0.45, 0.8, 0.35)
const BARK := Color(0.42, 0.27, 0.17)
const AMBER := Color(1.0, 0.68, 0.25)
const GHOST := Color(0.6, 0.95, 0.8)


# =============================================================================================== weapon
class Rootquake extends Ability:
	const SPEED := 520.0             # px/s the roots tear along the ground
	const STEP := 17.0               # px between two root spikes
	var reload_t := 0.8
	var slams := 0
	var lines: Array = []            # {from, dir, len, head, hit, dmg, spikes, back, ...}
	var stubs: Array = []            # splinterstorm: {pos, t, slam}
	var oaks: Array = []             # ancient_oak
	var hedges: Array = []           # thicket
	var statues: Array = []          # amber_tomb
	var knots: Array = []            # strangler_fig: {slam, t, uids, es}
	var stats := {"slams": 0, "hits": 0, "pins": 0, "returns": 0, "oaks": 0, "stub_blasts": 0, "hedge_hits": 0, "statues": 0, "shatters": 0, "world": 0, "dragged": 0, "blocked": 0, "prey_hits": 0}
	var tex_root: Texture2D
	var tex_oak: Texture2D
	var tex_amber: Texture2D

	func on_ready() -> void:
		tex_root = DB.texture("res://art/fx/roots.png")
		tex_oak = DB.texture("res://art/fx/oak.png")
		tex_amber = DB.texture("res://art/fx/amber_statue.png")
		KitLayer.attach(player, Callable(self, "_draw_over"), 1)

	func update(delta: float) -> void:
		_step_lines(delta)
		_step_stubs(delta)
		_step_oaks(delta)
		_step_hedges(delta)
		_step_statues(delta)
		_step_knots(delta)
		reload_t -= delta
		if reload_t > 0.0:
			return
		var tgt: EnemyManager.E = player.target()
		if tgt == null or not tgt.alive or tgt.pos.distance_to(player.global_position) > float(p["length"]) * player.stat("area") + 20.0:
			return
		reload_t = float(p["reload_time"]) * cd()
		var hit: float = player.play_attack(tgt.pos - player.global_position, reload_t * 0.9)
		var uid: int = tgt.uid
		after(hit, func() -> void: _slam(tgt, uid))

	## The staff meets the ground.
	func _slam(tgt: EnemyManager.E, uid: int) -> void:
		slams += 1
		stats["slams"] += 1
		var o: Vector2 = player.global_position
		var dir: Vector2 = player.aim_dir()
		if tgt.alive and tgt.uid == uid:
			dir = (tgt.pos - o).normalized()
		var len_px: float = float(p["length"]) * player.stat("area")
		var n: int = player.scaled_count(int(p["lines"]))
		var spread: float = deg_to_rad(float(p["spread"]))
		var big := has_evo("world_root") and slams % int(evo_param("world_root", "every", 6)) == 0
		if big:
			stats["world"] += 1
			n = maxi(int(evo_param("world_root", "lines", 8)), n)
			spread = TAU / float(n)
			len_px *= float(evo_param("world_root", "length_mult", 1.25))
			world().fx.float_text(o + Vector2(0, -52), "WORLD ROOT", AMBER, 17)
			world().fx.ring(o, 14.0, len_px * 0.7, 0.45, LEAF, 5.0, FxManager.PRIO_IMPORTANT)
			Game.shake(8.0)
		for i in n:
			var a: float = (float(i) - float(n - 1) * 0.5) * spread
			_line(o, dir.rotated(a), len_px, i == (n - 1) / 2)
		if has_evo("thicket") and n >= 2:
			_grow_hedge(o, dir, spread * float(n - 1) if not big else TAU, len_px * 0.8)
		if has_evo("strangler_fig"):
			knots.append({"slam": slams, "t": 0.0, "es": [], "tick": 0.0})
		world().fx.ring(o, 6.0, 38.0, 0.25, AMBER, 3.0)
		world().fx.disc(o, 4.0, 26.0, 0.3, Color(0.35, 0.25, 0.15, 0.4))
		for k in 8:
			world().fx.emit(o, Vector2(randf_range(-70.0, 70.0), randf_range(-90.0, -20.0)), 0.45, 3.0, BARK if k % 2 == 0 else LEAF, 0, 2.0, 260.0, false)
		Audio.sfx("root_quake", -4.0, 0.85 if big else 1.0)
		Game.shake(2.5)

	func _line(from: Vector2, dir: Vector2, len_px: float, lead: bool) -> void:
		var spikes: Array = []
		var n := int(len_px / STEP)
		for i in n:
			var side: float = (1.0 if i % 2 == 0 else -1.0) * randf_range(1.0, 5.0)
			spikes.append({"at": from + dir * (14.0 + STEP * float(i)) + dir.orthogonal() * side, "d": 14.0 + STEP * float(i), "cell": randi() % 3, "k": randf_range(0.8, 1.15), "born": -1.0, "flip": randf() < 0.5})
		var d := {"kind": "custom", "pos": from, "t": 0.0, "dead": false, "draw": Callable(self, "_draw_line"), "spikes": spikes, "tip": spikes.size() - 1}
		world().add_decal(d)
		lines.append({"from": from, "dir": dir, "len": len_px, "head": 10.0, "hit": {}, "dmg": dmg(), "decal": d, "back": false, "wait": 0.0, "lead": lead, "slam": slams, "done": false, "end_t": 0.0, "far": null, "far_uid": 0, "far_d": 0.0})
		if has_evo("splinterstorm"):
			_trip_stubs(from, from + dir * len_px)

	func _strike(e: EnemyManager.E, ln: Dictionary, mult: float) -> void:
		var dir: Vector2 = ln["dir"]
		var amount: float = float(ln["dmg"]) * mult
		if e.marks.has("prey"):          # Alpha: the wolf marked it
			amount *= float((e.marks["prey"] as Dictionary).get("taken", 1.4))
			stats["prey_hits"] += 1
		var at: Vector2 = e.pos
		var tomb: bool = has_evo("amber_tomb") and float(e.def.boss_time) <= 0.0
		stats["hits"] += 1
		world().enemies.slow(e, float(p["slow"]), float(p["slow_time"]))
		world().enemies.damage(e, amount, dir, 40.0, LEAF)
		if tomb and not e.alive:
			_entomb(at)

	func _step_lines(delta: float) -> void:
		var mgr: EnemyManager = world().enemies
		var width: float = float(p["width"]) * player.stat("area")
		for i in range(lines.size() - 1, -1, -1):
			var ln: Dictionary = lines[i]
			var d: Dictionary = ln["decal"]
			d["t"] = float(d["t"]) + delta
			if bool(ln["done"]):
				ln["end_t"] = float(ln["end_t"]) + delta
				if float(ln["end_t"]) > 0.7:
					d["dead"] = true
					lines.remove_at(i)
				continue
			if float(ln["wait"]) > 0.0:
				ln["wait"] = float(ln["wait"]) - delta
				continue
			var from: Vector2 = ln["from"]
			var dir: Vector2 = ln["dir"]
			var h0: float = ln["head"]
			var h1: float = h0 + SPEED * delta * (-1.15 if bool(ln["back"]) else 1.0)
			ln["head"] = h1
			for sp in d["spikes"]:       # spikes pop up (or are pulled back in) as the front passes them
				var sd: float = sp["d"]
				if not bool(ln["back"]) and float(sp["born"]) < 0.0 and sd <= h1:
					sp["born"] = d["t"]
					if randf() < 0.4:
						world().fx.emit(sp["at"], Vector2(randf_range(-25.0, 25.0), -60.0), 0.35, 2.5, BARK, 0, 2.0, 220.0, false)
				elif bool(ln["back"]) and sd >= h1 and sd <= h0:
					sp["born"] = d["t"]
			var hit: Dictionary = ln["hit"]
			for e in mgr.query_segment(from + dir * minf(h0, h1), from + dir * maxf(h0, h1), width):
				if hit.has(e.uid):
					continue
				hit[e.uid] = true
				var along: float = (e.pos - from).dot(dir)
				if along > float(ln["far_d"]):
					ln["far"] = e
					ln["far_uid"] = e.uid
					ln["far_d"] = along
				_strike(e, ln, float(evo_param("heartwood", "mult", 0.7)) if bool(ln["back"]) else 1.0)
				if bool(ln["back"]):
					stats["returns"] += 1
				if e.alive and not bool(ln["back"]):
					for kn in knots:
						if int(kn["slam"]) == int(ln["slam"]) and not (kn["es"] as Array).has(e):
							(kn["es"] as Array).append(e)
			if not bool(ln["back"]) and h1 >= float(ln["len"]):
				_line_end(ln)
			elif bool(ln["back"]) and h1 <= 10.0:
				ln["done"] = true

	## The front has reached the end of the line.
	func _line_end(ln: Dictionary) -> void:
		var from: Vector2 = ln["from"]
		var dir: Vector2 = ln["dir"]
		var tip: Vector2 = from + dir * float(ln["len"])
		if has_evo("impaler"):
			var e: EnemyManager.E = ln["far"]
			if e != null and e.alive and e.uid == int(ln["far_uid"]):
				tip = e.pos
				stats["pins"] += 1
				if float(e.def.boss_time) <= 0.0:
					e.stun = maxf(e.stun, float(evo_param("impaler", "pin", 1.5)) * (0.5 if e.is_elite else 1.0))
					e.knock = Vector2.ZERO
				world().fx.star(tip + Vector2(0, -10), 18.0, AMBER, 0.2)
				Audio.sfx("root_spike", -4.0, 0.8)
				var spikes: Array = (ln["decal"] as Dictionary)["spikes"]
				spikes.append({"at": tip + Vector2(0, 5), "d": float(ln["far_d"]), "cell": 1, "k": 2.0, "born": (ln["decal"] as Dictionary)["t"], "flip": false, "hold": 1.0})
				world().enemies.damage(e, float(ln["dmg"]) * float(evo_param("impaler", "mult", 0.8)), dir, 0.0, AMBER)
		if bool(ln["lead"]) and has_evo("ancient_oak") and int(ln["slam"]) % int(evo_param("ancient_oak", "every", 5)) == 0:
			var reach: float = minf(float(ln["len"]), maxf(70.0, minf(float(ln["far_d"]) if float(ln["far_d"]) > 0.0 else 999.0, 170.0)))
			_plant_oak(from + dir * reach)
		if has_evo("splinterstorm"):
			for k in int(evo_param("splinterstorm", "stubs", 4)):
				while stubs.size() >= int(evo_param("splinterstorm", "max_stubs", 20)):
					(stubs.pop_front()["decal"] as Dictionary)["dead"] = true
				var at: Vector2 = from + dir * float(ln["len"]) * (0.16 + 0.84 * float(k) / float(maxi(1, int(evo_param("splinterstorm", "stubs", 4)) - 1)))
				var d := {"kind": "custom", "pos": at, "t": 0.0, "dead": false, "draw": Callable(self, "_draw_stub")}
				world().add_decal(d)
				stubs.append({"pos": at, "t": 0.0, "slam": int(ln["slam"]), "decal": d})
		if has_evo("heartwood"):
			ln["back"] = true
			ln["wait"] = float(evo_param("heartwood", "pause", 0.22))
			ln["hit"] = {}
			ln["head"] = float(ln["len"])
		else:
			ln["done"] = true

	## ---- Splinterstorm -------------------------------------------------------------------------------------
	func _trip_stubs(a: Vector2, b: Vector2) -> void:
		var n := 0
		for i in range(stubs.size() - 1, -1, -1):
			var s: Dictionary = stubs[i]
			if int(s["slam"]) == slams:
				continue
			var pos: Vector2 = s["pos"]
			if Geometry2D.get_closest_point_to_segment(pos, a, b).distance_to(pos) < float(evo_param("splinterstorm", "trip", 34.0)):
				(s["decal"] as Dictionary)["dead"] = true
				stubs.remove_at(i)
				after(0.05 + a.distance_to(pos) / SPEED, func() -> void: _blow_stub(pos))
				n += 1

	func _blow_stub(pos: Vector2) -> void:
		stats["stub_blasts"] += 1
		var r: float = float(evo_param("splinterstorm", "radius", 50.0)) * player.stat("area")
		world().fx.ring(pos, 5.0, r, 0.25, LEAF, 3.0)
		for k in 10:
			world().fx.emit(pos, Vector2.from_angle(TAU * float(k) / 10.0) * r * 3.2, 0.28, 3.0, BARK if k % 2 == 0 else LEAF, 0, 3.0, 0.0, false)
		Audio.sfx("root_spike", -8.0, 1.3)
		for e in world().enemies.query_circle(pos, r):
			world().enemies.damage(e, dmg(float(evo_param("splinterstorm", "mult", 0.6))), (e.pos - pos).normalized(), 90.0, LEAF)

	func _step_stubs(delta: float) -> void:
		for i in range(stubs.size() - 1, -1, -1):
			var s: Dictionary = stubs[i]
			s["t"] = float(s["t"]) + delta
			(s["decal"] as Dictionary)["t"] = s["t"]
			if float(s["t"]) > float(evo_param("splinterstorm", "life", 7.0)):
				(s["decal"] as Dictionary)["dead"] = true
				stubs.remove_at(i)

	## ---- things that stand in the way: oaks and amber statues ------------------------------------------------
	func _shove_out(pos: Vector2, r: float) -> void:
		for e in world().enemies.query_ground_circle(pos, r):
			if float(e.def.boss_time) > 0.0:
				continue
			var off: Vector2 = e.pos - pos
			var want: float = r + e.radius
			if off.length() < want:
				# slide around the obstacle instead of sticking to it
				var out: Vector2 = off.normalized() if off.length() > 0.5 else Vector2.RIGHT
				var side: float = signf(out.cross((player.global_position - pos).normalized()))
				e.pos = pos + out.rotated(0.02 * (side if side != 0.0 else 1.0)) * want
				stats["blocked"] += 1

	func _plant_oak(pos: Vector2) -> void:
		stats["oaks"] += 1
		while oaks.size() >= int(evo_param("ancient_oak", "max_oaks", 2)):
			oaks.pop_front()
		oaks.append({"pos": pos, "t": 0.0, "life": float(evo_param("ancient_oak", "life", 7.0)), "tick": 0.0})
		var r: float = float(evo_param("ancient_oak", "burst", 72.0)) * player.stat("area")
		for e in world().enemies.query_circle(pos, r):
			world().enemies.damage(e, dmg(float(evo_param("ancient_oak", "mult", 1.6))), (e.pos - pos).normalized(), 220.0, LEAF)
		world().fx.ring(pos, 10.0, r, 0.35, LEAF, 4.0)
		for k in 16:
			world().fx.emit(pos + Vector2(0, -30), Vector2(randf_range(-110.0, 110.0), randf_range(-90.0, 30.0)), 0.8, 3.0, LEAF if k % 3 != 0 else AMBER, 0, 2.2, 90.0, false)
		Audio.sfx("oak_grow", -4.0)
		Game.shake(5.0)

	func _step_oaks(delta: float) -> void:
		for i in range(oaks.size() - 1, -1, -1):
			var o: Dictionary = oaks[i]
			o["t"] = float(o["t"]) + delta
			if float(o["t"]) > float(o["life"]):
				oaks.remove_at(i)
				continue
			_shove_out(o["pos"], float(evo_param("ancient_oak", "block", 34.0)))
			world().projectiles.intercept(o["pos"] + Vector2(0, -12), 24.0, "destroy")

	func _entomb(pos: Vector2) -> void:
		if statues.size() >= int(evo_param("amber_tomb", "max_statues", 10)):
			return
		stats["statues"] += 1
		statues.append({"pos": pos, "t": 0.0})
		world().fx.star(pos + Vector2(0, -8), 14.0, AMBER, 0.2)

	func _step_statues(delta: float) -> void:
		for i in range(statues.size() - 1, -1, -1):
			var s: Dictionary = statues[i]
			s["t"] = float(s["t"]) + delta
			var pos: Vector2 = s["pos"]
			if float(s["t"]) < float(evo_param("amber_tomb", "life", 2.4)):
				_shove_out(pos, 13.0)
				continue
			statues.remove_at(i)
			stats["shatters"] += 1
			var r: float = float(evo_param("amber_tomb", "radius", 54.0)) * player.stat("area")
			world().fx.ring(pos, 6.0, r, 0.25, AMBER, 3.0)
			for k in 12:
				world().fx.emit(pos + Vector2(0, -8), Vector2.from_angle(TAU * float(k) / 12.0) * r * 3.0, 0.32, 3.5, AMBER if k % 3 != 0 else Color(1.0, 0.92, 0.6), 0, 3.0, 60.0, true)
			Audio.sfx("amber_shatter", -8.0)
			for e in world().enemies.query_circle(pos, r):
				world().enemies.damage(e, dmg(float(evo_param("amber_tomb", "mult", 0.6))), (e.pos - pos).normalized(), 110.0, AMBER)

	## ---- Thicket: thorns fill the wedge between the lines -----------------------------------------------------
	func _grow_hedge(o: Vector2, dir: Vector2, arc: float, r: float) -> void:
		while hedges.size() >= int(evo_param("thicket", "max_hedges", 2)):
			(hedges.pop_front()["decal"] as Dictionary)["dead"] = true
		var thorns: Array = []
		var n := int(clampf(arc * r / 9.0, 14.0, 90.0))
		for k in n:
			var a: float = (randf() - 0.5) * arc
			thorns.append([o + dir.rotated(a) * r * sqrt(randf_range(0.06, 1.0)), randi() % 3, randf_range(0.55, 0.85), randf() * 0.35])
		var d := {"kind": "custom", "pos": o, "t": 0.0, "dead": false, "draw": Callable(self, "_draw_hedge"), "thorns": thorns, "life": float(evo_param("thicket", "life", 3.5))}
		world().add_decal(d)
		hedges.append({"o": o, "dir": dir, "arc": arc, "r": r, "t": 0.0, "tick": 0.3, "decal": d})

	func _step_hedges(delta: float) -> void:
		for i in range(hedges.size() - 1, -1, -1):
			var hg: Dictionary = hedges[i]
			hg["t"] = float(hg["t"]) + delta
			(hg["decal"] as Dictionary)["t"] = hg["t"]
			if float(hg["t"]) > float(evo_param("thicket", "life", 3.5)):
				(hg["decal"] as Dictionary)["dead"] = true
				hedges.remove_at(i)
				continue
			hg["tick"] = float(hg["tick"]) - delta
			if float(hg["tick"]) > 0.0:
				continue
			hg["tick"] = 0.4
			for e in world().enemies.query_ground_circle(hg["o"], float(hg["r"])):
				var off: Vector2 = e.pos - (hg["o"] as Vector2)
				if absf((hg["dir"] as Vector2).angle_to(off)) <= float(hg["arc"]) * 0.5 + 0.06:
					stats["hedge_hits"] += 1
					world().enemies.slow(e, float(evo_param("thicket", "slow", 0.5)), 0.6)
					world().enemies.damage(e, dmg(float(evo_param("thicket", "mult", 0.16))), Vector2.ZERO, 0.0, LEAF)

	## ---- Strangler Fig: everything one slam caught is reeled into a knot ----------------------------------------
	func _step_knots(delta: float) -> void:
		for i in range(knots.size() - 1, -1, -1):
			var kn: Dictionary = knots[i]
			kn["t"] = float(kn["t"]) + delta
			var t0 := 0.35
			if float(kn["t"]) < t0:
				continue
			if float(kn["t"]) > t0 + float(evo_param("strangler_fig", "time", 0.6)):
				knots.remove_at(i)
				continue
			kn["tick"] = float(kn["tick"]) - delta
			if float(kn["tick"]) > 0.0:
				continue
			kn["tick"] = 0.1
			var es: Array = (kn["es"] as Array).filter(func(e): return e.alive)
			kn["es"] = es
			if es.size() < 2:
				continue
			var mid := Vector2.ZERO
			for e in es:
				mid += e.pos
			mid /= float(es.size())
			kn["mid"] = mid
			for e in es:
				stats["dragged"] += 1
				world().enemies.pull(e, mid, 500.0, minf(float(evo_param("strangler_fig", "pull", 95.0)), e.pos.distance_to(mid) * 1.6))

	## ---- drawing -----------------------------------------------------------------------------------------------
	func _spike(c: CanvasItem, at: Vector2, cell: int, k: float, up: float, flip: bool, tint: Color = Color.WHITE) -> void:
		if tex_root == null or up <= 0.02:
			return
		var w: float = tex_root.get_width() / 3.0
		var h: float = float(tex_root.get_height())
		# the spike rises out of the ground: only its top `up` share is visible, standing on the ground line
		var vis: float = maxf(1.0, roundf(h * up))
		var r := Rect2((at - Vector2(w * k * 0.5, vis * k)).round(), Vector2(w * k * (-1.0 if flip else 1.0), vis * k))
		c.draw_texture_rect_region(tex_root, r, Rect2(w * float(cell), 0.0, w, vis), tint)

	func _draw_line(c: CanvasItem, d: Dictionary) -> void:
		var t: float = d["t"]
		for sp in d["spikes"]:
			var b: float = sp["born"]
			if b < 0.0:
				continue
			var age: float = t - b
			var hold: float = 0.3 + float(sp.get("hold", 0.0))
			var up: float = minf(1.0, age * 11.0) if age < hold else clampf(1.0 - (age - hold) * 2.4, 0.0, 1.0)
			var at: Vector2 = sp["at"]
			c.draw_rect(Rect2((at + Vector2(-6, -1)).round(), Vector2(12, 3)), Color(0.12, 0.08, 0.05, 0.5 * clampf(1.4 - age, 0.0, 1.0)))
			_spike(c, at, int(sp["cell"]), float(sp["k"]), up, bool(sp["flip"]))

	func _draw_stub(c: CanvasItem, d: Dictionary) -> void:
		var glow: float = 0.5 + 0.5 * sin(float(d["t"]) * 5.0)
		c.draw_circle(d["pos"], 8.0, Color(AMBER.r, AMBER.g, AMBER.b, 0.12 + 0.12 * glow))
		_spike(c, d["pos"], 2, 0.75, minf(0.75, float(d["t"]) * 6.0), false, Color.WHITE.lerp(AMBER, 0.25 + 0.35 * glow))

	func _draw_hedge(c: CanvasItem, d: Dictionary) -> void:
		var t: float = d["t"]
		var out: float = clampf((float(d["life"]) - t) * 2.5, 0.0, 1.0)
		for th in d["thorns"]:
			_spike(c, th[0], int(th[1]), float(th[2]), clampf((t - float(th[3])) * 6.0, 0.0, 0.8) * out, false, Color(0.75, 1.0, 0.7))

	func _draw_over(c: KitLayer) -> void:
		for o in oaks:
			var t: float = o["t"]
			var grow: float = minf(1.0, t * 4.5)
			var fade: float = clampf((float(o["life"]) - t) * 2.0, 0.0, 1.0)
			var pos: Vector2 = o["pos"]
			c.draw_set_transform(pos, 0.0, Vector2(1.0, 0.4))
			c.draw_circle(Vector2.ZERO, 30.0 * grow, Color(0, 0, 0, 0.3 * fade))
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if tex_oak != null:
				var k: float = grow * (1.0 + 0.12 * sin(minf(t * 9.0, PI)))
				var size: Vector2 = tex_oak.get_size() * Vector2(lerpf(0.7, 1.0, grow), k)
				# see-through while the druid stands behind it
				var a: float = 0.55 if player.global_position.y < pos.y and player.global_position.distance_to(pos + Vector2(0, -30)) < 46.0 else 1.0
				c.draw_texture_rect(tex_oak, Rect2((pos + Vector2(-size.x * 0.5, 6.0 - size.y)).round(), size), false, Color(1, 1, 1, fade * a))
		for s in statues:
			var t2: float = s["t"]
			var left: float = float(evo_param("amber_tomb", "life", 2.4)) - t2
			var shake: float = sin(t2 * 60.0) * 1.0 if left < 0.5 else 0.0
			var hot: float = clampf(1.0 - left * 2.0, 0.0, 1.0)
			c.draw_circle((s["pos"] as Vector2) + Vector2(0, -8), 14.0, Color(AMBER.r, AMBER.g, AMBER.b, 0.12 + 0.25 * hot))
			KitLayer.cell(c, tex_amber, 1, 0, (s["pos"] as Vector2) + Vector2(shake, -9.0), Color.WHITE.lerp(Color(1.6, 1.4, 1.0), hot), minf(1.0, 0.5 + t2 * 5.0))
		for kn in knots:
			if kn.has("mid"):
				for e in kn["es"]:
					if e.alive:
						c.draw_polyline(WeaponBehaviors.jagged(e.pos, kn["mid"], 5, 3.0), Color(BARK.r, BARK.g, BARK.b, 0.9), 3.0)
						c.draw_line(e.pos, kn["mid"], Color(LEAF.r, LEAF.g, LEAF.b, 0.5), 1.0)

	func hud_line() -> String:
		return "READY" if reload_t <= 0.0 else "RELOAD"


# =============================================================================================== passive
class WildShape extends Ability:
	enum Form { NONE, WOLF, BEAR, STAG }
	const NAMES := ["", "WOLF", "BEAR", "STAG"]
	const COLS := [Color(0.6, 0.95, 0.8), Color(0.62, 0.8, 1.0), Color(1.0, 0.72, 0.35), Color(0.6, 1.0, 0.55)]
	var form := Form.NONE
	var form_t := 0.0                 # seconds in this form
	var still_t := 0.0
	var run_t := 0.0
	var run_dir := Vector2.ZERO
	var bite_t := 0.0
	var trample_t := 0.0
	var moon_t := 12.0                # full_moon: seconds to the next one
	var moon_left := 0.0
	var charge_cd := 0.0
	var pack_cd := 0.0
	var ward_cd := 0.0                # hibernate: seconds until the next blocked hit
	var swat_cd := 0.0
	var crown_cd := 0.0
	var clock := 0.0
	var leaps: Array = []             # bite animations {from, e, uid, at, t, dmg}
	var charges: Array = []           # stag_charge {pos, dir, left, hit}
	var pack: Array = []              # hunting_party {pos, e, uid, t, bite}
	var guards: Array = []            # grove_guardian {pos, t, tick, swat}
	var stats := {"shifts": 0, "bites": 0, "tramples": 0, "marks": 0, "charges": 0, "charge_hits": 0, "moons": 0, "party_bites": 0, "healed": 0.0, "blocked": 0, "swats": 0, "guards": 0, "lured": 0, "cleared": 0, "crowns": 0}
	var tex: Texture2D

	func on_ready() -> void:
		tex = DB.texture("res://art/fx/spirits.png")
		KitLayer.attach(player, Callable(self, "_draw_over"), 4)

	## True while the power of `f` is on (all three during a Full Moon).
	func has_form(f: int) -> bool:
		return form == f or moon_left > 0.0

	func update(delta: float) -> void:
		clock += delta
		form_t += delta
		charge_cd -= delta
		pack_cd -= delta
		ward_cd -= delta
		swat_cd -= delta
		crown_cd -= delta
		_read_feet(delta)
		_step_moon(delta)
		if has_form(Form.WOLF):
			_wolf(delta)
		if has_form(Form.STAG):
			_stag(delta)
		if has_form(Form.BEAR):
			_bear(delta)
		_step_leaps(delta)
		_step_charges(delta)
		_step_pack(delta)
		_step_guards(delta)

	## ---- which spirit the way you move calls -----------------------------------------------------------------
	func _read_feet(delta: float) -> void:
		var dir: Vector2 = player.move_input
		if dir.length() < 0.2 and player.dash_t <= 0.0:
			still_t += delta
			run_t = 0.0
		else:
			still_t = 0.0
			dir = dir.normalized()
			if run_dir.length() > 0.1 and absf(run_dir.angle_to(dir)) > 0.9:      # a sharp turn breaks the run, a curve does not
				run_t = 0.0
			run_dir = dir if run_dir.length() < 0.1 else run_dir.lerp(dir, minf(1.0, delta * 5.0))
			run_t += delta
		var want := form
		if still_t >= float(p["bear_delay"]):
			want = Form.BEAR
		elif still_t <= 0.0:
			if run_t >= float(p["stag_delay"]):
				want = Form.STAG
			elif form == Form.STAG or form == Form.BEAR or form == Form.NONE:
				if world().enemies.query_circle(player.global_position, float(p["wolf_range"])).size() >= 1:
					want = Form.WOLF
				elif form != Form.STAG:
					want = Form.NONE
				elif run_t < 0.1:
					want = Form.NONE
			elif form == Form.WOLF and form_t > 1.0 and world().enemies.query_circle(player.global_position, float(p["wolf_range"]) * 1.4).is_empty():
				want = Form.NONE
		if want != form:
			_shift(want)

	func _shift(to: int) -> void:
		var old := form
		var old_t := form_t
		form = to as Form
		form_t = 0.0
		_stag_buff()
		if old == Form.BEAR and has_evo("grove_guardian") and old_t >= float(evo_param("grove_guardian", "min_time", 0.8)):
			_leave_guardian()
		if to == Form.NONE:
			return
		stats["shifts"] += 1
		bite_t = minf(bite_t, 0.25)
		var c: Vector2 = player.global_position
		var col: Color = COLS[to]
		world().fx.ring(c, 8.0, 34.0, 0.3, col, 2.5)
		for k in 7:
			world().fx.emit(c + Vector2(randf_range(-12.0, 12.0), -6.0), Vector2(randf_range(-20.0, 20.0), -60.0), 0.5, 3.0, col, 0, 2.0, 0.0, true)
		match to:
			Form.WOLF: Audio.sfx("spirit_shift", -13.0, 1.25)
			Form.BEAR: Audio.sfx("bear_roar", -13.0)
			Form.STAG: Audio.sfx("spirit_shift", -13.0, 0.9)
		if has_evo("antler_crown") and crown_cd <= 0.0:
			_crown(c)
		if has_evo("hunting_party") and pack_cd <= 0.0:
			_call_pack(c)

	func _stag_buff() -> void:
		if has_form(Form.STAG):
			player.add_buff("stag", 9999.0, {}, {"move_speed": 1.0 + float(p["stag_speed"])})
		else:
			player.remove_buff("stag")

	func _step_moon(delta: float) -> void:
		if not has_evo("full_moon"):
			return
		if moon_left > 0.0:
			moon_left -= delta
			if moon_left <= 0.0:
				moon_t = float(evo_param("full_moon", "every", 30.0))
				_stag_buff()
			return
		moon_t -= delta
		if moon_t <= 0.0:
			moon_left = float(evo_param("full_moon", "life", 6.0))
			stats["moons"] += 1
			_stag_buff()
			world().fx.float_text(player.global_position + Vector2(0, -56), "FULL MOON", Color(0.85, 0.92, 1.0), 18)
			world().fx.ring(player.global_position, 10.0, 160.0, 0.6, Color(0.8, 0.9, 1.0), 4.0, FxManager.PRIO_IMPORTANT)
			Audio.sfx("wolf_howl", -4.0)

	## ---- Wolf ---------------------------------------------------------------------------------------------------
	func _wolf(delta: float) -> void:
		bite_t -= delta
		if bite_t > 0.0:
			return
		var c: Vector2 = player.global_position
		var best: EnemyManager.E = null
		var fresh := has_evo("alpha")
		for e in world().enemies.query_circle(c, float(p["wolf_range"])):
			if best == null:
				best = e
				continue
			var a: bool = fresh and e.marks.has("prey")
			var b: bool = fresh and best.marks.has("prey")
			if (b and not a) or (a == b and e.pos.distance_squared_to(c) < best.pos.distance_squared_to(c)):
				best = e
		if best == null:
			bite_t = 0.15
			return
		bite_t = float(p["wolf_rate"]) * cd()
		leaps.append({"from": c + Vector2(0, -8), "e": best, "uid": best.uid, "at": best.pos, "t": 0.0, "mult": 1.0})

	func _step_leaps(delta: float) -> void:
		for i in range(leaps.size() - 1, -1, -1):
			var l: Dictionary = leaps[i]
			var e: EnemyManager.E = l["e"]
			var live: bool = e.alive and e.uid == int(l["uid"])
			if live:
				l["at"] = e.pos
			var was: float = l["t"]
			l["t"] = was + delta
			if was < 0.16 and float(l["t"]) >= 0.16 and live:
				_bite(e, l["from"], float(l["mult"]))
				stats["bites"] += 1
			if float(l["t"]) > 0.34:
				leaps.remove_at(i)

	func _bite(e: EnemyManager.E, from: Vector2, mult: float) -> void:
		var dir: Vector2 = (e.pos - from).normalized()
		world().fx.slash_arc(e.pos, dir.angle(), 15.0, 1.6, COLS[Form.WOLF], 1.0, 0.16)
		world().fx.slash_arc(e.pos, dir.angle(), 15.0, 1.6, Color.WHITE, -1.0, 0.12)
		Audio.sfx("wolf_bite", -10.0)
		if has_evo("alpha"):
			stats["marks"] += 1
			world().enemies.mark(e, "prey", float(evo_param("alpha", "time", 6.0)), "alpha", {"taken": float(evo_param("alpha", "taken", 1.5))})
		world().enemies.damage(e, dmg(mult), dir, 60.0, COLS[Form.WOLF])

	## ---- Stag ---------------------------------------------------------------------------------------------------
	func _stag(delta: float) -> void:
		trample_t -= delta
		var c: Vector2 = player.global_position
		if trample_t <= 0.0 and player.is_moving():
			trample_t = 0.12
			for e in world().enemies.query_circle(c + run_dir * 10.0, float(p["trample_radius"])):
				if float(e.hit_gate.get("trample", 0.0)) > 0.0:
					continue
				stats["tramples"] += 1
				var away: Vector2 = ((e.pos - c).normalized() + run_dir * 0.6).normalized()
				world().enemies.damage(e, dmg(float(p["trample_mult"])), away, 260.0, COLS[Form.STAG])
				e.hit_gate["trample"] = 0.5
				e.contact_cd = maxf(e.contact_cd, 0.3)      # thrown aside, it cannot bite back at once
				world().fx.hit_sparks(e.pos, away, COLS[Form.STAG], 4)
		if has_evo("stag_charge") and charge_cd <= 0.0 and run_t >= float(evo_param("stag_charge", "run", 2.0)):
			charge_cd = float(evo_param("stag_charge", "cooldown", 3.0))
			stats["charges"] += 1
			charges.append({"pos": c, "dir": run_dir.normalized(), "left": float(evo_param("stag_charge", "distance", 340.0)), "hit": {}})
			Audio.sfx("stag_charge", -5.0)

	func _step_charges(delta: float) -> void:
		for i in range(charges.size() - 1, -1, -1):
			var ch: Dictionary = charges[i]
			var step: float = 470.0 * delta
			var dir: Vector2 = ch["dir"]
			var pos: Vector2 = (ch["pos"] as Vector2) + dir * step
			ch["pos"] = pos
			ch["left"] = float(ch["left"]) - step
			if randf() < 0.7:
				world().fx.emit(pos + Vector2(randf_range(-10.0, 10.0), 0), Vector2(0, -20), 0.35, 4.0, COLS[Form.STAG], 0, 2.0, 0.0, true)
			var hit: Dictionary = ch["hit"]
			for e in world().enemies.query_circle(pos, float(evo_param("stag_charge", "width", 28.0))):
				if not hit.has(e.uid):
					hit[e.uid] = true
					stats["charge_hits"] += 1
					var side: Vector2 = dir.orthogonal() * signf(dir.cross(e.pos - pos) + 0.01)
					world().enemies.damage(e, dmg(float(evo_param("stag_charge", "mult", 2.5))), side + dir * 0.4, 300.0, COLS[Form.STAG])
			if float(ch["left"]) <= 0.0:
				world().fx.ring(pos, 6.0, 34.0, 0.3, COLS[Form.STAG], 3.0)
				charges.remove_at(i)

	## ---- Bear ---------------------------------------------------------------------------------------------------
	func _bear(delta: float) -> void:
		if has_evo("hibernate") and form == Form.BEAR:
			var h: float = player.max_hp * float(evo_param("hibernate", "regen", 0.02)) * delta
			if player.hp < player.max_hp:
				stats["healed"] += h
				player.heal(h)
		if has_evo("bear_swat") and swat_cd <= 0.0:
			var c: Vector2 = player.global_position
			var near: Array = world().enemies.query_circle(c, float(evo_param("bear_swat", "range", 34.0)))
			if not near.is_empty():
				swat_cd = float(evo_param("bear_swat", "every", 0.8)) * cd()
				_swat(c, (near[0].pos - c).normalized(), float(evo_param("bear_swat", "reach", 72.0)), float(evo_param("bear_swat", "mult", 1.8)))

	func _swat(c: Vector2, dir: Vector2, reach: float, mult: float) -> void:
		stats["swats"] += 1
		for k in 3:
			world().fx.slash_arc(c, dir.angle(), reach * (0.7 + 0.15 * float(k)), 2.4, COLS[Form.BEAR], 1.0, 0.18)
		Audio.sfx("horn_swipe", -8.0, 0.75)
		for e in world().enemies.query_arc(c, dir, reach, 2.8):
			world().enemies.damage(e, dmg(mult), (e.pos - c).normalized(), 400.0, COLS[Form.BEAR])

	func incoming_damage_mult(_amount: float, _source_pos: Vector2, _source: String) -> float:
		return float(p["bear_taken"]) if has_form(Form.BEAR) else 1.0

	## Hibernate: the sleeping bear shrugs off one hit, then needs time to settle again.
	func absorb_hit(_amount: float) -> bool:
		if not has_evo("hibernate") or form != Form.BEAR or ward_cd > 0.0:
			return false
		ward_cd = float(evo_param("hibernate", "ward_cd", 8.0))
		stats["blocked"] += 1
		player.invuln = maxf(player.invuln, 0.5)
		world().fx.ring(player.global_position + Vector2(0, -12), 26.0, 44.0, 0.3, COLS[Form.BEAR], 4.0)
		world().fx.float_text(player.global_position + Vector2(0, -50), "BLOCKED", COLS[Form.BEAR], 14)
		Audio.sfx("bear_roar", -8.0, 1.2)
		return true

	## ---- Grove Guardian ------------------------------------------------------------------------------------------
	func _leave_guardian() -> void:
		stats["guards"] += 1
		while guards.size() >= int(evo_param("grove_guardian", "max_guards", 2)):
			guards.pop_front()
		guards.append({"pos": player.global_position, "t": 0.0, "tick": 0.0, "swat": 0.4, "face": player.facing_x})
		Audio.sfx("bear_roar", -6.0, 0.9)

	func _step_guards(delta: float) -> void:
		for i in range(guards.size() - 1, -1, -1):
			var g: Dictionary = guards[i]
			g["t"] = float(g["t"]) + delta
			if float(g["t"]) > float(evo_param("grove_guardian", "life", 5.0)):
				guards.remove_at(i)
				continue
			g["tick"] = float(g["tick"]) - delta
			g["swat"] = float(g["swat"]) - delta
			var pos: Vector2 = g["pos"]
			if float(g["tick"]) <= 0.0:
				g["tick"] = 0.15
				for e in world().enemies.query_circle(pos, float(evo_param("grove_guardian", "lure", 190.0))):
					if float(e.def.boss_time) <= 0.0:
						stats["lured"] += 1
						world().enemies.mark(e, "taunt", 0.3, "guardian", {"pos": pos})
			if float(g["swat"]) <= 0.0:
				var near: Array = world().enemies.query_circle(pos, 40.0)
				g["swat"] = 0.2
				if not near.is_empty():
					g["swat"] = float(evo_param("grove_guardian", "every", 1.0))
					g["face"] = signf(near[0].pos.x - pos.x)
					_swat(pos, (near[0].pos - pos).normalized(), 66.0, float(evo_param("grove_guardian", "mult", 1.2)))

	## ---- Antler Crown -----------------------------------------------------------------------------------------------
	func _crown(c: Vector2) -> void:
		crown_cd = float(evo_param("antler_crown", "cooldown", 1.5))
		stats["crowns"] += 1
		var r: float = float(evo_param("antler_crown", "radius", 130.0))
		stats["cleared"] += int(world().projectiles.intercept(c, r, "destroy"))
		for k in 10:      # a crown of antler tines bursting outwards
			var a: float = TAU * float(k) / 10.0
			world().fx.beam(c + Vector2.from_angle(a) * 24.0, a, r - 30.0, 3.0, 0.22, Color(0.98, 0.93, 0.78))
			world().fx.beam(c + Vector2.from_angle(a) * r * 0.55, a + 0.6, r * 0.24, 2.0, 0.22, Color(0.98, 0.93, 0.78))
		world().fx.ring(c, 16.0, r, 0.3, Color(0.98, 0.93, 0.78), 3.0)
		for e in world().enemies.query_circle(c, r * 0.6):
			world().enemies.damage(e, dmg(float(evo_param("antler_crown", "mult", 0.8))), (e.pos - c).normalized(), 240.0, Color(0.98, 0.93, 0.78))

	## ---- Hunting Party -----------------------------------------------------------------------------------------------
	func _call_pack(c: Vector2) -> void:
		var n := int(evo_param("hunting_party", "wolves", 2))
		if _prey() == null:
			return
		pack_cd = float(evo_param("hunting_party", "cooldown", 4.0))
		for k in n:
			if pack.size() >= int(evo_param("hunting_party", "max_wolves", 6)):
				break
			pack.append({"pos": c + Vector2(-24.0 + 48.0 * float(k), 0), "e": null, "uid": 0, "t": 0.0, "bite": 0.2, "face": 1.0})
		Audio.sfx("wolf_howl", -10.0, 1.2)

	## elites and bosses first, otherwise the toughest thing around
	func _prey() -> EnemyManager.E:
		var best: EnemyManager.E = null
		for e in world().enemies.elites:
			if e.alive and e.pos.distance_to(player.global_position) < 480.0 and (best == null or e.pos.distance_squared_to(player.global_position) < best.pos.distance_squared_to(player.global_position)):
				best = e
		return best if best != null else BardKit.toughest(world().enemies, player.global_position, 300.0)

	func _step_pack(delta: float) -> void:
		for i in range(pack.size() - 1, -1, -1):
			var wf: Dictionary = pack[i]
			wf["t"] = float(wf["t"]) + delta
			wf["bite"] = float(wf["bite"]) - delta
			if float(wf["t"]) > float(evo_param("hunting_party", "life", 6.0)):
				world().fx.emit(wf["pos"], Vector2(0, -30), 0.4, 6.0, COLS[Form.WOLF], 0, 2.0, 0.0, true)
				pack.remove_at(i)
				continue
			var e: EnemyManager.E = wf["e"]
			if e == null or not e.alive or e.uid != int(wf["uid"]):
				e = _prey()
				wf["e"] = e
				wf["uid"] = e.uid if e != null else 0
			if e == null:
				continue
			var pos: Vector2 = wf["pos"]
			var spot: Vector2 = e.pos + Vector2.from_angle(float(i) * 2.4) * (e.radius + 12.0)
			wf["face"] = signf(e.pos.x - pos.x) if absf(e.pos.x - pos.x) > 3.0 else float(wf["face"])
			wf["pos"] = pos.move_toward(spot, 270.0 * delta)
			if pos.distance_to(spot) < 14.0 and float(wf["bite"]) <= 0.0:
				wf["bite"] = float(evo_param("hunting_party", "every", 0.6))
				stats["party_bites"] += 1
				_bite(e, pos, float(evo_param("hunting_party", "mult", 0.7)))

	## ---- drawing ------------------------------------------------------------------------------------------------------
	## spirits.png: 6 cells of 56px, facing right: wolf a/b, bear a/b, stag a/b
	## The current form stands behind the druid (this canvas draws under his sprite).
	func draw_overlay(c: Node2D) -> void:
		if form == Form.NONE or moon_left > 0.0:
			return
		var pop: float = clampf(1.0 - form_t * 4.0, 0.0, 1.0)
		var size: float = [0.0, 1.05, 1.5, 1.35][form]
		var fr: int = int(clock * 1.5) if form == Form.BEAR else int(clock * (9.0 if player.is_moving() else 2.5))
		_spirit(c, form, Vector2(player.facing_x * [0.0, 14.0, 5.0, 10.0][form], -20.0), player.facing_x, fr, 0.6 + 0.05 * sin(clock * 3.0) + 0.3 * pop, size + 0.35 * pop)

	func _spirit(c: CanvasItem, f: int, at: Vector2, face: float, frame: int, alpha: float, k: float = 1.0) -> void:
		var col: Color = COLS[f]
		KitLayer.cell(c, tex, 6, (f - 1) * 2 + frame % 2, at, Color(col.r, col.g, col.b, alpha), k, face < 0.0)

	func _draw_over(c: KitLayer) -> void:
		var o: Vector2 = player.global_position
		var fr: int = int(clock * (9.0 if player.is_moving() else 2.5))
		if moon_left > 0.0:
			var ma: float = minf(1.0, moon_left)
			c.draw_circle(o + Vector2(0, -84), 13.0, Color(0.9, 0.95, 1.0, 0.85 * ma))
			c.draw_circle(o + Vector2(-4, -87), 3.0, Color(0.72, 0.78, 0.9, 0.8 * ma))
			c.draw_circle(o + Vector2(4, -81), 2.0, Color(0.72, 0.78, 0.9, 0.8 * ma))
			c.draw_circle(o + Vector2(0, -84), 22.0, Color(0.8, 0.9, 1.0, 0.14 * ma))
			for f in [Form.WOLF, Form.BEAR, Form.STAG]:
				var a: float = clock * 1.6 + TAU * float(f) / 3.0
				_spirit(c, f, o + Vector2(cos(a) * 44.0, -14.0 + sin(a) * 16.0), -sin(a), fr, 0.75, 0.8)
		if has_evo("hibernate") and form == Form.BEAR and ward_cd <= 0.0:
			c.draw_arc(o + Vector2(0, -18), 32.0, 0.0, TAU, 40, Color(1.0, 0.75, 0.4, 0.6 + 0.2 * sin(clock * 5.0)), 2.0)
		for l in leaps:
			var u: float = clampf(float(l["t"]) / 0.16, 0.0, 1.0)
			var from: Vector2 = l["from"]
			var at: Vector2 = from.lerp((l["at"] as Vector2) + Vector2(0, -6), u) + Vector2(0, -sin(u * PI) * 12.0)
			_spirit(c, Form.WOLF, at, signf((l["at"] as Vector2).x - from.x), 1, 0.9 * clampf((0.34 - float(l["t"])) * 6.0, 0.0, 1.0), 0.7)
		for ch in charges:
			for k in 3:
				_spirit(c, Form.STAG, (ch["pos"] as Vector2) - (ch["dir"] as Vector2) * 16.0 * float(k) + Vector2(0, -14), (ch["dir"] as Vector2).x, int(clock * 14.0), 0.85 - 0.28 * float(k), 1.2)
		for wf in pack:
			_spirit(c, Form.WOLF, (wf["pos"] as Vector2) + Vector2(0, -8), float(wf["face"]), int(clock * 11.0), 0.85 * minf(1.0, float(wf["t"]) * 4.0), 0.75)
		for g in guards:
			var left: float = float(evo_param("grove_guardian", "life", 5.0)) - float(g["t"])
			c.draw_arc(g["pos"], float(evo_param("grove_guardian", "lure", 190.0)) * fposmod(1.0 - clock * 0.8, 1.0), 0.0, TAU, 48, Color(1.0, 0.75, 0.4, 0.22), 1.5)
			_spirit(c, Form.BEAR, (g["pos"] as Vector2) + Vector2(0, -16), float(g["face"]), int(clock * 3.0), 0.85 * minf(1.0, left * 2.0), 1.3)

	func hud_line() -> String:
		return "FULL MOON" if moon_left > 0.0 else NAMES[form]
