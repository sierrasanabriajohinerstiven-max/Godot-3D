extends Node3D
## Menú principal de MotoStith 3D: el circuito de fondo al atardecer, la moto del jugador
## girando en un pedestal de tierra, título grande y botones inclinados que entran animados.
## Carrera, en línea, color de la moto, opciones y salir.

const PURPLE := Color(0.56, 0.24, 1.0)
const ORANGE := Color(1.0, 0.45, 0.08)

var _bike: Bike3D
var _vis: Bike3DVisual
var _pivot: Node3D
var _cam: Camera3D
var _t := 0.0
var _ui: Control
var _buttons: VBoxContainer
var _color_label: Label
var _overlay: Control
var _shot := ""
var _quit_at := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot = a.substr(7)
		if a.begins_with("--quit-at="):
			_quit_at = float(a.substr(10))
	var circuit := Circuit3D.new()
	add_child(circuit)
	circuit.build(true)
	var decor := CircuitDecor3D.new()
	add_child(decor)
	decor.build(circuit)
	_golden_hour(decor)
	# La moto, quieta y congelada, sobre la recta de salida.
	var xf := circuit.transform_at(70.0, 2.5)
	_pivot = Node3D.new()
	_pivot.position = xf.origin + Vector3(0, 0.05, 0)
	add_child(_pivot)
	_make_bike()
	_cam = Camera3D.new()
	_cam.fov = 48.0
	add_child(_cam)
	_cam.current = true
	_build_ui()
	_intro()


## Luz de atardecer: sol bajo y cálido, sombras largas.
func _golden_hour(decor: Node) -> void:
	for n in decor.get_children():
		if n is DirectionalLight3D:
			var sun := n as DirectionalLight3D
			sun.rotation_degrees = Vector3(-14.0, 140.0, 0.0)
			sun.light_color = Color(1.0, 0.74, 0.5)
			sun.light_energy = 1.6
		if n is WorldEnvironment:
			var env := (n as WorldEnvironment).environment
			env.tonemap_exposure = 0.9
			env.adjustment_saturation = 1.05


func _make_bike() -> void:
	if _bike:
		_bike.queue_free()
		_vis.queue_free()
	_bike = Bike3D.new()
	_bike.player_controlled = false
	_bike.freeze = true
	_pivot.add_child(_bike)
	_bike.position = Vector3(0, 0.55, 0)
	_vis = Bike3DVisual.new()
	_pivot.add_child(_vis)
	var data := GameData.vehicle(&"rookie").duplicate()
	data.color_primary = MotoApp.player_color()
	data.color_rider = MotoApp.player_color().darkened(0.6)
	_vis.setup(_bike, data, 1, "")


