extends CanvasLayer
class_name BodycamHUD

signal deploy_requested()
signal resume_requested()
signal restart_requested()
signal quality_selected(level: int)

var _rec_dot: ColorRect
var _timestamp_lbl: Label
var _cam_header: Label
var _objective_lbl: Label
var _compass_lbl: Label
var _ammo_lbl: Label
var _status_lbl: Label
var _vitals_lbl: Label
var _health_bar: ColorRect
var _armor_bar: ColorRect
var _stamina_bar: ColorRect
var _feed_lbl: Label
var _feed_timer: float = 0.0
var _interact_panel: Control
var _interact_lbl: Label
var _interact_fill: ColorRect
var _hit_cross: Control
var _hit_timer: float = 0.0
var _hit_kill: bool = false

var _hud_playing: Control
var _title_panel: Control
var _pause_panel: Control
var _end_panel: Control
var _end_title: Label
var _end_stats: Label
var _q_buttons: Array[Button] = []
var _m_buttons: Array[Button] = []

var _ms_base: float = 0.0
var _blink_t: float = 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	GameState.state_changed.connect(_on_state_changed)
	GameState.objective_changed.connect(_on_objective_changed)
	GameState.stats_updated.connect(_refresh_stats)
	GameState.hit_marker.connect(_on_hit_marker)
	GameState.feed_message.connect(_on_feed_message)
	_on_state_changed("TITLE")


