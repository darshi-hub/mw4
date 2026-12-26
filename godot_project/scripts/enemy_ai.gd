extends CharacterBody3D
class_name EnemyOperator

signal died(enemy: EnemyOperator, is_headshot: bool)

enum AIState { GUARD, ALERT, COMBAT, RELOAD, STUNNED, DEAD }

var ai_state: AIState = AIState.GUARD
var max_hp: float = 95.0
var hp: float = 95.0
var patrol_anchor: Vector3 = Vector3.ZERO
var patrol_target: Vector3 = Vector3.ZERO
var phase_id: int = 0
var player: PlayerController
var world_root: Node3D

var _model: Node3D
var _pelvis: Node3D
var _torso: Node3D
var _head: Node3D
var _r_arm: Node3D
var _l_arm: Node3D
var _r_leg: Node3D
var _l_leg: Node3D
var _muzzle_pt: Node3D
var _muzzle_light: OmniLight3D
var _muzzle_flash: MeshInstance3D

var _alert_pos: Vector3 = Vector3.ZERO
var _mag: int = 24
var _fire_cd: float = 0.6
var _burst_left: int = 0
var _state_timer: float = 0.0
var _strafe_dir: float = 1.0
var _walk_t: float = 0.0
var _flinch: float = 0.0
var _hit_areas: Array[Area3D] = []
var _flash_timer: float = 0.0
var _body_col: CollisionShape3D


func setup(spawn_pos: Vector3, yaw: float, p_phase: int, p_player: PlayerController, world: Node3D) -> void:
	global_position = spawn_pos
	rotation.y = yaw
	patrol_anchor = spawn_pos
	patrol_target = spawn_pos
	phase_id = p_phase
	player = p_player
	world_root = world
	add_to_group("enemies")

	collision_layer = 2
	collision_mask = 1

	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.80
	_body_col.shape = cap
	_body_col.position = Vector3(0, 0.90, 0)
	add_child(_body_col)

	var scene = load("res://assets/models/enemy_operator.glb")
	_model = scene.instantiate() if scene else Node3D.new()
	add_child(_model)
	_pelvis = _model.find_child("Pelvis", true, false)
	_torso = _model.find_child("Torso", true, false)
	_head = _model.find_child("Head", true, false)
	_r_arm = _model.find_child("RightArm", true, false)
	_l_arm = _model.find_child("LeftArm", true, false)
	_r_leg = _model.find_child("RightLeg", true, false)
	_l_leg = _model.find_child("LeftLeg", true, false)
	_muzzle_pt = _model.find_child("EnemyMuzzle", true, false)

	# Limb-aware raycast hitboxes (Layer 2)
	_add_hitbox("head", Vector3(0, 1.62, 0), Vector3(0.32, 0.34, 0.32))
	_add_hitbox("torso", Vector3(0, 1.18, 0), Vector3(0.46, 0.56, 0.36))
	_add_hitbox("limb", Vector3(0, 0.48, 0), Vector3(0.44, 0.88, 0.34))

	# Enemy muzzle flash & dynamic light
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 10.0
	add_child(_muzzle_light)

	_muzzle_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	_muzzle_flash.mesh = q
	_muzzle_flash.material_override = MatLib.get_decal_mat("muzzle_flash.png", false, Color(1.0, 0.7, 0.25), true)
	_muzzle_flash.visible = false
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_muzzle_flash)

	_strafe_dir = 1.0 if randf() > 0.5 else -1.0
	_fire_cd = randf_range(0.5, 1.1)


func _add_hitbox(zone: String, offset: Vector3, box_sz: Vector3) -> void:
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	area.position = offset
	area.set_meta("enemy_ref", self)
	area.set_meta("hit_zone", zone)
	var cs := CollisionShape3D.new()
	var bm := BoxShape3D.new()
	bm.size = box_sz
	cs.shape = bm
	area.add_child(cs)
	add_child(area)
	_hit_areas.append(area)


func hear_gunshot(pos: Vector3, radius: float) -> void:
	if ai_state == AIState.DEAD or ai_state == AIState.STUNNED:
		return
	if global_position.distance_to(pos) <= radius:
		_alert_pos = pos
		if ai_state == AIState.GUARD:
			ai_state = AIState.ALERT
			_state_timer = 0.45


func apply_flashbang(dur: float) -> void:
	if ai_state == AIState.DEAD:
		return
	ai_state = AIState.STUNNED
	_state_timer = dur
	_burst_left = 0


