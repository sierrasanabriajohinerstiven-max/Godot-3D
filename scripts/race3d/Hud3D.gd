class_name Hud3D
extends CanvasLayer
## Interfaz de la carrera 3D (morado, negro y blanco). La alimenta la escena con `show_state(d)`:
##  { lap, laps, pos, total, time, best, speed, gear, rpm, manual, ping,
##    standings: [{name, color, me, finished, time}], dots: [{pos: Vector3, color, me}] }
## y muestra: posición, vuelta, tiempos, velocímetro con marcha, minimapa, tabla de pilotos,
## cuenta atrás / avisos y el panel de resultados.

const PURPLE := Color(0.56, 0.24, 1.0)
const PURPLE_DARK := Color(0.3, 0.1, 0.58)
const BLACK := Color(0.03, 0.02, 0.05, 0.78)
const WHITE := Color(1, 1, 1)
const DIM := Color(1, 1, 1, 0.6)

var _root: Control
var _pos: Label
var _pos_total: Label
var _lap: Label
var _time: Label
var _best: Label
var _gauge: Control
var _map: Control
var _list: VBoxContainer
var _center: Label
var _sub: Label
var _help: Label
var _trick: Label
var _trick_pts: Label
var _tricks: BikeTricks3D
var _results: PanelContainer
var _results_box: VBoxContainer
var _track2d := PackedVector2Array()
var _map_xf := Transform2D()
var _d: Dictionary = {}
var _center_scale: float = 1.0
var _last_center := ""
var _help_t: float = 10.0


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# Arriba a la izquierda: posición, vuelta y tiempos.
	var top := _panel(Vector2(18, 16), Vector2(300, 150))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	top.add_child(hb)
	var posbox := VBoxContainer.new()
	posbox.add_theme_constant_override("separation", -10)
	hb.add_child(posbox)
	posbox.add_child(_lbl("POS", 18, PURPLE))
	var prow := HBoxContainer.new()
	posbox.add_child(prow)
	_pos = _lbl("1", 76, WHITE)
	prow.add_child(_pos)
	_pos_total = _lbl("/4", 30, DIM)
	_pos_total.size_flags_vertical = Control.SIZE_SHRINK_END
	prow.add_child(_pos_total)
	var sep := ColorRect.new()
	sep.color = PURPLE
	sep.custom_minimum_size = Vector2(3, 0)
	hb.add_child(sep)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	hb.add_child(info)
	info.add_child(_lbl("VUELTA", 18, PURPLE))
	_lap = _lbl("1/3", 40, WHITE)
	info.add_child(_lap)
	_time = _lbl("0:00.00", 26, WHITE)
	info.add_child(_time)
	_best = _lbl("", 17, DIM)
	info.add_child(_best)
	_trick_pts = _lbl("", 17, Color(1.0, 0.62, 0.2))
	info.add_child(_trick_pts)
	# Tabla de pilotos.
	var lp := _panel(Vector2(18, 180), Vector2(240, 0))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	lp.add_child(_list)
	# Minimapa (arriba a la derecha) y velocímetro (abajo a la derecha).
	_map = Control.new()
	_map.custom_minimum_size = Vector2(230, 230)
	_map.size = Vector2(230, 230)
	_map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_map.position = Vector2(-248, 16)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	_root.add_child(_map)
	_gauge = Control.new()
	_gauge.size = Vector2(240, 240)
	_gauge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_gauge.position = Vector2(-262, -262)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	_root.add_child(_gauge)
	# Centro: cuenta atrás y avisos.
	_center = _lbl("", 120, WHITE)
	_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.size = Vector2(1000, 160)
	_center.position = Vector2(-500, 150)
	_center.pivot_offset = Vector2(500, 80)
	_center.add_theme_color_override("font_outline_color", PURPLE_DARK)
	_center.add_theme_constant_override("outline_size", 18)
	_root.add_child(_center)
	_sub = _lbl("", 30, WHITE)
	_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.size = Vector2(1000, 50)
	_sub.position = Vector2(-500, 300)
	_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_sub.add_theme_constant_override("outline_size", 8)
	_root.add_child(_sub)
	_trick = _lbl("", 44, WHITE)
	_trick.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_trick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trick.size = Vector2(1000, 60)
	_trick.position = Vector2(-500, 96)
	_trick.pivot_offset = Vector2(500, 30)
	_trick.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_trick.add_theme_constant_override("outline_size", 10)
	_trick.modulate.a = 0.0
	_root.add_child(_trick)
	_help = _lbl("W/S gas y freno · A/D dirección · Q/E peso · Espacio derrape · Shift/Ctrl marchas · R reaparecer · Esc salir\nEn el aire mantén F: con A/D whip, con Q mortal, con E giro 360 · Ratón derecho o I/J/K/L cámara · C distancia", 15, DIM)
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.position = Vector2(18, -54)
	_root.add_child(_help)
	# Resultados.
	_results = PanelContainer.new()
	_results.add_theme_stylebox_override("panel", _box(Color(0.03, 0.02, 0.05, 0.92), PURPLE, 3))
	_results.set_anchors_preset(Control.PRESET_CENTER)
	_results.custom_minimum_size = Vector2(560, 0)
	_results.visible = false
	_root.add_child(_results)
	_results_box = VBoxContainer.new()
	_results_box.add_theme_constant_override("separation", 8)
	_results.add_child(_results_box)


