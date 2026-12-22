extends Node
## Test harness (not part of the game): Jack and Fun-Guy - the lob, the candy spill, the walk cycles and every evolution option.
## Modes (one per run, --mode=NAME):
##   lob      screenshots of a pumpkin in flight, just landing and after the blast     -> lob_*.png    (needs a renderer)
##   walk     the 14-cell walk sheets played back as strips                            -> walk.png     (needs a renderer)
##   evos     headless: one scenario per option, prints "EVO <id> OK|FAIL <detail>" lines for --who=jack|fun_guy
##   shots    one screenshot per option scenario                                      -> evo_<id>.png (needs a renderer, --who=...)
## Renderer modes on Linux without a display: wrap in `xvfb-run -a -s "-screen 0 1280x720x24"` and add
## `--rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1280x720`.
## Run:  godot --headless --path . --fixed-fps 60 res://tests/jack_fun_check.tscn -- --mode=evos --who=jack
var mode := "lob"
var who := "jack"
var out_dir := ProjectSettings.globalize_path("user://shots")
var only := ""
var slot_only := ""
## shots mode: option id -> [probe key that must turn non-zero, seconds to wait after that before saving the picture]
const SNAP := {
	"seeking_seeds": ["seekers", 0.12], "pumpkin_patch": ["patches", 1.4], "trick_or_treat": ["glowlob", 0.3],
	"murder_of_crows": ["crows", 0.9], "rolling_gourd": ["rollers", 0.8], "colossal_gourd": ["colossal", 0.45],
	"lantern_lure": ["lanterns", 0.8], "rotten_pulp": ["pools", 0.8],
	"sugar_rush": ["rush", 0.5], "toffee_strands": ["links", 0.5], "gingerbread_brigade": ["soldiers", 1.2],
	"sugar_bomb": ["bomb_cd", 0.1], "hex_mark": ["hexed", 0.4], "poison_apple": ["clouds", 0.8],
	"witching_hour": ["witch", 1.5], "bat_swarm": ["bats", 0.35],
	"mother_cords": ["cords", 1.0], "quorum_pulse": ["pulses", 0.1], "fairy_ring": ["erupt", 0.12], "mother_hub": ["near", 0.5],
	"puffball_burst": ["clouds", 0.35], "spore_trail": ["trails", 1.5], "cordyceps": ["strikes", 0.1], "fruiting_bodies": ["extra", 0.5],
	"nutrient_relay": ["relays", 0.12], "truffle_hunt": ["truffle", 0.9], "fruiting_burst": ["nova", 0.18], "compost_heap": ["mult", 0.5],
	"antibiotic_barrier": ["flash", 0.05], "digestive_enzymes": ["dissolved", 0.8], "honey_fungus": ["grabbed", 0.6], "parasitic_siphon": ["siphoned", 0.6],
}
var w: World
var fails := 0
var _foes: Array = []
var _shots := false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("SAVED ", name, " ", img.get_size())


func _new_world(char_id: String) -> void:
	if w != null:
		w.queue_free()
		await _frames(2)
	w = World.new()
	add_child(w)
	w.start(char_id)
	w.player.mods["max_hp"] = {"add": 1.0e7, "mul": 1.0}
	w.player.refresh()
	w.player.hp = w.player.max_hp
	w.enemies.director_paused = true
	w.no_gems = true
	if w.act_banner != null:
		w.act_banner.visible = false
	if w.hud != null:
		w.hud.announce_label.visible = false


func _dummies(n: int, min_r: float, max_r: float, hp_mult: float = 3000.0, still: bool = false) -> Array:
	var out: Array = []
	for i in n:
		# still (screenshot) dummies stand in an arc to the right so Jack and the effect stay readable
		var a: float = TAU * float(i) / float(n) + randf() * 0.3
		if still:
			a = lerpf(-0.8, 0.8, float(i) / float(maxi(1, n - 1)))
		var e = w.enemies.spawn(DB.enemies["goblin"], w.player.global_position + Vector2.from_angle(a) * randf_range(min_r, max_r), hp_mult, 0.0)
		if e != null:
			if still:
				e.speed = 0.0
			out.append(e)
	return out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--mode="): mode = s.substr(7)
		elif s.begins_with("--out="): out_dir = s.substr(6)
		elif s.begins_with("--who="): who = s.substr(6)
		elif s.begins_with("--only="): only = s.substr(7)
		elif s.begins_with("--slot="): slot_only = s.substr(7)
	DirAccess.make_dir_recursive_absolute(out_dir)
	seed(11)
	await _frames(2)
	match mode:
		"lob":
			await _lob()
		"walk":
			await _walk()
		"evos":
			await _evos(false)
		"shots":
			await _evos(true)
	print("DONE mode=%s fails=%d" % [mode, fails])
	get_tree().quit(1 if fails > 0 else 0)


