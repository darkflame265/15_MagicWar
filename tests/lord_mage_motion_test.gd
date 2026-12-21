extends SceneTree
## Lord body motion contract: the boss never glides while casting, and pose /
## facing changes stay readable. Uses only fields shared with older builds so the
## same probe can measure a baseline.
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const DT := 1.0/60.0
var failures := 0

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func casting(boss: Mage, now: float) -> bool:
	return boss.aiming or boss.wave>0 or now<boss.beam_until or boss.blades.busy() or not boss.convergence_queue.is_empty() or now-boss.release_at<0.25

func run() -> void:
	var field := Rect2(0,0,1600,1100)
	var bullets := BulletField.new()
	root.add_child(bullets)
	var barriers := BarrierSystem.new()
	var boss := Mage.new(Vector2(800,420),0.0)
	boss.arena_field = field
	boss.opening_done = true
	boss.activate_for_combat(0.0)
	var player := Vector2(800,900)
	var cast_ticks := 0
	var cast_slides := 0
	var move_ticks := 0
	var flips := 0
	var last_face: float = boss.body_animation.facing
	var cast_flips := 0
	var threat_injections := 0
	for tick in 60*90:
		barriers.clock = tick*DT
		var now := barriers.clock
		# Player strafes so facing has a reason to change.
		player.x = 800.0+sin(now*0.7)*500.0
		# Simulated melee pressure from 30 s to 60 s.
		if now>=30.0 and now<60.0 and tick%30==0:
			boss.retreat_goal = boss.position+Vector2(-1 if tick%60==0 else 1,0.3).normalized()*220.0
			threat_injections += 1
		var before := boss.position
		var was_casting := casting(boss,now)
		boss.advance(DT,player,Vector2.ZERO,Vector2.ZERO,barriers,bullets,PackedVector2Array(),false,false,null,field)
		if boss.hp<=0.0 or boss.awakening:
			break
		var moved := boss.position.distance_to(before)>0.01
		if was_casting and casting(boss,now):
			cast_ticks += 1
			if moved:
				cast_slides += 1
			if boss.body_animation.facing!=last_face:
				cast_flips += 1
		if moved:
			move_ticks += 1
		if boss.body_animation.facing!=last_face:
			flips += 1
			last_face = boss.body_animation.facing
	print("LORD_MOTION cast_ticks=%d cast_slides=%d move_ticks=%d facing_flips=%d cast_flips=%d threats=%d" % [cast_ticks,cast_slides,move_ticks,flips,cast_flips,threat_injections])
	check(cast_ticks>600,"boss spends real time casting")
	check(cast_slides==0,"no movement while casting or releasing")
	check(cast_flips==0,"facing locked for the whole cast")
	check(move_ticks>120,"boss still repositions between spells")
	check(flips<60,"facing changes stay infrequent")
	bullets.free()
	print("LORD_MOTION failures=%d" % failures)
	quit(1 if failures>0 else 0)
