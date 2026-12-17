extends Node

const WIND:=preload("res://art/audio/village_entrance/breeze.wav")
const SOUNDS:={
	"water":preload("res://art/audio/village_a/water.wav"),
	"metal":preload("res://art/audio/work/anvil.wav"),
	"embers":preload("res://art/audio/village_a/embers.wav"),
	"market":preload("res://art/audio/village_a/market.wav"),
	"linen":preload("res://art/audio/village_entrance/linen.wav"),
	"straw":preload("res://art/audio/village_entrance/straw.wav"),
	"wood":preload("res://art/audio/village_entrance/wood.wav"),
	"stone":preload("res://art/audio/village_entrance/stone.wav"),
	"creak":preload("res://art/audio/village_entrance/creak.wav"),
	"peeps":preload("res://art/audio/village_entrance/peeps.wav"),
	"cluck":preload("res://art/audio/village_entrance/cluck.wav"),
	"flap":preload("res://art/audio/forest_path/wingbeats.wav")
}
var bed:=AudioStreamPlayer.new()
var voices:Array[AudioStreamPlayer2D]=[]
var next_call:=2.1
var next_fire:=0.5
var next_market:=0.1
var gust:=-1
var busy:=false
var cooldown:={}
var now:=0.0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(bed)
	var stream:=WIND.duplicate() as AudioStreamWAV
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=roundi(stream.mix_rate*stream.get_length())
	bed.stream=stream
	for i in 4:
		var voice:=AudioStreamPlayer2D.new()
		add_child(voice)
		voice.max_distance=890
		voices.append(voice)

func reset(active:bool) -> void:
	for voice in voices:voice.stop()
	bed.stop()
	next_call=2.1
	next_fire=0.5
	next_market=0.1
	now=0
	gust=-1
	busy=false
	cooldown.clear()
	if active and DisplayServer.get_name()!="headless":
		bed.volume_db=-34
		bed.play()

func play_at(sound:String,p:Vector2,level:float) -> void:
	if not bed.playing or now<cooldown.get(sound,-1.0):return
	for voice in voices:
		if voice.playing:continue
		cooldown[sound]=now+0.24
		voice.stream=SOUNDS[sound]
		voice.position=p
		voice.pitch_scale=1+0.09*sin(now*7.4)
		voice.volume_db=level-(6 if busy else 0)
		voice.play()
		break

func alarm(p:Vector2) -> void:
	play_at("flap",p,-16)

func advance(t:float,battle:bool,wind,flock,view:Rect2,market:bool, trading:bool) -> void:
	if not bed.playing:return
	now=t
	if market and not trading and next_market!=INF:
		next_market=INF
		for voice in voices:
			if voice.stream==SOUNDS["market"]:voice.stop()
	busy=battle
	var level:float= -40.0 if busy else -30.0+wind.at(view.get_center().x)*3
	bed.volume_db=move_toward(bed.volume_db,level,0.27)
	if market and t>=next_fire:
		next_fire=t+3.5
		for foot in [Vector2(1385,278),VillageA.HEARTH_FOOT]:
			if view.has_point(foot):play_at("embers",foot,-24)
	if busy:return
	if trading and t>=next_market and view.has_point(Vector2(962,477)):
		next_market=t+7.8
		play_at("market",Vector2(962,477),-31)
	if gust!=wind.gust and wind.weather.y>=1010:
		gust=wind.gust
		if market:
			if view.has_point(Vector2(833,472)):play_at("linen",Vector2(833,472),-21)
			if view.has_point(Vector2(1340,313)):play_at("creak",Vector2(1340,313),-31)
		elif view.has_point(VillageEntrance.ROADSIDE_STALL_FOOT):
			play_at("linen",VillageEntrance.ROADSIDE_STALL_FOOT,-21)
		if not market and gust%2 and view.has_point(VillageEntrance.STABLE_FOOT):
			play_at("creak",VillageEntrance.STABLE_FOOT,-31)
	if t>=next_call and not is_finite(flock.startled[0]):
		next_call=t+5.5+2.1*sin(1.3*t)
		if view.has_point(flock.feet[0]):
			play_at("peeps" if sin(t)>0 else "cluck",flock.feet[0],-27)
