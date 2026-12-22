class_name WeaponBehaviors
extends RefCounted
## One inner class per behavior key used by WeaponDef.behavior. Numbers come from the data Resources.

static func make(key: String) -> Ability:
    match key:
        "revolver": return Revolver.new()
        "cannon": return Cannon.new()
        "pumpkin_lob": return PumpkinLob.new()
        "melee_swipe": return MeleeSwipe.new()
        "melee_bite": return MeleeBite.new()
        "chain_lightning": return ChainLightning.new()
        "wave": return Screech.new()
        "skull": return SkullSummon.new()
        "goose_charge": return GooseCharge.new()
        "pickup_volley": return PickupVolley.new()
        "pickup_blast": return PickupBlast.new()
        "pickup_caltrops": return PickupCaltrops.new()
        "pickup_buff": return PickupBuff.new()
        "pickup_ward": return PickupWard.new()
        "flicker_strike": return FlickerStrike.new()
        "mycelium_net": return MyceliumNet.new()
        "worm_ride": return WormRide.new()
        "bard_lute": return BardKit.Lute.new()
        "rootquake": return DruidKit.Rootquake.new()
    return null


static func jagged(a: Vector2, b: Vector2, segs: int = 6, amp: float = 9.0) -> PackedVector2Array:
    var pts := PackedVector2Array()
    var d := b - a
    var n := d.orthogonal().normalized()
    pts.append(a)
    for i in range(1, segs):
        var f := float(i) / float(segs)
        pts.append(a + d * f + n * randf_range(-amp, amp))
    pts.append(b)
    return pts


# =============================================================================================== Cowboy
class Revolver extends Ability:
    var ammo := 0
    var shot_t := 0.0
    var reload_t := 0.0
    var reload_total := 1.0
    var reloading := false
    var fan_t := 0.0          # fan_the_hammer cooldown
    var still_t := 0.0        # dead_eye stillness meter
    var armed := false        # dead_eye: standing still, next shot is a slug
    var showdown_t := 0.0     # showdown re-mark cadence
    var first_shot := false   # quickdraw: true until the first shot after a reload
    var reload_hurt := false  # quickdraw: took a hit during the current reload
    var shot_index := 0       # dead_mans_hand: 0-based index within the cylinder
    const DEAD_EYE_CUE := 9101

    func on_ready() -> void:
        ammo = int(p["shots"])
        first_shot = true

    func on_player_hurt(_amount: float) -> void:
        if reloading:
            reload_hurt = true

    ## fast_hands (whip evolution) calls this to instantly top off the cylinder.
    func reload_now() -> void:
        ammo = int(p["shots"])
        reloading = false
        reload_t = 0.0
        shot_index = 0
        first_shot = true

    func update(delta: float) -> void:
        var moving := EvoPrims.is_moving(player)
        if moving and armed and has_evo("dead_eye"):
            armed = false
            still_t = 0.0
            world().fx.clear_cues(DEAD_EYE_CUE)
        if reloading:
            var rate := 1.0
            if has_evo("running_reload"):
                rate = float(evo_param("running_reload", "moving_rate", 2.5)) if moving else float(evo_param("running_reload", "still_rate", 0.7))
            reload_t -= delta * rate * maxf(0.25, player.reload_mult)
            if reload_t <= 0.0:
                reloading = false
                ammo = int(p["shots"])
                shot_index = 0
                first_shot = true
                world().fx.emit(player.global_position + Vector2(0, -16), Vector2.ZERO, 0.12, 9.0, Color(1.0, 0.9, 0.5), 1, 0.0)
                Audio.sfx("button_click", -10.0, 1.8, 0.02)
            return
        if has_evo("showdown"):
            showdown_t -= delta
            if showdown_t <= 0.0:
                showdown_t = 0.5
                _mark_showdown()
        if has_evo("fan_the_hammer"):
            fan_t -= delta
            if fan_t <= 0.0 and ammo > 0 and shot_t <= 0.0:
                var near: EnemyManager.E = world().enemies.nearest(player.global_position, float(evo_param("fan_the_hammer", "trigger_range", 80.0)), {})
                if near != null:
                    _fan(near)
                    return
        if has_evo("dead_eye"):
            if moving:
                still_t = 0.0
                if armed:
                    armed = false
                    world().fx.clear_cues(DEAD_EYE_CUE)
            else:
                still_t += delta
                if not armed and still_t >= float(evo_param("dead_eye", "still_time", 0.7)):
                    armed = true
                    world().fx.cue_converge(DEAD_EYE_CUE, 0, player.global_position, 90.0, 18.0, Color(1.0, 0.85, 0.4), 1.0)
        shot_t -= delta
        if shot_t > 0.0:
            return
        var tgt: EnemyManager.E = player.target()
        if tgt == null or tgt.pos.distance_to(player.global_position) > float(p["range"]):
            return
        var slug := false
        if armed and has_evo("dead_eye"):
            slug = true
            armed = false
            still_t = 0.0
            world().fx.clear_cues(DEAD_EYE_CUE)
        _shoot(tgt, slug)
        ammo -= 1
        shot_index += 1
        shot_t = float(p["shot_interval"]) * cd()
        if ammo <= 0:
            reloading = true
            reload_total = float(p["reload_time"]) * cd()
            reload_t = reload_total
            reload_hurt = false

    ## Point-blank cylinder dump (fan_the_hammer): several rounds in a wide arc.
    func _fan(tgt: EnemyManager.E) -> void:
        var dir: Vector2 = (tgt.pos - player.global_position).normalized()
        var n2: int = maxi(1, ammo)
        var col := Color(1.0, 0.82, 0.35)
        var half := float(evo_param("fan_the_hammer", "fan_deg", 70.0)) * 0.5
        for i in n2:
            var a := dir.rotated(deg_to_rad(lerpf(-half, half, float(i) / float(maxi(n2 - 1, 1)))))
            var o := player.fire_origin(i, a)
            world().projectiles.fire(ProjectileManager.Kind.BULLET, o, a, float(p["speed"]), dmg(), float(p["radius"]), int(p["pierce"]), float(p["range"]) * 0.5 / float(p["speed"]), col, {"skin": AbilityArt.weapon_proj_skin(def), "knock": 30.0})
        world().fx.muzzle(player.fire_origin(0, dir), dir, col, AbilityArt.weapon_muzzle_skin(def))
        world().fx.wedge(player.global_position, dir.angle(), deg_to_rad(float(evo_param("fan_the_hammer", "fan_deg", 70.0))), float(p["range"]) * 0.5, 0.18, col)
        Audio.sfx("revolver_shot", -6.0)
        Game.shake(1.6)
        ammo = 0
        fan_t = float(evo_param("fan_the_hammer", "cooldown", 4.0)) * cd()
        reloading = true
        reload_total = float(p["reload_time"]) * cd()
        reload_t = reload_total
        reload_hurt = false
        player.impulse(-dir * 40.0)

    ## Mark the toughest enemy in range; hits on it gain a mid-range damage peak.
    func _mark_showdown() -> void:
        var r := float(p["range"])
        var best: EnemyManager.E = null
        for e in world().enemies.query_circle(player.global_position, r):
            if best == null or e.max_hp > best.max_hp:
                best = e
        if best != null:
            world().enemies.mark(best, "showdown", 2.0, "showdown")

    func _showdown_mult(dist: float, rng: float) -> float:
        var peak := float(evo_param("showdown", "peak", 0.6))
        var f := 1.0 - absf(dist / maxf(rng, 1.0) - 0.5) * 2.0
        return 1.0 + minf(peak * clampf(f, 0.0, 1.0), float(evo_param("showdown", "bonus_max", 0.5)))

    func _shoot(tgt: EnemyManager.E, slug: bool) -> void:
        var origin := player.global_position
        var dist := tgt.pos.distance_to(origin)
        var dir: Vector2 = (tgt.pos - origin).normalized()
        var n: int = player.scaled_count(int(p["count"]))
        var col := Color(1.0, 0.82, 0.35)
        var mult := 1.0
        var pierce := int(p["pierce"])
        var quick := false
        if has_evo("quickdraw") and first_shot:
            quick = true
            mult *= float(evo_param("quickdraw", "first_mult", 3.0))
            if not reload_hurt:
                pierce = int(evo_param("quickdraw", "perfect_pierce", 99))
        first_shot = false
        if slug:
            mult *= float(evo_param("dead_eye", "mult", 3.0))
            pierce = int(evo_param("dead_eye", "pierce", 99))
        if has_evo("showdown") and world().enemies.has_mark(tgt, "showdown"):
            mult *= _showdown_mult(dist, float(p["range"]))
        var ace := has_evo("dead_mans_hand") and shot_index == int(p["shots"]) - 1
        if ace:
            mult *= 2.0
        var single := quick or slug
        for i in n:
            if single and i > 0:
                break
            var spread := deg_to_rad(randf_range(-1.0, 1.0) * float(p["spread_deg"])) + (0.0 if i == 0 else randf_range(-0.14, 0.14))
            var o := player.fire_origin(i, dir)
            var opts := {"skin": AbilityArt.weapon_proj_skin(def), "knock": 30.0}
            if has_evo("ricochet_rounds"):
                opts["ricochet"] = true
                opts["ricochet_range"] = float(evo_param("ricochet_rounds", "range", 140.0))
                opts["ricochet_mult"] = float(evo_param("ricochet_rounds", "mult", 0.6))
                opts["ricochet_bounces"] = int(evo_param("ricochet_rounds", "bounces", 1))
            if has_evo("long_barrel"):
                opts["dist_gain"] = float(evo_param("long_barrel", "per_100px", 0.1)) / 100.0
                opts["dist_cap"] = float(evo_param("long_barrel", "cap", 0.6))
            if ace and i == 0:
                opts["burst_r"] = float(evo_param("dead_mans_hand", "burst_radius", 70.0))
                opts["burst_dmg"] = dmg() * float(evo_param("dead_mans_hand", "burst_mult", 2.5))
            world().projectiles.fire(ProjectileManager.Kind.BULLET, o, dir.rotated(spread), float(p["speed"]), dmg() * mult, float(p["radius"]), pierce, float(p["range"]) / float(p["speed"]), col, opts)
        world().fx.muzzle(player.fire_origin(0, dir), dir, col, AbilityArt.weapon_muzzle_skin(def))
        if slug:
            world().fx.beam_between(origin, origin + dir * float(p["range"]), 3.0, 0.16, col)
            Game.shake(2.2)
        elif quick:
            world().fx.lash(origin, dir.angle(), 40.0, col)
            Game.shake(1.4)
        else:
            Audio.sfx("revolver_shot", -7.0)
            Game.shake(0.9)
        player.impulse(-dir * 28.0)

    func draw_overlay(c: Node2D) -> void:
        var shots := int(p["shots"])
        if reloading:
            var k := 1.0 - reload_t / maxf(reload_total, 0.01)
            c.draw_arc(Vector2(0, -16), 19.0, -PI * 0.5, -PI * 0.5 + TAU * k, 28, Color(1.0, 0.85, 0.4, 0.95), 2.5)
            c.draw_arc(Vector2(0, -16), 19.0, 0.0, TAU, 28, Color(0, 0, 0, 0.25), 1.0)
        else:
            for i in shots:
                var a := -PI * 0.5 + (float(i) / float(shots)) * TAU
                var pos := Vector2(0, -16) + Vector2.from_angle(a) * 19.0
                c.draw_circle(pos, 1.7, Color(1.0, 0.85, 0.4, 0.9) if i < ammo else Color(0.2, 0.2, 0.2, 0.5))
            if armed:
                c.draw_arc(Vector2(0, -16), 23.0, 0.0, TAU, 28, Color(1.0, 0.95, 0.6, 0.9), 2.0)

    func hud_line() -> String:
        return "RELOAD" if reloading else "%d/%d" % [ammo, int(p["shots"])]


# =============================================================================================== Pirate
class Cannon extends Ability:
    ## Analytic tracer for the evolutions that have to follow a shot themselves:
    ## pooled projectiles get recycled, so their Pr cannot be tracked by reference.
    class Tracer:
        var kind := 0                # 0 = chain shot, 1 = burning pitch trail
        var origin := Vector2.ZERO
        var dir := Vector2.ZERO
        var speed := 0.0
        var dist := 0.0
        var max_dist := 0.0
        var next_at := 0.0
        var count := 0
        var spread := 0.0
        var width := 0.0
        var dmg := 0.0
        var gate: Dictionary = {}

    var reload_t := 0.6
    var reload_total := 1.0
    var charging := 0.0
    # Pirate evolutions (hand cannon)
    var tracers: Array = []         # chain_shot / burning_pitch tracers
    var phantom_t := 0.0             # phantom_broadside: countdown to the next rake
    var phantom_tell := 0.0          # phantom_broadside: tell seconds left
    var phantom_dir := Vector2.ZERO
    var phantom_gate: Dictionary = {}
    var primed: Dictionary = {}      # primed_powder: uid -> {pos, t, gen}

    func update(delta: float) -> void:
        _update_tracers(delta)
        if has_evo("phantom_broadside"):
            _update_phantom(delta)
        if has_evo("primed_powder"):
            _update_primed(delta)
        if charging > 0.0:
            charging -= delta
            if charging <= 0.0:
                _fire()
                reload_total = float(p["reload_time"]) * cd()
                reload_t = reload_total
            return
        reload_t -= delta * maxf(0.25, player.reload_mult)
        if reload_t <= 0.0:
            var tgt: EnemyManager.E = player.target()
            if tgt != null and tgt.pos.distance_to(player.global_position) < float(p["range"]):
                charging = 0.32
                Audio.sfx("button_click", -6.0, 0.6, 0.0)

    func _fire() -> void:
        var tgt: EnemyManager.E = player.target()
        var dir: Vector2 = player.aim_dir() if tgt == null else (tgt.pos - player.global_position).normalized()
        var col := Color(1.0, 0.55, 0.2)
        var near: Array = world().enemies.query_circle(player.global_position, float(p["range"]))
        var mortar := has_evo("bombard") and not near.is_empty()
        if mortar:
            _fire_mortar(dir, col)
        else:
            _fire_balls(dir, col)
        var m := player.fire_origin(0, dir)
        world().fx.muzzle(m, dir, col, AbilityArt.weapon_muzzle_skin(def))
        for k in 10:
            world().fx.emit(m, Vector2.from_angle(dir.angle() + randf_range(-0.5, 0.5)) * randf_range(40.0, 150.0), randf_range(0.3, 0.6), randf_range(3.0, 6.0), Color(0.6, 0.6, 0.6, 0.6), 1, 3.0, 0.0, false)
        Audio.sfx("hand_cannon", -3.0)
        Game.shake(5.0)
        _recoil(dir)

    ## ---- hand cannon evolutions ------------------------------------------------------------
    func _fire_balls(dir: Vector2, col: Color) -> void:
        var n: int = player.scaled_count(int(p["count"]))
        var opts := {"skin": AbilityArt.weapon_proj_skin(def), "knock": 240.0, "shrapnel": int(p["shrapnel"]), "shr_dmg": float(p["shrapnel_damage"])}
        if has_evo("rebound"):
            opts["rebound"] = true
            opts["rebound_range"] = float(p["range"])
            opts["catch_radius"] = float(evo_param("rebound", "catch_radius", 18.0))
            opts["catch_cb"] = Callable(self, "_catch_ball")
        if has_evo("primed_powder"):
            opts["hit_cb"] = Callable(self, "_prime_enemy")
        var lead := player.fire_origin(0, dir)
        for i in n:
            var o := player.fire_origin(i, dir)
            var d := dir.rotated(0.0 if i == 0 else randf_range(-0.16, 0.16))
            world().projectiles.fire(ProjectileManager.Kind.CANNON, o, d, float(p["speed"]), dmg(), float(p["radius"]), int(p["pierce"]), float(p["range"]) / float(p["speed"]), col, opts)
        if has_evo("chain_shot"):
            _start_chain(lead, dir)
        if has_evo("broadside"):
            _fire_broadside(dir, col)
        if has_evo("burning_pitch"):
            _start_pitch(lead, dir)

    ## chain_shot: a linked pair whose chain sweeps enemies along the shot.
    func _start_chain(origin: Vector2, dir: Vector2) -> void:
        var tr := Tracer.new()
        tr.kind = 0
        tr.origin = origin
        tr.dir = dir
        tr.speed = float(p["speed"])
        tr.max_dist = float(p["range"])
        tr.spread = float(evo_param("chain_shot", "spread", 0.12))
        tr.width = float(evo_param("chain_shot", "chain_width", 6.0))
        tr.dmg = dmg() * float(evo_param("chain_shot", "chain_mult", 0.5))
        tracers.append(tr)

    ## burning_pitch: a fire trail dropped along the shot path.
    func _start_pitch(origin: Vector2, dir: Vector2) -> void:
        var tr := Tracer.new()
        tr.kind = 1
        tr.origin = origin
        tr.dir = dir
        tr.speed = float(p["speed"])
        tr.max_dist = float(p["range"])
        tr.next_at = float(evo_param("burning_pitch", "spacing", 40.0))
        tracers.append(tr)

    func _update_tracers(delta: float) -> void:
        if tracers.is_empty():
            return
        var now: float = world().run_time
        for i in range(tracers.size() - 1, -1, -1):
            var tr: Tracer = tracers[i]
            var d0 := tr.dist
            tr.dist += tr.speed * delta
            var d1 := tr.dist
            if tr.kind == 0 and tr.width > 0.0:
                var half := tr.spread * 0.5
                var a0 := tr.origin + tr.dir.rotated(-half) * d0
                var a1 := tr.origin + tr.dir.rotated(-half) * d1
                var b0 := tr.origin + tr.dir.rotated(half) * d0
                var b1 := tr.origin + tr.dir.rotated(half) * d1
                EvoPrims.gated_segment_hit(world(), a0, a1, tr.width * 0.5, tr.dmg, tr.gate, now, 0.5, tr.dir, 30.0, "chain_shot")
                EvoPrims.gated_segment_hit(world(), b0, b1, tr.width * 0.5, tr.dmg, tr.gate, now, 0.5, tr.dir, 30.0, "chain_shot")
                world().fx.beam_between(a1, b1, 2.0, 0.08, Color(0.95, 0.85, 0.65, 0.85))
            elif tr.kind == 1:
                var cap := int(evo_param("burning_pitch", "max_patches", 10))
                var spacing := float(evo_param("burning_pitch", "spacing", 40.0))
                while tr.count < cap and d1 >= tr.next_at:
                    _drop_pitch(tr.origin + tr.dir * tr.next_at)
                    tr.next_at += spacing
                    tr.count += 1
            if tr.dist >= tr.max_dist:
                tracers.remove_at(i)

    func _drop_pitch(pos: Vector2) -> void:
        var radius := float(evo_param("burning_pitch", "radius", 26.0))
        var life := float(evo_param("burning_pitch", "life", 3.0))
        var mult := float(evo_param("burning_pitch", "dps_mult", 0.3))
        world().projectiles.spawn_trap_zone(pos, radius, dmg() * mult * 0.5, life, {"color": Color(1.0, 0.45, 0.15), "src": "burning_pitch", "tick_interval": 0.5})

    ## broadside: extra port and starboard balls, but only while moving.
    func _fire_broadside(dir: Vector2, col: Color) -> void:
        if player.vel.length() < float(evo_param("broadside", "min_speed", 30.0)):
            return
        var n2: int = int(evo_param("broadside", "side_balls", 2))
        var mult := float(evo_param("broadside", "side_mult", 0.7))
        for i in n2:
            var side := 1.0 if i % 2 == 0 else -1.0
            var d := dir.rotated(side * PI * 0.5)
            var o := player.global_position + Vector2(0, -14) + d * 10.0
            world().projectiles.fire(ProjectileManager.Kind.CANNON, o, d, float(p["speed"]) * 0.85, dmg() * mult, float(p["radius"]) * 0.7, 1, float(p["range"]) / float(p["speed"]), col, {"skin": AbilityArt.weapon_proj_skin(def), "knock": 120.0})
        world().fx.muzzle(player.global_position + Vector2(0, -14), dir.rotated(PI * 0.5), col, AbilityArt.weapon_muzzle_skin(def))

    ## bombard: a mortar shell that lands on the densest cluster after a tell.
    func _fire_mortar(dir: Vector2, col: Color) -> void:
        var spot := EvoPrims.densest_cluster(world(), player.global_position, float(p["range"]), 70.0, [player.global_position])
        var delay := float(evo_param("bombard", "delay", 0.7))
        var blast := _blast_radius()
        var amount := dmg() * float(evo_param("bombard", "mult", 1.6))
        world().fx.ring(spot, blast * 0.15, blast, delay, Color(col.r, col.g, col.b, 0.85), 3.0)
        world().fx.wedge(player.global_position, dir.angle(), deg_to_rad(28.0), float(p["range"]), delay, Color(col.r, col.g, col.b, 0.35))
        after(delay, func() -> void: _mortar_hit(spot, blast, amount))

    func _blast_radius() -> float:
        return float(evo_param("bombard", "blast", 64.0)) * float(evo_param("bombard", "radius_mult", 1.4)) * player.stat("area")

    func _mortar_hit(pos: Vector2, blast: float, amount: float) -> void:
        world().fx.ring(pos, 8.0, blast, 0.3, Color(1.0, 0.55, 0.2), 4.0)
        world().fx.explosion(pos, blast)
        world().fx.hit_sparks(pos, Vector2.UP, Color(1.0, 0.6, 0.25), 12)
        Game.shake(3.0)
        for e in world().enemies.query_circle(pos, blast):
            world().enemies.damage(e, amount, (e.pos - pos).normalized(), 120.0, Color(1.0, 0.55, 0.2), "bombard")

    ## kickback: a short invulnerable backstep plus a close muzzle cone.
    func _recoil(dir: Vector2) -> void:
        if not has_evo("kickback"):
            player.impulse(-dir * 130.0)
            return
        var back := float(evo_param("kickback", "backstep", 60.0))
        var inv := float(evo_param("kickback", "time", 0.15))
        player.blink_to(player.global_position - dir * back, inv)
        _muzzle_cone(dir)

    func _muzzle_cone(dir: Vector2) -> void:
        var half := deg_to_rad(float(evo_param("kickback", "cone_deg", 50.0)) * 0.5)
        var rng := float(evo_param("kickback", "cone_range", 90.0))
        var amount := dmg() * float(evo_param("kickback", "cone_mult", 0.6))
        var origin := player.global_position
        var col := Color(1.0, 0.6, 0.25)
        for e in world().enemies.query_arc(origin, dir, rng, half):
            world().enemies.damage(e, amount, (e.pos - origin).normalized(), 60.0, col, "kickback")
        world().fx.wedge(origin, dir.angle(), half * 2.0, rng, 0.18, Color(1.0, 0.6, 0.25, 0.8))

    ## rebound: the ball swings back; catch it to cut the reload.
    func _catch_ball(_pr) -> void:
        reload_t = maxf(0.0, reload_t - float(evo_param("rebound", "reload_refund", 1.0)))
        world().fx.ring(player.global_position, 6.0, 30.0, 0.25, Color(1.0, 0.85, 0.4), 2.5)
        Audio.sfx("coin_pickup", -7.0, 0.8, 0.0)

    ## phantom_broadside: a ghost galleon rakes a wide lane on a timer.
    func _update_phantom(delta: float) -> void:
        if phantom_tell > 0.0:
            phantom_tell -= delta
            if phantom_tell <= 0.0:
                _phantom_fire()
            return
        phantom_t -= delta
        if phantom_t <= 0.0:
            phantom_t = float(evo_param("phantom_broadside", "every", 18.0))
            phantom_tell = float(evo_param("phantom_broadside", "tell", 1.0))
            phantom_dir = player.aim_dir()
            var half := deg_to_rad(float(evo_param("phantom_broadside", "lane_width", 140.0)) * 0.5)
            var length := float(evo_param("phantom_broadside", "length", 700.0))
            world().fx.wedge(player.global_position, phantom_dir.angle(), half * 2.0, length, phantom_tell, Color(0.8, 0.9, 1.0, 0.45))
            Audio.sfx("screech", -8.0, 0.7, 0.0)

    func _phantom_fire() -> void:
        var length := float(evo_param("phantom_broadside", "length", 700.0))
        var width := float(evo_param("phantom_broadside", "lane_width", 140.0))
        var amount := dmg() * float(evo_param("phantom_broadside", "mult", 1.5))
        var origin := player.global_position
        var to := origin + phantom_dir * length
        EvoPrims.gated_segment_hit(world(), origin, to, width * 0.5, amount, phantom_gate, world().run_time, 0.5, phantom_dir, 60.0, "phantom_broadside")
        world().fx.beam_between(origin, to, width * 0.4, 0.35, Color(0.85, 0.92, 1.0, 0.9))
        Audio.sfx("screech", -3.0)
        Game.shake(3.0)

    ## primed_powder: a hit primes the enemy; the fuse blast never re-primes.
    func _prime_enemy(e) -> void:
        if e == null or not e.alive:
            return
        var uid: int = e.uid
        if primed.has(uid):
            return
        var fuse := float(evo_param("primed_powder", "fuse", 2.0))
        primed[uid] = {"pos": e.pos, "t": fuse, "gen": 0}
        world().fx.ring(e.pos, 4.0, 22.0, 0.25, Color(1.0, 0.8, 0.35, 0.9), 2.0)
        after(fuse, func() -> void: _explode_primed(uid))

    func _explode_primed(uid: int) -> void:
        if not primed.has(uid):
            return
        var rec: Dictionary = primed[uid]
        primed.erase(uid)
        var pos: Vector2 = rec["pos"]
        var gen: int = int(rec["gen"])
        var radius := float(evo_param("primed_powder", "radius", 50.0))
        var amount := dmg() * float(evo_param("primed_powder", "mult", 0.6))
        var col := Color(1.0, 0.7, 0.3)
        world().fx.ring(pos, 6.0, radius, 0.28, col, 3.0)
        world().fx.explosion(pos, radius)
        world().fx.hit_sparks(pos, Vector2.UP, col, 10)
        Game.shake(2.2)
        var max_gen := int(evo_param("primed_powder", "generations", 1))
        for e in world().enemies.query_circle(pos, radius):
            world().enemies.damage(e, amount, (e.pos - pos).normalized(), 90.0, col, "primed_powder")
            if gen + 1 < max_gen and not primed.has(e.uid):
                primed[e.uid] = {"pos": e.pos, "t": float(evo_param("primed_powder", "fuse", 2.0)), "gen": gen + 1}

    func _update_primed(delta: float) -> void:
        for k in primed.keys():
            var rec: Dictionary = primed[k]
            rec["t"] = float(rec["t"]) - delta
            if float(rec["t"]) <= -1.0:
                primed.erase(k)

    func draw_overlay(c: Node2D) -> void:
        if charging > 0.0:
            var k := 1.0 - charging / 0.32
            var dir := player.aim_dir()
            c.draw_circle(Vector2(0, -14) + dir * 14.0, 3.0 + 8.0 * k, Color(1.0, 0.6, 0.2, 0.35 + 0.5 * k))
        elif reload_t > 0.0:
            var k2 := clampf(1.0 - reload_t / maxf(reload_total, 0.01), 0.0, 1.0)
            c.draw_arc(Vector2(0, -16), 19.0, -PI * 0.5, -PI * 0.5 + TAU * k2, 28, Color(1.0, 0.55, 0.25, 0.95), 2.5)

    func hud_line() -> String:
        return "FIRING" if charging > 0.0 else ("READY" if reload_t <= 0.0 else "RELOAD")


