extends SceneTree
const Blades = preload("res://battlefield/encounters/lord_mage_blades.gd")
const Patterns = preload("res://battlefield/encounters/lord_mage_patterns.gd")
const Warning = preload("res://battlefield/encounters/blade_warning.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var field := Rect2(0,0,2400,1350)
	var player := Vector2(1200,675)
	for phase in [1,2]:
		var profile: Dictionary = Patterns.profile(phase).blade
		var blades := Blades.new()
		blades.rng.seed = 100+phase
		blades.begin(0.0,profile)
		var total := 0
		var last_spawn := -INF
		var varied := false
		var last_interval := -1.0
		for tick in 1800:
			var now := float(tick)/120.0
			var remaining := blades.remaining
			var fired := blades.advance(now,player,field,null)
			if blades.remaining<remaining and not blades.queue.is_empty():
				var item: Dictionary = blades.queue.back()
				var origin: Vector2 = item.origin
				assert(field.grow(-Blades.EDGE_MARGIN).has_point(origin))
				assert(origin.distance_to(player)>=float(profile.min_distance))
				assert(is_equal_approx(float(item.fire)-float(item.start),0.8))
				if last_spawn>=0.0:
					var interval := float(item.start)-last_spawn
					assert(interval>=float(profile.min_interval)-0.00001)
					assert(interval<=float(profile.max_interval)+1.0/120.0+0.00001)
					varied = varied or (last_interval>=0.0 and absf(interval-last_interval)>0.01)
					last_interval = interval
				last_spawn = float(item.start)
			for item in fired:
				assert(now>=float(item.fire))
				assert(bool(item.locked))
				total += 1
			if not blades.busy():
				break
		assert(total==int(profile.count) and varied)
		blades.begin(0.0,profile)
		blades.summon_due(0.0,player,field,null)
		var locked_at := 0.8-float(profile.lock)+0.001
		blades.advance(locked_at,player+Vector2(80,30),field,null)
		var first: Dictionary = blades.queue[0]
		var axis: Vector2 = first.direction
		assert(bool(first.locked))
		blades.advance(locked_at+0.01,player+Vector2(-80,90),field,null)
		assert(first.direction==axis)
		var warning := Warning.new()
		root.add_child(warning)
		warning.sync(blades.queue,blades.releases,locked_at,phase==2)
		assert(warning._ready_mesh.multimesh.visible_instance_count==blades.queue.size())
		blades.clear()
		warning.sync(blades.queue,blades.releases,1.0,phase==2)
		assert(warning._ready_mesh.multimesh.visible_instance_count==0)
		assert(not blades.busy())
		warning.queue_free()
	print("ROYAL BLADES PASS")
	quit()
