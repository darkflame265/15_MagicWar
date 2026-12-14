extends Node
## Persistent player preferences. Benchmark overrides never enter this file.
signal changed
const SAVE_PATH := "user://settings.cfg"
const ConfigPersistence = preload("res://systems/config_persistence.gd")
const HUD_SIZE_CHOICES := [60,70,80,90,100]
const DEFAULT_HUD_SIZE := 80
const TARGET_RING_LEVELS := [0,1,2,3]
const DEFAULT_TARGET_RING_LEVEL := 2
const FPS_LIMITS := [30,60,90,120,144,165,180,240,0]
const MODES := ["fullscreen","borderless","windowed"]
const DASH_DIRECTIONS := ["last_move","mouse"]
const WINDOW_SIZES: Array[Vector2i] = [
	Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),
	Vector2i(2560,1440),Vector2i(3840,2160)
]
var values: Dictionary = {}
var _preview_before: Dictionary = {}
var _preview_values: Dictionary = {}
var _preview_deadline: int = 0
var _override_before: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	values = normalize_for_screen(read_preferences(SAVE_PATH, desktop_size()))
	var args := OS.get_cmdline_user_args()
	var explicit_benchmark := "--benchmark" in args
	for arg in args:
		if arg.begins_with("--combat-profile=") or arg.begins_with("--campaign-profile="):
			explicit_benchmark = true
	if not explicit_benchmark and DisplayServer.get_name() != "headless":
		_apply(values)
	# Explicit CLI benchmarks retain their specified window and FPS options.

static func defaults(desktop: Vector2i) -> Dictionary:
	return {"mode":"fullscreen","size":desktop,"max_fps":120,"vsync":true,"show_fps":false,"dash_direction":"last_move","hud_size":DEFAULT_HUD_SIZE,"target_ring_level":DEFAULT_TARGET_RING_LEVEL}

