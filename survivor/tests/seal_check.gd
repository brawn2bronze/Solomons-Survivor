extends Node
## Headless check of the Seal tree effects that need more than a stat hook, plus EnemyManager.query_segment.
## Run:  godot --headless --path . res://tests/seal_check.tscn
## Exits 0 on success, 1 on any failure. Seal levels are set in memory only and restored; nothing is saved.

var failures := 0
var _saved: Dictionary = {}


func _check(cond: bool, msg: String) -> void:
    if not cond:
        failures += 1
        printerr("FAIL: " + msg)


func _ready() -> void:
    await get_tree().process_frame
    _saved = Meta._seal_upgrades.duplicate()
    _damage_and_speed()
    _covenant()
    _echoes_start_xp()
    _decree_boss_damage()
    _query_segment()
    Meta._seal_upgrades = _saved
    print("SEAL CHECK DONE, failures=%d" % failures)
    get_tree().quit(1 if failures > 0 else 0)


func _world(seals: Dictionary) -> World:
    Meta._seal_upgrades = seals.duplicate()
    var w := World.new()
    add_child(w)
    w.start("cowboy")
    w.player.hp = 1.0e9
    w.player.max_hp = 1.0e9
    return w


func _drop(w: World) -> void:
    w.queue_free()
    await get_tree().process_frame


## Expected ratio for a seal bonus that is added to the bestiary terms inside Player.stat (all are summed, then multiplied).
func _ratio(bonus: float, bestiary: float) -> float:
    return (1.0 + bonus + bestiary) / (1.0 + bestiary)


func _damage_and_speed() -> void:
    var base := _world({})
    var dmg0: float = base.player.stat("damage")
    var spd0: float = base.player.stat("move_speed")
    var bd: float = Meta.get_bestiary_bonus("damage") + Meta.get_total_seal_bonus("bestiary_dmg_bonus") * Meta.catalogued_count()
    var bs: float = Meta.get_bestiary_bonus("move_speed") + Meta.get_total_seal_bonus("bestiary_move_bonus") * Meta.catalogued_count()
    _drop(base)
    # Enhanced Bindings: +2% per level, counted once (it used to count twice)
    var eb := _world({"enhanced_bindings": 3})
    var r1: float = float(eb.player.stat("damage")) / dmg0
    _check(absf(r1 - _ratio(0.06, bd)) < 0.002, "Enhanced Bindings level 3 should add 6%% once, got x%.4f (want x%.4f)" % [r1, _ratio(0.06, bd)])
    _drop(eb)
    # Consecrated Strikes: +5% damage per level
    var cs := _world({"enhanced_bindings": 1, "consecrated_strikes": 2})
    var r2: float = float(cs.player.stat("damage")) / dmg0
    _check(absf(r2 - _ratio(0.12, bd)) < 0.002, "Consecrated Strikes 2 + Bindings 1 should add 12%%, got x%.4f (want x%.4f)" % [r2, _ratio(0.12, bd)])
    _drop(cs)
    # Soul Siphon: +1% move speed per level per 100 Fragments held, capped at +30%
    var ss := _world({"demons_folly": 1, "soul_siphon": 2})
    ss.run_coins = 250
    var r3: float = float(ss.player.stat("move_speed")) / spd0
    _check(absf(r3 - _ratio(0.04, bs)) < 0.002, "Soul Siphon 2 at 250 Fragments should add 4%%, got x%.4f (want x%.4f)" % [r3, _ratio(0.04, bs)])
    ss.run_coins = 100000
    var r4: float = float(ss.player.stat("move_speed")) / spd0
    _check(absf(r4 - _ratio(0.30, bs)) < 0.002, "Soul Siphon should cap at +30%%, got x%.4f (want x%.4f)" % [r4, _ratio(0.30, bs)])
    _drop(ss)


func _covenant() -> void:
    var w := _world({"reinforced_walls": 1, "iron_citadels": 1, "unbroken_covenant": 1})
    var pl: Player = w.player
    pl.refresh()
    pl.invuln = 0.0
    pl._calm_t = 0.0
    var hp0 := pl.hp
    pl.take_damage(1000.0)
    var fresh: float = hp0 - pl.hp
    pl.invuln = 0.0
    pl._calm_t = 25.0
    hp0 = pl.hp
    pl.take_damage(1000.0)
    var calm: float = hp0 - pl.hp
    _check(calm < fresh * 0.85 and calm > fresh * 0.75, "Unbroken Covenant at the 10 s cap should cut a hit by ~20%% (fresh %.1f, calm %.1f)" % [fresh, calm])
    _check(pl._calm_t == 0.0, "taking a hit should reset the calm timer")
    _drop(w)


func _echoes_start_xp() -> void:
    var w := _world({"temporal_loops": 1, "echoes_of_past": 1})
    var want := int(float(w.player.xp_next) * 0.30)
    _check(absf(float(w.player.xp) - float(want)) <= 1.0, "Temporal Loops 1 + Echoes should start at 30%% of the first level (xp %d, want %d)" % [w.player.xp, want])
    _drop(w)


func _decree_boss_damage() -> void:
    var totals: Array[float] = []
    for seals in [{}, {"consecrated_strikes": 1, "solomonic_decree": 1}]:
        var w := _world(seals)
        var boss = w.enemies.spawn(DB.enemies["bone_broker"], w.player.global_position + Vector2(200, 0))
        _check(boss != null, "could not spawn the boss")
        var sum := 0.0
        if boss != null:
            for i in 400:
                boss.max_hp = 1.0e9
                boss.hp = 1.0e9
                w.enemies.damage(boss, 100.0)
                sum += 1.0e9 - boss.hp
        totals.append(sum)
        _drop(w)
    var ratio: float = totals[1] / maxf(totals[0], 1.0)
    _check(ratio > 1.04 and ratio < 1.17, "Solomonic Decree should add ~10%% boss damage (ratio %.3f)" % ratio)


func _query_segment() -> void:
    var w := _world({})
    var o: Vector2 = w.player.global_position
    var def: EnemyDef = DB.enemies["goblin"]
    var on_line: Array = []
    for x in [100.0, 200.0, 300.0]:
        on_line.append(w.enemies.spawn(def, o + Vector2(x, 0.0)))
    var off_line = w.enemies.spawn(def, o + Vector2(200.0, 120.0))
    # the grid is rebuilt by the manager's own tick; query_segment reads it, so let one frame pass
    await get_tree().process_frame
    await get_tree().process_frame
    var hits: Array = w.enemies.query_segment(o, o + Vector2(400.0, 0.0), 14.0)
    for e in on_line:
        _check(hits.has(e), "query_segment should hit an enemy on the line")
    _check(not hits.has(off_line), "query_segment should miss an enemy 120 px off the line")
    _drop(w)