# =============================================================================================== Ninja / Paladin / Minotaur
class MeleeSwipe extends Ability:
    var flip := 1.0
    var charge_t := 5.0
    # Ninja evolutions (katana)
    var mom_idle := 0.0            # momentum_edge: seconds since last moving
    var combo := 0                 # unbroken_combo: connected swings since the last finisher
    var weave_hit: Dictionary = {} # weaving_blades: uid -> cooldown seconds
    var cut_t := 0.0               # thousand_cuts: flurry seconds remaining
    var cut_tick := 0.0
    var cut_target = null          # thousand_cuts: locked enemy
    var reprisal_t := 0.0          # reprisal: cooldown
    var ambush_t := 0.0            # vanish ambush window (set by Flash Bombs)
    var ambush_mult := 2.5         # vanish ambush damage multiplier
    # Paladin evolutions (greatsword)
    var gs_advance := 0.0          # crusaders_march: Advance stacks
    var gs_mirror_waves: Array = [] # mirror_wave: tracked wave paths
    var gs_dawn_life := 0.0        # dawnbreaker: active beam time
    var gs_dawn_angle := 0.0
    var gs_dawn_center := Vector2.ZERO
    var gs_dawn_gate: Dictionary = {}
    var gs_road: Array = []        # pilgrims_road: live radiant tiles
    var gs_road_last := Vector2.INF
    var gs_road_tick := 0.0
    var gs_fervor := 0.0           # fervor: stack count
    var gs_fervor_t := 0.0         # fervor: time until decay begins
    var gs_retribution := 0.0      # retribution: stored charge
    var gs_leap_t := -1.0          # holy_leap: cooldown
    var gs_still := 0.0            # bulwark_stance: still time
    var gs_guard_dir := Vector2.ZERO
    var gs_guard_on := false
    # Minotaur evolutions (horns)
    var horn_last_hit = null
    var horn_flings: Array = []     # fling: {e, from, dir, t, life, hit}
    var horn_whirl_t := 0.0         # labrys_whirl: active seconds
    var horn_whirl_tick := 0.0
    var horn_walls: Array = []      # labyrinth_walls: {pos, t}
    var horn_wall_cd := 0.0
    var horn_run := 0.0             # ramming_speed: straight-run seconds
    var horn_run_dir := Vector2.ZERO
    var horn_run_cd := 0.0
    var horn_carried = null         # skewer: enemy pinned to the charge
    var horn_charge_active := false

    func update(delta: float) -> void:
        t -= delta
        if reprisal_t > 0.0:
            reprisal_t -= delta
        if ambush_t > 0.0:
            ambush_t -= delta
        if has_evo("momentum_edge"):
            mom_idle = 0.0 if player.is_moving() else mom_idle + delta
        if has_evo("weaving_blades"):
            _weaving(delta)
        if cut_t > 0.0:
            _cut_tick(delta)
        if _greatsword_update(delta):
            return
        if _horns_update(delta):
            return
        if flags.get("charge", false) and not has_evo("ramming_speed"):
            charge_t -= delta
            if charge_t <= 0.0 and player.dash_t <= 0.0:
                _try_charge()
        if t > 0.0:
            return
        var r := float(p["radius"]) * player.stat("area")
        if has_evo("momentum_edge"):
            var fade := float(evo_param("momentum_edge", "fade", 0.6))
            var down: float = 0.0 if mom_idle <= fade else 4.0
            var mom := meter("katana_mom", delta, player.is_moving(), float(evo_param("momentum_edge", "build_per_sec", 2.5)), down, float(evo_param("momentum_edge", "max_stacks", 5.0)))
            r *= 1.0 + float(evo_param("momentum_edge", "radius_per_stack", 0.06)) * mom
        var dir := Vector2.ZERO
        var has_dir := false
        if has_evo("wayfinder") and player.is_moving():
            dir = player.last_dir
            has_dir = true
        else:
            var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, r * 1.3, {})
            if tgt != null:
                dir = (tgt.pos - player.global_position).normalized()
                has_dir = true
        if not has_dir:
            t = 0.04
            return
        var fv := _fervor_bonus()
        t = float(p["cooldown"]) * cd() / maxf(0.25, 1.0 + fv)
        if has_evo("labrys_whirl") and nth("horns_labrys", int(evo_param("labrys_whirl", "every", 6))):
            _begin_horn_whirl()
            return
        if has_evo("dawnbreaker") and nth("greatsword_dawn", int(evo_param("dawnbreaker", "every", 5))):
            var dtell := float(evo_param("dawnbreaker", "tell", 0.4))
            var dcenter := player.global_position
            if dtell > 0.0:
                world().fx.ring(dcenter, 12.0, float(p["radius"]) * player.stat("area"), dtell, def.color, 3.0)
                after(dtell, func() -> void: _begin_dawn(dcenter))
            else:
                _begin_dawn(dcenter)
            return
        if has_evo("moonfall_whirl") and nth("katana_whirl", int(evo_param("moonfall_whirl", "every", 5))):
            var tell := float(evo_param("moonfall_whirl", "tell", 0.4))
            if tell > 0.0:
                var tdir := dir
                var tr := r
                world().fx.ring(player.global_position, tr * 0.3, tr, tell, def.color, 2.0)
                after(tell, func() -> void: _whirl(tdir, tr))
            else:
                _whirl(dir, r)
            return
        if has_evo("thousand_cuts") and nth("katana_cuts", int(evo_param("thousand_cuts", "every", 8))) and _start_cuts():
            return
        _swipe(dir, r)

    func _swipe(dir: Vector2, r: float) -> void:
        flip = -flip
        var origin := player.global_position + Vector2(0, -10)
        var amount := dmg()
        var knock := float(p["knockback"])
        var atk_ctx := {"dir": dir, "radius": r, "origin": origin, "mult": 1.0, "cancel": false}
        hook("on_attack", atk_ctx)
        if bool(atk_ctx.get("cancel", false)):
            return
        dir = atk_ctx.get("dir", dir)
        r = float(atk_ctx.get("radius", r))
        origin = atk_ctx.get("origin", origin)
        amount = dmg() * float(atk_ctx.get("mult", 1.0)) * (1.0 + _fervor_bonus())
        if ambush_t > 0.0:
            amount *= ambush_mult
            knock *= 1.5
            ambush_t = 0.0
        var finisher_at := int(evo_param("unbroken_combo", "finisher_at", 6))
        var finisher := has_evo("unbroken_combo") and combo >= finisher_at - 1
        if finisher:
            amount *= float(evo_param("unbroken_combo", "finisher_mult", 2.2))
            knock *= 1.8
            world().fx.ring(origin, r * 0.4, r, 0.22, def.color, 3.0)
        var hit_n: int = _slash_at(origin, dir, r, amount, knock)
        if has_evo("fling") and hit_n > 0 and horn_last_hit != null:
            _horn_fling(horn_last_hit, dir)
        if has_evo("hook_swing") and hit_n > 0:
            _horn_hook(origin, dir, r)
        if has_evo("retribution") and gs_retribution > 0.05:
            _retribution_nova(origin)
        Audio.sfx(def.audio_event, -5.0)
        var heavy := float(p["damage"]) >= 28.0
        if hit_n > 0:
            Game.shake(2.5 if heavy else 1.2)
            if heavy:
                var now: float = Time.get_ticks_msec() / 1000.0
                if not flags.has("last_heavy") or now - float(flags.get("last_heavy", 0.0)) > 0.60:
                    flags["last_heavy"] = now
                    Game.hit_stop(0.035, 0.05)
        player.impulse(dir * (60.0 if heavy else 30.0))
        if flags.get("wave", false):
            _fire_wave(origin, dir)
            var extra := int(gs_advance)
            for i in extra:
                var off := deg_to_rad(12.0) * float(i + 1) * (-1.0 if i % 2 == 0 else 1.0)
                _fire_wave(origin, dir.rotated(off))
        if has_evo("unbroken_combo") and hit_n > 0:
            combo += 1
            if combo >= finisher_at:
                combo = 0
        if has_evo("afterimage"):
            var at := origin
            var adir := dir
            var ar := r
            var aknock := knock
            after(float(evo_param("afterimage", "delay", 0.6)), func() -> void: _slash_at(at, adir, ar, dmg() * float(evo_param("afterimage", "mult", 0.7)), aknock * 0.7))

    ## Shared arc slash: damage + fx only (no audio/impulse), so evolutions can
    ## replay it (afterimage) without repeating the whole swing.
    func _slash_at(origin: Vector2, dir: Vector2, r: float, amount: float, knock: float) -> int:
        var arc := deg_to_rad(float(p["arc_deg"]))
        var d := dir
        if p.get("alternate", false):
            d = dir.rotated(flip * 0.35)
        var hits: Array[EnemyManager.E] = world().enemies.query_arc(origin, d, r, arc)
        horn_last_hit = hits.back() if not hits.is_empty() else null
        var col: Color = def.color
        for e in hits:
            world().enemies.damage(e, amount, e.pos - origin, knock, col)
        world().fx.slash_arc(origin, d.angle(), r, arc, col, flip, 0.18 if def.id == "katana" else 0.24, FxManager.PRIO_NORMAL, AbilityArt.weapon_arc_skin(def))
        world().fx.attack_flourish(origin, d)
        for i in 6:
            world().fx.emit(origin + d * r * 0.8, Vector2.from_angle(d.angle() + flip * randf_range(0.2, 1.4)) * randf_range(60.0, 140.0), 0.15, 2.0, col, 2, 5.0)
        _fervor_add(hits.size())
        return hits.size()

    ## moonfall_whirl (Lv16): full spinning slash every 5th swing.
    func _whirl(dir: Vector2, r: float) -> void:
        flip = -flip
        var origin := player.global_position + Vector2(0, -10)
        var amount := dmg() * float(evo_param("moonfall_whirl", "mult", 1.2))
        var col: Color = def.color
        for e in world().enemies.query_circle(origin, r):
            world().enemies.damage(e, amount, e.pos - origin, float(evo_param("moonfall_whirl", "knockback", 160.0)), col)
        world().fx.slash_arc(origin, dir.angle(), r, TAU, col, flip, 0.24, FxManager.PRIO_NORMAL, AbilityArt.weapon_arc_skin(def))
        world().fx.ring(origin, r * 0.3, r, 0.3, col, 3.0)
        Audio.sfx(def.audio_event, -4.0)
        player.invuln = maxf(player.invuln, float(evo_param("moonfall_whirl", "invuln", 0.25)))
        player.impulse(dir * 40.0)
        Game.shake(2.4)

    ## weaving_blades (Lv8): free half-damage slash when brushing past enemies at speed.
    func _weaving(delta: float) -> void:
        for k in weave_hit.keys():
            weave_hit[k] = float(weave_hit[k]) - delta
            if weave_hit[k] <= 0.0:
                weave_hit.erase(k)
        if player.vel.length() < float(evo_param("weaving_blades", "min_speed", 60.0)):
            return
        var origin := player.global_position + Vector2(0, -10)
        for e in world().enemies.query_circle(origin, float(evo_param("weaving_blades", "pass_radius", 30.0))):
            if weave_hit.has(e.uid):
                continue
            weave_hit[e.uid] = float(evo_param("weaving_blades", "per_enemy_icd", 1.2))
            world().enemies.damage(e, dmg() * float(evo_param("weaving_blades", "mult", 0.6)), e.pos - origin, 30.0, def.color, "katana_weave")
            world().fx.emit(e.pos + Vector2(0, -12), Vector2.ZERO, 0.2, 8.0, def.color, 1, 0.0)

    ## thousand_cuts (Lv16): every 8th swing locks a 1s flurry onto the toughest
    ## nearby enemy (elites weighted first). Returns false if nothing is in range.
    func _start_cuts() -> bool:
        var origin := player.global_position + Vector2(0, -10)
        var reach := float(p["radius"]) * player.stat("area") * 3.0
        var best = null
        var best_score := -1.0
        for e in world().enemies.query_circle(origin, reach):
            var score: float = e.hp + (100000.0 if e.is_elite else 0.0)
            if score > best_score:
                best_score = score
                best = e
        if best == null:
            return false
        cut_target = best
        cut_t = float(evo_param("thousand_cuts", "duration", 1.0))
        cut_tick = 0.0
        Audio.sfx(def.audio_event, -5.0)
        world().fx.ring(best.pos, 6.0, 40.0, 0.25, def.color, 3.0)
        return true

    func _cut_tick(delta: float) -> void:
        cut_t -= delta
        player.add_buff("thousand_cuts", 0.15, {}, {"move_speed": float(evo_param("thousand_cuts", "move_mult", 0.4))})
        var tgt = cut_target
        if tgt == null or not tgt.alive:
            cut_t = 0.0
            cut_target = null
            return
        cut_tick -= delta
        if cut_tick <= 0.0:
            cut_tick = float(evo_param("thousand_cuts", "duration", 1.0)) / maxf(float(evo_param("thousand_cuts", "cuts", 10.0)), 1.0)
            var origin := player.global_position + Vector2(0, -10)
            world().enemies.damage(tgt, dmg() * float(evo_param("thousand_cuts", "cut_mult", 0.5)), tgt.pos - origin, 8.0, def.color, "thousand_cuts")
            world().fx.emit(tgt.pos + Vector2(0, -12), Vector2.ZERO, 0.12, 7.0, def.color, 1, 0.0)
        if cut_t <= 0.0:
            cut_target = null

    # ------------------------------------------------------------------ greatsword
    func _greatsword_update(delta: float) -> bool:
        if has_evo("crusaders_march") and player.is_walking():
            gs_advance = minf(float(evo_param("crusaders_march", "max_stacks", 3.0)), gs_advance + float(evo_param("crusaders_march", "build_per_sec", 0.7)) * delta)
        if has_evo("fervor"):
            if gs_fervor_t > 0.0:
                gs_fervor_t -= delta
            elif gs_fervor > 0.0:
                var rate := float(evo_param("fervor", "max_stacks", 10.0)) / maxf(float(evo_param("fervor", "decay", 3.0)), 0.1)
                gs_fervor = maxf(0.0, gs_fervor - rate * delta)
        for i in range(gs_mirror_waves.size() - 1, -1, -1):
            var w: Dictionary = gs_mirror_waves[i]
            w["t"] = float(w["t"]) - delta
            w["pos"] = Vector2(w["pos"]) + Vector2(w["dir"]) * 380.0 * delta
            if float(w["t"]) <= 0.0:
                gs_mirror_waves.remove_at(i)
                continue
            var n: int = world().projectiles.intercept(w["pos"], float(w["r"]), "reflect")
            if n > 0:
                world().fx.ring(w["pos"], 5.0, 28.0, 0.2, Color(1.0, 0.9, 0.55), 2.0)
                Game.shake(1.0)
        if gs_dawn_life > 0.0:
            gs_dawn_life -= delta
            gs_dawn_angle += float(evo_param("dawnbreaker", "turn_rate", 0.9)) * delta
            var beams := int(evo_param("dawnbreaker", "beams", 8))
            var blen := float(p["radius"]) * player.stat("area") * 4.0
            var bdmg := dmg(float(evo_param("dawnbreaker", "mult", 0.6)))
            for i in beams:
                var a := gs_dawn_angle + TAU * float(i) / float(beams)
                var bdir := Vector2.from_angle(a)
                var bend := gs_dawn_center + bdir * blen
                world().fx.beam_between(gs_dawn_center, bend, 7.0, 0.08, def.color)
                EvoPrims.gated_segment_hit(world(), gs_dawn_center, bend, 14.0, bdmg, gs_dawn_gate, world().run_time, 0.35, bdir, 80.0, "dawnbreaker")
        if has_evo("pilgrims_road"):
            _pilgrims_road(delta)
        if has_evo("holy_leap"):
            if gs_leap_t < 0.0:
                gs_leap_t = float(evo_param("holy_leap", "cooldown", 7.0))
            gs_leap_t -= delta
            if gs_leap_t <= 0.0:
                var tgt = _toughest(player.global_position, float(evo_param("holy_leap", "range", 220.0)))
                if tgt == null:
                    gs_leap_t = 0.5
                else:
                    gs_leap_t = float(evo_param("holy_leap", "cooldown", 7.0)) * cd()
                    var ldir: Vector2 = (tgt.pos - player.global_position).normalized()
                    var land: Vector2 = tgt.pos - ldir * 24.0
                    player.blink_to(land, 0.14)
                    var slam_r := float(evo_param("holy_leap", "radius", 70.0)) * player.stat("area")
                    var stun_s := float(evo_param("holy_leap", "stun", 0.8))
                    for e in world().enemies.query_circle(land, slam_r):
                        world().enemies.damage(e, dmg(), e.pos - land, 160.0, def.color, "holy_leap")
                        world().enemies.stun(e, stun_s)
                    world().fx.ring(land, 10.0, slam_r, 0.3, def.color, 4.0)
                    world().fx.star(land, slam_r * 0.5, Color(1.0, 0.95, 0.7), 0.3)
                    Audio.sfx(def.audio_event, -3.0)
                    Game.shake(3.5)
                    return true
        if has_evo("bulwark_stance"):
            var nearest = world().enemies.nearest(player.global_position, 190.0, {})
            if nearest != null and not player.is_walking():
                gs_still += delta
                gs_guard_dir = (nearest.pos - player.global_position).normalized()
                gs_guard_on = gs_still >= float(evo_param("bulwark_stance", "still_time", 1.0))
            else:
                gs_still = 0.0
                gs_guard_on = false
            if gs_guard_on:
                var guard_arc := deg_to_rad(float(evo_param("bulwark_stance", "arc_deg", 120.0)))
                var gn: int = world().projectiles.intercept(player.global_position, 38.0, "destroy", gs_guard_dir, guard_arc)
                if gn > 0:
                    world().fx.ring(player.global_position, 8.0, 38.0, 0.16, Color(1.0, 0.92, 0.55), 2.0)
        return false

    func _fervor_bonus() -> float:
        if not has_evo("fervor"):
            return 0.0
        var cap := float(evo_param("fervor", "bonus_cap", 0.35))
        var max_s := maxf(float(evo_param("fervor", "max_stacks", 10.0)), 1.0)
        return cap * clampf(gs_fervor / max_s, 0.0, 1.0)

    func _fervor_add(n: int) -> void:
        if n <= 0 or not has_evo("fervor"):
            return
        gs_fervor = minf(float(evo_param("fervor", "max_stacks", 10.0)), gs_fervor + float(n))
        gs_fervor_t = float(evo_param("fervor", "decay", 3.0))

    func _fire_wave(origin: Vector2, dir: Vector2) -> void:
        var opts := {"skin": AbilityArt.weapon_proj_skin(def), "w": 0.75, "knock": 60.0}
        if has_evo("fervor"):
            opts["hit_cb"] = func(_e) -> void: _fervor_add(1)
        world().projectiles.fire(ProjectileManager.Kind.HOLY, origin, dir, 380.0, dmg(float(p["wave_damage"])), 24.0, 999, 0.75, Color(1.0, 0.93, 0.6), opts)
        if has_evo("mirror_wave"):
            gs_mirror_waves.append({"pos": origin, "dir": dir.normalized(), "t": 0.75, "r": float(evo_param("mirror_wave", "reflect_radius", 30.0))})

    func _begin_dawn(center: Vector2) -> void:
        gs_dawn_center = center
        gs_dawn_angle = 0.0
        gs_dawn_life = float(evo_param("dawnbreaker", "life", 1.5))
        gs_dawn_gate.clear()
        world().fx.ring(center, 12.0, float(p["radius"]) * player.stat("area"), 0.3, def.color, 4.0)
        Audio.sfx(def.audio_event, -3.0)
        Game.shake(3.0)

    func _pilgrims_road(delta: float) -> void:
        var ppos := player.global_position
        if player.is_walking():
            var spacing := float(evo_param("pilgrims_road", "spacing", 28.0))
            if gs_road_last == Vector2.INF or gs_road_last.distance_to(ppos) >= spacing:
                gs_road_last = ppos
                var rr := maxf(16.0, float(p["radius"]) * player.stat("area") * 0.45)
                var life := float(evo_param("pilgrims_road", "life", 3.0))
                var dec := {"kind": "radiant_road", "pos": ppos, "r": rr, "t": 0.0, "life": life, "dead": false}
                world().add_decal(dec)
                gs_road.append({"pos": ppos, "r": rr, "t": 0.0, "life": life, "decal": dec})
        var on_road := false
        for i in range(gs_road.size() - 1, -1, -1):
            var tile: Dictionary = gs_road[i]
            tile["t"] = float(tile["t"]) + delta
            var dec2: Dictionary = tile["decal"]
            dec2["t"] = tile["t"]
            if float(tile["t"]) >= float(tile["life"]):
                dec2["dead"] = true
                gs_road.remove_at(i)
            elif ppos.distance_to(tile["pos"]) <= float(tile["r"]) + 8.0:
                on_road = true
        if on_road:
            player.add_buff("pilgrims_road", 0.12, {}, {"move_speed": 1.0 + float(evo_param("pilgrims_road", "speed_bonus", 0.15))})
        gs_road_tick -= delta
        if gs_road_tick <= 0.0:
            gs_road_tick = 0.25
            var burn_dps := dmg(float(evo_param("pilgrims_road", "dps_mult", 0.3)))
            for tile2 in gs_road:
                for e in world().enemies.query_ground_circle(tile2["pos"], float(tile2["r"])):
                    world().enemies.burn(e, burn_dps, 0.45)

    func _retribution_nova(origin: Vector2) -> void:
        var charge := clampf(gs_retribution, 0.0, float(evo_param("retribution", "charge_cap", 1.0)))
        gs_retribution = 0.0
        if charge <= 0.05:
            return
        var nr := float(evo_param("retribution", "radius", 90.0)) * player.stat("area")
        var mult := 1.0 + charge * (float(evo_param("retribution", "mult_cap", 2.0)) - 1.0)
        for e in world().enemies.query_circle(origin, nr):
            world().enemies.damage(e, dmg() * mult, e.pos - origin, float(evo_param("retribution", "knockback", 200.0)), def.color, "retribution")
        world().fx.ring(origin, 12.0, nr, 0.3, Color(1.0, 0.9, 0.55), 4.0)
        Game.shake(2.5)

    func _toughest(origin: Vector2, max_r: float):
        var best = null
        var best_score := -1.0
        for e in world().enemies.query_ground_circle(origin, max_r):
            var score: float = e.hp + (100000.0 if e.is_elite else 0.0)
            if score > best_score:
                best_score = score
                best = e
        return best

    func incoming_damage_mult(_amount: float, source_pos: Vector2, _source: String) -> float:
        if not has_evo("bulwark_stance") or not gs_guard_on or not source_pos.is_finite():
            return 1.0
        var to := source_pos - player.global_position
        if to.length_squared() < 0.001:
            return 1.0
        var arc := deg_to_rad(float(evo_param("bulwark_stance", "arc_deg", 120.0)))
        if absf(gs_guard_dir.angle_to(to)) <= arc * 0.5:
            return 1.0 - clampf(float(evo_param("bulwark_stance", "reduce", 0.6)), 0.0, 0.95)
        return 1.0

    func draw_overlay(c: Node2D) -> void:
        if has_evo("fervor") and gs_fervor > 0.0:
            var k := _fervor_bonus() / maxf(float(evo_param("fervor", "bonus_cap", 0.35)), 0.01)
            c.draw_arc(Vector2(0, -16), 24.0, -PI * 0.5, -PI * 0.5 + TAU * k, 24, Color(1.0, 0.55, 0.25, 0.9), 2.0)
        if has_evo("bulwark_stance") and gs_guard_on:
            var arc := deg_to_rad(float(evo_param("bulwark_stance", "arc_deg", 120.0)))
            var a := gs_guard_dir.angle()
            var rr := float(p["radius"]) * player.stat("area") * 0.7
            c.draw_arc(Vector2(0, -10), rr, a - arc * 0.5, a + arc * 0.5, 20, Color(1.0, 0.9, 0.5, 0.8), 3.0)

    ## reprisal (Lv16): a cross-slash on being hurt (6s cooldown).
    func on_player_hurt(amount: float) -> void:
        if has_evo("unbroken_combo"):
            combo = 0
        if has_evo("reprisal") and reprisal_t <= 0.0:
            reprisal_t = float(evo_param("reprisal", "cooldown", 6.0))
            _reprisal()
        if has_evo("crusaders_march") and bool(evo_param("crusaders_march", "clear_on_hurt", true)):
            gs_advance = 0.0
        if has_evo("retribution"):
            gs_retribution = minf(float(evo_param("retribution", "charge_cap", 1.0)), gs_retribution + amount * float(evo_param("retribution", "charge_per_hp", 0.01)))

    func _reprisal() -> void:
        var origin := player.global_position + Vector2(0, -10)
        var r := float(p["radius"]) * player.stat("area") * 1.1
        var arc := deg_to_rad(float(p["arc_deg"]))
        var col: Color = def.color
        var base := player.last_dir.angle()
        for off in [0.0, PI * 0.5]:
            var d := Vector2.from_angle(base + off)
            for e in world().enemies.query_arc(origin, d, r, arc):
                world().enemies.damage(e, dmg() * float(evo_param("reprisal", "mult", 1.5)), e.pos - origin, float(evo_param("reprisal", "knockback", 220.0)), col, "reprisal")
            world().fx.slash_arc(origin, base + off, r, arc, col, 1.0, 0.2, FxManager.PRIO_NORMAL, AbilityArt.weapon_arc_skin(def))
        world().fx.ring(origin, r * 0.4, r, 0.25, col, 3.0)
        Audio.sfx(def.audio_event, -3.0)
        Game.shake(3.0)

    ## Vanish ambush: Flash Bombs arms the next swing for extra damage.
    func set_ambush(seconds: float, mult: float = 2.5) -> void:
        ambush_t = maxf(ambush_t, seconds)
        ambush_mult = mult

    func _try_charge() -> void:
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, 320.0)
        charge_t = float(p["charge_interval"]) * randf_range(0.7, 1.3) * cd()
        if tgt == null:
            return
        var dir: Vector2 = (tgt.pos - player.global_position).normalized()
        _start_horn_dash(dir, 230.0, float(p["charge_damage"]), 0.0)
        Audio.sfx("horn_swipe", -2.0, 0.65)
        world().fx.ring(player.global_position, 4.0, 40.0, 0.25, Color(1.0, 0.8, 0.5), 3.0)

    # ------------------------------------------------------------------ horns
    func _horns_update(delta: float) -> bool:
        if horn_run_cd > 0.0:
            horn_run_cd -= delta
        if horn_wall_cd > 0.0:
            horn_wall_cd -= delta
        if player.dash_t <= 0.0:
            horn_charge_active = false
        _horn_tick_flings(delta)
        _horn_tick_walls(delta)
        if horn_carried != null:
            if not is_instance_valid(horn_carried) or not horn_carried.alive:
                horn_carried = null
            elif player.dash_t > 0.0:
                horn_carried.pos = player.global_position + player.dash_dir * 26.0
                horn_carried.knock = Vector2.ZERO
        if has_evo("steered_rush") and horn_charge_active and player.dash_t > 0.0 and player.move_input.length() > 0.1:
            player.dash_dir = player.move_input.normalized()
        if horn_whirl_t > 0.0:
            _horn_whirl_tick(delta)
            return true
        if has_evo("labyrinth_walls") and horn_wall_cd <= 0.0:
            _raise_horn_walls()
        if has_evo("ramming_speed"):
            _horn_ramming(delta)
        return false

    func _horn_fling(e, dir: Vector2) -> void:
        if e == null or not is_instance_valid(e) or not e.alive or float(e.def.boss_time) > 0.0:
            return
        var d := dir
        if d.length_squared() < 0.01:
            d = player.last_dir
        d = d.normalized()
        horn_flings.append({"e": e, "from": e.pos, "dir": d, "t": 0.0, "life": 0.25, "hit": {}})
        e.stun = maxf(e.stun, 0.35)
        world().fx.ring(e.pos, 4.0, 30.0, 0.2, def.color, 2.0)

    func _horn_tick_flings(delta: float) -> void:
        if horn_flings.is_empty():
            return
        var dist := float(evo_param("fling", "distance", 220.0))
        var mult := float(evo_param("fling", "mult", 1.0))
        for i in range(horn_flings.size() - 1, -1, -1):
            var f: Dictionary = horn_flings[i]
            var e = f["e"]
            if not is_instance_valid(e) or not e.alive:
                horn_flings.remove_at(i)
                continue
            f["t"] = float(f["t"]) + delta
            var k := clampf(float(f["t"]) / float(f["life"]), 0.0, 1.0)
            e.pos = Vector2(f["from"]) + Vector2(f["dir"]) * dist * k
            e.knock = Vector2.ZERO
            var hit: Dictionary = f["hit"]
            for other in world().enemies.query_circle(e.pos, 22.0):
                if other == e or hit.has(other.uid):
                    continue
                hit[other.uid] = true
                world().enemies.damage(other, dmg(mult), Vector2(f["dir"]), 140.0, def.color, "fling")
            if float(f["t"]) >= float(f["life"]):
                horn_flings.remove_at(i)

    func _horn_hook(origin: Vector2, dir: Vector2, r: float) -> void:
        var arc := deg_to_rad(float(p["arc_deg"]))
        var pull := float(evo_param("hook_swing", "pull_px", 60.0)) * 8.0
        for e in world().enemies.query_arc(origin, dir, r, arc):
            if e.pos.distance_to(origin) < r * 0.55:
                continue
            world().enemies.pull(e, origin, r, pull)

    func _begin_horn_whirl() -> void:
        horn_whirl_t = float(evo_param("labrys_whirl", "duration", 1.2))
        horn_whirl_tick = 0.0
        var origin := player.global_position + Vector2(0, -10)
        world().fx.ring(origin, 6.0, float(p["radius"]) * player.stat("area"), 0.25, def.color, 3.0)
        Audio.sfx(def.audio_event, -3.0)

    func _horn_whirl_tick(delta: float) -> void:
        horn_whirl_t -= delta
        player.add_buff("labrys_whirl", 0.12, {}, {"move_speed": float(evo_param("labrys_whirl", "move_mult", 0.7))})
        horn_whirl_tick -= delta
        if horn_whirl_tick <= 0.0:
            horn_whirl_tick = float(evo_param("labrys_whirl", "tick", 0.2))
            var origin := player.global_position + Vector2(0, -10)
            var r := float(p["radius"]) * player.stat("area")
            var amount := dmg(float(evo_param("labrys_whirl", "mult", 0.5)))
            for e in world().enemies.query_circle(origin, r):
                world().enemies.damage(e, amount, e.pos - origin, 90.0, def.color, "labrys_whirl")
            world().fx.slash_arc(origin, player.last_dir.angle(), r, TAU, def.color, 1.0, 0.18, FxManager.PRIO_NORMAL, AbilityArt.weapon_arc_skin(def))
            Game.shake(1.2)
        if horn_whirl_t <= 0.0:
            horn_whirl_t = 0.0

    func _raise_horn_walls() -> void:
        horn_wall_cd = float(evo_param("labyrinth_walls", "cooldown", 8.0)) * cd()
        var origin := player.global_position + Vector2(0, -10)
        var dir: Vector2 = player.move_input.normalized() if player.move_input.length() > 0.1 else player.last_dir
        var n := maxi(2, int(evo_param("labyrinth_walls", "pillars", 5)))
        var dist := float(evo_param("labyrinth_walls", "distance", 70.0))
        var arc := deg_to_rad(float(evo_param("labyrinth_walls", "arc_deg", 140.0)))
        var base := dir.angle()
        var life := float(evo_param("labyrinth_walls", "life", 3.0))
        for i in n:
            var a := base + (float(i) / float(n - 1) - 0.5) * arc
            var pos := origin + Vector2.from_angle(a) * dist
            horn_walls.append({"pos": pos, "t": life})
        world().fx.ring(origin, 10.0, dist + 20.0, 0.3, def.color, 3.0)
        Audio.sfx(def.audio_event, -4.0)

    func _horn_tick_walls(delta: float) -> void:
        if horn_walls.is_empty():
            return
        var amount := dmg(float(evo_param("labyrinth_walls", "mult", 0.5)))
        for i in range(horn_walls.size() - 1, -1, -1):
            var w: Dictionary = horn_walls[i]
            w["t"] = float(w["t"]) - delta
            var pos: Vector2 = w["pos"]
            if float(w["t"]) <= 0.0:
                horn_walls.remove_at(i)
                continue
            world().fx.beam_between(pos + Vector2(0, -24), pos + Vector2(0, 16), 7.0, 0.08, Color(0.75, 0.7, 0.6))
            world().projectiles.intercept(pos, 18.0, "destroy")
            for e in world().enemies.query_circle(pos, 22.0):
                world().enemies.damage(e, amount, e.pos - pos, 120.0, def.color, "labyrinth_walls")

    func _horn_ramming(delta: float) -> void:
        if player.dash_t > 0.0:
            horn_run = 0.0
            horn_run_dir = Vector2.ZERO
            return
        if horn_run_cd > 0.0 or not player.is_walking():
            horn_run = 0.0
            horn_run_dir = Vector2.ZERO
            return
        var dir: Vector2 = player.move_input.normalized() if player.move_input.length() > 0.1 else player.last_dir
        if horn_run_dir.length_squared() < 0.01 or horn_run_dir.dot(dir) < 0.92:
            horn_run_dir = dir
            horn_run = 0.0
        horn_run += delta
        if horn_run >= float(evo_param("ramming_speed", "run_time", 1.0)):
            horn_run = 0.0
            horn_run_dir = Vector2.ZERO
            _start_horn_dash(dir, float(evo_param("ramming_speed", "distance", 300.0)), float(evo_param("ramming_speed", "mult", 2.0)), float(evo_param("ramming_speed", "cooldown", 4.0)))

    func _start_horn_dash(dir: Vector2, distance: float, mult: float, cooldown: float) -> void:
        if dir.length_squared() < 0.01:
            dir = player.last_dir
        if cooldown > 0.0:
            horn_run_cd = cooldown * cd()
        horn_charge_active = true
        var opts := {"damage": dmg(mult), "hit_radius": 22.0, "impale": true, "invuln": true, "color": def.color}
        if has_evo("skewer") or has_evo("breaking_charge"):
            opts["hit_cb"] = func(e) -> void: _horn_charge_hit(e)
            opts["end_cb"] = func() -> void: _horn_charge_end()
        player.start_dash(dir.normalized(), distance, 540.0, opts)

    func _horn_charge_hit(e) -> void:
        if has_evo("skewer") and not e.is_elite and float(e.def.boss_time) <= 0.0 and horn_carried == null:
            horn_carried = e
            e.stun = maxf(e.stun, 1.5)
        if has_evo("breaking_charge"):
            world().enemies.mark(e, "vulnerable", float(evo_param("breaking_charge", "duration", 5.0)), "breaking_charge", {"taken": float(evo_param("breaking_charge", "taken", 1.25))})

    func _horn_charge_end() -> void:
        horn_charge_active = false
        if not has_evo("skewer") or horn_carried == null:
            horn_carried = null
            return
        var carried = horn_carried
        horn_carried = null
        if not is_instance_valid(carried) or not carried.alive:
            return
        var origin := player.global_position + Vector2(0, -10)
        var rr := float(evo_param("skewer", "slam_radius", 60.0)) * player.stat("area")
        var amount := dmg(float(evo_param("skewer", "slam_mult", 2.0)))
        for e in world().enemies.query_circle(origin, rr):
            world().enemies.damage(e, amount, e.pos - origin, 220.0, def.color, "skewer")
        world().fx.ring(origin, 8.0, rr, 0.3, def.color, 4.0)
        Game.shake(3.0)
        Audio.sfx(def.audio_event, -3.0)

    func horn_force_charge(distance: float) -> void:
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, 360.0, {})
        if tgt == null:
            return
        var dir: Vector2 = (tgt.pos - player.global_position).normalized()
        _start_horn_dash(dir, distance, float(p["charge_damage"]), 0.0)
        Audio.sfx("horn_swipe", -2.0, 0.65)
        world().fx.ring(player.global_position, 4.0, 40.0, 0.25, Color(1.0, 0.8, 0.5), 3.0)


