extends SkeletonModifier3D
# Swings the upper arms a little away from the body, so the hands do not sink into his big belly.

var angle := 0.45
var _bones: Array[int] = []


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).to_lower().begins_with("upperarm"):
				_bones.append(i)
	for b in _bones:
		var g := sk.get_bone_global_pose(b)
		var side := signf(g.origin.x)
		g.basis = Basis(Vector3(0, 0, 1), angle * side) * g.basis
		sk.set_bone_global_pose(b, g)
