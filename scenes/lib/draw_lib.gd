class_name DrawLib
extends Object

## Reusable procedural shape primitives for the noir-gothic / amber UI.
## All functions are pure: they take a CanvasItem (anything that supports
## `draw_*` calls) plus colors as explicit args, so they work in any palette
## without hidden coupling.

# ─── Diamond (noir) ────────────────────────────────────────────────────────
static func diamond(target: CanvasItem, center: Vector2, half_size: float, color: Color) -> void:
	target.draw_colored_polygon(_diamond_points(center, half_size), color)

static func diamond_outline(target: CanvasItem, center: Vector2, half_size: float, color: Color, width: float = 1.0) -> void:
	var pts := _diamond_points(center, half_size)
	pts.append(pts[0])
	target.draw_polyline(pts, color, width, true)

static func _diamond_points(center: Vector2, half_size: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -half_size),
		center + Vector2(half_size, 0),
		center + Vector2(0, half_size),
		center + Vector2(-half_size, 0),
	])

# ─── Leaf (amber) ──────────────────────────────────────────────────────────
static func leaf(target: CanvasItem, center: Vector2, half_size: float, color: Color, filled: bool = true) -> void:
	"""Almond / eye-shaped leaf, vertical axis."""
	var seg := 16
	var pts := PackedVector2Array()
	var ax := half_size * 0.55
	var ay := half_size
	for i in seg + 1:
		var t: float = float(i) / float(seg) * PI
		pts.append(center + Vector2(sin(t) * ax, -cos(t) * ay))
	for i in seg + 1:
		var t: float = float(i) / float(seg) * PI
		pts.append(center + Vector2(-sin(t) * ax, cos(t) * ay))
	if filled:
		target.draw_colored_polygon(pts, color)
	else:
		target.draw_polyline(pts, color, 1.2, true)

# ─── Corner decorations ───────────────────────────────────────────────────
static func corner_ornament(target: CanvasItem, anchor: Vector2, flip: Vector2, gold: Color, wine: Color) -> void:
	"""Outer-frame corner: outer L + inner L + small wine dot. Noir/amber neutral."""
	var c_main := Color(gold.r, gold.g, gold.b, 0.6)
	var c_inner := Color(gold.r, gold.g, gold.b, 0.35)
	target.draw_line(anchor + Vector2(0, 12) * flip, anchor, c_main, 1.0, true)
	target.draw_line(anchor, anchor + Vector2(12, 0) * flip, c_main, 1.0, true)
	var off := Vector2(4, 4) * flip
	target.draw_line(anchor + off + Vector2(0, 14) * flip, anchor + off, c_inner, 0.6, true)
	target.draw_line(anchor + off, anchor + off + Vector2(14, 0) * flip, c_inner, 0.6, true)
	target.draw_circle(anchor + Vector2(12, 12) * flip, 1.5, Color(wine.r, wine.g, wine.b, 0.9))

static func card_bracket(target: CanvasItem, anchor: Vector2, flip: Vector2, gold: Color, wine: Color) -> void:
	"""Angular L-bracket with a wine dot at the corner. Used around the portrait."""
	var c := Color(gold.r, gold.g, gold.b, 0.9)
	target.draw_line(anchor, anchor + Vector2(0, 12) * flip, c, 1.0, true)
	target.draw_line(anchor, anchor + Vector2(12, 0) * flip, c, 1.0, true)
	target.draw_circle(anchor, 2.5, wine)

static func leaf_rotated(target: CanvasItem, center: Vector2, half_size: float, angle: float, color: Color, filled: bool = true) -> void:
	"""Same as `leaf`, but rotated around its center. Angle 0 = tip points up (-y)."""
	var seg := 14
	var pts := PackedVector2Array()
	var ax := half_size * 0.5
	var ay := half_size
	var ca := cos(angle)
	var sa := sin(angle)
	for i in seg + 1:
		var t: float = float(i) / float(seg) * PI
		var lx := sin(t) * ax
		var ly := -cos(t) * ay
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	for i in seg + 1:
		var t: float = float(i) / float(seg) * PI
		var lx := -sin(t) * ax
		var ly := cos(t) * ay
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	if filled:
		target.draw_colored_polygon(pts, color)
	else:
		target.draw_polyline(pts, color, 1.0, true)