func _make_label(txt: String, font_sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Always-visible Bodycam OSD Watermark (top-right, authentic Axon style) ---
	var osd := VBoxContainer.new()
	osd.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	osd.offset_left = -350
	osd.offset_right = -26
	osd.offset_top = 20
	osd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	osd.add_theme_constant_override("separation", 2)
	root.add_child(osd)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 8)
	_rec_dot = ColorRect.new()
	_rec_dot.custom_minimum_size = Vector2(11, 11)
	_rec_dot.color = Color(0.92, 0.14, 0.12)
	_rec_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_rec_dot)
	_cam_header = _make_label("REC  AXON BODY 4 // CAM-04", 15, Color(0.94, 0.95, 0.92, 0.92))
	top_row.add_child(_cam_header)
	osd.add_child(top_row)

	_timestamp_lbl = _make_label("2026-12-26  05:42:18.000 UTC", 14, Color(0.86, 0.89, 0.85, 0.88))
	_timestamp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	osd.add_child(_timestamp_lbl)

	var sub_osd := _make_label("OP: CONCRETE DAWN  |  GHOST-1  |  BAT 84%", 12, Color(0.76, 0.80, 0.76, 0.78))
	sub_osd.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	osd.add_child(sub_osd)

	# --- Playing HUD Layer ---
	_hud_playing = Control.new()
	_hud_playing.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_playing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hud_playing)

	# Top-left Objective + Hostiles counter
	var obj_box := VBoxContainer.new()
	obj_box.offset_left = 26
	obj_box.offset_top = 20
	obj_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_playing.add_child(obj_box)
	_objective_lbl = _make_label("BREACH COURTYARD", 14, Color(0.92, 0.86, 0.56, 0.92))
	obj_box.add_child(_objective_lbl)

	_feed_lbl = _make_label("", 13, Color(0.92, 0.95, 0.90, 0.92))
	_feed_lbl.position = Vector2(26, 86)
	_hud_playing.add_child(_feed_lbl)

	# Top-center minimalist tactical compass tape
	_compass_lbl = _make_label("N   ·   NE   ·   E", 14, Color(0.88, 0.90, 0.86, 0.82))
	_compass_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_compass_lbl.offset_top = 18
	_compass_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_playing.add_child(_compass_lbl)

	# Bottom-left minimal vitals, plate carrier, & stamina bars
	var vit_box := VBoxContainer.new()
	vit_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vit_box.offset_left = 26
	vit_box.offset_top = -94
	vit_box.offset_right = 260
	vit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vit_box.add_theme_constant_override("separation", 5)
	_hud_playing.add_child(vit_box)

	_vitals_lbl = _make_label("HP 100   |   PLATE 100  (x2)", 12, Color(0.86, 0.89, 0.86, 0.86))
	vit_box.add_child(_vitals_lbl)

	var hbg := ColorRect.new()
	hbg.color = Color(0.06, 0.07, 0.07, 0.72)
	hbg.custom_minimum_size = Vector2(180, 6)
	_health_bar = ColorRect.new()
	_health_bar.color = Color(0.82, 0.86, 0.80, 0.92)
	_health_bar.size = Vector2(180, 6)
	hbg.add_child(_health_bar)
	vit_box.add_child(hbg)

	var abg := ColorRect.new()
	abg.color = Color(0.06, 0.07, 0.07, 0.72)
	abg.custom_minimum_size = Vector2(180, 4)
	_armor_bar = ColorRect.new()
	_armor_bar.color = Color(0.42, 0.72, 0.92, 0.88)
	_armor_bar.size = Vector2(180, 4)
	abg.add_child(_armor_bar)
	vit_box.add_child(abg)

	var sbg := ColorRect.new()
	sbg.color = Color(0.06, 0.07, 0.07, 0.72)
	sbg.custom_minimum_size = Vector2(180, 3)
	_stamina_bar = ColorRect.new()
	_stamina_bar.color = Color(0.92, 0.82, 0.38, 0.82)
	_stamina_bar.size = Vector2(180, 3)
	sbg.add_child(_stamina_bar)
	vit_box.add_child(sbg)

	# Bottom-right minimal weapon & ammo status
	var wep_box := VBoxContainer.new()
	wep_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wep_box.offset_left = -330
	wep_box.offset_right = -26
	wep_box.offset_top = -88
	wep_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wep_box.add_theme_constant_override("separation", 2)
	_hud_playing.add_child(wep_box)

	_ammo_lbl = _make_label("M4A1 SOPMOD  30 / 180", 20, Color(0.92, 0.94, 0.90, 0.94))
	_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wep_box.add_child(_ammo_lbl)

	_status_lbl = _make_label("AUTO  ·  SUPP  ·  LSR ON  ·  FL ON  ·  M84 x3", 12, Color(0.78, 0.82, 0.76, 0.82))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wep_box.add_child(_status_lbl)

	# Interact progress bar (Intel decrypt / Extraction)
	_interact_panel = VBoxContainer.new()
	_interact_panel.set_anchors_preset(Control.PRESET_CENTER)
	_interact_panel.offset_left = -150
	_interact_panel.offset_right = 150
	_interact_panel.offset_top = 80
	_interact_panel.visible = false
	_hud_playing.add_child(_interact_panel)
	_interact_lbl = _make_label("DECRYPTING INTEL...", 15, Color(0.32, 0.92, 1.0))
	_interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_panel.add_child(_interact_lbl)
	var ibg := ColorRect.new()
	ibg.color = Color(0.05, 0.08, 0.10, 0.80)
	ibg.custom_minimum_size = Vector2(300, 8)
	_interact_fill = ColorRect.new()
	_interact_fill.color = Color(0.24, 0.88, 1.0)
	_interact_fill.size = Vector2(0, 8)
	ibg.add_child(_interact_fill)
	_interact_panel.add_child(ibg)

	# Subtle realistic hit confirmation tick (no arcade giant X)
	_hit_cross = Control.new()
	_hit_cross.set_anchors_preset(Control.PRESET_CENTER)
	_hit_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_cross.visible = false
	for d in [Vector2(-10, -10), Vector2(6, -10), Vector2(-10, 6), Vector2(6, 6)]:
		var seg := ColorRect.new()
		seg.position = d
		seg.size = Vector2(4, 4)
		seg.color = Color(1, 1, 1, 0.85)
		_hit_cross.add_child(seg)
	_hud_playing.add_child(_hit_cross)

	# --- Title Screen (Framing Live 3D Bodycam Scene!) ---
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_title_panel)

	var left_card := VBoxContainer.new()
	left_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left_card.offset_left = 48
	left_card.offset_top = -345
	left_card.offset_right = 560
	left_card.add_theme_constant_override("separation", 10)
	_title_panel.add_child(left_card)

	left_card.add_child(_make_label("CLASSIFIED // OPERATION 04 // BODYCAM FEED", 13, Color(0.92, 0.34, 0.26, 0.94)))
	left_card.add_child(_make_label("MW4: BREACH", 48, Color(0.94, 0.96, 0.92, 0.98)))
	left_card.add_child(_make_label("Tactical CQB Realism  ·  Overcast Dawn  ·  Rain Compound", 15, Color(0.80, 0.84, 0.78, 0.88)))

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	for i in range(3):
		var mnames = ["CAMPAIGN", "SURVIVAL", "KILLHOUSE"]
		var mb := _make_btn(mnames[i], Vector2(118, 34), Color(0.14, 0.17, 0.18, 0.88))
		mb.add_theme_font_size_override("font_size", 12)
		var mid := i
		mb.pressed.connect(func():
			GameState.game_mode = mid as GameState.GameMode
			_update_m_buttons(mid)
		)
		mode_row.add_child(mb)
		_m_buttons.append(mb)
	_update_m_buttons(GameState.game_mode)
	left_card.add_child(mode_row)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	var deploy_btn := _make_btn("DEPLOY  [ENTER]", Vector2(210, 48), Color(0.82, 0.22, 0.16, 0.92))
	deploy_btn.pressed.connect(func(): deploy_requested.emit())
	btn_row.add_child(deploy_btn)

	for i in range(3):
		var names = ["PERF", "MED", "HIGH"]
		var qb := _make_btn(names[i], Vector2(72, 48), Color(0.16, 0.19, 0.20, 0.85))
		var lvl := i
		qb.pressed.connect(func():
			quality_selected.emit(lvl)
			_update_q_buttons(lvl)
		)
		btn_row.add_child(qb)
		_q_buttons.append(qb)
	_update_q_buttons(GameState.quality_level)
	left_card.add_child(btn_row)

	var ctrl_lbl := _make_label(
		"WASD Move  ·  MOUSE Aim  ·  RMB ADS  ·  LMB Fire  ·  Q/E Lean  ·  C Crouch  ·  SHIFT Sprint\nR Reload  ·  1/2 Switch  ·  4 Plate  ·  G M84  ·  N NVG  ·  F Light  ·  L Laser  ·  V Auto/Semi  ·  U Supp",
		12, Color(0.76, 0.80, 0.75, 0.82)
	)
	left_card.add_child(ctrl_lbl)

	# --- Pause Panel ---
	_pause_panel = _make_center_card("PAUSED // LINK STANDBY", "RESUME", func(): resume_requested.emit(), "REDEPLOY", func(): restart_requested.emit())
	root.add_child(_pause_panel)

	# --- End / Victory / KIA Panel ---
	_end_panel = Control.new()
	_end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_panel.visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.05, 0.65)
	_end_panel.add_child(dim)
	var ec := VBoxContainer.new()
	ec.set_anchors_preset(Control.PRESET_CENTER)
	ec.offset_left = -240
	ec.offset_right = 240
	ec.offset_top = -150
	ec.add_theme_constant_override("separation", 12)
	_end_panel.add_child(ec)
	_end_title = _make_label("OPERATION COMPLETE", 34, Color(0.32, 0.92, 0.56))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ec.add_child(_end_title)
	_end_stats = _make_label("", 15, Color(0.90, 0.92, 0.88))
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ec.add_child(_end_stats)
	var rb := _make_btn("REDEPLOY", Vector2(220, 46), Color(0.82, 0.22, 0.16, 0.92))
	rb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rb.pressed.connect(func(): restart_requested.emit())
	ec.add_child(rb)
	root.add_child(_end_panel)