# =============================================================================================== Spider
class MeleeBite extends Ability:
    var hnr_stacks := 0
    var hnr_t := 0.0
    var still_t := 0.0
    var ambush_hidden := false
    var zip_cd := 0.0
    var spread_t := 0.0
    var clouds: Array = []

    func update(delta: float) -> void:
        _tick_evo(delta)
        t -= delta
        if t > 0.0:
            return
        var reach := float(p["range"]) * player.stat("area")
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, reach + 12.0)
        if tgt == null:
            t = 0.03
            return
        t = float(p["cooldown"]) * cd()
        var hit_mult := 1.0
        var ambush_proc := false
        if has_evo("ambush") and ambush_hidden:
            hit_mult *= float(evo_param("ambush", "mult", 3.0))
            ambush_proc = true
            _ambush_reveal()
        if has_evo("pounce") and nth("pounce", maxi(1, int(evo_param("pounce", "every", 4)))):
            hit_mult *= float(evo_param("pounce", "mult", 2.0))
            _pounce(tgt)
        var origin := player.global_position + Vector2(0, -10)
        var dir: Vector2 = (tgt.pos - origin).normalized()
        var hits: Array[EnemyManager.E] = world().enemies.query_arc(origin, dir, reach, deg_to_rad(80.0))
        var paralysed := 0
        for e in hits:
            if has_evo("lethal_dose") and EvoPrims.venom_stacks(e) >= int(evo_param("lethal_dose", "stacks", 5)):
                var pct := float(evo_param("lethal_dose", "pct", 0.4))
                if e.is_elite:
                    pct = float(evo_param("lethal_dose", "pct_elite", 0.15))
                if float(e.def.boss_time) > 0.0:
                    pct = float(evo_param("lethal_dose", "pct_boss", 0.04))
                EvoPrims.venom_clear(e)
                world().enemies.damage(e, maxf(1.0, e.hp * pct), dir, 40.0, Color(0.45, 1.0, 0.35), "fangs_lethal")
            world().enemies.damage(e, dmg(hit_mult), dir, 40.0, Color(0.85, 0.5, 1.0))
            if has_evo("neurotoxin"):
                var max_stacks: int = maxi(1, int(evo_param("neurotoxin", "max_stacks", 5)))
                var stacks: int = EvoPrims.venom_add(e, 1, max_stacks, float(evo_param("neurotoxin", "duration", 6.0)))
                world().fx.emit(e.pos + Vector2(0, -10), Vector2(0, -24), 0.35, 3.0, Color(0.45, 1.0, 0.35), 1, 2.0)
                if stacks >= max_stacks and not has_evo("lethal_dose"):
                    EvoPrims.venom_clear(e)
                    world().enemies.stun(e, float(evo_param("neurotoxin", "paralysis", 1.5)))
                    paralysed += 1
                    world().fx.emit(e.pos + Vector2(0, -12), Vector2.ZERO, 0.35, 10.0, Color(0.4, 1.0, 0.35), 1, 0.0)
            elif randf() < float(p["paralysis_chance"]):
                world().enemies.stun(e, float(p["paralysis_time"]))
                paralysed += 1
                world().fx.emit(e.pos + Vector2(0, -12), Vector2.ZERO, 0.35, 10.0, Color(1.0, 0.95, 0.4), 1, 0.0)
        if has_evo("hit_and_run"):
            _hnr_bite()
        if ambush_proc:
            _ambush_burst(tgt.pos)
        var ang := dir.angle()
        for s in [-1.0, 1.0]:
            var a: float = ang + s * 0.22
            world().fx.emit(origin + Vector2.from_angle(a) * reach * 0.4, Vector2.from_angle(a) * 260.0, 0.1, 2.5, Color(1, 1, 1), 2, 4.0)
            world().fx.emit(origin + Vector2.from_angle(a) * reach * 0.8, Vector2.from_angle(a) * 120.0, 0.16, 2.0, Color(0.8, 0.4, 1.0), 2, 4.0)
        Audio.sfx("fang_bite", -6.0)
        world().fx.attack_flourish(origin, dir)
        if paralysed > 0:
            Game.shake(1.5)
        player.impulse(dir * 90.0)

    func on_kill(e) -> void:
        if not has_evo("toxic_cloud") or EvoPrims.venom_stacks(e) <= 0:
            return
        var r := float(evo_param("toxic_cloud", "radius", 55.0))
        var life := float(evo_param("toxic_cloud", "life", 4.0))
        world().projectiles.spawn_trap_zone(e.pos, r, 0.0, life, {"color": Color(0.4, 0.95, 0.35), "tick_interval": 0.5, "slow_mult": 0.9, "slow_time": 0.5, "src": "toxic_cloud"})
        world().fx.ring(e.pos, 2.0, r, 0.3, Color(0.4, 1.0, 0.35), 2.0)
        clouds.append({"pos": e.pos, "r": r, "t": life, "tick": 0.0})

    func _tick_evo(delta: float) -> void:
        if hnr_t > 0.0:
            hnr_t -= delta
            if hnr_t <= 0.0:
                hnr_stacks = 0
        if has_evo("ambush"):
            if player.is_moving():
                still_t = 0.0
                if ambush_hidden:
                    _ambush_reveal()
            else:
                still_t += delta
                if still_t >= float(evo_param("ambush", "still_time", 1.0)) and not ambush_hidden:
                    ambush_hidden = true
                    player.sprite.self_modulate.a = 0.35
                    world().fx.emit(player.global_position + Vector2(0, -12), Vector2.ZERO, 0.4, 8.0, Color(0.85, 0.6, 1.0), 1, 0.0)
        elif ambush_hidden:
            _ambush_reveal()
        if has_evo("silk_zip"):
            if zip_cd > 0.0:
                zip_cd -= delta
            if zip_cd <= 0.0:
                _silk_zip()
        if has_evo("spreading_venom"):
            spread_t -= delta
            if spread_t <= 0.0:
                spread_t = maxf(0.2, float(evo_param("spreading_venom", "interval", 1.0)))
                _spread_venom()
        if not clouds.is_empty():
            _tick_clouds(delta)

    func _pounce(tgt: EnemyManager.E) -> void:
        var start := player.global_position
        var to: Vector2 = tgt.pos - start
        if to.length() < 1.0:
            return
        var dist := float(evo_param("pounce", "distance", 90.0))
        var end := start + to.normalized() * minf(dist, maxf(0.0, to.length() - 14.0))
        player.blink_to(end, float(evo_param("pounce", "invuln", 0.2)))
        world().fx.ring(end, 3.0, 16.0, 0.2, Color(0.9, 0.6, 1.0), 2.0)
        Audio.sfx("fang_bite", -10.0, 1.35)

    func _hnr_bite() -> void:
        hnr_stacks += 1
        hnr_t = float(evo_param("hit_and_run", "duration", 1.0))
        var add := minf(float(evo_param("hit_and_run", "cap", 0.5)), float(hnr_stacks) * float(evo_param("hit_and_run", "per_bite", 0.15)))
        player.add_buff("spider_hit_and_run", hnr_t, {}, {"move_speed": 1.0 + add})

    func _ambush_reveal() -> void:
        ambush_hidden = false
        still_t = 0.0
        player.sprite.self_modulate.a = 1.0

    func _ambush_burst(pos: Vector2) -> void:
        var r := float(evo_param("ambush", "burst_radius", 50.0))
        var hold := float(evo_param("ambush", "paralysis", 1.0))
        for e in world().enemies.query_circle(pos, r):
            world().enemies.stun(e, hold)
        world().fx.ring(pos, 4.0, r, 0.3, Color(0.85, 0.6, 1.0), 2.0)

    func _silk_zip() -> void:
        var reach := float(evo_param("silk_zip", "range", 300.0))
        var best: EnemyManager.E = null
        var best_d := -1.0
        for e in world().enemies.query_circle(player.global_position, reach):
            if not e.alive:
                continue
            var d: float = e.pos.distance_to(player.global_position)
            if d > best_d:
                best_d = d
                best = e
        if best == null:
            return
        zip_cd = float(evo_param("silk_zip", "cooldown", 6.0))
        var from := player.global_position + Vector2(0, -10)
        var width := float(evo_param("silk_zip", "width", 20.0))
        EvoPrims.segment_hit(world(), from, best.pos, width, dmg(float(evo_param("silk_zip", "mult", 1.0))), Vector2.ZERO, 0.0, "fangs_zip")
        world().fx.beam_between(from, best.pos, width * 0.35, 0.2, Color(0.9, 0.9, 1.0), 2.0)
        var dir: Vector2 = (best.pos - player.global_position).normalized()
        player.blink_to(best.pos - dir * 16.0, 0.0)
        Audio.sfx("fang_bite", -8.0, 1.2)

    func _spread_venom() -> void:
        var radius := float(evo_param("spreading_venom", "radius", 50.0))
        var cap := maxi(1, int(evo_param("spreading_venom", "max_infected", 6)))
        var max_stacks := maxi(1, int(evo_param("neurotoxin", "max_stacks", 5)))
        var seconds := float(evo_param("neurotoxin", "duration", 6.0))
        var given: Dictionary = {}
        var passed := 0
        for src in world().enemies.active:
            if passed >= cap:
                break
            if not src.alive or EvoPrims.venom_stacks(src) <= 0:
                continue
            for e in world().enemies.query_circle(src.pos, radius):
                if e == src or not e.alive or given.has(e.uid):
                    continue
                if EvoPrims.venom_stacks(e) >= max_stacks:
                    continue
                given[e.uid] = true
                EvoPrims.venom_add(e, 1, max_stacks, seconds)
                world().fx.emit(e.pos + Vector2(0, -10), Vector2(0, -20), 0.3, 3.0, Color(0.45, 1.0, 0.35), 1, 2.0)
                passed += 1
                if passed >= cap:
                    break

    func _tick_clouds(delta: float) -> void:
        var max_stacks := maxi(1, int(evo_param("neurotoxin", "max_stacks", 5)))
        var seconds := float(evo_param("neurotoxin", "duration", 6.0))
        for i in range(clouds.size() - 1, -1, -1):
            var c: Dictionary = clouds[i]
            c["t"] = float(c["t"]) - delta
            c["tick"] = float(c["tick"]) - delta
            if float(c["tick"]) <= 0.0:
                c["tick"] = 0.5
                for e in world().enemies.query_circle(c["pos"], float(c["r"])):
                    EvoPrims.venom_add(e, 1, max_stacks, seconds)
            if float(c["t"]) <= 0.0:
                clouds.remove_at(i)


