extends SceneTree
## Saves a rebuilt ship's one material to assets/models/ships/<name>.tres (the imported glb's own, its maps by path), so
## its one-mesh version wears it without loading the parts. Run by tools/ship_import.sh after the import.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/ship_mat.gd -- <name>


func _initialize() -> void:
	for n: String in OS.get_cmdline_user_args():
		var root := (load("res://assets/models/ships/%s.glb" % n) as PackedScene).instantiate()
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		var m := ((meshes[0] as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		var path := "res://assets/models/ships/%s.tres" % n
		var tris := 0
		for mi: MeshInstance3D in meshes:
			tris += mi.mesh.get_faces().size() / 3
		print("MAT ", n, " saved ", ResourceSaver.save(m, path) == OK, " maps ", m.albedo_texture.resource_path, " ",
			m.albedo_texture.get_size(), m.normal_texture.get_size(), m.emission_texture.get_size(), " parts ", meshes.size(), " tris ", tris)
		root.free()
	quit()