func _process(delta: float) -> void:
	_t += delta
	if _pivot:
		_pivot.rotate_y(delta * 0.35)
		# Cámara: a la derecha de la moto para que la deje en el lado derecho de la pantalla.
		var base := _pivot.global_position
		var ang := 0.5 + sin(_t * 0.12) * 0.25
		var eye := base + Vector3(cos(ang) * 5.2, 1.35 + sin(_t * 0.2) * 0.15, sin(ang) * 5.2)
		_cam.look_at_from_position(eye, base + Vector3(0, 0.75, 0))
		_cam.h_offset = -1.35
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
	layer.add_child(_ui)
	# Velo oscuro degradado a la izquierda (legibilidad) y viñeta abajo.
	var veil := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.01, 0.05, 0.92))
	g.set_color(1, Color(0.02, 0.01, 0.05, 0.0))
	g.add_point(0.45, Color(0.04, 0.02, 0.08, 0.6))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(1, 0)
	veil.texture = gt
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.anchor_bottom = 1.0
	veil.anchor_right = 0.62
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(veil)
	var col := VBoxContainer.new()
	col.position = Vector2(64, 56)
	col.add_theme_constant_override("separation", 6)
	_ui.add_child(col)
	var tag := _label("MOTOCROSS  3D", 18, ORANGE)
	tag.add_theme_constant_override("outline_size", 0)
	col.add_child(tag)
	var title := _label("MOTOSTITH", 82, Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(PURPLE, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 4)
	title.add_theme_constant_override("shadow_offset_y", 4)
	col.add_child(title)
	for bar: Array in [[330.0, 5.0, ORANGE], [240.0, 3.0, PURPLE]]:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(bar[0], bar[1])
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var sb := StyleBoxFlat.new()
		sb.bg_color = bar[2]
		sb.set_corner_radius_all(4)
		sb.anti_aliasing = true
		p.add_theme_stylebox_override("panel", sb)
		col.add_child(p)
	col.add_child(UITheme.spacer(26))
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	col.add_child(_buttons)
	_buttons.add_child(_menu_button("CARRERA", "4 pilotos · 3 vueltas", _race))
	_buttons.add_child(_menu_button("EN LÍNEA", "hasta 4 jugadores", _online))
	_buttons.add_child(_menu_button("OPCIONES", "gráficos y sonido", _options))
	_buttons.add_child(_menu_button("SALIR", "", func() -> void: get_tree().quit()))
	# Selector de color, abajo a la derecha, bajo la moto.
	var picker := HBoxContainer.new()
	picker.anchor_left = 1.0
	picker.anchor_top = 1.0
	picker.anchor_right = 1.0
	picker.anchor_bottom = 1.0
	picker.offset_left = -360
	picker.offset_top = -96
	picker.offset_right = -36
	picker.offset_bottom = -40
	picker.alignment = BoxContainer.ALIGNMENT_CENTER
	picker.add_theme_constant_override("separation", 12)
	_ui.add_child(picker)
	picker.add_child(_arrow("◀", -1))
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(170, 0)
	picker.add_child(box)
	box.add_child(_label("COLOR DE TU MOTO", 12, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER))
	_color_label = _label("", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_color_label)
	picker.add_child(_arrow("▶", 1))
	_refresh_color()
	var hint := _label("Enter / clic para elegir  ·  ◀ ▶ color  ·  Esc volver", 18, Color(1, 1, 1, 0.45))
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.position = Vector2(64, -34)
	_ui.add_child(hint)
	(_buttons.get_child(0) as Button).grab_focus.call_deferred()


func _label(text: String, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", UITheme.heading_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", maxi(2, size / 10))
	return l


## Botón redondeado (píldora) con subtítulo; al pasar el ratón o con el foco se ilumina
## en naranja y se desplaza a la derecha.
func _menu_button(text: String, sub: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = "  " + text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(320, 50)
	b.add_theme_font_override("font", UITheme.heading_font())
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal := _pill(Color(0.08, 0.05, 0.14, 0.72), Color(1, 1, 1, 0.14))
	var hot := _pill(Color(ORANGE, 0.95), Color(1, 0.85, 0.6, 0.6))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hot)
	b.add_theme_stylebox_override("focus", hot)
	b.add_theme_stylebox_override("pressed", _pill(Color(PURPLE, 0.95), Color(1, 1, 1, 0.5)))
	if sub != "":
		var s := _label(sub.to_upper(), 11, Color(1, 1, 1, 0.55))
		s.anchor_left = 1.0
		s.anchor_right = 1.0
		s.offset_left = -170
		s.offset_right = -20
		s.offset_top = 19
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.add_theme_constant_override("outline_size", 0)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(s)
	b.pressed.connect(action)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(func() -> void: _nudge(b, 14.0))
	b.focus_exited.connect(func() -> void: _nudge(b, 0.0))
	return b


func _pill(fill: Color, border: Color, radius: int = 25) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 16
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.content_margin_left = 20
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb


func _nudge(b: Control, x: float) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "position:x", x, 0.22)


