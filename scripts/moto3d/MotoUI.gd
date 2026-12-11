class_name MotoUI
extends RefCounted
## Piezas de la interfaz de MotoStith 3D: texto limpio sobre la escena, sin cajas ni botones gordos.

const LINE := Color(1, 1, 1, 0.16)
const SOFT := Color(1, 1, 1, 0.58)
const BAD := Color(1.0, 0.45, 0.4)


static func font(spacing: int) -> Font:
	var f := FontVariation.new()
	f.base_font = UITheme.heading_font()
	f.spacing_glyph = spacing
	return f


static func label(text: String, size: int, color: Color, spacing: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(spacing))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Color de la moto, aclarado si es demasiado oscuro para leerse.
static func accent() -> Color:
	var c := MotoApp.player_color()
	return c if c.get_luminance() > 0.12 else Color(0.8, 0.8, 0.82)


## Opción: solo texto; la elegida se enciende y enseña una barra del color de la moto.
static func item(text: String, action: Callable, size: int = 31) -> Button:
	var b := text_button(text, size, SOFT)
	b.custom_minimum_size = Vector2(300, size + 21)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.22))
	var bar := ColorRect.new()
	bar.name = "Bar"
	bar.size = Vector2(3, size - 5)
	bar.position = Vector2(-20, 14)
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bar)
	b.pressed.connect(action)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	b.focus_entered.connect(func() -> void:
		bar.color = accent()
		_highlight(bar, 1.0))
	b.focus_exited.connect(func() -> void: _highlight(bar, 0.0))
	return b


static func text_button(text: String, size: int, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", font(1))
	b.add_theme_font_size_override("font_size", size)
	for s: String in ["font_color", "font_pressed_color"]:
		b.add_theme_color_override(s, color)
	for s: String in ["font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color.WHITE)
	var pad := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(s, pad)
	return b


static func _highlight(bar: Control, k: float) -> void:
	if not bar.is_inside_tree():
		return
	var tw := bar.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(bar, "modulate:a", k, 0.18)
	tw.tween_property(bar, "scale:y", lerpf(0.3, 1.0, k), 0.18)


static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 1)
	return line


## Campo de texto con solo una línea debajo.
static func field(placeholder: String, size: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(440, size + 24)
	e.add_theme_font_override("font", font(1))
	e.add_theme_font_size_override("font_size", size)
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.3))
	for s: String in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.05)
		sb.border_width_bottom = 2
		sb.border_color = accent() if s == "focus" else Color(1, 1, 1, 0.25)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		e.add_theme_stylebox_override(s, sb)
	return e
