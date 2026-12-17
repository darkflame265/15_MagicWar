extends RefCounted

const SHADER := preload("res://battlefield/meadow_wind.gdshader")
var materials: Array[ShaderMaterial]=[]
var weather:=Vector4.ZERO
var next_gust:=1.8
var gust:=0

func _init() -> void:
	for i in 3:
		var m:=ShaderMaterial.new()
		m.shader=SHADER
		m.set_shader_parameter("fabric",i)
		materials.append(m)

func advance(clock: float, player: Vector2, dash: bool, delta: float) -> void:
	var centre:=(clock-next_gust)*350.0-240.0
	if centre>1540.0:
		gust+=1
		next_gust=clock+2.3+2.0*sin(gust*7.57)
		centre=-240
	weather=Vector4(clock,centre,1.35 if gust%3==1 else 0.72,1.0 if dash else maxf(0,weather.w-delta*3.5))
	for m in materials:m.set_shader_parameter("weather",weather)
	materials[0].set_shader_parameter("traveller",player)

func at(x: float) -> float:
	var dx:=(x-weather.y)/230.0
	return 0.16+0.16*sin(weather.x*2.3-x*0.009)+weather.z*maxf(0,1.0-dx*dx)
