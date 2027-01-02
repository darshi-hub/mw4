extends Node

signal state_changed(new_state: String)
signal objective_changed(text: String, target_pos: Vector3)
signal enemy_killed(total_kills: int, headshots: int)
signal stats_updated()
signal quality_changed(level: int)
signal flash_event(pos: Vector3, strength: float)
signal hit_marker(is_kill: bool, is_headshot: bool)
signal feed_message(text: String, col: Color)

enum Mode { TITLE, PLAYING, PAUSED, VICTORY, DEAD }
enum GameMode { CAMPAIGN, SURVIVAL, KILLHOUSE }

var mode: Mode = Mode.TITLE
var game_mode: GameMode = GameMode.CAMPAIGN
var quality_level: int = 2 # 2=HIGH, 1=MED, 0=PERF

# Mission / Mode progress
var phase: int = 0 # 0=Courtyard Breach, 1=Warehouse Clear, 2=Intel Recovery, 3=Extract LZ
var wave_number: int = 1
var score: int = 0
var best_killhouse_time: float = 0.0
var objective_text: String = "BREACH SECTOR 04 COURTYARD"
var objective_target: Vector3 = Vector3(0, 1.5, -14)
var hostiles_alive: int = 0
var intel_collected: bool = false
var extract_progress: float = 0.0

# Combat stats
var shots_fired: int = 0
var shots_hit: int = 0
var headshots: int = 0
var kills: int = 0
var elapsed_time: float = 0.0
var damage_taken: int = 0
var bodycam_fisheye: bool = true

# Weapon & tactical display mirrors
var weapon_name: String = "M4A1 SOPMOD"
var ammo_mag: int = 30
var ammo_mag_max: int = 30
var ammo_reserve: int = 150
var fire_mode: String = "AUTO"
var suppressed: bool = true
var laser_on: bool = true
var flashlight_on: bool = true
var nvg_on: bool = false
var flashbangs: int = 3
var spare_plates: int = 2
var player_health: float = 100.0
var player_armor: float = 100.0
var player_stamina: float = 100.0
var is_reloading: bool = false
var is_ads: bool = false
var is_interacting: bool = false
var interact_prompt: String = ""
var interact_progress: float = 0.0
var player_yaw: float = 0.0
var player_pos: Vector3 = Vector3.ZERO

# Mobile / Touch Controls State
var touch_controls_enabled: bool = false
var touch_move: Vector2 = Vector2.ZERO
var touch_look: Vector2 = Vector2.ZERO
var touch_fire: bool = false
var touch_ads: bool = false
var touch_sprint: bool = false
var touch_crouch: bool = false
var touch_lean: float = 0.0
var touch_jump_queued: bool = false
var touch_reload_queued: bool = false
var touch_swap_queued: bool = false
var touch_flash_queued: bool = false
var touch_light_queued: bool = false
var touch_laser_queued: bool = false
var touch_supp_queued: bool = false
var touch_mode_queued: bool = false
var touch_nvg_queued: bool = false
var touch_plate_queued: bool = false


func reset_mission() -> void:
	phase = 0
	wave_number = 1
	score = 0
	objective_text = "BREACH COURTYARD — NEUTRALIZE HOSTILES"
	objective_target = Vector3(0, 1.5, -12)
	hostiles_alive = 0
	intel_collected = false
	extract_progress = 0.0
	shots_fired = 0
	shots_hit = 0
	headshots = 0
	kills = 0
	elapsed_time = 0.0
	damage_taken = 0
	flashbangs = 3
	spare_plates = 2
	nvg_on = false
	player_health = 100.0
	player_armor = 100.0
	player_stamina = 100.0
	is_reloading = false
	is_ads = false
	is_interacting = false
	interact_prompt = ""
	interact_progress = 0.0
	stats_updated.emit()


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	match mode:
		Mode.PLAYING:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_tree().paused = false
			state_changed.emit("PLAYING")
		Mode.PAUSED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_tree().paused = true
			state_changed.emit("PAUSED")
		Mode.TITLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_tree().paused = false
			state_changed.emit("TITLE")
		Mode.VICTORY:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_tree().paused = false
			state_changed.emit("VICTORY")
		Mode.DEAD:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_tree().paused = false
			state_changed.emit("DEAD")


func set_objective(text: String, target: Vector3) -> void:
	objective_text = text
	objective_target = target
	objective_changed.emit(text, target)


func set_quality(level: int) -> void:
	quality_level = clampi(level, 0, 2)
	quality_changed.emit(quality_level)


func get_accuracy() -> float:
	if shots_fired <= 0:
		return 0.0
	return (float(shots_hit) / float(shots_fired)) * 100.0