# =============================================================================================== Wizard
class ChainLightning extends Ability:
    var orbs: Array = []
    var merlin_orbs: Array = []
    var static_charge := 0.0
    var capacitor_meter := 0
    var capacitor_tell := -1.0
    var blink_cd := 0.0
    var singularity_active := false
    var singularity_t := 0.0
    var singularity_pos := Vector2.ZERO
    var singularity_orbs: Array = []
    var faraday_active := false
    var faraday_t := 0.0
    var faraday_orbs: Array = []
    var rolling_list: Array = []

    func update(delta: float) -> void:
        if blink_cd > 0.0:
            blink_cd -= delta
        if capacitor_tell > 0.0:
            capacitor_tell -= delta
            if capacitor_tell <= 0.0:
                _capacitor_fire()
        if singularity_active:
            singularity_t -= delta
            _update_singularity(delta)
            if singularity_t <= 0.0:
                _singularity_detonate()
        if faraday_active:
            faraday_t -= delta
            if faraday_t <= 0.0:
                faraday_active = false
                faraday_orbs.clear()
        if has_evo("static_charge"):
            static_charge = minf(float(evo_param("static_charge", "max_bonus_chains", 4.0)), static_charge + float(evo_param("static_charge", "build_per_sec", 1.0)) * delta)
        _update_orbs(delta)
        _update_merlin_orbs(delta)
        _update_rolling(delta)
        t -= delta
        if t > 0.0:
            return
        var tgt: EnemyManager.E = player.target()
        if tgt == null or tgt.pos.distance_to(player.global_position) > float(p["range"]):
            t = 0.05
            return
        t = float(p["cooldown"]) * cd()
        player.passive.hook("on_player_cast", {"ability": "merlins_book", "origin": player.global_position, "target": tgt, "pos": tgt.pos})
        var used: Dictionary = {}
        var bolts: int = player.scaled_count(1)
        if has_evo("blink_strike") and blink_cd <= 0.0:
            _blink_strike(tgt)
            if has_evo("static_charge"):
                static_charge = maxf(0.0, static_charge - 1.0)
        if has_evo("capacitor") and capacitor_meter >= int(evo_param("capacitor", "meter", 10)):
            capacitor_meter = 0
            capacitor_tell = float(evo_param("capacitor", "tell", 0.4))
            return
        if has_evo("lightning_lance"):
            _lance(tgt)
        else:
            for b in bolts:
                var first: EnemyManager.E = tgt if b == 0 else world().enemies.nearest(player.global_position, float(p["range"]), used)
                if first == null:
                    break
                used[first.uid] = true
                _zap(first, b)
        Audio.sfx("lightning_bolt", -5.0)
        if has_evo("static_charge"):
            static_charge = maxf(0.0, static_charge - 1.0)
        if has_evo("capacitor"):
            capacitor_meter += 1

    func _zap(first: EnemyManager.E, idx: int) -> void:
        var col := Color(0.55, 0.85, 1.0)
        var hit: Dictionary = {}
        hit[first.uid] = true
        var from := player.fire_origin(idx, (first.pos - player.global_position).normalized()) + Vector2(0, -6)
        var cur: EnemyManager.E = first
        var chains := int(p["chains"]) + 1
        if has_evo("static_charge"):
            chains += int(minf(static_charge, float(evo_param("static_charge", "max_bonus_chains", 4.0))))
        for i in chains:
            var dmg_mult := 1.0 if i == 0 else 0.8
            if has_evo("static_charge"):
                dmg_mult *= 1.0 + float(evo_param("static_charge", "bleed_per_sec", 0.5)) * 0.1
            world().enemies.damage(cur, dmg() * dmg_mult, Vector2.ZERO, 0.0, col)
            if has_evo("static_charge"):
                world().enemies.damage(cur, dmg() * float(evo_param("static_charge", "bleed_per_sec", 0.5)) * 0.2, Vector2.ZERO, 0.0, col)
            world().fx.bolt(WeaponBehaviors.jagged(from, cur.pos + Vector2(0, -8)), col, 0.2)
            world().fx.attack_flourish(player.global_position, cur.pos - player.global_position)
            world().fx.emit(cur.pos + Vector2(0, -8), Vector2.ZERO, 0.1, 9.0, Color(0.85, 0.95, 1.0), 1, 0.0)
            from = cur.pos + Vector2(0, -8)
            var nxt: EnemyManager.E = world().enemies.nearest(cur.pos, float(p["chain_range"]), hit)
            if nxt == null:
                break
            hit[nxt.uid] = true
            cur = nxt
        world().fx.strike(first.pos)
        if flags.get("orb", false):
            _place_orb(first.pos)
        if has_evo("orbit_guard") and merlin_orbs.size() < int(evo_param("orbit_guard", "orbs", 3)):
            _spawn_orbit_orb(player.global_position)
        if has_evo("rolling_thunder"):
            _spawn_rolling((first.pos - player.global_position).normalized())
        _check_singularity_orbs()

    func _place_orb(pos: Vector2) -> void:
        if orbs.size() >= 3:
            orbs.pop_front()
        orbs.append({"pos": pos, "t": float(p["orb_time"]), "tick": 0.2})
        world().fx.ring(pos, 3.0, 22.0, 0.25, Color(0.7, 0.9, 1.0), 2.0)
        _check_singularity_orbs()

    func _check_singularity_orbs() -> void:
        if not has_evo("singularity") and not has_evo("faraday_cage"):
            return
        if singularity_active or faraday_active:
            return
        var need := 3
        if has_evo("singularity"):
            need = int(evo_param("singularity", "orbs_needed", 3))
        elif has_evo("faraday_cage"):
            need = int(evo_param("faraday_cage", "orbs_needed", 3))
        if merlin_orbs.size() + orbs.size() < need:
            return
        if has_evo("singularity"):
            singularity_active = true
            singularity_t = float(evo_param("singularity", "drift_time", 4.0))
            singularity_pos = player.global_position
            singularity_orbs.clear()
            var take: int = mini(need, merlin_orbs.size())
            for i in take:
                singularity_orbs.append(merlin_orbs.pop_front())
            while singularity_orbs.size() < need and not orbs.is_empty():
                singularity_orbs.append(orbs.pop_front())
            for i in singularity_orbs.size():
                world().add_decal({"kind": "lightning_scar", "pos": singularity_pos, "t": 0.0, "life": 0.3, "r": 18.0, "dead": false})
        elif has_evo("faraday_cage"):
            faraday_active = true
            faraday_t = 4.0
            faraday_orbs.clear()
            var take2: int = mini(need, merlin_orbs.size())
            for i in take2:
                faraday_orbs.append(merlin_orbs.pop_front())
            while faraday_orbs.size() < need and not orbs.is_empty():
                faraday_orbs.append(orbs.pop_front())

    func _update_singularity(delta: float) -> void:
        if not has_evo("singularity"):
            return
        var pull := float(evo_param("singularity", "pull_px", 60.0))
        var r := float(evo_param("singularity", "radius", 110.0))
        singularity_pos = player.global_position
        for e in world().enemies.query_circle(singularity_pos, r):
            var dir: Vector2 = (singularity_pos - e.pos).normalized()
            e.pos += dir * pull * delta
            world().enemies.stun(e, 0.12)
        world().fx.emit(singularity_pos + Vector2(0, -6), Vector2.ZERO, 0.08, 12.0, Color(0.7, 0.9, 1.0), 1, 0.0)
        world().add_decal({"kind": "lightning_scar", "pos": singularity_pos + Vector2(randf_range(-10,-2), randf_range(-6,0)), "t": 0.0, "life": 0.25, "r": 10.0, "dead": false})

    func _singularity_detonate() -> void:
        if not has_evo("singularity"):
            singularity_active = false
            return
        var r := float(evo_param("singularity", "radius", 110.0))
        var mult := float(evo_param("singularity", "detonate_mult", 3.0))
        var pos := singularity_pos
        for e in world().enemies.query_circle(pos, r):
            world().enemies.damage(e, dmg() * mult, Vector2.ZERO, 0.0, Color(0.7, 0.9, 1.0))
            world().enemies.stun(e, 0.35)
        world().fx.ring(pos, 8.0, r, 0.4, Color(0.7, 0.9, 1.0), 4.0)
        world().fx.strike(pos)
        world().add_decal({"kind": "lightning_scar", "pos": pos, "t": 0.0, "life": 1.2, "r": 26.0, "dead": false})
        singularity_active = false
        singularity_orbs.clear()

    func _blink_strike(tgt: EnemyManager.E) -> void:
        if not has_evo("blink_strike"):
            return
        var cdv := float(evo_param("blink_strike", "cooldown", 8.0))
        blink_cd = cdv
        var dist := float(evo_param("blink_strike", "distance", 200.0))
        var scar_mult := float(evo_param("blink_strike", "scar_mult", 0.6))
        var ring_r := float(evo_param("blink_strike", "ring_radius", 60.0))
        var inv := float(evo_param("blink_strike", "invuln", 0.25))
        var start := player.global_position
        var dir := (tgt.pos - start).normalized()
        var end := tgt.pos - dir * 16.0
        if end.distance_to(start) > dist:
            end = start + dir * dist
        world().add_decal({"kind": "lightning_scar", "pos": start, "t": 0.0, "life": 0.8, "r": 16.0, "dead": false})
        player.blink_to(end, inv)
        player.go_untargetable(inv)
        world().add_decal({"kind": "lightning_scar", "pos": end, "t": 0.0, "life": 0.8, "r": 16.0, "dead": false})
        for e in world().enemies.query_circle(end, ring_r):
            world().enemies.damage(e, dmg() * scar_mult, Vector2.ZERO, 0.0, Color(0.7, 0.9, 1.0))
            world().enemies.stun(e, 0.25)
        world().fx.ring(end, 6.0, ring_r, 0.25, Color(0.7, 0.9, 1.0), 3.0)

    func _lance(tgt: EnemyManager.E) -> void:
        if not has_evo("lightning_lance"):
            return
        var width := float(evo_param("lightning_lance", "width", 14.0))
        var length := float(evo_param("lightning_lance", "length", 520.0))
        var from := player.global_position + Vector2(0, -6)
        var dir := (tgt.pos - from).normalized()
        var to := from + dir * length
        var col := Color(0.7, 0.9, 1.0)
        world().fx.bolt(WeaponBehaviors.jagged(from, to, 10, 12.0), col, 0.22)
        var hits: Array = world().enemies.query_segment(from, to, width)
        hits.sort_custom(func(a: EnemyManager.E, b: EnemyManager.E) -> bool: return a.pos.distance_squared_to(from) < b.pos.distance_squared_to(from))
        var falloff := float(evo_param("lightning_lance", "falloff", 0.85))
        var k := 1.0
        for e in hits:
            world().enemies.damage(e, dmg() * 0.9 * k, Vector2.ZERO, 0.0, col)
            world().enemies.stun(e, 0.3)
            k = maxf(0.3, k * falloff)    # each enemy the beam passes takes less, down to 30%
        world().add_decal({"kind": "lightning_scar", "pos": to, "t": 0.0, "life": 0.6, "r": 18.0, "dead": false})

    func _capacitor_fire() -> void:
        if not has_evo("capacitor"):
            return
        var bolts := int(evo_param("capacitor", "bolts", 12))
        var bmult := float(evo_param("capacitor", "bolt_mult", 0.6))
        var col := Color(0.7, 0.9, 1.0)
        var used: Dictionary = {}
        var origin := player.global_position
        for i in bolts:
            var first: EnemyManager.E = world().enemies.nearest(origin, float(p["range"]), used)
            if first == null:
                break
            used[first.uid] = true
            var hit: Dictionary = {first.uid: true}
            var from := origin + Vector2(0, -6)
            var cur := first
            for j in int(p["chains"]) + 1:
                world().enemies.damage(cur, dmg() * bmult, Vector2.ZERO, 0.0, col)
                world().enemies.stun(cur, 0.2)
                world().fx.bolt(WeaponBehaviors.jagged(from, cur.pos + Vector2(0, -8)), col, 0.16)
                from = cur.pos + Vector2(0, -8)
                var nxt: EnemyManager.E = world().enemies.nearest(cur.pos, float(p["chain_range"]), hit)
                if nxt == null:
                    break
                hit[nxt.uid] = true
                cur = nxt
            world().add_decal({"kind": "lightning_scar", "pos": first.pos, "t": 0.0, "life": 0.5, "r": 14.0, "dead": false})

    func _update_orbs(delta: float) -> void:
        for i in range(orbs.size() - 1, -1, -1):
            var o: Dictionary = orbs[i]
            o["t"] = float(o["t"]) - delta
            o["tick"] = float(o["tick"]) - delta
            var pos: Vector2 = o["pos"]
            world().fx.emit(pos + Vector2(0, -6), Vector2.ZERO, 0.07, 6.0 + sin(o["t"] * 20.0), Color(0.6, 0.85, 1.0), 1, 0.0)
            if float(o["tick"]) <= 0.0:
                o["tick"] = 0.55
                var targets: Array[EnemyManager.E] = world().enemies.query_circle(pos, float(p["chain_range"]))
                var n := 0
                for e in targets:
                    if n >= int(p["orb_chains"]):
                        break
                    n += 1
                    world().enemies.damage(e, dmg(float(p["orb_damage"])), Vector2.ZERO, 0.0, Color(0.6, 0.85, 1.0))
                    world().fx.bolt(WeaponBehaviors.jagged(pos + Vector2(0, -6), e.pos + Vector2(0, -8), 4, 5.0), Color(0.6, 0.85, 1.0), 0.14)
            if float(o["t"]) <= 0.0:
                orbs.remove_at(i)

    func _spawn_orbit_orb(center: Vector2) -> void:
        if not has_evo("orbit_guard"):
            return
        merlin_orbs.append({"type": "orbit", "angle": randf() * TAU, "r": float(evo_param("orbit_guard", "orbit_radius", 60.0)), "tick": 0.0})
        world().add_decal({"kind": "lightning_scar", "pos": center, "t": 0.0, "life": 0.2, "r": 12.0, "dead": false})

    func _spawn_rolling(dir: Vector2) -> void:
        if not has_evo("rolling_thunder"):
            return
        rolling_list.append({"pos": player.global_position, "dir": dir.normalized(), "t": float(evo_param("rolling_thunder", "life", 3.0)), "tick": 0.0})

    func _update_merlin_orbs(delta: float) -> void:
        if not has_evo("orbit_guard"):
            return
        var r := float(evo_param("orbit_guard", "orbit_radius", 60.0))
        var zr := float(evo_param("orbit_guard", "zap_range", 130.0))
        var tick := float(evo_param("orbit_guard", "tick", 0.6))
        for o in merlin_orbs:
            o["angle"] = float(o["angle"]) + delta * 2.0
            o["tick"] = float(o["tick"]) - delta
            var pos := player.global_position + Vector2.from_angle(float(o["angle"])) * r
            world().fx.emit(pos + Vector2(0, -4), Vector2.ZERO, 0.06, 5.0, Color(0.7, 0.9, 1.0), 1, 0.0)
            if float(o["tick"]) <= 0.0:
                o["tick"] = tick
                var tgt: EnemyManager.E = world().enemies.nearest(pos, zr, {})
                if tgt != null:
                    world().enemies.damage(tgt, dmg() * 0.5, Vector2.ZERO, 0.0, Color(0.7, 0.9, 1.0))
                    world().fx.bolt(WeaponBehaviors.jagged(pos + Vector2(0, -4), tgt.pos + Vector2(0, -8)), Color(0.7, 0.9, 1.0), 0.14)

    func _update_rolling(delta: float) -> void:
        if not has_evo("rolling_thunder"):
            return
        var spd := float(evo_param("rolling_thunder", "speed", 120.0))
        var life := float(evo_param("rolling_thunder", "life", 3.0))
        var tick := float(evo_param("rolling_thunder", "tick", 0.4))
        for i in range(rolling_list.size() - 1, -1, -1):
            var ro: Dictionary = rolling_list[i]
            ro["t"] = float(ro["t"]) - delta
            ro["pos"] = Vector2(ro["pos"]) + Vector2(ro["dir"]) * spd * delta
            ro["tick"] = float(ro["tick"]) - delta
            var pos := Vector2(ro["pos"])
            world().add_decal({"kind": "lightning_scar", "pos": pos, "t": 0.0, "life": 0.4, "r": 14.0, "dead": false})
            world().fx.emit(pos + Vector2(0, -4), Vector2.ZERO, 0.06, 6.0, Color(0.7, 0.9, 1.0), 1, 0.0)
            if float(ro["tick"]) <= 0.0:
                ro["tick"] = tick
                for e in world().enemies.query_circle(pos, 26.0):
                    world().enemies.damage(e, dmg() * 0.4, Vector2.ZERO, 0.0, Color(0.7, 0.9, 1.0))
            if float(ro["t"]) <= 0.0:
                rolling_list.remove_at(i)


# =============================================================================================== Harpy
class Screech extends Ability:
    var queued := 0
    var gap_t := 0.0
    var volley_i := 0
    var volley_total := 0
    var pitch_stacks := 0
    var wail_t := -1.0
    var wail_charge := 0.0
    var wail_dir := Vector2.RIGHT
    var chorus_t := -1.0
    var chorus_life := 0.0
    var wingmen: Array = []
    var gale_waves: Array = []

    func update(delta: float) -> void:
        _evo_update(delta)
        if queued > 0:
            gap_t -= delta
            if gap_t <= 0.0:
                queued -= 1
                gap_t = float(p["gap"])
                _emit_wave()
            return
        t -= delta
        if t > 0.0:
            return
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, float(p["distance"]) + 40.0)
        if tgt == null:
            t = 0.05
            return
        t = float(p["cooldown"]) * cd()
        queued = maxi(1, int(round(float(p["consecutive"]))))
        volley_total = queued
        volley_i = 0
        if has_evo("perfect_pitch"):
            var per := float(evo_param("perfect_pitch", "per_volley", 0.2))
            var cap := float(evo_param("perfect_pitch", "cap", 1.0))
            if per > 0.0:
                pitch_stacks = mini(int(round(cap / per)), pitch_stacks + 1)
        gap_t = 0.0

    func on_player_hurt(_amount) -> void:
        pitch_stacks = 0

    func _evo_update(delta: float) -> void:
        if has_evo("gale_wings"):
            for i in range(gale_waves.size() - 1, -1, -1):
                var w: Dictionary = gale_waves[i]
                w["t"] = float(w["t"]) - delta
                if float(w["t"]) <= 0.0:
                    gale_waves.remove_at(i)
                    continue
                var wp: Vector2 = Vector2(w["pos"]) + Vector2(w["dir"]) * float(w["speed"]) * delta
                w["pos"] = wp
                world().projectiles.intercept(wp, float(w["r"]), "destroy")
        if has_evo("deafening_wail"):
            if wail_t < 0.0:
                wail_t = float(evo_param("deafening_wail", "cooldown", 8.0))
            if wail_charge > 0.0:
                wail_charge -= delta
                if wail_charge <= 0.0:
                    _wail_fire()
            else:
                wail_t -= delta
                if wail_t <= 0.0:
                    var rng := float(evo_param("deafening_wail", "range", 260.0)) * player.stat("area")
                    var wtgt: EnemyManager.E = world().enemies.nearest(player.global_position, rng)
                    if wtgt == null:
                        wail_t = 0.3
                    else:
                        wail_dir = (wtgt.pos - player.global_position).normalized()
                        wail_charge = maxf(0.05, float(evo_param("deafening_wail", "charge", 0.8)))
                        var cone := deg_to_rad(float(evo_param("deafening_wail", "cone_deg", 80.0)))
                        world().fx.wedge(player.global_position, wail_dir.angle(), cone, rng, wail_charge, def.color, FxManager.PRIO_IMPORTANT)
                        Audio.sfx("screech", -5.0, 0.8)
        if has_evo("flock_chorus"):
            _chorus_update(delta)

    func _wail_fire() -> void:
        wail_charge = 0.0
        wail_t = maxf(1.0, float(evo_param("deafening_wail", "cooldown", 8.0))) * cd()
        var rng := float(evo_param("deafening_wail", "range", 260.0)) * player.stat("area")
        var cone := deg_to_rad(float(evo_param("deafening_wail", "cone_deg", 80.0)))
        var stun_t := float(evo_param("deafening_wail", "stun", 0.6))
        for e in world().enemies.query_arc(player.global_position, wail_dir, rng, cone):
            world().enemies.stun(e, stun_t)
        world().projectiles.intercept(player.global_position, rng, "destroy", wail_dir, cone)
        world().fx.wedge(player.global_position, wail_dir.angle(), cone, rng, 0.3, def.color, FxManager.PRIO_IMPORTANT)
        world().fx.ring(player.global_position, 8.0, rng, 0.35, def.color, 3.0)
        Audio.sfx("screech", -3.0, 0.7)
        Game.shake(2.5)

    func _chorus_update(delta: float) -> void:
        if chorus_t < 0.0:
            chorus_t = float(evo_param("flock_chorus", "every", 12.0))
        chorus_t -= delta
        if chorus_t <= 0.0:
            chorus_t = float(evo_param("flock_chorus", "every", 12.0))
            if chorus_life <= 0.0:
                _spawn_chorus()
        if chorus_life > 0.0:
            chorus_life -= delta
            for w in wingmen:
                var sp: Sprite2D = w["sp"]
                if not is_instance_valid(sp):
                    continue
                var side := float(w["side"])
                sp.global_position = player.global_position + Vector2(side * 44.0, -10.0 + sin(world().run_time * 4.0 + side) * 3.0)
                sp.frame = player.sprite.frame
                sp.flip_h = player.sprite.flip_h
                sp.modulate.a = clampf(chorus_life * 2.0, 0.0, 0.5)
            if chorus_life <= 0.0:
                _clear_chorus()

    func _spawn_chorus() -> void:
        _clear_chorus()
        chorus_life = float(evo_param("flock_chorus", "life", 6.0))
        var n := maxi(1, int(evo_param("flock_chorus", "wingmen", 2)))
        for i in n:
            var sp := Sprite2D.new()
            sp.texture = player.sprite.texture
            sp.hframes = player.sprite.hframes
            sp.offset = player.sprite.offset
            sp.scale = player.sprite.scale
            sp.modulate = Color(0.85, 0.9, 1.0, 0.5)
            var mat := CanvasItemMaterial.new()
            mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
            sp.material = mat
            world().actors.add_child(sp)
            var side := -1.0 if i % 2 == 0 else 1.0
            if n > 2:
                side = -1.0 + 2.0 * float(i) / float(n - 1)
            wingmen.append({"sp": sp, "side": side})
        world().fx.ring(player.global_position, 6.0, 60.0, 0.35, Color(0.85, 0.9, 1.0), 2.0)
        Audio.sfx("screech", -8.0, 1.3)

    func _clear_chorus() -> void:
        for w in wingmen:
            var sp: Sprite2D = w["sp"]
            if is_instance_valid(sp):
                sp.queue_free()
        wingmen.clear()
        chorus_life = 0.0

    func _range_mult() -> float:
        for b in player.buffs:
            if String(b["id"]) == "high_altitude":
                return float(evo_param("high_altitude", "range_mult", 1.5))
        return 1.0

    func _range() -> float:
        return float(p["distance"]) * player.stat("area") * _range_mult()

    func _pitch_mult() -> float:
        if not has_evo("perfect_pitch"):
            return 1.0
        return 1.0 + float(evo_param("perfect_pitch", "per_volley", 0.2)) * float(pitch_stacks)

    func _emit_wave() -> void:
        var dir := player.aim_dir()
        if has_evo("parting_shot") and player.is_moving():
            dir = -player.last_dir
        if has_evo("harmonic_fan"):
            var step := deg_to_rad(float(evo_param("harmonic_fan", "step_deg", 18.0)))
            var center := (float(volley_total) - 1.0) * 0.5
            dir = dir.rotated(step * (float(volley_i) - center))
        volley_i += 1
        var mult := _pitch_mult()
        var origin := player.global_position + Vector2(0, -14)
        _fire_wave_at(origin, dir, mult)
        if has_evo("flock_chorus") and chorus_life > 0.0:
            var power := float(evo_param("flock_chorus", "power", 0.6))
            for w in wingmen:
                var sp: Sprite2D = w["sp"]
                if is_instance_valid(sp):
                    _fire_wave_at(sp.global_position + Vector2(0, -8), dir, mult * power)
        world().fx.ring(origin, 3.0, 30.0, 0.2, Color(1.0, 0.95, 0.75), 2.0)
        Audio.sfx("screech", -6.0)
        Game.shake(1.0)

    func _fire_wave_at(origin: Vector2, dir: Vector2, power: float) -> void:
        var dist := _range()
        var speed := float(p["speed"])
        var wave_r := float(p["width"]) * 0.5
        var knock := 50.0
        if has_evo("gale_wings"):
            knock = float(evo_param("gale_wings", "knockback", 200.0))
        var echo := has_evo("echolocation")
        var shatter := has_evo("shatterpoint")
        for i in player.scaled_count(1):
            var d := dir.rotated(0.0 if i == 0 else (float(i) * 0.35 * (1.0 if i % 2 == 0 else -1.0)))
            var opts: Dictionary = {"skin": AbilityArt.weapon_proj_skin(def), "w": 0.85, "knock": knock, "rehit": 9999.0, "grow": 26.0}
            if echo:
                opts["hit_cb"] = Callable(self, "_wave_hit").bind(dmg(power), shatter)
            world().projectiles.fire(ProjectileManager.Kind.WAVE, origin, d, speed, dmg(power), wave_r, 999, dist / speed, Color(1.0, 0.95, 0.75), opts)
            if has_evo("gale_wings"):
                gale_waves.append({"pos": origin, "dir": d, "speed": speed, "t": dist / speed, "r": wave_r + 6.0})

    ## Called as cb.call(enemy) on a bound Callable: bound arguments come AFTER the call's own.
    func _wave_hit(e, base_dmg: float, shatter: bool) -> void:
        if e == null or not e.alive:
            return
        var max_marks := maxi(1, int(evo_param("echolocation", "max_marks", 3)))
        var per := float(evo_param("echolocation", "per_mark", 0.15))
        var m = e.marks.get("echo_mark", null)
        var stacks := 0
        if m is Dictionary:
            stacks = int((m as Dictionary).get("stacks", 0))
        if stacks > 0:
            world().enemies.damage(e, base_dmg * per * float(stacks), Vector2.ZERO, 0.0, Color(1.0, 0.95, 0.75), "echo_bonus")
        if not e.alive:
            return
        stacks = mini(max_marks, stacks + 1)
        world().enemies.mark(e, "echo_mark", 6.0, "screech", {"stacks": stacks})
        if shatter and stacks >= int(evo_param("shatterpoint", "marks", 3)):
            _shatter(e)

    func _shatter(e) -> void:
        var radius := float(evo_param("shatterpoint", "radius", 50.0)) * player.stat("area")
        var mult := float(evo_param("shatterpoint", "mult", 1.0))
        var at: Vector2 = e.pos
        world().enemies.clear_mark(e, "echo_mark")
        world().fx.ring(at, 4.0, radius, 0.25, Color(1.0, 0.95, 0.75), 3.0)
        world().fx.star(at, radius * 0.45, Color(1.0, 0.95, 0.8), 0.2)
        for n in world().enemies.query_circle(at, radius):
            if n == e or not n.alive:
                continue
            world().enemies.damage(n, dmg(mult), (n.pos - at).normalized(), 60.0, Color(1.0, 0.95, 0.75), "shatterpoint")
            world().enemies.mark(n, "echo_mark", 6.0, "screech", {"stacks": 1})
        Audio.sfx("screech", -5.0, 1.2)
        Game.shake(1.5)


