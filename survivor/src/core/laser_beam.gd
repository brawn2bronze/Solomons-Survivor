class_name LaserBeam
extends Node2D
## Enemy laser sequence: AIM (thin warning line tracks the target) -> LOCK (aim frozen, flicker)
## -> FIRE (sheet frames 0-2 loop, damage ticks) -> FADE (frames 3-5 play once) -> frees itself.
## RayCast2D decides where the beam ends and whether it touches the player; Line2D draws it by
## tiling one 32x32 cell of the sheet along the ray. Built entirely in code, no scene needed.
##
## Usage (from EnemyManager, or anything that owns a world):
##     var beam := LaserBeam.new()
##     world.add_child(beam)
##     beam.start(world, e)          # e = anything with .pos (Vector2), .alive (bool), .uid (int)
##
## Sheet layout (art/fx/laser_beam.png, 192x32, 6 cells):
##     0-2  full beam body, tileable left-right  -> sustained loop
##     3-5  thinning / glitching / dotted line   -> shutdown, and 4-5 double as the telegraph

signal finished

enum Phase { AIM, LOCK, FIRE, FADE }

const SHEET := "res://art/fx/laser_beam.png"
const CELL := 32
const FRAME_COUNT := 6
const LOOP_FRAMES := [0, 1, 2]
const WARN_FRAMES := [4, 5]
const FADE_FRAMES := [3, 4, 5]
const LOOP_FPS := 14.0
const WARN_FPS := 18.0
const FADE_STEP := 0.08             # seconds per shutdown frame
const POP_T := 0.08                 # beam thickens to full over this long when it fires
const HURTBOX_LAYER := 2            # physics layer NUMBER of the player hurtbox Area2D
const HURTBOX_GROUP := &"player_hurtbox"
const AIM_OFFSET := Vector2(0, -10) # aim at the torso, same height as the hurtbox

static var _frames: Array[Texture2D] = []

# Tuning knobs: set any of these after add_child and before start().
var max_length := 520.0
var aim_time := 1.0                 # tracking warning
var lock_time := 0.4                # frozen warning: the dodge window
var fire_time := 0.9
var turn_rate := 2.0                # rad/s while aiming; keep it low enough to dodge
var beam_width := 32.0              # Line2D width in world px; 32 = sheet at 1:1, 64 = 2x
var damage := 12.0
var tick := 0.5                     # seconds between damage ticks (player i-frames are ~0.55s anyway)
var hits_air := true                # can knock a flying player (Harpy) out of the air
var muzzle := Vector2(0, -12)

var phase: Phase = Phase.AIM
var world
var src
var ray: RayCast2D
var line: Line2D
var _src_uid := 0
var _origin := Vector2.ZERO
var _angle := 0.0
var _len := 0.0
var _hit_player := false
var _pt := 0.0                      # time in the current phase
var _tick_t := 0.0
var _frame := -1


func _ready() -> void:
    z_index = 6
    _build_frames()
    ray = RayCast2D.new()
    ray.enabled = false             # we cast by hand each frame with force_raycast_update()
    ray.collide_with_areas = true   # the player hurtbox is an Area2D
    ray.collision_mask = 1 << (HURTBOX_LAYER - 1)   # OR in a walls layer here if the arena gets walls
    add_child(ray)
    line = Line2D.new()
    line.texture_mode = Line2D.LINE_TEXTURE_TILE
    line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
    line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    line.width = beam_width
    line.points = PackedVector2Array([Vector2.ZERO, Vector2(max_length, 0.0)])
    add_child(line)
    _set_frame(int(WARN_FRAMES[0]))


func total_time() -> float:
    return aim_time + lock_time + fire_time + FADE_STEP * float(FADE_FRAMES.size())


func start(world_ref, source) -> void:
    world = world_ref
    src = source
    _src_uid = int(source.uid)
    _origin = _muzzle_pos()
    _angle = (_target_pos() - _origin).angle()
    _enter(Phase.AIM)


