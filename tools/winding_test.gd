extends SceneTree
# Empirically determines Godot's front-face winding vs normals.

func _init() -> void:
	var pm := PlaneMesh.new()
	var arr: Array = pm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var a: Vector3 = verts[idx[0]]
	var b: Vector3 = verts[idx[1]]
	var c: Vector3 = verts[idx[2]]
	var cross: Vector3 = (b - a).cross(c - a)
	print("PlaneMesh tri cross=", cross, " stored normal=", norms[idx[0]], " dot=", cross.dot(norms[idx[0]]))
	var qm := QuadMesh.new()
	var arr2: Array = qm.get_mesh_arrays()
	var v2: PackedVector3Array = arr2[Mesh.ARRAY_VERTEX]
	var n2: PackedVector3Array = arr2[Mesh.ARRAY_NORMAL]
	var i2: PackedInt32Array = arr2[Mesh.ARRAY_INDEX]
	var a2: Vector3 = v2[i2[0]]
	var b2: Vector3 = v2[i2[1]]
	var c2: Vector3 = v2[i2[2]]
	print("QuadMesh v0..3=", v2, " idx=", i2, " cross=", (b2 - a2).cross(c2 - a2), " normal=", n2[i2[0]])
	# SurfaceTool test: triangle CCW seen from +Y with cross up, then generate_normals.
	for order in [[Vector3(-1, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, -1)], [Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(1, 0, 1)]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in order:
			st.add_vertex(p)
		st.generate_normals()
		var m: ArrayMesh = st.commit()
		var a3: Array = m.surface_get_arrays(0)
		var vv: PackedVector3Array = a3[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a3[Mesh.ARRAY_NORMAL]
		var cc: Vector3 = (vv[1] - vv[0]).cross(vv[2] - vv[0])
		print("SurfaceTool order=", order, " tri cross=", cc, " generated normal=", nn[0], " dot=", cc.dot(nn[0]))
	quit(0)
