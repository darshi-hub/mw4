extends Node3D
class_name WeaponSystem

signal fired(recoil_pitch: float, recoil_yaw: float, trauma: float)

var player_cam: Camera3D
var world_root: Node3D

var _weapons: Array[Dictionary] = []
var _cur_idx: int = 0
var _fire_timer: float = 0.0
var _trigger_held_prev: bool = false
var _shot_count: int = 0
var _reloading: bool = false
var _reload_time: float = 0.0
var _reload_stage: int = 0
var _switch_anim: float = 0.0

# Sway / bodycam free-aim offset
var _sway_offset: Vector2 = Vector2.ZERO
var _recoil_pos: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _bolt_kick: float = 0.0
var _tuck_amount: float = 0.0
var _ads_blend: float = 0.0
var _bob_phase: float = 0.0
var _flash_timer: float = 0.0

var _muzzle_flash_mesh: MeshInstance3D
var _muzzle_light: OmniLight3D
var _flashlight: SpotLight3D
var _laser_beam: MeshInstance3D
var _laser_dot: MeshInstance3D
var _weapon_pivot: Node3D

var laser_enabled: bool = true
var flashlight_enabled: bool = true
var suppressed: bool = true


func setup(cam: Camera3D, world: Node3D) -> void:
	player_cam = cam
	world_root = world

	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "WeaponPivot"
	add_child(_weapon_pivot)

	# Build M4A1 SOPMOD Block III
	var m4_scene = load("res://assets/models/m4a1_sopmod.glb")
	var m4_node: Node3D = m4_scene.instantiate() if m4_scene else Node3D.new()
	_weapon_pivot.add_child(m4_node)
	_tune_weapon_materials(m4_node)
	_weapons.append({
		"name": "M4A1 SOPMOD",
		"node": m4_node,
		"bolt": m4_node.find_child("Bolt", true, false),
		"mag": m4_node.find_child("Magazine", true, false),
		"muzzle": m4_node.find_child("MuzzlePoint", true, false),
		"eject": m4_node.find_child("EjectPoint", true, false),
		"laser_pt": m4_node.find_child("LaserPoint", true, false),
		"light_pt": m4_node.find_child("LightPoint", true, false),
		"hip_pos": Vector3(0.165, -0.175, -0.25),
		"hip_rot": Vector3(0.0, 0.025, -0.02),
		"ads_pos": Vector3(0.0, -0.082, -0.14),
		"ads_rot": Vector3(0.0, 0.0, 0.0),
		"mag_base": Vector3.ZERO,
		"bolt_base": Vector3.ZERO,
		"mag_cur": 30,
		"mag_max": 30,
		"reserve": 180,
		"rpm": 760.0,
		"auto": true,
		"can_auto": true,
		"damage": 38.0,
		"recoil_p": 0.021,
		"recoil_y": 0.009,
		"reload_dur": 2.05,
		"spread_hip": 0.018,
		"spread_ads": 0.0022,
		"has_laser": true,
		"can_suppress": true,
	})

	# Build M17 Tactical Sidearm
	var m17_scene = load("res://assets/models/m17_pistol.glb")
	var m17_node: Node3D = m17_scene.instantiate() if m17_scene else Node3D.new()
	m17_node.visible = false
	_weapon_pivot.add_child(m17_node)
	_tune_weapon_materials(m17_node)
	_weapons.append({
		"name": "M17 P320 TAC",
		"node": m17_node,
		"bolt": m17_node.find_child("Slide", true, false),
		"mag": m17_node.find_child("Magazine", true, false),
		"muzzle": m17_node.find_child("MuzzlePoint", true, false),
		"eject": m17_node.find_child("EjectPoint", true, false),
		"laser_pt": null,
		"light_pt": m17_node.find_child("LightPoint", true, false),
		"hip_pos": Vector3(0.145, -0.165, -0.28),
		"hip_rot": Vector3(0.0, 0.02, -0.02),
		"ads_pos": Vector3(0.0, -0.044, -0.22),
		"ads_rot": Vector3(0.0, 0.0, 0.0),
		"mag_base": Vector3.ZERO,
		"bolt_base": Vector3.ZERO,
		"mag_cur": 17,
		"mag_max": 17,
		"reserve": 85,
		"rpm": 430.0,
		"auto": false,
		"can_auto": false,
		"damage": 30.0,
		"recoil_p": 0.028,
		"recoil_y": 0.012,
		"reload_dur": 1.45,
		"spread_hip": 0.022,
		"spread_ads": 0.0042,
		"has_laser": false,
		"can_suppress": false,
	})

	for w in _weapons:
		if w["bolt"]:
			w["bolt_base"] = w["bolt"].position
		if w["mag"]:
			w["mag_base"] = w["mag"].position

	# Muzzle flash sprite quad
	_muzzle_flash_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	_muzzle_flash_mesh.mesh = q
	var mf_mat := MatLib.get_decal_mat("muzzle_flash.png", false, Color(1.0, 0.72, 0.28), true)
	_muzzle_flash_mesh.material_override = mf_mat
	_muzzle_flash_mesh.visible = false
	_muzzle_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_muzzle_flash_mesh)

	# Muzzle dynamic light
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.74, 0.34)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 14.0
	_muzzle_light.shadow_enabled = false
	add_child(_muzzle_light)

	# High-candela tactical SureFire weapon flashlight
	_flashlight = SpotLight3D.new()
	_flashlight.light_color = Color(0.95, 0.96, 1.0)
	_flashlight.light_energy = 4.6
	_flashlight.spot_range = 34.0
	_flashlight.spot_angle = 26.0
	_flashlight.spot_attenuation = 1.15
	_flashlight.shadow_enabled = true
	_flashlight.position = Vector3(0.14, -0.10, -0.35)
	add_child(_flashlight)

	# Green IR/visible tactical laser beam + dot
	_laser_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0022
	cyl.bottom_radius = 0.0022
	cyl.height = 1.0
	_laser_beam.mesh = cyl
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.12, 1.0, 0.28, 0.36)
	lmat.emission_enabled = true
	lmat.emission = Color(0.10, 1.0, 0.24)
	lmat.emission_energy_multiplier = 3.0
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_beam.material_override = lmat
	_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(_laser_beam)

	_laser_dot = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.020
	sp.height = 0.040
	_laser_dot.mesh = sp
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.25, 1.0, 0.35)
	dmat.emission_enabled = true
	dmat.emission = Color(0.2, 1.0, 0.3)
	dmat.emission_energy_multiplier = 5.5
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_dot.material_override = dmat
	_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(_laser_dot)

	_sync_hud()


