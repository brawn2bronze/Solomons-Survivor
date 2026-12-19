extends Node
## Test harness (not part of the game): dumps effective ability params (p) per character/branch/level/evo with caps applied.
## Run:  godot --headless --path . res://tests/stats_dump.tscn -- --out=stats.json
## Output is one JSON array (one entry per character); defaults to user://stats_dump.json without --out.
var _out := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--out="): _out = s.substr(6)
	if _out == "":
		_out = ProjectSettings.globalize_path("user://stats_dump.json")
	await get_tree().process_frame
	var res: Array = []
	for cid in DB.characters.keys():
		var w := World.new()
		add_child(w)
		w.start(String(cid))
		var pl: Player = w.player
		var cd: CharacterDef = DB.characters[cid]
		var entry := {"char": cid, "status": cd.roster_status, "base_stats": cd.base_stats, "flags": cd.flags, "abilities": []}
		for kind in ["weapon", "passive"]:
			var def = DB.weapons[cd.weapon_id] if kind == "weapon" else DB.passives[cd.passive_id]
			for br in 2:
				for lv in [1, 4, 8, 12, 16]:
					var ab: Ability = Ability.make(def, pl)
					ab.level = lv
					if lv >= 4:
						ab.branch = br
						ab.branch_level = 4
					if lv >= 8:
						ab.evo1 = 0
					if lv >= 16:
						ab.evo2 = 0
					ab.recompute()
					var pp: Dictionary = ab.p.duplicate(true)
					var clean := {}
					for k in pp.keys():
						var v = pp[k]
						if v is float or v is int or v is bool or v is String:
							clean[k] = v
					(entry["abilities"] as Array).append({"kind": kind, "id": def.id, "branch": br, "level": lv, "p": clean, "evo": ab.evo_ids.duplicate(), "caps": def.caps, "behavior": def.behavior, "max_level": def.max_level})
		res.append(entry)
		w.queue_free()
		await get_tree().process_frame
	var f := FileAccess.open(_out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	print("DUMP DONE ", res.size())
	get_tree().quit(0)
