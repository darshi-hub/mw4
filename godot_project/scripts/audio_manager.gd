extends Node

var _streams: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _rain_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _tinnitus_player: AudioStreamPlayer
var _heartbeat_timer: float = 0.0
var _duck_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var files = [
		"m4_shot_0", "m4_shot_1", "m4_shot_2",
		"m4_supp_0", "m4_supp_1", "m4_supp_2",
		"pistol_shot_0", "pistol_shot_1", "pistol_shot_2",
		"enemy_shot_0", "enemy_shot_1", "enemy_shot_2",
		"brass_clink_0", "brass_clink_1", "brass_clink_2",
		"bullet_whiz", "dry_fire", "reload_magout", "reload_magin", "reload_bolt",
		"impact_concrete", "impact_metal", "impact_flesh",
		"step_wet_0", "step_wet_1", "step_wet_2", "step_wet_3",
		"flashbang_blast", "tinnitus", "grenade_bounce",
		"ambience_rain", "radio_chirp", "heartbeat", "player_hit", "tac_click",
	]
	for f in files:
		var path = "res://assets/audio/" + f + ".wav"
		if ResourceLoader.exists(path):
			var s = load(path)
			if s is AudioStreamWAV and f == "ambience_rain":
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = int(s.mix_rate * 7.5)
			_streams[f] = s

	for i in range(16):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool_2d.append(p)

	_rain_player = AudioStreamPlayer.new()
	_rain_player.volume_db = -14.0
	if _streams.has("ambience_rain"):
		_rain_player.stream = _streams["ambience_rain"]
		add_child(_rain_player)
		_rain_player.play()
	else:
		add_child(_rain_player)

	_heartbeat_player = AudioStreamPlayer.new()
	_heartbeat_player.volume_db = -80.0
	if _streams.has("heartbeat"):
		_heartbeat_player.stream = _streams["heartbeat"]
	add_child(_heartbeat_player)

	_tinnitus_player = AudioStreamPlayer.new()
	if _streams.has("tinnitus"):
		_tinnitus_player.stream = _streams["tinnitus"]
	add_child(_tinnitus_player)


func _process(delta: float) -> void:
	if _duck_timer > 0.0:
		_duck_timer = maxf(0.0, _duck_timer - delta)
		_rain_player.volume_db = lerpf(-30.0, -14.0, 1.0 - (_duck_timer / 3.2))
	else:
		_rain_player.volume_db = lerpf(_rain_player.volume_db, -14.0, delta * 2.0)

	# Keep ambient rain looping reliably in WebGL2 audio context
	if _rain_player.stream != null and not _rain_player.playing:
		_rain_player.play()

	if GameState.mode == GameState.Mode.PLAYING and GameState.player_health < 55.0:
		_heartbeat_timer -= delta
		var rate = lerpf(0.95, 0.45, clampf((55.0 - GameState.player_health) / 50.0, 0.0, 1.0))
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = rate
			if _heartbeat_player.stream != null:
				_heartbeat_player.volume_db = lerpf(-16.0, -4.0, clampf((55.0 - GameState.player_health) / 50.0, 0.0, 1.0))
				_heartbeat_player.play()


func play_2d(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	for p in _pool_2d:
		if not p.playing:
			p.stream = _streams[key]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return
	_pool_2d[0].stream = _streams[key]
	_pool_2d[0].volume_db = vol_db
	_pool_2d[0].pitch_scale = pitch
	_pool_2d[0].play()


func play_variant(prefix: String, count: int, vol_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	var idx = randi() % count
	var p = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	play_2d("%s_%d" % [prefix, idx], vol_db, p)


func play_3d(key: String, world_pos: Vector3, vol_db: float = 0.0, max_dist: float = 48.0, pitch_jitter: float = 0.06) -> void:
	if not _streams.has(key):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[key]
	p.volume_db = vol_db
	p.max_distance = max_dist
	p.unit_size = 7.5
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	add_child(p)
	p.global_position = world_pos
	p.play()
	p.finished.connect(p.queue_free)


func play_3d_variant(prefix: String, count: int, world_pos: Vector3, vol_db: float = 0.0, max_dist: float = 55.0) -> void:
	var idx = randi() % count
	play_3d("%s_%d" % [prefix, idx], world_pos, vol_db, max_dist)


func trigger_flash_tinnitus(intensity: float) -> void:
	_duck_timer = maxf(_duck_timer, 2.8 * intensity)
	if _tinnitus_player.stream != null:
		_tinnitus_player.volume_db = lerpf(-22.0, -5.0, clampf(intensity, 0.0, 1.0))
		_tinnitus_player.play()
