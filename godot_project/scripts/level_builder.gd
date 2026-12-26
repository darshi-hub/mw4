extends Node3D
class_name LevelBuilder

# Builds "Operation: Concrete Dawn" — an interconnected hyperrealistic overcast CQB compound:
# Zone A (z: +20..-2): Rain-wet concrete/asphalt courtyard, shipping containers, Jersey barriers, sandbags, oil drums, hazard beacon
# Zone B (z: -2..-30): Breached multi-bay Brick & Concrete Warehouse, skylights with volumetric god-rays, flickering fluorescents, mezzanine ramp, cargo stacks
# Zone C (x: -14..-4, z: -22..-30): Security Command Room with ruggedized Intel Laptop & emergency red light
# Zone D (z: -30..-56): Rear Alley & Flare-Lit Extraction LZ Pad with billowing green extraction smoke

var intel_node: Node3D
var extract_pos := Vector3(0.0, 0.0, -47.0)
var flicker_lights: Array[Dictionary] = []
var rain_emitter: CPUParticles3D
var shaft_mats: Array[ShaderMaterial] = []


func build(root: Node3D) -> void:
	var asphalt_wet = MatLib.get_pbr("asphalt", Vector3(14, 14, 1), Color(0.86, 0.88, 0.90), 1.35, true)
	var conc_floor = MatLib.get_pbr("concrete_floor", Vector3(12, 12, 1), Color(0.88, 0.89, 0.88), 1.25, true)
	var conc_wall = MatLib.get_pbr("concrete_wall", Vector3(0.32, 0.32, 0.32), Color(0.86, 0.86, 0.84), 1.35, true)
	var brick = MatLib.get_pbr("brick", Vector3(0.45, 0.45, 0.45), Color(0.82, 0.78, 0.75), 1.45, true)
	var plaster = MatLib.get_pbr("plaster", Vector3(0.4, 0.4, 0.4), Color(0.80, 0.78, 0.74), 1.25, true)
	var corrugated_green = MatLib.get_pbr("corrugated", Vector3(0.5, 0.5, 0.5), Color(0.58, 0.66, 0.56), 1.35, true)
	var corrugated_blue = MatLib.get_pbr("corrugated", Vector3(0.5, 0.5, 0.5), Color(0.44, 0.54, 0.64), 1.35, true)
	var rust = MatLib.get_pbr("rust_metal", Vector3(0.5, 0.5, 0.5), Color(0.76, 0.72, 0.68), 1.2, true, 0.85, 0.75)
	var wood = MatLib.get_pbr("wood_planks", Vector3(0.6, 0.6, 0.6), Color(0.84, 0.78, 0.68), 1.25, true)
	var walkway = MatLib.get_pbr("metal_walkway", Vector3(0.8, 0.8, 0.8), Color(0.82, 0.84, 0.86), 1.2, true, 0.72, 0.82)
	var gravel = MatLib.get_pbr("gravel", Vector3(14, 14, 1), Color(0.82, 0.80, 0.76), 1.3, true)

	# --- 1. Ground planes ---
	_add_box(root, Vector3(0, -0.25, 10), Vector3(44, 0.5, 32), asphalt_wet, "concrete")     # Courtyard
	_add_box(root, Vector3(0, -0.25, -16), Vector3(34, 0.5, 30), conc_floor, "concrete")    # Warehouse slab
	_add_box(root, Vector3(0, -0.25, -44), Vector3(44, 0.5, 28), gravel, "concrete")        # Rear LZ yard
	# Asphalt road strip inside LZ
	_add_box(root, Vector3(0, -0.23, -47), Vector3(14, 0.5, 14), asphalt_wet, "concrete")

	# --- 2. Outer perimeter compound walls ---
	_add_box(root, Vector3(-19.5, 2.5, -15), Vector3(1.0, 5.2, 82), conc_wall, "concrete")
	_add_box(root, Vector3(19.5, 2.5, -15), Vector3(1.0, 5.2, 82), conc_wall, "concrete")
	_add_box(root, Vector3(0, 2.5, 24.5), Vector3(40, 5.2, 1.0), conc_wall, "concrete")
	_add_box(root, Vector3(0, 2.5, -56.5), Vector3(40, 5.2, 1.0), conc_wall, "concrete")

	# Contact AO base dark trim strips along perimeter walls
	var ao_mat := StandardMaterial3D.new()
	ao_mat.albedo_color = Color(0.04, 0.04, 0.04, 0.42)
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.roughness = 1.0

	# --- 3. Zone A: Rain-soaked Courtyard props & cover ---
	_place_model(root, "shipping_container.glb", Vector3(-9.5, 0, 8.5), 0.14, corrugated_green, "metal", Vector3(2.44, 2.55, 6.0))
	_place_model(root, "shipping_container.glb", Vector3(10.5, 0, 4.5), -0.30, corrugated_blue, "metal", Vector3(2.44, 2.55, 6.0))
	# Stacked container on left rear
	_place_model(root, "shipping_container.glb", Vector3(-13.8, 0, -0.2), 1.57, rust, "metal", Vector3(2.44, 2.55, 6.0))
	_place_model(root, "shipping_container.glb", Vector3(13.8, 0, 14.5), 0.05, corrugated_green, "metal", Vector3(2.44, 2.55, 6.0))

	# Jersey barriers forming tactical breach lanes
	_place_model(root, "jersey_barrier.glb", Vector3(-3.2, 0, 10.5), 0.18, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))
	_place_model(root, "jersey_barrier.glb", Vector3(3.6, 0, 9.2), -0.22, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))
	_place_model(root, "jersey_barrier.glb", Vector3(-0.2, 0, 3.8), 0.04, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))
	_place_model(root, "jersey_barrier.glb", Vector3(6.2, 0, 1.4), 0.6, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))

	# Sandbags & oil drums & military crates
	_place_model(root, "sandbag_wall.glb", Vector3(-5.8, 0, 2.2), 0.15, null, "wood", Vector3(2.5, 0.85, 0.55))
	_place_model(root, "sandbag_wall.glb", Vector3(5.2, 0, -4.5), -0.1, null, "wood", Vector3(2.5, 0.85, 0.55))
	for p in [Vector3(-6.2, 0, 12.2), Vector3(-5.4, 0, 12.5), Vector3(6.8, 0, 7.6), Vector3(7.4, 0, 7.1),
			  Vector3(11.0, 0, -10.0), Vector3(11.6, 0, -10.4), Vector3(-11.2, 0, -18.5), Vector3(8.5, 0, -37.0)]:
		_place_model(root, "oil_drum.glb", p, randf() * TAU, null, "metal", Vector3(0.6, 0.88, 0.6))

	for p in [Vector3(-2.5, 0, -8.5), Vector3(-2.5, 0.68, -8.5), Vector3(4.5, 0, -13.0),
			  Vector3(5.7, 0, -13.0), Vector3(5.1, 0.68, -13.0), Vector3(-8.5, 0, -15.5)]:
		_place_model(root, "tactical_crate.glb", p, randf_range(-0.18, 0.18), wood, "wood", Vector3(1.05, 0.68, 0.72))

	# Courtyard stencil signage & hazard stripe
	_add_stencil(root, "stencil_sector04.png", Vector3(-6.0, 2.6, -1.35), Vector3(0, 0, 0), Vector2(3.6, 1.8))
	_add_box(root, Vector3(0, 0.015, -1.6), Vector3(6.2, 0.03, 0.45), _make_hazard_mat(), "concrete")

	# Courtyard floodlight mast (cool industrial white-amber contrast!)
	_add_box(root, Vector3(14.5, 4.2, 10.5), Vector3(0.22, 8.4, 0.22), rust, "metal")
	_add_box(root, Vector3(-14.5, 4.2, 12.0), Vector3(0.22, 8.4, 0.22), rust, "metal")
	_add_lamp_fixture(root, Vector3(13.8, 7.8, 10.2), Color(1.0, 0.84, 0.62), 6.2, 22.0, false)
	_add_lamp_fixture(root, Vector3(-13.8, 7.8, 11.7), Color(0.84, 0.90, 1.0), 5.0, 22.0, false)

	# --- 4. Zone B: Breached Industrial Warehouse (z: -2 .. -30) ---
	# Front brick facade with wide central breach door & flanking doorway
	_add_box(root, Vector3(-10.2, 3.3, -2.0), Vector3(13.6, 6.6, 0.75), brick, "concrete")
	_add_box(root, Vector3(10.2, 3.3, -2.0), Vector3(13.6, 6.6, 0.75), brick, "concrete")
	_add_box(root, Vector3(0.0, 5.2, -2.0), Vector3(6.8, 2.8, 0.75), brick, "concrete") # lintel above main breach

	# Side warehouse walls
	_add_box(root, Vector3(-16.5, 3.3, -16.0), Vector3(0.8, 6.6, 28.0), brick, "concrete")
	_add_box(root, Vector3(16.5, 3.3, -16.0), Vector3(0.8, 6.6, 28.0), brick, "concrete")

	# Rear warehouse facade with open exit doorway to LZ alley
	_add_box(root, Vector3(-10.0, 3.3, -30.0), Vector3(13.6, 6.6, 0.75), brick, "concrete")
	_add_box(root, Vector3(10.0, 3.3, -30.0), Vector3(13.6, 6.6, 0.75), brick, "concrete")
	_add_box(root, Vector3(0.0, 5.2, -30.0), Vector3(6.8, 2.8, 0.75), brick, "concrete")

	# Steel structural columns inside warehouse
	for cx in [-7.5, 7.5]:
		for cz in [-8.0, -16.0, -24.0]:
			_add_box(root, Vector3(cx, 3.3, cz), Vector3(0.48, 6.6, 0.48), rust, "metal")
			_add_box(root, Vector3(cx, 0.08, cz), Vector3(0.85, 0.16, 0.85), ao_mat, "concrete", false)

	# Roof slabs with broken skylight gaps pouring volumetric shafts of overcast dawn light!
	_add_box(root, Vector3(-11.2, 6.75, -16.0), Vector3(11.4, 0.45, 29.0), conc_wall, "concrete")
	_add_box(root, Vector3(11.2, 6.75, -16.0), Vector3(11.4, 0.45, 29.0), conc_wall, "concrete")
	_add_box(root, Vector3(0.0, 6.75, -5.0), Vector3(11.0, 0.45, 6.5), conc_wall, "concrete")
	_add_box(root, Vector3(0.0, 6.75, -26.5), Vector3(11.0, 0.45, 7.5), conc_wall, "concrete")
	# Overhead steel trusses across skylight opening
	for tz in [-10.0, -13.5, -17.0, -20.5]:
		_add_box(root, Vector3(0.0, 6.45, tz), Vector3(12.0, 0.28, 0.28), rust, "metal")

	# Fake Volumetric God-Rays slanting down through skylight opening!
	_add_god_ray(root, Vector3(-0.6, 3.4, -14.2), Vector3(6.0, 8.2, 3.5), Color(0.70, 0.80, 0.90, 0.085))
	_add_god_ray(root, Vector3(1.2, 3.4, -18.5), Vector3(5.0, 8.2, 3.0), Color(0.74, 0.82, 0.92, 0.075))
	_add_god_ray(root, Vector3(0.0, 3.0, -2.5), Vector3(4.5, 6.4, 2.5), Color(0.68, 0.78, 0.86, 0.06))

	# Interior CQB partition walls (damaged plaster & drywall cover corridors!)
	_add_box(root, Vector3(4.2, 1.8, -11.0), Vector3(0.35, 3.6, 6.2), plaster, "concrete")
	_add_box(root, Vector3(-5.0, 1.8, -17.5), Vector3(6.5, 3.6, 0.35), plaster, "concrete")
	_add_box(root, Vector3(9.5, 1.8, -21.0), Vector3(6.0, 3.6, 0.35), plaster, "concrete")

	# Steel mezzanine balcony on right rear side
	_add_box(root, Vector3(12.2, 2.9, -12.0), Vector3(7.6, 0.22, 10.5), walkway, "metal")
	_add_box(root, Vector3(8.5, 3.45, -12.0), Vector3(0.12, 1.0, 10.5), rust, "metal") # guardrail

	# Flickering interior fluorescent tubes
	_add_lamp_fixture(root, Vector3(-6.0, 5.8, -10.5), Color(0.84, 0.96, 0.92), 3.6, 17.0, true)
	_add_lamp_fixture(root, Vector3(7.5, 5.8, -16.5), Color(0.95, 0.90, 0.76), 3.8, 17.0, false)
	_add_lamp_fixture(root, Vector3(0.0, 5.8, -24.5), Color(1.0, 0.74, 0.44), 3.2, 15.0, true)

	# --- 5. Zone C: Security Command Room (left rear warehouse corner) ---
	_add_box(root, Vector3(-11.0, 1.8, -21.5), Vector3(9.5, 3.6, 0.38), plaster, "concrete")
	_add_box(root, Vector3(-6.4, 1.8, -26.8), Vector3(0.38, 3.6, 5.4), plaster, "concrete")
	# Desk + glowing ruggedized Intel Laptop objective
	_add_box(root, Vector3(-11.8, 0.44, -26.4), Vector3(2.2, 0.88, 1.05), wood, "wood")
	intel_node = _place_model(root, "intel_laptop.glb", Vector3(-11.8, 0.88, -26.3), 0.35, null, "metal", Vector3.ZERO)
	# Emergency red tactical beacon inside command room
	_add_lamp_fixture(root, Vector3(-10.8, 3.2, -25.8), Color(1.0, 0.24, 0.18), 3.4, 12.0, true)
	# Cyan screen glow from intel laptop
	var screen_light := OmniLight3D.new()
	screen_light.light_color = Color(0.22, 0.86, 1.0)
	screen_light.light_energy = 2.4
	screen_light.omni_range = 6.0
	root.add_child(screen_light)
	screen_light.global_position = Vector3(-11.8, 1.25, -26.0)

	# --- 6. Zone D: Rear Alley & Flare-lit Extraction LZ ---
	_place_model(root, "shipping_container.glb", Vector3(-10.5, 0, -40.0), 0.12, corrugated_blue, "metal", Vector3(2.44, 2.55, 6.0))
	_place_model(root, "shipping_container.glb", Vector3(11.0, 0, -42.5), -0.18, rust, "metal", Vector3(2.44, 2.55, 6.0))
	_place_model(root, "jersey_barrier.glb", Vector3(-4.2, 0, -35.8), 0.25, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))
	_place_model(root, "jersey_barrier.glb", Vector3(4.5, 0, -36.5), -0.32, conc_wall, "concrete", Vector3(3.0, 0.96, 0.65))

	# Painted yellow/black LZ pad border & billowing green extraction smoke flare!
	_add_box(root, extract_pos + Vector3(0, 0.02, 0), Vector3(6.8, 0.04, 6.8), _make_hazard_mat(), "concrete", false)
	_add_box(root, extract_pos + Vector3(0, 0.03, 0), Vector3(5.8, 0.04, 5.8), asphalt_wet, "concrete", false)
	_spawn_smoke_flare(root, extract_pos + Vector3(1.8, 0.05, 1.2), Color(0.16, 0.92, 0.42))

	# Ambient falling rain streaks around compound
	rain_emitter = _spawn_rain(root)
	# Floating dust motes inside warehouse skylight shafts
	_spawn_dust_motes(root, Vector3(0, 3.2, -15.5))


