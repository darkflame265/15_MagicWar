@tool
extends EditorPlugin
var panel:Control

func _enter_tree():
	panel=preload("res://addons/magicwar/workbench.gd").new()
	EditorInterface.get_editor_main_screen().add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_make_visible(false)

func _has_main_screen()->bool:return true
func _get_plugin_name()->String:return "MagicWar"
func _get_plugin_icon()->Texture2D:return EditorInterface.get_base_control().get_theme_icon("TileMap","EditorIcons")
func _make_visible(on:bool):
	if is_instance_valid(panel):panel.visible=on
func _exit_tree():
	if is_instance_valid(panel):panel.queue_free()
