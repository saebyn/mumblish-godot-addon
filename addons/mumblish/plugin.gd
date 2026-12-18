@tool
extends EditorPlugin

var panel: Control

func _enter_tree() -> void:
	panel = preload("editor/panel.gd").new()
	panel.name = "Mumblish"
	EditorInterface.get_editor_main_screen().add_child(panel)
	_make_visible(false)

func _has_main_screen() -> bool:
	return true

func _get_plugin_name() -> String:
	return "Mumblish"

func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon("AudioStreamPlayer","EditorIcons")

func _make_visible(show: bool) -> void:
	if panel:
		panel.visible = show
		if not show:
			panel.stop()

func _exit_tree() -> void:
	panel.free()
