class_name GroundLayer
extends Node2D
## Everything that lives under the actors: seamless procedural flagstone floor, deterministic props
## (bones, cracks, rubble, braziers), soft shadows, and ground decals (webs, turds, caltrops).
## Nothing here is a node per object - it is all _draw calls, so it costs a handful of draw batches.

const TILE := 128
const CHUNK := 176.0
# Hyphal Net palette, sampled from the node mushroom (art/fx/hyphal_node.png). MyceliumNet keeps the same values.
const SH_RED := Color(0.9, 0.0, 0.0)
const SH_WHITE := Color(1.0, 1.0, 1.0)
const SH_STEM := Color(0.851, 0.878, 0.584)
const SH_STEM_MID := Color(0.667, 0.686, 0.478)

var world
var floor_tex: ImageTexture
var shadow_tex: ImageTexture
var _caltrop_tex: Texture2D
var _turd_tex: Texture2D
var _candy_tex: Texture2D           # Jack's candy pieces (8x8 cells, 17 pieces x 8 orientations)
var _pumpkin_tex: Texture2D         # Jack's faceless pumpkin (24px), used by the Pumpkin Patch decal
var _node_tex: Texture2D            # Hyphal Net fruiting node (Fun-Guy art, 23x27, drawn 1:1)
var _blast_tex: Dictionary = {}
var glow_layer: GroundGlow
var _time := 0.0
var _act: ActDef = null             # act whose colors the flames/glow currently use
var _floor_cache: Dictionary = {}   # act id -> ImageTexture (4 x 128x128, one-shot)
var _floor_prev: ImageTexture       # crossfade source (drawn under the new floor)
var _floor_fade := 1.0              # 0..1, new floor alpha


class GroundGlow extends Node2D:
    var ground: GroundLayer

    func _draw() -> void:
        if ground != null:
            ground.draw_glow(self)


func _ready() -> void:
    floor_tex = _make_floor(_base_palette())
    shadow_tex = _make_shadow()
    glow_layer = GroundGlow.new()
    glow_layer.ground = self
    var m := CanvasItemMaterial.new()
    m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
    glow_layer.material = m
    add_child(glow_layer)


## Fallback palette before the first act (matches Act I violet).
func _base_palette() -> Dictionary:
    if not DB.acts.is_empty() and world != null and world.acts != null:
        var act = world.acts.current()
        if act != null:
            return _act_palette(act)
    return {"a": Color(0.14, 0.1, 0.2), "b": Color(0.18, 0.12, 0.26), "crack": Color(0.05, 0.03, 0.09)}


func _act_palette(act: ActDef) -> Dictionary:
    return {"a": act.floor_a, "b": act.floor_b, "crack": act.crack_col}


static func _hash(x: int, y: int) -> int:
    var n: int = (x * 73856093) ^ (y * 19349663)
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return n & 0x7fffffff


