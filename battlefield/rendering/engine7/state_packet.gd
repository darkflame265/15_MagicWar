extends RefCounted
## Experimental Engine 7 presentation ABI v1. No gameplay ownership.
## Four RGBA32F texels / unit (64 bytes), stable native roster order.
## IDs remain int64 on CPU, never converted to shader floats.
const SCHEMA := 1
const ROW_TEXELS := 4
const ROW_FLOATS := ROW_TEXELS * 4
const ROW_BYTES := ROW_FLOATS * 4
const SOURCE_STRIDE := 16 # Existing campaign_roster_packet ABI.
const META_STRIDE := 6
const MAX_ROWS := 5000
const ACTIVE := 1
const UNDEAD := 2
const STUNNED := 4
const ROLE_SHIELD := 0

var tick := -1
var clock := 0.0
var ids := PackedInt64Array()
var rows := PackedFloat32Array()
var builds := 0
var reused_ticks := 0

# meta per stable slot: role, team, undead, formation, squad, max HP.
# In the future native Snapshot publication writes this ABI directly,
# rather than copying the older specialist mirror.
func publish(source_ids: PackedInt64Array, source: PackedFloat64Array, meta: PackedFloat32Array, next_tick: int, next_clock: float) -> bool:
	if next_tick < 0 or next_tick < tick or not is_finite(next_clock):
		return false
	if next_tick == tick:
		# Caller must only publish immutable native snapshots; a new stage
		# owns a new packet. Do not scan rows on a repeated render frame.
		reused_ticks += 1
		return true
	var n := source_ids.size()
	if n < 1 or n > MAX_ROWS or source.size() != n * SOURCE_STRIDE or meta.size() != n * META_STRIDE:
		return false
	if tick >= 0 and ids != source_ids:
		return false # Lifetime / roster topology change: new publisher.
	var next := PackedFloat32Array()
	next.resize(n * ROW_FLOATS)
	var seen: Dictionary = {}
	for i in n:
		var k := i * SOURCE_STRIDE
		var m := i * META_STRIDE
		var b := i * ROW_FLOATS
		var uid := source_ids[i]
		if uid <= 0 or seen.has(uid):
			return false
		seen[uid] = true
		for j in [0,1,2,3,4,5,6,7,13,14]:
			if not is_finite(source[k+j]):
				return false
		for j in META_STRIDE:
			if not is_finite(meta[m+j]):
				return false
		if meta[m+5] <= 0.0 or not meta[m+2] in [0.0,1.0] or not source[k+7] in [0.0,1.0] or not meta[m+1] in [0.0,1.0] or is_nan(source[k+11]):
			return false
		for j in [0,1,2,3,4]:
			if meta[m+j] != floorf(meta[m+j]) or meta[m+j] < 0.0 or meta[m+j] > 16777215.0:
				return false
		if meta[m] > 10.0:
			return false
		var flags := (ACTIVE if source[k+7] != 0.0 and source[k+6] > 0.0 else 0) | (UNDEAD if meta[m+2] != 0.0 else 0) | (STUNNED if next_clock < source[k+11] else 0)
		# Four texels: previous/current, velocity/facing, HP/maxHP/flags/role,
		# team/formation/squad/reserved. No vertex or triangle arrays.
		next[b]=source[k+13];next[b+1]=source[k+14];next[b+2]=source[k];next[b+3]=source[k+1]
		next[b+4]=source[k+2];next[b+5]=source[k+3];next[b+6]=source[k+4];next[b+7]=source[k+5]
		next[b+8]=source[k+6];next[b+9]=meta[m+5];next[b+10]=float(flags);next[b+11]=meta[m]
		next[b+12]=meta[m+1];next[b+13]=meta[m+3];next[b+14]=meta[m+4];next[b+15]=0.0
		for j in ROW_FLOATS:
			if not is_finite(next[b+j]):
				return false
	# Atomic publication: invalid input never partially replaces old rows.
	rows=next
	ids=source_ids.duplicate()
	tick=next_tick
	clock=next_clock
	builds+=1
	return true

func publish_native(host: IndependentBattleHost, meta: PackedFloat32Array) -> bool:
	var before: Dictionary=host.frame_info()
	if not before.has("tick"):
		return false
	var next_tick: int=before.tick
	if next_tick==tick:
		reused_ticks+=1
		return true
	var packet: Array=host.campaign_roster_packet()
	var after: Dictionary=host.frame_info()
	if packet.size()!=2 or before.tick!=after.get("tick",-1) or before.clock!=after.get("clock",INF):
		return false
	return publish(packet[0],packet[1],meta,next_tick,before.clock)

func bytes() -> PackedByteArray:
	return rows.to_byte_array()

func plain_shields_supported() -> bool:
	if tick<0 or ids.is_empty():
		return false
	for i in ids.size():
		var b:=i*ROW_FLOATS
		var flags:=int(rows[b+10])
		if int(rows[b+11])!=ROLE_SHIELD or (flags & UNDEAD)!=0 or (flags & ACTIVE)==0 or rows[b+8]!=rows[b+9]:
			return false
	return true