func update(delta: float, player_pos: Vector3, time_sec: float) -> void:
	for fl in flicker_lights:
		var light: OmniLight3D = fl["light"]
		var base_e: float = fl["energy"]
		var seed_v: float = fl["seed"]
		var wave = sin(time_sec * 18.0 + seed_v) * sin(time_sec * 7.3 + seed_v * 2.1)
		if wave > 0.72:
			light.light_energy = base_e * 0.28
		else:
			light.light_energy = lerpf(light.light_energy, base_e, delta * 14.0)
	for sm in shaft_mats:
		sm.set_shader_parameter("time_sec", time_sec)
	if is_instance_valid(rain_emitter):
		rain_emitter.global_position = Vector3(player_pos.x, 12.0, player_pos.z)


func _add_box(root: Node3D, pos: Vector3, sz: Vector3, mat: Material, surface: String, collide: bool = true) -> Node3D:
	var holder: Node3D
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface_type", surface)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	holder.add_child(mi)
	root.add_child(holder)
	holder.global_position = pos
	return holder


func _place_model(root: Node3D, filename: String, pos: Vector3, yaw: float, override_mat: Material, surface: String, col_size: Vector3) -> Node3D:
	var holder: Node3D
	if col_size != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface_type", surface)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = col_size
		cs.shape = bs
		cs.position = Vector3(0, col_size.y * 0.5, 0)
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()

	var sc = load("res://assets/models/" + filename)
	if sc:
		var inst = sc.instantiate()
		if override_mat:
			MatLib.apply_pbr_to_model(inst, override_mat, "panel" if filename.contains("container") else ("concrete" if filename.contains("jersey") else ("crate_body" if filename.contains("crate") else "")))
		holder.add_child(inst)
	root.add_child(holder)
	holder.global_position = pos
	holder.rotation.y = yaw
	return holder