## One pumpkin thrown at a goblin standing ~220 px away: arc screenshots at a few moments.
func _lob() -> void:
	await _new_world("jack")
	var pp: Vector2 = w.player.global_position
	var e = w.enemies.spawn(DB.enemies["goblin"], pp + Vector2(150.0, -20.0), 20.0, 0.0)
	e.speed = 0.0
	w.player.weapon.reload_t = 0.0
	var shots := {5: "lob_a_early", 10: "lob_b_mid", 16: "lob_c_late"}
	var landed_at := -1
	for f in 140:
		await _frames(1)
		if shots.has(f):
			await _save(String(shots[f]))
		if landed_at < 0 and w.projectiles.lobs.is_empty() and f > 5:
			landed_at = f
			await _frames(3)
			await _save("lob_d_burst")
	print("LOB landed_at_frame=%d enemy_hp=%.0f/%.0f" % [landed_at, e.hp, e.max_hp])


## The 14-cell sheets: legacy run, the new cycle, and the idle loop, side by side.
func _walk() -> void:
	await _new_world("jack")
	var strips := Control.new()
	add_child(strips)
	var y := 40.0
	for cid in ["jack", "fun_guy"]:
		var d = DB.characters[cid]
		var tex: Texture2D = DB.texture(String(d.sprite))
		var rows := [["legacy run", [2, 3, 4, 5]], ["new run", d.run_cycle], ["new idle", d.idle_cycle]]
		for row in rows:
			var x := 20.0
			for idx in (row[1] as Array):
				var s := Sprite2D.new()
				s.texture = tex
				s.hframes = int(d.frames)
				s.frame = int(idx)
				s.scale = Vector2(3, 3)
				s.position = Vector2(x + 96.0, y + 96.0)
				strips.add_child(s)
				x += 100.0
			y += 100.0
	await _frames(3)
	await _save("walk")


# ===================================================================== option scenarios
## [who, weapon_branch, weapon_e1, weapon_e2, passive_branch, passive_e1, passive_e2] picks so that every option is taken once.
func _combos() -> Array:
	return [
		{"slot": "weapon", "b": 0, "e1": 0, "e2": 0}, {"slot": "weapon", "b": 0, "e1": 1, "e2": 1},
		{"slot": "weapon", "b": 1, "e1": 0, "e2": 0}, {"slot": "weapon", "b": 1, "e1": 1, "e2": 1},
		{"slot": "passive", "b": 0, "e1": 0, "e2": 0}, {"slot": "passive", "b": 0, "e1": 1, "e2": 1},
		{"slot": "passive", "b": 1, "e1": 0, "e2": 0}, {"slot": "passive", "b": 1, "e1": 1, "e2": 1},
	]


func _evos(shots: bool) -> void:
	for c in _combos():
		if slot_only != "" and slot_only != String(c["slot"]):
			continue
		await _new_world(who)
		w.dev_set_kit(String(c["slot"]), 16, int(c["b"]), int(c["e1"]), int(c["e2"]))
		var ab0: Ability = w.player.weapon if c["slot"] == "weapon" else w.player.passive
		var ids: Array = ab0.evo_ids.duplicate()
		print("COMBO %s %s b=%d e1=%d e2=%d ids=%s" % [who, c["slot"], c["b"], c["e1"], c["e2"], str(ids)])
		for id in ids:
			if only != "" and only != String(id):
				continue
			# a fresh world per option, so timers from the previous scenario cannot leak in
			await _new_world(who)
			w.dev_set_kit(String(c["slot"]), 16, int(c["b"]), int(c["e1"]), int(c["e2"]))
			var ab: Ability = w.player.weapon if c["slot"] == "weapon" else w.player.passive
			await _scenario(String(id), ab, shots)


