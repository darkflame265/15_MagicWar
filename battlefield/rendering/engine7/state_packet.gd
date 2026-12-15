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
	if source_schema==NATIVE_SCHEMA or next_tick < 0 or next_tick < tick or not is_finite(next_clock):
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
	source_schema=SCHEMA
	ids=source_ids.duplicate()
	tick=next_tick
	clock=next_clock
	builds+=1
	return true

func publish_legacy_native(host: IndependentBattleHost, meta: PackedFloat32Array) -> bool:
	if source_schema==NATIVE_SCHEMA:
		return false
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
	if source_schema==NATIVE_SCHEMA:
		return native_valid and native_plain_shields
	if tick<0 or ids.is_empty():
		return false
	for i in ids.size():
		var b:=i*ROW_FLOATS
		var flags:=int(rows[b+10])
		if int(rows[b+11])!=ROLE_SHIELD or (flags & UNDEAD)!=0 or (flags & ACTIVE)==0 or rows[b+8]!=rows[b+9]:
			return false
	return true

# Schema 2: packed arrays from the authoritative C++ Snapshot. This path
# never repacks a specialist roster or synthesizes visual attributes in GDScript.
const NATIVE_SCHEMA := 2
const POSE_FLOATS := 24
const INFO_FLOATS := 16
const BULLET_FLOATS := 16
const TRACE_FLOATS := 8
const MAX_PROJECTILES := 20000
var source_schema := 0
var native_epoch := -1
var native_owner := 0
var native_valid := false
var native_plain_shields := false
var pose := PackedFloat32Array()
var info := PackedFloat32Array()
var bullet_ids := PackedInt64Array()
var bullets := PackedFloat32Array()
var traces := PackedFloat32Array()

# Capability detection must be dynamic: the installed legacy DLL does not
# register these methods. A malformed schema-2 packet must never fall back
# to v1 silently. Legacy is only an explicitly requested diagnostic path.
func publish_native(host: IndependentBattleHost, meta := PackedFloat32Array(), allow_legacy := false) -> bool:
	var has_packet:=host.has_method("engine7_state_packet")
	var has_stats:=host.has_method("engine7_state_statistics")
	if has_packet!=has_stats:
		native_valid=false
		return false
	if not has_packet:
		if not allow_legacy or source_schema == NATIVE_SCHEMA:
			native_valid=false
			return false
		return publish_legacy_native(host,meta)
	native_valid=false
	var owner:=host.get_instance_id()
	var status: Variant=host.call("engine7_state_statistics")
	if not status is Dictionary:
		return false
	for key in ["schema","epoch","tick","displayed_tick"]:
		if typeof(status.get(key))!=TYPE_INT:
			return false
	if status.schema!=NATIVE_SCHEMA or status.epoch<=0 or status.displayed_tick<0 or typeof(status.get("displayed_clock"))!=TYPE_FLOAT or not is_finite(status.displayed_clock):
		return false
	if native_epoch>=0 and (owner!=native_owner or status.epoch!=native_epoch or status.displayed_tick<tick or status.displayed_clock<clock):
		return false
	# Same published snapshot: no dictionary of packed arrays, no row
	# scans, no API-boundary copy and no texture upload.
	if source_schema==NATIVE_SCHEMA and status.displayed_tick==tick:
		if status.displayed_clock!=clock or status.tick!=tick:
			return false
		native_valid=true
		reused_ticks+=1
		return true
	var data: Variant=host.call("engine7_state_packet")
	if not data is Dictionary or data.get("epoch")!=status.epoch or data.get("tick")!=status.displayed_tick or data.get("clock")!=status.displayed_clock:
		return false
	return _accept_native(data,owner)

func _whole(v: float, lo: int, hi: int) -> bool:
	return is_finite(v) and v==floorf(v) and v>=lo and v<=hi

func _finite_rows(values: PackedFloat32Array, stride: int, first_timer := -1, last_timer := -1) -> bool:
	for i in values.size():
		var slot:=i%stride
		if is_nan(values[i]) or (not is_finite(values[i]) and not (slot>=first_timer and slot<=last_timer)):
			return false
	return true