func _tune_weapon_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(node.mesh.get_surface_count()):
			var m = node.mesh.surface_get_material(s)
			if m is StandardMaterial3D:
				if m.resource_name.contains("optic_dot") or m.resource_name.contains("laser_lens") or m.resource_name.contains("light_lens"):
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m.emission_energy_multiplier = 3.5
				elif m.resource_name.contains("reticle_glass"):
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.roughness = 0.08
	for c in node.get_children():
		_tune_weapon_materials(c)


func reset_weapons() -> void:
	_weapons[0]["mag_cur"] = 30
	_weapons[0]["reserve"] = 180
	_weapons[0]["auto"] = true
	_weapons[1]["mag_cur"] = 17
	_weapons[1]["reserve"] = 85
	_reloading = false
	_reload_time = 0.0
	_select_weapon(0)
	_sync_hud()


func add_mouse_sway(rel: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - rel.x * 0.00055, -0.095, 0.095)
	_sway_offset.y = clampf(_sway_offset.y - rel.y * 0.00055, -0.075, 0.075)


func _select_weapon(idx: int) -> void:
	if idx == _cur_idx and _weapons[idx]["node"].visible:
		return
	_reloading = false
	_reload_time = 0.0
	_cur_idx = idx
	for i in range(_weapons.size()):
		_weapons[i]["node"].visible = (i == _cur_idx)
	_switch_anim = 1.0
	AudioMgr.play_2d("tac_click", -4.0, 0.9)
	_sync_hud()


