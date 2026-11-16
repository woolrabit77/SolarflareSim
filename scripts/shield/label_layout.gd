extends RefCounted
## Greedy label placement for the view: labels are placed by priority at the first candidate
## offset that stays inside the bounds and does not touch an obstacle or an earlier label.
## Optional labels (axis tick numbers) are hidden instead of overlapping.
const MARGIN := 2.0
const RINGS := [10.0, 26.0, 44.0, 66.0, 96.0]

## items: [{id, size: Vector2, anchor: Vector2, offsets: [Vector2 top-left relative to the anchor],
##          priority: int (low first), optional: bool}]
## obstacles: [Rect2]. Returns [{id, rect, visible}] in placement order.
static func place(items: Array, bounds: Rect2, obstacles: Array) -> Array:
	var placed: Array = obstacles.duplicate()
	var ordered := items.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("priority", 5) < b.get("priority", 5))
	var out: Array = []
	for item in ordered:
		var size: Vector2 = item.size
		var candidates: Array = (item.get("offsets", []) as Array).duplicate()
		if not item.get("optional", false):
			for ring in RINGS:
				for i in range(8):
					var d := Vector2.from_angle(TAU * i / 8.0).snapped(Vector2(0.5, 0.5)).normalized()
					candidates.append(d * ring + Vector2(-size.x if d.x < -0.1 else (-size.x * 0.5 if absf(d.x) <= 0.1 else 0.0), -size.y if d.y < -0.1 else (-size.y * 0.5 if absf(d.y) <= 0.1 else 0.0)))
		var chosen := Rect2()
		var found := false
		for offset in candidates:
			var rect := _inside(Rect2(item.anchor + offset, size), bounds)
			if not _hits(rect, placed):
				chosen = rect; found = true
				break
		if found:
			placed.append(chosen)
			out.append({"id": item.id, "rect": chosen, "visible": true})
		else:
			out.append({"id": item.id, "rect": Rect2(item.anchor, size), "visible": false})
	return out

static func _inside(rect: Rect2, bounds: Rect2) -> Rect2:
	rect.position.x = clampf(rect.position.x, bounds.position.x, maxf(bounds.end.x - rect.size.x, bounds.position.x))
	rect.position.y = clampf(rect.position.y, bounds.position.y, maxf(bounds.end.y - rect.size.y, bounds.position.y))
	return rect

static func _hits(rect: Rect2, placed: Array) -> bool:
	var grown := rect.grow(MARGIN)
	for other in placed:
		if grown.intersects(other): return true
	return false
