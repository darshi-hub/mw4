extends CanvasLayer
class_name TouchControls

# Responsive multi-touch mobile controls for MW4: BREACH // BODYCAM.
# Auto-enables on Android/iOS/Mobile Web; also toggleable via a compact button.

var _root: Control
var _controls_wrap: Control
var _toggle_btn: Button

var _joy_base: Control
var _joy_knob: ColorRect
var _joy_touch_id: int = -1
var _joy_center: Vector2 = Vector2.ZERO
const JOY_RADIUS := 68.0

var _look_touch_id: int = -1
var _look_last_pos: Vector2 = Vector2.ZERO
var _btn_rects: Array[Control] = []


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.touch_controls_enabled = _detect_mobile()
	_build_ui()
	GameState.state_changed.connect(_on_state_changed)
	_on_state_changed("TITLE")


func _detect_mobile() -> bool:
	var os_name := OS.get_name()
	if os_name == "Android" or os_name == "iOS":
		return true
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		var is_mob = JavaScriptBridge.eval("(/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent)) || (navigator.maxTouchPoints && navigator.maxTouchPoints > 1)", true)
		if is_mob == true:
			return true
	return DisplayServer.is_touchscreen_available()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Compact always-accessible Touch UI toggle (top-left under objective)
	_toggle_btn = _make_btn("TOUCH: ON" if GameState.touch_controls_enabled else "TOUCH: OFF", Vector2(104, 30), Color(0.12, 0.14, 0.15, 0.72), 11)
	_toggle_btn.position = Vector2(26, 48)
	_toggle_btn.pressed.connect(func():
		GameState.touch_controls_enabled = not GameState.touch_controls_enabled
		_toggle_btn.text = "TOUCH: ON" if GameState.touch_controls_enabled else "TOUCH: OFF"
		_update_visibility()
	)
	_root.add_child(_toggle_btn)

	# Playing-only multi-touch overlay
	_controls_wrap = Control.new()
	_controls_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_controls_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_controls_wrap)

	# Left Virtual Joystick (Move + push far up to auto-sprint)
	_joy_base = Panel.new()
	_joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.offset_left = 44
	_joy_base.offset_top = -224
	_joy_base.offset_right = 44 + int(JOY_RADIUS * 2.0)
	_joy_base.offset_bottom = -224 + int(JOY_RADIUS * 2.0)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var jstyle := StyleBoxFlat.new()
	jstyle.bg_color = Color(0.08, 0.10, 0.10, 0.34)
	jstyle.border_color = Color(0.86, 0.90, 0.84, 0.42)
	jstyle.set_border_width_all(2)
	jstyle.set_corner_radius_all(int(JOY_RADIUS))
	_joy_base.add_theme_stylebox_override("panel", jstyle)
	_controls_wrap.add_child(_joy_base)

	_joy_knob = ColorRect.new()
	_joy_knob.size = Vector2(46, 46)
	_joy_knob.color = Color(0.88, 0.92, 0.86, 0.62)
	_joy_knob.position = Vector2(JOY_RADIUS - 23.0, JOY_RADIUS - 23.0)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)

	# Right-side action buttons
	var fire_btn = _add_touch_btn("FIRE", Control.PRESET_BOTTOM_RIGHT, Vector2(-176, -196), Vector2(96, 86), Color(0.76, 0.18, 0.14, 0.62), 16,
		func(): GameState.touch_fire = true,
		func(): GameState.touch_fire = false
	)
	_btn_rects.append(fire_btn)

	var ads_btn = _add_touch_btn("ADS", Control.PRESET_BOTTOM_RIGHT, Vector2(-268, -166), Vector2(78, 66), Color(0.18, 0.22, 0.24, 0.60), 14,
		func(): GameState.touch_ads = not GameState.touch_ads,
		func(): pass
	)
	_btn_rects.append(ads_btn)

	var rld_btn = _add_touch_btn("RLD", Control.PRESET_BOTTOM_RIGHT, Vector2(-104, -278), Vector2(72, 54), Color(0.18, 0.22, 0.24, 0.60), 13,
		func(): GameState.touch_reload_queued = true,
		func(): pass
	)
	_btn_rects.append(rld_btn)

	var jmp_btn = _add_touch_btn("JMP", Control.PRESET_BOTTOM_RIGHT, Vector2(-188, -278), Vector2(72, 54), Color(0.18, 0.22, 0.24, 0.60), 13,
		func(): GameState.touch_jump_queued = true,
		func(): pass
	)
	_btn_rects.append(jmp_btn)

	var crh_btn = _add_touch_btn("CRH", Control.PRESET_BOTTOM_RIGHT, Vector2(-268, -242), Vector2(72, 52), Color(0.18, 0.22, 0.24, 0.60), 12,
		func(): GameState.touch_crouch = not GameState.touch_crouch,
		func(): pass
	)
	_btn_rects.append(crh_btn)

	var flsh_btn = _add_touch_btn("M84", Control.PRESET_BOTTOM_RIGHT, Vector2(-104, -342), Vector2(72, 48), Color(0.46, 0.36, 0.14, 0.62), 12,
		func(): GameState.touch_flash_queued = true,
		func(): pass
	)
	_btn_rects.append(flsh_btn)

	var swap_btn = _add_touch_btn("SWAP", Control.PRESET_BOTTOM_RIGHT, Vector2(-188, -342), Vector2(72, 48), Color(0.18, 0.22, 0.24, 0.60), 12,
		func(): GameState.touch_swap_queued = true,
		func(): pass
	)
	_btn_rects.append(swap_btn)

	# Lean Left / Right above left joystick
	var lean_l = _add_touch_btn("Q", Control.PRESET_BOTTOM_LEFT, Vector2(44, -288), Vector2(58, 48), Color(0.16, 0.19, 0.20, 0.56), 14,
		func(): GameState.touch_lean = -1.0,
		func(): if GameState.touch_lean < 0.0: GameState.touch_lean = 0.0
	)
	_btn_rects.append(lean_l)

	var lean_r = _add_touch_btn("E", Control.PRESET_BOTTOM_LEFT, Vector2(114, -288), Vector2(58, 48), Color(0.16, 0.19, 0.20, 0.56), 14,
		func(): GameState.touch_lean = 1.0,
		func(): if GameState.touch_lean > 0.0: GameState.touch_lean = 0.0
	)
	_btn_rects.append(lean_r)

	# Attachment & tactical toggle strip (top-right under bodycam timestamp)
	var nvg_btn = _add_touch_btn("NVG", Control.PRESET_TOP_RIGHT, Vector2(-314, 88), Vector2(44, 34), Color(0.10, 0.28, 0.14, 0.64), 11,
		func(): GameState.touch_nvg_queued = true, func(): pass)
	var plt_btn = _add_touch_btn("PLT", Control.PRESET_TOP_RIGHT, Vector2(-264, 88), Vector2(44, 34), Color(0.14, 0.24, 0.34, 0.64), 11,
		func(): GameState.touch_plate_queued = true, func(): pass)
	var fl_btn = _add_touch_btn("FL", Control.PRESET_TOP_RIGHT, Vector2(-214, 88), Vector2(44, 34), Color(0.16, 0.19, 0.20, 0.58), 11,
		func(): GameState.touch_light_queued = true, func(): pass)
	var lsr_btn = _add_touch_btn("LSR", Control.PRESET_TOP_RIGHT, Vector2(-164, 88), Vector2(44, 34), Color(0.16, 0.19, 0.20, 0.58), 11,
		func(): GameState.touch_laser_queued = true, func(): pass)
	var sup_btn = _add_touch_btn("SUP", Control.PRESET_TOP_RIGHT, Vector2(-114, 88), Vector2(44, 34), Color(0.16, 0.19, 0.20, 0.58), 11,
		func(): GameState.touch_supp_queued = true, func(): pass)
	var mod_btn = _add_touch_btn("MOD", Control.PRESET_TOP_RIGHT, Vector2(-64, 88), Vector2(44, 34), Color(0.16, 0.19, 0.20, 0.58), 11,
		func(): GameState.touch_mode_queued = true, func(): pass)
	_btn_rects.append_array([nvg_btn, plt_btn, fl_btn, lsr_btn, sup_btn, mod_btn])


