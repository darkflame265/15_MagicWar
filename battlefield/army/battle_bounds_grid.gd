class_name BattleBoundsGrid
extends RefCounted

const CELL_SIZE := 128.0

var _cells: Dictionary[Vector2i, PackedInt32Array] = {}

func clear() -> void:
	_cells.clear()

func insert(index: int, low: Vector2, high: Vector2) -> void:
	var first := _cell(low)
	var last := _cell(high)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not _cells.has(key):
				_cells[key] = PackedInt32Array()
			_cells[key].append(index)

# Callers insert in original scan order to retain deterministic ties.
# An empty broadphase cell certifies that every point in it is clear.
func has_candidates(point: Vector2) -> bool:
	return _cells.has(_cell(point))

func is_empty() -> bool:
	return _cells.is_empty()

func at(point: Vector2) -> PackedInt32Array:
	return _cells.get(_cell(point), PackedInt32Array())

func overlapping(low: Vector2, high: Vector2, ledger: RefCounted=null) -> PackedInt32Array:
	var first := _cell(low)
	var last := _cell(high)
	if first == last:
		var result: PackedInt32Array=_cells.get(first,PackedInt32Array())
		if ledger!=null:
			ledger.add("detail.grid_cells")
			ledger.add("detail.grid_entries",result.size())
		return result
	if ledger!=null:ledger.add("detail.grid_cells",(last.x-first.x+1)*(last.y-first.y+1))
	var seen: Dictionary[int, bool] = {}
	var candidates := PackedInt32Array()
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not _cells.has(key):
				continue
			if ledger!=null:ledger.add("detail.grid_entries",_cells[key].size())
			for index: int in _cells[key]:
				if not seen.has(index):
					seen[index] = true
					candidates.append(index)
	candidates.sort()
	return candidates

# Mutable point membership for sequential movement. One entry per point;
# sorted insertion retains the original roster order even after crossing cells.
func relocate_point(index: int, previous: Vector2, point: Vector2) -> void:
	var old_cell := _cell(previous)
	var new_cell := _cell(point)
	if old_cell == new_cell:
		return
	var old: PackedInt32Array = _cells[old_cell]
	var slot := old.find(index)
	assert(slot >= 0)
	old.remove_at(slot)
	if old.is_empty():
		_cells.erase(old_cell)
	else:
		_cells[old_cell] = old
	var next: PackedInt32Array = _cells.get(new_cell, PackedInt32Array())
	next.insert(next.bsearch(index), index)
	_cells[new_cell] = next

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))
