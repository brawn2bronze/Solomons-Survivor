class_name BardKit
extends RefCounted
## The Bard: Three-Chord Lute (weapon, behavior "bard_lute") and Fancy Footwork (passive, behavior "footwork").
## Every evolution is implemented inline with has_evo / evo_param. Numbers live in the .tres files.

const ROSE := Color(0.93, 0.3, 0.55)
const TEAL := Color(0.25, 0.88, 0.82)
const GOLD := Color(1.0, 0.8, 0.35)
const SCALE := [1.0, 1.125, 1.25, 1.5, 1.667, 2.0]      # major pentatonic, so any random run of notes sounds in key


## The enemy with the most neighbours within `r` of it, among those within `reach` of `from`.
static func densest(mgr: EnemyManager, from: Vector2, reach: float, r: float) -> EnemyManager.E:
	var best: EnemyManager.E = null
	var best_n := 0
	var near: Array = mgr.query_circle(from, reach)
	var step := maxi(1, near.size() / 24)
	for i in range(0, near.size(), step):
		var n: int = mgr.query_circle(near[i].pos, r).size()
		if n > best_n:
			best_n = n
			best = near[i]
	return best


static func toughest(mgr: EnemyManager, from: Vector2, reach: float, skip: Dictionary = {}) -> EnemyManager.E:
	var best: EnemyManager.E = null
	for e in mgr.query_circle(from, reach):
		if skip.has(e.uid):
			continue
		if best == null or e.max_hp > best.max_hp or (e.max_hp == best.max_hp and e.hp > best.hp):
			best = e
	return best


