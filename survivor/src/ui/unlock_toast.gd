class_name UnlockToast
extends CanvasLayer
## "NEW SURVIVOR" card that slides in when a run unlocks a hero: the silhouette flashes into the real sprite.
## Cards queue, never take input, and keep playing over the pause, Act Cleared and death screens.

const HOLD := 3.6

var _queue: Array = []
var _busy := false


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    layer = 60
    Meta.survivor_unlocked.connect(push)


func push(hero_id: String) -> void:
    var c: CharacterDef = DB.characters.get(hero_id)
    if c == null:
        return
    _queue.append(c)
    if not _busy:
        _next()


func _next() -> void:
    if _queue.is_empty():
        _busy = false
        return
    _busy = true
    var c: CharacterDef = _queue.pop_front()
    var panel := UI.panel(UI.PANEL, UI.GOLD, 3, 10)
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.custom_minimum_size = Vector2(380, 0)
    add_child(panel)
    var row := HBoxContainer.new()
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_theme_constant_override("separation", 14)
    panel.add_child(row)
    var pic := TextureRect.new()
    pic.custom_minimum_size = Vector2(80, 80)
    pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pic.texture = DB.texture(CharacterSelect.SILHOUETTE % c.id)
    row.add_child(pic)
    var v := VBoxContainer.new()
    v.mouse_filter = Control.MOUSE_FILTER_IGNORE
    v.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_child(v)
    v.add_child(UI.label("NEW SURVIVOR", 16, UI.GOLD))
    v.add_child(UI.label(c.display_name, 30, c.color.lightened(0.25)))
    v.add_child(UI.label("Ready in Character Select", 14, UI.DIM))
    var w: float = get_viewport().get_visible_rect().size.x
    var y := 150.0
    panel.position = Vector2(w + 10.0, y)
    Audio.sfx("market_unlock", -3.0, 1.12, 0.0)
    var portrait := AtlasTexture.new()
    portrait.atlas = DB.texture(c.sprite)
    portrait.region = Rect2(0, 0, 64, 64)
    # Tween on this node: it dies with the run, so nothing resumes on a freed screen.
    var tw := create_tween().set_ignore_time_scale(true)
    tw.tween_property(panel, "position:x", w - 396.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    tw.tween_interval(0.45)
    tw.tween_callback(func() -> void:
        pic.texture = portrait
        pic.modulate = Color(4, 4, 4, 1))
    tw.tween_property(pic, "modulate", Color.WHITE, 0.4)
    tw.tween_interval(HOLD)
    tw.tween_property(panel, "position:x", w + 10.0, 0.3).set_ease(Tween.EASE_IN)
    tw.tween_callback(panel.queue_free)
    tw.tween_callback(_next)
