extends SceneTree
const Settings := preload("res://systems/game_settings.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
	else:
		print("PASS ",message)

func _run() -> void:
	var desktop := Vector2i(2560,1440)
	var baseline := Settings.defaults(desktop)
	_check(baseline["mode"] == "fullscreen" and baseline["size"] == desktop and baseline["max_fps"] == 120,"desktop and 120 FPS defaults")
	_check(baseline["vsync"] and Settings.sanitize({},desktop)["vsync"],"VSync on by default")
	_check(not Settings.sanitize({"vsync":false},desktop)["vsync"],"explicit off retained")
	var invalid := Settings.sanitize({"mode":"broken","size":Vector2i(-1,0),"max_fps":17,"vsync":"true","show_fps":1,"dash_direction":"invalid","inspection_mode":"invalid"},desktop)
	_check(invalid == baseline,"invalid settings fallback")
	for cap in Settings.FPS_LIMITS:
		var data := Settings.sanitize({"max_fps":cap},desktop)
		_check(data["max_fps"] == cap,"valid cap %d" % cap)
	var choices := Settings.valid_window_sizes(Vector2i(2536,1376))
	_check(choices.has(Vector2i(1920,1080)) and not choices.has(Vector2i(2560,1440)),"decorated window fits work area")
	var small := Settings.valid_window_sizes(Vector2i(800,480))
	_check(small.size() == 1 and small[0] == Vector2i(800,480),"small screen fallback")
	var path := "user://settings_test_%d.cfg" % Time.get_ticks_usec()
	_check(baseline["dash_direction"] == "last_move","last movement is default")
	_check(not baseline.has("inspection_mode"),"retired inspection setting absent")
	_check(baseline["hud_size"]==80,"HUD defaults to 80 percent of original")
	_check(baseline["target_ring_level"]==2,"target ring defaults to normal")
	for level in Settings.TARGET_RING_LEVELS:
		_check(Settings.sanitize({"target_ring_level":level},desktop)["target_ring_level"]==level,"target ring setting %d"%level)
	_check(Settings.sanitize({"target_ring_level":5},desktop)==baseline and Settings.sanitize({"target_ring_level":"off"},desktop)==baseline,"invalid target ring setting defaults")
	for percent in Settings.HUD_SIZE_CHOICES:
		_check(Settings.sanitize({"hud_size":percent},desktop)["hud_size"]==percent,"valid HUD size %d"%percent)
	_check(Settings.sanitize({"hud_size":55},desktop)==baseline and Settings.sanitize({"hud_size":"80"},desktop)==baseline,"invalid HUD size defaults")
	_check(Settings.sanitize({"inspection_mode":123},desktop) == baseline,"invalid inspection mode type")
	_check(Settings.sanitize({"dash_direction":123},desktop) == baseline,"invalid direction type")
	var legacy := ConfigFile.new()
	legacy.set_value("performance","max_fps",144)
	_check(legacy.save(path) == OK,"write old settings without controls")
	var old := Settings.read_preferences(path,desktop)
	_check(old["vsync"],"legacy config without VSync defaults on")
	_check(old["dash_direction"] == "last_move" and old["max_fps"] == 144 and not old.has("inspection_mode"),"old config preserves existing settings and defaults last movement")
	legacy.set_value("controls","dash_direction","facing")
	legacy.set_value("controls","inspection_mode","hold")
	_check(legacy.save(path)==OK,"write previous facing preference")
	_check(old["hud_size"]==80,"legacy config gets smaller HUD")
	_check(old["target_ring_level"]==2,"legacy config defaults target ring to normal")
	var migrated := Settings.read_preferences(path,desktop)
	_check(migrated["dash_direction"]=="last_move" and migrated["max_fps"]==144 and not migrated.has("inspection_mode"),"previous facing preference migrates to last movement")
	_check(Settings.sanitize({"dash_direction":"mouse"},desktop)["dash_direction"]=="mouse","explicit mouse preference retained")
	var sample := Settings.sanitize({"mode":"windowed","size":Vector2i(1600,900),"max_fps":0,"vsync":true,"show_fps":true,"dash_direction":"mouse","inspection_mode":"hold","hud_size":60,"target_ring_level":0},desktop)
	_check(Settings.write_preferences(path,sample) == OK,"write temporary config")
	_check(Settings.read_preferences(path,desktop) == sample,"settings roundtrip")
	var saved:=ConfigFile.new()
	_check(saved.load(path)==OK and not saved.has_section_key("controls","inspection_mode"),"obsolete key not persisted")
	sample["vsync"]=false
	_check(Settings.write_preferences(path,sample)==OK and Settings.read_preferences(path,desktop)==sample,"saved explicit off preserved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(Settings.read_preferences(path,desktop) == baseline,"missing config defaults")
	# Does not modify real settings.cfg or change display mode.
	print("SETTINGS FAILURES: ",failures)
	quit(failures)