# =============================================================================================== Necromancer
class SkullSummon extends Ability:
    var storm_n := 0          # bone_storm: volley counter
    var reaper_n := 0         # reapers_skull: per-volley skull counter
    var totem_t := 0.0        # skull_totem: remaining totem life
    var totem_tick := 0.0     # skull_totem: pulse accumulator
    var totem_pos := Vector2()# skull_totem: planted position
    var skull_size := 1.0     # soul_feast: cumulative size multiplier (cap 2.0)
    var haunt_tgt: EnemyManager.E = null     # haunting: latched elite/boss
    var haunt_t := 0.0        # haunting: bite accumulator

    func on_kill(e) -> void:
        if has_evo("soul_feast"):
            skull_size = minf(float(evo_param("soul_feast", "cap", 2.0)), skull_size + float(evo_param("soul_feast", "grow_per_kill", 0.1)))
            player.heal(player.max_hp * float(evo_param("soul_feast", "heal_pct", 0.01)))

    func update(delta: float) -> void:
        t -= delta
        if t > 0.0:
            return
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, float(p["range"]))
        if tgt == null:
            t = 0.05
            return
        t = float(p["cooldown"]) * cd()
        var count := maxi(1, int(round(float(p["count"]))))
        count = player.scaled_count(count)
        var base_dir: Vector2 = (tgt.pos - player.global_position).normalized()
        var size_mult := skull_size
        for i in count:
            var is_reaper := false
            if has_evo("reapers_skull"):
                reaper_n += 1
                var every := int(maxf(1.0, float(evo_param("reapers_skull", "every", 4.0))))
                if reaper_n % every == 0:
                    is_reaper = true
            var d: Vector2
            if has_evo("skull_spiral") and branch == 0:
                d = base_dir.rotated(TAU * float(i) / maxf(1, count) * float(evo_param("skull_spiral", "turns", 1.0)))
            else:
                var off := (float(i) - float(count - 1) * 0.5) * 0.42
                d = base_dir.rotated(off)
            var size := float(p["size"]) * size_mult
            var opts := {"skin": AbilityArt.weapon_proj_skin(def), "rehit": 0.45, "knock": 25.0}
            if has_evo("ghostfire_trail"):
                opts["burn_dps"] = float(dmg()) * float(evo_param("ghostfire_trail", "dps_mult", 0.3))
                opts["burn_time"] = float(evo_param("ghostfire_trail", "life", 1.5))
            if is_reaper:
                size *= float(evo_param("reapers_skull", "mult", 2.0))
                opts["burst_r"] = float(evo_param("reapers_skull", "burst_radius", 40.0))
                opts["burst_dmg"] = float(dmg()) * float(evo_param("reapers_skull", "mult", 2.0))
                var tough: EnemyManager.E = world().enemies.nearest(player.global_position, 9999.0)
                if tough != null:
                    d = (tough.pos - player.global_position).normalized()
            if has_evo("splitting_skull") and branch == 1:
                opts["grow"] = float(evo_param("splitting_skull", "grow", 2.0))
            world().projectiles.fire(ProjectileManager.Kind.SKULL, player.global_position + Vector2(0, -16), d, float(p["speed"]), dmg(), 11.0 * size, 999, float(p["life"]), Color(0.45, 1.0, 0.9), opts)
        # bone_storm: every Nth volley, ring of skulls (branch A)
        if has_evo("bone_storm") and branch == 0:
            storm_n += 1
            var every := int(maxf(1.0, float(evo_param("bone_storm", "every", 6.0))))
            if storm_n % every == 0:
                var bc := int(maxf(1.0, float(evo_param("bone_storm", "count", 14.0))))
                var bm := float(evo_param("bone_storm", "mult", 0.6))
                for j in range(bc):
                    var ang := TAU * float(j) / float(bc)
                    var bd := Vector2(cos(ang), sin(ang))
                    world().projectiles.fire(ProjectileManager.Kind.SKULL, player.global_position + Vector2(0, -16), bd, float(p["speed"]), dmg() * bm, 11.0 * float(p["size"]), 999, float(p["life"]), Color(0.8, 0.9, 1.0), {"skin": AbilityArt.weapon_proj_skin(def), "rehit": 0.45, "knock": 20.0})
                world().fx.ring(player.global_position + Vector2(0, -16), 4.0, 32.0, 0.3, Color(0.8, 0.9, 1.0), 2.0)
        # skull_totem: plant totem at max range (branch B)
        if has_evo("skull_totem") and branch == 1 and totem_t <= 0.0:
            totem_pos = player.global_position + base_dir * float(p["range"])
            totem_t = float(evo_param("skull_totem", "life", 5.0))
            totem_tick = 0.0
            world().fx.ring(totem_pos, 3.0, 24.0, 0.25, Color(0.6, 1.0, 0.7), 2.0)
        # skull_totem: pulse damage around totem
        if totem_t > 0.0:
            totem_t -= delta
            totem_tick += delta
            var tick := float(evo_param("skull_totem", "tick", 0.5))
            if totem_tick >= tick:
                totem_tick = 0.0
                var rad := float(evo_param("skull_totem", "radius", 60.0))
                for en in world().enemies.query_circle(totem_pos, rad):
                    world().enemies.damage(en, float(dmg()) * float(evo_param("skull_totem", "mult", 0.5)), totem_pos - en.pos, 40.0, Color(0.6, 1.0, 0.7))
        # haunting: latch to nearest elite/boss and bite (branch B)
        if has_evo("haunting") and branch == 1:
            var bite_every := float(evo_param("haunting", "bite_every", 0.5))
            if haunt_tgt == null or not haunt_tgt.alive:
                haunt_tgt = null
                var best: EnemyManager.E = null
                for en in world().enemies.query_circle(player.global_position, float(p["range"])):
                    if en is EnemyManager.E and (en.is_elite or float(en.def.boss_time) > 0.0):
                        best = en
                        break
                haunt_tgt = best
            if haunt_tgt != null:
                haunt_t += delta
                if haunt_t >= bite_every:
                    haunt_t = 0.0
                    world().enemies.damage(haunt_tgt, float(dmg()) * float(evo_param("haunting", "mult", 0.6)), haunt_tgt.pos - player.global_position, 60.0, Color(0.45, 1.0, 0.9))
                    world().fx.ring(haunt_tgt.pos, 2.0, 16.0, 0.2, Color(0.45, 1.0, 0.9), 1.0)
        world().fx.ring(player.global_position + Vector2(0, -16), 3.0, 24.0, 0.25, Color(0.45, 1.0, 0.9), 2.0)
        Audio.sfx("skull_projectile", -6.0)


# =============================================================================================== Goose
class GooseCharge extends Ability:
    var chain_left := 0        # goose_chase: chain charges remaining
    var gaggle_t := 0.0        # gaggle: spectral goose wave cooldown
    var honk_t := 0.0          # honk_of_doom: screen-wide honk cooldown
    var rings: Array = []      # territory_mark: {pos: Vector2, ttl: float}

    func _contagious_spread() -> void:
        # contagious_panic: feared enemies pass fear to enemies they touch (max 6)
        var spread := 0
        var max_spread := int(evo_param("contagious_panic", "max_spread", 6))
        var touch_r := float(evo_param("contagious_panic", "touch_radius", 24.0))
        var all_e = world().enemies.query_circle(player.global_position, 1800.0)
        for e in all_e:
            if e is EnemyManager.E and e.fear > 0.0:
                for ne in world().enemies.query_circle(e.pos, touch_r):
                    if ne is EnemyManager.E and ne.fear <= 0.0 and spread < max_spread:
                        world().enemies.fear(ne, 1.5, e.pos)
                        spread += 1
                if spread >= max_spread:
                    break

    func _tick_rings(delta: float) -> void:
        # territory_mark: honk rings make enemies flee
        var rad := float(evo_param("territory_mark", "radius", 70.0)) * player.stat("area")
        var dead := []
        for r in rings:
            r["ttl"] = float(r["ttl"]) - delta
            if float(r["ttl"]) <= 0.0:
                dead.append(r)
            else:
                for en in world().enemies.query_circle(r["pos"], rad):
                    world().enemies.fear(en, 0.5, r["pos"])
        for r in dead:
            rings.erase(r)

    func _gaggle_wave() -> void:
        # gaggle: V-formation of spectral geese charges along heading
        var geese := int(evo_param("gaggle", "geese", 5))
        var mult := float(evo_param("gaggle", "mult", 0.8))
        var heading := player.facing_x
        for i in range(geese):
            var off := (i - (geese - 1) / 2.0) * 24.0
            var d := Vector2(heading, off * 0.3).normalized()
            world().projectiles.fire(ProjectileManager.Kind.BULLET, player.global_position + d * 20.0, d, 600.0, float(dmg()) * mult, 10.0, 1, 1.2, Color(1.0, 1.0, 0.8), {"skin": {}, "rehit": 0.3})

    func _honk_of_doom() -> void:
        # honk_of_doom: screen-wide fear + wipe projectiles
        var fear := float(evo_param("honk_of_doom", "fear", 1.2))
        for en in world().enemies.query_circle(player.global_position, 2400.0):
            if en is EnemyManager.E:
                world().enemies.fear(en, fear, player.global_position)
        if bool(evo_param("honk_of_doom", "wipe_projectiles", true)):
            world().projectiles.intercept(player.global_position, 2400.0, "destroy")

    func _goose_dash_end() -> void:
        var end_pos := player.global_position
        var dir := player.dash_dir
        # goose_chase: chain another charge at once (up to max_chain in a row)
        if has_evo("goose_chase") and chain_left > 0:
            var tgt: EnemyManager.E = world().enemies.nearest(end_pos, float(evo_param("goose_chase", "range", 160.0)))
            if tgt != null:
                chain_left -= 1
                var cdir: Vector2 = (tgt.pos - end_pos).normalized()
                var fr := float(p["fear_radius"]) * player.stat("area")
                var opts := {"fear_radius": fr, "fear_time": float(p["fear_time"]), "invuln": false, "color": Color(1, 1, 1), "end_cb": Callable(self, "_goose_dash_end")}
                if float(p["charge_damage"]) > 0.0:
                    opts["damage"] = float(p["charge_damage"]) * player.stat("damage")
                    opts["hit_radius"] = 16.0
                player.start_dash(cdir, float(p["distance"]), float(p["charge_speed"]), opts)
                world().fx.attack_flourish(end_pos, cdir)
                return
        # wing_flap: cone knockback + destroy projectiles at charge end
        if has_evo("wing_flap"):
            var deg := float(evo_param("wing_flap", "cone_deg", 90.0))
            var rng := float(evo_param("wing_flap", "range", 120.0)) * player.stat("area")
            var kb := float(evo_param("wing_flap", "knockback", 220.0))
            var mult := float(evo_param("mass_hysteria", "taken", 1.2))
            var half_rad: float = deg * 0.5 * (PI / 180.0)
            for en in world().enemies.query_circle(end_pos, rng):
                if en is EnemyManager.E:
                    var d: Vector2 = en.pos - end_pos
                    if d.dot(dir) > d.length() * cos(half_rad):
                        var amt := float(dmg()) * 0.5
                        if en.fear > 0.0:
                            amt *= mult
                        world().enemies.damage(en, amt, d.normalized(), kb, Color(1.0, 1.0, 1.0))
            if bool(evo_param("wing_flap", "destroy_projectiles", true)):
                world().projectiles.intercept(end_pos, rng, "destroy")
        # charge_droppings: drop a turd every spacing px along the dash path
        if has_evo("charge_droppings"):
            var spacing := float(evo_param("charge_droppings", "spacing", 60.0))
            var dist := float(p["distance"])
            var n := int(dist / spacing)
            var start := end_pos - dir * dist
            for i in range(1, n + 1):
                var pp := start + dir * (i * spacing)
                world().add_decal({"kind": "turd", "pos": pp, "t": 0.0, "dead": false, "poison": false, "seen": {}, "r": float(p["radius"])})
                world().fx.emit(pp, Vector2(0, -20), 0.2, 3.0, Color(0.6, 0.4, 0.2), 0, 1.5)

    func update(delta: float) -> void:
        # maniac_mode: below 40% HP recharge 2x; below 15% charges invulnerable
        var recharge := 1.0
        var charge_invuln := false
        if has_evo("maniac_mode"):
            var hp_pct := player.hp / player.max_hp
            if hp_pct < float(evo_param("maniac_mode", "hp2", 0.15)):
                charge_invuln = true
            elif hp_pct < float(evo_param("maniac_mode", "hp1", 0.40)):
                recharge = 1.0 / float(evo_param("maniac_mode", "cooldown_mult", 0.5))
        # contagious_panic: feared enemies spread fear on touch
        if has_evo("contagious_panic"):
            _contagious_spread()
        # territory_mark rings decay + fear
        if has_evo("territory_mark"):
            _tick_rings(delta)
        # gaggle: periodic spectral goose wave
        if has_evo("gaggle"):
            gaggle_t -= delta
            if gaggle_t <= 0.0:
                gaggle_t = float(evo_param("gaggle", "every", 10.0))
                _gaggle_wave()
        # honk_of_doom: periodic screen-wide honk
        if has_evo("honk_of_doom"):
            honk_t -= delta
            if honk_t <= 0.0:
                honk_t = float(evo_param("honk_of_doom", "cooldown", 12.0))
                _honk_of_doom()
        # venomous_honk: fear also poisons
        if has_evo("venomous_honk"):
            var vt := float(evo_param("venomous_honk", "poison_time", 4.0))
            for en in world().enemies.query_circle(player.global_position, 1800.0):
                if en is EnemyManager.E and en.fear > 0.0:
                    world().enemies.poison(en, float(p["charge_damage"]) * player.stat("damage"), vt)
        # main charge
        t -= delta * recharge
        if t > 0.0 or player.dash_t > 0.0:
            return
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, 420.0)
        if tgt == null:
            t = 0.1
            return
        t = float(p["interval"]) * cd()
        chain_left = int(evo_param("goose_chase", "max_chain", 3))
        var dir: Vector2 = (tgt.pos - player.global_position).normalized()
        var fr := float(p["fear_radius"]) * player.stat("area")
        var opts := {"fear_radius": fr, "fear_time": float(p["fear_time"]), "invuln": charge_invuln, "color": Color(1, 1, 1), "end_cb": Callable(self, "_goose_dash_end")}
        if float(p["charge_damage"]) > 0.0:
            opts["damage"] = float(p["charge_damage"]) * player.stat("damage")
            opts["hit_radius"] = 16.0
        player.start_dash(dir, float(p["distance"]), float(p["charge_speed"]), opts)
        world().fx.attack_flourish(player.global_position, dir)
        world().fx.ring(player.global_position, 6.0, fr, 0.45, Color(1.0, 1.0, 0.8), 3.0)
        world().fx.ring(player.global_position, 2.0, fr * 0.6, 0.3, Color(1, 1, 1), 2.0)
        Audio.sfx("goose_charge", -3.0)
        Game.shake(2.0)


# =============================================================================================== Treasure chest pickups (ported from bare-bones-survivor export)
class PickupVolley extends Ability:
    const AKIMBO_OFFSET := 9.0                       # px between the two hands
    const HEAVY_RADIUS := 1.7                        # Dead-Eye slug size multiplier
    const HEAVY_COLOR := Color(1.0, 0.95, 0.7)
    const BURN_COLOR := Color(1.0, 0.45, 0.15)
    var volley_t := 0.0
    var shot_n := 0
    var volley_n := 0

    func on_ready() -> void:
        volley_t = float(p["cooldown"]) * 0.5

    func update(delta: float) -> void:
        volley_t -= delta
        if volley_t > 0.0:
            return
        var attack_range: float = float(p["range"])
        var tgt: EnemyManager.E = player.target()
        if tgt == null or not tgt.alive or tgt.pos.distance_to(player.global_position) > attack_range:
            tgt = world().enemies.nearest(player.global_position, attack_range)
        if tgt == null:
            volley_t = 0.05
            return
        volley_t = float(p["cooldown"]) * cd()
        var dir: Vector2 = (tgt.pos - player.global_position).normalized()
        var n: int = player.scaled_count(int(p["count"]))
        var spread: float = deg_to_rad(float(p["spread_deg"]))
        var kind: int = ProjectileManager.Kind.CANNON if def.id == "pickup_blunderbuss" else (ProjectileManager.Kind.SHURIKEN if def.id == "pickup_shurikens" else ProjectileManager.Kind.BULLET)
        var col: Color = def.color
        # ---- Black Market mods (flags come from the owned MarketItemDef listings) ----
        var pierce: int = int(p["pierce"])
        var radius: float = float(p["radius"])
        var dmg_mult: float = 1.0
        var opts: Dictionary = {"knock": float(p["knockback"]), "skin": AbilityArt.weapon_proj_skin(def)}
        var burn_dps: float = mod_f("burn_dps")                       # Brimstone Breath
        if burn_dps > 0.0:
            opts["burn_dps"] = burn_dps * player.stat("damage")
            opts["burn_time"] = mod_f("burn_time", 3.0)
            col = BURN_COLOR
        shot_n += 1
        volley_n += 1
        var heavy_every: int = int(mod_f("heavy_every"))              # Dead-Eye
        var heavy: bool = heavy_every > 0 and shot_n % heavy_every == 0
        if heavy:
            dmg_mult = mod_f("heavy_mult", 3.0)
            pierce += int(mod_f("heavy_pierce"))
            radius *= HEAVY_RADIUS
            col = HEAVY_COLOR
        var hands: int = 2 if has_mod("akimbo") else 1                # Akimbo
        for h in hands:
            var side: float = 0.0
            if hands > 1:
                side = (-1.0 + 2.0 * float(h)) * AKIMBO_OFFSET
            for i in n:
                var off: float = 0.0
                if n > 1:
                    off = -spread * 0.5 + spread * float(i) / float(n - 1)
                var d: Vector2 = dir.rotated(off + randf_range(-0.03, 0.03))
                var o: Vector2 = player.fire_origin(i, d) + d.orthogonal() * side
                world().projectiles.fire(kind, o, d, float(p["speed"]), dmg(dmg_mult), radius, pierce, float(p["range"]) / float(p["speed"]), col, opts)
        var ring_every: int = int(mod_f("ring_every"))                # Storm Nova
        if ring_every > 0 and volley_n % ring_every == 0:
            _fire_ring(kind, col, pierce, opts)
        world().fx.muzzle(player.fire_origin(0, dir), dir, col, AbilityArt.weapon_muzzle_skin(def))
        Audio.sfx(def.audio_event, -7.0, 0.8 if heavy else 1.0)
        if heavy:
            Game.shake(2.5)
        if def.id == "pickup_blunderbuss" or def.id == "pickup_aa12":
            Game.shake(2.0)
            player.impulse(-dir * 40.0)

    ## Storm Nova: a full ring of the weapon's own projectiles around the player.
    func _fire_ring(kind: int, col: Color, pierce: int, opts: Dictionary) -> void:
        var ring_n: int = maxi(3, int(mod_f("ring_count", 8.0)))
        var base_a: float = randf() * TAU
        var centre: Vector2 = player.global_position + Vector2(0, -14)
        for k in ring_n:
            var d: Vector2 = Vector2.from_angle(base_a + TAU * float(k) / float(ring_n))
            world().projectiles.fire(kind, centre + d * 10.0, d, float(p["speed"]), dmg(), float(p["radius"]), pierce, float(p["range"]) / float(p["speed"]), col, opts)
        world().fx.ring(centre, 6.0, 70.0, 0.25, col, 2.0)

    func hud_line() -> String:
        if volley_t <= 0.0:
            return "READY"
        return "%0.1fs" % volley_t


class PickupBlast extends Ability:
    const CLUSTER_DELAY := 0.14      # seconds between aftershocks
    const CLUSTER_RADIUS := 0.55     # aftershock radius vs the main blast
    const CLUSTER_DAMAGE := 0.5      # aftershock damage vs the main blast
    var blast_t := 0.0
    var pending: Array = []

    func on_ready() -> void:
        blast_t = float(p["cooldown"]) * 0.5

    func update(delta: float) -> void:
        for i in range(pending.size() - 1, -1, -1):                   # Cluster Charges aftershocks
            var pb: Dictionary = pending[i]
            pb["t"] = float(pb["t"]) - delta
            if float(pb["t"]) <= 0.0:
                pending.remove_at(i)
                var pat: Vector2 = pb["at"]
                _detonate(pat, float(pb["r"]), float(pb["dmg"]), true)
        blast_t -= delta
        if blast_t > 0.0:
            return
        var tgt: EnemyManager.E = world().enemies.nearest(player.global_position, float(p["range"]))
        if tgt == null:
            blast_t = 0.1
            return
        blast_t = float(p["cooldown"]) * cd()
        var at: Vector2 = tgt.pos
        var r: float = float(p["radius"]) * player.stat("area")
        _detonate(at, r, dmg(), false)
        var cluster_n: int = int(mod_f("cluster"))
        for k in cluster_n:
            var off: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(r * 0.35, r * 0.9)
            pending.append({"t": CLUSTER_DELAY * float(k + 1), "at": at + off, "r": r * CLUSTER_RADIUS, "dmg": dmg(CLUSTER_DAMAGE)})

    ## One explosion: damage + optional stun (Concussion Charge), rings, sparks, decal. Mini blasts are the Cluster aftershocks.
    func _detonate(at: Vector2, r: float, damage_amount: float, mini: bool) -> void:
        world().fx.attack_flourish(player.global_position, at - player.global_position)
        var col: Color = def.color
        var stun_t: float = mod_f("stun")
        for e in world().enemies.query_circle(at, r):
            world().enemies.damage(e, damage_amount, e.pos - at, 160.0, col)
            if stun_t > 0.0 and e.alive:
                world().enemies.stun(e, stun_t)
        world().fx.ring(at, 6.0, r, 0.35, col, 4.0)
        world().fx.ring(at, 2.0, r * 0.6, 0.25, Color(1, 1, 1), 2.0)
        for i in (6 if mini else 14):
            world().fx.emit(at + Vector2.from_angle(randf() * TAU) * randf_range(0.0, r * 0.5), Vector2.from_angle(randf() * TAU) * randf_range(60.0, 240.0), randf_range(0.25, 0.5), randf_range(1.5, 3.0), col, 0, 4.0, 60.0, false)
        world().fx.strike(at, 0.35 if mini else 0.7)
        world().fx.explosion(at, r)
        Audio.sfx(def.audio_event, -9.0 if mini else -3.0, 1.0 if mini else 0.7)
        if mini:
            return
        if def.id == "pickup_keg":
            Game.shake(4.0)
            Game.hit_stop(0.04, 0.05)
        else:
            Game.shake(2.5)

    func hud_line() -> String:
        if blast_t <= 0.0:
            return "READY"
        return "%0.1fs" % blast_t


