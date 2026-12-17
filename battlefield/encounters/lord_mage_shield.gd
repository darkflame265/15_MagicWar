extends RefCounted
const SCAN_INTERVAL := 0.1
const PREDICT_SECONDS := 0.45
const THREAT_LIMIT := 3
const MIN_HOLD := 0.4
const DRAIN := 12.0
var shield := PlayerShield.new()
var mana := 20.0
var ready_at := 0.0
var scan_at := 0.0
var started_at := -INF
var phase := 1

func tick(now: float, delta: float, center: Vector2, hit_radius: float, body_id: int, bullets: BulletField, current_phase: int, beam_threat := false) -> void:
	phase = current_phase
	shield.ink = Color("#ff819f") if phase==2 else Color("#c69aff")
	shield.enhanced = true
	var capacity := 30.0 if phase==2 else 20.0
	if not shield.active:
		mana = minf(capacity,mana+(22.0 if phase==2 else 15.0)*delta)
	if shield.active:
		mana = maxf(0.0,mana-DRAIN*delta)
		if mana<=0.0:
			finish(now,center,true)
			return
		if now-started_at >= (2.0 if phase==2 else 1.5):
			finish(now,center,false)
			return
	elif now<ready_at or mana<(15.0 if phase==2 else 10.0):
		return
	if now<scan_at:
		return
	scan_at = now+SCAN_INTERVAL
	if shield.active:
		if now-started_at>=MIN_HOLD and not beam_threat and bullets.count_incoming(center,shield.radius,1,PREDICT_SECONDS,body_id,1)==0:
			finish(now,center,false)
		return
	if beam_threat or bullets.count_incoming(center,hit_radius,1,PREDICT_SECONDS,body_id,THREAT_LIMIT,true)>=THREAT_LIMIT:
		started_at = now
		shield.press(mana)

# A freshly cast ray can arrive between the periodic projectile scans.
func react_to_beam(now: float, current_phase: int) -> void:
	if shield.active or now<ready_at or mana<(15.0 if current_phase==2 else 10.0):return
	phase=current_phase
	started_at=now
	shield.press(mana)

func absorb_beam(damage: float, center: Vector2, tip: Vector2, axis: Vector2, now: float) -> bool:
	var left:=shield.absorb_beam(mana,damage,center,tip,axis)
	mana=maxf(0.0,left)
	if mana<=0.0:ready_at=now+cooldown_for(phase)
	return left>=0.0

static func cooldown_for(current_phase: int) -> float:
	return 1.0 if current_phase == 2 else 2.0

func finish(now: float, center: Vector2, broken: bool) -> void:
	if not shield.active:
		return
	if broken:
		shield.deplete(center)
	else:
		shield.release()
	if broken:
		mana = 0.0
	ready_at = now+cooldown_for(phase)

func resolve_mana(remaining: float, now: float, center: Vector2) -> void:
	mana = remaining
	if mana<=0.0:
		finish(now,center,true)

func interrupt(now: float, center: Vector2) -> void:
	finish(now,center,false)

func reset() -> void:
	shield.reset()
	mana = 20.0
	ready_at = 0.0
	scan_at = 0.0
	started_at = -INF

func record_contact(point: Vector2, axis: Vector2, interior: bool, now: float) -> void:
	if interior:
		shield.record_purge(point,axis,now)
	else:
		shield.record_impact(axis,now)
