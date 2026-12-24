@tool
extends EditorPlugin
## Puts the Android libraries into the game's Gradle builds (see export.gd).

var _export := preload("export.gd").new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
