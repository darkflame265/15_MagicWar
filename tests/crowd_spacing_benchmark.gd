extends SceneTree
## Headless CPU-only A/B: real BattalionBattle.advance, fixed roster, no rendering.
## Bullet spawn is included, flight/collision is excluded and cleared each tick.
## --counts=100,200,500,1000 --repeats=10 --ticks=600
const Fixture = preload("res://tests/crowd_spacing_test.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var fixture := Fixture.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var counts := [100,200]
	var repeats := 2
	var ticks := 120
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts.clear()
			for value in arg.get_slice("=",1).split(","):
				counts.append(int(value))
		elif arg.begins_with("--repeats="):
			repeats = maxi(1,int(arg.get_slice("=",1)))
		elif arg.begins_with("--ticks="):
			ticks = maxi(60,int(arg.get_slice("=",1)))
	var bullets := BulletField.new()
	root.add_child(bullets)
	for n in counts:
		for rep in repeats:
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				var b: BattalionBattle = fixture.make_battle(enabled)
				var role_list := [ROLE.MAGE,ROLE.RANGED,ROLE.SKELETON,ROLE.SHIELD,ROLE.CLERIC]
				var melee: Array[BattalionBattle.Soldier] = []
				for i in n:
					var role: int = role_list[i%5]
					var unit: BattalionBattle.Soldier = fixture.add(b,role,0,Vector2(1000+(i%20)*18,1000+floori(i/20.0)*16))
					unit.max_hp=1000000.0
					unit.hp=unit.max_hp
					if unit.skeleton!=null:
						melee.append(unit)
				var boss := FieldBoss.new(Vector2(1600,1200),0.0)
				boss.active=true
				boss.hp=1000000.0
				boss.max_hp=boss.hp
				var before: Dictionary = fixture.metric(b)
				var samples := PackedFloat64Array()
				var swings := 0
				var participants := {}
				var damage_start := boss.hp
				for tick in ticks+60:
					if tick==60:
						damage_start=boss.hp
					var start := Time.get_ticks_usec()
					b.advance(DT,bullets,Vector2(800,1200),boss,1000000.0)
					var elapsed := Time.get_ticks_usec()-start
					if tick>=60:
						samples.append(elapsed/1000.0)
						# Outside timed region. Projectile flight is not simulated,
						# so boss HP loss measures actual melee damage only here.
						for unit in melee:
							if is_equal_approx(unit.skeleton.swing_at,b.clock+unit.skeleton.windup_time):
								swings+=1
								participants[unit]=true
					bullets.clear()
				var after: Dictionary = fixture.metric(b)
				if after.units!=n:
					printerr("INVALID ROSTER ",n," ",after)
					quit(1)
					return
				var sum := 0.0
				for value in samples:
					sum+=value
				samples.sort()
				var record := {"n":n,"repeat":rep,"candidate":enabled,"ticks":ticks,"mean_ms":sum/samples.size(),"p95_ms":samples[floori((samples.size()-1)*0.95)],"p99_ms":samples[floori((samples.size()-1)*0.99)],"before":before,"after":after,"melee_swings":swings,"melee_participants":participants.size(),"melee_damage":damage_start-boss.hp}
				print("CROWD_AB "+JSON.stringify(record))
	bullets.free()
	fixture.free()
	quit(0)
