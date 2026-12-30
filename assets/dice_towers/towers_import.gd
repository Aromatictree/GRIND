@tool
extends EditorScenePostImport
# Import script for the dice tower models (mimic_chest, purple_worm, weeping_willow .glb).
# Their colours are stored per vertex; Godot's glTF importer leaves "Vertex Color > Use as Albedo" off,
# which would show them white. This turns it on (and sRGB) for every material when the file is imported.
# Built by Claude, 2026-12-03, for the Guild page dice towers (preview v3).


func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat:
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = false  # the .glb stores linear colours, as glTF asks
	return scene
