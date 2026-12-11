extends Node3D
## Menú principal de MotoStith 3D: la moto del jugador en el taller, con luz de estudio, y una
## interfaz sobria de texto a la izquierda. Carrera, en línea, color, opciones y salir.

var _bike: Bike3D
var _vis: Bike3DVisual
var _pivot: Node3D
var _garage: Garage3D
var _cam: Camera3D
var _t := 0.0
var _orbit := 0.0
var _drag := 0.0
var _ui: Control
var _home: Control
var _buttons: VBoxContainer
var _hint: Label
var _color_label: Label
var _swatches: Array[Button] = []
var _overlay: Control
var _shot := ""
var _quit_at := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot = a.substr(7)
		if a.begins_with("--quit-at="):
			_quit_at = float(a.substr(10))
	_garage = Garage3D.new()
	add_child(_garage)
	_garage.build()
	_pivot = Node3D.new()
	_pivot.position = Vector3(1.0, 0.06, 0.0)
	_pivot.rotation.y = 2.21
	add_child(_pivot)
	_make_bike()
	_cam = Camera3D.new()
	_cam.fov = 37.0
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = not CircuitDecor3D.low_quality()
	attr.dof_blur_far_distance = 6.6
	attr.dof_blur_far_transition = 3.0
	attr.dof_blur_amount = 0.06
	_cam.attributes = attr
	add_child(_cam)
	_cam.current = true
	_build_ui()
	if OS.get_cmdline_user_args().has("--options"):
		_options()
	if OS.get_cmdline_user_args().has("--lobby"):
		_online()


func _make_bike() -> void:
	if _bike:
		_bike.queue_free()
		_vis.queue_free()
	_bike = Bike3D.new()
	_bike.player_controlled = false
	_bike.freeze = true
	_pivot.add_child(_bike)
	_bike.position = Vector3(0, 0.5, 0)
	_vis = Bike3DVisual.new()
	_pivot.add_child(_vis)
	var data := GameData.vehicle(&"rookie").duplicate()
	data.color_primary = MotoApp.player_color()
	_vis.setup(_bike, data, 1, "")
	_garage.accent.light_color = MotoApp.player_color().lerp(Color.WHITE, 0.55)


func _process(delta: float) -> void:
	_t += delta
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_drag = lerpf(_drag, 0.0, 1.0 - exp(-1.2 * delta))
	_orbit = lerpf(_orbit, _drag, 1.0 - exp(-6.0 * delta))
	var ang := clampf(1.32 + sin(_t * 0.11) * 0.1 + _orbit, 0.75, 2.0)
	var base := _pivot.position + Vector3(0, 0.82, 0)
	var eye := base + Vector3(cos(ang) * 4.9, 0.28 + sin(_t * 0.17) * 0.05, sin(ang) * 4.9)
	_cam.look_at_from_position(eye, base, Vector3.UP)
	_cam.h_offset = -0.95
	if _shot != "" and _t > 3.0 and not has_meta("shot"):
		set_meta("shot", true)
		get_viewport().get_texture().get_image().save_png(_shot)
	if _quit_at > 0.0 and _t > _quit_at:
		get_tree().quit()


# --- Interfaz -------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	UITheme.full_rect(_ui)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_gradient(Vector2(0, 0), Vector2(1, 0), 0.82, Rect2(0, 0, 0.6, 1))
	_gradient(Vector2(0, 1), Vector2(0, 0), 0.6, Rect2(0, 0.72, 1, 0.28))
	_home = Control.new()
	UITheme.full_rect(_home)
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_home)
	var col := VBoxContainer.new()
	col.position = Vector2(72, 64)
	col.add_theme_constant_override("separation", 2)
	_home.add_child(col)
	col.add_child(MotoUI.label("MOTOSTITH", 54, Color.WHITE, 6))
	col.add_child(MotoUI.label("MOTOCROSS", 15, MotoUI.SOFT, 9))
	_buttons = VBoxContainer.new()
	_buttons.anchor_top = 1.0
	_buttons.anchor_bottom = 1.0
	_buttons.offset_left = 72
	_buttons.offset_top = -390
	_buttons.offset_bottom = -110
	_buttons.add_theme_constant_override("separation", 4)
	_home.add_child(_buttons)
	_buttons.add_child(_item("Carrera", "Contra 3 rivales, 3 vueltas al circuito", _race))
	_buttons.add_child(_item("En línea", "Hasta 4 jugadores en la misma sala", _online))
	_buttons.add_child(_item("Opciones", "Gráficos, pantalla y sonido", _options))
	_buttons.add_child(_item("Salir", "Cerrar el juego", func() -> void: get_tree().quit()))
	_build_footer()
	_build_colors()
	_refresh_color()
	_home.modulate.a = 0.0
	create_tween().tween_property(_home, "modulate:a", 1.0, 0.7)
	(_buttons.get_child(0) as Button).grab_focus.call_deferred()


