extends SceneTree
const Persistence = preload("res://systems/config_persistence.gd")
const Settings = preload("res://systems/game_settings.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func key(code: Key) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	return e

func no_pending() -> bool:
	for name in DirAccess.get_files_at("user://"):
		if ".tmp." in name:
			return false
	return true

func run() -> void:
	var expected:=OS.get_environment("MAGICWAR_TEST_USER_DIR").replace("\\","/").simplify_path()
	var actual:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	check(not expected.is_empty() and expected==actual and "/performance_reports/test_user_data/" in actual,"verified isolated user directory")
	if failures>0:
		quit(1)
		return
	check(not FileAccess.file_exists(Settings.SAVE_PATH) and not FileAccess.file_exists(BattleUnlocks.SAVE_PATH),"new fixture never inherits real preferences")
	var settings=root.get_node("GameSettings")
	var fps: bool=settings.values.get("show_fps",false)
	settings.toggle_fps()
	check(settings.values["show_fps"]!=fps and Settings.read_preferences(Settings.SAVE_PATH,Vector2i(1920,1080))["show_fps"]!=fps,"actual FPS hotkey persistence isolated")
	settings.toggle_fps()
	check(Settings.read_preferences(Settings.SAVE_PATH,Vector2i(1920,1080))["show_fps"]==fps,"atomic overwrite settings")
	var profile:=BattleUnlocks.new()
	profile.gold=50
	profile.owned=BattleUnlocks.STARTING_WEAPON_BIT
	profile.starting_weapon=2
	profile.army_xp[0]=6
	profile.army_ranks[0]=2
	check(profile.save_profile(),"real default profile path isolated")
	var reread:=BattleUnlocks.new()
	reread.load_profile()
	check(reread.gold==50 and reread.starting_weapon==2 and reread.army_ranks[0]==2,"profile roundtrip")
	var cfg:=ConfigFile.new()
	cfg.set_value("battle","gold",{"bad":1})
	cfg.set_value("battle","owned",-1)
	cfg.set_value("battle","starting_weapon",["bad"])
	cfg.set_value("army","xp","not an array")
	cfg.set_value("army","ranks",true)
	cfg.set_value("army","stage_claims",PackedInt32Array([2147483647]))
	check(Persistence.replace(cfg,profile.path)==OK,"write malformed field fixture")
	reread.load_profile()
	check(reread.gold==0 and reread.owned==0 and reread.starting_weapon==1,"malformed fields and stale weapon reset safely")
	check(reread.army_xp[0]==0 and reread.army_ranks[0]==0 and reread.army_claims[0]==BattleUnlocks.ARMY_ROLE_MASK,"malformed army fields default and mask")
	var missing: String="user://absent_dir/profile.cfg"
	profile.path=missing
	var old:=profile.gold
	profile.select(0)
	check(profile.save_error and profile.gold==old and profile.starting_weapon==2,"failed save rolls back purchase selection")
	var blocked: String="user://blocked_config"
	DirAccess.make_dir_absolute(blocked)
	check(Persistence.replace(cfg,blocked)!=OK and DirAccess.dir_exists_absolute(blocked) and no_pending(),"failed replacement preserves destination and removes temporary file")
	DirAccess.remove_absolute(blocked)
	profile.path=BattleUnlocks.SAVE_PATH
	check(profile.save_profile() and not profile.save_error,"save recovers after failure")
	reread.load_profile()
	check(not reread.save_error and reread.gold==50,"valid reload clears failure")
	# No live file touched: actual arena boot reads only the sandbox profile.
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	check(a.forest_start and a._engine6_selected and a.unlocks.gold==50 and a.weapons.selected==2,"native campaign reads isolated starting weapon")
	a._begin_entry_combat()
	for i in 90:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		a._physics_process(1.0/60.0)
	check(is_instance_valid(a._engine6),"native owner active")
	a._input(key(KEY_G))
	check(not a.shop_open,"G cannot open arsenal during live battle")
	a.player_hp=0.0
	a._input(key(KEY_G))
	check(a.shop_open,"G opens existing arsenal on native defeat")
	var previous: int=a.unlocks.starting_weapon
	a._input(key(KEY_1))
	check(a.unlocks.starting_weapon==posmod(previous+1,3),"arsenal selection updates existing unlock")
	check(a.weapons.selected==2,"arsenal input does not change current combat slot")
	a._input(key(KEY_ESCAPE))
	check(not a.shop_open and not a.pause_menu.visible and not paused,"ESC closes arsenal only")
	a._input(key(KEY_G))
	a._input(key(KEY_R))
	check(not a.shop_open and a.forest_start and a.player_hp==a.player_target.max_hp,"R resets through arsenal")
	check(a.weapons.selected==a.unlocks.starting_weapon,"new run uses selected starting weapon")
	reread.load_profile()
	check(reread.starting_weapon==a.unlocks.starting_weapon,"native arsenal choice persists")
	a._practice=true
	a.player_hp=0.0
	a._input(key(KEY_G))
	check(not a.shop_open,"practice does not access arsenal")
	a.free()
	await process_frame
	check(no_pending(),"no leftover pending files")
	print("PERSISTENCE_ARSENAL checks=",checks," failures=",failures)
	quit(int(failures>0))