static func leaf_vine(target: CanvasItem, rect: Rect2, gold: Color, ember: Color, wine: Color) -> void:
	"""Wavy leaf garland around `rect`. Stem hugs just outside each edge; leaves
    point outward and alternate tilt along travel direction. Corners get a small
	fan of leaves plus a wine bud."""
	var margin := 14.0
	var amp := 3.5
	var leaf_step := 50.0
	var stem_color := Color(gold.r, gold.g, gold.b, 0.55)
	var leaf_fill := Color(ember.r, ember.g, ember.b, 0.55)
	var leaf_outline := Color(gold.r, gold.g, gold.b, 0.75)
	var outer := rect.grow(margin)
	var tl := outer.position
	var top_right := Vector2(outer.position.x + outer.size.x, outer.position.y)
	var br := outer.position + outer.size
	var bl := Vector2(outer.position.x, outer.position.y + outer.size.y)
	var sides := [
		[tl, top_right, Vector2(0, -1)],
		[top_right, br, Vector2(1, 0)],
		[br, bl, Vector2(0, 1)],
		[bl, tl, Vector2(-1, 0)],
	]
	var cycles_per_side := 6.0
	for s in sides:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var n: Vector2 = s[2]
		var d: Vector2 = (b - a).normalized()
		var L: float = (b - a).length()
		var seg := 60
		var pts := PackedVector2Array()
		for i in seg + 1:
			var t: float = float(i) / float(seg)
			var w: float = sin(t * PI * cycles_per_side) * amp
			pts.append(a + d * (L * t) + n * w)
		target.draw_polyline(pts, stem_color, 1.3, true)
		var count: int = int(L / leaf_step)
		for i in count:
			var t: float = (float(i) + 0.5) / float(count)
			var w: float = sin(t * PI * cycles_per_side) * amp
			var base: Vector2 = a + d * (L * t) + n * w
			var outward_angle: float = n.angle() + PI * 0.5
			var tilt: float = (-0.45 if i % 2 == 0 else 0.45)
			var lp: Vector2 = base + n * 6.0
			leaf_rotated(target, lp, 9.0, outward_angle + tilt, leaf_fill, true)
			leaf_rotated(target, lp, 9.0, outward_angle + tilt, leaf_outline, false)
			if i % 3 == 1:
				target.draw_circle(base + n * -2.0, 1.6, wine)
	var center_rect: Vector2 = rect.position + rect.size * 0.5
	for c in [tl, top_right, br, bl]:
		var out_dir: Vector2 = (c - center_rect).normalized()
		var perp: Vector2 = Vector2(-out_dir.y, out_dir.x)
		var base_angle: float = out_dir.angle() + PI * 0.5
		for k in [-1, 0, 1]:
			var angle: float = base_angle + k * 0.55
			var pos: Vector2 = c + out_dir * 4.0 + perp * (k * 5.0)
			leaf_rotated(target, pos, 10.0, angle, leaf_fill, true)
			leaf_rotated(target, pos, 10.0, angle, leaf_outline, false)
		target.draw_circle(c + out_dir * 14.0, 2.4, wine)
		target.draw_circle(c, 1.8, Color(gold.r, gold.g, gold.b, 0.9))

static func leaf_corner(target: CanvasItem, anchor: Vector2, flip: Vector2, gold: Color, ember: Color, wine: Color) -> void:
	"""Botanical sprig: spiral curl + a leaf + amber bud. Used for amber theme."""
	var swirl := PackedVector2Array()
	var n := 18
	for i in n + 1:
		var t: float = float(i) / float(n)
		var a: float = t * PI * 0.5
		var r: float = 8.0 + t * 10.0
		swirl.append(anchor + Vector2(cos(a) * r, sin(a) * r) * flip)
	target.draw_polyline(swirl, Color(gold.r, gold.g, gold.b, 0.7), 1.0, true)
	var leaf_centre := anchor + Vector2(11, 11) * flip
	leaf(target, leaf_centre, 4.5, Color(ember.r, ember.g, ember.b, 0.5), true)
	target.draw_circle(anchor + Vector2(16, 4) * flip, 2.0, wine)