func take_bullet_hit(dmg: float, hit_pos: Vector3, _dir: Vector3, zone: String) -> bool:
	if ai_state == AIState.DEAD:
		return false
	hp -= dmg
	_flinch = 1.0
	_alert_pos = player.global_position
	if ai_state == AIState.GUARD or ai_state == AIState.ALERT:
		ai_state = AIState.COMBAT
		_state_timer = 0.25

	# Wall blood splatter behind enemy
	var space = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(hit_pos, hit_pos + _dir * 2.4, 1)
	var wall_hit = space.intersect_ray(q)
	if not wall_hit.is_empty():
		FxSpawner.spawn_decal(world_root, "blood_splatter.png", wall_hit["position"], wall_hit["normal"], randf_range(0.32, 0.52))

	if hp <= 0.0:
		_die(zone == "head")
		return true
	return false


func _die(is_headshot: bool) -> void:
	ai_state = AIState.DEAD
	remove_from_group("enemies")
	collision_layer = 0
	if _body_col:
		_body_col.disabled = true
	for a in _hit_areas:
		a.collision_layer = 0
		a.queue_free()
	_hit_areas.clear()
	_muzzle_flash.visible = false
	_muzzle_light.light_energy = 0.0

	# Floor blood pool decal
	FxSpawner.spawn_decal(world_root, "blood_splatter.png", global_position + Vector3(0, 0.02, 0), Vector3.UP, randf_range(0.7, 1.05))
	AudioMgr.play_2d("radio_chirp", -5.0, 1.05 if is_headshot else 0.92)

	# Realistic physical collapse animation
	var fall_dir = 1.0 if randf() > 0.5 else -1.0
	var tw = create_tween().set_parallel(true)
	tw.tween_property(_model, "rotation:x", (PI * 0.48) * fall_dir, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_model, "position:y", 0.14, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _r_arm:
		tw.tween_property(_r_arm, "rotation:x", -0.8, 0.35)
	if _l_arm:
		tw.tween_property(_l_arm, "rotation:z", 0.6 * fall_dir, 0.35)

	died.emit(self, is_headshot)


func _can_see_player() -> bool:
	if not is_instance_valid(player) or GameState.mode != GameState.Mode.PLAYING:
		return false
	var eye = global_position + Vector3(0, 1.50, 0)
	var p_eye = player.camera.global_position
	var dist = eye.distance_to(p_eye)
	if dist > 44.0:
		return false
	var space = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, p_eye, 1)
	var hit = space.intersect_ray(q)
	return hit.is_empty()


func _physics_process(delta: float) -> void:
	if ai_state == AIState.DEAD:
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_flash.visible = false
	_muzzle_light.light_energy = lerpf(_muzzle_light.light_energy, 0.0, delta * 36.0)
	_flinch = maxf(0.0, _flinch - delta * 5.0)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	if GameState.mode != GameState.Mode.PLAYING:
		# Subtle idle guard sway on title screen
		_walk_t += delta * 1.4
		if _torso:
			_torso.rotation.x = sin(_walk_t) * 0.025
		return

	var sees = _can_see_player()
	var dist_to_p = global_position.distance_to(player.global_position)

	match ai_state:
		AIState.GUARD:
			velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
			if sees and (dist_to_p < 32.0):
				ai_state = AIState.COMBAT
				_alert_pos = player.global_position
				_fire_cd = randf_range(0.45, 0.85)
		AIState.ALERT:
			_face_pos(_alert_pos, delta * 6.0)
			var d = global_position.distance_to(_alert_pos)
			if sees:
				ai_state = AIState.COMBAT
				_fire_cd = randf_range(0.35, 0.72)
			elif d > 3.2:
				var dir = (_alert_pos - global_position).normalized()
				velocity.x = dir.x * 2.4
				velocity.z = dir.z * 2.4
			else:
				velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
		AIState.STUNNED:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 5.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 5.0)
			if _head:
				_head.rotation = Vector3(0.35, sin(Time.get_ticks_msec() * 0.015) * 0.45, 0.0)
			if _r_arm:
				_r_arm.rotation.x = -0.65
			if _state_timer <= 0.0:
				ai_state = AIState.COMBAT
				_fire_cd = 0.65
		AIState.RELOAD:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
			if _state_timer <= 0.0:
				_mag = 24
				ai_state = AIState.COMBAT
		AIState.COMBAT:
			if sees:
				_alert_pos = player.global_position
				_face_pos(player.global_position, delta * 8.5)
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state_timer = randf_range(1.2, 2.6)
					_strafe_dir = -_strafe_dir
				var right = global_transform.basis.x * _strafe_dir
				var approach = (-global_transform.basis.z) * (0.65 if dist_to_p > 17.0 else (-0.45 if dist_to_p < 6.5 else 0.0))
				var mv = (right * 0.8 + approach).normalized() * 1.95
				velocity.x = lerpf(velocity.x, mv.x, delta * 4.5)
				velocity.z = lerpf(velocity.z, mv.z, delta * 4.5)

				_fire_cd -= delta
				if _fire_cd <= 0.0:
					if _burst_left <= 0:
						_burst_left = randi_range(2, 4)
					_fire_enemy_shot()
					_burst_left -= 1
					_fire_cd = 0.135 if _burst_left > 0 else randf_range(0.85, 1.55)
			else:
				# Advance toward last known position
				var dir = (_alert_pos - global_position).normalized()
				_face_pos(_alert_pos, delta * 5.0)
				if global_position.distance_to(_alert_pos) > 3.5:
					velocity.x = dir.x * 2.5
					velocity.z = dir.z * 2.5
				else:
					velocity.x = lerpf(velocity.x, 0.0, delta * 5.0)
					velocity.z = lerpf(velocity.z, 0.0, delta * 5.0)

	move_and_slide()
	_animate_body(delta, sees)