## One option scenario. Each id has its own setup and its own pass/fail test; a screenshot is taken at the end in `shots` mode.
func _scenario(id: String, ab: Ability, shots: bool) -> void:
	var ok := true
	var detail := ""
	var seen := {}
	w.player.hp = w.player.max_hp
	# trap options need walkers to step on the candy, so those keep moving dummies even in shots mode
	var walkers := id in ["toffee_strands", "hex_mark", "bat_swarm", "spore_trail"]
	var close := id in ["digestive_enzymes", "parasitic_siphon", "fruiting_burst", "mother_hub"]   # these need foes standing inside the aura
	var far := id == "honey_fungus"   # feelers only grab foes outside the aura, so stand them beyond it
	var foes: Array = _dummies(14, 90.0, 240.0) if (not shots or walkers) else (_dummies(9, 30.0, 60.0, 3000.0, true) if close else (_dummies(9, 170.0, 215.0, 3000.0, true) if far else _dummies(9, 90.0, 170.0, 3000.0, true)))
	_foes = foes
	_shots = shots
	# the long timers are shortened for the test so each mechanism fires inside the run (this changes no game data)
	if id == "fairy_ring":
		(ab.flags["fairy_ring"] as Dictionary)["every"] = 2.0
	if id == "truffle_hunt":
		(ab.flags["truffle_hunt"] as Dictionary)["every"] = 2.0
	var secs := 14.0
	await _frames(2)
	var frames := int(secs * 60.0)
	# shots mode: the sim fast-forwards with rendering switched off (--fixed-fps), then draws a few frames around the
	# moment the option first does something visible and saves one screenshot.
	var snap: Array = SNAP.get(id, ["", 0.3])
	var snap_at := -1
	if shots:
		RenderingServer.render_loop_enabled = false
	for f in frames:
		await _frames(1)
		_probe(id, ab, seen, f)
		if shots and snap_at < 0 and float(seen.get(String(snap[0]), 0.0)) > 0.0:
			snap_at = f + int(float(snap[1]) * 60.0)
		if shots and f == snap_at:
			RenderingServer.render_loop_enabled = true
			await _frames(3)
			await _save("evo_%s" % id)
			RenderingServer.render_loop_enabled = false
			break
	if shots:
		RenderingServer.render_loop_enabled = true
	var verdict: Array = _verdict(id, ab, seen, foes)
	ok = bool(verdict[0])
	detail = String(verdict[1])
	if not ok:
		fails += 1
	print("EVO %s %s %s" % [id, "OK" if ok else "FAIL", detail])
	for e in foes:
		if e.alive:
			w.enemies.damage(e, 1.0e9, Vector2.ZERO, 0.0, Color.WHITE, "cleanup")


