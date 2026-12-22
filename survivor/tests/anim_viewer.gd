extends Node2D
## Walk the Bard and Druid around before they have kits. Open tests/anim_viewer.tscn and press F6.
## WASD / arrows walk, SPACE attacks (hold to repeat), TAB swaps character, 1-3 sets zoom.
## Self test: godot --headless --path . --fixed-fps 60 res://tests/anim_viewer.tscn -- --selftest
## Pictures (needs a renderer): ... -- --out=DIR   saves the walk and attack in the middle of the screen.
const IDS := ["bard", "druid"]
const SPEED := {"bard": 120.0, "druid": 90.0}

var who := 0
var spr: DirAnim
var cam: Camera2D
var hits := 0
var ring := 0.0
var scripted := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.16, 0.14, 0.2))
	spr = DirAnim.new()
	add_child(spr)
	spr.hit.connect(func() -> void:
		hits += 1
		ring = 1.0)
	cam = Camera2D.new()
	cam.zoom = Vector2(3.0, 3.0)
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	var l := Label.new()
	l.text = "WASD walk   SPACE attack   TAB swap   1-3 zoom"
	l.position = Vector2(16.0, 12.0)
	layer.add_child(l)
	spr.setup(IDS[who])
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s == "--selftest":
			scripted = true
			_selftest()
		elif s.begins_with("--out="):
			scripted = true
			_shots(s.substr(6))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				who = (who + 1) % IDS.size()
				spr.setup(IDS[who])
			KEY_1: cam.zoom = Vector2(2.0, 2.0)
			KEY_2: cam.zoom = Vector2(3.0, 3.0)
			KEY_3: cam.zoom = Vector2(5.0, 5.0)


func _process(delta: float) -> void:
	queue_redraw()
	ring = maxf(0.0, ring - delta * 4.0)
	if scripted:
		return
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): d.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): d.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): d.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): d.y += 1.0
	var vel := d.normalized() * float(SPEED[IDS[who]])
	if Input.is_key_pressed(KEY_SPACE) and not spr.attacking():
		spr.attack(d)
	spr.position += vel * delta
	cam.position = spr.position + Vector2(0.0, -30.0)
	spr.tick(delta, vel)


func _draw() -> void:
	var o := (spr.position / 32.0).floor() * 32.0
	for i in range(-14, 15):
		draw_line(o + Vector2(i * 32.0, -320.0), o + Vector2(i * 32.0, 320.0), Color(1, 1, 1, 0.05), 1.0)
		draw_line(o + Vector2(-448.0, i * 32.0), o + Vector2(448.0, i * 32.0), Color(1, 1, 1, 0.05), 1.0)
	draw_set_transform(spr.position, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 15.0, Color(0, 0, 0, 0.35))
	if ring > 0.0:      # marks the frame the hit lands on
		draw_arc(Vector2.ZERO, 22.0 + 26.0 * (1.0 - ring), 0.0, TAU, 40, Color(1.0, 0.85, 0.4, ring), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _selftest() -> void:
	var bad := 0
	for id in IDS:
		spr.setup(id)
		for r in 8:
			var dir := Vector2.from_angle(PI / 2.0 - r * PI / 4.0)
			var seen := {}
			for i in 60:
				spr.tick(1.0 / 60.0, dir * 100.0)
				seen[spr.frame_coords.x] = true
				if spr.frame_coords.y != r: bad += 1
			if seen.size() != 8 or not seen.has(8) or not seen.has(15): bad += 1
			for moving in [false, true]:
				hits = 0
				seen = {}
				spr.attack(dir)
				while spr.attacking():
					spr.tick(1.0 / 60.0, dir * 100.0 if moving else Vector2.ZERO)
					seen[spr.frame_coords.x] = true
				if hits != 1 or seen.size() != 8 or not seen.has(24 if moving else 16): bad += 1
			spr.tick(1.0 / 60.0, Vector2.ZERO)
			if spr.frame_coords.x > 7 or spr.frame_coords.y != r: bad += 1
	print("ANIM_VIEWER selftest failures=", bad)
	get_tree().quit(1 if bad > 0 else 0)


func _shots(dir: String) -> void:
	cam.position = Vector2(0.0, -30.0)
	for id in IDS:
		spr.setup(id)
		spr.tick(0.2, Vector2(100.0, 0.0))
		await _snap("%s/%s_walk.png" % [dir, id])
		spr.attack(Vector2.DOWN)
		while hits == 0:
			spr.tick(1.0 / 60.0, Vector2.ZERO)
		hits = 0
		await _snap("%s/%s_attack.png" % [dir, id])
	get_tree().quit(0)


func _snap(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
