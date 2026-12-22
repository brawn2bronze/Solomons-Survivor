class_name DirAnim
extends Sprite2D
## Plays an 8-direction character sheet built by tools/rig_bard_druid.py (art/characters/<id>_anim.png).
## Sheet: 96px cells. Rows S SE E NE N NW W SW. Columns: idle 0-7, walk 8-15, attack 16-23, attack while walking 24-31.
## Feet stand on row 85 of the cell, so the node origin is the ground point, like Player's own sprite.
## Player uses it for characters with CharacterDef.dir_sheet on; tests/anim_viewer.tscn drives it on its own.

const CELL := 96
const COLS := 32
const ROWS := 8
const LEN := 8
const FEET_ROW := 85
## Attack frame on which the hit lands (bard: strum, druid: staff meets the ground). Fire the weapon effect here.
const HIT_FRAME := {"bard": 3, "druid": 4}

signal hit

var idle_fps := 6.0
var walk_fps := 14.0
var attack_fps := 16.0
var hit_frame := 3
var row := 0
var _t := 0.0
var _walk_t := 0.0
var _atk := -1.0
var _atk_fps := 16.0
var _hit_sent := false


func setup(id: String) -> void:
	texture = load("res://art/characters/%s_anim.png" % id)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = COLS
	vframes = ROWS
	centered = false
	offset = Vector2(-CELL / 2.0, -FEET_ROW)
	hit_frame = int(HIT_FRAME.get(id, 3))
	idle_fps = 5.0 if id == "druid" else 7.0
	walk_fps = 11.0 if id == "druid" else 14.0
	attack_fps = 14.0 if id == "druid" else 16.0
	_atk = -1.0


## Sheet row for a screen direction (y down). Row 0 faces the camera, rows turn towards screen right.
static func row_for(dir: Vector2) -> int:
	return posmod(roundi((PI / 2.0 - dir.angle()) / (PI / 4.0)), ROWS)


## Starts (or restarts) the attack, facing `dir` if given. The legs keep walking when the character moves.
## Plays faster when it has to fit into `max_time` seconds. Returns the seconds until the hit frame.
func attack(dir: Vector2 = Vector2.ZERO, max_time: float = 9.0) -> float:
	if dir != Vector2.ZERO:
		row = row_for(dir)
	_atk = 0.0
	_hit_sent = false
	_atk_fps = maxf(attack_fps, float(LEN) / maxf(max_time, 0.1))
	return float(hit_frame) / _atk_fps


func attacking() -> bool:
	return _atk >= 0.0


## Call once per frame with the current velocity.
func tick(delta: float, vel: Vector2) -> void:
	var moving := vel.length_squared() > 4.0
	_t += delta
	_walk_t = _walk_t + delta if moving else 0.0
	if moving and not attacking():
		row = row_for(vel)
	var col := 0
	if attacking():
		var k := int(_atk * _atk_fps)
		_atk += delta
		if k >= hit_frame and not _hit_sent:
			_hit_sent = true
			hit.emit()
		if k >= LEN:
			_atk = -1.0
			_walk_t = 0.0
			k = LEN - 1
		col = (24 if moving else 16) + k
	elif moving:
		col = 8 + int(_walk_t * walk_fps) % LEN
	else:
		col = int(_t * idle_fps) % LEN
	frame_coords = Vector2i(col, row)