## Per-frame sampling that the verdicts below rely on. `seen` collects maxima and flags.
func _probe(id: String, ab: Ability, seen: Dictionary, f: int) -> void:
	var cnt := func(key: String, v) -> void:
		seen[key] = maxf(float(seen.get(key, 0.0)), float(v))
	match id:
		"seeking_seeds":
			for p in w.projectiles.live:
				if p.seek_turn > 0.0:
					cnt.call("seekers", 1.0)
		"pumpkin_patch":
			cnt.call("patches", ab.patches.size())
		"trick_or_treat":
			cnt.call("throws", ab.throws)
			for l in w.projectiles.lobs:
				if l.tell and l.glow > 0.0:
					cnt.call("glowlob", 1.0)
		"murder_of_crows":
			cnt.call("crows", ab.crows.size())
			for e in w.enemies.active:
				if e.marks.has("vulnerable") and String(e.marks["vulnerable"].get("src", "")) == "crow":
					cnt.call("crow_marks", 1.0)
		"rolling_gourd":
			cnt.call("rollers", ab.rollers.size())
		"lantern_lure":
			cnt.call("lanterns", ab.lanterns.size())
		"colossal_gourd":
			for l in w.projectiles.lobs:
				if l.scale > 2.0:
					cnt.call("colossal", 1.0)
					cnt.call("colossal_r", l.radius)
		"rotten_pulp":
			cnt.call("pools", ab.pools.size())
			for e in w.enemies.active:
				if e.slow < 0.99:
					cnt.call("slowed", 1.0)
		"sugar_rush":
			for b in w.player.buffs:
				if b["id"] == "sugar_rush":
					cnt.call("rush", 1.0)
		"toffee_strands":
			if not ab.strands.is_empty():
				cnt.call("links", (ab.strands["links"] as Array).size())
			for e in w.enemies.active:
				if e.slow < 0.99:
					cnt.call("slowed", 1.0)
		"gingerbread_brigade":
			cnt.call("soldiers", ab.soldiers.size())
		"sugar_bomb":
			cnt.call("bomb_cd", ab.bomb_cd)
		"hex_mark":
			for e in w.enemies.active:
				if e.marks.has("vulnerable") and String(e.marks["vulnerable"].get("src", "")) == "hex_mark":
					cnt.call("hexed", 1.0)
		"poison_apple":
			cnt.call("clouds", ab.clouds.size())
			cnt.call("lobs", w.projectiles.lobs.size())
		"witching_hour":
			cnt.call("witch", ab.witch_left)
			cnt.call("drops", ab.drops)
		"bat_swarm":
			cnt.call("bats", ab.bats.size())
			if f == 400 or f == 560:
				var killed := 0
				for e in w.enemies.active.duplicate():
					if e.poison_t > 0.0 and killed < 2:
						w.enemies.damage(e, 1.0e9, Vector2.ZERO, 0.0, Color.WHITE, "test_kill")
						killed += 1
				cnt.call("kills_made", killed)
		"mother_cords":
			cnt.call("cords", ab.cord_gate.size())
			cnt.call("nodes", ab.nodes.size())
		"quorum_pulse":
			cnt.call("nodes", ab.nodes.size())
			if ab.pulse_fx > 0.0:
				cnt.call("pulses", 1.0)
		"fairy_ring":
			if not ab.ring_fx.is_empty():
				cnt.call("erupt", 1.0)
		"mother_hub":
			for n in ab.nodes:
				cnt.call("hub_life", n["life"])
			if f == 100:
				w.player.hp = w.player.max_hp - 1000.0
			if f == 700 and w.player.hp > w.player.max_hp - 999.5:
				cnt.call("regen", 1.0)
			if ab.hub_near():
				cnt.call("near", 1.0)
				cnt.call("reduce", 1.0 - ab.incoming_damage_mult(10.0, Vector2.INF, ""))
		"puffball_burst":
			cnt.call("clouds", ab.clouds.size())
		"spore_trail":
			cnt.call("trails", ab.trails.size())
		"cordyceps":
			if f == 300:
				for k in mini(5, _foes.size()):
					var e = _foes[k]
					if e.alive:
						ab._infect(e)
						e.hp = e.max_hp * 0.3
			for r in ab.infected.values():
				if float(r.get("cord", 0.0)) > 0.0:
					cnt.call("turned", 1.0)
			cnt.call("strikes", ab.strikes.size())
		"fruiting_bodies":
			if f == 300 and _foes[0].alive:
				ab._infect(_foes[0])
			if f == 310 and _foes[0].alive:
				w.enemies.damage(_foes[0], 1.0e9, Vector2.ZERO, 0.0, Color.WHITE, "test_kill")
			var extra := 0
			for n in ab.nodes:
				if bool(n.get("extra", false)):
					extra += 1
			cnt.call("extra", extra)
		"nutrient_relay":
			if f == 300:
				var d := {"kind": "bloom", "pos": w.player.global_position + Vector2(12, 0), "t": 0.0, "dead": false, "r": 40.0, "life": 6.0, "mult": 1}
				ab.blooms.append(d)
				w.add_decal(d)
			cnt.call("relays", w.player.weapon.relays.size())
		"truffle_hunt":
			if not ab.truffle.is_empty():
				cnt.call("truffle", 1.0)
				if not _shots and float(ab.truffle["t"]) > 1.5:
					w.player.global_position = ab.truffle["pos"]
			if ab.stacks >= int(ab.p["max_stacks"]):
				cnt.call("collected", 1.0)
		"fruiting_burst":
			if f == 200:
				ab.stacks = int(ab.p["max_stacks"])
				ab.hold = float(ab.p["stack_hold"])   # as a real absorb would, so the stack does not decay before the burst check
				ab.decay = float(ab.p["stack_decay"])
			if not ab.nova_fx.is_empty():
				cnt.call("nova", 1.0)
			if f > 210 and ab.stacks == 0:
				cnt.call("reset", 1.0)
		"compost_heap":
			if f == 200:
				ab.p["bloom_chance"] = 1.0
				for k in 5:
					ab.on_kill({"pos": w.player.global_position + Vector2(220, 90)})
			var top := 0
			for b in ab.blooms:
				top = maxi(top, int(b["mult"]))
			cnt.call("mult", top)
		"antibiotic_barrier":
			if f == 200 or f == 230:
				w.projectiles.fire(ProjectileManager.Kind.HOSTILE, w.player.global_position + Vector2(140, 0), Vector2.LEFT, 120.0, 5.0, 6.0, 0, 5.0, Color(1.0, 0.3, 0.3), {})
			cnt.call("flash", ab.barrier_flash)
		"digestive_enzymes":
			for e in w.enemies.active:
				if e.marks.has("dissolved"):
					cnt.call("dissolved", 1.0)
			cnt.call("inside", ab.inside.size())
		"honey_fungus":
			cnt.call("grabbed", ab.grabbed.size())
		"parasitic_siphon":
			if f == 100:
				_foes[0].is_elite = true
				_foes[0].pos = w.player.global_position + Vector2(95, 0)
				w.player.hp = w.player.max_hp - 1000.0
			cnt.call("siphoned", ab.siphoned.size())
			if f > 130 and w.player.hp > w.player.max_hp - 999.5:
				cnt.call("healed", 1.0)
			if _foes[0].marks.has("vulnerable"):
				cnt.call("marked", 1.0)


