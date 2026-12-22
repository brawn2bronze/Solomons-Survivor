class_name CharacterDef
extends Resource
## One playable character. Drop a new .tres of this type into res://data/characters/ and it appears in character select,
## unless roster_status is HIDDEN (dev/test only) or LOCKED_TEASER (silhouette teaser tile).

@export var id: String = ""
@export var display_name: String = ""
@export var title: String = ""
@export var roster_order: int = 99
@export_multiline var blurb: String = ""
@export var sprite: String = ""            ## horizontal strip, 64px cells.
## Standard 6-frame layout: 0-1 ground idle, 2-5 ground run.
## Harpy (frames=8) appends 6-7 fly loop used whenever `flying` is true.
@export var frames: int = 6
@export var frame_size: int = 64
## Optional smoother ground animation: lists of cell indices to loop (empty = the standard layout above: idle 0-1, run 2-5).
## Extra in-between cells simply live after the standard ones, so menus/portraits keep reading cells 0-5.
@export var idle_cycle: Array = []
@export var run_cycle: Array = []
@export var idle_fps: float = 2.5
@export var run_fps: float = 11.0
## True = in the arena the player uses art/characters/<id>_anim.png (8 directions, idle / walk / attack, see DirAnim).
## `sprite` above still serves the menus and portraits.
@export var dir_sheet: bool = false
@export var weapon_id: String = ""
@export var passive_id: String = ""
## keys: max_hp, move_speed, damage, defense, regen, area, cooldown, pickup_radius, luck
@export var base_stats: Dictionary = {}
## optional: flying (bool), knockdown_seconds (float), low_hp_scaling ({stat: bonus at 0 HP})
@export var flags: Dictionary = {}
## Roster availability. PLAYABLE = selectable now. LOCKED_TEASER = visible as a
## real-sprite silhouette "???" tile, not selectable (future unlocks flip it to
## PLAYABLE). HIDDEN = excluded from menu parade + character select entirely.
enum RosterStatus { PLAYABLE, LOCKED_TEASER, HIDDEN }
@export var roster_status: int = RosterStatus.PLAYABLE
## Shown on locked-teaser tiles/details instead of the real kit.
@export var unlock_hint: String = ""
## What a LOCKED_TEASER counts, and how many it takes. Progress lives in Meta ([unlocks] and [bestiary] in the save).
## "kill:<enemy id>" reads the bestiary; "frogs", "chests" and "deaths" add up; "best_level" keeps the record.
## Empty = cannot be unlocked yet.
@export var unlock_stat: String = ""
@export var unlock_need: int = 0
@export var color: Color = Color.WHITE
@export var playstyles: Array = []
## Ability-use showcase strips, 5 per character: "base" (pre-branch, used on character
## select + Lv 1-3 cards) + "wA", "wB" (weapon branches) + "pA", "pB" (passive branches).
## Each slot: {"sprite": res:// path, "frames": int, "fps": float}. Empty = silhouette fallback.
## Convention: art/characters/<id>_base.png, <id>_wA.png, <id>_wB.png, <id>_pA.png, <id>_pB.png (64px cells).
@export var ability_anims: Dictionary = {}
## Kill-signature FX override (FxManager.signature_kill). Empty sprite = procedural fallback.
## Set sprite to a res:// PNG strip (1+ frames, square cells like art/fx/) to replace the
## hardcoded beam/motes for this character. life = seconds on screen, scale multiplies
## the elite x2 size, offset shifts the sprite from the corpse, tint multiplies the texture.
## loops: strip replays over life (1 = play once, N = repeat N times then hold, 0 = replay whole life).
@export var kill_fx_sprite: String = ""
@export var kill_fx_frames: int = 1
@export var kill_fx_fps: float = 8.0
@export var kill_fx_life: float = 0.28
@export var kill_fx_scale: float = 1.0
@export var kill_fx_offset: Vector2 = Vector2.ZERO
@export var kill_fx_tint: Color = Color.WHITE
@export var kill_fx_loops: int = 1
## Attack-flourish FX override (FxManager.attack_flourish, throttled). Same strip
## convention as kill_fx_*: empty sprite = no-op (weapons draw their own FX).
## Plays at the player, shifted forward along the attack dir; offset adds on top.
@export var atk_fx_sprite: String = ""
@export var atk_fx_frames: int = 1
@export var atk_fx_fps: float = 8.0
@export var atk_fx_life: float = 0.28
@export var atk_fx_scale: float = 1.0
@export var atk_fx_offset: Vector2 = Vector2.ZERO
@export var atk_fx_tint: Color = Color.WHITE
@export var atk_fx_loops: int = 1
