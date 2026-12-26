extends Node

var _cache: Dictionary = {}
var _tex_cache: Dictionary = {}


func load_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var path = "res://assets/textures/" + filename
	if ResourceLoader.exists(path):
		var t = load(path)
		_tex_cache[filename] = t
		return t
	return null


func get_pbr(name: String, uv_scale: Vector3 = Vector3.ONE, albedo_tint: Color = Color.WHITE, normal_scale: float = 1.25, triplanar: bool = false, rough_mult: float = 1.0, metallic_val: float = 0.0) -> StandardMaterial3D:
	var key = "%s_%s_%s_%.2f_%s_%.2f_%.2f" % [name, str(uv_scale), albedo_tint.to_html(), normal_scale, str(triplanar), rough_mult, metallic_val]
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo_tint
	var c = load_tex(name + "_color.jpg")
	if c:
		mat.albedo_texture = c
	var n = load_tex(name + "_normal.jpg")
	if n:
		mat.normal_enabled = true
		mat.normal_texture = n
		mat.normal_scale = normal_scale
	var r = load_tex(name + "_rough.jpg")
	if r:
		mat.roughness_texture = r
		mat.roughness = rough_mult
	else:
		mat.roughness = 0.72 * rough_mult
	var m = load_tex(name + "_metal.jpg")
	if m:
		mat.metallic_texture = m
		mat.metallic = 1.0
	else:
		mat.metallic = metallic_val

	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


func get_decal_mat(tex_name: String, alpha_cut: bool = false, emission_color: Color = Color.BLACK, additive: bool = false) -> StandardMaterial3D:
	var key = "decal_%s_%s_%s_%s" % [tex_name, str(alpha_cut), emission_color.to_html(), str(additive)]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex(tex_name)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if alpha_cut else BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if emission_color != Color.BLACK:
		mat.emission_enabled = true
		mat.emission = emission_color
		mat.emission_energy_multiplier = 2.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.85
	_cache[key] = mat
	return mat


func apply_pbr_to_model(root: Node, mat: Material, mat_name_filter: String = "") -> void:
	if root is MeshInstance3D and root.mesh != null:
		for s in range(root.mesh.get_surface_count()):
			var sm = root.mesh.surface_get_material(s)
			if mat_name_filter == "" or (sm != null and sm.resource_name.to_lower().contains(mat_name_filter.to_lower())):
				root.set_surface_override_material(s, mat)
	for child in root.get_children():
		apply_pbr_to_model(child, mat, mat_name_filter)