func toggle_flashlight() -> void:
	flashlight_enabled = not flashlight_enabled
	AudioMgr.play_2d("tac_click", -6.0, 1.1)
	_sync_hud()


func toggle_laser() -> void:
	laser_enabled = not laser_enabled
	AudioMgr.play_2d("tac_click", -6.0, 1.3)
	_sync_hud()


func toggle_fire_mode() -> void:
	var w = _weapons[_cur_idx]
	if w["can_auto"]:
		w["auto"] = not w["auto"]
		AudioMgr.play_2d("tac_click", -6.0, 0.85)
		_sync_hud()


func toggle_suppressor() -> void:
	var w = _weapons[_cur_idx]
	if w["can_suppress"]:
		suppressed = not suppressed
		AudioMgr.play_2d("tac_click", -5.0, 0.72)
		_sync_hud()


func start_reload() -> void:
	var w = _weapons[_cur_idx]
	if _reloading or w["mag_cur"] >= w["mag_max"] or w["reserve"] <= 0:
		return
	_reloading = true
	_reload_time = 0.0
	_reload_stage = 0
	AudioMgr.play_2d("reload_magout", -4.0, 1.0)
	_sync_hud()


func handle_input(is_sprinting: bool, move_speed_ratio: float, delta: float) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		_laser_beam.visible = false
		_laser_dot.visible = false
		_flashlight.visible = (GameState.mode == GameState.Mode.TITLE and flashlight_enabled)
		return

	if Input.is_action_just_pressed("weapon_1"):
		_select_weapon(0)
	if Input.is_action_just_pressed("weapon_2"):
		_select_weapon(1)
	if GameState.touch_swap_queued:
		GameState.touch_swap_queued = false
		_select_weapon((_cur_idx + 1) % _weapons.size())
	if Input.is_action_just_pressed("reload") or GameState.touch_reload_queued:
		GameState.touch_reload_queued = false
		start_reload()
	if Input.is_action_just_pressed("toggle_light") or GameState.touch_light_queued:
		GameState.touch_light_queued = false
		toggle_flashlight()
	if Input.is_action_just_pressed("toggle_laser") or GameState.touch_laser_queued:
		GameState.touch_laser_queued = false
		toggle_laser()
	if Input.is_action_just_pressed("fire_mode") or GameState.touch_mode_queued:
		GameState.touch_mode_queued = false
		toggle_fire_mode()
	if Input.is_action_just_pressed("toggle_suppressor") or GameState.touch_supp_queued:
		GameState.touch_supp_queued = false
		toggle_suppressor()

	var w = _weapons[_cur_idx]
	var ads_pressed = (GameState.touch_ads if GameState.touch_controls_enabled else Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) and not is_sprinting and not _reloading and _tuck_amount < 0.5
	GameState.is_ads = ads_pressed
	_ads_blend = lerpf(_ads_blend, 1.0 if ads_pressed else 0.0, delta * 12.0)

	# Smooth camera FOV tightening on ADS (bodycam wide-angle 78 -> crisp 58)
	var target_fov = lerpf(80.0, 56.0, _ads_blend)
	player_cam.fov = lerpf(player_cam.fov, target_fov, delta * 11.0)

	# Wall proximity check (realistic CQB high-ready barrel tuck!)
	var space = player_cam.get_world_3d().direct_space_state
	var q_tuck := PhysicsRayQueryParameters3D.create(
		player_cam.global_position,
		player_cam.global_position + (-player_cam.global_transform.basis.z) * 0.92,
		1
	)
	var hit_tuck = space.intersect_ray(q_tuck)
	var target_tuck = 0.0
	if not hit_tuck.is_empty():
		var dist = player_cam.global_position.distance_to(hit_tuck["position"])
		target_tuck = clampf((0.92 - dist) / 0.45, 0.0, 1.0)
	_tuck_amount = lerpf(_tuck_amount, target_tuck, delta * 14.0)

	# Reload sequence
	if _reloading:
		_reload_time += delta
		var dur: float = w["reload_dur"]
		var mag_n: Node3D = w["mag"]
		if _reload_stage == 0 and _reload_time > dur * 0.48:
			_reload_stage = 1
			AudioMgr.play_2d("reload_magin", -2.5, 1.0)
		elif _reload_stage == 1 and _reload_time > dur * 0.78:
			_reload_stage = 2
			AudioMgr.play_2d("reload_bolt", -2.0, 1.0)
		if mag_n:
			var t_norm = _reload_time / dur
			if t_norm < 0.35:
				mag_n.position = w["mag_base"] + Vector3(0, -t_norm * 0.55, 0)
			elif t_norm < 0.65:
				var p = (0.65 - t_norm) / 0.30
				mag_n.position = w["mag_base"] + Vector3(0, -p * 0.22, 0)
			else:
				mag_n.position = w["mag_base"]
		if _reload_time >= dur:
			var need = w["mag_max"] - w["mag_cur"]
			var take = mini(need, w["reserve"])
			w["mag_cur"] += take
			w["reserve"] -= take
			_reloading = false
			if mag_n:
				mag_n.position = w["mag_base"]
			_sync_hud()

	# Firing logic
	_fire_timer = maxf(0.0, _fire_timer - delta)
	var trigger_held = GameState.touch_fire if GameState.touch_controls_enabled else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var want_fire = trigger_held if w["auto"] else (trigger_held and not _trigger_held_prev)
	_trigger_held_prev = trigger_held

	if want_fire and not _reloading and not is_sprinting and _fire_timer <= 0.0 and _tuck_amount < 0.72:
		if w["mag_cur"] > 0:
			_fire_shot(w)
		else:
			if not w["auto"] or _fire_timer <= 0.0:
				AudioMgr.play_2d("dry_fire", -4.0, 1.0)
				_fire_timer = 0.28

	# Decay recoil, bolt, sway, switch anim
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, delta * 9.5)
	_recoil_pos = _recoil_pos.lerp(Vector3.ZERO, delta * 14.0)
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, delta * 12.0)
	_bolt_kick = lerpf(_bolt_kick, 0.0, delta * 24.0)
	_switch_anim = lerpf(_switch_anim, 0.0, delta * 9.0)

	# Weapon sway + bob + ADS + sprint + reload tilt
	_bob_phase += delta * (4.0 + move_speed_ratio * 9.5)
	var bob_amp = lerpf(0.006, 0.0018, _ads_blend) * (0.25 + move_speed_ratio * 1.15)
	var bob = Vector3(cos(_bob_phase) * bob_amp, absf(sin(_bob_phase)) * bob_amp * 1.25, 0.0)
	var sway_scale = lerpf(1.0, 0.22, _ads_blend)

	var base_p: Vector3 = w["hip_pos"].lerp(w["ads_pos"], _ads_blend)
	var base_r: Vector3 = w["hip_rot"].lerp(w["ads_rot"], _ads_blend)
	var sprint_p = Vector3(-0.08, -0.09, 0.04) if is_sprinting else Vector3.ZERO
	var sprint_r = Vector3(-0.18, 0.58, -0.22) if is_sprinting else Vector3.ZERO
	var reload_r = Vector3(0.28, 0.16, 0.36) if _reloading else Vector3.ZERO
	var reload_p = Vector3(0.0, -0.07, 0.03) if _reloading else Vector3.ZERO
	var tuck_p = Vector3(-0.04, -0.05, 0.16) * _tuck_amount
	var tuck_r = Vector3(0.55, 0.12, 0.18) * _tuck_amount
	var switch_p = Vector3(0.0, -0.22, 0.05) * _switch_anim

	_weapon_pivot.position = _weapon_pivot.position.lerp(
		base_p + bob + _recoil_pos + Vector3(_sway_offset.x, _sway_offset.y, 0.0) * sway_scale * 0.45 + sprint_p + reload_p + tuck_p + switch_p,
		delta * 18.0
	)
	_weapon_pivot.rotation = _weapon_pivot.rotation.lerp(
		base_r + _recoil_rot + Vector3(_sway_offset.y * 2.1, _sway_offset.x * 2.4, -_sway_offset.x * 1.4) * sway_scale + sprint_r + reload_r + tuck_r,
		delta * 16.0
	)

	# Reciprocating bolt/slide (lock back when empty on pistol!)
	var bolt_n: Node3D = w["bolt"]
	if bolt_n:
		var lock_back = 0.042 if (not w["can_auto"] and w["mag_cur"] == 0) else 0.0
		bolt_n.position = w["bolt_base"] + Vector3(0, 0, maxf(_bolt_kick * 0.055, lock_back))

	# Muzzle flash decay
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_flash_mesh.visible = false
	_muzzle_light.light_energy = lerpf(_muzzle_light.light_energy, 0.0, delta * 42.0)

	# Tactical flashlight + green laser
	_flashlight.visible = flashlight_enabled
	_update_laser(w, is_sprinting)