func _make_btn(text: String, min_sz: Vector2, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.95, 0.96, 0.93))
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.85, 0.88, 0.82, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate()
	sbh.bg_color = bg.lightened(0.18)
	b.add_theme_stylebox_override("hover", sbh)
	return b


func _make_center_card(title: String, b1: String, c1: Callable, b2: String, c2: Callable) -> Control:
	var wrap := Control.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.05, 0.58)
	wrap.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -160
	box.offset_right = 160
	box.offset_top = -90
	box.add_theme_constant_override("separation", 12)
	var tl := _make_label(title, 26, Color(0.94, 0.96, 0.92))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tl)
	var btn1 := _make_btn(b1, Vector2(220, 44), Color(0.82, 0.22, 0.16, 0.92))
	btn1.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn1.pressed.connect(c1)
	box.add_child(btn1)
	var btn2 := _make_btn(b2, Vector2(220, 42), Color(0.20, 0.23, 0.24, 0.90))
	btn2.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn2.pressed.connect(c2)
	box.add_child(btn2)
	wrap.add_child(box)
	return wrap


func _update_q_buttons(lvl: int) -> void:
	for i in range(_q_buttons.size()):
		var sb := _q_buttons[i].get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		sb.border_color = Color(0.92, 0.78, 0.34, 0.95) if i == lvl else Color(0.85, 0.88, 0.82, 0.25)
		sb.set_border_width_all(2 if i == lvl else 1)
		_q_buttons[i].add_theme_stylebox_override("normal", sb)