func _make_btn(txt: String, sz: Vector2, bg: Color, font_sz: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.94, 0.96, 0.92, 0.94))
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.86, 0.90, 0.84, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", sb)
	var sbp := sb.duplicate()
	sbp.bg_color = bg.lightened(0.22)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("hover", sbp)
	return b


func _add_touch_btn(txt: String, preset: int, offset_tl: Vector2, sz: Vector2, bg: Color, font_sz: int, on_down: Callable, on_up: Callable) -> Button:
	var b := _make_btn(txt, sz, bg, font_sz)
	b.set_anchors_preset(preset)
	b.offset_left = offset_tl.x
	b.offset_top = offset_tl.y
	b.offset_right = offset_tl.x + sz.x
	b.offset_bottom = offset_tl.y + sz.y
	b.button_down.connect(on_down)
	b.button_up.connect(on_up)
	_controls_wrap.add_child(b)
	return b


func _on_state_changed(_st: String) -> void:
	_update_visibility()
	if GameState.mode != GameState.Mode.PLAYING:
		_joy_touch_id = -1
		_look_touch_id = -1
		GameState.touch_move = Vector2.ZERO
		GameState.touch_look = Vector2.ZERO
		GameState.touch_fire = false
		GameState.touch_sprint = false
		GameState.touch_lean = 0.0