func _add_stencil(root: Node3D, tex_name: String, pos: Vector3, rot: Vector3, sz: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	mi.mesh = q
	mi.material_override = MatLib.get_decal_mat(tex_name)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.rotation = rot


func _make_hazard_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = MatLib.load_tex("hazard_stripe.jpg")
	m.uv1_scale = Vector3(6, 1, 1)
	m.roughness = 0.72
	return m


func _add_lamp_fixture(root: Node3D, pos: Vector3, col: Color, energy: float, rng: float, flicker: bool) -> void:
	var housing := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.15, 0.10, 0.22)
	housing.mesh = bm
	var em := StandardMaterial3D.new()
	em.albedo_color = col
	em.emission_enabled = true
	em.emission = col
	em.emission_energy_multiplier = 3.2
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	housing.material_override = em
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(housing)
	housing.global_position = pos

	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	root.add_child(l)
	l.global_position = pos - Vector3(0, 0.22, 0)
	if flicker:
		flicker_lights.append({"light": l, "energy": energy, "seed": randf() * 100.0})


func _add_god_ray(root: Node3D, pos: Vector3, sz: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = sz.x * 0.25
	cm.bottom_radius = sz.x * 0.55
	cm.height = sz.y
	cm.radial_segments = 16
	mi.mesh = cm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/volumetric_shaft.gdshader")
	sm.set_shader_parameter("ray_color", col)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.rotation_degrees = Vector3(18, 0, -14)
	shaft_mats.append(sm)


func _spawn_smoke_flare(root: Node3D, pos: Vector3, col: Color) -> void:
	var flare_l := OmniLight3D.new()
	flare_l.light_color = col
	flare_l.light_energy = 5.0
	flare_l.omni_range = 14.0
	root.add_child(flare_l)
	flare_l.global_position = pos + Vector3(0, 0.35, 0)

	var p := CPUParticles3D.new()
	p.amount = 28
	p.lifetime = 3.2
	p.preprocess = 2.0
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4)
	p.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = MatLib.load_tex("smoke_puff.png")
	mat.albedo_color = Color(col.r, col.g, col.b, 0.38)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 1.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	p.material_override = mat
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.direction = Vector3(0.25, 1.0, 0.15)
	p.spread = 22.0
	p.initial_velocity_min = 1.1
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0.2, 0.35, 0.0)
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.85
	root.add_child(p)
	p.global_position = pos


func _spawn_rain(root: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 240
	p.lifetime = 1.0
	var box := BoxMesh.new()
	box.size = Vector3(0.014, 0.65, 0.014)
	p.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.84, 0.92, 0.26)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mat
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16.0, 1.0, 16.0)
	p.direction = Vector3(0.08, -1.0, 0.04)
	p.spread = 4.0
	p.initial_velocity_min = 18.0
	p.initial_velocity_max = 24.0
	p.gravity = Vector3.ZERO
	root.add_child(p)
	p.global_position = Vector3(0, 12, 8)
	return p


func _spawn_dust_motes(root: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 65
	p.lifetime = 5.5
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, 0.025)
	p.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.90, 0.92, 0.88, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mat
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(7.0, 3.0, 8.0)
	p.direction = Vector3(0.2, 0.1, 0.1)
	p.spread = 180.0
	p.initial_velocity_min = 0.08
	p.initial_velocity_max = 0.22
	p.gravity = Vector3.ZERO
	root.add_child(p)
	p.global_position = pos
