class_name AltarGate
extends Node2D

const TEXTURE := preload("res://art/environment/passages/altar_gate_east.webp")
const SURFACE := preload("res://battlefield/altar_gate.gdshader")
const WIDTH := 166.0
const OPEN_TIME := 0.65

var _surface: ShaderMaterial
var _charge := -1.0

func _ready() -> void:
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	material = _surface

func present(in_forest: bool, open_age := -INF) -> void:
	visible = in_forest
	if not visible:
		return
	var charge := smoothstep(0.0, OPEN_TIME, open_age)
	if charge == _charge:
		return
	_charge = charge
	_surface.set_shader_parameter("charge", charge)

func _draw() -> void:
	var size := Vector2(WIDTH, WIDTH * TEXTURE.get_height() / TEXTURE.get_width())
	draw_texture_rect(TEXTURE, Rect2(-size * Vector2(0.38, 0.90), size), false)
