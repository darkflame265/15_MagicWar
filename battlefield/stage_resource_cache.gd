extends RefCounted
# Only the currently requested destination is retained. Outstanding requests
# for a replaced destination are drained before releasing their resources.
# The main thread never calls load_threaded_get before completion.
const MAX_IN_FLIGHT := 2
var _desired := PackedStringArray()
var _in_flight: Dictionary[String, bool] = {}
var _retained: Dictionary[String, Resource] = {}
var _failed: Dictionary[String, bool] = {}
var _complete := true

func prepare(paths: PackedStringArray) -> void:
	if paths == _desired:
		return
	_desired = paths.duplicate()
	for path in _retained.keys():
		if not _desired.has(path):
			_retained.erase(path)
	_failed.clear()
	_complete = false
	poll()

func poll() -> void:
	if _complete and _in_flight.is_empty():
		return
	for path in _in_flight.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var resource := ResourceLoader.load_threaded_get(path)
			if _desired.has(path):
				if resource != null:
					_retained[path] = resource
				else:
					_failed[path] = true
		else:
			# Failed requests can be consumed without waiting.
			if status == ResourceLoader.THREAD_LOAD_FAILED:
				ResourceLoader.load_threaded_get(path)
			if _desired.has(path):
				_failed[path] = true
		_in_flight.erase(path)
	for path in _desired:
		if _in_flight.size() >= MAX_IN_FLIGHT:
			break
		if _retained.has(path) or _failed.has(path) or _in_flight.has(path):
			continue
		if not ResourceLoader.exists(path):
			_failed[path] = true
			continue
		# Godot's ResourceLoader cache is reused by the authored setup code.
		var error := ResourceLoader.load_threaded_request(path, "Texture2D", false, ResourceLoader.CACHE_MODE_REUSE)
		if error == OK:
			_in_flight[path] = true
		else:
			_failed[path] = true

	_complete = true
	for path in _desired:
		if not _retained.has(path) and not _failed.has(path):
			_complete = false
			break

func ready() -> bool:
	return _complete