class PickupCaltrops extends Ability:
    var caltrops: Array = []
    var scan_t := 0.0

    func on_ready() -> void:
        t = 0.5

    func update(delta: float) -> void:
        var now: float = world().run_time
        t -= delta
        if t <= 0.0:
            t = float(p["interval"]) * cd()
            _drop()
        scan_t -= delta
        var check := scan_t <= 0.0
        if check:
            scan_t = 0.12
        for i in range(caltrops.size() - 1, -1, -1):
            var d: Dictionary = caltrops[i]
            d["t"] = float(d["t"]) + delta
            if bool(d["dead"]) or float(d["t"]) >= float(p["lifetime"]):
                d["dead"] = true
                caltrops.remove_at(i)
                continue
            if not check:
                continue
            d["r"] = float(p["radius"]) * player.stat("area")
            var cpos: Vector2 = d["pos"]
            # Ground trap: skip flying enemies (height == 1).
            for e in world().enemies.query_ground_circle(cpos, float(d["r"])):
                var slot: Dictionary = d["seen"]
                if float(slot.get(e.uid, -9.0)) > now:
                    continue
                slot[e.uid] = now + float(p["rehit"])
                world().enemies.damage(e, dmg(), e.pos - cpos, 18.0, def.color)
                var slow_mult: float = mod_f("slow_mult", 1.0)          # Barbed Tangle
                if slow_mult < 1.0 and e.alive:
                    world().enemies.slow(e, slow_mult, mod_f("slow_time", 2.0))
                world().fx.emit(e.pos + Vector2(0, -6), Vector2(0, -40.0), 0.2, 2.0, def.color, 1, 1.0)
                Audio.sfx(def.audio_event, -12.0, 1.2, 0.2)

    func _drop() -> void:
        var pos := player.global_position + Vector2(randf_range(-16.0, 16.0), randf_range(-12.0, 12.0))
        while caltrops.size() >= int(round(float(p["max_caltrops"]))):
            var old: Dictionary = caltrops.pop_front()
            old["dead"] = true
        var d := {"kind": "caltrop", "pos": pos, "t": 0.0, "dead": false, "seen": {}, "r": float(p["radius"]), "life": float(p["lifetime"])}
        caltrops.append(d)
        world().add_decal(d)
        world().fx.emit(pos, Vector2(0, -20.0), 0.2, 2.0, def.color, 1, 1.0)
        Audio.sfx(def.audio_event, -14.0, 1.4, 0.2)
        world().fx.attack_flourish(player.global_position, player.aim_dir())

    func hud_line() -> String:
        return "%d/%d" % [caltrops.size(), int(round(float(p["max_caltrops"])))]


class PickupBuff extends Ability:
    var buff_cd := 0.0
    var active_t := 0.0

    func on_ready() -> void:
        buff_cd = float(p["cooldown"]) * 0.4

    func update(delta: float) -> void:
        if active_t > 0.0:
            active_t -= delta
        buff_cd -= delta
        if buff_cd > 0.0:
            return
        buff_cd = float(p["cooldown"]) * cd()
        var dur: float = float(p["duration"])
        active_t = dur
        player.add_buff("pickup_energy", dur, {}, {"damage": 2.0, "move_speed": 1.5})
        world().fx.level_up_burst(player.global_position + Vector2(0, -10))
        world().announce("ENERGIZED!", false)
        var heal_pct: float = mod_f("heal_pct")                         # Hearty Meal
        if heal_pct > 0.0:
            player.heal(player.max_hp * heal_pct)
        Audio.sfx(def.audio_event, 0.0, 1.2)

    func hud_line() -> String:
        if active_t > 0.0:
            return "x2 %ds" % maxi(0, ceili(active_t))
        return "%ds" % maxi(0, ceili(buff_cd))


class PickupWard extends Ability:
    var ward_cd := 0.0
    var active_t := 0.0

    func on_ready() -> void:
        ward_cd = float(p["cooldown"]) * 0.4

    func update(delta: float) -> void:
        if active_t > 0.0:
            active_t -= delta
            if active_t <= 0.0:
                if player.armor > 0.0:
                    player.armor = 0.0
                player.remove_buff("pickup_cloak")
                ward_cd = float(p["cooldown"]) * cd()
            return
        ward_cd -= delta
        if ward_cd > 0.0:
            return
        var dur: float = float(p["duration"])
        active_t = dur
        player.armor = float(p["armor_hp"])
        player.add_buff("pickup_cloak", dur, {}, {"damage": 1.1})
        world().fx.ring(player.global_position + Vector2(0, -12), 6.0, 90.0, 0.4, Color(0.5, 0.6, 1.0), 3.0)
        world().announce("CLOAK OF ARMOR", false)
        Audio.sfx(def.audio_event, -2.0, 0.8)
        var pulse_r: float = mod_f("pulse_r")                           # Warding Pulse
        if pulse_r > 0.0:
            _pulse(pulse_r * player.stat("area"))

    ## Warding Pulse: raising the ward shoves, stuns and damages everything close.
    func _pulse(r: float) -> void:
        var at: Vector2 = player.global_position
        var stun_t: float = mod_f("pulse_stun", 1.0)
        var knock: float = mod_f("pulse_knock", 220.0)
        var amount: float = dmg()
        for e in world().enemies.query_circle(at, r):
            world().enemies.damage(e, amount, e.pos - at, knock, def.color)
            if e.alive:
                world().enemies.stun(e, stun_t)
        world().fx.ring(at + Vector2(0, -12), 8.0, r, 0.4, Color(0.7, 0.8, 1.0), 4.0)
        Game.shake(3.0)

    func hud_line() -> String:
        if active_t > 0.0:
            return "ARMOR %d" % int(player.armor)
        return "%ds" % maxi(0, ceili(ward_cd))


