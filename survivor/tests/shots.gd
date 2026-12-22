extends Node
## Test harness (not part of the game): renders one screen or overlay and saves it as a PNG.
## Needs a renderer, so no --headless. Linux without a display: wrap in `xvfb-run -a -s "-screen 0 1280x720x24"`
## and add `--rendering-method gl_compatibility --rendering-driver opengl3`.
## Run:  godot --path . --resolution 1280x720 res://tests/shots.tscn -- --shot=boss --out=C:/temp/shots
## Shots: menu, select, locked, unlock, hud, evo, levelup, boss, actclear, finale, gameover (one shot per run).
## Overlays are opened with the dev helpers, so they show layout, not a real playthrough.
## Default output folder is user://shots.
var shot := "menu"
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

func _new_world(char_id: String) -> void:
	w = World.new()
	add_child(w)
	w.start(char_id)
	w.player.mods["max_hp"] = {"add": 1.0e6, "mul": 1.0}
	w.player.refresh()
	w.player.hp = w.player.max_hp

func _ring(id: String, n: int, r0: float, r1: float) -> void:
	for i in n:
		var p: Vector2 = w.player.global_position + Vector2.from_angle(randf() * TAU) * randf_range(r0, r1)
		w.enemies.spawn(DB.enemies[id], p, 1.0, 1.0)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--shot="): shot = s.substr(7)
		elif s.begins_with("--out="): out_dir = s.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	seed(7)
	await _frames(2)
	match shot:
		"menu":
			var m = load("res://main.tscn").instantiate()
			add_child(m)
			await _frames(420)
			await _save("menu")
		"select":
			var m = load("res://main.tscn").instantiate()
			add_child(m)
			await _frames(10)
			m._show_select()
			await _frames(40)
			await _save("select")
		"locked":
			Meta._tally["frogs"] = 23      # memory only: never marked dirty, so the real save is untouched
			var cs := CharacterSelect.new()
			add_child(cs)
			cs._select(9, false)
			await _frames(20)
			await _save("locked")
		"unlock":
			_new_world("cowboy")
			_ring("goblin", 30, 120.0, 380.0)
			await _frames(30)
			(w.get_children().filter(func(n): return n is UnlockToast)[0] as UnlockToast).push("goose")
			await _frames(110)
			await _save("unlock")
		"hud":
			_new_world("wizard")
			w.dev_set_kit("weapon", 16, 0, 0, 0)
			w.dev_set_kit("passive", 16, 0, 0, 0)
			for t in ["goblin", "bat", "skeleton", "zombie", "spider", "mummy", "raptor"]:
				if DB.enemies.has(t): _ring(t, 14, 90.0, 380.0)
			for i in 240:
				w.touch_controls.move_vector = Vector2.from_angle(float(i) * 0.03)
				await get_tree().process_frame
			await _save("hud")
		"evo":
			_new_world("wizard")
			w.dev_set_kit("weapon", 7, 0, 0, 0)
			var ab: Ability = w.player.weapon
			ab.level_up()
			w._queue_owed()
			w._open_owed()
			await _frames(40)
			await _save("evo_pick")
		"levelup":
			_new_world("ninja")
			w.dev_set_kit("weapon", 5, 1, 0, 0)
			w.levelup.show_choices(w.build_choices(), 12)
			await _frames(40)
			await _save("levelup")
		"boss":
			_new_world("cowboy")
			w.dev_set_kit("weapon", 16, 0, 0, 0)
			w.dev_set_kit("passive", 16, 0, 0, 0)
			var pp: Vector2 = w.player.global_position
			w.enemies.spawn(DB.enemies["bone_broker"], pp + Vector2(180, -40))
			w.enemies.spawn(DB.enemies["hellfire_devil"], pp + Vector2(-220, 60))
			w.enemies.spawn(DB.enemies["belial"], pp + Vector2(20, -240))
			for i in 90:
				await get_tree().process_frame
			await _save("boss")
		"actclear":
			_new_world("paladin")
			w.act_clear.show_clear(DB.acts[0], DB.acts[1], 120, false, String(DB.enemies["bone_broker"].display_name))
			await _frames(60)
			await _save("actclear")
		"finale":
			_new_world("paladin")
			w.act_clear.show_clear(DB.acts[2], DB.acts[3], 480, true, String(DB.enemies["belial"].display_name), "Survived 23:03   -   Level 47   -   53096 kills")
			await _frames(60)
			await _save("finale")
		"gameover":
			_new_world("goose")
			w.gameover.show_result(w)
			await _frames(60)
			await _save("gameover")
	get_tree().quit(0)
