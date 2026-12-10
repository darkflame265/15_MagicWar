extends RefCounted
# Same-directory replacement keeps the previous config intact if a write fails.
# Unique pending names avoid collisions between simultaneous game/test processes.
static func replace(config: ConfigFile, path: String) -> Error:
	var pending := "%s.tmp.%d.%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var result := config.save(pending)
	if result == OK:
		result = DirAccess.rename_absolute(pending,path)
	if result != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return result

static func integer(config: ConfigFile, section: String, key: String, fallback: int) -> int:
	var value: Variant = config.get_value(section,key,fallback)
	return int(value) if value is int else fallback

static func int_array(config: ConfigFile, section: String, key: String) -> PackedInt32Array:
	var value: Variant = config.get_value(section,key,PackedInt32Array())
	return value if value is PackedInt32Array else PackedInt32Array()