static func valid_window_sizes(usable: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for candidate in WINDOW_SIZES:
		if candidate.x <= usable.x and candidate.y <= usable.y:
			result.append(candidate)
	# Small or nonstandard displays still have one safe window size.
	if result.is_empty():
		result.append(Vector2i(maxi(1,mini(1280,usable.x)),maxi(1,mini(720,usable.y))))
	return result

static func sanitize(raw: Dictionary, desktop: Vector2i) -> Dictionary:
	var result := defaults(desktop)
	var mode = raw.get("mode",result["mode"])
	if mode is String and mode in MODES:
		result["mode"] = mode
	var size_value = raw.get("size",desktop)
	if size_value is Vector2i and size_value.x >= 1 and size_value.y >= 1:
		result["size"] = Vector2i(mini(size_value.x,desktop.x),mini(size_value.y,desktop.y))
	var cap = raw.get("max_fps",120)
	if cap is int and cap in FPS_LIMITS:
		result["max_fps"] = cap
	for key in ["vsync","show_fps"]:
		var flag = raw.get(key,result[key])
		if flag is bool:
			result[key] = flag
	var dash_direction = raw.get("dash_direction","last_move")
	if dash_direction is String and dash_direction in DASH_DIRECTIONS:
		result["dash_direction"] = dash_direction
	var hud_size=raw.get("hud_size",DEFAULT_HUD_SIZE)
	if hud_size is int and hud_size in HUD_SIZE_CHOICES:
		result["hud_size"]=hud_size
	var target_ring=raw.get("target_ring_level",DEFAULT_TARGET_RING_LEVEL)
	if target_ring is int and target_ring in TARGET_RING_LEVELS:
		result["target_ring_level"]=target_ring
	return result

static func read_preferences(path: String, desktop: Vector2i) -> Dictionary:
	var config := ConfigFile.new()
	var error := config.load(path)
	if error != OK:
		if error != ERR_FILE_NOT_FOUND:
			push_warning("Could not load game settings: %s" % error_string(error))
		return defaults(desktop)
	var width = config.get_value("display","width",desktop.x)
	var height = config.get_value("display","height",desktop.y)
	var window_size := desktop
	if width is int and height is int:
		window_size = Vector2i(clampi(width,1,desktop.x),clampi(height,1,desktop.y)) if width > 0 and height > 0 else desktop
	return sanitize({
		"mode":config.get_value("display","mode","fullscreen"),
		"size":window_size,
		"max_fps":config.get_value("performance","max_fps",120),
		"vsync":config.get_value("performance","vsync",true),
		"show_fps":config.get_value("performance","show_fps",false),
		"dash_direction":config.get_value("controls","dash_direction","last_move"),
		"hud_size":config.get_value("interface","hud_size",DEFAULT_HUD_SIZE),
		"target_ring_level":config.get_value("interface","target_ring_level",DEFAULT_TARGET_RING_LEVEL)
	},desktop)

static func write_preferences(path: String, data: Dictionary) -> Error:
	var config := ConfigFile.new()
	var size_value: Vector2i = data["size"]
	config.set_value("display","mode",data["mode"])
	config.set_value("display","width",size_value.x)
	config.set_value("display","height",size_value.y)
	config.set_value("performance","max_fps",data["max_fps"])
	config.set_value("performance","vsync",data["vsync"])
	config.set_value("performance","show_fps",data["show_fps"])
	var direction = data.get("dash_direction","last_move")
	config.set_value("controls","dash_direction",direction if direction is String and direction in DASH_DIRECTIONS else "last_move")
	var hud_size=data.get("hud_size",DEFAULT_HUD_SIZE)
	config.set_value("interface","hud_size",hud_size if hud_size is int and hud_size in HUD_SIZE_CHOICES else DEFAULT_HUD_SIZE)
	var target_ring=data.get("target_ring_level",DEFAULT_TARGET_RING_LEVEL)
	config.set_value("interface","target_ring_level",target_ring if target_ring is int and target_ring in TARGET_RING_LEVELS else DEFAULT_TARGET_RING_LEVEL)
	return ConfigPersistence.replace(config,path)

func desktop_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920,1080)
	var screen := DisplayServer.window_get_current_screen()
	var size_value := DisplayServer.screen_get_size(screen)
	return size_value if size_value.x > 0 and size_value.y > 0 else Vector2i(1920,1080)

func window_choices() -> Array[Vector2i]:
	if DisplayServer.get_name() == "headless":
		return valid_window_sizes(Vector2i(1896,1016))
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	# Leave room for a normal decorated window, including its title bar.
	usable -= Vector2i(24,64)
	return valid_window_sizes(Vector2i(maxi(1,usable.x),maxi(1,usable.y)))

func capture_runtime() -> Dictionary:
	return {
		"mode":DisplayServer.window_get_mode(),
		"borderless":DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS),
		"screen":DisplayServer.window_get_current_screen(),
		"size":DisplayServer.window_get_size(),
		"position":DisplayServer.window_get_position(),
		"max_fps":Engine.max_fps,
		"vsync":DisplayServer.window_get_vsync_mode()
	}

func _restore_runtime(state: Dictionary, restore_display: bool = true) -> void:
	if state.is_empty():
		return
	if restore_display and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS,bool(state["borderless"]))
		var screen := clampi(int(state["screen"]),0,maxi(0,DisplayServer.get_screen_count()-1))
		DisplayServer.window_set_current_screen(screen)
		DisplayServer.window_set_size(state["size"])
		DisplayServer.window_set_position(state["position"])
		DisplayServer.window_set_mode(int(state["mode"]) as DisplayServer.WindowMode)
	Engine.max_fps = int(state["max_fps"])
	DisplayServer.window_set_vsync_mode(int(state["vsync"]) as DisplayServer.VSyncMode)

func _apply(data: Dictionary, change_display: bool = true) -> void:
	if change_display and DisplayServer.get_name() != "headless":
		var mode: String = data["mode"]
		var screen := DisplayServer.window_get_current_screen()
		if mode == "windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS,false)
			var usable := DisplayServer.screen_get_usable_rect(screen)
			var allowed := window_choices()
			var requested: Vector2i = data["size"]
			if requested not in allowed:
				requested = allowed[-1]
			DisplayServer.window_set_size(requested)
			DisplayServer.window_set_position(usable.position+Vector2i((usable.size-requested)/2))
		elif mode == "borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	Engine.max_fps = int(data["max_fps"])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if data["vsync"] else DisplayServer.VSYNC_DISABLED)

