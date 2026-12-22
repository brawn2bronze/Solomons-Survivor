class_name KitLayer
extends Node2D
## A drawing surface in world coordinates that sits over the actors, for effects a kit draws itself (notes, spirits, trees).
## Make one with KitLayer.attach(player, callable); the callable gets this node every frame.

var cb := Callable()


static func attach(player: Node2D, draw_cb: Callable, z: int = 5) -> KitLayer:
	var l := KitLayer.new()
	l.top_level = true
	l.z_index = z
	l.cb = draw_cb
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	player.add_child(l)
	return l


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if cb.is_valid():
		cb.call(self)


## One cell of a horizontal strip, centred on `at`.
static func cell(c: CanvasItem, tex: Texture2D, cells: int, i: int, at: Vector2, tint: Color = Color.WHITE, k: float = 1.0, flip: bool = false) -> void:
	if tex == null:
		return
	var w: float = tex.get_width() / float(cells)
	var h: float = float(tex.get_height())
	var size := Vector2(w, h) * k
	var r := Rect2((at - size * 0.5).round(), size)
	if flip:
		r.size.x = -r.size.x      # a negative width mirrors the cell in place
	c.draw_texture_rect_region(tex, r, Rect2(w * float(i % cells), 0.0, w, h), tint)