func _update_visibility() -> void:
	var playing = (GameState.mode == GameState.Mode.PLAYING)
	_controls_wrap.visible = playing and GameState.touch_controls_enabled
	_toggle_btn.visible = (GameState.mode == GameState.Mode.PLAYING or GameState.mode == GameState.Mode.TITLE or GameState.mode == GameState.Mode.PAUSED)


func _point_over_button(pos: Vector2) -> bool:
	for b in _btn_rects:
		if b.visible and b.get_global_rect().has_point(pos):
			return true
	if _toggle_btn.visible and _toggle_btn.get_global_rect().has_point(pos):
		return true
	return false


func _input(event: InputEvent) -> void:
	if not GameState.touch_controls_enabled or GameState.mode != GameState.Mode.PLAYING:
		return

	var vp_w := _root.get_viewport_rect().size.x
	if event is InputEventScreenTouch:
		if event.pressed:
			if _point_over_button(event.position):
				return
			# Left half controls virtual joystick
			if event.position.x < vp_w * 0.45 and _joy_touch_id == -1:
				_joy_touch_id = event.index
				_joy_center = _joy_base.global_position + Vector2(JOY_RADIUS, JOY_RADIUS)
				_update_joystick(event.position)
			# Right half controls look camera drag
			elif event.position.x >= vp_w * 0.45 and _look_touch_id == -1:
				_look_touch_id = event.index
				_look_last_pos = event.position
		else:
			if event.index == _joy_touch_id:
				_joy_touch_id = -1
				GameState.touch_move = Vector2.ZERO
				GameState.touch_sprint = false
				_joy_knob.position = Vector2(JOY_RADIUS - 23.0, JOY_RADIUS - 23.0)
			elif event.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_id:
			_update_joystick(event.position)
		elif event.index == _look_touch_id:
			var delta_pos: Vector2 = event.position - _look_last_pos
			_look_last_pos = event.position
			GameState.touch_look += delta_pos


func _update_joystick(pos: Vector2) -> void:
	var diff = pos - _joy_center
	var dist = diff.length()
	var clamped = diff.normalized() * minf(dist, JOY_RADIUS) if dist > 0.0 else Vector2.ZERO
	_joy_knob.position = Vector2(JOY_RADIUS - 23.0, JOY_RADIUS - 23.0) + clamped
	var norm = clamped / JOY_RADIUS
	GameState.touch_move = norm
	GameState.touch_sprint = (norm.y < -0.82 and absf(norm.x) < 0.45)