func _update_laser(w: Dictionary, is_sprinting: bool) -> void:
	var show_laser = laser_enabled and w["has_laser"] and not is_sprinting and not _reloading and _tuck_amount < 0.65
	if not show_laser or w["laser_pt"] == null:
		_laser_beam.visible = false
		_laser_dot.visible = false
		return

	var start_pt: Vector3 = w["laser_pt"].global_position
	var forward_dir: Vector3 = (-player_cam.global_transform.basis.z).normalized()
	var end_pt: Vector3 = start_pt + forward_dir * 42.0
	var space = player_cam.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(start_pt, end_pt, 1 | 2)
	var hit = space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit["position"]
		_laser_dot.visible = true
		_laser_dot.global_position = end_pt + hit["normal"] * 0.012
	else:
		_laser_dot.visible = false

	var dist = start_pt.distance_to(end_pt)
	_laser_beam.visible = dist > 0.15
	if _laser_beam.visible:
		_laser_beam.global_position = start_pt.lerp(end_pt, 0.5)
		_laser_beam.look_at(end_pt, Vector3.UP if absf(forward_dir.y) < 0.95 else Vector3.RIGHT)
		_laser_beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		_laser_beam.scale = Vector3(1.0, dist, 1.0)


func _fire_shot(w: Dictionary) -> void:
	w["mag_cur"] -= 1
	_shot_count += 1
	_fire_timer = 60.0 / w["rpm"]
	GameState.shots_fired += 1

	# Audio
	if w["name"].contains("M4A1"):
		if suppressed:
			AudioMgr.play_variant("m4_supp", 3, -1.5, 0.05)
		else:
			AudioMgr.play_variant("m4_shot", 3, 0.5, 0.05)
	else:
		AudioMgr.play_variant("pistol_shot", 3, -0.5, 0.05)

	# Recoil & bolt kick
	var ads_mult = lerpf(1.0, 0.58, _ads_blend)
	var rp: float = w["recoil_p"] * ads_mult * randf_range(0.85, 1.22)
	var ry: float = w["recoil_y"] * ads_mult * randf_range(-1.0, 1.0)
	_recoil_pos += Vector3(0.0, 0.008, 0.042) * ads_mult
	_recoil_rot += Vector3(0.068 * ads_mult, ry * 1.6, randf_range(-0.025, 0.025))
	_bolt_kick = 1.0
	fired.emit(rp, ry, 0.20 if not suppressed else 0.13)

	# Muzzle flash & dynamic light
	var muzzle_pos: Vector3 = w["muzzle"].global_position if w["muzzle"] else (player_cam.global_position - player_cam.global_transform.basis.z * 0.7)
	_muzzle_flash_mesh.global_position = muzzle_pos
	_muzzle_flash_mesh.rotation = Vector3(0, 0, randf() * TAU)
	var mscale = randf_range(0.55, 0.90) if (suppressed and w["can_suppress"]) else randf_range(0.95, 1.38)
	_muzzle_flash_mesh.scale = Vector3.ONE * mscale
	_muzzle_flash_mesh.visible = true
	_flash_timer = 0.040
	_muzzle_light.global_position = muzzle_pos
	_muzzle_light.light_energy = 2.6 if (suppressed and w["can_suppress"]) else 6.8

	# Eject spinning brass casing
	if w["eject"]:
		var b = player_cam.global_transform.basis
		FxSpawner.spawn_brass_casing(world_root, w["eject"].global_position, b.x, b.y, -b.z)

	# True ballistic raycast from camera sightline (aligns tightly with reticle!)
	var origin = player_cam.global_position
	var spread: float = lerpf(w["spread_hip"], w["spread_ads"], _ads_blend)
	if laser_enabled and w["has_laser"] and _ads_blend < 0.2:
		spread *= 0.65
	var dir = (-player_cam.global_transform.basis.z
		+ player_cam.global_transform.basis.x * randf_range(-spread, spread)
		+ player_cam.global_transform.basis.y * randf_range(-spread, spread)).normalized()
	var end_pt = origin + dir * 110.0

	var space = player_cam.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 2)
	q.collide_with_areas = true
	var hit = space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit["position"]
		var collider: Node = hit["collider"]
		var normal: Vector3 = hit["normal"]
		if collider.has_meta("enemy_ref"):
			var enemy = collider.get_meta("enemy_ref")
			var zone = str(collider.get_meta("hit_zone", "torso"))
			if is_instance_valid(enemy) and enemy.has_method("take_bullet_hit"):
				var mult = 4.0 if zone == "head" else (1.0 if zone == "torso" else 0.55)
				var killed = enemy.take_bullet_hit(w["damage"] * mult, end_pt, dir, zone)
				GameState.shots_hit += 1
				GameState.hit_marker.emit(killed, zone == "head")
				FxSpawner.spawn_impact_burst(world_root, end_pt, normal, "flesh")
		else:
			var stype = str(collider.get_meta("surface_type", "concrete")) if collider.has_meta("surface_type") else "concrete"
			FxSpawner.spawn_impact_burst(world_root, end_pt, normal, stype)
	if _shot_count % 2 == 0 or not suppressed:
		FxSpawner.spawn_tracer(world_root, muzzle_pos, end_pt, Color(1.0, 0.85, 0.42), 0.05)

	# Alert nearby enemies to gunshot noise (louder if unsuppressed!)
	var noise_radius = 16.0 if (suppressed and w["can_suppress"]) else 40.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("hear_gunshot"):
			e.hear_gunshot(player_cam.global_position, noise_radius)

	_sync_hud()


func _sync_hud() -> void:
	var w = _weapons[_cur_idx]
	GameState.weapon_name = w["name"]
	GameState.ammo_mag = w["mag_cur"]
	GameState.ammo_mag_max = w["mag_max"]
	GameState.ammo_reserve = w["reserve"]
	GameState.fire_mode = "AUTO" if w["auto"] else "SEMI"
	GameState.suppressed = suppressed and w["can_suppress"]
	GameState.laser_on = laser_enabled and w["has_laser"]
	GameState.flashlight_on = flashlight_enabled
	GameState.is_reloading = _reloading
	GameState.stats_updated.emit()