## Sombra degradada detrás del texto. `area` en fracciones de pantalla.
func _gradient(from: Vector2, to: Vector2, alpha: float, area: Rect2) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.011, 0.014, alpha))
	g.set_color(1, Color(0.01, 0.011, 0.014, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.anchor_left = area.position.x
	r.anchor_top = area.position.y
	r.anchor_right = area.end.x
	r.anchor_bottom = area.end.y
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(r)


func _build_footer() -> void:
	var line := ColorRect.new()
	line.color = MotoUI.LINE
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.anchor_right = 1.0
	line.offset_left = 72
	line.offset_right = -72
	line.offset_top = -72
	line.offset_bottom = -71
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home.add_child(line)
	_hint = MotoUI.label("", 16, MotoUI.SOFT)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 72
	_hint.offset_top = -56
	_hint.offset_bottom = -30
	_home.add_child(_hint)


## Ficha de la moto (abajo a la derecha): color elegido y muestras para cambiarlo.
func _build_colors() -> void:
	var box := VBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -400
	box.offset_right = -72
	box.offset_top = -146
	box.offset_bottom = -86
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 10)
	_home.add_child(box)
	_color_label = MotoUI.label("", 15, MotoUI.SOFT, 2)
	_color_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_color_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for i in MotoApp.COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(22, 22)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(MotoApp.COLORS[i][0]).capitalize()
		b.pressed.connect(func() -> void: _set_color(i))
		row.add_child(b)
		_swatches.append(b)


## Opción del menú con su descripción al pie.
func _item(text: String, hint: String, action: Callable) -> Button:
	var b := MotoUI.item(text, action)
	b.focus_entered.connect(func() -> void: _hint.text = hint)
	return b


func _set_color(i: int) -> void:
	MotoApp.set_color_index(i)
	_refresh_color()
	_make_bike()


func _refresh_color() -> void:
	_color_label.text = "COLOR   " + String(MotoApp.COLORS[MotoApp.color_index()][0])
	for i in _swatches.size():
		var on := i == MotoApp.color_index()
		for st: String in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = (MotoApp.COLORS[i][1] as Color).darkened(0.12)
			sb.set_corner_radius_all(11)
			sb.corner_detail = 12
			sb.set_border_width_all(2)
			sb.border_color = Color.WHITE if on else (Color(1, 1, 1, 0.6) if st == "hover" else Color(1, 1, 1, 0.14))
			if on:
				sb.set_expand_margin_all(3)
				sb.set_corner_radius_all(14)
			_swatches[i].add_theme_stylebox_override(st, sb)
	for b in _buttons.get_children():
		(b.get_node("Bar") as ColorRect).color = MotoUI.accent()


func _unhandled_input(e: InputEvent) -> void:
	if _overlay != null:
		if e.is_action_pressed("ui_cancel"):
			var online := _overlay.get_child(0) as MotoOnline3D
			if online:
				online.back()
			else:
				_close_overlay()
		return
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask != 0:
		_drag = clampf(_drag + (e as InputEventMouseMotion).relative.x * 0.004, -0.55, 0.6)
	elif e.is_action_pressed("ui_left"):
		_set_color(MotoApp.color_index() - 1)
	elif e.is_action_pressed("ui_right"):
		_set_color(MotoApp.color_index() + 1)


# --- Acciones -------------------------------------------------------------------

func _race() -> void:
	SceneManager.goto_scene("res://scenes/race3d/CircuitRace3D.tscn")


func _online() -> void:
	var online := MotoOnline3D.new()
	_open_overlay(online)
	_overlay.self_modulate.a = 0.0
	online.closed.connect(_close_overlay)


func _options() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(72, 64)
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 0)
	box.add_child(MotoUI.label("Opciones", 44, Color.WHITE, 2))
	box.add_child(UITheme.spacer(30))
	var s: Dictionary = SaveManager.data.settings
	var quality := _toggle("Gráficos altos", not bool(s.get("performance_mode", false)), func(on: bool) -> void:
		s["performance_mode"] = not on
		SaveManager.commit()
		GameManager.apply_performance_mode())
	_option_row(box, quality)
	_option_row(box, _toggle("Pantalla completa", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, func(on: bool) -> void:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)))
	# Fotogramas estables: en pantallas rápidas limita a la mitad del refresco si el equipo no llega.
	_option_row(box, _toggle("Fotogramas estables", bool(s.get("stable_fps", true)), func(on: bool) -> void:
		s["stable_fps"] = on
		SaveManager.commit()))
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(440, 58)
	var name_l := MotoUI.label("Volumen", 22, Color(1, 1, 1, 0.85))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_l)
	var vol := HSlider.new()
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol.custom_minimum_size = Vector2(200, 24)
	vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vol.value_changed.connect(func(v: float) -> void: AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001))))
	for st: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.2) if st == "slider" else MotoUI.accent()
		sb.set_corner_radius_all(2)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		vol.add_theme_stylebox_override(st, sb)
	row.add_child(vol)
	_option_row(box, row)
	box.add_child(UITheme.spacer(26))
	var back := MotoUI.item("Volver", _close_overlay)
	box.add_child(back)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(box)
	_open_overlay(holder)
	_overlay.self_modulate.a = 0.0
	quality.grab_focus.call_deferred()


func _option_row(box: VBoxContainer, c: Control) -> void:
	box.add_child(c)
	box.add_child(MotoUI.rule())


func _toggle(text: String, on: bool, action: Callable) -> Button:
	var b := MotoUI.text_button(text, 22, Color(1, 1, 1, 0.75))
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size = Vector2(440, 58)
	var state := MotoUI.label("", 22, Color.WHITE)
	state.set_anchors_preset(Control.PRESET_FULL_RECT)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(state)
	var paint := func(v: bool) -> void:
		state.text = "Sí" if v else "No"
		state.add_theme_color_override("font_color", MotoUI.accent() if v else Color(1, 1, 1, 0.4))
	paint.call(on)
	b.toggled.connect(func(v: bool) -> void:
		paint.call(v)
		action.call(v))
	return b


func _open_overlay(c: Control) -> void:
	if _overlay:
		_overlay.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.011, 0.014, 0.72)
	UITheme.full_rect(shade)
	_ui.add_child(shade)
	_overlay = shade
	UITheme.full_rect(c)
	shade.add_child(c)
	shade.modulate.a = 0.0
	create_tween().tween_property(shade, "modulate:a", 1.0, 0.2)
	_home.visible = false


func _close_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	_home.visible = true
	(_buttons.get_child(0) as Button).grab_focus()
