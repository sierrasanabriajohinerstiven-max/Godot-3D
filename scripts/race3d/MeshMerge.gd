class_name MeshMerge
extends RefCounted
## Funde las piezas fijas de un modelo hecho de muchas mallas pequeñas: dentro de cada nodo, las
## MeshInstance3D hijas sin hijos (y que nadie mueve) se juntan en una sola malla con una
## superficie por material. Mismo aspecto, muchas menos llamadas de dibujo.


## `keep`: nodos que el código anima o muestra/oculta (no se tocan).
static func merge_static(root: Node, keep: Array) -> void:
	var keep_set := {}
	for k in keep:
		if k is Node:
			keep_set[k] = true
	var stack: Array[Node] = [root]
	var parents: Array[Node] = []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		parents.append(n)
		for ch in n.get_children():
			stack.append(ch)
	for p in parents:
		_merge_children(p, keep_set)


static func _merge_children(parent: Node, keep_set: Dictionary) -> void:
	var groups := {}   ## material → Array de [malla, transformación]
	var victims: Array[MeshInstance3D] = []
	for ch in parent.get_children():
		var mi := ch as MeshInstance3D
		if mi == null or keep_set.has(mi) or mi.get_child_count() > 0 or mi.mesh == null or not mi.visible:
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if not groups.has(mat):
				groups[mat] = []
			(groups[mat] as Array).append([mi.mesh, s, mi.transform])
		victims.append(mi)
	if victims.size() < 2:
		return
	var out := ArrayMesh.new()
	for mat: Material in groups:
		var st := SurfaceTool.new()
		for item: Array in groups[mat]:
			st.append_from(item[0], item[1], item[2])
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	for mi in victims:
		parent.remove_child(mi)
		mi.queue_free()
	var merged := MeshInstance3D.new()
	merged.name = "Merged"
	merged.mesh = out
	parent.add_child(merged)