# =============================================================================================== weapon
class Lute extends Ability:
	const NOTE_SPEED := 340.0
	const MAX_NOTES := 48
	var reload_t := 0.6
	var chords := 0                  # big notes played, for Showstopper
	var notes: Array = []            # flying notes: see _note()
	var walls: Array = []            # standing_wave
	var worm: Dictionary = {}        # earworm: {e, uid, t, tick, jumps}
	var bonus_notes := 0             # call_and_response: caught notes waiting for the next attack
	var rings: Array = []            # chord bursts being drawn
	var stats := {"catches": 0, "feedback": 0, "encores": 0, "stops": 0, "worm_ticks": 0, "best_bounce": 1.0, "bursts": 0, "blocked": 0}   # read by tests
	var tex: Texture2D

	func on_ready() -> void:
		tex = DB.texture("res://art/fx/notes.png")
		KitLayer.attach(player, Callable(self, "_draw_over"))

	func update(delta: float) -> void:
		_step_notes(delta)
		_step_walls(delta)
		_step_worm(delta)
		for i in range(rings.size() - 1, -1, -1):
			rings[i]["t"] = float(rings[i]["t"]) + delta
			if float(rings[i]["t"]) > 0.42:
				rings.remove_at(i)
		reload_t -= delta
		if reload_t > 0.0:
			return
		var tgt: EnemyManager.E = player.target()
		if tgt == null or not tgt.alive or tgt.pos.distance_to(player.global_position) > float(p["range"]):
			return
		reload_t = float(p["reload_time"]) * cd()
		_attack(tgt)

	## One attack: the big strum lands on the animation's hit frame, the quick notes on the two small strums after it.
	func _attack(tgt: EnemyManager.E) -> void:
		var dir: Vector2 = (tgt.pos - player.global_position).normalized()
		var hit: float = player.play_attack(dir, reload_t * 0.9)
		var uid: int = tgt.uid
		after(hit, func() -> void: _big_note(tgt, uid))
		var n: int = player.scaled_count(int(p["notes"])) + bonus_notes
		bonus_notes = 0
		var pairs := has_evo("feedback")      # Feedback plays them in mirrored pairs, so their paths meet at the target
		for i in n:
			var slot: int = i / 2 if pairs else i
			after(hit * (1.8 + 0.5 * float(slot % 4)) + 0.02 * float(slot), func() -> void: _quick_note(tgt, uid, i))

	func _aim(tgt: EnemyManager.E, uid: int) -> EnemyManager.E:
		if tgt.alive and tgt.uid == uid:
			return tgt
		return world().enemies.nearest(player.global_position, float(p["range"]))

	func _hand() -> Vector2:
		return player.global_position + Vector2(player.facing_x * 6.0, -20.0)

	func _note(from: Vector2, vel: Vector2, tgt: EnemyManager.E, big: bool, amount: float) -> Dictionary:
		var n := {"pos": from, "vel": vel, "tgt": tgt, "uid": tgt.uid if tgt != null else 0, "big": big, "dmg": amount, "t": 0.0, "since": 0.0,
			"bounces": int(p["bounces"]), "mult": 1.0, "home": false, "fb": 0.0, "last": 0, "cell": 2 if big else randi() % 2, "col": GOLD if big else (ROSE if randf() < 0.5 else TEAL)}
		if notes.size() >= MAX_NOTES:
			notes.pop_front()
		notes.append(n)
		return n

	func _big_note(tgt: EnemyManager.E, uid: int) -> void:
		var e := _aim(tgt, uid)
		if e == null:
			return
		chords += 1
		var from := _hand()
		_note(from, (e.pos - from).normalized() * NOTE_SPEED * 1.15, e, true, dmg())
		world().fx.star(from, 13.0, GOLD, 0.16)
		Audio.sfx("lute_chord", -7.0, 1.0, 0.03)
		if has_evo("earworm") and worm.is_empty():
			_start_worm(player.global_position, float(p["range"]), 0)
		if has_evo("showstopper") and chords % int(evo_param("showstopper", "every", 6)) == 0:
			_showstopper()

	func _quick_note(tgt: EnemyManager.E, uid: int, i: int) -> void:
		var e := _aim(tgt, uid)
		if e == null:
			return
		var from := _hand()
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var bend: float = 0.7 if has_evo("feedback") else randf_range(0.45, 0.85)
		_note(from, (e.pos - from).normalized().rotated(side * bend) * NOTE_SPEED, e, false, dmg(float(p["note_mult"])))
		Audio.sfx("lute_note", -11.0, SCALE[(chords + i * 2) % SCALE.size()], 0.0)

	func _step_notes(delta: float) -> void:
		var mgr: EnemyManager = world().enemies
		for i in range(notes.size() - 1, -1, -1):
			if i >= notes.size():
				continue
			var n: Dictionary = notes[i]
			n["t"] = float(n["t"]) + delta
			n["since"] = float(n["since"]) + delta
			n["fb"] = maxf(0.0, float(n["fb"]) - delta)
			var pos: Vector2 = n["pos"]
			var vel: Vector2 = n["vel"]
			if bool(n["home"]):
				pos += vel * delta
				n["pos"] = pos
				for e in mgr.query_circle(pos, 9.0):
					if e.uid != int(n["last"]):
						n["last"] = e.uid
						mgr.damage(e, float(n["dmg"]) * float(evo_param("call_and_response", "home_mult", 0.25)), vel, 20.0, TEAL)
				if pos.distance_to(player.global_position + Vector2(0, -12)) < float(evo_param("call_and_response", "catch_radius", 34.0)):
					bonus_notes = mini(bonus_notes + 1, int(evo_param("call_and_response", "max_bonus", 4)))
					stats["catches"] += 1
					world().fx.star(player.global_position + Vector2(0, -26), 11.0, GOLD, 0.2)
					Audio.sfx("lute_note", -7.0, 2.0, 0.0)
					notes.remove_at(i)
				elif float(n["since"]) > 1.3:
					_fizzle(pos, n["col"])
					notes.remove_at(i)
				continue
			var tgt: EnemyManager.E = n["tgt"]
			if tgt == null or not tgt.alive or tgt.uid != int(n["uid"]):
				tgt = mgr.nearest(pos, 220.0)
				n["tgt"] = tgt
				n["uid"] = tgt.uid if tgt != null else 0
			if tgt != null:
				var want: float = (tgt.pos + Vector2(0, -6) - pos).angle()
				var turn: float = (7.0 + 22.0 * float(n["since"])) * delta       # turns harder the longer it searches, so it never orbits
				vel = Vector2.from_angle(rotate_toward(vel.angle(), want, turn)) * vel.length()
			pos += vel * delta
			n["vel"] = vel
			n["pos"] = pos
			if tgt != null and pos.distance_to(tgt.pos + Vector2(0, -6)) < tgt.radius + 9.0:
				if bool(n["big"]):
					notes.remove_at(i)
					_land_big(tgt, vel.normalized(), float(n["dmg"]), 0)
				elif not _bounce(n, tgt):
					notes.remove_at(i)
			elif float(n["since"]) > 1.8:
				_fizzle(pos, n["col"])
				notes.remove_at(i)
		if has_evo("feedback"):
			_check_feedback()

	## A quick note hits, then picks another target. False when it is spent.
	func _bounce(n: Dictionary, e: EnemyManager.E) -> bool:
		var mgr: EnemyManager = world().enemies
		var pos: Vector2 = n["pos"]
		mgr.damage(e, float(n["dmg"]) * float(n["mult"]), n["vel"], 45.0, n["col"])
		world().fx.star(pos, 8.0, n["col"], 0.12)
		n["last"] = e.uid
		if has_evo("crescendo"):
			n["mult"] = minf(float(n["mult"]) + float(evo_param("crescendo", "gain", 0.25)), float(evo_param("crescendo", "max_mult", 3.0)))
			stats["best_bounce"] = maxf(float(stats["best_bounce"]), float(n["mult"]))
		if int(n["bounces"]) <= 0:
			if has_evo("call_and_response"):
				n["home"] = true
				n["since"] = 0.0
				n["vel"] = (player.global_position + Vector2(0, -12) - pos).normalized() * NOTE_SPEED
				return true
			return false
		n["bounces"] = int(n["bounces"]) - 1
		n["since"] = 0.0
		var cands: Array = []
		for o in mgr.query_circle(pos, float(p["bounce_range"])):
			if o.uid != e.uid:
				cands.append(o)
		var vel: Vector2 = n["vel"]
		if cands.is_empty():        # a lone target: loop out and come back for a weaker hit
			if not e.alive:
				return false
			n["dmg"] = float(n["dmg"]) * 0.7
			n["vel"] = vel.rotated(PI * 0.5 * (1.0 if randf() < 0.5 else -1.0))
			n["pos"] = pos + (n["vel"] as Vector2).normalized() * 16.0
			return true
		cands.sort_custom(func(a, b): return a.pos.distance_squared_to(pos) < b.pos.distance_squared_to(pos))
		var nx: EnemyManager.E = cands[randi() % mini(3, cands.size())]
		if has_evo("feedback"):       # drawn to a target another note is already heading for
			for o in cands:
				for m in notes:
					if m != n and not bool(m["big"]) and int(m["uid"]) == o.uid:
						nx = o
		n["tgt"] = nx
		n["uid"] = nx.uid
		n["vel"] = (nx.pos - pos).normalized().rotated(randf_range(-0.5, 0.5)) * NOTE_SPEED
		return true

	func _fizzle(pos: Vector2, col: Color) -> void:
		world().fx.emit(pos, Vector2(0, -20), 0.3, 3.0, col, 0, 2.0, 0.0, true)

	## The big note arrives. Power Chord gives it a burst; Drum Roll, Standing Wave and Encore build on that burst.
	func _land_big(e: EnemyManager.E, dir: Vector2, amount: float, chain: int) -> void:
		var pos: Vector2 = e.pos
		var r: float = float(p["radius"]) * player.stat("area")
		if float(p["radius"]) <= 0.0:
			world().enemies.damage(e, amount, dir, 90.0, GOLD)
			rings.append({"pos": pos, "r": 20.0, "t": 0.0, "col": GOLD})
			world().fx.star(pos + Vector2(0, -8), 14.0, GOLD, 0.16)
			return
		var kills := _burst(pos, r, amount, dir)
		if has_evo("drum_roll"):
			var steps := int(evo_param("drum_roll", "steps", 3))
			for k in range(1, steps):
				var at: Vector2 = pos + dir * float(evo_param("drum_roll", "stride", 52.0)) * float(k)
				after(float(evo_param("drum_roll", "gap", 0.16)) * float(k), func() -> void: _burst(at, r, amount * float(evo_param("drum_roll", "mult", 0.7)), dir))
		if has_evo("standing_wave") and chain == 0:
			_raise_wall(pos, dir)
		if has_evo("encore") and kills >= int(evo_param("encore", "kills", 5)) and chain < int(evo_param("encore", "max_chain", 3)):
			after(0.28, func() -> void: _encore(amount, chain + 1))

	func _burst(pos: Vector2, r: float, amount: float, dir: Vector2) -> int:
		var mgr: EnemyManager = world().enemies
		var kills := 0
		stats["bursts"] += 1
		rings.append({"pos": pos, "r": r, "t": 0.0, "col": GOLD})
		for k in 7:
			var a: float = TAU * float(k) / 7.0 + randf() * 0.4
			world().fx.emit(pos, Vector2.from_angle(a) * r * 2.4, 0.4, 3.0, [ROSE, TEAL, GOLD][k % 3], 0, 3.0, 0.0, true)
		Audio.sfx("lute_burst", -7.0, 1.0, 0.08)
		Game.shake(2.0)
		for e in mgr.query_circle(pos, r):
			mgr.damage(e, amount, (e.pos - pos).normalized() + dir * 0.4, 150.0, GOLD)
			if not e.alive:
				kills += 1
		return kills

	func _encore(amount: float, chain: int) -> void:
		var r: float = float(p["radius"]) * player.stat("area")
		var e := BardKit.densest(world().enemies, player.global_position, 330.0, r)
		if e == null:
			return
		stats["encores"] += 1
		world().fx.float_text(e.pos + Vector2(0, -30), "ENCORE!", GOLD, 15)
		Audio.sfx("bard_cheer", -10.0, 1.0 + 0.08 * float(chain))
		_land_big(e, (e.pos - player.global_position).normalized(), amount, chain)

	func _showstopper() -> void:
		stats["stops"] += 1
		var c: Vector2 = player.global_position
		for e in world().enemies.query_circle(c, float(evo_param("showstopper", "radius", 420.0))):
			world().enemies.stun(e, float(evo_param("showstopper", "stun", 1.2)))
		world().fx.ring(c, 20.0, 420.0, 0.5, GOLD, 5.0, FxManager.PRIO_IMPORTANT)
		world().fx.ring(c, 10.0, 300.0, 0.6, ROSE, 3.0)
		world().fx.float_text(c + Vector2(0, -46), "SHOWSTOPPER!", GOLD, 18)
		Audio.sfx("bard_finale", -5.0)
		Game.shake(5.0)

	## ---- Standing Wave: a line of vibrating strings across the shot's path --------------------------------
	func _raise_wall(pos: Vector2, dir: Vector2) -> void:
		while walls.size() >= int(evo_param("standing_wave", "max_walls", 3)):
			walls.pop_front()
		var half: Vector2 = dir.orthogonal() * float(evo_param("standing_wave", "length", 130.0)) * 0.5
		walls.append({"a": pos - half, "b": pos + half, "t": 0.0, "life": float(evo_param("standing_wave", "life", 3.0)), "tick": 0.0, "hurt": 0.0})

	func _step_walls(delta: float) -> void:
		for i in range(walls.size() - 1, -1, -1):
			var wl: Dictionary = walls[i]
			wl["t"] = float(wl["t"]) + delta
			if float(wl["t"]) >= float(wl["life"]):
				walls.remove_at(i)
				continue
			var a: Vector2 = wl["a"]
			var b: Vector2 = wl["b"]
			for k in 6:
				var q: Vector2 = a.lerp(b, float(k) / 5.0)
				var got: int = world().projectiles.intercept(q, 16.0, "destroy")
				if got > 0:
					stats["blocked"] += got
					world().fx.star(q, 10.0, TEAL, 0.15)
			wl["tick"] = float(wl["tick"]) - delta
			wl["hurt"] = float(wl["hurt"]) - delta
			if float(wl["tick"]) <= 0.0:
				wl["tick"] = 0.12
				var hurt: bool = float(wl["hurt"]) <= 0.0
				if hurt:
					wl["hurt"] = 0.5
				for e in world().enemies.query_segment(a, b, 14.0):
					world().enemies.slow(e, float(evo_param("standing_wave", "slow", 0.5)), 0.4)
					if hurt:
						world().enemies.damage(e, dmg(float(evo_param("standing_wave", "mult", 0.25))), Vector2.ZERO, 0.0, TEAL)

	## ---- Earworm: a tune stuck in the toughest enemy's head ------------------------------------------------
	func _start_worm(from: Vector2, reach: float, jumps: int, skip: Dictionary = {}) -> void:
		var e := BardKit.toughest(world().enemies, from, reach, skip)
		if e != null:
			worm = {"e": e, "uid": e.uid, "t": 0.0, "tick": 0.35, "jumps": jumps, "at": e.pos}

	func _step_worm(delta: float) -> void:
		if worm.is_empty():
			return
		var e: EnemyManager.E = worm["e"]
		worm["t"] = float(worm["t"]) + delta
		if not e.alive or e.uid != int(worm["uid"]):
			var at: Vector2 = worm["at"]
			var j := int(worm["jumps"]) + 1
			worm = {}
			if j <= int(evo_param("earworm", "max_jumps", 4)):
				_start_worm(at, float(evo_param("earworm", "jump_range", 200.0)), j)
			return
		worm["at"] = e.pos
		if float(worm["t"]) > float(evo_param("earworm", "life", 6.0)):
			worm = {}
			return
		worm["tick"] = float(worm["tick"]) - delta
		if float(worm["tick"]) <= 0.0:
			worm["tick"] = float(evo_param("earworm", "every", 0.8))
			stats["worm_ticks"] += 1
			var amount: float = dmg(float(evo_param("earworm", "mult", 0.6)))
			world().fx.ring(e.pos + Vector2(0, -8), 6.0, float(evo_param("earworm", "radius", 60.0)), 0.3, ROSE, 2.0)
			Audio.sfx("lute_note", -13.0, SCALE[int(stats["worm_ticks"]) % SCALE.size()] * 0.75, 0.0)
			for o in world().enemies.query_circle(e.pos, float(evo_param("earworm", "radius", 60.0))):
				world().enemies.damage(o, amount * (1.0 if o == e else 0.6), Vector2.ZERO, 0.0, ROSE)

	## ---- Feedback: two notes whose paths cross blow up ------------------------------------------------------
	func _check_feedback() -> void:
		for i in notes.size():
			var a: Dictionary = notes[i]
			if bool(a["big"]) or float(a["fb"]) > 0.0 or float(a["t"]) < 0.12:
				continue
			for j in range(i + 1, notes.size()):
				var b: Dictionary = notes[j]
				if bool(b["big"]) or float(b["fb"]) > 0.0 or float(b["t"]) < 0.12:
					continue
				var pa: Vector2 = a["pos"]
				if pa.distance_to(b["pos"]) < float(evo_param("feedback", "cross_dist", 24.0)):
					a["fb"] = 0.45
					b["fb"] = 0.45
					stats["feedback"] += 1
					var r: float = float(evo_param("feedback", "radius", 52.0)) * player.stat("area")
					rings.append({"pos": pa, "r": r, "t": 0.0, "col": ROSE})
					world().fx.hit_sparks(pa, Vector2.ZERO, TEAL, 6)
					Audio.sfx("lute_burst", -11.0, 1.5)
					for e in world().enemies.query_circle(pa, r):
						world().enemies.damage(e, dmg(float(evo_param("feedback", "mult", 0.7))), (e.pos - pa).normalized(), 80.0, ROSE)
					break

	## ---- drawing (world coordinates, over the actors) ------------------------------------------------------
	func _draw_over(c: KitLayer) -> void:
		for wl in walls:
			_draw_wall(c, wl)
		for rg in rings:
			_draw_ring(c, rg)
		for n in notes:
			var pos: Vector2 = n["pos"]
			var vel: Vector2 = (n["vel"] as Vector2).normalized()
			var col: Color = n["col"]
			var big: bool = n["big"]
			var hot: float = clampf((float(n["mult"]) - 1.0) * 0.5, 0.0, 1.0)
			for k in 4:       # staff-line tail that wavers behind the note
				var q: Vector2 = pos - vel * (6.0 + 6.0 * float(k)) + vel.orthogonal() * sin(float(n["t"]) * 22.0 - float(k)) * 2.5
				c.draw_rect(Rect2(q.round() - Vector2(1, 1), Vector2(2, 2)), Color(col.r, col.g, col.b, 0.6 - 0.13 * float(k)))
			c.draw_circle(pos, (13.0 if big else 8.0) + 5.0 * hot, Color(col.r, col.g, col.b, 0.16))
			var bob := Vector2(0, sin(float(n["t"]) * 16.0) * 2.0)
			KitLayer.cell(c, tex, 3, int(n["cell"]), pos + bob, col.lerp(Color.WHITE, 0.25 + 0.4 * hot), 1.5 if big else 1.0)
		if not worm.is_empty():
			var e: EnemyManager.E = worm["e"]
			for k in 3:
				var a: float = float(worm["t"]) * 4.0 + TAU * float(k) / 3.0
				KitLayer.cell(c, tex, 3, k % 2, e.pos + Vector2(cos(a) * (e.radius + 9.0), -e.radius * 1.6 + sin(a) * 4.0), ROSE.lerp(Color.WHITE, 0.2))
		for k in bonus_notes:
			var a2: float = float(Time.get_ticks_msec()) * 0.004 + TAU * float(k) / float(maxi(1, bonus_notes))
			KitLayer.cell(c, tex, 3, 0, player.global_position + Vector2(cos(a2) * 18.0, -44.0 + sin(a2) * 4.0), GOLD)

	## a burst as three wobbling sound rings in the lute's three colours
	func _draw_ring(c: KitLayer, rg: Dictionary) -> void:
		var k: float = float(rg["t"]) / 0.42
		var at: Vector2 = rg["pos"]
		var base: Color = rg["col"]
		c.draw_circle(at, float(rg["r"]) * minf(1.0, k * 2.2), Color(base.r, base.g, base.b, 0.13 * (1.0 - k)))
		for j in 3:
			var kk: float = clampf(k * 1.5 - 0.16 * float(j), 0.0, 1.0)
			if kk <= 0.0:
				continue
			var col: Color = [base, TEAL, ROSE][j]
			var pts := PackedVector2Array()
			for s in 41:
				var a: float = TAU * float(s) / 40.0
				var rr: float = float(rg["r"]) * kk * (1.0 + 0.05 * sin(a * 10.0 + float(rg["t"]) * 40.0))
				pts.append(at + Vector2.from_angle(a) * rr)
			c.draw_polyline(pts, Color(col.r, col.g, col.b, (1.0 - k) * (0.95 - 0.2 * float(j))), 3.0 - float(j) * 0.8)

	func _draw_wall(c: KitLayer, wl: Dictionary) -> void:
		var a: Vector2 = wl["a"]
		var b: Vector2 = wl["b"]
		var t: float = wl["t"]
		var fade: float = minf(1.0, t * 6.0) * clampf((float(wl["life"]) - t) * 2.5, 0.0, 1.0)
		var nrm: Vector2 = (b - a).orthogonal().normalized()
		for s in 4:
			var pts := PackedVector2Array()
			for k in 25:
				var u: float = float(k) / 24.0
				var amp: float = sin(u * PI) * 5.0 * sin(t * 30.0 + float(s) * 1.4) * sin(u * PI * 3.0)
				pts.append(a.lerp(b, u) + nrm * (float(s) * 5.0 - 7.5 + amp) + Vector2(0, -8))
			var col: Color = [TEAL, GOLD, ROSE, TEAL][s]
			c.draw_polyline(pts, Color(col.r, col.g, col.b, 0.8 * fade), 1.5)
		for q in [a, b]:
			c.draw_circle((q as Vector2) + Vector2(0, -8), 4.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.8 * fade))

	func hud_line() -> String:
		return "READY" if reload_t <= 0.0 else "RELOAD"


