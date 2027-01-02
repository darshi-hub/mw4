extends Node3D

var _world_root: Node3D
var _level: LevelBuilder
var _player: PlayerController
var _title_cam: Camera3D
var _post_mat: ShaderMaterial
var _hud: BodycamHUD
var _env: Environment
var _sun: DirectionalLight3D

var _time_sec: float = 0.0
var _exposure_cur: float = 1.0
var _shot_mode: bool = false
var _shot_timer: float = 0.0
var _shot_stage: int = 0


func _ready() -> void:
	_register_inputs()
	_setup_environment()

	_world_root = Node3D.new()
	_world_root.name = "World"
	add_child(_world_root)

	_level = LevelBuilder.new()
	add_child(_level)
	_level.build(_world_root)

	_player = PlayerController.new()
	_player.name = "Player"
	add_child(_player)
	_player.setup(_world_root, _level.intel_node, _level.extract_pos)

	_title_cam = Camera3D.new()
	_title_cam.fov = 72.0
	_title_cam.current = true
	add_child(_title_cam)

	_setup_post_process()

	_hud = BodycamHUD.new()
	add_child(_hud)
	_hud.deploy_requested.connect(_start_game)
	_hud.resume_requested.connect(func(): GameState.set_mode(GameState.Mode.PLAYING))
	_hud.restart_requested.connect(_start_game)
	_hud.quality_selected.connect(_apply_quality)

	var touch_ui := TouchControls.new()
	touch_ui.name = "TouchControls"
	add_child(touch_ui)

	_spawn_wave(0)
	_apply_quality(GameState.quality_level)
	GameState.set_mode(GameState.Mode.TITLE)

	for arg in OS.get_cmdline_user_args():
		if arg == "--shot-mode":
			_shot_mode = true


func _register_inputs() -> void:
	var bindings = {
		"move_forward": [KEY_W, KEY_UP],
		"move_backward": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"crouch": [KEY_C, KEY_CTRL],
		"lean_left": [KEY_Q],
		"lean_right": [KEY_E],
		"reload": [KEY_R],
		"weapon_1": [KEY_1],
		"weapon_2": [KEY_2],
		"toggle_light": [KEY_F],
		"toggle_laser": [KEY_L],
		"fire_mode": [KEY_V],
		"toggle_suppressor": [KEY_U],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for kc in bindings[action]:
			var ev := InputEventKey.new()
			ev.keycode = kc
			InputMap.action_add_event(action, ev)


func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	# Moody overcast European dawn sky
	psm.sky_top_color = Color(0.24, 0.28, 0.34)
	psm.sky_horizon_color = Color(0.46, 0.49, 0.52)
	psm.ground_horizon_color = Color(0.22, 0.24, 0.25)
	psm.ground_bottom_color = Color(0.10, 0.11, 0.12)
	psm.sun_angle_max = 28.0
	psm.sun_curve = 0.25
	sky.sky_material = psm
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.58
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.05
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.36, 0.39, 0.42)
	_env.fog_light_energy = 0.85
	_env.fog_density = 0.017
	_env.fog_sky_affect = 0.38
	_env.glow_enabled = true
	_env.glow_intensity = 0.38
	_env.glow_bloom = 0.08
	we.environment = _env
	add_child(we)

	# Overcast directional dawn light slicing across courtyard & skylight
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(0.90, 0.92, 0.96)
	_sun.light_energy = 1.38
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.6
	_sun.directional_shadow_max_distance = 72.0
	_sun.rotation_degrees = Vector3(-38, -28, 0)
	add_child(_sun)


func _setup_post_process() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	var cr := ColorRect.new()
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load("res://shaders/bodycam_post.gdshader")
	_post_mat.set_shader_parameter("lens_dirt_tex", MatLib.load_tex("lens_dirt.png"))
	cr.material = _post_mat
	cl.add_child(cr)