# =============================================================================================== Fun-Guy
class MyceliumNet extends Ability:
    const BURST_INFECT_CAP := 8
    const SPORE_RANGE_PAD := 60.0
    const SPORE_HIT_R := 8.0
    const INFECT_TICK := 0.5
    # Palette sampled from the node mushroom (art/fx/hyphal_node.png); ground_layer.gd keeps the same values for the node decal.
    const SH_RED := Color(0.9, 0.0, 0.0)
    const SH_CAP_HI := Color(0.93, 0.22, 0.22)
    const SH_WHITE := Color(1.0, 1.0, 1.0)
    const SH_STEM := Color(0.851, 0.878, 0.584)
    const SH_STEM_DARK := Color(0.569, 0.588, 0.408)

    var anim_t := 0.0
    var nodes: Array = []
    var threads: Array = []
    var spores: Array = []
    var infected: Dictionary = {}
    var bursts: Array = []
    var gate: Dictionary = {}
    # ---- evolution state (the evolutions are written inline, see has_evo) ----
    var cord_gate: Dictionary = {}   # mother_cords: per-enemy hit gate
    var pulse_t := 0.0               # quorum_pulse countdown
    var pulse_fx := 0.0              # quorum_pulse: how long the linking outline stays lit
    var ring_charge := 0.0           # fairy_ring charge in seconds
    var ring_fx: Dictionary = {}     # fairy_ring eruption: {poly, center, t}
    var hub_acc := 0.0               # mother_hub regen accumulator
    var clouds: Array = []           # puffball_burst: {pos, t, life, tick, r}
    var trails: Array = []           # spore_trail: {pos, t, life, tick}
    var relays: Array = []           # nutrient_relay beams: {to, t}
    var strikes: Array = []          # cordyceps lunges: {a, b, t}

    func on_ready() -> void:
        t = float(p["cooldown"]) * 0.5

    func update(delta: float) -> void:
        anim_t += delta
        var area: float = player.stat("area")
        t -= delta
        if t <= 0.0:
            var tgt: EnemyManager.E = _nearest_ground(player.global_position, float(p["reach"]))
            if tgt == null:
                t = 0.05
            else:
                t = maxf(0.2, float(p["cooldown"]) * cd())
                _spawn_node(tgt.pos, area)
        _step_nodes(delta, area)
        if float(p.get("threads_enabled", 1.0)) > 0.5:
            _rebuild_threads(area)
            _thread_hits(area)
        else:
            threads.clear()
        _step_spores(delta)
        _step_infection(delta)
        _resolve_bursts(area)
        if not evo_ids.is_empty():
            _step_evos(delta, area)
        if gate.size() > 256:
            for k in gate.keys():
                if float(gate[k]) < anim_t:
                    gate.erase(k)
        if cord_gate.size() > 256:
            for k in cord_gate.keys():
                if float(cord_gate[k]) < anim_t:
                    cord_gate.erase(k)

    func _node_life() -> float:
        var l: float = float(p["node_life"])
        if has_evo("mother_hub"):
            l *= float(evo_param("mother_hub", "life_mult", 1.5))
        return l

    func _regular_count() -> int:
        var c := 0
        for n in nodes:
            if not bool(n.get("extra", false)):
                c += 1
        return c

    func _spawn_node(pos: Vector2, area: float, extra: bool = false) -> void:
        var life: float = _node_life()
        if extra:
            life = float(evo_param("fruiting_bodies", "life", 5.0))
        nodes.append({"pos": pos, "age": 0.0, "volley": float(p["launch_interval"]), "dead": false, "t": 0.0, "r": float(p["node_radius"]) * area, "life": life, "extra": extra, "pulse_cd": 0.0})
        var d: Dictionary = {"kind": "node", "pos": pos, "t": 0.0, "dead": false, "r": float(p["node_radius"]) * area, "life": life}
        nodes[nodes.size() - 1]["decal"] = d
        world().add_decal(d)
        while _regular_count() > int(round(float(p["max_nodes"]))):
            for i in nodes.size():
                if not bool(nodes[i].get("extra", false)):
                    _expire_node(i, area)
                    break
        if extra:
            # a fruiting body: it sprouts from the corpse for free, with a puff of spores and no blast
            world().fx.ring(pos, 4.0, float(p["node_radius"]) * area * 0.7, 0.3, SH_CAP_HI, 2.0)
            for k in 8:
                world().fx.emit(pos + Vector2(0, -4), Vector2.from_angle(TAU * float(k) / 8.0) * 34.0 + Vector2(0, -18), 0.5, 3.0, SH_WHITE if k % 2 == 0 else SH_RED, 1, 2.0)
            Audio.sfx(def.audio_event, -8.0, 1.5)
            return
        _blast(pos, float(p["node_radius"]) * area, float(p["pop_dmg"]) * player.stat("damage"), true)
        world().fx.attack_flourish(player.global_position, pos - player.global_position)
        world().fx.ring(pos, 4.0, float(p["node_radius"]) * area, 0.3, SH_STEM, 3.0)
        Audio.sfx(def.audio_event, -6.0)
        Game.shake(1.0)

    func _expire_node(i: int, area: float) -> void:
        var n: Dictionary = nodes[i]
        nodes.remove_at(i)
        (n["decal"] as Dictionary)["dead"] = true
        if float(p["expire_burst_dmg"]) > 0.0:
            var pos: Vector2 = n["pos"]
            _blast(pos, float(p["expire_burst_radius"]) * area, float(p["expire_burst_dmg"]) * player.stat("damage"), false)
            world().fx.ring(pos, 4.0, float(p["expire_burst_radius"]) * area, 0.35, SH_CAP_HI, 3.0)
            Audio.sfx(def.audio_event, -8.0, 1.4)

    func _step_nodes(delta: float, area: float) -> void:
        for i in range(nodes.size() - 1, -1, -1):
            var n: Dictionary = nodes[i]
            n["age"] = float(n["age"]) + delta
            n["t"] = float(n["t"]) + delta
            (n["decal"] as Dictionary)["t"] = n["t"]   # the ground decal reads its own t for the pop-in, pulse and end-of-life fade
            if float(n["age"]) >= float(n["life"]):
                _expire_node(i, area)
            elif float(p.get("ballistic", 0.0)) > 0.5:
                n["volley"] = float(n["volley"]) - delta
                if float(n["volley"]) <= 0.0:
                    if _fire_volley(n["pos"]):
                        n["volley"] = maxf(0.2, float(p["launch_interval"]) * cd())
                    else:
                        n["volley"] = 0.0

    func _rebuild_threads(area: float) -> void:
        threads.clear()
        var reach: float = float(p["link_range"]) * area
        var reach_sq: float = reach * reach
        var seen := {}
        for i in nodes.size():
            var cands: Array = []
            for j in nodes.size():
                if j == i:
                    continue
                var d: float = (nodes[i]["pos"] as Vector2).distance_squared_to(nodes[j]["pos"])
                if d <= reach_sq:
                    cands.append([d, j])
            cands.sort_custom(func(a, b): return a[0] < b[0])
            for k in mini(cands.size(), int(round(float(p["links_per_node"])))):
                var j: int = int(cands[k][1])
                var key: int = mini(i, j) * 100 + maxi(i, j)
                if not seen.has(key):
                    seen[key] = true
                    threads.append([(nodes[i]["pos"] as Vector2), (nodes[j]["pos"] as Vector2)])

    func _thread_hits(area: float) -> void:
        if threads.is_empty():
            return
        var half: float = float(p["thread_half_width"]) * area
        var dmg_tick: float = float(p["thread_dmg"]) * player.stat("damage")
        for e in world().enemies.active.duplicate():
            if not e.alive or e.def.height == 1:
                continue
            if float(gate.get(e.uid, -9.0)) > anim_t:
                continue
            for seg in threads:
                var a: Vector2 = seg[0]
                var b: Vector2 = seg[1]
                var q: Vector2 = Geometry2D.get_closest_point_to_segment(e.pos, a, b)
                if q.distance_to(e.pos) <= half + e.radius:
                    world().enemies.damage(e, dmg_tick, e.pos - q, 12.0, def.color)
                    world().enemies.slow(e, 1.0 - float(p["thread_slow"]), 0.5)
                    gate[e.uid] = anim_t + float(p["thread_tick"])
                    break

    func _fire_volley(from: Vector2) -> bool:
        var tgt: EnemyManager.E = world().enemies.nearest(from, float(p["launch_range"]))
        if tgt == null or not tgt.alive:
            return false
        var count: int = maxi(1, int(round(float(p["spores_per_volley"]))))
        var base_dir: Vector2 = (tgt.pos - from).normalized()
        if base_dir.length() < 0.5:
            base_dir = Vector2.RIGHT
        for k in count:
            var off: float = (float(k) - float(count - 1) * 0.5) * deg_to_rad(9.0)
            spores.append({"pos": from, "vel": base_dir.rotated(off) * float(p["spore_speed"]), "left": float(p["launch_range"]) + SPORE_RANGE_PAD})
        Audio.sfx(def.audio_event, -10.0, 1.5)
        return true

    func _step_spores(delta: float) -> void:
        for i in range(spores.size() - 1, -1, -1):
            var s: Dictionary = spores[i]
            var step: Vector2 = (s["vel"] as Vector2) * delta
            s["pos"] = (s["pos"] as Vector2) + step
            s["left"] = float(s["left"]) - step.length()
            var done: bool = float(s["left"]) <= 0.0
            if not done:
                for e in world().enemies.query_circle(s["pos"], SPORE_HIT_R):
                    if not e.alive:
                        continue
                    world().enemies.damage(e, float(p["spore_dmg"]) * player.stat("damage"), s["vel"].normalized(), 20.0, def.color)
                    _infect(e)
                    world().fx.emit(e.pos + Vector2(0, -6), Vector2(0, -30.0), 0.25, 3.0, def.color, 1, 2.0)
                    if has_evo("puffball_burst"):
                        _puff(e.pos)
                    done = true
                    break
            if done:
                spores.remove_at(i)

    func _infect(e: EnemyManager.E) -> void:
        if float(p["infect_time"]) <= 0.0:
            return
        if infected.has(e.uid):
            var r: Dictionary = infected[e.uid]
            if r["e"] == e:
                r["left"] = float(p["infect_time"])
                world().enemies.infect(e, float(p["infect_time"]))
                return
        infected[e.uid] = {"e": e, "uid": e.uid, "left": float(p["infect_time"]), "tick": INFECT_TICK, "dps": float(p["infect_dps"]) * player.stat("damage"), "last_pos": e.pos, "burst": float(p["burst_dmg"]) * player.stat("damage"), "burst_r": float(p["burst_radius"])}
        world().enemies.infect(e, float(p["infect_time"]))

    func _step_infection(delta: float) -> void:
        for id in infected.keys():
            var r: Dictionary = infected[id]
            var e: EnemyManager.E = r["e"]
            var stale: bool = e == null or not is_instance_valid(e) or int(e.uid) != int(r["uid"])
            if stale or not e.alive:
                if not stale and float(p["burst_dmg"]) > 0.0:
                    bursts.append({"pos": r["last_pos"], "dmg": float(r["burst"]), "radius": float(r["burst_r"])})
                if not stale and has_evo("fruiting_bodies"):
                    var extras := 0
                    for n in nodes:
                        if bool(n.get("extra", false)):
                            extras += 1
                    if extras < int(round(float(evo_param("fruiting_bodies", "max_extra", 2.0)))):
                        _spawn_node(r["last_pos"], player.stat("area"), true)
                infected.erase(id)
                continue
            if has_evo("spore_trail"):
                r["trail_d"] = float(r.get("trail_d", 0.0)) + e.pos.distance_to(r["last_pos"])
                if float(r["trail_d"]) >= float(evo_param("spore_trail", "spacing", 24.0)):
                    r["trail_d"] = 0.0
                    _add_trail(e.pos)
            r["last_pos"] = e.pos
            r["left"] = float(r["left"]) - delta
            r["tick"] = float(r["tick"]) - delta
            var turned: bool = has_evo("cordyceps") and _cordyceps_step(e, r, delta)
            if float(r["tick"]) <= 0.0:
                r["tick"] = float(r["tick"]) + INFECT_TICK
                if not turned:   # a host the fungus is steering takes no rot damage until it lets go
                    world().enemies.damage(e, float(r["dps"]) * INFECT_TICK, Vector2.ZERO, 0.0, def.color)
                if e.alive:
                    world().enemies.infect(e, 0.6)
            if float(r["left"]) <= 0.0:
                infected.erase(id)

    func _resolve_bursts(area: float) -> void:
        if bursts.is_empty():
            return
        var queue: Array = bursts.duplicate()
        bursts.clear()
        for b in queue:
            var hit: Array = _blast(b["pos"], float(b["radius"]) * area, float(b["dmg"]), false)
            world().fx.ring(b["pos"], 4.0, float(b["radius"]) * area, 0.35, SH_CAP_HI, 4.0)
            Audio.sfx(def.audio_event, -8.0, 1.2)
            var n := 0
            for e in hit:
                if n >= BURST_INFECT_CAP:
                    break
                if e.alive and float(e.infect_t) <= 0.0:
                    _infect(e)
                    n += 1

    # ------------------------------------------------------------------------------ evolutions
    func _step_evos(delta: float, area: float) -> void:
        if has_evo("mother_cords") and not nodes.is_empty():
            _cord_hits(area)
        if has_evo("quorum_pulse") and nodes.size() >= int(round(float(evo_param("quorum_pulse", "min_nodes", 3.0)))):
            pulse_t -= delta
            if pulse_t <= 0.0:
                pulse_t = float(evo_param("quorum_pulse", "interval", 2.0))
                _quorum_pulse(area)
        pulse_fx = maxf(0.0, pulse_fx - delta)
        if has_evo("fairy_ring") and nodes.size() >= int(round(float(evo_param("fairy_ring", "min_nodes", 3.0)))):
            ring_charge += delta
            if ring_charge >= float(evo_param("fairy_ring", "every", 10.0)):
                ring_charge = 0.0
                _fairy_erupt()
        if not ring_fx.is_empty():
            ring_fx["t"] = float(ring_fx["t"]) + delta
            if float(ring_fx["t"]) >= 0.8:
                ring_fx.clear()
        if has_evo("mother_hub") and hub_near(area):
            hub_acc += float(evo_param("mother_hub", "regen", 2.0)) * delta
            if hub_acc >= 0.5:
                player.heal(hub_acc)
                hub_acc = 0.0
                world().fx.emit(player.global_position + Vector2(randf_range(-8.0, 8.0), -12.0), Vector2(0, -28.0), 0.5, 2.0, SH_STEM, 1, 2.0)
        for i in range(clouds.size() - 1, -1, -1):
            var cl: Dictionary = clouds[i]
            cl["t"] = float(cl["t"]) + delta
            cl["tick"] = float(cl["tick"]) - delta
            if float(cl["tick"]) <= 0.0:
                cl["tick"] = 0.3
                for e in world().enemies.query_circle(cl["pos"], float(cl["r"])):
                    if e.alive:
                        _infect(e)
            if float(cl["t"]) >= float(cl["life"]):
                clouds.remove_at(i)
        for i in range(trails.size() - 1, -1, -1):
            var tz: Dictionary = trails[i]
            tz["t"] = float(tz["t"]) + delta
            tz["tick"] = float(tz["tick"]) - delta
            if float(tz["tick"]) <= 0.0:
                tz["tick"] = 0.25
                for e in world().enemies.query_circle(tz["pos"], 18.0):
                    if e.alive and not infected.has(e.uid):
                        _infect(e)
            if float(tz["t"]) >= float(tz["life"]):
                trails.remove_at(i)
        for arr in [relays, strikes]:
            for i in range(arr.size() - 1, -1, -1):
                arr[i]["t"] = float(arr[i]["t"]) + delta
                if float(arr[i]["t"]) >= 0.3:
                    arr.remove_at(i)

    func _cord_hits(area: float) -> void:
        var half: float = float(evo_param("mother_cords", "width", 10.0)) * area
        var tick: float = maxf(0.2, float(p["thread_tick"]))
        var amt: float = float(p["pop_dmg"]) * float(evo_param("mother_cords", "dmg_mult", 0.5)) * player.stat("damage")
        var slow_mult: float = float(evo_param("mother_cords", "slow", 0.6))
        var to: Vector2 = player.global_position + Vector2(0, -8)
        for n in nodes:
            for e in world().enemies.query_segment(n["pos"], to, half * 2.0):
                if not e.alive or e.def.height == 1:
                    continue
                if float(cord_gate.get(e.uid, -9.0)) > anim_t:
                    continue
                cord_gate[e.uid] = anim_t + tick
                world().enemies.damage(e, amt, e.pos - to, 8.0, def.color)
                world().enemies.slow(e, slow_mult, 0.5)

    func _quorum_pulse(area: float) -> void:
        var r: float = float(evo_param("quorum_pulse", "radius", 50.0)) * area
        var amt: float = float(p["pop_dmg"]) * float(evo_param("quorum_pulse", "mult", 0.6)) * player.stat("damage")
        for n in nodes:
            _blast(n["pos"], r, amt, false)
            world().fx.ring(n["pos"], 4.0, r, 0.3, SH_CAP_HI, 3.0)
        pulse_fx = 0.45
        Audio.sfx(def.audio_event, -8.0, 0.9)

    ## The convex hull of the live nodes (empty if fewer than 3 or all in a line).
    func _hull() -> PackedVector2Array:
        var pts := PackedVector2Array()
        for n in nodes:
            pts.append(n["pos"])
        if pts.size() < 3:
            return PackedVector2Array()
        var h: PackedVector2Array = Geometry2D.convex_hull(pts)
        if h.size() > 1 and h[0] == h[h.size() - 1]:
            h.remove_at(h.size() - 1)
        return h if h.size() >= 3 else PackedVector2Array()

    func _fairy_erupt() -> void:
        var hull: PackedVector2Array = _hull()
        if hull.size() < 3:
            return
        var center := Vector2.ZERO
        for v in hull:
            center += v
        center /= float(hull.size())
        var amt: float = float(p["pop_dmg"]) * float(evo_param("fairy_ring", "mult", 3.0)) * player.stat("damage")
        var stun_s: float = float(evo_param("fairy_ring", "stun", 0.8))
        for e in world().enemies.active.duplicate():
            if not e.alive or e.def.height == 1:
                continue
            if Geometry2D.is_point_in_polygon(e.pos, hull):
                world().enemies.damage(e, amt, e.pos - center, 70.0, SH_CAP_HI)
                world().enemies.stun(e, stun_s)
        ring_fx = {"poly": hull, "center": center, "t": 0.0}
        for i in hull.size():
            var a: Vector2 = hull[i]
            var b: Vector2 = hull[(i + 1) % hull.size()]
            var steps: int = clampi(int(a.distance_to(b) / 14.0), 2, 16)
            for s in steps:
                world().fx.emit(a.lerp(b, float(s) / float(steps)), Vector2(randf_range(-10.0, 10.0), randf_range(-70.0, -35.0)), 0.55, 3.0, SH_RED if s % 2 == 0 else SH_WHITE, 1, 2.0)
        Game.shake(2.0)
        Audio.sfx(def.audio_event, -3.0, 0.8)

    ## Mother Hub: is the player standing within reach of a live node?
    func hub_near(area: float = -1.0) -> bool:
        if nodes.is_empty():
            return false
        if area < 0.0:
            area = player.stat("area")
        var r: float = float(evo_param("mother_hub", "radius", 90.0)) * area
        for n in nodes:
            if player.global_position.distance_squared_to(n["pos"]) <= r * r:
                return true
        return false

    func incoming_damage_mult(_amount: float, _source_pos: Vector2, _source: String) -> float:
        if has_evo("mother_hub") and hub_near():
            return 1.0 - float(evo_param("mother_hub", "reduce", 0.2))
        return 1.0

    func _puff(pos: Vector2) -> void:
        var r: float = float(evo_param("puffball_burst", "radius", 45.0)) * player.stat("area")
        clouds.append({"pos": pos, "t": 0.0, "life": float(evo_param("puffball_burst", "life", 2.0)), "tick": 0.0, "r": r})
        if clouds.size() > 10:
            clouds.pop_front()
        world().fx.ring(pos, 4.0, r, 0.3, SH_WHITE, 2.0)
        for k in 6:
            world().fx.emit(pos + Vector2(0, -4), Vector2.from_angle(TAU * float(k) / 6.0) * 40.0, 0.5, 4.0, SH_STEM, 1, 3.0)

    func _add_trail(pos: Vector2) -> void:
        trails.append({"pos": pos, "t": 0.0, "life": float(evo_param("spore_trail", "trail_life", 1.5)), "tick": 0.0})
        while trails.size() > int(round(float(evo_param("spore_trail", "max_zones", 12.0)))):
            trails.pop_front()

    ## Cordyceps: an infected host below the HP threshold is steered by the fungus and lashes its neighbours for a few seconds.
    ## Returns true while it is turned (the caller skips the rot damage so the host survives to do it).
    func _cordyceps_step(e, r: Dictionary, delta: float) -> bool:
        var cord: float = float(r.get("cord", 0.0))
        if cord <= 0.0:
            if bool(r.get("cord_done", false)) or float(e.def.boss_time) > 0.0:
                return false
            if e.hp > e.max_hp * float(evo_param("cordyceps", "hp_frac", 0.4)):
                return false
            r["cord_done"] = true
            r["cord_tick"] = 0.0
            cord = float(evo_param("cordyceps", "duration", 3.0))
            for k in 6:
                world().fx.emit(e.pos + Vector2(0, -10), Vector2.from_angle(TAU * float(k) / 6.0) * 30.0 + Vector2(0, -20), 0.5, 3.0, SH_RED, 1, 2.0)
        cord -= delta
        r["cord"] = cord
        r["left"] = maxf(float(r["left"]), cord + 0.5)
        world().enemies.slow(e, 0.5, 0.25)
        r["cord_tick"] = float(r["cord_tick"]) - delta
        if float(r["cord_tick"]) <= 0.0:
            r["cord_tick"] = 0.4
            var amt: float = float(p["spore_dmg"]) * float(evo_param("cordyceps", "dmg_mult", 1.0)) * player.stat("damage")
            for v in world().enemies.query_ground_circle(e.pos, 38.0):
                if v == e or not v.alive:
                    continue
                world().enemies.damage(v, amt, v.pos - e.pos, 40.0, def.color)
                _infect(v)
                strikes.append({"a": e.pos, "b": v.pos, "t": 0.0})
            while strikes.size() > 24:
                strikes.pop_front()
        return cord > 0.0

    ## Nutrient Relay (called by the Saprotroph passive when a bloom is absorbed): every node pulses once and lives a little longer.
    func relay_pulse(mult: float, refresh: float) -> void:
        for n in nodes:
            n["age"] = maxf(0.0, float(n["age"]) - refresh)
            n["t"] = maxf(0.3, float(n["t"]) - refresh)
            if anim_t >= float(n.get("pulse_cd", 0.0)):
                n["pulse_cd"] = anim_t + 0.2
                _blast(n["pos"], float(n["r"]), float(p["pop_dmg"]) * mult * player.stat("damage"), false)
                world().fx.ring(n["pos"], 4.0, float(n["r"]), 0.25, SH_STEM, 2.0)
                relays.append({"to": n["pos"], "t": 0.0})
        while relays.size() > 16:
            relays.pop_front()

    func _nearest_ground(from: Vector2, rng: float) -> EnemyManager.E:
        var best: EnemyManager.E = null
        var best_d: float = rng * rng
        for e in world().enemies.active:
            if not e.alive or e.def.height == 1:
                continue
            var d: float = from.distance_squared_to(e.pos)
            if d <= best_d:
                best_d = d
                best = e
        return best

    func _blast(center: Vector2, radius: float, amount: float, ground_only: bool) -> Array:
        var hit: Array = []
        var targets: Array = world().enemies.query_ground_circle(center, radius) if ground_only else world().enemies.query_circle(center, radius)
        for e in targets:
            if not e.alive:
                continue
            world().enemies.damage(e, amount, e.pos - center, 60.0, def.color)
            hit.append(e)
        return hit

    func draw_overlay(c: Node2D) -> void:
        # Pixel-snapped, non-antialiased, in the node mushroom's palette (cap red, spot white, cream/olive stem).
        var origin: Vector2 = player.global_position
        var edge_w: float = float(maxi(3, int(round(float(p["thread_half_width"]) * 0.4))))   # fused links draw a little thicker
        if not evo_ids.is_empty():
            _draw_evos_ground(c, origin)
        for seg in threads:
            var a: Vector2 = (seg[0] as Vector2).round() - origin
            var b: Vector2 = (seg[1] as Vector2).round() - origin
            # a cord like the mushroom's stem: olive edge, cream core
            c.draw_line(a, b, Color(SH_STEM_DARK, 0.9), edge_w, false)
            c.draw_line(a, b, Color(SH_STEM, 0.95), edge_w - 2.0, false)
            # spore beads crawl along the cord, alternating cap red and spot white
            var seg_len: float = a.distance_to(b)
            if seg_len > 28.0:
                var dir: Vector2 = (b - a) / seg_len
                for k in int(seg_len / 18.0):
                    var dist: float = fposmod(anim_t * 14.0 + float(k) * 18.0, seg_len)
                    if dist < 10.0 or dist > seg_len - 10.0:
                        continue
                    var bp: Vector2 = (a + dir * dist).round()
                    c.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(3, 3)), SH_RED if k % 2 == 0 else SH_WHITE)
        for s in spores:
            # a spore: a round 5px white rim (a plus of two rects, corners clipped) around a red 3x3 heart
            var sp: Vector2 = (s["pos"] as Vector2).round() - origin
            c.draw_rect(Rect2(sp - Vector2(2, 1), Vector2(5, 3)), SH_WHITE)
            c.draw_rect(Rect2(sp - Vector2(1, 2), Vector2(3, 5)), SH_WHITE)
            c.draw_rect(Rect2(sp - Vector2(1, 1), Vector2(3, 3)), SH_RED)
        if t > 0.0 and float(p["cooldown"]) > 0.0:
            var k: float = 1.0 - t / maxf(maxf(0.2, float(p["cooldown"]) * cd()), 0.01)
            var a1: float = -PI * 0.5 + TAU * clampf(k, 0.0, 1.0)
            c.draw_arc(Vector2(0, -16), 19.0, -PI * 0.5, a1, 28, Color(SH_STEM, 0.95), 2.0, false)
            c.draw_rect(Rect2((Vector2(0, -16) + Vector2.from_angle(a1) * 19.0).round() - Vector2(1, 1), Vector2(3, 3)), SH_RED)   # red cap at the leading end
        if not evo_ids.is_empty():
            _draw_evos_over(c, origin)

    # ---- evolution visuals: all pixel-snapped, mushroom palette ----
    func _shroom(c: Node2D, base: Vector2, s: float, alpha: float) -> void:
        # a tiny pixel mushroom standing on `base`: cream stem, red cap with a white fleck
        var h: float = maxf(1.0, round(5.0 * s))
        var w: float = maxf(3.0, round(7.0 * s))
        c.draw_rect(Rect2(base + Vector2(-1, -h), Vector2(2, h)), Color(SH_STEM, alpha))
        c.draw_rect(Rect2(base + Vector2(-round(w * 0.5), -h - 3.0), Vector2(w, 3.0)), Color(SH_RED, alpha))
        c.draw_rect(Rect2(base + Vector2(-round(w * 0.5) + 1.0, -h - 2.0), Vector2(2, 1)), Color(SH_WHITE, alpha))

    func _draw_cord(c: Node2D, a: Vector2, b: Vector2, w: float) -> void:
        var d: Vector2 = b - a
        var span: float = d.length()
        if span < 6.0:
            return
        var perp := Vector2(-d.y, d.x) / span
        var segs: int = clampi(int(span / 10.0), 3, 40)
        var pts := PackedVector2Array()
        for i in segs + 1:
            var f: float = float(i) / float(segs)
            pts.append((a + d * f + perp * sin(f * 9.0 - anim_t * 3.0) * 2.5 * sin(f * PI)).round())
        c.draw_polyline(pts, Color(SH_STEM_DARK, 0.95), w + 2.0, false)
        c.draw_polyline(pts, Color(SH_STEM, 0.95), w, false)
        var beads: int = int(span / 16.0)
        for k in beads:
            var f2: float = fposmod(anim_t * 0.9 + float(k) / float(maxi(1, beads)), 1.0)
            var bp: Vector2 = pts[clampi(int(f2 * float(segs)), 0, segs)]
            c.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(3, 3)), SH_RED if k % 2 == 0 else SH_WHITE)

    func _local_poly(poly: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
        var out := PackedVector2Array()
        for v in poly:
            out.append(v.round() - origin)
        return out

    func _draw_evos_ground(c: Node2D, origin: Vector2) -> void:
        var area: float = player.stat("area")
        if has_evo("mother_hub"):
            var hr: float = float(evo_param("mother_hub", "radius", 90.0)) * area
            var al: float = 0.6 if hub_near(area) else 0.3
            for n in nodes:
                var np: Vector2 = (n["pos"] as Vector2).round() - origin
                if al > 0.5:
                    c.draw_circle(np, hr, Color(SH_STEM, 0.05))
                c.draw_arc(np, hr, 0.0, TAU, 48, Color(SH_STEM, al * 0.5), 1.0, false)
                for k in 16:
                    var ang: float = anim_t * 0.4 + TAU * float(k) / 16.0
                    var pt: Vector2 = (np + Vector2.from_angle(ang) * hr).round()
                    c.draw_rect(Rect2(pt - Vector2(1, 1), Vector2(2, 2)), Color(SH_RED if k % 4 == 0 else SH_STEM, al))
                    if k % 2 == 0:
                        c.draw_line(pt, (np + Vector2.from_angle(ang) * hr * 0.78).round(), Color(SH_STEM_DARK, al * 0.8), 1.0, false)
        if has_evo("mother_cords"):
            var wc: float = maxf(4.0, float(evo_param("mother_cords", "width", 10.0)) * 0.6)
            for n in nodes:
                _draw_cord(c, (n["pos"] as Vector2).round() - origin, Vector2(0, -8), wc)
        if has_evo("fairy_ring"):
            var hull: PackedVector2Array = _hull()
            if hull.size() >= 3:
                var loc: PackedVector2Array = _local_poly(hull, origin)
                var k: float = clampf(ring_charge / maxf(0.1, float(evo_param("fairy_ring", "every", 10.0))), 0.0, 1.0)
                c.draw_colored_polygon(loc, Color(SH_RED, 0.03 + 0.09 * k))
                for i in loc.size():
                    var a: Vector2 = loc[i]
                    var b: Vector2 = loc[(i + 1) % loc.size()]
                    var dots: int = maxi(2, int(a.distance_to(b) / 12.0))
                    for s in dots:
                        var pt: Vector2 = a.lerp(b, float(s) / float(dots)).round()
                        c.draw_rect(Rect2(pt - Vector2(1, 1), Vector2(2, 2)), Color(SH_WHITE if s % 2 == 0 else SH_RED, 0.3 + 0.6 * k))
            if not ring_fx.is_empty():
                var ft: float = float(ring_fx["t"])
                var fall: float = clampf(1.0 - ft / 0.8, 0.0, 1.0)
                var rpoly: PackedVector2Array = _local_poly(ring_fx["poly"], origin)
                c.draw_colored_polygon(rpoly, Color(SH_WHITE if ft < 0.12 else SH_CAP_HI, 0.55 * fall))
                var grow: float = clampf(ft / 0.15, 0.0, 1.0)
                for i in rpoly.size():
                    var a: Vector2 = rpoly[i]
                    var b: Vector2 = rpoly[(i + 1) % rpoly.size()]
                    c.draw_line(a, b, Color(SH_WHITE, fall), 2.0, false)
                    var ms: int = maxi(2, int(a.distance_to(b) / 18.0))
                    for s in ms:
                        _shroom(c, a.lerp(b, (float(s) + 0.5) / float(ms)).round(), 1.0 * grow, fall)
                var ctr: Vector2 = (ring_fx["center"] as Vector2).round() - origin
                c.draw_circle(ctr, 10.0 * grow * fall + 2.0, Color(SH_WHITE, 0.7 * fall))
        for cl in clouds:
            var cp: Vector2 = (cl["pos"] as Vector2).round() - origin
            var cr: float = float(cl["r"])
            var fl: float = float(cl["t"]) / maxf(0.01, float(cl["life"]))
            var ca: float = clampf((1.0 - fl) * 1.6, 0.0, 1.0)
            c.draw_circle(cp, cr, Color(SH_WHITE, 0.06 * ca))
            c.draw_arc(cp, cr, 0.0, TAU, 32, Color(SH_STEM, 0.4 * ca), 1.0, false)
            for k in 9:
                var ang: float = anim_t * 0.6 + TAU * float(k) / 9.0
                var rr: float = cr * (0.25 + 0.55 * fposmod(float(k) * 0.381, 1.0))
                var pp: Vector2 = (cp + Vector2.from_angle(ang) * rr).round()
                var sz: float = 4.0 + float(k % 3) * 2.0
                c.draw_rect(Rect2(pp - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(SH_STEM, 0.45 * ca))
                c.draw_rect(Rect2(pp - Vector2(1, 1), Vector2(2, 2)), Color(SH_RED if k % 2 == 0 else SH_WHITE, 0.9 * ca))
        for tz in trails:
            var tp: Vector2 = (tz["pos"] as Vector2).round() - origin
            var ta: float = clampf(1.0 - float(tz["t"]) / maxf(0.01, float(tz["life"])), 0.0, 1.0)
            c.draw_rect(Rect2(tp - Vector2(3, 3), Vector2(6, 6)), Color(SH_STEM, 0.25 * ta))
            c.draw_rect(Rect2(tp - Vector2(1, 1), Vector2(3, 3)), Color(SH_WHITE, 0.9 * ta))
            c.draw_rect(Rect2(tp + Vector2(2, -3), Vector2(2, 2)), Color(SH_RED, 0.9 * ta))
            c.draw_rect(Rect2(tp + Vector2(-4, 1), Vector2(2, 2)), Color(SH_RED, 0.9 * ta))

    func _draw_evos_over(c: Node2D, origin: Vector2) -> void:
        if pulse_fx > 0.0 and nodes.size() >= 3:
            # the quorum: nodes linked in a ring, lit for a moment after each pulse
            var order: Array = []
            var mid := Vector2.ZERO
            for n in nodes:
                mid += n["pos"]
            mid /= float(nodes.size())
            for n in nodes:
                order.append(n["pos"])
            order.sort_custom(func(a, b): return (a - mid).angle() < (b - mid).angle())
            var qa: float = clampf(pulse_fx / 0.45, 0.0, 1.0)
            for i in order.size():
                var a: Vector2 = (order[i] as Vector2).round() - origin
                var b: Vector2 = (order[(i + 1) % order.size()] as Vector2).round() - origin
                c.draw_line(a, b, Color(SH_WHITE, qa), 3.0, false)
                c.draw_line(a, b, Color(SH_RED, qa), 1.0, false)
        for rl in relays:
            var ra: float = clampf(1.0 - float(rl["t"]) / 0.3, 0.0, 1.0)
            var from_p := Vector2(0, -8)
            var to_p: Vector2 = (rl["to"] as Vector2).round() - origin
            var head: Vector2 = from_p.lerp(to_p, clampf(float(rl["t"]) / 0.2, 0.0, 1.0)).round()
            c.draw_line(from_p, head, Color(SH_STEM, 0.8 * ra), 2.0, false)
            c.draw_rect(Rect2(head - Vector2(2, 2), Vector2(4, 4)), Color(SH_WHITE, ra))
        for r in infected.values():
            if float(r.get("cord", 0.0)) <= 0.0:
                continue
            var he = r["e"]
            if he == null or not is_instance_valid(he) or not he.alive:
                continue
            _shroom(c, (he.pos as Vector2).round() + Vector2(0, -22) - origin, 1.0 + 0.1 * sin(anim_t * 12.0), 1.0)
        for st in strikes:
            var sa: float = clampf(1.0 - float(st["t"]) / 0.3, 0.0, 1.0)
            var sp0: Vector2 = (st["a"] as Vector2).round() + Vector2(0, -14) - origin
            var sp1: Vector2 = (st["b"] as Vector2).round() + Vector2(0, -10) - origin
            c.draw_line(sp0, sp1, Color(SH_RED, sa), 3.0, false)
            c.draw_line(sp0, sp1, Color(SH_WHITE, sa), 1.0, false)

    func hud_line() -> String:
        return "N%d S%d I%d" % [nodes.size(), spores.size(), infected.size()]


# =============================================================================================== Jack
## Hurled Pumpkin: lobbed artillery. Aims at the nearest enemy (with a little lead), flies a visible arc with a ground shadow and a
## landing ring, cannot touch anything in flight, and bursts where it comes down. `radius` is the blast radius.
## Evolutions (all inline): seeking_seeds / pumpkin_patch (branch a, Lv 8), trick_or_treat / murder_of_crows (a, Lv 16),
## rolling_gourd / lantern_lure (b, Lv 8), colossal_gourd / rotten_pulp (b, Lv 16).
class PumpkinLob extends Ability:
    const FLIGHT := 0.75
    var reload_t := 0.8
    var reload_total := 2.6
    var throws := 0
    var tex_plain: Texture2D
    var tex_grin: Texture2D
    var patches: Array = []      # pumpkin_patch: decals {pos, t, life, shoot}
    var rollers: Array = []      # rolling_gourd
    var lanterns: Array = []     # lantern_lure
    var pools: Array = []        # rotten_pulp decals
    var crows: Array = []        # murder_of_crows
    var crow_t := 5.0

    func on_ready() -> void:
        tex_plain = DB.texture("res://art/extras/jack_pumpkin_proj.png")
        tex_grin = DB.texture("res://art/extras/jack_pumpkin_grin_proj.png")

    func update(delta: float) -> void:
        _step_patches(delta)
        _step_rollers(delta)
        _step_lanterns(delta)
        _step_pools(delta)
        if has_evo("murder_of_crows"):
            _step_crows(delta)
        reload_t -= delta * maxf(0.25, player.reload_mult)
        if reload_t > 0.0:
            return
        var tgt: EnemyManager.E = player.target()
        if tgt == null or not tgt.alive or tgt.pos.distance_to(player.global_position) > float(p["range"]):
            return
        _throw(tgt)
        reload_total = float(p["reload_time"]) * cd()
        reload_t = reload_total

    ## ---- the throw ---------------------------------------------------------------------------
    func _throw(tgt: EnemyManager.E) -> void:
        throws += 1
        var kind := "normal"
        if has_evo("colossal_gourd") and throws % int(evo_param("colossal_gourd", "every", 5)) == 0:
            kind = "colossal"
        elif has_evo("trick_or_treat") and throws % int(evo_param("trick_or_treat", "every", 3)) == 0:
            kind = "mystery"
        var n: int = player.scaled_count(int(p["count"]))
        var flight := FLIGHT * (1.25 if kind == "colossal" else 1.0)
        var aim: Vector2 = tgt.pos + tgt.vel * flight * 0.9
        var rng := float(p["range"])
        var off: Vector2 = aim - player.global_position
        if off.length() > rng:
            aim = player.global_position + off.normalized() * rng
        var dir: Vector2 = (aim - player.global_position).normalized()
        var radius: float = float(p["radius"]) * player.stat("area")
        var amount: float = dmg()
        var scale := 1.0
        if kind == "colossal":
            radius = minf(radius * float(evo_param("colossal_gourd", "radius_mult", 2.0)), 150.0)
            amount *= float(evo_param("colossal_gourd", "dmg_mult", 3.0))
            scale = 2.4
        for i in n:
            var spot: Vector2 = aim if i == 0 else aim + Vector2.from_angle(randf() * TAU) * randf_range(26.0, 54.0)
            var from: Vector2 = player.fire_origin(i, dir)
            var dist: float = from.distance_to(spot)
            var tex: Texture2D = tex_grin if (has_evo("lantern_lure") or (kind == "mystery" and i == 0)) else tex_plain
            var l = world().projectiles.launch_lob(from, spot, flight, clampf(34.0 + dist * 0.28, 44.0, 100.0) * (1.3 if kind == "colossal" else 1.0), radius, tex, Callable(self, "_land"))
            l.scale = scale if i == 0 else 1.0
            l.glow = 0.7 if tex == tex_grin else 0.0
            l.tell = i == 0 and kind != "normal"
            l.spin = randf_range(7.0, 11.0) * (1.0 if randf() < 0.5 else -1.0)
            l.color = Color(0.8, 0.5, 1.0) if (kind == "mystery" and i == 0) else Color(1.0, 0.55, 0.2)
            l.data = {"i": i, "dmg": amount if i == 0 else dmg(), "kind": kind if i == 0 else "normal", "dir": dir}
        world().fx.muzzle(player.fire_origin(0, dir), dir, Color(1.0, 0.6, 0.2), AbilityArt.weapon_muzzle_skin(def))
        Audio.sfx("hand_cannon", -9.0, 1.4)

    func _land(l) -> void:
        var d: Dictionary = l.data
        var pos: Vector2 = l.to
        var r: float = l.radius
        var amount: float = float(d["dmg"])
        var kind := String(d["kind"])
        if has_evo("lantern_lure") and kind != "colossal":
            _plant_lantern(pos, r, amount, d)
            return
        if kind == "mystery":
            _mystery(pos, r, amount, d)
        else:
            _explode(pos, r, amount, Color(1.0, 0.55, 0.2), int(d["i"]), 1.6 if kind == "colossal" else 1.0)
        _seeds(pos, amount)
        _after_land(pos, r, d)

    func _explode(pos: Vector2, r: float, amount: float, col: Color, idx: int, shake_mult: float = 1.0) -> void:
        var fx = world().fx
        fx.ring(pos, 8.0, r, 0.3, col, 4.0)
        fx.explosion(pos, r)
        fx.hit_sparks(pos, Vector2.UP, col, 12)
        for k in int(clampf(r * 0.25, 8.0, 36.0)):
            var a: float = randf() * TAU
            fx.emit(pos, Vector2.from_angle(a) * randf_range(50.0, 70.0 + r * 1.6), randf_range(0.4, 0.8), randf_range(3.0, 5.0), Color(1.0, 0.5, 0.1) if k % 3 != 0 else Color(0.7, 0.4, 0.2), 0, 2.2, 240.0, false)
        Game.shake(clampf(r / 14.0, 3.0, 9.0) * shake_mult)
        Audio.sfx("hand_cannon", -3.0, 0.8)
        for e in world().enemies.query_circle(pos, r):
            world().enemies.damage(e, amount, (e.pos - pos).normalized(), 240.0, col, "pumpkin_%d" % idx)

    ## Candy-seed shrapnel (Cluster Harvest). Seeking Seeds bends them toward the nearest enemy.
    func _seeds(pos: Vector2, amount: float) -> void:
        var n := int(p["shrapnel"])
        if n <= 0:
            return
        var seek := has_evo("seeking_seeds")
        for i in n:
            var a: float = TAU * float(i) / float(n) + randf() * 0.5
            var opts := {}
            if seek:
                opts["seek_turn"] = float(evo_param("seeking_seeds", "turn_rate", 3.0)) * 2.2
                opts["seek_range"] = float(evo_param("seeking_seeds", "seek_range", 160.0))
            world().projectiles.fire(ProjectileManager.Kind.SHRAPNEL, pos, Vector2.from_angle(a), 300.0, amount * float(p["shrapnel_damage"]), 3.0, 1, 0.9 if seek else 0.45, Color(1.0, 0.85, 0.4), opts)

    func _after_land(pos: Vector2, r: float, d: Dictionary) -> void:
        if has_evo("pumpkin_patch"):
            _sprout_patch(pos)
        if has_evo("rolling_gourd"):
            _start_roll(pos, d["dir"])
        if has_evo("rotten_pulp"):
            _make_pool(pos, r)

    ## ---- Trick or Treat -----------------------------------------------------------------------
    func _mystery(pos: Vector2, r: float, amount: float, d: Dictionary) -> void:
        var fx = world().fx
        var idx := int(d["i"])
        if randf() < float(evo_param("trick_or_treat", "treat_chance", 0.4)):
            _explode(pos, r, amount * 0.5, Color(1.0, 0.8, 0.3), idx)
            player.heal(player.max_hp * float(evo_param("trick_or_treat", "heal_pct", 0.1)))
            fx.float_text(pos + Vector2(0, -20), "TREAT!", Color(1.0, 0.85, 0.3), 16)
            var cols := [Color(1.0, 0.1, 0.1), Color(1.0, 1.0, 1.0), Color(1.0, 0.85, 0.1), Color(0.55, 0.3, 0.1)]
            for k in 18:
                fx.emit(pos, Vector2.from_angle(randf() * TAU) * randf_range(40.0, 130.0), randf_range(0.5, 0.9), randf_range(2.0, 4.0), cols[k % 4], 0, 2.0, 160.0, false)
            return
        match randi() % 3:
            0:
                _explode(pos, r * 1.25, amount * float(evo_param("trick_or_treat", "blast_mult", 2.0)), Color(1.0, 0.45, 0.15), idx, 1.4)
                fx.float_text(pos + Vector2(0, -20), "BOOM!", Color(1.0, 0.55, 0.2), 16)
            1:
                _explode(pos, r, amount, Color(0.75, 0.4, 1.0), idx)
                fx.float_text(pos + Vector2(0, -20), "HEX!", Color(0.8, 0.5, 1.0), 16)
                fx.ring(pos, 10.0, r * 1.25, 0.5, Color(0.7, 0.35, 1.0), 3.0)
                for e in world().enemies.query_circle(pos, r * 1.25):
                    world().enemies.mark(e, "vulnerable", 5.0, "hex_pumpkin", {"taken": 1.2})
            _:
                _explode(pos, r, amount, Color(0.6, 0.3, 0.9), idx)
                fx.float_text(pos + Vector2(0, -20), "BATS!", Color(0.7, 0.45, 1.0), 16)
                for k in 6:
                    var a: float = TAU * float(k) / 6.0 + randf() * 0.4
                    world().projectiles.fire(ProjectileManager.Kind.SHRAPNEL, pos, Vector2.from_angle(a), 230.0, amount * 0.6, 3.5, 2, 1.5, Color(0.65, 0.35, 0.95), {"seek_turn": 5.0, "seek_range": 220.0})
                    fx.emit(pos, Vector2.from_angle(a) * 70.0, 0.5, 4.0, Color(0.2, 0.1, 0.3), 0, 2.0, 0.0, false)

    ## ---- Pumpkin Patch ------------------------------------------------------------------------
    func _sprout_patch(pos: Vector2) -> void:
        while patches.size() >= int(evo_param("pumpkin_patch", "max_patches", 3)):
            var old: Dictionary = patches.pop_front()
            old["dead"] = true
        var d := {"kind": "patch", "pos": pos + Vector2(0, 2), "t": 0.0, "dead": false, "life": float(evo_param("pumpkin_patch", "life", 6.0)), "shoot": 0.6}
        patches.append(d)
        world().add_decal(d)
        world().fx.ring(pos, 4.0, 22.0, 0.3, Color(0.5, 0.9, 0.3), 2.0)

    func _step_patches(delta: float) -> void:
        for i in range(patches.size() - 1, -1, -1):
            var d: Dictionary = patches[i]
            d["t"] = float(d["t"]) + delta
            if float(d["t"]) >= float(d["life"]):
                d["dead"] = true
                world().fx.emit(d["pos"], Vector2(0, -30), 0.4, 5.0, Color(0.9, 0.5, 0.15), 0, 2.0, 120.0, false)
                patches.remove_at(i)
                continue
            d["shoot"] = float(d["shoot"]) - delta
            if float(d["shoot"]) <= 0.0:
                var at: Vector2 = d["pos"]
                var e: EnemyManager.E = world().enemies.nearest(at, 230.0)
                if e != null:
                    d["shoot"] = float(evo_param("pumpkin_patch", "seed_interval", 1.0))
                    var dir: Vector2 = (e.pos - at).normalized()
                    world().projectiles.fire(ProjectileManager.Kind.SHRAPNEL, at + Vector2(0, -8), dir, 320.0, dmg() * float(evo_param("pumpkin_patch", "seed_mult", 0.4)), 3.0, 1, 0.8, Color(1.0, 0.85, 0.4))
                    world().fx.emit(at + Vector2(0, -8), dir * 60.0, 0.25, 3.0, Color(1.0, 0.9, 0.5), 0, 3.0, 0.0, true)
                else:
                    d["shoot"] = 0.25

    ## ---- Rolling Gourd ------------------------------------------------------------------------
    func _start_roll(pos: Vector2, dir: Vector2) -> void:
        while rollers.size() >= 4:
            rollers.pop_front()
        rollers.append({"pos": pos, "dir": dir, "t": 0.0, "life": float(evo_param("rolling_gourd", "roll_time", 2.5)), "ang": 0.0, "gate": {}, "dust": 0.0})

    func _step_rollers(delta: float) -> void:
        var rehit := float(evo_param("rolling_gourd", "rehit", 0.5))
        for i in range(rollers.size() - 1, -1, -1):
            var ro: Dictionary = rollers[i]
            ro["t"] = float(ro["t"]) + delta
            var life: float = ro["life"]
            var t: float = ro["t"]
            if t >= life:
                world().fx.emit(ro["pos"], Vector2(0, -20), 0.3, 5.0, Color(0.9, 0.5, 0.15), 0, 2.0, 100.0, false)
                rollers.remove_at(i)
                continue
            var speed: float = float(evo_param("rolling_gourd", "roll_speed", 140.0)) * clampf((life - t) / 0.5, 0.2, 1.0)
            ro["pos"] = (ro["pos"] as Vector2) + (ro["dir"] as Vector2) * speed * delta
            ro["ang"] = float(ro["ang"]) + speed * delta / 9.0
            ro["dust"] = float(ro["dust"]) - delta
            if float(ro["dust"]) <= 0.0:
                ro["dust"] = 0.07
                world().fx.emit(ro["pos"] + Vector2(0, 4), Vector2(randf_range(-12.0, 12.0), -8.0), 0.35, 3.0, Color(0.55, 0.45, 0.4, 0.7), 0, 3.0, 0.0, false)
            var gate: Dictionary = ro["gate"]
            for e in world().enemies.query_ground_circle(ro["pos"], 16.0):
                if float(gate.get(e.uid, -1.0)) > t:
                    continue
                gate[e.uid] = t + rehit
                world().enemies.damage(e, dmg(0.4), (e.pos - (ro["pos"] as Vector2)).normalized() + (ro["dir"] as Vector2), 110.0, Color(1.0, 0.55, 0.2), "roll_%d" % (i % 4))
                world().fx.hit_sparks(e.pos, ro["dir"], Color(1.0, 0.6, 0.2), 4)

    ## ---- Lantern Lure -------------------------------------------------------------------------
    func _plant_lantern(pos: Vector2, r: float, amount: float, d: Dictionary) -> void:
        lanterns.append({"pos": pos, "t": 0.0, "life": float(evo_param("lantern_lure", "lure_time", 1.5)), "r": r, "dmg": amount * float(evo_param("lantern_lure", "blast_mult", 1.3)), "i": int(d["i"]), "tick": 0.0, "dir": d["dir"]})
        world().fx.ring(pos, 6.0, 30.0, 0.3, Color(1.0, 0.85, 0.3), 3.0)

    func _step_lanterns(delta: float) -> void:
        var reach := float(evo_param("lantern_lure", "lure_range", 220.0))
        var pull := float(evo_param("lantern_lure", "pull_px", 60.0))
        for i in range(lanterns.size() - 1, -1, -1):
            var la: Dictionary = lanterns[i]
            la["t"] = float(la["t"]) + delta
            la["tick"] = float(la["tick"]) - delta
            if float(la["tick"]) <= 0.0:
                la["tick"] = 0.1
                for e in world().enemies.query_circle(la["pos"], reach):
                    world().enemies.pull(e, la["pos"], reach, pull)
            if float(la["t"]) >= float(la["life"]):
                lanterns.remove_at(i)
                var dd := {"dir": la["dir"]}
                _explode(la["pos"], float(la["r"]), float(la["dmg"]), Color(1.0, 0.75, 0.2), int(la["i"]), 1.2)
                _seeds(la["pos"], float(la["dmg"]))
                _after_land(la["pos"], float(la["r"]), dd)

    ## ---- Rotten Pulp --------------------------------------------------------------------------
    func _make_pool(pos: Vector2, r: float) -> void:
        while pools.size() >= 4:
            var old: Dictionary = pools.pop_front()
            old["dead"] = true
        var d := {"kind": "pulp", "pos": pos, "t": 0.0, "dead": false, "r": r * float(evo_param("rotten_pulp", "radius_mult", 1.0)), "life": float(evo_param("rotten_pulp", "life", 5.0)), "tick": 0.0}
        pools.append(d)
        world().add_decal(d)

    func _step_pools(delta: float) -> void:
        for i in range(pools.size() - 1, -1, -1):
            var d: Dictionary = pools[i]
            d["t"] = float(d["t"]) + delta
            if float(d["t"]) >= float(d["life"]):
                d["dead"] = true
                pools.remove_at(i)
                continue
            d["tick"] = float(d["tick"]) - delta
            if float(d["tick"]) <= 0.0:
                d["tick"] = 0.15
                for e in world().enemies.query_ground_circle(d["pos"], float(d["r"])):
                    world().enemies.slow(e, float(evo_param("rotten_pulp", "slow", 0.6)), 0.35)
                    world().enemies.mark(e, "vulnerable", 0.35, "pulp", {"taken": float(evo_param("rotten_pulp", "taken", 1.2))})

    ## ---- Murder of Crows ----------------------------------------------------------------------
    func _step_crows(delta: float) -> void:
        crow_t -= delta
        if crow_t <= 0.0:
            crow_t = float(evo_param("murder_of_crows", "every", 12.0))
            _summon_crows()
        for i in range(crows.size() - 1, -1, -1):
            var c: Dictionary = crows[i]
            c["t"] = float(c["t"]) + delta
            match int(c["state"]):
                0:
                    c["wait"] = float(c["wait"]) - delta
                    if float(c["wait"]) <= 0.0:
                        c["state"] = 1
                1:
                    var e: EnemyManager.E = _crow_target(c)
                    if e == null:
                        c["state"] = 2
                        c["t"] = 0.0
                        continue
                    var goal: Vector2 = e.pos + Vector2(0, -8)
                    var to: Vector2 = goal - (c["pos"] as Vector2)
                    var step: float = 430.0 * delta
                    if to.length() <= step + 6.0:
                        c["pos"] = goal
                        world().enemies.damage(e, dmg(float(evo_param("murder_of_crows", "mult", 0.5))), Vector2(0, 1), 40.0, Color(0.6, 0.35, 0.9), "crow_%d" % (i % 6))
                        world().enemies.mark(e, "vulnerable", float(evo_param("murder_of_crows", "mark_time", 4.0)), "crow", {"taken": float(evo_param("murder_of_crows", "taken", 1.15))})
                        world().fx.hit_sparks(e.pos, Vector2.UP, Color(0.55, 0.3, 0.8), 5)
                        for k in 4:
                            world().fx.emit(e.pos, Vector2(randf_range(-40.0, 40.0), randf_range(-60.0, -10.0)), 0.45, 2.0, Color(0.1, 0.07, 0.14), 0, 2.0, 120.0, false)
                        Audio.sfx("goblin_hit", -10.0, 1.5)
                        c["state"] = 2
                        c["t"] = 0.0
                    else:
                        c["pos"] = (c["pos"] as Vector2) + to.normalized() * step
                        c["face"] = signf(to.x) if absf(to.x) > 0.5 else float(c["face"])
                _:
                    c["pos"] = (c["pos"] as Vector2) + Vector2(float(c["side"]) * 150.0, -230.0) * delta
                    if float(c["t"]) > 0.8:
                        crows.remove_at(i)

    func _crow_target(c: Dictionary) -> EnemyManager.E:
        var e: EnemyManager.E = c.get("tgt")
        if e != null and e.alive and e.uid == int(c["uid"]):
            return e
        var nx: EnemyManager.E = world().enemies.nearest(c["pos"], 260.0)
        if nx != null:
            c["tgt"] = nx
            c["uid"] = nx.uid
        return nx

    func _summon_crows() -> void:
        var near: Array = world().enemies.query_circle(player.global_position, 300.0)
        if near.is_empty():
            crow_t = 1.5
            return
        near.sort_custom(func(a, b): return a.max_hp > b.max_hp)
        var targets: Array = near.slice(0, 3)
        var n := int(evo_param("murder_of_crows", "crows", 6))
        for k in n:
            var tg: EnemyManager.E = targets[k % targets.size()]
            var side := -1.0 if k % 2 == 0 else 1.0
            crows.append({"pos": tg.pos + Vector2(side * randf_range(60.0, 130.0), -200.0), "tgt": tg, "uid": tg.uid, "state": 0, "wait": float(k) * 0.16, "t": 0.0, "side": side, "face": -side})
        world().fx.float_text(player.global_position + Vector2(0, -34), "CAW!", Color(0.7, 0.5, 0.95), 14)
        Audio.sfx("goblin_hit", -8.0, 0.5)

    ## ---- drawing ------------------------------------------------------------------------------
    func draw_overlay(c: Node2D) -> void:
        var o: Vector2 = player.global_position
        for la in lanterns:
            var at: Vector2 = (la["pos"] as Vector2) - o
            var k: float = float(la["t"]) / float(la["life"])
            var fl: float = 0.7 + 0.3 * sin(float(la["t"]) * 26.0)
            var reach := float(evo_param("lantern_lure", "lure_range", 220.0))
            c.draw_arc(at, reach * (1.0 - k * 0.6), 0.0, TAU, 56, Color(1.0, 0.8, 0.3, 0.16 + 0.2 * k), 1.5)
            for s in 8:
                var a: float = TAU * float(s) / 8.0 + float(la["t"]) * 0.6
                var rr: float = reach * (1.0 - fposmod(float(la["t"]) * 1.6 + float(s) * 0.125, 1.0) * 0.8)
                c.draw_rect(Rect2((at + Vector2.from_angle(a) * rr).round(), Vector2(2, 2)), Color(1.0, 0.85, 0.35, 0.55))
            c.draw_circle(at + Vector2(0, -6), (16.0 + 8.0 * k) * fl, Color(1.0, 0.72, 0.18, 0.16))
            c.draw_circle(at + Vector2(0, -6), 9.0 * fl, Color(1.0, 0.85, 0.3, 0.22))
            if tex_grin != null:
                c.draw_texture((tex_grin), (at + Vector2(-12, -18)).round())
        for ro in rollers:
            var at2: Vector2 = (ro["pos"] as Vector2) - o
            c.draw_set_transform(at2 + Vector2(0, 5), 0.0, Vector2(1.0, 0.45))
            c.draw_circle(Vector2.ZERO, 9.0, Color(0, 0, 0, 0.32))
            c.draw_set_transform(at2 + Vector2(0, -4), roundf(float(ro["ang"]) / (PI / 4.0)) * (PI / 4.0), Vector2.ONE)
            if tex_plain != null:
                c.draw_texture(tex_plain, Vector2(-12, -12))
            c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        for cr in crows:
            if int(cr["state"]) == 0:
                continue
            _draw_crow(c, (cr["pos"] as Vector2) - o, float(cr["face"]), float(cr["t"]))

    ## a pixel crow silhouette, two flap frames, facing `face`
    func _draw_crow(c: Node2D, at: Vector2, face: float, t: float) -> void:
        var f: float = 1.0 if face >= 0.0 else -1.0
        var ink := Color(0.09, 0.06, 0.14)
        var hi := Color(0.3, 0.22, 0.45)
        var b: Vector2 = at.round()
        # every rect is given for a crow facing right and mirrored when it faces left
        var rects: Array = [
            [-5, -2, 9, 5, ink], [-9, -1, 4, 3, ink], [4, -5, 5, 5, ink], [9, -3, 3, 2, Color(1.0, 0.6, 0.15)],
            [7, -4, 1, 1, Color(0.95, 0.95, 1.0)], [-3, 0, 5, 1, hi],
        ]
        if int(t * 14.0) % 2 == 0:
            rects.append_array([[-5, -10, 5, 8, ink], [0, -9, 5, 7, ink], [-4, -9, 2, 4, hi]])
        else:
            rects.append_array([[-11, 1, 9, 3, ink], [-1, 1, 9, 3, ink], [-9, 1, 4, 1, hi]])
        for r in rects:
            var rx: float = float(r[0])
            var rw: float = float(r[2])
            c.draw_rect(Rect2(b + Vector2(rx if f > 0.0 else -rx - rw, float(r[1])), Vector2(rw, float(r[3]))), r[4])

    func hud_line() -> String:
        return "READY" if reload_t <= 0.0 else "RELOAD"


# =============================================================================================== Rare chest pickup: Shamir's Tooth (flicker_strike)
# Every cooldown, teleports the player to the toughest enemies in range (top HP,
# up to count), stabs each for heavy damage, then snaps back to the start.
# Covered by player.invuln for the whole sequence; damage flows through the
# normal EnemyManager.damage path (kills -> on_kill / coins / XP).
class FlickerStrike extends Ability:
    const SLASH_RADIUS := 52.0
    const SLASH_ARC := 2.6
    var seq_t := 0.0
    var state := 0          # 0 idle, 1 hopping, 2 returning
    var targets: Array = []
    var hop_i := 0
    var hop_t := 0.0
    var origin := Vector2.ZERO

    func on_ready() -> void:
        seq_t = float(p["cooldown"]) * 0.5

    func update(delta: float) -> void:
        if state == 0:
            seq_t -= delta
            if seq_t <= 0.0:
                _begin()
        elif state == 1:
            hop_t -= delta
            if hop_t <= 0.0:
                _hop_next()
        else:
            hop_t -= delta
            if hop_t <= 0.0:
                _return_home()

    func _begin() -> void:
        targets = _pick_targets()
        if targets.is_empty():
            seq_t = float(p["retry_delay"])
            return
        origin = player.global_position
        hop_i = 0
        hop_t = 0.0
        player.invuln = maxf(player.invuln, float(targets.size()) * float(p["hop_interval"]) + float(p["return_delay"]) + 0.2)
        state = 1

    func _hop_next() -> void:
        while hop_i < targets.size():
            var e: EnemyManager.E = targets[hop_i] as EnemyManager.E
            if e != null and e.alive:
                break
            hop_i += 1
        if hop_i >= targets.size():
            state = 2
            hop_t = float(p["return_delay"])
            return
        var tgt: EnemyManager.E = targets[hop_i] as EnemyManager.E
        hop_i += 1
        var from: Vector2 = player.global_position
        var away: Vector2 = from - tgt.pos
        if away.length_squared() > 1.0:
            away = away.normalized()
        else:
            away = Vector2.RIGHT
        player.global_position = tgt.pos + away * float(p["land_offset"])
        var slash_dir: Vector2 = tgt.pos - from
        var ang := 0.0
        if slash_dir.length_squared() > 1.0:
            ang = slash_dir.angle()
        world().fx.slash_arc(tgt.pos, ang, SLASH_RADIUS, SLASH_ARC, def.color)
        world().fx.attack_flourish(player.global_position, tgt.pos - from)
        world().fx.ring(tgt.pos, 4.0, 26.0, 0.22, Color(0.75, 0.92, 1.0), 2.0)
        world().enemies.damage(tgt, dmg(), tgt.pos - from, float(p["knockback"]), def.color)
        Audio.sfx(def.audio_event, -4.0, randf_range(0.95, 1.1))
        hop_t = float(p["hop_interval"])

    func _return_home() -> void:
        var from: Vector2 = player.global_position
        player.global_position = origin
        var back: Vector2 = origin - from
        var ang := 0.0
        if back.length_squared() > 1.0:
            ang = back.angle()
        world().fx.slash_arc(origin, ang, SLASH_RADIUS, SLASH_ARC, def.color)
        world().fx.ring(origin, 8.0, 44.0, 0.3, def.color, 3.0)
        Audio.sfx(def.audio_event, -6.0, 0.9)
        targets.clear()
        state = 0
        seq_t = float(p["cooldown"]) * cd()

    func _pick_targets() -> Array:
        var r: float = float(p["range"])
        var r2: float = r * r
        var center: Vector2 = player.global_position
        var n: int = player.scaled_count(int(p["count"]))
        var found: Array = []
        for e in world().enemies.active:
            if not e.alive:
                continue
            if (e.pos - center).length_squared() <= r2:
                found.append(e)
        found.sort_custom(func(a, b) -> bool: return a.hp > b.hp)
        if found.size() > n:
            found.resize(n)
        return found

    func hud_line() -> String:
        if state != 0:
            return "HUNTING"
        if seq_t <= 0.0:
            return "READY"
        return "%0.1fs" % seq_t


# =============================================================================================== Legendary chest pickup: Shamir (worm_ride)
# Periodically the player bursts out astride a worm: much faster for a few
# seconds while everything touched is shredded. Normal enemies die outright;
# elites and bosses lose a % of max HP per hit. Locked behind a per-weapon
# prerequisite (see Player.is_legendary_unlocked); drawn from the chest only
# once unlocked, at a Luck-scaled capped % per slot.
class WormRide extends Ability:
    const MIN_COOLDOWN := 6.0
    const WORM_SEGS := 11
    const HEAD_R := 24.0
    const TAIL_R := 8.0
    const WORM_COL := Color(0.55, 0.42, 0.62)
    const TOOTH_COL := Color(0.95, 0.93, 0.85)
    var state := 0          # 0 idle, 1 riding
    var seq_t := 0.0        # idle: time to next ride attempt
    var ride_t := 0.0       # riding: time left in the ride
    var sfx_t := 0.0
    var hit_timers: Dictionary = {}

    func on_ready() -> void:
        seq_t = _cooldown() * 0.5

    func update(delta: float) -> void:
        if state == 0:
            seq_t -= delta
            if seq_t <= 0.0:
                if _enemy_within(float(p["trigger_range"])):
                    _begin()
                else:
                    seq_t = float(p["retry_delay"])
            return
        ride_t -= delta
        _tick_shred(delta)
        if ride_t <= 0.0:
            _finish()
            seq_t = _cooldown()

    func _cooldown() -> float:
        return maxf(MIN_COOLDOWN, float(p["cooldown"])) * cd()

    func _begin() -> void:
        state = 1
        ride_t = float(p["duration"])
        hit_timers.clear()
        sfx_t = 0.0
        player.add_buff("shamir_ride", ride_t, {}, {"move_speed": float(p["speed_mult"])})
        world().fx.attack_flourish(player.global_position, player.aim_dir())
        player.invuln = maxf(player.invuln, 0.2)
        world().fx.ring(player.global_position, 8.0, 60.0, 0.35, def.color, 3.0)
        Audio.sfx(def.audio_event, -4.0, 1.0)
        Game.shake(2.0)

    func _finish() -> void:
        player.remove_buff("shamir_ride")
        world().fx.ring(player.global_position, 8.0, 44.0, 0.3, def.color, 3.0)
        Audio.sfx(def.audio_event, -6.0, 0.9)
        hit_timers.clear()
        state = 0

    func _tick_shred(delta: float) -> void:
        for uid in hit_timers.keys():
            var left: float = float(hit_timers[uid]) - delta
            if left <= 0.0:
                hit_timers.erase(uid)
            else:
                hit_timers[uid] = left
        sfx_t -= delta
        var r: float = float(p["shred_radius"])
        var r2: float = r * r
        var center: Vector2 = player.global_position
        var hit_any := false
        for e in world().enemies.active:
            if not e.alive:
                continue
            if (e.pos - center).length_squared() > r2:
                continue
            if hit_timers.has(e.uid):
                continue
            _shred(e, center)
            hit_any = true
        if hit_any and sfx_t <= 0.0:
            Audio.sfx(def.audio_event, -8.0, randf_range(0.95, 1.1))
            sfx_t = 0.15

    func _shred(e, center: Vector2) -> void:
        var col: Color = def.color
        var dir: Vector2 = e.pos - center
        var knock: float = float(p["knockback"])
        if float(e.def.boss_time) > 0.0:
            world().enemies.damage(e, e.max_hp * float(p["boss_pct"]), dir, knock, col)
            hit_timers[e.uid] = float(p["elite_interval"])
        elif e.is_elite:
            world().enemies.damage(e, e.max_hp * float(p["elite_pct"]), dir, knock, col)
            hit_timers[e.uid] = float(p["elite_interval"])
        else:
            world().enemies.damage(e, e.hp * 2.0, dir, knock, col)
            hit_timers[e.uid] = float(p["hit_interval"])

    func _enemy_within(radius: float) -> bool:
        var r2: float = radius * radius
        var center: Vector2 = player.global_position
        for e in world().enemies.active:
            if not e.alive:
                continue
            if (e.pos - center).length_squared() <= r2:
                return true
        return false

    func draw_overlay(c: Node2D) -> void:
        if state != 1:
            return
        var origin: Vector2 = player.global_position
        var r: float = float(p["shred_radius"])
        c.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(WORM_COL.r, WORM_COL.g, WORM_COL.b, 0.30), 2.0)
        var hist: Array = player.history
        if hist.size() < 2:
            return
        var step: int = maxi(1, hist.size() / WORM_SEGS)
        var pts: Array[Vector2] = []
        var i: int = hist.size() - 1
        while i >= 0 and pts.size() < WORM_SEGS:
            var g: Vector2 = hist[i]
            pts.append(g - origin)
            i -= step
        if pts.size() < 2:
            return
        var n: int = pts.size()
        for k in range(n - 1, -1, -1):
            var t: float = float(k) / float(maxi(1, n - 1))
            var rad: float = lerpf(HEAD_R, TAIL_R, t)
            var col: Color = WORM_COL.lerp(WORM_COL.darkened(0.4), t)
            c.draw_circle(pts[k], rad, col)
            c.draw_circle(pts[k], rad * 0.6, col.lightened(0.18))
        var fwd: Vector2 = pts[0] - pts[1]
        if fwd.length_squared() < 1.0:
            fwd = Vector2.RIGHT
        fwd = fwd.normalized()
        var side: Vector2 = fwd.orthogonal()
        for m in range(-1, 2):
            var base: Vector2 = pts[0] + fwd * HEAD_R * 0.8 + side * float(m) * HEAD_R * 0.55
            c.draw_colored_polygon(PackedVector2Array([base - side * 3.0, base + side * 3.0, base + fwd * HEAD_R * 0.55]), TOOTH_COL)

    func hud_line() -> String:
        if state == 1:
            return "RIDING %0.1fs" % ride_t
        if seq_t <= 0.0:
            return "READY"
        return "%0.1fs" % seq_t