func _process(delta: float) -> void:
    if world == null or not world.sim_running:
        return
    _pt += delta
    if not _src_alive():
        if phase == Phase.FIRE:
            _enter(Phase.FADE)
        elif phase != Phase.FADE:
            finished.emit()
            queue_free()
            return
    else:
        _origin = _muzzle_pos()
    global_position = _origin
    match phase:
        Phase.AIM:
            var want: float = (_target_pos() - _origin).angle()
            var step: float = turn_rate * delta
            _angle += clampf(angle_difference(_angle, want), -step, step)
            _cast()
            _show(WARN_FRAMES, WARN_FPS, 0.45, 0.35)
            if _pt >= aim_time:
                _enter(Phase.LOCK)
        Phase.LOCK:
            _cast()
            var k: float = clampf(_pt / maxf(lock_time, 0.01), 0.0, 1.0)
            _show(WARN_FRAMES, WARN_FPS * 1.6, lerpf(0.45, 0.8, k), lerpf(0.5, 1.0, k))
            if _pt >= lock_time:
                _enter(Phase.FIRE)
        Phase.FIRE:
            _cast()
            var pop: float = clampf(_pt / POP_T, 0.0, 1.0)
            _show(LOOP_FRAMES, LOOP_FPS, lerpf(0.8, 1.0, pop), 1.0)
            _tick_t -= delta
            if _hit_player and _tick_t <= 0.0:
                _tick_t = tick
                var pl: Player = world.player
                pl.take_damage(damage, hits_air, "Laser")
            if _pt >= fire_time:
                _enter(Phase.FADE)
        Phase.FADE:
            _cast()
            var i: int = int(_pt / FADE_STEP)
            if i >= FADE_FRAMES.size():
                finished.emit()
                queue_free()
                return
            _set_frame(int(FADE_FRAMES[i]))
            line.width = beam_width
            line.modulate.a = 1.0 if i < 2 else 0.7
    queue_redraw()


func _enter(p: Phase) -> void:
    phase = p
    _pt = 0.0
    match p:
        Phase.LOCK:
            Audio.sfx("button_click", -6.0, 0.5, 0.0)
        Phase.FIRE:
            _tick_t = 0.0
            Audio.sfx("lightning_bolt", -3.0, 0.55, 0.0)
            Game.shake(2.5)


## Rotate to the current aim, cast the ray, shorten the Line2D to wherever it stopped.
func _cast() -> void:
    rotation = _angle
    ray.target_position = Vector2(max_length, 0.0)
    ray.force_raycast_update()
    _len = max_length
    _hit_player = false
    if ray.is_colliding():
        _len = maxf(ray.to_local(ray.get_collision_point()).x, 0.0)
        var c: Object = ray.get_collider()
        _hit_player = c is Node and (c as Node).is_in_group(HURTBOX_GROUP)
    line.set_point_position(1, Vector2(_len, 0.0))


func _show(frames: Array, fps: float, width_k: float, alpha: float) -> void:
    _set_frame(int(frames[int(_pt * fps) % frames.size()]))
    line.width = beam_width * width_k
    line.modulate.a = alpha


func _set_frame(i: int) -> void:
    if i == _frame:
        return
    _frame = i
    if i < _frames.size():
        line.texture = _frames[i]


## Muzzle flare + impact flare. The sheet has no end-cap art, so these are plain circles.
func _draw() -> void:
    if phase == Phase.AIM:
        return
    var a: float = 1.0
    if phase == Phase.LOCK:
        a = 0.4
    elif phase == Phase.FADE:
        a = clampf(1.0 - _pt / (FADE_STEP * float(FADE_FRAMES.size())), 0.0, 1.0)
    draw_circle(Vector2.ZERO, 9.0, Color(1.0, 0.4, 0.8, 0.25 * a))
    draw_circle(Vector2.ZERO, 4.0, Color(1.0, 1.0, 1.0, 0.8 * a))
    if phase != Phase.LOCK and _len < max_length:
        draw_circle(Vector2(_len, 0.0), 12.0, Color(0.4, 1.0, 1.0, 0.25 * a))
        draw_circle(Vector2(_len, 0.0), 5.0, Color(1.0, 1.0, 1.0, 0.8 * a))


func _src_alive() -> bool:
    return src != null and bool(src.alive) and int(src.uid) == _src_uid   # uid check: E objects are pooled


func _muzzle_pos() -> Vector2:
    var p: Vector2 = src.pos
    return p + muzzle


func _target_pos() -> Vector2:
    var pl: Player = world.player
    return pl.global_position + AIM_OFFSET


## Slice the sheet into six standalone textures once. Line2D tiling needs a whole texture:
## an AtlasTexture region would tile the entire 192px sheet instead of one cell.
func _build_frames() -> void:
    if not _frames.is_empty():
        return
    var sheet: Texture2D = DB.texture(SHEET)
    if sheet == null:
        push_warning("LaserBeam: missing %s" % SHEET)
        return
    var img: Image = sheet.get_image()
    for i in FRAME_COUNT:
        _frames.append(ImageTexture.create_from_image(img.get_region(Rect2i(i * CELL, 0, CELL, CELL))))