func _apply_quality(lvl: int) -> void:
	GameState.set_quality(lvl)
	_post_mat.set_shader_parameter("quality_level", float(lvl))
	if lvl == 0:
		_sun.shadow_enabled = false
		_env.glow_enabled = false
		_post_mat.set_shader_parameter("grain_strength", 0.018)
	elif lvl == 1:
		_sun.shadow_enabled = true
		_env.glow_enabled = false
		_post_mat.set_shader_parameter("grain_strength", 0.026)
	else:
		_sun.shadow_enabled = true
		_env.glow_enabled = true
		_post_mat.set_shader_parameter("grain_strength", 0.032)


func _clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	for child in _world_root.get_children():
		if child is EnemyOperator:
			child.queue_free()


func _spawn_wave(phase_id: int) -> void:
	var spots: Array = []
	if phase_id == 0:
		spots = [
			[Vector3(-4.5, 0, 5.5), 0.25],
			[Vector3(4.8, 0, 4.0), -0.30],
			[Vector3(-2.0, 0, 0.2), 0.10],
			[Vector3(6.8, 0, -1.0), -0.40],
		]
	elif phase_id == 1:
		spots = [
			[Vector3(-5.0, 0, -9.5), 0.15],
			[Vector3(5.6, 0, -9.8), -0.20],
			[Vector3(-9.5, 0, -14.0), 0.40],
			[Vector3(1.5, 0, -16.5), 0.0],
			[Vector3(9.8, 0, -18.5), -0.35],
			[Vector3(-2.0, 0, -23.0), 0.12],
		]
	elif phase_id == 2:
		spots = [
			[Vector3(-8.5, 0, -25.0), 0.85],
			[Vector3(2.8, 0, -27.5), -0.60],
		]
	elif phase_id == 3:
		spots = [
			[Vector3(-5.5, 0, -34.5), 0.20],
			[Vector3(5.2, 0, -38.5), -0.25],
			[Vector3(0.5, 0, -42.0), 0.0],
		]

	for sp in spots:
		var en := EnemyOperator.new()
		_world_root.add_child(en)
		en.setup(sp[0], sp[1], phase_id, _player, _world_root)
		en.died.connect(_on_enemy_died)
	GameState.hostiles_alive = get_tree().get_nodes_in_group("enemies").size()
	GameState.stats_updated.emit()


func _on_enemy_died(_enemy: EnemyOperator, is_headshot: bool) -> void:
	GameState.kills += 1
	GameState.score += 150 if is_headshot else 100
	if is_headshot:
		GameState.headshots += 1
		GameState.feed_message.emit("HOSTILE DOWN  [HEADSHOT]  +150", Color(0.98, 0.36, 0.28))
	else:
		GameState.feed_message.emit("HOSTILE DOWN  +100", Color(0.92, 0.94, 0.90))

	# Every 4 kills grants a tactical resupply drop
	if GameState.kills % 4 == 0 and GameState.game_mode != GameState.GameMode.KILLHOUSE:
		GameState.flashbangs = mini(GameState.flashbangs + 1, 5)
		GameState.spare_plates = mini(GameState.spare_plates + 1, 4)
		_player.weapon_sys._weapons[0]["reserve"] += 30
		AudioMgr.play_2d("radio_chirp", -1.5, 1.2)
		GameState.feed_message.emit("RESUPPLY: +1 M84  +1 PLATE  +30 RDS", Color(0.36, 0.90, 0.56))

	GameState.hostiles_alive = get_tree().get_nodes_in_group("enemies").size()
	GameState.stats_updated.emit()

	if GameState.hostiles_alive == 0:
		if GameState.game_mode == GameState.GameMode.SURVIVAL:
			GameState.wave_number += 1
			GameState.score += 250
			GameState.flashbangs = mini(GameState.flashbangs + 1, 5)
			GameState.spare_plates = mini(GameState.spare_plates + 1, 4)
			_player.weapon_sys._weapons[0]["reserve"] += 60
			AudioMgr.play_2d("radio_chirp", 0.0, 1.15)
			GameState.feed_message.emit("WAVE %d INCOMING — RESUPPLIED" % GameState.wave_number, Color(0.96, 0.80, 0.32))
			_spawn_wave((GameState.wave_number - 1) % 4)
			GameState.set_objective("SURVIVAL WAVE %d — HOLD COMPOUND" % GameState.wave_number, Vector3(0, 1.5, -12))
		elif GameState.game_mode == GameState.GameMode.KILLHOUSE:
			if GameState.best_killhouse_time <= 0.0 or GameState.elapsed_time < GameState.best_killhouse_time:
				GameState.best_killhouse_time = GameState.elapsed_time
			AudioMgr.play_2d("radio_chirp", 0.0, 1.3)
			GameState.set_mode(GameState.Mode.VICTORY)
		elif GameState.phase == 0:
			GameState.phase = 1
			AudioMgr.play_2d("radio_chirp", -1.0, 1.05)
			_spawn_wave(1)
			GameState.set_objective("BREACH & CLEAR WAREHOUSE INTERIOR", Vector3(0, 1.5, -16))
		elif GameState.phase == 1:
			GameState.phase = 2
			AudioMgr.play_2d("radio_chirp", -1.0, 1.12)
			_spawn_wave(2)
			GameState.set_objective("SECURE INTEL LAPTOP (COMMAND ROOM)", Vector3(-11.8, 1.2, -26.3))