func _box(fill: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(14)
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_top = bw
	sb.border_width_right = bw
	sb.border_width_bottom = bw
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	return sb


func _panel(pos: Vector2, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(BLACK)
	sb.border_width_left = 5
	sb.border_color = PURPLE
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.custom_minimum_size = min_size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	return p


func _lbl(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UITheme.heading_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Trazado del circuito para el minimapa (vista cenital, norte arriba).
func set_track(points: PackedVector3Array) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	_track2d.clear()
	for i in range(0, points.size(), 3):
		var p := Vector2(points[i].x, points[i].z)
		_track2d.append(p)
		lo = lo.min(p)
		hi = hi.max(p)
	if not _track2d.is_empty():
		_track2d.append(_track2d[0])
	var span := maxf(hi.x - lo.x, hi.y - lo.y)
	var k := 190.0 / maxf(span, 1.0)
	var mid := (lo + hi) * 0.5
	_map_xf = Transform2D(0.0, Vector2(k, k), 0.0, Vector2(115, 115) - mid * k)


func show_state(d: Dictionary) -> void:
	_d = d
	_pos.text = str(int(d.get("pos", 1)))
	_pos_total.text = "/%d" % int(d.get("total", 1))
	_lap.text = "%d/%d" % [int(d.get("lap", 1)), int(d.get("laps", 3))]
	_time.text = fmt(float(d.get("time", 0.0)))
	var best := float(d.get("best", INF))
	var ping := int(d.get("ping", -1))
	_best.text = ("MEJOR %s" % fmt(best) if best < INF else "") + ("   PING %d ms" % ping if ping >= 0 else "")
	_fill_standings(d.get("standings", []))
	_gauge.queue_redraw()
	_map.queue_redraw()


func _fill_standings(rows: Array) -> void:
	while _list.get_child_count() > rows.size():
		var c := _list.get_child(_list.get_child_count() - 1)
		_list.remove_child(c)
		c.queue_free()
	while _list.get_child_count() < rows.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var n := _lbl("", 22, WHITE)
		n.custom_minimum_size = Vector2(26, 0)
		row.add_child(n)
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(6, 24)
		row.add_child(chip)
		row.add_child(_lbl("", 22, WHITE))
		row.add_child(_lbl("", 18, PURPLE))
		_list.add_child(row)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var row := _list.get_child(i)
		(row.get_child(0) as Label).text = str(i + 1)
		(row.get_child(1) as ColorRect).color = r.get("color", WHITE)
		var nm := row.get_child(2) as Label
		nm.text = str(r.name)
		nm.add_theme_color_override("font_color", PURPLE.lightened(0.35) if bool(r.get("me", false)) else WHITE)
		(row.get_child(3) as Label).text = ("✓ " + fmt(float(r.time))) if bool(r.get("finished", false)) else str(r.get("note", ""))


func _draw_gauge() -> void:
	var c := Vector2(120, 120)
	var speed := float(_d.get("speed", 0.0))
	var rpm := clampf(float(_d.get("rpm", 0.0)), 0.0, 1.0)
	_gauge.draw_circle(c, 112, BLACK)
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	_gauge.draw_arc(c, 98, a0, a0 + sweep, 64, Color(1, 1, 1, 0.12), 14, true)
	var f := clampf(speed / 120.0, 0.0, 1.0)
	if f > 0.005:
		_gauge.draw_arc(c, 98, a0, a0 + sweep * f, 64, PURPLE, 14, true)
	_gauge.draw_arc(c, 80, a0, a0 + sweep * rpm, 48, WHITE if rpm < 0.9 else Color(1, 0.35, 0.5), 4, true)
	for i in 7:
		var a := a0 + sweep * i / 6.0
		_gauge.draw_line(c + Vector2.from_angle(a) * 108, c + Vector2.from_angle(a) * 116, DIM, 2)
	var font := UITheme.heading_font()
	var s := str(int(speed))
	_gauge.draw_string(font, c + Vector2(-80, 22), s, HORIZONTAL_ALIGNMENT_CENTER, 160, 64, WHITE)
	_gauge.draw_string(font, c + Vector2(-80, 48), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, DIM)
	var g := "%d%s" % [int(_d.get("gear", 1)), "M" if bool(_d.get("manual", false)) else ""]
	_gauge.draw_circle(c + Vector2(0, 86), 24, PURPLE)
	_gauge.draw_string(font, c + Vector2(-30, 97), g, HORIZONTAL_ALIGNMENT_CENTER, 60, 30, WHITE)


func _draw_map() -> void:
	_map.draw_circle(Vector2(115, 115), 115, BLACK)
	if _track2d.size() < 2:
		return
	var pts := _map_xf * _track2d
	_map.draw_polyline(pts, Color(1, 1, 1, 0.9), 9, true)
	_map.draw_polyline(pts, PURPLE_DARK, 5, true)
	_map.draw_circle(pts[0], 6, WHITE)
	var mine: Dictionary = {}
	for dot: Dictionary in _d.get("dots", []):
		if bool(dot.get("me", false)):
			mine = dot
			continue
		var p: Vector3 = dot.pos
		_map.draw_circle(_map_xf * Vector2(p.x, p.z), 6, dot.get("color", WHITE))
	if not mine.is_empty():
		var p: Vector3 = mine.pos
		var q := _map_xf * Vector2(p.x, p.z)
		_map.draw_circle(q, 9, WHITE)
		_map.draw_circle(q, 6, PURPLE)


## Texto grande en el centro (cuenta atrás, ¡YA!, META…) y uno pequeño debajo.
func show_center(text: String, sub: String = "") -> void:
	if text != _last_center:
		_last_center = text
		_center_scale = 1.5
	_center.text = text
	_sub.text = sub


func bind_tricks(t: BikeTricks3D) -> void:
	_tricks = t
	t.landed.connect(func(label: String, points: int) -> void:
		_trick_pts.text = "PIRUETAS  %d" % t.total
		_show_trick("%s   +%d" % [label, points], Color(1.0, 0.78, 0.35)))
	t.failed.connect(func() -> void: _show_trick("PIRUETA FALLIDA", Color(1.0, 0.35, 0.3)))


func trick_points() -> int:
	return _tricks.total if _tricks else 0


func _show_trick(text: String, color: Color) -> void:
	_trick.text = text
	_trick.add_theme_color_override("font_color", color)
	_trick.scale = Vector2.ONE * 1.35
	_trick.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(_trick, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.5)
	tw.tween_property(_trick, "modulate:a", 0.0, 0.4)


func show_results(title: String, rows: Array) -> void:
	for c in _results_box.get_children():
		c.queue_free()
	var t := _lbl(title, 48, WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results_box.add_child(t)
	var line := ColorRect.new()
	line.color = PURPLE
	line.custom_minimum_size = Vector2(0, 3)
	_results_box.add_child(line)
	for r: Dictionary in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var p := _lbl("%dº" % int(r.pos), 32, PURPLE if int(r.pos) > 1 else WHITE)
		p.custom_minimum_size = Vector2(60, 0)
		row.add_child(p)
		var n := _lbl(str(r.name), 32, PURPLE.lightened(0.35) if bool(r.get("me", false)) else WHITE)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		row.add_child(_lbl(fmt(float(r.time)) if bool(r.finished) else "—", 32, WHITE))
		_results_box.add_child(row)
	_results_box.add_child(_lbl("Volviendo en unos segundos… (Esc para salir)", 18, DIM))
	_results.visible = true
	_results.position = -_results.get_combined_minimum_size() * 0.5
	_center.text = ""
	_sub.text = ""


func _process(delta: float) -> void:
	_center_scale = lerpf(_center_scale, 1.0, 1.0 - exp(-10.0 * delta))
	_center.scale = Vector2.ONE * _center_scale
	_help_t -= delta
	_help.modulate.a = clampf(_help_t, 0.0, 1.0)


static func fmt(t: float) -> String:
	if t == INF or t < 0.0:
		return "—"
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]
