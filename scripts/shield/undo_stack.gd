extends RefCounted
## Undo/redo of whole-configuration snapshots. Edits with the same key that follow each other
## (a slider drag, repeated spin steps) are merged into one step.
const LIMIT := 100
var undo_list: Array = [] # {label, key, before, after}
var redo_list: Array = []

## Deep equality that treats 40 and 40.0 as equal (JSON turns integers into floats).
static func same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not same(a[key], b[key]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in range(a.size()):
			if not same(a[i], b[i]): return false
		return true
	if (a is float or a is int) and (b is float or b is int): return is_equal_approx(float(a), float(b)) or float(a) == float(b)
	return typeof(a) == typeof(b) and a == b

func clear() -> void:
	undo_list.clear()
	redo_list.clear()

func can_undo() -> bool:
	return not undo_list.is_empty()

func can_redo() -> bool:
	return not redo_list.is_empty()

func undo_label() -> String:
	return undo_list.back().label if not undo_list.is_empty() else ""

func redo_label() -> String:
	return redo_list.back().label if not redo_list.is_empty() else ""

## Records one change. With `merge` the previous step of the same key is extended instead.
func push(label: String, key: String, before: Dictionary, after: Dictionary, merge: bool = false) -> void:
	if same(before, after): return
	redo_list.clear()
	if merge and not undo_list.is_empty() and undo_list.back().key == key:
		var last: Dictionary = undo_list.back()
		last.after = after
		if same(last.before, after): undo_list.pop_back()
		return
	undo_list.append({"label": label, "key": key, "before": before, "after": after})
	if undo_list.size() > LIMIT: undo_list.pop_front()

## The snapshot to go back to ({} when there is nothing to undo); the step moves to the redo list.
func step_back() -> Dictionary:
	if undo_list.is_empty(): return {}
	var entry: Dictionary = undo_list.pop_back()
	redo_list.append(entry)
	return entry

func step_forward() -> Dictionary:
	if redo_list.is_empty(): return {}
	var entry: Dictionary = redo_list.pop_back()
	undo_list.append(entry)
	return entry