func _update_m_buttons(mid: int) -> void:
	for i in range(_m_buttons.size()):
		var sb := _m_buttons[i].get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		sb.border_color = Color(0.92, 0.34, 0.26, 0.98) if i == mid else Color(0.85, 0.88, 0.82, 0.25)
		sb.set_border_width_all(2 if i == mid else 1)
		_m_buttons[i].add_theme_stylebox_override("normal", sb)


func _on_feed_message(text: String, col: Color) -> void:
	_feed_lbl.text = text
	_feed_lbl.add_theme_color_override("font_color", col)
	_feed_timer = 2.6


func _on_state_changed(st: String) -> void:
	_title_panel.visible = (st == "TITLE")
	_hud_playing.visible = (st == "PLAYING")
	_pause_panel.visible = (st == "PAUSED")
	_end_panel.visible = (st == "VICTORY" or st == "DEAD")
	if st == "VICTORY":
		_end_title.text = "KILLHOUSE CLEARED" if GameState.game_mode == GameState.GameMode.KILLHOUSE else "EXTRACTION COMPLETE"
		_end_title.add_theme_color_override("font_color", Color(0.28, 0.92, 0.54))
		_end_stats.text = _format_aar()
	elif st == "DEAD":
		_end_title.text = "SIGNAL LOST // KIA"
		_end_title.add_theme_color_override("font_color", Color(0.92, 0.24, 0.20))
		_end_stats.text = _format_aar()


func _format_aar() -> String:
	var mins = int(GameState.elapsed_time) / 60
	var secs = int(GameState.elapsed_time) % 60
	var base = "TIME  %02d:%02d   |   HOSTILES NEUTRALIZED  %d\nHEADSHOTS  %d   |   ACCURACY  %.1f%%   |   SCORE  %d\nSHOTS FIRED  %d   |   DAMAGE TAKEN  %d" % [
		mins, secs, GameState.kills, GameState.headshots, GameState.get_accuracy(), GameState.score, GameState.shots_fired, GameState.damage_taken
	]
	if GameState.game_mode == GameState.GameMode.SURVIVAL:
		base += "\nWAVE REACHED  %d" % GameState.wave_number
	elif GameState.game_mode == GameState.GameMode.KILLHOUSE:
		var rating = "S" if GameState.elapsed_time < 22.0 else ("A" if GameState.elapsed_time < 34.0 else ("B" if GameState.elapsed_time < 50.0 else "C"))
		base += "\nRATING  [ %s ]   |   BEST  %.1fs" % [rating, GameState.best_killhouse_time]
	return base


