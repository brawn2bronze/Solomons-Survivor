#!/usr/bin/env python3
"""Static call-existence check (no engine needed).

Finds calls to methods that do not exist on the project's own classes. GDScript only fails on those at
run time, when the line is reached, so `import`, the script sweep and check_project.py all pass.
Example this was written for: ChainLightning called `enemies.query_segment()`, which EnemyManager never had.

Checked:
  - world().enemies.X(), world.fx.X(), ... for every manager the World owns, plus world().player.X()
  - world().X() / world.X() against World
  - AutoloadName.X() for each autoload in project.godot, and ClassName.X() for each class_name script
  - bare enemies.X() / fx.X() / ... inside world.gd, and bare player.X() in files that declare `player: Player`
Not checked: calls on untyped locals, dynamic calls (call(), Callable), properties, and engine methods
(a built-in name list skips Node / Object methods, so a typo that happens to be a real engine method passes).

Usage: python tools/check_calls.py        exit code 0 = clean, 1 = missing methods found
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# World member name -> script that defines its class.
MEMBERS = {
    "enemies": "src/core/enemy_manager.gd",
    "projectiles": "src/core/projectile_manager.gd",
    "gems": "src/core/gem_manager.gd",
    "chests": "src/core/chest_manager.gd",
    "coins": "src/core/coin_manager.gd",
    "critters": "src/core/critter_manager.gd",
    "fx": "src/core/fx_manager.gd",
    "acts": "src/core/act_manager.gd",
    "player": "src/player/player.gd",
}
WORLD_SCRIPT = "src/core/world.gd"

# Methods every Object / Node / CanvasItem / Node2D / Control has. Skipped, never reported.
ENGINE = set("""
new free queue_free get set get_class is_class has_method has_signal call callv call_deferred set_deferred
connect disconnect is_connected emit_signal get_instance_id get_script set_script to_string notification
add_child remove_child get_child get_children get_child_count get_parent get_node get_node_or_null get_tree
get_viewport get_window find_child is_inside_tree is_queued_for_deletion add_to_group remove_from_group
is_in_group set_process set_physics_process set_process_input set_process_mode reparent move_child
queue_redraw show hide set_visible is_visible get_global_mouse_position make_input_local get_canvas_item
to_local to_global look_at rotate translate move_local_x move_local_y get_angle_to get_local_mouse_position
create_tween get_meta set_meta has_meta duplicate set_name get_name get_path get_index
grab_focus release_focus has_focus add_theme_color_override add_theme_font_size_override add_theme_stylebox_override
add_theme_constant_override add_theme_font_override set_anchors_preset set_anchors_and_offsets_preset
set_position set_size set_rotation set_scale set_global_position get_rect get_global_rect
move_and_slide move_and_collide is_on_floor is_on_wall
""".split())

FUNC_RE = re.compile(r"^\s*(?:static\s+)?func\s+(\w+)\s*\(", re.M)
SIGNAL_RE = re.compile(r"^\s*signal\s+(\w+)", re.M)
CLASS_RE = re.compile(r"^\s*class_name\s+(\w+)", re.M)
EXTENDS_RE = re.compile(r"^\s*extends\s+(\w+)", re.M)
AUTOLOAD_RE = re.compile(r'^(\w+)="\*?res://([^"]+)"', re.M)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8", errors="replace") as fh:
        return fh.read()


def strip_comments(line):
    """Drop a trailing # comment, leaving # inside string literals alone."""
    quote = None
    for i, ch in enumerate(line):
        if quote:
            if ch == quote and line[i - 1] != "\\":
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch == "#":
            return line[:i]
    return line


def methods_of(rel, seen=None):
    """Func names declared in a script, following `extends` to other project scripts."""
    seen = seen if seen is not None else set()
    if rel in seen or not os.path.exists(os.path.join(ROOT, rel)):
        return set()
    seen.add(rel)
    text = read(rel)
    names = set(FUNC_RE.findall(text)) | set(SIGNAL_RE.findall(text))
    m = EXTENDS_RE.search(text)
    if m and m.group(1) in CLASSES:
        names |= methods_of(CLASSES[m.group(1)], seen)
    return names