# =============================================================================================== passive
class Footwork extends Ability:
	const TURN := 0.87                   # radians: a 50 degree change of heading counts as a dance step
	const LOOKBACK := 0.16               # seconds the old heading is remembered, so a turn through a diagonal still counts
	var beat_t := 0.0                    # time since the last beat
	var beat_done := true                # this beat's step has been scored
	var groove := 0
	var streak := 0                      # on-beat steps in a row
	var missed := 0
	var heads: Array = []                # recent headings [{t, dir}]
	var clock := 0.0
	var still_t := 0.0
	var dancers: Array = []              # {e, uid, t, block, gen}
	var charm_cd := 0.0
	var hearts: Array = []               # tip_jar decals
	var mosh_t := 0.0
	var mosh_tick := 0.0
	var duel: Dictionary = {}            # dance_off: {e, uid, steps, t}
	var duel_cd := 0.0
	var pop := 0.0                       # beat-hit flash, for the drawing
	var stats := {"steps": 0, "stomps": 0, "charmed": 0, "blocked": 0, "tips": 0, "spread": 0, "mosh": 0, "finale": 0, "duels": 0, "dodges": 0}
	var tex: Texture2D

	func on_ready() -> void:
		tex = DB.texture("res://art/fx/notes.png")
		KitLayer.attach(player, Callable(self, "_draw_over"), 4)

	func period() -> float:
		var b: float = p["beat"]
		if has_evo("double_time") and groove >= max_groove():
			b *= float(evo_param("double_time", "period_mult", 0.5))
		return b

	func max_groove() -> int:
		return int(p["max_groove"])

	func window() -> float:
		return minf(float(p["window"]), period() * 0.3)

	## 0 right on the beat, up to half a period away from it
	func off_beat() -> float:
		return minf(beat_t, period() - beat_t)

	func update(delta: float) -> void:
		clock += delta
		pop = maxf(0.0, pop - delta * 4.0)
		charm_cd -= delta
		duel_cd -= delta
		beat_t += delta
		var per := period()
		if beat_t >= per:
			beat_t = fmod(beat_t, per)
		# the window of a beat closes `window()` after it: judge a missed one there
		if beat_t > window() and beat_t < per - window():
			if not beat_done:
				streak = 0
				missed += 1
				if missed >= int(p["grace"]) and groove > 0:
					_set_groove(groove - 1)
			beat_done = true
		elif beat_done and beat_t >= per - window():
			beat_done = false
		if _turned() and not beat_done and off_beat() <= window():
			beat_done = true
			_step()
		still_t = 0.0 if player.is_moving() else still_t + delta
		if has_evo("grand_finale") and groove >= max_groove() and still_t >= float(evo_param("grand_finale", "hold", 0.5)):
			_finale()
		_step_dancers(delta)
		_step_hearts(delta)
		_step_mosh(delta)
		_step_duel(delta)

	func _turned() -> bool:
		var dir: Vector2 = player.move_input
		if dir.length() < 0.3:
			heads.clear()
			return false
		dir = dir.normalized()
		var hit := false
		for h in heads:
			if absf((h["dir"] as Vector2).angle_to(dir)) >= TURN:
				hit = true
		if hit:
			heads.clear()
		heads.append({"t": clock, "dir": dir})
		while not heads.is_empty() and clock - float(heads[0]["t"]) > LOOKBACK:
			heads.pop_front()
		return hit

	func _set_groove(n: int) -> void:
		groove = clampi(n, 0, max_groove())
		if groove <= 0:
			player.remove_buff("groove")
		else:
			player.add_buff("groove", 9999.0, {}, {"cooldown": 1.0 / (1.0 + float(p["groove_speed"]) * float(groove))})

	## A dance step on the beat.
	func _step() -> void:
		stats["steps"] += 1
		streak += 1
		missed = 0
		pop = 1.0
		_set_groove(groove + 1)
		var at: Vector2 = player.global_position
		Audio.sfx("bard_step", -8.0, 1.0 + 0.1 * float(groove), 0.0)
		world().fx.star(at, 10.0, GOLD, 0.16)
		if float(p["step_radius"]) > 0.0:
			_stomp(at)
		if has_evo("pirouette"):
			stats["dodges"] += 1
			player.start_dash(player.move_input, float(evo_param("pirouette", "distance", 64.0)), 430.0, {"invuln": true, "color": ROSE})
		if int(p["dancers"]) > 0 and groove >= max_groove() and charm_cd <= 0.0:
			_charm_near()
		if has_evo("dance_off"):
			_duel_step()
		if has_evo("mosh_pit") and streak >= int(evo_param("mosh_pit", "steps", 8)):
			streak = 0
			mosh_t = float(evo_param("mosh_pit", "life", 5.0))
			stats["mosh"] += 1
			world().fx.float_text(at + Vector2(0, -46), "MOSH PIT!", ROSE, 18)
			Audio.sfx("bard_cheer", -6.0)

	func on_player_hurt(_amount) -> void:
		streak = 0
		_set_groove(groove - 1)

	## ---- Dance Fever ---------------------------------------------------------------------------------------
	func _stomp(at: Vector2) -> void:
		stats["stomps"] += 1
		var r: float = float(p["step_radius"]) * player.stat("area")
		world().fx.ring(at, 6.0, r, 0.26, GOLD, 3.0)
		world().fx.ring(at, 4.0, r * 0.7, 0.3, ROSE, 2.0)
		for k in 6:
			world().fx.emit(at, Vector2.from_angle(TAU * float(k) / 6.0) * r * 1.8, 0.3, 3.0, [ROSE, TEAL, GOLD][k % 3], 0, 4.0, 0.0, true)
		for e in world().enemies.query_circle(at, r):
			world().enemies.damage(e, dmg(), (e.pos - at).normalized(), 130.0, GOLD)

	func _step_mosh(delta: float) -> void:
		if mosh_t <= 0.0:
			return
		mosh_t -= delta
		mosh_tick -= delta
		var c: Vector2 = player.global_position
		var r: float = float(evo_param("mosh_pit", "radius", 130.0))
		var hurt := mosh_tick <= 0.0
		if hurt:
			mosh_tick = 0.35
		for e in world().enemies.query_circle(c, r):
			if hurt:
				world().enemies.damage(e, dmg(float(evo_param("mosh_pit", "mult", 0.6))), Vector2.ZERO, 0.0, ROSE)
			if e.alive and float(e.def.boss_time) <= 0.0:
				var off: Vector2 = e.pos - c
				var spin: float = float(evo_param("mosh_pit", "spin", 3.4)) * (0.4 if e.is_elite else 1.0)
				var want: float = maxf(off.length(), 52.0)
				e.pos = c + off.normalized().rotated(spin * delta) * lerpf(off.length(), want, minf(1.0, delta * 8.0))
				e.contact_cd = maxf(e.contact_cd, 0.2)      # too dizzy to bite

	## Stand still at full Groove: everything at once.
	func _finale() -> void:
		stats["finale"] += 1
		still_t = 0.0
		var c: Vector2 = player.global_position
		var r: float = float(evo_param("grand_finale", "radius", 175.0)) * player.stat("area")
		for e in world().enemies.query_circle(c, r):
			world().enemies.damage(e, dmg(float(evo_param("grand_finale", "mult", 5.0))), (e.pos - c).normalized(), 340.0, GOLD)
		_set_groove(0)
		for k in 3:
			world().fx.ring(c, 10.0, r * (1.0 - 0.18 * float(k)), 0.35 + 0.1 * float(k), [GOLD, ROSE, TEAL][k], 5.0 - float(k))
		for k in 18:
			world().fx.emit(c + Vector2(0, -14), Vector2.from_angle(TAU * float(k) / 18.0) * r * 2.4, 0.55, 4.0, [ROSE, TEAL, GOLD][k % 3], 0, 2.6, 0.0, true)
		Audio.sfx("bard_finale", -3.0)
		Game.shake(7.0)

	## ---- Crowd Pleaser: enemies that cannot help but dance ---------------------------------------------------
	func _dance_time() -> float:
		return float(p["dance_time"]) + (float(evo_param("pied_piper", "extra_time", 2.0)) if has_evo("pied_piper") else 0.0)

	func is_dancing(uid: int) -> bool:
		for d in dancers:
			if int(d["uid"]) == uid:
				return true
		return false

	func _charm(e: EnemyManager.E, gen: int) -> void:
		var secs: float = _dance_time() * (0.5 if e.is_elite else 1.0)
		e.stun = maxf(e.stun, secs)
		world().enemies.mark(e, "dancing", secs, "footwork")
		dancers.append({"e": e, "uid": e.uid, "t": secs, "block": true, "gen": gen, "age": 0.0})
		stats["charmed"] += 1
		world().fx.ring(e.pos, 4.0, 20.0, 0.3, ROSE, 2.0)

	func _charm_near() -> void:
		var near: Array = world().enemies.query_circle(player.global_position, float(p["charm_range"]))
		near = near.filter(func(e): return float(e.def.boss_time) <= 0.0 and not is_dancing(e.uid))
		if near.is_empty():
			return
		var c: Vector2 = player.global_position
		near.sort_custom(func(a, b): return a.pos.distance_squared_to(c) < b.pos.distance_squared_to(c))
		charm_cd = float(p["charm_cd"])
		Audio.sfx("bard_charm", -6.0)
		for e in near.slice(0, int(p["dancers"])):
			_charm(e, 0)

	func _step_dancers(delta: float) -> void:
		var piper := has_evo("pied_piper")
		for i in range(dancers.size() - 1, -1, -1):
			var d: Dictionary = dancers[i]
			var e: EnemyManager.E = d["e"]
			d["t"] = float(d["t"]) - delta
			d["age"] = float(d["age"]) + delta
			if not e.alive or e.uid != int(d["uid"]) or float(d["t"]) <= 0.0:
				dancers.remove_at(i)
				continue
			e.sprite.flip_h = int(float(d["age"]) * 5.0) % 2 == 0
			if piper:       # conga line: each dancer heads for a spot further back on the path you walked
				var hist: Array = player.history
				var spot: Vector2 = hist[0] - player.last_dir * (18.0 + 20.0 * float(i))
				e.pos = e.pos.move_toward(spot, 190.0 * delta)

	## Pied Piper: a dancer beside you takes the hit instead (once each).
	func absorb_hit(_amount: float) -> bool:
		if not has_evo("pied_piper"):
			return false
		for d in dancers:
			var e: EnemyManager.E = d["e"]
			if bool(d["block"]) and e.pos.distance_to(player.global_position) < float(evo_param("pied_piper", "block_range", 90.0)):
				d["block"] = false
				stats["blocked"] += 1
				player.invuln = maxf(player.invuln, 0.4)
				world().fx.star(e.pos, 14.0, ROSE, 0.2)
				world().fx.float_text(e.pos + Vector2(0, -26), "BLOCKED", ROSE, 13)
				return true
		return false

	func on_kill(e) -> void:
		var d: Dictionary = {}
		for q in dancers:
			if int(q["uid"]) == e.uid:
				d = q
		if d.is_empty():
			return
		if has_evo("tip_jar") and hearts.size() < int(evo_param("tip_jar", "max_tips", 8)):
			var h := {"kind": "custom", "pos": e.pos, "t": 0.0, "dead": false, "draw": Callable(self, "_draw_tip")}
			hearts.append(h)
			world().add_decal(h)
		if has_evo("flash_mob") and int(d["gen"]) < int(evo_param("flash_mob", "max_gen", 3)):
			var left := int(evo_param("flash_mob", "spread", 2))
			for o in world().enemies.query_circle(e.pos, float(evo_param("flash_mob", "range", 140.0))):
				if left <= 0 or dancers.size() >= int(evo_param("flash_mob", "max_dancers", 12)):
					break
				if o.uid != e.uid and float(o.def.boss_time) <= 0.0 and not is_dancing(o.uid):
					left -= 1
					stats["spread"] += 1
					_charm(o, int(d["gen"]) + 1)

	func _step_hearts(delta: float) -> void:
		for i in range(hearts.size() - 1, -1, -1):
			var h: Dictionary = hearts[i]
			h["t"] = float(h["t"]) + delta
			var got: bool = (h["pos"] as Vector2).distance_to(player.global_position) < 36.0
			if got:
				stats["tips"] += 1
				player.heal(player.max_hp * float(evo_param("tip_jar", "heal_pct", 0.03)))
				world().fx.star(player.global_position + Vector2(0, -20), 12.0, Color(1.0, 0.45, 0.55), 0.25)
				Audio.sfx("coin_pickup", -8.0, 1.3)
			if got or float(h["t"]) > float(evo_param("tip_jar", "life", 8.0)):
				h["dead"] = true
				hearts.remove_at(i)

	## ---- Dance-Off: three steps on the beat against one tough partner -----------------------------------------
	func _duel_step() -> void:
		if duel.is_empty():
			return
		duel["steps"] = int(duel["steps"]) + 1
		var e: EnemyManager.E = duel["e"]
		world().fx.star(e.pos + Vector2(0, -e.radius * 2.0), 12.0, ROSE, 0.2)
		if int(duel["steps"]) < int(evo_param("dance_off", "steps", 3)):
			return
		stats["duels"] += 1
		var share: float = float(evo_param("dance_off", "boss_pct", 0.03)) if float(e.def.boss_time) > 0.0 else float(evo_param("dance_off", "elite_pct", 0.35))
		var amount: float = dmg(float(evo_param("dance_off", "mult", 6.0))) + e.max_hp * share
		world().fx.float_text(e.pos + Vector2(0, -34), "OUTDANCED!", GOLD, 17)
		world().fx.ring(e.pos, 8.0, 60.0, 0.4, GOLD, 4.0)
		Audio.sfx("bard_finale", -7.0, 1.25)
		duel = {}
		duel_cd = float(evo_param("dance_off", "cooldown", 6.0))
		world().enemies.damage(e, amount, (e.pos - player.global_position).normalized(), 120.0, GOLD)

	func _step_duel(delta: float) -> void:
		if not has_evo("dance_off"):
			return
		if not duel.is_empty():
			var e: EnemyManager.E = duel["e"]
			duel["t"] = float(duel["t"]) - delta
			if not e.alive or e.uid != int(duel["uid"]) or float(duel["t"]) <= 0.0:
				duel = {}
			return
		if duel_cd > 0.0:
			return
		var reach := float(evo_param("dance_off", "range", 280.0))
		var best: EnemyManager.E = null
		for e in world().enemies.elites:
			if e.alive and e.pos.distance_to(player.global_position) < reach and (best == null or e.max_hp > best.max_hp):
				best = e
		if best == null:        # nobody special around: the toughest one in reach will do
			best = BardKit.toughest(world().enemies, player.global_position, reach)
		if best != null:
			duel = {"e": best, "uid": best.uid, "steps": 0, "t": float(evo_param("dance_off", "time", 9.0))}

	## ---- drawing -------------------------------------------------------------------------------------------
	func draw_overlay(c: Node2D) -> void:
		var per := period()
		var u: float = beat_t / per
		var hot: bool = off_beat() <= window()
		# the closing ring: from wide to the ring at the feet, reaching it exactly on the beat
		var r_in := 15.0
		var r: float = lerpf(40.0, r_in, u)
		var full: bool = groove >= max_groove()
		var base: Color = GOLD if hot else Color(0.8, 0.75, 0.95)
		c.draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.5))
		c.draw_arc(Vector2.ZERO, r_in, 0.0, TAU, 32, Color(base.r, base.g, base.b, 0.85 if hot else 0.35), 2.0)
		c.draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, Color(base.r, base.g, base.b, 0.15 + 0.6 * u), 2.0)
		if pop > 0.0:
			c.draw_arc(Vector2.ZERO, r_in + 16.0 * (1.0 - pop), 0.0, TAU, 32, Color(1.0, 0.9, 0.6, pop), 3.0)
		for k in max_groove():     # Groove pips on the ring
			var a: float = -PI * 0.5 + TAU * float(k) / float(max_groove())
			var on: bool = k < groove
			c.draw_circle(Vector2.from_angle(a) * 22.0, 3.5 if on else 2.0, (GOLD if full else ROSE) if on else Color(0.6, 0.55, 0.7, 0.5))
		if mosh_t > 0.0:
			var rr := float(evo_param("mosh_pit", "radius", 130.0))
			for k in 5:
				var a2: float = clock * 3.4 + TAU * float(k) / 5.0
				c.draw_arc(Vector2.ZERO, rr * 1.0, a2, a2 + 0.8, 10, Color(ROSE.r, ROSE.g, ROSE.b, 0.5), 3.0)
				c.draw_arc(Vector2.ZERO, rr * 0.62, -a2, -a2 + 0.7, 10, Color(TEAL.r, TEAL.g, TEAL.b, 0.45), 2.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_over(c: KitLayer) -> void:
		for d in dancers:
			var e: EnemyManager.E = d["e"]
			var t: float = d["age"]
			var fl: float = minf(1.0, float(d["t"]) * 3.0)
			for k in 2:
				var q: float = fposmod(t * 1.1 + 0.5 * float(k), 1.0)
				var at: Vector2 = e.pos + Vector2((9.0 if k == 0 else -9.0) + sin(t * 6.0) * 3.0, -e.radius * 1.7 - q * 18.0)
				var col: Color = ROSE if k == 0 else TEAL
				KitLayer.cell(c, tex, 3, k, at, Color(col.r, col.g, col.b, (1.0 - q) * fl))
		if not duel.is_empty():
			var e2: EnemyManager.E = duel["e"]
			var top: Vector2 = e2.pos + Vector2(0, -e2.radius * 2.0 - 12.0)
			for k in int(evo_param("dance_off", "steps", 3)):
				var on: bool = k < int(duel["steps"])
				KitLayer.cell(c, tex, 3, 2, top + Vector2(-14.0 + 14.0 * float(k), 0), GOLD if on else Color(0.5, 0.45, 0.6, 0.7))
			c.draw_arc(e2.pos, e2.radius + 10.0, clock * 2.0, clock * 2.0 + 4.6, 28, Color(ROSE.r, ROSE.g, ROSE.b, 0.8), 2.0)

	func _draw_tip(c: Node2D, d: Dictionary) -> void:
		var t: float = d["t"]
		var left: float = float(evo_param("tip_jar", "life", 8.0)) - t
		var a: float = 1.0 if left > 2.0 else 0.4 + 0.6 * absf(sin(t * 10.0))
		var at: Vector2 = ((d["pos"] as Vector2) + Vector2(0, -4.0 + sin(t * 4.0) * 1.5)).round()
		var red := Color(1.0, 0.35, 0.45, a)
		c.draw_circle(at, 11.0, Color(1.0, 0.4, 0.5, 0.14 * a))
		for rct in [Rect2(-5, -4, 4, 2), Rect2(1, -4, 4, 2), Rect2(-6, -2, 12, 3), Rect2(-5, 1, 10, 2), Rect2(-3, 3, 6, 2), Rect2(-1, 5, 2, 1)]:
			c.draw_rect(Rect2(at + rct.position, rct.size), red)
		c.draw_rect(Rect2(at + Vector2(-4, -3), Vector2(2, 2)), Color(1.0, 0.85, 0.9, a))

	func hud_line() -> String:
		return "GROOVE %d/%d" % [groove, max_groove()]
