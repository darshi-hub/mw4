extends Node
class_name FxSpawner

# WebGL2 Compatibility-safe oriented quad decals, concrete dust plumes, sparks, smoke, and brass casings.
const MAX_DECALS := 96
static var _decals: Array[Node] = []
static var _decal_offset := 0


static func spawn_decal(parent: Node, tex_name: String, pos: Vector3, normal: Vector3, size: float = 0.14) -> void:
	if parent == null:
		return
	var q := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	q.mesh = quad
	q.material_override = MatLib.get_decal_mat(tex_name)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)

	_decal_offset = (_decal_offset + 1) % 12
	var n = normal.normalized()
	q.global_position = pos + n * (0.009 + float(_decal_offset) * 0.0007)
	var up = Vector3.UP if absf(n.y) < 0.96 else Vector3.RIGHT
	q.look_at(q.global_position + n, up)
	q.rotate_object_local(Vector3.FORWARD, randf() * TAU)

	_decals.append(q)
	while _decals.size() > MAX_DECALS:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


static func spawn_impact_burst(parent: Node, pos: Vector3, normal: Vector3, surface_type: String) -> void:
	if parent == null:
		return
	var n = normal.normalized()
	if surface_type == "concrete":
		spawn_decal(parent, "bullet_concrete.png", pos, n, randf_range(0.11, 0.17))
		AudioMgr.play_3d("impact_concrete", pos, -6.0, 28.0)
		_spawn_dust(parent, pos + n * 0.05, n, Color(0.68, 0.65, 0.60), 6, 0.36)
	elif surface_type == "metal":
		spawn_decal(parent, "bullet_concrete.png", pos, n, randf_range(0.08, 0.12))
		AudioMgr.play_3d("impact_metal", pos, -5.0, 32.0)
		_spawn_sparks(parent, pos + n * 0.04, n, 8)
		_spawn_dust(parent, pos + n * 0.05, n, Color(0.55, 0.55, 0.58), 3, 0.24)
	elif surface_type == "flesh":
		AudioMgr.play_3d("impact_flesh", pos, -3.5, 28.0)
		_spawn_dust(parent, pos, n, Color(0.42, 0.05, 0.04), 5, 0.26)
	else:
		spawn_decal(parent, "bullet_concrete.png", pos, n, randf_range(0.10, 0.15))
		AudioMgr.play_3d("impact_concrete", pos, -8.0, 26.0)
		_spawn_dust(parent, pos + n * 0.05, n, Color(0.56, 0.48, 0.36), 5, 0.30)


static func _spawn_dust(parent: Node, pos: Vector3, normal: Vector3, tint: Color, count: int, scale_max: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = count
	p.lifetime = 0.48
	var quad := QuadMesh.new()
	quad.size = Vector2(scale_max, scale_max)
	p.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = MatLib.load_tex("smoke_puff.png")
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.62)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 1.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	p.material_override = mat
	p.direction = normal
	p.spread = 42.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.8
	p.gravity = Vector3(0, -1.2, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.15
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var t = parent.get_tree().create_timer(0.85)
	t.timeout.connect(func(): if is_instance_valid(p): p.queue_free())


static func _spawn_sparks(parent: Node, pos: Vector3, normal: Vector3, count: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.98
	p.amount = count
	p.lifetime = 0.24
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.012, 0.11)
	p.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.78, 0.32)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.66, 0.18)
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mat
	p.particle_flag_align_y = true
	p.direction = normal
	p.spread = 52.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 12.0
	p.gravity = Vector3(0, -14.0, 0)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var t = parent.get_tree().create_timer(0.55)
	t.timeout.connect(func(): if is_instance_valid(p): p.queue_free())


static func spawn_brass_casing(parent: Node, pos: Vector3, right_dir: Vector3, up_dir: Vector3, forward_dir: Vector3) -> void:
	var b := RigidBody3D.new()
	b.mass = 0.02
	b.collision_layer = 0
	b.collision_mask = 1
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.008
	cs.height = 0.045
	col.shape = cs
	b.add_child(col)

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0045
	cyl.bottom_radius = 0.0055
	cyl.height = 0.038
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.68, 0.28)
	mat.metallic = 0.94
	mat.roughness = 0.24
	mi.material_override = mat
	mi.rotation_degrees.z = 90.0
	b.add_child(mi)

	parent.add_child(b)
	b.global_position = pos
	b.linear_velocity = right_dir * randf_range(2.2, 3.6) + up_dir * randf_range(1.4, 2.4) + forward_dir * randf_range(-0.6, 0.6)
	b.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-18, 18), randf_range(-24, 24))

	parent.get_tree().create_timer(0.32).timeout.connect(func():
		if is_instance_valid(b):
			AudioMgr.play_3d_variant("brass_clink", 3, b.global_position, -16.0, 14.0)
	)
	parent.get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(b):
			b.queue_free()
	)


static func spawn_tracer(parent: Node, start_pos: Vector3, end_pos: Vector3, color: Color = Color(1.0, 0.84, 0.45), duration: float = 0.055) -> void:
	var dist = start_pos.distance_to(end_pos)
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.016, 0.016, minf(dist, 3.8))
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var mid = start_pos.lerp(end_pos, 0.25 if dist > 5.0 else 0.5)
	mi.global_position = mid
	mi.look_at(end_pos, Vector3.UP if absf((end_pos - start_pos).normalized().y) < 0.95 else Vector3.RIGHT)
	var tw = parent.create_tween()
	tw.tween_property(mi, "global_position", end_pos, duration)
	tw.tween_callback(mi.queue_free)
