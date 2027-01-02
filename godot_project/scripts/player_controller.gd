extends CharacterBody3D
class_name PlayerController

const WALK_SPEED := 3.8
const CROUCH_SPEED := 2.2
const SPRINT_SPEED := 6.4
const JUMP_VEL := 6.0
const GRAVITY := 18.0
const STAND_HEIGHT := 1.56
const CROUCH_HEIGHT := 0.98

var head_pivot: Node3D
var camera: Camera3D
var weapon_sys: WeaponSystem
var col_shape: CollisionShape3D

var _yaw: float = 0.0
var _pitch: float = 0.0
var _cur_lean: float = 0.0
var _bob_t: float = 0.0
var _step_accum: float = 0.0
var _trauma: float = 0.0
var _damage_flash: float = 0.0
var _suppression: float = 0.0
var _flash_white: float = 0.0
var _regen_delay: float = 0.0
var _was_on_floor: bool = true
var _mouse_sens: float = 0.0022
var _world_root: Node3D
var _intel_node: Node3D
var _extract_pos: Vector3 = Vector3(0, 0, -48)

var _spawn_pos := Vector3(0, 0.2, 16)
var _spawn_yaw := 0.0


func setup(world: Node3D, intel_node: Node3D, extract_pos: Vector3) -> void:
	_world_root = world
	_intel_node = intel_node
	_extract_pos = extract_pos

	collision_layer = 4
	collision_mask = 1

	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col_shape.shape = cap
	col_shape.position = Vector3(0, 0.86, 0)
	add_child(col_shape)

	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0, STAND_HEIGHT, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.name = "Bodycam"
	camera.fov = 80.0
	camera.near = 0.04
	camera.far = 220.0
	head_pivot.add_child(camera)

	weapon_sys = WeaponSystem.new()
	weapon_sys.name = "WeaponSystem"
	camera.add_child(weapon_sys)
	weapon_sys.setup(camera, world)
	weapon_sys.fired.connect(_on_weapon_fired)

	GameState.flash_event.connect(_on_flash_event)
	reset_player()


func reset_player() -> void:
	global_position = _spawn_pos
	velocity = Vector3.ZERO
	_yaw = _spawn_yaw
	_pitch = 0.0
	_cur_lean = 0.0
	_trauma = 0.0
	_damage_flash = 0.0
	_suppression = 0.0
	_flash_white = 0.0
	_regen_delay = 0.0
	rotation = Vector3(0, _yaw, 0)
	head_pivot.rotation = Vector3.ZERO
	head_pivot.position = Vector3(0, STAND_HEIGHT, 0)
	weapon_sys.reset_weapons()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	if event is InputEventMouseMotion and not GameState.touch_controls_enabled and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * _mouse_sens
		_pitch = clampf(_pitch - event.relative.y * _mouse_sens, -1.32, 1.32)
		weapon_sys.add_mouse_sway(event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_G:
			_throw_flashbang()
		elif event.keycode == KEY_N:
			_toggle_nvg()
		elif event.keycode == KEY_4:
			_use_armor_plate()


func _on_weapon_fired(recoil_p: float, recoil_y: float, tr: float) -> void:
	_pitch = clampf(_pitch + recoil_p, -1.32, 1.32)
	_yaw += recoil_y
	_trauma = minf(1.0, _trauma + tr)


func _on_flash_event(pos: Vector3, strength: float) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	var dist = camera.global_position.distance_to(pos)
	if dist < 16.0:
		var look_dot = (-camera.global_transform.basis.z).dot((pos - camera.global_position).normalized())
		var falloff = clampf(1.0 - dist / 16.0, 0.0, 1.0)
		var gaze = clampf((look_dot + 0.35) / 1.35, 0.2, 1.0)
		var amt = falloff * gaze * strength
		_flash_white = maxf(_flash_white, amt * 1.15)
		_trauma = minf(1.0, _trauma + amt * 0.7)
		AudioMgr.trigger_flash_tinnitus(amt)


func add_suppression(amount: float) -> void:
	_suppression = minf(1.0, _suppression + amount)
	_trauma = minf(1.0, _trauma + amount * 0.22)
	AudioMgr.play_2d("bullet_whiz", -4.0, randf_range(0.92, 1.12))


func take_damage(amount: float, from_pos: Vector3) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	GameState.damage_taken += int(amount)
	_regen_delay = 5.0
	_damage_flash = minf(1.0, _damage_flash + 0.55)
	_trauma = minf(1.0, _trauma + 0.45)
	AudioMgr.play_2d("player_hit", -1.0, randf_range(0.92, 1.08))

	# Realistic plate carrier absorbs 60% damage while armor lasts
	if GameState.player_armor > 0.0:
		var absorbed = minf(GameState.player_armor, amount * 0.65)
		GameState.player_armor -= absorbed
		amount -= absorbed * 0.80
	GameState.player_health = maxf(0.0, GameState.player_health - amount)

	# Small directional camera flinch
	var dir = (from_pos - global_position).normalized()
	_pitch += randf_range(-0.025, 0.04)
	_yaw += (-global_transform.basis.x.dot(dir)) * 0.03

	if GameState.player_health <= 0.0:
		AudioMgr.play_2d("radio_chirp", -2.0, 0.75)
		GameState.set_mode(GameState.Mode.DEAD)


func _throw_flashbang() -> void:
	if GameState.flashbangs <= 0:
		return
	GameState.flashbangs -= 1
	AudioMgr.play_2d("tac_click", -3.0, 1.25)
	var g := FlashbangProjectile.new()
	_world_root.add_child(g)
	var fwd = (-camera.global_transform.basis.z).normalized()
	g.global_position = camera.global_position + fwd * 0.55 + Vector3(0, 0.05, 0)
	g.linear_velocity = fwd * 14.5 + Vector3(0, 3.2, 0)
	g.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-6, 6), randf_range(-8, 8))
	GameState.stats_updated.emit()