## Same RNG seed every call, so prop geometry stays identical across acts —
## only the palette changes.
func _make_floor(pal: Dictionary) -> ImageTexture:
    var a: Color = pal["a"]
    var b: Color = pal["b"]
    var crack: Color = pal["crack"]
    var img := Image.create(TILE, TILE, false, Image.FORMAT_RGBA8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 90210
    var stone := 32
    for sy in range(TILE / stone):
        for sx in range(TILE / stone):
            var off := 16 if sy % 2 == 1 else 0
            var base := a.lerp(b, rng.randf())
            base = base.lerp(a.lerp(b, 0.5), 0.25 if rng.randf() < 0.18 else 0.0)   # tainted stones
            for y in stone:
                for x in stone:
                    var px := (sx * stone + x + off) % TILE
                    var py := sy * stone + y
                    var c := base
                    var n := rng.randf_range(-0.018, 0.018)
                    c = Color(c.r + n, c.g + n, c.b + n * 1.2)
                    if x == 0 or y == 0:
                        c = c.darkened(0.42)                      # mortar
                    elif x == 1 or y == 1:
                        c = c.lightened(0.07)                     # top-left bevel
                    elif x == stone - 1 or y == stone - 1:
                        c = c.darkened(0.14)
                    img.set_pixel(px, py, c)
    # a few hairline cracks that wrap cleanly
    for k in 5:
        var x := rng.randi_range(0, TILE - 1)
        var y := rng.randi_range(0, TILE - 1)
        for step in rng.randi_range(6, 16):
            img.set_pixel(x % TILE, y % TILE, crack)
            x += rng.randi_range(-1, 1) + 1
            y += rng.randi_range(0, 1)
    return ImageTexture.create_from_image(img)


## Act transition: build/cache the act's floor texture and crossfade over 4s
## (previous floor at full alpha, new floor rising). instant = hard swap.
func apply_theme(act: ActDef, instant: bool) -> void:
    _act = act
    var pal := _act_palette(act)
    var tex: ImageTexture = _floor_cache.get(act.id)
    if tex == null:
        tex = _make_floor(pal)
        _floor_cache[act.id] = tex
    if instant or floor_tex == null:
        floor_tex = tex
        _floor_prev = null
        _floor_fade = 1.0
    else:
        _floor_prev = floor_tex
        floor_tex = tex
        _floor_fade = 0.0
    queue_redraw()
    if glow_layer != null:
        glow_layer.queue_redraw()


func _make_shadow() -> ImageTexture:
    var w := 24
    var h := 12
    var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
    for y in h:
        for x in w:
            var dx := (float(x) + 0.5 - w * 0.5) / (w * 0.5)
            var dy := (float(y) + 0.5 - h * 0.5) / (h * 0.5)
            var d := sqrt(dx * dx + dy * dy)
            img.set_pixel(x, y, Color(0, 0, 0, clampf(1.0 - d, 0.0, 1.0) * 0.55))
    return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
    _time += delta
    if _floor_fade < 1.0:
        _floor_fade = minf(1.0, _floor_fade + delta / 4.0)
        if _floor_fade >= 1.0:
            _floor_prev = null
    queue_redraw()
    if glow_layer != null:
        glow_layer.queue_redraw()


func _view_rect() -> Rect2:
    var half: Vector2 = Game.VIEW * 0.5 + Vector2(80, 80)
    return Rect2(world.cam_pos - half, half * 2.0)


func _draw() -> void:
    if world == null or world.player == null:
        return
    var vr := _view_rect()
    # floor
    var o := Vector2(floorf(vr.position.x / TILE) * TILE, floorf(vr.position.y / TILE) * TILE)
    var size := Vector2(ceilf(vr.size.x / TILE) + 1.0, ceilf(vr.size.y / TILE) + 1.0) * TILE
    # floor (crossfade: previous floor at full alpha, new floor rising)
    if _floor_prev != null:
        draw_texture_rect(_floor_prev, Rect2(o, size), true)
        draw_texture_rect(floor_tex, Rect2(o, size), true, Color(1, 1, 1, _floor_fade))
    else:
        draw_texture_rect(floor_tex, Rect2(o, size), true)
    # props
    var cx0 := floori(vr.position.x / CHUNK)
    var cx1 := floori(vr.end.x / CHUNK)
    var cy0 := floori(vr.position.y / CHUNK)
    var cy1 := floori(vr.end.y / CHUNK)
    for cx in range(cx0, cx1 + 1):
        for cy in range(cy0, cy1 + 1):
            _prop(cx, cy)
    # decals
    for d in world.decals:
        _decal(d)
    # shadows
    _shadow(world.player.global_position, 1.0 if not world.player.flying else 0.7, 6.0 if world.player.flying else 0.0)
    for e in world.enemies.active:
        var air: float = 4.0 if e.def.height == 1 else 0.0
        _shadow(e.pos, e.radius / 9.0 * e.def.sprite_scale, air)


func _shadow(pos: Vector2, s: float, lift: float) -> void:
    var w := 22.0 * s
    var h := 10.0 * s
    draw_texture_rect(shadow_tex, Rect2(pos + Vector2(-w * 0.5, -h * 0.5 + 1.0 + lift * 0.6), Vector2(w, h)), false)


## Braziers: the fixed r % 11 == 5 residue, plus bonus hash residues when the
## act sets brazier_bonus (e.g. Act III's crimson halls). Shared by _prop and
## draw_glow so a brazier always glows iff it draws a flame.
func _is_brazier(r: int) -> bool:
    if r % 11 == 5:
        return true
    var bonus: float = _act.brazier_bonus if _act != null else 0.0
    return bonus > 0.0 and float((r >> 12) % 100) < bonus * 100.0


func _flame_core() -> Color:
    return _act.flame_core if _act != null else Color(0.6, 0.25, 1.0)


func _flame_glow() -> Color:
    return _act.flame_glow if _act != null else Color(0.55, 0.25, 1.0)


func _prop(cx: int, cy: int) -> void:
    var r := _hash(cx, cy)
    var base := Vector2(cx * CHUNK, cy * CHUNK)
    var px := base + Vector2(float(r % 120) + 20.0, float((r >> 8) % 120) + 20.0)
    if _is_brazier(r):
        _draw_brazier(px, r)
        return
    match r % 11:
        0, 1:                                                                     # bone pile
            for i in 5:
                var a := float((r >> (i * 3)) & 7) / 8.0 * TAU
                var q := px + Vector2.from_angle(a) * float(3 + i * 2)
                draw_line(q, q + Vector2.from_angle(a + 1.2) * 6.0, Color(0.62, 0.6, 0.55), 2.0)
            draw_circle(px + Vector2(2, -2), 3.5, Color(0.7, 0.68, 0.62))
            draw_rect(Rect2(px + Vector2(0, -1), Vector2(2, 2)), Color(0.1, 0.1, 0.12))
        2, 3:                                                                     # crack
            var pts := PackedVector2Array([px])
            var q2 := px
            for i in 6:
                q2 += Vector2(float((r >> (i * 4)) % 9) - 3.0, float((r >> (i * 4 + 2)) % 7) - 2.0)
                pts.append(q2)
            draw_polyline(pts, Color(0.05, 0.05, 0.08, 0.8), 1.5)
        4:                                                                        # rubble
            for i in 4:
                var q3 := px + Vector2(float((r >> (i * 5)) % 22) - 10.0, float((r >> (i * 5 + 2)) % 12) - 5.0)
                var s := float(3 + (r >> (i * 2)) % 4)
                draw_colored_polygon(PackedVector2Array([q3 + Vector2(-s, 0), q3 + Vector2(-s * 0.4, -s), q3 + Vector2(s * 0.6, -s * 0.7), q3 + Vector2(s, 0)]), Color(0.2, 0.14, 0.28))
                draw_line(q3 + Vector2(-s, 0), q3 + Vector2(-s * 0.4, -s), Color(0.32, 0.22, 0.42), 1.0)
        6:                                                                        # fragment seep
            draw_circle(px, 9.0, Color(0.14, 0.08, 0.22, 0.55))
            draw_circle(px + Vector2(6, 3), 6.0, Color(0.18, 0.1, 0.28, 0.5))


func _draw_brazier(px: Vector2, r: int) -> void:
    draw_rect(Rect2(px + Vector2(-5, -2), Vector2(10, 7)), Color(0.18, 0.16, 0.2))
    draw_rect(Rect2(px + Vector2(-6, -4), Vector2(12, 3)), Color(0.3, 0.27, 0.32))
    draw_rect(Rect2(px + Vector2(-3, 5), Vector2(6, 3)), Color(0.12, 0.11, 0.14))
    var f := sin(_time * 11.0 + float(r % 7)) * 1.5
    var core := _flame_core()
    var edge := core.lightened(0.35)
    draw_colored_polygon(PackedVector2Array([px + Vector2(-4, -4), px + Vector2(-1 + f * 0.3, -12 + f), px + Vector2(1, -8), px + Vector2(3 - f * 0.3, -14 - f), px + Vector2(4, -4)]), core)
    draw_colored_polygon(PackedVector2Array([px + Vector2(-2, -4), px + Vector2(0, -9 + f * 0.5), px + Vector2(2, -4)]), edge)


func draw_glow(c: Node2D) -> void:
    if world == null or world.player == null:
        return
    var vr := _view_rect()
    vr = vr.grow(60.0)
    var glow := _flame_glow()
    for cx in range(floori(vr.position.x / CHUNK), floori(vr.end.x / CHUNK) + 1):
        for cy in range(floori(vr.position.y / CHUNK), floori(vr.end.y / CHUNK) + 1):
            var r := _hash(cx, cy)
            if not _is_brazier(r):
                continue
            var base := Vector2(cx * CHUNK, cy * CHUNK)
            var px := base + Vector2(float(r % 120) + 20.0, float((r >> 8) % 120) + 20.0) + Vector2(0, -6)
            var fl := 0.85 + 0.15 * sin(_time * 9.0 + float(r % 13)) + 0.06 * sin(_time * 23.0)
            for i in 6:
                var rad := 120.0 * (1.0 - float(i) / 6.0) * fl
                c.draw_circle(px, rad, Color(glow.r, glow.g, glow.b, 0.028))
    # decal glow: prayer aura on the player etc. handled by the player node itself


## Jack's candy drop: a little spill of cut-out sweets (art/extras/candy_pieces.png, 8px cells, 17 pieces x 8 orientations)
## on a fully transparent background. Pieces hop out of the drop point and land on their own offsets, twinkle now and then,
## shiver when an enemy gets stuck, and the poisoned (Hexed Sweets) pile turns green and bubbles. Pixel-snapped throughout.
func _draw_candy(d: Dictionary, pos: Vector2) -> void:
    if _candy_tex == null:
        _candy_tex = DB.texture("res://art/extras/candy_pieces.png")
    if _candy_tex == null:
        return
    var t: float = float(d["t"])
    var life: float = float(d.get("life", 14.0))
    var left: float = life - t
    var blink: float = 1.0 if left > 2.0 else 0.4 + 0.6 * absf(sin(t * 14.0))
    var poison: bool = bool(d.get("poison", false))
    var tint := Color(0.62, 1.0, 0.42, blink) if poison else Color(1, 1, 1, blink)
    var shake: float = 0.0
    if world != null:
        shake = clampf(1.0 - (world.run_time - float(d.get("hit_at", -9.0))) / 0.3, 0.0, 1.0)
    if poison:
        draw_circle(pos, 19.0 + sin(t * 4.0) * 2.0, Color(0.5, 1.0, 0.3, 0.1 * blink))
    var pieces: Array = d.get("pieces", [])
    for k in pieces.size():
        var pc: Dictionary = pieces[k]
        var s: float = t - float(pc["dl"])
        if s < 0.0:
            continue
        var u: float = clampf(s / 0.34, 0.0, 1.0)
        var spot: Vector2 = pos + (pc["o"] as Vector2) * (1.0 - (1.0 - u) * (1.0 - u))
        var lift: float = sin(u * PI) * float(pc["hop"]) if u < 1.0 else sin(shake * PI) * 3.0
        var base: Vector2 = spot.round()
        draw_rect(Rect2(base + Vector2(-5, 4), Vector2(10, 2)), Color(0, 0, 0, 0.28 * blink * (1.0 - minf(lift / 14.0, 0.7))))
        # the 8px source cells are drawn pixel-doubled (16px) so the sweets read at Jack's scale
        var at: Vector2 = (base + Vector2(0, -roundf(lift))) - Vector2(8, 8)
        draw_texture_rect_region(_candy_tex, Rect2(at, Vector2(16, 16)), Rect2(float(int(pc["i"]) * 8), float(int(pc["r"]) * 8), 8.0, 8.0), tint)
    if pieces.size() > 0 and t > 0.5:
        # a glint crosses one piece every ~1.9 s
        var cyc: float = t / 1.9
        var gi: int = int(floor(cyc)) % pieces.size()
        var gk: float = fposmod(cyc, 1.0) * 1.9
        if gk < 0.22:
            var gp: Vector2 = (pos + ((pieces[gi] as Dictionary)["o"] as Vector2)).round() + Vector2(0, -3)
            var ga: float = 1.0 - gk / 0.22
            var gw := Color(1, 1, 1, ga * blink)
            draw_rect(Rect2(gp - Vector2(3, 0), Vector2(7, 1)), gw)
            draw_rect(Rect2(gp - Vector2(0, 3), Vector2(1, 7)), gw)
    if poison:
        for b in 4:
            var bu: float = fposmod(t * 0.7 + float(b) * 0.25, 1.0)
            var bp: Vector2 = pos + Vector2(float(b - 2) * 7.0 + 3.0, 4.0 - bu * 14.0)
            draw_rect(Rect2(bp.round(), Vector2(2, 2)), Color(0.6, 1.0, 0.35, (1.0 - bu) * 0.75 * blink))


func _decal(d: Dictionary) -> void:
    var pos: Vector2 = d["pos"]
    match String(d["kind"]):
        "custom":
            # The owner draws it itself: d["draw"] = func(canvas, d). Keeps a kit's art next to its code (Bard, Druid).
            var draw_cb: Callable = d["draw"]
            if draw_cb.is_valid():
                draw_cb.call(self, d)
        "web":
            var r: float = float(d["r"])
            var load_k: float = float(d.get("load", 0.0))
            var life_a: float = 0.55 + 0.25 * (1.0 - load_k)
            var col := Color(0.92, 0.92, 1.0, life_a)
            var tremble := sin(_time * 30.0) * load_k * 1.2
            for i in 10:
                var a := TAU * float(i) / 10.0
                draw_line(pos, pos + Vector2.from_angle(a) * (r + tremble), col, 1.0)
            for k in [0.28, 0.55, 0.8, 1.0]:
                var pts := PackedVector2Array()
                for i in 11:
                    var a2 := TAU * float(i) / 10.0
                    var rr: float = r * k * (0.92 + 0.08 * sin(a2 * 5.0))
                    pts.append(pos + Vector2.from_angle(a2) * rr)
                draw_polyline(pts, col, 1.0)
            draw_circle(pos, r, Color(0.9, 0.9, 1.0, 0.05))
            var teths: Array = d.get("tethers", [])
            for t in teths:
                if t != null and t.alive:
                    draw_line(pos, t.pos, Color(0.86, 0.86, 1.0, 0.5), 1.0)
                    draw_circle(t.pos, 2.0, Color(0.92, 0.92, 1.0, 0.65))
        "egg_sac":
            var et: float = float(d.get("t", 0.0))
            var eh: float = maxf(0.1, float(d.get("hatch", 0.6)))
            var ek: float = clampf(et / eh, 0.0, 1.0)
            var ea: float = 0.9 - 0.45 * ek
            draw_circle(pos + Vector2(0, 2), 5.0, Color(0, 0, 0, 0.25))
            draw_circle(pos, 6.0 + sin(_time * 7.0) * 1.0, Color(0.85, 0.82, 0.95, 0.3 * ea))
            draw_arc(pos, 7.0, 0.0, TAU, 16, Color(0.95, 0.92, 1.0, ea), 1.5)
            for ei in 3:
                draw_circle(pos + Vector2.from_angle(TAU * float(ei) / 3.0 + _time * 1.5) * 3.0, 1.8, Color(0.65, 0.5, 0.9, ea))
        "radiant_road":
            var rt: float = float(d.get("t", 0.0))
            var rlife: float = float(d.get("life", 3.0))
            var fade: float = clampf((rlife - rt) / 0.6, 0.0, 1.0)
            var rr: float = float(d.get("r", 20.0))
            var pulse: float = 0.5 + 0.5 * sin(_time * 4.0 + pos.x * 0.03)
            draw_circle(pos, rr, Color(1.0, 0.86, 0.34, 0.10 * fade))
            draw_arc(pos, rr, 0.0, TAU, 24, Color(1.0, 0.92, 0.55, (0.40 + 0.15 * pulse) * fade), 2.0)
            draw_arc(pos, rr * 0.55, 0.0, TAU, 16, Color(1.0, 1.0, 0.82, 0.24 * fade), 1.0)
        "consecration":
            var ct: float = float(d.get("t", 0.0))
            var clife: float = float(d.get("life", 5.0))
            var cr: float = float(d.get("r", 100.0))
            var cfade: float = clampf((clife - ct) / 0.45, 0.0, 1.0) * clampf(ct * 6.0, 0.0, 1.0)
            var cpulse: float = 0.5 + 0.5 * sin(_time * 3.5 + pos.x * 0.02)
            draw_circle(pos, cr, Color(1.0, 0.9, 0.55, 0.065 * cfade))
            draw_circle(pos, cr * 0.7, Color(1.0, 0.82, 0.38, 0.055 * cfade))
            draw_arc(pos, cr, 0.0, TAU, 48, Color(1.0, 0.94, 0.66, (0.38 + 0.16 * cpulse) * cfade), 2.0)
            draw_arc(pos, cr * 0.7, 0.0, TAU, 36, Color(1.0, 0.88, 0.45, 0.28 * cfade), 1.2)
            for i in 8:
                var ca: float = TAU * float(i) / 8.0 + _time * 0.18
                draw_line(pos + Vector2.from_angle(ca) * cr * 0.34, pos + Vector2.from_angle(ca) * cr * 0.78, Color(1.0, 0.95, 0.7, 0.22 * cfade), 1.2)
            draw_circle(pos, 3.0 + cpulse * 1.5, Color(1.0, 1.0, 0.84, 0.5 * cfade))
        "sanctuary":
            var st: float = float(d.get("t", 0.0))
            var slife: float = float(d.get("life", 5.0))
            var sr: float = float(d.get("r", 160.0))
            var sfade: float = clampf((slife - st) / 0.5, 0.0, 1.0) * clampf(st * 5.0, 0.0, 1.0)
            var spulse: float = 0.5 + 0.5 * sin(_time * 3.0)
            draw_circle(pos, sr, Color(0.9, 0.95, 1.0, 0.075 * sfade))
            draw_arc(pos, sr, 0.0, TAU, 56, Color(1.0, 0.98, 0.82, (0.45 + 0.18 * spulse) * sfade), 3.0)
            draw_arc(pos, sr * 0.72, 0.0, TAU, 40, Color(0.95, 1.0, 0.9, 0.24 * sfade), 1.5)
            draw_arc(pos, sr * 0.4, 0.0, TAU, 28, Color(1.0, 0.98, 0.85, 0.18 * sfade), 1.0)
            for i in 12:
                var sa: float = TAU * float(i) / 12.0 - _time * 0.12
                draw_line(pos + Vector2.from_angle(sa) * sr * 0.5, pos + Vector2.from_angle(sa) * sr * 0.98, Color(1.0, 0.98, 0.86, 0.18 * sfade), 1.5)
        "judgement_tell":
            var jt: float = float(d.get("t", 0.0))
            var jlife: float = float(d.get("life", 1.2))
            var jr: float = float(d.get("r", 900.0))
            var jk: float = clampf(jt / maxf(jlife, 0.01), 0.0, 1.0)
            var jpulse: float = 0.5 + 0.5 * sin(_time * 10.0)
            draw_circle(pos, jr, Color(1.0, 0.9, 0.5, 0.018 + 0.022 * jk))
            for jf in [0.35, 0.65, 1.0]:
                draw_arc(pos, jr * float(jf), 0.0, TAU, 64, Color(1.0, 0.92, 0.6, (0.12 + 0.28 * jk) * (1.0 - float(jf) * 0.35)), 2.0)
            for i in 16:
                var ja: float = TAU * float(i) / 16.0 + _time * 0.35
                draw_line(pos + Vector2.from_angle(ja) * jr * 0.38, pos + Vector2.from_angle(ja) * jr * (0.82 + 0.08 * jpulse), Color(1.0, 0.94, 0.62, 0.08 + 0.16 * jk), 2.0)
            draw_circle(pos, 10.0 + jk * 20.0, Color(1.0, 0.96, 0.7, 0.25 + 0.35 * jk))
        "turd":
            var poison: bool = bool(d.get("poison", false))
            var t: float = float(d["t"])
            var fade: float = clampf((15.0 - t) * 0.5, 0.35, 1.0)
            var tpop: float = minf(1.0, t * 5.0 + 0.25)
            if _turd_tex == null:
                _turd_tex = DB.texture("res://art/passives/turd.png")
            draw_circle(pos + Vector2(0, 1), 5.5, Color(0, 0, 0, 0.35 * fade))
            if poison:
                var gs := Color(0.5, 1.0, 0.3, 0.16 * fade)
                draw_circle(pos, 16.0 + sin(t * 4.0) * 2.0, gs)
            if _turd_tex != null:
                var ts: float = 22.0 * tpop
                draw_texture_rect(_turd_tex, Rect2(pos - Vector2(ts, ts) * 0.5, Vector2(ts, ts)), false, Color(1, 1, 1, fade))
            else:
                var body := Color(0.36, 0.22, 0.1) if not poison else Color(0.28, 0.4, 0.12)
                body.a = fade
                draw_circle(pos, 4.5, body)
                draw_circle(pos + Vector2(0, -3), 3.3, body.lightened(0.08))
                draw_rect(Rect2(pos + Vector2(-2, -4), Vector2(1, 1)), Color(1, 1, 1, fade * 0.6))
        "candy":
            _draw_candy(d, pos)
        "patch":
            # Pumpkin Patch: a little pumpkin on a curling vine that pops up, bobs while it works, and shrinks away in its last second
            if _pumpkin_tex == null:
                _pumpkin_tex = DB.texture("res://art/extras/jack_pumpkin_proj.png")
            var pt: float = float(d["t"])
            var pleft: float = float(d.get("life", 6.0)) - pt
            var pgrow: float = minf(1.0, pt * 4.0) * minf(1.0, maxf(pleft, 0.0) * 1.2)
            var vine := Color(0.3, 0.62, 0.2, pgrow)
            draw_rect(Rect2(pos + Vector2(-5, 1), Vector2(10, 2)), Color(0, 0, 0, 0.28 * pgrow))
            for vk in 6:
                draw_rect(Rect2((pos + Vector2(-9 + vk * 2, 2 - sin(float(vk) * 0.9) * 3.0)).round(), Vector2(2, 2)), vine)
            draw_rect(Rect2((pos + Vector2(8, -2)).round(), Vector2(2, 2)), vine)
            if _pumpkin_tex != null:
                var ps: float = round(24.0 * pgrow * (0.78 + 0.04 * sin(pt * 6.0)))
                draw_texture_rect(_pumpkin_tex, Rect2((pos + Vector2(-ps * 0.5, -ps * 0.9)).round(), Vector2(ps, ps)), false)
        "strands":
            # Toffee Strands: sagging, glossy toffee threads between neighbouring candies (owner refreshes d["links"])
            var st: float = float(d["t"])
            for lk in d["links"]:
                var la: Vector2 = lk[0]
                var lb: Vector2 = lk[1]
                var sag: float = minf(10.0, la.distance_to(lb) * 0.1)
                var prev: Vector2 = la
                for sk in range(1, 11):
                    var su: float = float(sk) / 10.0
                    var sp: Vector2 = la.lerp(lb, su) + Vector2(0.0, sin(su * PI) * sag + sin(st * 3.0 + su * 6.0) * 0.8)
                    draw_line(prev.round(), sp.round(), Color(0.62, 0.36, 0.1, 0.9), 3.0)
                    draw_line(prev.round() + Vector2(0, -1), sp.round() + Vector2(0, -1), Color(0.98, 0.72, 0.28, 0.9), 1.0)
                    prev = sp
                draw_rect(Rect2(la.round() + Vector2(-2, -1), Vector2(4, 3)), Color(0.98, 0.72, 0.28, 0.9))
                draw_rect(Rect2(lb.round() + Vector2(-2, -1), Vector2(4, 3)), Color(0.98, 0.72, 0.28, 0.9))
        "gas":
            # Poison Apple cloud: overlapping sickly puffs that swell, drift and thin out; bubbles rise through it
            var gt: float = float(d["t"])
            var gleft: float = float(d.get("life", 3.0)) - gt
            var ga: float = minf(1.0, gt * 5.0) * clampf(gleft * 1.4, 0.0, 1.0)
            var gr: float = float(d["r"]) * minf(1.0, 0.45 + gt * 3.0)
            draw_circle(pos, gr, Color(0.35, 0.7, 0.2, 0.13 * ga))
            for gk in 9:
                var gph: float = float(gk) * 0.7 + gt * (0.5 + float(gk % 3) * 0.2)
                var gp: Vector2 = pos + Vector2(cos(gph), sin(gph * 1.3) * 0.75) * gr * (0.25 + 0.5 * float((gk * 37) % 10) / 10.0)
                var grad: float = gr * (0.28 + 0.1 * sin(gt * 3.0 + float(gk)))
                draw_circle(gp.round(), grad, Color(0.45, 0.85, 0.25, 0.2 * ga) if gk % 3 != 0 else Color(0.55, 0.3, 0.7, 0.16 * ga))
            for gb in 4:
                var gbu: float = fposmod(gt * 0.8 + float(gb) * 0.27, 1.0)
                draw_rect(Rect2((pos + Vector2((float(gb) - 1.5) * gr * 0.4, gr * 0.3 - gbu * gr * 0.9)).round(), Vector2(2, 2)), Color(0.7, 1.0, 0.4, (1.0 - gbu) * 0.7 * ga))
        "pulp":
            # Rotten Pulp: a ragged orange-brown pool of mashed pumpkin with seeds and slow bubbles; it dries up at the end
            var ut: float = float(d["t"])
            var uleft: float = float(d.get("life", 5.0)) - ut
            var ua: float = minf(1.0, ut * 4.0) * clampf(uleft * 1.5, 0.0, 1.0)
            var ur: float = float(d["r"]) * minf(1.0, 0.4 + ut * 3.0)
            draw_circle(pos, ur, Color(0.42, 0.2, 0.05, 0.32 * ua))
            draw_circle(pos, ur * 0.8, Color(0.7, 0.32, 0.06, 0.28 * ua))
            for uk in 9:
                var uh: int = _hash(uk * 31 + int(d["pos"].x), uk * 17 + int(d["pos"].y))
                var ua2: float = float(uh % 628) / 100.0
                var urr: float = ur * (0.25 + float(uh % 60) / 100.0)
                var up: Vector2 = pos + Vector2(cos(ua2), sin(ua2) * 0.7) * urr
                if uk % 3 == 0:
                    draw_rect(Rect2(up.round(), Vector2(3, 2)), Color(0.95, 0.85, 0.55, 0.85 * ua))     # seed
                else:
                    draw_circle(up.round(), 3.0 + float(uh % 3), Color(0.85, 0.42, 0.08, 0.35 * ua))    # chunk
            for ub in 3:
                var uph: float = fposmod(ut * 0.6 + float(ub) * 0.33, 1.0)
                var ubp: Vector2 = pos + Vector2((float(ub) - 1.0) * ur * 0.45, -uph * 8.0)
                draw_arc(ubp.round(), 2.0 + uph * 2.0, 0.0, TAU, 8, Color(1.0, 0.6, 0.2, (1.0 - uph) * 0.6 * ua), 1.0)
        "caltrop":
            var ct: float = float(d["t"])
            var cr: float = float(d.get("r", 14.0))
            var clife: float = float(d.get("life", 12.0))
            var cfade: float = clampf((clife - ct) * 0.5, 0.35, 1.0)
            var pop: float = minf(1.0, ct * 5.0 + 0.25)
            if _caltrop_tex == null:
                _caltrop_tex = DB.texture("res://art/weapons/caltrops.png")
            draw_circle(pos + Vector2(0, 1), 5.0, Color(0, 0, 0, 0.35 * cfade))
            draw_circle(pos, cr, Color(0.8, 0.8, 0.85, 0.05 * cfade))
            if _caltrop_tex != null:
                # Designed sprite: per-drop fixed rotation, 3-frame cycle + breathing scale.
                var cseed: float = fmod(absf(pos.x * 12.9898 + pos.y * 78.233), TAU)
                var cfr := int(ct * 6.0 + cseed * 2.0) % 3
                var cs := 26.0 * pop
                draw_set_transform(pos, cseed, Vector2.ONE * (0.92 + 0.08 * sin(ct * 5.0 + cseed)))
                draw_texture_rect_region(_caltrop_tex, Rect2(Vector2(-cs, -cs) * 0.5, Vector2(cs, cs)), Rect2(cfr * 32, 0, 32, 32), Color(1, 1, 1, cfade))
                draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
            else:
                draw_circle(pos, 3.0, Color(0.72, 0.74, 0.8, cfade))
            var glint: float = 0.5 + 0.5 * sin(ct * 5.0)
            draw_circle(pos, 2.8 + glint, Color(1, 1, 1, 0.06 * cfade))
        "blast":
            var bt: float = float(d["t"])
            var blife: float = float(d.get("life", 0.35))
            var bsize: float = float(d.get("size", 96.0))
            var bpath: String = String(d.get("tex", "res://art/weapons/dynamite.png"))
            var bfade: float = clampf(1.0 - bt / maxf(blife, 0.01), 0.0, 1.0)
            var btex: Texture2D = _blast_tex.get(bpath)
            if btex == null:
                btex = DB.texture(bpath)
                _blast_tex[bpath] = btex
            draw_circle(pos + Vector2(0, 1), 6.0, Color(0, 0, 0, 0.35 * bfade))
            if btex != null:
                var bfr: int = int(bt / maxf(blife, 0.01) * 3.0) % 3
                var bbreathe: float = 1.0 + 0.1 * sin(bt * 22.0)
                var bs: float = bsize * bbreathe
                draw_texture_rect_region(btex, Rect2(pos - Vector2(bs, bs) * 0.5, Vector2(bs, bs)), Rect2(bfr * 32, 0, 32, 32), Color(1, 1, 1, bfade))
        "node":
            var nt: float = float(d["t"])
            var nr: float = float(d.get("r", 46.0))
            var nlife: float = float(d.get("life", 6.0))
            var nfade: float = clampf((nlife - nt) * 0.5, 0.35, 1.0)
            var npulse: float = 0.8 + 0.2 * sin(nt * 6.0)
            # Everything here uses the mushroom's palette and pixel-snapped, non-antialiased shapes (see SH_* above).
            var nbase: Vector2 = (pos + Vector2(0, 2)).round()   # the stem base sits on the ground point the weapon aimed at
            var nsh := Color(0, 0, 0, 0.32 * nfade)               # contact shadow, a 5-row pixel ellipse
            draw_rect(Rect2(nbase + Vector2(-3, -1), Vector2(6, 1)), nsh)
            draw_rect(Rect2(nbase + Vector2(-5, 0), Vector2(10, 1)), nsh)
            draw_rect(Rect2(nbase + Vector2(-6, 1), Vector2(12, 1)), nsh)
            draw_rect(Rect2(nbase + Vector2(-5, 2), Vector2(10, 1)), nsh)
            draw_rect(Rect2(nbase + Vector2(-3, 3), Vector2(6, 1)), nsh)
            # area of effect: a faint cream wash, a hairline edge and a fairy ring of cap-red / spot-white dots
            draw_circle(pos, nr, Color(SH_STEM, 0.05 * nfade))
            draw_arc(pos, nr, 0.0, TAU, 48, Color(SH_STEM_MID, 0.28 * nfade), 1.0, false)
            var ndots: int = clampi(int(TAU * nr / 20.0) * 2, 12, 72)
            var nspin: float = nt * 0.12
            for i in ndots:
                var da: float = TAU * float(i) / float(ndots) + nspin
                var dp: Vector2 = (pos + Vector2.from_angle(da) * nr).round()
                draw_rect(Rect2(dp - Vector2(1, 1), Vector2(2, 2)), Color(SH_WHITE if i % 2 == 0 else SH_RED, 0.8 * nfade))
            # hyphae: six forked cream threads creeping out of the stem base, each ending in a spore dot
            for i in 6:
                var hdir: Vector2 = Vector2.from_angle(TAU * float(i) / 6.0 + nt * 0.12)
                var hcol := Color(SH_STEM_MID, 0.6 * nfade)
                var htip: Vector2 = (nbase + hdir * nr * 0.72).round()
                var hfork: Vector2 = (nbase + hdir * nr * 0.42).round()
                draw_line(nbase, htip, hcol, 1.0, false)
                draw_line(hfork, (hfork + hdir.rotated(0.65) * nr * 0.22).round(), hcol, 1.0, false)
                draw_line(hfork, (hfork + hdir.rotated(-0.65) * nr * 0.22).round(), hcol, 1.0, false)
                draw_rect(Rect2(htip - Vector2(1, 1), Vector2(2, 2)), Color(SH_RED if i % 2 == 0 else SH_WHITE, 0.9 * nfade))
            if _node_tex == null:
                _node_tex = DB.texture("res://art/fx/hyphal_node.png")
            if _node_tex != null:
                # the mushroom pops out of the ground in 0.2s at whole-pixel sizes (so it stays crisp), then holds 1:1
                var pop: float = clampf(nt / 0.2, 0.0, 1.0)
                var nsz: Vector2 = (_node_tex.get_size() * (0.4 + 0.6 * pop)).round()
                draw_texture_rect(_node_tex, Rect2(Vector2(nbase.x - round(nsz.x * 0.5), nbase.y - nsz.y), nsz), false, Color(1, 1, 1, nfade))
            else:
                draw_circle(pos, 9.0 * npulse, Color(0.35, 0.6, 0.35, nfade))
                draw_circle(pos + Vector2(0, -3), 6.0 * npulse, Color(0.55, 0.9, 0.55, nfade))
                draw_circle(pos + Vector2(0, -6), 3.0, Color(0.85, 1.0, 0.7, nfade))
        "bloom":
            var bt: float = float(d["t"])
            var blife: float = float(d.get("life", 6.0))
            var bfade: float = clampf((blife - bt) * 0.5, 0.35, 1.0)
            var bbreathe: float = 1.0 + 0.12 * sin(bt * 5.0 + pos.x)
            var bsc: float = 1.0 + 0.45 * (float(d.get("mult", 1.0)) - 1.0)   # Compost Heap: a merged bloom grows with its value
            draw_circle(pos + Vector2(0, 1), 6.0 * bsc, Color(0, 0, 0, 0.35 * bfade))
            draw_circle(pos, 10.0 * bbreathe * bsc, Color(0.95, 0.8, 0.45, 0.35 * bfade))
            draw_circle(pos, 5.0 * bbreathe * bsc, Color(0.95, 0.8, 0.45, bfade))
            draw_circle(pos + Vector2(0, -2.0 * bsc), 2.5 * bsc, Color(1.0, 0.95, 0.7, bfade))
            for bi in int(float(d.get("mult", 1.0))) - 1:
                var bang: float = bt * 2.2 + TAU * float(bi) / 3.0
                draw_rect(Rect2((pos + Vector2.from_angle(bang) * 11.0 * bsc).round() - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 0.95, 0.7, bfade))
        "truffle":
            # Truffle Hunt: a dark lumpy truffle in a gold halo; the ring around it is the time left to reach it
            var tt: float = float(d["t"])
            var tleft: float = clampf(1.0 - tt / maxf(0.01, float(d.get("life", 10.0))), 0.0, 1.0)
            var tpulse: float = 0.5 + 0.5 * sin(tt * 5.0)
            var tblink: float = 1.0 if tleft > 0.3 else 0.5 + 0.5 * sin(tt * 18.0)
            var tpop: float = clampf(tt / 0.25, 0.0, 1.0)
            var tb: Vector2 = pos.round()
            draw_circle(tb, 26.0 * tpop, Color(0.95, 0.8, 0.45, 0.06 + 0.05 * tpulse))
            draw_arc(tb, 26.0 * tpop, -PI * 0.5, -PI * 0.5 + TAU * tleft, 40, Color(0.95, 0.8, 0.45, 0.85 * tblink), 2.0, false)
            for ti in 5:
                var tsp: float = fposmod(tt * 0.8 + float(ti) * 0.2, 1.0)
                var tsx: float = sin(float(ti) * 2.3 + tt) * 8.0
                draw_rect(Rect2((tb + Vector2(tsx, -8.0 - tsp * 24.0)).round() - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 0.95, 0.7, (1.0 - tsp) * 0.9 * tpop))
            draw_rect(Rect2(tb + Vector2(-6, 1), Vector2(12, 2)), Color(0, 0, 0, 0.35))
            draw_rect(Rect2(tb + Vector2(-5, -4), Vector2(10, 6)), Color(0.24, 0.15, 0.1))
            draw_rect(Rect2(tb + Vector2(-3, -6), Vector2(7, 2)), Color(0.24, 0.15, 0.1))
            draw_rect(Rect2(tb + Vector2(-6, -2), Vector2(12, 3)), Color(0.24, 0.15, 0.1))
            draw_rect(Rect2(tb + Vector2(-4, -5), Vector2(3, 2)), Color(0.38, 0.25, 0.15))
            draw_rect(Rect2(tb + Vector2(1, -2), Vector2(3, 2)), Color(0.38, 0.25, 0.15))
            draw_rect(Rect2(tb + Vector2(-2, -2), Vector2(1, 3)), Color(0.85, 0.75, 0.55))
            draw_rect(Rect2(tb + Vector2(3, -4), Vector2(1, 3)), Color(0.85, 0.75, 0.55))
            draw_rect(Rect2(tb + Vector2(-5, -1), Vector2(2, 1)), Color(1.0, 0.9, 0.5, 0.5 + 0.5 * tpulse))
