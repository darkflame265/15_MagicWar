extends SceneTree
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const Books = preload("res://battlefield/encounters/lord_grimoire_library.gd")
const Palette = preload("res://battlefield/encounters/lord_spell_palette.gd")
const Field = preload("res://battlefield/encounters/boss_pattern_field.gd")
const EXPECTED := ["Aimed volley", "Crimson convergence", "Royal rings", "Judgment beam", "Crimson sanctuary", "Royal blades", "Cross judgment", "Crossing walls"]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)

func verify_bag(boss: Mage, phase: int) -> void:
	boss._pattern_rng.seed = 917 + phase
	boss.phase = phase
	boss.tuning = Mage.Patterns.profile(phase)
	boss._spell_bag.clear()
	boss._reserved_spell = -1
	boss._last_spell = -1
	var previous := -1
	var valid := true
	for cycle in 20:
		var bag := {}
		for i in 8:
			var selected := boss._next_spell()
			valid = valid and selected >= 0 and selected < 8 and selected != previous and not bag.has(selected)
			bag[selected] = true
			previous = selected
		valid = valid and bag.size() == 8
	check(valid, "phase %d: twenty complete eight-spell bags without repeats" % phase)
	check(not boss.tuning.has("collapse"), "phase %d: no ninth tuning" % phase)

func run() -> void:
	check(Mage.NAMES == EXPECTED, "exact original eight spells in stable order")
	check(Mage.Spell.size() == 8 and Mage.Spell.WALLS == 7, "spell enum has eight entries")
	check(Books.NAMES.size() == 8, "eight book assets")
	check(Palette.COLORS.size() == 8, "eight spell colors")
	check(Field.Shape.size() == 2, "only original hazard shapes")
	var standalone := Mage.new(Vector2.ZERO,0.0)
	verify_bag(standalone, 1)
	verify_bag(standalone, 2)
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	if not is_instance_valid(arena._development_maps):
		check(false, "development menu available")
		quit(1)
		return
	arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
	var boss: Mage = arena.field_boss
	check(arena._practice and arena._engine6_selected, "native practice entry")
	check(boss != null, "boss exists")
	if boss == null:
		quit(1)
		return
	check(boss.grimoire_visual.library.cache.size() == 8, "practice prewarms exactly eight books")
	check(boss.grimoire_visual.library.get_book(8) == null, "ninth book unavailable")
	check(not boss.has_method("collapse_escape_exists"), "retired attack helper unavailable")
	verify_bag(boss, 1)
	verify_bag(boss, 2)
	arena._restart_lord_duel()
	boss = arena.field_boss
	check(boss != null and boss.grimoire_visual.library.cache.size() == 8, "retry retains eight books")
	verify_bag(boss, 1)
	print("BOSS_EIGHT_PATTERNS checks=", checks, " failures=", failures)
	quit(int(failures > 0))