func normalize_for_screen(raw: Dictionary) -> Dictionary:
	var desktop := desktop_size()
	var data := sanitize(raw,desktop)
	if data["mode"] != "windowed":
		# Godot fullscreen uses native monitor output; no OS mode switching.
		data["size"] = desktop
	else:
		var choices := window_choices()
		if data["size"] not in choices:
			data["size"] = choices[-1]
	return data

func display_changed(data: Dictionary) -> bool:
	return data["mode"] != values["mode"] or (data["mode"] == "windowed" and data["size"] != values["size"])

func is_locked() -> bool:
	return not _override_before.is_empty()

func has_preview() -> bool:
	return not _preview_before.is_empty()

func preview_seconds() -> int:
	return maxi(0,ceili(float(_preview_deadline-Time.get_ticks_msec())/1000.0))

func begin_preview(data: Dictionary) -> bool:
	if is_locked() or has_preview():
		return false
	_preview_values = normalize_for_screen(data)
	_preview_before = capture_runtime()
	_preview_deadline = Time.get_ticks_msec()+15000
	_apply(_preview_values)
	return true

func confirm_preview() -> Error:
	if not has_preview():
		return ERR_UNCONFIGURED
	if preview_seconds() <= 0:
		cancel_preview()
		return ERR_TIMEOUT
	var error := write_preferences(SAVE_PATH,_preview_values)
	if error != OK:
		cancel_preview()
		return error
	values = _preview_values.duplicate()
	_preview_before.clear()
	_preview_values.clear()
	_preview_deadline = 0
	changed.emit()
	return OK

func cancel_preview() -> void:
	if not has_preview():
		return
	_restore_runtime(_preview_before)
	_preview_before.clear()
	_preview_values.clear()
	_preview_deadline = 0

func apply_performance(data: Dictionary) -> Error:
	if is_locked() or has_preview():
		return ERR_BUSY
	var normalized := normalize_for_screen(data)
	if display_changed(normalized):
		return ERR_INVALID_PARAMETER
	var error := write_preferences(SAVE_PATH,normalized)
	if error != OK:
		return error
	values = normalized
	_apply(values,false)
	changed.emit()
	return OK

func toggle_fps() -> void:
	if is_locked() or has_preview():
		return
	var data := values.duplicate()
	data["show_fps"] = not bool(values.get("show_fps",false))
	# Do not change display mode or FPS cap in response to a HUD hotkey.
	var error := write_preferences(SAVE_PATH,data)
	if error != OK:
		push_warning("Could not save FPS display setting: %s" % error_string(error))
	values = data
	changed.emit()

func begin_benchmark(cap: int, requested_size := Vector2i.ZERO) -> void:
	cancel_preview()
	if _override_before.is_empty():
		_override_before = capture_runtime()
	Engine.max_fps = cap
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if requested_size != Vector2i.ZERO and DisplayServer.get_name() != "headless":
		# Preserve the existing CLI benchmark resolution behavior.
		DisplayServer.window_set_size(requested_size)

func end_benchmark() -> void:
	if _override_before.is_empty():
		return
	# Avoid unnecessary fullscreen/window transitions during auto suites.
	var display_now := capture_runtime()
	var restore_display: bool = display_now["size"] != _override_before["size"] or display_now["mode"] != _override_before["mode"] or display_now["position"] != _override_before["position"] or display_now["borderless"] != _override_before["borderless"] or display_now["screen"] != _override_before["screen"]
	_restore_runtime(_override_before,restore_display)
	_override_before.clear()

func _process(_delta: float) -> void:
	# A monotonic real-time deadline works even while gameplay is paused.
	if has_preview() and preview_seconds() <= 0:
		cancel_preview()