func _verdict(id: String, ab: Ability, seen: Dictionary, foes: Array) -> Array:
	var lost := 0.0
	for e in foes:
		lost += e.max_hp - e.hp if e.alive else e.max_hp
	var base := "dmg=%.0f " % lost
	match id:
		"seeking_seeds":
			return [seen.get("seekers", 0.0) > 0.0, base + "seekers=%s" % seen.get("seekers", 0.0)]
		"pumpkin_patch":
			return [seen.get("patches", 0.0) > 0.0, base + "patches=%s" % seen.get("patches", 0.0)]
		"trick_or_treat":
			return [seen.get("throws", 0.0) >= 3.0, base + "throws=%s" % seen.get("throws", 0.0)]
		"murder_of_crows":
			return [seen.get("crows", 0.0) > 0.0 and seen.get("crow_marks", 0.0) > 0.0, base + "crows=%s marks=%s" % [seen.get("crows", 0.0), seen.get("crow_marks", 0.0)]]
		"rolling_gourd":
			return [seen.get("rollers", 0.0) > 0.0, base + "rollers=%s" % seen.get("rollers", 0.0)]
		"lantern_lure":
			return [seen.get("lanterns", 0.0) > 0.0, base + "lanterns=%s" % seen.get("lanterns", 0.0)]
		"colossal_gourd":
			return [seen.get("colossal", 0.0) > 0.0, base + "colossal_r=%s" % seen.get("colossal_r", 0.0)]
		"rotten_pulp":
			return [seen.get("pools", 0.0) > 0.0 and seen.get("slowed", 0.0) > 0.0, base + "pools=%s slowed=%s" % [seen.get("pools", 0.0), seen.get("slowed", 0.0)]]
		"sugar_rush":
			return [seen.get("rush", 0.0) > 0.0, base + "rush=%s" % seen.get("rush", 0.0)]
		"toffee_strands":
			return [seen.get("links", 0.0) > 0.0 and seen.get("slowed", 0.0) > 0.0, base + "links=%s slowed=%s" % [seen.get("links", 0.0), seen.get("slowed", 0.0)]]
		"gingerbread_brigade":
			return [seen.get("soldiers", 0.0) > 0.0, base + "soldiers=%s" % seen.get("soldiers", 0.0)]
		"sugar_bomb":
			return [seen.get("bomb_cd", 0.0) > 5.0, base + "bomb_cd_max=%s" % seen.get("bomb_cd", 0.0)]
		"hex_mark":
			return [seen.get("hexed", 0.0) > 0.0, base + "hexed=%s" % seen.get("hexed", 0.0)]
		"poison_apple":
			return [seen.get("clouds", 0.0) > 0.0, base + "clouds=%s lobs=%s" % [seen.get("clouds", 0.0), seen.get("lobs", 0.0)]]
		"witching_hour":
			return [seen.get("witch", 0.0) > 0.0, base + "witch_left_max=%s drops=%s" % [seen.get("witch", 0.0), seen.get("drops", 0.0)]]
		"bat_swarm":
			return [seen.get("bats", 0.0) > 0.0, base + "bats=%s kills_made=%s" % [seen.get("bats", 0.0), seen.get("kills_made", 0.0)]]
		"mother_cords":
			return [seen.get("cords", 0.0) > 0.0, base + "cord_hits=%s nodes=%s" % [seen.get("cords", 0.0), seen.get("nodes", 0.0)]]
		"quorum_pulse":
			return [seen.get("pulses", 0.0) > 0.0 and lost > 0.0, base + "pulses=%s nodes=%s" % [seen.get("pulses", 0.0), seen.get("nodes", 0.0)]]
		"fairy_ring":
			return [seen.get("erupt", 0.0) > 0.0 and lost > 0.0, base + "erupt=%s" % seen.get("erupt", 0.0)]
		"mother_hub":
			var life_ok: bool = absf(float(seen.get("hub_life", 0.0)) - float(ab.p["node_life"]) * 1.5) < 0.01
			return [life_ok and seen.get("near", 0.0) > 0.0 and absf(float(seen.get("reduce", 0.0)) - 0.2) < 0.001 and seen.get("regen", 0.0) > 0.0, base + "node_life=%s near=%s reduce=%s regen=%s" % [seen.get("hub_life", 0.0), seen.get("near", 0.0), seen.get("reduce", 0.0), seen.get("regen", 0.0)]]
		"puffball_burst":
			return [seen.get("clouds", 0.0) > 0.0, base + "clouds=%s" % seen.get("clouds", 0.0)]
		"spore_trail":
			return [seen.get("trails", 0.0) > 0.0, base + "trail_zones=%s" % seen.get("trails", 0.0)]
		"cordyceps":
			return [seen.get("turned", 0.0) > 0.0 and seen.get("strikes", 0.0) > 0.0, base + "turned=%s strikes=%s" % [seen.get("turned", 0.0), seen.get("strikes", 0.0)]]
		"fruiting_bodies":
			return [seen.get("extra", 0.0) > 0.0, base + "extra_nodes=%s" % seen.get("extra", 0.0)]
		"nutrient_relay":
			return [seen.get("relays", 0.0) > 0.0, base + "relay_beams=%s" % seen.get("relays", 0.0)]
		"truffle_hunt":
			return [seen.get("truffle", 0.0) > 0.0 and seen.get("collected", 0.0) > 0.0, base + "truffle=%s collected=%s" % [seen.get("truffle", 0.0), seen.get("collected", 0.0)]]
		"fruiting_burst":
			return [seen.get("nova", 0.0) > 0.0 and seen.get("reset", 0.0) > 0.0 and lost > 0.0, base + "nova=%s stacks_reset=%s" % [seen.get("nova", 0.0), seen.get("reset", 0.0)]]
		"compost_heap":
			return [seen.get("mult", 0.0) >= 4.0, base + "merged_mult=%s" % seen.get("mult", 0.0)]
		"antibiotic_barrier":
			return [seen.get("flash", 0.0) > 0.0, base + "barrier_flash=%s" % seen.get("flash", 0.0)]
		"digestive_enzymes":
			return [seen.get("dissolved", 0.0) > 0.0, base + "dissolved=%s inside=%s" % [seen.get("dissolved", 0.0), seen.get("inside", 0.0)]]
		"honey_fungus":
			return [seen.get("grabbed", 0.0) > 0.0, base + "grabbed=%s" % seen.get("grabbed", 0.0)]
		"parasitic_siphon":
			return [seen.get("siphoned", 0.0) > 0.0 and seen.get("healed", 0.0) > 0.0 and seen.get("marked", 0.0) > 0.0, base + "siphoned=%s healed=%s marked=%s" % [seen.get("siphoned", 0.0), seen.get("healed", 0.0), seen.get("marked", 0.0)]]
	return [true, base + "(no probe yet)"]