func _face_pos(target: Vector3, weight: float) -> void:
	var d = target - global_position
	var desired_yaw = atan2(-d.x, -d.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(weight, 0.0, 1.0))


func _animate_body(delta: float, aiming: bool) -> void:
	var spd = Vector2(velocity.x, velocity.z).length()
	if spd > 0.25:
		_walk_t += delta * (spd * 3.8)
		if _r_leg:
			_r_leg.rotation.x = sin(_walk_t) * 0.55
		if _l_leg:
			_l_leg.rotation.x = -sin(_walk_t) * 0.55
	else:
		if _r_leg:
			_r_leg.rotation.x = lerpf(_r_leg.rotation.x, 0.0, delta * 8.0)
		if _l_leg:
			_l_leg.rotation.x = lerpf(_l_leg.rotation.x, 0.0, delta * 8.0)
	if _torso:
		_torso.rotation.x = lerpf(_torso.rotation.x, _flinch * 0.22 + (0.06 if aiming else 0.0), delta * 10.0)
	if _r_arm and ai_state != AIState.STUNNED:
		_r_arm.rotation.x = lerpf(_r_arm.rotation.x, 0.14 if aiming else -0.18, delta * 8.0)
	if _head and ai_state != AIState.STUNNED:
		_head.rotation = _head.rotation.lerp(Vector3(-_flinch * 0.2, 0, 0), delta * 9.0)


func _fire_enemy_shot() -> void:
	if _mag <= 0:
		ai_state = AIState.RELOAD
		_state_timer = 1.85
		return
	_mag -= 1
	var muzzle = _muzzle_pt.global_position if _muzzle_pt else (global_position + Vector3(0, 1.38, 0) - global_transform.basis.z * 0.7)
	AudioMgr.play_3d_variant("enemy_shot", 3, muzzle, -1.5, 58.0)

	_muzzle_flash.global_position = muzzle
	_muzzle_flash.rotation = Vector3(0, rotation.y, randf() * TAU)
	_muzzle_flash.visible = true
	_flash_timer = 0.045
	_muzzle_light.global_position = muzzle
	_muzzle_light.light_energy = 5.4

	var dist = muzzle.distance_to(player.camera.global_position)
	var spread = lerpf(0.055, 0.115, clampf(dist / 36.0, 0.0, 1.0))
	var aim_pt = player.camera.global_position - Vector3(0, 0.15, 0)
	var dir = ((aim_pt - muzzle).normalized()
		+ Vector3(randf_range(-spread, spread), randf_range(-spread * 0.65, spread * 0.65), randf_range(-spread, spread))).normalized()
	var end_pt = muzzle + dir * 75.0

	var space = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(muzzle, end_pt, 1 | 4)
	var hit = space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit["position"]
		if hit["collider"] == player:
			player.take_damage(randf_range(9.0, 15.0), global_position)
		else:
			var stype = str(hit["collider"].get_meta("surface_type", "concrete")) if hit["collider"].has_meta("surface_type") else "concrete"
			FxSpawner.spawn_impact_burst(world_root, end_pt, hit["normal"], stype)
			if end_pt.distance_to(player.camera.global_position) < 3.6:
				player.add_suppression(0.28)
	FxSpawner.spawn_tracer(world_root, muzzle, end_pt, Color(1.0, 0.42, 0.22), 0.055)