func _start_game() -> void:
	_clear_enemies()
	GameState.reset_mission()
	_player.reset_player()
	_player.camera.current = true
	_title_cam.current = false
	if GameState.game_mode == GameState.GameMode.SURVIVAL:
		_spawn_wave(0)
		GameState.set_objective("SURVIVAL WAVE 1 — HOLD COMPOUND", Vector3(0, 1.5, 2.0))
	elif GameState.game_mode == GameState.GameMode.KILLHOUSE:
		_spawn_wave(1)
		_player.global_position = Vector3(0, 0.2, -1.5)
		GameState.set_objective("KILLHOUSE DRILL — CLEAR ALL TARGETS FAST", Vector3(0, 1.5, -16))
	else:
		_spawn_wave(0)
		GameState.set_objective("BREACH COURTYARD — NEUTRALIZE HOSTILES", Vector3(0, 1.5, 2.0))
	GameState.set_mode(GameState.Mode.PLAYING)
	AudioMgr.play_2d("radio_chirp", -2.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_TAB:
			if GameState.mode == GameState.Mode.PLAYING:
				GameState.set_mode(GameState.Mode.PAUSED)
			elif GameState.mode == GameState.Mode.PAUSED:
				GameState.set_mode(GameState.Mode.PLAYING)
		elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and GameState.mode == GameState.Mode.TITLE:
			_start_game()


func _process(delta: float) -> void:
	_time_sec += delta
	_post_mat.set_shader_parameter("time_sec", _time_sec)

	if GameState.mode == GameState.Mode.TITLE:
		# Dramatic slow-swaying bodycam overview looking across rain-soaked compound
		var sx = sin(_time_sec * 0.24) * 2.2
		var sy = 2.05 + sin(_time_sec * 0.48) * 0.10
		_title_cam.global_position = Vector3(-4.5 + sx, sy, 14.5)
		_title_cam.look_at(Vector3(1.5, 1.4, -4.0), Vector3.UP)
		_title_cam.rotation.z = sin(_time_sec * 0.35) * 0.025
		_post_mat.set_shader_parameter("exposure_mult", 1.02)
		_post_mat.set_shader_parameter("damage_amount", 0.0)
		_post_mat.set_shader_parameter("suppression_amount", 0.0)
		_post_mat.set_shader_parameter("flash_white", 0.0)
		_post_mat.set_shader_parameter("nvg_amount", 0.0)
		_level.update(delta, _title_cam.global_position, _time_sec)
		return

	if GameState.mode == GameState.Mode.PLAYING:
		GameState.elapsed_time += delta
		# Spawn LZ extraction ambush when player finishes intel decrypt (Campaign only)
		if GameState.game_mode == GameState.GameMode.CAMPAIGN and GameState.phase == 3 and get_tree().get_nodes_in_group("enemies").is_empty():
			_spawn_wave(3)

	# Bodycam auto-exposure simulation (boosts subtly when entering darker warehouse interior)
	var in_warehouse = _player.global_position.z < -2.2 and _player.global_position.z > -30.0
	var target_exp = 1.24 if in_warehouse else 1.00
	_exposure_cur = lerpf(_exposure_cur, target_exp, delta * 2.2)
	var fx = _player.get_post_effects()
	_post_mat.set_shader_parameter("exposure_mult", _exposure_cur)
	_post_mat.set_shader_parameter("damage_amount", fx["damage"])
	_post_mat.set_shader_parameter("suppression_amount", fx["suppression"])
	_post_mat.set_shader_parameter("flash_white", fx["flash"])
	_post_mat.set_shader_parameter("nvg_amount", 1.0 if GameState.nvg_on else 0.0)

	_level.update(delta, _player.global_position, _time_sec)

	if _shot_mode:
		_run_shot_harness(delta)


func _save_shot(filename: String) -> void:
	var img = get_viewport().get_texture().get_image()
	img.save_png("/tmp/" + filename)
	print("SAVED_SHOT: /tmp/" + filename)


func _run_shot_harness(_delta: float) -> void:
	_shot_timer += 1.0
	var f = int(_shot_timer)
	if _shot_stage == 0 and f >= 3:
		_save_shot("shot_title.png")
		_start_game()
		_shot_stage = 1
		_shot_timer = 0.0
	elif _shot_stage == 1 and f >= 2:
		_player.global_position = Vector3(-0.5, 0.2, 11.5)
		_player._yaw = -0.10
		_player._pitch = -0.02
		_shot_stage = 2
		_shot_timer = 0.0
	elif _shot_stage == 2 and f >= 3:
		_save_shot("shot_courtyard_hip.png")
		_player.weapon_sys._ads_blend = 1.0
		_player.weapon_sys._weapon_pivot.position = _player.weapon_sys._weapons[0]["ads_pos"]
		_player.weapon_sys._weapon_pivot.rotation = _player.weapon_sys._weapons[0]["ads_rot"]
		_player.camera.fov = 56.0
		_player.weapon_sys._fire_shot(_player.weapon_sys._weapons[0])
		_shot_stage = 3
		_shot_timer = 0.0
	elif _shot_stage == 3 and f >= 1:
		_save_shot("shot_courtyard_ads_fire.png")
		_player.weapon_sys._ads_blend = 0.0
		_player.camera.fov = 80.0
		_player.global_position = Vector3(-1.5, 0.2, -6.5)
		_player._yaw = -0.08
		_player._pitch = 0.04
		_spawn_wave(1)
		_shot_stage = 4
		_shot_timer = 0.0
	elif _shot_stage == 4 and f >= 3:
		_save_shot("shot_warehouse.png")
		_player.weapon_sys._select_weapon(1)
		_player.global_position = Vector3(-8.5, 0.2, -24.5)
		_player._yaw = 1.25
		_player._pitch = -0.15
		_shot_stage = 5
		_shot_timer = 0.0
	elif _shot_stage == 5 and f >= 3:
		_save_shot("shot_intel_pistol.png")
		_player.weapon_sys._select_weapon(0)
		_player.global_position = Vector3(-1.5, 0.2, -37.0)
		_player._yaw = -0.10
		_player._pitch = 0.0
		_shot_stage = 6
		_shot_timer = 0.0
	elif _shot_stage == 6 and f >= 3:
		_save_shot("shot_extract_lz.png")
		get_tree().quit(0)