func _on_objective_changed(text: String, _target: Vector3) -> void:
	_objective_lbl.text = "%s  |  HOSTILES: %d" % [text, GameState.hostiles_alive]


func _on_hit_marker(is_kill: bool, is_headshot: bool) -> void:
	_hit_timer = 0.16 if is_kill else 0.10
	_hit_kill = is_kill
	var col = Color(0.95, 0.20, 0.16, 0.95) if (is_kill or is_headshot) else Color(0.95, 0.95, 0.92, 0.88)
	for c in _hit_cross.get_children():
		(c as ColorRect).color = col
	_hit_cross.visible = true


func _refresh_stats() -> void:
	_objective_lbl.text = "%s  |  HOSTILES: %d" % [GameState.objective_text, GameState.hostiles_alive]
	var reload_tag = " [RELOADING]" if GameState.is_reloading else ""
	_ammo_lbl.text = "%s  %02d / %03d%s" % [GameState.weapon_name, GameState.ammo_mag, GameState.ammo_reserve, reload_tag]
	var supp_txt = "SUPP" if GameState.suppressed else "LOUD"
	var lsr_txt = "LSR ON" if GameState.laser_on else "LSR OFF"
	var nvg_txt = "NVG ON" if GameState.nvg_on else "NVG"
	_status_lbl.text = "%s  ·  %s  ·  %s  ·  %s  ·  M84 x%d" % [GameState.fire_mode, supp_txt, lsr_txt, nvg_txt, GameState.flashbangs]


func _process(delta: float) -> void:
	_ms_base += delta
	_blink_t += delta
	_rec_dot.visible = fmod(_blink_t, 1.2) < 0.72

	var sec_total = 5 * 3600 + 42 * 60 + 18 + int(_ms_base)
	var hh = (sec_total / 3600) % 24
	var mm = (sec_total / 60) % 60
	var ss = sec_total % 60
	var ms = int(fmod(_ms_base, 1.0) * 1000.0)
	_timestamp_lbl.text = "2026-12-26  %02d:%02d:%02d.%03d UTC" % [hh, mm, ss, ms]

	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0:
			_hit_cross.visible = false

	if _feed_timer > 0.0:
		_feed_timer -= delta
		if _feed_timer <= 0.0:
			_feed_lbl.text = ""

	if GameState.mode == GameState.Mode.PLAYING:
		_vitals_lbl.text = "HP %d   |   PLATE %d  (x%d)   |   PTS %d" % [int(GameState.player_health), int(GameState.player_armor), GameState.spare_plates, GameState.score]
		_health_bar.size.x = 180.0 * clampf(GameState.player_health / 100.0, 0.0, 1.0)
		_armor_bar.size.x = 180.0 * clampf(GameState.player_armor / 100.0, 0.0, 1.0)
		_stamina_bar.size.x = 180.0 * clampf(GameState.player_stamina / 100.0, 0.0, 1.0)
		_interact_panel.visible = GameState.is_interacting
		if GameState.is_interacting:
			_interact_lbl.text = GameState.interact_prompt
			_interact_fill.size.x = 300.0 * GameState.interact_progress

		# Tactical heading & bearing to objective
		var deg = int(posmod(rad_to_deg(-GameState.player_yaw), 360.0))
		var dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
		var card = dirs[int(((deg + 22.5) / 45.0)) % 8]
		var to_obj = GameState.objective_target - GameState.player_pos
		var dist = int(Vector2(to_obj.x, to_obj.z).length())
		_compass_lbl.text = "%03d° %s   |   OBJ %dm" % [deg, card, dist]