func _arrow(text: String, dir: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(44, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	for st: Array in [["normal", Color(0.08, 0.05, 0.14, 0.78), Color(1, 1, 1, 0.15)], ["hover", Color(ORANGE, 0.95), Color(1, 1, 1, 0.5)], ["pressed", Color(PURPLE, 0.95), Color(1, 1, 1, 0.5)], ["focus", Color(ORANGE, 0.95), Color(1, 1, 1, 0.5)]]:
		var sb := _pill(st[1], st[2], 22)
		sb.content_margin_left = 0
		b.add_theme_stylebox_override(st[0], sb)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: _change_color(dir))
	return b


func _change_color(dir: int) -> void:
	MotoApp.set_color_index(MotoApp.color_index() + dir)
	_refresh_color()
	_make_bike()


func _refresh_color() -> void:
	_color_label.text = MotoApp.COLORS[MotoApp.color_index()][0]
	_color_label.add_theme_color_override("font_color", MotoApp.player_color().lightened(0.15))


## Entrada: el título y los botones llegan desde la izquierda uno tras otro.
func _intro() -> void:
	var items: Array[Control] = []
	for c in (_buttons.get_parent() as Control).get_children():
		items.append(c as Control)
	for i in items.size():
		var c := items[i]
		c.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(c, "modulate:a", 1.0, 0.45).set_delay(0.15 + i * 0.07)
	for i in _buttons.get_child_count():
		var b := _buttons.get_child(i) as Control
		b.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(b, "modulate:a", 1.0, 0.35).set_delay(0.6 + i * 0.09)


func _unhandled_input(e: InputEvent) -> void:
	if _overlay != null:
		if e.is_action_pressed("ui_cancel"):
			_close_overlay()
		return
	if e.is_action_pressed("ui_left"):
		_change_color(-1)
	elif e.is_action_pressed("ui_right"):
		_change_color(1)


# --- Acciones -------------------------------------------------------------------

func _race() -> void:
	SceneManager.goto_scene("res://scenes/race3d/CircuitRace3D.tscn")


## En línea: la pantalla de servidor y la sala del juego, dentro de un panel sobre el menú.
func _online() -> void:
	var mp := MultiplayerScreen.new()
	_open_overlay(mp)
	mp.back_requested.connect(_close_overlay)
	mp.entered_room.connect(func() -> void:
		var lobby := LobbyScreen.new()
		_open_overlay(lobby)
		lobby.back_requested.connect(_close_overlay))


func _options() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_box())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(_label("OPCIONES", 34, Color.WHITE))
	var s: Dictionary = SaveManager.data.settings
	var quality := CheckButton.new()
	quality.text = "Gráficos altos (sombras, reflejos, hierba)"
	quality.button_pressed = not bool(s.get("performance_mode", false))
	quality.add_theme_font_size_override("font_size", 19)
	quality.toggled.connect(func(on: bool) -> void:
		s["performance_mode"] = not on
		SaveManager.commit()
		GameManager.apply_performance_mode())
	box.add_child(quality)
	var full := CheckButton.new()
	full.text = "Pantalla completa"
	full.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	full.add_theme_font_size_override("font_size", 19)
	full.toggled.connect(func(on: bool) -> void:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED))
	box.add_child(full)
	box.add_child(_label("Volumen", 18, Color(1, 1, 1, 0.7)))
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol.custom_minimum_size = Vector2(380, 24)
	vol.value_changed.connect(func(v: float) -> void: AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001))))
	box.add_child(vol)
	var back := _menu_button("VOLVER", "", _close_overlay)
	box.add_child(back)
	_open_overlay(panel, true)
	quality.grab_focus.call_deferred()


func _open_overlay(c: Control, centered: bool = false) -> void:
	if _overlay:
		_overlay.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.05, 0.6)
	UITheme.full_rect(shade)
	_ui.add_child(shade)
	_overlay = shade
	if centered:
		var cc := CenterContainer.new()
		UITheme.full_rect(cc)
		shade.add_child(cc)
		cc.add_child(c)
	else:
		UITheme.full_rect(c)
		shade.add_child(c)
	shade.modulate.a = 0.0
	create_tween().tween_property(shade, "modulate:a", 1.0, 0.2)
	_buttons.visible = false


func _close_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	_buttons.visible = true
	(_buttons.get_child(0) as Button).grab_focus()


func _panel_box() -> StyleBoxFlat:
	var sb := _pill(Color(0.05, 0.03, 0.1, 0.94), Color(1, 1, 1, 0.12), 20)
	sb.set_content_margin_all(30)
	return sb