# Stage ownership is immutable for a packet instance. A new host/setup
# needs a new Packet and BodyBatch, even if tick/roster happen to match.
func _accept_native(data: Dictionary, owner: int) -> bool:
	native_valid=false
	# RefCounted ObjectID uses the high bit; signed GDScript IDs can be negative.
	if owner==0 or source_schema==SCHEMA:
		return false
	for key in ["schema","epoch","tick","payload_bytes"]:
		if typeof(data.get(key))!=TYPE_INT:
			return false
	if data.schema!=NATIVE_SCHEMA or data.epoch<=0 or data.tick<0 or typeof(data.get("clock"))!=TYPE_FLOAT or not is_finite(data.clock) or typeof(data.get("plain_shields"))!=TYPE_BOOL:
		return false
	if native_epoch>=0 and (owner!=native_owner or data.epoch!=native_epoch or data.tick<tick or data.clock<clock):
		return false
	for key in ["ids","bullet_ids"]:
		if typeof(data.get(key))!=TYPE_PACKED_INT64_ARRAY:
			return false
	for key in ["body","pose","info","bullets","traces"]:
		if typeof(data.get(key))!=TYPE_PACKED_FLOAT32_ARRAY:
			return false
	var n: int=data.ids.size()
	var b: int=data.bullet_ids.size()
	var t: int=data.traces.size()
	if n>MAX_ROWS or b>MAX_PROJECTILES or t>MAX_PROJECTILES*TRACE_FLOATS or t%TRACE_FLOATS!=0:
		return false
	if data.body.size()!=n*ROW_FLOATS or data.pose.size()!=n*POSE_FLOATS or data.info.size()!=n*INFO_FLOATS or data.bullets.size()!=b*BULLET_FLOATS:
		return false
	if data.payload_bytes!=(n*(ROW_FLOATS+POSE_FLOATS+INFO_FLOATS)+b*BULLET_FLOATS+t)*4:
		return false
	# Native Snapshot publication is immutable within (host, epoch, tick).
	# Do not walk the roster or convert arrays on repeated presentations.
	if data.tick==tick:
		if data.clock!=clock or n!=ids.size() or b!=bullet_ids.size() or t!=traces.size() or data.plain_shields!=native_plain_shields:
			return false
		reused_ticks+=1
		native_valid=true
		return true
	if native_epoch>=0 and data.ids!=ids:
		return false
	if not _finite_rows(data.body,ROW_FLOATS) or not _finite_rows(data.pose,POSE_FLOATS,4,13) or not _finite_rows(data.info,INFO_FLOATS) or not _finite_rows(data.bullets,BULLET_FLOATS,12,12) or not _finite_rows(data.traces,TRACE_FLOATS):
		return false
	var seen: Dictionary={}
	var plain:=n>0
	for i in n:
		var uid: int=data.ids[i]
		var k:=i*ROW_FLOATS
		var p:=i*POSE_FLOATS
		var h:=i*INFO_FLOATS
		if uid<=0 or seen.has(uid) or data.body[k+9]<=0 or not _whole(data.body[k+10],0,15) or not _whole(data.body[k+11],0,10) or data.body[k+11]==5 or not _whole(data.body[k+12],0,1) or not _whole(data.body[k+13],-16777215,16777215) or not _whole(data.body[k+14],-16777215,16777215) or data.body[k+15]!=0:
			return false
		if not _whole(data.pose[p+15],0,255) or not _whole(data.pose[p+16],0,16777215) or data.pose[p+18]<=0 or not _whole(data.pose[p+19],-1,n-1):
			return false
		if not _whole(data.info[h],0,1) or not _whole(data.info[h+6],0,2):
			return false
		seen[uid]=true
		var flags:=int(data.body[k+10])
		plain=plain and data.body[k+11]==ROLE_SHIELD and (flags & ACTIVE)!=0 and (flags & (UNDEAD|8))==0 and data.body[k+8]==data.body[k+9] and (data.body[k+6]!=0 or data.body[k+7]!=0) and data.clock-data.pose[p+4]>=.12
	for i in b:
		var k:=i*BULLET_FLOATS
		# Most ordinary native projectiles have serial zero. Preserve slots;
		# do not assert uniqueness or use serial as a persistent instance ID.
		if data.bullet_ids[i]<0 or not _whole(data.bullets[k+6],0,1) or not _whole(data.bullets[k+7],0,10) or not _whole(data.bullets[k+10],0,1) or not _whole(data.bullets[k+11],0,1) or not _whole(data.bullets[k+13],0,1):
			return false
		var life: float=data.bullets[k+12]
		# Native troop arrows have no timeout, unlike player projectiles.
		if life<=0 or (not is_finite(life) and not (life==INF and data.bullets[k+7]==1 and data.bullets[k+11]==0)):
			return false
	for i in int(t/TRACE_FLOATS):
		var k:=i*TRACE_FLOATS
		if data.traces[k+5]<0 or not _whole(data.traces[k+6],0,2) or data.traces[k+7]!=0:
			return false
	if plain!=data.plain_shields:
		return false
	# The native API transfers independent packed arrays. Take ownership
	# without another per-unit conversion or GDScript copy.
	ids=data.ids
	rows=data.body
	pose=data.pose
	info=data.info
	bullet_ids=data.bullet_ids
	bullets=data.bullets
	traces=data.traces
	tick=data.tick
	clock=data.clock
	native_owner=owner
	native_epoch=data.epoch
	source_schema=NATIVE_SCHEMA
	native_plain_shields=plain
	native_valid=true
	builds+=1
	return true
