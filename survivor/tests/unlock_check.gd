extends Node
## Test harness (not part of the game). Checks survivor unlocks: data, counters, save/reload, and the select screen gate.
## Run:  godot --headless --path . --fixed-fps 60 res://tests/unlock_check.tscn
## Wipes progress in memory while it runs, then puts the original save file back byte for byte. Exits 1 on any failure.
const STARTERS := ["cowboy", "ninja", "pirate", "paladin", "wizard"]
const TALLIES := ["frogs", "chests", "deaths", "best_level"]
var fails := 0
var heard: Array[String] = []


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
	print(("ok    " if cond else "FAIL  ") + what)


func _ready() -> void:
	var had_save := FileAccess.file_exists(Meta.SAVE_PATH)
	var bytes := FileAccess.get_file_as_bytes(Meta.SAVE_PATH) if had_save else PackedByteArray()
	Meta.dev_wipe()
	Meta.survivor_unlocked.connect(func(id: String) -> void: heard.append(id))
	await _run()
	if had_save:
		var f := FileAccess.open(Meta.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
	else:
		DirAccess.remove_absolute(Meta.SAVE_PATH)
	Meta.load_save()
	print("UNLOCK_CHECK fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _run() -> void:
	var fresh: Array = DB.playable_roster().map(func(c): return c.id)
	_ok(fresh == STARTERS, "a fresh save has only the five starters: %s" % str(fresh))
	_ok(DB.visible_roster().size() == DB.roster().size(), "nobody is hidden")
	var locked: Array = DB.roster().filter(func(c): return not DB.is_playable(c))
	for c in locked:
		var stat := String(c.unlock_stat)
		var known: bool = TALLIES.has(stat) or (stat.begins_with("kill:") and DB.enemies.has(stat.trim_prefix("kill:")))
		_ok(known and c.unlock_need > 0 and c.unlock_hint != "", "%s has a real requirement (%s x%d)" % [c.id, stat, c.unlock_need])
		_ok(ResourceLoader.exists(CharacterSelect.SILHOUETTE % c.id), "%s has a silhouette" % c.id)
	_ok(ResourceLoader.exists(CharacterSelect.SILHOUETTE % CharacterSelect.MYSTERY_ID), "mystery art exists")

	# Sandbox runs must not count.
	Game.dev_active = true
	Meta.tally("frogs", 999)
	Game.dev_active = false
	_ok(Meta.unlock_progress("frogs") == 0, "sandbox frogs do not count")

	# A frog the player really walks over, in a real run.
	var w := World.new()
	add_child(w)
	w.start("cowboy")
	await get_tree().process_frame
	w.critters._spawn_around(w.player.global_position)
	w.critters.live[0].pos = w.player.global_position
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(Meta.unlock_progress("frogs") == 1, "stepping on a frog counts once")

	# One short of every requirement opens nobody; one more opens exactly that hero, once.
	for c in locked:
		var stat := String(c.unlock_stat)
		heard.clear()
		_push(stat, int(c.unlock_need) - 1)
		_ok(not DB.is_playable(c), "%s is still locked at %d" % [c.id, Meta.unlock_progress(stat)])
		_push(stat, int(c.unlock_need))
		_ok(DB.is_playable(c) and heard == ([c.id] as Array[String]), "%s opens at %d" % [c.id, Meta.unlock_progress(stat)])
		_push(stat, int(c.unlock_need) + 1)
		_ok(heard.size() == 1, "%s is announced once" % c.id)
	_ok(w.survivors_unlocked.size() == locked.size(), "the run summary lists every unlock")
	w.queue_free()
	await get_tree().process_frame

	# The save survives a restart.
	Meta.flush()
	Meta.load_save()
	Meta._rebuild_locks()
	_ok(DB.playable_roster().size() == DB.roster().size(), "unlocks survive a reload")

	# An old save with the kills but no [unlocks] section catches up on load.
	Meta._survivors.clear()
	Meta._rebuild_locks()
	_ok(DB.playable_roster().size() == DB.roster().size(), "progress already earned is honoured")

	# Select screen: locked and mystery tiles refuse, open ones confirm.
	Meta.dev_wipe()
	var picked: Array[String] = []
	var s := CharacterSelect.new()
	s.confirmed.connect(func(id: String) -> void: picked.append(id))
	add_child(s)
	await get_tree().process_frame
	_ok(s.roster.size() == 15 and s.roster.size() % CharacterSelect.COLS == 0, "the grid is 15 tiles, full rows")
	for i in s.roster.size():
		s._select(i, false)
		s._confirm(i)
	await get_tree().process_frame
	_ok(picked == (STARTERS as Array), "only starters confirm on a fresh save: %s" % str(picked))
	s.queue_free()


func _push(stat: String, to: int) -> void:
	if stat.begins_with("kill:"):
		while Meta.unlock_progress(stat) < to:
			Meta.note_kill(stat.trim_prefix("kill:"))
	elif stat == "best_level":
		Meta.tally_best(stat, to)
	else:
		Meta.tally(stat, to - Meta.unlock_progress(stat))