func _toggle_nvg() -> void:
	GameState.nvg_on = not GameState.nvg_on
	AudioMgr.play_2d("tac_click", -3.0, 1.4 if GameState.nvg_on else 0.78)
	GameState.feed_message.emit("PVS-31 NVG  " + ("ENGAGED" if GameState.nvg_on else "STOWED"), Color(0.32, 0.96, 0.44) if GameState.nvg_on else Color(0.76, 0.80, 0.76))
	GameState.stats_updated.emit()


func _use_armor_plate() -> void:
	if GameState.spare_plates <= 0 or GameState.player_armor >= 99.0:
		return
	GameState.spare_plates -= 1
	GameState.player_armor = minf(100.0, GameState.player_armor + 55.0)
	_trauma = minf(1.0, _trauma + 0.14)
	AudioMgr.play_2d("reload_magin", -2.5, 0.92)
	GameState.feed_message.emit("PLATE INSERTED  (%d LEFT)" % GameState.spare_plates, Color(0.42, 0.78, 0.98))
	GameState.stats_updated.emit()


func get_post_effects() -> Dictionary:
	return {
		"damage": clampf(_damage_flash + clampf((45.0 - GameState.player_health) / 55.0, 0.0, 0.7), 0.0, 1.0),
		"suppression": _suppression,
		"flash": clampf(_flash_white, 0.0, 1.0),
	}