def gd_files():
    for base in ("src", "autoload", "tests", "data"):
        for dirpath, dirs, files in os.walk(os.path.join(ROOT, base)):
            dirs[:] = [d for d in dirs if d != ".godot"]
            for f in files:
                if f.endswith(".gd"):
                    yield os.path.relpath(os.path.join(dirpath, f), ROOT).replace("\\", "/")


# class_name -> script path, for every project script that declares one
CLASSES = {}
for _rel in gd_files():
    _m = CLASS_RE.search(read(_rel))
    if _m:
        CLASSES[_m.group(1)] = _rel

AUTOLOADS = {}
_pg = read("project.godot")
_sec = _pg.split("[autoload]", 1)[1].split("\n[", 1)[0] if "[autoload]" in _pg else ""
for _name, _path in AUTOLOAD_RE.findall(_sec):
    AUTOLOADS[_name] = _path

CLASS_METHODS = {}


def cls_methods(rel):
    if rel not in CLASS_METHODS:
        CLASS_METHODS[rel] = methods_of(rel)
    return CLASS_METHODS[rel]


WORLD_PREFIX = r"(?:\bworld\(\)|\b_?world|\bw|\b_w|\bself\.world)"
MEMBER_CALL = re.compile(WORLD_PREFIX + r"\.(" + "|".join(MEMBERS) + r")\.(\w+)\s*\(")
WORLD_CALL = re.compile(r"(?:\bworld\(\)|\b_?world|\b_w)\.(\w+)\s*\(")
BARE_MEMBER = re.compile(r"(?<![\w.])(" + "|".join(k for k in MEMBERS if k != "player") + r")\.(\w+)\s*\(")
BARE_PLAYER = re.compile(r"(?<![\w.])player\.(\w+)\s*\(")
NAME_CALL = re.compile(r"(?<![\w.])([A-Z]\w+)\.(\w+)\s*\(")

problems = []


def report(rel, ln, call, owner):
    problems.append((rel, ln, call, owner))


for rel in gd_files():
    text = read(rel)
    typed_player = re.search(r"\bplayer\s*:\s*Player\b", text) is not None
    for ln, raw in enumerate(text.splitlines(), 1):
        line = strip_comments(raw)
        if "(" not in line:
            continue
        for member, meth in MEMBER_CALL.findall(line):
            if meth not in ENGINE and meth not in cls_methods(MEMBERS[member]):
                report(rel, ln, f"{member}.{meth}()", MEMBERS[member])
        for meth in WORLD_CALL.findall(line):
            if meth in MEMBERS or meth in ENGINE:
                continue
            if meth not in cls_methods(WORLD_SCRIPT):
                report(rel, ln, f"world.{meth}()", WORLD_SCRIPT)
        if rel == WORLD_SCRIPT:
            for member, meth in BARE_MEMBER.findall(line):
                if meth not in ENGINE and meth not in cls_methods(MEMBERS[member]):
                    report(rel, ln, f"{member}.{meth}()", MEMBERS[member])
        if typed_player:
            for meth in BARE_PLAYER.findall(line):
                if meth not in ENGINE and meth not in cls_methods(MEMBERS["player"]):
                    report(rel, ln, f"player.{meth}()", MEMBERS["player"])
        for name, meth in NAME_CALL.findall(line):
            target = AUTOLOADS.get(name) or CLASSES.get(name)
            if target is None or meth in ENGINE:
                continue
            if meth not in cls_methods(target):
                report(rel, ln, f"{name}.{meth}()", target)

# the same call on several lines is one finding per line; keep the report stable
problems = sorted(set(problems))
if problems:
    print(f"check_calls: {len(problems)} call(s) to methods that do not exist")
    for rel, ln, call, owner in problems:
        print(f"  {rel}:{ln}  {call}  (not defined in {owner})")
    sys.exit(1)
print(f"check_calls: OK ({len(CLASSES)} classes, {len(AUTOLOADS)} autoloads, "
      f"{len(MEMBERS)} world members scanned)")