func _physics_process(delta: float) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		weapon_sys.handle_input(false, 0.0, delta)
		return

	# Decay post effects & armor/health slight breathing regen
	_trauma = maxf(0.0, _trauma - delta * 1.9)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.4)
	_suppression = maxf(0.0, _suppression - delta * 0.9)
	_flash_white = maxf(0.0, _flash_white - delta * 0.42)
	if _regen_delay > 0.0:
		_regen_delay -= delta
	elif GameState.player_health < 100.0:
		GameState.player_health = minf(100.0, GameState.player_health + delta * 6.0)

	# Apply mobile touch look drag delta
	if GameState.touch_look != Vector2.ZERO:
		var t_sens = _mouse_sens * 1.35
		_yaw -= GameState.touch_look.x * t_sens
		_pitch = clampf(_pitch - GameState.touch_look.y * t_sens, -1.32, 1.32)
		weapon_sys.add_mouse_sway(GameState.touch_look)
		GameState.touch_look = Vector2.ZERO

	# Flashbang, NVG, and Armor Plate queued from touch buttons
	if GameState.touch_flash_queued:
		GameState.touch_flash_queued = false
		_throw_flashbang()
	if GameState.touch_nvg_queued:
		GameState.touch_nvg_queued = false
		_toggle_nvg()
	if GameState.touch_plate_queued:
		GameState.touch_plate_queued = false
		_use_armor_plate()

	# Crouch & Lean (keyboard + touch)
	var crouching = Input.is_action_pressed("crouch") or GameState.touch_crouch
	var lean_in = Input.get_axis("lean_left", "lean_right") + GameState.touch_lean # Q=-1, E=+1
	lean_in = clampf(lean_in, -1.0, 1.0)
	_cur_lean = lerpf(_cur_lean, lean_in, delta * 10.0)

	var in_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if GameState.touch_move.length() > 0.05:
		in_vec = GameState.touch_move
	var wants_sprint = (Input.is_action_pressed("sprint") or GameState.touch_sprint) and in_vec.y < -0.2 and not crouching and not (GameState.touch_ads if GameState.touch_controls_enabled else Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	var is_sprinting = wants_sprint and GameState.player_stamina > 8.0
	if is_sprinting:
		GameState.player_stamina = maxf(0.0, GameState.player_stamina - delta * 24.0)
	else:
		GameState.player_stamina = minf(100.0, GameState.player_stamina + delta * (18.0 if crouching else 14.0))
	var target_spd = CROUCH_SPEED if crouching else (SPRINT_SPEED if is_sprinting else WALK_SPEED)

	var move_dir = (transform.basis * Vector3(in_vec.x, 0, in_vec.y)).normalized()
	var accel = 11.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, move_dir.x * target_spd, delta * accel)
	velocity.z = lerpf(velocity.z, move_dir.z * target_spd, delta * accel)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		GameState.touch_jump_queued = false
	elif (Input.is_action_just_pressed("jump") or GameState.touch_jump_queued) and not crouching:
		GameState.touch_jump_queued = false
		velocity.y = JUMP_VEL
		AudioMgr.play_variant("step_wet", 4, -7.0, 0.08)

	move_and_slide()

	if not _was_on_floor and is_on_floor():
		_trauma = minf(1.0, _trauma + 0.25)
		AudioMgr.play_variant("step_wet", 4, -4.0, 0.1)
	_was_on_floor = is_on_floor()

	# Horizontal yaw & bodycam chest-rig pitch/lean/bob/shake
	rotation.y = _yaw
	var horiz_spd = Vector2(velocity.x, velocity.z).length()
	var spd_ratio = clampf(horiz_spd / SPRINT_SPEED, 0.0, 1.0)
	if is_on_floor() and horiz_spd > 0.45:
		_bob_t += delta * (4.5 + spd_ratio * 8.5)
		_step_accum += delta * horiz_spd
		var step_dist = 1.65 if is_sprinting else (1.30 if not crouching else 1.05)
		if _step_accum >= step_dist:
			_step_accum = 0.0
			AudioMgr.play_variant("step_wet", 4, -13.0 if crouching else (-5.5 if is_sprinting else -9.0), 0.08)
	else:
		_bob_t += delta * 1.4 # subtle breathing

	var target_h = CROUCH_HEIGHT if crouching else STAND_HEIGHT
	var bob_y = sin(_bob_t * 2.0) * (0.012 if horiz_spd < 0.4 else 0.032 * spd_ratio)
	var bob_x = cos(_bob_t) * (0.008 if horiz_spd < 0.4 else 0.022 * spd_ratio)
	var lean_offset_x = _cur_lean * 0.44
	head_pivot.position = head_pivot.position.lerp(Vector3(lean_offset_x + bob_x, target_h + bob_y, 0.0), delta * 12.0)

	var sh = _trauma * _trauma
	var shake_p = sin(Time.get_ticks_msec() * 0.055) * sh * 0.05
	var shake_y = cos(Time.get_ticks_msec() * 0.043) * sh * 0.04
	var shake_r = sin(Time.get_ticks_msec() * 0.068) * sh * 0.03
	head_pivot.rotation = Vector3(_pitch + shake_p, shake_y, -_cur_lean * 0.24 + shake_r + bob_x * 0.4)

	GameState.player_yaw = _yaw
	GameState.player_pos = global_position

	# Handle Intel Recovery (stand near ruggedized laptop)
	if GameState.phase == 2 and not GameState.intel_collected and is_instance_valid(_intel_node):
		var d = global_position.distance_to(_intel_node.global_position)
		if d < 3.0:
			GameState.is_interacting = true
			GameState.interact_prompt = "DECRYPTING CLASSIFIED INTEL..."
			GameState.interact_progress = clampf(GameState.interact_progress + delta / 2.2, 0.0, 1.0)
			if GameState.interact_progress >= 1.0:
				GameState.intel_collected = true
				GameState.is_interacting = false
				GameState.interact_progress = 0.0
				AudioMgr.play_2d("radio_chirp", 0.0, 1.1)
				GameState.phase = 3
				GameState.set_objective("EXTRACT AT FLARE-LIT LZ PAD (NORTH)", _extract_pos)
		else:
			GameState.is_interacting = false
			GameState.interact_prompt = ""
			GameState.interact_progress = maxf(0.0, GameState.interact_progress - delta * 0.8)
	elif GameState.phase == 3:
		var d_lz = Vector2(global_position.x - _extract_pos.x, global_position.z - _extract_pos.z).length()
		if d_lz < 4.5:
			GameState.is_interacting = true
			GameState.interact_prompt = "EXTRACTING GHOST-1..."
			GameState.extract_progress = clampf(GameState.extract_progress + delta / 1.8, 0.0, 1.0)
			GameState.interact_progress = GameState.extract_progress
			if GameState.extract_progress >= 1.0:
				GameState.is_interacting = false
				AudioMgr.play_2d("radio_chirp", 0.0, 1.25)
				GameState.set_mode(GameState.Mode.VICTORY)
		else:
			GameState.is_interacting = false
			GameState.interact_prompt = ""
			GameState.interact_progress = 0.0

	weapon_sys.handle_input(is_sprinting, spd_ratio, delta)
